local StationKit = require("Shared.Gen.Models.StationKit")

--- Garrisons: where a realm keeps its warships, behind guns. Three families:
---
---   ravelin      a star fort: a battery on each of its six points, and ships
---                moored in the notches between them. What most realms build
---   columbarium  a curved wall of lit niches with a warship in each, armoured
---                behind: the garrison of a realm's home system
---   culverin     one great gun, a Worldbreaker, with a harbour round it, and
---                beam batteries meant for capital ships
---
--- The batteries' footings are part of the station; the gun houses on them
--- (`gunHouse`) are turrets that turn and fire (Meridian:attachStationWeaponBattery).
--- The ships in the berths are put there by Modules/NPC/Garrisons.lua, and the
--- great gun is fired by Modules/NPC/Worldbreaker.lua. Each has docks for
--- guests on more than one side, so nobody has to go all the way round.
local GarrisonModels = {}

local sin, cos, pi, floor, abs = math.sin, math.cos, math.pi, math.floor, math.abs
local chance, ring, slab = StationKit.chance, StationKit.ring, StationKit.slab
local DOWN = StationKit.DOWN
local UP, UNDER = { 0, 1, 0 }, { 0, -1, 0 }
local HEAVY, SIEGE = "heavy", "capital-heavy"

---@type StationLook
GarrisonModels.LOOK = {
    finish = 2, hullTex = "01", trimTex = "03", paint = { 0.52, 0.05, 0.06, 1 }, warm = { 1.00, 0.74, 0.42 },
    accent = { 1.00, 0.42, 0.22 }, beacon = { 1.00, 0.22, 0.14 },
}

--- A stepped tower with a parapet at each step, standing on y = 0.
---@param k StationKit
---@param x number
---@param z number
---@param w number half its width
---@param h number
---@param seed number
---@param sides integer|nil a round one's (square if left out)
local function keep(k, x, z, w, h, seed, sides)
    k:within({ x, 0, z }, 0, function()
        local shape = sides and ring(sides) or slab(0.3)
        local faces = k:solid(k.hull, shape, { { -0.1, w * 1.15 }, { h * 0.10, w * 1.1 }, { h * 0.13, w }, { h * 0.52, w * 0.94 },
            { h * 0.55, w * 1.08 }, { h * 0.62, w * 1.08 }, { h * 0.65, w * 0.80 }, { h * 0.86, w * 0.74 }, { h * 0.88, w * 0.86 },
            { h * 0.95, w * 0.84 }, { h, w * 0.6 } })
        k:dress({ faces[3], faces[7] }, seed, 0.34, 2.2, 0.26)
        k:dress({ faces[5], faces[9] }, seed + 5, 0.8, 1, 0.15)
        k:solid(k.paint, shape, { { h * 0.67, w * 0.815 }, { h * 0.73, w * 0.80 } }, "open")
        k:body(shape, { { -0.1, w * 1.1 }, { h, w * 0.7 } })
        for _, p in ipairs(shape) do
            k:strut(k.trim, { p[1] * w * 1.04, h * 0.12, p[2] * w * 1.04 }, { p[1] * w * 0.98, h * 0.54, p[2] * w * 0.98 }, 0.05 * w, 5)
        end
        k:mast(w * 0.2, h, 0, h * 0.42, 0.035)
        k:mast(-w * 0.3, h * 0.98, w * 0.2, h * 0.24, 0.025)
    end)
end

-------------------------------------------------------------------------------
-- Ravelin

local POINTS = 6
-- Half a point's outline: how far round from its tip, and how far out
local POINT = { { -0.30, 5.3 }, { -0.235, 7.5 }, { 0, 10.3 }, { 0.235, 7.5 }, { 0.30, 5.3 } }

--- One of the six points, its tip along `a`.
---@param k StationKit
---@param a number
---@param i integer
---@param s number
local function bastion(k, a, i, s)
    local out = { cos(a), 0, sin(a) }
    k:within({ 0, 0, 0 }, -a, function()
        k:body({ { 4, -2 }, { 7.4, -1.8 }, { 10.2, 0 }, { 7.4, 1.8 }, { 4, 2 } }, { { -1.1, 1 }, { 0.9, 1 } })
    end)
    k:battery({ cos(a) * 7.75, 1.35, sin(a) * 7.75 }, UP, out, 0.98, 3, HEAVY)
    if i % 2 == 0 then k:battery({ cos(a) * 7.2, -1.55, sin(a) * 7.2 }, UNDER, out, 0.72, 2, HEAVY) end
    local q = ((i + floor(s)) % 2 == 0) and 0.215 or -0.215
    k:quickGun({ cos(a + q) * 6.5, 1.0, sin(a + q) * 6.5 }, UP, { cos(a + q * 3), 0, sin(a + q * 3) }, 0.62)
end

--- The notch between two points, in a frame with z out along its middle: a
--- pair of docks, or piers with the ships between them in two tiers.
---@param k StationKit
---@param i integer
---@param s number
local function notch(k, i, s)
    if i % 2 == 0 then
        k:bay({ -1.05, 0, 5.0 }, { 0, 0, 1 }, 1.15, 90 + i + s)
        k:cradle({ 1.05, 0, 5.0 }, { 0, 0, 1 }, 1.15, 96 + i + s)
        return
    end
    for j, x in ipairs({ -1.15, 0, 1.15 }) do
        for _, side in ipairs({ -0.55, 0.55 }) do k:strut(k.trim, { x + side, 0, 5.0 }, { x + side, 0, 7.7 }, 0.06, 6) end
        for q = 0, 5 do k:light(k.warm, k:point(x + 0.55, 0.075, 5.3 + q * 0.46), { 0.02, 0.008, 0.05 }) end
        k:lamp(x + 0.55, 0, 7.76, 0.035)
        k:berth({ x, 0.42, 6.75 }, { 0, 0, 1 }, UP, (i + j) % 3 == 0 and "warship" or "capital")
        k:berth({ x, -0.42, 6.6 }, { 0, 0, 1 }, UP, (i + j) % 2 == 0 and "warship" or "escort")
    end
end

---@param k StationKit
---@param s number
local function buildRavelin(k, s)
    ---@type number[][]
    local star = {}
    for i = 0, POINTS - 1 do
        local a = i / POINTS * 2 * pi
        for _, p in ipairs(POINT) do star[#star + 1] = { cos(a + p[1]) * p[2], sin(a + p[1]) * p[2] } end
    end
    local faces = k:solid(k.hull, star, { { -1.25, 0.84 }, { -0.85, 0.985 }, { -0.78, 1.0 }, { 0.62, 1.0 }, { 0.70, 0.985 }, { 0.95, 0.93 } })
    k:body(ring(12), { { -1.2, 5.6 }, { 0.9, 5.6 } })
    k:dress({ faces[1], faces[5] }, s + 3, 0.10, 1.4, 0.4)
    for i, face in ipairs(faces[3]) do
        local m = (i - 1) % 5
        k:block(k.trim, face, 0.5, 0.95, face.w * 0.99, 0.10, 0.10)
        k:block(k.trim, face, 0.5, 0.05, face.w * 0.99, 0.10, 0.10)
        if m == 4 then
            -- The curtain between two points
            k:windows(face, i + s, 0.55)
        elseif m == 1 or m == 2 then
            k:clutter(face, i + s, 1.0, 0.5)
            k:windows(face, i + s, 0.12)
            k:block(k.paint, face, 0.5, 0.80, face.w * 0.96, 0.22, 0.10)
            for q = 1, 5 do k:block(k.hull, face, q / 6, 0.45, 0.16, face.h * 0.8, 0.14, 0.8) end
        else
            k:windows(face, i + s, 0.4)
            k:clutter(face, i + s, 1.5, 0.3)
        end
    end
    for i = 0, POINTS - 1 do
        local a = i / POINTS * 2 * pi
        bastion(k, a, i, s)
        local c = a + pi / POINTS
        k:within({ 0, 0, 0 }, { { sin(c), 0, -cos(c) }, { 0, 1, 0 }, { cos(c), 0, sin(c) } }, function() notch(k, i, s) end)
    end
    -- The inner ward: two rings of works, then the keep
    k:within({ 0, 0.95, 0 }, 0, function()
        local ward = k:solid(k.hull, ring(6), { { -0.1, 4.4 }, { 0.75, 4.3 }, { 0.85, 4.1 } })
        k:dress({ ward[1] }, s + 30, 0.5, 1.6, 0.35)
        k:body(ring(6), { { -0.1, 4.4 }, { 0.85, 4.1 } })
        local inner = k:solid(k.hull, ring(12), { { 0.8, 2.9 }, { 1.7, 2.75 }, { 1.8, 2.6 } })
        k:dress({ inner[1] }, s + 31, 0.45, 1.8, 0.3)
        k:body(ring(8), { { 0.8, 2.9 }, { 1.8, 2.6 } })
        k:within({ 0, 1.75, 0 }, 0, function() keep(k, 0, 0, 1.35, 4.0 + 0.6 * chance(s + 1), s + 33, 6) end)
        for i = 0, 5 do
            local a = (i + 0.5) / 6 * 2 * pi
            k:within({ cos(a) * 3.35, 0.85, sin(a) * 3.35 }, -a, function()
                k:solid(k.hull, slab(0.2), { { -0.1, 0.42, 0.5 }, { 0.6 + 0.7 * chance(i + s), 0.38, 0.44 } })
            end)
        end
    end)
    k:within({ 0, -1.25, 0 }, DOWN, function()
        local keel = k:solid(k.hull, ring(6), { { -0.1, 4.0 }, { 0.8, 3.4 }, { 1.6, 2.2 }, { 2.5, 1.9 }, { 3.4, 0.9 } })
        k:dress(keel, s + 40, 0.22, 1.3, 0.4)
        k:body(ring(6), { { -0.1, 4 }, { 3.4, 0.9 } })
        k:mast(0, 3.3, 0, 2.4, 0.05)
    end)
end

-------------------------------------------------------------------------------
-- Columbarium

local COLUMNS, SHELVES, SHELF = 9, 5, 2.12
local WALL, SPAN = 8.6, 2.75 -- how far out the wall is, and how far round it goes

--- A place on the wall, `a` round from its middle and `r` out.
---@param a number
---@param r number
---@param y number|nil
---@return number[]
local function onWall(a, r, y) return { sin(a) * r, y or 0, -cos(a) * r + 3.6 } end

--- The wall's own frame there: x along it, z in to where the ships look.
---@param a number
---@return number[][]
local function wallFrame(a) return { { cos(a), 0, sin(a) }, { 0, 1, 0 }, { -sin(a), 0, cos(a) } } end

--- One column of niches, `w` wide, in its own frame.
---@param k StationKit
---@param c integer
---@param w number
---@param s number
local function niches(k, c, w, s)
    -- The armour behind, thick and plain
    local plate = { { -1, 0.4 }, { -1, -0.6 }, { -0.8, -1 }, { 0.8, -1 }, { 1, -0.6 }, { 1, 0.4 } }
    local half = w * 0.55
    for r = 0, SHELVES - 1 do
        local y = (r - (SHELVES - 1) / 2) * SHELF
        local faces = k:solid(k.hull, plate, { { y - SHELF * 0.47, half * 0.93, 0.55, 0, -1.15 }, { y - SHELF * 0.36, half, 0.75, 0, -1.15 },
            { y + SHELF * 0.36, half, 0.75, 0, -1.15 }, { y + SHELF * 0.47, half * 0.93, 0.55, 0, -1.15 } })
        local face = faces[2][3]
        k:clutter(face, c * 7 + r + s, 1.6, 0.45, 0.07)
        if r == 0 or r == 2 then k:block(k.paint, face, 0.5, 0.80, face.w * 0.98, 0.24, 0.03) end
    end
    k:body(slab(0.1), { { -5.6, w / 2, 0.7, 0, -1.1 }, { 5.6, w / 2, 0.7, 0, -1.1 } })
    -- The shelves, lit along the lip, and a ship asleep on each
    for r = 0, SHELVES do
        local y = (r - SHELVES / 2) * SHELF
        local shelf = k:solid(k.hull, slab(0.05), { { y - 0.13, w / 2, 0.95, 0, 0.15 }, { y + 0.05, w / 2, 0.95, 0, 0.15 } })
        k:body(slab(0.05), { { y - 0.13, w / 2, 0.95, 0, 0.15 }, { y + 0.05, w / 2, 0.95, 0, 0.15 } })
        k:block(k.trim, shelf[1][4], 0.5, 0.5, w * 0.96, 0.07, 0.05)
        for q = 1, 5 do k:light(k.warm, k:point((q / 6 - 0.5) * w, y - 0.15, 0.75), { 0.10, 0.010, 0.02 }) end
        if r < SHELVES then
            k:quad(k.trim, k:point(-w / 2, y, -0.75), k:point(w / 2, y, -0.75), k:point(w / 2, y + SHELF, -0.75),
                k:point(-w / 2, y + SHELF, -0.75), k:direction({ 0, 0, 1 }))
            k:light(k.accent, k:point(0, y + 0.10, -0.70), { w * 0.36, 0.012, 0.012 })
            -- (what lies there shows dark against these)
            for q = 1, 4 do k:light(k.warm, k:point(0, y + 0.22 + q * 0.27, -0.72), { w * 0.40, 0.028, 0.012 }) end
            local n = chance(c * 3.1 + r * 7.7 + s)
            if n > 0.12 then
                local class = n > 0.62 and "capital" or n > 0.34 and "warship" or "escort"
                -- (two of the smaller ones side by side)
                for _, x in ipairs(class == "capital" and { 0 } or { -0.24, 0.24 }) do
                    -- (they all look at the keep: they leave over the top of it, or under, clear of its bridges)
                    k:berth({ x * w, y + 0.74, 0.36 }, { 0, 0, 1 }, UP, class, { 0, r > SHELVES / 2 and 1 or -1, 0.35 }, 4)
                end
            end
        end
    end
end

-- How far its batteries lean out, to one up
local LEAN = 0.8

---@param k StationKit
---@param s number
local function buildColumbarium(k, s)
    for c = 0, COLUMNS do
        -- The buttresses, tall ones at the ends (between the guns they would be in the way)
        local a = (c / COLUMNS - 0.5) * SPAN
        local top = c % COLUMNS == 0 and 8.0 or 6.2
        k:within(onWall(a, WALL + 0.55), wallFrame(a), function()
            local faces = k:solid(k.hull, slab(0.25), { { -top * 0.92, 0.12, 0.5 }, { -5.6, 0.24, 1.35 }, { 5.6, 0.24, 1.35 },
                { top * 0.9, 0.2, 0.75, 0, -0.3 }, { top, 0.1, 0.3, 0, -0.45 } })
            k:body(slab(0.25), { { -top * 0.92, 0.2, 0.9 }, { top * 0.92, 0.2, 0.9 } })
            k:dress({ faces[2] }, c + s, 0.10, 1.3, 0.35)
            for y = -5, 5 do k:light(k.warm, k:point(0, y * 1.04, 1.36), { 0.03, 0.16, 0.012 }) end
            k:lamp(0, top + 0.05, -0.45, 0.05)
            k:lamp(0, -top * 0.93, 0, 0.05)
        end)
    end
    for c = 0, COLUMNS - 1 do
        local a = ((c + 0.5) / COLUMNS - 0.5) * SPAN
        k:within(onWall(a, WALL), wallFrame(a), function() niches(k, c, 2 * WALL * sin(SPAN / COLUMNS / 2), s) end)
    end
    -- Guns along the crest and the foot, looking out over the armour, and in
    -- the middle of its back
    for i, u in ipairs({ -0.40, -0.2, 0, 0.2, 0.40 }) do
        local a = u * SPAN
        local out = { sin(a), 0, -cos(a) }
        k:within(onWall(a, WALL + 0.95, 5.2), 0, function()
            k:solid(k.hull, ring(12), { { -0.2, 0.95 }, { 0.5, 0.84 }, { 1.0, 0.84 } })
            k:body(ring(8), { { -0.2, 0.9 }, { 1.0, 0.84 } })
        end)
        -- (leaning out, to see down past the armour; the end ones stand up
        -- straight, and look in through the mouth as well)
        local lean = abs(u) < 0.3 and LEAN or 0
        k:battery(onWall(a, WALL + 1.05, 6.5), { out[1] * lean, 1, out[3] * lean }, out, 1.0, 3, HEAVY)
        if i % 2 == 1 then k:battery(onWall(a, WALL + 1.05, -5.66), { out[1] * lean, -1, out[3] * lean }, out, 0.85, 2, HEAVY) end
    end
    for _, u in ipairs({ -0.3, -0.1, 0.1, 0.3 }) do
        local a = u * SPAN
        k:quickGun(onWall(a, WALL + 2.0, u * u > 0.05 and 2.2 or -2.2), { sin(a), 0, -cos(a) }, UP, 0.8)
    end
    -- The keep stands where they all face, on its bridges
    k:within({ 0, -2.6, 3.4 }, 0, function()
        keep(k, 0, 0, 1.15, 7.0 + 0.8 * chance(s + 2), s + 50, 8)
        k:within({ 0, 0, 0 }, DOWN, function()
            local foot = k:solid(k.hull, ring(8), { { -0.1, 1.3 }, { 0.7, 1.1 }, { 2.2, 0.5 }, { 3.4, 0.12 } })
            k:dress(foot, s + 51, 0.3, 2, 0.3)
            k:body(ring(8), { { -0.1, 1.3 }, { 3.4, 0.3 } })
        end)
    end)
    k:bay({ 0, 0.4, 4.4 }, { 0, 0, 1 }, 1.2, 90 + s)
    k:cradle({ 0, -1.7, 4.5 }, { 0, 0, 1 }, 1.2, 95 + s)
    k:girder({ 0, 0, 2.4 }, { 0, 0, -3.9 }, 0.55, 12, 0.03)
    k:body(slab(0.1), { { -0.28, 0.28, 3.2, 0, -0.8 }, { 0.28, 0.28, 3.2, 0, -0.8 } })
    for _, side in ipairs({ -1, 1 }) do
        k:girder({ side * 0.9, 0, 3.4 }, { side * 6.6, 0, 1.6 }, 0.42, 12, 0.025)
        k:quickGun({ side * 0.5, 4.75, 3.4 }, UP, { side, 0, 0.5 }, 0.5)
    end
    k:floodlights(-1, 1, 3, 0.3)
    -- Guests are taken in through the armour too: at the middle of its back,
    -- and near each end
    k:bay(onWall(0, WALL + 1.75, 0), { 0, 0, -1 }, 1.3, 97 + s)
    for _, u in ipairs({ -0.39, 0.39 }) do
        local a = u * SPAN
        k:cradle(onWall(a, WALL + 1.75, 0), { sin(a), 0, -cos(a) }, 1.2, 98 + s + u)
    end
end

-------------------------------------------------------------------------------
-- Culverin

-- The gun's own frame, y along its barrel
local ALONG_BARREL = { { 0, 0, 1 }, { 1, 0, 0 }, { 0, 1, 0 } }

--- The great gun: its breech, with the hangars in its flanks, and the barrel.
---@param k StationKit
---@param s number
local function greatGun(k, s)
    local faces = k:solid(k.hull, slab(0.36), { { -10.0, 1.5 }, { -9.6, 2.3 }, { -8.2, 2.7 }, { -7.9, 3.0 }, { -3.6, 3.0 }, { -3.3, 2.7 },
        { -2.0, 2.4 }, { -0.6, 1.7 } })
    k:body(slab(0.36), { { -10, 2.2 }, { -7.9, 3.0 }, { -3.4, 3.0 }, { -0.6, 1.7 } })
    k:dress({ faces[2], faces[6] }, s + 1, 0.2, 1.3, 0.4)
    for i, face in ipairs(faces[4]) do
        if i % 4 == 0 then
            k:windows(face, s + i, 0.4)
            k:clutter(face, s + i, 1.1, 0.5)
            for q = 1, 5 do k:block(k.hull, face, 0.5, q / 6, face.w * 0.96, 0.22, 0.16, 0.9) end
        elseif i % 2 == 0 then
            ---@type StationUVRect[]
            local mouths = {}
            for b = 1, 3 do mouths[b] = StationKit.hangarBounds(face, 0.5, (b - 0.5) / 3, 1.7, 0.6) end
            k:windows(face, s + i, 0.5, mouths)
            k:clutter(face, s + i, 0.8, 0.4, nil, mouths)
            for b = 1, 3 do k:hangar(face, 0.5, (b - 0.5) / 3, 1.7, 0.6) end
        else
            k:clutter(face, s + i, 1.4, 0.5)
            k:block(k.paint, face, 0.5, 0.9, face.w * 0.96, 0.3, 0.03)
        end
    end
    -- Four rails round a bore that glows, in a cage of rings
    for i = 0, 3 do
        local a = pi / 4 + i * pi / 2
        local x, z = cos(a) * 0.92, sin(a) * 0.92
        local rail = k:solid(k.hull, slab(0.3), { { -1.0, 0.42, 0.42, x, z }, { 4.5, 0.38, 0.38, x, z },
            { 10.8, 0.30, 0.30, x * 0.86, z * 0.86 }, { 11.4, 0.18, 0.18, x * 0.84, z * 0.84 } })
        k:clutter(rail[1][2], s + i, 1.8, 0.3, 0.06)
        k:clutter(rail[2][4], s + i, 1.8, 0.3, 0.06)
    end
    k:strut(k.trim, { 0, -1, 0 }, { 0, 10.9, 0 }, 0.36, 12)
    for r = 0, 13 do
        local y = 0.3 + r * 0.78
        local big = r % 4 == 0
        local w, h = (1.52 - r * 0.022) * (big and 1.12 or 1), big and 0.2 or 0.07
        k:solid(big and k.hull or k.trim, ring(8), { { y - h, w }, { y + h, w }, { y + h, w * 0.80 }, { y - h, w * 0.80 } }, "closed")
        if not big then
            for i = 0, 3 do
                local a = i * pi / 2
                k:light(k.accent, k:point(cos(a) * 0.42, y + 0.38, sin(a) * 0.42), { 0.06, 0.2, 0.06 })
            end
        end
    end
    k:body(ring(8), { { -1, 1.5 }, { 11.2, 1.2 } })
    k:solid(k.hull, ring(8), { { 10.6, 1.45 }, { 11.3, 1.5 }, { 11.5, 1.35 }, { 11.5, 1.0 }, { 10.6, 1.05 } }, "closed")
    k:solid(k.paint, ring(8), { { 10.8, 1.50 }, { 11.15, 1.515 } }, "open")
    k.muzzle = { place = k:point(0, 11.3, 0), out = k:direction({ 0, 1, 0 }), bore = 0.62 }
    -- The engines that turn it
    for i = 0, 5 do
        local a = i / 6 * 2 * pi + pi / 6
        local x, z = cos(a), sin(a)
        k:strut(k.warm, { x, -10.02, z }, { x, -10.2, z }, 0.32, 12)
        k:strut(k.trim, { x, -9.6, z }, { x, -10.35, z }, 0.40, 12)
    end
end

--- A quay beside the barrel, with ships side by side along it.
---@param k StationKit
---@param side integer 1 or -1
---@param s number
local function quay(k, side, s)
    k:within({ 0, -0.6, side * 4.7 }, ALONG_BARREL, function()
        local deck = k:solid(k.hull, slab(0.2), { { -7.6, 0.4, 0.24 }, { -7.2, 0.72, 0.34 }, { 6.6, 0.72, 0.34 }, { 7.3, 0.3, 0.2 } })
        k:dress({ deck[2] }, s + side + 20, 0.3, 1.4, 0.35)
        k:body(slab(0.2), { { -7.6, 0.7, 0.34 }, { 7.3, 0.6, 0.3 } })
        for i = 0, 22 do k:light(k.warm, k:point(side * 0.6, -6.8 + i * 0.6, 0.35), { 0.05, 0.08, 0.01 }) end
    end)
    for _, x in ipairs({ -6.6, -4.4 }) do k:girder({ x, -0.4, side * 2.7 }, { x, -0.6, side * 4.4 }, 0.6, 4, 0.04) end
    k:girder({ 1.6, 0.2, side * 1.4 }, { 1.6, -0.5, side * 4.2 }, 0.5, 6, 0.035)
    local out = { 0, 0, side }
    for i = 0, 8 do
        local x = -6.2 + i * 1.5
        -- (the middle of each quay is kept for guests)
        if i == 4 then
            k:bay({ x, -0.6, side * 5.3 }, out, 1.0, 90 + s)
        elseif i == 5 then
            k:cradle({ x, -0.6, side * 5.3 }, out, 1.0, 92 + s)
        else
            if chance(i * 3.3 + side + s) > 0.1 then
                k:berth({ x, -0.55, side * 6.35 }, out, UP, i % 4 == 1 and "capital" or i % 2 == 0 and "warship" or "escort")
            end
        end
        if i < 3 or i > 5 then
            k:strut(k.trim, { x + 0.7, -0.6, side * 5.2 }, { x + 0.7, -0.6, side * 7.3 }, 0.055, 6)
            k:lamp(x + 0.7, -0.6, side * 7.35, 0.035)
        end
    end
    -- (the great gun is what it has for capitals, and one beam battery to a side)
    k:battery({ -6.3, 0.25, side * 4.7 }, UP, { 0.3, 0, side }, 0.86, 3, HEAVY)
    k:battery({ 5.2, 0.2, side * 4.7 }, UP, { 0.8, 0, side }, 0.86, 3, SIEGE)
    k:battery({ -6.3, -1.35, side * 4.7 }, UNDER, out, 0.7, 2, HEAVY)
    k:battery({ 5.2, -1.3, side * 4.7 }, UNDER, { 0.8, 0, side }, 0.7, 2, HEAVY)
    for _, x in ipairs({ -3.0, 0, 2.6 }) do k:quickGun({ x, -0.1, side * 4.7 }, UP, out, 0.7) end
end

---@param k StationKit
---@param s number
local function buildCulverin(k, s)
    k:within({ 0, 0.6, 0 }, ALONG_BARREL, function() greatGun(k, s) end)
    for _, side in ipairs({ -1, 1 }) do quay(k, side, s) end
    k:within({ -5.9, 3.5, 0 }, 0, function()
        keep(k, 0, 0, 1.2, 3.6 + 0.6 * chance(s + 3), s + 60)
        keep(k, -2.2, 0.2, 0.75, 2.1, s + 61)
        k:module({ 1.9, 0.35, 0 }, { 0.9, 0.5, 1.4 }, s + 62, 0.6)
    end)
    k:within({ -5.9, -2.3, 0 }, DOWN, function()
        local keel = k:solid(k.hull, slab(0.3), { { -0.1, 2.2, 1.6 }, { 0.9, 1.9, 1.3 }, { 2.2, 0.9, 0.7 } })
        k:dress(keel, s + 63, 0.25, 1.5, 0.35)
        k:body(slab(0.3), { { -0.1, 2.2, 1.6 }, { 2.2, 0.9, 0.7 } })
        k:mast(0, 2.1, 0, 2.0, 0.04)
    end)
end

-------------------------------------------------------------------------------

---@class (exact) GarrisonFamily
---@field build fun(kit: StationKit, seed: number)
---@field scale number
---@field faces number how far round (radians) the station turns for its armour or its gun to look along -z

---@type table<string, GarrisonFamily>
GarrisonModels.FAMILIES = {
    ravelin     = { build = buildRavelin, scale = 0.92, faces = 0 },
    columbarium = { build = buildColumbarium, scale = 0.98, faces = 0 },
    culverin    = { build = buildCulverin, scale = 0.90, faces = pi / 2 },
}

---@type table<integer, MeshWithMaterial[]>
local houses = {}

-- A gun house from above, its face at the front (-z)
local HOUSE = { { -0.62, 0.85 }, { -0.86, 0.35 }, { -0.80, -0.45 }, { -0.50, -0.80 }, { 0.50, -0.80 }, { 0.80, -0.45 }, { 0.86, 0.35 },
    { 0.62, 0.85 } }

--- The gun house of a battery, which turns and tips about its middle; it looks
--- along -z and is about 2 across, to be scaled by the hardpoint's `house`.
--- Its underside is round, so that it stays seated in its drum as it tips.
---@param barrels integer
---@return MeshWithMaterial[]
function GarrisonModels.gunHouse(barrels)
    if houses[barrels] then return houses[barrels] end
    local k = StationKit.new({ cool = 0.10, accent = 0.05 })
    k:solid(k.trim, ring(16), { { -0.76, 0.18 }, { -0.66, 0.42 }, { -0.50, 0.60 }, { -0.30, 0.74 }, { -0.12, 0.78 } })
    local faces = k:solid(k.hull, HOUSE, { { -0.24, 0.94 }, { -0.16, 1 }, { 0.12, 0.94, 0.90 }, { 0.36, 0.72, 0.62, 0, 0.10 } })
    for i, u in ipairs({ 1, 2, 7, 8 }) do k:clutter(faces[2][u], 40 + i, 16, 0.16, 0.04) end
    k:solid(k.paint, HOUSE, { { -0.10, 1.004, 1.0 }, { 0.02, 0.985, 0.965 } }, "open")
    k:solid(k.trim, slab(0.3), { { 0.34, 0.16, 0.13, 0.3, 0.3 }, { 0.5, 0.13, 0.1, 0.3, 0.3 } })
    k:light(k.accent, { 0.3, 0.44, 0.19 }, { 0.07, 0.02, 0.006 })
    local apart = barrels == 3 and 0.40 or 0.56
    for b = 1, barrels do
        local x = (b - (barrels + 1) / 2) * apart
        ---@param z number
        ---@return number[]
        local function at(z) return { x, 0.05, -0.55 - z } end
        k:strut(k.hull, at(-0.1), at(0.55), 0.165, 10)
        k:strut(k.trim, at(0.5), at(2.5), 0.078, 10)
        k:strut(k.hull, at(0.62), at(1.15), 0.115, 10)
        k:strut(k.trim, at(2.32), at(2.6), 0.118, 10)
        for r = 1, 3 do k:strut(k.accent, at(1.25 + r * 0.17), at(1.28 + r * 0.17), 0.084, 10) end
    end
    local meshes = k:finish(GarrisonModels.LOOK, 1)
    houses[barrels] = meshes
    return meshes
end

return GarrisonModels
