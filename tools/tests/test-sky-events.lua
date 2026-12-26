--[[----------------------------------------------------------------------------
  test-sky-events: what happens in the sky, and when

  Verifies:
    1. SkyEvents.plan: the same seeds and time give the same sky, whatever was
       asked before; every system of a galaxy sees the same supernovae.
    2. Nothing jumps in or out: an event is there from its start to its end.
    3. They are about as rare as Config.game.sky says.
    4. A comet crosses the sky slowly; brightness stays within 0..1.
    5. SystemSurveyLog: a recorded sight adds its worth to the survey data once,
       and a save keeps it.

  Usage:
      luajit tools/tests/test-sky-events.lua
------------------------------------------------------------------------------]]

local thisFile = debug.getinfo(1, "S").source:gsub("^@", "")
local repoRoot = thisFile:match("^(.*)[/\\]tools[/\\]tests[/\\][^/\\]+$") or "."
package.path = repoRoot .. "/tools/?.lua;" .. package.path

require("lib.headless-combat").setup({ repoRoot = repoRoot, quietWarn = true })

local SkyEvents = require("Modules.CelestialObjects.Managers.SkyEvents")
local SurveyLog = require("Modules.Exploration.Managers.SystemSurveyLog")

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

local c = Config.game.sky
---@type Vec3f[]
local knots = { Vec3f(1, 0, 0), Vec3f(0, 0, 1) }

---@param list SkyEvent[]
---@param kind SkyKind
---@return SkyEvent[]
local function only(list, kind)
    ---@type SkyEvent[]
    local out = {}
    for _, e in ipairs(list) do
        if e.kind == kind then out[#out + 1] = e end
    end
    return out
end

---@param list SkyEvent[]
---@return string
local function told(list)
    ---@type string[]
    local out = {}
    for i, e in ipairs(list) do
        out[i] = string.format("%s %.3f %.4f %.4f %.4f %.3f", e.kind, e.start, e.dir.x, e.dir.y, e.dir.z, e.own)
    end
    return table.concat(out, "\n")
end

-- 1. The same sky -------------------------------------------------------------
do
    local at = 100000
    local first = told(SkyEvents.plan(11, 5, knots, at))
    SkyEvents.plan(12, 5, knots, 5)
    check("the same seeds and time give the same sky", told(SkyEvents.plan(11, 5, knots, at)) == first)
    check("another system has another", told(SkyEvents.plan(12, 5, knots, at)) ~= first)
    local same, any = true, 0
    for i = 1, 40 do
        local t = i * 5000
        local here = only(SkyEvents.plan(11, 5, knots, t), "supernova")
        same = same and told(here) == told(only(SkyEvents.plan(99, 5, knots, t), "supernova"))
        any = any + #here
    end
    check("every system sees the galaxy's supernovae", same and any > 0)
end

-- 2 and 3. When, and how often --------------------------------------------------
do
    local hours, systems = 24, 6
    ---@type table<string, number>
    local seen = {}
    local late, over, count = 0, 0, 0
    for system = 1, systems do
        for t = 0, hours * 3600, 60 do
            for _, e in ipairs(SkyEvents.plan(system * 31, 5, knots, t)) do
                count = count + 1
                if e.start > t then late = late + 1 end
                if t >= e.ends then over = over + 1 end
                if e.kind == "comet" or e.kind == "birth" then seen[system .. e.key] = 1 end
            end
        end
    end
    check("nothing is there before it starts or after it ends", late == 0 and over == 0 and count > 0)
    local comets, births = 0, 0
    for key in pairs(seen) do
        if key:find("comet") then comets = comets + 1 else births = births + 1 end
    end
    local span = hours * 3600 * systems
    local wantComets, wantBirths = span / c.comet.every * c.comet.chance, span / c.birth.every * c.birth.chance
    check("comets come about as often as set", comets > 0.6 * wantComets and comets < 1.5 * wantComets)
    check("and new stars", births > 0.6 * wantBirths and births < 1.5 * wantBirths)
    local pulsars, right = 0, true
    for system = 1, 50 do
        local n = #only(SkyEvents.plan(system, 5, knots, 10), "pulsar")
        right = right and n >= c.pulsar.count[1] and n <= c.pulsar.count[2]
        pulsars = pulsars + n
    end
    check("a system has its pulsar or two", right and pulsars > 50)
    check("a sky with no nebula has no new stars", #only(SkyEvents.plan(31, 5, {}, 80000), "birth") == 0)
end

-- 4. How they move and shine ----------------------------------------------------
do
    local comets, fastest, span, dim, glare = 0, 0, 0, 0, 0
    for t = 0, 40 * 7200, 1800 do
        for _, e in ipairs(SkyEvents.plan(31, 5, knots, t)) do
            if e.kind == "comet" then
                comets = comets + 1
                local a, b = SkyEvents.where(e, t), SkyEvents.where(e, t + 1)
                fastest = math.max(fastest, math.acos(math.min(1, a:dot(b))))
                span = math.max(span, math.acos(math.max(-1, SkyEvents.where(e, e.start):dot(SkyEvents.where(e, e.ends)))))
            end
            for s = 0, 5 do
                local k = SkyEvents.brightness(e, t + s * 0.3)
                if e.ends > t + s * 0.3 then dim, glare = math.min(dim, k), math.max(glare, k) end
            end
        end
    end
    check("comets were there to look at", comets > 0)
    check("one crosses the sky as far as set", math.abs(span - c.comet.crosses) < 0.02)
    check("too slowly to see it move", fastest < 0.002)
    check("brightness stays within 0 and 1", dim >= 0 and glare <= 1)
end

-- 5. As survey data ------------------------------------------------------------
do
    SurveyLog:reset()
    SurveyLog:ensure(3, 0).visited = true
    ---@return integer
    local function base()
        local a = SurveyLog:appraisal(nil, 3, nil)
        return a and a.totalBaseCredits or 0
    end
    local before = base()
    SurveyLog:recordSight(3, "comet:4", 900)
    SurveyLog:recordSight(3, "comet:4", 900)
    check("a sight adds its worth, once", base() == before + 900)
    check("and is known", SurveyLog:hasSight(3, "comet:4") and not SurveyLog:hasSight(3, "comet:5"))
    local saved = SurveyLog:snapshot()
    SurveyLog:reset()
    SurveyLog:restore(saved)
    check("a save keeps it", SurveyLog:hasSight(3, "comet:4") and base() == before + 900)
end

print(string.format("test-sky-events: %d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
