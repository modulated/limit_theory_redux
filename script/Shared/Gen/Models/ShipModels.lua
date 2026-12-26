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
local Palettes = require("Shared.Gen.Models.ShipModels.Palettes")
local Frame = require("Shared.Gen.Models.ShipModels.Frame")
local StandardHulls = require("Shared.Gen.Models.ShipModels.StandardHulls")
local CapitalHulls = require("Shared.Gen.Models.ShipModels.CapitalHulls")
local Drones = require("Shared.Gen.Models.ShipModels.Drones")

local ShipModels = {}

-- Distance to the extraction beam's origin, in half-lengths from the centre.
ShipModels.BOW_MUZZLE = StandardHulls.BOW_MUZZLE

local builders = {
    graveLantern = Drones.graveLantern, pallbearer = Drones.pallbearer, picker = Drones.picker,
    gleaner = Drones.gleaner, gravedigger = Drones.gravedigger,
    familiar = Drones.familiar, carrionDrone = Drones.carrionDrone, stinger = Drones.carrionDrone,
    grotesque = Drones.grotesque, chorister = Drones.chorister, mender = Drones.mender,
    motes = StandardHulls.motes, gaunt = StandardHulls.gaunt, drifter = StandardHulls.drifter,
    unmaker = StandardHulls.unmaker, attendant = StandardHulls.attendant,
    solo = StandardHulls.interceptor, fighter = StandardHulls.interceptor, pirate = StandardHulls.interceptor,
    pirateScout = StandardHulls.interceptor, wraith = StandardHulls.interceptor,
    small = StandardHulls.escort, security = StandardHulls.escort, mercenary = StandardHulls.escort,
    compact = StandardHulls.naval, medium = StandardHulls.naval, large = StandardHulls.naval,
    capital = CapitalHulls.dreadnought, ironGuard = StandardHulls.naval,
    trader = StandardHulls.freighter, hiredTrader = StandardHulls.freighter, pirateMerchant = StandardHulls.freighter,
    blockadeRunner = StandardHulls.freighter, behemoth = StandardHulls.freighter,
    miner = StandardHulls.industrial, pirateMiner = StandardHulls.industrial, hiredMiner = StandardHulls.industrial,
    scarab = StandardHulls.industrial, worker = StandardHulls.industrial, hiredWorker = StandardHulls.industrial,
    phoenix = StandardHulls.harvester, hiredHarvester = StandardHulls.harvester,
    bakunawa = StandardHulls.extractor, jormungandr = StandardHulls.extractor,
    drone = StandardHulls.survey, sphinx = StandardHulls.survey,
    basilisk = StandardHulls.twin, titan = CapitalHulls.supercarrier, minotaur = StandardHulls.twin,
    wisp = StandardHulls.courier, banshee = StandardHulls.jammer, gargoyle = StandardHulls.sentinel,
    gorgon = StandardHulls.gazer, selkie = StandardHulls.selkie, chimera = StandardHulls.chimera,
    roc = StandardHulls.carrier, cyclops = StandardHulls.siege, nidhogg = StandardHulls.refinery,
    tiamat = CapitalHulls.flagship, cetus = CapitalHulls.siegePlatform,
    ouroboros = CapitalHulls.jumpBreaker, apophis = CapitalHulls.sunHarvester,
}

local driveStyles = {
    [StandardHulls.interceptor] = "vector", wraith = "blade", pirate = "torch", pirateScout = "torch",
    [StandardHulls.industrial] = "bell", [StandardHulls.freighter] = "bell",
    blockadeRunner = "vector", pirateMerchant = "torch",
    [StandardHulls.survey] = "impeller", [StandardHulls.extractor] = "impeller", [StandardHulls.harvester] = "blade",
    basilisk = "vector", minotaur = "torch", security = "vector",
    selkie = "vector", gargoyle = "bell", banshee = "impeller",
    tiamat = "crown", cetus = "siege", ouroboros = "coilring", apophis = "crown",
    capital = "siege", titan = "crown", jormungandr = "coilring",
}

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
        return Drones.buildDefensePlatformGeometry(hull, glow, trim or hull, dims)
    end
    local build = builders[archetype] or StandardHulls.escort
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
    [StandardHulls.interceptor] = 1, [StandardHulls.escort] = 1, [StandardHulls.naval] = 2, [StandardHulls.twin] = 2,
    [StandardHulls.industrial] = 3, [StandardHulls.freighter] = 3, [StandardHulls.harvester] = 5,
    [StandardHulls.survey] = 5, [StandardHulls.extractor] = 5,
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
    local pal = Palettes.paletteFor(archetype, faction)
    local hullTex = Palettes.ARCHETYPE_TEX[archetype] or pal.hullTex or "01"
    local trimTex = pal.trimTex or (hullTex == "03" and "01" or "03")
    dims = dims or ShipModels.defaultDimensions(archetype)
    local finish = finishes[archetype] or finishes[builders[archetype]] or 1
    local pattern = { dims.beam * 0.5, dims.length * 0.5, finish, 1.0 + (wearSeed or 0.12) }
    local hullMat = customMaterial
        or MeshBuilder.metalMaterial(pal.paint, pattern, hullTex, 1.0)
    local materials = require("Shared.Registries.Materials")
    local glowMat = MeshBuilder.emissiveMaterial(pal.glow[1], pal.glow[2], pal.glow[3], Palettes.GLOW_INTENSITY, materials.DriveGlow)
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
    local pal = Palettes.paletteFor(archetype, faction)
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
