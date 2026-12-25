--[[----------------------------------------------------------------------------
  test-encounters: the rarest things out there (Modules.NPC.Encounters): the
  Iron Watch, which warns once, the Drowned Fleet, which mends by its rift, and
  the Drifter, which nothing hurts until three ships hold it, the Unmaker, which
  empties the ships near it, and the Attendant, which closes the largest rifts.
----------------------------------------------------------------------------]]

---@type string
local repoRoot = (function()
    local thisFile = debug.getinfo(1, "S").source:gsub("^@", "")
    return thisFile:match("^(.*)[/\\]tools[/\\]tests[/\\]test%-encounters%.lua$") or "."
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

local Common = require("Modules.NPC.Encounters.Common")
local ConstructComponents = require("Modules.Constructs.Components")
local CoreComponents = require("Modules.Core.Components")
local Factions = require("Modules.NPC.Factions")
require("Shared.Definitions.FittingDefs")
local GalaxyGenerator = require("Modules.Navigation.Managers.GalaxyGenerator")
local GravityWellSystem = require("Modules.Physics.Systems.GravityWellSystem")
local DrownedFleet = require("Modules.NPC.Encounters.DrownedFleet")
local Attendant = require("Modules.NPC.Encounters.Attendant")
local Drifter = require("Modules.NPC.Encounters.Drifter")
local Unmaker = require("Modules.NPC.Encounters.Unmaker")
local Encounters = require("Modules.NPC.Encounters")
local AbilitySystem = require("Modules.Constructs.Systems.AbilitySystem")
local Items = require("Shared.Registries.Items")
local PlayerCargo = require("Modules.Economy.Managers.PlayerCargo")
local IronWatch = require("Modules.NPC.Encounters.IronWatch")
local PhysicsComponents = env.PhysicsComponents
local NpcComponents = require("Modules.NPC.Components")
local ResourceZones = require("Modules.Exploration.Managers.ResourceZones")
local ScaleConfig = require("Config.Gen.UniverseScaleConfig")

---@class (exact) StationLike : Entity
---@field __index? StationLike
---@field isTradeHub boolean
---@field get fun(self: StationLike, kind: StockComponent|ProductionComponent): StockComponent|nil
local StationLikeMT = {}
StationLikeMT.__index = StationLikeMT

---@class (exact) EncounterMockHandle : ConstructHandle
---@field __index? EncounterMockHandle
local EncounterMockHandleMT = {}
EncounterMockHandleMT.__index = EncounterMockHandleMT

---@class (exact) EncounterMockLabel : WorldLabel
---@field __index? EncounterMockLabel
local EncounterMockLabelMT = {}
EncounterMockLabelMT.__index = EncounterMockLabelMT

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
local cfg = Config.game.encounters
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
---@type string[]
local said = {}
---@param _ HeadlessMockGame
---@param kicker string
---@param text string
rawset(mock, "alert", function(_, kicker, text) said[#said + 1] = kicker .. ": " .. text end)
---@param _ HeadlessMockGame
---@param text string
rawset(mock, "notify", function(_, text) said[#said + 1] = text end)
---@param _ HeadlessMockGame
---@param text string
rawset(mock, "logMessage", function(_, text) said[#said + 1] = text end)
rawset(mock, "refreshHostilities", function() end)
rawset(mock, "harrowJobInfo", function() return nil end)
HeadlessEnv.setGlobal("Meridian", mock)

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
    local handle = setmetatable({ entity = mockShip }, EncounterMockHandleMT)
    local entry = setmetatable({ entity = mockShip, label = def.label }, EncounterMockLabelMT)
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
    ---@param record NpcRecord
    ---@return boolean
    isAlive = function(_, record) return not record.removed and not record.dead end,
    ---@param _ table<string, string>
    ---@param entity Entity
    ---@return NpcRecord|nil
    recordOf = function(_, entity)
        for _, record in ipairs(ships) do
            if record.entity == entity then return record end
        end
        return nil
    end,
    ---@param _ table<string, string>
    ---@param record NpcRecord
    ---@param from NpcPoint
    ---@return number
    distance = function(_, record, from) return Common.distance(record.body:getPos(), from) end,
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
---@param pattern string
---@return integer
local function heard(pattern)
    local n = 0
    for _, line in ipairs(said) do n = n + (line:find(pattern, 1, true) and 1 or 0) end
    return n
end
---@param record NpcRecord
---@param share number
local function setHull(record, share)
    local health = assert(record.entity:get(CoreComponents.Health))
    health:setCurrentHealth(health:getMaxHealth() * share)
end
---@param record NpcRecord
---@return string
local function doing(record)
    local mind = assert(record.mind)
    return mind(record, game.npcs):getName()
end
local time = 0
---@param seconds number
local function run(seconds)
    for _ = 1, seconds do
        time = time + 1
        clock(time)
        Encounters.update(game, 1)
    end
end
local well = 0
rawset(GravityWellSystem, "depthAt", function() return well end)

print("1. The Iron Watch")
Encounters.reset()
-- A system that has one
---@type GalaxySystem|nil
local held
local count, dangerous = 0, 0
for _, system in ipairs(galaxy.systems) do
    system.hostility = 3
    dangerous = dangerous + 1
    if IronWatch.holds(system) then
        count = count + 1
        held = held or system
    end
end
check(count > 0 and count < dangerous * 0.6, string.format("%d of %d dangerous systems have one", count, dangerous))
local home = assert(held)
home.hostility = 1
check(not IronWatch.holds(home), "a quiet system has none")
home.hostility = 3
local dockShip = env.makeMockShip({ name = "Station", pos = { x = 0, y = 0, z = 0 } })
rawset(game.npcs, "places", { docks = { { entity = dockShip } } })
rawset(mock, "currentSystemId", home.id)
Encounters.timers.drownedFleet, Encounters.timers.drifter, Encounters.timers.unmaker = 1e9, 1e9, 1e9
place(ship, 1e5)
run(1)
local post = assert(IronWatch.post, "the post stands")
check(#post.records == cfg.ironWatch.guns + cfg.ironWatch.ships and #post.guns == cfg.ironWatch.guns, "guns and guard ships")
local where = assert(IronWatch.place(game, home))
check(math.abs(where.x - post.at.x) < 1e-6 and math.abs(where.z - post.at.z) < 1e-6, "always in the same place")
check(post.records[1].faction == Factions.Shape, "on nobody's side until it fires")

---@param d number from the post
local function standAt(d)
    local body = assert(ship:get(PhysicsComponents.RigidBody))
    body:getRigidBody():setPos(Position(post.at.x + d, post.at.y, post.at.z))
end
standAt(cfg.ironWatch.near + 1)
run(5)
check(heard("IRON WATCH") == 0, "nothing is said from further off")
standAt(cfg.ironWatch.near - 1)
run(5)
check(heard("Leave within") == 1 and not post.firing, "coming close earns one warning")
standAt(cfg.ironWatch.near + 1)
run(cfg.ironWatch.patience + 5)
check(not post.firing, "who leaves in time is left alone")
standAt(cfg.ironWatch.near - 1)
run(1)
check(post.firing == true and heard("Leave within") == 1 and post.records[1].faction == Factions.Outcast,
    "who comes back is fired on, with no second warning")
check(doing(post.records[1]) == "Standing watch" and doing(post.records[#post.records]):find("ttack") ~= nil,
    "the guns stay, the ships give chase")
standAt(cfg.ironWatch.chase + 1)
run(1)
check(not post.firing and post.records[1].faction == Factions.Shape, "well away, it goes quiet")
setHull(post.records[1], 0.9)
run(1)
check(post.firing == true, "fired on, it fires back")
for _, record in ipairs(post.records) do record.removed = true end
run(1)
check(IronWatch.post == nil and Encounters.done["ironWatch:" .. home.id] == true and heard("relieved") == 1, "beaten, it is over")
local saved = Encounters.snapshot()
Encounters.restore(saved)
run(2)
check(IronWatch.post == nil, "and it stays over, in a save too")

print("2. The Drowned Fleet")
local dc = cfg.drownedFleet
for i = #ships, 1, -1 do ships[i] = nil end
hostility = dc.from - 1
Encounters.timers.drownedFleet = 3
place(ship, 0)
run(10)
check(DrownedFleet.fleet == nil, "it doesn't come to a quiet system")
hostility = dc.from
ResourceZones.currentSystemId = home.id
run(3)
local fleet = assert(DrownedFleet.fleet, "it comes")
check(heard("DROWNED FLEET") == 1 and #fleet.records == 1 + dc.ships + math.floor(dc.perLevel * hostility), "in line, behind a flagship")
check(fleet.rift ~= nil and Common.distance(assert(fleet.rift).position, fleet.home) < 0.1, "out of a rift of its own")
local strong = spawn(nil, "security", { x = 1, y = 0, z = 0 }, 1, nil)
local weak = spawn(nil, "trader", { x = 2, y = 0, z = 0 }, 1, nil)
setHull(weak, 0.05)
local defense = weak.entity:get(ConstructComponents.Defense)
if defense then defense:setCurrentShield(0) end
run(3)
check(fleet.prey == weak.entity and fleet.prey ~= strong.entity, "every gun goes for the weakest ship")
local hurt = fleet.records[2]
setHull(hurt, 0.2)
run(1)
check(fleet.mending[hurt] == true and doing(hurt) == "Mending" and doing(fleet.records[1]) ~= "Mending", "one badly hurt falls back")
hurt.body:setPos(Position(fleet.home.x, fleet.home.y, fleet.home.z))
run(5)
local after = Common.hullLeft(hurt.entity)
check(after > 0.2 + dc.mend * 4 and after < 0.5, string.format("and mends by the rift (%.2f)", after))
run(40)
check(not fleet.mending[hurt] and Common.hullLeft(hurt.entity) >= dc.mended, "then comes back")
setHull(hurt, 0.2)
run(1)
assert(fleet.rift).remaining = 0
run(5)
check(not fleet.mending[hurt] and Common.hullLeft(hurt.entity) < 0.3 and heard("can't mend") == 1, "with the rift closed, nothing mends")
well = 0.5
run(1)
local flight = hurt.entity:get(ConstructComponents.ShipFlightControl)
check(not flight or (flight.waning or 1) < 1, "gravity weakens it")
well = 0
for _, record in ipairs(fleet.records) do record.removed = true end
run(1)
check(DrownedFleet.fleet == nil and heard("last lights") == 1, "beaten, it is over")
Encounters.timers.drownedFleet = 1
run(1)
assert(DrownedFleet.fleet, "another comes, in time")
rawset(mock, "currentSystemId", 1)
Encounters.timers.drownedFleet = 1e9
run(1)
check(DrownedFleet.fleet == nil, "it isn't followed to the next system")

print("3. The Drifter")
for i = #ships, 1, -1 do ships[i] = nil end
local gc = cfg.drifter
hostility = gc.from
Encounters.timers.drifter = 1
place(ship, 0)
run(1)
local beast = assert(Drifter.beast, "it comes")
check(heard("DRIFTER") == 1 and beast.record.faction == Factions.Shape, "it hasn't noticed anyone, and nobody fires on it")
---@param x number from the Drifter
local function besideIt(x)
    local at = beast.record.body:getPos()
    local body = assert(ship:get(PhysicsComponents.RigidBody))
    body:getRigidBody():setPos(Position(at.x + x, at.y, at.z))
end
local beastFlight = assert(beast.record.entity:get(ConstructComponents.ShipFlightControl))
check(beastFlight.damageBarrierMult == 0, "no shot does anything to it")
local shield = assert(ship:get(ConstructComponents.Defense))
shield:setCurrentShield(shield:getMaxShield())
besideIt(gc.reach + 1)
run(3)
check(shield:getCurrentShield() == shield:getMaxShield(), "shields are safe further off")
besideIt(gc.reach - 1)
run(20)
check(shield:getCurrentShield() == 0 and heard("Nothing hurts it until 3 ships") == 1, "and fail near it")

---@type AbilityFittingLike
local harpoon = { displayName = "Leviathan Harpoon", ability = { key = "harpoon", cooldown = 0, duration = 30, magnitude = 0.6 } }
---@return boolean, string|nil
local function throw() return AbilitySystem:trigger(ship, "harpoon", game, harpoon) end
rawset(mock, "target", nil)
check(not throw(), "a harpoon needs a locked ship")
rawset(mock, "target", beast.record.entity)
check(not throw(), "and has to be within reach of it")
besideIt(gc.throw - 1)
---@type NpcRecord[]
local escorts = {}
for i = 1, 2 do
    local at = beast.record.body:getPos()
    local escort = spawn(nil, "hiredMercenary", { x = at.x, y = at.y + i, z = at.z }, 1, nil)
    rawset(escort, "unit", { kind = "mercenary" })
    escorts[i] = escort
end
local item = assert(Items:getByName("Leviathan Harpoon"))
PlayerCargo:reset()
check(throw() and Drifter.holders(game) == 1, "the ship's own alone doesn't hold it")
run(1)
check(not beast.held, "so nothing can hurt it yet")
AbilitySystem:clearShip(ship)
PlayerCargo:get():add(item.id, 2)
check(throw() and Drifter.holders(game) == 3, "with spare harpoons in the hold, the warships fire too")
local hull = assert(ship:get(CoreComponents.Health))
hull:setCurrentHealth(hull:getMaxHealth())
run(2)
check(beast.held and beastFlight.damageBarrierMult == nil and beast.record.faction == Factions.Rift and heard("is held") == 1,
    "three hold it, and it can be hurt")
check(hull:getCurrentHealth() < hull:getMaxHealth(), "it drags at the ships that hold it")
check(PlayerCargo:count(item.id) == 2, "the harpoons come back")
escorts[1].body:setPos(Position(1e4, 0, 0))
run(1)
check(not beast.held and beastFlight.damageBarrierMult == 0, "one line parts, and it is free")
beast.record.dead = true
run(1)
check(Drifter.beast == nil and heard("comes apart") == 1, "beaten, it is over")
local prey = spawn(nil, "pirate", { x = 0, y = 0, z = 0 }, 1, nil)
place(ship, 2)
rawset(mock, "target", prey.entity)
prey.entity:add(ConstructComponents.ShipFlightControl())
AbilitySystem:clearShip(ship)
local preyFlight = assert(prey.entity:get(ConstructComponents.ShipFlightControl))
check(throw() and (preyFlight.gravTetherScale or 1) < 0.5 and (prey._interdictedUntil or 0) > 0, "on any other ship it slows it, and holds it out of warp")

print("4. The Unmaker")
for i = #ships, 1, -1 do ships[i] = nil end
local uc = cfg.unmaker
hostility = uc.from
Encounters.timers.drifter = 1e9
Encounters.timers.unmaker = 1
place(ship, 0)
run(1)
local hole = assert(Unmaker.place, "it comes")
check(heard("stars are missing") == 1, "the stars go missing")
---@param record NpcRecord
---@param x number
local function beside(record, x)
    local at = record.body:getPos()
    assert(ship:get(PhysicsComponents.RigidBody)):getRigidBody():setPos(Position(at.x + x, at.y, at.z))
end
hull:setCurrentHealth(hull:getMaxHealth())
shield:setCurrentShield(shield:getMaxShield())
beside(hole.record, uc.reach - 1)
run(5)
local first = shield:getMaxShield() - shield:getCurrentShield()
check(first > 0 and first < shield:getMaxShield() * 0.1, "it takes little at first")
run(35)
check(shield:getCurrentShield() == 0 and hull:getCurrentHealth() < hull:getMaxHealth(), "then the shield, then the hull")
check(heard("Pull back 150 km") == 1, "with one warning")
beside(hole.record, uc.reach + 1)
local kept = hull:getCurrentHealth()
run(uc.clears + 1)
check(hull:getCurrentHealth() == kept and next(hole.grip) == nil and heard("has let go") == 1, "a ship that pulls back recovers")
hole.record.dead = true
run(1)
Encounters.timers.unmaker = 1
run(3)
check(Unmaker.place == nil and Encounters.done.unmaker == true, "beaten, it is over for good")

print("5. The Attendant")
for i = #ships, 1, -1 do ships[i] = nil end
local ac = cfg.attendant
hostility = ac.from
ResourceZones.currentSystemId = game.currentSystemId
---@param kind string
---@return ResourceZone
local function tear(kind)
    ResourceZones:tear(game, Position(5000, 0, 0), 1e6)
    local zone = assert(ResourceZones.zones[#ResourceZones.zones])
    zone.typeName = kind
    return zone
end
ResourceZones:clear()
local small = tear("Thin Place")
place(ship, 5000 + 3)
Encounters.timers.attendant = 1
run(3)
check(Attendant.figure == nil, "it doesn't come to a small rift")
small.remaining = 0
local deep = tear(ac.rift)
run(2)
local figure = assert(Attendant.figure, "it comes to the largest")
---@return number
local function apart()
    return Common.distance(figure.record.body:getPos(), assert(game:shipPosition()))
end
check(math.abs(apart() - ac.stands) < 0.01, "it stands a way off")
hull:setCurrentHealth(hull:getMaxHealth())
place(ship, 5000 + 9)
run(1)
check(math.abs(apart() - ac.stands) < 0.01, "and that never changes")
setHull(figure.record, 0.85)
run(1)
check(math.abs(figure.closesAt - time - ac.closes) < 2 and heard("begins again") == 1, "hurt, it has to begin again")
local far = spawn(nil, "hiredMercenary", { x = 5000 + ac.reach + 5, y = 0, z = 0 }, 1, nil)
local close = spawn(nil, "hiredMercenary", { x = 5000 + 20, y = 0, z = 0 }, 1, nil)
run(ac.closes - 5)
check(Attendant.figure ~= nil and hull:getCurrentHealth() > 0 and heard("closes in") == 3, "it counts, and says so")
run(8)
check(Attendant.figure == nil and hull:getCurrentHealth() == 0, "the rift closes, and the ship is gone")
check(Common.hullLeft(close.entity) == 0 and Common.hullLeft(far.entity) == 1, "with everyone else in its reach, and nobody beyond it")
check(deep.remaining == 0 and not Encounters.done.attendant, "the rift is spent, and it may come again")
hull:setCurrentHealth(hull:getMaxHealth())
local again = tear(ac.rift)
Encounters.timers.attendant = 1
run(3)
check(Attendant.figure ~= nil, "it does")
again.remaining = 0
run(1)
check(Attendant.figure == nil and hull:getCurrentHealth() == hull:getMaxHealth(), "a rift closed first leaves it nothing to do")
tear(ac.rift)
Encounters.timers.attendant = 1
run(3)
assert(Attendant.figure).record.dead = true
run(1)
check(Encounters.done.attendant == true, "beaten, it is over for good")

print("6. The one Shard")
local StationTradeSystem = require("Modules.Economy.Systems.StationTradeSystem")
local shard = assert(Items:getByName("Attendant's Shard"))
check(shard.prize == true, "it is only ever won")
local Economy = require("Modules.Economy.Components")
local stock = Economy.Stock()
local hub = setmetatable({
    isTradeHub = true,
    ---@param _ StationLike
    ---@param kind StockComponent|ProductionComponent
    ---@return StockComponent|nil
    get = function(_, kind) return kind == Economy.Stock and stock or nil end,
}, StationLikeMT)
check(StationTradeSystem:trades(hub, assert(Items:getByName("Energy Cell")).id)
    and not StationTradeSystem:trades(hub, shard.id), "no station stocks one, or asks for one")

print(string.format("\n%d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
