use std::sync::atomic::{AtomicU64, Ordering};

#[luajit_ffi_gen::luajit_ffi(with_impl = true)]
#[derive(Debug, Clone, Copy)]
pub enum Metric {
    None,
    DrawCalls,
    Immediate,
    PolysDrawn,
    TrisDrawn,
    VertsDrawn,
    Flush,
    FBOSwap,
    SIZE,
}

const METRIC_SLOTS: usize = Metric::SIZE as usize;

pub static VALUE_CURR: [AtomicU64; METRIC_SLOTS] = [const { AtomicU64::new(0) }; METRIC_SLOTS];

#[luajit_ffi_gen::luajit_ffi]
impl Metric {
    pub fn get(this: Self) -> i32 {
        VALUE_CURR[this as usize].load(Ordering::Relaxed) as i32
    }

    pub fn get_name(this: Self) -> Option<&'static str> {
        match this {
            Self::DrawCalls => Some("Draw Calls"),
            Self::Immediate => Some("Draw Calls (Immediate)"),
            Self::PolysDrawn => Some("Polys"),
            Self::TrisDrawn => Some("Tris"),
            Self::VertsDrawn => Some("Vertices"),
            Self::Flush => Some("Pipeline Flushes"),
            Self::FBOSwap => Some("Framebuffer Swaps"),
            _ => None,
        }
    }
}

impl Metric {
    pub fn add_draw(polys: u64, tris: u64, verts: u64) {
        VALUE_CURR[Self::DrawCalls as usize].fetch_add(1, Ordering::Relaxed);
        VALUE_CURR[Self::PolysDrawn as usize].fetch_add(polys, Ordering::Relaxed);
        VALUE_CURR[Self::TrisDrawn as usize].fetch_add(tris, Ordering::Relaxed);
        VALUE_CURR[Self::VertsDrawn as usize].fetch_add(verts, Ordering::Relaxed);
    }

    /// `count` mesh draws at once.
    pub fn add_draws(count: u64, polys: u64, tris: u64, verts: u64) {
        VALUE_CURR[Self::DrawCalls as usize].fetch_add(count, Ordering::Relaxed);
        VALUE_CURR[Self::PolysDrawn as usize].fetch_add(polys, Ordering::Relaxed);
        VALUE_CURR[Self::TrisDrawn as usize].fetch_add(tris, Ordering::Relaxed);
        VALUE_CURR[Self::VertsDrawn as usize].fetch_add(verts, Ordering::Relaxed);
    }

    pub fn add_draw_imm(polys: u64, tris: u64, verts: u64) {
        VALUE_CURR[Self::Immediate as usize].fetch_add(1, Ordering::Relaxed);
        VALUE_CURR[Self::PolysDrawn as usize].fetch_add(polys, Ordering::Relaxed);
        VALUE_CURR[Self::TrisDrawn as usize].fetch_add(tris, Ordering::Relaxed);
        VALUE_CURR[Self::VertsDrawn as usize].fetch_add(verts, Ordering::Relaxed);
    }

    pub fn inc(self) {
        VALUE_CURR[self as usize].fetch_add(1, Ordering::Relaxed);
    }

    pub fn inc_delta(self, delta: u64) {
        VALUE_CURR[self as usize].fetch_add(delta, Ordering::Relaxed);
    }

    pub fn reset() {
        for v in &VALUE_CURR {
            v.store(0, Ordering::Relaxed);
        }
    }
}
