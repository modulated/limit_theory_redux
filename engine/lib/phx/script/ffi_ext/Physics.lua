local libphx = require('libphx').lib

---@param _t Physics
---@param mt FfiMetatable<Physics>
function onDef_Physics_t(_t, mt)
    ---@param self Physics
    ---@param ray Ray
    ---@return RayCastResult
    mt.__index.rayCast    = function(self, ray)
        local r = RayCastResult()
        libphx.Physics_RayCast(self, ray, r)
        return r
    end

    -- These now take the current Renderer as an explicit argument (see
    -- doc/engine/render-thread.md); inject the global `Renderer` set by
    -- SetEngine so call sites don't change.
    ---@param self Physics
    ---@param eye Position
    mt.__index.drawWireframes = function(self, eye)
        libphx.Physics_DrawWireframes(self, Renderer, eye)
    end
end
