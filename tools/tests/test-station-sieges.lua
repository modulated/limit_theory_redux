--[[----------------------------------------------------------------------------
  test-station-sieges: stations that can be destroyed
  (Modules.NPC.StationSieges): who can hurt one, stray shots, the last station
  of a system, what the player loses with one, sieges, saves.
----------------------------------------------------------------------------]]

---@type string
local repoRoot = (function()
    local thisFile = debug.getinfo(1, "S").source:gsub("^@", "")
    return thisFile:match("^(.*)[/\\]tools[/\\]tests[/\\]test%-station%-sieges%.lua$") or "."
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
local EconomyComponents = require("Modules.Economy.Components")
local Factions = require("Modules.NPC.Factions")
require("Shared.Definitions.FittingDefs")
local GalaxyGenerator = require("Modules.Navigation.Managers.GalaxyGenerator")
local Hulls = require("Shared.Registries.Hulls")
local Items = require("Shared.Registries.Items")
local MarketSystem = require("Modules.Economy.Systems.MarketSystem")
local NpcComponents = require("Modules.NPC.Components")
local PhysicsComponents = env.PhysicsComponents
local PlayerFactories = require("Modules.Economy.Managers.PlayerFactories")
local PlayerFleet = require("Modules.Constructs.Managers.PlayerFleet")
local PlayerWallet = require("Modules.Economy.Managers.PlayerWallet")
local Polities = require("Modules.NPC.Polities")
local Reputation = require("Modules.NPC.Reputation")
local SalvageSites = require("Modules.Exploration.Managers.SalvageSites")
local ScaleConfig = require("Config.Gen.UniverseScaleConfig")
local ShipInsurance = require("Modules.Economy.Managers.ShipInsurance")
local StationSieges = require("Modules.NPC.StationSieges")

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

local cfg = Config.game.stationSieges
math.randomseed(7)
local galaxy = GalaxyGenerator:generate(707, { position = Position(0, 0, 0), name = "SiegeHome" },
    ScaleConfig.universe, Config.game.galaxy)
Polities:generate(galaxy, 707, 1, 1)

local ship = env.makeMockShip({ name = "Raker", health = 400, shield = 100, armor = 0, sizeClass = "medium" })
local mock = env.makeMockGame({ playerShip = ship, seed = 733, currentSystemId = 1 })
---@type string[]
local said = {}
---@param _ HeadlessMockGame
---@param text string
local function say(_, text) said[#said + 1] = text end
---@param _ HeadlessMockGame
---@param _title string
---@param text string
local function shout(_, _title, text) said[#said + 1] = text end
rawset(mock, "galaxy", galaxy)
rawset(mock, "simTime", 100)
rawset(mock, "notify", say)
rawset(mock, "logMessage", say)
rawset(mock, "alert", shout)
rawset(mock, "currentHostility", function() return nil, 4 end)
rawset(mock, "isPlayerUnit", function() return false end)
rawset(mock, "refreshHostilities", function() end)
rawset(mock, "clearTarget", function() rawset(mock, "target", nil) end)
local saves, undocked = 0, 0
rawset(mock, "autosave", function() saves = saves + 1 end)
rawset(mock, "undockPlayer", function() undocked = undocked + 1; rawset(mock, "docked", nil) end)
---@type table<Entity, string>
local retired = {}
---@param _ HeadlessMockGame
---@param entity Entity
---@param label string
rawset(mock, "retireStation", function(_, entity, label) retired[entity] = label end)
HeadlessEnv.setGlobal("Meridian", mock)
---@type { name: string, drops: SalvageDrop[] }|nil
local wreck = nil
rawset(SalvageSites, "spawnPlayerWreck",
    ---@param _ SalvageSites
    ---@param _game Meridian
    ---@param _pos { x: number, y: number, z: number }
    ---@param name string
    ---@param drops SalvageDrop[]
    function(_, _game, _pos, name, drops) wreck = { name = name, drops = drops } end
)

---@param word string
---@return boolean
local function told(word)
    for _, m in ipairs(said) do
        if m:find(word, 1, true) then return true end
    end
    return false
end

---@type NpcRecord[]
local ships = {}
---@class (exact) StationSiegeMockHandle : ConstructHandle
---@field __index? StationSiegeMockHandle
local StationSiegeMockHandleMT = {}
StationSiegeMockHandleMT.__index = StationSiegeMockHandleMT

---@class (exact) StationSiegeMockLabel : WorldLabel
---@field __index? StationSiegeMockLabel
local StationSiegeMockLabelMT = {}
StationSiegeMockLabelMT.__index = StationSiegeMockLabelMT

---@param role string
---@param at NpcPoint|Position
---@param _seed integer|nil
---@param overrides NpcRoleStats|nil
---@return NpcRecord
local function spawn(_, role, at, _seed, overrides)
    local def = Config.game.npc.roles[role]
    local faction = assert(overrides and overrides.faction or def.faction)
    local mockShip = env.makeMockShip({ name = role, health = def.maxHealth, shield = def.maxShield,
        sizeClass = def.sizeClass, pos = { x = at.x, y = at.y, z = at.z } })
    local body = assert(mockShip:get(PhysicsComponents.RigidBody))
    local handle = setmetatable({ entity = mockShip }, StationSiegeMockHandleMT)
    local entry = setmetatable({ entity = mockShip, label = def.label }, StationSiegeMockLabelMT)
    ---@type NpcRecord
    local record = {
        faction = faction, role = role, toughness = 1,
        handle = handle, entity = mockShip, body = body:getRigidBody(),
        pilot = NpcComponents.Pilot(role, def), battery = nil, cargo = { count = 0, capacity = 1 }, label = def.label,
        labelEntry = entry,
    }
    ships[#ships + 1] = record
    return record
end

---@type StationDock[]
local docks = {}
---@type Position[]
local spots = {}
local places = { docks = docks, stations = spots }
local npcs = {
    records = ships, places = places, spawn = spawn,
    ---@param at Position
    ---@return Position
    near = function(_, at) return at end,
    ---@param record NpcRecord
    remove = function(_, record) record.removed = true end,
}
rawset(mock, "npcs", npcs)
local game = mock

local owner = assert(Polities:ownerOf(1)).id

---@param place integer
---@param archetype string
---@return StationDock
local function build(place, archetype)
    local key = "1:" .. place
    local mockStation = env.makeMockShip({ name = "Station " .. place, health = 100, shield = 0, sizeClass = "capital",
        pos = { x = place * 50, y = 0, z = 0 } })
    ---@type Entity
    local entity = mockStation
    entity.stationArchetype, entity.stationPlace = archetype, place
    entity:add(EconomyComponents.Stock())
    entity:add(EconomyComponents.OrderBook())
    StationSieges.fit(entity, archetype, key)
    ---@type StationDock
    local dock = {
        entity = entity, label = "Station " .. place, key = key, position = Position(place * 50, 0, 0), radius = 1,
        faction = archetype == "hideout" and Factions.here(Factions.Pirate, 1) or owner,
        hideout = archetype == "hideout" or nil,
    }
    return dock
end

--- A system as the player comes to it: what is lost is not there.
local function arrive()
    for i = #docks, 1, -1 do docks[i] = nil end
    for i = #spots, 1, -1 do spots[i] = nil end
    for i, archetype in ipairs({ "tradeHub", "refinery", "hideout" }) do
        if not StationSieges.isLost("1:" .. i) then
            docks[#docks + 1] = build(i, archetype)
            spots[#spots + 1] = docks[#docks].position
        end
    end
    StationSieges.enter(game)
end

---@param dock StationDock
---@return number
local function hullOf(dock)
    local health = assert(dock.entity:get(CoreComponents.Health))
    return health:getCurrentHealth() / health:getMaxHealth()
end
---@param dock StationDock
---@param share number
local function setHull(dock, share)
    local health = assert(dock.entity:get(CoreComponents.Health))
    health:setCurrentHealth(health:getMaxHealth() * share)
end
--- Shots until the station has had `n` of them.
---@param dock StationDock
---@param from Entity
---@param n integer
---@param weapon integer|nil
---@return number through what came through the last, before shields
local function shoot(dock, from, n, weapon)
    local through = 0
    local health = assert(dock.entity:get(CoreComponents.Health))
    local defense = assert(dock.entity:get(ConstructComponents.Defense))
    for _ = 1, n do
        through = StationSieges.incoming(dock.entity, from, weapon, 100)
        health:setCurrentHealth(health:getCurrentHealth() - (defense:applyDamage(through)))
    end
    return through
end
---@param seconds number
---@param step? number
local function play(seconds, step)
    step = step or 1
    for _ = 1, math.ceil(seconds / step) do
        rawset(mock, "simTime", (game.simTime or 0) + step)
        StationSieges.update(game, step)
    end
end

print("1. Who can hurt a station")
StationSieges.reset()
Reputation:reset()
arrive()
local hub, refinery = docks[1], docks[2]
local stranger = spawn(nil, "besieger", Position(0, 0, 0), 1).entity
check(StationSieges.incoming(ship, stranger, nil, 100) == 100, "a hit on a ship is left as it is")
check(shoot(hub, stranger, 1) == 0, "ships that only pass by do a station no harm")
check(shoot(hub, ship, 1) == 0 and told("check your fire"), "the player's stray shot does nothing but earn a warning")
local before = #said
shoot(hub, ship, 5)
check(#said == before, "one warning, not one a shot")
check(not Reputation:isHostile(owner), "and no war over it")
StationSieges.agree(game, hub)
check(Reputation:isHostile(owner), "an attack they meant is war at once")
local plain = shoot(hub, ship, 1)
local siegeGun = shoot(hub, ship, 1, Enums.Weapon.Type.Worldscar)
check(plain == 100 and siegeGun == 100 * cfg.weapons.worldscar, "any gun counts, a siege weapon for many times more")
check(shoot(refinery, ship, 1) == 0, "saying yes to one station is not a yes to the next")
local flight = ship:get(ConstructComponents.ShipFlightControl)
if flight then
    flight.siegeRange = 1.6
    check(shoot(hub, ship, 1) == 100 * cfg.anchored, "a Cetus at anchor hits harder")
    flight.siegeRange = nil
end

-- A station is far bigger than guns reach: they measure to its hull
local TurretHitModel = require("Modules.Constructs.Systems.TurretHitModel")
local WeaponSystem = require("Modules.Constructs.Systems.WeaponSystem")
local wide = assert(hub.entity:get(PhysicsComponents.RigidBody))
rawset(wide, "getRadius", function() return 45 end)
check(TurretHitModel.hitChance(ship, hub.entity, 6, nil, nil) > 0.5, "a gun near its hull hits it, however far its middle is")
rawset(wide, "getRadius", function() return 1 end)
check(TurretHitModel.hitChance(ship, hub.entity, 6, nil, nil) < 0.05, "one out of reach of the hull does not")
---@type WeaponContact
local contact = {
    id = hub.entity.id, trackKey = "hub", entity = hub.entity, body = wide:getRigidBody(), enabled = true, team = owner,
    sizeClass = "capital", label = "hub", position = Position(50, 0, 0), healthFraction = 1, frame = 1, reach = 45,
}
check(WeaponSystem:selectPriorityTarget(Position(0, 0, 0), { contact }, 6, nil, nil) == contact, "and turrets pick it as a target")
contact.reach = nil
check(WeaponSystem:selectPriorityTarget(Position(0, 0, 0), { contact }, 6, nil, nil) == nil, "where a ship that far off is out of range")

print("2. Left alone, it mends")
setHull(hub, 0.6)
play(cfg.mends.after - 5, 5)
check(hullOf(hub) <= 0.6 and told("we have lost"), "it calls for help, and is not mended under fire")
play(cfg.mends.over, 20)
check(hullOf(hub) >= 0.999 and StationSieges.states[hub.key] == nil, "an hour of quiet makes it whole")

print("3. Destroyed for good")
Reputation:reset()
PlayerFactories:reset()
PlayerFleet:reset()
ShipInsurance:reset()
local ore = assert(Items:getByName("Duskiron"))
PlayerFactories:hangar(refinery.key):add(ore.id, 50)
local covered = assert(PlayerFleet:commission(assert(Hulls:get(1)), refinery.key))
local bare = assert(PlayerFleet:commission(assert(Hulls:get(2)), refinery.key))
PlayerWallet.balance = 1e6
assert(ShipInsurance:buy(covered, "hull"))
local rich = PlayerWallet.balance
local PlayerCargo = require("Modules.Economy.Managers.PlayerCargo")
MarketSystem:setPlayerAccess({ cargo = function() return PlayerCargo.stock end, hangar = function(key) return key and PlayerFactories:hangar(key) or nil end })
local fee = MarketSystem:placeOrder(refinery.entity, refinery.key, "buy", ore.id, 10, 5).fee
check(PlayerWallet.balance == rich - 50 - fee, "money is held in an order there")
rawset(mock, "homeStation", { key = refinery.key, systemId = 1, name = refinery.label })
StationSieges.agree(game, refinery)
local standing = Reputation:get(owner)
shoot(refinery, ship, 20000, Enums.Weapon.Type.Worldscar)
check(hullOf(refinery) <= 0, "enough of them bring it to nothing")
play(1)
check(StationSieges.isLost(refinery.key) and retired[refinery.entity] == "Wreck of Station 2", "it is a wreck")
check(#docks == 2 and #spots == 2, "and no longer a place to dock")
check(PlayerWallet.balance == rich - fee, "the money held in orders came back")
local parked = PlayerFleet:parkedAt(hub.key)
check(#PlayerFleet:parkedAt(refinery.key) == 0 and PlayerFleet:get(bare.id) == nil, "the ships there are gone")
check(#parked == 1 and parked[1].hullId == covered.hullId, "the insured one is replaced at the next station")
check(PlayerFactories.stations[refinery.key] == nil, "the goods are lost")
local found = 0
for _, d in ipairs(wreck and wreck.drops or {}) do
    if d.id == ore.id then found = found + d.units end
end
check(found > 0 and found < 25, string.format("but for some of them in the wreck (%d of 50)", found))
check(game.homeStation ~= nil and game.homeStation.key == hub.key, "the home station is another now")
check(Reputation:get(owner) < standing and saves == 1, "its owners will not forget it, and it is saved at once")
arrive()
check(#docks == 2 and docks[1].key == "1:1" and docks[2].key == "1:3", "coming back, it is gone, and the others are who they were")
hub = docks[1]
local den = docks[2]

print("4. The last lawful station")
check(StationSieges.isProtected(game, hub) and not StationSieges.isProtected(game, den), "a hideout is nobody's last resort")
StationSieges.agree(game, hub)
shoot(hub, ship, 20000, Enums.Weapon.Type.Worldscar)
check(hullOf(hub) > 0, "nothing takes it all the way")
play(1)
local closed = StationSieges.closedFor(hub.key, game.simTime or 0)
check(closed ~= nil and not StationSieges.isLost(hub.key) and told("crippled"), "it is crippled, and closed")
check(shoot(hub, ship, 1) == 0, "and can't be hurt while it is")
play(cfg.closed / 2, 10)
check(hullOf(hub) > 0.4 and hullOf(hub) < 0.7, "the repairs go on")
play(cfg.closed / 2 + 10, 10)
check(StationSieges.closedFor(hub.key, game.simTime or 0) == nil and hullOf(hub) >= 0.999, "and it opens again, whole")

print("5. A siege")
StationSieges.reset()
arrive()
hub, refinery = docks[1], docks[2]
---@type string
local foe = "p-foe"
for _, polity in ipairs(Polities.list) do
    if polity.kind == Factions.Security and polity.id ~= owner then foe = polity.id end
end
Polities:setStance(owner, foe, "war")
check(StationSieges.enemyOf(1) ~= nil, "a realm at war has enemies")
StationSieges.besiege(game, refinery, foe)
local siege = assert(StationSieges.siege)
play(cfg.besiegers.warning - 2)
check(siege.records == nil and told("is coming for"), "there is a warning first")
play(4)
local fleet = assert(siege.records)
check(#fleet >= cfg.besiegers.ships and fleet[1].faction == foe, string.format("then the fleet comes (%d ships)", #fleet))
check(shoot(refinery, fleet[1].entity, 1) > 0 and shoot(hub, fleet[1].entity, 1) == 0, "it can hurt the station it came for, and no other")
check(StationSieges.job(fleet[1]) ~= nil and StationSieges.besieges(fleet[1]), "its ships stay on the station, and are fair game")
rawset(mock, "docked", refinery)
shoot(refinery, fleet[1].entity, 20000)
check(hullOf(refinery) > 0, "it holds while the player is aboard")
play(1)
check(undocked == 1 and not StationSieges.isLost(refinery.key), "and puts them out")
shoot(refinery, fleet[1].entity, 2000)
play(1)
check(StationSieges.isLost(refinery.key), "then it falls")
play(1)
check(StationSieges.siege == nil and fleet[1].removed == true, "and the fleet goes home")
StationSieges.reset()
arrive()
StationSieges.besiege(game, docks[2], foe)
play(cfg.besiegers.warning + 2)
siege = assert(StationSieges.siege)
rich = PlayerWallet.balance
local liked = Reputation:get(docks[2].faction)
for i, r in ipairs(assert(siege.records)) do r.removed, r.killedByPlayer = true, i <= 2 end
play(1)
check(StationSieges.siege == nil and PlayerWallet.balance == rich + 2 * cfg.besiegers.pay
    and Reputation:get(docks[2].faction) > liked, "a siege broken is paid for, by the ship, and remembered")

StationSieges.reset()
arrive()
rawset(docks[2].entity, "stationArchetype", "garrison")
StationSieges.besiege(game, docks[2], foe)
play(cfg.besiegers.warning + 2)
fleet = assert(assert(StationSieges.siege).records)
local fort, capitals = cfg.besiegers.fortress, 0
for _, r in ipairs(fleet) do capitals = capitals + (r.role == "besiegerCapital" and 1 or 0) end
check(capitals == fort.capitals and #fleet >= fort.ships + fort.capitals, string.format("for a garrison they bring %d ships, %d of them capitals", #fleet, capitals))
check(fleet[1].entity.breakerWard == fort.ward and fleet[2].entity.breakerWard == nil, "the first of those warded against a Worldbreaker")
StationSieges.reset()
arrive()

print("6. Saves")
setHull(docks[2], 0.5)
play(1)
StationSieges.states["9:1"] = { lost = true }
StationSieges.states["9:2"] = { closedUntil = 5000, hull = 0.3 }
local saved = StationSieges.snapshot()
StationSieges.reset()
check(not StationSieges.isLost("9:1"), "a new game has every station")
StationSieges.restore(saved)
check(StationSieges.isLost("9:1") and StationSieges.closedFor("9:2", 4000) == 1000, "what was lost or crippled stays so")
arrive()
check(math.abs(hullOf(docks[2]) - 0.5) < 0.05, "and what was damaged comes back damaged")
StationSieges.reset()

print("7. Contracts, escorts, boards, and relief cleanup")
local ContractBoard = require("Modules.Economy.Managers.ContractBoard")
local ConvoyAction = require("Modules.NPC.Actions.Convoy")
local ConvoyLifecycle = require("Modules.NPC.ConvoyLifecycle")
local Relief = require("Modules.Economy.Managers.Relief")
local Renown = require("Modules.NPC.Renown")
local FactionRanks = require("Modules.NPC.FactionRanks")

---@class (exact) TestContractExtra
---@field itemId integer|nil
---@field units integer|nil
---@field destKey string|nil
---@field destLabel string|nil
---@field destSystem integer|nil
---@field collateral number|nil
---@field ready boolean|nil
---@field expiresAt number|nil
---@field convoy string|nil
---@field escortTo ContractEscortTarget|nil
---@field record NpcRecord|nil

---@param kind ContractKind
---@param issuer StationDock
---@param extra TestContractExtra|nil
---@return Contract
local function makeActiveContract(kind, issuer, extra)
    ---@type string
    local title = string.format("%s test", kind)
    ---@type Contract
    local k = {
        id = ContractBoard.nextId,
        kind = kind,
        title = title,
        reward = 1000,
        issuerKey = issuer.key,
        issuerLabel = issuer.label,
        issuerSystem = 1,
        issuerFaction = issuer.faction,
    }
    if extra then
        k.itemId = extra.itemId
        k.units = extra.units
        k.destKey = extra.destKey
        k.destLabel = extra.destLabel
        k.destSystem = extra.destSystem
        k.collateral = extra.collateral
        k.ready = extra.ready
        k.expiresAt = extra.expiresAt
        k.convoy = extra.convoy
        k.escortTo = extra.escortTo
        k.record = extra.record
    end
    if not k.ready and k.expiresAt == nil then
        k.expiresAt = (game.simTime or 0) + 600
    end
    ContractBoard.nextId = ContractBoard.nextId + 1
    ContractBoard.contracts[#ContractBoard.contracts + 1] = k
    return k
end

-- 7a. Destroyed pirate hideout with no other hideout voids pirate contracts & refunds collateral
StationSieges.reset()
ContractBoard:reset()
Relief:reset()
Reputation:reset()
Renown:reset()
FactionRanks:reset()
said = {}
arrive()
hub, den = docks[1], docks[3]
local pirateProcure = makeActiveContract("procure", den, { itemId = ore.id, units = 5 })
local pirateSmuggle = makeActiveContract("smuggle", den, {
    itemId = ore.id, units = 4, destKey = hub.key, destLabel = hub.label, destSystem = 1, collateral = 1200,
})
local pirateReady = makeActiveContract("raid", den, { ready = true, expiresAt = nil })
PlayerWallet.balance = 5000
local lawfulStandingBefore = Reputation:get(owner)
local renownBefore = Renown.points
local rankMeritBefore = FactionRanks:meritOf(owner)
StationSieges.fall(game, den, "siege")
check(#ContractBoard.contracts == 0, "destroyed sole hideout voids all its pirate contracts instead of moving them to lawful stations")
check(ContractBoard.lifecycleState(pirateProcure) == ContractBoard.State.Void
    and ContractBoard.lifecycleState(pirateSmuggle) == ContractBoard.State.Void
    and ContractBoard.lifecycleState(pirateReady) == ContractBoard.State.Void,
    "active and ready pirate contracts transition to Void")
check(PlayerWallet.balance == 6200, "voided smuggle contract refunds player collateral")
check(Reputation:get(owner) == lawfulStandingBefore and Renown.points == renownBefore
    and FactionRanks:meritOf(owner) == rankMeritBefore,
    "destroyed hideout grants no lawful standing, Renown, or FactionRanks via contracts")
check(told("voided"), "settlement log reports voided contracts")

-- 7b. Destroyed pirate hideout with another open hideout transfers without collapsing
StationSieges.reset()
ContractBoard:reset()
said = {}
arrive()
hub, den = docks[1], docks[3]
local den2 = build(4, "hideout")
docks[#docks + 1] = den2
spots[#spots + 1] = den2.position
local denProcure = makeActiveContract("procure", den, { itemId = ore.id, units = 5 })
local denSmuggle = makeActiveContract("smuggle", den, {
    itemId = ore.id, units = 4, destKey = hub.key, destLabel = hub.label, destSystem = 1, collateral = 1000,
})
StationSieges.fall(game, den, "player")
check(denProcure.issuerKey == den2.key and denProcure.issuerFaction == den2.faction,
    "pirate procurement transfers to another open hideout")
check(denSmuggle.issuerKey == den2.key and denSmuggle.destKey == hub.key and denSmuggle.issuerKey ~= denSmuggle.destKey,
    "pirate smuggle transfers issuer to open hideout without collapsing into destKey")
check(told("transferred to " .. den2.label), "settlement log reports transferred contracts")

-- 7c. Destroyed lawful station with only a player outpost voids contracts (outpost still takes ships/homeStation)
StationSieges.reset()
ContractBoard:reset()
PlayerFleet:reset()
ShipInsurance:reset()
said = {}
for i = #docks, 1, -1 do docks[i] = nil end
for i = #spots, 1, -1 do spots[i] = nil end
local soloLawful = build(1, "tradeHub")
local outpostEntity = env.makeMockShip({ name = "My Outpost", health = 100, shield = 0, sizeClass = "capital",
    pos = { x = 150, y = 0, z = 0 } })
outpostEntity:add(EconomyComponents.Stock())
---@type StationDock
local playerOutpost = {
    entity = outpostEntity, label = "My Outpost", key = "p:1", position = Position(150, 0, 0), radius = 1,
    faction = Factions.Player,
    outpost = {
        id = 1, kind = "depot", name = "My Outpost", systemId = 1, anchorId = "o:1:1",
        position = { x = 150, y = 0, z = 0 }, income = { taxes = 0, sales = 0, purchases = 0 },
    },
}
docks[1], docks[2] = soloLawful, playerOutpost
spots[1], spots[2] = soloLawful.position, playerOutpost.position
StationSieges.enter(game)
local outpostCourier = makeActiveContract("courier", soloLawful, {
    itemId = ore.id, units = 3, destKey = "2:1", destLabel = "Far Hub", destSystem = 2, collateral = 800,
})
local outpostReady = makeActiveContract("procure", soloLawful, { itemId = ore.id, units = 2, ready = true, expiresAt = nil })
local soloInsured = assert(PlayerFleet:commission(assert(Hulls:get(1)), soloLawful.key))
PlayerWallet.balance = 100000
assert(ShipInsurance:buy(soloInsured, "hull"))
local walletBeforeOutpostFall = PlayerWallet.balance
rawset(mock, "homeStation", { key = soloLawful.key, systemId = 1, name = soloLawful.label })
StationSieges.fall(game, soloLawful, "siege")
check(#ContractBoard.contracts == 0
    and ContractBoard.lifecycleState(outpostCourier) == ContractBoard.State.Void
    and ContractBoard.lifecycleState(outpostReady) == ContractBoard.State.Void,
    "contracts never transfer to a player outpost and void cleanly")
check(PlayerWallet.balance == walletBeforeOutpostFall + 800, "voided courier refunds collateral")
check(game.homeStation ~= nil and game.homeStation.key == playerOutpost.key
    and #PlayerFleet:parkedAt(playerOutpost.key) == 1,
    "general refuge() still routes insured ships and homeStation to player outpost")

-- 7d. Board clearing, offer pruning, offerValid, carrying collapse, escort reroute, and Relief cleanup
StationSieges.reset()
ContractBoard:reset()
Relief:reset()
said = {}
arrive()
hub, refinery = docks[1], docks[2]
ContractBoard.boards[refinery.key] = { offers = { { kind = "procure", title = "stale", reward = 100, issuerKey = refinery.key, issuerLabel = refinery.label, issuerSystem = 1 } } }
ContractBoard.boards[refinery.key .. ":survey"] = { offers = { { kind = "survey", title = "stale survey", reward = 100, issuerKey = refinery.key, issuerLabel = refinery.label, issuerSystem = 1 } } }
ContractBoard.boards[hub.key] = {
    offers = {
        { kind = "courier", title = "to fallen", reward = 100, issuerKey = hub.key, issuerLabel = hub.label, issuerSystem = 1, destKey = refinery.key },
        { kind = "escort", title = "escort to fallen", reward = 100, issuerKey = hub.key, issuerLabel = hub.label, issuerSystem = 1,
          escortTo = { kind = "station", key = refinery.key, label = refinery.label, position = refinery.position } },
        { kind = "courier", title = "to safe", reward = 100, issuerKey = hub.key, issuerLabel = hub.label, issuerSystem = 1, destKey = "2:9" },
    },
}
local lawfulProcure = makeActiveContract("procure", refinery, { itemId = ore.id, units = 5 })
local collapseCourier = makeActiveContract("courier", hub, {
    itemId = ore.id, units = 5, destKey = refinery.key, destLabel = refinery.label, destSystem = 1, collateral = 900,
})
local convoyRecord = spawn(nil, "trader", Position(25, 0, 0), 9)
local convoyAct = ConvoyAction({ position = refinery.position, dock = refinery })
convoyRecord.convoy = {
    contract = nil, total = 100, marks = { 0.5 }, nextMark = 1, totalWaves = 1,
    lifecycle = ConvoyLifecycle.create(ConvoyLifecycle.State.Escorting), speed = 5, ambushers = {},
}
convoyRecord.pilot:pushAction(convoyAct)
local rerouteEscort = makeActiveContract("escort", hub, {
    convoy = "Bright Heron",
    escortTo = { kind = "station", key = refinery.key, label = refinery.label, position = refinery.position },
    record = convoyRecord,
})
convoyRecord.convoy.contract = rerouteEscort

Relief.appeals = {
    {
        id = 1, kind = "rebuild", systemId = 1, key = refinery.key, label = refinery.label,
        itemId = ore.id, need = 20, got = 0, funded = 0,
        convoys = { { units = 20, arriveAt = 500, loss = 0.1, cost = 2500 } },
        rivals = 0, severity = 1, owner = owner, postedAt = 10, expiresAt = 1000,
    },
    {
        id = 2, kind = "shortage", systemId = 1, key = refinery.key, label = refinery.label,
        itemId = ore.id, need = 10, got = 0, funded = 0, convoys = {},
        rivals = 0, severity = 1, owner = owner, postedAt = 10, expiresAt = 1000,
    },
    {
        id = 3, kind = "blockade", systemId = 1, key = nil, label = "SiegeHome",
        itemId = nil, need = 5, got = 0, funded = 0, convoys = {},
        rivals = 0, severity = 1, owner = owner, postedAt = 10, expiresAt = 1000,
    },
}
PlayerWallet.balance = 10000
StationSieges.fall(game, refinery, "siege")
check(ContractBoard.boards[refinery.key] == nil and ContractBoard.boards[refinery.key .. ":survey"] == nil,
    "fallen station boards and survey boards are cleared")
check(#ContractBoard.boards[hub.key].offers == 1 and ContractBoard.boards[hub.key].offers[1].destKey == "2:9",
    "offers on other boards referencing fallen station are pruned")
check(not ContractBoard:offerValid(game, hub, {
    kind = "courier", title = "check", reward = 100, postedAt = game.simTime,
    issuerKey = hub.key, issuerLabel = hub.label, issuerSystem = 1, destKey = refinery.key,
}), "offerValid rejects lost destination keys")
check(lawfulProcure.issuerKey == hub.key, "lawful contract transfers to open lawful NPC refuge")
check(ContractBoard.lifecycleState(collapseCourier) == ContractBoard.State.Void,
    "carrying contract that would collapse issuerKey == destKey voids cleanly")
check(rerouteEscort.escortTo ~= nil and rerouteEscort.escortTo.key == hub.key
    and convoyAct.to.dock == hub and convoyAct.to.position == hub.position,
    "active escort reroutes both escortTo and Convoy action target to lawful NPC refuge")
check(#Relief.appeals == 1 and Relief.appeals[1].kind == "blockade",
    "rebuild and shortage Relief appeals for fallen station close while blockade appeal stays")
check(PlayerWallet.balance == 10000 + 900 + 2500,
    "both voided courier collateral and unarrived Relief convoy cost are refunded")
check(told("rerouted to " .. hub.label) and told("relief appeal"),
    "settlement log reports rerouted escorts and cancelled relief appeals")

-- 7e. Active escort with no NPC refuge abandons convoy & voids contract; Convoy:onUpdate guards lost dock
StationSieges.reset()
ContractBoard:reset()
said = {}
for i = #docks, 1, -1 do docks[i] = nil end
for i = #spots, 1, -1 do spots[i] = nil end
local soloTarget = build(2, "refinery")
docks[1], docks[2] = soloTarget, playerOutpost
spots[1], spots[2] = soloTarget.position, playerOutpost.position
StationSieges.enter(game)
local doomedConvoy = spawn(nil, "trader", Position(99, 0, 0), 11)
local doomedAct = ConvoyAction({ position = soloTarget.position, dock = soloTarget })
doomedConvoy.convoy = {
    contract = nil, total = 50, marks = { 0.5 }, nextMark = 1, totalWaves = 1,
    lifecycle = ConvoyLifecycle.create(ConvoyLifecycle.State.Escorting), speed = 5, ambushers = {},
}
doomedConvoy.pilot:pushAction(doomedAct)
local doomedEscort = makeActiveContract("escort", soloTarget, {
    convoy = "Quiet Mule",
    escortTo = { kind = "station", key = soloTarget.key, label = soloTarget.label, position = soloTarget.position },
    record = doomedConvoy,
})
doomedConvoy.convoy.contract = doomedEscort
StationSieges.fall(game, soloTarget, "siege")
check(ContractBoard.lifecycleState(doomedEscort) == ContractBoard.State.Void and #ContractBoard.contracts == 0,
    "escort with no NPC refuge voids contract")
check(ConvoyLifecycle.isAbandoned(doomedConvoy.convoy) and doomedEscort.record == nil,
    "escort with no NPC refuge transitions convoy to Abandoned and releases it")

-- Direct guard check on Convoy:onUpdate against a lost dock
local guardConvoy = spawn(nil, "trader", soloTarget.position, 12)
local guardAct = ConvoyAction({ position = soloTarget.position, dock = soloTarget })
guardConvoy.convoy = {
    contract = nil, total = 10, marks = { 0.5 }, nextMark = 1, totalWaves = 1,
    lifecycle = ConvoyLifecycle.create(ConvoyLifecycle.State.Escorting), speed = 5, ambushers = {},
}
guardConvoy.pilot:pushAction(guardAct)
local dockedAtWreck = false
---@class (exact) StationSiegeMockNpcSystem : NpcSystem
---@field __index? StationSiegeMockNpcSystem
local StationSiegeMockNpcSystemMT = {}
StationSiegeMockNpcSystemMT.__index = StationSiegeMockNpcSystemMT

local fakeCtx = setmetatable({
    canDock = function() return true end,
    dock = function() dockedAtWreck = true end,
}, StationSiegeMockNpcSystemMT)
guardAct:onUpdate(guardConvoy, fakeCtx, 1.0)
check(not dockedAtWreck and ConvoyLifecycle.isAbandoned(guardConvoy.convoy) and guardConvoy.pilot:isIdle(),
    "Convoy:onUpdate abandons and finishes instead of docking at a lost station")
StationSieges.reset()
ContractBoard:reset()
Relief:reset()

print("8. Cross-system fallback for crewed ships and insured replacements")
local CrewedShips = require("Modules.Economy.Managers.CrewedShips")
local GalaxyEconomy = require("Modules.Economy.Managers.GalaxyEconomy")
local PlayerForces = require("Modules.Economy.Managers.PlayerForces")
local PlayerStations = require("Modules.Economy.Managers.PlayerStations")
local K = PlayerForces.Kind

---@param sKey string
---@param systemId integer
---@param label string
---@param isHideout? boolean
---@return GalaxyLedger
local function mockLedger(sKey, systemId, label, isHideout)
    ---@type GalaxyLedger
    local ledger = {
        systemId = systemId,
        label = label,
        isHideout = isHideout,
        at = 0,
        stock = {},
        target = {},
        recipes = {},
        seed = 1,
    }
    GalaxyEconomy.stations[sKey] = ledger
    return ledger
end

-- 8a. Last friendly station falls; skips hideouts, destroyed outposts, and lost stations,
-- relocates crewed ships and parked insured hulls to surviving GalaxyEconomy station.
StationSieges.reset()
PlayerForces:reset()
PlayerFleet:reset()
ShipInsurance:reset()
PlayerStations:reset()
GalaxyEconomy.stations = {}
rawset(mock, "homeStation", nil)
said = {}
for i = #docks, 1, -1 do docks[i] = nil end
for i = #spots, 1, -1 do spots[i] = nil end
local soloFrontier = build(1, "tradeHub")
local soloHideout = build(3, "hideout")
docks[1], docks[2] = soloFrontier, soloHideout
spots[1], spots[2] = soloFrontier.position, soloHideout.position
StationSieges.enter(game)

-- Distractors that must be skipped
StationSieges.states["2:0"] = { lost = true }
mockLedger("2:0", 2, "Lost Hub")
mockLedger("2:1", 2, "Pirate Den", true)
mockLedger("2:2", 2, "Haven Exchange")
mockLedger("3:1", 3, "Farther Port")
PlayerStations.stations[1] = {
    id = 1, kind = "depot", name = "Ruined Outpost", systemId = 2, anchorId = "o:2:1",
    position = { x = 0, y = 0, z = 0 }, defense = { destroyed = true },
    income = { taxes = 0, sales = 0, purchases = 0 },
}

PlayerWallet.balance = 1e7
local crewInsuredShip = assert(PlayerFleet:commission(assert(Hulls:getByName("Behemoth")), soloFrontier.key))
assert(ShipInsurance:buy(crewInsuredShip, "hull"))
local crewUninsuredShip = assert(PlayerFleet:commission(assert(Hulls:getByName("Scarab")), soloFrontier.key))
local parkedInsuredShip = assert(PlayerFleet:commission(assert(Hulls:getByName("Harpy")), soloFrontier.key))
assert(ShipInsurance:buy(parkedInsuredShip, "hull"))

assert(PlayerForces:hire(K.Trader, 1, soloFrontier.key, 0, crewInsuredShip))
assert(PlayerForces:hire(K.Trader, 1, soloFrontier.key, 0, crewUninsuredShip))
assert(PlayerForces:hire(K.Trader, 1, soloFrontier.key, 0))

StationSieges.fall(game, soloFrontier, "siege")
check(#PlayerFleet:parkedAt(soloFrontier.key) == 0,
    "zero ships remain or commission at destroyed frontier station")
check(#PlayerFleet:parkedAt("2:0") == 0 and #PlayerFleet:parkedAt("2:1") == 0 and #PlayerFleet:parkedAt("p:1") == 0,
    "lost stations, pirate hideouts, and destroyed outposts are skipped as fallback")
local atHaven = PlayerFleet:parkedAt("2:2")
check(#atHaven == 3 and crewInsuredShip.stationKey == "2:2" and crewUninsuredShip.stationKey == "2:2",
    "both crewed ships and parked insured replacement land at surviving cross-system fallback")
check(crewInsuredShip.crewId == nil and crewUninsuredShip.crewId == nil,
    "relocated crewed ships are cleanly detached from departed crews")
check(told("2 crewed ships relocated to Haven Exchange."),
    "settlement log reports relocated crewed ships with destination station name")
check(told("1 ship insured: a bare hull for each is waiting at Haven Exchange."),
    "settlement log reports insured replacement at cross-system fallback")
check(told("3 crews left your service: no berths for them."),
    "settlement log still reports crew berth departures")

-- 8b. Priority: game.homeStation > surviving PlayerStations outpost (lowest id) > GalaxyEconomy
StationSieges.reset()
PlayerForces:reset()
PlayerFleet:reset()
ShipInsurance:reset()
PlayerStations:reset()
GalaxyEconomy.stations = {}
said = {}
for i = #docks, 1, -1 do docks[i] = nil end
for i = #spots, 1, -1 do spots[i] = nil end
local outpostTestDock = build(1, "tradeHub")
docks[1] = outpostTestDock
spots[1] = outpostTestDock.position
StationSieges.enter(game)
PlayerStations.stations[5] = {
    id = 5, kind = "depot", name = "Outpost Five", systemId = 2, anchorId = "o:2:5",
    position = { x = 0, y = 0, z = 0 }, income = { taxes = 0, sales = 0, purchases = 0 },
}
PlayerStations.stations[2] = {
    id = 2, kind = "depot", name = "Outpost Two", systemId = 3, anchorId = "o:3:2",
    position = { x = 0, y = 0, z = 0 }, income = { taxes = 0, sales = 0, purchases = 0 },
}
mockLedger("4:1", 4, "Distant Hub")
rawset(mock, "homeStation", { key = "4:1", systemId = 4, name = "Distant Hub" })
local homeShip = assert(PlayerFleet:commission(assert(Hulls:getByName("Behemoth")), outpostTestDock.key))
assert(PlayerForces:hire(K.Trader, 1, outpostTestDock.key, 0, homeShip))
StationSieges.fall(game, outpostTestDock, "siege")
check(homeShip.stationKey == "4:1" and told("1 crewed ship relocated to Distant Hub."),
    "valid cross-system game.homeStation takes priority as fallback")

-- Now without homeStation, lowest-id surviving PlayerStation takes priority over GalaxyEconomy
StationSieges.reset()
PlayerForces:reset()
PlayerFleet:reset()
ShipInsurance:reset()
rawset(mock, "homeStation", nil)
said = {}
for i = #docks, 1, -1 do docks[i] = nil end
for i = #spots, 1, -1 do spots[i] = nil end
local outpostTestDock2 = build(2, "refinery")
docks[1] = outpostTestDock2
spots[1] = outpostTestDock2.position
StationSieges.enter(game)
local outpostShip = assert(PlayerFleet:commission(assert(Hulls:getByName("Behemoth")), outpostTestDock2.key))
assert(PlayerForces:hire(K.Trader, 1, outpostTestDock2.key, 0, outpostShip))
StationSieges.fall(game, outpostTestDock2, "siege")
check(outpostShip.stationKey == "p:2" and told("1 crewed ship relocated to Outpost Two."),
    "lowest-id surviving player outpost is selected deterministically over GalaxyEconomy")

-- 8c. No surviving friendly station anywhere in the galaxy
StationSieges.reset()
PlayerForces:reset()
PlayerFleet:reset()
ShipInsurance:reset()
PlayerStations:reset()
GalaxyEconomy.stations = {}
rawset(mock, "homeStation", nil)
said = {}
for i = #docks, 1, -1 do docks[i] = nil end
for i = #spots, 1, -1 do spots[i] = nil end
local lastStation = build(1, "tradeHub")
local lastHideout = build(3, "hideout")
docks[1], docks[2] = lastStation, lastHideout
spots[1], spots[2] = lastStation.position, lastHideout.position
StationSieges.enter(game)
mockLedger("2:9", 2, "Only Hideout", true)
PlayerStations.stations[9] = {
    id = 9, kind = "depot", name = "Broken Base", systemId = 2, anchorId = "o:2:9",
    position = { x = 0, y = 0, z = 0 }, defense = { destroyed = true },
    income = { taxes = 0, sales = 0, purchases = 0 },
}

PlayerWallet.balance = 1e7
local doomedInsured = assert(PlayerFleet:commission(assert(Hulls:getByName("Behemoth")), lastStation.key))
assert(ShipInsurance:buy(doomedInsured, "hull"))
local doomedUninsured = assert(PlayerFleet:commission(assert(Hulls:getByName("Scarab")), lastStation.key))
local doomedParked = assert(PlayerFleet:commission(assert(Hulls:getByName("Harpy")), lastStation.key))
assert(ShipInsurance:buy(doomedParked, "hull"))

assert(PlayerForces:hire(K.Trader, 1, lastStation.key, 0, doomedInsured))
assert(PlayerForces:hire(K.Trader, 1, lastStation.key, 0, doomedUninsured))
assert(PlayerForces:hire(K.Trader, 1, lastStation.key, 0))

StationSieges.fall(game, lastStation, "siege")
check(#PlayerFleet:parkedAt(lastStation.key) == 0,
    "no surviving station: zero insured replacements commissioned at destroyed key")
check(PlayerFleet:get(doomedInsured.id) == nil and PlayerFleet:get(doomedUninsured.id) == nil
    and PlayerFleet:get(doomedParked.id) == nil,
    "no surviving station: destroyed crewed and parked ships are removed cleanly")
local ghostShips = 0
for id in pairs(PlayerFleet.ships) do
    if id ~= PlayerFleet.activeId then ghostShips = ghostShips + 1 end
end
check(ghostShips == 0, "no surviving station: zero ghost replacement ships commissioned anywhere")
check(told("2 crewed ships lost with it: no surviving station to relocate to."),
    "no surviving station: lost crewed ships are logged distinctly from crew departures")
check(told("3 crews left your service: no berths for them."),
    "no surviving station: crew departures are still logged")

-- 8d. CrewedShips.lose / PlayerForces:remove lost-station guard and destKey override
StationSieges.reset()
PlayerForces:reset()
PlayerFleet:reset()
ShipInsurance:reset()
StationSieges.states["5:1"] = { lost = true }
local guardedShip = assert(PlayerFleet:commission(assert(Hulls:getByName("Behemoth")), "5:1"))
assert(ShipInsurance:buy(guardedShip, "hull"))
local guardedUnit = assert(PlayerForces:hire(K.Trader, 5, "5:1", 0, guardedShip))
PlayerForces:remove(guardedUnit.id)
check(#PlayerFleet:parkedAt("5:1") == 0 and PlayerFleet:get(guardedShip.id) == nil,
    "PlayerForces:remove skips commissioning at a station marked lost by StationSieges.isLost")

local redirectedShip = assert(PlayerFleet:commission(assert(Hulls:getByName("Behemoth")), "5:1"))
assert(ShipInsurance:buy(redirectedShip, "hull"))
local redirectedUnit = assert(PlayerForces:hire(K.Trader, 5, "5:1", 0, redirectedShip))
CrewedShips.lose(redirectedUnit, "5:2")
local atRedirect = PlayerFleet:parkedAt("5:2")
check(#atRedirect == 1 and atRedirect[1].hullId == redirectedShip.hullId,
    "CrewedShips.lose commissions insured replacement at explicit live destKey")

StationSieges.reset()
PlayerForces:reset()
PlayerFleet:reset()
ShipInsurance:reset()
PlayerStations:reset()
GalaxyEconomy.stations = {}
rawset(mock, "homeStation", nil)

print(string.format("test-station-sieges: %d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
