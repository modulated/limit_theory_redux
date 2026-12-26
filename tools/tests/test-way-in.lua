--[[----------------------------------------------------------------------------
  test-way-in: flying in to one rock among many, and round a station
  (Modules.Constructs.Managers.WayIn, with FlightPath)

  Flies a ship as the autopilot does (its nose turned at a rate, its speed
  held to the path's and to the warp's slowing curve) through scenarios:
    1. Fields of 140 rocks made at random, to a rock deep in each, from far
       off and from inside the field: it misses every rock, and its course
       bends smoothly.
    2. A station between the ship and where it is going, close to either end.
    3. A rock grown into the side of a bigger one: come to from its open side.
    4. A target walled in on every side: no way in is made up.

  Usage:
      luajit tools/tests/test-way-in.lua
------------------------------------------------------------------------------]]

---@type string
local repoRoot = (function()
    local thisFile = debug.getinfo(1, "S").source:gsub("^@", "")
    return thisFile:match("^(.*)[/\\]tools[/\\]tests[/\\]test%-way%-in%.lua$") or "."
end)()

package.path = table.concat({ repoRoot .. "/script/?.lua", package.path }, ";")

local FlightPath = require("Modules.Constructs.Managers.FlightPath")
local WayIn = require("Modules.Constructs.Managers.WayIn")

local passed, failed = 0, 0
---@param cond boolean
---@param msg string
local function check(cond, msg)
    if cond then
        passed = passed + 1
    else
        failed = failed + 1
        print("  FAIL  " .. msg)
    end
end

-- As the autopilot flies (AutoPilotSystem): the turn rate, the path's
-- easing, the warp's slowing, the room kept
local TURN, EASE, SLOWING, ROOM = 1.0, 0.56, 0.9, 0.3
-- What of the room round the rock beside the target may be used up: the
-- autopilot counts each rock wider by 1.5 of the ship's radius (0.12 for the
-- smallest hulls), of which the hull itself takes 1
local SPARE = 0.04
local STEP = 1 / 60

---@param a PathPoint|SidestepBall
---@param b PathPoint|SidestepBall
---@return number
local function distance(a, b)
    return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 + (a.z - b.z) ^ 2)
end

---@param from PathPoint
---@param to PathPoint
---@param stop number
---@param balls SidestepBall[]
---@param atStart boolean
---@return FlightPathPlan|nil
local function plan(from, to, stop, balls, atStart)
    return WayIn.path(from, from, to, stop, balls, {}, TURN, EASE, atStart)
end

---@param x number
---@param y number
---@param z number
---@return number x, number y, number z of length 1
local function unit(x, y, z)
    local l = math.sqrt(x * x + y * y + z * z)
    return x / l, y / l, z / l
end

--- Fly the path, then straight on.
---@param path FlightPathPlan
---@param to PathPoint
---@param stop number
---@param balls SidestepBall[]
---@return boolean there
---@return number gap the least to anything
---@return number bend the quickest the course turned (rad/s)
local function fly(path, to, stop, balls)
    ---@type PathPoint
    local pos = { x = path.points[1].x, y = path.points[1].y, z = path.points[1].z }
    local first = path.points[2]
    local d0 = distance(pos, first)
    ---@type number, number, number
    local nx, ny, nz = (first.x - pos.x) / d0, (first.y - pos.y) / d0, (first.z - pos.z) / d0
    ---@type number, number, number
    local speed, gap, bend = 1, math.huge, 0
    ---@type boolean, number
    local onLine, turning = false, 0
    for _ = 1, 60 * 90 do
        local left = distance(pos, to)
        if left <= stop then return true, gap, bend end
        ---@type PathPoint, number
        local aim, limit = to, math.huge
        if not onLine then
            local along, off = FlightPath.progress(path, pos)
            local ahead, fastest = FlightPath.follow(path, along, off, speed)
            aim, limit, onLine = ahead or to, fastest, ahead == nil
            if ahead then left = path.length - along end
        end
        ---@type number
        local want = math.min(1 + math.max(0, left - stop - 1.5) * SLOWING, limit, 300)
        -- (the drive is not engaged until the ship points along its course)
        if speed < 1.5 and turning > 0.245 then want = 1 end
        speed = math.max(1, speed + math.max(-speed * 1.8 * STEP, math.min(want - speed, speed * 2.6 * STEP)))
        ---@type number, number, number
        local ax, ay, az = aim.x - pos.x, aim.y - pos.y, aim.z - pos.z
        ---@type number, number, number
        local tx, ty, tz = unit(ax, ay, az)
        ---@type number
        local angle = math.acos(math.max(-1, math.min(1, nx * tx + ny * ty + nz * tz)))
        turning = angle
        if angle > 1e-6 then
            ---@type number
            local turn = math.min(angle, TURN * STEP)
            ---@type number
            local rate = turn / STEP
            if rate > bend then bend = rate end
            ---@type number
            local k = turn / angle
            nx, ny, nz = unit(nx + (tx - nx) * k, ny + (ty - ny) * k, nz + (tz - nz) * k)
        end
        -- In small steps, so nothing is jumped over at warp
        ---@type number
        local hops = math.max(1, math.ceil(speed * STEP / 0.1))
        for _ = 1, hops do
            ---@type number
            local s = speed * STEP / hops
            pos.x, pos.y, pos.z = pos.x + nx * s, pos.y + ny * s, pos.z + nz * s
            for _, b in ipairs(balls) do
                local room = distance(pos, b) - b.r
                if room < gap then gap = room end
            end
        end
    end
    return false, gap, bend
end

-- 1. Fields ------------------------------------------------------------------
math.randomseed(20261226)
---@return number, number, number
local function anyway()
    while true do
        local x, y, z = math.random() * 2 - 1, math.random() * 2 - 1, math.random() * 2 - 1
        local l = math.sqrt(x * x + y * y + z * z)
        if l > 0.1 and l < 1 then return x / l, y / l, z / l end
    end
end

for _, start in ipairs({ { "from far off", 400 }, { "from inside", 28 } }) do
    local what, away = start[1], start[2]
    local trips, blocked, planned, arrived, clipped, worst, took = 0, 0, 0, 0, 0, math.huge, 0
    for _ = 1, 120 do
        ---@type SidestepBall[]
        local rocks = {}
        local radius = 38 + math.random() * 25
        for i = 1, 140 do
            local x, y, z = anyway()
            local r = radius * math.random() ^ (1 / 3)
            -- Mostly small ones, a few giants
            local size = 0.15 / (1.02 - math.random()) ^ 0.75
            rocks[i] = { x = x * r, y = y * r * 0.5, z = z * r, r = math.min(4.5, size) }
        end
        local x, y, z = anyway()
        local to = { x = x * radius * 0.4, y = y * radius * 0.2, z = z * radius * 0.4 }
        local stop = 2.0
        ---@type PathPoint, SidestepBall[]
        local from, balls
        for _ = 1, 200 do -- a side with a rock in the way
            local ux, uy, uz = anyway()
            from = { x = to.x + ux * away, y = to.y + uy * away, z = to.z + uz * away }
            balls = {}
            for _, b in ipairs(rocks) do
                if distance(b, to) > b.r + stop + ROOM and distance(b, from) > b.r + ROOM then
                    balls[#balls + 1] = b
                end
            end
            if WayIn.blockedAt(from, WayIn.stopShort(from, to, stop), balls, ROOM) then break end
        end
        trips = trips + 1
        if WayIn.blockedAt(from, WayIn.stopShort(from, to, stop), balls, ROOM) then
            blocked = blocked + 1
            local began = os.clock()
            local path = plan(from, to, stop, balls, false)
            took = took + os.clock() - began
            if path then
                planned = planned + 1
                local there, gap = fly(path, to, stop, balls)
                if there then arrived = arrived + 1 end
                if gap < 0 then clipped = clipped + 1 end
                worst = math.min(worst, gap)
            end
        end
    end
    print(string.format("  %s: %d trips, %d blocked, %d planned, %d arrived, %d clipped (nearest %.2f), %.2f ms each",
        what, trips, blocked, planned, arrived, clipped, worst, took / math.max(1, blocked) * 1000))
    check(blocked > 100, what .. ": the scenario puts rocks in the way")
    check(planned >= blocked * 0.95, what .. ": a way in is nearly always found")
    check(arrived == planned, what .. ": and flown to its end")
    check(clipped == 0, what .. ": without touching a rock")
end

-- 2. A station in the way ----------------------------------------------------
local station = { { x = 0, y = 0, z = 0, r = 7 } }
for _, case in ipairs({
    { "both close by", { x = -12, y = 0.2, z = 0 }, { x = 8.5, y = 0, z = 0 }, true },
    { "leaving it behind", { x = -9, y = 0, z = 1 }, { x = 200, y = 5, z = 0 }, true },
    { "coming in past it", { x = -200, y = 0, z = 3 }, { x = 9, y = 0, z = 0 }, false },
}) do
    local path = plan(case[2], case[3], 0.5, station, case[4])
    check(path ~= nil, case[1] .. ": there is a way round")
    if path then
        local there, gap = fly(path, case[3], 0.5, station)
        check(there, case[1] .. ": it gets there")
        check(gap > 0, string.format("%s: clear of the station (%.2f)", case[1], gap))
    end
end

-- 3. A rock grown into the side of a bigger one -------------------------------
do
    local found, clear, outside = 0, 0, 0
    for _ = 1, 200 do
        local size = 2 + math.random() * 5
        local x, y, z = anyway()
        local to = { x = 0, y = 0, z = 0 }
        local deep = size * (0.6 + 0.38 * math.random()) -- how far in from its middle
        local bigger = { { x = x * deep, y = y * deep, z = z * deep, r = size } }
        local ux, uy, uz = anyway()
        local from = { x = ux * 30, y = uy * 30, z = uz * 30 }
        local stop = 2.0
        local balls = WayIn.openTo(bigger, to, stop)
        if bigger[1].r == size then outside = outside + 1 end
        if not WayIn.blockedAt(from, WayIn.stopShort(from, to, stop), balls, ROOM) then
            found, clear = found + 1, clear + 1
        else
            local path = plan(from, to, stop, balls, false)
            if path then
                found = found + 1
                local there, gap = fly(path, to, stop, balls)
                if there and gap > -SPARE then clear = clear + 1 end
            end
        end
    end
    check(outside == 200, "a rock in a bigger one: the list it was given is left as it was")
    check(found >= 196, "a rock in a bigger one: a way to its open side, " .. found .. " of 200")
    check(clear == found, "a rock in a bigger one: flown clear, " .. clear .. " of " .. found)
end

-- 4. No way in ---------------------------------------------------------------
do
    ---@type SidestepBall[]
    local shell = {}
    for i = 0, 11 do
        for j = -5, 5 do
            local a, b = i * math.pi / 6, j * math.pi / 11
            shell[#shell + 1] = { x = math.cos(a) * math.cos(b) * 10, y = math.sin(b) * 10,
                z = math.sin(a) * math.cos(b) * 10, r = 4 }
        end
    end
    local from, to = { x = 300, y = 0, z = 0 }, { x = 0, y = 0, z = 0 }
    check(plan(from, to, 1, shell, false) == nil, "walled in: no way in is made up")
    local at = WayIn.blockedAt(from, to, shell, 0) or 0
    check(math.abs(at - 286) < 0.5, "walled in: and where the wall starts is known")
    check(WayIn.blockedAt({ x = 300, y = 0, z = 0 }, { x = 400, y = 0, z = 0 }, shell, 1) == nil,
        "nothing behind the ship is in its way")
end

print(string.format("test-way-in: %d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
