local Component = require("Core.ECS.Component")

---@class SeedComponent: Component
---@field package seed integer
---@overload fun(self: SeedComponent, seed: integer): SeedComponent subclass internal
---@overload fun(seed: integer): SeedComponent subclass external
local SeedComponent = Subclass("SeedComponent", Component, function(self, seed)
    self:setComponentName("GenerationSeedComponent")

    self.seed = seed
end)

---@return integer
function SeedComponent:getSeed()
    return self.seed
end

return SeedComponent
