use std::collections::HashMap;
use std::sync::LazyLock;

use strum::IntoEnumIterator;

use super::FrameStage;
use crate::system::TimeStamp;

/// Cap per-stage delta time to prevent stalls, window drags, or OS pauses from
/// causing physics tunneling or abrupt simulation jumps.
const MAX_DELTA_S: f64 = 0.25;

static FIXED_DT: LazyLock<bool> = LazyLock::new(|| std::env::var_os("MERIDIAN_CAPTURE").is_some());

pub struct FrameTimer {
    last_update: HashMap<FrameStage, TimeStamp>,
}

impl FrameTimer {
    pub fn new() -> Self {
        let now = TimeStamp::now();
        let last_update = FrameStage::iter().map(|stage| (stage, now)).collect();
        FrameTimer { last_update }
    }

    pub fn update(&mut self, stage: FrameStage) -> f64 {
        // Deterministic mode for render validation captures (MERIDIAN_CAPTURE):
        // every stage sees a fixed 60 Hz delta regardless of wall-clock time.
        if *FIXED_DT {
            return 1.0 / 60.0;
        }
        let now = TimeStamp::now();
        let last_time = self.last_update.get(&stage).cloned().unwrap_or(now);
        let delta = last_time.get_elapsed().min(MAX_DELTA_S);
        self.last_update.insert(stage, now);
        delta
    }
}
