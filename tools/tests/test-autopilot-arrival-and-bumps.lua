--[[----------------------------------------------------------------------------
  test-autopilot-arrival-and-bumps: flying to things, round them, and into them

  Verifies:
    1. Sidestep: a ship flown at a rock dead ahead, off centre, or starting
       right beside it, or at two rocks at once, goes round without touching
       them, its course never jumping, and gets there.
    2. AutoPilotSystem.gettingNowhere: bouncing off something without getting
       nearer lets go within seconds; flying on, or going round, does not.
    3. AutoPilotSystem.driveRanges / estimateTime: from the drive's end to
       letting go is a moment, not a glide.
    4. Bumps.soften: the way in is stopped (never let through), the way along
       is kept, it comes off slowly, and scraping along never winds up a spin.
    5. AsteroidFields.stopAlong: a ship flying to a field stops outside it,
       and short of a stray rock on its way in.

  Usage:
      luajit tools/tests/test-autopilot-arrival-and-bumps.lua
------------------------------------------------------------------------------]]

local thisFile = debug.getinfo(1, "S").source:gsub("^@", "")
local repoRoot = thisFile:match("^(.*)[/\\]tools[/\\]tests[/\\][^/\\]+$") or "."
package.path = repoRoot .. "/tools/?.lua;" .. package.path

local HeadlessEnv = require("lib.headless_env")
HeadlessEnv.setup({ repoRoot = repoRoot, quietWarn = true })
HeadlessEnv.setGlobal("Vec3f",
    ---@param x? number
    ---@param y? number
    ---@param z? number
    ---@return { x: number, y: number, z: number }
    function(x, y, z) return { x = x or 0, y = y or 0, z = z or 0 } end
)
HeadlessEnv.setGlobal("Config", { game = { travelDrive = { chargeRequired = 5 } } })
for _, name in ipairs({ "Modules.Physics.Components", "Modules.Constructs.Components",
    "Modules.Core.Components", "Modules.CelestialObjects.Components", "Modules.PhysicalEntity", "Core.ECS.Registry",
    "Shared.Helpers.RaycastHelper", "Shared.Helpers.AsteroidVisuals" }) do
    HeadlessEnv.setPreload(name, function() return {} end)
end
-- A rock reaches as far as its scale here
HeadlessEnv.setPreload("Modules.CelestialObjects.Systems.AsteroidColliders", function()
    ---@param a BeltAsteroidRecord
    ---@return number
    local function span(a) return a.scale end
    return { span = span }
end)

local AsteroidFields = require("Modules.Exploration.Managers.AsteroidFields")
local Sidestep = require("Modules.Constructs.Managers.Sidestep")
local Bumps = require("Modules.Physics.Bumps")
local AutoPilotSystem = require("Modules.Constructs.Systems.AutoPilotSystem")

local failures, checks = 0, 0
---@param label string
---@param ok boolean
---@param detail string|number|nil
local function check(label, ok, detail)
    checks = checks + 1
    if not ok then
        failures = failures + 1
        print("FAIL  " .. label .. (detail and ("  (" .. tostring(detail) .. ")") or ""))
    end
end

-- 1. Round a rock ------------------------------------------------------------

---@param from { x: number, y: number, z: number }
---@param goal { x: number, y: number, z: number }
---@param rocks SidestepBall[]
---@return boolean there
---@return number nearest to a rock's middle, in its passing distance
---@return number sharpest turn of the course in one step (radians)
local function fly(from, goal, rocks)
    local pos = { x = from.x, y = from.y, z = from.z }
    local nearest, sharpest = math.huge, 0
    ---@type { x: number, y: number, z: number }|nil
    local last
    for _ = 1, 6000 do
        local gx, gy, gz = goal.x - pos.x, goal.y - pos.y, goal.z - pos.z
        local left = math.sqrt(gx * gx + gy * gy + gz * gz)
        if left < 0.1 then return true, nearest, sharpest end
        gx, gy, gz = gx / left, gy / left, gz / left
        local dx, dy, dz = Sidestep.past(pos, gx, gy, gz, Sidestep.still(pos, gx, gy, gz, left, rocks))
        if last then
            local c = math.max(-1, math.min(1, dx * last.x + dy * last.y + dz * last.z))
            sharpest = math.max(sharpest, math.acos(c))
        end
        last = { x = dx, y = dy, z = dz }
        pos.x, pos.y, pos.z = pos.x + dx * 0.016, pos.y + dy * 0.016, pos.z + dz * 0.016
        for _, r in ipairs(rocks) do
            local x, y, z = pos.x - r.x, pos.y - r.y, pos.z - r.z
            nearest = math.min(nearest, math.sqrt(x * x + y * y + z * z) / r.r)
        end
    end
    return false, nearest, sharpest
end

for _, case in ipairs({
    { "dead ahead", { x = -10, y = 0, z = 0 }, { { x = 0, y = 0, z = 0, r = 3 } } },
    { "straight up", { x = 0, y = -10, z = 0 }, { { x = 0, y = 0, z = 0, r = 3 } }, { x = 0, y = 10, z = 0 } },
    { "off centre", { x = -10, y = 1, z = 1 }, { { x = 0, y = 0, z = 0, r = 3 } } },
    { "right beside it", { x = -3.05, y = 0, z = 0 }, { { x = 0, y = 0, z = 0, r = 3 } } },
    { "two rocks", { x = -10, y = 0.2, z = 0 },
        { { x = 0, y = 0, z = 0, r = 3 }, { x = 1, y = 6.2, z = 0, r = 2.5 } } },
}) do
    local there, nearest, sharpest = fly(case[2], case[4] or { x = 10, y = 0, z = 0 }, case[3])
    check(case[1] .. ": gets there", there)
    check(case[1] .. ": keeps clear", nearest > 0.97, nearest)
    check(case[1] .. ": no sudden turn", sharpest < 0.6, sharpest)
end
do
    local rock = { x = 0, y = 0, z = 0, r = 3 }
    local x, y = Sidestep.course({ x = -10, y = 4, z = 0 }, 1, 0, 0, rock)
    check("a course that clears it is left alone", x == 1 and y == 0)
    check("nor is a rock behind in the way", not Sidestep.blocks({ x = 5, y = 0, z = 0 }, 1, 0, 0, 100, rock))
    check("nor one beyond the destination", not Sidestep.blocks({ x = -10, y = 0, z = 0 }, 1, 0, 0, 5, rock))
    ---@type SidestepBall[]
    local balls = { rock }
    Sidestep.keep(balls, { x = 0.1, y = 0, z = 0, r = 3 })
    check("a rock that drifted is the same one", #balls == 1 and balls[1].x == 0.1)
    for i = 1, 6 do Sidestep.keep(balls, { x = i * 10, y = 0, z = 0, r = 3 }) end
    check("only a few are kept", #balls == 4)
end

-- 2. Letting go of a hopeless course -----------------------------------------
--- Seconds until it gives up (nil: not within a minute).
---@param step fun(t: number, ap: StuckWatch): number, boolean
---@return number|nil
local function givesUp(step)
    ---@type StuckWatch
    local ap = {}
    for i = 1, 3600 do
        local t = i / 60
        local left, slow = step(t, ap)
        if AutoPilotSystem.gettingNowhere(ap, left, slow, 1 / 60) then return t end
    end
    return nil
end
local bouncing = givesUp(function(t, ap)
    if math.floor(t * 60) % 45 == 0 then ap._bumpAge = 0 end
    return 5 + 0.6 * math.abs(math.sin(t * 2)), false
end)
check("bouncing on the spot is given up in seconds", bouncing ~= nil and bouncing < 8, bouncing)
local wedged = givesUp(function() return 5, true end)
check("so is standing still against something", wedged ~= nil and wedged < 6, wedged)
check("flying on is not, bumps or no", givesUp(function(t, ap)
    if math.floor(t * 60) % 45 == 0 then ap._bumpAge = 0 end
    return 100 - t, false
end) == nil)
check("nor is a long way round", givesUp(function(t) return 20 + t * 0.2, false end) == nil)

-- 3. From warp to hand-over ---------------------------------------------------
do
    local stop, base = 0.5, 1.0
    local dropOut, engage = AutoPilotSystem.driveRanges(stop, base)
    check("the drive ends close by", dropOut - stop <= 1.6, dropOut)
    check("and is worth starting well before that", engage > dropOut + 5, engage)
    local eta = AutoPilotSystem.estimateTime({ dist = dropOut, closing = base, stopRef = stop, angle = 0,
        baseSpeed = base, drag = 2, accel = 2, brake = 2, turnRate = 1.8, turnGain = 6, drive = false,
        driveMult = 1, driveTime = 0, waitLeft = 0, marginCut = 0, zoneMax = 1, openSpace = false })
    check("control is back within two seconds of it", eta < 2.2, eta)
end

-- 4. Bumps --------------------------------------------------------------------
do
    local limits = { bumpSpin = 0.2, bumpPushOff = 0.08, restitution = 0.05 }
    local kept = 1 / (1 + 20 / 60)
    local still = Vec3f(0, 0, 0)
    -- Head on at 1, thrown back at 0.8 and set tumbling
    local spin, vel = Bumps.soften(Vec3f(1, 0, 0), Vec3f(-0.8, 0, 0), still, Vec3f(0, 20, 0), kept, limits)
    check("head on: stopped, and off again slowly", vel ~= nil and vel.x <= 0 and vel.x > -0.15, vel and vel.x)
    check("head on: no tumble", spin ~= nil and math.abs(spin.y) <= 0.2 + 1e-9, spin and spin.y)
    -- A glancing blow keeps its way along the surface
    local _, along = Bumps.soften(Vec3f(1, -0.5, 0), Vec3f(1, 0.4, 0), still, still, kept, limits)
    check("glancing: slides on", along ~= nil and math.abs(along.x - 1) < 1e-6 and along.y >= 0 and along.y < 0.12,
        along and along.y)
    local none, same = Bumps.soften(Vec3f(1, -0.5, 0), Vec3f(1, 0, 0), still, still, kept, limits)
    check("a contact that only stops it is left alone", none == nil and same == nil)
    -- Scraping along while turning: the steering sets the spin raised by the
    -- drag to come, and must find it no faster next step
    local turn, most = 1.0, 0
    for _ = 1, 120 do
        local set = Vec3f(0, turn / kept, 0)
        local after = Bumps.soften(Vec3f(1, 0, 0), Vec3f(1, 0, 0), set, Vec3f(0, 3, 0), kept, limits)
        turn = after and after.y or 3
        most = math.max(most, turn)
    end
    check("scraping along never winds up a spin", most < 1.01, most)
end

-- 5. Outside a field ---------------------------------------------------------
do
    local field = { index = 2, px = 1000, py = 0, pz = 0, radius = 40, count = 3 }
    ---@param rocks BeltAsteroidRecord[]
    ---@return number
    local function stop(rocks) return AsteroidFields.stopAlong(rocks, field, 1, 0, 0, 10, 6) end
    check("past its edge", stop({ { px = 1020, py = 0, pz = 0, scale = 2, field = 2 } }) == 50)
    check("short of a stray on the way in", stop({ { px = 1070, py = 1, pz = 0, scale = 3, field = 2 } }) == 79)
    check("a stray off to the side is no matter", stop({ { px = 1070, py = 20, pz = 0, scale = 3, field = 2 } }) == 50)
    check("nor one behind the field", stop({ { px = 930, py = 0, pz = 0, scale = 3, field = 2 } }) == 50)
    check("nor another field's", stop({ { px = 1070, py = 0, pz = 0, scale = 3, field = 1 } }) == 50)
end

print(string.format("%s: %d checks, %d failed", failures == 0 and "PASS" or "FAIL", checks, failures))
os.exit(failures == 0 and 0 or 1)
