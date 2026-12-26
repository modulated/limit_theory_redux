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

local CoreComponents = env.CoreComponents
local Factions = require("Modules.NPC.Factions")
local GalaxyGenerator = require("Modules.Navigation.Managers.GalaxyGenerator")
local GarrisonSites = require("Modules.NPC.GarrisonSites")
local Garrisons = require("Modules.NPC.Garrisons")
local NpcComponents = require("Modules.NPC.Components")
local PhysicsComponents = env.PhysicsComponents
local Polities = require("Modules.NPC.Polities")
local ScaleConfig = require("Config.Gen.UniverseScaleConfig")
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
    for i = 1, 4 do berths[i] = { place = Vec3f(i, 0, 0), out = Vec3f(0, 0, 1), up = Vec3f(0, 1, 0), class = "warship" } end
    for i = 5, 12 do berths[i] = { place = Vec3f(i - 4, 1, 0), out = Vec3f(0, 0, 1), up = Vec3f(0, 1, 0), class = "escort" } end
    berths[13] = { place = Vec3f(0, 2, 0), out = Vec3f(0, 0, 1), up = Vec3f(0, 1, 0), class = "capital" }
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
        Garrisons.update(game)
    end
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
check(stays, "and never a capital")
local ctx = assert(game.npcs)
check(assert(Garrisons.job(flying[1], ctx)):getName() == "Defending the garrison", "they circle it when nobody is in reach")
check(Garrisons.job(spawn(nil, "garrisonEscort", Position(0, 0, 0), 1, { faction = realm.id }), ctx) == nil, "a ship of no garrison has no part in it")
table.remove(flying)

flying[1].dead = true
table.remove(flying, 1)
pass(1)
check(assert(Garrisons.losses["1:9"]).count == 1, "one shot down is missed")

for _, record in ipairs(flying) do record.body:setPos(Position(60, 0, 60)) end
foe(false)
pass(cfg.calm + 2)
check(assert(Garrisons.job(flying[1], ctx)):getName() == "Returning to its berth", "it is quiet: they are called back")
for _, record in ipairs(flying) do
    record.pilot.glide = nil
    for _, berth in ipairs(assert(Garrisons.here).berths) do
        if berth.out == record then record.body:setPos(Garrisons.doorOf(station, berth.spec)) end
    end
end
pass(1)
local backing = 0
for _, record in ipairs(flying) do
    local glide = record.pilot.glide
    if glide and glide.to then
        backing = backing + 1
        record.body:setPos(glide.to)
        record.pilot.glide = nil
    end
end
check(backing == cfg.most, "each backs into its own berth")
pass(1)
check(#flying == 0 and #laid == 12, "and lies there again, one berth empty")

print("Test 3: saves, and its end")
local saved = Garrisons.snapshot()
Garrisons.restore(nil)
check(next(Garrisons.losses) == nil, "a new game has lost none")
Garrisons.restore(saved)
laid = {}
Garrisons.moor(game, station, "1:9")
check(#laid == 12, "a loaded game remembers the empty berth")
rawset(game, "simTime", assert(game.simTime) + cfg.rebuild)
laid = {}
Garrisons.moor(game, station, "1:9")
check(#laid == 13 and Garrisons.losses["1:9"] == nil, "a ship is sent to fill it in time")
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
