--[[----------------------------------------------------------------------------
  test-flight-path: the autopilot's smooth way round planets, moons and stars
  (Modules.Constructs.Managers.FlightPath): clear of every body, no sharp
  corners, and a ship following it stays on it without jerks.

  Usage:
      luajit tools/tests/test-flight-path.lua
----------------------------------------------------------------------------]]

---@type string
local repoRoot = (function()
    local thisFile = debug.getinfo(1, "S").source:gsub("^@", "")
    return thisFile:match("^(.*)[/\\]tools[/\\]tests[/\\]test%-flight%-path%.lua$") or "."
end)()

package.path = table.concat({ repoRoot .. "/script/?.lua", package.path }, ";")

local FlightPath = require("Modules.Constructs.Managers.FlightPath")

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

---@param x number
---@param y number
---@param z number
---@return PathPoint
local function at(x, y, z) return { x = x, y = y, z = z } end

--- A body as the autopilot sees it: `radius`, its margins, and the ship and
--- target it may be close to.
---@param x number
---@param y number
---@param z number
---@param radius number
---@param from PathPoint
---@param to PathPoint
---@return PathSphere
local function body(x, y, z, radius, from, to)
    local hard = radius * 1.8
    local wide = hard * 1.3
    ---@param p PathPoint
    ---@return number
    local function off(p) return math.sqrt((p.x - x) ^ 2 + (p.y - y) ^ 2 + (p.z - z) ^ 2) end
    if off(to) < hard then hard = radius * 1.05 end
    if off(from) < hard then hard = radius * 1.02 end
    return { x = x, y = y, z = z, hard = hard, wide = wide, name = "Body" }
end

local TURN_RATE, DRAG = 1.0, 2.0

---@param nx number
---@param ny number
---@param nz number
---@param ax number
---@param ay number
---@param az number
---@param k number
---@return number, number, number
local function turnNose(nx, ny, nz, ax, ay, az, k)
    local bx = nx + (ax - nx) * k
    local by = ny + (ay - ny) * k
    local bz = nz + (az - nz) * k
    local l = math.sqrt(bx * bx + by * by + bz * bz)
    return bx / l, by / l, bz / l
end

--- The path keeps clear of the bodies, and a ship that follows it as the
--- autopilot flies (its nose turned at a rate, its speed held to the path's)
--- gets there clear of them too, never far off it.
---@param name string
---@param from PathPoint
---@param to PathPoint
---@param bodies { x: number, y: number, z: number, r: number }[]
local function flight(name, from, to, bodies)
    ---@type PathSphere[]
    local spheres = {}
    for i, b in ipairs(bodies) do spheres[i] = body(b.x, b.y, b.z, b.r, from, to) end
    local path = FlightPath.plan(from, to, spheres, TURN_RATE, DRAG * 0.28)
    check(path ~= nil, name .. ": goes round")
    if not path then return end
    local first, last = path.points[1], path.points[#path.points]
    check(first.x == from.x and first.y == from.y and last.x == to.x and last.z == to.z, name .. ": end to end")
    -- Clear of the surfaces, between the points as well
    local clear, sharpest = math.huge, 0
    for i = 2, #path.points do
        for k = 0, 4 do
            local s = path.lengths[i - 1] + (path.lengths[i] - path.lengths[i - 1]) * k / 4
            local p = FlightPath.at(path, s)
            for _, b in ipairs(bodies) do
                clear = math.min(clear, math.sqrt((p.x - b.x) ^ 2 + (p.y - b.y) ^ 2 + (p.z - b.z) ^ 2) / b.r)
            end
        end
        if i < #path.points then
            local a, b, c = path.points[i - 1], path.points[i], path.points[i + 1]
            local ux, uy, uz = b.x - a.x, b.y - a.y, b.z - a.z
            local vx, vy, vz = c.x - b.x, c.y - b.y, c.z - b.z
            local dot = (ux * vx + uy * vy + uz * vz)
                / math.sqrt((ux * ux + uy * uy + uz * uz) * (vx * vx + vy * vy + vz * vz))
            sharpest = math.max(sharpest, math.acos(math.max(-1, math.min(1, dot))))
        end
    end
    check(clear > 1.0, string.format("%s: clear of the surface (%.2f radii)", name, clear))
    check(sharpest < 0.35, string.format("%s: no corners (%.2f rad)", name, sharpest))

    -- Flown: the nose turns toward a point ahead, the velocity follows it
    local dt = 1 / 60
    local p = at(from.x, from.y, from.z)
    local ahead0 = FlightPath.at(path, 1)
    local dx0, dy0, dz0 = ahead0.x - p.x, ahead0.y - p.y, ahead0.z - p.z
    local nl = math.sqrt(dx0 * dx0 + dy0 * dy0 + dz0 * dz0)
    ---@type number
    local nx = dx0 / nl
    ---@type number
    local ny = dy0 / nl
    ---@type number
    local nz = dz0 / nl
    local speed, near, jerk, was = 1, math.huge, 0, 0
    local along, steps = 0, 0
    while along < path.length - 1 and steps < 200000 do
        steps = steps + 1
        local off
        along, off = FlightPath.progress(path, p)
        local aim = FlightPath.at(path, math.min(path.length, along + math.max(speed * 0.8, 1)))
        local ax, ay, az = aim.x - p.x, aim.y - p.y, aim.z - p.z
        local al = math.sqrt(ax * ax + ay * ay + az * az)
        if al < 1e-6 then break end
        ax, ay, az = ax / al, ay / al, az / al
        local angle = math.acos(math.max(-1, math.min(1, ax * nx + ay * ny + az * nz)))
        local turn = math.min(angle, math.min(TURN_RATE, 3 * angle) * dt)
        if steps > 60 then jerk = math.max(jerk, math.abs(turn - was) / dt) end
        was = turn
        if angle > 1e-6 then
            nx, ny, nz = turnNose(nx, ny, nz, ax, ay, az, turn / angle)
        end
        local limit = math.min(FlightPath.speedAt(path, along), 1 + (path.length - along) * DRAG * 0.28)
        speed = math.min(limit, speed * math.exp(2.6 * dt) + dt)
        p = at(p.x + nx * speed * dt, p.y + ny * speed * dt, p.z + nz * speed * dt)
        for _, b in ipairs(bodies) do
            near = math.min(near, math.sqrt((p.x - b.x) ^ 2 + (p.y - b.y) ^ 2 + (p.z - b.z) ^ 2) / b.r)
        end
        check(off < math.max(speed * 1.5, 2, (path.length - along) * 0.05), name .. ": stays on it")
        if failed > 5 then return end
    end
    check(along >= path.length - 1.5, name .. ": gets there")
    check(near > 1.0, string.format("%s: flown clear (%.2f radii)", name, near))
    check(jerk < 0.35, string.format("%s: turns smoothly (%.2f rad/s in a frame)", name, jerk))
    print(string.format("  %-28s %5.0f s, clear by %.2f radii, turn changes %.3f", name, steps * dt, near, jerk))
end

local far = at(-1e7, 0, 0)
check(FlightPath.plan(far, at(1e7, 0, 0), { body(0, 5000, 0, 600, far, at(1e7, 0, 0)) }, 1, 0.5) == nil,
    "a clear line needs no path")
flight("far to far", far, at(1e7, 100, 0), { { x = 0, y = 0, z = 0, r = 600 } })
flight("dead centre", far, at(1e7, 0, 0), { { x = 0, y = 0, z = 0, r = 600 } })
flight("from orbit, far side", at(1500, 0, 0), at(-1e6, 0, 300), { { x = 0, y = 0, z = 0, r = 600 } })
flight("from low orbit", at(700, 0, 0), at(-1e6, 0, 300), { { x = 0, y = 0, z = 0, r = 600 } })
flight("to low orbit, far side", at(1e6, 0, 50), at(-800, 0, 0), { { x = 0, y = 0, z = 0, r = 600 } })
flight("orbit to orbit", at(1500, 0, 0), at(-1500, 100, 0), { { x = 0, y = 0, z = 0, r = 600 } })
flight("past a planet and its moon", at(-1e5, 0, 0), at(2e5, 0, 0),
    { { x = 0, y = 0, z = 0, r = 600 }, { x = 200, y = 1500, z = 0, r = 150 } })
flight("two planets", at(-1e6, 0, 0), at(2e6, 0, 0),
    { { x = 0, y = 100, z = 0, r = 600 }, { x = 5e5, y = -200, z = 0, r = 900 } })
flight("two planets close by", at(-9000, 0, 0), at(9000, 0, 0),
    { { x = -2500, y = 100, z = 0, r = 600 }, { x = 2500, y = -200, z = 0, r = 700 } })

print(string.format("Flight path: %d passed, %d failed", passed, failed))
if failed > 0 then os.exit(1) end
