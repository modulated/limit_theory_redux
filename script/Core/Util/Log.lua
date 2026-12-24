--[[----------------------------------------------------------------------------
                  Message logging functions.
----------------------------------------------------------------------------]]
--
---@class (exact) Log
---@field traceOn boolean
---@field debugOn boolean
---@field Trace fun<T>(fmt: string|number, ...: T)
---@field Debug fun<T>(fmt: string|number, ...: T)
---@field Info fun<T>(fmt: string|number, ...: T)
---@field Warn fun<T>(fmt: string|number, ...: T)
---@field Error fun<T>(fmt: string|number, ...: T)
local Log = {}

-- The engine logs info and up unless RUST_LOG asks for more (logging.rs).
-- Below that, Log.Debug and Log.Trace return before formatting their message
-- or crossing into the engine.
local filter = (os.getenv("RUST_LOG") or ""):lower()
Log.traceOn = filter:find("trace", 1, true) ~= nil
Log.debugOn = Log.traceOn or filter:find("debug", 1, true) ~= nil

-- Lowlevel tracing information
---@param fmt string|number
---@param ... string|number|boolean|nil
function Log.Trace(fmt, ...)
    if not Log.traceOn then return end
    Logger.Trace(format("[lua] %s", format(fmt, ...)))
end

-- General information
---@param fmt string|number
---@param ... string|number|boolean|nil
function Log.Debug(fmt, ...)
    if not Log.debugOn then return end
    Logger.Debug(format("[lua] %s", format(fmt, ...)))
end

-- General information
---@param fmt string|number
---@param ... string|number|boolean|nil
function Log.Info(fmt, ...)
    Logger.Info(format("[lua] %s", format(fmt, ...)))
end

-- Recoverable issue
---@param fmt string|number
---@param ... string|number|boolean|nil
function Log.Warn(fmt, ...)
    Logger.Warn(format("[lua] %s", format(fmt, ...)))
end

-- Hard error (non-recoverable)
---@param fmt string|number
---@param ... string|number|boolean|nil
function Log.Error(fmt, ...)
    local pre = '\x1B[43m \x1B[0m \x1B[33;1mError: '
    local app = '\x1B[0m'
    local msg = format(fmt, ...)

    Logger.Error(format("[lua] %s", msg))

    error(pre .. msg .. app)
end

return Log
