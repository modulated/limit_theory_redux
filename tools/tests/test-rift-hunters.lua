--[[----------------------------------------------------------------------------
  test-rift-hunters: the two that hunt (Modules.NPC.RiftHunters): a Caller's
  borrowed name, its strike and how it is seen through; a Follower's trail
  from system to system, and what ends it.
----------------------------------------------------------------------------]]

---@type string
local repoRoot = (function()
    local thisFile = debug.getinfo(1, "S").source:gsub("^@", "")
    return thisFile:match("^(.*)[/\\]tools[/\\]tests[/\\]test%-rift%-hunters%.lua$") or "."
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
local Factions = require("Modules.NPC.Factions")
local GalaxyGenerator = require("Modules.Navigation.Managers.GalaxyGenerator")
local GravityWellSystem = require("Modules.Physics.Systems.GravityWellSystem")
local PhysicsComponents = env.PhysicsComponents
local NpcComponents = require("Modules.NPC.Components")
local RiftEntities = require("Modules.NPC.RiftEntities")
local RiftHunters = require("Modules.NPC.RiftHunters")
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
local cfg = Config.game.riftHunters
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
rawset(mock, "refreshHostilities", function() end)
rawset(mock, "harrowJobInfo", function() return nil end)
HeadlessEnv.setGlobal("Meridian", mock)

-- A stand-in for the system's ships: records on mock entities
---@class (exact) RiftHunterMockHandle : ConstructHandle
---@field __index? RiftHunterMockHandle
local RiftHunterMockHandleMT = {}
RiftHunterMockHandleMT.__index = RiftHunterMockHandleMT

---@class (exact) RiftHunterMockLabel : WorldLabel
---@field __index? RiftHunterMockLabel
local RiftHunterMockLabelMT = {}
RiftHunterMockLabelMT.__index = RiftHunterMockLabelMT

---@class (exact) RiftHunterMockNpcSystem : NpcSystem
---@field __index? RiftHunterMockNpcSystem
local RiftHunterMockNpcSystemMT = {}
RiftHunterMockNpcSystemMT.__index = RiftHunterMockNpcSystemMT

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
    local handle = setmetatable({ entity = mockShip }, RiftHunterMockHandleMT)
    local entry = setmetatable({ entity = mockShip, label = def.label }, RiftHunterMockLabelMT)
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
    ---@param _ RiftHunterMockNpcSystem
    ---@param at Position
    ---@return Position
    near = function(_, at) return at end,
    loudness = function() return loud, false end,
    ---@param _ RiftHunterMockNpcSystem
    ---@param entity Entity
    ---@return Position
    positionOf = function(_, entity)
        local body = assert(entity:get(PhysicsComponents.RigidBody))
        return body:getRigidBody():getPos()
    end,
    ---@param _ RiftHunterMockNpcSystem
    ---@param record NpcRecord
    remove = function(_, record) record.removed = true end,
    rng = RNG.Create(9),
    game = mock,
}, RiftHunterMockNpcSystemMT)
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
    RiftHunters.reset()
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

print("1. A ship you know")
hostility = 3
clock(10)
place(ship, 0)
check(RiftHunters.call(game) == nil, "it has nobody to copy yet")
local trader = spawn(nil, "trader", { x = 5, y = 0, z = 0 })
trader.label = "Margrave Seven"
RiftHunters.update(game, 0.1)
check(#RiftHunters.met == 1 and RiftHunters.met[1].label == "Margrave Seven", "whoever passes close is remembered")
check(RiftHunters.call(game) == nil, "it never copies a ship that is here")
ships[1] = nil
local fake = assert(RiftHunters.call(game))
check(fake.label == "Margrave Seven" and fake.role == "trader" and fake.disguise == true, "gone, it calls in their name")
check(told("Margrave Seven: "), "for help")
check(RiftHunters.job(fake):getName() == "Holding still", "and holds still")
local line = assert(RiftHunters.caller).line
clock(10 + cfg.caller.every + 1)
RiftHunters.update(game, 0.1)
check(assert(RiftHunters.caller).line == line, "the words are always the same")
check(RiftHunters.answer(game, fake), "hailed, it says them again")
clock(10 + cfg.caller.patience + 1)
RiftHunters.update(game, 0.1)
check(fake.removed == true and RiftHunters.caller == nil, "nobody coming, it stops")

print("2. Coming closer")
clearShips()
RiftHunters.met = { { label = "Margrave Seven", faction = "trader", role = "trader", sizeClass = "medium" } }
fake = assert(RiftHunters.call(game))
place(fake.entity, cfg.caller.strike * 0.5)
local defense = assert(ship:get(ConstructComponents.Defense))
local bank = assert(capacitor:getBanks()[1])
defense:setCurrentShield(100)
bank.charge = 40
RiftHunters.update(game, cfg.caller.hesitates * 0.5)
check(fake.disguise == true, "it lets one come close")
RiftHunters.update(game, cfg.caller.hesitates)
check(not fake.disguise and fake.faction == "rift" and fake.role == "caller" and fake.label == "Caller", "then it strikes")
check(bank.charge == 0 and defense:getCurrentShield() < 50, "the ship's lights go out")
RiftEntities.update(game, 0.1)
check(RiftEntities.job(fake, npcs):getName() == "Attacking", "and it fights")

print("3. Seen through")
clearShips()
RiftHunters.met = { { label = "Margrave Seven", faction = "trader", role = "trader", sizeClass = "medium" } }
fake = assert(RiftHunters.call(game))
bank.charge = 40
local readings = RiftHunters.expose(game, fake)
local health = assert(fake.entity:get(CoreComponents.Health))
check(readings ~= nil and not fake.disguise and bank.charge == 40, "a full scan exposes it before it can strike")
check(health:getMaxHealth() < (Config.game.npc.roles.caller.maxHealth or 0) * 0.6, "and it is weaker")
check(RiftHunters.expose(game, fake) == nil and RiftHunters.expose(game, trader) == nil, "an honest ship reads as itself")
clearShips()
RiftHunters.met = { { label = "Margrave Seven", faction = "trader", role = "trader", sizeClass = "medium" } }
fake = assert(RiftHunters.call(game))
RiftHunters.rung(game, { trader, fake })
check(not fake.disguise and told("Something rang back"), "a Vesper Bell does the same")
clearShips()
RiftHunters.met = { { label = "Margrave Seven", faction = "trader", role = "trader", sizeClass = "medium" } }
fake = assert(RiftHunters.call(game))
RiftHunters.unmask(fake)
check(fake.faction == "rift" and fake.role == "caller", "shot down in disguise, it was still a Caller")

print("4. Behind you")
clearShips()
local came = 0
for _ = 1, 2000 do
    RiftHunters.trail = nil
    RiftHunters.opened(game)
    if RiftHunters.trail then came = came + 1 end
end
check(math.abs(came / 2000 - cfg.follower.chance) < 0.03, string.format("%d in 2000 opened rifts let one out", came))
clearShips()
RiftHunters.trail = { age = 0 }
clock(5000)
RiftHunters.update(game, 0.1)
check(RiftHunters.shadow == nil, "it takes a while to be noticed")
clock(5000 + cfg.follower.catchUp + 1)
RiftHunters.update(game, 0.1)
local shadow = assert(RiftHunters.shadow)
check(shadow.label == "A shape" and shadow.faction == "shape", "a shape")
check(not Factions.isHostile("shape", Factions.Player) and not Factions.isHostile(Factions.Pirate, "shape"),
    "that nobody fights")
---@return number far, number ahead how far off it keeps, and how much of that is ahead of the ship
local function place_of()
    local body = assert(ship:get(PhysicsComponents.RigidBody)):getRigidBody()
    local at, ahead = body:getPos(), body:getRot():getForward()
    local dx, dy, dz = RiftHunters.spot.x - at.x, RiftHunters.spot.y - at.y, RiftHunters.spot.z - at.z
    return math.sqrt(dx * dx + dy * dy + dz * dz), dx * ahead.x + dy * ahead.y + dz * ahead.z
end
local far, ahead = place_of()
check(math.abs(far - cfg.follower.behind) < 0.01 and ahead < -0.9 * far, "a little behind the ship")
place(ship, 9000)
RiftHunters.update(game, 0.1)
RiftHunters.update(game, 0.1)
local at = shadow.body:getPos()
check(math.abs(at.x - 9000) < 10, "a drive doesn't outrun it")
depth = 1
RiftHunters.update(game, 0.1)
check(place_of() > far * 3, "gravity holds it back")
depth = 0

print("5. From system to system")
ships[1] = nil
rawset(mock, "currentSystemId", 2)
clock(6000)
RiftHunters.update(game, 0.1)
check(RiftHunters.shadow == nil and RiftHunters.trail ~= nil, "a jump leaves it behind")
clock(6000 + cfg.follower.catchUp + 1)
RiftHunters.update(game, 0.1)
check(RiftHunters.shadow ~= nil, "for a moment")
rawset(mock, "docked", true)
RiftHunters.update(game, 0.1)
check(RiftHunters.shadow == nil and RiftHunters.trail ~= nil, "docked, it waits outside")
rawset(mock, "docked", false)
local save = RiftHunters.snapshot()
RiftHunters.reset()
RiftHunters.restore(save)
check(RiftHunters.trail ~= nil and RiftHunters.met ~= save.met, "and a saved game remembers it")

print("6. Turning on it")
clearShips()
RiftHunters.trail = { age = cfg.follower.patience * 0.5 }
RiftHunters.update(game, 0.1)
clock(6100)
RiftHunters.update(game, 0.1)
shadow = assert(RiftHunters.shadow)
health = assert(shadow.entity:get(CoreComponents.Health))
local base = Config.game.npc.roles.follower.maxHealth or 0
check(health:getMaxHealth() > base * 1.4, "it grows stronger the longer it is left")
health:setCurrentHealth(health:getCurrentHealth() - 50)
RiftHunters.update(game, 0.1)
check(RiftHunters.fighting and shadow.faction == "rift" and shadow.label == "Follower", "shot at, it stops following")
spawn(nil, "trader", { x = 9000, y = 0, z = 0 })
RiftEntities.update(game, 0.1)
check(assert(RiftEntities.broods[1]).prey == ship, "it wants nobody but the player")
game.npcs:remove(shadow, "gone back")
RiftHunters.update(game, 0.1)
check(RiftHunters.trail ~= nil and not RiftHunters.fighting, "given up on, it follows again")
clearShips()
RiftHunters.trail = { age = cfg.follower.patience }
RiftHunters.update(game, 0.1)
clock(6200)
RiftHunters.update(game, 0.1)
RiftHunters.update(game, 0.1)
check(RiftHunters.fighting, "left too long, it turns by itself")
shadow = assert(RiftHunters.shadow)
shadow.dead = true
rawset(shadow, "removed", true)
RiftHunters.update(game, 0.1)
check(RiftHunters.trail == nil and told("nothing behind you"), "destroyed, it is gone")
RiftHunters.trail = { age = 5 }
rawset(mock, "playerDead", {})
RiftHunters.update(game, 0.1)
check(RiftHunters.trail == nil, "and it leaves the dead alone")
rawset(GravityWellSystem, "depthAt", nil)

print(string.format("test-rift-hunters: %d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
