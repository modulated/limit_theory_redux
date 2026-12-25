--[[----------------------------------------------------------------------------
  test-moons-and-ore-picks: moons hold what their kind can, and a rock keeps
  its ore

  Verifies:
    1. PlanetTables: no icy moon close to a star, mostly icy ones far out, and
       more round an icy planet than a barren one.
    2. Moons.mineral: an icy moon gives an ore of [composition.moon_icy], a
       rocky one of [composition.moon_rocky], by the type it was made with.
    3. AsteroidOre.forAsteroid: a rock holds the same ore whatever the
       system's hostility.
    4. MiningClaims: a realm claims rare ore where it is in control; a permit
       lifts that until it runs out, and is saved.
    5. OreTurning: a rift turns part of a field, nearest rocks first, smoothly,
       and it settles back; midway a rock gives both ores.

  Usage:
      luajit tools/tests/test-moons-and-ore-picks.lua
------------------------------------------------------------------------------]]

local thisFile = debug.getinfo(1, "S").source:gsub("^@", "")
local repoRoot = thisFile:match("^(.*)[/\\]tools[/\\]tests[/\\][^/\\]+$") or "."
package.path = repoRoot .. "/tools/?.lua;" .. package.path

local combat = require("lib.headless-combat").setup({ repoRoot = repoRoot, quietWarn = true })

local CoreComponents = require("Modules.Core.Components")
local CelestialComponents = require("Modules.CelestialObjects.Components")
dofile(repoRoot .. "/script/Enums/Gen.lua")
local PlanetTables = require("Config.Gen.Rulesets.PlanetTables")
local Moons = require("Modules.CelestialObjects.Managers.Moons")
local AsteroidOre = require("Shared.Helpers.AsteroidOre")
local OreData = require("Shared.Data.OreData")
local Items = require("Shared.Registries.Items")

local passed, failed = 0, 0
---@param label string
---@param ok boolean
local function check(label, ok)
    if ok then
        passed = passed + 1
    else
        failed = failed + 1
        print("FAIL  " .. label)
    end
end

-- 1. Where the ice is ---------------------------------------------------------
local T = Enums.Gen.PlanetTypes
check("no ice close to the star", PlanetTables.icyMoonChance(T.Icy, 0.5) == 0)
check("none round a lava world, wherever it is", PlanetTables.icyMoonChance(T.Lava, 8) == 0)
check("mostly ice far out", PlanetTables.icyMoonChance(T.GasGiant, 10) > 0.6)
check("more round an icy planet than a barren one",
    PlanetTables.icyMoonChance(T.Icy, 4) > PlanetTables.icyMoonChance(T.Barren, 4) + 0.2)
for _, planetType in pairs(T) do
    for _, orbit in ipairs({ 0.1, 1.5, 3, 20 }) do
        local chance = PlanetTables.icyMoonChance(planetType, orbit)
        check(planetType .. ": a chance is a chance", chance >= 0 and chance <= 1)
    end
end

-- 2. What a moon holds --------------------------------------------------------
for _, kind in ipairs({ "Icy", "Rocky" }) do
    ---@type table<integer, boolean>
    local allowed = {}
    for _, e in ipairs(OreData.composition(kind == "Icy" and "moon_icy" or "moon_rocky")) do allowed[e.id] = true end
    ---@type table<integer, boolean>
    local found = {}
    local kinds, right = 0, true
    for seed = 1, 200 do
        local id, icy = Moons.mineral(combat.Entity.Create("MoonEntity",
            CoreComponents.Seed(seed), CoreComponents.Type(kind)))
        right = right and allowed[id] == true and icy == (kind == "Icy")
        if not found[id] then found[id], kinds = true, kinds + 1 end
    end
    check(kind .. " moons hold only their own minerals", right)
    check(kind .. " moons do not all hold the same", kinds >= 2)
end

-- 3. A rock keeps its ore -----------------------------------------------------
local MiningClaims = require("Modules.Economy.Managers.MiningClaims")
local Polities = require("Modules.NPC.Polities")
local field = combat.Entity.Create("AsteroidBeltEntity",
    CelestialComponents.Composition(OreData.composition("standard_belt_metallic")))
do
    ---@param hostility integer
    ---@return ItemDefinition[]
    local function oresAt(hostility)
        MiningClaims:enterSystem(1, hostility)
        ---@type ItemDefinition[]
        local out = {}
        for seed = 1, 2000 do out[seed] = (AsteroidOre.forAsteroid(field, { rotSeed = seed, scale = 1 })) end
        return out
    end
    local safe, wild = oresAt(1), oresAt(4)
    local same, rare = true, 0
    for i = 1, #safe do
        same = same and safe[i] == wild[i]
        if not OreData.allowedAtHostility(safe[i].id, 1) then rare = rare + 1 end
    end
    check("a rock holds the same ore whoever holds the system", same)
    check("a safe system's rocks hold rare ore too", rare > 200)
end

-- 4. Claims and permits -------------------------------------------------------
do
    local iridite = assert(Items:getByName("Iridite")).id
    local siderite = assert(Items:getByName("Siderite")).id
    Polities:reset()
    local realm = Polities:add("security", { name = "Test Realm", short = "Test", color = { 1, 1, 1 } })
    local clan = Polities:add("pirate", { name = "Test Clan", short = "Clan", color = { 1, 1, 1 } })
    Polities.hold[7] = { owner = realm.id, shares = { [realm.id] = 1 } }
    Polities.hold[8] = { owner = clan.id, shares = { [clan.id] = 1 } }
    MiningClaims:reset()
    MiningClaims:enterSystem(7, 1)
    check("a realm claims rare ore in its secure system", MiningClaims:claimed(iridite))
    check("and leaves the common ore to anyone", not MiningClaims:claimed(siderite))
    check("cutting it without a permit is poaching", MiningClaims:poaching(iridite, 100))
    local price = MiningClaims:price({ field })
    check("a permit costs a sensible sum (" .. price .. ")", price >= 3000 and price <= 20000)
    MiningClaims.permits[7] = 100 + 3600
    check("with a permit it is not", not MiningClaims:poaching(iridite, 200))
    check("until it runs out", MiningClaims:poaching(iridite, 3701))
    local saved = MiningClaims:snapshot(200)
    MiningClaims:restore(saved)
    MiningClaims:enterSystem(7, 1)
    check("a save keeps the permit", MiningClaims:permitLeft(200) == 3500)
    check("and drops one that has run out", #MiningClaims:snapshot(4000).permits == 0)
    MiningClaims:enterSystem(7, 3)
    check("nothing is claimed once the system is contested", not MiningClaims:claimed(iridite))
    MiningClaims:enterSystem(8, 1)
    check("nor in a clan's", not MiningClaims:claimed(iridite))
end

-- 5. A rift turns the rock beside it -------------------------------------------
do
    local OreTurning = require("Modules.Exploration.Managers.OreTurning")
    local c = Config.game.turning
    ---@type AsteroidField
    local place = { index = 1, px = 0, py = 0, pz = 0, radius = 50, count = 140 }
    ---@type FieldTurning
    local state = { systemId = 1, field = 1, zone = "1:1", gen = 0, itemId = 1, start = 1000,
        ends = 1000 + c.turnSeconds, x = 56, y = 0, z = 0 }
    ---@type BeltAsteroidRecord[]
    local rocks = {}
    for i = 1, 2000 do
        rocks[i] = { rotSeed = i * 7919, scale = 1, field = 1, px = (i * 37 % 100) - 50, py = 0, pz = (i * 61 % 100) - 50 }
    end
    local last = OreTurning.progress(state, 0)
    check("nothing has turned before it opens", last == 0)
    local steepest, most, back = 0, 0, 0
    for t = 0, 1000 + c.turnSeconds + c.settleSeconds + 100, 10 do
        local p = OreTurning.progress(state, t)
        steepest, most, last = math.max(steepest, math.abs(p - last)), math.max(most, p), p
        back = p
    end
    check("it turns all the way while the rift stands", most > 0.99)
    check("and never at a stroke", steepest < 0.005)
    check("and settles back once it is gone", back == 0)
    local turned, nearTurned, farTurned, partly = 0, 0, 0, 0
    for _, a in ipairs(rocks) do
        local half, full = OreTurning.shareOf(state, place, a, 0.5), OreTurning.shareOf(state, place, a, 1)
        if full >= 0.999 then turned = turned + 1 end
        if half > 0 and half < 1 then partly = partly + 1 end
        if half >= 1 then
            if a.px > 0 then nearTurned = nearTurned + 1 else farTurned = farTurned + 1 end
        end
    end
    check("about a third of the rocks turn in the end", math.abs(turned / #rocks - c.rocks) < 0.05)
    check("those nearest the rift first", nearTurned > farTurned * 5)
    check("some give both ores midway", partly > 20)
    check("what it turns to is one of the ores for it", OreTurning.pick(12345) ~= nil)

    -- Through AsteroidOre, as the miner sees it
    local moralite = assert(Items:getByName("Moralite"))
    local share = 0.4
    AsteroidOre.setTurning(function() return moralite, share end)
    local before = AsteroidOre.forAsteroid(field, { rotSeed = 11, scale = 1 })
    local _, _, into, far = AsteroidOre.forAsteroid(field, { rotSeed = 11, scale = 1 })
    check("midway a rock is still its own ore, with the other in it", before ~= moralite and into == moralite and far == 0.4)
    share = 1
    check("and all the other when it is done", (AsteroidOre.forAsteroid(field, { rotSeed = 11, scale = 1 })) == moralite)
    AsteroidOre.setTurning(nil)
end

print(string.format("test-moons-and-ore-picks: %d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
