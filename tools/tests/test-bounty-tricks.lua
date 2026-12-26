--[[----------------------------------------------------------------------------
  test-bounty-tricks: what a bounty target does besides shoot, and what a hunt
  turns out to be (Modules.NPC.BountyTricks): cloaking among false copies,
  calling for help, mines and cover; a bribe, a robbery, a setup.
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
        shield = 0, sizeClass = def.sizeClass, pos = { x = at.x, y = at.y, z = at.z } })
    local body = assert(mockShip:get(PhysicsComponents.RigidBody))
    local handle = setmetatable({ entity = mockShip }, BountyTrickMockHandleMT)
    local entry = setmetatable({ entity = mockShip, label = def.label }, BountyTrickMockLabelMT)
    ---@type NpcRecord
    local record = {
        faction = overrides and overrides.faction or Factions.here(def.faction or Factions.Pirate), role = role,
        toughness = 1, handle = handle, entity = mockShip, body = body:getRigidBody(),
        pilot = NpcComponents.Pilot(role, def), battery = nil, cargo = { count = 0, capacity = 1 },
        label = def.label or role, labelEntry = entry,
    }
    ships[#ships + 1] = record
    return record
end
local gate = { position = Position(300, 0, 0), radius = 5, destination = { id = 2, name = "Elsewhere" } }
local npcs = setmetatable({
    records = ships,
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
BountyTricks.destroyEntity = function() end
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
--- A name whose one trick is `trick`.
---@param trick BountyTrick
---@return string
local function nameWith(trick)
    for i = 1, 200 do
        local name = "Grim " .. i
        if BountyBoard.tricksOf({ callsign = name, tier = 1 })[1] == trick then return name end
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
    local contract = { tier = 1, tierName = "Petty", callsign = nameWith(trick), kind = "Pirate", reward = 5000,
        systemId = 1, record = record, event = event }
    BountyBoard.contracts[1] = contract
    return contract, record
end

print("1. Who does what")
local seen = {} ---@type table<BountyTrick, integer>
for i = 1, 300 do
    local one = BountyBoard.tricksOf({ callsign = "Name " .. i, tier = 1 })
    seen[one[1]] = (seen[one[1]] or 0) + 1
    if #one ~= 1 then check(false, "a petty target has one trick") end
end
check((seen.vanish or 0) > 60 and (seen.help or 0) > 60 and (seen.traps or 0) > 60, "each trick is common")
local pair = BountyBoard.tricksOf({ callsign = "Red Marl", tier = 7 })
local again = BountyBoard.tricksOf({ callsign = "Red Marl", tier = 7 })
check(#pair == 2 and pair[1] ~= pair[2], "a dreadnought has two different ones")
check(pair[1] == again[1] and pair[2] == again[2], "always the same for a name")
---@type BountyNemesis
local nemesis = { callsign = "Red Marl", tier = 7, escapes = 1, wins = 0 }
check(#BountyBoard.tricksOf({ callsign = "Red Marl", tier = 7, nemesis = nemesis }) == 3, "a nemesis one more")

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

print("5. The bribe")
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

print("6. Wrong place, wrong time")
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

print("7. A setup")
contract = hunt("help", "setup")
assert(ship:get(PhysicsComponents.RigidBody)):getRigidBody():setPos(Position(-events.setup.reach, 0, 0))
BountyTricks.update(game, 0.1)
check(#ships == 1 and contract.event == "setup", "it waits for the player to come close")
assert(ship:get(PhysicsComponents.RigidBody)):getRigidBody():setPos(Position(0, 0, 0))
BountyTricks.update(game, 0.1)
check(told("IT WAS A SETUP") and #ships == 1 + events.setup.ships, "its friends are there")
check(contract.reward == 5000 * events.setup.reward, "and the board pays more")

print("8. Kept in a save")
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
