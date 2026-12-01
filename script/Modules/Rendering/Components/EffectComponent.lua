local Component = require("Core.ECS.Component")

---@class EffectComponent: Component
---@overload fun(self: EffectComponent, effect: any): EffectComponent subclass internal
---@overload fun(effect: any): EffectComponent subclass external
local EffectComponent = Subclass("EffectComponent", Component, function(self, _effect)
    ---@cast self EffectComponent
    self:setComponentName("RenderingEffect")
end)

return EffectComponent
