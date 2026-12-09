//! A ledger of the live textures and roughly how much memory each holds, so
//! that when the device runs out of memory the log says what is filling it:
//! the total, and the kinds of texture (dimension, format, size) holding the
//! most. It costs a map insert per texture created and a remove per texture
//! destroyed.

use std::cmp::Reverse;
use std::collections::BTreeMap;
use std::sync::Mutex;
use std::time::{Duration, Instant};

use tracing::error;

use crate::render::{TexDesc, TexDim, TexFormat};

/// How often the report is logged while the device keeps failing.
const REPORT_EVERY: Duration = Duration::from_secs(10);
/// Kinds of texture listed in a report.
const REPORT_TOP: usize = 10;

#[derive(Default)]
struct Ledger {
    /// Each live texture: its kind and bytes.
    live: BTreeMap<u64, (String, u64)>,
    total: u64,
    last_report: Option<Instant>,
}

static LEDGER: Mutex<Option<Ledger>> = Mutex::new(None);

fn with<R>(f: impl FnOnce(&mut Ledger) -> R) -> R {
    let mut guard = LEDGER.lock().unwrap_or_else(|e| e.into_inner());
    f(guard.get_or_insert_with(Ledger::default))
}

/// Bytes a texture of `desc` holds, all its levels and layers.
fn bytes_of(desc: &TexDesc) -> u64 {
    let texel = TexFormat::get_size(desc.format).max(1) as u64;
    let layers: u64 = if desc.dim == TexDim::Cube { 6 } else { 1 };
    let (mut w, mut h, mut d) = (
        desc.size[0].max(1) as u64,
        desc.size[1].max(1) as u64,
        desc.size[2].max(1) as u64,
    );
    let mut total = 0u64;
    for _ in 0..desc.mips.max(1) {
        total += w * h * d * layers * texel;
        w = (w / 2).max(1);
        h = (h / 2).max(1);
        if desc.dim == TexDim::D3 {
            d = (d / 2).max(1);
        }
    }
    total
}

/// A texture was made under `id` (made again: the old one is gone).
pub(super) fn created(id: u64, desc: &TexDesc) {
    let bytes = bytes_of(desc);
    let kind = format!(
        "{:?} {:?} {}x{}x{} mips {}",
        desc.dim, desc.format, desc.size[0], desc.size[1], desc.size[2], desc.mips
    );
    with(|l| {
        if let Some((_, old)) = l.live.insert(id, (kind, bytes)) {
            l.total -= old;
        }
        l.total += bytes;
    });
}

/// The resource under `id` was destroyed (nothing if it was no texture).
pub(super) fn destroyed(id: u64) {
    with(|l| {
        if let Some((_, bytes)) = l.live.remove(&id) {
            l.total -= bytes;
        }
    });
}

/// The device ran out of memory: log what the textures hold (at most once
/// every `REPORT_EVERY`, since a failing device fails every frame).
pub(super) fn report_out_of_memory() {
    let lines = with(|l| {
        let now = Instant::now();
        if l.last_report.is_some_and(|t| now - t < REPORT_EVERY) {
            return None;
        }
        l.last_report = Some(now);
        let mut kinds: BTreeMap<&str, (u64, u64)> = BTreeMap::new();
        for (kind, bytes) in l.live.values() {
            let e = kinds.entry(kind.as_str()).or_default();
            e.0 += 1;
            e.1 += bytes;
        }
        let mut kinds: Vec<_> = kinds.into_iter().collect();
        kinds.sort_by_key(|k| Reverse(k.1.1));
        let mut out = format!(
            "GPU out of memory: {} textures alive, about {} MB. Largest kinds:",
            l.live.len(),
            l.total / (1024 * 1024)
        );
        for (kind, (count, bytes)) in kinds.into_iter().take(REPORT_TOP) {
            out.push_str(&format!(
                "\n  {count:>5} x {kind}: {} MB",
                bytes / (1024 * 1024)
            ));
        }
        Some(out)
    });
    if let Some(lines) = lines {
        error!("{lines}");
    }
}
