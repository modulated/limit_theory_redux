--- Placeholder 3D ship models for every hull class and NPC/player role.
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

-- Faction/role hull paint accents (for Materials.Metal paintColor) and
-- emissive accent colors (cockpit glass, bridge strips, nav beacons).
local PALETTES = {
    player          = { paint = { 0.30, 0.72, 0.96, 0.55 }, glow = { 0.35, 0.88, 1.00 }, trim = { 0.25, 0.95, 0.55 } },
    security        = { paint = { 0.25, 0.55, 1.00, 0.65 }, glow = { 0.35, 0.75, 1.00 }, trim = { 0.85, 0.95, 1.00 } },
    pirate          = { paint = { 0.92, 0.24, 0.16, 0.68 }, glow = { 1.00, 0.45, 0.15 }, trim = { 1.00, 0.25, 0.18 } },
    pirateScout     = { paint = { 0.96, 0.32, 0.14, 0.70 }, glow = { 1.00, 0.52, 0.16 }, trim = { 1.00, 0.30, 0.15 } },
    pirateMerchant  = { paint = { 0.72, 0.30, 0.18, 0.58 }, glow = { 1.00, 0.58, 0.22 }, trim = { 0.95, 0.40, 0.18 } },
    mercenary       = { paint = { 0.76, 0.66, 0.30, 0.55 }, glow = { 1.00, 0.78, 0.32 }, trim = { 0.90, 0.72, 0.28 } },
    trader          = { paint = { 0.72, 0.74, 0.58, 0.48 }, glow = { 0.65, 0.90, 1.00 }, trim = { 0.95, 0.78, 0.32 } },
    miner           = { paint = { 0.96, 0.74, 0.16, 0.72 }, glow = { 1.00, 0.82, 0.28 }, trim = { 1.00, 0.62, 0.12 } },
    worker          = { paint = { 0.88, 0.64, 0.18, 0.65 }, glow = { 1.00, 0.84, 0.35 }, trim = { 0.35, 0.92, 0.82 } },
    drone           = { paint = { 0.28, 0.85, 0.68, 0.62 }, glow = { 0.25, 1.00, 0.78 }, trim = { 0.35, 0.95, 1.00 } },
    defensePlatform = { paint = { 0.32, 0.76, 0.62, 0.62 }, glow = { 0.32, 0.98, 0.65 }, trim = { 0.40, 0.88, 1.00 } },
    default         = { paint = { 0.48, 0.64, 0.82, 0.45 }, glow = { 0.40, 0.85, 1.00 }, trim = { 0.45, 0.88, 1.00 } },
}

local function paletteFor(archetype, faction)
    if archetype and PALETTES[archetype] then return PALETTES[archetype] end
    if faction and PALETTES[faction] then return PALETTES[faction] end
    return PALETTES.default
end

--- Helper to record an engine nozzle in `EnginePlumeSystem` coordinates
--- (`e.z = -zMesh` so `toWorldScaled` places plumes right at mesh `+zMesh`).
local function addEngine(engines, hull, glow, x, y, zMesh, rBase, rTip, len, mirror)
    hull:addEngineBell({ x, y, zMesh }, rBase, rTip, len, { sides = 8, ao = 0.74, mirror = mirror })
    -- Subtle glowing inner plasma ring at exhaust exit
    glow:addPrism({ x, y, zMesh + len * 0.44 }, len * 0.10, {
        radiusA = rTip * 0.62, radiusB = rTip * 0.62, sides = 8, axis = "z", mirror = mirror,
    })
    local nozzleZ = -(zMesh + len * 0.50)
    engines[#engines + 1] = { x = x, y = y, z = nozzleZ, radius = rTip * 0.92 }
    if mirror and math.abs(x) > 1e-4 then
        engines[#engines + 1] = { x = -x, y = y, z = nozzleZ, radius = rTip * 0.92 }
    end
end

-------------------------------------------------------------------------------
-- 1. SOLO / LIGHT FIGHTER (sleek angular interceptor, delta wings, dorsal fin)
-------------------------------------------------------------------------------
local function buildSoloGeometry(hull, glow, dims, rng)
    local L, B, H = dims.length, dims.beam, dims.height
    local hL, hB, hH = L * 0.5, B * 0.5, H * 0.5
    local engines = {}

    -- Sleek chined needle-nose fuselage (-hL bow -> +hL stern)
    hull:addChinedLoft({
        { z = -hL * 1.04, x = hB * 0.08, y = hH * 0.12, yOff = -hH * 0.06, ao = 0.94 },
        { z = -hL * 0.62, x = hB * 0.36, y = hH * 0.34, yOff = -hH * 0.02, ao = 0.92 },
        { z = -hL * 0.18, x = hB * 0.64, y = hH * 0.52, yOff =  0.00,      ao = 0.90 },
        { z =  hL * 0.30, x = hB * 0.72, y = hH * 0.50, yOff =  0.00,      ao = 0.86 },
        { z =  hL * 0.74, x = hB * 0.60, y = hH * 0.42, yOff =  0.00,      ao = 0.80 },
        { z =  hL * 0.94, x = hB * 0.44, y = hH * 0.32, yOff =  0.00,      ao = 0.72 },
    })

    -- Raised fighter cockpit frame + glowing canopy glass
    hull:addWedge({ 0, hH * 0.56, -hL * 0.16 }, { hB * 0.28, hH * 0.24, hL * 0.26 }, "fore", { ao = 0.94 })
    glow:addWedge({ 0, hH * 0.60, -hL * 0.20 }, { hB * 0.22, hH * 0.17, hL * 0.20 }, "fore")

    -- Swept delta wings (optional slight wing variation from seed)
    local sweep = rng and rng:getUniformRange(0.28, 0.48) or 0.38
    local dihedral = rng and rng:getUniformRange(-0.10, 0.08) or -0.04
    hull:addWing({
        rootX = hB * 0.52, rootY = -hH * 0.04, rootZ = hL * 0.12,
        span = hB * 1.15, rootChord = L * 0.46, tipChord = L * 0.16,
        rootThick = H * 0.16, tipThick = H * 0.05,
        sweepZ = hL * sweep, dihedralY = hH * dihedral,
        ao = 0.90, mirror = true,
    })
    -- Wingtip vertical stabilizer winglets + nav lights
    local tipX = hB * 1.64
    local tipZ = hL * (0.12 + sweep)
    local tipY = -hH * 0.04 + hH * dihedral
    hull:addBox({ tipX, tipY + hH * 0.18, tipZ }, { hB * 0.04, hH * 0.32, hL * 0.14 }, {
        ao = 0.86, foreScaleY = 0.65, mirror = true,
    })
    glow:addBox({ tipX + hB * 0.04, tipY, tipZ - hL * 0.04 }, { hB * 0.03, hH * 0.04, hL * 0.06 }, { mirror = true })

    -- Dorsal spine fin
    hull:addBox({ 0, hH * 0.68, hL * 0.44 }, { hB * 0.06, hH * 0.36, hL * 0.28 }, {
        ao = 0.88, foreScaleY = 0.45,
    })

    -- Twin recessed stern engine nacelles + thruster bells
    hull:addPrism({ hB * 0.34, 0, hL * 0.68 }, L * 0.24, {
        radiusA = hH * 0.28, radiusB = hH * 0.30, sides = 8, axis = "z", ao = 0.82, mirror = true,
    })
    addEngine(engines, hull, glow, hB * 0.34, 0, hL * 0.92, hH * 0.24, hH * 0.28, L * 0.12, true)

    return engines
end

-------------------------------------------------------------------------------
-- 2. SMALL GUNSHIP / CORVETTE (armored twin-chine nose, outboard engine pods)
-------------------------------------------------------------------------------
local function buildSmallGunshipGeometry(hull, glow, dims, rng)
    local L, B, H = dims.length, dims.beam, dims.height
    local hL, hB, hH = L * 0.5, B * 0.5, H * 0.5
    local engines = {}

    hull:addChinedLoft({
        { z = -hL * 1.00, x = hB * 0.26, y = hH * 0.22, yOff = -hH * 0.05, ao = 0.94 },
        { z = -hL * 0.58, x = hB * 0.62, y = hH * 0.48, yOff =  0.00,      ao = 0.92 },
        { z = -hL * 0.08, x = hB * 0.86, y = hH * 0.64, yOff =  0.02,      ao = 0.90 },
        { z =  hL * 0.46, x = hB * 0.88, y = hH * 0.62, yOff =  0.02,      ao = 0.86 },
        { z =  hL * 0.88, x = hB * 0.62, y = hH * 0.46, yOff =  0.00,      ao = 0.78 },
    })

    -- Forward armored strake plates flanking the nose
    hull:addBeveledBox({ hB * 0.42, -hH * 0.02, -hL * 0.44 }, { hB * 0.18, hH * 0.20, hL * 0.38 }, 0.08, {
        ao = 0.88, foreScale = 0.62, mirror = true,
    })

    -- Armored bridge housing + recessed glowing visor strip
    hull:addBeveledBox({ 0, hH * 0.72, -hL * 0.04 }, { hB * 0.38, hH * 0.24, hL * 0.30 }, 0.08, {
        ao = 0.94, foreScale = 0.74,
    })
    glow:addBox({ 0, hH * 0.74, -hL * 0.30 }, { hB * 0.24, hH * 0.08, hL * 0.04 })

    -- Stubby armored wings connecting twin heavy outboard engine nacelles
    hull:addWing({
        rootX = hB * 0.76, rootY = 0, rootZ = hL * 0.36,
        span = hB * 0.54, rootChord = L * 0.32, tipChord = L * 0.22,
        rootThick = H * 0.20, tipThick = H * 0.12,
        sweepZ = hL * 0.16, dihedralY = -hH * 0.06,
        ao = 0.86, mirror = true,
    })
    -- Outboard engine nacelles
    hull:addBeveledBox({ hB * 1.18, -hH * 0.06, hL * 0.52 }, { hB * 0.24, hH * 0.30, hL * 0.38 }, 0.08, {
        ao = 0.84, foreScale = 0.74, mirror = true,
    })
    -- Running light strips on outboard pods
    glow:addBox({ hB * 1.42, -hH * 0.06, hL * 0.34 }, { hB * 0.03, hH * 0.05, hL * 0.18 }, { mirror = true })

    -- 3 stern thruster bells (central + twin outboard)
    addEngine(engines, hull, glow, 0, 0, hL * 0.90, hH * 0.30, hH * 0.34, L * 0.12, false)
    addEngine(engines, hull, glow, hB * 1.18, -hH * 0.06, hL * 0.90, hH * 0.22, hH * 0.26, L * 0.12, true)

    return engines
end

-------------------------------------------------------------------------------
-- 3. PIRATE RAIDER & PIRATE SCOUT (forward-swept jagged wings, bow mandibles)
-------------------------------------------------------------------------------
local function buildPirateGeometry(hull, glow, dims, isScout)
    local L, B, H = dims.length, dims.beam, dims.height
    local hL, hB, hH = L * 0.5, B * 0.5, H * 0.5
    local engines = {}

    -- Aggressive angular dart fuselage
    hull:addChinedLoft({
        { z = -hL * 1.02, x = hB * 0.16, y = hH * 0.18, ao = 0.90 },
        { z = -hL * 0.45, x = hB * 0.62, y = hH * 0.46, ao = 0.88 },
        { z =  hL * 0.18, x = hB * 0.84, y = hH * 0.58, ao = 0.84 },
        { z =  hL * 0.78, x = hB * 0.58, y = hH * 0.42, ao = 0.76 },
    })

    -- Twin jagged forward bow mandibles / ram spikes
    hull:addBeveledBox({ hB * 0.38, -hH * 0.04, -hL * 0.72 }, { hB * 0.12, hH * 0.16, hL * 0.46 }, 0.05, {
        ao = 0.86, foreScale = 0.35, yaw = 0.06, mirror = true,
    })

    -- Aggressive forward-swept raider wings
    local span = isScout and (hB * 1.05) or (hB * 1.25)
    hull:addWing({
        rootX = hB * 0.66, rootY = 0, rootZ = hL * 0.24,
        span = span, rootChord = L * 0.36, tipChord = L * 0.14,
        rootThick = H * 0.16, tipThick = H * 0.05,
        sweepZ = -hL * 0.48, -- forward-swept!
        dihedralY = -hH * 0.18,
        ao = 0.84, mirror = true,
    })
    -- Upper canted dagger fins
    hull:addWing({
        rootX = hB * 0.52, rootY = hH * 0.24, rootZ = hL * 0.32,
        span = span * 0.55, rootChord = L * 0.26, tipChord = L * 0.08,
        rootThick = H * 0.10, tipThick = H * 0.04,
        sweepZ = hL * 0.22, dihedralY = hH * 0.55,
        ao = 0.82, mirror = true,
    })

    -- Low-slung armored cockpit + menacing amber/red visor slit
    hull:addWedge({ 0, hH * 0.60, -hL * 0.10 }, { hB * 0.30, hH * 0.20, hL * 0.26 }, "fore", { ao = 0.86 })
    glow:addBox({ 0, hH * 0.60, -hL * 0.28 }, { hB * 0.24, hH * 0.06, hL * 0.05 })
    -- Glowing wingtip hazard strobes
    glow:addBox({ hB * 0.66 + span, -hH * 0.18, hL * 0.24 - hL * 0.48 },
        { hB * 0.05, hH * 0.05, hL * 0.08 }, { mirror = true })

    -- Exposed twin outboard thruster pods
    local engX = isScout and (hB * 0.42) or (hB * 0.72)
    hull:addPrism({ engX, -hH * 0.06, hL * 0.58 }, L * 0.34, {
        radiusA = hH * 0.24, radiusB = hH * 0.28, sides = 6, axis = "z", ao = 0.78, mirror = true,
    })
    addEngine(engines, hull, glow, engX, -hH * 0.06, hL * 0.88, hH * 0.22, hH * 0.27, L * 0.12, true)
    if not isScout then
        addEngine(engines, hull, glow, 0, hH * 0.04, hL * 0.84, hH * 0.22, hH * 0.26, L * 0.11, false)
    end

    return engines
end

-------------------------------------------------------------------------------
-- 4. SECURITY PATROL CORVETTE (crisp naval wedge, dorsal sensor fin, strobes)
-------------------------------------------------------------------------------
local function buildSecurityGeometry(hull, glow, dims)
    local L, B, H = dims.length, dims.beam, dims.height
    local hL, hB, hH = L * 0.5, B * 0.5, H * 0.5
    local engines = {}

    hull:addChinedLoft({
        { z = -hL * 1.04, x = hB * 0.20, y = hH * 0.20, ao = 0.96 },
        { z = -hL * 0.52, x = hB * 0.68, y = hH * 0.46, ao = 0.94 },
        { z =  hL * 0.10, x = hB * 0.92, y = hH * 0.60, ao = 0.92 },
        { z =  hL * 0.66, x = hB * 0.84, y = hH * 0.54, ao = 0.88 },
        { z =  hL * 0.92, x = hB * 0.58, y = hH * 0.42, ao = 0.82 },
    })

    -- Crisp swept naval wing-strakes
    hull:addWing({
        rootX = hB * 0.80, rootY = -hH * 0.04, rootZ = hL * 0.16,
        span = hB * 0.62, rootChord = L * 0.44, tipChord = L * 0.18,
        rootThick = H * 0.16, tipThick = H * 0.06,
        sweepZ = hL * 0.24, dihedralY = 0.0,
        ao = 0.92, mirror = true,
    })

    -- Elevated naval bridge & dorsal comms fin
    hull:addBeveledBox({ 0, hH * 0.72, hL * 0.06 }, { hB * 0.34, hH * 0.24, hL * 0.28 }, 0.08, {
        ao = 0.96, foreScale = 0.78,
    })
    hull:addBox({ 0, hH * 1.06, hL * 0.26 }, { hB * 0.05, hH * 0.30, hL * 0.20 }, { ao = 0.92, foreScaleY = 0.55 })

    -- Patrol lightbars & glowing bridge visor
    glow:addBox({ 0, hH * 0.74, -hL * 0.20 }, { hB * 0.24, hH * 0.07, hL * 0.04 })
    glow:addBox({ hB * 0.48, hH * 0.52, -hL * 0.34 }, { hB * 0.12, hH * 0.04, hL * 0.18 }, { mirror = true })

    addEngine(engines, hull, glow, 0, 0, hL * 0.94, hH * 0.26, hH * 0.30, L * 0.12, false)
    addEngine(engines, hull, glow, hB * 0.48, -hH * 0.04, hL * 0.92, hH * 0.20, hH * 0.24, L * 0.11, true)

    return engines
end

-------------------------------------------------------------------------------
-- 5. COMBAT DRONE (compact angular hexagonal autonomous frame + central eye)
-------------------------------------------------------------------------------
local function buildDroneGeometry(hull, glow, dims)
    local L, B, H = dims.length, dims.beam, dims.height
    local hL, hB, hH = L * 0.5, B * 0.5, H * 0.5
    local engines = {}

    -- Compact diamond-hex autonomous core
    hull:addChinedLoft({
        { z = -hL * 0.85, x = hB * 0.34, y = hH * 0.34, ao = 0.94 },
        { z = -hL * 0.15, x = hB * 0.92, y = hH * 0.62, ao = 0.92 },
        { z =  hL * 0.42, x = hB * 0.82, y = hH * 0.54, ao = 0.88 },
        { z =  hL * 0.84, x = hB * 0.42, y = hH * 0.36, ao = 0.80 },
    })

    -- X-wing autonomous stabilizer vanes
    for _, ySign in ipairs({ -1, 1 }) do
        hull:addWing({
            rootX = hB * 0.72, rootY = ySign * hH * 0.18, rootZ = hL * 0.16,
            span = hB * 0.72, rootChord = L * 0.28, tipChord = L * 0.10,
            rootThick = H * 0.10, tipThick = H * 0.04,
            sweepZ = hL * 0.18, dihedralY = ySign * hH * 0.46,
            ao = 0.88, mirror = true,
        })
    end

    -- Prominent glowing autonomous sensor eye on the nose
    hull:addPrism({ 0, 0, -hL * 0.86 }, L * 0.08, {
        radiusA = hH * 0.28, radiusB = hH * 0.34, sides = 8, axis = "z", ao = 0.72,
    })
    glow:addPrism({ 0, 0, -hL * 0.92 }, L * 0.06, {
        radiusA = hH * 0.20, radiusB = hH * 0.22, sides = 8, axis = "z",
    })
    -- Dorsal telemetry beacon
    glow:addBox({ 0, hH * 0.66, 0 }, { hB * 0.18, hH * 0.05, hL * 0.24 })

    addEngine(engines, hull, glow, 0, 0, hL * 0.86, hH * 0.28, hH * 0.34, L * 0.14, false)

    return engines
end

-------------------------------------------------------------------------------
-- 6. FRIGATE / CRUISER / BATTLESHIP / CAPITAL WARSHIPS (tiered naval hulls)
-------------------------------------------------------------------------------
local function buildWarshipGeometry(hull, glow, dims, tier)
    -- tier: "compact" | "medium" | "large" | "capital"
    local L, B, H = dims.length, dims.beam, dims.height
    local hL, hB, hH = L * 0.5, B * 0.5, H * 0.5
    local engines = {}

    local isHeavy = (tier == "large" or tier == "capital")
    local isCapital = (tier == "capital")

    -- Main armored chined hull
    hull:addChinedLoft({
        { z = -hL * 1.00, x = hB * (isHeavy and 0.42 or 0.28), y = hH * 0.28, ao = 0.94 },
        { z = -hL * 0.68, x = hB * 0.76, y = hH * 0.58, ao = 0.92 },
        { z = -hL * 0.22, x = hB * 0.96, y = hH * 0.78, ao = 0.90 },
        { z =  hL * 0.34, x = hB * 1.00, y = hH * 0.82, ao = 0.88 },
        { z =  hL * 0.74, x = hB * 0.88, y = hH * 0.68, ao = 0.84 },
        { z =  hL * 0.96, x = hB * 0.66, y = hH * 0.52, ao = 0.78 },
    })

    -- Distinct silhouettes across the 4 warship tiers:
    --   compact: broad hammerhead bow with twin armored outrigger wing-sponsons
    --   medium:  sleek elongated cruiser with swept midship armor fins & dorsal stabilizer
    --   large:   twin split-prow dreadnought prongs & heavy broadside bastions
    --   capital: monumental split-prow + lateral lit hangar bays + tall command spire
    if isHeavy then
        hull:addBeveledBox({ hB * 0.40, 0, -hL * 0.72 }, { hB * 0.22, hH * 0.34, hL * 0.30 }, 0.09, {
            ao = 0.92, foreScale = 0.62, mirror = true,
        })
        -- Glowing spinal charge channel between the bow prongs
        glow:addBox({ 0, 0, -hL * 0.80 }, { hB * 0.08, hH * 0.08, hL * 0.20 })
    elseif tier == "compact" then
        -- Broad armored hammerhead bow bar + twin outboard flank booms
        hull:addBeveledBox({ 0, 0, -hL * 0.78 }, { hB * 0.98, hH * 0.30, hL * 0.20 }, 0.08, {
            ao = 0.94, foreScale = 0.86,
        })
        hull:addBeveledBox({ hB * 1.06, -hH * 0.04, -hL * 0.16 }, { hB * 0.18, hH * 0.28, hL * 0.56 }, 0.06, {
            ao = 0.88, foreScale = 0.84, mirror = true,
        })
        glow:addBox({ hB * 0.72, hH * 0.04, -hL * 0.98 }, { hB * 0.16, hH * 0.08, hL * 0.04 }, { mirror = true })
    else -- "medium" cruiser: sharp sloped prow + swept armor fins + dorsal spine fin
        hull:addWedge({ 0, hH * 0.14, -hL * 0.82 }, { hB * 0.44, hH * 0.28, hL * 0.20 }, "fore", { ao = 0.94 })
        hull:addWing({
            rootX = hB * 0.92, rootY = -hH * 0.06, rootZ = hL * 0.08,
            span = hB * 0.52, rootChord = L * 0.44, tipChord = L * 0.16,
            rootThick = H * 0.18, tipThick = H * 0.06,
            sweepZ = hL * 0.28, dihedralY = -hH * 0.14,
            ao = 0.88, mirror = true,
        })
        hull:addBox({ 0, hH * 1.14, hL * 0.52 }, { hB * 0.06, hH * 0.42, hL * 0.26 }, {
            ao = 0.90, foreScaleY = 0.45,
        })
    end

    -- Stepped dorsal superstructure & command bridge citadel
    hull:addBeveledBox({ 0, hH * 0.82, hL * 0.14 }, { hB * 0.48, hH * 0.28, hL * 0.36 }, 0.10, {
        ao = 0.94, foreScale = 0.80,
    })
    hull:addBeveledBox({ 0, hH * 1.18, hL * 0.22 }, { hB * 0.30, hH * 0.24, hL * 0.18 }, 0.08, {
        ao = 0.96, foreScale = 0.76,
    })
    -- Glowing command bridge panoramic window strip
    glow:addBox({ 0, hH * 1.20, hL * 0.04 }, { hB * 0.22, hH * 0.07, hL * 0.03 })

    -- Ventral keel spine
    hull:addBeveledBox({ 0, -hH * 0.80, hL * 0.04 }, { hB * 0.36, hH * 0.24, hL * 0.46 }, 0.08, {
        ao = 0.76, foreScale = 0.72,
    })

    -- Flanking lateral armor sponsons / broadside skirts
    if tier ~= "compact" then
        hull:addBeveledBox({ hB * 0.96, hH * 0.04, hL * 0.02 }, { hB * 0.16, hH * 0.36, hL * 0.56 }, 0.07, {
            ao = 0.88, foreScale = 0.84, aftScale = 0.88, mirror = true,
        })
    end

    -- Capital lateral hangar bay recessed lights & upper sensor mast
    if isCapital then
        hull:addBox({ hB * 1.14, 0, -hL * 0.08 }, { hB * 0.06, hH * 0.24, hL * 0.26 }, { ao = 0.55, mirror = true })
        glow:addBox({ hB * 1.18, 0, -hL * 0.08 }, { hB * 0.03, hH * 0.08, hL * 0.22 }, { mirror = true })
        -- Tall dorsal sensor & comm spire
        hull:addPrism({ 0, hH * 1.56, hL * 0.26 }, hH * 0.52, {
            radiusA = hB * 0.06, radiusB = hB * 0.03, sides = 6, axis = "y", ao = 0.92,
        })
        hull:addBox({ 0, hH * 1.66, hL * 0.26 }, { hB * 0.24, hH * 0.05, hL * 0.04 }, { ao = 0.92 })
        glow:addBox({ 0, hH * 1.84, hL * 0.26 }, { hB * 0.05, hH * 0.05, hL * 0.04 })
    end

    -- Stern armored engine pods + thruster bank
    hull:addBeveledBox({ hB * 0.82, -hH * 0.14, hL * 0.72 }, { hB * 0.24, hH * 0.34, hL * 0.28 }, 0.08, {
        ao = 0.82, foreScale = 0.74, mirror = true,
    })

    -- Engine bells scaled by warship tier
    addEngine(engines, hull, glow, 0, 0, hL * 0.98, hH * 0.32, hH * 0.38, L * 0.10, false)
    addEngine(engines, hull, glow, hB * 0.82, -hH * 0.14, hL * 0.98, hH * 0.24, hH * 0.28, L * 0.10, true)
    if isHeavy then
        addEngine(engines, hull, glow, hB * 0.44, hH * 0.22, hL * 0.96, hH * 0.20, hH * 0.24, L * 0.09, true)
    end

    return engines
end

-------------------------------------------------------------------------------
-- 7. OUTPOST DEFENSE PLATFORM (octagonal armored star-fortress weapons citadel)
-------------------------------------------------------------------------------
local function buildDefensePlatformGeometry(hull, glow, dims)
    local L, B, H = dims.length, dims.beam, dims.height
    local R = math.max(L, B) * 0.42
    local hH = H * 0.5
    local engines = {}

    -- Central octagonal armored fortress core
    hull:addPrism({ 0, 0, 0 }, H * 0.92, {
        radiusA = R * 0.78, radiusB = R * 0.78, sides = 8, axis = "y", ao = 0.90,
    })
    -- Perimeter protective armor ring
    hull:addTorus({ 0, 0, 0 }, R * 1.02, H * 0.18, {
        minorRy = H * 0.24, ringSegs = 16, tubeSegs = 6, axis = "y", ao = 0.86,
    })
    -- 4 heavy radial bastion arms connecting core to perimeter ring
    for i = 0, 3 do
        local ang = i * (math.pi * 0.5)
        hull:addBox({ math.cos(ang) * R * 0.72, 0, math.sin(ang) * R * 0.72 },
            { R * 0.42, hH * 0.55, R * 0.22 }, { ao = 0.88, yaw = -ang })
    end
    -- Dorsal command dome & tall targeting sensor spire
    hull:addPrism({ 0, hH * 0.76, 0 }, H * 0.36, {
        radiusA = R * 0.42, radiusB = R * 0.28, sides = 8, axis = "y", ao = 0.94,
    })
    hull:addPrism({ 0, hH * 1.35, 0 }, H * 0.85, {
        radiusA = R * 0.08, radiusB = R * 0.04, sides = 6, axis = "y", ao = 0.90,
    })
    -- Ventral reactor core housing
    hull:addPrism({ 0, -hH * 0.82, 0 }, H * 0.42, {
        radiusA = R * 0.34, radiusB = R * 0.46, sides = 8, axis = "y", ao = 0.76,
    })
    -- Glowing perimeter defense beacons & reactor collar
    glow:addTorus({ 0, hH * 0.46, 0 }, R * 0.80, H * 0.04, { ringSegs = 16, tubeSegs = 4, axis = "y" })
    glow:addPrism({ 0, hH * 1.82, 0 }, H * 0.12, { radiusA = R * 0.08, radiusB = R * 0.08, sides = 6, axis = "y" })

    return engines
end

-------------------------------------------------------------------------------
-- 8. INDUSTRIAL MINER (twin forward ore-cutter booms, dorsal ore silos)
-------------------------------------------------------------------------------
local function buildMinerGeometry(hull, glow, dims)
    local L, B, H = dims.length, dims.beam, dims.height
    local hL, hB, hH = L * 0.5, B * 0.5, H * 0.5
    local engines = {}

    -- Chunky armored industrial core
    hull:addBeveledBox({ 0, 0, hL * 0.12 }, { hB * 0.74, hH * 0.64, hL * 0.66 }, 0.12, { ao = 0.88 })

    -- Twin heavy forward mining mandible booms framing the ore intake bay
    hull:addBeveledBox({ hB * 0.62, -hH * 0.06, -hL * 0.56 }, { hB * 0.22, hH * 0.32, hL * 0.46 }, 0.08, {
        ao = 0.90, foreScale = 0.72, mirror = true,
    })
    -- Glowing yellow-amber floodlights & cutter emitters on boom tips
    glow:addBox({ hB * 0.62, -hH * 0.06, -hL * 1.02 }, { hB * 0.12, hH * 0.14, hL * 0.04 }, { mirror = true })

    -- Armored forward cockpit tucked above the intake bay
    hull:addBeveledBox({ 0, hH * 0.68, -hL * 0.22 }, { hB * 0.44, hH * 0.28, hL * 0.28 }, 0.08, {
        ao = 0.94, foreScale = 0.82,
    })
    glow:addBox({ 0, hH * 0.70, -hL * 0.48 }, { hB * 0.32, hH * 0.10, hL * 0.04 })

    -- Twin dorsal cylindrical ore-hopper silos
    hull:addPrism({ hB * 0.42, hH * 0.68, hL * 0.38 }, L * 0.34, {
        radiusA = hB * 0.28, radiusB = hB * 0.28, sides = 8, axis = "z", ao = 0.86, mirror = true,
    })
    -- Industrial roll-cage gantry bars
    hull:addStrut({ -hB * 0.78, hH * 0.55, -hL * 0.45 }, { -hB * 0.78, hH * 0.55, hL * 0.68 },
        hB * 0.05, { ao = 0.72, mirror = true })

    -- Twin heavy industrial stern thruster pods
    hull:addBeveledBox({ hB * 0.64, -hH * 0.08, hL * 0.72 }, { hB * 0.28, hH * 0.36, hL * 0.22 }, 0.08, {
        ao = 0.80, mirror = true,
    })
    addEngine(engines, hull, glow, hB * 0.64, -hH * 0.08, hL * 0.96, hH * 0.28, hH * 0.34, L * 0.12, true)

    return engines
end

-------------------------------------------------------------------------------
-- 9. TRADER / CARGO FREIGHTER (central spine + 6 modular shipping container pods)
-------------------------------------------------------------------------------
local function buildTraderGeometry(hull, glow, dims, isSmuggler)
    local L, B, H = dims.length, dims.beam, dims.height
    local hL, hB, hH = L * 0.5, B * 0.5, H * 0.5
    local engines = {}

    -- Long reinforced central structural spine
    hull:addBeveledBox({ 0, 0, 0 }, { hB * 0.34, hH * 0.44, hL * 0.86 }, 0.08, { ao = 0.84 })

    -- Forward armored command bridge prow
    hull:addBeveledBox({ 0, hH * 0.24, -hL * 0.78 }, { hB * 0.54, hH * 0.42, hL * 0.24 }, 0.10, {
        ao = 0.94, foreScale = 0.78,
    })
    glow:addBox({ 0, hH * 0.32, -hL * 1.00 }, { hB * 0.36, hH * 0.09, hL * 0.04 })

    -- Modular shipping containers strapped along both sides of the spine
    local rows = isSmuggler and { -hL * 0.26, hL * 0.24 } or { -hL * 0.36, hL * 0.04, hL * 0.44 }
    local podHalfZ = isSmuggler and (hL * 0.20) or (hL * 0.16)
    for _, rz in ipairs(rows) do
        hull:addBeveledBox({ hB * 0.66, 0, rz }, { hB * 0.32, hH * 0.44, podHalfZ }, 0.08, {
            ao = 0.90, mirror = true,
        })
        -- Structural clamp straps
        hull:addBox({ hB * 0.66, 0, rz }, { hB * 0.35, hH * 0.47, podHalfZ * 0.18 }, { ao = 0.72, mirror = true })
    end

    -- Navigation strobe strips on outer cargo frame
    glow:addBox({ hB * 1.00, hH * 0.28, -hL * 0.36 }, { hB * 0.03, hH * 0.05, hL * 0.10 }, { mirror = true })
    glow:addBox({ hB * 1.00, hH * 0.28,  hL * 0.44 }, { hB * 0.03, hH * 0.05, hL * 0.10 }, { mirror = true })

    -- Heavy aft pusher engine bulkhead
    hull:addBeveledBox({ 0, 0, hL * 0.80 }, { hB * 0.84, hH * 0.56, hL * 0.16 }, 0.09, { ao = 0.82 })
    addEngine(engines, hull, glow, hB * 0.52, 0, hL * 0.98, hH * 0.30, hH * 0.36, L * 0.12, true)
    addEngine(engines, hull, glow, 0, -hH * 0.12, hL * 0.98, hH * 0.22, hH * 0.26, L * 0.10, false)

    return engines
end

-------------------------------------------------------------------------------
-- 10. WORKER / ORBITAL UTILITY TUG (compact bumper tug + dorsal beacon mast)
-------------------------------------------------------------------------------
local function buildWorkerGeometry(hull, glow, dims)
    local L, B, H = dims.length, dims.beam, dims.height
    local hL, hB, hH = L * 0.5, B * 0.5, H * 0.5
    local engines = {}

    -- Compact boxy orbital tug chassis
    hull:addBeveledBox({ 0, 0, 0 }, { hB * 0.76, hH * 0.66, hL * 0.66 }, 0.12, { ao = 0.90 })
    -- Reinforced forward pusher bumper bars
    hull:addBox({ 0, -hH * 0.16, -hL * 0.78 }, { hB * 0.86, hH * 0.22, hL * 0.14 }, { ao = 0.82 })
    hull:addBox({ hB * 0.56, 0, -hL * 0.66 }, { hB * 0.14, hH * 0.48, hL * 0.14 }, { ao = 0.80, mirror = true })
    -- Panoramic work cab window
    glow:addBox({ 0, hH * 0.28, -hL * 0.68 }, { hB * 0.48, hH * 0.18, hL * 0.04 })
    -- Dorsal utility beacon mast
    hull:addPrism({ 0, hH * 0.92, hL * 0.12 }, hH * 0.56, {
        radiusA = hB * 0.08, radiusB = hB * 0.06, sides = 6, axis = "y", ao = 0.84,
    })
    glow:addPrism({ 0, hH * 1.24, hL * 0.12 }, hH * 0.14, {
        radiusA = hB * 0.10, radiusB = hB * 0.10, sides = 6, axis = "y",
    })
    -- Side thruster pods
    hull:addPrism({ hB * 0.92, 0, hL * 0.18 }, L * 0.46, {
        radiusA = hH * 0.30, radiusB = hH * 0.34, sides = 8, axis = "z", ao = 0.82, mirror = true,
    })
    addEngine(engines, hull, glow, hB * 0.92, 0, hL * 0.68, hH * 0.24, hH * 0.28, L * 0.12, true)
    addEngine(engines, hull, glow, 0, 0, hL * 0.74, hH * 0.24, hH * 0.28, L * 0.12, false)

    return engines
end

-------------------------------------------------------------------------------
-- Dispatchers
-------------------------------------------------------------------------------

--- Build hull + glow geometry into existing `hull` and `glow` MeshBuilders for
--- any named archetype (called by `CapitalHullGenerator` as well as standalone
--- ship builders).
---@param archetype string
---@param hull MeshBuilder
---@param glow MeshBuilder
---@param dims table { length, beam, height }
---@param rng RNG|nil
---@return table[] engines
function ShipModels.emitArchetype(archetype, hull, glow, dims, rng)
    if archetype == "solo" or archetype == "fighter" then
        return buildSoloGeometry(hull, glow, dims, rng)
    elseif archetype == "pirateScout" then
        return buildPirateGeometry(hull, glow, dims, true)
    elseif archetype == "pirate" then
        return buildPirateGeometry(hull, glow, dims, false)
    elseif archetype == "security" then
        return buildSecurityGeometry(hull, glow, dims)
    elseif archetype == "drone" then
        return buildDroneGeometry(hull, glow, dims)
    elseif archetype == "defensePlatform" then
        return buildDefensePlatformGeometry(hull, glow, dims)
    elseif archetype == "compact" or archetype == "medium" or archetype == "large" or archetype == "capital" then
        return buildWarshipGeometry(hull, glow, dims, archetype)
    elseif archetype == "miner" then
        return buildMinerGeometry(hull, glow, dims)
    elseif archetype == "trader" then
        return buildTraderGeometry(hull, glow, dims, false)
    elseif archetype == "pirateMerchant" then
        return buildTraderGeometry(hull, glow, dims, true)
    elseif archetype == "worker" then
        return buildWorkerGeometry(hull, glow, dims)
    else
        -- Default armed gunship / mercenary / small hull
        return buildSmallGunshipGeometry(hull, glow, dims, rng)
    end
end

--- Build materials for a ship's `{ hull, glow }` pair given archetype & faction.
function ShipModels.materialsFor(archetype, faction, customMaterial)
    local pal = paletteFor(archetype, faction)
    local hullMat = customMaterial or MeshBuilder.metalMaterial(pal.paint, { 0.18, 2.4, 0.45, 0.0 })
    local glowMat = MeshBuilder.emissiveMaterial(pal.glow[1], pal.glow[2], pal.glow[3])
    return hullMat, glowMat, pal
end

--- Recommended default dimensions for each ship archetype.
function ShipModels.defaultDimensions(archetype)
    if archetype == "solo" or archetype == "fighter" or archetype == "pirateScout" then
        return { length = 4.4, beam = 2.0, height = 1.0 }
    elseif archetype == "drone" then
        return { length = 3.6, beam = 2.4, height = 1.1 }
    elseif archetype == "defensePlatform" then
        return { length = 4.6, beam = 4.6, height = 2.0 }
    elseif archetype == "worker" then
        return { length = 3.8, beam = 2.2, height = 1.4 }
    elseif archetype == "miner" then
        return { length = 5.2, beam = 2.8, height = 1.6 }
    elseif archetype == "trader" or archetype == "pirateMerchant" then
        return { length = 6.2, beam = 2.4, height = 1.5 }
    elseif archetype == "compact" then
        return { length = 5.2, beam = 2.2, height = 1.35 }
    elseif archetype == "medium" then
        return { length = 5.4, beam = 2.3, height = 1.45 }
    elseif archetype == "large" then
        return { length = 5.6, beam = 2.5, height = 1.55 }
    elseif archetype == "capital" then
        return { length = 5.8, beam = 2.4, height = 1.55 }
    end
    return { length = 5.0, beam = 2.2, height = 1.3 }
end

--- Build a complete standalone ship model (`{ mesh, meshes, engines, dimensions }`).
---@param seed integer
---@param archetype string
---@param opts table|nil { faction?, dimensions?, material? }
---@return table { mesh: Mesh, meshes: MeshWithMaterial[], engines: table[], dimensions: table }
function ShipModels.build(seed, archetype, opts)
    opts = opts or {}
    local rng = RNG.Create(seed or 1)
    local dims = opts.dimensions or ShipModels.defaultDimensions(archetype)
    local hull = MeshBuilder.new()
    local glow = MeshBuilder.new()
    local engines = ShipModels.emitArchetype(archetype, hull, glow, dims, rng)
    local hullMesh = hull:getMesh()
    local hullMat, glowMat = ShipModels.materialsFor(archetype, opts.faction, opts.material)
    local meshes = MeshBuilder.assemble({
        { mesh = hullMesh, material = hullMat },
        { mesh = glow,     material = glowMat },
    })
    return {
        mesh = hullMesh,
        meshes = meshes,
        engines = engines,
        dimensions = dims,
    }
end

return ShipModels
