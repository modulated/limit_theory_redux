use std::time::Instant;

#[derive(Copy, Clone)]
pub struct Timer {
    pub value: Instant,
}

impl Default for Timer {
    fn default() -> Self {
        Self {
            value: Instant::now(),
        }
    }
}

#[luajit_ffi_gen::luajit_ffi]
impl Timer {
    #[bind(name = "Create")]
    pub fn new() -> Self {
        Self::default()
    }

    pub fn get_and_reset(&mut self) -> f64 {
        let now = Instant::now();
        let elapsed = now.saturating_duration_since(self.value);
        self.value = now;

        elapsed.as_secs_f64()
    }

    pub fn get_elapsed(&self) -> f64 {
        self.value.elapsed().as_secs_f64()
    }

    pub fn reset(&mut self) {
        self.value = Instant::now();
    }
}
