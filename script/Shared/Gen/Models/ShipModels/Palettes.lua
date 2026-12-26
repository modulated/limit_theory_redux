--- Faction/role hull paint palettes, emissive accents, and texture overrides
--- for procedural ship models.
local Palettes = {}

--- How bright a ship's unlit accents (canopy glass, visors, nav lights,
--- the ring in each nozzle) are against their palette colour
Palettes.GLOW_INTENSITY = 0.79

-- Faction/role hull paint accents (for Materials.Metal paintColor),
-- emissive accent colors (cockpit glass, bridge strips, nav beacons), and
-- texture set pairings (`hullTex` + contrasting `trimTex`).
---@type table<string, ShipPalette>
Palettes.PALETTES = {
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
---@type table<string, string>
Palettes.ARCHETYPE_TEX = {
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
function Palettes.paletteFor(archetype, faction)
    if archetype and Palettes.PALETTES[archetype] then return Palettes.PALETTES[archetype] end
    if faction and Palettes.PALETTES[faction] then return Palettes.PALETTES[faction] end
    return Palettes.PALETTES.default
end

return Palettes
