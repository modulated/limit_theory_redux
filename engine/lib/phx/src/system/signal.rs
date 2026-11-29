use std::collections::HashMap;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{LazyLock, Mutex};

pub type Signal = i32;
pub type SignalHandler = extern "C" fn(Signal) -> ();

pub const SIGNAL_INT: Signal = libc::SIGINT;
pub const SIGNAL_ILL: Signal = libc::SIGILL;
pub const SIGNAL_FPE: Signal = libc::SIGFPE;
pub const SIGNAL_SEGV: Signal = libc::SIGSEGV;
pub const SIGNAL_TERM: Signal = libc::SIGTERM;
pub const SIGNAL_ABRT: Signal = libc::SIGABRT;

static IGNORE_DEFAULT: AtomicBool = AtomicBool::new(false);
static HANDLER_DEFAULT: LazyLock<HashMap<Signal, libc::sighandler_t>> = LazyLock::new(|| {
    HashMap::from([
        (
            SIGNAL_INT,
            set_raw_signal(
                SIGNAL_INT,
                signal_handler as *const () as libc::sighandler_t,
            ),
        ),
        (
            SIGNAL_ILL,
            set_raw_signal(
                SIGNAL_ILL,
                signal_handler as *const () as libc::sighandler_t,
            ),
        ),
        (
            SIGNAL_FPE,
            set_raw_signal(
                SIGNAL_FPE,
                signal_handler as *const () as libc::sighandler_t,
            ),
        ),
        (
            SIGNAL_SEGV,
            set_raw_signal(
                SIGNAL_SEGV,
                signal_handler as *const () as libc::sighandler_t,
            ),
        ),
        (
            SIGNAL_TERM,
            set_raw_signal(
                SIGNAL_TERM,
                signal_handler as *const () as libc::sighandler_t,
            ),
        ),
        (
            SIGNAL_ABRT,
            set_raw_signal(
                SIGNAL_ABRT,
                signal_handler as *const () as libc::sighandler_t,
            ),
        ),
    ])
});
static HANDLER_TABLE: LazyLock<Mutex<HashMap<Signal, Vec<SignalHandler>>>> = LazyLock::new(|| {
    let m = HashMap::from([
        (SIGNAL_INT, Vec::new()),
        (SIGNAL_ILL, Vec::new()),
        (SIGNAL_FPE, Vec::new()),
        (SIGNAL_SEGV, Vec::new()),
        (SIGNAL_TERM, Vec::new()),
        (SIGNAL_ABRT, Vec::new()),
    ]);
    Mutex::new(m)
});

fn handler_default(signal: Signal) -> libc::sighandler_t {
    HANDLER_DEFAULT
        .get(&signal)
        .copied()
        .unwrap_or(libc::SIG_DFL)
}

fn set_raw_signal(signal: Signal, handler: libc::sighandler_t) -> libc::sighandler_t {
    #[allow(unsafe_code)]
    unsafe {
        libc::signal(signal, handler)
    }
}

extern "C" fn signal_handler(sig: Signal) {
    signal_restore_default();

    /* Call custom handlers only if the table lock is uncontended (avoid deadlock in signal context). */
    if let Ok(handler_table) = HANDLER_TABLE.try_lock()
        && let Some(handlers) = handler_table.get(&sig)
    {
        for handler in handlers {
            handler(sig);
        }
    }

    if IGNORE_DEFAULT.load(Ordering::Relaxed) {
        IGNORE_DEFAULT.store(false, Ordering::Relaxed);
        return;
    }

    // Re-raise the signal to let the default handler run.
    #[allow(unsafe_code)]
    unsafe {
        libc::raise(sig);
    }
}

pub fn signal_restore_default() {
    set_raw_signal(SIGNAL_INT, handler_default(SIGNAL_INT));
    set_raw_signal(SIGNAL_ILL, handler_default(SIGNAL_ILL));
    set_raw_signal(SIGNAL_FPE, handler_default(SIGNAL_FPE));
    set_raw_signal(SIGNAL_SEGV, handler_default(SIGNAL_SEGV));
    set_raw_signal(SIGNAL_TERM, handler_default(SIGNAL_TERM));
    set_raw_signal(SIGNAL_ABRT, handler_default(SIGNAL_ABRT));
}

pub fn signal_add_handler(sig: Signal, handler: SignalHandler) {
    let mut handler_table = HANDLER_TABLE.lock().unwrap();
    let handlers = handler_table.get_mut(&sig).unwrap();
    handlers.push(handler);
}

pub fn signal_add_handler_all(handler: SignalHandler) {
    signal_add_handler(SIGNAL_INT, handler);
    signal_add_handler(SIGNAL_ILL, handler);
    signal_add_handler(SIGNAL_FPE, handler);
    signal_add_handler(SIGNAL_SEGV, handler);
    signal_add_handler(SIGNAL_TERM, handler);
    signal_add_handler(SIGNAL_ABRT, handler);
}

pub fn signal_remove_handler(sig: Signal, handler: SignalHandler) {
    let mut handler_table = HANDLER_TABLE.lock().unwrap();
    let handlers = handler_table.get_mut(&sig).unwrap();
    if let Some(pos) = handlers
        .iter()
        .position(|f| std::ptr::fn_addr_eq(*f, handler))
    {
        handlers.remove(pos);
    } else {
        panic!(
            "Signal_RemoveHandler: No such handler installed for signal {}",
            signal_to_string(sig)
        );
    }
}

pub fn signal_remove_handler_all(handler: SignalHandler) {
    signal_remove_handler(SIGNAL_INT, handler);
    signal_remove_handler(SIGNAL_ILL, handler);
    signal_remove_handler(SIGNAL_FPE, handler);
    signal_remove_handler(SIGNAL_SEGV, handler);
    signal_remove_handler(SIGNAL_TERM, handler);
    signal_remove_handler(SIGNAL_ABRT, handler);
}

pub fn signal_to_string(this: Signal) -> String {
    match this {
        SIGNAL_INT => "Interrupt",
        SIGNAL_ILL => "Illegal Instruction",
        SIGNAL_FPE => "FP Exception",
        SIGNAL_SEGV => "Memory Access Violation",
        SIGNAL_TERM => "Terminate",
        SIGNAL_ABRT => "Abort",
        _ => "<unknown signal>",
    }
    .into()
}

#[allow(unsafe_code)]
pub unsafe extern "C" fn signal_ignore_default() {
    IGNORE_DEFAULT.store(true, Ordering::Relaxed);
}
