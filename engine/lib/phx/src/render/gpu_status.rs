//! What went wrong with the GPU this run, kept where the main thread (and
//! the game, through `Engine`) can read it: the first error the device
//! reported, and whether the device was lost. A lost device fails every
//! frame from then on, so the per-frame messages point back here for the
//! cause instead of repeating themselves.

use std::sync::Mutex;
use std::sync::atomic::{AtomicBool, Ordering};

static LOST: AtomicBool = AtomicBool::new(false);
static STATUS: Mutex<GpuStatus> = Mutex::new(GpuStatus {
    first_error: None,
    lost: None,
});

struct GpuStatus {
    first_error: Option<String>,
    lost: Option<String>,
}

/// An error the device reported; the first one is kept.
pub fn record_error(message: String) {
    if let Ok(mut s) = STATUS.lock()
        && s.first_error.is_none()
    {
        s.first_error = Some(message);
    }
}

/// The device was lost (driver reset, GPU hang, out of memory ...).
pub fn record_lost(message: String) {
    if let Ok(mut s) = STATUS.lock()
        && s.lost.is_none()
    {
        s.lost = Some(message);
    }
    LOST.store(true, Ordering::Release);
}

/// Whether the device was lost: nothing drawn from now on reaches the screen.
pub fn is_lost() -> bool {
    LOST.load(Ordering::Acquire)
}

/// The cause as best known: why the device was lost and the first error
/// before it, or "" when nothing went wrong.
pub fn describe() -> String {
    let Ok(s) = STATUS.lock() else {
        return String::new();
    };
    match (&s.lost, &s.first_error) {
        (Some(lost), Some(first)) => format!("device lost: {lost} (first error: {first})"),
        (Some(lost), None) => format!("device lost: {lost}"),
        (None, Some(first)) => format!("first error: {first}"),
        (None, None) => String::new(),
    }
}
