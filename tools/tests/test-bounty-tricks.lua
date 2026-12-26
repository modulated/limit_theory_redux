--[[----------------------------------------------------------------------------
  test-bounty-tricks: what a bounty target does besides shoot, and what a hunt
  turns out to be (Modules.NPC.BountyTricks): cloaking among false copies,
  calling for help, mines and cover, escorts that hold its shield, overloaded
  guns, turrets, a drone swarm; a last stand, a mirror shield, a jammed slot (Modules.NPC.BountyMoves); a bribe, a robbery, a setup.
----------------------------------------------------------------------------]]

---@type string
local repoRoot = (function()
    local thisFile = debug.getinfo(1, "S").source:gsub("^@", "")
    return thisFile:match("^(.*)[/\\]tools[/\\]tests[/\\]test%-bounty%-tricks%.lua$") or "."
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

HeadlessEnv.setPreload("Modules.Constructs.Managers.ArmedShipBuilder", function()
    return { destroy = function() end }
end)

local BountyBoard = require("Modules.Economy.Managers.BountyBoard")
local BountyTricks = require("Modules.NPC.BountyTricks")
local Common = require("Modules.NPC.Encounters.Common")
local ConstructComponents = require("Modules.Constructs.Components")
local CoreComponents = require("Modules.Core.Components")
local Factions = require("Modules.NPC.Factions")
local GalaxyGenerator = require("Modules.Navigation.Managers.GalaxyGenerator")
local GravityWellSystem = require("Modules.Physics.Systems.GravityWellSystem")
local NpcComponents = require("Modules.NPC.Components")
local NpcSystem = require("Modules.NPC.Systems.NpcSystem")
local PhysicsComponents = env.PhysicsComponents
local PlayerWallet = require("Modules.Economy.Managers.PlayerWallet")
local Polities = require("Modules.NPC.Polities")
local PlayerFleet = require("Modules.Constructs.Managers.PlayerFleet")
local ActionBar = require("Modules.Constructs.Managers.ActionBar")
local ModuleTraits = require("Modules.Constructs.Systems.ModuleTraits")
local SlotJam = require("Modules.Constructs.Managers.SlotJam")
local ScaleConfig = require("Config.Gen.UniverseScaleConfig")
local SignalTracker = require("Modules.Sensors.SignalTracker")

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

local galaxy = GalaxyGenerator:generate(707, { position = Position(0, 0, 0), name = "BountyHome" },
    ScaleConfig.universe, Config.game.galaxy)
Polities:generate(galaxy, 707, 1, 1)
local tricks, events = Config.game.bounties.tricks, Config.game.bounties.events
math.randomseed(5)

---@type table<string, number>
local stats = {}
local ship = env.makeMockShip({ name = "Hunter", health = 400, shield = 100, armor = 0, sizeClass = "medium" })
local mock = env.makeMockGame({ playerShip = ship, seed = 733, currentSystemId = 1 })
---@type Entity|nil
local released
-- What stands for a ship's guns: whether they may fire
---@class (exact) BountyTrickMockBattery : WeaponBattery
---@field __index? BountyTrickMockBattery
local BountyTrickMockBatteryMT = {}
BountyTrickMockBatteryMT.__index = BountyTrickMockBatteryMT
local live = {} ---@type table<WeaponBattery, boolean>
---@param active boolean
function BountyTrickMockBatteryMT:setAIActive(active) live[self] = active end
rawset(mock, "galaxy", galaxy)
rawset(mock, "isTravelGame", function() return true end)
---@param _ HeadlessMockGame
---@param key string
---@param default? number
---@return number
rawset(mock, "fitStat", function(_, key, default) return stats[key] or default or 0 end)
rawset(mock, "refreshHostilities", function() end)
rawset(mock, "labeledEntities", {})
rawset(mock, "isTarget", function() return true end)
---@param _ HeadlessMockGame
---@param entity Entity
rawset(mock, "releaseTarget", function(_, entity) released = entity end)
HeadlessEnv.setGlobal("Meridian", mock)

-- A stand-in for the system's ships: records on mock entities
---@class (exact) BountyTrickMockHandle : ConstructHandle
---@field __index? BountyTrickMockHandle
local BountyTrickMockHandleMT = {}
BountyTrickMockHandleMT.__index = BountyTrickMockHandleMT

---@class (exact) BountyTrickMockLabel : WorldLabel
---@field __index? BountyTrickMockLabel
local BountyTrickMockLabelMT = {}
BountyTrickMockLabelMT.__index = BountyTrickMockLabelMT

---@class (exact) BountyTrickMockNpcSystem : NpcSystem
---@field __index? BountyTrickMockNpcSystem
local BountyTrickMockNpcSystemMT = {}
BountyTrickMockNpcSystemMT.__index = BountyTrickMockNpcSystemMT

---@type NpcRecord[]
local ships = {}
---@param role string
---@param at NpcPoint|Position
---@param _seed integer|nil
---@param overrides NpcRoleStats|nil
---@return NpcRecord
local function spawn(_, role, at, _seed, overrides)
    local def = Config.game.npc.roles[role]
    local mockShip = env.makeMockShip({ name = role, health = overrides and overrides.maxHealth or def.maxHealth,
        shield = def.maxShield or 0, sizeClass = def.sizeClass, pos = { x = at.x, y = at.y, z = at.z } })
    local body = assert(mockShip:get(PhysicsComponents.RigidBody))
    local handle = setmetatable({ entity = mockShip }, BountyTrickMockHandleMT)
    local entry = setmetatable({ entity = mockShip, label = def.label }, BountyTrickMockLabelMT)
    ---@type NpcRecord
    local record = {
        faction = overrides and overrides.faction or Factions.here(def.faction or Factions.Pirate), role = role,
        toughness = 1, handle = handle, entity = mockShip, body = body:getRigidBody(),
        pilot = NpcComponents.Pilot(role, def), battery = setmetatable({}, BountyTrickMockBatteryMT), cargo = { count = 0, capacity = 1 },
        label = def.label or role, labelEntry = entry,
    }
    ships[#ships + 1] = record
    return record
end
local gate = { position = Position(300, 0, 0), radius = 5, destination = { id = 2, name = "Elsewhere" } }
local npcs = setmetatable({
    records = ships,
    playerDetection = 1,
    playerHidden = false,
    spawn = spawn,
    places = { gates = { gate }, belts = {} },
    ---@param _ BountyTrickMockNpcSystem
    ---@param at Position
    ---@return Position
    near = function(_, at) return at end,
    assignGuard = NpcSystem.assignGuard,
    isFighting = NpcSystem.isFighting,
    isAttacking = NpcSystem.isAttacking,
    ---@param _ BountyTrickMockNpcSystem
    ---@param record NpcRecord
    remove = function(_, record) record.removed = true end,
    game = mock,
}, BountyTrickMockNpcSystemMT)
rawset(mock, "npcs", npcs)
local game = mock

-- Things in space without an engine to draw them
---@param at NpcPoint
---@return Entity entity, RigidBody body
local function thing(at)
    local entity = env.makeMockShip({ name = "Thing", pos = at })
    return entity, assert(entity:get(PhysicsComponents.RigidBody)):getRigidBody()
end
BountyTricks.createCopy, BountyTricks.createMine = thing, thing
---@param at NpcPoint
---@return Entity
BountyTricks.createGlow = function(at) return (thing(at)) end
BountyTricks.destroyEntity = function() end
-- The beams of a shield link
---@class (exact) BountyTrickMockBeam : MiningBeam
---@field __index? BountyTrickMockBeam
local BountyTrickMockBeamMT = {}
BountyTrickMockBeamMT.__index = BountyTrickMockBeamMT
local beams = 0
function BountyTrickMockBeamMT:start() beams = beams + 1 end
function BountyTrickMockBeamMT:stop() beams = beams - 1 end
function BountyTrickMockBeamMT:update() end
---@return BountyTrickMockBeam
BountyTricks.createTether = function() return setmetatable({}, BountyTrickMockBeamMT) end
local blasts = 0
BountyTricks.blast = function() blasts = blasts + 1 end

---@param n number
local function clock(n) rawset(mock, "simTime", n) end
---@param entity Entity
---@param share number
local function hurt(entity, share)
    local health = assert(entity:get(CoreComponents.Health))
    health:setCurrentHealth(health:getMaxHealth() * share)
end
---@param word string
---@return boolean
local function told(word)
    for _, m in ipairs(mock.messages) do
        if m.text:find(word, 1, true) or (m.title and m.title:find(word, 1, true)) then return true end
    end
    return false
end
---@param record NpcRecord
local function kill(record)
    hurt(record.entity, 0)
    record.dead = true
end
--- A name whose one trick is `trick`.
---@param trick BountyTrick
---@return string
local function nameWith(trick)
    for i = 1, 200 do
        local name = "Grim " .. i
        if BountyBoard.tricksOf({ callsign = name, tier = 3 })[1] == trick then return name end
    end
    error("no name with " .. trick)
end
--- A fresh hunt on its own: its target 3 from the player.
---@param trick BountyTrick
---@param event BountyEvent|nil
---@return BountyContract contract, NpcRecord record
local function hunt(trick, event)
    BountyTricks.reset()
    BountyBoard:reset()
    SignalTracker:reset()
    for i = #ships, 1, -1 do ships[i] = nil end
    for i = #mock.messages, 1, -1 do mock.messages[i] = nil end
    clock(100)
    hurt(ship, 1)
    local record = spawn(nil, "pirateRaider", { x = 3, y = 0, z = 0 })
    ---@type BountyContract
    local contract = { tier = 3, tierName = "Rogue", callsign = nameWith(trick), kind = "Pirate", reward = 5000,
        systemId = 1, record = record, event = event }
    BountyBoard.contracts[1] = contract
    return contract, record
end

print("1. Who does what")
---@param name string
---@param tier integer
---@param nemesis BountyNemesis|nil
---@return BountyTrick[]
local function of(name, tier, nemesis) return BountyBoard.tricksOf({ callsign = name, tier = tier, nemesis = nemesis }) end
---@type BountyNemesis
local nemesis = { callsign = "Red Marl", tier = 7, escapes = 1, wins = 0 }
local wanted, right, more = { 0, 0, 1, 1, 2, 2, 3 }, true, true
for tier, count in ipairs(wanted) do
    right = right and #of("Red Marl", tier) == count
    more = more and #of("Red Marl", tier, nemesis) == count + 1
end
check(right, "none for Petty and Scoundrel, 1 for Rogue and Notorious, 2 for Marauder and Kingpin, 3 for a Dreadnought")
check(more, "a nemesis one more, at any rank")
local seen = {} ---@type table<BountyTrick, integer>
local twice, linkless = false, true
for i = 1, 700 do
    local three = of("Name " .. i, 7)
    seen[three[1]] = (seen[three[1]] or 0) + 1
    twice = twice or three[1] == three[2] or three[2] == three[3] or three[1] == three[3]
    linkless = linkless and of("Name " .. i, 2, nemesis)[1] ~= "link"
end
local rarest = math.huge
for _, trick in ipairs({ "vanish", "help", "traps", "link", "overload", "turrets", "swarm",
    "last", "mirror", "jam" }) do
    rarest = math.min(rarest, seen[trick] or 0)
end
check(rarest > 45, string.format("each of the ten is common (the rarest first in %d of 700)", rarest))
check(not twice, "never the same one twice")
check(linkless, "no shield link for one without escorts")
local pair, again = of("Red Marl", 7), of("Red Marl", 7)
check(pair[1] == again[1] and pair[2] == again[2] and pair[3] == again[3], "always the same for a name")

print("2. Vanishing")
local _, record = hunt("vanish")
BountyTricks.update(game, 0.1)
check(not BountyTricks.hidden(record), "unhurt, it stays")
hurt(record.entity, tricks.vanish.hull - 0.01)
BountyTricks.update(game, 0.1)
check(BountyTricks.hidden(record) and #BountyTricks.copies() == tricks.vanish.copies, "hurt, it hides among copies")
check(released == record.entity, "and the player's lock on it is gone")
local copy = assert(BountyTricks.copies()[1])
local was = copy.body:getPos()
local wasX, wasZ = was.x, was.z
BountyTricks.update(game, 1)
local is = copy.body:getPos()
check(is.x ~= wasX or is.z ~= wasZ, "the copies drift")
local track = SignalTracker:ensure(copy.key, "ship", copy.entity, 1)
check(BountyTricks.scanned(game, track) and #BountyTricks.copies() == tricks.vanish.copies - 1, "scanned, a copy is nothing")
check(BountyTricks.hidden(record), "and the rest go on")
check(BountyTricks.pulsed(game) and not BountyTricks.hidden(record) and #BountyTricks.copies() == 0, "a pulse finds it")
BountyTricks.update(game, 0.1)
check(not BountyTricks.hidden(record), "it can't do it again at once")
clock(100 + tricks.vanish.every + 1)
BountyTricks.update(game, 0.1)
track = SignalTracker:ensure(SignalTracker.shipKey(record.entity), "ship", record.entity, 1)
check(BountyTricks.hidden(record) and not BountyTricks.scanned(game, track) and not BountyTricks.hidden(record),
    "a scan of the right one finds it too")
clock(300)
BountyTricks.update(game, 0.1)
check(not BountyTricks.hidden(record), string.format("%d times at most", tricks.vanish.times))

print("3. Calling for help")
_, record = hunt("help")
hurt(record.entity, tricks.help.hull)
BountyTricks.update(game, 0.1)
check(told("CALLING FOR HELP") and #ships == 1, "it calls")
clock(100 + tricks.help.takes)
BountyTricks.update(game, 0.1)
check(#ships == 1 + tricks.help.ships and npcs:isAttacking(ships[2], ship) and ships[2].charge == record,
    "and they come for the player, and stay with it")
clock(200)
BountyTricks.update(game, 0.1)
clock(300)
BountyTricks.update(game, 0.1)
check(#ships == 1 + tricks.help.ships, "once")
_, record = hunt("help")
hurt(record.entity, tricks.help.hull)
BountyTricks.update(game, 0.1)
stats.hush = 1
BountyTricks.update(game, 0.1)
stats.hush = nil
clock(200)
BountyTricks.update(game, 0.1)
check(told("jammed") and #ships == 1, "jammed, nobody comes")

print("4. Mines and cover")
_, record = hunt("traps")
hurt(record.entity, tricks.traps.hull)
BountyTricks.update(game, 0.1)
check(#BountyTricks.mines == 1 and #mock.labeledEntities == 1, "it drops a mine")
BountyTricks.update(game, 0.1)
check(#BountyTricks.mines == 1, "one at a time")
local mine = assert(BountyTricks.mines[1])
mine.body:setPos(Position(tricks.traps.wakes * 0.9, 0, 0))
clock(100 + tricks.traps.arms)
BountyTricks.update(game, 1)
local closer = mine.body:getPos()
check(closer.x < tricks.traps.wakes * 0.9 and closer.x > 0, "live, it creeps after the ship")
mine.body:setPos(Position(tricks.traps.blast * 0.5, 0, 0))
BountyTricks.update(game, 0.1)
local defense, health = assert(ship:get(ConstructComponents.Defense)), assert(ship:get(CoreComponents.Health))
check(blasts == 1 and #BountyTricks.mines == 0 and #mock.labeledEntities == 0, "and goes off beside it")
check(defense:getCurrentShield() + health:getCurrentHealth() < 499, "hurting it")
clock(120)
BountyTricks.update(game, 0.1)
clock(120 + tricks.traps.lasts + 1)
hurt(record.entity, 1)
BountyTricks.update(game, 0.1)
check(#BountyTricks.mines == 0, "the others burn out")
local planet = env.makeMockShip({ name = "Planet", pos = { x = 40, y = 0, z = 0 } })
assert(planet:get(PhysicsComponents.Transform)):setScale(2)
GravityWellSystem.zones = { { entity = planet, zoneEntity = planet, parentEntity = planet, parentName = "Marl", zoneType = "planet", radius = 20 } }
hurt(record.entity, tricks.traps.coverHull)
BountyTricks.update(game, 0.1)
GravityWellSystem.zones = {}
local action = assert(record.pilot:currentAction())
check(told("gravity well") and action:getName() == "Running for cover", "badly hurt, it runs for a gravity well")

print("5. Escorts that hold its shield")
---@param entity Entity
---@return DefenseComponent
local function shieldOf(entity) return assert(entity:get(ConstructComponents.Defense)) end
_, record = hunt("link")
local guard = spawn(nil, "pirate", { x = 3.5, y = 0, z = 0 })
npcs:assignGuard(guard, record)
local held = shieldOf(record.entity)
BountyTricks.update(game, 0.1)
check(beams == 0 and not told("SHIELD LINK"), "nothing shows before the fight")
held:setCurrentShield(1)
BountyTricks.update(game, 0.1)
check(held:getCurrentShield() == held:getMaxShield() and beams == 1 and told("SHIELD LINK"), "hit, its escort holds it up")
guard.body:setPos(Position(3 + tricks.link.reach * 1.3, 0, 0))
held:setCurrentShield(1)
BountyTricks.update(game, 0.1)
check(held:getCurrentShield() == 1 and beams == 0 and told("too far from its escorts"), "not from too far away")
guard.body:setPos(Position(3.5, 0, 0))
BountyTricks.update(game, 0.1)
check(held:getCurrentShield() == held:getMaxShield() and beams == 1, "back beside it, again")
kill(guard)
held:setCurrentShield(1)
BountyTricks.update(game, 0.1)
check(held:getCurrentShield() == 1 and beams == 0 and told("escorts of"), "and not once they are dead")

print("6. Overloaded guns")
_, record = hunt("overload")
local guns = assert(record.battery)
record.entity:add(ConstructComponents.ShipFlightControl())
local flight = assert(record.entity:get(ConstructComponents.ShipFlightControl))
BountyTricks.update(game, 0.1)
clock(100 + tricks.overload.first)
BountyTricks.update(game, 0.1)
check(live[guns] == nil and not told("OVERLOADING"), "unhurt, it only shoots")
hurt(record.entity, 0.95)
BountyTricks.update(game, 0.1)
clock(120)
BountyTricks.update(game, 0.1)
check(not live[guns] and told("GUNS OVERLOADING"), "in the fight it holds its fire to charge, and says so")
clock(120 + tricks.overload.charge)
BountyTricks.update(game, 0.1)
check(live[guns] and flight.weaponOverclockDmg == tricks.overload.power, "then everything at once")
clock(130)
BountyTricks.update(game, 0.1)
check(not live[guns] and flight.weaponOverclockDmg == nil and flight.damageBarrierMult == tricks.overload.soft, "spent, it is weak")
clock(130 + tricks.overload.weak)
BountyTricks.update(game, 0.1)
check(live[guns] and flight.damageBarrierMult == nil, "and then itself again")
clock(130 + tricks.overload.weak + tricks.overload.every)
BountyTricks.update(game, 0.1)
check(not live[guns], "and does it again")

print("7. Turrets")
_, record = hunt("turrets")
BountyTricks.update(game, 0.1)
local set = tricks.turrets.perTier[3]
check(#ships == 1 + set and ships[2].role == "pirateGun" and ships[2].faction == record.faction and told("GUN TURRETS"),
    "found, it has guns round it")
local job = assert(ships[2].mind)(ships[2], npcs)
check(job:getName() == "Attacking", "that shoot at the player")
kill(ships[2])
BountyTricks.update(game, 0.1)
check(not told("turrets are down"), "one down is not all")
for i = 3, #ships do kill(ships[i]) end
BountyTricks.update(game, 0.1)
check(told("turrets are down") and #ships == 1 + set, "all down, that is that")
_, record = hunt("turrets")
BountyTricks.update(game, 0.1)
kill(record)
BountyTricks.update(game, 0.1)
local gun = ships[2]
check(live[assert(gun.battery)] == false and assert(gun.mind)(gun, npcs):getName() == "Standing watch" and not gun.removed,
    "without it they go dark")
gun.body:setPos(Position(tricks.turrets.arrives * 1.1, 0, 0))
BountyTricks.update(game, 0.1)
check(gun.removed == true and not ships[3].removed, "and go once they are far off")

print("8. A drone swarm")
_, record = hunt("swarm")
shieldOf(ship):setCurrentShield(shieldOf(ship):getMaxShield())
hurt(record.entity, tricks.swarm.hull)
BountyTricks.update(game, 0.1)
check(#ships == 1 + tricks.swarm.count and ships[2].minor == true and told("DRONE SWARM"), "hurt, it sends drones out")
check(assert(ships[2].mind)(ships[2], npcs):getName() == "Swarming", "that make for the player")
local hullWas, full = Common.hullLeft(ship), shieldOf(ship):getMaxShield()
BountyTricks.update(game, 1)
check(shieldOf(ship):getCurrentShield() == full, "far off they do nothing")
for i = 2, #ships do ships[i].body:setPos(Position(tricks.swarm.bites * 0.5, 0, 0)) end
BountyTricks.update(game, 1)
check(shieldOf(ship):getCurrentShield() < full and shieldOf(ship):getCurrentShield() > 0, "close, they eat its shield")
BountyTricks.update(game, 100)
check(shieldOf(ship):getCurrentShield() == 0 and Common.hullLeft(ship) == hullWas, "all of it, and never the hull")
kill(record)
BountyTricks.update(game, 0.1)
local gone = true
for i = 2, #ships do gone = gone and ships[i].removed == true end
check(gone, "and they die with their ship")

print("9. The bribe")
local contract
contract, record = hunt("help", "bribe")
hurt(record.entity, events.bribe.hull)
check(not BountyTricks.answer(game, record), "no offer, nothing to accept")
BountyTricks.update(game, 0.1)
check(told("AN OFFER") and not contract.event, "nearly beaten, it offers")
hurt(record.entity, events.bribe.hull - 0.1)
BountyTricks.update(game, 0.1)
check(not BountyTricks.answer(game, record) and npcs:isAttacking(record, ship), "shot at, it fights on")
local owed, back = 0, 0
for _ = 1, 40 do
    contract, record = hunt("help", "bribe")
    hurt(record.entity, events.bribe.hull)
    BountyTricks.update(game, 0.1)
    local before = PlayerWallet:get()
    if not BountyTricks.answer(game, record) or PlayerWallet:get() - before ~= contract.reward * events.bribe.share then
        check(false, "hailed, it pays")
    end
    if #BountyBoard.debts ~= 0 or BountyBoard.nemeses[contract.callsign] ~= nil then
        check(false, "not recorded until it leaves")
    end
    npcs:remove(record)
    BountyTricks.update(game, 0.1)
    owed = owed + #BountyBoard.debts
    back = back + (BountyBoard.nemeses[contract.callsign] and 1 or 0)
end
check(owed + back == 40 and owed > 8 and back > 8, string.format("%d owe a favor, %d come back tougher", owed, back))
check(#BountyBoard.contracts == 0 and assert(record.pilot:currentAction()):getName():find("Leaving") ~= nil,
    "the contract is off, and it leaves")
hunt("help")
BountyBoard.contracts = {}
BountyBoard.debts = { { callsign = "Old Friend", tier = 2 } }
ships[1].pilot:pushAction(require("Modules.NPC.Actions").Attack(ship))
BountyTricks.update(game, 0.1)
check(#ships == 1, "a favor is kept for when it is needed")
hurt(ship, events.bribe.repayHull - 0.1)
BountyTricks.update(game, 0.1)
check(told("A DEBT REPAID") and #BountyBoard.debts == 0 and ships[2].faction == Factions.Player
    and npcs:isAttacking(ships[2], ships[1].entity), "then it comes, and fights for the player")

print("10. Wrong place, wrong time")
local robbed = 0
for _ = 1, 30 do
    contract, record = hunt("help", "caught")
    rawset(GravityWellSystem, "depthAt", function() return 1 end)
    BountyTricks.update(game, 0.1)
    if contract.event then check(false, "the event happens once") end
    local other = ships[2]
    if other and other.role == "trader" then
        robbed = robbed + 1
        if not npcs:isAttacking(record, other.entity) then check(false, "it attacks the freighter") end
        local before = PlayerWallet:get()
        BountyTricks.claimed(game, contract)
        if PlayerWallet:get() <= before then check(false, "a saved freighter pays") end
    elseif not other or not npcs:isAttacking(other, record.entity) then
        check(false, "a rival clan attacks it")
    end
end
check(robbed > 5 and robbed < 30, "it is robbing someone, or fighting another clan")

print("11. A setup")
contract = hunt("help", "setup")
assert(ship:get(PhysicsComponents.RigidBody)):getRigidBody():setPos(Position(-events.setup.reach, 0, 0))
BountyTricks.update(game, 0.1)
check(#ships == 1 and contract.event == "setup", "it waits for the player to come close")
assert(ship:get(PhysicsComponents.RigidBody)):getRigidBody():setPos(Position(0, 0, 0))
BountyTricks.update(game, 0.1)
check(told("IT WAS A SETUP") and #ships == 1 + events.setup.ships, "its friends are there")
check(contract.reward == 5000 * events.setup.reward, "and the board pays more")

--- A fresh hunt whose fight has begun.
---@param trick BountyTrick
---@param away number how far off the target is
---@return NpcRecord
local function fight(trick, away)
    local _, foe = hunt(trick)
    foe.body:setPos(Position(away, 0, 0))
    hurt(foe.entity, 0.95)
    shieldOf(ship):setCurrentShield(shieldOf(ship):getMaxShield())
    BountyTricks.update(game, 0.1)
    return foe
end
---@param at number
local function on(at)
    clock(at)
    BountyTricks.update(game, 0.1)
end

print("12. A last stand")
local lastStand = tricks.last
record = fight("last", lastStand.blast * 2)
record.fleeAt = 0.3
BountyTricks.reset()
BountyTricks.update(game, 0.1)
check(record.fleeAt == nil, "it will not run for a gate")
check(not told("CORE CRITICAL"), "not while it is whole")
hurt(record.entity, lastStand.hull - 0.01)
BountyTricks.update(game, 0.1)
check(told("CORE CRITICAL") and assert(record.pilot:currentAction()):getName() == "Core critical", "nearly dead, it comes at the player")
blasts = 0
kill(record)
BountyTricks.update(game, 0.1)
check(blasts == 1 and shieldOf(ship):getCurrentShield() == shieldOf(ship):getMaxShield(), "shot down from range, it goes off and hurts nobody")
record = fight("last", lastStand.blast * 2)
hurt(record.entity, lastStand.hull - 0.01)
BountyTricks.update(game, 0.1)
record.body:setPos(Position(lastStand.touch * 0.9, 0, 0))
blasts = 0
BountyTricks.update(game, 0.1)
check(blasts == 1 and shieldOf(ship):getCurrentShield() < shieldOf(ship):getMaxShield()
    and Common.hullLeft(record.entity) == 0, "beside the player it hurts, and it is gone")
record = fight("last", lastStand.blast * 2)
hurt(record.entity, lastStand.hull - 0.01)
BountyTricks.update(game, 0.1)
on(100 + lastStand.takes)
check(Common.hullLeft(record.entity) == 0 and Common.hullLeft(ship) == 1, "kept away from, it goes off alone")

print("13. A mirror shield")
local mirrored = tricks.mirror
record = fight("mirror", 3)
flight = assert(record.entity:get(ConstructComponents.ShipFlightControl))
on(100 + mirrored.first)
check(told("MIRROR SHIELD") and flight.mirror == nil, "it warns first")
on(100 + mirrored.first + mirrored.warns)
check(flight.mirror == mirrored.share, "then the shield turns")
check(ModuleTraits.incoming(record.entity, 50, "laser") == 0 and ModuleTraits.incoming(record.entity, 50, "railgun") == 50,
    "a laser does nothing to it, a rail does")
---@return number
local function shields() return shieldOf(ship):getCurrentShield() end
local before = shields()
ModuleTraits.struck(record.entity, ship, 50, "railgun")
check(shields() == before, "a rail does not come back")
ModuleTraits.struck(record.entity, ship, 50, "laser")
check(shields() < before, "a laser does")
on(100 + mirrored.first + mirrored.warns + mirrored.lasts)
check(flight.mirror == nil and ModuleTraits.incoming(record.entity, 50, "laser") == 50 and told("is down"), "until it is over")

print("14. A jammed slot")
local jamming = tricks.jam
local flown = setmetatable({}, { __index = PlayerFleet:active() })
rawset(PlayerFleet, "active", function() return flown end)
rawset(ActionBar, "of", function() return { ActionBar.mountRef("laser"), ActionBar.groupRef(1), ActionBar.groupRef(2) } end)
local first, second = ActionBar.groupRef(1), ActionBar.groupRef(2)
fight("jam", 3)
check(SlotJam.ref == nil, "not at once")
on(100 + jamming.first)
local ref = assert(SlotJam.ref)
local other = ref == first and second or first
check(ref == first or ref == second, "a gun, never a mining tool")
check(told("SYSTEMS JAMMED") and SlotJam.left(ref, 100 + jamming.first) == jamming.lasts and SlotJam.left(other, 100 + jamming.first) == nil,
    "one slot goes dead, the others work")
check(SlotJam.left(ref, 100 + jamming.first + jamming.lasts) == nil, "for a while")
BountyTricks.clear()
check(SlotJam.ref == nil, "and not in the next system")

print("15. Kept in a save")
hunt("help", "setup")
BountyBoard.debts = { { callsign = "Old Friend", tier = 2 } }
local save = BountyBoard:snapshot()
BountyBoard:reset()
BountyBoard:restore(save)
check(BountyBoard.contracts[1].event == "setup" and BountyBoard.debts[1].callsign == "Old Friend", "event and favor")

BountyTricks.reset()
HeadlessEnv.setGlobal("Meridian", nil)
print(string.format("test-bounty-tricks: %d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
