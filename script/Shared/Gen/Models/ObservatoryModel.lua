local StationKit = require("Shared.Gen.Models.StationKit")

--- The Astral Conclave's observatories (StationModels' family "curve"): an
--- old domed tower, and winding out from it an arc with a lamp for every
--- rift they have counted. The far end is still being built.
local ObservatoryModel = {}

local sin, cos, pi = math.sin, math.cos, math.pi
local sqrt, max, exp = math.sqrt, math.max, math.exp
local ring = StationKit.ring

local TURN = 2.05 * pi          -- how far round the arc goes, all of it
local STEPS, LAMPS = 150, 44
local BUILT = 0.80              -- how much of it is roofed over,
local RIBS_END = 0.965          -- and how far its bare ribs have got
local CORE_EVERY = 6            -- steps of it to one of the plain solid's

---@param v number[]
---@return number[]
local function unit(v)
    local n = sqrt(v[1] * v[1] + v[2] * v[2] + v[3] * v[3])
    return { v[1] / n, v[2] / n, v[3] / n }
end

---@param a number[]
---@param b number[]
---@return number[]
local function cross(a, b)
    return { a[2] * b[3] - a[3] * b[2], a[3] * b[1] - a[1] * b[3], a[1] * b[2] - a[2] * b[1] }
end

--- The middle of the arc: 0 is where it begins, 1 where the plans end.
---@param t number
---@return number[]
local function along(t)
    local angle, r = t * TURN + 0.5, 2.7 * exp(0.215 * t * TURN)
    return { cos(angle) * r, t ^ 1.6 * 5.2 - 2.4, sin(angle) * r }
end

--- A point beside the arc's middle: `u` across it, away from the tower, and
--- `v` up.
---@param k StationKit
---@param t number
---@param u number
---@param v number
---@return number[]
local function beside(k, t, u, v)
    local p, q = along(t), along(t + 0.002)
    local way = unit({ q[1] - p[1], q[2] - p[2], q[3] - p[3] })
    local out = unit(cross({ 0, 1, 0 }, way))
    if out[1] * p[1] + out[3] * p[3] < 0 then out = { -out[1], -out[2], -out[3] } end
    local up = cross(way, out)
    if up[2] < 0 then up = { -up[1], -up[2], -up[3] } end
    return k:point(p[1] + out[1] * u + up[1] * v, p[2] + out[2] * u + up[2] * v, p[3] + out[3] * u + up[3] * v)
end

---@param t number
---@return number
local function halfWidth(t) return 0.45 + 0.95 * t end

--- Its cross-section: a keel, two flanks, a deck (the fifth side).
---@param t number
---@return number[][]
local function section(t)
    local w = halfWidth(t)
    return { { -w, -0.10 * w }, { -w * 0.55, -0.42 * w }, { w * 0.55, -0.42 * w }, { w, -0.10 * w },
        { w * 0.92, 0.16 * w }, { -w * 0.92, 0.16 * w } }
end
local SIDES, DECK, FLOOR = 6, 5, 2

--- One of the six sides from `a` to `b` along the arc.
---@param k StationKit
---@param mesh MeshBuilder
---@param a number
---@param b number
---@param side integer
---@return StationFace
local function plate(k, mesh, a, b, side)
    local p, q, n = section(a), section(b), side % SIDES + 1
    local u, v = (p[side][1] + p[n][1]) / 2, (p[side][2] + p[n][2]) / 2
    local on = beside(k, a, u, v)
    local off = beside(k, a, u * 2, v * 2 + (side == DECK and 0.3 or 0))
    return k:quad(mesh, beside(k, a, p[side][1], p[side][2]), beside(k, a, p[n][1], p[n][2]),
        beside(k, b, q[n][1], q[n][2]), beside(k, b, q[side][1], q[side][2]),
        { off[1] - on[1], off[2] - on[2], off[3] - on[3] })
end

---@param k StationKit
---@param s number
local function buildArc(k, s)
    for i = 0, STEPS - 1 do
        local a, b = i / STEPS, (i + 1) / STEPS
        if b <= BUILT then
            for side = 1, SIDES do
                local face = plate(k, k.hull, a, b, side)
                if side == DECK then
                    if i % 2 == 0 then k:clutter(face, i + s, 1.6, 0.2, 0.07) end
                elseif side == 4 or side == 6 then
                    k:windows(face, i * 3 + side + s, 0.8)
                else
                    k:clutter(face, i * 2 + side + s, 1.4, 0.3, 0.07)
                    if side ~= FLOOR and i % 2 == 0 then k:windows(face, i + side * 50 + s, 0.5) end
                end
            end
        elseif a < RIBS_END then
            -- Bare ribs, and past the last of them the line they will follow
            local p, q = section(a), section(b)
            for _, side in ipairs({ 1, 4, 5, 6 }) do
                k.trim:addStrut(beside(k, a, p[side][1], p[side][2]), beside(k, b, q[side][1], q[side][2]), 0.03,
                    { sides = 4, ao = 0.8 })
            end
            if i % 3 == 0 then
                for side = 1, SIDES do
                    local n = side % SIDES + 1
                    k.trim:addStrut(beside(k, a, p[side][1], p[side][2]), beside(k, a, p[n][1], p[n][2]), 0.045,
                        { sides = 4, ao = 0.8 })
                end
            end
        end
        if i % CORE_EVERY == 0 and a < BUILT then
            for side = 1, SIDES do plate(k, k.core, a, a + CORE_EVERY / STEPS, side) end
        end
    end
    -- The lamps, on a stalk each: the ones not yet earned burn another colour
    for i = 0, LAMPS do
        local t = i / LAMPS * 0.93
        local top, size = beside(k, t, 0, 0.6 + t), 0.055 + 0.05 * t
        k.trim:addStrut(beside(k, t, 0, 0.1), top, 0.022 + 0.016 * t, { sides = 5, ao = 0.8 })
        k:light(t < BUILT and k.accent or k.warm, top, { size, size * 1.6, size })
    end
end

--- A dome of radius `r` on y = 0, open along a slit, with a great glass in it.
---@param k StationKit
---@param r number
---@param s number
local function buildDome(k, r, s)
    ---@type StationSection[]
    local sections = {}
    for i = 0, 9 do
        local a = i / 9 * pi / 2 * 0.97
        sections[i + 1] = { r * sin(a), max(0.04, r * cos(a)) }
    end
    local rows = k:solid(k.hull, ring(32), sections)
    for j = 1, 7 do
        for i, face in ipairs(rows[j]) do
            if i % 4 == 0 then k:pane(k.trim, face, 0.5, 0.5, face.w * 0.25, face.h * 1.02, 0.03) end
            if j < 4 and i % 2 == 0 then k:clutter(face, s + i + j * 9, 1.2, 0.3, 0.05) end
        end
    end
    for _, x in ipairs({ -0.234 * r, 0.234 * r }) do
        for i = 1, 8 do
            local a, b = 0.12 + (i - 1) * 0.19, 0.12 + i * 0.19
            k:strut(k.trim, { x, r * 1.015 * sin(a), r * 1.015 * cos(a) },
                { x, r * 1.015 * sin(b), r * 1.015 * cos(b) }, 0.045 * r, 6)
        end
    end
    local up, forth = sin(0.85), cos(0.85)
    k:within({ 0, up * r * 0.5, forth * r * 0.5 }, { { 1, 0, 0 }, { 0, up, forth }, { 0, -forth, up } }, function()
        k:solid(k.trim, ring(20), { { 0, r * 0.17 }, { r * 0.95, r * 0.17 }, { r * 0.97, r * 0.215 },
            { r * 1.15, r * 0.215 }, { r * 1.15, r * 0.18 }, { r * 1.02, r * 0.17 } })
        k:solid(k.accent, ring(20), { { r * 1.03, r * 0.17 }, { r * 1.05, r * 0.17 } })
    end)
end

---@param k StationKit
---@param s number a different one for each
function ObservatoryModel.build(k, s)
    buildArc(k, s)

    -- Where it begins: the oldest house of them, and its eye
    local tower = { { -8.4, 0.08 }, { -6.4, 0.45 }, { -4.9, 0.6 }, { -4.6, 1.3 }, { -3.3, 1.5 }, { -3.0, 2.0 },
        { -1.4, 2.1 }, { -1.1, 1.6 }, { 0.3, 1.45 }, { 0.5, 1.75 }, { 0.8, 1.75 } }
    local rows = k:solid(k.hull, ring(16), tower)
    k:dress({ rows[2], rows[4], rows[6], rows[8] }, 20 + s, 0.6, 1.4, 0.22)
    k:body(ring(10), { { -8.4, 0.08 }, { -4.9, 0.6 }, { -4.6, 1.3 }, { -3.0, 2.0 }, { -1.4, 2.1 }, { 0.8, 1.75 },
        { 2.0, 1.2 }, { 2.5, 0.3 } })
    k:within({ 0, 0.8, 0 }, 0, function() buildDome(k, 1.6, 7 + s) end)
    for i = 0, 2 do
        local a = 0.9 + i * 2 * pi / 3
        k:bay({ cos(a) * 2.4, -3.95, sin(a) * 2.4 }, { cos(a), 0, sin(a) }, 1.0, 60 + i + s)
    end
    for i = 1, 7 do
        local p = along(i / 8 * BUILT)
        k:strut(k.trim, { 0, -3.1 + i / 8 * 2.6, 0 }, { p[1], p[2] - 0.3, p[3] }, 0.05, 5)
    end
    k:lamp(0, -8.5, 0, 0.05)

    -- Guns down both sides of the arc, the far ones first
    for _, spot in ipairs({ { 0.76, 1 }, { 0.46, 1 }, { 0.68, -1 }, { 0.34, 1 }, { 0.60, 1 }, { 0.76, -1 },
        { 0.24, 1 }, { 0.58, -1 } }) do
        local t, side = spot[1], spot[2]
        local w = halfWidth(t)
        local at = beside(k, t, side * (w + 0.9), 0.35)
        k:gun(at, beside(k, t, side * w * 0.9, -0.05))
    end
end

return ObservatoryModel
