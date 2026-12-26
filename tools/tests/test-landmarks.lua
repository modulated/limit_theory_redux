--[[----------------------------------------------------------------------------
  test-landmarks: the places every galaxy hides (Exploration.Managers.Landmarks,
  res/data/landmarks.toml) and the Meridian Log's chart of them
  (UI.MeridianChart): that every galaxy holds all of them, that each can be
  heard from something on the map and flown to, what finding one changes, and
  the save round trip.

  Usage:
      luajit tools/tests/test-landmarks.lua
----------------------------------------------------------------------------]]

---@type string
local repoRoot = (function()
    local thisFile = debug.getinfo(1, "S").source:gsub("^@", "")
    return thisFile:match("^(.*)[/\\]tools[/\\]tests[/\\]test%-landmarks%.lua$") or "."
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

-- (the chart's drawing is not tried here, only where it puts things)
HeadlessEnv.setPreload("UI.DrawEx", function() return {} end)
HeadlessEnv.setPreload("Modules.Navigation.Systems.SystemOverview", function()
    return { invalidate = function() end }
end)
HeadlessEnv.setPreload("UI.MapFrame", function() return {} end)
HeadlessEnv.setPreload("UI.HmGui.Styles.EdgeStyle", function() return {} end)

local GalaxyGenerator = require("Modules.Navigation.Managers.GalaxyGenerator")
local LandmarkData = require("Shared.Data.LandmarkData")
local Landmarks = require("Modules.Exploration.Managers.Landmarks")
local LoreData = require("Shared.Data.LoreData")
local MeridianChart = require("UI.MeridianChart")
local ScaleConfig = require("Config.Gen.UniverseScaleConfig")
local SystemNames = require("Shared.Generation.SystemNames")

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

local places, settings = LandmarkData.places(), LandmarkData.settings()

-- The data
do
    ---@type string|nil
    local bad = nil
    for _, def in ipairs(places) do
        local word = def.word and LoreData.byName(def.word)
        if def.text and #def.text > 260 then bad = def.name .. ": its card is too long for the tooltip" end
        if def.text and word and def.text == word.text then bad = def.name .. " changes nothing" end
        for _, line in ipairs(def.figure) do
            if #line < 4 or #line % 2 ~= 0 then bad = def.name .. ": a line of its constellation has no end" end
            for _, v in ipairs(line) do
                if math.abs(v) > 90 then bad = def.name .. ": its constellation is too large" end
            end
        end
        if #def.figure == 0 then bad = def.name .. " has no constellation" end
        local picture = io.open(repoRoot .. "/res/tex2d/landmark/" .. def.id .. ".png", "rb")
        if picture then picture:close() else bad = def.name .. " has no picture" end
        local scenes = io.open(repoRoot .. "/script/Modules/Exploration/LandmarkScenes.lua", "r")
        local source = scenes and scenes:read("*a") or ""
        if scenes then scenes:close() end
        if not source:find("builders." .. def.id .. "(", 1, true) then bad = "nothing stands at " .. def.name end
    end
    check(bad == nil, "every place has a scene, a picture, a constellation and a card that fits" .. (bad and ": " .. bad or ""))
end

-- Every galaxy holds all of them, as evenly as they go
do
    ---@type string|nil
    local bad = nil
    ---@type table<integer, boolean>
    local seen = {}
    for systems = 5, 26 do
        for seed = 1, 40 do
            local systemOf = Landmarks.deal(seed * 991, systems)
            ---@type integer[]
            local count = {}
            for i = 1, systems do count[i] = 0 end
            for _, def in ipairs(places) do
                local at = systemOf[def.id]
                if not at or not count[at] then
                    bad = string.format("%s is nowhere (seed %d, %d systems)", def.id, seed, systems)
                else
                    count[at] = count[at] + 1
                end
            end
            local least, most = math.huge, 0
            for _, n in ipairs(count) do least, most = math.min(least, n), math.max(most, n) end
            if most - least > 1 then bad = string.format("%d in one system, %d in another", most, least) end
            if systems == 15 then seen[systemOf.longTable or 0] = true end
        end
    end
    check(bad == nil, "every galaxy of 5 to 26 systems holds every place, spread evenly" .. (bad and ": " .. bad or ""))
    ---@type integer
    local different = 0
    for _ in pairs(seen) do different = different + 1 end
    check(different > 8, "a place is in a different system from one galaxy to the next")
end

-- Each lies where the weakest hull hears it from something on the map, and
-- clear of everything there is to fly into
do
    local WEAKEST = 0.75 -- the least sensorStrength of any hull (HullDefs)
    ---@type integer, integer, integer
    local unheard, buried, burnt = 0, 0, 0
    for seed = 1, 400 do
        local rng = RNG.Create(seed)
        ---@type LandmarkPoint[]
        local anchors = {}
        ---@type LandmarkSolid[]
        local solids = { { pos = { x = 0, y = 0, z = 0 }, clear = 600000 } }
        for i = 1, rng:getInt(1, 8) do
            local a, r = rng:getUniform() * 2 * math.pi, 2e6 + 6e6 * rng:getUniform()
            anchors[i] = { x = math.cos(a) * r, y = 0, z = math.sin(a) * r }
            solids[#solids + 1] = { pos = assert(anchors[i]), clear = 20000 + 300000 * rng:getUniform() }
        end
        -- (the star's own heat: nothing within this of it)
        ---@param p LandmarkPoint
        ---@return boolean
        local function clear(p) return p.x * p.x + p.y * p.y + p.z * p.z > 1.2e6 ^ 2 end
        local pos, ok = Landmarks.spot(rng, anchors, solids, clear)
        ---@type number
        local near = math.huge
        for _, a in ipairs(anchors) do
            near = math.min(near, math.sqrt((a.x - pos.x) ^ 2 + (a.y - pos.y) ^ 2 + (a.z - pos.z) ^ 2))
        end
        if near > settings.detectRange * WEAKEST then unheard = unheard + 1 end
        for _, s in ipairs(solids) do
            local d = math.sqrt((s.pos.x - pos.x) ^ 2 + (s.pos.y - pos.y) ^ 2 + (s.pos.z - pos.z) ^ 2)
            if d < s.clear then buried = buried + 1 end
        end
        if not ok or not clear(pos) then burnt = burnt + 1 end
    end
    check(unheard == 0, "in 400 systems, the weakest hull hears each place from a gate, a planet or a belt")
    check(buried == 0 and burnt == 0, "in 400 systems, none is inside anything or in the star's heat")
end

-- The chart: every star apart from the others, inside the disc, and still
-- where it was when more places are added to a galaxy's list
do
    ---@type number, number
    local nearest, furthest = math.huge, 0
    for seed = 1, 30 do
        local rng = RNG.Create(seed)
        ---@type MeridianChartPoint[]
        local points = {}
        for i = 1, 60 do
            -- (three to a system: on top of each other to begin with)
            local s = RNG.Create(seed * 100 + math.floor(i / 3))
            points[i] = { id = "p" .. i, x = s:getUniform() * 1000 + rng:getUniform(), z = s:getUniform() * 1000 }
        end
        local at = MeridianChart.layout(points)
        for i = 1, 60 do
            local a = assert(at["p" .. i])
            furthest = math.max(furthest, math.sqrt(a.x * a.x + a.y * a.y))
            for j = i + 1, 60 do
                local b = assert(at["p" .. j])
                nearest = math.min(nearest, math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2))
            end
        end
    end
    check(nearest > 0.05, string.format("sixty stars on the chart never touch (nearest %.3f)", nearest))
    check(furthest < 1.1, string.format("and none is off it (furthest %.2f)", furthest))
end

-- Finding one
local galaxy = GalaxyGenerator:generate(707, { position = Position(0, 0, 0), name = "LogHome" },
    ScaleConfig.universe, Config.game.galaxy)
local ship = env.makeMockShip({ name = "Finder", pos = { x = 0, y = 0, z = 0 } })
local mock = env.makeMockGame({ playerShip = ship, seed = 733, currentSystemId = 1 })
rawset(mock, "galaxy", galaxy)
rawset(mock, "simTime", 40)
rawset(mock, "notify", function() end)

Landmarks:reset()
check(#Landmarks.found == 0, "a new game's log is blank")
MeridianChart.open()
check(MeridianChart.picked == nil, "and its chart points at nothing")
MeridianChart.step(mock, 1)
check(MeridianChart.picked == nil, "the wheel does nothing on a blank chart")

---@param id string
local function find(id)
    ---@type Landmark
    local place = { def = assert(LandmarkData.byId(id)), seed = 1, position = { x = 0, y = 0, z = 0 }, entity = ship }
    Landmarks:find(mock, place)
end
local def = assert(LandmarkData.byId("longTable"))
local word = assert(LoreData.byName(assert(def.word)))
local before = LoreData.textOf(word)
find("longTable")
find("longTable")
check(#Landmarks.found == 1 and Landmarks:isFound("longTable"), "a place is found once")
local after, changed = LoreData.textOf(word)
check(before ~= after and after == def.text and changed == true, "finding it changes its word's card, and marks it changed")

find("queue")
find("mender")
MeridianChart.open()
check(MeridianChart.picked == "mender", "the chart opens at the last place found")
---@type table<string, boolean>
local reached = {}
for _ = 1, 3 do
    MeridianChart.step(mock, 1)
    reached[MeridianChart.picked or ""] = true
end
check(reached.longTable and reached.queue and reached.mender, "the wheel goes round every star and back")

-- Kept in a save
local kept = Landmarks:save()
Landmarks:reset()
check(#Landmarks.found == 0 and LoreData.textOf(word) == before, "a new game forgets them, and the cards are as they were")
Landmarks:restore(kept)
check(#Landmarks.found == 3 and assert(Landmarks.found[1]).id == "longTable" and LoreData.textOf(word) == def.text,
    "a load brings them back, in order, with their cards")

-- The galaxy's name
do
    ---@type table<string, boolean>
    local names = {}
    ---@type integer
    local n = 0
    for seed = 1, 200 do
        local name = SystemNames.galaxy(seed * 77)
        if not names[name] then names[name], n = true, n + 1 end
    end
    check(n > 150, "galaxies are seldom called the same: " .. n .. " names in 200")
    check(SystemNames.galaxy(5) == SystemNames.galaxy(5) and galaxy.name == SystemNames.galaxy(707),
        "a galaxy keeps its name: " .. galaxy.name)
end

print(string.format("\ntest-landmarks: %d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
