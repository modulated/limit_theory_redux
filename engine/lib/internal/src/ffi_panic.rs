use std::sync::OnceLock;

/// What the engine does with a panic that reached the LuaJIT FFI boundary:
/// `(function, message)`. Set once at start-up (`set_ffi_panic_handler`).
static HANDLER: OnceLock<fn(&str, &str)> = OnceLock::new();

/// Set what happens to a panic caught at the FFI boundary (once; later
/// calls are ignored). The handler runs after the panic has unwound back to
/// the wrapper, so nothing is half-done in Rust; it is expected to report
/// and end the process.
pub fn set_ffi_panic_handler(handler: fn(&str, &str)) {
    let _ = HANDLER.set(handler);
}

/// A generated FFI wrapper caught a panic from `function`: hand it to the
/// handler, and abort if there is none or it returns (unwinding into
/// LuaJIT's frames is never safe).
pub fn ffi_panicked(function: &str, payload: &(dyn std::any::Any + Send)) -> ! {
    let message = payload
        .downcast_ref::<&str>()
        .copied()
        .or_else(|| payload.downcast_ref::<String>().map(|s| s.as_str()))
        .unwrap_or("non-string panic payload");
    if let Some(handler) = HANDLER.get() {
        handler(function, message);
    }
    eprintln!("FATAL: panic across LuaJIT FFI boundary in {function}: {message}");
    std::process::abort();
}
