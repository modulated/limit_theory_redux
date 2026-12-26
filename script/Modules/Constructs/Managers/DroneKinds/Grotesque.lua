local Actions = require("Modules.NPC.Actions")
local Common = require("Modules.Constructs.Managers.DroneKinds.Common")
local Escort = require("Modules.NPC.Jobs.Escort")

--- Grotesques: a pair that sit beside the ship and shoot down the missiles
--- flown at it and its friends (ProjectileSystem, as the Gargoyle does). They
--- leave their places only for something as small as they are. With one gone
--- the other comes home, and both are built again.
---@return { range: number }
local function cfg() return Config.game.drones.grotesque end

--- The nearest small thing of the enemy's: a drone, or a Mote.
---@param game Meridian
---@return Entity|nil
local function pest(game)
    ---@type Entity|nil, number
    local best, nearest = nil, math.huge
    local here = game:shipPosition()
    for _, record in ipairs(game.npcs.records) do
        if (record.role == "motes" or record.role == "drone") and here and Common.isPrey(game, record, cfg().range) then
            local far = Common.apart(here, record.body:getPos())
            if far < nearest then best, nearest = record.entity, far end
        end
    end
    return best
end

---@type DroneSpec
return {
    build = {
        label = "Grotesque", maxHealth = 420, maxShield = 160, shieldRegen = 8, scale = 0.010,
        sizeClass = "small", archetype = "grotesque", offenseTier = 1, maxSpeed = 1.2, accel = 0.7, turnRate = 2.2,
    },
    count = function() return 2 end,
    launched = function(drone)
        local battery = drone.record.battery
        if battery then battery.standsWatch = true end
    end,
    job = function(drone, game)
        if drone.target then
            return Actions.Attack(drone.target, { entity = assert(game.playerShip), distance = cfg().range * 1.3 })
        end
        local side = drone.slot % 2 == 1 and -1 or 1
        return Escort(assert(game.npcs.player), { x = 0.30 * side, y = 0.10, z = 0 }, "Sitting still")
    end,
    update = function(game, drone)
        if Common.now(game) < drone.thinkAt and not Common.dead(drone.target) then return end
        drone.thinkAt = Common.now(game) + 1
        local target = pest(game)
        if target == drone.target then return end
        drone.target = target
        drone.record.pilot:clearActions(drone.record)
    end,
    lost = function() return "The other Grotesque has come back aboard. They are built in pairs." end,
}
