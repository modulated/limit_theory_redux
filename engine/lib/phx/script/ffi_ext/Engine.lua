local libphx = require('libphx').lib

---@param t Engine
---@param _mt FfiMetatable<Engine>
function onDef_Engine(t, _mt)
    ---@return string
    t.GetVersion = function()
        return ffi.string(libphx.Engine_GetVersion())
    end
end
