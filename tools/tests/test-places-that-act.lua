--[[----------------------------------------------------------------------------
  test-places-that-act: the hidden places that do something to a ship (The
  Slingstone's throw, The Old Pilot's loop, The Quiet Field, The Listening
  Ring), the Conclave's observatories at a galaxy's edge, and the module
  only they sell.

  Usage:
      luajit tools/tests/test-places-that-act.lua
----------------------------------------------------------------------------]]

---@type string
local repoRoot = (function()
    local thisFile = debug.getinfo(1, "S").source:gsub("^@", "")
    return thisFile:match("^(.*)[/\\]tools[/\\]tests[/\\]test%-places%-that%-act%.lua$") or "."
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
HeadlessEnv.setPreload("Modules.Navigation.Systems.SystemOverview", function()
    return { invalidate = function() end }
end)

local Fittings = require("Shared.Registries.Fittings")
local GalaxyGenerator = require("Modules.Navigation.Managers.GalaxyGenerator")
local Items = require("Shared.Registries.Items")
local Landmarks = require("Modules.Exploration.Managers.Landmarks")
local Observatories = require("Modules.Exploration.Managers.Observatories")
local PhysicsComponents = require("Modules.Physics.Components")
local QuietField = require("Modules.Exploration.QuietField")
local ScaleConfig = require("Config.Gen.UniverseScaleConfig")
local StationNames = require("Shared.Generation.StationNames")
local StrayHelm = require("Modules.Exploration.StrayHelm")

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

---@param a LandmarkPoint
---@param b LandmarkPoint
---@return number
local function apart(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 + (a.z - b.z) ^ 2) end

--- A way at random, all of them as likely.
---@param rng RNG
---@return LandmarkPoint
local function anyWay(rng)
    local y, a = rng:getUniform() * 2 - 1, rng:getUniform() * 2 * math.pi
    local r = math.sqrt(1 - y * y)
    return { x = math.cos(a) * r, y = y, z = math.sin(a) * r }
end

-- The Slingstone: never into anything, and never nowhere
do
    ---@type integer, integer, integer
    local struck, short, turned = 0, 0, 0
    for seed = 1, 400 do
        local rng = RNG.Create(seed)
        ---@type LandmarkSolid[]
        local solids = { { pos = { x = 0, y = 0, z = 0 }, clear = 1.2e6 } }
        for _ = 1, rng:getInt(2, 8) do
            local a, r = rng:getUniform() * 2 * math.pi, 2e6 + 9e6 * rng:getUniform()
            solids[#solids + 1] = { pos = { x = math.cos(a) * r, y = 0, z = math.sin(a) * r },
                clear = 20000 + 300000 * rng:getUniform() }
        end
        -- (it stands beside one of them, clear of all)
        local by, way = assert(solids[2]), anyWay(rng)
        local from = { x = by.pos.x + way.x * by.clear * 1.6, y = by.pos.y + way.y * by.clear * 1.6,
            z = by.pos.z + way.z * by.clear * 1.6 }
        local asked = anyWay(rng)
        local dir, length = StrayHelm.course(from, asked, solids)
        if length < StrayHelm.THROW.least then short = short + 1 end
        if dir.x * asked.x + dir.y * asked.y + dir.z * asked.z < 0.999 then turned = turned + 1 end
        for step = 0, 200 do
            local s = length * step / 200
            local p = { x = from.x + dir.x * s, y = from.y + dir.y * s, z = from.z + dir.z * s }
            for _, solid in ipairs(solids) do
                if apart(solid.pos, from) > solid.clear and apart(solid.pos, p) < solid.clear * 0.999 then
                    struck = struck + 1
                end
            end
        end
    end
    check(struck == 0, "400 throws, and none through a star, a planet or a moon")
    check(short == 0, "none ends where it began")
    check(turned < 120, "most go the way the ship was heading (" .. turned .. " turned aside)")

    local from, ahead = { x = 0, y = 0, z = 0 }, { x = 1, y = 0, z = 0 }
    local dir, length = StrayHelm.course(from, ahead, {})
    check(dir.x > 0.999 and length == StrayHelm.THROW.length, "with nothing in the way, straight on and all the way")
    local aside = StrayHelm.course(from, ahead, {}, function(p) return p.x < 5e6 end)
    check(aside.x < 0.999, "it does not end where a ship may not come out")
end

-- The Old Pilot: back where it began, never through the lab
do
    ---@type number, number
    local open, room = 0, math.huge
    for seed = 1, 200 do
        local rng = RNG.Create(seed * 31)
        local ahead = anyWay(rng)
        -- (its up: anything square to that)
        local other = anyWay(rng)
        local dot = ahead.x * other.x + ahead.y * other.y + ahead.z * other.z
        local up = { x = other.x - ahead.x * dot, y = other.y - ahead.y * dot, z = other.z - ahead.z * dot }
        local n = math.sqrt(up.x ^ 2 + up.y ^ 2 + up.z ^ 2)
        up = { x = up.x / n, y = up.y / n, z = up.z / n }
        local lab = anyWay(rng)
        lab = { x = lab.x * 0.5, y = lab.y * 0.5, z = lab.z * 0.5 }
        local loop = StrayHelm.loopFrom({ x = 0, y = 0, z = 0 }, ahead, up, 0.4, lab, 0.15)
        local first, last = StrayHelm.loopAt(loop, 0), StrayHelm.loopAt(loop, 1)
        local gap = apart(first, last)
        if gap > open then open = gap end
        for i = 0, 60 do
            local d = apart(StrayHelm.loopAt(loop, i / 60), lab)
            if d < room then room = d end
        end
    end
    check(open < 1e-6, "every loop closes")
    check(room > 0.15, string.format("and none goes through the lab (nearest %.2f)", room))
end

-- The Quiet Field
do
    local ship = env.makeMockShip({ name = "Gunner", pos = { x = 0.5, y = 0, z = 0 } })
    local cmp = ship:get(PhysicsComponents.RigidBody)
    local body = cmp and cmp:getRigidBody() or nil
    check(body ~= nil and not QuietField.holds(body), "with no field about, guns fire")
    QuietField.at, QuietField.radius = { x = 0, y = 0, z = 0 }, 1
    check(QuietField.holds(body), "inside the field they do not")
    QuietField.at = { x = 5, y = 0, z = 0 }
    check(not QuietField.holds(body), "outside it they do")
    QuietField.at = nil
end

-- The observatories

---@param p Position
---@param x number
---@param y number
---@param z number
---@return number
local function away(p, x, y, z)
    return math.sqrt((p.x - x) ^ 2 + (p.y - y) ^ 2 + (p.z - z) ^ 2)
end

---@param list number[]
---@return number
local function mean(list)
    ---@type number
    local sum = 0
    for _, v in ipairs(list) do sum = sum + v end
    return sum / #list
end

--- What is wrong with where a galaxy's observatories are, if anything.
---@param galaxy Galaxy
---@return string|nil
local function misplaced(galaxy)
    local with, k = Observatories.systems(galaxy), #galaxy.systems
    ---@type integer
    local n = 0
    for id in pairs(with) do
        n = n + 1
        if not galaxy.systems[id] then return "one is in no system" end
    end
    if with[1] then return "one is in the home system" end
    if n ~= Observatories.count(k) then return string.format("%d of them in %d systems", n, k) end
    -- They are out at the edge: further from the middle than the rest
    ---@type number, number, number
    local mx, my, mz = 0, 0, 0
    for _, system in ipairs(galaxy.systems) do
        local p = system.position
        mx, my, mz = mx + p.x / k, my + p.y / k, mz + p.z / k
    end
    ---@type number[], number[]
    local out, all = {}, {}
    for _, system in ipairs(galaxy.systems) do
        local d = away(system.position, mx, my, mz)
        all[#all + 1] = d
        if with[system.id] then out[#out + 1] = d end
    end
    if mean(out) <= mean(all) then return "they are nearer the middle than the rest" end
    return nil
end

do
    ---@type string|nil
    local bad = nil
    for seed = 1, 60 do
        bad = bad or misplaced(GalaxyGenerator:generate(seed * 977, { position = Position(0, 0, 0), name = "Home" },
            ScaleConfig.universe, Config.game.galaxy))
    end
    check(bad == nil, "every galaxy has a few observatories, at its edge" .. (bad and ": " .. bad or ""))
    check(Observatories.count(6) == 2 and Observatories.count(15) == 3 and Observatories.count(25) == 5,
        "more of them the larger it is")
    check(not Observatories.at(nil, 1), "and none where there is no galaxy")
    ---@type GalaxySystem
    local system = { id = 4, name = "Stonewell", seed = 99, position = Position(0, 0, 0), links = {} }
    check(StationNames.forStation(system, 5, { role = "observatory" }):find(" Observatory$") ~= nil,
        "each is called an observatory")
end

-- The Deep Astrolabe
do
    ---@type FittingDefinition|nil
    local astrolabe = nil
    for _, fitting in ipairs(Fittings:getAll()) do
        if fitting.conclave then astrolabe = fitting end
    end
    assert(astrolabe)
    local item = Items:getDefinition(astrolabe.itemId)
    check(item ~= nil and item.prize == true, "the Conclave's instrument is on no market")
    check(astrolabe.ability == nil, "it works by itself")

    local ship = env.makeMockShip({ name = "Finder", pos = { x = 0, y = 0, z = 0 } })
    local mock = env.makeMockGame({ playerShip = ship, seed = 7, currentSystemId = 1 })
    ---@type number
    local far = 1
    rawset(mock, "fitStat", function(_, stat, base) return stat == "placeRange" and far or base end)
    local reach = require("Shared.Data.LandmarkData").settings().detectRange
    ---@type Landmark
    local place = { def = assert(require("Shared.Data.LandmarkData").byId("longTable")), seed = 1,
        position = { x = reach * 2, y = 0, z = 0 }, entity = ship }
    Landmarks:reset()
    Landmarks.here = { place }
    check(#Landmarks:mapEntries(mock) == 0, "a place twice as far as sensors reach is not heard")
    far = (astrolabe.effects.scale or {}).placeRange or 1
    local heard = Landmarks:mapEntries(mock)[1]
    check(far == 2.5 and heard ~= nil and heard.signature == true, "with the astrolabe aboard it is, faintly")
    check(heard ~= nil and heard.label ~= place.def.name, "and without its name")
    Landmarks:reset()
end

print(string.format("\ntest-places-that-act: %d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
