local libphx = require('libphx').lib

---@param _t HmGui
---@param mt FfiMetatable<HmGui>
function onDef_HmGui_t(_t, mt)
    -- Now takes the current Renderer as an explicit argument (see
    -- doc/engine/render-thread.md); inject the global `Renderer` set by
    -- SetEngine so call sites don't change.
    mt.__index.endGui = function(self)
        libphx.HmGui_EndGui(self, Renderer, Input)
    end

    -- Now takes the current Renderer as an explicit argument (see
    -- doc/engine/render-thread.md); inject the global `Renderer` set by
    -- SetEngine so call sites don't change.
    mt.__index.draw = function(self)
        libphx.HmGui_Draw(self, Renderer)
    end
end
