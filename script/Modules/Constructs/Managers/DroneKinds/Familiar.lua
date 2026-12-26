local Actions = require("Modules.NPC.Actions")
local Common = require("Modules.Constructs.Managers.DroneKinds.Common")
local ResourceZones = require("Modules.Exploration.Managers.ResourceZones")

--- An Unbound Familiar: one armed drone. It goes for the locked enemy, or the
--- nearest, and now and then for one it likes better. It won't be out near a
--- rift.
---@return { range: number, rethink: number, whim: number, fromRift: number }
local function cfg() return Config.game.drones.familiar end

--- Whether the ship is by a rift, seen or not.
---@param game Meridian
---@return boolean
local function byRift(game)
    local here = game:shipPosition()
    if not here then return false end
    for _, zone in ipairs(ResourceZones.zones) do
        if zone.kind == "rift" and Common.apart(here, zone.position) <= zone.radius + cfg().fromRift then return true end
    end
    return false
end

--- What a Familiar goes for next. Only ever an enemy.
---@param game Meridian
---@param drone Drone
---@return Entity|nil
local function choose(game, drone)
    local c = cfg()
    if math.random() < c.whim then
        ---@type Entity[]
        local others = {}
        for _, record in ipairs(game.npcs.records) do
            if Common.isPrey(game, record, c.range) then others[#others + 1] = record.entity end
        end
        if #others > 0 then return others[math.random(#others)] end
    end
    local locked = game.target and game.npcs:recordOf(game.target)
    if locked and Common.isPrey(game, locked, c.range) then return locked.entity end
    return game.npcs:findHostile(drone.record, c.range)
end

--- A Familiar makes up its mind.
---@param game Meridian
---@param drone Drone
local function hunt(game, drone)
    local due = Common.now(game) >= drone.thinkAt
    if not due and not Common.dead(drone.target) then return end
    drone.thinkAt = Common.now(game) + (drone.target and cfg().rethink or 1)
    local target = choose(game, drone)
    if target == drone.target then return end
    drone.target = target
    drone.thinkAt = Common.now(game) + (target and cfg().rethink or 1)
    drone.record.pilot:clearActions(drone.record)
end

---@type DroneSpec
return {
    build = {
        label = "Unbound Familiar", maxHealth = 700, maxShield = 320, shieldRegen = 14, scale = 0.012,
        sizeClass = "small", archetype = "familiar", offenseTier = 3, maxSpeed = 1.0, accel = 0.46, turnRate = 1.9,
    },
    count = function() return 1 end,
    refuse = function(game)
        return byRift(game) and "The Unbound Familiar won't come out here. It doesn't say why." or nil
    end,
    job = function(drone, game)
        local ship = assert(game.playerShip)
        if drone.target then return Actions.Attack(drone.target, { entity = ship, distance = cfg().range * 1.3 }) end
        return Actions.Orbit(ship, 0.35, 9, 2, "Circling")
    end,
    update = function(game, drone)
        if byRift(game) then return "Your Unbound Familiar has come back aboard, and shut the hatch behind it." end
        hunt(game, drone)
    end,
}
