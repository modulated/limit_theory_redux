local libphx = require('libphx').lib

---@param _t Window
---@param mt FfiMetatable<Window>
function onDef_Window_t(_t, mt)
    -- These now take the current Renderer as an explicit argument (see
    -- doc/engine/render-thread.md); inject the global `Renderer` set by
    -- SetEngine so call sites don't change.
    mt.__index.beginDraw = function(self)
        libphx.Window_BeginDraw(self, Renderer)
    end
    mt.__index.endDraw = function(self)
        libphx.Window_EndDraw(self, Renderer)
    end
end
