local StationKit = require("Shared.Gen.Models.StationKit")

--- The jump gates: three designs, by the people who built each of the three
--- lands (GateLands). Each looks the same from the front and the back, and
--- however far it is turned about its axis. The opening lies in the XY plane
--- and ships fly through it along Z.
---@class (exact) GateModels
---@field DESIGNS GateDesign[]
---@field openings table<GateDesign, GateOpening>
---@field build fun(design: GateDesign, seed: number): MeshWithMaterial[], Mesh
local GateModels = {}

---@alias GateDesign "hearth"|"threshold"|"crescents"

GateModels.DESIGNS = { "hearth", "threshold", "crescents" }

--- What the gatefire burns in (GateWindow).
---@class (exact) GateOpening
---@field radius number in ring radii: a hexagon's to the middle of a side
---@field sides integer 6 for a hexagon, 0 when it is round

GateModels.openings = {
    hearth = { radius = 0.917, sides = 0 },
    threshold = { radius = 0.996, sides = 6 },
    crescents = { radius = 1.008, sides = 0 },
}

local sin, cos, pi, abs = math.sin, math.cos, math.pi, math.abs
local ring, slab, chance = StationKit.ring, StationKit.slab, StationKit.chance

local SCALE = 1 / 6 -- they are drawn with a ring of 6

---@type StationLook
local LOOK = {
    finish = 5, hullTex = "02_gray", trimTex = "01", paint = { 0.16, 0.24, 0.34, 1 },
    warm = { 1.7, 1.15, 0.6 }, accent = { 1.0, 0.82, 0.5 }, beacon = { 1, 0.8, 0.5 },
}

--- A place on the ring: how far round, how far out from its line, and z.
---@alias GatePlace fun(angle: number, out: number, z: number): number[]

--- The outline of the ring where it is cut across: pairs of out and z.
---@alias GateProfile fun(angle: number): number[][]

---@alias GateDressing fun(face: StationFace, step: integer, side: integer)

---@param v number[]
---@return number[]
local function unit(v)
    local n = math.sqrt(v[1] * v[1] + v[2] * v[2] + v[3] * v[3])
    return { v[1] / n, v[2] / n, v[3] / n }
end

---@param radius number
---@return GatePlace
local function circle(radius)
    ---@param a number
    ---@param out number
    ---@param z number
    ---@return number[]
    return function(a, out, z) return { cos(a) * (radius + out), sin(a) * (radius + out), z } end
end

--- Axes at an angle on the ring, for things that stand on it: y points at its
--- middle, or away from it.
---@param a number
---@return number[][]
local function inward(a) return { { -sin(a), cos(a), 0 }, { -cos(a), -sin(a), 0 }, { 0, 0, -1 } } end

---@param a number
---@return number[][]
local function outward(a) return { { sin(a), -cos(a), 0 }, { cos(a), sin(a), 0 }, { 0, 0, 1 } } end

--- Carry an outline round the ring from one angle to another.
---@param k StationKit
---@param mesh MeshBuilder
---@param at GatePlace
---@param profile GateProfile
---@param from number
---@param to number
---@param steps integer
---@param dress GateDressing|nil
local function sweep(k, mesh, at, profile, from, to, steps, dress)
    for i = 0, steps - 1 do
        local a, b = from + (to - from) * i / steps, from + (to - from) * (i + 1) / steps
        local p, q = profile(a), profile(b)
        ---@type number, number
        local cu, cz = 0, 0
        for _, v in ipairs(p) do cu, cz = cu + v[1] / #p, cz + v[2] / #p end
        for j = 1, #p do
            local m = j % #p + 1
            local mu, mz = (p[j][1] + p[m][1]) / 2, (p[j][2] + p[m][2]) / 2
            local face, off = at(a, mu, mz), at(a, 2 * mu - cu, 2 * mz - cz)
            local made = k:quad(mesh, at(a, p[j][1], p[j][2]), at(a, p[m][1], p[m][2]),
                at(b, q[m][1], q[m][2]), at(b, q[j][1], q[j][2]),
                { off[1] - face[1], off[2] - face[2], off[3] - face[3] })
            if dress then dress(made, i, j) end
        end
    end
end

--- The remnant that grows on a gate's inner edge, where the fire is.
---@param k StationKit
---@param edge fun(angle: number): number how far out the edge lies
---@param from number
---@param to number
---@param count integer
---@param seed number
---@param size number
local function crust(k, edge, from, to, count, seed, size)
    for i = 0, count do
        local a = from + (to - from) * (i + chance(seed + i) * 0.7) / count
        local r = edge(a) + 0.08
        local h = size * 1.35 * (0.4 + 0.9 * chance(seed + i * 7))
        local w = h * (0.26 + 0.2 * chance(seed + i * 5))
        local axes, tilt = inward(a), (chance(seed + i * 11) - 0.5) * 0.9
        local y = unit({ axes[2][1] + axes[1][1] * tilt, axes[2][2] + axes[1][2] * tilt,
            (chance(seed + i * 13) - 0.5) * 0.8 })
        local x = unit({ -y[2], y[1], 0 })
        local z = { x[2] * y[3] - x[3] * y[2], x[3] * y[1] - x[1] * y[3], x[1] * y[2] - x[2] * y[1] }
        k:within({ cos(a) * r, sin(a) * r, chance(seed + i * 3) - 0.5 }, { x, y, z }, function()
            k:solid(k.paint, ring(5), { { -0.1, w }, { h * 0.7, w * 0.8 }, { h, 0.01 } })
        end)
    end
end

--- A keepers' house, standing on y = 0.
---@param k StationKit
---@param seed number
---@param w number
---@param h number
---@param d number
local function house(k, seed, w, h, d)
    local faces = k:solid(k.hull, slab(0.2), { { 0, w, d }, { h * 0.55, w * 0.96, d * 0.96 },
        { h * 0.60, w * 0.8, d * 0.8 }, { h, w * 0.72, d * 0.72 } })
    k:dress({ faces[1], faces[3] }, seed, 0.85, 1.6, 0.2)
    k:mast(w * 0.4, h, 0, h * 0.7, 0.04)
end

--- A heavy closed ring, tended all the way round: twelve braziers inside it,
--- each fed from its own tank or keepers' house on the back.
---@param k StationKit
---@param s number seed
local function hearth(k, s)
    local at = circle(6)
    ---@return number[][]
    local function profile()
        return { { -0.45, -0.95 }, { -0.45, 0.95 }, { 0.15, 1.15 }, { 0.95, 0.75 }, { 0.95, -0.75 }, { 0.15, -1.15 } }
    end
    sweep(k, k.core, at, profile, 0, 2 * pi, 36)
    sweep(k, k.hull, at, profile, 0, 2 * pi, 72, function(f, i, j)
        if j == 1 then
            k:pane(k.paint, f, 0.5, 0.5, f.w * 0.98, f.h * 0.9, 0.04)
        elseif j == 4 then
            k:clutter(f, i + s, 1.6, 0.3, 0.14)
            if i % 2 == 0 then k:windows(f, i + s, 0.4) end
        else
            k:clutter(f, i * 2 + j + s, 1.2, 0.25, 0.06)
            if j == 2 or j == 6 then k:windows(f, i * 5 + j + s, 0.55) end
        end
    end)
    crust(k, function() return 5.5 end, 0, 2 * pi, 70, s, 0.55)
    for i = 0, 11 do
        local a = pi / 2 - (i + 0.5) * pi / 6
        k:within({ cos(a) * 5.9, sin(a) * 5.9, 0 }, inward(a), function()
            k:solid(k.trim, ring(16), { { -0.4, 0.30 }, { -0.1, 0.34 }, { 0.12, 0.62 }, { 0.42, 0.80 }, { 0.42, 0.68 }, { 0.22, 0.5 } })
            k:solid(k.warm, ring(16), { { 0.24, 0.52 }, { 0.30, 0.50 }, { 0.34, 0.1 } })
            for _, x in ipairs({ -1, 1 }) do
                for _, z in ipairs({ -1, 1 }) do k:strut(k.trim, { x * 0.2, -0.3, 0.95 * z }, { x * 0.45, 0.2, 0.45 * z }, 0.07) end
            end
        end)
        k:within({ cos(a) * 6.8, sin(a) * 6.8, 0 }, outward(a), function()
            k:solid(k.trim, slab(0.25), { { 0, 0.75, 1.15 }, { 0.35, 0.7, 1.05 }, { 0.55, 0.45, 0.8 } })
            if i % 4 == 0 then
                house(k, s + i, 1.25, 1.35, 1.0)
                k:solid(k.core, slab(0.2), { { 0, 1.25, 1.0 }, { 1.35, 0.9, 0.72 } })
                for _, z in ipairs({ 1, -1 }) do k:bay({ 0, 0.5, z * 0.95 }, { 0, 0, z }, 0.45, s + z + i) end
            else
                k:tank({ 0, 0.75, 0 }, 0.42, 0.42, s + i)
                k:solid(k.core, ring(8), { { 0, 0.45 }, { 1.2, 0.4 } })
            end
            for _, z in ipairs({ -1, 1 }) do
                for _, x in ipairs({ -1, 1 }) do
                    k:strut(k.trim, { x * 0.25, 0.3, z * 0.8 }, { x * 0.25, -0.75, z * 1.28 }, 0.08)
                    k:strut(k.trim, { x * 0.25, -0.75, z * 1.28 }, { x * 0.12, -1.35, z }, 0.08)
                end
            end
        end)
        local b = a + pi / 12
        for _, z in ipairs({ -1.13, 1.13 }) do k:light(k.warm, { cos(b) * 6.55, sin(b) * 6.55, z }, { 0.07, 0.07, 0.05 }) end
    end
    for _, z in ipairs({ -0.62, 0.62 }) do
        k.trim:addTorus({ 0, 0, z }, 7.02, 0.11, { ringSegs = 72, tubeSegs = 6, axis = "z" })
    end
end

--- A six-sided doorway inside a doorway inside a doorway, with a buttress at
--- each corner and a knocker on every side.
---@param k StationKit
---@param s number seed
local function threshold(k, s)
    for q, frame in ipairs({ { 6.93, 0, 0.62, 0.55 }, { 7.75, 1.0, 0.5, 0.45 }, { 8.75, 1.9, 0.5, 0.5 } }) do
        for _, way in ipairs(q == 1 and { 1 } or { 1, -1 }) do
            local w, d, middle = frame[3], frame[4], frame[2] * way
            local at = circle(frame[1])
            ---@return number[][]
            local function profile()
                return { { -0.05, middle - d }, { -0.05, middle + d }, { w * 0.3, middle + d * 1.25 },
                    { w * 2, middle + d * 1.25 }, { w * 2, middle - d * 1.25 }, { w * 0.3, middle - d * 1.25 } }
            end
            sweep(k, k.core, at, profile, 0, 2 * pi, 6)
            sweep(k, k.hull, at, profile, 0, 2 * pi, 6, function(f, i, j)
                if j == 1 then
                    for u = 0, 5 do k:block(k.trim, f, (u + 0.5) / 6, 0.5, f.w * 0.11, f.h * 0.7, 0.06) end
                elseif j == 3 or j == 5 then
                    k:windows(f, i * 7 + j + q + s, 0.55)
                    k:clutter(f, i * 3 + j + q + s, 1.1, 0.28, 0.08)
                    for u = 1, 8 do k:light(k.warm, f.at(u / 9, 0.18, 0.04), { 0.055, 0.055, 0.055 }) end
                else
                    k:clutter(f, i + j + s, 1.2, 0.3, 0.08)
                end
            end)
        end
    end
    crust(k, function(a) return 5.98 / cos(a % (pi / 3) - pi / 6) end, 0, 2 * pi, 66, s, 0.5)
    for i = 0, 5 do
        local a = i * pi / 3
        k:within({ cos(a) * 7.2, sin(a) * 7.2, 0 }, outward(a), function()
            local faces = k:solid(k.hull, slab(0.22), { { 0, 0.8, 2.6 }, { 1.6, 0.85, 2.7 }, { 2.4, 0.7, 2.3 },
                { 3.6, 0.45, 1.2 }, { 4.3, 0.2, 0.4 } })
            k:dress({ faces[1], faces[2], faces[3] }, s + i * 5, 0.5, 1.3, 0.2)
            k:solid(k.core, slab(0.22), { { 0, 0.8, 2.6 }, { 2.4, 0.7, 2.3 }, { 4.3, 0.2, 0.4 } })
        end)
        local b = a + pi / 6
        local out = outward(b)
        for _, z in ipairs({ -1, 1 }) do
            k:within({ cos(b) * 7.45, sin(b) * 7.45, z * 2.62 },
                { out[1], { 0, 0, z }, { -out[2][1] * z, -out[2][2] * z, 0 } }, function()
                    k:solid(k.trim, ring(16), { { -0.15, 0.36 }, { 0.18, 0.3 }, { 0.28, 0.1 } })
                end)
            k.trim:addTorus({ cos(b) * 7.05, sin(b) * 7.05, z * 2.85 }, 0.72, 0.09, { ringSegs = 28, tubeSegs = 8, axis = "z" })
        end
        -- A keepers' house on every other side
        if i % 2 == 0 then
            k:within({ cos(b) * 8.3, sin(b) * 8.3, 0 }, out, function()
                local w = 1.25
                house(k, s + i / 2, w, w * 1.05, w * 0.8)
                for _, x in ipairs({ -w * 1.6, w * 1.6 }) do k:tank({ x, w * 0.3, 0 }, w * 0.34, w * 0.34, s + x + i) end
                for _, z in ipairs({ 1, -1 }) do k:bay({ 0, w * 0.32, z * w * 0.7 }, { 0, 0, z }, w * 0.38, s + z + i) end
                k:solid(k.core, slab(0.2), { { 0, w * 2, w * 0.8 }, { w * 1.05, w, w * 0.6 } })
            end)
        end
    end
end

--- The open ring that is the sign of gatefire, three times over: each
--- crescent's tail passes outside the head of the next.
---@param k StationKit
---@param s number seed
local function crescents(k, s)
    local HALF = 68 * pi / 180
    for q = 0, 2 do
        local mid, seed = pi / 2 + q * 2 * pi / 3, s + q * 40
        ---@param a number
        ---@return number
        local function radius(a) return 6.35 + 0.85 * (a - mid) / HALF end
        --- How thick it is: most where its keepers live, none at the tips
        ---@param a number
        ---@return number
        local function thick(a) return 0.22 + 1.25 * (1 - abs((a - mid) / HALF) ^ 1.7) end
        ---@param a number
        ---@param out number
        ---@param z number
        ---@return number[]
        local function at(a, out, z) return { cos(a) * (radius(a) + out), sin(a) * (radius(a) + out), z } end
        ---@param a number
        ---@return number[][]
        local function profile(a)
            local v = thick(a)
            return { { -0.3 * v, -0.8 * v }, { -0.3 * v, 0.8 * v }, { 0.35 * v, 0.95 * v }, { 1.05 * v, 0.45 * v },
                { 1.05 * v, -0.45 * v }, { 0.35 * v, -0.95 * v } }
        end
        sweep(k, k.core, at, profile, mid - HALF, mid + HALF, 14)
        sweep(k, k.hull, at, profile, mid - HALF, mid + HALF, 34, function(f, i, j)
            if j == 1 then
                k:pane(k.paint, f, 0.5, 0.5, f.w * 0.98, f.h * 0.86, 0.05)
            elseif j == 4 then
                k:clutter(f, i + seed, 1.8, 0.3, 0.14)
            else
                k:clutter(f, i * 2 + j + seed, 1.4, 0.28, 0.07)
                if i % 2 == 0 or j == 2 or j == 6 then k:windows(f, i * 5 + j + seed, 0.7) end
            end
        end)
        crust(k, function(a) return radius(a) - 0.32 * thick(a) end, mid - HALF + 0.1, mid + HALF - 0.1, 26, s + q * 31, 0.6)
        -- Claws of remnant at both tips
        for _, e in ipairs({ -1, 1 }) do
            local a = mid + e * HALF
            for m = -1, 1 do
                local y = unit({ -sin(a) * e, cos(a) * e, m * 0.26 })
                local x = unit({ -y[2], y[1], 0 })
                local z = { x[2] * y[3] - x[3] * y[2], x[3] * y[1] - x[1] * y[3], x[1] * y[2] - x[2] * y[1] }
                k:within(at(a, 0.05, m * 0.12), { x, y, z }, function()
                    k:solid(k.paint, ring(5), { { -0.5, 0.26 }, { 1.0 - abs(m) * 0.3, 0.17 }, { 2.0 - abs(m) * 0.6, 0.01 } })
                end)
            end
        end
        for i = -5, 5 do
            local a = mid + i * HALF * 0.15
            local v = thick(a)
            for _, z in ipairs({ -1, 1 }) do k:light(k.warm, at(a, 0.75 * v, z * 0.74 * v), { 0.06, 0.06, 0.06 }) end
        end
        k:within(at(mid, 1.35, 0), outward(mid), function()
            house(k, s + q * 3, 1.5, 1.7, 1.15)
            for _, x in ipairs({ -2.5, 2.5 }) do k:tank({ x, 0.35, 0 }, 0.55, 0.5, s + x + q) end
            for _, z in ipairs({ 1, -1 }) do k:bay({ 0, 0.5, z }, { 0, 0, z }, 0.6, s + z + q) end
            k:solid(k.core, slab(0.2), { { 0, 2.9, 1.1 }, { 1.7, 1.1, 0.83 } })
        end)
    end
end

---@type table<GateDesign, fun(k: StationKit, seed: number)>
local builders = { hearth = hearth, threshold = threshold, crescents = crescents }

--- A gate with a ring of radius 1: its meshes, and a plain one for its body.
---@param design GateDesign
---@param seed number
---@return MeshWithMaterial[] meshes
---@return Mesh frame
function GateModels.build(design, seed)
    local kit = StationKit.new({ cool = 0.05, accent = 0.12 })
    builders[design](kit, seed)
    local meshes, _, frame = kit:finish(LOOK, SCALE)
    return meshes, frame
end

return GateModels
