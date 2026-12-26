local Actions = require("Modules.NPC.Actions")
local CombatLog = require("Modules.Constructs.Systems.CombatLog")
local Common = require("Modules.Constructs.Managers.DroneKinds.Common")
local CoreComponents = require("Modules.Core.Components")
local SalvageSites = require("Modules.Exploration.Managers.SalvageSites")

--- Carrion Drones: a small flock, with no guns. While the ship is hurt they
--- strip the wrecks of the fight and bring back repairs. When a fight drags on
--- and there is no wreck to be had, they feed on the enemy that is worst off.
---@return { count: integer, range: number, reach: number, feed: number, repair: number, fightFor: number, circle: number, bite: number, repairLiving: number }
local function cfg() return Config.game.drones.carrion end

local fight = 0      -- seconds the enemy has been close
local hurt = false   -- the ship needs repairs

--- The nearest fresh wreck to feed on. Never what is left of a ship of the
--- player's own.
---@param game Meridian
---@return SalvageHulk|nil
local function carcass(game)
    local here = game:shipPosition()
    if not here then return nil end
    ---@type SalvageHulk|nil, number
    local best, nearest = nil, cfg().range
    for _, hulk in ipairs(SalvageSites.shipWrecks or {}) do
        local far = Common.apart(here, hulk.pos)
        if hulk.charges > 0 and not hulk.playerDrops and hulk.entity and hulk.entity:isValid() and far <= nearest then
            best, nearest = hulk, far
        end
    end
    return best
end

--- The enemy with the least hull left, close by.
---@param game Meridian
---@return Entity|nil
local function weakest(game)
    ---@type Entity|nil, number
    local best, least = nil, math.huge
    for _, record in ipairs(game.npcs.records) do
        if Common.isPrey(game, record, cfg().circle) then
            local health = record.entity:get(CoreComponents.Health)
            local left = health and health:getCurrentHealth() / math.max(1, health:getMaxHealth()) or 1
            if left < least then best, least = record.entity, left end
        end
    end
    return best
end

--- One bite of a living ship: past its shield, and never the last of it.
---@param drone Drone
---@param prey Entity
---@param amount number
local function bite(drone, prey, amount)
    local health = prey:get(CoreComponents.Health)
    if not health or health:isDestroyed() then return end
    local before = health:getCurrentHealth()
    local taken = math.max(0, math.min(before - 1, amount))
    health:setCurrentHealth(before - taken)
    CombatLog:report(drone.record.entity, drone.record.faction, prey, taken, taken, false, nil, "Carrion Drone")
end

--- A Carrion Drone feeds, or brings back what it took.
---@param game Meridian
---@param drone Drone
---@param dt number
local function scavenge(game, drone, dt)
    local c, ship = cfg(), game.playerShip
    local at, here = drone.record.body:getPos(), game:shipPosition()
    if not ship or not here then return end
    if drone.laden > 0 then
        if Common.apart(at, here) > c.reach then return end
        local health = ship:get(CoreComponents.Health)
        if health and not health:isDestroyed() then
            health:setCurrentHealth(math.min(health:getMaxHealth(), health:getCurrentHealth() + health:getMaxHealth() * drone.laden))
        end
        drone.laden = 0
        drone.record.pilot:clearActions(drone.record)
        return
    end
    -- What there is to feed on: a wreck before anything living
    local wreck = hurt and carcass(game) or nil
    local target = hurt and not wreck and fight >= c.fightFor and weakest(game) or nil
    if wreck ~= drone.wreck or target ~= drone.target then
        drone.wreck, drone.target, drone.fed = wreck, target, 0
        drone.record.pilot:clearActions(drone.record)
    end
    local food = wreck and wreck.pos or target and game.npcs:positionOf(target)
    if not food or Common.apart(at, food) > c.reach then return end
    local before = drone.fed
    drone.fed = before + dt
    if target and math.floor(drone.fed) > math.floor(before) then bite(drone, target, c.bite) end
    if drone.fed < c.feed then return end
    if wreck then SalvageSites:strip(game, wreck, 1) end
    drone.laden, drone.fed, drone.wreck, drone.target = wreck and c.repair or c.repairLiving, 0, nil, nil
    drone.record.pilot:clearActions(drone.record)
end

---@type DroneSpec
return {
    build = {
        label = "Carrion Drone", maxHealth = 260, maxShield = 0, shieldRegen = 0, scale = 0.008, gunship = false,
        sizeClass = "small", archetype = "carrionDrone", maxSpeed = 1.1, accel = 0.6, turnRate = 2.4,
    },
    count = function() return cfg().count end,
    job = function(drone, game)
        local ship, reach = assert(game.playerShip), cfg().reach
        if drone.laden > 0 then return Actions.MoveTo(ship, reach * 0.6, "Bringing repairs") end
        if drone.wreck then
            local at = drone.wreck.pos
            if Common.apart(drone.record.body:getPos(), at) <= reach * 0.8 then return Actions.Wait(0.5, "Feeding") end
            return Actions.MoveTo(at, reach * 0.6, "Going to a wreck")
        end
        if drone.target then return Actions.Orbit(drone.target, reach * 0.6, 3 + drone.slot * 0.4, 2, "Feeding") end
        return Actions.Orbit(ship, 0.30 + 0.06 * drone.slot, 7 + drone.slot, 2, "Circling")
    end,
    step = function(game, dt)
        local player = game.npcs.player
        local close = player and game.npcs:findHostile(player, cfg().circle)
        -- (it counts back down as slowly as it ran up: a lull is not an end)
        fight = math.max(0, math.min(cfg().fightFor, fight + (close and dt or -dt)))
        local health = game.playerShip and game.playerShip:get(CoreComponents.Health)
        hurt = health ~= nil and health:getCurrentHealth() < health:getMaxHealth() * 0.98
    end,
    update = function(game, drone, dt) scavenge(game, drone, dt) end,
    stop = function() fight = 0 end,
}
