local PhysicalEntity = require("Modules.PhysicalEntity")
local Rendering = require("Modules.Rendering.Components")

---@param seed GameSeed
---@param meshesOrRenderFn MeshWithMaterial[]|RenderComponentFn
---@return Entity
return function(seed, meshesOrRenderFn)
    local render = Rendering.Render(meshesOrRenderFn)
    render:drawBackground()
    return PhysicalEntity("SkyboxEntity", seed, render)
end
