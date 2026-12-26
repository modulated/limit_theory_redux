--[[----------------------------------------------------------------------------
  test-garrisons: where the realms have garrisons (Modules.NPC.GarrisonSites),
  and their ships (Modules.NPC.Garrisons): launched when a foe comes near,
  more as the hull goes, home when it is quiet, replaced when lost, saved.
----------------------------------------------------------------------------]]

---@type string
local repoRoot = (function()
    local thisFile = debug.getinfo(1, "S").source:gsub("^@", "")
    return thisFile:match("^(.*)[/\\]tools[/\\]tests[/\\]test%-garrisons%.lua$") or "."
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

-- Only that a hull is there matters
HeadlessEnv.setPreload("Shared.Gen.Models.ShipModels", function()
    return { build = function() return { mesh = {}, meshes = {} } end }
end)
HeadlessEnv.setPreload("Modules.Physics.BuildShapes", function()
    return { body = function() return env.makeRigidBody(Position(0, 0, 0), 1) end }
end)

local BerthLanes = require("Modules.NPC.BerthLanes")
local BerthApproach = require("Modules.Exploration.Managers.BerthApproach")
local CoreComponents = env.CoreComponents
local Economy = require("Modules.Economy.Components")
local Factions = require("Modules.NPC.Factions")
local GalaxyGenerator = require("Modules.Navigation.Managers.GalaxyGenerator")
local GarrisonSites = require("Modules.NPC.GarrisonSites")
local Firepower = require("Modules.NPC.Firepower")
local Garrisons = require("Modules.NPC.Garrisons")
local NpcComponents = require("Modules.NPC.Components")
local PhysicsComponents = env.PhysicsComponents
local Polities = require("Modules.NPC.Polities")
local ScaleConfig = require("Config.Gen.UniverseScaleConfig")
local StationSieges = require("Modules.NPC.StationSieges")
local StationTradeSystem = require("Modules.Economy.Systems.StationTradeSystem")
local Worldbreaker = require("Modules.NPC.Worldbreaker")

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

local cfg = Config.game.garrisons
local choose = GarrisonSites.choose

print("Test 1: where they are")
do
    local culverins, plain, borders = 0, 0, 0
    local right, few, foes, same = true, true, true, true
    for seed = 1, 24 do
        local galaxy = GalaxyGenerator:generate(seed, { position = Position(0, 0, 0), name = "Home" }, ScaleConfig.universe, Config.game.galaxy)
        -- (who held what as they were chosen: Polities keeps it no longer than it needs it)
        ---@type table<integer, { owner: string, control: number }>
        local seeds = {}
        rawset(GarrisonSites, "choose",
            ---@param polities Polities
            ---@param held table<integer, { owner: string, control: number }>
            ---@param from GameSeed
            ---@return table<integer, string>
            function(polities, held, from)
                for id, h in pairs(held) do seeds[id] = h end
                local sites, again = choose(polities, held, from), choose(polities, held, from)
                for id, family in pairs(sites) do same = same and again[id] == family end
                return sites
            end)
        Polities:generate(galaxy, seed, 1, 1)
        ---@type table<string, integer>
        local count = {}
        for id, family in pairs(Polities.garrisons) do
            local realm = assert(Polities.byId[seeds[id].owner])
            right = right and realm.kind == Factions.Security
            if family == "culverin" then culverins = culverins + 1 else plain = plain + 1 end
            if realm.capital == id then
                right = right and family ~= "ravelin"
            else
                right = right and family ~= "columbarium"
                borders = borders + 1
                count[realm.id] = (count[realm.id] or 0) + 1
                local foe = false
                for _, nb in ipairs(Polities.adjacent[id] or {}) do
                    foe = foe or seeds[nb] ~= nil and seeds[nb].owner ~= realm.id
                end
                foes = foes and foe
            end
        end
        for _, n in pairs(count) do few = few and n <= cfg.borders end
        for _, realm in ipairs(Polities.list) do
            if realm.kind == Factions.Security and realm.capital then right = right and Polities.garrisons[realm.capital] ~= nil end
        end
    end
    check(right, "every realm has one at home, a columbarium or a culverin, and ravelins only elsewhere")
    check(borders > 0 and few, string.format("no more than %d at its borders", cfg.borders))
    check(foes, "each of those beside somebody else's system")
    check(same, "the same ones every time")
    local share = culverins / (culverins + plain)
    check(share > 0.1 and share < 0.5, string.format("%.0f%% of them culverins", share * 100))
end

print("Test 2: its ships")
local station = env.makeMockShip({ name = "Garrison", health = 1000, shield = 0, armor = 0, sizeClass = "capital" })
do
    ---@type StationModelBerth[]
    local berths = {}
    for i = 1, 4 do berths[i] = { place = Vec3f(i, 0, 0), out = Vec3f(0, 0, 1), up = Vec3f(0, 1, 0), exit = Vec3f(0, 0, 1), turnIn = 1, class = "warship" } end
    for i = 5, 12 do berths[i] = { place = Vec3f(i - 4, 1, 0), out = Vec3f(0, 0, 1), up = Vec3f(0, 1, 0), exit = Vec3f(0, 0, 1), turnIn = 1, class = "escort" } end
    berths[13] = { place = Vec3f(0, 2, 0), out = Vec3f(0, 0, 1), up = Vec3f(0, 1, 0), exit = Vec3f(0, 0, 1), turnIn = 1, class = "capital" }
    station.stationBerths = berths
end
rawset(assert(station:get(PhysicsComponents.RigidBody)):getRigidBody(), "getBoundingRadius", function() return 7 end)
local realm = assert(Polities:ownerOf(1))
local game = env.makeMockGame({ playerShip = station, seed = 5, currentSystemId = 1 })
---@type string[]
local said = {}
---@type Entity[]
local laid = {}
---@type NpcRecord[]
local flying = {}
rawset(game, "simTime", 100)
rawset(game, "shipToughness", function() return 1 end)
rawset(game, "isPlayerUnit", function() return false end)
rawset(game, "logMessage",
    ---@param _ HeadlessMockGame
    ---@param text string
    function(_, text) said[#said + 1] = text end)
rawset(game, "addSceneEntity",
    ---@param _ HeadlessMockGame
    ---@param entity Entity
    function(_, entity) laid[#laid + 1] = entity end)
rawset(game, "removeSceneEntity",
    ---@param _ HeadlessMockGame
    ---@param entity Entity
    function(_, entity)
        for i = #laid, 1, -1 do
            if laid[i] == entity then table.remove(laid, i) end
        end
    end)
local dock = { entity = station, key = "1:9", label = "Garrison", position = Position(0, 0, 0), radius = 7, faction = realm.id }
---@class (exact) GarrisonTestHandle : ConstructHandle
---@field __index? GarrisonTestHandle
local GarrisonTestHandle = {}
GarrisonTestHandle.__index = GarrisonTestHandle

---@param _ NpcSystem|nil
---@param role string
---@param at Position
---@param _seed integer
---@param overrides NpcRoleStats
---@return NpcRecord
local function spawn(_, role, at, _seed, overrides)
    local def = Config.game.npc.roles[role]
    local hull = env.makeMockShip({ name = role, health = def.maxHealth, shield = def.maxShield, sizeClass = def.sizeClass,
        pos = { x = at.x, y = at.y, z = at.z } })
    ---@type NpcRecord
    local record = {
        faction = assert(overrides.faction), role = role, toughness = 1, handle = setmetatable({ entity = hull }, GarrisonTestHandle), entity = hull,
        body = assert(hull:get(PhysicsComponents.RigidBody)):getRigidBody(),
        pilot = NpcComponents.Pilot(role, def), cargo = { count = 0, capacity = 1 }, label = def.label, labelEntry = { entity = hull, label = def.label },
    }
    flying[#flying + 1] = record
    return record
end
rawset(game, "npcs", {
    places = { docks = { dock } },
    spawn = spawn,
    findHostile = function() return nil end,
    ---@param _ NpcSystem
    ---@param record NpcRecord
    remove = function(_, record)
        for i = #flying, 1, -1 do
            if flying[i] == record then table.remove(flying, i) end
        end
    end,
})

---@param seconds number
local function pass(seconds)
    for _ = 1, seconds do
        rawset(game, "simTime", assert(game.simTime) + 1)
        Garrisons.update(game, 1)
    end
end
--- What the foes near it are armed with (Firepower)
---@type WeaponContact[]
local contacts = {}
rawset(station, "weaponBattery", { targetCandidates = contacts })
---@type table<EntityId, number>
local power = {}
local stationBody = assert(station:get(PhysicsComponents.RigidBody)):getRigidBody()
rawset(Firepower, "byShip", function() return power end)
---@param guns number
---@param sizeClass string
---@return Entity
local function raider(guns, sizeClass)
    local hull = env.makeMockShip({ name = "Raider", health = 60000, shield = 0, armor = 0, sizeClass = sizeClass, pos = { x = 0, y = 0, z = -9 } })
    contacts[#contacts + 1] = { id = hull.id, entity = hull, body = assert(hull:get(PhysicsComponents.RigidBody)):getRigidBody(), enabled = true,
        team = "raiders", sizeClass = sizeClass, label = "", position = Position(0, 0, -9), healthFraction = 1, frame = 0 }
    power[hull.id] = guns
    return hull
end

---@param near boolean whether there is a foe about
local function foe(near)
    StationSieges.watched[station] = near and { dock = dock, hitAt = math.huge, cry = 0 } or nil
end

Garrisons.moor(game, station, "1:9")
check(#laid == 13, "a ship lies in every berth")
pass(30)
check(#flying == 0 and #said == 0, "and stays there while all is quiet")

foe(true)
pass(1)
check(#flying == 1 and #laid == 12 and #said == 1, "a foe: the first ship launches, and the log says so once")
check(flying[1].faction == realm.id and flying[1].pilot.glide ~= nil, "for the realm, sliding out of its berth")
pass(60)
check(#flying == cfg.ships, string.format("%d go at first", cfg.ships))
assert(station:get(CoreComponents.Health)):setCurrentHealth(500)
pass(60)
check(#flying == cfg.ships + cfg.perHull / 2, string.format("%d with half its hull gone", #flying))
assert(station:get(CoreComponents.Health)):setCurrentHealth(1)
pass(90)
check(#flying == cfg.most and #laid == 13 - cfg.most, string.format("never more than %d", cfg.most))
local stays = false
for _, berth in ipairs(assert(Garrisons.here).berths) do stays = stays or berth.spec.class == "capital" and berth.ship ~= nil end
check(stays, "and no capital, for a foe with no firepower")
local ctx = assert(game.npcs)
check(assert(Garrisons.job(flying[1], ctx)):getName() == "Defending the garrison", "they circle it when nobody is in reach")
check(Garrisons.job(spawn(nil, "garrisonEscort", Position(0, 0, 0), 1, { faction = realm.id }), ctx) == nil, "a ship of no garrison has no part in it")
table.remove(flying)

flying[1].dead = true
table.remove(flying, 1)
pass(1)
check((Garrisons.losses["1:9"].warship or Garrisons.losses["1:9"].escort).count == 1, "one shot down is missed")

for _, record in ipairs(flying) do
    record.body:setPos(Position(60, 0, 60))
    record.pilot.glide = nil -- (out of its lane)
end
rawset(BerthApproach, "sizeOf", function() return 0.05, 0.2 end)
foe(false)
pass(cfg.calm + 2)
check(assert(Garrisons.job(flying[1], ctx)):getName() == "Returning to its berth", "it is quiet: they are called back")
for _, record in ipairs(flying) do
    record.pilot.glide = nil
    record.body:setPos(Position(-9, 0, 0)) -- all on one side
end
pass(1)
local backing, smooth = 0, true
---@type table<string, boolean>
local ends = {}
for _, record in ipairs(flying) do
    local glide = record.pilot.glide
    local path = glide and glide.lane and glide.path
    if path then
        backing = backing + 1
        local last = path.points[#path.points]
        ends[string.format("%.2f %.2f %.2f", last.x, last.y, last.z)] = true
        -- (no step of the way is a jump, or a sharp corner)
        local longest = 0
        for k = 0, 200 do
            local a, b = BerthApproach.at(path, path.roundTime * k / 200), BerthApproach.at(path, path.roundTime * (k + 1) / 200)
            longest = math.max(longest, math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 + (a.z - b.z) ^ 2))
        end
        smooth = smooth and longest < path.length * 0.02
        record.body:setPos(Position(last.x, last.y, last.z))
        record.pilot.glide = nil
    end
end
local places = 0
for _ in pairs(ends) do places = places + 1 end
check(backing == cfg.most and places == cfg.most, "the station takes every one in, each to a berth of its own")
check(smooth, "on a way without a jump in it")
pass(1)
check(#flying == 0 and #laid == 12, "and lies there again, one berth empty")

print("Test 3: saves")
local saved = Garrisons.snapshot()
Garrisons.restore(nil)
check(next(Garrisons.losses) == nil, "a new game has lost none")
Garrisons.restore(saved)
laid = {}
Garrisons.moor(game, station, "1:9")
check(#laid == 12, "a loaded game remembers the empty berth")
rawset(game, "simTime", assert(game.simTime) + cfg.rebuild.warship)
laid = {}
Garrisons.moor(game, station, "1:9")
check(#laid == 13 and Garrisons.losses["1:9"] == nil, "a ship is sent to fill it in time")
print("Test 4: its capitals, and the great gun")
local strong = raider(cfg.capitals.from * 0.9, "large")
pass(cfg.capitals.every * 2)
---@return integer
local function capitals()
    local n = 0
    for _, record in ipairs(flying) do
        if record.role == "garrisonCapital" then n = n + 1 end
    end
    return n
end
check(#flying > 0 and capitals() == 0, "a few raiders: its capitals stay")
raider(cfg.capitals.from * 0.2, "large")
pass(cfg.capitals.every * 2)
check(capitals() == 1, "a fleet with the firepower for it: one goes")
local health = assert(strong:get(CoreComponents.Health))
check(Worldbreaker.shot == nil, "a ravelin has no great gun")
rawset(station, "stationMuzzle", { place = Vec3f(0.4, 0, -5), out = Vec3f(0, 0, -1), bore = 0.5 })
local gun = cfg.worldbreaker
local fuel = Worldbreaker.fuel().id
local shelves = assert(station:get(Economy.Stock) or station:add(Economy.Stock()))
check(StationTradeSystem:targetStock(station, fuel) >= gun.fuel.units * gun.fuel.keeps, "its station wants Heliophos for it")
---@param seconds number
local function aim(seconds)
    for _ = 1, seconds * 20 do
        rawset(game, "simTime", assert(game.simTime) + 0.05)
        Garrisons.update(game, 0.05)
    end
end
said = {}
aim(2)
check(Worldbreaker.shot == nil and table.concat(said):find("has no Heliophos", 1, true) ~= nil, "with nothing to burn it is silent, and says so")
shelves:set(fuel, gun.fuel.units * 2 + 1)
aim(gun.charge * 0.8)
check(Worldbreaker.shot ~= nil and health:getCurrentHealth() == 60000, "a culverin's charges first")
aim(gun.charge * 0.2 + gun.seconds + 1)
check(Worldbreaker.shot == nil and math.abs(60000 - health:getCurrentHealth() - gun.damage * gun.seconds) <= gun.damage * 0.75,
    string.format("and burns for %d seconds", gun.seconds))
check(shelves:count(fuel) == gun.fuel.units + 1, string.format("on %d Heliophos off its shelves", gun.fuel.units))
aim(gun.charge + gun.seconds)
check(Worldbreaker.shot == nil, "then it is cold")
local kept = Garrisons.snapshot().cold["1:9"]
check(kept ~= nil and kept > assert(game.simTime), "and a save remembers that")
rawset(game, "simTime", kept)
---@type Position
local behind = Position(12, 0, 0)
for _, contact in ipairs(contacts) do
    contact.position = behind
    contact.body:setPos(behind)
end
---@return Vec3f
local function barrel() return stationBody:getRot():mulV(Vec3f(0, 0, -1)) end
aim(3)
check(Worldbreaker.shot == nil and barrel().z > -0.999, "for a ship abeam, the whole station begins to turn")
aim(math.pi / 2 / gun.turns + 4)
check(barrel().x > 0.98 and Worldbreaker.shot ~= nil, "until its barrel points at it")
aim(gun.charge + gun.seconds + 2)
local worst = 0
for _, berth in ipairs(assert(Garrisons.here).berths) do
    if berth.ship then
        local want = BerthLanes.placeOf(station, berth.spec)
        local lies = assert(berth.ship:get(PhysicsComponents.RigidBody)):getRigidBody():getPos()
        worst = math.max(worst, math.abs(want.x - lies.x) + math.abs(want.y - lies.y) + math.abs(want.z - lies.z))
    end
end
check(worst < 0.001, "and its berthed ships with it")
-- One that runs across the beam as it burns, and one that stays
---@param speed number
---@return number lost
local function crossing(speed)
    rawset(game, "simTime", assert(game.simTime) + gun.reload)
    shelves:set(fuel, gun.fuel.units)
    health:setCurrentHealth(60000)
    ---@type Position
    local at = Position(12, 0, 0)
    for _ = 1, 40 * 20 do
        local shot = Worldbreaker.shot
        if shot and shot.fired then at = Position(at.x, at.y, at.z + speed * 0.05) end
        for _, contact in ipairs(contacts) do
            contact.position = at
            contact.body:setPos(at)
        end
        aim(0.05)
    end
    return 60000 - health:getCurrentHealth()
end
local stood, ran = crossing(0), crossing(0.8)
check(stood > gun.damage * gun.seconds * 0.9 and ran < stood * 0.4, string.format("a quick ship gets out of the beam (%.0f damage, not %.0f)", ran, stood))
rawset(game, "simTime", assert(game.simTime) + gun.reload)
shelves:set(fuel, gun.fuel.units)
for _, contact in ipairs(contacts) do contact.position, contact.sizeClass = Position(0, 0, -9), "small" end
aim(1)
check(Worldbreaker.shot == nil, "nor at a small one")
for i = #contacts, 1, -1 do contacts[i] = nil end
aim(cfg.calm + 40)
check(barrel().z < -0.999, "all quiet: it turns back to how it stood")
Garrisons.restore(nil)
flying, laid = {}, {}
Garrisons.moor(game, station, "1:9")

print("Test 5: its end")
StationSieges.restore({ states = { ["1:9"] = { lost = true } } })
pass(1)
check(#laid == 13, "a station that begins to blow up still holds its ships")
pass(5)
check(#laid == 0 and Garrisons.here == nil, "and they go with it when it bursts")
foe(true)
pass(20)
check(#flying == 0, "nobody launches from a wreck")

print(string.format("\ntest-garrisons: %d passed, %d failed", passed, failed))
if failed > 0 then os.exit(1) end
