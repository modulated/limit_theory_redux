local Hulls = require("Shared.Registries.Hulls")
local Fittings = require("Shared.Registries.Fittings")
local Loaded = require("Shared.Helpers.Loaded")
local PlayerFleet = require("Modules.Constructs.Managers.PlayerFleet")
local ShipInsurance = require("Modules.Economy.Managers.ShipInsurance")

--- The player's parked ships, given to pilots to work for them.
---
--- A pilot with a ship of the player's under them asks for far less than one
--- who brings their own (`Config.game.forces.ownShip`), and does as well as
--- the ship lets them: its hold and its mining or harvesting gear against a
--- plain hold and one plain tool, or its own hull and guns in a fight. The
--- ship leaves its berth while they have it, comes back to their home base
--- when they are dismissed, and is lost with them if it is destroyed (its
--- hull cover, if it had any, is paid out as a bare hull).
---
--- The unit names the ship (`PlayerUnit.shipId`) and the ship its pilot
--- (`PlayerShip.crewId`).
---@class (exact) CrewedShips
---@field JOBS string[]
---@field JOB_NAMES table<string, string>
---@field shipOf fun(unit: PlayerUnit|nil): PlayerShip|nil
---@field refusal fun(kind: string, ship: PlayerShip): string|nil
---@field output fun(kind: string, ship: PlayerShip): number
---@field outputOf fun(unit: PlayerUnit): number
---@field fee fun(kindConfig: PlayerForceKindConfig, ship: PlayerShip): integer
---@field wage fun(kindConfig: PlayerForceKindConfig, ship: PlayerShip): integer
---@field board fun(unit: PlayerUnit, ship: PlayerShip)
---@field park fun(unit: PlayerUnit, stationKey: string): PlayerShip|nil
---@field lose fun(unit: PlayerUnit, destKey?: string): PlayerShip|nil
---@field roleStats fun(unit: PlayerUnit, ship: PlayerShip, role: NpcRoleStats): NpcRoleStats
local CrewedShips = {
    --- What a pilot can do with a ship of the player's, by the kinds of
    --- PlayerForces.Kind, in the order the Crew tab lists them.
    JOBS = { "miner", "harvester", "trader", "mercenary" },
    JOB_NAMES = { miner = "Miner", harvester = "Harvester", trader = "Trader", mercenary = "Escort" },
}

--- The tools each job is done with, and what a plain one of each brings in
--- a second (the fittings every shipyard sells).
---@type table<string, table<string, string>>
local TOOLS = {
    miner = { mining = "MiningLaser" },
    harvester = { salvage = "TractorBeam", scoop = "NebulaSiphon", collector = "SunwellCollector" },
}

---@return ConfigGameForcesOwnShip
local function cfg()
    return Config.game.forces.ownShip
end

---@param tool ToolSpec
---@return number unitsPerSecond
local function rateOf(tool)
    return (tool.units or 1) / math.max(0.1, tool.cycle or 1)
end

--- The tools aboard for a job, in plain ones: 1 is one plain tool on a hull
--- with no bonus for it.
---@param kind string
---@param ship PlayerShip
---@return number
local function toolPower(kind, ship)
    local wanted = TOOLS[kind]
    if not wanted then return 0 end
    local hull = PlayerFleet.hullOf(ship)
    local power = 0
    local scale = hull and hull.bonuses and hull.bonuses.miningRate or 1
    for _, id in ipairs(PlayerFleet.fittingIds(ship)) do
        local def = Fittings:get(id)
        local tool = def and def.tool
        local plain = tool and wanted[tool.kind] and Fittings:getByName(wanted[tool.kind])
        if tool and plain and plain.tool then
            power = power + rateOf(tool) / rateOf(plain.tool) * Hulls.toolRate(hull, tool.kind)
        end
        local effects = def and def.effects and def.effects.scale
        scale = scale * (effects and effects.miningRate or 1)
    end
    return power * scale
end

---@param ship PlayerShip
---@return boolean
local function hasGun(ship)
    for _, id in pairs(ship.weapons) do
        local def = Fittings:get(id)
        if def and def.weaponId then return true end
    end
    return false
end

--- The ship of the player's a unit flies, if it has one.
---@param unit PlayerUnit|nil
---@return PlayerShip|nil
function CrewedShips.shipOf(unit)
    local ship = unit and unit.shipId and PlayerFleet:get(unit.shipId)
    return ship and unit and ship.crewId == unit.id and ship or nil
end

--- Why a ship can't do a job, or nil when it can.
---@param kind string
---@param ship PlayerShip
---@return string|nil reason
function CrewedShips.refusal(kind, ship)
    if ship.id == PlayerFleet.activeId then return "you are flying it" end
    if ship.crewId then return "it has a pilot already" end
    if kind == "trader" then return nil end
    if kind == "mercenary" then return not hasGun(ship) and "it has no gun fitted" or nil end
    if not TOOLS[kind] then return "that job isn't done in a ship of yours" end
    if toolPower(kind, ship) > 0 then return nil end
    return kind == "miner" and "it has no mining laser fitted"
        or "it has no tractor beam, siphon or collector fitted"
end

--- How much a ship brings in at a job against a hired pilot's own ship (1).
--- A hold or a tool twice as good is worth less than twice as much: the
--- flying takes as long whatever is aboard.
---@param kind string
---@param ship PlayerShip
---@return number
function CrewedShips.output(kind, ship)
    if kind == "mercenary" then return 1 end
    local c = cfg()
    local hull = PlayerFleet.hullOf(ship)
    local plain = Config.game.cargo.holdCapacity
    local worth = (hull and hull.cargoCapacity or plain) / plain
    if TOOLS[kind] then worth = worth * toolPower(kind, ship) end
    return math.max(c.minOutput, math.min(c.maxOutput, math.sqrt(worth)))
end

--- What a unit brings in against a hired pilot in their own ship.
---@param unit PlayerUnit
---@return number
function CrewedShips.outputOf(unit)
    local ship = CrewedShips.shipOf(unit)
    return ship and CrewedShips.output(unit.kind, ship) or 1
end

--- What a ship's size does to its crew's price.
---@param ship PlayerShip
---@return number
local function sizeScale(ship)
    local hull = PlayerFleet.hullOf(ship)
    return hull and cfg().byClass[hull.class] or 1
end

---@param kindConfig PlayerForceKindConfig
---@param ship PlayerShip
---@return integer credits once
function CrewedShips.fee(kindConfig, ship)
    return math.floor((kindConfig.hireCost or 0) * cfg().hireShare * sizeScale(ship) + 0.5)
end

---@param kindConfig PlayerForceKindConfig
---@param ship PlayerShip
---@return integer credits an hour
function CrewedShips.wage(kindConfig, ship)
    return math.floor((kindConfig.wagePerHour or 0) * cfg().wageShare * sizeScale(ship) + 0.5)
end

--- A pilot takes a ship out of its berth.
---@param unit PlayerUnit
---@param ship PlayerShip
function CrewedShips.board(unit, ship)
    unit.shipId = ship.id
    ship.crewId = unit.id
    ship.stationKey = nil
end

--- A pilot leaves the player's service: their ship is parked at a station.
---@param unit PlayerUnit
---@param stationKey string
---@return PlayerShip|nil ship the one brought back, if they had one
function CrewedShips.park(unit, stationKey)
    local ship = CrewedShips.shipOf(unit)
    unit.shipId = nil
    if not ship then return nil end
    ship.crewId = nil
    ship.stationKey = stationKey
    return ship
end

--- A unit is gone, and the ship it had with it. A covered one is replaced by
--- a bare hull at `destKey` (defaulting to the unit's home base), unless the
--- destination is missing or lost.
---@param unit PlayerUnit
---@param destKey? string
---@return PlayerShip|nil lost
function CrewedShips.lose(unit, destKey)
    local ship = CrewedShips.shipOf(unit)
    unit.shipId = nil
    if not ship then return nil end
    local hullId = ShipInsurance:claim(ship)
    local hull = hullId and Hulls:get(hullId)
    PlayerFleet.ships[ship.id] = nil
    ---@type string|nil
    local targetKey = destKey ~= nil and destKey or unit.homeKey
    local stationSieges = Loaded.get("Modules.NPC.StationSieges")
    local lost = targetKey ~= nil and stationSieges ~= nil and stationSieges.isLost(targetKey)
    if hull and targetKey and not lost then
        PlayerFleet:commission(hull, targetKey)
    end
    return ship
end

--- What NpcSystem builds a unit's ship to: the role's habits in the player's
--- hull (its fit goes on after, `PlayerFleet.fitOut`).
---@param unit PlayerUnit
---@param ship PlayerShip
---@param role NpcRoleStats
---@return NpcRoleStats
function CrewedShips.roleStats(unit, ship, role)
    local hull = assert(PlayerFleet.hullOf(ship), "a ship has a hull")
    ---@type integer
    local hold = math.max(1, math.floor((role.cargo or 0) * CrewedShips.outputOf(unit) + 0.5))
    ---@type NpcRoleStats
    local stats = {
        gunship = true,
        hull = hull.id,
        scale = hull.scale,
        sizeClass = require("Shared.Helpers.HullSizeClass").forHull(hull),
        maxHealth = hull.stats.maxHealth,
        maxShield = hull.stats.maxShield,
        shieldRegen = hull.stats.shieldRegen,
        armor = hull.stats.armor or 0,
        maxSpeed = (role.maxSpeed or 0.3) * hull.speed,
        turnRate = (role.turnRate or 0.6) * hull.turn,
        cargo = hold,
    }
    return stats
end

return CrewedShips
