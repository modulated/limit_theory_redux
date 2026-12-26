--- Procedural ship models for every hull class and NPC/player role.
---
--- Coordinate convention (rendered mesh space):
---   -Z = forward (bow / nose / cockpit direction)
---   +Z = aft (stern / thruster bells)
---   +Y = dorsal (up)
---   +X = starboard (right)
---
--- Engine nozzles returned in `engines` use `RigidBodyComponent:toWorldScaled`
--- convention (`e.z = -zMesh`) so `EnginePlumeSystem` spawns thruster jets
--- directly at each engine bell's exhaust lip (+Z in mesh space).
local MeshBuilder = require("Shared.Gen.Models.MeshBuilder")

local ShipModels = {}

--- How bright a ship's unlit accents (canopy glass, visors, nav lights,
--- the ring in each nozzle) are against their palette colour
local GLOW_INTENSITY = 0.79

-- Faction/role hull paint accents (for Materials.Metal paintColor),
-- emissive accent colors (cockpit glass, bridge strips, nav beacons), and
-- texture set pairings (`hullTex` + contrasting `trimTex`).
local PALETTES = {
    player          = { paint = { 0.30, 0.72, 0.96, 0.55 }, glow = { 0.35, 0.88, 1.00 }, trim = { 0.25, 0.95, 0.55 }, hullTex = "02_gray",  trimTex = "03" },
    security        = { paint = { 0.25, 0.55, 1.00, 0.65 }, glow = { 0.35, 0.75, 1.00 }, trim = { 0.85, 0.95, 1.00 }, hullTex = "02_gray",  trimTex = "03" },
    pirate          = { paint = { 0.92, 0.24, 0.16, 0.68 }, glow = { 1.00, 0.45, 0.15 }, trim = { 1.00, 0.25, 0.18 }, hullTex = "03",       trimTex = "01" },
    vesperate       = { paint = { 0.90, 0.88, 0.82, 0.70 }, glow = { 0.80, 0.66, 1.00 }, trim = { 0.62, 0.48, 0.90 }, hullTex = "02_gray",  trimTex = "01" },
    pirateScout     = { paint = { 0.96, 0.32, 0.14, 0.70 }, glow = { 1.00, 0.52, 0.16 }, trim = { 1.00, 0.30, 0.15 }, hullTex = "03",       trimTex = "01" },
    pirateMerchant  = { paint = { 0.72, 0.30, 0.18, 0.58 }, glow = { 1.00, 0.58, 0.22 }, trim = { 0.95, 0.40, 0.18 }, hullTex = "03",       trimTex = "01" },
    mercenary       = { paint = { 0.76, 0.66, 0.30, 0.55 }, glow = { 1.00, 0.78, 0.32 }, trim = { 0.90, 0.72, 0.28 }, hullTex = "02_green", trimTex = "03" },
    trader          = { paint = { 0.72, 0.74, 0.58, 0.48 }, glow = { 0.65, 0.90, 1.00 }, trim = { 0.95, 0.78, 0.32 }, hullTex = "02_tan",   trimTex = "03" },
    blockadeRunner  = { paint = { 0.32, 0.66, 0.92, 0.58 }, glow = { 0.35, 0.96, 1.00 }, trim = { 1.00, 0.78, 0.28 }, hullTex = "02_gray",  trimTex = "03" },
    miner           = { paint = { 0.96, 0.74, 0.16, 0.72 }, glow = { 1.00, 0.82, 0.28 }, trim = { 1.00, 0.62, 0.12 }, hullTex = "02_tan",   trimTex = "03" },
    pirateMiner     = { paint = { 0.78, 0.24, 0.16, 0.68 }, glow = { 1.00, 0.42, 0.16 }, trim = { 0.95, 0.52, 0.18 }, hullTex = "03",       trimTex = "01" },
    worker          = { paint = { 0.88, 0.64, 0.18, 0.65 }, glow = { 1.00, 0.84, 0.35 }, trim = { 0.35, 0.92, 0.82 }, hullTex = "02_tan",   trimTex = "03" },
    drone           = { paint = { 0.28, 0.85, 0.68, 0.62 }, glow = { 0.25, 1.00, 0.78 }, trim = { 0.35, 0.95, 1.00 }, hullTex = "02_gray",  trimTex = "03" },
    hiredMiner      = { paint = { 0.24, 0.82, 0.64, 0.62 }, glow = { 0.30, 1.00, 0.76 }, trim = { 0.96, 0.78, 0.22 }, hullTex = "02_gray",  trimTex = "03" },
    hiredTrader     = { paint = { 0.26, 0.78, 0.74, 0.58 }, glow = { 0.35, 0.98, 0.90 }, trim = { 0.92, 0.82, 0.38 }, hullTex = "02_gray",  trimTex = "03" },
    hiredWorker     = { paint = { 0.30, 0.86, 0.66, 0.60 }, glow = { 0.35, 1.00, 0.82 }, trim = { 0.95, 0.76, 0.24 }, hullTex = "02_gray",  trimTex = "03" },
    hiredHarvester  = { paint = { 0.22, 0.76, 0.84, 0.62 }, glow = { 0.32, 0.96, 1.00 }, trim = { 0.38, 0.98, 0.72 }, hullTex = "02_gray",  trimTex = "03" },
    defensePlatform = { paint = { 0.32, 0.76, 0.62, 0.62 }, glow = { 0.32, 0.98, 0.65 }, trim = { 0.40, 0.88, 1.00 }, hullTex = "02_green", trimTex = "03" },
    scarab          = { paint = { 0.94, 0.72, 0.16, 0.72 }, glow = { 1.00, 0.78, 0.24 }, trim = { 1.00, 0.62, 0.12 }, hullTex = "02_tan",   trimTex = "03" },
    phoenix         = { paint = { 0.22, 0.76, 0.82, 0.62 }, glow = { 0.28, 0.96, 1.00 }, trim = { 0.96, 0.74, 0.22 }, hullTex = "02_gray",  trimTex = "03" },
    behemoth        = { paint = { 0.68, 0.72, 0.58, 0.54 }, glow = { 0.95, 0.82, 0.35 }, trim = { 0.95, 0.78, 0.32 }, hullTex = "02_tan",   trimTex = "03" },
    bakunawa        = { paint = { 0.80, 0.82, 0.86, 0.58 }, glow = { 0.78, 1.00, 0.88 }, trim = { 0.70, 0.95, 0.85 }, hullTex = "02_gray",  trimTex = "03" },
    jormungandr     = { paint = { 0.62, 0.66, 0.72, 0.60 }, glow = { 1.00, 0.74, 0.42 }, trim = { 0.95, 0.80, 0.55 }, hullTex = "02_gray",  trimTex = "03" },
    wraith          = { paint = { 0.22, 0.26, 0.36, 0.72 }, glow = { 0.96, 0.30, 0.42 }, trim = { 0.96, 0.30, 0.42 }, hullTex = "03",       trimTex = "01" },
    sphinx          = { paint = { 0.30, 0.78, 0.86, 0.60 }, glow = { 0.30, 0.96, 0.90 }, trim = { 0.35, 0.95, 1.00 }, hullTex = "02_gray",  trimTex = "03" },
    basilisk        = { paint = { 0.34, 0.58, 0.94, 0.64 }, glow = { 0.35, 0.88, 1.00 }, trim = { 0.45, 0.85, 1.00 }, hullTex = "01",       trimTex = "03" },
    minotaur        = { paint = { 0.84, 0.36, 0.22, 0.68 }, glow = { 1.00, 0.58, 0.22 }, trim = { 1.00, 0.50, 0.20 }, hullTex = "01",       trimTex = "03" },
    titan           = { paint = { 0.32, 0.56, 0.78, 0.58 }, glow = { 0.32, 0.90, 1.00 }, trim = { 0.40, 0.88, 1.00 }, hullTex = "01",       trimTex = "03" },
    wisp            = { paint = { 0.94, 0.55, 0.18, 0.62 }, glow = { 0.55, 0.90, 1.00 }, trim = { 0.95, 0.70, 0.30 }, hullTex = "02_gray",  trimTex = "03" },
    banshee         = { paint = { 0.36, 0.30, 0.52, 0.66 }, glow = { 0.70, 0.55, 1.00 }, trim = { 0.75, 0.60, 1.00 }, hullTex = "02_gray",  trimTex = "03" },
    gargoyle        = { paint = { 0.42, 0.44, 0.42, 0.62 }, glow = { 1.00, 0.62, 0.22 }, trim = { 0.90, 0.60, 0.30 }, hullTex = "01",       trimTex = "03" },
    gorgon          = { paint = { 0.30, 0.46, 0.34, 0.66 }, glow = { 0.55, 1.00, 0.45 }, trim = { 0.70, 0.90, 0.45 }, hullTex = "01",       trimTex = "03" },
    selkie          = { paint = { 0.34, 0.40, 0.46, 0.68 }, glow = { 0.45, 0.85, 0.95 }, trim = { 0.55, 0.80, 0.90 }, hullTex = "02_gray",  trimTex = "03" },
    chimera         = { paint = { 0.66, 0.42, 0.26, 0.62 }, glow = { 1.00, 0.80, 0.40 }, trim = { 0.90, 0.65, 0.35 }, hullTex = "02_tan",   trimTex = "03" },
    roc             = { paint = { 0.58, 0.44, 0.26, 0.58 }, glow = { 1.00, 0.82, 0.45 }, trim = { 0.95, 0.75, 0.40 }, hullTex = "01",       trimTex = "03" },
    cyclops         = { paint = { 0.62, 0.26, 0.18, 0.66 }, glow = { 1.00, 0.42, 0.18 }, trim = { 1.00, 0.45, 0.22 }, hullTex = "01",       trimTex = "03" },
    nidhogg         = { paint = { 0.34, 0.30, 0.24, 0.66 }, glow = { 0.85, 0.45, 1.00 }, trim = { 0.80, 0.50, 0.95 }, hullTex = "02_tan",   trimTex = "03" },
    motes           = { paint = { 0.20, 0.24, 0.32, 0.60 }, glow = { 0.62, 0.86, 1.00 }, trim = { 0.55, 0.75, 1.00 }, hullTex = "02_gray",  trimTex = "01" },
    gaunt           = { paint = { 0.10, 0.10, 0.12, 0.72 }, glow = { 0.80, 0.94, 1.00 }, trim = { 0.30, 0.31, 0.34 }, hullTex = "01",       trimTex = "01" },
    familiar        = { paint = { 0.14, 0.13, 0.18, 0.70 }, glow = { 1.00, 0.24, 0.55 }, trim = { 0.55, 0.50, 0.62 }, hullTex = "02_gray",  trimTex = "03" },
    carrionDrone    = { paint = { 0.05, 0.05, 0.06, 0.80 }, glow = { 1.00, 0.68, 0.22 }, trim = { 0.30, 0.26, 0.20 }, hullTex = "01",       trimTex = "01" },
    stinger         = { paint = { 0.40, 0.10, 0.08, 0.80 }, glow = { 1.00, 0.34, 0.16 }, trim = { 0.22, 0.20, 0.20 }, hullTex = "01",       trimTex = "01" },
    grotesque       = { paint = { 0.34, 0.34, 0.33, 0.85 }, glow = { 1.00, 0.36, 0.14 }, trim = { 0.22, 0.21, 0.20 }, hullTex = "01",       trimTex = "01" },
    chorister       = { paint = { 0.58, 0.55, 0.48, 0.60 }, glow = { 0.55, 0.95, 0.85 }, trim = { 0.72, 0.58, 0.30 }, hullTex = "02_gray",  trimTex = "03" },
    graveLantern    = { paint = { 0.13, 0.13, 0.14, 0.85 }, glow = { 0.80, 0.92, 1.00 }, trim = { 0.52, 0.42, 0.24 }, hullTex = "01",       trimTex = "03" },
    pallbearer      = { paint = { 0.10, 0.10, 0.11, 0.85 }, glow = { 0.95, 0.72, 0.38 }, trim = { 0.50, 0.42, 0.28 }, hullTex = "01",       trimTex = "03" },
    picker          = { paint = { 0.78, 0.52, 0.14, 0.70 }, glow = { 1.00, 0.62, 0.24 }, trim = { 0.30, 0.28, 0.26 }, hullTex = "02_tan",   trimTex = "03" },
    gleaner         = { paint = { 0.46, 0.54, 0.60, 0.60 }, glow = { 0.62, 0.80, 1.00 }, trim = { 0.62, 0.52, 0.32 }, hullTex = "02_gray",  trimTex = "03" },
    gravedigger     = { paint = { 0.24, 0.25, 0.26, 0.85 }, glow = { 0.35, 0.95, 0.88 }, trim = { 0.42, 0.34, 0.24 }, hullTex = "01",       trimTex = "01" },
    mender          = { paint = { 0.76, 0.76, 0.72, 0.60 }, glow = { 0.45, 1.00, 0.70 }, trim = { 0.34, 0.36, 0.38 }, hullTex = "02_gray",  trimTex = "03" },
    drifter         = { paint = { 0.52, 0.62, 0.80, 0.75 }, glow = { 0.62, 0.86, 1.00 }, trim = { 0.52, 0.58, 0.80 }, hullTex = "02_gray",  trimTex = "02_gray" },
    unmaker         = { paint = { 0.00, 0.00, 0.00, 0.00 }, glow = { 0.40, 0.44, 0.55 }, trim = { 0.00, 0.00, 0.00 }, hullTex = "02_gray",  trimTex = "02_gray" },
    attendant       = { paint = { 0.70, 0.68, 0.74, 0.12 }, glow = { 1.00, 0.96, 0.88 }, trim = { 0.46, 0.44, 0.54 }, hullTex = "02_gray",  trimTex = "02_gray" },
    -- (the Iron Watch: rust, and one lamp still lit)
    ironGun         = { paint = { 0.30, 0.20, 0.15, 0.78 }, glow = { 1.00, 0.52, 0.18 }, trim = { 0.42, 0.34, 0.28 }, hullTex = "01",       trimTex = "01" },
    ironGuard       = { paint = { 0.30, 0.20, 0.15, 0.78 }, glow = { 1.00, 0.52, 0.18 }, trim = { 0.42, 0.34, 0.28 }, hullTex = "01",       trimTex = "01" },
    -- (a Husk: whatever it was, long cold)
    rift            = { paint = { 0.16, 0.17, 0.18, 0.80 }, glow = { 0.30, 0.42, 0.50 }, trim = { 0.22, 0.24, 0.26 }, hullTex = "01",       trimTex = "01" },
    tiamat          = { paint = { 0.82, 0.74, 0.54, 0.60 }, glow = { 0.62, 0.72, 1.00 }, trim = { 0.90, 0.80, 0.50 }, hullTex = "01",       trimTex = "03" },
    cetus           = { paint = { 0.30, 0.40, 0.50, 0.64 }, glow = { 1.00, 0.55, 0.25 }, trim = { 0.95, 0.60, 0.35 }, hullTex = "01",       trimTex = "03" },
    ouroboros       = { paint = { 0.26, 0.36, 0.30, 0.68 }, glow = { 1.00, 0.72, 0.25 }, trim = { 0.90, 0.70, 0.35 }, hullTex = "01",       trimTex = "03" },
    apophis         = { paint = { 0.20, 0.20, 0.24, 0.66 }, glow = { 1.00, 0.78, 0.35 }, trim = { 1.00, 0.72, 0.30 }, hullTex = "02_gray",  trimTex = "03" },
    default         = { paint = { 0.48, 0.64, 0.82, 0.45 }, glow = { 0.40, 0.85, 1.00 }, trim = { 0.45, 0.88, 1.00 }, hullTex = "01",       trimTex = "03" },
}

-- Archetype-level texture overrides so sleek fighters use crisp aerospace panels
-- while heavy warships use riveted battleship armor.
local ARCHETYPE_TEX = {
    solo            = "02_gray",
    fighter         = "02_gray",
    security        = "02_gray",
    drone           = "02_gray",
    hiredMiner      = "02_gray",
    hiredTrader     = "02_gray",
    hiredWorker     = "02_gray",
    hiredHarvester  = "02_gray",
    defensePlatform = "02_green",
    compact         = "01",
    medium          = "01",
    large           = "01",
    capital         = "01",
    miner           = "02_tan",
    trader          = "02_tan",
    blockadeRunner  = "02_gray",
    worker          = "02_tan",
    pirate          = "03",
    pirateScout     = "03",
    pirateMerchant  = "03",
    pirateMiner     = "03",
    scarab          = "02_tan",
    phoenix         = "02_gray",
    behemoth        = "02_tan",
    bakunawa        = "02_gray",
    jormungandr     = "02_gray",
    wraith          = "03",
    sphinx          = "02_gray",
    basilisk        = "01",
    minotaur        = "01",
    titan           = "01",
    wisp            = "02_gray",
    banshee         = "02_gray",
    gargoyle        = "01",
    gorgon          = "01",
    selkie          = "02_gray",
    chimera         = "02_tan",
    roc             = "01",
    cyclops         = "01",
    nidhogg         = "02_tan",
    tiamat          = "01",
    cetus           = "01",
    ouroboros       = "01",
    apophis         = "02_gray",
}

---@class (exact) ShipPalette
---@field paint number[]
---@field glow number[]
---@field trim? number[]
---@field hullTex? string
---@field trimTex? string

---@param archetype string|nil
---@param faction string|nil
---@return ShipPalette
local function paletteFor(archetype, faction)
    if archetype and PALETTES[archetype] then return PALETTES[archetype] end
    if faction and PALETTES[faction] then return PALETTES[faction] end
    return PALETTES.default
end

-- Distance to the extraction beam's origin, in half-lengths from the centre.
ShipModels.BOW_MUZZLE = { bakunawa = 1.09, jormungandr = 1.11 }

---@class (exact) ShipDims
---@field length number
---@field beam number
---@field height number

---@class (exact) ShipEngineSpec
---@field x number
---@field y number
---@field z number
---@field radius number
---@field plume? string
---@field jetLength? number
---@field skirt? number

-- All profiles are in fractions of the hull's half-extents. Only armor and
-- load-bearing members go in hull (the collision and weapon seating mesh).
--- What opens on a ship: how to draw it, and where the ships under it stand.
---@class (exact) ShipDoorPlan
---@field emit fun(mesh: MeshBuilder, open: number) 0 shut, 1 open
---@field bays number[][] the foot of each hangar, in the model's own units

---@class (exact) ShipDoors
---@field steps integer how many steps they take to open
---@field bays number[][]
---@field at fun(self: ShipDoors, step: integer): MeshWithMaterial the doors at a step, 0 (shut) to `steps`

---@class (exact) ShipModelFrame
---@field __index ShipModelFrame
---@field driveStyle string
---@field hull MeshBuilder
---@field glow MeshBuilder
---@field trim MeshBuilder
---@field engines ShipEngineSpec[]
---@field b number
---@field h number
---@field l number
---@field variant number
---@field doors ShipDoorPlan|nil
local Frame = {}
Frame.__index = Frame

---@param x number
---@param y number
---@param z number
---@return number[]
function Frame:point(x, y, z)
    return { self.b * x, self.h * y, self.l * z }
end

-- Stations: distance along the keel, half-width, half-height, elevation,
-- lateral offset. For wings the station runs outboard, width becomes half
-- chord and the final offset is the sweep (+ aft).
---@param mesh MeshBuilder
---@param rows number[][]
---@param paired boolean|nil
---@param wing boolean|nil
function Frame:profile(mesh, rows, paired, wing)
    ---@type { z: number, x: number, y: number, yOff: number, xOff: number, topW: number, botW: number }[]
    local stations = {}
    for i, row in ipairs(rows) do
        stations[i] = {
            z = row[1] * (wing and self.b or self.l),
            x = row[2] * (wing and self.l or self.b),
            y = row[3] * self.h,
            yOff = (row[4] or 0) * self.h,
            xOff = (row[5] or 0) * (wing and -self.l or self.b),
            topW = wing and 0.73 or 0.63,
            botW = wing and 0.70 or 0.56,
        }
    end
    mesh:addChinedLoft(stations, {
        axis = wing and "x" or "z", panelUV = true, mirror = paired, ao = mesh == self.trim and 0.62 or 0.94,
    })
end

---@param mesh MeshBuilder
---@param rows number[][]
function Frame:wing(mesh, rows)
    self:profile(mesh, rows, true, true)
end

---@param mesh MeshBuilder
---@param x number
---@param y number
---@param z number
---@param w number
---@param h number
---@param l number
---@param paired boolean|nil
function Frame:box(mesh, x, y, z, w, h, l, paired)
    mesh:addBox(self:point(x, y, z), self:point(w, h, l), {
        mirror = paired, ao = mesh == self.trim and 0.60 or 0.90,
    })
end

---@param a number[]
---@param b number[]
---@param radius number
function Frame:brace(a, b, radius)
    self.trim:addStrut(self:point(unpack(a)), self:point(unpack(b)), radius * self.h,
        { mirror = true, sides = 6, ao = 0.73 })
end

-- Heat exchangers set into a dark bed with crosswise vanes.
---@param x number
---@param y number
---@param z number
---@param width number
---@param length number
---@param count integer
function Frame:vent(x, y, z, width, length, count)
    self:box(self.trim, x, y, z, width, 0.035, length, x > 0)
    for i = 1, count do
        self.trim:addBox(self:point(x, y + 0.046, z + length * ((2 * i - 1) / count - 1)),
            self:point(width * 0.92, 0.027, length * 0.45 / count),
            { mirror = x > 0, pitch = -0.38, ao = 0.98 })
    end
end

-- Drive sections run from the mounting flange around the lip and back
-- down the inside wall. Each pair is { axial position, radius } in nozzle
-- radii. The luminous throat sits behind the rim rather than on its face.
-- Every nozzle is round, like the jet it shapes (`width` and `height` would
-- stretch one, in nozzle radii).
local drives = {
    vector = {
        shape = { { -1.65, 1.06 }, { -1.25, 1.14 }, { -0.31, 0.89 }, { 0, 0.94 },
            { 0, 0.83 }, { -0.31, 0.69 }, { -0.48, 0.67 } },
        petals = 8, vanes = 4, hub = 0.30, plume = "fusion", length = 0.78,
    },
    blade = {
        shape = { { -1.60, 0.85 }, { -0.54, 1.13 }, { 0, 1 }, { 0, 0.88 }, { -0.35, 0.78 } },
        plume = "ion", length = 0.91,
    },
    turbine = {
        shape = { { -1.96, 1.02 }, { -1.71, 1.17 }, { -0.62, 1.17 }, { -0.49, 1.04 },
            { -0.19, 1.04 }, { -0.13, 1.12 }, { 0, 1.09 }, { 0, 0.92 }, { -0.41, 0.79 } },
        petals = 8, vanes = 8, hub = 0.37, plume = "fusion", length = 0.86,
    },
    bell = {
        shape = { { -1.64, 1.06 }, { -1.32, 0.96 }, { -1.18, 0.68 }, { -0.87, 0.66 },
            { -0.51, 0.77 }, { -0.10, 1.04 }, { 0, 1.05 }, { 0, 0.92 },
            { -0.46, 0.67 }, { -0.85, 0.55 } },
        petals = 8, plume = "chemical", length = 0.52,
    },
    impeller = {
        shape = { { -1.52, 0.83 }, { -1.10, 1.07 }, { -0.29, 1.06 },
            { 0, 0.90 }, { 0, 0.76 }, { -0.28, 0.69 } },
        vanes = 6, hub = 0.28, plume = "pulse", length = 0.57,
    },
    torch = {
        shape = { { -1.65, 1.16 }, { -1.21, 1.05 }, { -0.92, 0.81 },
            { 0, 1.04 }, { 0, 0.91 }, { -0.44, 0.72 } },
        petals = 6, vanes = 3, hub = 0.23, plume = "afterburner", length = 0.64,
    },
    -- The capitals' drives: stepped shrouds, and an iris of short leaves
    -- opening inside the long ones
    crown = {
        shape = { { -1.90, 1.00 }, { -1.62, 1.16 }, { -1.02, 1.16 }, { -0.94, 1.06 },
            { -0.40, 1.02 }, { -0.32, 1.10 }, { 0, 1.05 }, { 0, 0.88 }, { -0.40, 0.76 } },
        petals = 8, vanes = 6, hub = 0.31, plume = "ion", length = 0.98, leaves = 12, reach = 0.66, iris = true,
    },
    siege = {
        shape = { { -1.96, 1.02 }, { -1.71, 1.17 }, { -0.62, 1.17 }, { -0.49, 1.04 },
            { -0.19, 1.04 }, { -0.13, 1.12 }, { 0, 1.09 }, { 0, 0.90 }, { -0.41, 0.77 } },
        petals = 8, vanes = 8, hub = 0.37, plume = "fusion", length = 0.90, leaves = 12, reach = 0.56, iris = true,
    },
    coilring = {
        shape = { { -1.70, 0.86 }, { -1.36, 1.08 }, { -1.02, 1.08 }, { -0.94, 0.96 }, { -0.74, 0.96 }, { -0.66, 1.08 },
            { -0.29, 1.08 }, { 0, 0.94 }, { 0, 0.78 }, { -0.30, 0.70 } },
        vanes = 6, hub = 0.28, plume = "pulse", length = 0.66, leaves = 10, reach = 0.60, iris = true,
    },
}

-- Moving leaves overlap the fixed rim. Encode an outward direction and
-- hinge distance per vertex for wvp_drive; no per-frame mesh rebuilds.
---@param mesh MeshBuilder
---@param cx number
---@param cy number
---@param cz number
---@param rx number
---@param ry number
---@param r number
---@param outer number
---@param count integer
---@param reach number
---@param turn? number how far round the row is set, in leaves
local function nozzlePetals(mesh, cx, cy, cz, rx, ry, r, outer, count, reach, turn)
    local step = 2 * math.pi / count
    local arm = math.min(0.95, reach * r)
    for i = 0, count - 1 do
        local angle = (i + 0.5 + (turn or 0)) * step
        local direction = math.atan2(rx * math.sin(angle), ry * math.cos(angle))
        local slot = math.floor(direction * 96 / (2 * math.pi) + 0.5) % 96
        local phi = slot * 2 * math.pi / 96
        local base, tip = 8 + slot, 8 + slot + arm
        ---@param side number
        ---@param inner? boolean
        ---@param endPoint? boolean
        ---@return number[]
        local function corner(side, inner, endPoint)
            local a = angle + side * step * (endPoint and 0.391 or 0.478)
            local distance = endPoint and arm or 0
            local size = outer + (inner and -0.044 or 0.048)
            return {
                cx + rx * size * math.cos(a) - distance * math.sin(0.28) * math.cos(phi),
                cy + ry * size * math.sin(a) - distance * math.sin(0.28) * math.sin(phi),
                cz - 0.055 * r + distance * math.cos(0.28),
            }
        end
        local a, b = corner(-1), corner(1)
        local c, d = corner(1, false, true), corner(-1, false, true)
        local e, f = corner(-1, true), corner(1, true)
        local g, h = corner(1, true, true), corner(-1, true, true)
        mesh:addQuad(a, b, c, d, 0.78, { base, base, tip, tip })
        mesh:addQuad(f, e, h, g, 0.40, { base, base, tip, tip })
        mesh:addQuad(d, c, g, h, 1.00, { tip, tip, tip, tip })
        mesh:addQuad(a, d, h, e, 0.59, { base, tip, tip, base })
        mesh:addQuad(c, b, f, g, 0.59, { tip, base, base, tip })
    end
end

---@param x number
---@param y number
---@param lip number
---@param radius number
---@param style string|nil
function Frame:drive(x, y, lip, radius, style)
    local cx, cy, cz = unpack(self:point(x, y, lip))
    local r = radius * self.h
    local paired = x > 0
    style = style or self.driveStyle
    local design = drives[style]
    local rx, ry = (design.width or 1) * r, (design.height or 1) * r
    local sides = 24
    ---@param i number
    ---@param z number
    ---@param size number
    ---@return number[]
    local function point(i, z, size)
        local angle = i * math.pi * 2 / sides
        return { cx + math.cos(angle) * rx * size, cy + math.sin(angle) * ry * size, cz + z * r }
    end

    -- The second texture coordinate carries the metal finish on these
    -- surfaces (metal.glsl). Keep the assembly in the existing trim batch.
    ---@param mesh MeshBuilder
    ---@param z1 number
    ---@param a number
    ---@param z2 number
    ---@param b number
    ---@param ao number
    ---@param startFinish number
    ---@param endFinish number
    ---@param segments integer|nil
    local function strip(mesh, z1, a, z2, b, ao, startFinish, endFinish, segments)
        local first, second = point(0, z1, a), point(0, z2, b)
        local finish = { startFinish, startFinish, endFinish, endFinish }
        local period = segments and sides / segments
        for i = 1, sides do
            local nextA, nextB = point(i, z1, a), point(i, z2, b)
            if not period or i % period ~= 0 then
                mesh:addQuadSym(first, nextA, nextB, second, ao, paired, finish)
            end
            first, second = nextA, nextB
        end
    end

    local shape = design.shape
    local root = -math.max(2.7, 0.34 * self.l / r)
    strip(self.trim, root, 0.91, shape[1][1], shape[1][2], 0.62, 2, 2.32)
    ---@type number, number
    local mouth, rim
    for i = 2, #shape do
        local a, b = shape[i - 1], shape[i]
        if b[1] < a[1] then
            -- A flared liner with a silver leading edge and a dark throat.
            strip(self.trim, a[1], a[2], b[1], b[2], 0.87, 4 - a[1], 4 - b[1])
        elseif b[1] == a[1] then
            mouth = b[2]
            rim = a[2]
            strip(self.trim, a[1], a[2], b[1], b[2], 0.98, 2.47, 3)
        else
            strip(self.trim, a[1], a[2], b[1], b[2], 0.74, 2.46, 2.12)
        end
    end

    local leaves = design.leaves or style == "turbine" and 12 or design.petals or 8
    local reach = design.reach or style == "blade" and 0.30 or style == "bell" and 0.41 or 0.56
    nozzlePetals(self.trim, cx, cy, cz, rx, ry, r, rim, leaves, reach)
    if paired then nozzlePetals(self.trim, -cx, cy, cz, rx, ry, r, rim, leaves, reach) end
    if design.iris then -- set half a leaf round, so each covers a gap in the outer row
        nozzlePetals(self.trim, cx, cy, cz, rx, ry, r, mouth + 0.07, leaves, reach * 0.62, 0.5)
        if paired then nozzlePetals(self.trim, -cx, cy, cz, rx, ry, r, mouth + 0.07, leaves, reach * 0.62, 0.5) end
    end

    -- Clamp the actuator pack to the feed duct with a raised retaining
    -- collar. The stepped shoulder is visible even on unshrouded engines.
    local flange, outer = shape[1][1], shape[1][2]
    strip(self.trim, flange - 0.30, 0.95, flange - 0.23, outer + 0.105, 0.93, 2.09, 2.76)
    strip(self.trim, flange - 0.23, outer + 0.105, flange - 0.08, outer + 0.105, 0.98, 2.58, 2.39)
    strip(self.trim, flange - 0.08, outer + 0.105, flange, outer, 1, 2.93, 2.22)

    -- Overlapping shrouds leave gaps for the actuator rods. Keep the
    -- actuators on the outside of the nozzle, clear of the exhaust.
    if design.petals then
        local a, b = shape[2], shape[3]
        if style == "bell" then a, b = shape[4], shape[6] end
        strip(self.trim, a[1] - 0.065, a[2] * 0.96, a[1], a[2] + 0.085, 0.89, 2.21, 2.82, design.petals)
        strip(self.trim, a[1], a[2] + 0.085, b[1], b[2] + 0.05, 0.98, 2.45, 2.84, design.petals)
        strip(self.trim, b[1], b[2] + 0.05, b[1], b[2], 1, 3, 2.34, design.petals)
        local step = sides / design.petals
        for i = step, sides, step * 2 do
            local u = i - 0.5
            self.trim:addStrut(point(u, a[1] - 0.16, a[2] - 0.08), point(u, a[1], a[2] + 0.08),
                0.093 * r, { sides = 6, mirror = paired })
            self.trim:addStrut(point(u, a[1], a[2] + 0.08), point(u, b[1], b[2]),
                0.054 * r, { sides = 5, ao = 1, mirror = paired, caps = false })
        end
    end

    -- A shadowed combustion chamber behind a narrow, interrupted arc of
    -- light. Never cover the mouth with an emissive cap, even on the small
    -- auxiliary drives. The plume has its own throttle-dependent glow.
    local throat = shape[#shape]
    local depth, bore = -0.88, throat[2] * 0.86
    strip(self.trim, throat[1], throat[2], depth, bore, 0.65, 4.71, 5)
    local hub = design.hub or 0.13
    strip(self.trim, depth, bore, depth - 0.17, hub, 0.38, 2.52, 2)
    -- Leave depth clearance for the heat ripple, including on tiny hulls.
    -- The slots carry the nozzle radius for wvp_drive at a quarter scale,
    -- so that a tall capital hull (r of 2 or more) stays below the petals'
    -- range, which starts at 8.
    local slot = 6 + math.min(r * 0.25, 1.9)
    strip(self.glow, depth + 0.074, bore - 0.021, depth + 0.044, bore - 0.105,
        1, slot, slot, design.vanes or 6)

    if design.vanes then
        -- Swept stator blades connect the liner to a projecting, stepped
        -- centerbody. The exposed edge and the pitched face catch different
        -- light as the camera moves around the engine.
        local tip = style == "impeller" and 0.14 or style == "vector" and -0.22 or -0.04
        local sweep = style == "vector" and 0 or style == "impeller" and -1.7 or 1.25
        for i = 0, sides - 1, sides / design.vanes do
            local u = i + sweep
            local a, b = point(i, -0.49, hub * 0.93), point(u, -0.18, mouth)
            local c, d = point(u + 0.46, -0.18, mouth), point(i + 0.55, -0.49, hub * 0.93)
            local e, g = point(i + 1, depth, hub * 0.95), point(u + 1.1, depth, bore)
            self.trim:addQuadSym(a, b, c, d, 0.98, paired, { 2.48, 3, 3, 2.48 })
            self.trim:addQuadSym(d, c, g, e, 0.86, paired, { 2.68, 2.75, 2, 2 })
            self.trim:addQuadSym(a, e, g, b, 0.59, paired)
        end
        strip(self.trim, depth - 0.17, hub, -0.44, hub, 0.76, 2.16, 2.77)
        strip(self.trim, -0.44, hub, tip, hub * 0.52, 0.98, 2.36, 2.92)
        strip(self.trim, tip, hub * 0.52, tip - 0.12, hub * 0.31, 0.62, 2.74, 2)
        hub = hub * 0.31
        depth = tip - 0.12
    else
        if style == "blade" then
            -- Parallel guide fins divide the ion aperture. They stop short
            -- of the round liner.
            for _, sign in ipairs({ -1, 1 }) do
                self.trim:addBox({ cx + sign * rx * 0.29, cy, cz - r * 0.46 },
                    { rx * 0.028, ry * 0.70, r * 0.41 }, { mirror = paired, ao = 0.94 })
            end
        else
            -- Regenerative cooling grooves along the bell interior.
            strip(self.trim, -0.095, mouth - 0.084, -0.42, 0.65, 0.91, 2.75, 2.24, 8)
        end
        depth = depth - 0.17
    end
    self.trim:addPrism({ cx, cy, cz + r * (depth - 0.03) }, r * 0.06,
        { rxA = rx * hub, ryA = ry * hub, sides = 12, capA = false, mirror = paired, ao = 0.22 })

    -- The plume system uses the opposite Z convention.
    ---@param px number
    ---@return ShipEngineSpec
    local function engine(px)
        return { x = px, y = cy, z = -cz, radius = r * 0.92, plume = design.plume,
            jetLength = design.length, skirt = reach * 0.70 }
    end
    self.engines[#self.engines + 1] = engine(cx)
    if paired then self.engines[#self.engines + 1] = engine(-cx) end
end

-- Aft pump housing and return lines between paired thrusters. Each pipe
-- terminates inside a feed duct, well ahead of the converging section.
---@param z number
---@param x number
---@param y number
---@param ductZ number
function Frame:manifold(z, x, y, ductZ)
    self.hull:addBeveledBox(self:point(0, 0, z), self:point(0.175, 0.29, 0.052),
        self.h * 0.061, { aftScale = 0.86 })
    self:box(self.trim, 0, 0, z + 0.051, 0.106, 0.204, 0.017)
    for i = -2, 2 do
        self.hull:addBox(self:point(0, i * 0.073, z + 0.072), self:point(0.099, 0.015, 0.017),
            { pitch = -0.42, ao = 0.76 })
    end
    for _, sign in ipairs({ -1, 1 }) do
        local bend = { x * 0.60, sign * 0.141, z + 0.045 }
        ---@param a number[]
        ---@param b number[]
        ---@param thickness number
        local function pipe(a, b, thickness)
            self.hull:addStrut(self:point(unpack(a)), self:point(unpack(b)), thickness * self.h,
                { mirror = true, sides = 7, ao = 0.82 })
        end
        pipe({ 0.123, sign * 0.141, z + 0.027 }, bend, 0.042)
        pipe(bend, { x, y * sign, ductZ }, 0.042)
        self.trim:addPrism(self:point(unpack(bend)), self.h * 0.112,
            { axis = "x", radius = self.h * 0.065, sides = 8, mirror = true })
    end
end


-- Stepped bridge with a narrow ribbon of windows under the brow.
---@param y number
---@param z number
---@param width number
---@param offset number|nil
function Frame:bridge(y, z, width, offset)
    local x = offset or 0
    self:profile(self.hull, {
        { z - 0.22, width * 0.48, 0.09, y - 0.14, x },
        { z - 0.06, width, 0.16, y - 0.03, x },
        { z + 0.10, width * 0.82, 0.19, y, x },
        { z + 0.23, width * 0.45, 0.10, y - 0.12, x },
    })
    self:box(self.trim, x, y + 0.14, z, width * 0.86, 0.062, 0.088)
    for i = -3, 3 do
        local pane = i == 0 and 0.103 or 0.071
        self:box(self.glow, x + i * width * 0.22, y + 0.156, z - 0.09, width * pane, 0.014, 0.005)
    end
    -- Sloped armored visor with a clear sight line below the overhang.
    self:profile(self.hull, {
        { z - 0.109, width * 0.79, 0.016, y + 0.204, x },
        { z - 0.055, width * 0.92, 0.047, y + 0.219, x },
        { z + 0.058, width * 0.61, 0.054, y + 0.196, x },
        { z + 0.135, width * 0.32, 0.066, y + 0.074, x },
    })
    self.trim:addSensorMast(self:point(x, y + 0.22, z + 0.032), self.h * (0.30 + self.variant * 0.15),
        self.h * 0.033)
end

-- A framed, low-slung canopy. Only the wraparound sight line is luminous.
---@param y number
---@param z number
function Frame:canopy(y, z)
    self:profile(self.trim, {
        { z - 0.29, 0.063, 0.04, y - 0.10 }, { z - 0.09, 0.165, 0.14, y + 0.07 },
        { z + 0.09, 0.17, 0.17, y + 0.08 }, { z + 0.28, 0.10, 0.08, y - 0.06 },
    })
    self:profile(self.glow, {
        { z - 0.235, 0.082, 0.018, y + 0.022 }, { z - 0.09, 0.168, 0.042, y + 0.103 },
        { z + 0.045, 0.173, 0.024, y + 0.11 },
    })
    self:profile(self.hull, {
        { z - 0.07, 0.092, 0.035, y + 0.19 }, { z + 0.09, 0.115, 0.063, y + 0.22 },
        { z + 0.36, 0.064, 0.071, y - 0.05 },
    })
end

-- A part turned on a lathe round the line of flight: rows of distance along
-- the keel and radius (in half-heights). Rows running aft face outward, rows
-- running forward face inward, so one list can go up the inside of an open
-- bell, over its lip and back down the outside.
---@param mesh MeshBuilder
---@param x number
---@param y number
---@param rows number[][]
---@param sides integer
function Frame:lathe(mesh, x, y, rows, sides)
    ---@param row number[]
    ---@param i integer
    ---@return number[]
    local function at(row, i)
        local a = i * 2 * math.pi / sides
        local r = row[2] * self.h
        return { self.b * x + math.cos(a) * r, self.h * y + math.sin(a) * r, self.l * row[1] }
    end
    for k = 2, #rows do
        local a, b = rows[k - 1], rows[k]
        for i = 0, sides - 1 do
            mesh:addQuadSym(at(a, i), at(a, i + 1), at(b, i + 1), at(b, i), b[1] < a[1] and 0.62 or 0.9, x > 0)
        end
    end
end

-- A pipe bent smoothly through `points`, both sides of the ship unless
-- `single`, with a clamp where it passes each one between its ends. The
-- radius runs from `radius` to `last` (in half-heights).
---@param mesh MeshBuilder
---@param points number[][]
---@param radius number
---@param last number
---@param single boolean|nil
function Frame:conduit(mesh, points, radius, last, single)
    local steps = 5
    local n = #points - 1
    ---@type number[]
    local from = points[1]
    for k = 1, n do
        local p0, p1, p2, p3 = points[math.max(1, k - 1)], points[k], points[k + 1], points[math.min(n + 1, k + 2)]
        for i = 1, steps do
            local t = i / steps
            ---@type number[]
            local to = {}
            for axis = 1, 3 do -- Catmull-Rom
                local a, b, c, d = p0[axis], p1[axis], p2[axis], p3[axis]
                to[axis] = 0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t
                    + (3 * b - a - 3 * c + d) * t * t * t)
            end
            local size = radius + (last - radius) * (k - 1 + t) / n
            mesh:addStrut(self:point(unpack(from)), self:point(unpack(to)), size * self.h,
                { mirror = not single, sides = 8, ao = 0.86,
                    caps = (k == 1 and i == 1) or (k == n and i == steps) })
            if i == 1 and k > 1 then
                self.trim:addStrut(self:point(unpack(from)), self:point(unpack(to)), size * 1.3 * self.h,
                    { mirror = not single, sides = 8, ao = 0.7 })
            end
            from = to
        end
    end
end

-- A part turned on a lathe round the line from `a` to `b`: rows of distance
-- along it (0 to 1) and radius (in half-heights). Never let a row run
-- straight back over the one before it by more than the wall it makes.
---@param mesh MeshBuilder
---@param a number[]
---@param b number[]
---@param rows number[][]
---@param sides integer
---@param single boolean|nil
---@param finish number|nil
function Frame:turned(mesh, a, b, rows, sides, single, finish)
    local p, q = self:point(unpack(a)), self:point(unpack(b))
    local dx, dy, dz = q[1] - p[1], q[2] - p[2], q[3] - p[3]
    local long = math.sqrt(dx * dx + dy * dy + dz * dz)
    local wx, wy, wz = dx / long, dy / long, dz / long
    -- u is square to the line, and v to both
    ---@type number, number, number
    local ux, uy, uz = wz, 0, -wx
    if math.abs(wy) > 0.92 then ux, uy, uz = 0, -wz, wy end
    local size = math.sqrt(ux * ux + uy * uy + uz * uz)
    ux, uy, uz = ux / size, uy / size, uz / size
    local vx, vy, vz = wy * uz - wz * uy, wz * ux - wx * uz, wx * uy - wy * ux
    ---@type number[][][]
    local sections = {}
    for i, row in ipairs(rows) do
        local t, r = row[1], row[2] * self.h
        sections[i] = { { p[1] + dx * t, p[2] + dy * t, p[3] + dz * t },
            { ux * r, uy * r, uz * r }, { vx * r, vy * r, vz * r } }
    end
    mesh:addSkin(sections, sides, { mirror = not single, finish = finish })
end

-- A shroud over the duct that feeds a drive: a stepped collar, and cooling
-- fins standing on it. Takes the drive's own place and radius.
---@param x number
---@param y number
---@param lip number
---@param radius number
function Frame:cowl(x, y, lip, radius)
    local k = radius * self.h / self.l
    self:lathe(self.hull, x, y, {
        { lip - 5.0 * k, radius * 0.90 }, { lip - 4.7 * k, radius * 1.10 }, { lip - 3.7 * k, radius * 1.15 },
        { lip - 3.64 * k, radius * 1.05 }, { lip - 3.46 * k, radius * 1.05 }, { lip - 3.40 * k, radius * 1.15 },
        { lip - 2.60 * k, radius * 1.10 }, { lip - 2.50 * k, radius * 0.90 },
    }, 24)
    local cx, cy = self.b * x, self.h * y
    for i = 0, 7 do
        local a = (i + 0.5) * math.pi / 4
        local c, s = math.cos(a) * radius * self.h * 1.13, math.sin(a) * radius * self.h * 1.13
        self.trim:addStrut({ cx + c, cy + s, (lip - 4.6 * k) * self.l }, { cx + c, cy + s, (lip - 2.7 * k) * self.l },
            radius * self.h * 0.055, { mirror = x > 0, sides = 5, ao = 0.8 })
    end
end

-- A number from 0 to 1 that is always the same for the same `n`.
---@param n number
---@return number
local function chance(n)
    local s = math.sin(n * 127.1 + 311.7) * 43758.5453
    return s - math.floor(s)
end

---@alias ShipFace fun(u: number, v: number, out: number): number[]

-- A flat face to put things on: `u` runs from `a` to `b`, `v` from `a` to
-- `d`, and `out` stands off it (in half-heights). Corners run
-- counter-clockwise as seen from outside.
---@param a number[]
---@param b number[]
---@param c number[]
---@param d number[]
---@return ShipFace
function Frame:face(a, b, c, d)
    local p, q, r, s = self:point(unpack(a)), self:point(unpack(b)), self:point(unpack(c)), self:point(unpack(d))
    local ux, uy, uz = q[1] - p[1], q[2] - p[2], q[3] - p[3]
    local vx, vy, vz = s[1] - p[1], s[2] - p[2], s[3] - p[3]
    local nx, ny, nz = uy * vz - uz * vy, uz * vx - ux * vz, ux * vy - uy * vx
    local size = self.h / math.max(1e-9, math.sqrt(nx * nx + ny * ny + nz * nz))
    nx, ny, nz = nx * size, ny * size, nz * size
    ---@param u number
    ---@param v number
    ---@param out number
    ---@return number[]
    return function(u, v, out)
        local w1, w2, w3, w4 = (1 - u) * (1 - v), u * (1 - v), u * v, (1 - u) * v
        return {
            p[1] * w1 + q[1] * w2 + r[1] * w3 + s[1] * w4 + nx * out,
            p[2] * w1 + q[2] * w2 + r[2] * w3 + s[2] * w4 + ny * out,
            p[3] * w1 + q[3] * w2 + r[3] * w3 + s[3] * w4 + nz * out,
        }
    end
end

-- Armour drawn over stations along the keel, both sides at once. Each row
-- is a distance along the keel, then the points of the starboard half from
-- the top round to the bottom, as x, y pairs. Where the first point is off
-- the centreline the halves stand apart, each with its own inner wall.
---@param mesh MeshBuilder
---@param rows number[][]
---@param ao number|nil
function Frame:shell(mesh, rows, ao)
    ao = ao or 0.92
    local count = math.floor((#rows[1] - 1) / 2)
    ---@param row number[]
    ---@param i integer
    ---@return number[]
    local function at(row, i) return self:point(row[2 * i], row[2 * i + 1], row[1]) end
    for k = 2, #rows do
        local a, b = rows[k - 1], rows[k]
        for i = 1, count do
            local j = i % count + 1
            if j > 1 or a[2] > 1e-6 or b[2] > 1e-6 then
                mesh:addQuadSym(at(a, i), at(b, i), at(b, j), at(a, j), ao, true)
            end
        end
    end
    for _, side in ipairs({ 1, #rows }) do
        local row = rows[side]
        local x, y = 0, 0
        for i = 1, count do x, y = x + row[2 * i] / count, y + row[2 * i + 1] / count end
        local middle = self:point(x, y, row[1])
        for i = 1, count do
            local a, b = at(row, i), at(row, i % count + 1)
            if side == 1 then
                mesh:addTriSym(middle, a, b, ao * 0.9, true)
            else
                mesh:addTriSym(middle, b, a, ao * 0.9, true)
            end
        end
    end
end

-- The face of a shell between two of its rows and two of its points.
---@param rows number[][]
---@param k integer
---@param i integer
---@return ShipFace
function Frame:plate(rows, k, i)
    local a, b = rows[k], rows[k + 1]
    ---@param row number[]
    ---@param n integer
    ---@return number[]
    local function at(row, n) return { row[2 * n], row[2 * n + 1], row[1] } end
    return self:face(at(a, i), at(b, i), at(b, i + 1), at(a, i + 1))
end

-- A block standing on a face, narrower at its top.
---@param mesh MeshBuilder
---@param face ShipFace
---@param box number[] u, v, half its length, half its width, height
---@param taper number|nil
---@param single boolean|nil
function Frame:block(mesh, face, box, taper, single)
    local u, v, du, dv, out = unpack(box)
    local t = taper or 0.86
    ---@param su number
    ---@param sv number
    ---@return number[], number[]
    local function corner(su, sv)
        return face(u + su * du, v + sv * dv, -0.01), face(u + su * du * t, v + sv * dv * t, out)
    end
    local a, e = corner(-1, -1)
    local b, g = corner(1, -1)
    local c, h = corner(1, 1)
    local d, i = corner(-1, 1)
    mesh:addQuadSym(e, g, h, i, 0.92, not single)
    mesh:addQuadSym(a, b, g, e, 0.62, not single)
    mesh:addQuadSym(b, c, h, g, 0.62, not single)
    mesh:addQuadSym(c, d, i, h, 0.62, not single)
    mesh:addQuadSym(d, a, e, i, 0.62, not single)
end

-- Machinery scattered over a face: housings, ducts and hatches of all
-- sizes, always in the same places.
---@param face ShipFace
---@param count integer
---@param seed number
---@param size number[] half the most length and width, and the most height
---@param single boolean|nil
function Frame:clutter(face, count, seed, size, single)
    for i = 1, count do
        local n = seed * 17.3 + i * 3.7
        local grow = 0.30 + 0.70 * chance(n + 0.3) ^ 2
        local long = chance(n + 0.5) > 0.72
        local du = size[1] * grow * (long and 1.8 or 0.8)
        local dv = size[2] * grow * (long and 0.35 or 0.9)
        local u, v = du + chance(n) * (1 - 2 * du), dv + chance(n + 0.1) * (1 - 2 * dv)
        self:block(self.trim, face, { u, v, du, dv, size[3] * (0.35 + 0.65 * chance(n + 0.7)) }, 0.88, single)
    end
end

-- Lit windows in rows over a face, some decks dark, no two alike. Each is
-- far smaller than anything else on the ship: they are what gives away how
-- big it is.
---@param face ShipFace
---@param across integer
---@param decks integer
---@param seed number
---@param size number[] half the width and height of one, as shares of the face
---@param lit number|nil
---@param single boolean|nil
function Frame:windows(face, across, decks, seed, size, lit, single)
    lit = lit or 0.55
    for deck = 1, decks do
        local v = (deck - 0.5) / decks
        for i = 1, across do
            local n = seed * 31.7 + deck * 57.0 + i
            -- (whole stretches of a deck are awake or asleep together)
            local watch = chance(seed + deck * 7.1 + math.floor(i / 5) * 1.9)
            if chance(n) < lit * (watch > 0.45 and 1.35 or 0.35) then
                local u = (i - 0.5) / across
                local w = size[1] * (chance(n + 0.4) > 0.8 and 2.2 or 1)
                self.glow:addQuadSym(face(u - w, v - size[2], 0.006), face(u + w, v - size[2], 0.006),
                    face(u + w, v + size[2], 0.006), face(u - w, v + size[2], 0.006), 1, not single)
            end
        end
    end
end

-- A side of a profile between two of its rows, from the top edge to the
-- chine, or from the chine down to the bottom edge if `lower`.
---@param rows number[][]
---@param k integer
---@param lower boolean|nil
---@return ShipFace
function Frame:cheek(rows, k, lower)
    ---@param row number[]
    ---@param bottom boolean
    ---@return number[]
    local function at(row, bottom)
        local x, w, h, y = row[5] or 0, row[2], row[3], row[4] or 0
        if lower then
            if bottom then return { x + w * 0.56, y - h, row[1] } end
            return { x + w * 0.96, y - h * 0.25, row[1] }
        end
        if bottom then return { x + w, y + h * 0.15, row[1] } end
        return { x + w * 0.63, y + h, row[1] }
    end
    local a, b = rows[k], rows[k + 1]
    return self:face(at(a, false), at(b, false), at(b, true), at(a, true))
end

-- Decks of windows and scattered machinery over a face, each the same size
-- whatever the face's, so that it is the ship that looks big.
---@param face ShipFace
---@param seed number
---@param lit number|nil
---@param single boolean|nil
function Frame:inhabit(face, seed, lit, single)
    ---@param a number[]
    ---@param b number[]
    ---@return number
    local function apart(a, b) return math.sqrt((a[1] - b[1]) ^ 2 + (a[2] - b[2]) ^ 2 + (a[3] - b[3]) ^ 2) end
    local wide = apart(face(0, 0.5, 0), face(1, 0.5, 0))
    local tall = apart(face(0.5, 0, 0), face(0.5, 1, 0))
    self:windows(face, math.floor(wide / 0.045) + 1, math.floor(tall / 0.085 + 0.5) + 1, seed,
        { 0.0085 / wide, 0.0055 / tall }, lit or 0.38, single)
    self:clutter(face, math.floor(wide * tall * 7) + 2, seed + 0.5, { math.min(0.3, 0.10 / wide), math.min(0.3, 0.075 / tall), 0.016 }, single)
end

-- How far out the side of a profile is at `z` along the keel.
---@param rows number[][]
---@param z number
---@return number
local function flank(rows, z)
    for i = 2, #rows do
        local a, b = rows[i - 1], rows[i]
        if z <= b[1] or i == #rows then
            local t = math.max(0, math.min(1, (z - a[1]) / (b[1] - a[1])))
            return a[2] + (a[5] or 0) + (b[2] + (b[5] or 0) - a[2] - (a[5] or 0)) * t
        end
    end
    return rows[1][2]
end

-- Lit ports along both flanks of a profile, each standing just proud of it.
---@param rows number[][]
---@param y number
---@param first number
---@param last number
---@param count integer
---@param height number
function Frame:ports(rows, y, first, last, count, height)
    local pitch = (last - first) / math.max(1, count - 1)
    for i = 0, count - 1 do
        local z = first + i * pitch
        self:box(self.glow, flank(rows, z) - 0.004, y, z, 0.012, height, pitch * (i % 3 == 1 and 0.20 or 0.31), true)
    end
end

-- Imp, Wraith and raiders. A narrow keel between two intake trunks.
-- The raised scythes of the raiders reverse the interceptor's sweep.
---@param f ShipModelFrame
---@param kind string
local function interceptor(f, kind)
    local raider = kind == "pirate" or kind == "pirateScout"
    local stealth = kind == "wraith"
    local tip = 1.28 + 0.18 * f.variant
    local sweep = 0.48 + 0.16 * f.variant
    f:profile(f.hull, {
        { raider and -0.76 or -1.06, 0.052, 0.075, -0.14 },
        { -0.57, 0.24, 0.23, -0.055 }, { -0.20, 0.37, 0.39 },
        { 0.14, 0.35, 0.43 }, { 0.59, 0.27, 0.28, -0.04 }, { 0.82, 0.11, 0.14 },
    })
    f:canopy(0.37, -0.10)
    f:profile(f.hull, {
        { raider and -0.94 or -0.52, 0.045, 0.09, -0.16, 0.40 },
        { -0.22, 0.18, 0.22, -0.025, 0.44 }, { 0.18, 0.23, 0.36, 0, 0.49 },
        { 0.55, 0.215, 0.39, 0, 0.53 }, { 0.79, 0.17, 0.30, 0, 0.53 },
    }, true)
    -- Intake liners and running lights under the shoulder plates.
    f:profile(f.trim, {
        { -0.43, 0.062, 0.057, -0.11, 0.44 }, { -0.17, 0.107, 0.11, -0.04, 0.554 },
        { 0.26, 0.065, 0.10, 0, 0.67 }, { 0.55, 0.031, 0.055, 0, 0.70 },
    }, true)
    f:box(f.glow, 0.682, 0, -0.027, 0.027, 0.025, 0.042, true)
    f:vent(0.53, 0.38, 0.44, 0.106, 0.103, 5)
    f:drive(0.53, 0, 1.01, 0.285)
    if raider then
        local reach = kind == "pirate" and -0.92 or -0.64
        f:wing(f.hull, {
            { 0.49, 0.31, 0.19, 0, 0.26 }, { 0.91, 0.29, 0.15, 0.31, 0.17 },
            { tip, 0.15, 0.09, 0.47, -0.27 }, { tip + 0.08, 0.028, 0.04, 0.17, reach },
        })
        f:wing(f.trim, {
            { 0.53, 0.22, 0.14, -0.06, 0.34 }, { 0.81, 0.15, 0.095, -0.51, 0.16 },
            { 1.14, 0.025, 0.036, -0.81, -0.31 },
        })
        f:box(f.glow, tip + 0.08, 0.17, reach, 0.017, 0.041, 0.03, true)
    elseif stealth then
        f:wing(f.hull, {
            { 0.10, 0.84, 0.23, -0.02, -0.02 }, { 0.63, 0.46, 0.18, -0.08, 0.24 },
            { 1.12, 0.12, 0.054, -0.18, 0.70 }, { 1.26, 0.016, 0.022, -0.23, 0.96 },
        })
        f:wing(f.trim, { { 0.25, 0.23, 0.16, -0.11, 0.55 }, { 0.97, 0.06, 0.04, -0.19, 0.90 } })
        f:drive(0, 0, 0.96, 0.19)
    else
        f:wing(f.hull, {
            { 0.30, 0.34, 0.17, -0.08, 0.06 }, { 0.81, 0.28, 0.12, -0.15, 0.22 },
            { tip, 0.11, 0.05, -0.31, sweep }, { tip + 0.10, 0.04, 0.023, -0.26, sweep + 0.16 },
        })
        f:wing(f.trim, { { 0.45, 0.15, 0.11, 0, 0.45 }, { tip * 0.88, 0.04, 0.05, -0.27, sweep + 0.21 } })
        f:profile(f.trim, {
            { -0.07, 0.026, 0.054, -0.25, 1.10 }, { 0.37, 0.055, 0.11, -0.25, 1.10 },
            { 0.55, 0.04, 0.08, -0.25, 1.10 },
        }, true)
        f:box(f.glow, 1.10, -0.25, -0.07, 0.022, 0.029, 0.01, true)
        f:wing(f.hull, { { 0.54, 0.18, 0.16, 0.15, 0.55 }, { 0.81, 0.07, 0.09, 0.80, 0.80 },
            { 0.86, 0.027, 0.03, 0.90, 0.89 } })
    end
end

-- Harpy and patrol craft. A deep ventral gun carriage below widely
-- separated outrigger drives, with a second blade above each drive.
---@param f ShipModelFrame
---@param kind string
local function escort(f, kind)
    local patrol = kind == "security"
    local span = patrol and 0.82 or 1.02 + 0.12 * f.variant
    f:profile(f.hull, {
        { -1.01, 0.15, 0.15, -0.26 }, { -0.78, 0.29, 0.29, -0.19 },
        { -0.34, 0.54, 0.44, -0.09 }, { 0.05, 0.60, 0.52 },
        { 0.51, 0.49, 0.45, 0.04 }, { 0.82, 0.29, 0.32 },
    })
    -- Split cheek plates guard a recessed targeting rail.
    f:profile(f.trim, {
        { -0.94, 0.023, 0.036, -0.059, 0.092 },
        { -0.70, 0.05, 0.045, 0.131, 0.16 },
        { -0.41, 0.056, 0.039, 0.301, 0.23 },
    }, true)
    f:profile(f.trim, {
        { -1.04, 0.048, 0.08, -0.31 }, { -0.43, 0.21, 0.16, -0.49 },
        { 0.17, 0.18, 0.14, -0.51 }, { 0.58, 0.09, 0.07, -0.36 },
    })
    f:canopy(0.49, 0.03)
    f:wing(f.trim, { { 0.28, 0.46, 0.21, 0, 0.10 }, { span, 0.21, 0.19, -0.13, 0.32 } })
    f:wing(f.hull, { { 0.31, 0.30, 0.16, 0.10, -0.12 }, { span, 0.11, 0.14, -0.03, 0.15 } })
    f:profile(f.hull, {
        { patrol and -0.58 or -0.20, 0.081, 0.12, -0.08, span - 0.09 },
        { 0.12, 0.20, 0.29, -0.11, span }, { 0.53, 0.22, 0.38, -0.13, span },
        { 0.73, 0.17, 0.29, -0.13, span },
    }, true)
    f:wing(f.hull, {
        { span, 0.24, 0.18, 0.05, 0.39 }, { span + 0.19, 0.12, 0.10, 0.41, 0.50 },
        { span + 0.32, 0.046, 0.034, patrol and 1.02 or 0.64, 0.75 },
    })
    f:profile(f.trim, {
        { 0.11, 0.034, 0.052, -0.13, span + 0.187 },
        { 0.30, 0.055, 0.125, -0.13, span + 0.204 },
        { 0.64, 0.025, 0.086, -0.13, span + 0.19 },
    }, true)
    for i = 0, 4 do
        f:box(f.glow, span + 0.25 - 0.005 * i, -0.119, 0.30 + i * 0.04, 0.009, 0.048, 0.009, true)
    end
    f:brace({ 0.37, -0.25, 0.50 }, { span, -0.24, 0.57 }, 0.10)
    f:box(f.glow, span - 0.09, -0.075, patrol and -0.58 or -0.20, 0.069, 0.035, 0.008, true)
    f:vent(0, 0.49, 0.48, 0.15, 0.13, 6)
    f:drive(span, -0.13, 0.95, 0.255, "vector")
    f:drive(0, 0, 1.07, 0.33)
end

-- Line ships: a continuous dark waist between a keel and a broken
-- weather deck. The shoulders widen and move aft with displacement.
local tiers = { compact = 1, medium = 2, large = 3, ironGuard = 3 }
---@param f ShipModelFrame
---@param kind string
local function naval(f, kind)
    local tier = tiers[kind]
    local bow = 0.09 + 0.055 * tier
    local shoulder = 0.25 + tier * 0.07
    local beam = 0.65 + 0.09 * tier
    local spread = beam - 0.11
    f:profile(f.hull, {
        { -1.04, bow, 0.11, -0.17 }, { -0.61, 0.48, 0.25, -0.23 },
        { 0.09, 0.69, 0.38, -0.27 }, { shoulder, beam, 0.32, -0.26 },
        { 0.82, beam * 0.91, 0.23, -0.22 },
    })
    f:profile(f.trim, {
        { -1.01, bow, 0.08 }, { -0.61, 0.48, 0.13 }, { 0.09, 0.69, 0.17 },
        { shoulder, beam, 0.17 }, { 0.84, beam * 0.90, 0.14 },
    })
    f:profile(f.hull, {
        { -1.02, bow * 0.88, 0.065, 0.08 }, { -0.61, 0.51, 0.17, 0.19 },
        { 0.09, 0.73, 0.24, 0.26 }, { shoulder, beam * 1.04, 0.26, 0.26 },
        { 0.81, beam * 0.93, 0.16, 0.18 },
    })
    -- Keel battery, stepped prow plates and a raised command spine.
    f:profile(f.hull, {
        { -0.86, 0.086, 0.049, 0.21 }, { -0.29, 0.17, 0.11, 0.38 },
        { 0.36, 0.26, 0.13, 0.56 }, { 0.74, 0.19, 0.14, 0.45 },
    })
    f:bridge(0.70, 0.38, 0.25)
    f:vent(0, 0.59, 0.655, 0.11, 0.072, 5)
    -- The battery's hydraulic lines rise with the spine. Their housings
    -- close over the pipe ends ahead of the guns and at the bridge.
    f:brace({ 0.072, 0.383, -0.56 }, { 0.112, 0.512, -0.25 }, 0.026)
    f:brace({ 0.112, 0.512, -0.25 }, { 0.131, 0.638, 0.17 }, 0.026)
    f:profile(f.trim, {
        { -0.78, 0.023, 0.029, 0.282 }, { -0.43, 0.065, 0.049, 0.428 },
        { 0.05, 0.073, 0.075, 0.573 }, { 0.23, 0.042, 0.041, 0.645 },
    })
    for _, z in ipairs({ -0.55, -0.26, 0.16 }) do
        local y = z < -0.29 and 0.49 + (z + 0.29) * 0.405 or 0.49 + (z + 0.29) * 0.308
        f.hull:addBeveledBox(f:point(0, y + 0.022, z), f:point(0.15 + z * 0.11, 0.068, 0.023),
            f.h * 0.026)
    end
    f:profile(f.hull, {
        { 0.01 - tier * 0.09, 0.036, 0.095, -0.02, 0.56 },
        { 0.29, 0.18, 0.39, -0.06, spread }, { 0.58, 0.24, 0.45, -0.06, spread },
        { 0.85, 0.20, 0.32, -0.06, spread },
    }, true)
    for i = 0, 3 + tier do
        local z = 0.39 + 0.42 * i / (3 + tier)
        local x = spread + 0.19 - math.abs(z - 0.58) * 0.19
        f:box(f.trim, x, -0.04, z, 0.071, 0.17, 0.023, true)
        if i ~= 1 and i ~= 4 then
            f:box(f.glow, x + 0.072, -0.01, z, 0.005, 0.043, 0.007, true)
        end
    end
    for i = 0, 12 do
        local z = -0.59 + i * 0.049
        local x = 0.49 + 0.30 * (z + 0.61)
        if i ~= 3 and i ~= 8 and i ~= 9 then
            f:box(f.glow, x, 0.017, z, 0.012, 0.011, i % 3 == 0 and 0.006 or 0.012, true)
        end
    end
    if tier == 1 then
        f:wing(f.hull, { { 0.55, 0.28, 0.12, 0.04, 0.40 }, { 1.20, 0.06, 0.05, -0.56, 0.71 } })
    elseif tier == 2 then
        f:wing(f.hull, { { 0.38, 0.33, 0.21, 0.08, 0.31 }, { 0.75, 0.16, 0.14, 0.62, 0.48 },
            { 0.86, 0.04, 0.07, 1.04, 0.59 } })
    else
        -- Split forecastle and two additional engines on the upper tier.
        f:profile(f.hull, {
            { -1.10, 0.054, 0.107, 0.01, bow }, { -0.72, 0.125, 0.20, 0.015, 0.42 },
            { -0.32, 0.105, 0.26, 0.03, 0.51 }, { -0.11, 0.064, 0.12, 0.01, 0.56 },
        }, true)
        f:profile(f.hull, {
            { 0.20, 0.095, 0.15, 0.36, 0.45 }, { 0.55, 0.17, 0.25, 0.39, 0.46 },
            { 0.84, 0.15, 0.24, 0.32, 0.46 },
        }, true)
        f:drive(0.46, 0.32, 1.00, 0.211, "blade")
        f:vent(0.46, 0.612, 0.604, 0.088, 0.079, 5)
    end
    f:drive(spread, -0.06, 1.04, 0.286)
    f:drive(0, 0, 1.10, 0.38)
end

-- Freight train with armored saddle tanks and exposed locking bands.
---@param f ShipModelFrame
---@param kind string
local function freighter(f, kind)
    local bulk = kind == "behemoth"
    local fast = kind == "pirateMerchant" or kind == "blockadeRunner"
    local count = bulk and 5 or fast and 2 or 3
    f:profile(f.hull, {
        { -1.01, 0.22, 0.20, 0.04 }, { -0.84, 0.52, 0.47, 0.01 },
        { -0.60, 0.32, 0.33 }, { 0.42, 0.32, 0.36 },
        { 0.63, 0.84, 0.53 }, { 0.86, 0.73, 0.39 },
    })
    f:bridge(0.56, -0.75, 0.25)
    f:profile(f.trim, {
        { -0.72, 0.16, 0.14, 0.30 }, { 0.57, 0.16, 0.15, 0.38 },
    })
    local step = 1.12 / count
    local height = bulk and 0.77 or fast and 0.38 or 0.57
    for i = 1, count do
        local z = -0.64 + step * (i - 0.5)
        f.hull:addBeveledBox(f:point(0.60, -0.035, z), f:point(0.38, height, step * 0.46),
            0.15 * f.b, { mirror = true, ao = i % 2 == 0 and 0.80 or 0.97 })
        for _, sign in ipairs({ -1, 1 }) do
            f.trim:addBeveledBox(f:point(0.60, -0.035, z + sign * step * 0.30),
                f:point(0.397, height + 0.032, step * 0.042), 0.14 * f.b, { mirror = true, ao = 0.55 })
        end
        f:box(f.trim, 0.98, 0.02, z, 0.012, 0.145, step * 0.16, true)
        f:box(f.glow, 0.995, 0.09, z, 0.005, 0.016, step * 0.09, true)
    end
    if fast then
        f:wing(f.hull, { { 0.45, 0.35, 0.16, 0, 0.46 }, { 1.39, 0.054, 0.064, -0.34, 0.89 } })
    end
    f:drive(0.54, 0, 1.07, 0.33)
    f:drive(0, -0.10, 1.03, 0.24)
end

-- Salvage tugs and ore cutters have an open maw between hydraulic arms.
---@param f ShipModelFrame
---@param kind string
local function industrial(f, kind)
    local barge = kind == "scarab"
    local tug = kind == "worker" or kind == "hiredWorker"
    local reach = tug and -0.84 or -1.04
    local jaw = barge and 0.74 or 0.61
    f:profile(f.hull, {
        { -0.59, 0.23, 0.15, 0.08 }, { -0.36, 0.43, 0.39, 0.07 },
        { 0.08, 0.78, 0.57 }, { 0.49, 0.86, 0.56 }, { 0.80, 0.71, 0.43 },
    })
    f:bridge(0.62, -0.06, 0.30)
    f:profile(f.hull, {
        { reach + 0.12, 0.11, 0.17, -0.11, jaw }, { -0.42, 0.19, 0.30, -0.11, jaw },
        { -0.06, 0.27, 0.44, -0.035, 0.64 }, { 0.52, 0.23, 0.40, 0, 0.68 },
        { 0.82, 0.18, 0.32, 0, 0.58 },
    }, true)
    f:brace({ jaw - 0.12, -0.20, reach + 0.10 }, { 0.38, -0.22, -0.07 }, 0.087)
    f:brace({ jaw, 0.045, reach + 0.10 }, { 0.68, 0.36, -0.06 }, 0.064)
    f.trim:addPrism(f:point(jaw, -0.11, reach + 0.107), f.l * 0.23,
        { radiusA = f.h * 0.40, radiusB = f.h * 0.29, mirror = true, sides = 10 })
    f.glow:addPrism(f:point(jaw, -0.11, reach), f.l * 0.024, { radius = f.h * 0.235, mirror = true })
    for i = -1, 1 do
        f:box(f.trim, jaw + i * 0.11, -0.11, reach - 0.02, 0.024, 0.23, 0.017, true)
    end
    if tug then
        f:wing(f.hull, { { 0.49, 0.20, 0.22, 0, 0.26 }, { 1.05, 0.13, 0.46, 0, 0.27 } })
        f:drive(0, 0, 1.03, 0.26)
    else
        for i = 0, barge and 2 or 1 do
            local z = 0.16 + 0.21 * i
            f.hull:addPrism(f:point(0.50, 0.03, z), f.h * 1.19, {
                axis = "y", radius = f.l * 0.10, sides = 8, mirror = true,
            })
            f.trim:addPrism(f:point(0.50, 0.63, z), f.h * 0.09, {
                axis = "y", radius = f.l * 0.085, mirror = true,
            })
        end
    end
    if barge then
        f:manifold(0.824, 0.49, 0.247, 0.885)
        f:drive(0.49, 0.247, 1.01, 0.198)
        f:drive(0.49, -0.247, 1.01, 0.198)
    else
        if not tug then f:manifold(0.818, 0.55, 0.14, 0.875) end
        f:drive(0.55, 0, 1.06, 0.31)
    end
end

-- Phoenix: forward scoops flare into two staggered, ribbed collector sails.
---@param f ShipModelFrame
local function harvester(f)
    f:profile(f.hull, {
        { -0.87, 0.12, 0.19, -0.18 }, { -0.32, 0.36, 0.40 },
        { 0.18, 0.43, 0.52 }, { 0.53, 0.32, 0.45 }, { 0.85, 0.18, 0.29 },
    })
    f:bridge(0.56, 0.14, 0.21)
    for _, sign in ipairs({ -1, 1 }) do
        local tip = sign > 0 and 1.14 or 0.89
        f:wing(f.hull, {
            { 0.21, 0.48, 0.16, 0.10 * sign, 0.01 }, { 0.61, 0.39, 0.12, 0.40 * sign, -0.24 },
            { tip, 0.10, 0.051, sign * 0.92, -0.91 },
        })
        for i = -1, 1 do
            f:brace({ 0.61, sign * 0.51, -0.24 + i * 0.24 }, { tip, sign * 0.93, -0.91 + i * 0.057 }, 0.038)
        end
        f:box(f.glow, tip, sign * 0.92, -0.95, 0.012, 0.042, 0.048, true)
    end
    f:wing(f.trim, { { 0.24, 0.31, 0.20, -0.02, 0.24 }, { 0.59, 0.19, 0.24, 0, 0.35 } })
    f:drive(0.51, 0, 0.69, 0.21)
    f:drive(0, 0, 1.05, 0.28)
end

-- Segmented field coils. Dark continuous conduit behind spaced ceramic
-- shoes, with a thin luminous inner winding.
---@param f ShipModelFrame
---@param z number
---@param radius number
---@param count integer
local function coil(f, z, radius, count)
    local r = radius * f.b
    local c = f:point(0, 0, z)
    f.trim:addTorus(c, r, r * 0.09, { axis = "z", ringSegs = count * 4, tubeSegs = 4, minorRy = r * 0.13 })
    f.glow:addTorus(c, r * 0.93, r * 0.027, { axis = "z", ringSegs = count * 4, tubeSegs = 4 })
    for i = 0, count - 1 do
        local angle = i * 2 * math.pi / count
        f.hull:addTorus(c, r * 1.03, r * 0.131, {
            axis = "z", ringSegs = 6, tubeSegs = 4, minorRy = r * 0.19,
            arcStart = angle + 0.34 / count, arcEnd = angle + 5.94 / count,
        })
    end
    for _, sign in ipairs({ -1, 1 }) do
        f:brace({ 0.16, 0.05 * sign, z + 0.067 },
            { radius * 0.78, radius * f.b / f.h * 0.62 * sign, z }, 0.082)
    end
end

---@param f ShipModelFrame
---@param kind string
local function extractor(f, kind)
    local planet = kind == "jormungandr"
    local reach = ShipModels.BOW_MUZZLE[kind]
    local body = {
        { -0.45, 0.23, 0.24 }, { -0.22, 0.56, 0.41 }, { 0.18, 0.69, 0.56 },
        { 0.58, 0.77, 0.64 }, { 0.79, 0.61, 0.44 },
    }
    f:profile(f.hull, body)
    f:bridge(0.75, 0.49, 0.28)
    f.trim:addPrism(f:point(0, 0, -reach * 0.5 + 0.01), f.l * (reach - 0.02),
        { radiusA = f.b * 0.12, radiusB = f.b * 0.225, sides = 12 })
    f.glow:addPrism(f:point(0, 0, -reach + 0.015), f.l * 0.03, { radius = f.b * 0.088 })
    local count = planet and 5 or 3
    for i = 1, count do
        local z = -1.025 + 0.59 * (i - 1) / (count - 1)
        local r = f.b * (0.18 + i * 0.029)
        f.hull:addPrism(f:point(0, 0, z), f.l * 0.067, { radiusA = r * 0.79, radiusB = r })
        f.glow:addPrism(f:point(0, 0, z + 0.036), f.l * 0.012, { radius = r * 0.88 })
    end
    -- Wide, level shelves clear the forward capital barbettes and the coils.
    local shelf = {
        { -0.42, 0.12, 0.09, 0.14, 0.34 }, { -0.34, 0.25, 0.19, 0.29, 0.34 },
        { -0.12, 0.26, 0.21, 0.31, 0.34 }, { -0.06, 0.15, 0.13, 0.19, 0.34 },
    }
    f:profile(f.hull, shelf, true)
    coil(f, planet and 0.215 or 0.30, 0.99, 8)
    if planet then coil(f, 0.42, 1.05, 8) end
    local pod = {
        { 0.27, 0.087, 0.25, 0, 0.68 }, { 0.48, 0.18, 0.47, 0, 0.68 },
        { 0.76, 0.17, 0.39, 0, 0.65 },
    }
    f:profile(f.hull, pod, true)
    if planet then
        for k = 1, 4 do
            f:inhabit(f:cheek(body, k), k, 0.44)
            f:inhabit(f:cheek(body, k, true), k + 10, 0.44)
        end
        for k = 1, 2 do
            f:inhabit(f:cheek(shelf, k), k + 20)
            f:inhabit(f:cheek(pod, k), k + 30, 0.44)
            f:inhabit(f:cheek(pod, k, true), k + 40, 0.44)
        end
        f:cowl(0.45, 0, 1.00, 0.27)
        f:cowl(0, -0.19, 1.03, 0.24)
    end
    f:drive(0.45, 0, planet and 1.00 or 0.95, planet and 0.27 or 0.30)
    f:drive(0, -0.19, planet and 1.03 or 0.92, 0.24)
end

-- Sphinx and the autonomous scout use a faceted sensor head, with an
-- array of small lenses and articulated feelers around the main optic.
---@param f ShipModelFrame
---@param kind string
local function survey(f, kind)
    local drone = kind == "drone"
    f:profile(f.hull, {
        { -0.83, 0.21, 0.39 }, { -0.53, 0.48, 0.67 }, { -0.24, 0.52, 0.57 },
        { 0.11, 0.24, 0.36 }, { 0.68, 0.21, 0.27 }, { 0.83, 0.14, 0.20 },
    })
    f.trim:addPrism(f:point(0, 0, -0.82), f.l * 0.14, { radius = f.h * 0.40, sides = 12 })
    f.glow:addPrism(f:point(0, 0, -0.89), f.l * 0.04, { radius = f.h * 0.27, sides = 12 })
    for i = -1, 1 do
        f.glow:addPrism(f:point(0.225, i * 0.19, -0.77), f.l * 0.10,
            { radius = f.h * 0.076, mirror = true })
    end
    for _, sign in ipairs({ -1, 1 }) do
        f:wing(f.hull, {
            { 0.28, 0.23, 0.17, 0.12 * sign, -0.43 }, { 0.67, 0.13, 0.11, 0.52 * sign, -0.28 },
            { 0.82, 0.058, 0.06, 0.43 * sign, drone and 0.25 or -0.05 },
        })
        local joint = { 0.54, 0.82 * sign, 0.57 }
        f:brace({ 0.29, 0.35 * sign, -0.30 }, joint, 0.068)
        f:brace(joint, { 0.36, 0.54 * sign, 0.96 }, 0.041)
        f:box(f.glow, 0.36, 0.54 * sign, 0.96, 0.018, 0.039, 0.021, true)
    end
    if drone then
        f:wing(f.hull, { { 0.14, 0.19, 0.14, 0, 0.22 }, { 0.64, 0.11, 0.084, 0.06, 0.26 } })
    else
        f:wing(f.hull, {
            { 0.10, 0.20, 0.17, 0.14, 0.12 }, { 0.55, 0.17, 0.125, 0.13, 0.16 },
            { 0.74, 0.10, 0.08, 0.10, 0.19 },
        })
        coil(f, 0.37, 0.86, 6)
        f:bridge(0.67, -0.37, 0.20)
    end
    f:drive(0, 0, 0.99, 0.25)
end

-- Two twin-hull ships, each built around a different payload.
---@param f ShipModelFrame
---@param kind string
local function twin(f, kind)
    local rail = kind == "basilisk"
    local x = rail and 0.40 or 0.58
    local width = rail and 0.22 or 0.39
    f:profile(f.hull, {
        { rail and -0.42 or -0.66, 0.21, 0.14, -0.13 }, { -0.23, 0.59, 0.26, -0.04 },
        { 0.34, 0.76, 0.45 }, { 0.76, 0.48, 0.38 }, { 0.86, 0.29, 0.26 },
    })
    f:profile(f.hull, {
        { -1.02, width * (rail and 0.32 or 0.71), rail and 0.14 or 0.31, -0.08, x },
        { -0.58, width, 0.40, -0.02, x }, { -0.01, width, 0.49, 0, x },
        { 0.54, width, 0.52, 0, x }, { 0.83, width * 0.84, 0.36, -0.04, x },
    }, true)
    if rail then
        f:profile(f.trim, {
            { -1.12, 0.065, 0.11, 0, 0.29 }, { -0.39, 0.098, 0.22, 0, 0.23 },
            { 0.06, 0.11, 0.22, 0, 0.18 },
        }, true)
        -- Accelerator coils nest inside the booms, with a coolant return
        -- on top and a pair of heat exchangers downstream of the gun beds.
        f:brace({ 0.29, 0.096, -1.10 }, { 0.23, 0.221, -0.39 }, 0.036)
        for i, z in ipairs({ -1.044, -0.89, -0.685, -0.553, -0.421 }) do
            local t = (z + 1.12) / 0.73
            local cx = 0.29 - t * 0.06
            f.hull:addBeveledBox(f:point(cx, 0, z), f:point(0.081 + t * 0.032, 0.157 + t * 0.11,
                i == 2 and 0.048 or 0.028), f.h * 0.054, { mirror = true })
            f:box(f.glow, cx - 0.082 - t * 0.032, 0, z, 0.006, 0.087, 0.012, true)
        end
        f:vent(x, 0.51, 0.412, 0.091, 0.097, 5)
        f:brace({ 0.401, 0.505, 0.50 }, { 0.401, 0.384, 0.735 }, 0.043)
        f:wing(f.hull, { { 0.40, 0.34, 0.19, 0, 0.39 }, { 0.96, 0.13, 0.10, -0.30, 0.68 } })
        f:bridge(0.56, 0.34, 0.22)
        f:drive(x, 0, 1.04, 0.32)
    else
        f:bridge(0.55, 0.27, 0.24)
        for i = 0, 3 do
            local z = -0.71 + i * 0.39
            f.hull:addBeveledBox(f:point(0.86, 0, z), f:point(0.19, 0.41, 0.175),
                f.h * 0.19, { mirror = true, aftScale = 0.79 })
            f:box(f.trim, 1.022, 0, z, 0.029, 0.128, 0.113, true)
            f:box(f.glow, 1.055, 0, z, 0.006, 0.024, 0.085, true)
        end
        f:vent(x, 0.51, 0.42, 0.14, 0.15, 6)
        f:manifold(0.865, x, 0.225, 0.89)
        f:drive(x, 0.225, 1.01, 0.181)
        f:drive(x, -0.225, 1.01, 0.181)
    end
end

-- Wisp: a needle on two long drive trunks. One crate rides in a belly
-- cradle, and everything else was left behind to save weight.
---@param f ShipModelFrame
local function courier(f)
    f:profile(f.hull, {
        { -1.10, 0.03, 0.05, -0.08 }, { -0.74, 0.15, 0.20, -0.04 }, { -0.30, 0.27, 0.38, 0.03 },
        { 0.20, 0.25, 0.42, 0.08 }, { 0.70, 0.17, 0.30, 0.10 }, { 0.92, 0.08, 0.14, 0.10 },
    })
    f:profile(f.trim, { { -1.05, 0.012, 0.02, -0.01 }, { -0.60, 0.05, 0.03, 0.19 }, { -0.36, 0.05, 0.03, 0.30 } })
    f:canopy(0.40, -0.18)
    -- A spine fairs the canopy into the tail, between two coolant lines
    f:profile(f.hull, {
        { 0.10, 0.05, 0.05, 0.50 }, { 0.30, 0.085, 0.09, 0.51 }, { 0.62, 0.07, 0.10, 0.42 }, { 0.88, 0.03, 0.05, 0.27 },
    })
    f:brace({ 0.13, 0.47, 0.16 }, { 0.11, 0.40, 0.56 }, 0.035)
    f:brace({ 0.11, 0.40, 0.56 }, { 0.06, 0.24, 0.84 }, 0.035)
    -- Drive trunks, half the ship's length, each breathing through a scoop
    local trunk = {
        { -0.36, 0.105, 0.19, -0.02, 0.56 }, { -0.12, 0.18, 0.32, 0, 0.58 }, { 0.30, 0.22, 0.42, 0.02, 0.60 },
        { 0.74, 0.21, 0.40, 0.02, 0.60 }, { 0.90, 0.17, 0.33, 0.02, 0.60 },
    }
    f:profile(f.hull, trunk, true)
    f:lathe(f.trim, 0.56, -0.02, {
        { -0.352, 0.03 }, { -0.352, 0.15 }, { -0.41, 0.17 }, { -0.43, 0.20 }, { -0.42, 0.235 }, { -0.33, 0.25 },
    }, 16)
    f.trim:addPrism(f:point(0.56, -0.02, -0.40), f.l * 0.10, { radiusA = f.h * 0.012, radiusB = f.h * 0.085,
        sides = 12, mirror = true })
    f:ports(trunk, 0.05, 0.02, 0.50, 7, 0.045)
    f:box(f.trim, 0.815, -0.13, 0.30, 0.012, 0.030, 0.30, true)
    f:vent(0.60, 0.44, 0.46, 0.10, 0.16, 6)
    -- Pylons: a broad one ahead, and pumps between the drives
    f:wing(f.hull, { { 0.16, 0.24, 0.17, 0.08, 0.06 }, { 0.50, 0.19, 0.13, 0.02, 0.10 } })
    f:wing(f.trim, { { 0.16, 0.05, 0.22, 0.08, -0.04 }, { 0.48, 0.04, 0.17, 0.02, 0.02 } })
    f:wing(f.hull, { { 0.10, 0.10, 0.12, 0.10, 0.64 }, { 0.50, 0.11, 0.14, 0.04, 0.66 } })
    f:manifold(0.83, 0.60, 0.10, 0.86)
    -- Canards forward, blades aft
    f:wing(f.hull, { { 0.14, 0.12, 0.08, -0.02, -0.62 }, { 0.62, 0.035, 0.03, -0.12, -0.44 } })
    f:wing(f.hull, { { 0.72, 0.24, 0.12, 0.12, 0.52 }, { 1.05, 0.12, 0.08, 0.72, 0.76 }, { 1.18, 0.03, 0.03, 1.10, 0.96 } })
    f:wing(f.hull, { { 0.72, 0.16, 0.10, -0.12, 0.58 }, { 0.96, 0.05, 0.05, -0.62, 0.78 } })
    f:box(f.glow, 1.18, 1.10, 0.95, 0.012, 0.035, 0.028, true)
    -- The crate, strapped into its cradle
    f.hull:addBeveledBox(f:point(0, -0.72, 0.10), f:point(0.26, 0.30, 0.22), 0.06 * f.h, { ao = 0.95 })
    for _, z in ipairs({ -0.03, 0.10, 0.23 }) do
        f.trim:addBeveledBox(f:point(0, -0.72, z), f:point(0.275, 0.325, 0.013), 0.07 * f.h, { ao = 0.7 })
        f:box(f.trim, 0.279, -0.62, z, 0.016, 0.06, 0.020, true)
    end
    f:box(f.trim, 0, -0.39, 0.10, 0.13, 0.05, 0.27)
    f:brace({ 0.16, -0.10, -0.12 }, { 0.22, -0.52, -0.06 }, 0.05)
    f:brace({ 0.16, -0.10, 0.34 }, { 0.22, -0.52, 0.27 }, 0.05)
    f:drive(0.60, 0.02, 1.10, 0.36, "vector")
end

-- Banshee: a throat between two fans of tuned aerials, spread from the wrist
-- of each boom like the fingers of a bat's wing.
---@param f ShipModelFrame
local function jammer(f)
    local body = {
        { -0.46, 0.10, 0.20 }, { -0.28, 0.24, 0.46 }, { 0.12, 0.31, 0.60, 0.04 },
        { 0.56, 0.25, 0.48, 0.02 }, { 0.84, 0.15, 0.28 },
    }
    f:profile(f.hull, body)
    f:canopy(0.58, 0.12)
    -- The horn: a corrugated bell, open to a lit throat
    f:lathe(f.trim, 0, -0.06, {
        { -0.50, 0.04 }, { -0.50, 0.17 }, { -0.57, 0.20 }, { -0.575, 0.26 }, { -0.635, 0.29 }, { -0.64, 0.35 },
        { -0.70, 0.39 }, { -0.705, 0.45 }, { -0.775, 0.52 }, { -0.79, 0.57 },
    }, 24)
    f:lathe(f.hull, 0, -0.06, {
        { -0.79, 0.57 }, { -0.80, 0.61 }, { -0.785, 0.65 }, { -0.745, 0.65 }, { -0.735, 0.58 }, { -0.62, 0.43 },
        { -0.52, 0.34 }, { -0.36, 0.31 },
    }, 24)
    f.glow:addPrism(f:point(0, -0.06, -0.505), f.l * 0.016, { radius = f.h * 0.115, sides = 16 })
    for i = 0, 5 do -- stays, from the lip to the collar
        local a = (i + 0.5) * math.pi / 3
        local c, d = math.cos(a) * f.h, math.sin(a) * f.h
        f.trim:addStrut({ c * 0.62, d * 0.62 - 0.06 * f.h, -0.755 * f.l }, { c * 0.40, d * 0.40 - 0.06 * f.h, -0.40 * f.l },
            f.h * 0.032, { sides = 6 })
    end
    f:lathe(f.trim, 0, -0.06, { { -0.45, 0.30 }, { -0.44, 0.44 }, { -0.39, 0.44 }, { -0.38, 0.30 } }, 16)
    -- Arm that carries the aerials. Its leading edge runs out flush with the
    -- housing of the first one.
    f:wing(f.hull, {
        { 0.12, 0.34, 0.24, 0, 0.14 }, { 0.42, 0.265, 0.20, 0.04, 0.065 },
        { 0.64, 0.186, 0.16, 0.08, -0.086 }, { 0.76, 0.084, 0.13, 0.10, -0.193 },
    })
    -- Each aerial: a housing in the arm's edge, a stiff lower mast, insulators,
    -- and a thin whip with a lamp at its end. Rows are the root, the bearing
    -- (degrees from dead ahead, outboard) and the length in half-beams. The
    -- leading one stands square to the hull; each one inboard of it points
    -- further astern, and its whip bends further aft.
    for _, tine in ipairs({
        { 0.765, -0.245, 90, 0.67 }, { 0.755, -0.155, 107, 0.66 }, { 0.725, -0.06, 124, 0.64 },
        { 0.670, 0.03, 141, 0.64 }, { 0.600, 0.11, 158, 0.70 },
    }) do
        local root = f:point(tine[1], 0.02 + 0.09 * tine[1], tine[2])
        local mast, whip = math.rad(tine[3]), math.rad(tine[3] + (tine[3] - 90) * 0.12)
        local reach = tine[4] * f.b
        ---@param from number[]
        ---@param bearing number
        ---@param distance number
        ---@return number[]
        local function along(from, bearing, distance)
            return { from[1] + math.sin(bearing) * distance, from[2], from[3] - math.cos(bearing) * distance }
        end
        local joint = along(root, mast, reach * 0.46)
        local tip = along(joint, whip, reach * 0.54)
        f.hull:addBeveledBox(along(root, mast, f.l * 0.02), { f.b * 0.043, f.h * 0.155, f.l * 0.09 }, f.h * 0.04,
            { mirror = true, foreScale = 0.72, yaw = -mast })
        f.hull:addStrut(root, joint, f.h * 0.058, { mirror = true, sides = 8 })
        f.trim:addStrut(joint, tip, f.h * 0.031, { mirror = true, sides = 6, ao = 0.95 })
        for i = 0, 2 do
            f.trim:addPrism(along(joint, whip, f.l * 0.022 * i), f.l * 0.011, { radius = f.h * (0.092 - i * 0.012),
                sides = 10, mirror = true, ao = 0.9, yaw = -whip })
        end
        f.trim:addPrism(along(tip, whip, f.l * -0.03), f.l * 0.018, { radius = f.h * 0.055, sides = 8, mirror = true,
            yaw = -whip })
        f.glow:addPrism(along(tip, whip, f.l * 0.012), f.l * 0.026, { radiusA = f.h * 0.014, radiusB = f.h * 0.040,
            sides = 8, mirror = true, yaw = -whip })
    end
    -- The bus that feeds them, along the arm
    f:conduit(f.trim, { { 0.27, 0.22, 0.10 }, { 0.44, 0.28, 0.05 }, { 0.62, 0.28, -0.06 }, { 0.73, 0.25, -0.19 } }, 0.040, 0.030)
    f:ports(body, 0.04, -0.12, 0.40, 6, 0.030)
    -- Dorsal and ventral stabilisers
    f:profile(f.hull, { { 0.18, 0.02, 0.10, 0.66 }, { 0.54, 0.035, 0.36, 0.86 }, { 0.90, 0.025, 0.24, 1.12 } })
    f:profile(f.hull, { { 0.24, 0.02, 0.08, -0.55 }, { 0.58, 0.03, 0.22, -0.70 }, { 0.84, 0.02, 0.12, -0.82 } })
    f:box(f.glow, 0, 1.36, 0.895, 0.010, 0.022, 0.018)
    f:profile(f.hull, { { 0.10, 0.07, 0.20, 0, 0.42 }, { 0.40, 0.13, 0.33, 0, 0.42 }, { 0.80, 0.085, 0.21, 0, 0.42 } }, true)
    f:vent(0.42, 0.33, 0.46, 0.065, 0.11, 6)
    f:manifold(0.80, 0.42, 0.10, 0.76)
    f:drive(0.42, 0, 0.95, 0.17, "impeller")
end

-- Gargoyle: a hunched shell with four arms, each ending in a gun platform.
-- It perches: lift nozzles under every platform hold it still, and the two
-- after ones carry drives of their own.
---@param f ShipModelFrame
local function sentinel(f)
    local body = {
        { -0.80, 0.18, 0.18, -0.26 }, { -0.52, 0.38, 0.40, -0.10 }, { -0.08, 0.52, 0.60, 0.08 },
        { 0.40, 0.46, 0.54, 0.16 }, { 0.76, 0.28, 0.32, 0.10 },
    }
    f:profile(f.hull, body)
    -- Overlapping back plates, each with its after edge lifted over the next
    for i, plate in ipairs({ { -0.50, 0.33, 0.27 }, { -0.24, 0.42, 0.52 }, { 0.03, 0.45, 0.64 }, { 0.30, 0.41, 0.64 } }) do
        local z, w, y = plate[1], plate[2], plate[3]
        f:profile(f.hull, {
            { z, w * 0.80, 0.05, y - 0.02 }, { z + 0.045, w * 0.97, 0.13, y + 0.03 },
            { z + 0.235, w * 1.04, 0.14, y + 0.09 }, { z + 0.275, w * 0.98, 0.09, y + 0.10 },
        })
        f:box(f.trim, 0, y + 0.06, z + 0.285, w * 0.80, 0.055, 0.020)
        f:box(f.trim, w * 0.72, y + 0.19, z + 0.13, 0.030, 0.045, 0.060, true)
        if i == 2 then f:box(f.glow, 0, y + 0.225, z + 0.10, 0.10, 0.012, 0.010) end
    end
    -- Brow and two eyes
    f:profile(f.hull, { { -0.90, 0.20, 0.05, 0.02 }, { -0.66, 0.36, 0.09, 0.22 }, { -0.44, 0.30, 0.08, 0.40 } })
    f:box(f.trim, 0, -0.08, -0.775, 0.19, 0.09, 0.03)
    f:box(f.glow, 0.105, -0.055, -0.805, 0.058, 0.022, 0.006, true)
    f:profile(f.hull, { { -0.86, 0.10, 0.05, -0.33 }, { -0.70, 0.20, 0.10, -0.40 }, { -0.36, 0.22, 0.10, -0.56 } })
    -- Ventral keel, with its own row of cooling slots
    f:profile(f.trim, { { -0.30, 0.10, 0.10, -0.50 }, { 0.10, 0.20, 0.16, -0.56 }, { 0.52, 0.14, 0.12, -0.42 } })
    f:ports(body, 0.06, 0.02, 0.24, 3, 0.035)
    for _, s in ipairs({ -1, 1 }) do
        local fore = s < 0
        local z, y = fore and -0.46 or 0.56, fore and -0.28 or 0.02
        local root = fore and -0.16 or 0.30
        f:wing(f.hull, {
            { 0.30, 0.17, 0.26, 0.02, root }, { 0.62, 0.12, 0.20, y * 0.4 + 0.18, (root + z) * 0.5 },
            { 0.88, 0.13, 0.18, y, z },
        })
        -- An elbow joint, and the ram that works it
        local bend = { 0.62, y * 0.4 + 0.18, (root + z) * 0.5 }
        f.trim:addPrism(f:point(unpack(bend)), f.l * 0.19, { radius = f.h * 0.235, sides = 12, mirror = true })
        f:brace({ 0.36, -0.22, root }, { 0.84, y - 0.10, z }, 0.055)
        f:brace({ 0.36, -0.22, root }, { 0.60, (y - 0.32) * 0.5, (root + z) * 0.5 }, 0.085)
        -- Gun platform at the wrist, with a lift nozzle under it
        f.trim:addPrism(f:point(0.92, y, z), f.h * 0.42, { axis = "y", radius = f.b * 0.20, sides = 16, mirror = true })
        f.hull:addPrism(f:point(0.92, y + 0.20, z), f.h * 0.16, { axis = "y", radiusA = f.b * 0.23, radiusB = f.b * 0.17,
            sides = 16, mirror = true })
        f.hull:addPrism(f:point(0.92, y - 0.15, z), f.h * 0.11, { axis = "y", radius = f.b * 0.215, sides = 16, mirror = true })
        f.trim:addPrism(f:point(0.92, y - 0.30, z), f.h * 0.20, { axis = "y", radiusA = f.b * 0.135, radiusB = f.b * 0.10,
            sides = 16, mirror = true, capA = false })
        for _, side in ipairs({ -1, 1 }) do
            f.glow:addTorus(f:point(side * 0.92, y - 0.02, z), f.b * 0.201, f.b * 0.005,
                { axis = "y", ringSegs = 24, tubeSegs = 4 })
            f.trim:addTorus(f:point(side * 0.92, y - 0.40, z), f.b * 0.128, f.b * 0.016,
                { axis = "y", ringSegs = 16, tubeSegs = 6 })
            f.glow:addPrism(f:point(side * 0.92, y - 0.24, z), f.h * 0.02, { axis = "y", radius = f.b * 0.075, sides = 16 })
        end
        for i = 0, 5 do -- shoes round the platform
            local a = (i + 0.5) * math.pi / 3
            f.trim:addBox({ f.b * (0.92 + 0.207 * math.cos(a)), f.h * (y + 0.07), f.l * z + f.b * 0.207 * math.sin(a) },
                { f.b * 0.020, f.h * 0.06, f.b * 0.038 }, { yaw = -a, mirror = true, ao = 0.75 })
        end
    end
    f:vent(0, 0.53, 0.66, 0.16, 0.08, 5)
    f:manifold(0.76, 0.30, 0.08, 0.72)
    f:drive(0.92, 0.02, 0.98, 0.18, "bell")
    f:drive(0.30, 0.08, 0.96, 0.20, "bell")
    f:drive(0, -0.22, 0.95, 0.15, "bell")
end

-- Gorgon: one great lens at the bow, and the feed lines that power it
-- coiling back over the hull.
---@param f ShipModelFrame
local function gazer(f)
    local body = {
        { -0.62, 0.30, 0.30 }, { -0.40, 0.50, 0.46 }, { 0.02, 0.56, 0.50 }, { 0.44, 0.64, 0.46 },
        { 0.74, 0.60, 0.40 }, { 0.90, 0.40, 0.28 },
    }
    f:profile(f.hull, body)
    -- A stepped spine from the lens to the bridge
    f:profile(f.hull, {
        { -0.44, 0.10, 0.07, 0.42 }, { -0.28, 0.20, 0.12, 0.47 }, { 0.10, 0.23, 0.13, 0.52 }, { 0.40, 0.17, 0.10, 0.50 },
    })
    f:vent(0, 0.62, -0.08, 0.10, 0.14, 7)
    f:profile(f.trim, { { -0.50, 0.12, 0.08, -0.44 }, { 0.00, 0.24, 0.14, -0.52 }, { 0.50, 0.20, 0.12, -0.46 } })
    f:bridge(0.62, 0.48, 0.24)
    f:ports(body, 0.03, -0.34, 0.06, 9, 0.024)
    -- The eye: a lens at the bottom of a stepped barrel, behind a segmented iris
    local r = 0.66
    f:lathe(f.trim, 0, 0, {
        { -0.80, 0.05 * r }, { -0.80, 0.52 * r }, { -0.86, 0.56 * r }, { -0.865, 0.66 * r }, { -0.92, 0.70 * r },
        { -0.925, 0.80 * r }, { -0.975, 0.86 * r }, { -0.98, 0.94 * r }, { -0.96, 1.0 * r }, { -0.63, 0.66 * r },
    }, 24)
    f.glow:addPrism(f:point(0, 0, -0.81), f.l * 0.03, { radiusA = r * f.h * 0.34, radiusB = r * f.h * 0.50, sides = 24 })
    f.glow:addTorus(f:point(0, 0, -0.893), r * f.h * 0.685, r * f.h * 0.014, { axis = "z", ringSegs = 32, tubeSegs = 4 })
    for i = 0, 7 do
        local a = i * math.pi / 4
        f.hull:addTorus(f:point(0, 0, -0.97), r * f.h * 1.02, r * f.h * 0.15, {
            axis = "z", ringSegs = 6, tubeSegs = 6, minorRy = f.l * 0.050, arcStart = a + 0.06, arcEnd = a + math.pi / 4 - 0.06,
        })
        -- The iris's rams, down the outside of the barrel
        local c, d = math.cos(a) * f.h * r, math.sin(a) * f.h * r
        f.trim:addStrut({ c * 0.98, d * 0.98, -0.93 * f.l }, { c * 0.76, d * 0.76, -0.64 * f.l }, f.h * 0.030, { sides = 6 })
    end
    f:lathe(f.trim, 0, 0, { { -0.665, 0.40 }, { -0.655, 0.54 }, { -0.61, 0.54 }, { -0.60, 0.40 } }, 20)
    -- Feed lines: each leaves the iris, bows outward and dives into a socket
    -- in the hull, with a lit band round it at its widest
    for _, path in ipairs({
        { { 0.20, 0.54, -0.92 }, { 0.46, 0.98, -0.60 }, { 0.52, 1.02, -0.30 }, { 0.40, 0.78, -0.04 }, { 0.34, 0.42, 0.14 } },
        { { 0.38, 0.30, -0.92 }, { 0.84, 0.56, -0.62 }, { 0.98, 0.62, -0.26 }, { 0.88, 0.44, 0.08 }, { 0.56, 0.24, 0.28 } },
        { { 0.39, -0.24, -0.92 }, { 0.88, -0.48, -0.66 }, { 1.06, -0.54, -0.28 }, { 0.94, -0.38, 0.10 }, { 0.56, -0.20, 0.32 } },
        { { 0.20, -0.54, -0.92 }, { 0.42, -0.96, -0.64 }, { 0.50, -1.00, -0.34 }, { 0.42, -0.74, -0.04 }, { 0.34, -0.40, 0.14 } },
    }) do
        f:conduit(f.hull, path, 0.098, 0.074)
        local mid, socket = path[3], path[5]
        f.glow:addPrism(f:point(mid[1], mid[2], mid[3] - 0.004), f.l * 0.007, { radius = f.h * 0.121, sides = 12, mirror = true })
        f.trim:addPrism(f:point(unpack(socket)), f.l * 0.07, { radius = f.h * 0.16, sides = 10, mirror = true })
    end
    -- Drive blocks on the quarters, intakes ahead and heat sinks above
    local block = {
        { 0.12, 0.08, 0.14, 0, 0.70 }, { 0.42, 0.20, 0.38, 0, 0.74 }, { 0.86, 0.17, 0.33, 0, 0.72 },
    }
    f:profile(f.hull, block, true)
    f:profile(f.trim, { { 0.10, 0.045, 0.09, 0, 0.72 }, { 0.30, 0.10, 0.16, 0, 0.83 }, { 0.50, 0.04, 0.10, 0, 0.92 } }, true)
    f:ports(block, 0.04, 0.50, 0.72, 5, 0.040)
    f:vent(0.73, 0.39, 0.56, 0.10, 0.14, 6)
    f:manifold(0.885, 0.72, 0.12, 0.84)
    f:drive(0.72, 0, 1.03, 0.29)
    f:drive(0, -0.02, 1.08, 0.25)
end

-- Selkie: a smooth false skin in four shells, standing a hand's breadth off
-- the dark ship inside it.
---@param f ShipModelFrame
local function selkie(f)
    -- The ship inside
    local inner = {
        { -0.98, 0.10, 0.10 }, { -0.60, 0.40, 0.32 }, { 0, 0.60, 0.46 }, { 0.50, 0.62, 0.46 }, { 0.92, 0.40, 0.32 },
    }
    f:profile(f.trim, inner)
    -- Its skin: upper and lower shells either side of a lit seam
    f:profile(f.hull, {
        { -1.08, 0.05, 0.05, 0.06, 0.07 }, { -0.74, 0.20, 0.18, 0.20, 0.24 }, { -0.30, 0.31, 0.26, 0.32, 0.38 },
        { 0.02, 0.35, 0.28, 0.36, 0.44 },
    }, true)
    f:profile(f.hull, {
        { 0.07, 0.36, 0.29, 0.37, 0.45 }, { 0.46, 0.34, 0.27, 0.36, 0.45 }, { 0.80, 0.24, 0.19, 0.28, 0.38 },
        { 0.94, 0.14, 0.10, 0.22, 0.32 },
    }, true)
    f:profile(f.hull, {
        { -1.04, 0.05, 0.05, -0.10, 0.07 }, { -0.70, 0.21, 0.16, -0.22, 0.24 }, { -0.20, 0.34, 0.24, -0.34, 0.40 },
        { 0.40, 0.36, 0.25, -0.36, 0.44 }, { 0.80, 0.24, 0.17, -0.27, 0.38 }, { 0.94, 0.14, 0.09, -0.20, 0.32 },
    }, true)
    -- The seam: standoffs that hold the skin away, and light between them
    for i = 0, 10 do
        local z = -0.70 + i * 0.145
        f:box(f.glow, flank(inner, z) + 0.055, -0.01, z, 0.012, 0.018, 0.046, true)
        f:box(f.trim, flank(inner, z + 0.072) + 0.06, -0.01, z + 0.072, 0.045, 0.11, 0.013, true)
    end
    f:canopy(0.50, -0.44)
    -- The spine shows where the shells part: a coolant run and its vents
    f:profile(f.trim, { { -0.06, 0.05, 0.05, 0.52 }, { 0.14, 0.085, 0.10, 0.53 }, { 0.62, 0.075, 0.09, 0.47 }, { 0.86, 0.04, 0.05, 0.36 } })
    f:vent(0, 0.60, 0.34, 0.060, 0.17, 8)
    f:brace({ 0.105, 0.50, -0.04 }, { 0.115, 0.52, 0.42 }, 0.032)
    f:brace({ 0.115, 0.52, 0.42 }, { 0.085, 0.36, 0.84 }, 0.032)
    -- Flippers, each with a dark root the skin closes round
    f:wing(f.trim, { { 0.56, 0.20, 0.15, -0.12, 0.02 }, { 0.84, 0.13, 0.115, -0.25, 0.14 } })
    f:wing(f.hull, { { 0.66, 0.26, 0.11, -0.16, 0.02 }, { 1.02, 0.18, 0.08, -0.34, 0.24 }, { 1.26, 0.05, 0.03, -0.46, 0.50 } })
    f:wing(f.hull, { { 0.44, 0.18, 0.10, 0.20, 0.78 }, { 0.80, 0.10, 0.06, 0.38, 0.98 }, { 0.98, 0.03, 0.03, 0.46, 1.14 } })
    f:box(f.glow, 1.262, -0.46, 0.50, 0.008, 0.022, 0.034, true)
    f:box(f.glow, 0.982, 0.46, 1.14, 0.008, 0.022, 0.024, true)
    -- The guns it hides, behind shutters on the shoulders
    f:vent(0.42, 0.615, -0.10, 0.12, 0.10, 6)
    -- Drives, in a stern the skin does not reach
    f:profile(f.hull, { { 0.80, 0.16, 0.26, 0, 0.30 }, { 0.97, 0.13, 0.25, 0, 0.30 } }, true)
    f:manifold(0.90, 0.30, 0.10, 0.92)
    f:drive(0.30, 0, 1.08, 0.29, "vector")
end

-- Chimera: a keel with three open bays, and in each a part of a different
-- ship. Nothing matches, side to side or end to end.
---@param f ShipModelFrame
local function chimera(f)
    -- The keel, and a warship's prow on it
    f:profile(f.trim, { { -0.60, 0.20, 0.24 }, { -0.20, 0.24, 0.30 }, { 0.50, 0.26, 0.32 }, { 0.80, 0.24, 0.26 } })
    local prow = {
        { -1.08, 0.10, 0.16, -0.10 }, { -0.80, 0.36, 0.38, -0.04 }, { -0.50, 0.44, 0.46 }, { -0.34, 0.34, 0.36 },
    }
    f:profile(f.hull, prow)
    f:profile(f.hull, { { -1.00, 0.08, 0.06, -0.30 }, { -0.76, 0.22, 0.11, -0.42 }, { -0.44, 0.20, 0.09, -0.46 } })
    f:ports(prow, 0.02, -0.72, -0.48, 5, 0.028)
    f:canopy(0.42, -0.60)
    -- Bay frames, tied fore and aft by the lines that feed the bays
    for _, z in ipairs({ -0.30, 0.10, 0.50 }) do
        f.hull:addTorus(f:point(0, 0, z), f.h * 0.52, f.h * 0.075, { axis = "z", ringSegs = 16, tubeSegs = 6, minorRy = f.l * 0.026 })
        f:brace({ 0.20, 0.10, z }, { 0.62, 0.10, z }, 0.075)
        f:brace({ 0.20, -0.24, z }, { 0.56, -0.10, z }, 0.045)
        f:box(f.trim, 0.29, 0.30, z - 0.028, 0.034, 0.045, 0.012, true)
        f:box(f.glow, 0.29, 0.30, z - 0.042, 0.017, 0.018, 0.004, true)
    end
    f:conduit(f.trim, { { 0.18, -0.38, -0.40 }, { 0.25, -0.44, -0.10 }, { 0.25, -0.44, 0.30 }, { 0.22, -0.32, 0.62 } }, 0.055, 0.055)
    -- Port: a freighter's tank. Starboard: a gun deck. One each side.
    for i, z in ipairs({ -0.10, 0.30 }) do
        f.hull:addBeveledBox(f:point(-0.74, 0, z), f:point(0.28, 0.44, 0.16), 0.12 * f.b, { ao = i == 1 and 0.95 or 0.88 })
        for _, band in ipairs({ -0.09, 0.09 }) do
            f.trim:addBeveledBox(f:point(-0.74, 0, z + band), f:point(0.292, 0.462, 0.016), 0.122 * f.b, { ao = 0.7 })
            f:box(f.trim, -1.036, 0, z + band, 0.012, 0.07, 0.026)
        end
        f.trim:addPrism(f:point(-0.74, 0.46, z), f.h * 0.07, { axis = "y", radius = f.b * 0.085, sides = 12 })
        f:box(f.glow, -1.022, 0.18, z, 0.006, 0.030, 0.035)
    end
    f.trim:addStrut(f:point(-0.74, 0.55, -0.10), f:point(-0.74, 0.55, 0.30), f.h * 0.045, { sides = 8 })
    f:profile(f.hull, {
        { -0.56, 0.07, 0.10, -0.02, 0.72 }, { -0.28, 0.23, 0.28, 0, 0.74 }, { 0.20, 0.25, 0.32, 0, 0.74 },
        { 0.52, 0.17, 0.22, 0, 0.72 },
    })
    f:box(f.trim, 0.74, 0.29, -0.02, 0.15, 0.05, 0.16)
    for i = -2, 2 do f:box(f.trim, 0.74, 0.345, -0.02 + i * 0.058, 0.135, 0.018, 0.014) end
    f:box(f.trim, 0.975, 0.02, 0.05, 0.016, 0.075, 0.19)
    for i = -2, 2 do f:box(f.glow, 0.993, 0.02, 0.05 + i * 0.070, 0.004, 0.030, i % 2 == 0 and 0.026 or 0.016) end
    -- Dorsal: a harvester's folded arm over a repair bay
    f:profile(f.hull, { { -0.24, 0.10, 0.10, 0.50 }, { 0.04, 0.21, 0.18, 0.62 }, { 0.40, 0.18, 0.18, 0.62 }, { 0.58, 0.08, 0.10, 0.52 } })
    local shoulder, elbow, wrist = f:point(0.05, 0.76, 0.30), f:point(0.16, 1.18, 0.34), f:point(0.05, 1.02, -0.22)
    f.trim:addPrism(shoulder, f.h * 0.16, { axis = "y", radiusA = f.b * 0.13, radiusB = f.b * 0.09, sides = 12 })
    f.trim:addStrut(shoulder, elbow, f.h * 0.075, { sides = 8 })
    f.hull:addStrut(elbow, wrist, f.h * 0.060, { sides = 8 })
    f.trim:addPrism(elbow, f.b * 0.13, { axis = "x", radius = f.h * 0.120, sides = 16 })
    -- Its ram, its wrist, and three folded fingers round a work lamp
    f.trim:addStrut(f:point(0.13, 1.03, 0.30), f:point(0.10, 1.04, 0.02), f.h * 0.030, { sides = 6 })
    f.trim:addPrism(wrist, f.l * 0.045, { radius = f.h * 0.095, sides = 12 })
    for i = 0, 2 do
        local a = math.pi * (0.5 + i * 2 / 3)
        local c, d = math.cos(a) * f.h, math.sin(a) * f.h
        local knuckle = { wrist[1] + c * 0.125, wrist[2] + d * 0.125, wrist[3] - f.l * 0.060 }
        f.trim:addStrut({ wrist[1] + c * 0.06, wrist[2] + d * 0.06, wrist[3] - f.l * 0.015 }, knuckle, f.h * 0.028, { sides = 6 })
        f.trim:addStrut(knuckle, { wrist[1] + c * 0.045, wrist[2] + d * 0.045, wrist[3] - f.l * 0.125 }, f.h * 0.022, { sides = 6 })
    end
    f.glow:addPrism({ wrist[1], wrist[2], wrist[3] - f.l * 0.028 }, f.l * 0.014, { radius = f.h * 0.045, sides = 12 })
    -- Aft: two drives off one ship and a third off another
    f:profile(f.hull, { { 0.50, 0.34, 0.34 }, { 0.70, 0.66, 0.46 }, { 0.90, 0.56, 0.36 } })
    f:vent(0.40, 0.42, 0.77, 0.13, 0.08, 5)
    f:profile(f.trim, { { 0.60, 0.08, 0.08, 0.44 }, { 0.72, 0.13, 0.13, 0.46 }, { 0.92, 0.11, 0.11, 0.36 } })
    f:wing(f.hull, { { 0.50, 0.17, 0.14, 0, 0.72 }, { 1.02, 0.08, 0.07, -0.30, 0.90 } })
    f:box(f.glow, 1.022, -0.30, 0.90, 0.008, 0.030, 0.036, true)
    f:manifold(0.89, 0.46, 0.10, 0.86)
    f:drive(0.46, 0, 1.04, 0.27, "turbine")
    f:drive(0, 0.10, 1.12, 0.21, "blade")
end

-- Roc: a hangar under a pair of folded wings, and in each open bay a small
-- ship slung nose out.
---@param f ShipModelFrame
local function carrier(f)
    local body = {
        { -1.04, 0.05, 0.12, 0.02 }, { -0.74, 0.17, 0.38, 0.05 }, { -0.20, 0.24, 0.54, 0.05 },
        { 0.40, 0.27, 0.58, 0.05 }, { 0.80, 0.22, 0.42, 0.04 }, { 0.92, 0.14, 0.28, 0.04 },
    }
    f:profile(f.hull, body)
    f:bridge(0.80, 0.44, 0.13)
    -- A hooked beak, and the keel it runs back into
    f:profile(f.hull, { { -1.10, 0.02, 0.05, 0.06 }, { -0.90, 0.07, 0.10, 0.24 }, { -0.62, 0.10, 0.11, 0.42 }, { -0.34, 0.07, 0.07, 0.56 } })
    f:profile(f.trim, { { -0.78, 0.05, 0.06, -0.30 }, { -0.20, 0.13, 0.13, -0.47 }, { 0.50, 0.14, 0.13, -0.51 }, { 0.84, 0.07, 0.08, -0.36 } })
    f:ports(body, 0.06, -0.80, -0.44, 8, 0.022)
    -- Roof wings, three plates each, stepping down and back
    f:wing(f.hull, { { 0.14, 0.62, 0.16, 0.46, 0.10 }, { 0.58, 0.52, 0.15, 0.40, 0.18 }, { 0.80, 0.42, 0.11, 0.26, 0.28 } })
    f:wing(f.hull, { { 0.80, 0.36, 0.13, 0.24, 0.32 }, { 0.98, 0.27, 0.11, -0.02, 0.44 }, { 1.06, 0.18, 0.07, -0.28, 0.54 } })
    f:box(f.glow, 1.062, -0.28, 0.54, 0.006, 0.026, 0.060, true)
    -- Folded primaries: broad plates lying down the slope of the wing, the
    -- inmost longest, with a shorter covert over the root of each
    for i, plume in ipairs({ { 0.245, 0.615, 0.92 }, { 0.385, 0.580, 0.87 }, { 0.525, 0.540, 0.81 }, { 0.665, 0.475, 0.74 } }) do
        local x, y, tail = plume[1], plume[2], plume[3]
        local fore = 0.06 + i * 0.05
        f.hull:addBeveledBox(f:point(x, y, (fore + tail) * 0.5), f:point(0.066, 0.042, (tail - fore) * 0.5), f.h * 0.022,
            { mirror = true, roll = -0.20, aftScale = 0.80 })
        f.hull:addBeveledBox(f:point(x, y + 0.040, fore + 0.13), f:point(0.062, 0.036, 0.15), f.h * 0.022,
            { mirror = true, roll = -0.20, foreScale = 0.84 })
        f.trim:addBox(f:point(x, y + 0.042, (fore + tail) * 0.5 + 0.13), f:point(0.006, 0.012, (tail - fore) * 0.26),
            { mirror = true, ao = 0.6 })
    end
    f:vent(0.34, 0.605, -0.16, 0.11, 0.10, 7)
    -- The keel's back shows between them, with a coolant run down each side
    f:profile(f.trim, { { -0.34, 0.05, 0.05, 0.57 }, { -0.10, 0.09, 0.09, 0.61 }, { 0.24, 0.09, 0.09, 0.64 } })
    f:brace({ 0.115, 0.625, -0.22 }, { 0.115, 0.655, 0.60 }, 0.030)
    -- Bay: floor rail, back wall and cradle arms
    f:wing(f.hull, { { 0.16, 0.42, 0.10, -0.44, 0.22 }, { 0.70, 0.34, 0.08, -0.42, 0.28 } })
    local pod = { { 0.40, 0.22, 0.42, 0, 0.55 }, { 0.62, 0.24, 0.46, 0, 0.55 }, { 0.86, 0.18, 0.34, 0, 0.54 } }
    f:profile(f.hull, pod, true)
    f:ports(pod, -0.04, 0.50, 0.74, 5, 0.034)
    f:box(f.trim, 0.55, 0, 0.392, 0.19, 0.34, 0.018, true)
    for _, side in ipairs({ -1, 1 }) do -- floodlights either side of the bay door
        f:box(f.glow, 0.55 + side * 0.165, 0.10, 0.370, 0.010, 0.16, 0.005, true)
    end
    for i = 0, 5 do f:box(f.glow, 0.30 + i * 0.08, -0.33, -0.20, 0.014, 0.012, 0.012, true) end
    for _, x in ipairs({ 0.47, 0.63 }) do f:box(f.trim, x, -0.335, 0.10, 0.010, 0.022, 0.27, true) end
    for _, z in ipairs({ 0.06, 0.28 }) do -- a clamp: ram, yoke and two pads
        f:brace({ 0.55, 0.40, z }, { 0.55, 0.20, z }, 0.055)
        f:box(f.trim, 0.55, 0.205, z, 0.085, 0.028, 0.020, true)
        for _, side in ipairs({ -1, 1 }) do
            f:brace({ 0.55 + side * 0.080, 0.21, z }, { 0.55 + side * 0.068, 0.06, z }, 0.030)
        end
    end
    f:conduit(f.trim, { { 0.40, 0.26, 0.40 }, { 0.36, 0.30, 0.20 }, { 0.42, 0.24, 0.02 }, { 0.50, 0.12, -0.02 } }, 0.028, 0.022)
    -- The chicks
    f:profile(f.hull, {
        { -0.62, 0.012, 0.03, -0.06, 0.55 }, { -0.36, 0.055, 0.12, -0.03, 0.55 }, { 0.02, 0.075, 0.17, 0, 0.55 },
        { 0.34, 0.055, 0.11, 0, 0.55 },
    }, true)
    f:profile(f.glow, { { -0.27, 0.018, 0.02, 0.10, 0.55 }, { -0.16, 0.036, 0.035, 0.13, 0.55 }, { -0.04, 0.02, 0.02, 0.15, 0.55 } }, true)
    for _, s in ipairs({ -1, 1 }) do
        f:profile(f.trim, {
            { -0.02, 0.05, 0.035, -0.04, 0.55 + s * 0.08 }, { 0.14, 0.07, 0.03, -0.09, 0.55 + s * 0.13 },
            { 0.28, 0.02, 0.02, -0.12, 0.55 + s * 0.19 },
        }, true)
        f:brace({ 0.55 + s * 0.058, -0.05, -0.02 }, { 0.55 + s * 0.050, -0.06, -0.40 }, 0.018)
    end
    f:manifold(0.90, 0.54, 0.10, 0.84)
    f:drive(0.54, 0, 1.03, 0.27)
    f:drive(0, 0.02, 1.10, 0.24)
end

-- Cyclops: one enormous gun with an engine room bolted behind it. The
-- stern is a blank wall.
---@param f ShipModelFrame
local function siege(f)
    local axis = 0.16
    -- The bore: rifled steps down to a lit chamber, and a heavy muzzle ring
    f:lathe(f.trim, 0, axis, {
        { -0.82, 0.03 }, { -0.82, 0.18 }, { -0.88, 0.20 }, { -0.885, 0.25 }, { -0.95, 0.27 }, { -0.955, 0.32 },
        { -1.02, 0.34 }, { -1.025, 0.38 }, { -1.10, 0.41 },
    }, 24)
    f:lathe(f.hull, 0, axis, {
        { -1.10, 0.41 }, { -1.125, 0.44 }, { -1.125, 0.51 }, { -1.10, 0.55 }, { -1.02, 0.55 }, { -1.00, 0.50 },
        { -0.90, 0.48 }, { -0.88, 0.43 }, { -0.80, 0.40 },
    }, 24)
    f.glow:addPrism(f:point(0, axis, -0.825), f.l * 0.012, { radius = f.h * 0.145, sides = 20 })
    f.glow:addTorus(f:point(0, axis, -0.957), f.h * 0.318, f.h * 0.009, { axis = "z", ringSegs = 32, tubeSegs = 4 })
    -- The barrel: a dark sleeve in four jackets, each with a lit seam behind
    f:lathe(f.trim, 0, axis, { { -0.82, 0.40 }, { 0.10, 0.44 } }, 20)
    for i, z in ipairs({ -0.72, -0.51, -0.30, -0.09 }) do
        local r = 0.485 + i * 0.015
        f:lathe(f.hull, 0, axis, {
            { z - 0.070, 0.39 }, { z - 0.070, r - 0.03 }, { z - 0.058, r }, { z + 0.050, r + 0.01 },
            { z + 0.062, r - 0.02 }, { z + 0.062, 0.39 },
        }, 24)
        f.glow:addTorus(f:point(0, axis, z + 0.084), f.h * 0.432, f.h * 0.016, { axis = "z", ringSegs = 32, tubeSegs = 4 })
    end
    for i = 0, 7 do -- tension rods, jacket to jacket, and the lugs that pull them
        local a = (i + 0.5) * math.pi / 4
        local c, s = math.cos(a) * f.h, math.sin(a) * f.h
        f.trim:addStrut({ c * 0.465, axis * f.h + s * 0.465, -0.90 * f.l }, { c * 0.490, axis * f.h + s * 0.490, -0.04 * f.l },
            f.h * 0.026, { sides = 6, ao = 0.85 })
        f.trim:addStrut({ c * 0.545, axis * f.h + s * 0.545, -1.085 * f.l }, { c * 0.545, axis * f.h + s * 0.545, -1.035 * f.l },
            f.h * 0.040, { sides = 6, ao = 0.8 })
    end
    -- Recoil rails and the cheeks that carry them
    local cheek = {
        { -0.74, 0.07, 0.10, -0.28, 0.44 }, { -0.46, 0.17, 0.26, -0.22, 0.52 }, { 0.10, 0.30, 0.46, -0.10, 0.62 },
        { 0.56, 0.34, 0.60, 0, 0.62 }, { 0.84, 0.32, 0.56, 0, 0.60 },
    }
    f:profile(f.hull, cheek, true)
    f:ports(cheek, -0.17, -0.40, 0.04, 8, 0.020)
    f:brace({ 0.34, 0.54, -0.66 }, { 0.34, 0.66, 0.16 }, 0.042)
    f:brace({ 0.46, -0.12, -0.70 }, { 0.50, -0.10, 0.04 }, 0.045)
    -- Recoil cylinders, over the rails they ride on
    f.hull:addStrut(f:point(0.34, 0.587, -0.34), f:point(0.34, 0.655, 0.12), f.h * 0.085, { mirror = true, sides = 12 })
    f.trim:addPrism(f:point(0.34, 0.587, -0.345), f.l * 0.020, { radius = f.h * 0.10, sides = 12, mirror = true })
    f:box(f.trim, 0.31, 0.545, -0.655, 0.10, 0.060, 0.020, true)
    -- Breech and engine room
    f:profile(f.hull, {
        { -0.10, 0.44, 0.60, 0.12 }, { 0.12, 0.58, 0.82, 0.08 }, { 0.56, 0.62, 0.86, 0.04 }, { 0.86, 0.56, 0.74, 0 },
    })
    for i = 0, 2 do
        local z = 0.10 + i * 0.22
        f.hull:addBeveledBox(f:point(0, 0.92, z), f:point(0.30, 0.10, 0.08), f.h * 0.05)
        f:box(f.trim, 0, 1.025, z, 0.17, 0.012, 0.045)
        f:box(f.trim, 0.325, 0.93, z, 0.028, 0.055, 0.030, true)
        if i < 2 then f:vent(0, 0.915, z + 0.11, 0.22, 0.024, 2) end
        -- Side armour, standing off the cheeks on its bolts
        local plate = 0.24 + i * 0.20
        f.trim:addBeveledBox(f:point(0.985, -0.02, plate), f:point(0.034, 0.32, 0.078), f.h * 0.025, { mirror = true, ao = 0.72 })
        for _, s in ipairs({ -1, 1 }) do
            f.hull:addPrism(f:point(1.025, -0.02 + s * 0.22, plate), f.b * 0.030, { axis = "x", radius = f.h * 0.040, sides = 8, mirror = true })
        end
    end
    -- Power for the gun, from the engine room into the last jacket
    f:conduit(f.trim, { { 0.40, 0.80, 0.40 }, { 0.47, 0.84, 0.16 }, { 0.44, 0.70, -0.02 }, { 0.26, 0.40, -0.09 } }, 0.060, 0.050)
    -- The wheelhouse, tucked under the barrel
    f:profile(f.hull, { { -0.44, 0.10, 0.10, -0.56 }, { -0.26, 0.22, 0.20, -0.62 }, { 0.20, 0.26, 0.24, -0.62 }, { 0.62, 0.20, 0.16, -0.66 } })
    f:profile(f.glow, { { -0.425, 0.13, 0.018, -0.55 }, { -0.36, 0.19, 0.022, -0.56 } })
    f:brace({ 0.18, -0.46, -0.24 }, { 0.30, -0.22, -0.30 }, 0.050)
    -- The blank stern, framed and bolted on
    f.hull:addBeveledBox(f:point(0, 0.02, 0.90), f:point(0.94, 0.70, 0.05), f.h * 0.14)
    f.trim:addBeveledBox(f:point(0, 0.02, 0.862), f:point(0.965, 0.725, 0.014), f.h * 0.14, { ao = 0.68 })
    for _, y in ipairs({ -0.44, 0.48 }) do
        f.trim:addPrism(f:point(0.78, y, 0.952), f.l * 0.012, { radius = f.h * 0.060, sides = 8, mirror = true })
    end
    f:box(f.glow, 0.60, 0.56, 0.951, 0.060, 0.016, 0.003, true)
    f:drive(0.70, -0.24, 1.05, 0.22, "bell")
    f:drive(0.30, -0.36, 1.05, 0.19, "bell")
end

-- Nidhogg: jaws at the bow to hold on beside a rift, and behind them the
-- retorts where remnant is boiled down.
---@param f ShipModelFrame
local function refinery(f)
    f:profile(f.hull, {
        { -0.52, 0.26, 0.40 }, { -0.36, 0.38, 0.52 }, { 0.20, 0.30, 0.40 }, { 0.62, 0.42, 0.50 }, { 0.90, 0.32, 0.36 },
    })
    f:profile(f.trim, { { -0.40, 0.10, 0.10, -0.46 }, { 0.10, 0.17, 0.14, -0.40 }, { 0.66, 0.18, 0.14, -0.48 } })
    -- The throat: ribbed, and lit from the bottom
    f:lathe(f.trim, 0, 0, {
        { -0.55, 0.04 }, { -0.55, 0.24 }, { -0.60, 0.27 }, { -0.605, 0.33 }, { -0.655, 0.36 }, { -0.66, 0.41 }, { -0.72, 0.45 },
    }, 24)
    f:lathe(f.hull, 0, 0, {
        { -0.72, 0.45 }, { -0.735, 0.49 }, { -0.72, 0.54 }, { -0.67, 0.55 }, { -0.655, 0.50 }, { -0.56, 0.46 }, { -0.44, 0.46 },
    }, 24)
    f.glow:addPrism(f:point(0, 0, -0.556), f.l * 0.012, { radius = f.h * 0.20, sides = 20 })
    f.glow:addTorus(f:point(0, 0, -0.658), f.h * 0.408, f.h * 0.010, { axis = "z", ringSegs = 32, tubeSegs = 4 })
    -- Six hooked jaws round it, each worked by a ram
    for i = 0, 5 do
        local a = (i + 0.5) * math.pi / 3
        local c, s = math.cos(a) * f.h / f.b, math.sin(a)
        ---@param r number
        ---@param z number
        ---@return number[]
        local function at(r, z) return { c * r, s * r, z } end
        f:conduit(f.hull, { at(0.46, -0.40), at(0.92, -0.56), at(1.05, -0.78), at(0.90, -0.99), at(0.52, -1.12) }, 0.150, 0.050, true)
        f.trim:addStrut(f:point(unpack(at(0.56, -0.52))), f:point(unpack(at(0.72, -0.63))), f.h * 0.070, { sides = 10, ao = 0.8 })
        f.trim:addStrut(f:point(unpack(at(0.72, -0.63))), f:point(unpack(at(0.96, -0.80))), f.h * 0.036, { sides = 8 })
        -- A dark claw at the tip
        f.trim:addStrut(f:point(unpack(at(0.53, -1.117))), f:point(unpack(at(0.38, -1.165))), f.h * 0.034, { sides = 6 })
    end
    -- Retorts: three pairs of banded pressure vessels, piped to the spine
    for i, z in ipairs({ -0.16, 0.16, 0.48 }) do
        local r = f.h * (0.50 - 0.03 * i)
        f.hull:addPrism(f:point(0.70, 0.02, z), f.h * 1.02, { axis = "y", radius = r, sides = 16, mirror = true, capA = false, capB = false })
        for _, s in ipairs({ -1, 1 }) do
            -- Domed ends, in three courses, under a bolted hatch
            local y = 0.53
            for _, course in ipairs({ { 0.10, 1.0, 0.90 }, { 0.08, 0.90, 0.70 }, { 0.05, 0.70, 0.42 } }) do
                local near, far = course[2] * r, course[3] * r
                f.hull:addPrism(f:point(0.70, 0.02 + s * (y + course[1] * 0.5), z), f.h * course[1], {
                    axis = "y", radiusA = s > 0 and near or far, radiusB = s > 0 and far or near, sides = 16, mirror = true,
                    capA = false, capB = false })
                y = y + course[1]
            end
            f.trim:addPrism(f:point(0.70, 0.02 + s * (y + 0.02), z), f.h * 0.06, { axis = "y", radius = r * 0.34, sides = 12, mirror = true })
            f.trim:addPrism(f:point(0.70, 0.02 + s * 0.42, z), f.h * 0.07, { axis = "y", radius = r * 1.06, sides = 16, mirror = true })
            -- The pipe over: out of the hatch, across, and down into the spine
            f:conduit(f.trim, {
                { 0.70, s * 0.78, z }, { 0.65, s * 0.96, z + 0.015 }, { 0.44, s * 0.94, z + 0.05 },
                { 0.27, s * 0.68, z + 0.08 }, { 0.22, s * 0.34, z + 0.09 },
            }, 0.070, 0.060)
        end
        for k = 0, 7 do -- staves down the outside
            local a = (k + 0.5) * math.pi / 4
            local x, dz = 0.70 * f.b + math.cos(a) * r, z * f.l + math.sin(a) * r
            f.trim:addStrut({ x, -0.36 * f.h, dz }, { x, 0.40 * f.h, dz }, f.h * 0.022, { mirror = true, sides = 4, caps = false })
        end
        f.glow:addPrism(f:point(0.70, 0.02, z), f.h * 0.030, { axis = "y", radius = r * 1.015, sides = 16, mirror = true })
        -- The cradle that holds it to the keel
        f:brace({ 0.24, 0.16, z }, { 0.48, 0.16, z }, 0.085)
        f:brace({ 0.24, -0.14, z }, { 0.48, -0.14, z }, 0.085)
    end
    -- Stack and spine pipes
    f:brace({ 0.10, 0.52, -0.30 }, { 0.10, 0.54, 0.56 }, 0.060)
    f.trim:addPrism(f:point(0, 0.90, 0.34), f.h * 0.86, { axis = "y", radiusA = f.h * 0.17, radiusB = f.h * 0.12, sides = 16 })
    for _, ring in ipairs({ { 0.60, 0.20 }, { 0.94, 0.175 }, { 1.30, 0.155 } }) do
        f.hull:addPrism(f:point(0, ring[1], 0.34), f.h * 0.06, { axis = "y", radius = f.h * ring[2], sides = 16 })
    end
    f.glow:addPrism(f:point(0, 1.335, 0.34), f.h * 0.03, { axis = "y", radius = f.h * 0.085, sides = 16 })
    f:brace({ 0.06, 0.94, 0.34 }, { 0.20, 0.42, 0.16 }, 0.022)
    f:bridge(0.62, 0.70, 0.18)
    local nacelle = { { 0.58, 0.14, 0.28, 0, 0.44 }, { 0.90, 0.16, 0.32, 0, 0.46 } }
    f:profile(f.hull, nacelle, true)
    f:ports(nacelle, -0.02, 0.68, 0.84, 4, 0.024)
    f:vent(0.455, 0.32, 0.79, 0.085, 0.07, 5)
    f:manifold(0.90, 0.46, 0.10, 0.85)
    f:drive(0.46, 0, 1.04, 0.26, "bell")
end

--- Motes: a drift of cold sparks round nothing at all, each a splinter with
--- a light in it. Some still wear the husk they broke out of.
---@param f ShipModelFrame
local function motes(f)
    local golden = math.pi * (3 - math.sqrt(5))
    local count = 34
    for i = 0, count - 1 do
        local y = 1 - 2 * (i + 0.5) / count
        local ring, a = math.sqrt(1 - y * y), i * golden + f.variant * 6.28
        local out = 0.30 + 0.70 * ((i * 0.61803 + f.variant) % 1)
        local x, z = math.cos(a) * ring * out, math.sin(a) * ring * out
        local size = 0.016 + 0.020 * ((i * 0.7548) % 1)
        -- (each points its own way)
        local yaw, pitch = i * golden * 1.7, i * 1.13
        local long = size * 11
        local dx, dy = math.cos(yaw) * math.cos(pitch) * long * f.h / f.b, math.sin(pitch) * long
        local dz = math.sin(yaw) * math.cos(pitch) * long * f.h / f.l
        local from, to = { x - dx, y * out - dy, z - dz }, { x + dx, y * out + dy, z + dz }
        f:turned(f.glow, from, to, { { 0, 0.001 }, { 0.30, size * 0.62 }, { 0.42, size * 0.52 }, { 1, 0.001 } }, 5, true)
        if i % 2 == 0 then -- the husk, broken open at the light's thick end
            f:turned(f.hull, from, to, {
                { 0.13, size * 0.35 }, { 0.20, size * 1.05 }, { 0.31, size * 1.45 }, { 0.40, size * 1.20 }, { 0.41, size * 0.55 },
            }, 6, true)
            f:turned(f.trim, from, to, { { 0.45, size * 0.55 }, { 0.50, size * 1.0 }, { 0.66, size * 0.50 } }, 5, true)
        end
    end
end

--- A Gaunt: a long spine, and four pairs of limbs folded up and back over
--- it, each longer than the body.
---@param f ShipModelFrame
local function gaunt(f)
    f:profile(f.hull, {
        { -0.98, 0.015, 0.03, -0.17 }, { -0.88, 0.055, 0.075, -0.11 }, { -0.76, 0.088, 0.13, -0.06 }, { -0.64, 0.060, 0.10, 0.00 },
        { -0.54, 0.042, 0.08, 0.04 }, { -0.36, 0.085, 0.15, 0.10 }, { 0.00, 0.060, 0.11, 0.06 }, { 0.34, 0.066, 0.12, 0.00 },
        { 0.66, 0.030, 0.06, -0.06 }, { 1.00, 0.008, 0.015, -0.22 },
    })
    -- Jaws hung open under the skull
    f:conduit(f.hull, { { 0.075, -0.09, -0.74 }, { 0.088, -0.23, -0.84 }, { 0.050, -0.29, -0.96 }, { 0.012, -0.24, -1.05 } }, 0.034, 0.008)
    f:conduit(f.trim, { { 0.060, -0.11, -0.70 }, { 0.050, -0.27, -0.80 }, { 0.026, -0.31, -0.90 } }, 0.022, 0.006)
    -- A crest over the back of the skull
    f:turned(f.hull, { 0.040, 0.03, -0.74 }, { 0.085, 0.27, -0.50 }, { { 0, 0.034 }, { 0.35, 0.040 }, { 1, 0.004 } }, 6)
    for i = 0, 10 do -- the spine: a knuckle and a thorn to each joint
        local t = i / 10
        local z = -0.46 + t * 1.16
        local y = 0.235 - 0.225 * t
        local long = 0.17 * (1 - t * 0.7)
        f:turned(f.trim, { 0, y - 0.03, z }, { 0, y + long, z + 0.075 }, { { 0, 0.050 - 0.022 * t }, { 0.32, 0.034 - 0.015 * t }, { 1, 0.003 } }, 6, true)
    end
    for i = 0, 7 do -- ribs, open underneath
        local z = -0.42 + i * 0.115
        local w, top = 0.165 - 0.010 * i, 0.20 - i * 0.020
        f:conduit(f.trim, {
            { 0.018, top, z }, { w * 0.85, top - 0.08, z + 0.015 }, { w, top - 0.24, z + 0.01 }, { w * 0.42, top - 0.42 + i * 0.012, z - 0.03 },
        }, 0.024, 0.008)
    end
    for i = 0, 3 do
        local z = -0.40 + i * 0.24
        local lean = 0.30 + 0.06 * i
        local hip, knee = { 0.06, 0.08, z }, { 0.52 + 0.08 * (i % 2), 0.98 - 0.12 * i, z + lean * 0.5 }
        local wrist, tip = { 0.86 - 0.07 * i, -0.30, z - 0.10 + lean }, { 0.40, -0.98 + 0.06 * i, z - 0.36 }
        -- Long bones, thick at the joints and thin between them
        f:turned(f.hull, hip, knee, { { 0, 0.080 }, { 0.07, 0.085 }, { 0.20, 0.046 }, { 0.62, 0.036 }, { 0.90, 0.044 }, { 0.97, 0.066 }, { 1, 0.040 } }, 8)
        f:turned(f.hull, knee, wrist, { { 0, 0.040 }, { 0.03, 0.062 }, { 0.12, 0.036 }, { 0.70, 0.027 }, { 0.93, 0.032 }, { 0.98, 0.046 }, { 1, 0.028 } }, 8)
        f:turned(f.hull, wrist, tip, { { 0, 0.028 }, { 0.03, 0.042 }, { 0.10, 0.026 }, { 0.75, 0.018 }, { 1, 0.010 } }, 6)
        -- A spur past the elbow, a sinew under the thigh
        local dy, dz = knee[2] - hip[2], knee[3] - hip[3]
        f:turned(f.trim, knee, { knee[1] + 0.035, knee[2] + dy * 0.16, knee[3] + dz * 0.30 + 0.03 }, { { 0, 0.052 }, { 0.3, 0.040 }, { 1, 0.003 } }, 6)
        f:conduit(f.trim, { { 0.09, 0.00, z + 0.03 }, { 0.30, 0.38 - 0.04 * i, z + lean * 0.30 + 0.02 }, { knee[1] - 0.02, knee[2] - 0.10, knee[3] + 0.015 } }, 0.016, 0.009)
        -- Fingers, and the cold light between them
        local fx, fy, fz = (tip[1] - wrist[1]) * 0.16, (tip[2] - wrist[2]) * 0.16, (tip[3] - wrist[3]) * 0.16
        for k = -1, 1 do
            f:turned(f.trim, tip, { tip[1] + fx + k * 0.030, tip[2] + fy - 0.02 * (1 - math.abs(k)), tip[3] + fz + math.abs(k) * 0.014 },
                { { 0, 0.013 }, { 0.4, 0.012 }, { 1, 0.002 } }, 5)
        end
        f:turned(f.glow, { tip[1] - fx * 0.2, tip[2] - fy * 0.2, tip[3] - fz * 0.2 }, { tip[1] + fx * 0.5, tip[2] + fy * 0.5, tip[3] + fz * 0.5 },
            { { 0, 0.004 }, { 0.5, 0.018 }, { 1, 0.003 } }, 6)
    end
    for i = 0, 2 do -- eyes, if they are eyes: slits, each under a brow
        local x, y, z = 0.050 + i * 0.013, 0.005 + i * 0.024, -0.900 + i * 0.058
        f:turned(f.glow, { x, y, z - 0.022 }, { x + 0.016, y + 0.012, z + 0.026 }, { { 0, 0.002 }, { 0.4, 0.016 }, { 1, 0.002 } }, 6)
        f:turned(f.trim, { x - 0.006, y + 0.024, z - 0.026 }, { x + 0.014, y + 0.042, z + 0.034 }, { { 0, 0.004 }, { 0.5, 0.015 }, { 1, 0.004 } }, 5)
    end
end

--- A round body: rings along the keel, each `{ z, half width, half height, y }`
--- in shares of the frame, with nothing between them but smooth skin.
---@param f ShipModelFrame
---@param rings number[][]
local function body(f, rings)
    for i = 1, #rings - 1 do
        local a, b = rings[i], rings[i + 1]
        f.hull:addPrism(f:point(0, (a[4] + b[4]) / 2, (a[1] + b[1]) / 2), (b[1] - a[1]) * f.l, {
            axis = "z", rxA = a[2] * f.b, ryA = a[3] * f.h, rxB = b[2] * f.b, ryB = b[3] * f.h, sides = 32,
            ao = 0.95, capA = i == 1, capB = i == #rings - 1 })
    end
end

--- A Drifter: one soft mass, lights moving under its skin, and what trails
--- behind it.
---@param f ShipModelFrame
local function drifter(f)
    -- Lamps under the skin, in long slow swirls from its nose to its tail
    ---@param z number
    ---@return number, number
    local function girth(z)
        local t = math.max(0, math.min(1, (z + 1) / 1.8))
        local swell = math.sin(math.pi * t ^ 0.72) ^ 0.75
        return 0.84 * swell, 0.92 * swell
    end
    local rings = {} ---@type number[][]
    for i = 0, 26 do
        local z = -0.998 + 1.79 * i / 26
        local gx, gy = girth(z)
        rings[#rings + 1] = { z, math.max(0.01, gx), math.max(0.01, gy), 0.05 }
    end
    body(f, rings)
    for arm = 0, 10 do
        for i = 0, 27 do
            local z = -0.90 + 1.55 * (i + (arm % 2) * 0.5) / 28
            local a = arm / 11 * 2 * math.pi + z * 1.9
            local gx, gy = girth(z)
            local size = 0.010 + 0.022 * ((i * 0.618 + arm * 0.37) % 1) ^ 2
            f.glow:addPrism(f:point(math.cos(a) * gx, 0.05 + math.sin(a) * gy, z), f.b * size * 3.2, {
                axis = "z", radiusA = f.b * size, radiusB = f.b * size * 0.3, sides = 6 })
        end
    end
    -- Tendrils, each bending its own way
    for i = 0, 8 do
        local a = i / 9 * 2 * math.pi + 0.3
        local root = f:point(math.cos(a) * 0.22, math.sin(a) * 0.24, 0.52)
        local knee = f:point(math.cos(a + 0.4) * 0.40, math.sin(a + 0.4) * 0.44, 0.92 + 0.10 * (i % 3))
        local tip = f:point(math.cos(a + 1.1) * 0.30, math.sin(a + 1.1) * 0.34, 1.35 + 0.22 * (i % 4))
        f.hull:addStrut(root, knee, f.b * 0.050, { sides = 7 })
        f.trim:addStrut(knee, tip, f.b * 0.026, { sides = 6 })
        f.glow:addPrism(tip, f.b * 0.10, { axis = "z", radiusA = f.b * 0.030, radiusB = f.b * 0.006, sides = 6 })
    end
end

--- The Unmaker: a hole with no edge to it. Nothing on it shines but a few
--- stars that are nearly gone.
---@param f ShipModelFrame
local function unmaker(f)
    local rows = {} ---@type number[][]
    for i = 0, 20 do
        local z = -math.cos(math.pi * i / 20)
        local r = math.max(0.01, math.sqrt(math.max(0, 1 - z * z)))
        rows[#rows + 1] = { z, r, r, 0 }
    end
    body(f, rows)
    -- Ragged: thin pieces of the same dark, standing out all round
    local golden = math.pi * (3 - math.sqrt(5))
    for i = 0, 89 do
        local y = 1 - 2 * (i + 0.5) / 90
        local ring, a = math.sqrt(1 - y * y), i * golden + f.variant * 6.28
        local out = 1.05 + 0.55 * ((i * 0.61803) % 1) ^ 2
        local from = { math.cos(a) * ring * f.b * 0.85, y * f.h * 0.85, math.sin(a) * ring * f.l * 0.85 }
        local to = { math.cos(a + 0.18) * ring * f.b * out, y * f.h * out, math.sin(a + 0.18) * ring * f.l * out }
        f.hull:addStrut(from, to, f.b * (0.035 + 0.05 * ((i * 0.7548) % 1)), { sides = 5 })
        if i % 9 == 0 then f.glow:addPrism(to, f.b * 0.016, { radiusA = f.b * 0.006, radiusB = f.b * 0.001, sides = 5 }) end
    end
end

--- The Attendant: a robe, narrow shoulders, no face, and hands that hold
--- something shut. It stands along the ship's up.
---@param f ShipModelFrame
local function attendant(f)
    -- (bottom to top: height, and how wide)
    local robe = { { -1.00, 0.62 }, { -0.80, 0.50 }, { -0.40, 0.36 }, { 0.05, 0.27 }, { 0.40, 0.25 }, { 0.60, 0.34 }, { 0.68, 0.16 },
        { 0.74, 0.10 } }
    for i = 1, #robe - 1 do
        local a, b = robe[i], robe[i + 1]
        f.hull:addPrism(f:point(0, (a[1] + b[1]) / 2, 0), (b[1] - a[1]) * f.h, { axis = "y",
            radiusA = a[2] * f.b, radiusB = b[2] * f.b, sides = 32 })
    end
    for i = 0, 11 do -- folds
        local a = i / 12 * 2 * math.pi
        f.trim:addStrut({ math.cos(a) * 0.66 * f.b, -1.02 * f.h, math.sin(a) * 0.66 * f.b },
            { math.cos(a) * 0.26 * f.b, 0.38 * f.h, math.sin(a) * 0.26 * f.b }, f.b * 0.030, { sides = 5 })
    end
    f.hull:addPrism(f:point(0, 0.84, 0), f.h * 0.22, { axis = "y", radiusA = f.b * 0.13, radiusB = f.b * 0.08, sides = 14 })
    -- A ring behind the head, broken at the top
    f.glow:addTorus({ 0, 0.84 * f.h, 0.14 * f.b }, f.b * 0.34, f.b * 0.012, { axis = "z", ringSegs = 48, tubeSegs = 4,
        arcStart = math.pi * 0.58, arcEnd = math.pi * 2.42 })
    -- Arms, too long, and what is between the hands
    f.hull:addStrut({ 0.32 * f.b, 0.58 * f.h, 0 }, { 0.62 * f.b, 0.14 * f.h, -0.30 * f.b }, f.b * 0.060, { mirror = true, sides = 8 })
    f.hull:addStrut({ 0.62 * f.b, 0.14 * f.h, -0.30 * f.b }, { 0.12 * f.b, 0.02 * f.h, -0.86 * f.b }, f.b * 0.044, { mirror = true, sides = 8 })
    f.glow:addPrism({ 0, 0.02 * f.h, -0.86 * f.b }, f.h * 0.34, { axis = "y", radiusA = f.b * 0.010, radiusB = f.b * 0.030, sides = 6 })
end

-- Tiamat: seven cradles along the back, and at the bow the arch that opens
-- the way for the fleet behind it.
---@param f ShipModelFrame
local function flagship(f)
    local trunk = {
        { -0.66, 0.16, 0.18, -0.22 }, { -0.44, 0.34, 0.32, -0.18 }, { 0.04, 0.46, 0.46, -0.12 },
        { 0.48, 0.52, 0.50, -0.08 }, { 0.80, 0.42, 0.40, -0.06 }, { 0.92, 0.28, 0.28, -0.04 },
    }
    f:profile(f.hull, trunk)
    f:profile(f.trim, { { -0.60, 0.13, 0.08, 0.02 }, { -0.36, 0.27, 0.12, 0.18 }, { 0.10, 0.36, 0.14, 0.32 }, { 0.60, 0.38, 0.14, 0.36 } })
    f:ports(trunk, -0.19, -0.58, -0.22, 8, 0.020)
    for k = 1, 4 do
        f:inhabit(f:cheek(trunk, k), k)
        f:inhabit(f:cheek(trunk, k, true), k + 10, 0.44)
    end
    -- The arch: two horns, scaled, that nearly meet
    local c = f:point(0, 0.04, -0.72)
    local r = f.b * 0.80
    ---@param a number
    ---@return number
    local function thick(a) -- from the root at the bottom to the tip, 0 to 1
        return r * (0.030 + 0.085 * math.sin(math.min(1, a * 1.25 + 0.22) * math.pi) ^ 0.8 * (1 - a * 0.35))
    end
    ---@param t number
    ---@param size number
    ---@param out number
    ---@param deep number
    ---@return number[][]
    local function across(t, size, out, deep)
        local a = -math.pi * 0.5 + 0.03 + t * math.pi * 0.905
        local cs, sn = math.cos(a), math.sin(a)
        return { { c[1] + cs * (r + out), c[2] + sn * (r + out), c[3] }, { cs * size, sn * size, 0 }, { 0, 0, -deep } }
    end
    local scales = 11
    ---@type number[][][], number[][][], number[][][]
    local horn, lining, ridge = {}, {}, {}
    for i = 0, scales - 1 do
        local t0, t1 = i / scales, (i + 1) / scales
        local s0, s1 = thick(t0), thick(t1)
        horn[#horn + 1] = across(t0 + 0.002, s0 * 0.86, 0, f.l * 0.046 * (1 - t0 * 0.55))
        horn[#horn + 1] = across(t0 + 0.012, s0 * 1.04, 0, f.l * 0.054 * (1 - t0 * 0.55))
        horn[#horn + 1] = across(t1 - 0.006, s1 * 0.94, 0, f.l * 0.047 * (1 - t1 * 0.55))
    end
    horn[#horn + 1] = across(1.012, r * 0.004, 0, f.l * 0.002)
    for i = 0, 36 do
        local t = i / 36 * 0.985
        lining[i + 1] = across(t, r * 0.012, -thick(t) * 0.99, f.l * 0.0065)
        ridge[i + 1] = across(t, r * 0.014, thick(t) * 1.02, f.l * 0.011 * (1 - t * 0.5))
    end
    f.hull:addSkin(horn, 10, { mirror = true })
    f.glow:addSkin(lining, 4, { mirror = true })
    f.trim:addSkin(ridge, 6, { mirror = true, ao = 0.7 })
    f.trim:addPrism(f:point(0, -1.355, -0.72), f.b * 0.13, { axis = "x", radius = f.h * 0.17, sides = 12 }) -- where the roots join
    -- The arms that carry it, each in a socket at both ends
    local arm = { { 0, 0.150 }, { 0.10, 0.150 }, { 0.12, 0.105 }, { 0.50, 0.078 }, { 0.84, 0.074 }, { 0.86, 0.110 }, { 1, 0.110 } }
    for _, ends in ipairs({
        { { 0.14, -0.24, -0.52 }, { 0.30, -1.26, -0.72 } },
        { { 0.24, -0.14, -0.40 }, { 0.74, -0.30, -0.72 } },
        { { 0.24, 0.02, -0.34 }, { 0.62, 0.72, -0.72 } },
    }) do
        f:turned(f.hull, ends[1], ends[2], arm, 10)
    end
    f:conduit(f.trim, { { 0.28, -0.24, -0.34 }, { 0.44, -0.34, -0.50 }, { 0.60, -0.42, -0.62 }, { 0.70, -0.46, -0.71 } }, 0.034, 0.024)
    -- The eye at the bow that the way is opened from
    f:lathe(f.trim, 0, -0.22, {
        { -0.70, 0.02 }, { -0.70, 0.10 }, { -0.735, 0.115 }, { -0.738, 0.145 }, { -0.775, 0.165 },
    }, 20)
    f:lathe(f.hull, 0, -0.22, {
        { -0.775, 0.165 }, { -0.785, 0.185 }, { -0.777, 0.210 }, { -0.758, 0.212 }, { -0.753, 0.185 }, { -0.735, 0.185 }, { -0.690, 0.220 }, { -0.560, 0.310 },
    }, 20)
    f.glow:addPrism(f:point(0, -0.22, -0.703), f.l * 0.008, { radius = f.h * 0.090, sides = 16 })
    -- Seven cradles, the middle one tallest: a cup, a lit gap, and a cap
    -- held over it on six prongs
    for i = 1, 7 do
        local z = -0.34 + (i - 1) * 0.145
        local lift = 0.30 + 0.12 * math.min(1, (z + 0.40) * 2.2)
        local s = 0.165 + (i == 4 and 0.055 or 0)
        local foot, top = { 0, lift, z }, { 0, lift + (i == 4 and 0.60 or 0.48), z }
        f:turned(f.hull, foot, top, {
            { 0, s * 1.32 }, { 0.15, s * 1.32 }, { 0.19, s * 1.20 }, { 0.42, s * 1.02 }, { 0.44, s * 1.16 }, { 0.52, s * 1.16 }, { 0.53, s * 0.86 },
        }, 16, true)
        f:turned(f.glow, foot, top, { { 0.52, s * 0.80 }, { 0.68, s * 0.80 } }, 16, true)
        f:turned(f.trim, foot, top, {
            { 0.66, s * 0.84 }, { 0.665, s * 1.10 }, { 0.71, s * 1.13 }, { 0.82, s * 0.98 }, { 0.91, s * 0.66 }, { 0.96, s * 0.30 }, { 1, s * 0.05 },
        }, 16, true)
        for k = 0, 5 do
            local a = (k + 0.5) * math.pi / 3
            local cs, sn = math.cos(a) * s * f.h, math.sin(a) * s * f.h
            local y, tall = lift * f.h, (top[2] - lift) * f.h
            f.hull:addStrut({ cs * 1.20, y + tall * 0.30, z * f.l + sn * 1.20 }, { cs * 1.08, y + tall * 0.74, z * f.l + sn * 1.08 },
                s * f.h * 0.085, { sides = 5 })
        end
    end
    -- Service lines either side of them
    f:conduit(f.trim, { { 0.17, 0.10, -0.50 }, { 0.215, 0.29, -0.30 }, { 0.245, 0.425, 0.00 }, { 0.255, 0.485, 0.34 }, { 0.255, 0.44, 0.62 } }, 0.030, 0.034)
    -- Mantle: broad, layered, swept like a robe, with a rolled leading edge
    -- and pleats down it
    f:wing(f.hull, { { 0.34, 0.50, 0.24, -0.10, 0.34 }, { 0.66, 0.36, 0.18, -0.14, 0.50 }, { 0.98, 0.17, 0.10, -0.10, 0.76 }, { 1.08, 0.06, 0.05, 0.02, 0.98 } })
    f:wing(f.hull, { { 0.36, 0.24, 0.12, 0.18, 0.50 }, { 0.62, 0.16, 0.09, 0.16, 0.62 }, { 0.80, 0.06, 0.05, 0.22, 0.78 } })
    f:conduit(f.hull, { { 0.36, -0.10, -0.14 }, { 0.66, -0.14, 0.15 }, { 0.98, -0.10, 0.60 }, { 1.075, 0.02, 0.92 } }, 0.070, 0.022)
    for i, pleat in ipairs({ { 0.50, 0.060, 0.26, 0.90 }, { 0.62, 0.030, 0.30, 0.90 }, { 0.74, 0.005, 0.42, 0.90 }, { 0.86, -0.025, 0.56, 0.91 }, { 0.96, -0.025, 0.68, 0.93 } }) do
        local x, y, fore, aft = pleat[1], pleat[2], pleat[3], pleat[4]
        f.trim:addBeveledBox(f:point(x, y, (fore + aft) * 0.5), f:point(0.036, 0.030 - i * 0.002, (aft - fore) * 0.5), f.h * 0.014,
            { mirror = true, roll = -0.10, aftScale = 0.70, ao = 0.75 })
    end
    for i = 0, 6 do f:box(f.glow, 0.42 + i * 0.07, 0.09 - i * 0.012, 0.18 + i * 0.075, 0.006, 0.006, 0.020, true) end
    f:manifold(0.90, 0.22, 0.02, 0.86)
    f:cowl(0.57, -0.10, 1.03, 0.255)
    f:drive(0.57, -0.10, 1.03, 0.255)
    f:cowl(0.23, -0.06, 1.08, 0.235)
    f:drive(0.23, -0.06, 1.08, 0.235)
end

-- Cetus: a whale of a hull with two siege guns in its flanks and four
-- anchor legs folded beneath.
---@param f ShipModelFrame
local function siegePlatform(f)
    local trunk = {
        { -0.98, 0.20, 0.22, -0.18 }, { -0.76, 0.44, 0.46, -0.08 }, { -0.36, 0.56, 0.64, 0.02 },
        { 0.10, 0.54, 0.66, 0.06 }, { 0.50, 0.40, 0.48, 0.08 }, { 0.82, 0.24, 0.28, 0.08 }, { 0.92, 0.18, 0.20, 0.08 },
    }
    f:profile(f.hull, trunk)
    -- Brow and mouth line
    f:profile(f.hull, { { -1.02, 0.17, 0.07, 0.04 }, { -0.80, 0.36, 0.12, 0.30 }, { -0.48, 0.40, 0.13, 0.54 }, { -0.10, 0.28, 0.10, 0.68 } })
    f:profile(f.glow, { { -0.965, 0.19, 0.016, -0.14 }, { -0.85, 0.345, 0.016, -0.10 }, { -0.70, 0.47, 0.014, -0.06 } })
    f:ports(trunk, 0.10, -0.66, -0.40, 6, 0.022)
    for k = 2, 5 do
        f:inhabit(f:cheek(trunk, k), k)
        f:inhabit(f:cheek(trunk, k, true), k + 10)
    end
    -- The pleats of its throat
    for _, x in ipairs({ 0.045, 0.125, 0.205, 0.285 }) do
        f:conduit(f.trim, {
            { x * 0.40, -0.395, -0.970 }, { x * 0.82, -0.540, -0.76 }, { x, -0.622, -0.36 }, { x, -0.605, 0.10 }, { x * 0.76, -0.405, 0.48 },
        }, 0.026, 0.020)
    end
    f:bridge(0.86, 0.20, 0.17)
    -- Blowhole: a flash vent behind the bridge
    f:turned(f.trim, { 0, 0.50, 0.54 }, { 0, 0.66, 0.55 }, { { 0, 0.19 }, { 0.62, 0.17 }, { 0.72, 0.19 }, { 1, 0.17 }, { 1, 0.115 }, { 0.80, 0.105 } }, 16, true)
    f:turned(f.glow, { 0, 0.50, 0.54 }, { 0, 0.66, 0.55 }, { { 0.78, 0.100 }, { 0.84, 0.100 } }, 12, true)
    -- Siege guns: a rifled bore with a chamber alight at the bottom
    local gx, gy, r = 0.76, 0.14, 0.19
    f:lathe(f.trim, gx, gy, {
        { -0.90, r * 0.06 }, { -0.90, r * 0.50 }, { -0.935, r * 0.53 }, { -0.938, r * 0.64 }, { -0.975, r * 0.68 }, { -0.978, r * 0.79 }, { -1.035, r * 0.88 },
    }, 20)
    f:lathe(f.hull, gx, gy, {
        { -1.035, r * 0.88 }, { -1.050, r * 0.98 }, { -1.050, r * 1.14 }, { -1.035, r * 1.26 }, { -0.985, r * 1.28 }, { -0.980, r * 1.08 },
        { -0.965, r * 1.08 }, { -0.960, r * 1.26 }, { -0.930, r * 1.22 }, { -0.905, r * 0.90 }, { -0.895, r * 0.80 },
    }, 20)
    f:lathe(f.trim, gx, gy, { { -0.92, r * 0.80 }, { -0.20, r * 0.97 } }, 18)
    f.glow:addPrism(f:point(gx, gy, -0.903), f.l * 0.008, { radius = f.h * r * 0.44, sides = 16, mirror = true })
    for i, z in ipairs({ -0.70, -0.54, -0.38 }) do
        local o = r * (1.20 + i * 0.05)
        f:lathe(f.hull, gx, gy, {
            { z - 0.050, r * 0.84 }, { z - 0.050, o - 0.022 }, { z - 0.040, o }, { z + 0.036, o + 0.006 }, { z + 0.046, o - 0.018 }, { z + 0.046, r * 0.84 },
        }, 20)
        f:turned(f.glow, { gx, gy, z + 0.058 }, { gx, gy, z + 0.072 }, { { 0, r * 1.05 }, { 1, r * 1.05 } }, 20)
    end
    for i = 0, 3 do -- tension rods from the muzzle back to the housing
        local a = (i + 0.5) * math.pi / 2
        local cx, cy = gx * f.b + math.cos(a) * r * 1.13 * f.h, gy * f.h + math.sin(a) * r * 1.13 * f.h
        f.trim:addStrut({ cx, cy, -0.94 * f.l }, { cx, cy, -0.20 * f.l }, f.h * 0.017, { mirror = true, sides = 6 })
    end
    local housing = {
        { -0.26, 0.15, 0.25, 0.12, 0.76 }, { -0.18, 0.20, 0.33, 0.12, 0.755 }, { 0, 0.25, 0.42, 0.10, 0.74 }, { 0.40, 0.23, 0.38, 0.08, 0.70 },
        { 0.62, 0.14, 0.24, 0.06, 0.62 }, { 0.72, 0.06, 0.12, 0.06, 0.56 },
    }
    f:profile(f.hull, housing, true)
    f:ports(housing, 0.10, 0.44, 0.60, 4, 0.020)
    for k = 2, 4 do
        f:inhabit(f:cheek(housing, k), k + 20, 0.30)
        f:inhabit(f:cheek(housing, k, true), k + 30, 0.44)
    end
    -- Recoil cylinders over each gun, and the feed from the hull
    f:turned(f.hull, { gx, 0.50, -0.30 }, { gx, 0.53, 0.18 }, { { 0, 0.050 }, { 0.02, 0.075 }, { 0.90, 0.075 }, { 1, 0.045 } }, 12)
    f:turned(f.trim, { gx, 0.44, -0.56 }, { gx, 0.50, -0.29 }, { { 0, 0.038 }, { 1, 0.038 } }, 8, false, 2.7)
    f:box(f.trim, gx, 0.42, -0.56, 0.045, 0.085, 0.018, true)
    f:conduit(f.trim, { { 0.36, 0.52, 0.16 }, { 0.46, 0.62, 0.14 }, { 0.58, 0.60, 0.18 }, { 0.65, 0.44, 0.22 } }, 0.050, 0.044)
    f:conduit(f.trim, { { 0.34, 0.48, 0.28 }, { 0.44, 0.58, 0.27 }, { 0.55, 0.56, 0.30 }, { 0.62, 0.40, 0.33 } }, 0.050, 0.044)
    for i = 0, 2 do -- armour on the housing, stood off on bolts
        local z = 0.02 + i * 0.155
        local x = flank(housing, z) + 0.012
        f.trim:addBeveledBox(f:point(x, 0.09, z), f:point(0.022, 0.17, 0.064), f.h * 0.022, { mirror = true, ao = 0.72 })
        for _, s in ipairs({ -1, 1 }) do
            f.hull:addPrism(f:point(x + 0.022, 0.09 + s * 0.11, z), f.b * 0.022, { axis = "x", radius = f.h * 0.024, sides = 8, mirror = true })
        end
    end
    -- Anchor legs: thigh, knee drum, a ram down the shin, and a clawed foot
    for _, leg in ipairs({ { 0.46, -0.50, 0.92, -0.70 }, { 0.42, 0.28, 0.90, 0.50 } }) do
        local mid = (leg[2] + leg[4]) * 0.5
        local hip, knee = { leg[1], -0.36, leg[2] }, { leg[3], -0.62, mid }
        local ankle = { leg[3] + 0.075, -1.16, leg[4] - (leg[4] - mid) * 0.12 }
        f:turned(f.hull, hip, knee, { { 0, 0.18 }, { 0.14, 0.18 }, { 0.18, 0.135 }, { 0.72, 0.105 }, { 0.80, 0.135 }, { 1, 0.13 } }, 10)
        f:turned(f.hull, knee, ankle, { { 0, 0.12 }, { 0.10, 0.125 }, { 0.50, 0.100 }, { 0.54, 0.118 }, { 0.62, 0.118 }, { 0.63, 0.07 } }, 10)
        f:turned(f.trim, knee, ankle, { { 0.60, 0.064 }, { 1, 0.064 } }, 10, false, 2.75)
        f:turned(f.trim, { leg[1] + 0.16, -0.56, leg[2] + (mid - leg[2]) * 0.4 }, { leg[3] + 0.02, -0.92, mid + (leg[4] - mid) * 0.45 },
            { { 0, 0.050 }, { 0.55, 0.050 }, { 0.56, 0.028 }, { 1, 0.028 } }, 8)
        f.trim:addPrism(f:point(unpack(knee)), f.b * 0.095, { axis = "z", radius = f.h * 0.155, sides = 16, mirror = true })
        f.hull:addPrism(f:point(unpack(knee)), f.b * 0.125, { axis = "z", radius = f.h * 0.080, sides = 12, mirror = true })
        local foot = { leg[3] + 0.08, -1.10, leg[4] }
        local sole = { foot[1], -1.325, foot[3] }
        f:turned(f.hull, foot, sole, { { 0, 0.09 }, { 0.12, 0.13 }, { 0.40, 0.15 }, { 0.72, 0.25 }, { 0.90, 0.27 }, { 1, 0.25 }, { 1, 0.19 }, { 0.93, 0.18 } }, 16)
        f:turned(f.glow, foot, sole, { { 0.91, 0.165 }, { 0.955, 0.165 } }, 16)
        for k = 0, 3 do
            local a = (k + 0.5) * math.pi / 2
            local cs, sn = math.cos(a) * f.h, math.sin(a) * f.h
            f:turned(f.trim, { foot[1] + cs * 0.17 / f.b, -1.19, foot[3] + sn * 0.17 / f.l }, { foot[1] + cs * 0.37 / f.b, -1.40, foot[3] + sn * 0.37 / f.l },
                { { 0, 0.050 }, { 0.45, 0.046 }, { 1, 0.006 } }, 6)
        end
    end
    -- Flukes, two plates each
    f:wing(f.hull, { { 0.14, 0.17, 0.11, 0.10, 0.74 }, { 0.52, 0.13, 0.09, 0.18, 0.88 }, { 0.86, 0.04, 0.04, 0.30, 1.08 } })
    f:wing(f.trim, { { 0.20, 0.10, 0.05, 0.215, 0.80 }, { 0.50, 0.075, 0.04, 0.265, 0.92 }, { 0.72, 0.02, 0.02, 0.310, 1.04 } })
    f:conduit(f.hull, { { 0.16, 0.10, 0.575 }, { 0.52, 0.18, 0.750 }, { 0.86, 0.30, 1.040 }, { 0.90, 0.32, 1.120 } }, 0.050, 0.014)
    f:cowl(0.325, -0.06, 1.02, 0.225)
    f:drive(0.325, -0.06, 1.02, 0.225)
    f:cowl(0, 0.36, 1.05, 0.185)
    f:drive(0, 0.36, 1.05, 0.185)
end

-- Ouroboros: the hull is the ring, scaled like a snake, its head closing on
-- its own tail at the bow. The crew live in the middle.
---@param f ShipModelFrame
local function jumpBreaker(f)
    local rx, rz = f.b * 0.80, f.l * 0.80
    ---@param a number angle from the bow
    ---@param out number in half-beams
    ---@param y number
    ---@return number[]
    local function on(a, out, y)
        return { math.sin(a) * (rx + out * f.b) / f.b, y, -math.cos(a) * (rz + out * f.b) / f.l }
    end
    ---@param a number
    ---@param w number half-width, in half-beams
    ---@param h number half-height
    ---@param y number|nil
    ---@return number[][]
    local function across(a, w, h, y)
        return { f:point(unpack(on(a, 0, y or 0))), { math.sin(a) * w * f.b, 0, -math.cos(a) * w * f.b }, { 0, h * f.h, 0 } }
    end
    -- The body, thick behind the head and thin at the tail, each scale
    -- standing proud over the front of the one behind it
    local first, last = 0.27, 2 * math.pi - 0.24
    ---@param t number
    ---@return number, number
    local function girth(t) return 0.170 - 0.108 * t ^ 1.7, 0.40 - 0.24 * t ^ 1.7 end
    local n = 30
    local step = (last - first) / n
    ---@type number[][][]
    local skin = {}
    for i = 0, n - 1 do
        local t = i / (n - 1)
        local a = first + i * step
        local w, h = girth(t)
        skin[#skin + 1] = across(a + step * 0.02, w * 0.90, h * 0.88)
        skin[#skin + 1] = across(a + step * 0.40, w * 0.99, h * 0.98)
        skin[#skin + 1] = across(a + step * 0.88, w * 1.03, h * 1.04)
        skin[#skin + 1] = across(a + step * 0.96, w * 0.96, h * 0.96)
        -- A thorn raked back over the next, and the light along the inside
        f:turned(f.trim, on(a + step * 0.25, 0, h * 0.88), on(a + step * 1.18, 0, h * 1.02 + 0.15 * (1 - t * 0.65)),
            { { 0, 0.085 * (1 - t * 0.5) }, { 0.45, 0.062 * (1 - t * 0.5) }, { 1, 0.005 } }, 6, true)
        f:turned(f.glow, on(a + step * 0.22, -w * 1.0, 0), on(a + step * 0.80, -w * 1.03, 0),
            { { 0, 0.012 }, { 0.12, 0.034 }, { 0.88, 0.034 }, { 1, 0.012 } }, 6, true)
        -- Decks along the outside of each scale
        local a1, a2, o1, o2, y1, y2 = a + step * 0.42, a + step * 0.86, w * 0.958, w * 0.990, h * 0.24, h * 0.26
        f:inhabit(f:face(on(a2, o2, -y2), on(a1, o1, -y1), on(a1, o1, y1), on(a2, o2, y2)), i + 1, i % 5 == 2 and 0 or 0.44, true)
        if i % 5 == 2 then -- a clamp round it, where the coil inside is fed
            f.trim:addSkin({ across(a + step * 0.42, w * 1.01, h * 1.00), across(a + step * 0.44, w * 1.09, h * 1.10),
                across(a + step * 0.60, w * 1.09, h * 1.10), across(a + step * 0.62, w * 1.01, h * 1.00) }, 12, { ao = 0.7 })
        end
    end
    -- The tail runs into the mouth
    skin[#skin + 1] = across(last + 0.10, 0.050, 0.120)
    skin[#skin + 1] = across(last + 0.36, 0.022, 0.050)
    f.hull:addSkin(skin, 12)
    -- The head: skull and jaw, open round it
    f.hull:addSkin({
        across(-0.125, 0.045, 0.040, 0.165), across(-0.105, 0.085, 0.085, 0.185), across(-0.02, 0.135, 0.130, 0.245),
        across(0.07, 0.190, 0.185, 0.275), across(0.16, 0.215, 0.250, 0.220), across(0.26, 0.195, 0.330, 0.110), across(0.36, 0.165, 0.360, 0.030),
    }, 12)
    f.hull:addSkin({
        across(-0.100, 0.040, 0.035, -0.255), across(-0.080, 0.075, 0.060, -0.270), across(0.02, 0.120, 0.085, -0.285),
        across(0.12, 0.165, 0.120, -0.265), across(0.24, 0.180, 0.200, -0.180), across(0.34, 0.160, 0.260, -0.090),
    }, 12)
    for _, s in ipairs({ -1, 1 }) do
        -- Brow, eye, horn, fang and the hinge of the jaw, on either side
        f:turned(f.trim, on(0.00, s * 0.115, 0.345), on(0.19, s * 0.200, 0.385), { { 0, 0.020 }, { 0.4, 0.055 }, { 1, 0.030 } }, 6, true)
        f:turned(f.glow, on(0.030, s * 0.142, 0.290), on(0.105, s * 0.186, 0.300), { { 0, 0.006 }, { 0.45, 0.050 }, { 1, 0.006 } }, 8, true)
        f:turned(f.hull, on(0.17, s * 0.130, 0.34), on(0.44, s * 0.215, 0.72), { { 0, 0.085 }, { 0.12, 0.095 }, { 0.16, 0.070 }, { 0.6, 0.044 }, { 1, 0.005 } }, 8, true)
        f:turned(f.trim, on(-0.055, s * 0.085, 0.14), on(-0.020, s * 0.078, -0.155), { { 0, 0.038 }, { 0.4, 0.028 }, { 1, 0.003 } }, 6, true)
        f:turned(f.trim, on(-0.050, s * 0.062, -0.24), on(-0.030, s * 0.066, -0.06), { { 0, 0.026 }, { 1, 0.003 } }, 6, true)
        f:turned(f.trim, on(0.225, s * 0.145, -0.05), on(0.225, s * 0.212, -0.05), { { 0, 0.11 }, { 0.8, 0.11 }, { 1, 0.075 } }, 12, true)
    end
    -- Decks for the guns, the same height on the thin side as on the thick
    -- (each just wider than its pad, at the sockets in hulls.toml)
    for _, deck in ipairs({ { 0.697, -0.395, 0.52 }, { 0.80, 0.026, 0.42 }, { 0.736, 0.316, 0.34 } }) do
        f:turned(f.hull, { deck[1], -0.30, deck[2] }, { deck[1], 0.44, deck[2] }, {
            { 0, deck[3] * 0.45 }, { 0.55, deck[3] * 0.94 }, { 0.72, deck[3] * 1.04 }, { 0.92, deck[3] * 1.04 }, { 1, deck[3] },
        }, 16)
    end
    -- Spurs, as wide on the thin side as on the thick: the guns are placed by
    -- the hull's middle, and it has to lie on the keel
    f:turned(f.hull, { 0.80, 0, 0 }, { 1.05, 0, 0 }, { { 0, 0.11 }, { 0.66, 0.095 }, { 0.70, 0.060 }, { 1, 0.050 } }, 10)
    f:turned(f.hull, { 1.05, 0, -0.085 }, { 1.05, 0, 0.085 }, { { 0, 0.03 }, { 0.12, 0.085 }, { 0.42, 0.095 }, { 0.43, 0.070 }, { 0.57, 0.070 }, { 0.58, 0.095 }, { 0.88, 0.085 }, { 1, 0.03 } }, 12)
    f:turned(f.glow, { 1.05, 0, -0.085 }, { 1.05, 0, 0.085 }, { { 0.44, 0.080 }, { 0.56, 0.080 } }, 12)
    -- The hub
    local hub = {
        { -0.40, 0.07, 0.16 }, { -0.26, 0.19, 0.40 }, { 0.04, 0.25, 0.56 }, { 0.30, 0.20, 0.44 }, { 0.72, 0.13, 0.28 },
    }
    f:profile(f.hull, hub)
    f:ports(hub, 0.10, -0.20, 0.02, 5, 0.030)
    for k = 1, 4 do
        f:inhabit(f:cheek(hub, k), k + 40, 0.44)
        f:inhabit(f:cheek(hub, k, true), k + 50, 0.44)
    end
    f:ports(hub, 0.06, 0.34, 0.56, 5, 0.026)
    f:bridge(0.62, 0.06, 0.12)
    f:vent(0, 0.445, 0.44, 0.085, 0.050, 4)
    -- The coil round the hub, on eight blocks
    f.trim:addTorus({ 0, 0, 0 }, f.b * 0.38, f.b * 0.022, { axis = "y", ringSegs = 48, tubeSegs = 8 })
    f.glow:addTorus({ 0, 0, 0 }, f.b * 0.355, f.b * 0.007, { axis = "y", ringSegs = 48, tubeSegs = 4 })
    for i = 0, 7 do
        local a = (i + 0.5) * math.pi / 4
        f.hull:addBeveledBox({ math.sin(a) * f.b * 0.385, 0, math.cos(a) * f.b * 0.385 }, { f.b * 0.040, f.h * 0.115, f.b * 0.034 }, f.b * 0.012, { yaw = a })
    end
    -- Spokes, with a feed line along each
    local spoke = { { 0, 0.17 }, { 0.16, 0.17 }, { 0.19, 0.115 }, { 0.50, 0.090 }, { 0.82, 0.105 }, { 0.85, 0.16 }, { 1, 0.16 } }
    for _, ends in ipairs({ { { 0.16, 0, -0.12 }, { 0.68, 0, -0.30 } }, { { 0.18, 0, 0.14 }, { 0.70, 0, 0.29 } } }) do
        local p, q = ends[1], ends[2]
        f:turned(f.hull, p, q, spoke, 10)
        f:conduit(f.trim, { { p[1] + 0.05, 0.16, p[3] }, { (p[1] + q[1]) * 0.5, 0.135, (p[3] + q[3]) * 0.5 }, { q[1] - 0.02, 0.19, q[3] } }, 0.034, 0.030)
    end
    -- Drives stand on the ring's after quarter
    f:profile(f.hull, { { 0.56, 0.05, 0.14, 0, 0.44 }, { 0.68, 0.105, 0.36, 0, 0.42 }, { 0.80, 0.110, 0.38, 0, 0.42 }, { 0.88, 0.085, 0.27, 0, 0.42 } }, true)
    f:profile(f.hull, { { 0.60, 0.08, 0.22 }, { 0.72, 0.120, 0.40 }, { 0.82, 0.120, 0.40 }, { 0.90, 0.090, 0.28 } })
    f:vent(0.42, 0.365, 0.74, 0.055, 0.045, 4)
    f:conduit(f.trim, { { 0.06, 0.26, 0.84 }, { 0.17, 0.33, 0.86 }, { 0.27, 0.33, 0.84 }, { 0.36, 0.24, 0.82 } }, 0.040, 0.040)
    f:cowl(0.42, 0, 1.04, 0.28)
    f:drive(0.42, 0, 1.04, 0.28)
    f:cowl(0, 0, 1.06, 0.30)
    f:drive(0, 0, 1.06, 0.30)
end

-- Apophis: a condenser on a long thin spine, and four sails that open round
-- it when the ship stands close to a star.
---@param f ShipModelFrame
local function sunHarvester(f)
    local spine = {
        { -0.56, 0.06, 0.20 }, { -0.44, 0.11, 0.36 }, { -0.10, 0.09, 0.28 }, { 0.40, 0.09, 0.28 },
        { 0.72, 0.13, 0.42 }, { 0.90, 0.09, 0.30 },
    }
    f:profile(f.hull, spine)
    -- Platforms beside it for the guns, at the sockets in hulls.toml
    for _, deck in ipairs({ { 0.12, -0.0778, 0.285 }, { 0.14, 0.1556, 0.225 } }) do
        f:turned(f.hull, { deck[1] * 0.55, 0.02, deck[2] }, { deck[1], 0.40, deck[2] }, { { 0, 0.13 }, { 1, 0.15 } }, 10)
        f:turned(f.hull, { deck[1], 0.34, deck[2] }, { deck[1], 0.62, deck[2] }, {
            { 0, deck[3] * 0.50 }, { 0.50, deck[3] * 0.92 }, { 0.62, deck[3] * 1.04 }, { 0.90, deck[3] * 1.04 }, { 1, deck[3] },
        }, 16)
    end
    f:ports(spine, 0, -0.28, 0.30, 14, 0.024)
    for k = 1, 5 do
        f:inhabit(f:cheek(spine, k), k, 0.44)
        f:inhabit(f:cheek(spine, k, true), k + 10, 0.44)
    end
    -- The condenser: nested rings closing on one bright point
    for i, ring in ipairs({ { -0.98, 0.78 }, { -0.86, 0.66 }, { -0.74, 0.52 } }) do
        local z, r = ring[1], ring[2]
        f:lathe(f.hull, 0, 0, { -- a channel, open towards the point it feeds
            { z + 0.012, r - 0.075 }, { z - 0.016, r - 0.060 }, { z - 0.022, r - 0.02 }, { z - 0.018, r + 0.045 }, { z - 0.006, r + 0.075 },
            { z + 0.010, r + 0.075 }, { z + 0.020, r + 0.045 }, { z + 0.020, r - 0.045 }, { z + 0.012, r - 0.075 },
        }, 36)
        f.glow:addTorus(f:point(0, 0, z), f.h * (r - 0.078), f.h * 0.011, { axis = "z", ringSegs = 40, tubeSegs = 4 })
        for k = 0, 7 do -- mirrors on the ring
            local a = (k + (i % 2) * 0.5) * math.pi / 4
            local cs, sn = math.cos(a) * f.h / f.b, math.sin(a)
            f:turned(f.trim, { cs * (r + 0.05), sn * (r + 0.05), z }, { cs * (r + 0.135), sn * (r + 0.135), z - 0.012 },
                { { 0, 0.055 }, { 0.5, 0.062 }, { 1, 0.035 } }, 8, true)
        end
        for k = 0, 3 do
            local a = (k + 0.5) * math.pi / 2 + i * 0.12
            local cs, sn = math.cos(a) * f.h / f.b, math.sin(a)
            f:turned(f.trim, { cs * r, sn * r, z + 0.01 }, { cs * 0.23, sn * 0.23, -0.53 }, { { 0, 0.026 }, { 0.5, 0.032 }, { 1, 0.045 } }, 8, true)
        end
    end
    -- The point itself, held in a dish
    f:lathe(f.trim, 0, 0, { { -0.575, 0.03 }, { -0.580, 0.12 }, { -0.600, 0.22 }, { -0.640, 0.30 } }, 24)
    f:lathe(f.hull, 0, 0, { { -0.640, 0.30 }, { -0.646, 0.32 }, { -0.636, 0.335 }, { -0.580, 0.27 }, { -0.520, 0.22 } }, 24)
    ---@type number[][]
    local sun = {}
    for i = 0, 8 do
        local a = i * math.pi / 8
        sun[i + 1] = { 0.5 - math.cos(a) * 0.5, 0.002 + math.sin(a) * 0.125 }
    end
    local far = 0.125 * f.h / f.l
    f:turned(f.glow, { 0, 0, -0.71 - far }, { 0, 0, -0.71 + far }, sun, 16, true)
    for k = 0, 3 do
        local a = k * math.pi / 2
        local cs, sn = math.cos(a) * f.h / f.b, math.sin(a)
        f:conduit(f.trim, { { cs * 0.27, sn * 0.27, -0.62 }, { cs * 0.265, sn * 0.265, -0.70 }, { cs * 0.18, sn * 0.18, -0.755 }, { cs * 0.09, sn * 0.09, -0.775 } }, 0.026, 0.008, true)
    end
    -- Four sails: ribs, and foil stretched between them
    for _, s in ipairs({ -1, 1 }) do
        ---@type number[][]
        local tips = {}
        for i = 0, 4 do
            local t = i / 4
            local root = { 0.06, s * 0.24, -0.34 + t * 0.92 }
            local span = 0.99 - 0.16 * math.abs(t - 0.45)
            local tip = { span, s * (0.92 + 0.30 * math.sin(t * math.pi)), -0.60 + t * 1.32 }
            tips[#tips + 1] = f:point(unpack(root))
            tips[#tips + 1] = f:point(unpack(tip))
            f:turned(f.hull, root, tip, {
                { 0, 0.085 }, { 0.055, 0.085 }, { 0.065, 0.058 }, { 0.385, 0.044 }, { 0.390, 0.058 }, { 0.415, 0.058 }, { 0.420, 0.042 },
                { 0.685, 0.034 }, { 0.690, 0.048 }, { 0.712, 0.048 }, { 0.717, 0.032 }, { 1, 0.024 },
            }, 8)
            -- The hinge it folds on, and a lamp at the tip
            f:turned(f.trim, { root[1] + 0.012, root[2], root[3] - 0.022 }, { root[1] + 0.012, root[2], root[3] + 0.022 },
                { { 0, 0.080 }, { 0.08, 0.105 }, { 0.92, 0.105 }, { 1, 0.080 } }, 12)
            f:turned(f.trim, { tip[1], tip[2], tip[3] - 0.020 }, { tip[1], tip[2], tip[3] + 0.024 },
                { { 0, 0.012 }, { 0.3, 0.050 }, { 0.7, 0.050 }, { 1, 0.012 } }, 8)
        end
        for i = 0, 3 do
            local r1, t1, r2, t2 = tips[i * 2 + 1], tips[i * 2 + 2], tips[i * 2 + 3], tips[i * 2 + 4]
            ---@param u number
            ---@param v number
            ---@param lift number
            ---@return number[]
            local function at(u, v, lift)
                ---@type number[]
                local p = {}
                for q = 1, 3 do
                    local a, b = r1[q] + (t1[q] - r1[q]) * u, r2[q] + (t2[q] - r2[q]) * u
                    p[q] = a + (b - a) * v
                end
                p[2] = p[2] + lift * f.h * 0.010
                return p
            end
            -- Three panels a bay. Each is foil in a frame, and bellies
            -- towards the light
            for k = 0, 2 do
                local u0, u1 = 0.10 + k * 0.30, 0.10 + k * 0.30 + 0.275
                for m = 0, 2 do
                    local v0, v1 = 0.06 + m * 0.88 / 3, 0.06 + (m + 1) * 0.88 / 3
                    local l0, l1 = s * (m == 0 and 0 or 5), s * (m == 2 and 0 or 5)
                    local tone = 2.02 + 0.05 * ((i + k + m) % 3)
                    local foil = { tone, tone, tone + 0.07, tone + 0.07 }
                    f.trim:addQuadSym(at(u0, v1, l1 + 1), at(u1, v1, l1 + 1), at(u1, v0, l0 + 1), at(u0, v0, l0 + 1), 0.95, true, foil)
                    f.trim:addQuadSym(at(u0, v0, l0 - 1), at(u1, v0, l0 - 1), at(u1, v1, l1 - 1), at(u0, v1, l1 - 1), 0.75, true, foil)
                end
                for _, edge in ipairs({ { u0, 0.06, u1, 0.06 }, { u1, 0.06, u1, 0.94 }, { u1, 0.94, u0, 0.94 }, { u0, 0.94, u0, 0.06 } }) do
                    f.trim:addStrut(at(edge[1], edge[2], 0), at(edge[3], edge[4], 0), f.h * 0.016, { mirror = true, sides = 4, caps = false })
                end
            end
            -- What the foil gathers runs in along the gaps between panels
            for k = 1, 2 do
                local u = 0.0875 + k * 0.30
                f.glow:addStrut(at(u, 0.10, 0), at(u, 0.90, 0), f.h * 0.007, { mirror = true, sides = 4 })
            end
            f.glow:addStrut(t1, t2, f.h * 0.012, { mirror = true, sides = 4 })
        end
        f:conduit(f.trim, { { 0.050, s * 0.27, -0.40 }, { 0.056, s * 0.30, -0.10 }, { 0.056, s * 0.30, 0.30 }, { 0.060, s * 0.36, 0.60 } }, 0.034, 0.034)
    end
    f:bridge(0.44, 0.60, 0.09)
    -- Pressed lumps, racked along the keel, each in its cage
    for i = 0, 5 do
        local z = -0.24 + i * 0.13
        f:lathe(f.trim, 0, -0.44, { { z - 0.050, 0.05 }, { z - 0.046, 0.11 }, { z - 0.032, 0.16 }, { z - 0.012, 0.17 }, { z - 0.010, 0.12 } }, 14)
        f:lathe(f.trim, 0, -0.44, { { z + 0.010, 0.12 }, { z + 0.012, 0.17 }, { z + 0.032, 0.16 }, { z + 0.046, 0.11 }, { z + 0.050, 0.05 } }, 14)
        f:turned(f.glow, { 0, -0.44, z - 0.012 }, { 0, -0.44, z + 0.012 }, { { 0, 0.145 }, { 1, 0.145 } }, 14, true)
        f:brace({ 0.040, -0.24, z }, { 0.054, -0.46, z }, 0.024)
    end
    f:brace({ 0.054, -0.46, -0.31 }, { 0.054, -0.46, 0.48 }, 0.022)
    f:brace({ 0.022, -0.625, -0.31 }, { 0.022, -0.625, 0.48 }, 0.016)
    f:profile(f.hull, { { 0.58, 0.04, 0.14, 0, 0.20 }, { 0.70, 0.085, 0.33, 0, 0.20 }, { 0.82, 0.085, 0.33, 0, 0.20 }, { 0.90, 0.070, 0.24, 0, 0.20 } }, true)
    f:vent(0.20, 0.32, 0.76, 0.040, 0.045, 4)
    f:cowl(0.20, 0, 1.03, 0.26)
    f:drive(0.20, 0, 1.03, 0.26)
end

-- Leviathan: a dagger two decks thick at the edge and a city amidships. The
-- blade is cloven at the point, with the spinal beam's emitter in the cleft.
---@param f ShipModelFrame
local function dreadnought(f)
    -- Half-width of the blade, which steps out once at the shoulder
    ---@param z number
    ---@return number
    local function edge(z)
        if z < 0.06 then return 0.085 + (z + 1.0) * 0.515 end
        return math.min(1, 0.72 + (z - 0.09) * 0.40)
    end
    ---@param z number
    ---@param inner number
    ---@return number[]
    local function station(z, inner)
        local t = (z + 1) / 1.82
        local x, rim = edge(z), 0.060 + 0.050 * t
        local deck, keel = 0.095 + 0.255 * t, -0.105 - 0.310 * t
        return {
            z, inner, deck, inner + (x - inner) * 0.30, deck - 0.010, x - 0.012, rim, x, rim - 0.030,
            x, rim * 0.52, x - 0.034, rim * 0.42, x - 0.034, -rim * 0.42, x, -rim * 0.52,
            x, -rim + 0.030, x - 0.012, -rim, inner + (x - inner) * 0.34, keel + 0.010, inner, keel,
        }
    end
    -- The two points of the blade, then the blade
    local tines = { station(-1.0, 0.050), station(-0.86, 0.056), station(-0.655, 0.060) }
    f:shell(f.hull, tines)
    local blade = { station(-0.66, 0) }
    for _, z in ipairs({ -0.42, -0.18, 0.06, 0.09, 0.36, 0.60, 0.79 }) do blade[#blade + 1] = station(z, 0) end
    local stern = station(0.86, 0)
    for i = 4, 24, 2 do stern[i] = stern[i] * 0.93 end
    blade[#blade + 1] = stern
    f:shell(f.hull, blade)
    -- The emitter in the cleft: a barrel ringed with coils
    f:turned(f.trim, { 0, 0, -0.60 }, { 0, 0, -0.93 }, {
        { 0, 0.110 }, { 0.52, 0.098 }, { 0.54, 0.080 }, { 0.92, 0.072 }, { 0.94, 0.088 }, { 1, 0.082 }, { 1, 0.052 }, { 0.86, 0.046 },
    }, 16, true)
    f:turned(f.glow, { 0, 0, -0.60 }, { 0, 0, -0.93 }, { { 0.87, 0.045 }, { 0.90, 0.045 } }, 12, true)
    for i = 0, 3 do
        local z = -0.68 - i * 0.052
        f:turned(f.hull, { 0, 0, z }, { 0, 0, z - 0.022 }, { { 0, 0.100 }, { 0.15, 0.122 }, { 0.85, 0.122 }, { 1, 0.100 } }, 16, true)
        f:box(f.glow, 0.0495, 0, z - 0.036, 0.0015, 0.030, 0.006, true)
    end
    -- The trench round the edge: machinery in shadow, and a line of windows
    for k = 1, #blade - 2 do
        local wall = f:plate(blade, k, 6)
        if k ~= 4 then
            f:clutter(wall, 16, k, { 0.045, 0.34, 0.024 })
            f:windows(wall, 44, 1, k + 0.5, { 0.0040, 0.10 }, 0.34)
            -- Armour below the lip in long strakes, and the sheer line above
            local slope = f:plate(blade, k, 2)
            for i = 0, 2 do
                f:block(f.hull, slope, { (i + 0.5) / 3, 0.80, 0.150, 0.150, 0.012 }, 0.985)
            end
            f:clutter(slope, 9, k + 20, { 0.030, 0.035, 0.020 })
            f:windows(slope, 40, 2, k + 40, { 0.0035, 0.0045 }, 0.30)
            local under = f:plate(blade, k, 10)
            for i = 0, 1 do f:block(f.hull, under, { (i + 0.5) / 2, 0.24, 0.235, 0.160, 0.012 }, 0.985) end
            f:clutter(under, 9, k + 60, { 0.036, 0.05, 0.020 })
            f:windows(under, 40, 2, k + 80, { 0.0035, 0.0045 }, 0.26)
        end
    end
    -- The city: terraces stepping up and back, blunt end forward
    ---@param z1 number
    ---@param z2 number
    ---@param x1 number
    ---@param x2 number
    ---@param foot number
    ---@param top number
    ---@param lean number
    ---@param decks integer
    ---@param seed number
    local function terrace(z1, z2, x1, x2, foot, top, lean, decks, seed)
        local rake = 0.045
        local rows = {
            { z1, 0, foot, x1 * 0.90, foot, x1, foot - 0.02, 0, foot - 0.02 },
            { z1 + rake, 0, top, x1 * 0.94 - lean, top, x1 + 0.006, foot, 0, foot },
            { z2 - 0.10, 0, top, x2 - lean, top, x2, foot, 0, foot },
            { z2, 0, top, x2 * 0.86 - lean, top, x2 * 0.86, foot, 0, foot },
        }
        f:shell(f.hull, rows)
        local side = f:plate(rows, 2, 2)
        f:windows(side, math.floor(150 * (z2 - z1)), decks, seed, { 0.0017 / (z2 - z1), 0.095 / decks }, 0.40)
        f:clutter(side, math.floor(26 * (z2 - z1)) + 4, seed, { 0.030 / (z2 - z1), 0.20, 0.022 })
        f:windows(f:plate(rows, 1, 1), 12, decks, seed + 3, { 0.013, 0.09 / decks }, 0.42)
        f:clutter(f:plate(rows, 2, 1), math.floor(40 * (z2 - z1)) + 4, seed + 5, { 0.022 / (z2 - z1), 0.09, 0.026 })
        local back = f:face({ 0, foot, z2 }, { x2 * 0.86, foot, z2 }, { x2 * 0.86 - lean, top, z2 }, { 0, top, z2 })
        f:windows(back, math.floor(60 * x2) + 4, decks, seed + 7, { 0.0035 / x2, 0.09 / decks }, 0.40)
        f:clutter(back, math.floor(16 * x2) + 2, seed + 9, { 0.035 / x2, 0.20, 0.020 })
        -- A parapet along the edge of the roof
        local roof = f:plate(rows, 2, 1)
        f:block(f.hull, roof, { 0.5, 0.965, 0.495, 0.022, 0.022 }, 0.99)
    end
    terrace(-0.46, 0.80, 0.115, 0.500, 0.16, 0.415, 0.024, 4, 1)
    terrace(-0.18, 0.77, 0.110, 0.355, 0.38, 0.565, 0.020, 3, 2)
    terrace(0.08, 0.74, 0.110, 0.250, 0.52, 0.700, 0.018, 3, 3)
    terrace(0.27, 0.71, 0.100, 0.165, 0.68, 0.830, 0.014, 2, 4)
    -- A flying bridge: a neck with a wing across it, not two towers
    local neck = {
        { 0.415, 0, 0.80, 0.060, 0.80, 0.075, 0.78, 0, 0.78 },
        { 0.470, 0, 1.17, 0.052, 1.17, 0.080, 0.80, 0, 0.80 },
        { 0.610, 0, 1.17, 0.060, 1.17, 0.095, 0.80, 0, 0.80 },
        { 0.670, 0, 1.10, 0.034, 1.10, 0.050, 0.80, 0, 0.80 },
    }
    f:shell(f.hull, neck)
    f:windows(f:plate(neck, 2, 2), 16, 8, 9, { 0.013, 0.014 }, 0.42)
    f:clutter(f:plate(neck, 2, 2), 8, 10, { 0.14, 0.05, 0.016 })
    local wing = {
        { 0.425, 0, 1.235, 0.135, 1.225, 0.215, 1.205, 0.215, 1.185, 0.130, 1.165, 0, 1.155 },
        { 0.450, 0, 1.300, 0.140, 1.285, 0.262, 1.235, 0.262, 1.175, 0.135, 1.135, 0, 1.125 },
        { 0.560, 0, 1.310, 0.130, 1.295, 0.282, 1.245, 0.282, 1.175, 0.130, 1.125, 0, 1.115 },
        { 0.625, 0, 1.255, 0.095, 1.245, 0.250, 1.220, 0.250, 1.180, 0.095, 1.140, 0, 1.130 },
    }
    f:shell(f.hull, wing)
    f:windows(f:plate(wing, 1, 5), 3, 14, 11, { 0.10, 0.016 }, 0.75)
    f:windows(f:plate(wing, 1, 4), 2, 10, 12, { 0.10, 0.020 }, 0.85)
    f:windows(f:plate(wing, 2, 3), 16, 2, 13, { 0.016, 0.10 }, 0.70)
    -- The bridge itself, one long pane under a brow
    f:box(f.glow, 0, 1.205, 0.4235, 0.118, 0.010, 0.002)
    f:box(f.hull, 0, 1.250, 0.432, 0.150, 0.014, 0.020)
    f:clutter(f:plate(wing, 2, 1), 7, 14, { 0.10, 0.14, 0.024 })
    -- Its mast, fins and aerials
    f:shell(f.hull, {
        { 0.505, 0, 1.30, 0.010, 1.30, 0.014, 1.28, 0, 1.28 }, { 0.560, 0, 1.52, 0.008, 1.52, 0.020, 1.28, 0, 1.28 },
        { 0.612, 0, 1.56, 0.006, 1.56, 0.014, 1.25, 0, 1.25 },
    })
    f.trim:addSensorMast(f:point(0.175, 1.265, 0.53), f.h * 0.23, f.h * 0.012)
    f.trim:addSensorMast(f:point(-0.175, 1.265, 0.53), f.h * 0.23, f.h * 0.012)
    for i = 0, 2 do
        f.trim:addStrut(f:point(0.060 + i * 0.030, 1.29, 0.585), f:point(0.066 + i * 0.034, 1.42 - i * 0.03, 0.600), f.h * 0.006, { mirror = true, sides = 5 })
    end
    -- Armoured blisters down the shoulders, and trunking between the decks
    for i = 0, 4 do
        local z = 0.10 + i * 0.135
        local x = 0.60 + i * 0.045
        local row = station(z, 0)
        local y = row[3] + (row[7] - row[3]) * (x - row[4]) / (row[6] - row[4]) + 0.030
        f.hull:addPrism(f:point(x, y, z), f.h * 0.110, { axis = "y", radiusA = f.h * 0.105, radiusB = f.h * 0.070, sides = 10, mirror = true })
        f.trim:addPrism(f:point(x, y + 0.058, z), f.h * 0.024, { axis = "y", radiusA = f.h * 0.052, radiusB = f.h * 0.030, sides = 10, mirror = true })
    end
    for _, z in ipairs({ 0.02, 0.24, 0.46 }) do
        f:conduit(f.trim, { { 0.300, 0.47, z }, { 0.395, 0.455, z + 0.012 }, { 0.440, 0.36, z + 0.020 }, { 0.470, 0.24, z + 0.020 } }, 0.020, 0.020)
    end
    -- The keel: a lower city hung upside down, a dock, and the reactor
    local belly = {
        { -0.34, 0, -0.20, 0.070, -0.20, 0.060, -0.21, 0, -0.21 }, { -0.27, 0, -0.20, 0.110, -0.20, 0.075, -0.370, 0, -0.370 },
        { 0.02, 0, -0.20, 0.250, -0.20, 0.205, -0.455, 0, -0.455 },
    }
    f:shell(f.hull, belly)
    f:windows(f:plate(belly, 2, 2), 50, 3, 21, { 0.004, 0.030 }, 0.40)
    f:clutter(f:plate(belly, 2, 3), 14, 22, { 0.06, 0.16, 0.030 })
    -- (the dock is the gap between the two halves, lit from its sides)
    local cheeks = {
        { 0.015, 0.135, -0.22, 0.262, -0.22, 0.215, -0.460, 0.135, -0.460 }, { 0.260, 0.135, -0.22, 0.315, -0.22, 0.262, -0.500, 0.135, -0.500 },
    }
    f:shell(f.hull, cheeks)
    f:windows(f:plate(cheeks, 1, 2), 44, 3, 23, { 0.004, 0.030 }, 0.40)
    f:box(f.glow, 0.1335, -0.455, 0.138, 0.0015, 0.010, 0.112, true)
    f:box(f.trim, 0, -0.335, 0.138, 0.135, 0.020, 0.122)
    for i = 0, 4 do f:box(f.glow, 0.060, -0.357, 0.042 + i * 0.048, 0.014, 0.004, 0.004, true) end
    for i = 0, 3 do f:box(f.hull, 0, -0.440, 0.045 + i * 0.062, 0.140, 0.012, 0.006) end
    local rear = {
        { 0.255, 0, -0.22, 0.320, -0.22, 0.262, -0.500, 0, -0.500 }, { 0.660, 0, -0.22, 0.400, -0.22, 0.300, -0.530, 0, -0.530 },
        { 0.800, 0, -0.22, 0.330, -0.22, 0.250, -0.400, 0, -0.400 },
    }
    f:shell(f.hull, rear)
    f:windows(f:plate(rear, 1, 2), 64, 3, 24, { 0.003, 0.030 }, 0.40)
    f:clutter(f:plate(rear, 1, 3), 18, 25, { 0.05, 0.12, 0.030 })
    f:turned(f.trim, { 0, -0.50, 0.46 }, { 0, -0.70, 0.46 }, { { 0, 0.285 }, { 0.20, 0.285 }, { 0.24, 0.245 }, { 0.56, 0.215 }, { 0.82, 0.140 }, { 1, 0.040 } }, 24, true)
    f:turned(f.glow, { 0, -0.50, 0.46 }, { 0, -0.70, 0.46 }, { { 0.225, 0.262 }, { 0.255, 0.262 } }, 24, true)
    -- The stern: a wall of drives
    for i = 0, 5 do
        f:block(f.hull, f:face({ 0.02, -0.16, 0.86 }, { 0.90, -0.12, 0.86 }, { 0.90, 0.12, 0.86 }, { 0.02, 0.20, 0.86 }),
            { (i + 0.5) / 6, 0.5, 0.070, 0.46, 0.035 }, 0.94)
    end
    f:cowl(0, -0.02, 1.02, 0.285)
    f:drive(0, -0.02, 1.02, 0.285)
    f:cowl(0.330, -0.02, 1.00, 0.235)
    f:drive(0.330, -0.02, 1.00, 0.235)
    f:drive(0.600, 0, 0.965, 0.125, "vector")
    f:drive(0.160, 0.300, 0.940, 0.090, "vector")
end

-- The Titan's hangars, two down the back of each launch hull: where each
-- starts and ends, how far down it goes, and the doors' inner and outer edge.
local TITAN_HANGARS = { { -0.560, -0.130 }, { -0.070, 0.360 } }
local HANGAR_DEPTH, HANGAR_IN, HANGAR_OUT = 0.23, 0.410, 0.830

--- The deck of a Titan's launch hulls, `z` along the keel.
---@param z number
---@return number
local function titanDeck(z) return 0.39 + 0.02 * math.max(0, math.min(1, (z + 0.59) / 0.98)) end

--- The Titan's hangar doors: over each hangar two leaves, hinged along its
--- edges, that stand up on end when they open.
---@param f ShipModelFrame
---@param mesh MeshBuilder
---@param open number 0 shut, 1 open
local function titanDoors(f, mesh, open)
    local angle = math.rad(102) * open
    local c, s = math.cos(angle), math.sin(angle)
    local middle = (HANGAR_IN + HANGAR_OUT) * 0.5
    --- A slab along the keel, turned with its leaf.
    ---@param side integer 1 for the leaf hinged on the inner edge, -1 on the outer
    ---@param z1 number
    ---@param z2 number
    ---@param from number how far from the hinge it starts
    ---@param to number and ends
    ---@param low number its underside, over the deck
    ---@param high number
    local function slab(side, z1, z2, from, to, low, high)
        local hinge = side == 1 and HANGAR_IN or HANGAR_OUT
        local x1, x2 = from, to
        if side == -1 then x1, x2 = -to, -from end
        ---@param z number
        ---@return number[]
        local function row(z)
            local out = { z }
            for _, p in ipairs({ { x1, high }, { x2, high }, { x2, low }, { x1, low } }) do
                -- (in the hull's own units, or the leaf would shear as it turns)
                local x, y = p[1] * f.b, p[2] * f.h
                out[#out + 1] = hinge + (x * c - side * y * s) / f.b
                out[#out + 1] = titanDeck(z) + (side * x * s + y * c) / f.h
            end
            return out
        end
        f:shell(mesh, { row(z1), row(z2) })
    end
    for _, hangar in ipairs(TITAN_HANGARS) do
        local fore, aft = hangar[1], hangar[2]
        for _, side in ipairs({ 1, -1 }) do
            local width = middle - HANGAR_IN - 0.002
            slab(side, fore, aft, 0, width, 0.004, 0.040)
            -- Armour plates over the leaf, with a rib between each
            local count = 5
            local long = (aft - fore) / count
            for i = 0, count - 1 do
                local z = fore + i * long
                slab(side, z + 0.010, z + long - 0.010, 0.030, width - 0.016, 0.040, 0.062)
                slab(side, z + 0.026, z + long - 0.026, 0.070, width - 0.060, 0.062, 0.074)
            end
        end
    end
end

-- Titan: two launch hulls the height of a city, yoked to a keel that hangs
-- as far below them as the citadel stands above.
---@param f ShipModelFrame
local function supercarrier(f)
    -- Launch hulls. The flank is cut away amidships for the broadside bays.
    ---@param z number
    ---@param inner number
    ---@param outer number
    ---@param top number
    ---@param bottom number
    ---@param cut number
    ---@return number[]
    local function station(z, inner, outer, top, bottom, cut)
        local y1, y2 = top - 0.24, top - 0.52
        return {
            z, inner, top, outer - 0.050, top, outer, top - 0.050, outer, y1, outer - cut, y1 - 0.004,
            outer - cut, y2 + 0.004, outer, y2, outer - 0.012, bottom + 0.16, outer - 0.110, bottom, inner + 0.05, bottom,
            inner, bottom + 0.10,
        }
    end
    local flank1 = {
        station(-0.98, 0.440, 0.840, 0.30, -0.12, 0.004), station(-0.90, 0.400, 0.905, 0.36, -0.26, 0.004),
        station(-0.60, 0.380, 0.950, 0.39, -0.40, 0.004), station(-0.590, 0.380, 0.950, 0.39, -0.40, 0.200),
        station(0.390, 0.380, 1.000, 0.41, -0.50, 0.200), station(0.400, 0.380, 1.000, 0.41, -0.50, 0.004),
        station(0.720, 0.380, 1.000, 0.41, -0.46, 0.004), station(0.840, 0.420, 0.930, 0.36, -0.34, 0.004),
    }
    -- The hull itself, with the hangars cut down into its back
    ---@param row number[]
    ---@param depth number
    ---@return number[]
    local function pitted(row, depth)
        local x1, x2 = math.max(HANGAR_IN, row[2] + 0.010), math.min(HANGAR_OUT, row[4] - 0.010)
        local out = { row[1], row[2], row[3], x1, row[3], x1 + 0.001, row[3] - depth, x2 - 0.001, row[3] - depth, x2, row[3] }
        for i = 4, #row do out[#out + 1] = row[i] end
        return out
    end
    ---@param z number
    ---@param depth number
    ---@return number[]
    local function amidships(z, depth)
        local t = (z + 0.590) / 0.980
        return pitted(station(z, 0.380, 0.950 + 0.050 * t, titanDeck(z), -0.40 - 0.10 * t, 0.200), depth)
    end
    ---@type number[][]
    local hullRows = {}
    for i = 1, 4 do hullRows[i] = pitted(flank1[i], 0.002) end
    for _, hangar in ipairs(TITAN_HANGARS) do
        hullRows[#hullRows + 1] = amidships(hangar[1] - 0.001, 0.002)
        hullRows[#hullRows + 1] = amidships(hangar[1], HANGAR_DEPTH)
        hullRows[#hullRows + 1] = amidships(hangar[2], HANGAR_DEPTH)
        hullRows[#hullRows + 1] = amidships(hangar[2] + 0.001, 0.002)
    end
    for i = 5, 8 do hullRows[#hullRows + 1] = pitted(flank1[i], 0.002) end
    f:shell(f.hull, hullRows)
    -- Broadside bays: a bulkhead every so often, light down the ceiling
    for i = 0, 5 do
        local z = -0.590 + i * 0.196
        local x = 0.950 + 0.050 * i / 5
        f:box(f.hull, x - 0.098, 0.020, z, 0.104, 0.170, 0.016, true)
        f:box(f.trim, x + 0.004, 0.020, z, 0.012, 0.185, 0.024, true)
        if i < 5 then
            local m = z + 0.098
            f:box(f.glow, x - 0.130, 0.128, m, 0.030, 0.005, 0.070, true)
            f:box(f.glow, x - 0.010, -0.104, m, 0.005, 0.005, 0.064, true)
            f:box(f.trim, x - 0.120, -0.088, m, 0.078, 0.014, 0.082, true)
            -- (fighters racked on the bay floor)
            for _, s in ipairs({ -1, 1 }) do
                f:profile(f.hull, {
                    { m + s * 0.036 - 0.022, 0.006, 0.010, -0.048, x - 0.080 }, { m + s * 0.036, 0.020, 0.026, -0.048, x - 0.080 },
                    { m + s * 0.036 + 0.020, 0.026, 0.018, -0.048, x - 0.080 },
                }, true)
            end
        end
    end
    for _, k in ipairs({ 2, 4, 6 }) do
        local across = k == 4 and 110 or 34
        local width = k == 4 and 0.0014 or 0.0045
        f:windows(f:plate(flank1, k, 3), across, 4, k, { width, 0.034 }, 0.46)
        f:windows(f:plate(flank1, k, 7), across, 5, k + 10, { width, 0.024 }, 0.40)
        f:clutter(f:plate(flank1, k, 7), k == 4 and 30 or 10, k + 20, { k == 4 and 0.018 or 0.05, 0.12, 0.016 })
        f:clutter(f:plate(flank1, k, 8), k == 4 and 22 or 8, k + 30, { k == 4 and 0.022 or 0.06, 0.16, 0.018 })
        f:clutter(f:plate(flank1, k, 9), k == 4 and 26 or 9, k + 40, { k == 4 and 0.026 or 0.06, 0.12, 0.022 })
    end
    for _, k in ipairs({ 2, 6 }) do f:clutter(f:plate(flank1, k, 4), 14, k + 50, { 0.07, 0.10, 0.012 }) end
    -- Armour hung on the shoulders in slabs
    for i = 0, 7 do
        local z = -0.80 + i * 0.205
        local x = 0.925 + 0.075 * math.min(1, i / 6)
        f.hull:addBeveledBox(f:point(x, 0.262, z), f:point(0.016, 0.075, 0.094), f.h * 0.012, { mirror = true })
        f.hull:addBeveledBox(f:point(x - 0.014, -0.225, z), f:point(0.018, 0.070, 0.094), f.h * 0.012, { mirror = true })
    end
    -- Hangars: a lit deck at the foot of each, a coaming round it, and the
    -- doors over it
    local lane = (HANGAR_IN + HANGAR_OUT) * 0.5
    local half = (HANGAR_OUT - HANGAR_IN) * 0.5
    ---@type number[][]
    local bays = {}
    for _, hangar in ipairs(TITAN_HANGARS) do
        local z, long = (hangar[1] + hangar[2]) * 0.5, (hangar[2] - hangar[1]) * 0.5
        local top = titanDeck(z)
        local floor = top - HANGAR_DEPTH
        f:box(f.trim, lane, floor + 0.006, z, half - 0.012, 0.010, long - 0.012, true)
        for _, s in ipairs({ -1, 1 }) do
            f:box(f.glow, lane + s * (half - 0.008), floor + 0.120, z, 0.004, 0.022, long - 0.030, true)
            f:box(f.glow, lane + s * 0.070, floor + 0.018, z, 0.005, 0.003, long - 0.040, true)
            f:box(f.trim, lane + s * (half + 0.012), top + 0.008, z, 0.010, 0.040, long + 0.022, true)
            f:box(f.trim, lane, top + 0.008, z + s * (long + 0.014), half + 0.022, 0.040, 0.008, true)
            for i = -3, 3 do -- marker lights along the coaming
                f:box(f.glow, lane + s * (half + 0.012), top + 0.050, z + i * long / 3.3, 0.004, 0.004, 0.007, true)
            end
        end
        for i = -4, 4 do f:box(f.hull, lane, floor + 0.020, z + i * long / 4.6, half - 0.030, 0.006, 0.004, true) end
        for _, s in ipairs({ -1, 1 }) do bays[#bays + 1] = f:point(s * lane, floor + 0.05, z) end
    end
    ---@param mesh MeshBuilder
    ---@param open number
    local function emit(mesh, open) titanDoors(f, mesh, open) end
    f.doors = { emit = emit, bays = bays }
    -- Plated decks fore and aft of them
    for _, k in ipairs({ 2, 6 }) do f:clutter(f:plate(flank1, k, 1), 16, k + 55, { 0.09, 0.12, 0.022 }) end
    -- Launch tubes, three to a bow
    f:box(f.trim, 0.640, 0.090, -0.981, 0.165, 0.110, 0.010, true)
    for i = -1, 1 do
        f:box(f.glow, 0.640 + i * 0.105, 0.090, -0.9905, 0.036, 0.062, 0.002, true)
        f:box(f.hull, 0.640 + i * 0.105, 0.090, -0.9925, 0.026, 0.050, 0.003, true)
        f:box(f.hull, 0.640 + i * 0.105 + 0.0525, 0.090, -1.000, 0.010, 0.120, 0.022, true)
    end
    f:box(f.hull, 0.640, 0.215, -1.000, 0.180, 0.022, 0.030, true)
    f:box(f.hull, 0.640, -0.030, -0.995, 0.180, 0.020, 0.024, true)
    -- The yoke and the prow between the hulls, stepped back twice
    local core = {
        { -0.62, 0, 0.10, 0.100, 0.09, 0.130, 0.03, 0.130, -0.30, 0.080, -0.42, 0, -0.44 },
        { -0.52, 0, 0.26, 0.170, 0.25, 0.240, 0.14, 0.240, -0.44, 0.130, -0.64, 0, -0.66 },
        { -0.16, 0, 0.34, 0.230, 0.33, 0.400, 0.20, 0.400, -0.42, 0.190, -0.70, 0, -0.72 },
        { 0.62, 0, 0.42, 0.260, 0.41, 0.420, 0.26, 0.420, -0.44, 0.210, -0.70, 0, -0.72 },
        { 0.86, 0, 0.36, 0.230, 0.35, 0.400, 0.20, 0.400, -0.36, 0.170, -0.56, 0, -0.58 },
    }
    f:shell(f.hull, core)
    for k = 1, 4 do
        f:windows(f:plate(core, k, 3), k == 3 and 70 or 24, 9, k + 60, { k == 3 and 0.0024 or 0.007, 0.012 }, 0.40)
        f:clutter(f:plate(core, k, 1), 12, k + 70, { 0.06, 0.10, 0.030 })
        f:clutter(f:plate(core, k, 4), 14, k + 80, { 0.06, 0.12, 0.024 })
    end
    -- The great door in the prow, ringed with guide lights
    f:turned(f.trim, { 0, -0.14, -0.58 }, { 0, -0.14, -0.70 }, {
        { 0, 0.250 }, { 0.50, 0.250 }, { 0.55, 0.225 }, { 0.90, 0.225 }, { 0.95, 0.245 }, { 1, 0.235 }, { 1, 0.180 }, { 0.72, 0.160 }, { 0.40, 0.150 },
    }, 24, true)
    f:turned(f.glow, { 0, -0.14, -0.58 }, { 0, -0.14, -0.70 }, { { 0.52, 0.168 }, { 0.58, 0.168 } }, 24, true)
    f:turned(f.glow, { 0, -0.14, -0.58 }, { 0, -0.14, -0.70 }, { { 0.42, 0.110 }, { 0.46, 0.110 } }, 16, true)
    for _, z in ipairs({ -0.40, 0.00, 0.40 }) do -- yokes over to the hulls
        f:brace({ 0.20, 0.27, z }, { 0.44, 0.33, z + 0.03 }, 0.045)
        f:brace({ 0.20, 0.27, z + 0.06 }, { 0.44, 0.33, z + 0.09 }, 0.045)
    end
    -- The citadel: buttressed cliffs, two towers of unequal height
    ---@param x number
    ---@param z number
    ---@param w number
    ---@param long number
    ---@param foot number
    ---@param top number
    ---@param seed number
    local function tower(x, z, w, long, foot, top, seed)
        local shape = {
            { foot, w, long, 0 }, { foot + (top - foot) * 0.55, w * 0.86, long * 0.84, 0.030 }, { foot + (top - foot) * 0.58, w * 0.98, long * 0.94, 0.030 },
            { foot + (top - foot) * 0.74, w * 0.96, long * 0.92, 0.034 }, { foot + (top - foot) * 0.77, w * 0.70, long * 0.66, 0.040 }, { top, w * 0.54, long * 0.50, 0.054 },
        }
        ---@param row number[]
        ---@return number[][]
        local function ring(row)
            local hw, hl, c = row[2], row[3], z + row[4]
            return { { x - hw, row[1], c - hl * 0.6 }, { x - hw * 0.6, row[1], c - hl }, { x + hw * 0.6, row[1], c - hl }, { x + hw, row[1], c - hl * 0.6 },
                { x + hw, row[1], c + hl }, { x - hw, row[1], c + hl } }
        end
        for k = 1, #shape do
            local a = ring(shape[k])
            local b = shape[k + 1] and ring(shape[k + 1])
            for i = 1, 6 do
                local j = i % 6 + 1
                if b then
                    f.hull:addQuad(f:point(unpack(a[j])), f:point(unpack(a[i])), f:point(unpack(b[i])), f:point(unpack(b[j])), 0.92)
                    if k % 2 == 1 then
                        local face = f:face(a[j], a[i], b[i], b[j])
                        local wide = (i == 4 or i == 6) and 1 or 0.6
                        local decks = math.floor((shape[k + 1][1] - shape[k][1]) * 34) + 1
                        f:windows(face, math.floor(20 * wide), decks, seed + k * 6 + i, { 0.010 / wide, 0.17 / decks }, 0.36, true)
                        f:clutter(face, 3, seed + k * 6 + i + 0.5, { 0.12, 0.10, 0.016 }, true)
                    end
                else
                    f.hull:addTri({ f.b * x, f.h * shape[k][1], f.l * (z + shape[k][4]) }, f:point(unpack(a[j])), f:point(unpack(a[i])), 0.95)
                end
            end
        end
    end
    tower(0, 0.42, 0.230, 0.270, 0.36, 0.74, 90)
    tower(-0.085, 0.40, 0.110, 0.130, 0.66, 1.36, 100)
    tower(0.120, 0.50, 0.080, 0.105, 0.66, 1.06, 110)
    -- Command decks: one long pane on each tower, under a brow
    f:box(f.glow, -0.085, 1.120, 0.312, 0.060, 0.012, 0.002)
    f:box(f.hull, -0.085, 1.150, 0.312, 0.080, 0.012, 0.016)
    f:box(f.glow, 0.120, 0.920, 0.434, 0.042, 0.010, 0.002)
    f.trim:addSensorMast(f:point(-0.085, 1.34, 0.45), f.h * 0.30, f.h * 0.016)
    f.trim:addSensorMast(f:point(0.120, 1.05, 0.55), f.h * 0.20, f.h * 0.012)
    f:shell(f.hull, { -- a fin up the back of the citadel
        { 0.56, 0, 0.72, 0.012, 0.72, 0.016, 0.40, 0, 0.40 }, { 0.70, 0, 0.98, 0.010, 0.98, 0.026, 0.38, 0, 0.38 },
        { 0.80, 0, 1.04, 0.008, 1.04, 0.022, 0.36, 0, 0.36 },
    })
    -- The keel blade, and the aerials that hang from it
    local keel = {
        { -0.30, 0, -0.64, 0.050, -0.64, 0.030, -0.72, 0, -0.73 }, { -0.12, 0, -0.64, 0.130, -0.64, 0.085, -0.96, 0, -0.98 },
        { 0.30, 0, -0.64, 0.160, -0.64, 0.100, -1.10, 0, -1.12 }, { 0.58, 0, -0.62, 0.140, -0.62, 0.080, -0.98, 0, -1.00 },
        { 0.76, 0, -0.56, 0.090, -0.56, 0.050, -0.70, 0, -0.71 },
    }
    f:shell(f.hull, keel)
    for k = 1, 4 do
        f:windows(f:plate(keel, k, 2), k == 2 and 36 or 20, 7, k + 120, { k == 2 and 0.005 or 0.008, 0.015 }, 0.40)
        f:clutter(f:plate(keel, k, 2), 7, k + 130, { 0.08, 0.10, 0.020 })
    end
    for i, z in ipairs({ -0.02, 0.10, 0.24, 0.40 }) do
        local long = ({ 0.14, 0.30, 0.20, 0.12 })[i]
        f:turned(f.trim, { 0, -0.95, z }, { 0, -1.10 - long, z + 0.02 }, { { 0, 0.030 }, { 0.50, 0.024 }, { 0.52, 0.014 }, { 1, 0.003 } }, 8, true)
    end
    -- The stern: ribbed bulkheads, four great drives and a pair between
    f:cowl(0.690, -0.030, 1.02, 0.255)
    f:drive(0.690, -0.030, 1.02, 0.255)
    f:cowl(0.225, -0.120, 1.05, 0.275)
    f:drive(0.225, -0.120, 1.05, 0.275)
    f:drive(0.110, 0.235, 0.96, 0.090, "vector")
    f:drive(0.110, -0.450, 0.96, 0.090, "vector")
end

--- An Unbound Familiar: a single eye in a cage, held out between two prongs.
---@param f ShipModelFrame
local function familiar(f)
    f:profile(f.hull, { { -0.30, 0.16, 0.24 }, { 0.10, 0.30, 0.46 }, { 0.60, 0.26, 0.40 }, { 0.92, 0.12, 0.20 } })
    f:box(f.hull, 0.50, 0.22, -0.65, 0.25, 0.06, 0.19, true) -- a shelf on each prong, as wide as a gun's pad
    f:profile(f.hull, { -- the prongs, reaching past the eye
        { -1.00, 0.030, 0.07, 0.08, 0.30 }, { -0.72, 0.130, 0.20, 0.04, 0.48 }, { -0.50, 0.150, 0.24, 0.02, 0.52 },
        { 0.30, 0.150, 0.28, 0, 0.53 }, { 0.70, 0.060, 0.16, 0, 0.34 },
    }, true)
    f.glow:addPrism(f:point(0, 0, -0.40), f.l * 0.05, { axis = "z", radiusA = f.h * 0.12, radiusB = f.h * 0.30, sides = 16 })
    f.trim:addTorus(f:point(0, 0, -0.38), f.h * 0.36, f.h * 0.05, { axis = "z", ringSegs = 20, tubeSegs = 6 })
    for i = 0, 2 do -- where its limits were cut out
        f:box(f.trim, 0, 0.44 - i * 0.05, 0.10 + i * 0.20, 0.10, 0.05, 0.06)
    end
    f:wing(f.hull, { { 0.24, 0.12, 0.10, 0.20, 0.56 }, { 0.62, 0.05, 0.05, 0.78, 0.86 } })
    f:drive(0.24, 0, 1.0, 0.20, "blade")
end

--- A Carrion Drone: a crow, wings half folded, with a cutter for a beak.
---@param f ShipModelFrame
local function carrionDrone(f)
    f:profile(f.hull, {
        { -0.62, 0.07, 0.14, 0.10 }, { -0.44, 0.16, 0.34, 0.10 }, { -0.10, 0.22, 0.42, 0 }, { 0.40, 0.18, 0.34, 0 }, { 0.90, 0.08, 0.14, 0.06 },
    })
    f:profile(f.trim, { { -1.00, 0.008, 0.02, -0.16 }, { -0.80, 0.035, 0.09, -0.02 }, { -0.58, 0.060, 0.15, 0.06 } })
    f:box(f.glow, 0.13, 0.22, -0.50, 0.025, 0.05, 0.035, true) -- eyes
    f:wing(f.hull, {
        { 0.14, 0.42, 0.16, 0.10, 0.02 }, { 0.56, 0.32, 0.12, 0.52, 0.10 },
        { 0.92, 0.20, 0.07, 0.30, 0.44 }, { 1.08, 0.04, 0.03, -0.10, 0.90 },
    })
    for i = 0, 2 do -- claws, folded under
        f.trim:addStrut(f:point(0.10 + i * 0.05, -0.34, 0.02 + i * 0.16), f:point(0.16 + i * 0.07, -0.90, -0.14 + i * 0.16),
            f.h * 0.045, { mirror = true, sides = 5 })
    end
    f:drive(0, 0.06, 1.0, 0.20, "blade")
end

--- A Grotesque: a squat stone beast, crouched, with its wings shut and a gun
--- on each shoulder.
---@param f ShipModelFrame
local function grotesque(f)
    f:profile(f.hull, { -- chest and haunches
        { -0.55, 0.16, 0.26, 0.10 }, { -0.25, 0.34, 0.46, 0.02 }, { 0.20, 0.38, 0.50, -0.06 }, { 0.62, 0.30, 0.42, -0.10 }, { 0.92, 0.12, 0.22, -0.06 },
    })
    f:profile(f.hull, { -- the head, thrust forward
        { -1.00, 0.10, 0.10, 0.10 }, { -0.82, 0.17, 0.20, 0.20 }, { -0.60, 0.18, 0.24, 0.28 }, { -0.42, 0.12, 0.18, 0.24 },
    })
    f:box(f.hull, 0.44, 0.24, -0.46, 0.31, 0.07, 0.40, true) -- shoulders, long and wide enough for its guns' pads
    f:box(f.glow, 0.10, 0.30, -0.86, 0.030, 0.045, 0.030, true) -- eyes
    f:box(f.trim, 0, 0.02, -0.94, 0.11, 0.04, 0.08) -- jaw
    f.trim:addStrut(f:point(0.10, 0.42, -0.62), f:point(0.26, 0.90, -0.40), f.h * 0.070, { mirror = true, sides = 5 }) -- horns
    f:profile(f.trim, { -- wings, shut along the back
        { -0.20, 0.03, 0.10, 0.40, 0.34 }, { 0.20, 0.05, 0.36, 0.52, 0.42 }, { 0.70, 0.05, 0.30, 0.40, 0.38 }, { 1.05, 0.02, 0.08, 0.16, 0.26 },
    }, true)
    for i = 0, 1 do -- forelegs and hind legs, claws round an edge that isn't there
        local z = -0.36 + i * 0.80
        f.hull:addStrut(f:point(0.34, -0.20, z), f:point(0.48, -0.72, z - 0.14), f.h * 0.13, { mirror = true, sides = 6 })
        f.trim:addStrut(f:point(0.48, -0.72, z - 0.14), f:point(0.42, -0.88, z - 0.34), f.h * 0.07, { mirror = true, sides = 5 })
    end
    f:drive(0, -0.06, 1.0, 0.22, "blade")
end

--- A Hollow Chorister: a bell with a throat for a clapper, in a ring of pipes.
---@param f ShipModelFrame
local function chorister(f)
    f:lathe(f.hull, 0, 0, {
        { 0.80, 0.10 }, { 0.62, 0.34 }, { 0.20, 0.46 }, { -0.40, 0.56 }, { -0.86, 0.84 }, { -0.92, 0.80 }, { -0.44, 0.48 }, { 0.10, 0.36 },
    }, 20)
    f.glow:addPrism(f:point(0, 0, -0.30), f.l * 0.22, { axis = "z", radiusA = f.h * 0.10, radiusB = f.h * 0.22, sides = 14 })
    f.trim:addTorus(f:point(0, 0, -0.86), f.h * 0.84, f.h * 0.05, { axis = "z", ringSegs = 24, tubeSegs = 6 })
    for i = 0, 5 do -- the pipes, each a little longer than the last
        local a = i / 6 * 2 * math.pi
        local x, y = math.cos(a) * 0.70, math.sin(a) * 0.70
        f.trim:addStrut(f:point(x, y, -0.10 - i * 0.07), f:point(x * 0.86, y * 0.86, 0.72), f.h * 0.075, { sides = 7 })
    end
    f:drive(0, 0, 1.0, 0.16, "blade")
end

--- A Repair Drone: a plain work pod with four arms and a lamp to see by.
---@param f ShipModelFrame
local function mender(f)
    f:profile(f.hull, { { -0.40, 0.20, 0.32 }, { -0.22, 0.32, 0.50 }, { 0.40, 0.32, 0.50 }, { 0.80, 0.16, 0.28 } })
    f.glow:addPrism(f:point(0, 0, -0.44), f.l * 0.04, { axis = "z", radiusA = f.h * 0.20, radiusB = f.h * 0.26, sides = 12 })
    f:box(f.trim, 0.34, 0, 0.08, 0.05, 0.34, 0.26, true) -- parts lockers
    for i, half in ipairs({ 0.03, 0.06, 0.10, 0.13, 0.12, 0.07 }) do -- a flame on its back
        f:box(f.glow, 0, 0.51, -0.14 + i * 0.055, half, 0.02, 0.028)
    end
    for i = 0, 1 do -- arms: up and out, then forward to the work
        local y = i == 0 and 0.34 or -0.34
        local shoulder, elbow, hand = f:point(0.26, y, -0.18), f:point(0.72, y * 1.9, -0.46), f:point(0.42, y * 1.3, -1.00)
        f.trim:addStrut(shoulder, elbow, f.h * 0.075, { mirror = true, sides = 6 })
        f.trim:addStrut(elbow, hand, f.h * 0.055, { mirror = true, sides = 6 })
        f:box(f.hull, 0.72, y * 1.9, -0.46, 0.07, 0.11, 0.06, true)
        f:box(f.glow, 0.42, y * 1.3, -1.00, 0.03, 0.04, 0.03, true)
    end
    f:drive(0.16, 0, 1.0, 0.14, "blade")
end

--- A Grave Lantern: a light in an iron cage, under a hood, on a small engine.
---@param f ShipModelFrame
local function graveLantern(f)
    f:lathe(f.hull, 0, 0, { { -0.30, 0.10 }, { -0.24, 0.62 }, { -0.14, 0.66 }, { 0.16, 0.34 }, { 0.56, 0.28 }, { 0.86, 0.12 } }, 8) -- the hood
    f.glow:addPrism(f:point(0, 0, -0.58), f.l * 0.20, { axis = "z", radiusA = f.h * 0.20, radiusB = f.h * 0.26, sides = 8 })
    for i = 0, 7 do -- the cage
        local a = i / 8 * 2 * math.pi
        local x, y = math.cos(a) * 0.52, math.sin(a) * 0.52
        f.trim:addStrut(f:point(x, y, -0.24), f:point(x * 0.86, y * 0.86, -0.92), f.h * 0.035, { sides = 5 })
    end
    f.trim:addTorus(f:point(0, 0, -0.92), f.h * 0.45, f.h * 0.05, { axis = "z", ringSegs = 16, tubeSegs = 5 })
    f.trim:addPrism(f:point(0, 0, -0.98), f.l * 0.02, { axis = "z", radiusA = f.h * 0.06, radiusB = f.h * 0.30, sides = 8 })
    f:wing(f.trim, { { 0.26, 0.26, 0.06, 0.44, 0.10 }, { 0.92, 0.12, 0.03, 0.78, 0.34 } })
    f:drive(0, 0, 1.0, 0.16, "blade")
end

--- A Pallbearer: a dark casket slung between two long shoulders.
---@param f ShipModelFrame
local function pallbearer(f)
    f:profile(f.hull, { { -0.70, 0.20, 0.30, -0.16 }, { -0.66, 0.24, 0.36, -0.16 }, { -0.24, 0.36, 0.38, -0.16 }, { 0.62, 0.22, 0.34, -0.16 }, { 0.66, 0.18, 0.28, -0.16 } }) -- the casket
    for i, half in ipairs({ 0.03, 0.07, 0.12, 0.17, 0.20, 0.16 }) do -- a flame on the lid
        f:box(f.trim, 0, 0.24, -0.50 + i * 0.12, half, 0.03, 0.06)
    end
    for side = -1, 1, 2 do
        f:box(f.hull, side * 0.72, 0.10, 0.08, 0.16, 0.26, 0.74)
        f:box(f.trim, side * 0.72, 0.40, -0.10, 0.10, 0.06, 0.40)
        f:box(f.glow, side * 0.72, 0.14, -0.67, 0.09, 0.08, 0.02)
        for i = 0, 2 do -- the handles
            f.trim:addStrut(f:point(side * 0.60, 0, -0.38 + i * 0.40), f:point(side * 0.22, -0.10, -0.38 + i * 0.40), f.h * 0.07, { sides = 6 })
        end
        f:drive(side * 0.72, 0.10, 0.92, 0.18, "blade")
    end
end

--- A Picker: a beetle with a pick on each side of its cutting lamp.
---@param f ShipModelFrame
local function picker(f)
    f:profile(f.hull, { { -0.52, 0.16, 0.26 }, { -0.36, 0.30, 0.44 }, { 0.10, 0.40, 0.56, 0.04 }, { 0.56, 0.34, 0.46, 0.04 }, { 0.88, 0.14, 0.22 } })
    f:box(f.trim, 0, 0.60, 0.16, 0.03, 0.05, 0.46) -- the seam of its back
    f.glow:addPrism(f:point(0, -0.04, -0.54), f.l * 0.04, { axis = "z", radiusA = f.h * 0.16, radiusB = f.h * 0.22, sides = 12 })
    -- The picks: out, then in to a point past its nose
    f.trim:addStrut(f:point(0.30, 0, -0.30), f:point(0.66, 0.06, -0.62), f.h * 0.12, { mirror = true, sides = 6 })
    f.trim:addStrut(f:point(0.66, 0.06, -0.62), f:point(0.34, 0, -1.00), f.h * 0.07, { mirror = true, sides = 5 })
    for i = 0, 2 do -- legs, folded
        local z = -0.14 + i * 0.30
        f.trim:addStrut(f:point(0.34, -0.24, z), f:point(0.70, -0.46, z + 0.04), f.h * 0.055, { mirror = true, sides = 5 })
        f.trim:addStrut(f:point(0.70, -0.46, z + 0.04), f:point(0.62, -0.84, z - 0.08), f.h * 0.040, { mirror = true, sides = 5 })
    end
    f:drive(0.14, 0.04, 1.0, 0.15, "blade")
end

--- A Gleaner: a round tank behind a wide hoop, open like a net.
---@param f ShipModelFrame
local function gleaner(f)
    f:lathe(f.hull, 0, 0, { { 0.84, 0.10 }, { 0.66, 0.42 }, { 0.30, 0.56 }, { -0.04, 0.52 }, { -0.24, 0.30 }, { -0.30, 0.10 } }, 18)
    f.trim:addTorus(f:point(0, 0, -0.84), f.h * 0.90, f.h * 0.07, { axis = "z", ringSegs = 28, tubeSegs = 6 })
    f.glow:addTorus(f:point(0, 0, -0.80), f.h * 0.80, f.h * 0.03, { axis = "z", ringSegs = 28, tubeSegs = 5 })
    for i = 0, 5 do -- the ribs that hold it
        local a = (i + 0.5) / 6 * 2 * math.pi
        local x, y = math.cos(a), math.sin(a)
        f.trim:addStrut(f:point(x * 0.86, y * 0.86, -0.82), f:point(x * 0.36, y * 0.36, -0.10), f.h * 0.045, { sides = 5 })
    end
    f.glow:addPrism(f:point(0, 0, -0.30), f.l * 0.04, { axis = "z", radiusA = f.h * 0.14, radiusB = f.h * 0.24, sides = 12 })
    f:drive(0, 0, 1.0, 0.16, "blade")
end

--- A Gravedigger: a long box with a spade for a bow and a lamp on a pole.
---@param f ShipModelFrame
local function gravedigger(f)
    f:profile(f.hull, { { -0.44, 0.22, 0.40 }, { -0.36, 0.32, 0.54 }, { 0.56, 0.36, 0.58 }, { 0.84, 0.18, 0.32 } })
    f:profile(f.trim, { { -1.00, 0.06, 0.03, -0.44 }, { -0.88, 0.42, 0.05, -0.38 }, { -0.62, 0.52, 0.07, -0.26 }, { -0.40, 0.40, 0.09, -0.16 } }) -- the spade
    f.trim:addStrut(f:point(0, -0.18, -0.30), f:point(0, 0.02, 0.10), f.h * 0.09, { sides = 6 })
    f.trim:addStrut(f:point(0.22, 0.50, -0.20), f:point(0.22, 0.94, -0.46), f.h * 0.045, { sides = 5 }) -- the pole
    f:box(f.glow, 0.22, 0.84, -0.52, 0.07, 0.12, 0.05)
    f:box(f.trim, 0.22, 0.98, -0.52, 0.09, 0.03, 0.07)
    for i = 0, 2 do f:box(f.trim, 0, 0.10, -0.16 + i * 0.30, 0.38, 0.54, 0.03) end -- bands, like a coffin's
    f:drive(0.16, 0, 1.0, 0.14, "blade")
end

local builders = {
    graveLantern = graveLantern, pallbearer = pallbearer, picker = picker, gleaner = gleaner, gravedigger = gravedigger,
    familiar = familiar, carrionDrone = carrionDrone, stinger = carrionDrone, grotesque = grotesque, chorister = chorister, mender = mender,
    motes = motes, gaunt = gaunt, drifter = drifter, unmaker = unmaker, attendant = attendant,
    solo = interceptor, fighter = interceptor, pirate = interceptor, pirateScout = interceptor,
    wraith = interceptor, small = escort, security = escort, mercenary = escort,
    compact = naval, medium = naval, large = naval, capital = dreadnought, ironGuard = naval,
    trader = freighter, hiredTrader = freighter, pirateMerchant = freighter,
    blockadeRunner = freighter, behemoth = freighter,
    miner = industrial, pirateMiner = industrial, hiredMiner = industrial, scarab = industrial,
    worker = industrial, hiredWorker = industrial, phoenix = harvester, hiredHarvester = harvester,
    bakunawa = extractor, jormungandr = extractor, drone = survey, sphinx = survey,
    basilisk = twin, titan = supercarrier, minotaur = twin,
    wisp = courier, banshee = jammer, gargoyle = sentinel, gorgon = gazer, selkie = selkie, chimera = chimera,
    roc = carrier, cyclops = siege, nidhogg = refinery,
    tiamat = flagship, cetus = siegePlatform, ouroboros = jumpBreaker, apophis = sunHarvester,
}

local driveStyles = {
    [interceptor] = "vector", wraith = "blade", pirate = "torch", pirateScout = "torch",
    [industrial] = "bell", [freighter] = "bell", blockadeRunner = "vector", pirateMerchant = "torch",
    [survey] = "impeller", [extractor] = "impeller", [harvester] = "blade",
    basilisk = "vector", minotaur = "torch", security = "vector",
    selkie = "vector", gargoyle = "bell", banshee = "impeller",
    tiamat = "crown", cetus = "siege", ouroboros = "coilring", apophis = "crown",
    capital = "siege", titan = "crown", jormungandr = "coilring",
}

---@param hull MeshBuilder
---@param glow MeshBuilder
---@param trim MeshBuilder
---@param dims ShipDims
---@return ShipEngineSpec[]
local function buildDefensePlatformGeometry(hull, glow, trim, dims)
    local L, B, H = dims.length, dims.beam, dims.height
    local R = math.max(L, B) * 0.42
    local hH = H * 0.5
    ---@type ShipEngineSpec[]
    local engines = {}

    -- Central octagonal armored fortress core
    hull:addPrism({ 0, 0, 0 }, H * 0.92, {
        radiusA = R * 0.78, radiusB = R * 0.78, sides = 8, axis = "y", ao = 0.90,
    })
    -- Perimeter protective armor ring
    hull:addTorus({ 0, 0, 0 }, R * 1.02, H * 0.18, {
        minorRy = H * 0.24, ringSegs = 16, tubeSegs = 6, axis = "y", ao = 0.86,
    })
    -- 4 heavy radial bastion arms + dark outer sensor/shield emitter collars
    for i = 0, 3 do
        local ang = i * (math.pi * 0.5)
        local ca, sa = math.cos(ang), math.sin(ang)
        hull:addBox({ ca * R * 0.72, 0, sa * R * 0.72 },
            { R * 0.42, hH * 0.55, R * 0.22 }, { ao = 0.88, yaw = -ang })
        trim:addBox({ ca * R * 1.08, 0, sa * R * 1.08 },
            { R * 0.14, hH * 0.64, R * 0.26 }, { ao = 0.72, yaw = -ang })
    end
    -- Dorsal command dome & tall targeting sensor spire
    hull:addPrism({ 0, hH * 0.76, 0 }, H * 0.36, {
        radiusA = R * 0.42, radiusB = R * 0.28, sides = 8, axis = "y", ao = 0.94,
    })
    trim:addSensorMast({ 0, hH * 1.12, 0 }, H * 0.88, R * 0.075, { ao = 0.86 })
    -- Ventral reactor core housing
    trim:addPrism({ 0, -hH * 0.82, 0 }, H * 0.42, {
        radiusA = R * 0.34, radiusB = R * 0.46, sides = 8, axis = "y", ao = 0.74,
    })
    -- Glowing perimeter defense beacons & reactor collar
    glow:addTorus({ 0, hH * 0.46, 0 }, R * 0.80, H * 0.04, { ringSegs = 16, tubeSegs = 4, axis = "y" })
    glow:addPrism({ 0, hH * 2.02, 0 }, H * 0.12, { radiusA = R * 0.08, radiusB = R * 0.08, sides = 6, axis = "y" })

    return engines
end

-------------------------------------------------------------------------------
--- Build hull + glow (+ optional dark trim) geometry into existing MeshBuilders
--- for any named archetype (called by `CapitalHullGenerator` as well as
--- standalone ship builders).
---@param archetype string
---@param hull MeshBuilder
---@param glow MeshBuilder
---@param dims ShipDims
---@param rng RNG|nil
---@param trim MeshBuilder|nil
---@return ShipEngineSpec[] engines
---@return ShipDoorPlan|nil doors what opens on it, to be drawn apart from the hull (ShipModels.doorPart)
function ShipModels.emitArchetype(archetype, hull, glow, dims, rng, trim)
    if archetype == "defensePlatform" or archetype == "ironGun" then
        return buildDefensePlatformGeometry(hull, glow, trim or hull, dims)
    end
    local build = builders[archetype] or escort
    local frame = setmetatable({
        driveStyle = driveStyles[archetype] or driveStyles[build] or "turbine",
        hull = hull, glow = glow, trim = trim or hull, engines = {},
        b = dims.beam * 0.5, h = dims.height * 0.5, l = dims.length * 0.5,
        variant = rng and rng:getUniform() or 0.5,
    }, Frame)
    build(frame, archetype)
    return frame.engines, frame.doors
end

--- How many steps a ship's doors take to open.
local DOOR_STEPS = 40

--- A ship's doors as one of its render parts, shut. Each step of their swing
--- is made the first time it is seen, and kept with the model.
---@param plan ShipDoorPlan
---@param material MaterialInstance
---@return MeshWithMaterial|nil
function ShipModels.doorPart(plan, material)
    ---@type table<integer, MeshWithMaterial>
    local made = {}
    ---@type ShipDoors
    local doors
    doors = {
        steps = DOOR_STEPS,
        bays = plan.bays,
        at = function(_, step)
            if not made[step] then
                local mesh = MeshBuilder.new()
                plan.emit(mesh, step / DOOR_STEPS)
                -- (too short-lived a sight for a simpler mesh far off)
                local part = MeshBuilder.assemble({ { mesh = mesh, material = material } }, { lod = false })[1]
                if part then part.doors = doors end
                made[step] = part
            end
            return made[step]
        end,
    }
    return doors:at(0)
end

-- Finish families in metal.glsl: interceptor, line ship, industrial,
-- raider, field coil, carrier, stealth, railgun. Dimensions locate detail
-- relative to each silhouette instead of repeating a tile over the model.
local finishes = {
    [interceptor] = 1, [escort] = 1, [naval] = 2, [twin] = 2,
    [industrial] = 3, [freighter] = 3, [harvester] = 5,
    [survey] = 5, [extractor] = 5,
    pirate = 4, pirateScout = 4, pirateMiner = 4, pirateMerchant = 4,
    capital = 2, titan = 6, wraith = 7, blockadeRunner = 7, basilisk = 8,
    gorgon = 2, chimera = 3, selkie = 7, banshee = 5, gargoyle = 2,
    roc = 6, cyclops = 8, nidhogg = 3,
    tiamat = 6, cetus = 2, ouroboros = 5, apophis = 5, gaunt = 7,
    -- (9: a skin, not plates)
    drifter = 9, unmaker = 9, attendant = 9,
}

---@param archetype string
---@param faction string|nil
---@param customMaterial MaterialInstance|nil
---@param wearSeed number|nil
---@param dims { length: number, beam: number, height: number }|nil
---@return MaterialInstance hull
---@return MaterialInstance glow
---@return ShipPalette palette
---@return MaterialInstance trim
function ShipModels.materialsFor(archetype, faction, customMaterial, wearSeed, dims)
    local pal = paletteFor(archetype, faction)
    local hullTex = ARCHETYPE_TEX[archetype] or pal.hullTex or "01"
    local trimTex = pal.trimTex or (hullTex == "03" and "01" or "03")
    dims = dims or ShipModels.defaultDimensions(archetype)
    local finish = finishes[archetype] or finishes[builders[archetype]] or 1
    local pattern = { dims.beam * 0.5, dims.length * 0.5, finish, 1.0 + (wearSeed or 0.12) }
    local hullMat = customMaterial
        or MeshBuilder.metalMaterial(pal.paint, pattern, hullTex, 1.0)
    local materials = require("Shared.Registries.Materials")
    local glowMat = MeshBuilder.emissiveMaterial(pal.glow[1], pal.glow[2], pal.glow[3], GLOW_INTENSITY, materials.DriveGlow)
    local trimMat = finish == 9 and MeshBuilder.metalMaterial({ pal.trim[1], pal.trim[2], pal.trim[3], pal.paint[4] }, pattern,
        trimTex, 1.0) or MeshBuilder.shipTrim(trimTex, materials.DriveMetal, dims)
    return hullMat, glowMat, pal, trimMat
end

--- The most lamps one ship gets (`ShipModels.lampsOf`)
local MAX_LAMPS = 4

--- Where a ship's glowing parts (canopy, visors, nav lights) light the hull
--- round them: the glow builder's tracked parts (`MeshBuilder:trackParts`),
--- leaving out the rings in the nozzles (the engines light those), the
--- biggest first, at most MAX_LAMPS. In the engines' space (`z = -zMesh`,
--- as `toWorldScaled` takes it), each `{ x, y, z, size, r, g, b }`.
---@param glow MeshBuilder tracking since before the geometry was emitted
---@param engines HullEnginePoint[] the emitted engines
---@param archetype string
---@param faction string|nil
---@return HullLampPoint[]
function ShipModels.lampsOf(glow, engines, archetype, faction)
    local pal = paletteFor(archetype, faction)
    local parts = glow:takeParts()
    ---@type { x: number, y: number, z: number, size: number, r: number, g: number, b: number }[]
    local lamps = {}
    for _, part in ipairs(parts) do
        local nozzle = false
        for _, e in ipairs(engines) do
            local dx, dy, dz = part.x - e.x, part.y - e.y, part.z + e.z
            if dx * dx + dy * dy + dz * dz < (e.radius * 2.0) ^ 2 then nozzle = true break end
        end
        if not nozzle and part.size > 0 then
            lamps[#lamps + 1] = {
                x = part.x, y = part.y, z = -part.z, size = part.size,
                r = pal.glow[1], g = pal.glow[2], b = pal.glow[3],
            }
        end
    end
    table.sort(lamps, function(a, b) return a.size > b.size end)
    for i = #lamps, MAX_LAMPS + 1, -1 do lamps[i] = nil end
    return lamps
end

--- Recommended default dimensions for each ship archetype.
---@param archetype string
---@return ShipDims
function ShipModels.defaultDimensions(archetype)
    if archetype == "solo" or archetype == "fighter" or archetype == "pirateScout" then
        return { length = 4.4, beam = 2.0, height = 1.0 }
    elseif archetype == "drone" then
        return { length = 3.6, beam = 2.4, height = 1.1 }
    elseif archetype == "defensePlatform" or archetype == "ironGun" then
        return { length = 4.6, beam = 4.6, height = 2.0 }
    elseif archetype == "worker" or archetype == "hiredWorker" then
        return { length = 3.8, beam = 2.2, height = 1.4 }
    elseif archetype == "miner" or archetype == "pirateMiner" or archetype == "hiredMiner" or archetype == "hiredHarvester" then
        return { length = 5.2, beam = 2.8, height = 1.6 }
    elseif archetype == "trader" or archetype == "hiredTrader" or archetype == "pirateMerchant" or archetype == "blockadeRunner" then
        return { length = 6.2, beam = 2.4, height = 1.5 }
    elseif archetype == "compact" then
        return { length = 5.2, beam = 2.2, height = 1.35 }
    elseif archetype == "medium" then
        return { length = 5.4, beam = 2.3, height = 1.45 }
    elseif archetype == "large" or archetype == "ironGuard" then
        return { length = 5.6, beam = 2.5, height = 1.55 }
    elseif archetype == "capital" then
        return { length = 10.4, beam = 5.0, height = 2.50 }
    elseif archetype == "scarab" then
        return { length = 5.4, beam = 3.0, height = 1.65 }
    elseif archetype == "phoenix" then
        return { length = 5.2, beam = 3.6, height = 1.50 }
    elseif archetype == "behemoth" then
        return { length = 6.6, beam = 2.8, height = 1.65 }
    elseif archetype == "bakunawa" then
        return { length = 7.0, beam = 3.0, height = 1.80 }
    elseif archetype == "jormungandr" then
        return { length = 11.7, beam = 4.42, height = 2.60 }
    elseif archetype == "wraith" then
        return { length = 5.0, beam = 3.2, height = 0.95 }
    elseif archetype == "sphinx" then
        return { length = 5.2, beam = 2.8, height = 1.80 }
    elseif archetype == "basilisk" then
        return { length = 6.8, beam = 2.5, height = 1.35 }
    elseif archetype == "minotaur" then
        return { length = 5.4, beam = 3.4, height = 1.50 }
    elseif archetype == "titan" then
        return { length = 9.8, beam = 4.8, height = 3.00 }
    elseif archetype == "wisp" then
        return { length = 5.4, beam = 1.7, height = 0.95 }
    elseif archetype == "banshee" then
        return { length = 4.6, beam = 3.4, height = 1.30 }
    elseif archetype == "gargoyle" then
        return { length = 3.6, beam = 3.6, height = 1.80 }
    elseif archetype == "gorgon" then
        return { length = 6.4, beam = 2.7, height = 1.80 }
    elseif archetype == "selkie" then
        return { length = 5.8, beam = 2.6, height = 1.45 }
    elseif archetype == "chimera" then
        return { length = 5.8, beam = 3.1, height = 1.60 }
    elseif archetype == "roc" then
        return { length = 6.8, beam = 4.2, height = 1.70 }
    elseif archetype == "cyclops" then
        return { length = 7.4, beam = 2.5, height = 2.00 }
    elseif archetype == "nidhogg" then
        return { length = 6.8, beam = 3.4, height = 2.10 }
    elseif archetype == "tiamat" then
        return { length = 11.44, beam = 5.46, height = 3.12 }
    elseif archetype == "cetus" then
        return { length = 11.18, beam = 5.20, height = 3.38 }
    elseif archetype == "ouroboros" then
        return { length = 9.88, beam = 8.58, height = 2.34 }
    elseif archetype == "apophis" then
        return { length = 11.7, beam = 9.36, height = 2.86 }
    end
    if archetype == "familiar" then return { length = 3.4, beam = 2.2, height = 1.1 } end
    if archetype == "carrionDrone" or archetype == "stinger" then return { length = 2.8, beam = 3.0, height = 1.0 } end
    if archetype == "grotesque" then return { length = 2.8, beam = 2.2, height = 1.5 } end
    if archetype == "chorister" then return { length = 2.2, beam = 1.7, height = 1.7 } end
    if archetype == "graveLantern" then return { length = 2.4, beam = 1.6, height = 1.4 } end
    if archetype == "pallbearer" then return { length = 2.8, beam = 2.4, height = 1.1 } end
    if archetype == "picker" then return { length = 2.4, beam = 2.0, height = 1.2 } end
    if archetype == "gleaner" then return { length = 2.6, beam = 1.9, height = 1.9 } end
    if archetype == "gravedigger" then return { length = 2.6, beam = 1.9, height = 1.3 } end
    if archetype == "mender" then return { length = 2.4, beam = 2.2, height = 1.2 } end
    if archetype == "motes" then return { length = 6.0, beam = 6.0, height = 3.6 } end
    if archetype == "drifter" then return { length = 8.0, beam = 5.4, height = 4.6 } end
    if archetype == "unmaker" then return { length = 6.0, beam = 6.0, height = 6.0 } end
    if archetype == "attendant" then return { length = 3.0, beam = 3.0, height = 12.0 } end
    if archetype == "gaunt" then return { length = 8.0, beam = 5.0, height = 3.8 } end
    return { length = 5.0, beam = 2.2, height = 1.3 }
end

--- Build a complete standalone ship model (`{ mesh, meshes, engines, dimensions }`).
---@param seed GameSeed
---@param archetype string
---@param opts { faction?: string, dimensions?: ShipDims, material?: MaterialInstance }|nil { faction?, dimensions?, material? }
---@return GeneratedShipGeometry
function ShipModels.build(seed, archetype, opts)
    opts = opts or {}
    local rng = RNG.Create(seed or 1)
    local dims = opts.dimensions or ShipModels.defaultDimensions(archetype)
    local hull = MeshBuilder.new()
    local glow = MeshBuilder.new()
    local trim = MeshBuilder.new()
    glow:trackParts()
    local engines, doors = ShipModels.emitArchetype(archetype, hull, glow, dims, rng, trim)
    local lamps = ShipModels.lampsOf(glow, engines, archetype, opts.faction)
    local hullMesh = hull:getMesh()
    local hullMat, glowMat, _, trimMat = ShipModels.materialsFor(archetype, opts.faction, opts.material,
        rng:getUniform(), dims)
    local meshes = MeshBuilder.assemble({
        { mesh = hullMesh, material = hullMat },
        { mesh = trim,     material = trimMat },
        { mesh = glow,     material = glowMat },
    })
    if doors then meshes[#meshes + 1] = ShipModels.doorPart(doors, hullMat) end
    return {
        mesh = hullMesh,
        meshes = meshes,
        engines = engines,
        lamps = lamps,
        dimensions = dims,
    }
end

return ShipModels
