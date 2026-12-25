--[[----------------------------------------------------------------------------
  test-rift-entities: what comes out of rifts (Modules.NPC.RiftEntities):
  how often, Motes and Husks, gravity, the ones nobody asked for, and the
  forbidden weapons that tear rifts.
----------------------------------------------------------------------------]]

---@type string
local repoRoot = (function()
    local thisFile = debug.getinfo(1, "S").source:gsub("^@", "")
    return thisFile:match("^(.*)[/\\]tools[/\\]tests[/\\]test%-rift%-entities%.lua$") or "."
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

HeadlessEnv.setPreload("Shared.Audio.FeedbackCue", function()
    return { emit = function() end }
end)

local ConstructComponents = require("Modules.Constructs.Components")
local CoreComponents = require("Modules.Core.Components")
local ExplorationData = require("Shared.Data.ExplorationData")
local Factions = require("Modules.NPC.Factions")
require("Shared.Definitions.FittingDefs")
require("Shared.Definitions.ProductionDefs")
local Fittings = require("Shared.Registries.Fittings")
local FlightModifierHelper = require("Modules.Constructs.Systems.FlightModifierHelper")
local GalaxyGenerator = require("Modules.Navigation.Managers.GalaxyGenerator")
local GravityWellSystem = require("Modules.Physics.Systems.GravityWellSystem")
local Items = require("Shared.Registries.Items")
local PhysicsComponents = env.PhysicsComponents
local ItemTiers = require("Shared.Definitions.ItemTiers")
local NpcComponents = require("Modules.NPC.Components")
local PlayerBlueprints = require("Modules.Economy.Managers.PlayerBlueprints")
local PlayerStations = require("Modules.Economy.Managers.PlayerStations")
local Productions = require("Shared.Registries.Productions")
local Reputation = require("Modules.NPC.Reputation")
local RiftEntities = require("Modules.NPC.RiftEntities")
local SalvageSites = require("Modules.Exploration.Managers.SalvageSites")
local StolenGoods = require("Modules.Economy.Managers.StolenGoods")
local ResourceZones = require("Modules.Exploration.Managers.ResourceZones")
local Rifts = require("Modules.Exploration.Managers.Rifts")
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
local cfg = Config.game.riftEntities
math.randomseed(5)

---@type table<string, number>
local stats = {}
local hostility = 5
local ship = env.makeMockShip({ name = "Raker", health = 400, shield = 100, armor = 0, sizeClass = "medium" })
local capacitor = assert(ship:add(ConstructComponents.WeaponCapacitor({ banks = { { id = "a", maxCharge = 40, chargeRate = 0 } } })))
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

---@class (exact) RiftMockHandle : ConstructHandle
---@field __index? RiftMockHandle
local RiftMockHandleMT = {}
RiftMockHandleMT.__index = RiftMockHandleMT

---@class (exact) RiftMockLabel : WorldLabel
---@field __index? RiftMockLabel
local RiftMockLabelMT = {}
RiftMockLabelMT.__index = RiftMockLabelMT

---@class (exact) RiftMockNpcSystem : NpcSystem
---@field __index? RiftMockNpcSystem
local RiftMockNpcSystemMT = {}
RiftMockNpcSystemMT.__index = RiftMockNpcSystemMT

---@class (exact) RiftMockSalvageSite : SalvageSite
---@field __index? RiftMockSalvageSite
local RiftMockSalvageSiteMT = {}
RiftMockSalvageSiteMT.__index = RiftMockSalvageSiteMT

-- A stand-in for the system's ships: records on mock entities
---@type NpcRecord[]
local ships = {}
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
    local handle = setmetatable({ entity = mockShip }, RiftMockHandleMT)
    local entry = setmetatable({ entity = mockShip, label = def.label }, RiftMockLabelMT)
    ---@type NpcRecord
    local record = {
        faction = def.faction, role = role, toughness = 1, handle = handle, entity = mockShip,
        body = body:getRigidBody(), pilot = NpcComponents.Pilot(role, def), battery = nil,
        cargo = { count = 0, capacity = 1 }, label = def.label, labelEntry = entry,
    }
    ships[#ships + 1] = record
    return record
end
local loud = 0.2
local npcs = setmetatable({
    records = ships,
    spawn = spawn,
    playerHidden = false,
    playerDetection = 1,
    ---@param _ RiftMockNpcSystem
    ---@param at Position
    ---@return Position
    near = function(_, at) return at end,
    loudness = function() return loud, false end,
    ---@param _ RiftMockNpcSystem
    ---@param entity Entity
    ---@return Position
    positionOf = function(_, entity)
        local body = assert(entity:get(PhysicsComponents.RigidBody))
        return body:getRigidBody():getPos()
    end,
    ---@param _ RiftMockNpcSystem
    ---@param record NpcRecord
    remove = function(_, record) record.removed = true end,
    rng = RNG.Create(9),
    game = mock,
}, RiftMockNpcSystemMT)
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

---@param level integer
---@return ResourceZone[]
local function riftsAt(level)
    hostility = level
    ResourceZones:reset()
    ResourceZones:enterSystem(game)
    ---@type ResourceZone[]
    local out = {}
    for _, z in ipairs(ResourceZones.zones) do
        if z.kind == "rift" then out[#out + 1] = z end
    end
    return out
end
---@return integer
local function tornCount() return #ResourceZones:tornIn(1) end

print("1. What waits behind a rift")
local rift = assert(riftsAt(5)[1])
---@param level integer
---@return number share, number husks
local function share(level)
    hostility = level
    local x, some, husks = rift.position.x, 0, 0
    for i = 1, 600 do
        rift.position.x = x + i * 3.1
        local kind = RiftEntities.omen(game, rift)
        if kind then some = some + 1 end
        if kind == "husk" then husks = husks + 1 end
    end
    rift.position.x = x
    return some / 600, husks / math.max(1, some)
end
local safe, wild = share(0), share(5)
local _, husks = share(5)
check(math.abs(safe - cfg.chance[1]) < 0.06 and math.abs(wild - cfg.chance[6]) < 0.07,
    string.format("something %d%% of the time in safe systems, %d%% in the worst", safe * 100, wild * 100))
check(math.abs(husks - cfg.husks) < 0.09, "Motes more often than a Husk")
check(RiftEntities.omen(game, rift) == RiftEntities.omen(game, rift), "it is settled before anyone rakes")
check(#Rifts.readings(game, rift.key) == 3, "nobody can tell which")
stats.riftSight = 1
check(#Rifts.readings(game, rift.key) == 4, "but a Rift Flux Spectrometer reads it")
stats.riftSight = nil

print("2. A rift pushed too far")
local x0 = rift.position.x
while RiftEntities.omen(game, rift) ~= "motes" do rift.position.x = rift.position.x + 1 end
place(ship, rift.position.x + rift.radius + 500)
Rifts.open(game, rift)
check(#RiftEntities.coming == 1 and #ships == 0 and told("Something is coming through"), "there is a moment's warning")
RiftEntities.update(game, 0.1)
check(#ships == 0, "it takes a few seconds")
clock(cfg.delay)
RiftEntities.update(game, 0.1)
check(#ships >= cfg.motes.count[1] + 2 and ships[1].role == "motes" and #RiftEntities.broods == 1, "then the Motes are out")
rift.position.x = x0

print("3. Sides")
check(Factions.isHostile("rift", Factions.Player) and Factions.isHostile(Factions.Pirate, "rift")
    and Factions.isHostile("rift", Factions.Trader) and Factions.isHostile(Factions.Vesperate, "rift")
    and not Factions.isHostile("rift", "rift"), "against everyone, and everyone against them")
local standing = Reputation:get("rift")
Reputation:playerDestroyed("rift")
check(Reputation:get("rift") == standing, "they hold no grudges")
local clan = Reputation:get(Factions.here(Factions.Pirate))
Reputation:playerDestroyed("rift")
check(Reputation:get(Factions.here(Factions.Pirate)) == clan, "and shooting them is no favour to pirates")

print("4. Motes")
clearShips()
hostility = 3
clock(100)
place(ship, 10)
local brood = assert(RiftEntities.emerge(game, "motes", { x = 10, y = 0, z = 0 }))
local count = #brood.records
RiftEntities.update(game, 0.1)
check(brood.prey == ship, "they go for the player, alone out here")
check(RiftEntities.job(brood.records[1], npcs):getName() == "Swarming", "and swarm")
local bank = assert(capacitor:getBanks()[1])
check(bank.charge < 40 and told("drinking the weapon capacitor"), "the capacitor drains")
local defense = assert(ship:get(ConstructComponents.Defense))
local health = assert(ship:get(CoreComponents.Health))
check(defense:getCurrentShield() == 100, "the shield is left alone while there is charge")
for _ = 1, 20 do RiftEntities.update(game, 0.1) end
check(bank.charge == 0 and defense:getCurrentShield() < 100, "once it is dry they start on the shield")
defense:setCurrentShield(0)
RiftEntities.update(game, 0.5)
check(health:getCurrentHealth() < 400, "and then the hull")
local trader = spawn(nil, "trader", { x = 14, y = 0, z = 0 })
loud = 1
clock(104)
RiftEntities.update(game, 0.1)
check(brood.prey == trader.entity, "a brighter ship draws them off")
loud = 0.2
clock(108)
RiftEntities.update(game, 0.1)
check(brood.prey == ship, "until it isn't the brightest")
npcs.playerDetection = 0
clock(112)
RiftEntities.update(game, 0.1)
check(brood.prey == trader.entity, "they lose a cloaked ship")
npcs.playerDetection = 1
clock(116)
RiftEntities.update(game, 0.1)

bank.charge = 40
RiftEntities.struck(brood.records[1].entity, ship, Enums.Weapon.Type.Laser, { x = 10, y = 0, z = 0 })
check(brood.scatterUntil == 0, "a laser doesn't trouble them")
RiftEntities.struck(brood.records[1].entity, ship, Enums.Weapon.Type.FlakCannon, { x = 10, y = 0, z = 0 })
RiftEntities.update(game, 0.1)
check(bank.charge == 40 and RiftEntities.job(brood.records[2], npcs):getName() == "Scattering",
    "flak scatters the whole drift")
clock(116 + cfg.motes.scatter)
RiftEntities.update(game, 0.1)
check(bank.charge < 40, "for a while")
place(ship, 10 + cfg.motes.range * 2)
local charge = bank.charge
RiftEntities.update(game, 0.1)
check(bank.charge == charge, "they have to be on it to drain it")
place(ship, 10)

print("5. Gravity")
---@return number
local function drained()
    bank.charge = 40
    RiftEntities.update(game, 0.1)
    return 40 - bank.charge
end
local outside = drained()
depth = 1
local before = assert(brood.records[1].entity:get(CoreComponents.Health)):getCurrentHealth()
local inside = drained()
check(inside < outside * 0.3, "deep in a well they are a shadow of themselves")
check(assert(brood.records[1].entity:get(CoreComponents.Health)):getCurrentHealth() < before, "and it burns them")
for _ = 1, 100 do RiftEntities.update(game, 1) end
check(assert(brood.records[1].entity:get(CoreComponents.Health)):getCurrentHealth() > 0, "but never kills them")
depth = 0
clock(116 + cfg.stay)
RiftEntities.update(game, 0.1)
check(#RiftEntities.broods == 0 and brood.records[1].removed == true, "in the end they go back")
check(count >= cfg.motes.count[1] + 1, "there were more of them for the danger")

print("6. A Husk")
clearShips()
clock(2000)
local husk = assert(RiftEntities.emerge(game, "husk", { x = 0, y = 0, z = 0 }))
RiftEntities.update(game, 0.1)
local hulk = husk.records[1]
check(#husk.records == 1 and RiftEntities.job(hulk, npcs):getName() == "Attacking", "it attacks")
local aim = FlightModifierHelper.jam(hulk.entity)
check(aim < 0.3, "badly")
clock(2000 + cfg.husk.learns)
RiftEntities.update(game, 0.1)
check(FlightModifierHelper.jam(hulk.entity) == 1 and FlightModifierHelper.curse(hulk.entity) == 1, "then better")
depth = 1
RiftEntities.update(game, 0.1)
check(FlightModifierHelper.curse(hulk.entity) < 0.3, "its guns are weak in a gravity well")
depth = 0
rawset(mock, "docked", true)
clock(2010 + cfg.husk.learns)
RiftEntities.update(game, 0.1)
check(husk.prey == nil, "docked, the player is out of its reach")
clock(2020 + cfg.husk.learns + cfg.idle)
RiftEntities.update(game, 0.1)
check(#RiftEntities.broods == 0, "with nobody to hunt it goes back")
rawset(mock, "docked", false)

print("7. One nobody asked for")
clearShips()
rift = assert(riftsAt(3)[1])
place(ship, rift.position.x + 1e6)
check(RiftEntities.surprise(game) == nil, "not with nobody near a rift")
local body = assert(ship:get(PhysicsComponents.RigidBody))
body:getRigidBody():setPos(Position(rift.position.x, rift.position.y, rift.position.z))
hostility = 0
check(RiftEntities.surprise(game) == nil, "never in the safest systems")
hostility = 3
check(RiftEntities.surprise(game) ~= nil and told("Nobody touched it"), "beside a rift, now and then")
RiftEntities.timer = nil
RiftEntities.update(game, 0.1)
check((RiftEntities.timer or 0) > cfg.surprise.every[1] - 1, "rarely more than once an hour")

print("8. Weapons that tear")
clearShips()
local T = Enums.Weapon.Type
local target = spawn(nil, "pirate", { x = 0, y = 0, z = 0 })
local n, guild = tornCount(), Reputation:get("vesperate")
RiftEntities.struck(target.entity, ship, T.Riftmaw, { x = 5, y = 6, z = 7 })
check(tornCount() == n, "not in the middle of the shots' step")
RiftEntities.update(game, 0.1)
check(tornCount() == n + 1 and Reputation:get("vesperate") < guild, "a Riftmaw tears a rift, and the Vesperate minds")
depth = 0.1
RiftEntities.struck(target.entity, ship, T.Riftmaw, { x = 5, y = 6, z = 7 })
RiftEntities.update(game, 0.1)
check(tornCount() == n + 1 and told("Gravity holds the wall"), "not in a gravity well")
depth = 0
RiftEntities.tears = {}
for _ = 1, 1000 do RiftEntities.struck(target.entity, ship, T.Anathema, { x = 5, y = 6, z = 7 }) end
check(#RiftEntities.tears > 60 and #RiftEntities.tears < 190, "an Anathema sometimes does")
RiftEntities.tears = {}
RiftEntities.struck(target.entity, ship, T.Kingsbane, { x = 5, y = 6, z = 7 })
check(#RiftEntities.tears == 0, "other torpedoes never")
local WeaponClassData = require("Shared.Data.WeaponClassData")
check(assert(WeaponClassData.forWeaponId(T.Anathema)).shieldMult
    > 2 * assert(WeaponClassData.forWeaponId(T.Kingsbane)).shieldMult, "an Anathema eats shields")

print("9. Forbidden")
for _, name in ipairs({ "Riftmaw Projector", "Anathema Torpedo" }) do
    local item = assert(Items:getByName(name))
    local fit = assert(Fittings:forItem(item.id))
    local recipe = assert(Productions:getByName((name:gsub("[^%w]", ""))))
    check(fit.forbidden == true and StolenGoods.isIllicit(item.id) and item.prize == true and ItemTiers.tierOf(item) == 5,
        name .. " is contraband, and on no market")
    PlayerBlueprints:reset()
    local ok = PlayerBlueprints:buyLicense(recipe)
    check(recipe.found and not ok and not PlayerBlueprints:canBuild(recipe.id), "nobody licenses it")
    PlayerBlueprints:grantCopy(recipe.id, 1)
    check(PlayerBlueprints:canBuild(recipe.id), "a recipe found builds it")
    ---@type string|nil
    local kind = next(Config.game.outposts.kinds)
    while kind ~= nil do
        rawset(PlayerStations, "byKey", function() return { kind = kind } end)
        for _, r in ipairs(PlayerStations:recipes("x")) do
            if r.id == recipe.id then check(false, "an outpost makes it without the recipe") end
        end
        kind = next(Config.game.outposts.kinds, kind)
    end
end
local yard = assert(ExplorationData.salvage().archetypes.capital_graveyard)
check(ExplorationData.salvage().archetypes.wreck.forbiddenChance == 0 and yard.forbiddenChance > 0, "only in the worst wrecks")
local site = setmetatable({ tier = yard.tier, archetype = "capital_graveyard" }, RiftMockSalvageSiteMT)
local rng, whole, recipes = RNG.Create(3), 0, 0
for _ = 1, 4000 do
    local drops, copy = SalvageSites:rollLoot(site, rng, 1, true)
    for _, d in ipairs(drops) do
        if d.name == "Riftmaw Projector" or d.name == "Anathema Torpedo" then whole = whole + 1 end
    end
    if copy and (copy.name == "Riftmaw Projector" or copy.name == "Anathema Torpedo") then recipes = recipes + 1 end
end
check(whole > 50 and recipes > 50 and whole + recipes < 400,
    string.format("%d whole and %d recipes in 4000 caches", whole, recipes))
rawset(GravityWellSystem, "depthAt", nil)

print(string.format("test-rift-entities: %d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
