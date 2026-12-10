local DrawEx = require("UI.DrawEx")

--- Icons for the places in a system: the same set on the system map and over
--- the game world, so a thing looks the same in both. Drawn in
--- tools/ui-icons/poi-icons.svg on a 24-unit grid and rendered to white
--- textures (res/tex2d/poi-icon/), which are tinted here.
---
---     star  planet  moon  station  gate  belt  asteroid  ship
---     anomaly  gas  radiation  salvage  cache  signal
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

--- A crisp filled disc: a fan of triangles (DrawEx.Circle is a soft glow)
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

--- The textures by kind, each copied into one with a mip chain once
--- (`Tex2D.Load` gives a single level), so it stays smooth drawn small
---@type table<string, Tex2D>
local textures = {}

local function texture(kind)
    local tex = textures[kind]
    if not tex then
        local src = Tex2D.Load("poi-icon/" .. kind)
        local size = src:getSize()
        tex = Tex2D.Create(math.floor(size.x), math.floor(size.y), TexFormat.RGBA8, { mips = true })
        tex:setDataBytes(src:getDataBytes(PixelFormat.RGBA, DataFormat.U8), PixelFormat.RGBA, DataFormat.U8)
        tex:genMipmap()
        textures[kind] = tex
    end
    return tex
end

--- The texture's side for an icon `r` pixels from its centre to its edge:
--- the 24-unit grid fills 120 of the texture's 128 pixels, and the shapes
--- reach about 22 units across
local SIDE_PER_R = 2 * (128 / 120) * (24 / 22)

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
    if kind and PoiIcons.COLORS[kind] then
        local side = r * SIDE_PER_R
        DrawEx.IconSmooth(texture(kind), x, y, side, side, Color(c[1], c[2], c[3], a))
    else
        disc(x, y, math.max(2, r * 0.35), Color(c[1], c[2], c[3], a))
    end
end

return PoiIcons
