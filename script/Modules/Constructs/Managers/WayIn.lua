--- A clear line to something with small things round it: a rock in a field, a
--- ship behind a station. FlightPath goes round planets; this looks for the
--- place to turn at (one corner, as slight as will do) so that both straight
--- legs, to it and on from it, miss every rock and station near by. The ship
--- goes through them at warp, so without it the last seconds of a trip were
--- spent flying through rocks.
---
--- Plain numbers only (no engine types): it runs in the tests as it is.

local FlightPath = require("Modules.Constructs.Managers.FlightPath")

---@class (exact) WayIn
---@field blockedAt fun(from: PathPoint|Position, to: PathPoint|Position, balls: SidestepBall[], room: number): number|nil
---@field corners fun(from: PathPoint|Position, to: PathPoint|Position, stop: number, balls: SidestepBall[], room: number, atStart: boolean): PathPoint[]
---@field keepsClear fun(points: PathPoint[], to: PathPoint|Position, stop: number, balls: SidestepBall[], room: number): boolean
---@field path fun(from: PathPoint|Position, start: PathPoint|Position, to: PathPoint|Position, stop: number, balls: SidestepBall[], spheres: PathSphere[], turnRate: number, ease: number, atStart: boolean): FlightPathPlan|nil
---@field openTo fun(balls: SidestepBall[], to: PathPoint|Position, stop: number): SidestepBall[]
---@field stopShort fun(from: PathPoint|Position, to: PathPoint|Position, stop: number): PathPoint
local WayIn = {}

-- How far off the straight line to look, in degrees, nearest first
local RINGS = { 3, 6, 10, 15, 22, 30, 40, 52, 66, 82, 100, 120 }
local ROUND = 10
-- Where the corner goes: this share of the way, but no farther than REACH
-- from the end that is hemmed in
local SHARES = { 0.5, 0.3, 0.8, 0.15, 1.2 }
local REACH = 70
-- How far to stay off things: with room to spare if there is a way that has
-- it, or as little as will do; and the share of it a rounded corner may use up
local ROOMS = { 0.7, 0.3 }
local KEPT = 0.65
-- As many places as are worth trying
local ENOUGH = 10

---@param a PathPoint|Position|SidestepBall
---@param b PathPoint|Position|SidestepBall
---@return number
local function distance(a, b)
    local x, y, z = a.x - b.x, a.y - b.y, a.z - b.z
    return math.sqrt(x * x + y * y + z * z)
end

--- How far along a straight leg the first thing in its way is met; nil when
--- it is clear. Whatever the leg starts close by counts only if it goes in
--- further, and by what it ends close by it may pass with less room.
---@param from PathPoint|Position
---@param to PathPoint|Position
---@param balls SidestepBall[]
---@param room number how far to stay off them
---@return number|nil
function WayIn.blockedAt(from, to, balls, room)
    local fx, fy, fz = from.x, from.y, from.z
    local ux, uy, uz = to.x - fx, to.y - fy, to.z - fz
    local len = math.sqrt(ux * ux + uy * uy + uz * uz)
    if len < 1e-9 then return nil end
    ux, uy, uz = ux / len, uy / len, uz / len
    ---@type number|nil
    local first
    for _, b in ipairs(balls) do
        local cx, cy, cz = b.x - fx, b.y - fy, b.z - fz
        local t = cx * ux + cy * uy + cz * uz
        local r = b.r + room
        if t > 0 and t < len + r then
            local distSq = cx * cx + cy * cy + cz * cz
            local s = math.min(t, len)
            local ox, oy, oz = cx - ux * s, cy - uy * s, cz - uz * s
            local offSq = ox * ox + oy * oy + oz * oz
            if offSq < r * r then
                local ex, ey, ez = cx - ux * len, cy - uy * len, cz - uz * len
                if ex * ex + ey * ey + ez * ez < r * r then r = b.r end
                if distSq < r * r then r = math.sqrt(distSq) * 0.98 end
                if offSq < r * r then
                    local missSq = distSq - t * t
                    local at = math.max(0, t - math.sqrt(math.max(0, r * r - missSq)))
                    if not first or at < first then first = at end
                end
            end
        end
    end
    return first
end

--- The place `stop` short of `to`, coming from `from`.
---@param from PathPoint|Position
---@param to PathPoint|Position
---@param stop number
---@return PathPoint
function WayIn.stopShort(from, to, stop)
    local d = distance(from, to)
    local k = d > 1e-9 and math.min(stop, d) / d or 0
    return { x = to.x + (from.x - to.x) * k, y = to.y + (from.y - to.y) * k, z = to.z + (from.z - to.z) * k }
end

--- The things in the way, for a target that lies within one of them: a rock
--- grown into the side of a bigger one. As wide as they are, they would close
--- off every side of it, the open one too; so such a one counts as only wide
--- enough to leave a cone (some 60 degrees to each side) facing away from it.
---@param balls SidestepBall[] not changed
---@param to PathPoint|Position
---@param stop number how far short of `to` the ship stops
---@return SidestepBall[]
function WayIn.openTo(balls, to, stop)
    ---@type SidestepBall[]
    local out = {}
    for i, b in ipairs(balls) do
        local d = distance(b, to)
        local r = d < b.r and math.min(b.r, math.max(d * 0.9, d + stop * 0.5 - ROOMS[1])) or b.r
        out[i] = r == b.r and b or { x = b.x, y = b.y, z = b.z, r = r }
    end
    return out
end

--- Places to turn at so that both legs are clear, the slightest turns first.
--- They lie round the target, or round the start (`atStart`: it is the start
--- that is hemmed in).
---@param from PathPoint|Position
---@param to PathPoint|Position
---@param stop number how far short of `to` the ship stops
---@param balls SidestepBall[]
---@param room number
---@param atStart boolean
---@return PathPoint[]
function WayIn.corners(from, to, stop, balls, room, atStart)
    ---@type PathPoint[]
    local out = {}
    local hub, other = atStart and from or to, atStart and to or from
    local dist = distance(hub, other)
    if dist < 1e-6 then return out end
    local wx, wy, wz = (other.x - hub.x) / dist, (other.y - hub.y) / dist, (other.z - hub.z) / dist
    -- Two ways square to the straight line; level first
    local ax, ay, az = -wz, 0, wx
    local a = math.sqrt(ax * ax + az * az)
    if a < 1e-3 then ax, ay, az, a = 1, 0, 0, 1 end
    ax, az = ax / a, az / a
    local bx, by, bz = wy * az - wz * ay, wz * ax - wx * az, wx * ay - wy * ax
    for _, ring in ipairs(RINGS) do
        local cos, sin = math.cos(math.rad(ring)), math.sin(math.rad(ring))
        for _, share in ipairs(SHARES) do
            local reach = math.min(dist * share, REACH * share * 2)
            if reach > stop * 1.2 then
                for i = 0, ROUND - 1 do
                    local turn = i * 2 * math.pi / ROUND
                    local p, q = math.cos(turn) * sin, math.sin(turn) * sin
                    ---@type PathPoint
                    local corner = {
                        x = hub.x + (wx * cos + ax * p + bx * q) * reach,
                        y = hub.y + (wy * cos + ay * p + by * q) * reach,
                        z = hub.z + (wz * cos + az * p + bz * q) * reach,
                    }
                    if not WayIn.blockedAt(from, corner, balls, room)
                        and not WayIn.blockedAt(corner, WayIn.stopShort(corner, to, stop), balls, room) then
                        out[#out + 1] = corner
                        if #out >= ENOUGH then return out end
                    end
                end
            end
        end
    end
    return out
end

--- Whether a path with its corners rounded off still keeps `room` off
--- everything, up to where the ship stops. (Of what it starts or stops close
--- by, it need only not come closer than that.)
---@param points PathPoint[]
---@param to PathPoint|Position
---@param stop number
---@param balls SidestepBall[]
---@param room number
---@return boolean
function WayIn.keepsClear(points, to, stop, balls, room)
    local start, last = points[1], WayIn.stopShort(points[#points - 1], to, stop)
    for _, ball in ipairs(balls) do
        local r = math.min(ball.r + room, distance(start, ball) * 0.98, math.max(ball.r, distance(last, ball) * 0.98))
        for i = 1, #points - 1 do
            local a, b = points[i], i == #points - 1 and last or points[i + 1]
            local ux, uy, uz = b.x - a.x, b.y - a.y, b.z - a.z
            local cx, cy, cz = ball.x - a.x, ball.y - a.y, ball.z - a.z
            local lenSq = ux * ux + uy * uy + uz * uz
            local k = lenSq > 1e-12 and math.max(0, math.min(1, (cx * ux + cy * uy + cz * uz) / lenSq)) or 0
            local ox, oy, oz = cx - ux * k, cy - uy * k, cz - uz * k
            if ox * ox + oy * oy + oz * oz < r * r then return false end
        end
    end
    return true
end

--- The path that goes in (or gets out) between the things round one end of a
--- trip. nil when there is none.
---@param from PathPoint|Position where the ship is
---@param start PathPoint|Position where the leg that is blocked starts: the ship, or the end of a way round a planet
---@param to PathPoint|Position
---@param stop number how far short of `to` the ship stops
---@param balls SidestepBall[]
---@param spheres PathSphere[] the planets to go round
---@param turnRate number
---@param ease number
---@param atStart boolean the start of the leg is hemmed in, not its end
---@return FlightPathPlan|nil
function WayIn.path(from, start, to, stop, balls, spheres, turnRate, ease, atStart)
    for _, room in ipairs(ROOMS) do
        for _, corner in ipairs(WayIn.corners(start, to, stop, balls, room, atStart)) do
            local path = FlightPath.plan(from, to, spheres, turnRate, ease, corner)
            if path and WayIn.keepsClear(path.points, to, stop, balls, room * KEPT) then return path end
        end
    end
    return nil
end

return WayIn
