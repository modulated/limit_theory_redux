--- Placeholder 3D space station & outpost models (5 architectural archetypes).
---
--- Models span roughly radius 7.5..9.5 in local space to match the legacy
--- `StationOld` footprint so station scale, docking distances, camera framing,
--- and NPC approach points remain consistent without config changes.
local MeshBuilder = require("Shared.Gen.Models.MeshBuilder")

local StationModels = {}

local ARCHETYPES = { "tradeHub", "refinery", "shipyard", "outpost", "hideout" }

local PALETTES = {
    tradeHub = { paint = { 0.34, 0.72, 0.96, 0.50 }, glow = { 0.45, 0.88, 1.00 }, beacon = { 1.00, 0.86, 0.45 } },
    refinery = { paint = { 0.92, 0.58, 0.16, 0.60 }, glow = { 1.00, 0.56, 0.16 }, beacon = { 1.00, 0.80, 0.25 } },
    shipyard = { paint = { 0.42, 0.68, 0.86, 0.52 }, glow = { 0.35, 0.86, 1.00 }, beacon = { 1.00, 0.68, 0.20 } },
    outpost  = { paint = { 0.28, 0.86, 0.58, 0.56 }, glow = { 0.32, 0.98, 0.68 }, beacon = { 0.38, 0.90, 1.00 } },
    hideout  = { paint = { 0.84, 0.24, 0.16, 0.62 }, glow = { 1.00, 0.32, 0.16 }, beacon = { 1.00, 0.55, 0.18 } },
}

-------------------------------------------------------------------------------
-- 1. TRADE HUB (dual habitat wheel rings + central octagonal docking spire)
-------------------------------------------------------------------------------
local function buildTradeHub(hull, glow, beacon, rng)
    -- Central armored docking spire (Y axis vertical)
    hull:addPrism({ 0, 0, 0 }, 11.5, { radiusA = 1.9, radiusB = 2.1, sides = 8, axis = "y", ao = 0.88 })
    -- Wide midship docking collar & hangar bay deck
    hull:addPrism({ 0, 0, 0 }, 3.0, { radiusA = 3.2, radiusB = 3.2, sides = 8, axis = "y", ao = 0.92 })
    -- Upper & lower tapered spire caps
    hull:addPrism({ 0, 6.8, 0 }, 2.6, { radiusA = 1.8, radiusB = 0.7, sides = 8, axis = "y", ao = 0.94 })
    hull:addPrism({ 0, -6.8, 0 }, 2.6, { radiusA = 0.7, radiusB = 1.8, sides = 8, axis = "y", ao = 0.78 })
    -- Tall comms needle masts
    hull:addPrism({ 0, 9.6, 0 }, 3.4, { radiusA = 0.18, radiusB = 0.08, sides = 6, axis = "y", ao = 0.90 })
    hull:addPrism({ 0, -9.2, 0 }, 2.6, { radiusA = 0.08, radiusB = 0.18, sides = 6, axis = "y", ao = 0.76 })

    -- Primary grand habitat ring (R = 8.0)
    local mainR = 7.6 + (rng and rng:getUniformRange(-0.4, 0.8) or 0.4)
    hull:addTorus({ 0, 0.2, 0 }, mainR, 0.92, { minorRy = 0.72, ringSegs = 24, tubeSegs = 6, axis = "y", ao = 0.90 })
    -- Glowing habitat window strips along outer and inner rim of the main ring
    glow:addTorus({ 0, 0.2, 0 }, mainR + 0.86, 0.10, { minorRy = 0.16, ringSegs = 24, tubeSegs = 4, axis = "y" })
    glow:addTorus({ 0, 0.2, 0 }, mainR - 0.86, 0.08, { minorRy = 0.14, ringSegs = 24, tubeSegs = 4, axis = "y" })

    -- 4 heavy radial spokes + docking pods on the main ring
    local spokes = 4
    for i = 0, spokes - 1 do
        local ang = (i / spokes) * math.pi * 2
        local ca, sa = math.cos(ang), math.sin(ang)
        hull:addStrut({ ca * 2.2, 0.2, sa * 2.2 }, { ca * (mainR - 0.6), 0.2, sa * (mainR - 0.6) },
            0.46, { sides = 6, ao = 0.82 })
        -- Armored ring node block at spoke junction
        hull:addBox({ ca * mainR, 0.2, sa * mainR }, { 1.15, 0.95, 1.15 }, { ao = 0.94, yaw = -ang })
        -- Docking approach guide beacons
        beacon:addBox({ ca * (mainR + 1.2), 0.2, sa * (mainR + 1.2) }, { 0.16, 0.55, 0.16 }, { yaw = -ang })
    end

    -- Secondary upper commercial ring (R = 4.8) rotated 45 degrees
    local subR = 4.8
    hull:addTorus({ 0, 3.6, 0 }, subR, 0.52, { minorRy = 0.46, ringSegs = 16, tubeSegs = 6, axis = "y", ao = 0.92 })
    glow:addTorus({ 0, 3.6, 0 }, subR + 0.48, 0.07, { minorRy = 0.10, ringSegs = 16, tubeSegs = 4, axis = "y" })
    for i = 0, 3 do
        local ang = (i / 4) * math.pi * 2 + math.pi * 0.25
        local ca, sa = math.cos(ang), math.sin(ang)
        hull:addStrut({ ca * 1.6, 3.6, sa * 1.6 }, { ca * (subR - 0.3), 3.6, sa * (subR - 0.3) },
            0.28, { sides = 4, ao = 0.82 })
    end

    -- Illuminated docking bay ports around central collar + spire tip beacons
    for i = 0, 3 do
        local ang = (i / 4) * math.pi * 2 + math.pi * 0.25
        local ca, sa = math.cos(ang), math.sin(ang)
        beacon:addBox({ ca * 3.22, 0, sa * 3.22 }, { 0.12, 0.48, 0.72 }, { yaw = -ang })
    end
    beacon:addPrism({ 0, 11.4, 0 }, 0.40, { radiusA = 0.26, radiusB = 0.26, sides = 6, axis = "y" })
    beacon:addPrism({ 0, -10.6, 0 }, 0.40, { radiusA = 0.26, radiusB = 0.26, sides = 6, axis = "y" })
end

-------------------------------------------------------------------------------
-- 2. INDUSTRIAL REFINERY (ore silos, fuel drums, glowing furnace core, gantry)
-------------------------------------------------------------------------------
local function buildRefinery(hull, glow, beacon, rng)
    -- Heavy central industrial reactor spine
    hull:addBeveledBox({ 0, 0, 0 }, { 2.2, 6.2, 2.2 }, 0.45, { ao = 0.86 })
    -- Glowing molten smelter furnace core exposed in midship recesses
    glow:addPrism({ 0, -0.4, 0 }, 3.4, { radiusA = 2.32, radiusB = 2.32, sides = 8, axis = "y" })
    -- Armored cage pillars straddling the furnace
    for i = 0, 3 do
        local ang = (i / 4) * math.pi * 2 + math.pi * 0.25
        hull:addBox({ math.cos(ang) * 2.45, -0.4, math.sin(ang) * 2.45 },
            { 0.45, 2.4, 0.45 }, { ao = 0.78, yaw = -ang })
    end

    -- 4 massive cylindrical vertical ore processing silos surrounding the core
    for i = 0, 3 do
        local ang = (i / 4) * math.pi * 2
        local ca, sa = math.cos(ang), math.sin(ang)
        local sx, sz = ca * 4.6, sa * 4.6
        local h = 7.4 + (i % 2) * 1.4
        hull:addPrism({ sx, 0.4, sz }, h, { radiusA = 1.45, radiusB = 1.45, sides = 10, axis = "y", ao = 0.90 })
        -- Top/bottom reinforcement collars
        hull:addPrism({ sx,  h * 0.35, sz }, 0.45, { radiusA = 1.62, radiusB = 1.62, sides = 10, axis = "y", ao = 0.74 })
        hull:addPrism({ sx, -h * 0.35, sz }, 0.45, { radiusA = 1.62, radiusB = 1.62, sides = 10, axis = "y", ao = 0.74 })
        -- Bridge trusses into the central smelter
        hull:addStrut({ ca * 2.0, 2.4, sa * 2.0 }, { sx, 2.4, sz }, 0.36, { sides = 4, ao = 0.76 })
        hull:addStrut({ ca * 2.0, -2.2, sa * 2.0 }, { sx, -2.2, sz }, 0.36, { sides = 4, ao = 0.72 })
        beacon:addPrism({ sx, 0.4 + h * 0.54, sz }, 0.30, { radiusA = 0.28, radiusB = 0.28, sides = 6, axis = "y" })
    end

    -- Twin long horizontal freighter docking gantry arms with storage tanks
    for _, side in ipairs({ -1, 1 }) do
        local gx = side * 6.8
        hull:addBox({ gx, -1.2, 0 }, { 2.6, 0.55, 0.95 }, { ao = 0.84 })
        -- Twin fuel/gas storage spheres (faceted octa-pods)
        hull:addBeveledBox({ gx + side * 0.8, 0.3,  1.2 }, { 1.0, 1.0, 1.0 }, 0.38, { ao = 0.92 })
        hull:addBeveledBox({ gx + side * 0.8, 0.3, -1.2 }, { 1.0, 1.0, 1.0 }, 0.38, { ao = 0.92 })
        -- Landing pad lights
        beacon:addBox({ gx + side * 2.5, -1.2, 0 }, { 0.14, 0.24, 0.85 })
    end

    -- Upper control tower & thermal radiator fins
    hull:addBeveledBox({ 0, 7.2, 0 }, { 1.7, 1.2, 1.7 }, 0.28, { ao = 0.94 })
    beacon:addBox({ 0, 7.3, -1.72 }, { 1.0, 0.24, 0.08 })
    beacon:addBox({ 0, 7.3,  1.72 }, { 1.0, 0.24, 0.08 })
end

-------------------------------------------------------------------------------
-- 3. ORBITAL SHIPYARD / DRYDOCK (massive U-shaped construction gantry cradle)
-------------------------------------------------------------------------------
local function buildShipyard(hull, glow, beacon, rng)
    -- Massive lower keel platform & modular parts hangars
    hull:addBeveledBox({ 0, -3.2, 0 }, { 4.4, 1.1, 8.6 }, 0.35, { ao = 0.84 })
    -- Twin lateral crane walls framing the open drydock slipway
    hull:addBeveledBox({ 4.6, 0.2, 0 }, { 1.0, 3.4, 8.2 }, 0.28, { ao = 0.88, mirror = true })

    -- 5 towering arched gantry ribs spanning across the open construction bay
    for i = -2, 2 do
        local rz = i * 3.4
        hull:addBox({ 0, 3.8, rz }, { 5.4, 0.55, 0.65 }, { ao = 0.92 })
        hull:addStrut({ -4.6, 3.6, rz }, { -3.6, 2.2, rz }, 0.26, { sides = 4, ao = 0.78, mirror = true })
        -- Overhead bay floodlight strips illuminating the slipway
        glow:addBox({ 0, 3.46, rz }, { 2.8, 0.10, 0.22 })
        -- Outer rib hazard beacons
        beacon:addBox({ 5.65, 3.8, rz }, { 0.14, 0.36, 0.24 }, { mirror = true })
    end

    -- Longitudinal top spine rail linking the gantry arches
    hull:addBox({ 0, 4.4, 0 }, { 1.2, 0.42, 7.8 }, { ao = 0.94 })
    -- Side command citadel cantilevered off the starboard gantry wall
    hull:addBeveledBox({ 6.6, 1.4, -2.4 }, { 1.5, 1.6, 2.8 }, 0.32, { ao = 0.94 })
    glow:addBox({ 6.6, 1.6, -5.22 }, { 0.95, 0.32, 0.08 })
    glow:addBox({ 5.08, 1.6, -2.4 }, { 0.08, 0.32, 1.8 })

    -- Entry runway guide strips along both inner bay walls
    for _, yOff in ipairs({ -1.8, 1.6 }) do
        glow:addBox({ 3.55, yOff, 0 }, { 0.08, 0.16, 7.4 }, { mirror = true })
    end

    -- Aft logistics & power plant module
    hull:addPrism({ 0, -0.4, 9.2 }, 2.6, { radiusA = 2.6, radiusB = 2.2, sides = 8, axis = "z", ao = 0.82 })
    beacon:addPrism({ 0, -0.4, 10.55 }, 0.25, { radiusA = 1.4, radiusB = 1.4, sides = 8, axis = "z" })
end

-------------------------------------------------------------------------------
-- 4. MODULAR FRONTIER / PLAYER OUTPOST (octagonal hub + 4 solar wings + dish)
-------------------------------------------------------------------------------
local function buildOutpost(hull, glow, beacon, rng)
    -- Central octagonal operations hub
    hull:addPrism({ 0, 0, 0 }, 3.8, { radiusA = 3.2, radiusB = 3.2, sides = 8, axis = "y", ao = 0.92 })
    -- Recessed midship docking collar
    hull:addPrism({ 0, 0, 0 }, 1.2, { radiusA = 3.65, radiusB = 3.65, sides = 8, axis = "y", ao = 0.80 })
    glow:addTorus({ 0, 0.65, 0 }, 3.55, 0.08, { ringSegs = 16, tubeSegs = 4, axis = "y" })
    glow:addTorus({ 0, -0.65, 0 }, 3.55, 0.08, { ringSegs = 16, tubeSegs = 4, axis = "y" })

    -- Upper command dome & deep-space comms/sensor dish tower
    hull:addPrism({ 0, 2.8, 0 }, 2.2, { radiusA = 2.2, radiusB = 1.4, sides = 8, axis = "y", ao = 0.94 })
    hull:addPrism({ 0, 5.2, 0 }, 3.0, { radiusA = 0.35, radiusB = 0.22, sides = 6, axis = "y", ao = 0.88 })
    hull:addDish({ 0, 6.4, 0 }, 2.2, 1.1, { sides = 10, axis = "y", ao = 0.92 })
    beacon:addPrism({ 0, 7.6, 0 }, 0.35, { radiusA = 0.22, radiusB = 0.22, sides = 6, axis = "y" })

    -- Ventral storage vault & reactor core
    hull:addPrism({ 0, -3.4, 0 }, 3.2, { radiusA = 1.6, radiusB = 2.4, sides = 8, axis = "y", ao = 0.78 })
    glow:addPrism({ 0, -5.05, 0 }, 0.30, { radiusA = 1.1, radiusB = 1.1, sides = 8, axis = "y" })

    -- 4 symmetrical radial booms with wide solar/radiator array wings & docking arms
    for i = 0, 3 do
        local ang = (i / 4) * math.pi * 2
        local ca, sa = math.cos(ang), math.sin(ang)
        -- Radial structural truss boom
        hull:addStrut({ ca * 3.0, 0, sa * 3.0 }, { ca * 8.4, 0, sa * 8.4 }, 0.32, { sides = 6, ao = 0.82 })
        -- Docking/module pod midway along boom
        hull:addBeveledBox({ ca * 4.8, 0, sa * 4.8 }, { 1.1, 0.85, 1.1 }, 0.22, { ao = 0.90, yaw = -ang })
        -- Twin wide radiator/solar array panels flanking outer boom
        hull:addBox({ ca * 7.2, 0, sa * 7.2 }, { 1.6, 0.12, 3.0 }, { ao = 0.74, yaw = -ang })
        -- Glowing docking guide lights on boom tips
        beacon:addBox({ ca * 8.6, 0, sa * 8.6 }, { 0.22, 0.38, 0.22 }, { yaw = -ang })
    end
end

-------------------------------------------------------------------------------
-- 5. PIRATE HIDEOUT (gritty welded modules, partial jagged ring, red beacons)
-------------------------------------------------------------------------------
local function buildHideout(hull, glow, beacon, rng)
    -- Heavy cobbled central bunker core
    hull:addBeveledBox({ 0, 0, 0 }, { 2.8, 4.0, 2.8 }, 0.55, { ao = 0.78 })
    -- Welded asymmetric freighter hull sections sticking out at odd angles
    hull:addBeveledBox({ 4.4, 0.8, 1.2 }, { 2.4, 1.2, 1.5 }, 0.25, { ao = 0.80, yaw = 0.28, roll = -0.14 })
    hull:addBeveledBox({ -4.2, -1.0, -1.8 }, { 2.6, 1.4, 1.3 }, 0.25, { ao = 0.76, yaw = -0.42, roll = 0.18 })
    hull:addPrism({ -1.2, 1.6, 4.6 }, 4.6, { radiusA = 1.3, radiusB = 1.1, sides = 8, axis = "z", ao = 0.78 })

    -- Partial/unfinished heavy industrial armor ring (broken 240-degree arc)
    hull:addTorus({ 0, -0.4, 0 }, 7.2, 0.72, {
        minorRy = 0.58, ringSegs = 16, tubeSegs = 6, axis = "y",
        arcStart = 0.35, arcEnd = math.pi * 1.65, ao = 0.74,
    })
    -- Exposed girder struts bracing the ring arc
    for _, ang in ipairs({ 0.6, 2.1, 3.6, 4.8 }) do
        local ca, sa = math.cos(ang), math.sin(ang)
        hull:addStrut({ ca * 2.4, -0.4, sa * 2.4 }, { ca * 6.8, -0.4, sa * 6.8 }, 0.28, { sides = 4, ao = 0.68 })
        glow:addBox({ ca * 7.6, -0.4, sa * 7.6 }, { 0.24, 0.45, 0.24 }, { yaw = -ang })
    end

    -- Tall crooked pirate comms mast & warning strobes
    hull:addStrut({ 0, 3.8, 0 }, { 0.8, 8.6, -0.4 }, 0.24, { sides = 4, ao = 0.72 })
    hull:addBox({ 0.5, 6.8, -0.2 }, { 2.2, 0.18, 0.18 }, { ao = 0.76, yaw = 0.4 })
    glow:addPrism({ 0.8, 8.8, -0.4 }, 0.45, { radiusA = 0.32, radiusB = 0.32, sides = 6, axis = "y" })
    beacon:addBox({ 0, 0.6, -2.88 }, { 1.4, 0.36, 0.12 })
end

local BUILDERS = {
    tradeHub = buildTradeHub,
    refinery = buildRefinery,
    shipyard = buildShipyard,
    outpost  = buildOutpost,
    hideout  = buildHideout,
}

--- Generate a placeholder space station model (`{ mesh, meshes, archetype }`).
---@param seed integer
---@param config table|nil { archetype?, material?, paintColor? }
---@return table { mesh: Mesh, meshes: MeshWithMaterial[], archetype: string }
function StationModels.generate(seed, config)
    config = config or {}
    local rng = RNG.Create(seed or 1)
    local archetype = config.archetype
    if not archetype or not BUILDERS[archetype] then
        -- Deterministically pick among the non-hideout station architectures
        local pool = { "tradeHub", "refinery", "shipyard", "outpost" }
        archetype = pool[rng:getInt(1, #pool)]
    end

    local hull = MeshBuilder.new()
    local glow = MeshBuilder.new()
    local beacon = MeshBuilder.new()
    BUILDERS[archetype](hull, glow, beacon, rng)

    local pal = PALETTES[archetype] or PALETTES.tradeHub
    local hullMesh = hull:getMesh()
    local hullMat = config.material or MeshBuilder.metalMaterial(config.paintColor or pal.paint, { 0.20, 3.2, 0.5, 0.0 })
    local glowMat = MeshBuilder.emissiveMaterial(pal.glow[1], pal.glow[2], pal.glow[3])
    local beaconMat = MeshBuilder.emissiveMaterial(pal.beacon[1], pal.beacon[2], pal.beacon[3])

    local meshes = MeshBuilder.assemble({
        { mesh = hullMesh, material = hullMat },
        { mesh = glow,     material = glowMat },
        { mesh = beacon,   material = beaconMat },
    })

    return {
        mesh = hullMesh,
        meshes = meshes,
        archetype = archetype,
    }
end

StationModels.ARCHETYPES = ARCHETYPES

return StationModels
