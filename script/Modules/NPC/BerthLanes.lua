local BerthApproach = require("Modules.Exploration.Managers.BerthApproach")
local PhysicsComponents = require("Modules.Physics.Components")

--- The ways in and out of the berths of a garrison (Garrisons), flown by
--- DockGlide as one smooth curve each.
---
---   out  ahead from the berth, round towards its exit, and on until clear
---   home from wherever the ship is, on any side of the station, round to that
---        same lane and back along it. It turns as it nears, and backs in
---@class (exact) BerthLanes
---@field placeOf fun(station: Entity, spec: StationModelBerth): Position, Quat
---@field doorOf fun(station: Entity, spec: StationModelBerth, clear: number): Position
---@field launch fun(station: Entity, spec: StationModelBerth, clear: number, speed: number): BerthPath
---@field home fun(ship: NpcRecord, dock: StationDock, spec: StationModelBerth, clear: number): BerthPath
local BerthLanes = {}

local SAMPLES = 32
-- Seconds a lane takes: at the least, and for each root of its length; and how
-- much faster than its average speed a ship leaves it
local LEAST, PER_ROOT, LEAVES_AT = 3.0, 2.9, 1.3
-- The way home is longer: how much quicker than a guest a ship of the garrison is
local PACE = 1.5
-- It has turned its stern to the berth this long before it lies in it
local TURNED = 5.0

--- Where a berth is, and how a ship lies in it.
---@param station Entity
---@param spec StationModelBerth
---@return Position
---@return Quat
function BerthLanes.placeOf(station, spec)
    local rb = station:get(PhysicsComponents.RigidBody):getRigidBody()
    local pos, rot, scale = rb:getPos(), rb:getRot(), rb:getScale()
    local p = rot:mulV(Vec3f(spec.place.x * scale, spec.place.y * scale, spec.place.z * scale))
    return Position(pos.x + p.x, pos.y + p.y, pos.z + p.z), rot * Quat.FromLookUp(spec.out, spec.up)
end

---@param a BerthPoint|Position
---@param b BerthPoint|Position
---@return number
local function apart(a, b)
    local x, y, z = a.x - b.x, a.y - b.y, a.z - b.z
    return math.sqrt(x * x + y * y + z * z)
end

--- The lane from a berth to `clear` of the middle of the station.
---@param station Entity
---@param spec StationModelBerth
---@param clear number
---@return BerthPoint[] points from the berth out
---@return Vec3f exit the way it goes at the end
local function laneOf(station, spec, clear)
    local rb = station:get(PhysicsComponents.RigidBody):getRigidBody()
    local centre, rot = rb:getPos(), rb:getRot()
    local berth = BerthLanes.placeOf(station, spec)
    local out, exit, ahead = rot:mulV(spec.out), rot:mulV(spec.exit), spec.turnIn * rb:getScale()
    -- Straight for the first half, then round the corner
    local a = { x = berth.x + out.x * ahead * 0.5, y = berth.y + out.y * ahead * 0.5, z = berth.z + out.z * ahead * 0.5 }
    local b = { x = berth.x + out.x * ahead, y = berth.y + out.y * ahead, z = berth.z + out.z * ahead }
    local x, y, z = b.x - centre.x, b.y - centre.y, b.z - centre.z
    local along = x * exit.x + y * exit.y + z * exit.z
    local run = math.sqrt(math.max(0, along * along + clear * clear - x * x - y * y - z * z)) - along
    local bend = math.min(run, ahead)
    local c = { x = b.x + exit.x * bend, y = b.y + exit.y * bend, z = b.z + exit.z * bend }
    ---@type BerthPoint[]
    local points = { { x = berth.x, y = berth.y, z = berth.z } }
    for i = 0, SAMPLES do
        local u = i / SAMPLES
        local p, q, r = (1 - u) * (1 - u), 2 * u * (1 - u), u * u
        points[#points + 1] = { x = a.x * p + b.x * q + c.x * r, y = a.y * p + b.y * q + c.y * r, z = a.z * p + b.z * q + c.z * r }
    end
    if run > bend then points[#points + 1] = { x = b.x + exit.x * run, y = b.y + exit.y * run, z = b.z + exit.z * run } end
    return points, exit
end

---@param points BerthPoint[]
---@return number[] lengths
local function lengthsOf(points)
    ---@type number[]
    local lengths = { 0 }
    for i = 2, #points do lengths[i] = lengths[i - 1] + apart(points[i - 1], points[i]) end
    return lengths
end

--- Where a berth's lane is clear of the station.
---@param station Entity
---@param spec StationModelBerth
---@param clear number
---@return Position
function BerthLanes.doorOf(station, spec, clear)
    local points = laneOf(station, spec, clear)
    local p = points[#points]
    return Position(p.x, p.y, p.z)
end

---@param station Entity
---@param spec StationModelBerth
---@param clear number
---@param speed number the ship's own top speed: it leaves the lane no faster
---@return BerthPath
function BerthLanes.launch(station, spec, clear, speed)
    local points, exit = laneOf(station, spec, clear)
    local lengths = lengthsOf(points)
    local length = lengths[#lengths]
    local seconds = LEAST + PER_ROOT * math.sqrt(length)
    local last = points[#points]
    local way = { x = exit.x, y = exit.y, z = exit.z }
    return {
        points = points, lengths = lengths, length = length, entry = last, berth = last, lane = way, facing = way, slide = 0,
        up = Vec3f(0, 1, 0), startSpeed = 0, entrySpeed = math.min(speed, LEAVES_AT * length / seconds), spin = 0, roundTime = seconds,
        slideTime = 0.01, turnRate = 1.2,
    }
end

---@param ship NpcRecord
---@param dock StationDock
---@param spec StationModelBerth
---@param clear number
---@return BerthPath
function BerthLanes.home(ship, dock, spec, clear)
    local lane, exit = laneOf(dock.entity, spec, clear)
    local door = lane[#lane]
    local v = ship.pilot.velocity
    local _, length = BerthApproach.sizeOf(ship.entity)
    local at = Position(door.x, door.y, door.z)
    local path = BerthApproach.plan(ship.body:getPos(), ship.body:getRot():getForward(), math.sqrt(v.x * v.x + v.y * v.y + v.z * v.z),
        { dock = dock, position = at, airlock = at, radius = dock.radius, captureRadius = 0, halfSize = 0, right = exit,
            up = Vec3f(0, 1, 0), phase = 0, fit = 0, oneWay = true, run = 0 }, length, PACE)
    for i = #lane - 1, 1, -1 do path.points[#path.points + 1] = lane[i] end
    path.lengths = lengthsOf(path.points)
    path.length = path.lengths[#path.lengths]
    path.roundTime = math.max(path.roundTime, LEAST + TURNED) + PER_ROOT * math.sqrt(lane[2] and apart(door, lane[1]) or 0)
    path.entry, path.berth, path.slide, path.slideTime, path.entrySpeed = lane[1], lane[1], 0, 0.01, 0
    local out = dock.entity:get(PhysicsComponents.RigidBody):getRigidBody():getRot():mulV(spec.out)
    path.lane = { x = out.x, y = out.y, z = out.z }
    path.facing, path.lineUp = path.lane, TURNED
    return path
end

return BerthLanes
