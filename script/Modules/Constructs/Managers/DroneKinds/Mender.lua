local Actions = require("Modules.NPC.Actions")
local CombatStatusHelper = require("Modules.Constructs.Systems.CombatStatusHelper")
local Common = require("Modules.Constructs.Managers.DroneKinds.Common")
local ConstructComponents = require("Modules.Constructs.Components")
local CoreComponents = require("Modules.Core.Components")

--- Repair Drones: they fly to the ship, or to the friend near it that is
--- worst off, and mend its hull and shield while they are by it.
---@return { count: integer, range: number, reach: number, hull: number, shield: number }
local function cfg() return Config.game.drones.repairDrone end

--- How whole a ship is: its hull, or its shield if that is worse off.
---@param ship Entity
---@return number 1 is whole
local function whole(ship)
    local health, defense = ship:get(CoreComponents.Health), ship:get(ConstructComponents.Defense)
    if not health or health:isDestroyed() then return 1 end
    local left = health:getCurrentHealth() / math.max(1, health:getMaxHealth())
    if not defense or defense:getMaxShield() <= 0 then return left end
    return math.min(left, defense:getCurrentShield() / defense:getMaxShield())
end

--- Who needs them: the ship itself first.
---@param game Meridian
---@return Entity|nil
local function patient(game)
    local ship = assert(game.playerShip)
    if whole(ship) < 0.98 then return ship end
    ---@type Entity|nil, number
    local best, least = nil, 0.98
    for _, record in ipairs(CombatStatusHelper.findNearbyAllies(ship, game, cfg().range)) do
        local left = record.entity and whole(record.entity) or 1
        if left < least then best, least = record.entity, left end
    end
    return best
end

---@type DroneSpec
return {
    build = {
        label = "Repair Drone", maxHealth = 320, maxShield = 80, shieldRegen = 4, scale = 0.008, gunship = false,
        sizeClass = "small", archetype = "mender", maxSpeed = 1.1, accel = 0.6, turnRate = 2.4,
    },
    count = function() return cfg().count end,
    job = function(drone, game)
        local friend = drone.target
        if friend then return Actions.Orbit(friend, cfg().reach * (0.5 + 0.1 * drone.slot), 5 + drone.slot, 2, "Mending") end
        return Actions.Orbit(assert(game.playerShip), 0.34 + 0.05 * drone.slot, 8 + drone.slot, 2, "Circling")
    end,
    update = function(game, drone, dt)
        if Common.now(game) >= drone.thinkAt then
            drone.thinkAt = Common.now(game) + 1
            local friend = patient(game)
            if friend ~= drone.target then
                drone.target = friend
                drone.record.pilot:clearActions(drone.record)
            end
        end
        local friend = drone.target
        local at = friend and friend:isValid() and game.npcs:positionOf(friend)
        if not friend or not at or Common.apart(drone.record.body:getPos(), at) > cfg().reach then return end
        local health, defense = friend:get(CoreComponents.Health), friend:get(ConstructComponents.Defense)
        if health and not health:isDestroyed() then
            local full = health:getMaxHealth()
            health:setCurrentHealth(math.min(full, health:getCurrentHealth() + full * cfg().hull * dt))
        end
        if defense then
            local full = defense:getMaxShield()
            defense:setCurrentShield(math.min(full, defense:getCurrentShield() + full * cfg().shield * dt))
        end
    end,
}
