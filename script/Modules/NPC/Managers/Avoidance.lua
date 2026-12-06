local TravelDriveSystem = require("Modules.Constructs.Systems.TravelDriveSystem")

--- NPC pathing round what is in the way: planets, moons, the star (the
--- travel drive's bodies) and stations. The same way round as the player's
--- autopilot (AutoPilotSystem:detour): when the straight line to the goal
--- passes within an obstacle's clearance, fly instead at a point beside the
--- first such obstacle, on the side the line already passes, far enough out
--- that the course there clears it. Re-planned every step, so the ship
--- curves round and makes for the goal once the line is clear. The side
--- chosen is kept (as the axis of the turn) while the same obstacle is in
--- the way, so a ship does not dither over the top of one.
---
--- A goal right against an obstacle (a docking point above a station, a gate
--- in a planet's orbit) only has the surface in the way.
---@class NpcAvoidance
local Avoidance = {}

local function cfg() return Config.game.npc.avoidance end

--- The obstacles of the system now: { key, x, y, z, r (clearance radius),
--- surface (the body's own radius) } each. Built once a step.
---@param docks StationDock[]|nil the stations' docks
---@return table[]
function Avoidance.gather(docks)
    local c = cfg()
    local out = {}
    for _, b in ipairs(TravelDriveSystem.bodies or {}) do
        local pos, radius = TravelDriveSystem.bodyPlace(b.entity)
        if pos and radius > 0 then
            out[#out + 1] = { key = b.entity.id, x = pos.x, y = pos.y, z = pos.z, surface = radius,
                r = radius * (1 + c.bodyMargin) + c.minClearance }
        end
    end
    for _, d in ipairs(docks or {}) do
        if d.entity and d.entity:isValid() and d.position and (d.radius or 0) > 0 then
            out[#out + 1] = { key = d.entity.id, x = d.position.x, y = d.position.y, z = d.position.z,
                surface = d.radius, r = d.radius * (1 + c.stationMargin) + c.minClearance }
        end
    end
    return out
end

--- Where to fly to get to `goal` without going through anything: a point
--- beside the first obstacle in the way, or nil when the way is clear.
---@param state table per ship: keeps the side chosen (any table)
---@param from table {x, y, z}
---@param goal table {x, y, z}
---@param obstacles table[] Avoidance.gather's
---@return table|nil waypoint {x, y, z}
function Avoidance.waypoint(state, from, goal, obstacles)
    local tx, ty, tz = goal.x - from.x, goal.y - from.y, goal.z - from.z
    local len = math.sqrt(tx * tx + ty * ty + tz * tz)
    if len < 1e-6 or #obstacles == 0 then return nil end
    local ux, uy, uz = tx / len, ty / len, tz / len

    local best, bestAlong, bestHard
    for _, o in ipairs(obstacles) do
        local cx, cy, cz = o.x - from.x, o.y - from.y, o.z - from.z
        local hard = o.r
        -- A goal right by it: only the surface is in the way
        local gx, gy, gz = goal.x - o.x, goal.y - o.y, goal.z - o.z
        if gx * gx + gy * gy + gz * gz < hard * hard then hard = o.surface * 1.05 end
        -- Setting off from inside the clearance: only a path into it counts
        if cx * cx + cy * cy + cz * cz < hard * hard then hard = o.surface * 1.02 end
        local along = cx * ux + cy * uy + cz * uz
        if along > 0 and along < len + o.surface then
            local px, py, pz = cx - ux * along, cy - uy * along, cz - uz * along
            if px * px + py * py + pz * pz < hard * hard and (not bestAlong or along < bestAlong) then
                best, bestAlong, bestHard = o, along, hard
            end
        end
    end
    if not best then
        state.avoidKey, state.avoidAxis = nil, nil
        return nil
    end

    local W = bestHard * 1.15
    local ex, ey, ez = best.x - from.x, best.y - from.y, best.z - from.z
    local d = math.sqrt(ex * ex + ey * ey + ez * ez)
    if d < 1e-9 then return nil end
    ex, ey, ez = ex / d, ey / d, ez / d -- ship -> obstacle
    local axis = state.avoidKey == best.key and state.avoidAxis or nil
    if not axis then
        -- The side the line already passes on
        local px, py, pz = ux * bestAlong - (best.x - from.x), uy * bestAlong - (best.y - from.y),
            uz * bestAlong - (best.z - from.z)
        local pl = math.sqrt(px * px + py * py + pz * pz)
        if pl < best.surface * 1e-3 then
            -- Straight through the middle: over the top
            local qx, qy, qz = 0, 1, 0
            if math.abs(uy) > 0.9 then qx, qy, qz = 1, 0, 0 end
            local q = qx * ux + qy * uy + qz * uz
            px, py, pz = qx - ux * q, qy - uy * q, qz - uz * q
            pl = math.sqrt(px * px + py * py + pz * pz)
        end
        px, py, pz = px / pl, py / pl, pz / pl
        -- axis = (obstacle -> ship) x side
        local rx, ry, rz = -ex, -ey, -ez
        local ax, ay, az = ry * pz - rz * py, rz * px - rx * pz, rx * py - ry * px
        local al = math.sqrt(ax * ax + ay * ay + az * az)
        if al < 1e-9 then return nil end
        axis = { x = ax / al, y = ay / al, z = az / al }
        state.avoidKey, state.avoidAxis = best.key, axis
    end
    -- The way round from here: axis x (obstacle -> ship)
    local rx, ry, rz = -ex, -ey, -ez
    local fx = axis.y * rz - axis.z * ry
    local fy = axis.z * rx - axis.x * rz
    local fz = axis.x * ry - axis.y * rx
    local fl = math.sqrt(fx * fx + fy * fy + fz * fz)
    if fl < 1e-9 then return nil end
    fx, fy, fz = fx / fl, fy / fl, fz / fl
    local px, py, pz
    if d > W then
        -- The tangent point: back toward the ship, turned toward the side
        local cosA = W / d
        local sinA = math.sqrt(math.max(0, 1 - cosA * cosA))
        px, py, pz = W * (-ex * cosA + fx * sinA), W * (-ey * cosA + fy * sinA), W * (-ez * cosA + fz * sinA)
    else
        -- On (or in) the clearance: a short step on round, not a chord
        -- through the middle
        local step = 0.35
        px = W * (-ex * math.cos(step) + fx * math.sin(step))
        py = W * (-ey * math.cos(step) + fy * math.sin(step))
        pz = W * (-ez * math.cos(step) + fz * math.sin(step))
    end
    return { x = best.x + px, y = best.y + py, z = best.z + pz }
end

return Avoidance
