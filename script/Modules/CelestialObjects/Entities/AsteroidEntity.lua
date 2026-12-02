local PhysicalEntity = require("Modules.PhysicalEntity")
local Rendering = require("Modules.Rendering.Components")
local Economy = require("Modules.Economy.Components")
local Materials = require("Shared.Registries.Materials")

---@param seed integer
---@param item? ItemDefinition
---@param itemQuantity? integer
---@return Entity
return function(seed, item, itemQuantity)
    return PhysicalEntity("AsteroidEntity", seed,
        ---@diagnostic disable-next-line: assign-type-mismatch, redundant-parameter, param-type-mismatch
        Rendering.Render({ Materials.Asteroid }, Enums.MeshType.Asteroid),
        item and Economy.Item(item.id) or nil,
        itemQuantity and Economy.Quantity(itemQuantity) or nil)
end
