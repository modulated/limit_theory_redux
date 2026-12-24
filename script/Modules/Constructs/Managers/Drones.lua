local Actions = require("Modules.NPC.Actions")
local CombatLog = require("Modules.Constructs.Systems.CombatLog")
local CoreComponents = require("Modules.Core.Components")
local Factions = require("Modules.NPC.Factions")
local NpcSystem = require("Modules.NPC.Systems.NpcSystem")
local ResourceZones = require("Modules.Exploration.Managers.ResourceZones")
local SalvageSites = require("Modules.Exploration.Managers.SalvageSites")

--- The drones two modules fly beside the player's ship. The same command that
--- sends them out calls them back.
---
---   familiar       an Unbound Familiar: one armed drone. It goes for the
---                  locked enemy, or the nearest, and now and then for one it
---                  likes better. It won't be out near a rift.
---   carrionDrones  a small flock, with no guns. While the ship is hurt they
---                  strip the wrecks of the fight and bring back repairs. When
---                  a fight drags on and there is no wreck to be had, they feed
---                  on the enemy that is worst off.
---
--- One that is lost is built again aboard after a while, or on docking. None
--- are saved: a loaded game, or another system, has them all aboard.
---@alias DroneKind "familiar"|"carrionDrones"

---@class (exact) Drone
---@field kind DroneKind
---@field record NpcRecord
---@field slot integer its place in the flock
---@field target Entity|nil the enemy it has gone for
---@field thinkAt number when a Familiar next makes up its mind
---@field wreck SalvageHulk|nil what it is feeding on
---@field fed number seconds it has fed for
---@field laden number the share of the hull it is bringing back

---@class (exact) Drones
---@field out Drone[]
---@field readyAt table<DroneKind, number[]> when each lost one is built again
---@field fight number seconds the enemy has been close
---@field toggle fun(game: Meridian, kind: DroneKind): string|nil, string|nil
---@field recall fun(game: Meridian, kind: DroneKind|nil): integer
---@field refill fun(game: Meridian)
---@field update fun(game: Meridian, dt: number)
---@field reset fun()
local Drones = { out = {}, readyAt = { familiar = {}, carrionDrones = {} }, fight = 0 }

---@type table<DroneKind, NpcRoleStats>
local BUILD = {
    familiar = {
        label = "Unbound Familiar", maxHealth = 700, maxShield = 320, shieldRegen = 14, scale = 0.012,
        sizeClass = "small", archetype = "familiar", offenseTier = 3, maxSpeed = 1.0, accel = 0.46, turnRate = 1.9,
    },
    carrionDrones = {
        label = "Carrion Drone", maxHealth = 260, maxShield = 0, shieldRegen = 0, scale = 0.008, gunship = false,
        sizeClass = "small", archetype = "carrionDrone", maxSpeed = 1.1, accel = 0.6, turnRate = 2.4,
    },
}
local PALE = { 0.80, 0.86, 0.95 }
local RED = { 1.0, 0.4, 0.3 }

local function cfg() return Config.game.drones end

---@param game Meridian
local function now(game) return game.simTime or 0 end

---@param kind DroneKind
local function countOf(kind) return kind == "familiar" and 1 or cfg().carrion.count end

---@param a NpcPoint|Position
---@param b NpcPoint|Position
local function apart(a, b)
    local dx, dy, dz = a.x - b.x, a.y - b.y, a.z - b.z
    return math.sqrt(dx * dx + dy * dy + dz * dz)
end

--- How many of a kind are aboard and whole.
---@param game Meridian
---@param kind DroneKind
local function aboard(game, kind)
    local lost = Drones.readyAt[kind]
    for i = #lost, 1, -1 do
        -- (more than a whole wait away: it was lost in another game)
        local left = lost[i] - now(game)
        if left <= 0 or left > cfg().rebuild then table.remove(lost, i) end
    end
    return countOf(kind) - #lost
end

--- Whether the ship is by a rift, seen or not.
---@param game Meridian
local function byRift(game)
    local here = game:shipPosition()
    if not here then return false end
    for _, zone in ipairs(ResourceZones.zones) do
        if zone.kind == "rift" and apart(here, zone.position) <= zone.radius + cfg().familiar.fromRift then return true end
    end
    return false
end

---@param game Meridian
---@param record NpcRecord
---@param range number
local function isPrey(game, record, range)
    local here = game:shipPosition()
    return here ~= nil and record.body ~= nil and NpcSystem:isAlive(record)
        and Factions.isHostile(Factions.Player, record.faction) and apart(here, record.body:getPos()) <= range
end

--- What a Familiar goes for next. Only ever an enemy.
---@param game Meridian
---@param drone Drone
---@return Entity|nil
local function choose(game, drone)
    local c = cfg().familiar
    if math.random() < c.whim then
        ---@type Entity[]
        local others = {}
        for _, record in ipairs(game.npcs.records) do
            if isPrey(game, record, c.range) then others[#others + 1] = record.entity end
        end
        if #others > 0 then return others[math.random(#others)] end
    end
    local locked = game.target and game.npcs:recordOf(game.target)
    if locked and isPrey(game, locked, c.range) then return locked.entity end
    return game.npcs:findHostile(drone.record, c.range)
end

--- The nearest fresh wreck to feed on. Never what is left of a ship of the
--- player's own.
---@param game Meridian
---@return SalvageHulk|nil
local function carcass(game)
    local here = game:shipPosition()
    if not here then return nil end
    ---@type SalvageHulk|nil, number
    local best, nearest = nil, cfg().carrion.range
    for _, hulk in ipairs(SalvageSites.shipWrecks or {}) do
        local far = apart(here, hulk.pos)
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
        if isPrey(game, record, cfg().carrion.circle) then
            local health = record.entity:get(CoreComponents.Health)
            local left = health and health:getCurrentHealth() / math.max(1, health:getMaxHealth()) or 1
            if left < least then best, least = record.entity, left end
        end
    end
    return best
end

--- What a drone does (Think).
---@param drone Drone
---@param game Meridian
---@return NpcAction
local function job(drone, game)
    local ship = game.playerShip
    if not ship or not ship:isValid() then return Actions.Wait(1) end
    local target = drone.target
    if target and not NpcSystem:isAlive(target) then target, drone.target = nil, nil end
    if drone.kind == "familiar" then
        if target then return Actions.Attack(target, { entity = ship, distance = cfg().familiar.range * 1.3 }) end
        return Actions.Orbit(ship, 0.35, 9, 2, "Circling")
    end
    if drone.laden > 0 then return Actions.MoveTo(ship, cfg().carrion.reach * 0.6, "Bringing repairs") end
    if drone.wreck then
        local at = drone.wreck.pos
        if apart(drone.record.body:getPos(), at) <= cfg().carrion.reach * 0.8 then return Actions.Wait(0.5, "Feeding") end
        return Actions.MoveTo(at, cfg().carrion.reach * 0.6, "Going to a wreck")
    end
    if target then return Actions.Orbit(target, cfg().carrion.reach * 0.6, 3 + drone.slot * 0.4, 2, "Feeding") end
    return Actions.Orbit(ship, 0.30 + 0.06 * drone.slot, 7 + drone.slot, 2, "Circling")
end

--- Send a kind out, or call back the ones that are.
---@param game Meridian
---@param kind DroneKind
---@return string|nil said, string|nil problem
function Drones.toggle(game, kind)
    local name = BUILD[kind].label
    for _, drone in ipairs(Drones.out) do
        if drone.kind == kind then
            local back = Drones.recall(game, kind)
            return back == 1 and name .. " back aboard" or string.format("%d %ss back aboard", back, name)
        end
    end
    local here = game:shipPosition()
    if not here or not game.npcs then return nil, "not here" end
    if kind == "familiar" and byRift(game) then
        return nil, "The Unbound Familiar won't come out here. It doesn't say why."
    end
    local ready = aboard(game, kind)
    if ready < 1 then
        return nil, string.format("%s: building another, %.0fs", name, math.max(1, Drones.readyAt[kind][1] - now(game)))
    end
    local sent = 0
    for i = 1, ready do
        local a = i * 2.39996
        local record = game.npcs:spawn("drone", { x = here.x + math.cos(a) * 0.4, y = here.y - 0.08, z = here.z + math.sin(a) * 0.4 },
            math.random(1, 2 ^ 30), BUILD[kind])
        if record then
            record.carried = true
            ---@type Drone
            local drone = { kind = kind, record = record, slot = i, thinkAt = 0, fed = 0, laden = 0 }
            record.mind = function() return job(drone, game) end
            Drones.out[#Drones.out + 1] = drone
            sent = sent + 1
        end
    end
    if sent == 0 then return nil, "no room to launch" end
    return sent == 1 and name .. " away" or string.format("%d %ss away", sent, name)
end

--- Bring them back aboard: one kind, or all of them.
---@param game Meridian
---@param kind DroneKind|nil
---@return integer count how many came back
function Drones.recall(game, kind)
    local back = 0
    for i = #Drones.out, 1, -1 do
        local drone = Drones.out[i]
        if not kind or drone.kind == kind then
            table.remove(Drones.out, i)
            if game.npcs and NpcSystem:isAlive(drone.record) then
                game.npcs:remove(drone.record, "back aboard")
                back = back + 1
            end
        end
    end
    return back
end

--- Docked: they land, and lost ones are replaced.
---@param game Meridian
function Drones.refill(game)
    Drones.recall(game)
    Drones.readyAt = { familiar = {}, carrionDrones = {} }
end

--- A Familiar makes up its mind.
---@param game Meridian
---@param drone Drone
local function hunt(game, drone)
    local due = now(game) >= drone.thinkAt
    if not due and not (drone.target and not NpcSystem:isAlive(drone.target)) then return end
    drone.thinkAt = now(game) + (drone.target and cfg().familiar.rethink or 1)
    local target = choose(game, drone)
    if target == drone.target then return end
    drone.target = target
    drone.thinkAt = now(game) + (target and cfg().familiar.rethink or 1)
    drone.record.pilot:clearActions(drone.record)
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
    CombatLog:report(drone.record.entity, drone.record.faction, prey, taken, taken, false, nil, BUILD.carrionDrones.label)
end

--- A Carrion Drone feeds, or brings back what it took.
---@param game Meridian
---@param drone Drone
---@param hurt boolean the ship needs repairs
---@param dt number
local function scavenge(game, drone, hurt, dt)
    local c, ship = cfg().carrion, game.playerShip
    local at, here = drone.record.body:getPos(), game:shipPosition()
    if not ship or not here then return end
    if drone.laden > 0 then
        if apart(at, here) > c.reach then return end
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
    local target = hurt and not wreck and Drones.fight >= c.fightFor and weakest(game) or nil
    if wreck ~= drone.wreck or target ~= drone.target then
        drone.wreck, drone.target, drone.fed = wreck, target, 0
        drone.record.pilot:clearActions(drone.record)
    end
    local food = wreck and wreck.pos or target and game.npcs:positionOf(target)
    if not food or apart(at, food) > c.reach then return end
    local before = drone.fed
    drone.fed = before + dt
    if target and math.floor(drone.fed) > math.floor(before) then bite(drone, target, c.bite) end
    if drone.fed < c.feed then return end
    if wreck then SalvageSites:strip(game, wreck, 1) end
    drone.laden, drone.fed, drone.wreck, drone.target = wreck and c.repair or c.repairLiving, 0, nil, nil
    drone.record.pilot:clearActions(drone.record)
end

--- Each frame.
---@param game Meridian
---@param dt number
function Drones.update(game, dt)
    if #Drones.out == 0 then
        Drones.fight = 0
        return
    end
    local ship = game.playerShip
    if game.playerDead or not ship or not ship:isValid() or not game.npcs then
        Drones.recall(game)
        return
    end
    local player = game.npcs.player
    local close = player and game.npcs:findHostile(player, cfg().carrion.circle)
    -- (it counts back down as slowly as it ran up: a lull is not an end)
    Drones.fight = math.max(0, math.min(cfg().carrion.fightFor, Drones.fight + (close and dt or -dt)))
    local health = ship:get(CoreComponents.Health)
    local hurt = health ~= nil and health:getCurrentHealth() < health:getMaxHealth() * 0.98
    local shy = byRift(game)
    for i = #Drones.out, 1, -1 do
        local drone = Drones.out[i]
        local record = drone.record
        if NpcSystem:isDead(record) then
            table.remove(Drones.out, i)
            table.insert(Drones.readyAt[drone.kind], now(game) + cfg().rebuild)
            game:logMessage(record.label .. " was destroyed. Another is being built aboard.", RED)
        elseif NpcSystem:isRemoved(record) then
            table.remove(Drones.out, i)
        elseif drone.kind == "familiar" and shy then
            table.remove(Drones.out, i)
            game.npcs:remove(record, "back aboard")
            game:logMessage("Your Unbound Familiar has come back aboard, and shut the hatch behind it.", PALE)
        elseif drone.kind == "familiar" then
            hunt(game, drone)
        else
            scavenge(game, drone, hurt, dt)
        end
    end
end

--- Another system, or another game: any that were out are aboard.
function Drones.reset() Drones.out, Drones.fight = {}, 0 end

return Drones
