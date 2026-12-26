local Common = require("Modules.Constructs.Managers.DroneKinds.Common")
local Harvest = require("Modules.Constructs.Managers.DroneKinds.Harvest")
local Items = require("Shared.Registries.Items")
local ResourceZones = require("Modules.Exploration.Managers.ResourceZones")

--- Gleaners: they fly into a gas cloud, a radiation zone or the edge of a
--- rift, while the ship stays outside. A rift stirs under them as it does
--- under a harrow.
---@return ConfigGameDroneHarvest
local function cfg() return Config.game.drones.harvest end

--- A load from a zone, worked at `from`.
---@param game Meridian
---@param zone ResourceZone
---@param from NpcPoint
---@return integer
local function gather(game, zone, from)
    if zone.remaining < 1 then return 0 end
    local harvestCfg = cfg()
    local zoneCfg = zone.kind == "gas" and harvestCfg.gas
        or (zone.kind == "radiation" and harvestCfg.radiation or harvestCfg.rift)
    local load = zoneCfg.load
    ---@type integer|nil
    local took
    if zone.kind == "gas" then
        took = select(2, ResourceZones:scoopCycle(game, zone, load))
    elseif zone.kind == "radiation" then
        local at, intensity = ResourceZones:activeRadiationZone(Position(from.x, from.y, from.z))
        took = select(2, ResourceZones:collectCycle(game, zone, load, at == zone and intensity or 1))
    else
        local Rifts = require("Modules.Exploration.Managers.Rifts")
        local at, depth = Rifts.at(Position(from.x, from.y, from.z))
        took = select(2, Rifts.rake(game, zone, { kind = "harrow", cycle = 1, units = load }, at == zone and depth or 0))
    end
    return took or 0
end

return Harvest.spec({
    key = "gleaners",
    rate = "gasRate",
    build = {
        label = "Gleaner", maxHealth = 280, maxShield = 60, shieldRegen = 3, scale = 0.008, gunship = false,
        sizeClass = "small", archetype = "gleaner", maxSpeed = 1.2, accel = 0.6, turnRate = 2.4,
    },
    verb = "Gleaning",
    idle = "Looking for a cloud",
    find = function(game)
        local here = game:shipPosition()
        if not here then return {} end
        ---@type ResourceZone|nil, number
        local best, nearest = nil, cfg().range
        for _, zone in ipairs(ResourceZones.zones) do
            local gap = Common.apart(here, zone.position) - (zone.currentRadius or zone.radius)
            if zone.discovered and zone.remaining >= 1 and gap <= nearest then best, nearest = zone, gap end
        end
        if not best then return {} end
        local zone, item = best, Items:getByName(best.primaryItem)
        local outer = zone.currentRadius or zone.radius
        -- Half way in from the edge, or as deep as the ship is
        local depth = outer - (outer - math.min(outer, zone.coreRadius or 0)) * 0.5
        ---@type DroneDig[]
        return { {
            key = zone.key, at = zone.position, stand = math.max(0.1, math.min(depth, Common.apart(here, zone.position))),
            seconds = cfg()[zone.kind].time, itemId = item and item.id,
            land = function(from) return gather(game, zone, from) end,
        } }
    end,
})
