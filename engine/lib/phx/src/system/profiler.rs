use std::sync::atomic::{AtomicBool, AtomicUsize, Ordering as AtomicOrdering};
use std::sync::{LazyLock, Mutex, MutexGuard, PoisonError};

use cli_table::{Cell, Style, Table};
use indexmap::IndexMap;
use tracing::{error, info, warn};

use super::{Signal, TimeStamp, signal_add_handler_all, signal_remove_handler_all};

const MAX_SCOPE_STACK_SIZE: usize = 128;

#[derive(Debug, Clone, Default)]
pub struct Scope {
    pub name: String,
    /// Name of the scope that was active when this scope began ("" for a
    /// top-level scope). Enables flame-graph rendering from the snapshot.
    pub parent: String,
    pub last: TimeStamp,
    pub frame: f64,
    pub frame_calls: u64,
    pub calls_mean: f64,
    pub total_calls: u64,
    pub total: f64,
    pub count: f64,
    pub mean: f64,
    pub var: f64,
    pub min: f64,
    pub max: f64,
}

impl Scope {
    fn new(name: &str, parent: &str) -> Self {
        Self {
            name: name.into(),
            parent: parent.into(),
            min: 1e30,
            max: -1e30,
            ..Default::default()
        }
    }
}

/// The Profiler tracks timing information for different code scopes
///
/// The Profiler provides a signal handler that can be used to track
/// backtraces of active profiling scopes when certain signals occur
///
/// # Usage:
/// - Use `Profiler::begin()` and `Profiler::end()` to create and close scopes
/// - Call `loop_marker()` periodically within loops to record timing data
/// - Profiler automatically tracks metrics like total time, frame variance,
///   min/max frame times for each scope
#[derive(Debug, Clone, Default)]
pub struct Profiler {
    /// Whether profiling is currently enabled
    pub is_enabled: bool,

    /// Map of named scopes tracking their performance metrics.
    /// Each scope records total time, frame times, count,
    /// mean, variance, min and max frame durations
    pub scopes: IndexMap<String, Scope>,

    /// Stack of active scopes in call hierarchy
    pub stack: Vec<String>,

    /// Timestamp when profiler was started
    pub start: TimeStamp,

    /// Number of frames (`loop_marker` ticks) recorded in the current run
    pub frame_count: u64,

    /// Frozen snapshot from the most recent completed profiling run, so
    /// dashboard refreshes and `/export.json` still have scope data after stop.
    pub last_report: Option<ProfileReport>,
}

pub static PROFILER: LazyLock<Mutex<Profiler>> = LazyLock::new(Default::default);

/// The profiler, also after a panic on another thread while it was held: its
/// numbers may be off by that scope, which is no reason to stop the game.
fn lock_profiler() -> MutexGuard<'static, Profiler> {
    PROFILER.lock().unwrap_or_else(PoisonError::into_inner)
}

/// Latest scalar telemetry pushed via `Profiler::set_value` (e.g. Lua GC
/// memory KB, GC step size, emergency GC trigger). Updated independently of
/// `PROFILER_ENABLED` so memory/GC metrics stay live on the dashboard.
static PROFILER_VALUES: LazyLock<Mutex<IndexMap<String, i32>>> = LazyLock::new(Default::default);

/// Cheap gate mirroring `Profiler::is_enabled`, read without the global mutex.
/// `begin`/`end`/`loop_marker` are called from hot render paths (per glyph,
/// per draw, per shader start) and previously locked the mutex even when the
/// profiler was disabled; this atomic makes the disabled path lock-free.
static PROFILER_ENABLED: AtomicBool = AtomicBool::new(false);

/// Scopes `disable` closed early (it was called from inside them): their own
/// `end` calls are still to come, and must not pop anything. While the
/// profiler is off each one just counts this down; once it is on again (a
/// quick Stop and Start), an `end` that finds only the root open is one of
/// them, since anything begun since was begun inside them and has ended.
static STALE_ENDS: AtomicUsize = AtomicUsize::new(0);

/// Count one stale `end` off, if there is one owed.
fn take_stale_end() -> bool {
    let mut n = STALE_ENDS.load(AtomicOrdering::Acquire);
    while n > 0 {
        match STALE_ENDS.compare_exchange_weak(
            n,
            n - 1,
            AtomicOrdering::AcqRel,
            AtomicOrdering::Acquire,
        ) {
            Ok(_) => return true,
            Err(current) => n = current,
        }
    }
    false
}

/// Set by the stats dashboard (HTTP thread) when the user clicks the
/// profile toggle. The main thread picks it up at the next safe point
/// (Application:onPreRender, same spot as the F10 binding) and calls
/// `enable()`/`disable()` there - never from the HTTP thread, which could
/// hit `disable()` mid-scope and panic.
static PROFILER_TOGGLE_REQUEST: AtomicBool = AtomicBool::new(false);

/// A single profiler scope's live metrics, ready for serialization.
/// No mutating normalization is applied (unlike `disable()`'s print path).
#[derive(Debug, Clone)]
pub struct ScopeSnapshot {
    pub name: String,
    /// Parent scope name ("" for top-level). Drives flame-graph rendering.
    pub parent: String,
    pub scope_pct: f64,
    pub cumul_pct: f64,
    pub total_ms: f64,
    pub min_ms: f64,
    pub max_ms: f64,
    pub mean_ms: f64,
    pub calls_per_frame: f64,
    pub total_calls: u64,
}

/// Complete producer-profiler report served by `/profile.json` and `/export.json`.
#[derive(Debug, Clone, Default)]
pub struct ProfileReport {
    pub enabled: bool,
    pub frozen: bool,
    pub elapsed_ms: f64,
    pub frame_count: u64,
    pub scopes: Vec<ScopeSnapshot>,
}

#[luajit_ffi_gen::luajit_ffi]
impl Profiler {
    /// True if profiling is currently enabled (lock-free read).
    pub fn is_enabled() -> bool {
        PROFILER_ENABLED.load(AtomicOrdering::Acquire)
    }

    /// Request a profiling toggle. The actual enable/disable happens on the
    /// main thread at the next safe point (`Profiler::pending_toggle`).
    pub fn request_toggle() {
        PROFILER_TOGGLE_REQUEST.store(true, AtomicOrdering::Release);
    }

    /// Check-and-clear the toggle request. Called once per frame from the
    /// main thread's safe point (Application:onPreRender) - returns true
    /// exactly once per dashboard click, mirroring the F10 path.
    pub fn pending_toggle() -> bool {
        PROFILER_TOGGLE_REQUEST.swap(false, AtomicOrdering::AcqRel)
    }

    /// Enables profiling and initializes the profiler state
    pub fn enable() {
        {
            let mut profiler = lock_profiler();

            profiler.is_enabled = true;
            profiler.scopes.clear();
            profiler.stack.clear();
            profiler.frame_count = 0;
            profiler.start = TimeStamp::now();
        }
        PROFILER_ENABLED.store(true, AtomicOrdering::Release);

        Self::begin("[Root]");

        signal_add_handler_all(profiler_signal_handler);
    }

    /// Disables profiling and processes results
    pub fn disable() {
        PROFILER_ENABLED.store(false, AtomicOrdering::Release);
        let mut profiler = lock_profiler();
        // Stopped from inside a profiled section (every Lua event handler is
        // one while profiling, including the onPreRender that answers the
        // dashboard's Stop): close the sections still open, as if they ended
        // now. Their own `end` calls come after this: they are counted off
        // (STALE_ENDS), whether the profiler is still off or on again.
        if profiler.stack.len() > 1 {
            info!(
                "Profiler::disable: closing open scope(s) {:?}",
                &profiler.stack[1..]
            );
            STALE_ENDS.fetch_add(profiler.stack.len() - 1, AtomicOrdering::AcqRel);
            while profiler.stack.len() > 1 {
                Self::end_intern(&mut profiler, false);
            }
        }

        Self::end_intern(&mut profiler, true);

        let total = profiler.start.get_elapsed();
        let total_ms = profiler.start.get_elapsed_ms();

        // Freeze a full report before clearing scopes so the web dashboard and
        // `/export.json` still have the complete scope tree after stop.
        let mut frozen_report = Self::build_report_intern(&profiler);
        frozen_report.enabled = false;
        frozen_report.frozen = true;
        profiler.last_report = Some(frozen_report);

        for (_, scope) in &mut profiler.scopes {
            if scope.count > 1.0 {
                scope.var /= scope.count - 1.0f64;
            }
            scope.var = f64::sqrt(scope.var);
        }

        profiler
            .scopes
            .sort_by(|_, s1, _, s2| s2.total.total_cmp(&s1.total));

        info!("-- PHX PROFILER -------------------------------------");
        info!("-- Measured timespan: {total_ms}ms");
        info!("-- Measured scopes: {}", profiler.scopes.len());

        if !profiler.scopes.is_empty() {
            let mut table = vec![];
            let mut cumulative = 0.0;

            for (_, scope) in &profiler.scopes {
                let scope_total = scope.total;

                cumulative += scope_total;

                if scope_total / total > 0.01 || scope.max > 0.01 {
                    table.push(vec![
                        scope.name.clone().cell(),
                        format!("{:5.1}", 100.0 * (scope_total / total)).cell(),
                        format!("{:5.0}", 100.0 * (cumulative / total)).cell(),
                        format!("{:6.0}", 1000.0 * scope_total).cell(),
                        format!("{:6.2}", 1000.0 * scope.min).cell(),
                        format!("{:8.2}", 1000.0 * scope.max).cell(),
                        format!("{:6.2}", 1000.0 * scope.mean).cell(),
                        format!("{:5.2}", 1000.0 * scope.var).cell(),
                        format!("{:7.0}", 100.0 * (scope.var / scope.mean)).cell(),
                    ]);
                }
            }

            let table = table.table().title(vec![
                "Name".cell().bold(true),
                "Scope %".cell().bold(true),
                "Cumul %".cell().bold(true),
                "Scope (ms)".cell().bold(true),
                "Min".cell().bold(true),
                "Max".cell().bold(true),
                "Mean".cell().bold(true),
                "Var".cell().bold(true),
                "Var/Mean %".cell().bold(true),
            ]);

            info!(
                "\n{}",
                table
                    .display()
                    .map_or_else(|e| e.to_string(), |t| t.to_string())
            );

            profiler.scopes.clear();
        }

        profiler.is_enabled = false;

        signal_remove_handler_all(profiler_signal_handler);
    }

    /// Starts a new profiling scope
    pub fn begin(name: &str) {
        if !PROFILER_ENABLED.load(AtomicOrdering::Acquire) {
            return;
        }
        let mut profiler = lock_profiler();
        if !profiler.is_enabled {
            return;
        }

        if profiler.stack.len() >= MAX_SCOPE_STACK_SIZE {
            Self::backtrace_intern(&profiler);
            warn!("Profiler::begin: Maximum stack depth exceeded");
            return;
        }

        let now = TimeStamp::now();
        let scope_name = profiler.stack.last().cloned().unwrap_or_default();
        if let Some(prev) = profiler.scopes.get_mut(&scope_name) {
            prev.frame += prev.last.get_difference(&now);
            prev.last = now;
        }

        let parent = profiler.stack.last().cloned().unwrap_or_default();
        let curr = profiler
            .scopes
            .entry(name.into())
            .or_insert_with(|| Scope::new(name, &parent));
        curr.last = now;
        curr.frame_calls += 1;
        curr.total_calls += 1;

        profiler.stack.push(name.into());
    }

    /// Ends the current profiling scope
    pub fn end() {
        if !PROFILER_ENABLED.load(AtomicOrdering::Acquire) {
            if STALE_ENDS.load(AtomicOrdering::Acquire) > 0 {
                take_stale_end();
            }
            return;
        }
        let mut profiler = lock_profiler();
        // The end of a scope closed by an earlier `disable`: not this one's
        if profiler.stack.len() <= 1 && take_stale_end() {
            return;
        }
        Self::end_intern(&mut profiler, false);
    }

    /// How many scopes are open now (0 with the profiler off).
    pub fn depth() -> u32 {
        if !PROFILER_ENABLED.load(AtomicOrdering::Acquire) {
            return 0;
        }
        lock_profiler().stack.len() as u32
    }

    /// Close the scopes a script error left open, down to `depth` of them
    /// (what `depth` was before; 0 does nothing).
    pub fn unwind(depth: u32) {
        if depth == 0 || !PROFILER_ENABLED.load(AtomicOrdering::Acquire) {
            return;
        }
        let mut profiler = lock_profiler();
        while profiler.stack.len() > (depth as usize).max(1) {
            Self::end_intern(&mut profiler, false);
        }
    }

    pub fn set_value(name: &str, value: i32) {
        if let Ok(mut values) = PROFILER_VALUES.lock() {
            if let Some(slot) = values.get_mut(name) {
                *slot = value;
            } else {
                values.insert(name.to_string(), value);
            }
        }
    }

    /// Records frame timing for each active scope.
    ///
    /// The mean is an exponential moving average (EMA_ALPHA of the latest
    /// frame per update) rather than a cumulative arithmetic mean. One-shot
    /// scopes (e.g. Gen.ShipFighter at join) fire once and then never
    /// again; a cumulative mean would pin their total (e.g. 275 ms) in the
    /// dashboard forever. The EMA plus idle-decay makes such scopes fade
    /// to ~0 within a couple of seconds, so the flame graph reflects what
    /// is happening NOW, not what happened once since the toggle.
    const EMA_ALPHA: f64 = 1.0 / 90.0;

    pub fn loop_marker() {
        if !PROFILER_ENABLED.load(AtomicOrdering::Acquire) {
            return;
        }
        let mut profiler = lock_profiler();
        if !profiler.is_enabled {
            return;
        }

        profiler.frame_count += 1;
        for (_, scope) in &mut profiler.scopes {
            if scope.frame > 0.0 || scope.frame_calls > 0 {
                scope.total += scope.frame;
                let frame = scope.frame;
                scope.min = f64::min(scope.min, frame);
                scope.max = f64::max(scope.max, frame);
                scope.count += 1.0;
                // EMA: latest frames dominate; a scope that stops firing
                // decays below visibility within ~90 frames.
                scope.mean += Self::EMA_ALPHA * (frame - scope.mean);
                let calls = scope.frame_calls as f64;
                scope.calls_mean += Self::EMA_ALPHA * (calls - scope.calls_mean);
                scope.frame = 0.0;
                scope.frame_calls = 0;
            } else {
                // Idle this frame: decay toward zero so one-shot scopes
                // don't pin their cumulative mean in the dashboard.
                if scope.mean > 0.0 {
                    scope.mean *= 1.0 - Self::EMA_ALPHA;
                }
                if scope.calls_mean > 0.0 {
                    scope.calls_mean *= 1.0 - Self::EMA_ALPHA;
                }
            }
        }
    }

    /// Prints backtrace of active scopes
    pub fn backtrace() {
        let profiler = lock_profiler();
        Self::backtrace_intern(&profiler);
    }
}

impl Profiler {
    fn build_report_intern(profiler: &Profiler) -> ProfileReport {
        let total = profiler.start.get_elapsed().max(1e-9);
        let elapsed_ms = total * 1000.0;

        // Sort by total descending so top CPU consumers appear first.
        let mut scopes: Vec<(&String, &Scope)> = profiler.scopes.iter().collect();
        scopes.sort_by(|(_, a), (_, b)| b.total.total_cmp(&a.total));

        let mut rows = Vec::with_capacity(scopes.len());
        let mut cumulative = 0.0;

        for (name, scope) in scopes {
            let scope_total = scope.total;
            cumulative += scope_total;

            // Keep every scope that has recorded time or calls so the parent/child
            // flamegraph hierarchy never loses intermediate parent nodes.
            if scope.count > 0.0 || scope.total_calls > 0 {
                let min_ms = if scope.min < 1e20 {
                    1000.0 * scope.min
                } else {
                    0.0
                };
                let max_ms = if scope.max > -1e20 {
                    1000.0 * scope.max
                } else {
                    0.0
                };
                rows.push(ScopeSnapshot {
                    name: name.clone(),
                    parent: scope.parent.clone(),
                    scope_pct: 100.0 * (scope_total / total),
                    cumul_pct: 100.0 * (cumulative / total),
                    total_ms: 1000.0 * scope_total,
                    min_ms,
                    max_ms,
                    mean_ms: 1000.0 * scope.mean,
                    calls_per_frame: scope.calls_mean,
                    total_calls: scope.total_calls,
                });
            }
        }

        ProfileReport {
            enabled: profiler.is_enabled,
            frozen: false,
            elapsed_ms,
            frame_count: profiler.frame_count,
            scopes: rows,
        }
    }

    /// Full producer-profiler report (live when enabled, or the frozen last
    /// completed run when disabled).
    pub fn snapshot_report() -> ProfileReport {
        let profiler = lock_profiler();
        if profiler.is_enabled {
            Self::build_report_intern(&profiler)
        } else if let Some(last) = &profiler.last_report {
            last.clone()
        } else {
            ProfileReport::default()
        }
    }

    /// Live scope metrics for the dashboard (read-only).
    pub fn snapshot() -> Vec<ScopeSnapshot> {
        Self::snapshot_report().scopes
    }

    /// Latest scalar telemetry values pushed via `Profiler::set_value`.
    pub fn values_snapshot() -> Vec<(String, i32)> {
        PROFILER_VALUES
            .lock()
            .map(|m| m.iter().map(|(k, v)| (k.clone(), *v)).collect())
            .unwrap_or_default()
    }

    fn end_intern(profiler: &mut MutexGuard<Profiler>, is_root: bool) {
        if !profiler.is_enabled {
            return;
        }

        if !is_root && profiler.stack.len() == 1 {
            error!("Attempting to remove profiler root scope");
            return;
        }

        if let Some(scope_name) = profiler.stack.pop() {
            let now = TimeStamp::now();
            if let Some(scope) = profiler.scopes.get_mut(&scope_name) {
                scope.frame += scope.last.get_difference(&now);
            }

            let scope_name = profiler.stack.last().cloned().unwrap_or_default();

            if let Some(scope) = profiler.scopes.get_mut(&scope_name) {
                scope.last = now;
            }
        } else {
            Self::backtrace_intern(profiler);
            error!("Profiler::end: Attempting to pop an empty stack. Profiler::begin is missing.");
        }
    }

    fn backtrace_intern(profiler: &MutexGuard<Profiler>) {
        if !profiler.is_enabled {
            return;
        }

        info!("PHX Profiler Backtrace:");

        profiler
            .stack
            .iter()
            .enumerate()
            .rev()
            .for_each(|(index, scope_name)| info!("  [{index}] {scope_name:?}"));
    }
}

extern "C" fn profiler_signal_handler(_: Signal) {
    Profiler::backtrace();
}
