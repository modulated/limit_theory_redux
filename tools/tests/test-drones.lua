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

HeadlessEnv.setPreload("Modules.Navigation.Systems.SystemOverview", function() return { selected = nil } end)
-- (no beams to draw here, only whether one is lit)
local lit = 0
HeadlessEnv.setPreload("Modules.Constructs.Systems.MiningBeam", function()
    return { new = function()
        local on = false
        return {
            start = function() if not on then on, lit = true, lit + 1 end end,
            update = function() end,
            stop = function() if on then on, lit = false, lit - 1 end end,
        }
    end }
end)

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

---@class (exact) DronesMockAsteroid : SpawnedAsteroidEntry
---@field __index? DronesMockAsteroid
local DronesMockAsteroidMT = {}
DronesMockAsteroidMT.__index = DronesMockAsteroidMT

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
---@return string
game.playerHullClass = function() return class end
---@type string[]
local said = {}
---@param text string
game.logMessage = function(_, text) said[#said + 1] = text end
---@param self NpcSystem
---@param role string
---@param at NpcPoint|Position
---@param _seed integer
---@param stats NpcRoleStats|nil
---@return NpcRecord|nil
npcs.spawn = function(self, role, at, _seed, stats)
    local record = npcAt(self, at.x, role, role == "lostDrone" and Factions.Rift or Factions.Player)
    record.label = stats and stats.label or role
    return record
end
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
---@return Entity|nil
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
local MENDERS = module("repairDrone", "Almoner's Drones")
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

print("7. Racks")
npcs.records, npcs.byEntity = {}, {}
health:setCurrentHealth(1000)
local PlayerCargo = require("Modules.Economy.Managers.PlayerCargo")
local ConstructComponents = require("Modules.Constructs.Components")
local loadout = assert(ship:get(ConstructComponents.Loadout))
---@type table<string, { fitting: AbilityFittingLike }[]>
local fitted = { rows = {} }
rawset(loadout, "listAbilities", function() return fitted.rows end)
---@param key string
---@param name string
---@param n integer
---@return AbilityFittingLike
local function rack(key, name, n) return { displayName = name, ability = { key = key, cooldown = 0, magnitude = n } } end
local PICKERS, HIVE = rack("pickers", "Pickers", 2), rack("pickers", "Picker Hive", 6)
fitted.rows = { { fitting = PICKERS } }
use("pickers", PICKERS)
check(#Drones.out == 2, "a rack holds two")
Drones.recall(game)
fitted.rows = { { fitting = PICKERS }, { fitting = HIVE } }
use("pickers", HIVE)
check(#Drones.out == 8, "a hive six more, and they fly together")
Drones.recall(game)

print("8. Pickers")
local AsteroidFieldSystem = require("Modules.CelestialObjects.Systems.AsteroidFieldSystem")
local h = c.harvest
---@param x number
---@return SpawnedAsteroidEntry
local function rockAt(x)
    local entity = env.makeMockShip({ name = "Rock", pos = { x = x, y = 0, z = 0 }, health = 1, shield = 0 })
    return setmetatable({ entity = entity, field = entity, asteroid = { scale = 0.1 }, pos = Position(x, 0, 0), scale = 0.1 }, DronesMockAsteroidMT)
end
local nearRock, farRock = rockAt(1), rockAt(2)
---@type SpawnedAsteroidEntry[]
local rocks = { farRock, nearRock, rockAt(h.range + 5) }
---@return SpawnedAsteroidEntry[]
AsteroidFieldSystem.getSpawnedEntities = function() return rocks end
local ORE = 1
---@type table<Entity, MiningRock>
local tracked = {}
---@param field Entity
---@return MiningRock
npcs.mining.trackAsteroid = function(_, field)
    ---@type MiningRock
    local rock = tracked[field]
        or { itemId = ORE, item = "Ore", yield = 5, yieldMax = 5, position = { x = 0, y = 0, z = 0 }, radius = 0.1, field = field }
    tracked[field] = rock
    return rock
end
---@return number
game.rockRadius = function() return 0.1 end
---@return number
game.fitStat = function() return 1 end
local cut = 0
---@param info MineableRockInfo
---@param units integer
---@return integer
game.takeOre = function(_, info, units)
    local got = math.min(units, info.rock.yield)
    info.rock.yield = info.rock.yield - got
    cut = cut + got
    return got
end
local room = 100
rawset(PlayerCargo:get(), "getRoomFor", function() return room end)
--- Some seconds go by.
---@param seconds number
local function pass(seconds)
    game.simTime = game.simTime + seconds
    Drones.update(game, seconds)
end
--- Put every drone where it works.
local function toWork()
    for _, drone in ipairs(Drones.out) do
        local dig = assert(drone.dig)
        drone.record.body:setPos(Position(dig.at.x - dig.stand, dig.at.y, dig.at.z))
    end
end
fitted.rows = { { fitting = PICKERS } }
use("pickers", PICKERS)
pass(0.1)
check(assert(Drones.out[1].dig).entity == nearRock.entity and assert(Drones.out[2].dig).entity == farRock.entity,
    "each goes to a rock of its own, the nearest first")
check(doing(Drones.out[1]) == "Going to work", "and flies there")
game.rockTarget = { entity = farRock.entity, rock = assert(tracked[farRock.entity]) }
Drones.recall(game)
use("pickers", PICKERS)
pass(0.1)
check(assert(Drones.out[1].dig).entity == farRock.entity and assert(Drones.out[2].dig).entity == farRock.entity, "a targeted rock comes first for all")
pass(60)
check(Drones.out[1].laden == 0, "from afar they cut nothing")
rawset(h, "reach", 1)
toWork()
local plainStat = loadout.getStat
rawset(loadout, "getStat",
    ---@param _ LoadoutComponent
    ---@param stat string
    ---@param fallback number
    ---@return number
    function(_, stat, fallback) return stat == "rockRate" and 2 or fallback end
)
pass(1)
check(Drones.out[1].fed == 2, "a rig that speeds up rock mining speeds up their work")
rawset(loadout, "getStat", plainStat)
check(lit == 2, "each cuts with a beam")
pass(120)
check(lit == 0 and Drones.out[1].laden == 1 and cut == 0, "by it they fill up, and nothing is aboard yet")
check(doing(Drones.out[1]) == "Bringing a load", "they fly it home")
for _, drone in ipairs(Drones.out) do put(drone.record, 0.1) end
pass(0.1)
check(cut == 5 and Drones.out[1].laden == 0, "and it goes into the hold, as much as the rock had")
pass(2)
check(Drones.out[1].dig == nil or assert(Drones.out[1].dig).entity == nearRock.entity, "a spent rock is left for the next")
toWork()
pass(120)
local back = Drones.toggle(game, "pickers")
check(cut == 10 and tostring(back):find("10 brought in", 1, true) ~= nil, "called back, they bring what they carry and say how much it was")
tracked = {}
room = 0
use("pickers", PICKERS)
pass(0.1)
toWork()
pass(0.1)
check(#Drones.out == 0 and said[#said]:find("hold is full", 1, true) ~= nil, "with the hold full they come home")
room = 100
rocks = {}

print("9. Gravediggers")
local DIGGERS = rack("gravediggers", "Gravediggers", 2)
fitted.rows = { { fitting = DIGGERS } }
local graveShip = env.makeMockShip({ name = "Wreck", pos = { x = 1, y = 0, z = 0 }, health = 1, shield = 0 })
local grave = setmetatable({ entity = graveShip, charges = 3, scale = 0.04, pos = { x = 1, y = 0, z = 0 } }, DronesMockHulkMT)
SalvageSites.shipWrecks = { grave }
SalvageSites.sites = {}
---@param dug SalvageHulk
---@param units integer
---@return boolean
SalvageSites.salvageCycle = function(_, _, dug, units)
    dug.charges = math.max(0, dug.charges - units)
    return true
end
use("gravediggers", DIGGERS)
pass(0.1)
toWork()
pass(120)
check(grave.charges == 3, "what they dig up is still on its way")
for _, drone in ipairs(Drones.out) do put(drone.record, 0.1) end
pass(0.1)
check(grave.charges == 1, "each load is one of the wreck's")
local oldCap = PlayerCargo:get():getCapacity()
PlayerCargo:get():setCapacity(0)
pass(0.1)
toWork()
pass(0.1)
check(#Drones.out == 0 and grave.charges == 1 and said[#said]:find("hold is full", 1, true) ~= nil,
    "with the hold full they come home without stripping the wreck")
PlayerCargo:get():setCapacity(oldCap)
use("gravediggers", DIGGERS)
pass(0.1)
toWork()
pass(120)
PlayerCargo:get():setCapacity(0)
for _, drone in ipairs(Drones.out) do put(drone.record, 0.1) end
pass(0.1)
check(#Drones.out == 0 and grave.charges == 1 and said[#said]:find("hold is full", 1, true) ~= nil,
    "a returning load with a full hold comes home without stripping the wreck")
PlayerCargo:get():setCapacity(oldCap)
SalvageSites.shipWrecks = {}
Drones.recall(game)

print("10. Gleaners")
local GLEANERS = rack("gleaners", "Gleaners", 2)
fitted.rows = { { fitting = GLEANERS } }
---@param kind ZoneKind
---@return ResourceZone
local function zoneOf(kind)
    return setmetatable({ key = kind, kind = kind, position = { x = 6, y = 0, z = 0 }, radius = 4, coreRadius = 1, remaining = 20, discovered = true,
        primaryItem = "Hydrogen" }, DronesMockZoneMT)
end
---@type string[]
local calls = {}
---@param _ ResourceZones
---@param _game Meridian
---@param zone ResourceZone
---@param units integer
---@return boolean, integer
ResourceZones.scoopCycle = function(_, _game, zone, units)
    calls[#calls + 1] = zone.kind
    return true, units
end
---@param _ ResourceZones
---@param _game Meridian
---@param zone ResourceZone
---@param units integer
---@param intensity number
---@return boolean, integer
ResourceZones.collectCycle = function(_, _game, zone, units, intensity)
    calls[#calls + 1] = zone.kind .. (intensity > 1 and " deep" or "")
    return true, units
end
local Rifts = require("Modules.Exploration.Managers.Rifts")
---@param _game Meridian
---@param zone ResourceZone
---@param tool ToolSpec
---@param depth number
---@return boolean, integer
Rifts.rake = function(_game, zone, tool, depth)
    calls[#calls + 1] = zone.kind .. (depth > 0 and " deep" or "")
    return true, tool.units
end
---@type { [1]: ZoneKind, [2]: string }[]
local zoneCases = { { "gas", "gas" }, { "radiation", "radiation deep" }, { "rift", "rift deep" } }
for _, case in ipairs(zoneCases) do
    local kind, expect = case[1], case[2]
    calls = {}
    ResourceZones.zones = { zoneOf(kind) }
    use("gleaners", GLEANERS)
    pass(0.1)
    toWork()
    pass(120)
    for _, drone in ipairs(Drones.out) do put(drone.record, 0.1) end
    pass(0.1)
    check(calls[1] == expect and #calls == 2, "they work a " .. kind .. " zone from inside while the ship stays out")
    Drones.recall(game)
end
local unknown = zoneOf("gas")
unknown.discovered = false
ResourceZones.zones = { unknown }
use("gleaners", GLEANERS)
pass(1.1)
check(Drones.out[1].dig == nil, "but not one nobody has found")
Drones.recall(game)
ResourceZones.zones = zones

print("11. Grave Lanterns")
npcs.records, npcs.byEntity = {}, {}
local SignalTracker = require("Modules.Sensors.SignalTracker")
local SystemOverview = require("Modules.Navigation.Systems.SystemOverview")
local LANTERNS = module("lanterns", "Grave Lanterns")
---@param x number
---@param name string
---@param kind SignalKind
---@return SignalTrack
local function signalAt(x, name, kind)
    local entity = env.makeMockShip({ name = name, pos = { x = x, y = 0, z = 0 }, health = 1, shield = 0 })
    local t = SignalTracker:ensure(name, kind, entity, 7)
    t.kind, t.label, t.truth, t.distance, t.sigma = kind, name, { x = x, y = 0, z = 0 }, x, 1
    return t
end
SignalTracker:reset()
local wreckSignal, gasSignal, shipSignal = signalAt(300, "Wreck", "salvage"), signalAt(200, "Gas", "zone"), signalAt(100, "Ship", "ship")
---@type string[]
local named = {}
---@param _ SignalTracker
---@param _game Meridian
---@param t SignalTrack
SignalTracker.identify = function(_, _game, t)
    t.identified = true
    named[#named + 1] = t.label
end
---@param x number
---@param name string
---@return JumpGatePlacement
local function gateAt(x, name)
    local entity = env.makeMockShip({ name = name, pos = { x = x, y = 0, z = 0 }, health = 1, shield = 0 })
    return {
        entity = entity,
        poi = "PlanetEntity",
        destination = { id = 2, name = name, seed = 2, position = Position(10, 0, 0), links = {} },
        position = Position(x, 0, 0),
        axis = Vec3f(0, 0, 1),
        radius = 1,
        design = "hearth",
    }
end
npcs.places.gates = { gateAt(50, "Kell"), gateAt(90, "Orrow") }
--- A second passes, the signals still heard.
local function listen()
    for _, t in pairs(SignalTracker.tracks) do t.seenAt = game.simTime + 1.1 end
    pass(1.1)
end
SignalTracker.selected = wreckSignal.key
for _, t in pairs(SignalTracker.tracks) do t.seenAt = game.simTime end
use("lanterns", LANTERNS)
listen()
check(doing(Drones.out[1]) == "Following a signal", "they go to the signals heard")
local first, second = Drones.out[1], Drones.out[2]
-- (the last launched looks first, so it has the selected one)
put(second.record, 300)
put(first.record, 200)
listen()
table.sort(named)
check(#named == 2 and named[1] == "Gas" and named[2] == "Wreck", "a different one each, and name them from close by")
check(Drones.roams(first) and not Drones.roams({ kind = "familiar", record = first.record, slot = 1, thinkAt = 0, fed = 0, laden = 0 }), "and aren't hurried back to the ship")
check(not shipSignal.identified and wreckSignal.identified and gasSignal.identified, "but ships are left alone")
listen()
check(doing(first):find("gate", 1, true) ~= nil and doing(second):find("gate", 1, true) ~= nil, "with none left they go to the gates")
for _, drone in ipairs(Drones.out) do put(drone.record, doing(drone) == doing(first) and 50 or 90) end
put(second.record, 50)
put(first.record, 90)
listen()
local before = #said
npcAt(npcs, 400, "trader", "trader")
listen()
check(#said == before, "a ship that turns up elsewhere is none of theirs")
npcAt(npcs, 51, "raider", Factions.Rift)
npcAt(npcs, 51.5, "raider", Factions.Rift)
listen()
check(said[#said] == "Grave Lantern: raider and 1 more came through from Kell, hostile.", "they tell who comes through")
before = #said
listen()
check(#said == before, "once")
SystemOverview.selected = npcs.places.gates[2].entity
Drones.recall(game)
npcs.places.gates[3] = gateAt(20, "Near")
use("lanterns", LANTERNS)
listen()
put(second.record, 90)
check(doing(Drones.out[2]) == "Going to a gate", "a chosen gate is watched first")
SystemOverview.selected = nil
Drones.recall(game)
SignalTracker:reset()

print("12. Pallbearers")
npcs.records, npcs.byEntity = {}, {}
local Items = require("Shared.Registries.Items")
local Logistics = require("Modules.Economy.Managers.Logistics")
local PlayerFactories = require("Modules.Economy.Managers.PlayerFactories")
local PlayerStations = require("Modules.Economy.Managers.PlayerStations")
require("Shared.Definitions.ProductionDefs")
local Productions = require("Shared.Registries.Productions")
local PALLBEARERS = module("pallbearers", "Pallbearers")
game.currentSystemId = 1
PlayerStations:reset()
PlayerFactories:reset()
Logistics:reset()
class = "M"
---@type OutpostAnchor
local anchor = { id = "1", position = { x = 0, y = 0, z = 0 } }
local depot = PlayerStations.keyOf(assert(PlayerStations:deploy("refinery", 1, anchor, "Solis")).id)
---@type table<string, Position>
local where = { [depot] = Position(100, 0, 0) }
rawset(game, "basePlace",
    ---@param _ HeadlessMockGame
    ---@param key string
    ---@return Position|nil, number
    function(_, key) return where[key], 0.5 end
)
rawset(game, "baseName",
    ---@param _ HeadlessMockGame
    ---@param key string|nil
    ---@return string
    function(_, key) return key == depot and "the Depot" or "the Works" end
)
local _, alone = Drones.toggle(game, "pallbearers")
check(alone == "You need two stations of your own in this system.", "they need two stations")
local works = PlayerStations.keyOf(assert(PlayerStations:deploy("refinery", 1, anchor, "Solis")).id)
where[works] = Position(200, 0, 0)
---@type ProductionDefinition|nil
local recipe
for _, def in ipairs(Productions:getAll()) do
    if not recipe and #def.inputs == 2 and def.inputs[1].item.volume and def.inputs[1].item.volume > 1 then recipe = def end
end
recipe = assert(recipe)
local input, another = recipe.inputs[1], recipe.inputs[2]
local ore = input.item.id
local wanted = input.count * c.pallbearer.runs
local source, sink = PlayerFactories:hangar(depot), PlayerFactories:hangar(works)
use("pallbearers", PALLBEARERS)
pass(1)
check(#Drones.out == c.pallbearer.count and doing(Drones.out[1]) == "Nothing to carry", "with nothing wanted they wait")
source:add(ore, wanted + 5)
table.insert(PlayerFactories:leases(works), { id = recipe.id, progress = 0, running = false })
pass(2.1)
---@type Drone
local bearer
for _, drone in ipairs(Drones.out) do
    if doing(drone):find("Fetching", 1, true) then bearer = drone end
end
check(bearer and doing(bearer) == string.format("Fetching %s from the Depot", input.item.displayName), "they fetch what a line is short of")
check(sink:count(another.item.id) == 0, "but not what no station has")
--- Fly every drone to a station, and wait while it is loaded or unloaded.
---@param x number
local function dockAt(x)
    for _, drone in ipairs(Drones.out) do put(drone.record, x) end
    pass(c.pallbearer.handling + 0.1)
end
dockAt(100)
check(doing(bearer) == string.format("Carrying %s to the Works", input.item.displayName), "load it")
check(source:count(ore) == wanted + 5, "and it stays on the books until it is handed over")
dockAt(200)
check(sink:count(ore) > 0 and source:count(ore) + sink:count(ore) == wanted + 5, "they hand it over, all of it")
local definition = assert(Items:getDefinition(ore))
check(sink:count(ore) <= math.floor(c.pallbearer.hold / definition.volume) * c.pallbearer.count, "no more than they can lift")
for _ = 1, 60 do
    pass(2.1)
    dockAt(100)
    dockAt(200)
end
check(sink:count(ore) == wanted and source:count(ore) == 5, "until the line has enough, and no more")
sink:remove(ore, wanted)
source:add(ore, wanted)
pass(2.1)
dockAt(100)
local held = source:count(ore)
for _, drone in ipairs(Drones.out) do
    if doing(drone):find("Carrying", 1, true) then bearer = drone end
end
bearer.record.dead = true
Drones.update(game, 0.1)
check(#Drones.out == c.pallbearer.count - 1 and source:count(ore) < held and sink:count(ore) == 0, "one shot down loses its load")
held = source:count(ore)
Drones.toggle(game, "pallbearers")
check(#Drones.out == 0 and source:count(ore) == held, "but calling them back loses nothing")
PlayerFactories.pool = source
PlayerFactories:at(works).hangar = source
local _, shared = Drones.toggle(game, "pallbearers")
check(shared == "Your stations share one store already.", "and a shared store needs none")
PlayerFactories:reset()
PlayerStations:reset()

print("13. Drones left behind")
npcs.records, npcs.byEntity = {}, {}
local LostDrones = require("Modules.NPC.LostDrones")
local PlayerForces = require("Modules.Economy.Managers.PlayerForces")
local lostCfg = Config.game.lostDrones
rawset(game, "galaxy", { systems = { { name = "Coldharbour" }, { name = "Bitterwell" } } })
---@return boolean
game.isTravelGame = function() return true end
---@type string[]
local alerts = {}
---@param text string
game.alert = function(_, _, text) alerts[#alerts + 1] = text end
--- The ship arrives in a system, with nothing of the last one in it.
---@param systemId integer
local function arrive(systemId)
    LostDrones.leave(game)
    Drones.reset()
    npcs.records, npcs.byEntity = {}, {}
    ResourceZones.zones = {}
    game.currentSystemId = systemId
    LostDrones.update(game)
end
--- Seconds pass away from any drone.
---@param seconds number
local function wait(seconds)
    game.simTime = game.simTime + seconds
    LostDrones.update(game)
end
---@return NpcRecord|nil
local function present() return LostDrones.drones[1] and LostDrones.drones[1].record end
PlayerForces:reset()
LostDrones.reset()
Drones.readyAt = {}
game.currentSystemId = 1
use("lanterns", LANTERNS)
put(Drones.out[1].record, 300)
put(Drones.out[2].record, 1)
arrive(2)
check(#LostDrones.drones == 1 and said[#said]:find("left behind", 1, true) ~= nil, "a jump leaves the ones out of reach, and only those")
check(#Drones.readyAt.lanterns == 1, "another is built aboard")
check(LostDrones.marks()[1] == "Grave Lantern: waiting" and LostDrones.marks()[2] == nil, "the map says where it waits")
wait(10)
check(#npcs.records == 0, "it is not in any other system")
arrive(1)
local waiting = assert(present())
check(waiting.faction == Factions.Player and assert(waiting.mind)(waiting, npcs):getName() == "Waiting for you", "it is there when the ship is back")
wait(2)
check(#LostDrones.drones == 1, "from afar it stays there")
put(waiting, 0.5)
wait(2)
check(#LostDrones.drones == 0 and #Drones.readyAt.lanterns == 0 and waiting.removed == true, "and comes aboard close by")

--- Leave a Grave Lantern in system 1, and be in system 2.
local function strand()
    LostDrones.reset()
    Drones.readyAt = {}
    use("lanterns", LANTERNS)
    put(Drones.out[1].record, 300)
end
strand()
arrive(2)
wait(lostCfg.turns - 5)
check(not LostDrones.drones[1].turned, "it waits a good while")
wait(10)
check(LostDrones.drones[1].turned and said[#said]:find("stopped answering", 1, true) ~= nil, "then it turns, and says no more")
check(LostDrones.marks()[1] == "Grave Lantern: no answer", "and the map says so")
local kept = LostDrones.snapshot()
LostDrones.restore(kept)
check(LostDrones.drones[1].turned and LostDrones.drones[1].name == "Grave Lantern" and LostDrones.drones[1].at.x == 300, "a save keeps it")
arrive(1)
check(present() == nil, "back there, nothing shows at first")
wait(lostCfg.wakes + 1)
local turned = assert(present())
check(turned.faction == Factions.Rift and turned.label == "Grave Lantern" and #alerts == 1, "then it comes under its old name, an enemy")
check(assert(turned.mind)(turned, npcs):getName() == "Hunting", "it flies to the player's ship")
put(turned, 1)
check(assert(turned.mind)(turned, npcs):getName() ~= "Hunting", "and attacks it")
game.playerDead = setmetatable({}, DronesMockPlayerDeathMT)
check(assert(turned.mind)(turned, npcs):getName() == "Drifting", "but nobody once there is nobody")
game.playerDead = nil
wait(2)
check(#LostDrones.drones == 1 and turned.removed == nil, "it never comes aboard again")
turned.dead = true
wait(2)
check(#LostDrones.drones == 0 and said[#said] == "Grave Lantern is at rest.", "destroyed, it is over")

strand()
ResourceZones.zones = { setmetatable({ kind = "rift", position = { x = 320, y = 0, z = 0 } }, DronesMockZoneMT) }
arrive(2)
wait(lostCfg.nearRift + 1)
check(LostDrones.drones[1].turned, "near a rift it turns much sooner")

LostDrones.reset()
Drones.recall(game)
game.currentSystemId = 1
local assault = assert(PlayerForces:launchDrone(2, "2:1"))
assault.systemId, assault.at, assault.order = 1, { x = 40, y = 0, z = 0 }, PlayerForces.Order.Guard
arrive(2)
check(LostDrones.marks()[1] == assault.name .. ": waiting", "an Assault Drone told to stay waits the same way")
wait(lostCfg.turns + 1)
check(PlayerForces:get(assault.id) == nil and LostDrones.drones[1].turned and LostDrones.drones[1].name == assault.name,
    "and turns the same way")
LostDrones.reset()

print(string.format("test-drones: %d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
