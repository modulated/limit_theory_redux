--[[----------------------------------------------------------------------------
  test-drones: the drones that modules fly beside the player's ship
  (Modules/Constructs/Managers/Drones.lua).

  Usage:
      luajit tools/tests/test-drones.lua
----------------------------------------------------------------------------]]

---@type string
local repoRoot = (function()
    local thisFile = debug.getinfo(1, "S").source:gsub("^@", "")
    return thisFile:match("^(.*)[/\\]tools[/\\]tests[/\\]test%-drones%.lua$") or "."
end)()

package.path = table.concat({
    repoRoot .. "/tools/?.lua",
    repoRoot .. "/script/?.lua",
    repoRoot .. "/script/?/__init__.lua",
    package.path,
}, ";")

local HeadlessCombat = require("lib.headless-combat")
local env = HeadlessCombat.setup({ repoRoot = repoRoot, quietWarn = true })

local HeadlessEnv = require("lib.headless_env")
-- Light stubs, so NpcSystem runs headless
HeadlessEnv.setPreload("Modules.Constructs.Managers.ArmedShipBuilder", function() return { destroy = function() end } end)
HeadlessEnv.setPreload("Modules.CelestialObjects.Managers.Planets", function() return { update = function() end } end)

local CoreComponents = require("Modules.Core.Components")
local AbilitySystem = require("Modules.Constructs.Systems.AbilitySystem")
local Factions = require("Modules.NPC.Factions")
local NpcComponents = require("Modules.NPC.Components")
local NpcSystem = require("Modules.NPC.Systems.NpcSystem")

local Drones = require("Modules.Constructs.Managers.Drones")
local SalvageSites = require("Modules.Exploration.Managers.SalvageSites")
local ResourceZones = require("Modules.Exploration.Managers.ResourceZones")

local passed, failed = 0, 0
---@param cond boolean
---@param msg string
local function check(cond, msg)
    if cond then
        passed = passed + 1
        print("  PASS  " .. msg)
    else
        failed = failed + 1
        io.stderr:write("  FAIL  " .. msg .. "\n")
    end
end

---@class (exact) DronesMockHandle : ConstructHandle
---@field __index? DronesMockHandle
local DronesMockHandleMT = {}
DronesMockHandleMT.__index = DronesMockHandleMT

---@class (exact) DronesMockLabel : WorldLabel
---@field __index? DronesMockLabel
local DronesMockLabelMT = {}
DronesMockLabelMT.__index = DronesMockLabelMT

---@class (exact) DronesMockZone : ResourceZone
---@field __index? DronesMockZone
local DronesMockZoneMT = {}
DronesMockZoneMT.__index = DronesMockZoneMT

---@class (exact) DronesMockHulk : SalvageHulk
---@field __index? DronesMockHulk
local DronesMockHulkMT = {}
DronesMockHulkMT.__index = DronesMockHulkMT

---@class (exact) DronesMockPlayerDeath : MeridianPlayerDeath
---@field __index? DronesMockPlayerDeath
local DronesMockPlayerDeathMT = {}
DronesMockPlayerDeathMT.__index = DronesMockPlayerDeathMT

--- A game around `ship`, with an NPC system in it.
---@param ship Entity
---@return Meridian meridian, NpcSystem npcs
local function gameWith(ship)
    AbilitySystem:reset()
    local game = env.makeMockGame({ playerShip = ship, seed = 11, simTime = 100 })
    local npcs = NpcSystem(game)
    npcs:setPlayer(ship)
    game.npcs = npcs
    HeadlessEnv.setGlobal("Meridian", game)
    return game, npcs
end

--- An NPC among them, `x` game units off.
---@param npcs NpcSystem
---@param x number
---@param role string
---@param faction string
---@return NpcRecord
local function npcAt(npcs, x, role, faction)
    local ship = env.makeMockShip({ name = role, pos = { x = x, y = 0, z = 0 }, health = 100, shield = 100, team = faction })
    local handle = setmetatable({ entity = ship }, DronesMockHandleMT)
    local label = setmetatable({ entity = ship, label = role }, DronesMockLabelMT)
    ---@type NpcRecord
    local record = {
        faction = faction,
        role = role,
        toughness = 200,
        handle = handle,
        entity = ship,
        body = assert(ship:get(env.PhysicsComponents.RigidBody)):getRigidBody(),
        pilot = NpcComponents.Pilot(role, Config.game.npc.roles[role]),
        cargo = { count = 0, capacity = 20 },
        label = role,
        labelEntry = label,
    }
    npcs.records[#npcs.records + 1] = record
    npcs.byEntity[ship] = record
    return record
end

local c = Config.game.drones
local FAMILIAR = { displayName = "Unbound Familiar", ability = { key = "familiar", cooldown = 0 } }
local CARRION = { displayName = "Carrion Drones", ability = { key = "carrionDrones", cooldown = 0 } }

local ship = env.makeMockShip({ name = "Wraith", hullClass = "M", moduleSlots = 6, health = 1000, shield = 1000,
    shieldRegen = 10, armor = 0, pos = { x = 0, y = 0, z = 0 } })
local game, npcs = gameWith(ship)
local health = assert(ship:get(CoreComponents.Health))
local class = "M"
game.playerHullClass = function() return class end
---@type string[]
local said = {}
---@param text string
game.logMessage = function(_, text) said[#said + 1] = text end
---@param self NpcSystem
---@param role string
---@param at NpcPoint|Position
---@return NpcRecord|nil
npcs.spawn = function(self, role, at) return npcAt(self, at.x, role, Factions.Player) end
---@param gone NpcRecord
npcs.remove = function(self, gone)
    gone.removed = true
    for i, r in ipairs(self.records) do
        if r == gone then table.remove(self.records, i) break end
    end
end

-- The enemy nearest to whoever asks
---@type Entity|nil
local nearest
npcs.findHostile = function() return nearest end

--- Move a ship.
---@param record NpcRecord
---@param x number
local function put(record, x) record.body:setPos(Position(x, 0, 0)) end

---@param key string
---@param fitting AbilityFittingLike
---@return boolean, string|nil
local function use(key, fitting) return AbilitySystem:trigger(ship, key, game, fitting) end

--- What a drone would do now.
---@param drone Drone
---@return string
local function doing(drone) return assert(drone.record.mind)(drone.record, npcs):getName() end

print("1. Unbound Familiar")
check(use("familiar", FAMILIAR) and #Drones.out == 1, "it goes out")
local familiar = Drones.out[1]
check(familiar.record.carried == true, "as one of the ship's own")
check(doing(familiar) == "Circling", "with nobody to fight it stays by the ship")
local near = npcAt(npcs, 2, "pirate", Factions.Rift)
local far = npcAt(npcs, 4, "pirate", Factions.Rift)
local neutral = npcAt(npcs, 1, "trader", "trader")
nearest = near.entity
local whim = c.familiar.whim
rawset(c.familiar, "whim", 0)
Drones.update(game, 0.1)
check(familiar.target == near.entity, "it goes for the nearest enemy")
game.target = far.entity
game.simTime = game.simTime + c.familiar.rethink + 1
Drones.update(game, 0.1)
check(familiar.target == far.entity, "or the one that is locked")
rawset(c.familiar, "whim", 1)
---@type table<Entity, integer>
local picked = {}
for _ = 1, 60 do
    game.simTime = game.simTime + c.familiar.rethink + 1
    Drones.update(game, 0.1)
    local target = assert(familiar.target)
    picked[target] = (picked[target] or 0) + 1
end
check((picked[near.entity] or 0) > 0 and (picked[far.entity] or 0) > 0, "left to itself it picks its own")
check(picked[neutral.entity] == nil, "but never one that is no enemy")
rawset(c.familiar, "whim", whim)
familiar.record.dead = true
Drones.update(game, 0.1)
check(#Drones.out == 0 and said[#said]:find("destroyed", 1, true) ~= nil, "it can be shot down")
local ok, why = use("familiar", FAMILIAR)
check(not ok and tostring(why):find("building another", 1, true) ~= nil, "and takes a while to build again")
game.simTime = game.simTime + c.rebuild + 1
check(use("familiar", FAMILIAR) and #Drones.out == 1, "after which it flies again")
check(use("familiar", FAMILIAR) and #Drones.out == 0, "the same command calls it back")

local zones = ResourceZones.zones
local rift = setmetatable({ kind = "rift", position = { x = 5, y = 0, z = 0 }, radius = 4, remaining = 10 }, DronesMockZoneMT)
use("familiar", FAMILIAR)
ResourceZones.zones = { rift }
Drones.update(game, 0.1)
check(#Drones.out == 0, "it comes home by a rift")
check(not use("familiar", FAMILIAR), "and won't go out by one")
ResourceZones.zones = zones

print("2. Carrion Drones")
npcs.records, npcs.byEntity = {}, {}
nearest = nil
Drones.reset()
check(use("carrionDrones", CARRION) and #Drones.out == c.carrion.count, "a flock goes out")
local hulkShip = env.makeMockShip({ name = "Wreck", pos = { x = 3, y = 0, z = 0 }, health = 1, shield = 0 })
local wreck = setmetatable({ entity = hulkShip, pos = { x = 3, y = 0, z = 0 }, charges = 3, maxCharges = 3, scale = 0.03 }, DronesMockHulkMT)
SalvageSites.shipWrecks = { wreck }
SalvageSites.vanish = function() end
game.releaseTarget = function() end
Drones.update(game, 0.1)
check(Drones.out[1].wreck == nil and wreck.charges == 3, "they leave a wreck alone while the ship is whole")
health:setCurrentHealth(500)
Drones.update(game, 0.1)
local one = Drones.out[1]
check(one.wreck == wreck and doing(one) == "Going to a wreck", "and go to it once it is hurt")
put(one.record, 3)
check(doing(one) == "Feeding", "there they feed")
for _ = 1, 5 do Drones.update(game, c.carrion.feed / 4) end
check(wreck.charges == 2 and one.laden == c.carrion.repair, "a load at a time")
check(doing(one) == "Bringing repairs" and health:getCurrentHealth() == 500, "nothing is mended until it is back")
put(one.record, 0)
Drones.update(game, 0.1)
check(math.abs(health:getCurrentHealth() - (500 + 1000 * c.carrion.repair)) < 1e-6 and one.laden == 0, "and then the hull is")
wreck.playerDrops = {}
Drones.update(game, 0.1)
check(one.wreck == nil, "never the wreck of a ship of the player's own")

local strong, weak = npcAt(npcs, 1, "pirate", Factions.Rift), npcAt(npcs, 2, "pirate", Factions.Rift)
local weakHealth = assert(weak.entity:get(CoreComponents.Health))
weakHealth:setCurrentHealth(40)
nearest = strong.entity
Drones.update(game, 1)
check(one.target == nil, "a fight that has only begun they stay out of")
for _ = 1, c.carrion.fightFor do Drones.update(game, 1) end
check(one.target == weak.entity, "one that goes on draws them to the weakest enemy")
for _, drone in ipairs(Drones.out) do put(drone.record, 2) end
for _ = 1, c.carrion.feed do Drones.update(game, 1) end
check(weakHealth:getCurrentHealth() >= 1 and weakHealth:getCurrentHealth() < 40, "which they bite, and never finish off")
check(one.laden == c.carrion.repairLiving, "and take a little home from")
game.playerDead = setmetatable({}, DronesMockPlayerDeathMT)
Drones.update(game, 0.1)
check(#Drones.out == 0, "with the ship gone they are gone")

game.playerDead = nil
npcs.records, npcs.byEntity = {}, {}
SalvageSites.shipWrecks = {}
nearest = nil
---@param key string
---@param name string
---@return AbilityFittingLike
local function module(key, name) return { displayName = name, ability = { key = key, cooldown = 0 } } end

print("3. How many at once")
check(c.control.S < c.control.M and c.control.M < c.control.L and c.control.L < c.control.C, "a larger ship flies more")
class = "S"
use("carrionDrones", CARRION)
check(#Drones.out == c.control.S, "a small ship flies only as many as it can")
local flew, full = use("familiar", FAMILIAR)
check(not flew and tostring(full):find("at once", 1, true) ~= nil, "and no more of another kind on top")
Drones.recall(game)
check(use("familiar", FAMILIAR), "until it has called some back")
Drones.recall(game)
class = "C"

print("4. Grotesques")
local GROTESQUES = module("grotesques", "Grotesques")
use("grotesques", GROTESQUES)
check(#Drones.out == 2 and doing(Drones.out[1]) == "Sitting still", "a pair sits by the ship")
local bigger = npcAt(npcs, 1, "pirate", Factions.Rift)
game.simTime = game.simTime + 2
Drones.update(game, 0.1)
check(Drones.out[1].target == nil, "they leave a ship alone")
local mote = npcAt(npcs, 1, "motes", Factions.Rift)
game.simTime = game.simTime + 2
Drones.update(game, 0.1)
check(Drones.out[1].target == mote.entity, "and go for anything as small as they are")
npcs:remove(bigger)
npcs:remove(mote)
Drones.out[1].record.dead = true
Drones.update(game, 0.1)
check(#Drones.out == 0 and said[#said]:find("built in pairs", 1, true) ~= nil, "with one lost the other comes home")

print("5. A Hollow Choir")
local CHOIR = module("choir", "Hollow Choir")
local chance, missiles = c.choir.chance, c.choir.missiles
rawset(c.choir, "chance", 1)
rawset(c.choir, "missiles", 1)
local Actions = require("Modules.NPC.Actions")
local ProjectileSystem = require("Modules.Constructs.Systems.ProjectileSystem")
local raider = npcAt(npcs, 2, "pirate", "pirate")
local thing = npcAt(npcs, 2, "gaunt", Factions.Rift)
raider.pilot:pushAction(Actions.Attack(ship))
thing.pilot:pushAction(Actions.Attack(ship))
use("choir", CHOIR)
check(#Drones.out == c.choir.count, "it goes out")
Drones.update(game, 0.1)
check(not npcs:isAttacking(raider, ship) and npcs:isFighting(raider), "an enemy turns on one of the singers")
check(npcs:isAttacking(thing, ship), "what comes out of a rift isn't fooled")
local astray = assert(ProjectileSystem.astray)
local other = astray(ship)
check(other ~= nil and other ~= ship, "a missile flown at the ship goes for one too")
check(astray(raider.entity) == nil, "and one flown at anybody else doesn't")
use("choir", CHOIR)
check(ProjectileSystem.astray == nil, "called back, they fool nobody")
rawset(c.choir, "chance", chance)
rawset(c.choir, "missiles", missiles)
npcs:remove(raider)
npcs:remove(thing)

print("6. Repair drones")
local MENDERS = module("repairDrone", "Repair Transfer Drone Bay")
health:setCurrentHealth(500)
use("repairDrone", MENDERS)
Drones.update(game, 0.1)
check(doing(Drones.out[1]) == "Mending" and Drones.out[1].target == ship, "they go to the ship when it is hurt")
for _, drone in ipairs(Drones.out) do put(drone.record, c.repairDrone.reach * 2) end
health:setCurrentHealth(500)
Drones.update(game, 1)
check(health:getCurrentHealth() == 500, "and mend nothing from afar")
for _, drone in ipairs(Drones.out) do put(drone.record, 0.1) end
Drones.update(game, 1)
check(math.abs(health:getCurrentHealth() - (500 + 1000 * c.repairDrone.hull * c.repairDrone.count)) < 1e-6, "by it, each mends some every second")
health:setCurrentHealth(1000)
local friend = npcAt(npcs, 1, "trader", Factions.Player)
assert(friend.entity:get(CoreComponents.Health)):setCurrentHealth(30)
game.simTime = game.simTime + 2
Drones.update(game, 0.1)
check(Drones.out[1].target == friend.entity, "with the ship whole they go to a friend")
Drones.recall(game)

print(string.format("test-drones: %d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
