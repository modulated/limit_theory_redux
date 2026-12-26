local Actions = require("Modules.NPC.Actions")
local Common = require("Modules.Constructs.Managers.DroneKinds.Common")
local Factions = require("Modules.NPC.Factions")
local ProjectileSystem = require("Modules.Constructs.Systems.ProjectileSystem")

--- A Hollow Choir: drones that sing the ship's own signal. Enemies shooting
--- at the ship turn on one of them, and missiles meant for it fly at them.
--- What comes out of a rift isn't fooled.
---@return { count: integer, range: number, every: number, chance: number, missiles: number, radius: number }
local function cfg() return Config.game.drones.choir end

---@type Entity[]
local singers = {}

--- Where a missile flown at `target` goes instead.
---@param target Entity
---@return Entity|nil
local function astray(target)
    if #singers == 0 or not Meridian or target ~= Meridian.playerShip or math.random() >= cfg().missiles then return nil end
    local singer = singers[math.random(#singers)]
    return not Common.dead(singer) and singer or nil
end

local lookAt = 0

---@type DroneSpec
return {
    build = {
        label = "Hollow Chorister", maxHealth = 240, maxShield = 0, shieldRegen = 0, scale = 0.007, gunship = false,
        sizeClass = "small", archetype = "chorister", maxSpeed = 1.1, accel = 0.6, turnRate = 2.4,
    },
    count = function() return cfg().count end,
    job = function(drone, game)
        return Actions.Orbit(assert(game.playerShip), cfg().radius * (0.8 + 0.2 * drone.slot), 10 + 2 * drone.slot, 4, "Singing")
    end,
    step = function(game)
        for i = #singers, 1, -1 do singers[i] = nil end
        for _, drone in ipairs(require("Modules.Constructs.Managers.Drones").out) do
            if drone.kind == "choir" and not Common.dead(drone.record.entity) then singers[#singers + 1] = drone.record.entity end
        end
        ProjectileSystem.astray = astray
        if Common.now(game) < lookAt or #singers == 0 then return end
        lookAt = Common.now(game) + cfg().every
        local ship = assert(game.playerShip)
        for _, record in ipairs(game.npcs.records) do
            if record.faction ~= Factions.Rift and not record.mind and Common.isPrey(game, record, cfg().range)
                and game.npcs:isAttacking(record, ship) and math.random() < cfg().chance
            then
                record.pilot:clearActions(record)
                record.pilot:pushAction(Actions.Attack(singers[math.random(#singers)]))
            end
        end
    end,
    update = function() return nil end,
    stop = function()
        singers, lookAt = {}, 0
        ProjectileSystem.astray = nil
    end,
}
