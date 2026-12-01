local Component = require("Core.ECS.Component")

---@class PlanetRingGenOptions
---@field innerRadius number
---@field outerRadius number
---@field rotationSpeed number
---@field angle number

---@class PlanetRingComponent: Component
---@field innerRadius number
---@field outerRadius number
---@field rotationSpeed number
---@field angle number
---@overload fun(self: PlanetRingComponent, genOptions: PlanetRingGenOptions): PlanetRingComponent subclass internal
---@overload fun(genOptions: PlanetRingGenOptions): PlanetRingComponent subclass external
local PlanetRingComponent = Subclass("PlanetRingGenComponent", Component, function(self, genOptions)
    self:setComponentName("CelestialPlanetRingGenComponent")

    self.innerRadius = genOptions.innerRadius
    self.outerRadius = genOptions.outerRadius
    self.rotationSpeed = genOptions.rotationSpeed
    self.angle = genOptions.angle
end)

return PlanetRingComponent
