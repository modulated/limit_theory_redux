local DrawEx = require("UI.DrawEx")

--- Icons for the places in a system, drawn with lines, rings and dots so
--- they stay sharp at any size: the same set on the system map and over the
--- game world, so a thing looks the same in both.
---
---     star       a disc with eight rays
---     planet     a disc crossed by a tilted ring
---     moon       a small disc in a thin orbit ring
---     station    a diamond hub with a solar panel either side
---     gate       a ring with four teeth pointing in
---     belt       three rocks on a curve
---     asteroid   an irregular rock with a facet
---     ship       a chevron
---     anomaly    a spiral
---     gas        a cloud of three rings
---     radiation  three blades round a core, in a ring
---     salvage    a broken frame with debris
---     cache      a box with a lid
---     signal     a broken ring round a dot: something not yet known
---
---     PoiIcons.draw(PoiIcons.kindOf(entity), x, y, 9)
---@class PoiIcons
local PoiIcons = {}

--- The colour of each kind, { r, g, b }: what an icon is drawn in unless
--- the caller has a better one (a planet's own colour, a faction's)
PoiIcons.COLORS = {
    star = { 1.00, 0.86, 0.36 },
    planet = { 0.45, 0.72, 1.00 },
    moon = { 0.76, 0.79, 0.84 },
    station = { 1.00, 0.66, 0.30 },
    gate = { 0.35, 0.90, 1.00 },
    belt = { 0.85, 0.72, 0.48 },
    asteroid = { 0.85, 0.72, 0.55 },
    ship = { 0.89, 0.91, 0.93 },
    anomaly = { 0.68, 0.50, 1.00 },
    gas = { 0.45, 0.95, 0.75 },
    radiation = { 1.00, 0.85, 0.30 },
    salvage = { 0.25, 0.90, 0.84 },
    cache = { 0.35, 1.00, 0.92 },
    signal = { 0.85, 0.75, 0.45 },
}

--- The kinds by an entity's type (its name, e.g. "PlanetEntity(12)"); first
--- match wins, so the longer names come first
local BY_TYPE = {
    { "AsteroidBeltEntity", "belt" },
    { "AsteroidRingEntity", "belt" },
    { "AsteroidEntity", "asteroid" },
    { "StarEntity", "star" },
    { "PlanetEntity", "planet" },
    { "MoonEntity", "moon" },
    { "SpaceStationEntity", "station" },
    { "JumpGateEntity", "gate" },
    { "SpaceshipEntity", "ship" },
}

--- The icon for an entity, by its type; nil when it has none.
---@param entity Entity|nil
---@return string|nil
function PoiIcons.kindOf(entity)
    local name = entity and tostring(entity) or ""
    for _, t in ipairs(BY_TYPE) do
        if name:find(t[1], 1, true) then return t[2] end
    end
    return nil
end

--- The icon for an exploration or sensor entry (the system map's extras,
--- the overview's rows): what its flags say it is, else its entity's type.
---@param e table
---@return string|nil
function PoiIcons.kindOfEntry(e)
    if e.anomaly then return "anomaly" end
    local zoneKind = e.zoneKind or (type(e.resourceZone) == "table" and e.resourceZone.kind) or nil
    if e.resourceZone or zoneKind then return zoneKind == "gas" and "gas" or "radiation" end
    if e.salvageCache or e.lootCanister then return "cache" end
    if e.salvage or e.salvageSite or e.salvageHulk then return "salvage" end
    if e.signature then return "signal" end
    return PoiIcons.kindOf(e.entity)
end

--- A crisp filled disc (DrawEx.Circle is a soft glow): a fan of triangles
local function disc(x, y, r, c)
    local n = math.max(10, math.min(28, math.floor(r * 2.5)))
    local px, py = x + r, y
    for i = 1, n do
        local ang = i / n * math.pi * 2
        local nx, ny = x + math.cos(ang) * r, y + math.sin(ang) * r
        DrawEx.SimpleTri(x, y, px, py, nx, ny, c)
        px, py = nx, ny
    end
end

local function col(rgb, a)
    return Color(rgb[1], rgb[2], rgb[3], a)
end

local function ringColor(rgb, a)
    return { r = rgb[1], g = rgb[2], b = rgb[3], a = a }
end

--- A closed outline through points { x, y, x, y, ... } relative to (x, y)
local function poly(x, y, pts, color, w)
    local n = #pts / 2
    for i = 1, n do
        local j = i % n + 1
        DrawEx.SimpleLine(x + pts[2 * i - 1], y + pts[2 * i], x + pts[2 * j - 1], y + pts[2 * j], color, w)
    end
end

local DRAW = {}

function DRAW.star(x, y, r, rgb, a, w)
    local c = col(rgb, a)
    disc(x, y, r * 0.38, c)
    for i = 0, 7 do
        local ang = i * math.pi / 4
        local long = i % 2 == 0
        local r0, r1 = r * 0.56, long and r or r * 0.8
        DrawEx.SimpleLine(x + math.cos(ang) * r0, y + math.sin(ang) * r0,
            x + math.cos(ang) * r1, y + math.sin(ang) * r1, c, w)
    end
end

function DRAW.planet(x, y, r, rgb, a, w)
    disc(x, y, r * 0.5, col(rgb, a))
    -- The ring: dark under the line where it crosses the disc, so it reads
    DrawEx.SimpleLine(x - r, y + r * 0.42, x + r, y - r * 0.42, Color(0, 0, 0, 0.7 * a), w + 2)
    DrawEx.SimpleLine(x - r, y + r * 0.42, x + r, y - r * 0.42, col(rgb, a), w)
end

function DRAW.moon(x, y, r, rgb, a, w)
    DrawEx.Ring(x, y, r * 0.9, ringColor(rgb, 0.45 * a), false)
    disc(x, y, r * 0.42, col(rgb, a))
    disc(x + r * 0.64, y - r * 0.64, math.max(1, w * 0.9), col(rgb, a))
end

function DRAW.station(x, y, r, rgb, a, w)
    local c = col(rgb, a)
    local h = r * 0.48
    poly(x, y, { 0, -h, h, 0, 0, h, -h, 0 }, c, w)
    disc(x, y, math.max(1, w * 0.8), c)
    -- A boom out to a panel on either side
    for _, s in ipairs({ -1, 1 }) do
        DrawEx.SimpleLine(x + s * h, y, x + s * r * 0.66, y, c, w)
        local px = x + s * r * 0.66
        poly(px + s * r * 0.17, y, { -r * 0.17, -r * 0.42, r * 0.17, -r * 0.42, r * 0.17, r * 0.42, -r * 0.17, r * 0.42 },
            c, math.max(1, w * 0.8))
    end
end

function DRAW.gate(x, y, r, rgb, a, w)
    local c = col(rgb, a)
    DrawEx.Ring(x, y, r * 0.82, ringColor(rgb, a), false)
    DrawEx.Ring(x, y, r * 0.86, ringColor(rgb, 0.6 * a), false)
    for i = 0, 3 do
        local ang = math.pi / 4 + i * math.pi / 2
        DrawEx.SimpleLine(x + math.cos(ang) * r * 0.82, y + math.sin(ang) * r * 0.82,
            x + math.cos(ang) * r * 0.45, y + math.sin(ang) * r * 0.45, c, w)
    end
    disc(x, y, math.max(1, w * 0.8), c)
end

local ROCK = { 1.0, 0.72, 0.95, 0.66, 0.9, 0.78, 0.98 }
local function rock(x, y, r, c, w, spin)
    local pts = {}
    for i = 1, #ROCK do
        local ang = spin + (i - 1) / #ROCK * math.pi * 2
        pts[#pts + 1] = math.cos(ang) * r * ROCK[i]
        pts[#pts + 1] = math.sin(ang) * r * ROCK[i]
    end
    poly(x, y, pts, c, w)
    return pts
end

function DRAW.asteroid(x, y, r, rgb, a, w)
    local c = col(rgb, a)
    local pts = rock(x, y, r * 0.8, c, w, 0.3)
    -- A facet across it
    DrawEx.SimpleLine(x + pts[3] * 0.4, y + pts[4] * 0.4, x + pts[9] * 0.5, y + pts[10] * 0.5, col(rgb, 0.6 * a),
        math.max(1, w * 0.7))
end

function DRAW.belt(x, y, r, rgb, a, w)
    local c = col(rgb, a)
    rock(x - r * 0.6, y + r * 0.35, r * 0.3, c, w, 0.1)
    rock(x, y - r * 0.05, r * 0.38, c, w, 1.2)
    rock(x + r * 0.62, y - r * 0.4, r * 0.26, c, w, 2.1)
end

function DRAW.ship(x, y, r, rgb, a, w)
    poly(x, y, { 0, -r, r * 0.72, r * 0.72, 0, r * 0.3, -r * 0.72, r * 0.72 }, col(rgb, a), w)
end

function DRAW.anomaly(x, y, r, rgb, a, w)
    local c = col(rgb, a)
    local turns, steps = 2.25, 28
    local px, py = x, y
    for i = 1, steps do
        local t = i / steps
        local ang = t * turns * math.pi * 2
        local rr = r * (0.08 + 0.92 * t)
        local nx, ny = x + math.cos(ang) * rr, y + math.sin(ang) * rr
        DrawEx.SimpleLine(px, py, nx, ny, c, w)
        px, py = nx, ny
    end
end

function DRAW.gas(x, y, r, rgb, a, _w)
    local rc = ringColor(rgb, a)
    DrawEx.Ring(x - r * 0.38, y + r * 0.14, r * 0.42, rc, false)
    DrawEx.Ring(x + r * 0.12, y - r * 0.2, r * 0.52, rc, false)
    DrawEx.Ring(x + r * 0.5, y + r * 0.22, r * 0.38, rc, false)
    disc(x + r * 0.12, y - r * 0.2, r * 0.18, col(rgb, 0.5 * a))
end

function DRAW.radiation(x, y, r, rgb, a, w)
    local c = col(rgb, a)
    DrawEx.Ring(x, y, r * 0.95, ringColor(rgb, 0.55 * a), false)
    disc(x, y, r * 0.16, c)
    for i = 0, 2 do
        local ang = -math.pi / 2 + i * math.pi * 2 / 3
        DrawEx.SimpleLine(x + math.cos(ang) * r * 0.32, y + math.sin(ang) * r * 0.32,
            x + math.cos(ang) * r * 0.75, y + math.sin(ang) * r * 0.75, c, math.max(w, r * 0.34))
    end
end

function DRAW.salvage(x, y, r, rgb, a, w)
    local c = col(rgb, a)
    local h = r * 0.62
    -- A frame broken at one corner, its pieces adrift
    DrawEx.SimpleLine(x - h, y - h, x + h * 0.3, y - h, c, w)
    DrawEx.SimpleLine(x - h, y - h, x - h, y + h, c, w)
    DrawEx.SimpleLine(x - h, y + h, x + h, y + h, c, w)
    DrawEx.SimpleLine(x + h, y + h, x + h, y - h * 0.2, c, w)
    DrawEx.SimpleLine(x - h * 0.2, y + h * 0.3, x + h * 0.35, y - h * 0.35, col(rgb, 0.7 * a), w)
    disc(x + r * 0.82, y - r * 0.78, math.max(1, w), c)
    disc(x + r * 0.45, y - r * 0.98, math.max(1, w * 0.7), c)
end

function DRAW.cache(x, y, r, rgb, a, w)
    local c = col(rgb, a)
    local h = r * 0.62
    poly(x, y + r * 0.1, { -h, -h * 0.7, h, -h * 0.7, h, h * 0.8, -h, h * 0.8 }, c, w)
    DrawEx.SimpleLine(x - h * 1.1, y - h * 0.6, x + h * 1.1, y - h * 0.6, c, w)
    DrawEx.SimpleLine(x, y - h * 0.15, x, y + h * 0.35, c, w)
end

function DRAW.signal(x, y, r, rgb, a, w)
    local c = col(rgb, a)
    local n = 8
    for i = 0, n - 1 do
        local a0 = i / n * math.pi * 2
        local a1 = a0 + math.pi * 2 / n * 0.55
        DrawEx.SimpleLine(x + math.cos(a0) * r * 0.85, y + math.sin(a0) * r * 0.85,
            x + math.cos(a1) * r * 0.85, y + math.sin(a1) * r * 0.85, c, w)
    end
    disc(x, y, math.max(1.2, r * 0.18), c)
end

--- Draw an icon centred on (x, y), `r` pixels from the centre to its edge.
---@param kind string|nil one of the kinds above (nil or unknown: a dot)
---@param x number
---@param y number
---@param r number
---@param rgb table|nil { r, g, b } (default: the kind's colour)
---@param alpha number|nil
function PoiIcons.draw(kind, x, y, r, rgb, alpha)
    local a = alpha or 1
    local c = rgb or (kind and PoiIcons.COLORS[kind]) or PoiIcons.COLORS.ship
    local w = math.max(1.4, r * 0.15)
    local f = kind and DRAW[kind]
    if f then
        f(x, y, r, c, a, w)
    else
        disc(x, y, math.max(2, r * 0.35), col(c, a))
    end
end

return PoiIcons
