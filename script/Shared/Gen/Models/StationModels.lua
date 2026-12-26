local GarrisonModels = require("Shared.Gen.Models.GarrisonModels")
local StationKit = require("Shared.Gen.Models.StationKit")
local ObservatoryModel = require("Shared.Gen.Models.ObservatoryModel")

--- Station and outpost models (garrisons are in GarrisonModels), in families that say what a station is:
---
---   skyline   an armoured city on a slab: most trade hubs
---   vigil     buttressed spires before a turning halo: the hubs of systems
---             with many gates, which the Vesperate keeps alight
---   lantern   curved shells open round a lit core: the hubs that refine
---             remnant, the only thing that keeps the warp out of a hull
---   scaffold  tanks, cargo and bolted blocks on lattice girders: refineries,
---             shipyards and outposts (and the works on asteroid bases,
---             AsteroidBaseModels)
---   curve     a lamp-lit arc round an old tower: the Conclave's
---             observatories (ObservatoryModel)
---
--- Models span roughly 8 to 11.5 units from the middle, so that station
--- scale, docking distances and camera framing hold for all of them. `mesh`
--- is a plain solid that ships and shots run into; it is never drawn.
local StationModels = {}

local sin, cos, pi = math.sin, math.cos, math.pi
local floor, max, min, sqrt = math.floor, math.max, math.min, math.sqrt
local chance, ring, slab = StationKit.chance, StationKit.ring, StationKit.slab
local DOWN, ALONG_Z = StationKit.DOWN, StationKit.ALONG_Z

--- How many gates a system has when its hub is one of the Vesperate's
local VIGIL_GATES = 4

---@type table<string, StationLook>
local LOOKS = {
    skyline  = { finish = 2, hullTex = "01", paint = { 0.25, 0.55, 0.85, 1 }, accent = { 0.35, 0.80, 1.00 }, beacon = { 1.00, 0.35, 0.20 } },
    vigil    = { finish = 1, hullTex = "02_gray", trimTex = "01", paint = { 0.62, 0.48, 0.90, 1 }, warm = { 1.00, 0.70, 0.36 },
                 accent = { 0.72, 0.52, 1.00 }, beacon = { 0.75, 0.60, 1.00 } },
    lantern  = { finish = 5, hullTex = "02_gray", paint = { 0.10, 0.55, 0.52, 1 }, accent = { 0.30, 1.00, 0.82 }, beacon = { 0.40, 1.00, 0.85 } },
    refinery = { finish = 3, hullTex = "02_tan", paint = { 0.95, 0.52, 0.12, 1 }, warm = { 1.00, 0.66, 0.30 },
                 accent = { 1.00, 0.45, 0.15 }, beacon = { 1.00, 0.35, 0.20 } },
    shipyard = { finish = 2, hullTex = "01", paint = { 0.92, 0.66, 0.14, 1 }, accent = { 0.45, 0.80, 1.00 }, beacon = { 1.00, 0.50, 0.20 } },
    outpost  = { finish = 2, hullTex = "02_gray", paint = { 0.22, 0.66, 0.48, 1 }, accent = { 0.32, 0.98, 0.68 }, beacon = { 0.38, 0.90, 1.00 } },
    curve    = { finish = 5, hullTex = "02_gray", trimTex = "01", paint = { 0.30, 0.48, 0.80, 1 }, warm = { 1.00, 0.72, 0.40 },
                 accent = { 0.62, 0.84, 1.00 }, beacon = { 0.70, 0.85, 1.00 } },
    -- (a pirate den with no rock to hide in, where there is nothing to carve one with)
    hideout  = { finish = 4, hullTex = "03", trimTex = "01", paint = { 0.84, 0.24, 0.16, 1 }, warm = { 1.00, 0.60, 0.30 },
                 accent = { 1.00, 0.32, 0.16 }, beacon = { 1.00, 0.30, 0.15 } },
}

-------------------------------------------------------------------------------
-- Skyline

--- A stepped tower, standing on y = 0.
---@param k StationKit
---@param x number
---@param z number
---@param w number half its width
---@param d number half its depth
---@param h number
---@param seed number
---@param lit number
local function tower(k, x, z, w, d, h, seed, lit)
    k:within({ x, 0, z }, 0, function()
        local top, mid = 0.55 + 0.2 * chance(seed + 1), 0.80 + 0.12 * chance(seed + 2)
        local y1, y2 = h * (0.45 + 0.2 * chance(seed + 3)), h * (0.80 + 0.08 * chance(seed + 4))
        local faces = k:solid(k.hull, slab(0.22), { { -0.1, w, d }, { y1, w * 0.97, d * 0.97 }, { y1 + 0.12, w * mid, d * mid },
            { y2, w * mid * 0.97, d * mid * 0.97 }, { y2 + 0.1, w * top, d * top }, { h, w * top * 0.9, d * top * 0.9 } })
        k:dress({ faces[1], faces[3], faces[5] }, seed, lit, 1.6, 0.26)
        for i = 2, 8, 2 do
            local face = faces[1][i]
            if face.h > 0.8 then k:block(k.trim, face, 0.5, 0.5, 0.10, face.h * 0.96, 0.07) end
        end
        if chance(seed + 6) > 0.45 then k:mast(w * 0.2, h, 0, 0.5 + h * 0.22 * chance(seed + 7), 0.022) end
        if h > 3 then
            local face = faces[3][2]
            k:block(k.paint, face, 0.5, 0.86, face.w * 0.7, 0.10, 0.03)
            k:body(slab(0.22), { { -0.1, w, d }, { y2, w * mid, d * mid }, { h, w * top, d * top } })
        end
    end)
end

---@param k StationKit
---@param s number a different city for each
local function buildSkyline(k, s)
    local deck = slab(0.34)
    local faces = k:solid(k.hull, deck, { { -1.9, 5.6, 3.7 }, { -1.25, 8.2, 5.5 }, { -1.1, 8.8, 6.0 },
        { 0.35, 8.8, 6.0 }, { 0.55, 8.5, 5.7 }, { 0.95, 7.6, 4.9 } })
    k:body(deck, { { -1.9, 5.6, 3.7 }, { -1.1, 8.8, 6.0 }, { 0.35, 8.8, 6.0 }, { 0.95, 7.6, 4.9 } })
    k:dress({ faces[1], faces[2], faces[4], faces[5] }, 3 + s, 0.16, 1.6, 0.5)
    for i, face in ipairs(faces[3]) do
        local mouths = max(1, floor(face.w / 2.7))
        ---@type StationUVRect[]
        local hangarBounds = {}
        for b = 1, mouths do
            hangarBounds[b] = StationKit.hangarBounds(face, (b - 0.5) / mouths, 0.47, 1.35, 0.62)
        end
        k:windows(face, 9 + i + s, 0.5, hangarBounds)
        k:clutter(face, 4 + i + s, 0.9, 0.45, nil, hangarBounds)
        for b = 1, mouths do k:hangar(face, (b - 0.5) / mouths, 0.47, 1.35, 0.62) end
        k:block(k.trim, face, 0.5, 0.06, face.w * 0.99, 0.12, 0.16)
        k:block(k.trim, face, 0.5, 0.95, face.w * 0.99, 0.10, 0.12)
    end

    ---@param n number
    ---@param h number
    ---@return number
    local function tall(n, h) return h * (0.82 + 0.30 * chance(s + n)) end
    k:within({ 0, 0.95, 0 }, 0, function()
        -- (the roofs between the towers are plant and ducting)
        local a, b = k:point(-7.2, 0, 4.5), k:point(7.2, 0, 4.5)
        local roof = k:quad(k.hull, a, b, k:point(7.2, 0, -4.5), k:point(-7.2, 0, -4.5), { 0, 1, 0 })
        k:clutter(roof, 90 + s, 1.6, 0.75, 0.22)
        tower(k, -0.4, 0, 1.35, 1.25, 9.0 + 0.8 * chance(s), 11 + s, 0.5)
        tower(k, 1.9, 0.5, 1.0, 1.1, tall(1, 6.6), 12 + s, 0.5)
        tower(k, -2.7, -0.6, 1.05, 0.95, tall(2, 5.4), 13 + s, 0.42)
        tower(k, 0.5, -2.4, 1.2, 0.8, tall(3, 4.6), 14 + s, 0.42)
        tower(k, -0.9, 2.4, 1.3, 0.8, tall(4, 3.7), 15 + s, 0.42)
        for gx = -4, 4 do
            for gz = -2, 2 do
                local n = gx * 7.3 + gz * 13.1 + s
                local x, z = gx * 1.55 + (chance(n) - 0.5) * 0.5, gz * 1.75 + (chance(n + 1) - 0.5) * 0.5
                local r = sqrt((x / 6.6) ^ 2 + (z / 4.2) ^ 2)
                if r < 1 and r > 0.30 then
                    tower(k, x, z, 0.45 + 0.3 * chance(n + 2), 0.45 + 0.35 * chance(n + 3),
                        0.5 + 2.6 * (1 - r) * (0.5 + chance(n + 4)), n, 0.42)
                end
            end
        end
    end)
    k:within({ 0, -1.9, 0 }, DOWN, function()
        tower(k, 0, 0, 1.6, 1.3, tall(5, 5.4), 71 + s, 0.3)
        tower(k, 2.4, 0.5, 0.9, 0.8, tall(6, 3.4), 72 + s, 0.3)
        tower(k, -2.3, -0.4, 1.0, 0.9, 2.6, 73 + s, 0.3)
        tower(k, -0.6, 1.9, 0.9, 0.6, 1.9, 74 + s, 0.3)
        k:mast(0, 4.4, 0, 2.8, 0.05)
    end)

    for _, x in ipairs({ -2.0, 2.0 }) do
        for _, side in ipairs({ -1, 1 }) do k:bay({ x, 0.1, side * 6.0 }, { 0, 0, side }, 1.15, 80 + x + side + s) end
    end

    -- Docking piers at both ends, long and low
    for _, side in ipairs({ -1, 1 }) do
        for _, z in ipairs({ -3.1, 0, 3.1 }) do
            local l = z == 0 and 4.4 or 3.4
            k:within({ side * 8.5, -0.45, z }, { { 0, 0, side }, { side, 0, 0 }, { 0, 1, 0 } }, function()
                local pier = k:solid(k.hull, slab(0.3), { { -0.3, 0.48, 0.36 }, { l * 0.7, 0.44, 0.32 },
                    { l * 0.75, 0.36, 0.26 }, { l, 0.28, 0.18 } })
                k:dress({ pier[1], pier[3] }, z + side * 5 + 40 + s, 0.35, 3, 0.3)
                k:body(slab(0.3), { { -0.3, 0.48, 0.36 }, { l, 0.28, 0.18 } })
            end)
            for i = 1, 6 do k:lamp(side * (8.6 + l * i / 6), -0.02, z, 0.035) end
        end
    end

    -- (in fours that see all round: two on the deck, two out on the flanks)
    for _, way in ipairs({ 1, -1 }) do
        for _, side in ipairs({ 1, -1 }) do
            k:gun({ side * 7.1, 1.9, side * way * 2.4 }, { side * 7.0, 0.7, side * way * 2.2 })
        end
        for _, side in ipairs({ 1, -1 }) do
            k:gun({ side * 4.0, -0.9, side * way * -7.6 }, { side * 4.0, -1.0, side * way * -5.6 }, { 0, -1, 0 })
        end
    end
end

-------------------------------------------------------------------------------
-- Vigil

--- A buttressed spire standing on y = 0, with a foot that hangs below it.
---@param k StationKit
---@param x number
---@param z number
---@param r number
---@param h number
---@param foot number
---@param sides integer
---@param seed number
local function spire(k, x, z, r, h, foot, sides, seed)
    k:within({ x, 0, z }, 0, function()
        local faces = k:solid(k.hull, ring(sides), { { -foot, r * 0.25 }, { -foot * 0.55, r * 0.8 }, { 0, r },
            { h * 0.30, r * 0.94 }, { h * 0.32, r * 0.80 }, { h * 0.56, r * 0.68 }, { h * 0.58, r * 0.54 },
            { h * 0.76, r * 0.40 }, { h * 0.78, r * 0.30 }, { h, 0.015 } })
        k:dress({ faces[2], faces[3], faces[5], faces[7] }, seed, 0.40, 1.0, 0.16)
        k:dress({ faces[1], faces[9] }, seed + 2, 0, 1.5, 0.14)
        for i = 0, sides - 1 do
            local a = i / sides * 2 * pi
            local c, s = cos(a), sin(a)
            ---@param from number[] how far out, and at what height
            ---@param to number[]
            ---@param radius number
            local function fin(from, to, radius)
                k:strut(k.trim, { c * r * from[1], from[2], s * r * from[1] }, { c * r * to[1], to[2], s * r * to[1] }, r * radius, 4)
            end
            fin({ 1.10, -foot * 0.4 }, { 0.99, h * 0.33 }, 0.075)
            fin({ 0.99, h * 0.33 }, { 0.99, h * 0.33 + r * 0.7 }, 0.03)
            fin({ 0.84, h * 0.32 }, { 0.70, h * 0.59 }, 0.05)
            fin({ 0.70, h * 0.59 }, { 0.70, h * 0.59 + r * 0.5 }, 0.022)
        end
        k:lamp(0, h + 0.02, 0, 0.035)
        k:body(ring(6), { { -foot, r * 0.25 }, { 0, r }, { h * 0.31, r * 0.94 }, { h, r * 0.1 } })
    end)
end

---@param k StationKit
---@param s number
local function buildVigil(k, s)
    spire(k, 0, 0, 1.75, 12.6, 8.5, 12, 1 + s)
    local inner, outer = 6, 12
    for i = 0, inner - 1 do
        local a, b = (i + 0.5) / inner * 2 * pi, (i + 1.5) / inner * 2 * pi
        local cs, sn = cos(a), sin(a)
        spire(k, cs * 3.3, sn * 3.3, 0.78, 7.2 + 1.6 * chance(s + i), 4.2, 8, 10 + i + s)
        k:arch({ cs * 1.6, 4.4, sn * 1.6 }, { cs * 3.0, 3.2, sn * 3.0 }, 0.5, 0.05)
        k:arch({ cs * 1.6, 1.2, sn * 1.6 }, { cs * 2.7, 0.6, sn * 2.7 }, 0.4, 0.08)
        k:arch({ cs * 3.3, 1.6, sn * 3.3 }, { cos(b) * 3.3, 1.6, sin(b) * 3.3 }, 0.8, 0.05)
    end
    for i = 0, outer - 1 do
        local a, b = i / outer * 2 * pi, (i + 1) / outer * 2 * pi
        local cs, sn = cos(a), sin(a)
        spire(k, cs * 5.7, sn * 5.7, 0.40, 3.2 + 1.8 * chance(s + i + 20), 2.4, 6, 30 + i + s)
        k:arch({ cs * 3.6, 2.0, sn * 3.6 }, { cs * 5.4, 1.1, sn * 5.4 }, 0.5, 0.045)
        k:arch({ cs * 5.7, 0.9, sn * 5.7 }, { cos(b) * 5.7, 0.9, sin(b) * 5.7 }, 0.55, 0.035)
    end

    -- The deck, with hangars under its rim
    local round = ring(48)
    local deck = k:solid(k.hull, round, { { -1.3, 1.5 }, { -1.05, 5.4 }, { -0.95, 6.1 }, { -0.12, 6.3 }, { 0.05, 6.1 }, { 0.12, 1.5 } })
    k:dress({ deck[1], deck[2], deck[4] }, 60 + s, 0.20, 2.0, 0.2)
    k:dress({ deck[5] }, 66 + s, 0, 1.2, 0.3)
    for i, face in ipairs(deck[3]) do
        if i % 6 == 3 then k:hangar(face, 0.5, 0.5, 0.5, 0.42) else k:windows(face, 80 + i + s, 0.6) end
    end
    k:body(ring(12), { { -1.3, 1.5 }, { -0.95, 6.1 }, { 0.12, 6.3 } })
    -- (to the front and back: the halo stands across the way out at the sides)
    for i, turn in ipairs({ 3, 5, 11, 13 }) do
        local cs, sn = cos(turn * pi / 8), sin(turn * pi / 8)
        k:bay({ cs * 6.15, -0.53, sn * 6.15 }, { cs, 0, sn }, 1.1, 90 + i + s)
    end

    -- The halo, upright behind the spires, turning
    k:turning({ 0, 3.0, 2.7 }, { 0, 0, 1 }, 0.02, function(halo)
        halo:within({ 0, 0, 0 }, ALONG_Z, function()
            local r = 8.9
            local faces = halo:solid(halo.hull, ring(96), { { -0.22, r }, { 0.22, r }, { 0.30, r - 0.18 }, { 0.22, r - 0.42 },
                { -0.22, r - 0.42 }, { -0.30, r - 0.18 } }, "closed")
            for i, face in ipairs(faces[1]) do
                halo:clutter(face, i + s, 5, 0.2)
                if i % 2 == 0 then halo:pane(halo.warm, faces[4][i], 0.5, 0.5, 0.05, 0.16) end
                if i % 8 == 0 then halo:block(halo.trim, face, 0.5, 0.5, 0.3, 0.62, 0.22, 0.6) end
            end
            halo:solid(halo.hull, ring(96), { { -0.08, r - 1.2 }, { 0.08, r - 1.2 }, { 0.08, r - 1.36 }, { -0.08, r - 1.36 } }, "closed")
            for i = 0, 23 do
                local a, m, b = i / 24 * 2 * pi, (i + 0.5) / 24 * 2 * pi, (i + 1) / 24 * 2 * pi
                local tie = { cos(m) * (r - 1.25), 0, sin(m) * (r - 1.25) }
                halo:strut(halo.trim, { cos(a) * (r - 0.4), 0, sin(a) * (r - 0.4) }, tie, 0.035, 4)
                halo:strut(halo.trim, { cos(b) * (r - 0.4), 0, sin(b) * (r - 0.4) }, tie, 0.035, 4)
            end
        end)
    end)

    for _, eighth in ipairs({ 0, 4, 2, 6, 1, 5, 3, 7 }) do
        local c, n = cos(eighth * pi / 4), sin(eighth * pi / 4)
        k:gun({ c * 7.3, 0.5, n * 7.3 }, { c * 6.0, -0.4, n * 6.0 })
    end
end

-------------------------------------------------------------------------------
-- Lantern

---@class (exact) LanternShell
---@field turn number where round the core it stands
---@field width number half its width
---@field from number[] how far out it starts, and at what height
---@field to number[]
---@field bulge number
---@field thick number
---@field seed number

--- One curved shell: a lining of remnant and the armour over it.
---@param k StationKit
---@param shell LanternShell
local function lining(k, shell)
    local across, along = 10, 14
    ---@param i number
    ---@param j number
    ---@param out number
    ---@return number[]
    local function at(i, j, out)
        local u, v = i / across * 2 - 1, j / along
        local w = shell.width * sin(pi * (0.10 + 0.90 * v) ^ 0.75) ^ 0.6 * (1 - 0.12 * v)
        if v >= 1 then w = 0 end
        local r = shell.from[1] + (shell.to[1] - shell.from[1]) * v ^ 0.8 + shell.bulge * sin(v * pi) - 0.16 * w * u * u + out
        local y = shell.from[2] + (shell.to[2] - shell.from[2]) * v ^ 1.25
        local a = shell.turn + u * w / max(1.2, r)
        return k:point(cos(a) * r, y, sin(a) * r)
    end
    ---@param a number[]
    ---@param b number[]
    ---@return number[]
    local function apart(a, b) return { a[1] - b[1], a[2] - b[2], a[3] - b[3] } end
    local t, seed = shell.thick, shell.seed
    for j = 0, along - 1 do
        for i = 0, across - 1 do
            local out = apart(at(i + 0.5, j + 0.5, 1), at(i + 0.5, j + 0.5, 0))
            local face = k:quad(k.hull, at(i, j, t), at(i + 1, j, t), at(i + 1, j + 1, t), at(i, j + 1, t), out)
            if face.w > 0.05 then
                k:clutter(face, seed + i * 3 + j * 17, 1.1, 0.3, 0.05)
                if j % 3 == 1 then k:windows(face, seed + j * 3 + i, 0.28) end
                if i == 4 or i == 5 then k:pane(k.paint, face, i == 4 and 0.9 or 0.1, 0.5, face.w * 0.2, face.h, 0.012) end
            end
            local back = k:quad(k.trim, at(i, j, 0), at(i + 1, j, 0), at(i + 1, j + 1, 0), at(i, j + 1, 0), { -out[1], -out[2], -out[3] })
            k:windows(back, seed + j * 5 + i * 2, 0.62)
        end
        for _, i in ipairs({ 0, across }) do
            local inward = i == 0 and 1 or -1
            k:quad(k.hull, at(i, j, 0), at(i, j, t), at(i, j + 1, t), at(i, j + 1, 0), apart(at(i, j, 0), at(i + inward, j, 0)))
            k.hull:addStrut(at(i, j, t * 0.5), at(i, j + 1, t * 0.5), 0.055, { sides = 6, ao = 0.9 })
        end
    end
    local tip = at(across / 2, along, t * 0.5)
    k.beacon:addBox(tip, { 0.05, 0.05, 0.05 })
    -- (three thick plates stand for it)
    for _, span in ipairs({ { 0, 5 }, { 5, 10 }, { 10, 14 } }) do
        local a, b = span[1], span[2]
        ---@param i integer
        ---@param j integer
        ---@param out number
        ---@return number[]
        local function corner(i, j, out) return at(i, min(j, along - 0.6), out) end
        local p = { corner(0, a, 0), corner(across, a, 0), corner(across, b, 0), corner(0, b, 0) }
        local q = { corner(0, a, t), corner(across, a, t), corner(across, b, t), corner(0, b, t) }
        local out = apart(at(5, (a + b) / 2, 1), at(5, (a + b) / 2, 0))
        k:quad(k.core, q[1], q[2], q[3], q[4], out)
        k:quad(k.core, p[1], p[2], p[3], p[4], { -out[1], -out[2], -out[3] })
        for i = 1, 4 do
            local n = i % 4 + 1
            local o = (i + 1) % 4 + 1
            k:quad(k.core, p[i], p[n], q[n], q[i], apart(p[i], p[o]))
        end
    end
end

---@param k StationKit
---@param s number
local function buildLantern(k, s)
    local open = 6.9 + 1.3 * chance(s + 1)
    for i = 0, 4 do
        local a = i / 5 * 2 * pi
        lining(k, { turn = a, width = 2.7, from = { 2.0, -1.0 }, to = { open, 7.4 }, bulge = 1.5, thick = 0.22, seed = 100 + i * 40 + s })
        lining(k, { turn = a + pi / 5, width = 2.5, from = { 1.6, -1.3 }, to = { 8.6, 1.6 }, bulge = 0.9, thick = 0.20, seed = 400 + i * 40 + s })
    end
    k:within({ 0, -1.4, 0 }, DOWN, function()
        for i = 0, 4 do
            lining(k, { turn = i / 5 * 2 * pi, width = 1.7, from = { 1.2, 0 }, to = { 3.6, 5.2 }, bulge = 1.2, thick = 0.16, seed = 700 + i * 40 + s })
        end
    end)

    local core = k:solid(k.hull, ring(36), { { -8.6, 0.05 }, { -7.4, 0.30 }, { -5.0, 0.42 }, { -3.0, 0.9 }, { -1.8, 2.0 }, { -1.2, 2.3 },
        { -0.6, 2.2 }, { 0.2, 1.5 }, { 1.2, 1.15 }, { 3.2, 1.0 }, { 3.5, 1.45 }, { 4.3, 1.5 }, { 4.6, 1.05 }, { 6.4, 0.85 },
        { 6.7, 1.15 }, { 7.3, 1.1 }, { 7.7, 0.6 }, { 9.6, 0.18 }, { 10.8, 0.03 } })
    k:dress(core, 900 + s, 0.72, 1.6, 0.2)
    k:body(ring(8), { { -8.6, 0.1 }, { -3.0, 0.9 }, { -1.2, 2.3 }, { 1.2, 1.3 }, { 7.3, 1.2 }, { 10.8, 0.1 } })
    for i = 0, 9 do
        local c, n = cos(i / 10 * 2 * pi), sin(i / 10 * 2 * pi)
        k:strut(k.trim, { c * 1.9, -0.9, n * 1.9 }, { c * 4.2, -0.4, n * 4.2 }, 0.10, 8)
    end
    k:lamp(0, 10.85, 0, 0.05)

    -- The still: collars of lamps turning round the core, each against the next
    for i, y in ipairs({ 1.9, 2.6, 5.2, 5.9 }) do
        k:turning({ 0, y, 0 }, { 0, 1, 0 }, i % 2 == 0 and -0.16 or 0.11, function(collar)
            local faces = collar:solid(collar.hull, ring(48), { { -0.07, 1.75 }, { 0.07, 1.75 }, { 0.07, 1.22 }, { -0.07, 1.22 } }, "closed")
            for n, face in ipairs(faces[1]) do
                collar:pane(n % 3 == 0 and collar.accent or collar.warm, face, 0.5, 0.5, 0.07, 0.035)
                if n % 8 == 0 then collar:block(collar.trim, face, 0.5, 0.5, 0.14, 0.24, 0.12) end
            end
        end)
        for n = 0, 2 do
            local a = n / 3 * 2 * pi
            k:strut(k.trim, { cos(a) * 0.8, y - 0.14, sin(a) * 0.8 }, { cos(a) * 1.6, y - 0.14, sin(a) * 1.6 }, 0.05, 6)
        end
    end

    -- Hangars in the shade of the low shells, out on arms between the hanging ones
    for i = 0, 4 do
        local a = (i + 0.5) / 5 * 2 * pi
        local cs, sn = cos(a), sin(a)
        k:within({ cs * 3.7, -1.75, sn * 3.7 }, { { -sn, 0, cs }, { cs, 0, sn }, { 0, 1, 0 } }, function()
            local hall = k:solid(k.hull, slab(0.3), { { -0.7, 0.45, 0.3 }, { -0.5, 0.72, 0.5 }, { 0.75, 0.72, 0.5 } })
            k:dress({ hall[2] }, 70 + i + s, 0.6, 3, 0.2)
        end)
        k:strut(k.trim, { cs * 1.2, -1.5, sn * 1.2 }, { cs * 3.2, -1.7, sn * 3.2 }, 0.16, 8)
        k:bay({ cs * 4.6, -1.75, sn * 4.6 }, { cs, 0, sn }, 1.05, 90 + i + s)
    end

    -- Guns at the tips of the low shells, and under the hanging ones
    for _, i in ipairs({ 0, 2, 4, 1, 3 }) do
        local c, n = cos(i / 5 * 2 * pi + pi / 5), sin(i / 5 * 2 * pi + pi / 5)
        k:gun({ c * 9.5, 2.5, n * 9.5 }, { c * 8.2, 1.3, n * 8.2 })
    end
    for _, i in ipairs({ 0, 2, 3 }) do
        local c, n = cos(i / 5 * 2 * pi), -sin(i / 5 * 2 * pi)
        k:gun({ c * 5.0, -6.0, n * 5.0 }, { c * 3.8, -6.1, n * 3.8 }, { 0, -1, 0 })
    end
end

-------------------------------------------------------------------------------
-- Scaffold

---@param k StationKit
---@param s number
local function buildRefinery(k, s)
    k:girder({ -10.5, 0, 0 }, { 10.5, 0, 0 }, 1.7, 14, 0.07)
    k:body(slab(0.1), { { -0.85, 10.5, 0.85 }, { 0.85, 10.5, 0.85 } })
    local frames = { -7.6, -3.4, 3.8, 7.9 }
    for _, x in ipairs(frames) do
        k:girder({ x, -5.2, 0 }, { x, 5.4, 0 }, 0.95, 11, 0.045)
        k:girder({ x, 0, -4.6 }, { x, 0, 4.6 }, 0.95, 10, 0.045)
        k:within({ x, 0, 0 }, 0, function()
            k:body(slab(0.1), { { -5.2, 0.47 }, { 5.4, 0.47 } })
            k:body(slab(0.1), { { -0.5, 0.75, 4.6 }, { 1.6, 0.75, 4.6 } })
        end)
    end
    k:girder({ -7.6, 5, 0 }, { -3.4, 5, 0 }, 0.6, 7, 0.03)
    k:girder({ 3.8, 5, 0 }, { 7.9, 5, 0 }, 0.6, 7, 0.03)
    k:girder({ -7.6, -4.8, 0 }, { 7.9, -4.8, 0 }, 0.7, 22, 0.035)

    -- The works in the middle
    k:module({ 0, 0.6, 0 }, { 1.9, 2.6, 1.7 }, 1 + s, 0.38)
    k:module({ -0.3, 4.1, 0.2 }, { 1.3, 1.0, 1.1 }, 2 + s, 0.55)
    k:module({ 1.9, 1.6, 0.4 }, { 0.9, 1.2, 1.2 }, 3 + s, 0.38)
    k:module({ -2.1, -0.2, -0.3 }, { 0.8, 1.5, 1.4 }, 4 + s, 0.38)
    k:module({ 0.3, -3.0, -0.1 }, { 1.4, 1.1, 1.2 }, 5 + s, 0.38)
    k:module({ -0.2, 5.6, 0.1 }, { 0.7, 0.55, 0.7 }, 6 + s, 0.7)
    k:module({ 0, 1.4, 1.9 }, { 1.1, 0.8, 0.6 }, 7 + s, 0.38)
    k:module({ 0.4, -0.8, -1.9 }, { 1.2, 0.9, 0.5 }, 8 + s, 0.38)
    k:mast(-0.2, 6.1, 0.1, 2.8, 0.05)
    k:mast(0.6, 5.0, 0.5, 1.5, 0.03)
    k:dish({ -1.1, 5.4, 0.4 }, 0.8, { { 1, 0, 0 }, { -0.5, 0.6, 0.62 }, { 0, -0.7, 0.7 } })
    k:flareStack(2.1, 2.7, -0.8, 5.7)
    for i, at in ipairs({ { 0, 1.4, 2.5 }, { 0.4, -0.8, 2.4 }, { -0.3, 4.1, 1.3 }, { 0.3, -3.0, 1.3 } }) do
        local side = i % 2 == 1 and 1 or -1
        k:cradle({ at[1], at[2], at[3] * side }, { 0, 0, side }, i % 3 == 1 and 1.1 or 0.55, 100 + i + s)
    end

    -- A big tank or a pair of small ones in each corner of the frame
    for i, x in ipairs({ -5.5, 5.85 }) do
        for j, y in ipairs({ 2.5, -2.5 }) do
            local n = 20 + i * 4 + j * 9 + s
            if chance(n) > 0.35 then
                k:tank({ x, y, 0 }, 0.95 + 0.2 * chance(n + 1), 1.25, n)
            else
                k:tank({ x, y, 1.0 }, 0.7, 1.4, n)
                k:tank({ x, y, -1.0 }, 0.7, 1.4, n + 1)
            end
        end
    end
    for i, x in ipairs(frames) do
        for _, side in ipairs({ -1, 1 }) do
            k:within({ x, 0, 0 }, side > 0 and 0 or pi, function()
                k:cargo({ -0.31, 0.72, 1.35 }, { 5, 2, 3 }, i * 13 + side * 7 + s)
            end)
        end
    end
    for _, x in ipairs({ -7.6, 7.9 }) do
        k:panel({ x, 5.5, -0.05 }, { x, 8.6, -0.05 }, { 0, 0, 3.4 })
        k:panel({ x, 5.5, 0.05 }, { x, 8.6, 0.05 }, { 0, 0, -3.4 })
        k:strut(k.trim, { x, 5.2, 0 }, { x, 8.7, 0 }, 0.08)
    end
    for _, side in ipairs({ -1, 1 }) do
        k:dockHead(side * 10.5, side, 1, 50 + side + s)
        k:floodlights(side * 1.8, side * 9.6, 10, 0.85)
    end

    for _, x in ipairs({ 7.9, -3.4, -7.6, 3.8 }) do
        for _, side in ipairs({ 1, -1 }) do k:gun({ x, 0.5, side * 5.5 }, { x, 0, side * 4.5 }) end
    end
end

--- A capital ship on the slip, `built` of the way done (0 to 1): plated from
--- the bow back, then bare frames.
---@param k StationKit
---@param l number
---@param built number
---@param seed number
local function hullOnSlip(k, l, built, seed)
    k:within({ 0, 0, 0 }, ALONG_Z, function()
        local wedge = slab(0.45)
        ---@param t number along it, 0 at the bow
        ---@return StationSection
        local function at(t)
            local w = l * (0.03 + 0.21 * t ^ 0.9)
            return { l * (t - 0.5), w, w * (0.34 + 0.12 * t) }
        end
        ---@type StationSection[]
        local plated = {}
        local count = max(3, min(9, floor(built * 8 + 0.5) + 1))
        for i = 0, count - 1 do plated[i + 1] = at(i / 8) end
        k:dress(k:solid(k.hull, wedge, plated), seed, 0, 14, 0.12)
        for i = count, 8 do
            local rib = at(i / 8)
            local y, w, d = rib[1], rib[2], rib[3] or rib[2]
            k:solid(k.trim, wedge, { { y - 0.012, w, d }, { y + 0.012, w, d }, { y + 0.012, w * 0.86, d * 0.8 }, { y - 0.012, w * 0.86, d * 0.8 } }, "closed")
        end
        if count <= 8 then
            local a, b = at((count - 1) / 8), at(1)
            for _, side in ipairs({ -1, 1 }) do
                k:strut(k.trim, { side * a[2] * 0.9, a[1], 0 }, { side * b[2] * 0.9, b[1], 0 }, 0.014, 4)
            end
            -- (the welders are where the plating ends)
            for i = 1, 4 do
                local x = (chance(seed + i) - 0.5) * 1.7 * a[2]
                k:light(k.cool, k:point(x, a[1] + 0.03, (chance(seed + i + 5) - 0.5) * (a[3] or a[2])), { 0.012, 0.012, 0.012 })
            end
        end
    end)
end

--- A slip: a plated deck along z with three berths in line, open above.
---@param k StationKit
---@param side number which end is open to space
---@param seed number
local function slip(k, side, seed)
    local w, h, l = 0.80, 0.55, 2.7
    k:within({ 0, -h, 0 }, 0, function()
        local deck = k:solid(k.hull, slab(0.10), { { -0.30, w * 0.7, l * 0.96 }, { -0.16, w, l }, { 0, w, l } })
        k:dress(deck, seed + 9, 0.5, 2.0, 0.3)
        for i = 2, 8, 2 do k:block(k.trim, deck[2][i], 0.5, 0.92, deck[2][i].w, 0.04, 0.05) end
        for i = 0, 11 do
            for _, cx in ipairs({ -w, w }) do k:light(k.warm, k:point(cx * 0.92, 0.01, l * (i / 5.5 - 1) * 0.95), { 0.03, 0.010, 0.05 }) end
        end
    end)
    k:body(slab(0.05), { { -h - 0.3, w, l }, { h * 0.4, w, l } })
    for _, cx in ipairs({ -w, w }) do
        k:strut(k.trim, { cx, h, -l }, { cx, h, l }, 0.05, 5)
        for g = 0, 3 do k:strut(k.trim, { cx, -h, l * (g / 1.5 - 1) }, { cx, h, l * (g / 1.5 - 1) }, 0.05, 4) end
        k:lamp(cx, h + 0.06, side * l, 0.03)
    end
    for berth = -1, 1 do
        local n = seed + berth * 1.9
        if chance(n) > 0.15 then
            local z = berth * 1.75
            k:within({ 0, -0.10, z }, side > 0 and pi or 0, function()
                hullOnSlip(k, 1.35 + 0.25 * chance(n + 2), 0.25 + chance(n + 4), n)
            end)
            -- A crane over the work
            z = z + (chance(n + 6) - 0.5) * 0.8
            k:strut(k.trim, { -w, h + 0.12, z }, { w, h + 0.12, z }, 0.05, 4)
            k:within({ (chance(n + 7) - 0.5) * 0.8, h + 0.12, z }, 0, function()
                k:solid(k.paint, slab(0.2), { { -0.10, 0.12, 0.10 }, { 0.10, 0.12, 0.10 } })
                k:strut(k.trim, { 0, 0, 0 }, { 0, -0.42, 0 }, 0.012, 4)
            end)
        end
    end
end

---@param k StationKit
---@param s number
local function buildShipyard(k, s)
    k:girder({ -10.2, 0, 0 }, { 10.2, 0, 0 }, 1.5, 14, 0.065)
    k:body(slab(0.1), { { -0.75, 10.2, 0.75 }, { 0.75, 10.2, 0.75 } })

    -- The slips: a comb of open cradles, a capital in most of them
    for i, x in ipairs({ -8.4, -5.9, -3.4, 3.4, 5.9, 8.4 }) do
        for j, side in ipairs({ -1, 1 }) do
            local n = i * 7.7 + j * 3.1 + s
            for _, up in ipairs({ -1, 1 }) do
                k:within({ x, up * 1.9, side * 3.9 }, 0, function() slip(k, side, n + up) end)
            end
            k:girder({ x, -2.0, side * 0.9 }, { x, 2.0, side * 0.9 }, 0.5, 6, 0.03)
        end
        k:girder({ x, 0, -4.0 }, { x, 0, 4.0 }, 0.6, 12, 0.035)
    end

    -- The yard's own works, between the two banks of slips
    k:module({ 0, 0.2, 0 }, { 1.7, 2.0, 2.4 }, 1 + s, 0.42)
    k:module({ 0, 3.2, 0.3 }, { 1.25, 1.1, 1.5 }, 2 + s, 0.55)
    k:module({ 0.2, 4.9, 0.6 }, { 0.8, 0.65, 0.9 }, 3 + s, 0.75)
    k:module({ -0.2, -2.9, 0 }, { 1.3, 1.2, 1.7 }, 4 + s, 0.3)
    k:module({ 0, 0.6, -2.9 }, { 1.2, 1.1, 0.7 }, 5 + s, 0.4)
    k:module({ 0, -0.4, 2.9 }, { 1.3, 1.0, 0.7 }, 6 + s, 0.4)
    k:mast(0.2, 5.5, 0.6, 2.8, 0.05)
    k:mast(-0.7, 4.2, -0.6, 1.7, 0.03)
    k:dish({ 0.9, 4.7, -0.5 }, 0.7, { { 1, 0, 0 }, { 0.5, 0.6, -0.62 }, { 0, 0.7, 0.7 } })
    for _, side in ipairs({ -1, 1 }) do
        k:cradle({ 0, side > 0 and -0.1 or 0.9, side * 3.6 }, { 0, 0, side }, 1.1, 100 + side + s)
        k:cradle({ 0, 3.2, side > 0 and 1.8 or -1.2 }, { 0, 0, side }, 0.55, 104 + side + s)
        k:cradle({ -0.2, -2.9, side * 1.7 }, { 0, 0, side }, 1.1, 108 + side + s)
    end
    k:within({ -0.2, -4.0, 0 }, DOWN, function()
        k:mast(0, 0, 0, 2.4, 0.05)
        k:tank({ 0, 1.0, 1.0 }, 0.5, 0.7, 30 + s)
        k:tank({ 0, 1.0, -1.0 }, 0.5, 0.7, 31 + s)
    end)
    for _, side in ipairs({ -1, 1 }) do
        k:dockHead(side * 10.3, side, 0.8, 50 + side + s)
        k:floodlights(side * 2.2, side * 9.4, 9, 0.75)
        k:within({ side * 7.2, 0, 0 }, 0, function() k:cargo({ -1.2, 0.95, -0.37 }, { 2, 4, 2 }, 60 + side + s) end)
    end

    for _, way in ipairs({ 1, -1 }) do
        for _, row in ipairs({ { 3.5, 6.2, 2.4, 6.2 }, { -2.2, -7.5, -2.6, -6.4 } }) do
            local normal = row[1] < 0 and { 0, -1, 0 } or nil
            for _, side in ipairs({ 1, -1 }) do
                k:gun({ side * 8.4, row[1], side * way * row[2] }, { side * 8.4, row[3], side * way * row[4] }, normal)
            end
        end
    end
end

---@param k StationKit
---@param s number
local function buildOutpost(k, s)
    k:girder({ -7.4, 0, 0 }, { 7.4, 0, 0 }, 1.2, 14, 0.05)
    k:body(slab(0.1), { { -0.6, 7.4, 0.6 }, { 0.6, 7.4, 0.6 } })
    k:girder({ -4.4, 0, -3.6 }, { -4.4, 0, 3.6 }, 0.8, 10, 0.035)
    k:body(slab(0.1), { { -0.4, 0.4, 3.6, -4.4 }, { 1.2, 0.4, 3.6, -4.4 } })
    k:girder({ 0, -6.4, 0 }, { 0, 7.0, 0 }, 0.9, 16, 0.04)

    k:module({ 0, 0.3, 0 }, { 1.5, 1.8, 1.4 }, 1 + s, 0.45)
    k:module({ 0.2, 2.9, 0.1 }, { 1.0, 0.85, 1.0 }, 2 + s, 0.65)
    k:module({ -1.6, -0.2, 0.3 }, { 0.7, 1.0, 1.0 }, 3 + s, 0.4)
    k:module({ 0.1, -2.4, 0 }, { 1.0, 0.9, 0.9 }, 4 + s, 0.35)
    if chance(s + 3) > 0.4 then k:module({ 1.7, 0.5, -0.4 }, { 0.6, 0.8, 0.8 }, 5 + s, 0.5) end
    for _, side in ipairs({ -1, 1 }) do k:bay({ 0, 0.4, side * 1.4 }, { 0, 0, side }, 1.1, 90 + side + s) end
    k:tank({ 4.4, 1.9, 0 }, 0.85, 0.8, 20 + s)
    k:tank({ 4.4, -1.9, 0 }, 0.85, 0.8, 21 + s)
    k:strut(k.trim, { 4.4, -3.4, 0 }, { 4.4, 3.4, 0 }, 0.10, 6)
    for _, side in ipairs({ -1, 1 }) do
        k:within({ -4.4, 0, 0 }, side > 0 and 0 or pi, function() k:cargo({ -0.31, 0.62, 1.0 }, { 4, 2, 2 }, 40 + side + s) end)
        for _, y in ipairs({ -5.4, 5.2 }) do
            k:panel({ side * 0.7, y - 0.8, 0 }, { side * 0.7, y + 0.8, 0 }, { side * 4.6, 0, 0 })
            k:strut(k.trim, { 0, y, 0 }, { side * 5.3, y, 0 }, 0.06)
        end
    end
    k:mast(0, 7.0, 0, 1.8, 0.04)
    k:turning({ 0.2, 4.35, 0.1 }, { 0, 1, 0 }, 0.5, function(radar)
        radar:strut(radar.trim, { 0, -0.6, 0 }, { 0, 0.1, 0 }, 0.09, 8)
        radar:dish({ 0, 0.3, 1.0 }, 0.75, { { 1, 0, 0 }, { 0, 0.35, 0.94 }, { 0, -0.94, 0.35 } })
        radar:strut(radar.trim, { 0, 0.05, 0 }, { 0, 0.2, 0.75 }, 0.06, 6)
    end)
    k:dockHead(7.4, 1, 0.75, 51 + s)
    k:dockHead(-7.4, -1, 0.75, 52 + s)
    k:floodlights(-6.8, 6.8, 9, 0.6)

    k:gun({ 6.3, 1.6, 0 }, { 6.3, 0.5, 0 })
    k:gun({ -2.2, -3.2, 2.8 }, { -0.7, -3.0, 0.7 }, { 0, -1, 0 })
    k:gun({ -6.3, 1.6, 0 }, { -6.3, 0.5, 0 })
    for _, side in ipairs({ 1, -1 }) do k:gun({ -4.4, 0.4, side * 4.5 }, { -4.4, 0, side * 3.5 }) end
    k:gun({ 2.2, -3.2, -2.8 }, { 0.7, -3.0, -0.7 }, { 0, -1, 0 })
    for _, side in ipairs({ 1, -1 }) do k:gun({ 2.7, 0.3, side * 2.0 }, { 2.7, 0, side * 0.5 }) end
end

-------------------------------------------------------------------------------

---@class (exact) StationFamily
---@field build fun(kit: StationKit, seed: number)
---@field look string
---@field scale number what brings it to the size of the others
---@field kit StationKitOptions|nil

---@type table<string, StationFamily>
local FAMILIES = {
    skyline  = { build = buildSkyline, look = "skyline", scale = 0.88 },
    vigil    = { build = buildVigil, look = "vigil", scale = 0.92,
                 kit = { window = { 0.022, 0.085 }, pitch = { 0.10, 0.24 }, accent = 0.10, cool = 0.04 } },
    lantern  = { build = buildLantern, look = "lantern", scale = 1.0, kit = { accent = 0.16, cool = 0.22 } },
    refinery = { build = buildRefinery, look = "refinery", scale = 0.88, kit = { cool = 0.22 } },
    shipyard = { build = buildShipyard, look = "shipyard", scale = 0.92, kit = { cool = 0.22 } },
    outpost  = { build = buildOutpost, look = "outpost", scale = 1.1 },
    curve    = { build = ObservatoryModel.build, look = "curve", scale = 1.0, kit = { accent = 0.12, cool = 0.10 } },
    hideout  = { build = buildOutpost, look = "hideout", scale = 1.1 },
}

--- What each kind of station looks like where nothing else is asked for
local FAMILY_OF = {
    tradeHub = "skyline", refinery = "refinery", shipyard = "shipyard",
    outpost = "outpost", miningOutpost = "outpost", hideout = "hideout",
    observatory = "curve",
}

--- The family a trade hub belongs to.
---@param refinesRemnant boolean whether it has a remnant line (RemnantOps.supplies)
---@param gates integer how many gates the system has
---@return string
function StationModels.hubFamily(refinesRemnant, gates)
    if refinesRemnant then return "lantern" end
    return gates >= VIGIL_GATES and "vigil" or "skyline"
end

---@class (exact) StationModel
---@field mesh Mesh what ships and shots run into, never drawn
---@field meshes MeshWithMaterial[]
---@field parts StationModelPart[]
---@field archetype string
---@field hardpoints StationTurretHardpoint[]
---@field ports StationModelPort[]
---@field berths StationModelBerth[]|nil where the ships of a garrison lie
---@field muzzle StationModelMuzzle|nil of its great gun

--- Generate a station. Pirate hideouts (`hideout`) and belt mining outposts
--- (`miningOutpost`) are built into carved asteroids (AsteroidBaseModels);
--- without a GPU to carve one, they stand on their own.
---@param seed GameSeed
---@param config { archetype?: string, family?: string, material?: MaterialInstance, paintColor?: number[]|Color }|nil
---@return StationModel
function StationModels.generate(seed, config)
    config = config or {}
    local rng = RNG.Create(seed or 1)
    local archetype = config.archetype
    if archetype == "garrison" then
        local garrison = GarrisonModels.FAMILIES[config.family or ""] or GarrisonModels.FAMILIES.ravelin
        local kit = StationKit.new({ cool = 0.10, accent = 0.05 })
        garrison.build(kit, floor(rng:getUniform() * 1000))
        local meshes, parts, core, hardpoints, ports, berths, muzzle = kit:finish(GarrisonModels.LOOK, garrison.scale, config.material)
        return { mesh = core, meshes = meshes, parts = parts, archetype = archetype, hardpoints = hardpoints, ports = ports, berths = berths,
            muzzle = muzzle }
    end
    if not archetype or not FAMILY_OF[archetype] then
        local pool = { "tradeHub", "refinery", "shipyard", "outpost", "miningOutpost" }
        archetype = pool[rng:getInt(1, #pool)]
    end

    if archetype == "hideout" or archetype == "miningOutpost" then
        local AsteroidBaseModels = require("Shared.Gen.Models.AsteroidBaseModels")
        ---@type boolean, AsteroidBaseModelResult|string
        local ok, result = pcall(AsteroidBaseModels.generate, seed, archetype, config)
        if ok and type(result) == "table" then return result end
    end

    local family = FAMILIES[config.family or ""] or FAMILIES[FAMILY_OF[archetype]]
    local kit = StationKit.new(family.kit)
    family.build(kit, floor(rng:getUniform() * 1000))
    local meshes, parts, core, hardpoints, ports = kit:finish(LOOKS[family.look], family.scale, config.material)
    return { mesh = core, meshes = meshes, parts = parts, archetype = archetype, hardpoints = hardpoints, ports = ports }
end

return StationModels
