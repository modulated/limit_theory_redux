--- A ship's hangar doors: which way they stand, and where the ships under
--- them come out (ShipModels `ShipDoors`). The doors are one of the ship's
--- render parts, made again for each step of their swing.
---@class (exact) HangarDoors
---@field of fun(ship: Entity|nil): ShipDoors|nil
---@field set fun(ship: Entity, open: number)
local HangarDoors = {}

local RenderComponents = require("Modules.Rendering.Components")

--- The doors a ship has, or nil.
---@param ship Entity|nil
---@return ShipDoors|nil
function HangarDoors.of(ship)
    for _, part in ipairs(ship and ship._baseRenderMeshes or {}) do
        if part.doors then return part.doors end
    end
    return nil
end

--- The same parts with the doors at one step of their swing. The list may be
--- shared by every ship of the model, so it is never changed itself.
---@param parts MeshWithMaterial[]
---@param step integer
---@return MeshWithMaterial[]
local function withDoorsAt(parts, step)
    ---@type MeshWithMaterial[]
    local out = {}
    for i, part in ipairs(parts) do out[i] = part.doors and part.doors:at(step) or part end
    return out
end

--- Stand a ship's doors open by a share, 0 (shut) to 1.
---@param ship Entity
---@param open number
function HangarDoors.set(ship, open)
    local base = ship._baseRenderMeshes
    local doors = HangarDoors.of(ship)
    if not base or not doors then return end
    local step = math.floor(math.max(0, math.min(1, open)) * doors.steps + 0.5)
    local now = doors:at(step)
    for _, part in ipairs(base) do if part == now then return end end
    ship._baseRenderMeshes = withDoorsAt(base, step)
    local render = ship:get(RenderComponents.Render)
    local shown = render and render:getMeshes()
    if render and shown then render:setMeshes(withDoorsAt(shown, step)) end
end

return HangarDoors
