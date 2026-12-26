--[[----------------------------------------------------------------------------
  test-outcasts: people no realm or clan will have (Modules.NPC.Outcasts):
  Remnant Eaters, Barrowmen, Veilbreakers and the Oathless; and the Gaunt
  (Modules.NPC.RiftEntities), which hunts only large ships.
----------------------------------------------------------------------------]]

---@type string
local repoRoot = (function()
    local thisFile = debug.getinfo(1, "S").source:gsub("^@", "")
    return thisFile:match("^(.*)[/\\]tools[/\\]tests[/\\]test%-outcasts%.lua$") or "."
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

HeadlessEnv.setPreload("Shared.Audio.ShipVoice", function()
    return { play = function() end }
end)
HeadlessEnv.setPreload("Shared.Audio.FeedbackCue", function()
    return { emit = function() end }
end)

local ConstructComponents = require("Modules.Constructs.Components")
local CoreComponents = require("Modules.Core.Components")
local Factions = require("Modules.NPC.Factions")
require("Shared.Definitions.FittingDefs")
local GalaxyGenerator = require("Modules.Navigation.Managers.GalaxyGenerator")
local GravityWellSystem = require("Modules.Physics.Systems.GravityWellSystem")
local Items = require("Shared.Registries.Items")
local Outcasts = require("Modules.NPC.Outcasts")
local PhysicsComponents = env.PhysicsComponents
local NpcComponents = require("Modules.NPC.Components")
local PlayerCargo = require("Modules.Economy.Managers.PlayerCargo")
local Reputation = require("Modules.NPC.Reputation")
local RiftEntities = require("Modules.NPC.RiftEntities")
local ResourceZones = require("Modules.Exploration.Managers.ResourceZones")
local ScaleConfig = require("Config.Gen.UniverseScaleConfig")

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

local galaxy = GalaxyGenerator:generate(707, { position = Position(0, 0, 0), name = "RiftHome" },
    ScaleConfig.universe, Config.game.galaxy)
local cfg = Config.game.outcasts
math.randomseed(5)

---@type table<string, number>
local stats = {}
local hostility = 5
local ship = env.makeMockShip({ name = "Raker", health = 400, shield = 100, armor = 0, sizeClass = "medium" })
local mock = env.makeMockGame({ playerShip = ship, seed = 733, currentSystemId = 1 })
rawset(mock, "galaxy", galaxy)
rawset(mock, "simTime", 0)
rawset(mock, "isTravelGame", function() return true end)
---@param _ HeadlessMockGame
---@param key string
---@param default? number
---@return number
rawset(mock, "fitStat", function(_, key, default) return stats[key] or default or 0 end)
rawset(mock, "currentHostility", function() return nil, hostility end)
rawset(mock, "sensorRange", function() return 500 end)
rawset(mock, "harrowJobInfo", function() return nil end)
HeadlessEnv.setGlobal("Meridian", mock)

-- A stand-in for the system's ships: records on mock entities
---@type NpcRecord[]
local ships = {}
---@class (exact) OutcastMockHandle : ConstructHandle
---@field __index? OutcastMockHandle
local OutcastMockHandleMT = {}
OutcastMockHandleMT.__index = OutcastMockHandleMT

---@class (exact) OutcastMockLabel : WorldLabel
---@field __index? OutcastMockLabel
local OutcastMockLabelMT = {}
OutcastMockLabelMT.__index = OutcastMockLabelMT

---@param role string
---@param at NpcPoint|Position
---@param _seed integer|nil
---@param overrides NpcRoleStats|nil
---@return NpcRecord
local function spawn(_, role, at, _seed, overrides)
    local def = Config.game.npc.roles[role]
    local health = overrides and overrides.maxHealth or def.maxHealth
    local mockShip = env.makeMockShip({ name = role, health = health, shield = def.maxShield, sizeClass = def.sizeClass,
        pos = { x = at.x, y = at.y, z = at.z } })
    local body = assert(mockShip:get(PhysicsComponents.RigidBody))
    local handle = setmetatable({ entity = mockShip }, OutcastMockHandleMT)
    local entry = setmetatable({ entity = mockShip, label = def.label }, OutcastMockLabelMT)
    ---@type NpcRecord
    local record = {
        faction = def.faction, role = role, toughness = 1, handle = handle, entity = mockShip,
        body = body:getRigidBody(), pilot = NpcComponents.Pilot(role, def), battery = nil,
        cargo = { count = 0, capacity = 1 }, label = def.label, labelEntry = entry,
    }
    ships[#ships + 1] = record
    return record
end
local npcs = {
    records = ships,
    spawn = spawn,
    playerHidden = false,
    playerDetection = 1,
    ---@param at Position
    ---@return Position
    near = function(_, at) return at end,
    loudness = function() return 0.2, false end,
    ---@param _ table<string, string>
    ---@param entity Entity
    ---@return Position
    positionOf = function(_, entity)
        local body = assert(entity:get(PhysicsComponents.RigidBody))
        return body:getRigidBody():getPos()
    end,
    ---@param record NpcRecord
    remove = function(_, record) record.removed = true end,
    rng = RNG.Create(9),
    game = mock,
}
rawset(mock, "npcs", npcs)
local game = mock

---@param n number
local function clock(n) rawset(mock, "simTime", n) end
---@param entity Entity
---@param x number
local function place(entity, x)
    local body = assert(entity:get(PhysicsComponents.RigidBody))
    body:getRigidBody():setPos(Position(x, 0, 0))
end
local function clearShips()
    for i = #ships, 1, -1 do ships[i] = nil end
    RiftEntities.reset()
    Outcasts.reset()
end
---@param word string
---@return boolean
local function told(word)
    for _, m in ipairs(mock.messages) do
        if m.text:find(word, 1, true) then return true end
    end
    return false
end
local depth = 0
rawset(GravityWellSystem, "depthAt", function() return depth end)

---@return integer
local function tornCount() return #ResourceZones:tornIn(1) end

hostility = 4
ResourceZones:reset()
PlayerCargo:reset()
local raw = assert(Items:getByName("Raw Remnant")).id
place(ship, 0)

---@param entity Entity
---@param share number
local function hurt(entity, share)
    local health = assert(entity:get(CoreComponents.Health))
    health:setCurrentHealth(health:getMaxHealth() * share)
end
---@param role string
---@return integer
local function count(role)
    local n = 0
    for _, r in ipairs(ships) do
        if r.role == role and not rawget(r, "removed") then n = n + 1 end
    end
    return n
end
--- Play on for so many seconds.
---@param seconds number
---@param step? number
local function play(seconds, step)
    step = step or 1
    for _ = 1, math.ceil(seconds / step) do
        clock((game.simTime or 0) + step)
        Outcasts.update(game, step)
    end
end

print("1. Sides")
check(Factions.isHostile(Factions.Outcast, Factions.Trader) and Factions.isHostile(Factions.Security, Factions.Outcast)
    and Factions.isHostile(Factions.Outcast, Factions.Player) and Factions.isHostile(Factions.Pirate, Factions.Outcast)
    and Factions.isHostile(Factions.Outcast, Factions.Rift), "outcasts are against everyone")
check(not Factions.isHostile(Factions.Outcast, Factions.Outcast), "but not each other")
local before = Reputation:get(Factions.Trader)
Reputation:playerDestroyed(Factions.Outcast)
check(Reputation:get(Factions.Trader) == before, "ending one is nobody's favour")

print("2. Remnant Eaters")
play(cfg.eaters.every[2] + 5, 5)
check(count("remnantEater") == 0, "without Raw Remnant aboard they never come")
PlayerCargo:add(raw, cfg.eaters.units)
for _ = 1, cfg.eaters.every[2] do
    if #Outcasts.bands > 0 then break end
    play(1)
end
play(4)
local eaters = count("remnantEater")
check(eaters >= cfg.eaters.count[1], "with it, they do")
check(told("Remnant Eaters"), "and the player is told")
local band = Outcasts.bands[1]
check(band ~= nil and band.prey == ship, "they want the ship that carries it")
local trader = spawn(nil, "trader", { x = 3, y = 0, z = 0 }, 1)
play(cfg.idle * 0.5)
check(band.prey == ship, "and not one that doesn't")
trader.cargo = { itemId = raw, count = 4, capacity = 10 }
PlayerCargo:remove(raw, 1000)
play(6)
check(band.prey == trader.entity, "the cargo gone from one ship, they go for another that has some")
trader.cargo = { count = 0, capacity = 10 }
play(cfg.idle + 8)
check(count("remnantEater") == 0 and #Outcasts.bands == 0, "nobody carries any: they leave")

print("3. Barrowmen")
clearShips()
local victim = spawn(nil, "trader", { x = 2, y = 0, z = 0 }, 1)
local prey = spawn(nil, "trader", { x = 4, y = 0, z = 0 }, 1)
local share = cfg.barrowmen.chance
rawset(cfg.barrowmen, "chance", 1)
hurt(prey.entity, 0.3)
Outcasts.fell(game, victim)
play(cfg.barrowmen.after + 2)
check(count("barrowman") == 0, "one ship lost isn't a battle")
Outcasts.fell(game, victim)
play(cfg.barrowmen.after - 2)
check(count("barrowman") == 0, "they wait for the guns to stop")
play(4)
check(count("barrowman") >= cfg.barrowmen.count[1], "then they come")
play(4)
check(Outcasts.bands[1].prey == prey.entity, "for the most damaged ship")
hurt(ship, 0.1)
play(4)
check(Outcasts.bands[1].prey == ship, "whoever that is")
hurt(ship, 1)
hurt(prey.entity, 1)
play(cfg.idle + 8)
check(count("barrowman") == 0, "nobody hurt: they leave")
hurt(prey.entity, 0.3)
Outcasts.fell(game, victim)
Outcasts.fell(game, victim)
play(cfg.barrowmen.after + 4)
check(count("barrowman") == 0, "and don't come again so soon")
rawset(cfg.barrowmen, "chance", share)

print("4. Veilbreakers")
clearShips()
local torn = tornCount()
local study = assert(Outcasts.come(game, "veilbreakers", { x = 100, y = 0, z = 0 }))
check(tornCount() == torn + 1, "they force a rift open")
check(count("veilbreaker") == 1 and count("veilbreakerGuard") >= 1, "few ships")
play(5)
check(study.prey == nil, "far from it, a ship is left alone")
place(ship, 100 + cfg.veilbreakers.guard * 0.5)
play(5)
check(study.prey == ship, "near it, it is fired on")
place(ship, 0)
play(cfg.idle * 2)
check(study.prey == nil and #Outcasts.bands == 1, "they stay with the rift when it goes")
play(cfg.veilbreakers.stay)
check(#Outcasts.bands == 0, "and leave when it closes")
local depthWas = depth
local role = Config.game.npc.roles.veilbreaker
check(role.weapon == "Anathema", "their flagship carries a forbidden torpedo")
local recipe = require("Modules.NPC.Managers.GunshipRecipe").build(1, "outcast", {
    maxHealth = 1, role = "veilbreaker", weapon = role.weapon, offenseTier = 4, sizeClass = "large" },
    require("Shared.Registries.Hulls"):get(assert(role.hull)))
local rule = assert(assert(recipe.loadoutPolicy).rules)[1]
check(rule.entry ~= nil and rule.entry.weaponId == Enums.Weapon.Type.Anathema, "on its heavy mounts")

print("5. Oathless")
clearShips()
local flight = assert(Outcasts.come(game, "oathless", { x = 0, y = 0, z = 0 }))
local flagship = flight.records[1]
play(5)
check(flight.prey == ship, "it comes for the player")
play(60)
check(not flight.spooling, "it stays while it is winning")
hurt(flagship.entity, cfg.oathless.fleeAt * 0.8)
play(2)
check(flight.spooling == true and told("spooling up"), "losing, it spools up")
depth = 0.4
play(cfg.oathless.spool + 5)
check(#Outcasts.bands == 1 and told("can't cross out"), "gravity holds it")
depth = 0
local CombatStatusHelper = require("Modules.Constructs.Systems.CombatStatusHelper")
local held = true
local isInterdicted = CombatStatusHelper.isInterdicted
rawset(CombatStatusHelper, "isInterdicted", function() return held end)
play(5)
check(#Outcasts.bands == 1, "so does interdiction")
held = false
play(3)
check(#Outcasts.bands == 0 and count("oathless") == 0, "with nothing to hold it, it crosses out")
rawset(CombatStatusHelper, "isInterdicted", isInterdicted)
clearShips()
local last = assert(Outcasts.come(game, "oathless", { x = 0, y = 0, z = 0 })).records[1]
local vesperate = Reputation:get(Factions.Vesperate)
last.killedByPlayer, last.removed = true, true
play(1)
check(#Outcasts.bands == 0 and Reputation:get(Factions.Vesperate) > vesperate, "the Vesperate thanks whoever ends one")

print("6. Left behind")
clearShips()
play(1)
assert(Outcasts.come(game, "barrowmen", { x = 0, y = 0, z = 0 }))
rawset(mock, "currentSystemId", 2)
play(1)
check(#Outcasts.bands == 0, "a band doesn't follow into the next system")
rawset(mock, "currentSystemId", 1)
play(1)

print("7. The Gaunt")
clearShips()
local gc = Config.game.riftEntities.gaunt
---@param seconds number
local function hunt(seconds)
    for _ = 1, seconds do
        clock((game.simTime or 0) + 1)
        RiftEntities.update(game, 1)
    end
end
local brood = assert(RiftEntities.emerge(game, "gaunt", { x = 80, y = 0, z = 0 }))
hunt(4)
check(brood.prey == nil, "it doesn't see a medium ship")
local big = spawn(nil, "pirateBattleship", { x = 0, y = 0, z = 0 }, 1)
hunt(4)
check(brood.prey == big.entity, "it goes for a large one")
---@return number
local function gap() return math.abs(brood.records[1].body:getPos().x) end
hunt(gc.fold.every + 1)
check(gap() < 80 and gap() >= gc.range * 0.59, "folding the distance as it comes")
hunt(gc.fold.every * 3)
check(gap() <= gc.range, "until it is beside it")
local health = assert(big.entity:get(CoreComponents.Health))
local whole = health:getCurrentHealth()
local defense = big.entity:get(ConstructComponents.Defense)
local shield = defense and defense:getCurrentShield() or 0
hunt(10)
check(health:getCurrentHealth() + (defense and defense:getCurrentShield() or 0) < whole + shield, "and tears at it")
brood.records[1].body:setPos(Position(80, 0, 0))
depth = 0.5
hunt(gc.fold.every * 2)
check(gap() == 80, "gravity stops the folding")
depth = depthWas

print(string.format("\ntest-outcasts: %d passed, %d failed", passed, failed))
if failed > 0 then os.exit(1) end
