--- Smooth ways round big things: a path from a ship to where it is going that
--- keeps clear of planets, moons and the star, worked out once and then
--- followed (AutoPilotSystem).
---
--- A leg that would pass through a body goes round it instead: straight to
--- just short of the body, a cubic Bézier curve onto a circle round it, along
--- the circle, a curve off again and straight on. The curves start and end
--- along the legs they join, so the course never jumps.
---
--- Plain numbers only (no engine types): it runs in the tests as it is.

---@class (exact) PathPoint
---@field x number
---@field y number
---@field z number

--- A body to keep clear of.
---@class (exact) PathSphere
---@field x number
---@field y number
---@field z number
---@field hard number a leg may not pass closer to the middle than this
---@field wide number the radius of the way round it
---@field name string|nil

---@class (exact) FlightPathPlan
---@field points PathPoint[]
---@field lengths number[] how far along the path each point is
---@field speeds number[] the fastest the ship may pass each point
---@field length number
---@field lastLeg number how far along the last straight leg starts
---@field bends { from: number, to: number, name: string|nil }[] the ways round, in order
---@field ease number how quickly a speed may fall with distance (1/s)
---@field index integer the stretch the ship was last on
---@field off number how far off it the ship last was

---@class (exact) FlightPath
---@field blocked fun(from: PathPoint|Position, to: PathPoint|Position, spheres: PathSphere[]): PathSphere|nil
---@field plan fun(from: PathPoint|Position, to: PathPoint|Position, spheres: PathSphere[], turnRate: number, ease: number, via: PathPoint|nil): FlightPathPlan|nil
---@field at fun(path: FlightPathPlan, along: number): PathPoint
---@field progress fun(path: FlightPathPlan, pos: PathPoint|Position): number, number
---@field speedAt fun(path: FlightPathPlan, along: number): number
---@field follow fun(path: FlightPathPlan, s: number, off: number, speed: number): PathPoint|nil, number
---@field around fun(path: FlightPathPlan, along: number): string|nil
local FlightPath = {}

-- The Bézier onto (and off) the circle: how far before the circle it starts,
-- in its radii, and how far round the circle it ends
local EASE_LEG, EASE_ARC = 0.7, 0.6
-- Radians between the points of a curve
local ARC_STEP = 0.07
local CURVE_SAMPLES = 14
-- Ways round inside a way round (a moon behind a planet)
local MAX_DEPTH = 4
-- A corner sharper than this (radians) is rounded off
local CORNER = 0.12
-- Points closer than this (game units) are the same place
local SAME = 1e-4
-- The share of its turn rate a ship is asked for on a bend
local TURN_SHARE = 0.45

---@param x number
---@param y number
---@param z number
---@return PathPoint
local function point(x, y, z) return { x = x, y = y, z = z } end

---@param a PathPoint|PathSphere|Position
---@param b PathPoint|PathSphere|Position
---@return number
local function distance(a, b)
    local x, y, z = a.x - b.x, a.y - b.y, a.z - b.z
    return math.sqrt(x * x + y * y + z * z)
end

--- The point `k` along `v` from `a`.
---@param a PathPoint
---@param v PathPoint
---@param k number
---@return PathPoint
local function along(a, v, k) return point(a.x + v.x * k, a.y + v.y * k, a.z + v.z * k) end

--- From `a` toward `b` (a unit vector), and how far it is.
---@param a PathPoint|Position
---@param b PathPoint|Position
---@return PathPoint, number
local function toward(a, b)
    local d = distance(a, b)
    if d < 1e-9 then return point(0, 0, 0), 0 end
    return point((b.x - a.x) / d, (b.y - a.y) / d, (b.z - a.z) / d), d
end

--- The first body a straight leg would pass too close to. One the leg starts
--- or ends inside of does not count unless the leg goes further in.
---@param from PathPoint|Position
---@param to PathPoint|Position
---@param spheres PathSphere[]
---@return PathSphere|nil
function FlightPath.blocked(from, to, spheres)
    local u, len = toward(from, to)
    if len < 1e-9 then return nil end
    ---@type PathSphere|nil
    local first
    local firstAt = math.huge
    for _, s in ipairs(spheres) do
        local cx, cy, cz = s.x - from.x, s.y - from.y, s.z - from.z
        local t = cx * u.x + cy * u.y + cz * u.z
        if t > 0 and t < len and t < firstAt then
            local px, py, pz = cx - u.x * t, cy - u.y * t, cz - u.z * t
            if px * px + py * py + pz * pz < s.hard * s.hard then first, firstAt = s, t end
        end
    end
    return first
end

--- A cubic Bézier from `a` to `b`, leaving along `ta` and arriving along `tb`
--- (unit vectors), added to `out` without its first point.
---@param out PathPoint[]
---@param a PathPoint
---@param ta PathPoint
---@param b PathPoint
---@param tb PathPoint
local function bezier(out, a, ta, b, tb)
    local reach = distance(a, b) * 0.36
    local p, q = along(a, ta, reach), along(b, tb, -reach)
    for i = 1, CURVE_SAMPLES do
        local t = i / CURVE_SAMPLES
        local k = 1 - t
        local w0, w1, w2, w3 = k * k * k, 3 * k * k * t, 3 * k * t * t, t * t * t
        out[#out + 1] = point(w0 * a.x + w1 * p.x + w2 * q.x + w3 * b.x,
            w0 * a.y + w1 * p.y + w2 * q.y + w3 * b.y, w0 * a.z + w1 * p.z + w2 * q.z + w3 * b.z)
    end
end

--- The way round one body from `from` to `to`, in the plane of the three:
--- the points from where it leaves the straight leg in to where it joins the
--- one out. Starting or ending closer in than the circle, it spirals out to
--- it or in from it.
---@param from PathPoint
---@param to PathPoint
---@param s PathSphere
---@return PathPoint[]
local function wayRound(from, to, s)
    local c = point(s.x, s.y, s.z)
    local e, d = toward(c, from)
    local g, h = toward(c, to)
    -- Square to `e`, on the side the leg already passes
    local dot = e.x * g.x + e.y * g.y + e.z * g.z
    local fx, fy, fz = g.x - e.x * dot, g.y - e.y * dot, g.z - e.z * dot
    local fl = math.sqrt(fx * fx + fy * fy + fz * fz)
    if fl < 1e-3 then
        -- Straight through the middle: over the top
        local qx, qy, qz = 0, 1, 0
        if math.abs(e.y) > 0.9 then qx, qy, qz = 1, 0, 0 end
        local q = qx * e.x + qy * e.y + qz * e.z
        fx, fy, fz = qx - e.x * q, qy - e.y * q, qz - e.z * q
        fl = math.sqrt(fx * fx + fy * fy + fz * fz)
    end
    fx, fy, fz = fx / fl, fy / fl, fz / fl
    local wide = s.wide
    ---@param a number radians round from `from`
    ---@param r number
    ---@return PathPoint
    local function spot(a, r)
        local x, y = math.cos(a) * r, math.sin(a) * r
        return point(c.x + e.x * x + fx * y, c.y + e.y * x + fy * y, c.z + e.z * x + fz * y)
    end
    ---@param a number
    ---@return PathPoint the way round at that angle
    local function heading(a)
        local x, y = -math.sin(a), math.cos(a)
        return point(e.x * x + fx * y, e.y * x + fy * y, e.z * x + fz * y)
    end

    local total = math.acos(math.max(-1, math.min(1, dot)))
    -- Where the tangents from the two ends touch the circle
    local rawA0 = d > wide and math.acos(wide / d) or 0
    local rawA1 = total - (h > wide and math.acos(wide / h) or 0)
    local mid = (rawA0 + rawA1) * 0.5
    local a0 = rawA1 < rawA0 and mid or rawA0
    local a1 = rawA1 < rawA0 and mid or rawA1
    local span = a1 - a0

    ---@type PathPoint[]
    local out = {}
    local arcFrom, arcTo = a0, a1
    ---@type PathPoint|nil
    local leave
    if d > wide then
        local touch = spot(a0, wide)
        local u, len = toward(from, touch)
        local start = along(touch, u, -math.min(wide * EASE_LEG, len * 0.8))
        arcFrom = a0 + math.min(EASE_ARC, span * 0.5)
        out[1] = start
        bezier(out, start, u, spot(arcFrom, wide), heading(arcFrom))
    else
        out[1] = point(from.x, from.y, from.z)
    end
    if h > wide then
        arcTo = a1 - math.min(EASE_ARC, span * 0.5)
        local touch = spot(a1, wide)
        local u, len = toward(touch, to)
        leave = along(touch, u, math.min(wide * EASE_LEG, len * 0.8))
    end
    -- Along the circle (nothing to add where the two curves already meet)
    local steps = math.ceil((arcTo - arcFrom) / ARC_STEP - 0.5)
    if d <= wide or h <= wide then steps = math.max(1, steps) end
    for i = 1, steps do
        local k = i / steps
        local a = arcFrom + (arcTo - arcFrom) * k
        local r = wide
        if d < wide then
            local t = math.min(1, k * 2)
            r = math.min(r, d + (wide - d) * t * t * (3 - 2 * t))
        end
        if h < wide then
            local t = math.min(1, (1 - k) * 2)
            r = math.min(r, h + (wide - h) * t * t * (3 - 2 * t))
        end
        out[#out + 1] = spot(a, r)
    end
    if leave then
        local u = toward(spot(a1, wide), to)
        bezier(out, out[#out], heading(arcTo), leave, u)
    end
    return out
end

---@class (exact) PathLeg
---@field points PathPoint[]
---@field bends { first: integer, last: integer, name: string|nil }[]

--- Add the way from the leg's last point to `to`, round what is in it.
---@param leg PathLeg
---@param to PathPoint
---@param spheres PathSphere[]
---@param depth integer
local function extend(leg, to, spheres, depth)
    local points = leg.points
    local from = points[#points]
    local s = depth < MAX_DEPTH and FlightPath.blocked(from, to, spheres) or nil
    if not s then
        if distance(from, to) > SAME then points[#points + 1] = to end
        return
    end
    local round = wayRound(from, to, s)
    if distance(from, round[1]) > SAME then extend(leg, round[1], spheres, depth + 1) end
    local bend = { first = #points, last = #points, name = s.name }
    for i = 2, #round do points[#points + 1] = round[i] end
    bend.last = #points
    leg.bends[#leg.bends + 1] = bend
    extend(leg, to, spheres, depth + 1)
end

--- Points on a bend that come too close to another body (a moon by the
--- planet it goes round) are pushed out, and the bend smoothed.
---@param points PathPoint[]
---@param first integer
---@param last integer
---@param spheres PathSphere[]
local function clearBend(points, first, last, spheres)
    for pass = 1, 12 do
        local touched = false
        for i = first + 1, last - 1 do
            local p = points[i]
            for _, s in ipairs(spheres) do
                local off = distance(p, s)
                if off < s.hard * 0.98 then
                    touched = true
                    local k = s.hard * 1.03 / math.max(off, 1e-6)
                    p = point(s.x + (p.x - s.x) * k, s.y + (p.y - s.y) * k, s.z + (p.z - s.z) * k)
                end
            end
            points[i] = p
        end
        if not touched or pass == 12 then return end
        local before = points[first]
        for i = first + 1, last - 1 do
            local p, after = points[i], points[i + 1]
            points[i] = point((before.x + 2 * p.x + after.x) * 0.25, (before.y + 2 * p.y + after.y) * 0.25,
                (before.z + 2 * p.z + after.z) * 0.25)
            before = p
        end
    end
end

--- Angle between the two legs meeting at a point.
---@param a PathPoint
---@param b PathPoint
---@param c PathPoint
---@return number
local function turnAt(a, b, c)
    local u, v = toward(a, b), toward(b, c)
    return math.acos(math.max(-1, math.min(1, u.x * v.x + u.y * v.y + u.z * v.z)))
end

--- The way from one place to another, round the bodies between. nil when the
--- straight line is clear.
---@param from PathPoint|Position
---@param to PathPoint|Position
---@param spheres PathSphere[]
---@param turnRate number the ship's (rad/s)
---@param ease number how quickly the ship slows with distance (1/s)
---@param via PathPoint|nil a corner to go by (WayIn)
---@return FlightPathPlan|nil
function FlightPath.plan(from, to, spheres, turnRate, ease, via)
    if not via and not FlightPath.blocked(from, to, spheres) then return nil end
    ---@type PathLeg
    local leg = { points = { point(from.x, from.y, from.z) }, bends = {} }
    local corner = 0
    if via then
        extend(leg, via, spheres, 0)
        corner = #leg.points
    end
    extend(leg, point(to.x, to.y, to.z), spheres, 0)
    for _, bend in ipairs(leg.bends) do clearBend(leg.points, bend.first, bend.last, spheres) end

    -- Corners where one way round meets another (and `via`, however slight)
    local raw = leg.points
    ---@type PathPoint[]
    local points = { raw[1] }
    ---@type integer[]
    local moved = { 1 } -- where each raw point went
    for i = 2, #raw - 1 do
        local a, b, c = raw[i - 1], raw[i], raw[i + 1]
        if turnAt(a, b, c) > (i == corner and 1e-3 or CORNER) then
            local u, before = toward(a, b)
            local v, after = toward(b, c)
            local cut = math.min(before, after) * 0.45
            local start, stop = along(b, u, -cut), along(b, v, cut)
            points[#points + 1] = start
            bezier(points, start, u, stop, v)
        else
            points[#points + 1] = b
        end
        moved[i] = #points
    end
    points[#points + 1] = raw[#raw]
    moved[#raw] = #points

    ---@type number[], number[]
    local lengths, speeds = { 0 }, {}
    for i = 2, #points do lengths[i] = lengths[i - 1] + distance(points[i - 1], points[i]) end
    -- As fast as the ship can turn on each bend, and slowing in time for it
    speeds[#points] = math.huge
    for i = #points - 1, 1, -1 do
        local limit = math.huge
        if i > 1 then
            local turn = turnAt(points[i - 1], points[i], points[i + 1])
            if turn > 1e-4 then
                local radius = math.min(lengths[i] - lengths[i - 1], lengths[i + 1] - lengths[i]) / turn
                limit = radius * turnRate * TURN_SHARE
            end
        end
        speeds[i] = math.min(limit, speeds[i + 1] + (lengths[i + 1] - lengths[i]) * ease)
    end
    ---@type { from: number, to: number, name: string|nil }[]
    local bends = {}
    local lastLeg = corner > 1 and corner < #raw and lengths[moved[corner]] or 0
    for i, bend in ipairs(leg.bends) do
        bends[i] = { from = lengths[moved[bend.first]], to = lengths[moved[bend.last]], name = bend.name }
        lastLeg = math.max(lastLeg, bends[i].to)
    end
    table.sort(bends, function(a, b) return a.from < b.from end)
    return { points = points, lengths = lengths, speeds = speeds, length = lengths[#lengths], lastLeg = lastLeg,
        bends = bends, ease = ease, index = 1, off = 0 }
end

--- The stretch (from point i to i + 1) a distance along the path is on.
---@param path FlightPathPlan
---@param s number
---@return integer
local function stretchAt(path, s)
    local lo, hi = 1, #path.points
    while hi - lo > 1 do
        local mid = math.floor((lo + hi) / 2)
        if path.lengths[mid] <= s then lo = mid else hi = mid end
    end
    return lo
end

--- The place a distance along the path.
---@param path FlightPathPlan
---@param s number
---@return PathPoint
function FlightPath.at(path, s)
    local i = stretchAt(path, s)
    local a, b = path.points[i], path.points[i + 1]
    local span = path.lengths[i + 1] - path.lengths[i]
    local k = span > 1e-9 and math.max(0, math.min(1, (s - path.lengths[i]) / span)) or 0
    return point(a.x + (b.x - a.x) * k, a.y + (b.y - a.y) * k, a.z + (b.z - a.z) * k)
end

--- How far along the path a ship is, and how far off it. It only looks on
--- from where the ship last was, so it never jumps back, nor across to the
--- far side of a way round.
---@param path FlightPathPlan
---@param pos PathPoint|Position
---@return number along, number off
function FlightPath.progress(path, pos)
    ---@type integer, number, number
    local best, bestAlong, bestOff = path.index, path.lengths[path.index], math.huge
    for i = path.index, math.min(path.index + 24, #path.points - 1) do
        local a, b = path.points[i], path.points[i + 1]
        local u, len = toward(a, b)
        local t = (pos.x - a.x) * u.x + (pos.y - a.y) * u.y + (pos.z - a.z) * u.z
        t = math.max(0, math.min(len, t))
        local off = distance(pos, along(a, u, t))
        if off < bestOff then best, bestAlong, bestOff = i, path.lengths[i] + t, off end
    end
    path.index, path.off = best, bestOff
    return bestAlong, bestOff
end

--- The fastest a ship may go a distance along the path, for the bends ahead.
---@param path FlightPathPlan
---@param s number
---@return number
function FlightPath.speedAt(path, s)
    local i = stretchAt(path, s)
    local ahead = path.speeds[i + 1] + math.max(0, path.lengths[i + 1] - s) * path.ease
    return s <= path.lengths[i] and math.min(ahead, path.speeds[i]) or ahead
end

-- A ship steers for where it would be on the path in this long (seconds)
local LOOK_AHEAD = 0.5
-- Nearer the last leg's line than this (game units), the ship is on it
local ON_LINE = 0.1

--- Where a ship on the path is to steer for, and the fastest it may go. nil
--- once it is round everything and on the line of the last leg: straight on
--- from there. (Past the last bend but still beside the line it settles onto
--- it first, no faster than it took the bend: heading straight for the end
--- would cut the corner that keeps it clear.)
---@param path FlightPathPlan
---@param s number how far along it the ship is
---@param off number how far off it
---@param speed number
---@return PathPoint|nil aim
---@return number limit
function FlightPath.follow(path, s, off, speed)
    local aim = FlightPath.at(path, math.min(path.length, s + math.max(speed * LOOK_AHEAD, 1.0)))
    if s < path.lastLeg then return aim, FlightPath.speedAt(path, s) end
    if off <= ON_LINE or s >= path.length then return nil, math.huge end
    local bend = path.lastLeg > 0 and FlightPath.speedAt(path, path.lastLeg - 1e-3) or math.huge
    return aim, math.max(bend, speed * 0.98)
end

--- What the ship is going round, or will next.
---@param path FlightPathPlan
---@param s number
---@return string|nil
function FlightPath.around(path, s)
    for _, bend in ipairs(path.bends) do
        if s < bend.to then return bend.name end
    end
    return nil
end

return FlightPath
