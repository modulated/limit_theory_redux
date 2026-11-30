---Layered hull mesh generator (Enums.ShipGeneration.LayeredCapital).
---From a seed plus a recipe it builds an archetype-appropriate sci-fi hull
---(via Shared.Gen.Models.ShipModels), bilateral structural mount sockets, and
---emissive accent meshes, then returns {mesh, meshes, sockets, engines,
---generator}. The sockets are the contract HullMountDiscovery validates
---against when placing mounts. Deterministic: each recipe section draws from
---its own child RNG stream.
---@class CapitalHullGenerator
local CapitalHullGenerator = {}

local MeshBuilder = require("Shared.Gen.Models.MeshBuilder")
local ShipModels = require("Shared.Gen.Models.ShipModels")

local GENERATOR_ID = Enums.ShipGeneration.LayeredCapital
local GENERATOR_VERSION = 2
local MountZone = Enums.Weapon.MountZone
local MountSide = Enums.Weapon.MountSide
local MountSurfaceBand = Enums.Weapon.MountSurfaceBand
local MountId = Enums.Weapon.MountId
local MountPairId = Enums.Weapon.MountPairId

local DEFAULT_SOCKETS = {
    { pairId = "fore_top", zone = MountZone.Fore, surfaceBand = MountSurfaceBand.Top },
    { pairId = "fore_bottom", zone = MountZone.Fore, surfaceBand = MountSurfaceBand.Bottom },
    { pairId = "mid_top", zone = MountZone.Mid, surfaceBand = MountSurfaceBand.Top, z = 0.00 },
    { pairId = "mid_bottom", zone = MountZone.Mid, surfaceBand = MountSurfaceBand.Bottom, z = 0.00 },
    { pairId = "aft_top", zone = MountZone.Aft, surfaceBand = MountSurfaceBand.Top },
    { pairId = "aft_bottom", zone = MountZone.Aft, surfaceBand = MountSurfaceBand.Bottom },
}

local MOUNT_IDS_BY_PAIR = {
    [MountPairId.ForeOuter] = {
        [MountSide.Port] = MountId.ForeOuterPort,
        [MountSide.Starboard] = MountId.ForeOuterStarboard,
    },
    [MountPairId.ForeInner] = {
        [MountSide.Port] = MountId.ForeInnerPort,
        [MountSide.Starboard] = MountId.ForeInnerStarboard,
    },
    [MountPairId.ForePdOuter] = {
        [MountSide.Port] = MountId.ForePdOuterPort,
        [MountSide.Starboard] = MountId.ForePdOuterStarboard,
    },
    [MountPairId.MidPd] = {
        [MountSide.Port] = MountId.MidPdPort,
        [MountSide.Starboard] = MountId.MidPdStarboard,
    },
    [MountPairId.Mid] = {
        [MountSide.Port] = MountId.MidPort,
        [MountSide.Starboard] = MountId.MidStarboard,
    },
    [MountPairId.MidOuter] = {
        [MountSide.Port] = MountId.MidOuterPort,
        [MountSide.Starboard] = MountId.MidOuterStarboard,
    },
    [MountPairId.ForeHeavy] = {
        [MountSide.Port] = MountId.ForeHeavyPort,
        [MountSide.Starboard] = MountId.ForeHeavyStarboard,
    },
    [MountPairId.MidHeavy] = {
        [MountSide.Port] = MountId.MidHeavyPort,
        [MountSide.Starboard] = MountId.MidHeavyStarboard,
    },
    [MountPairId.FlakBattery] = {
        [MountSide.Port] = MountId.FlakBatteryPort,
        [MountSide.Starboard] = MountId.FlakBatteryStarboard,
    },
    [MountPairId.RailgunBattery] = {
        [MountSide.Port] = MountId.RailgunBatteryPort,
        [MountSide.Starboard] = MountId.RailgunBatteryStarboard,
    },
    [MountPairId.ForePdBottom] = {
        [MountSide.Port] = MountId.ForePdBottomPort,
        [MountSide.Starboard] = MountId.ForePdBottomStarboard,
    },
    [MountPairId.MidPdBottom] = {
        [MountSide.Port] = MountId.MidPdBottomPort,
        [MountSide.Starboard] = MountId.MidPdBottomStarboard,
    },
    [MountPairId.AftPdBottom] = {
        [MountSide.Port] = MountId.AftPdBottomPort,
        [MountSide.Starboard] = MountId.AftPdBottomStarboard,
    },
    [MountPairId.AftInner] = {
        [MountSide.Port] = MountId.AftInnerPort,
        [MountSide.Starboard] = MountId.AftInnerStarboard,
    },
    [MountPairId.AftPd] = {
        [MountSide.Port] = MountId.AftPdPort,
        [MountSide.Starboard] = MountId.AftPdStarboard,
    },
    [MountPairId.AftOuter] = {
        [MountSide.Port] = MountId.AftOuterPort,
        [MountSide.Starboard] = MountId.AftOuterStarboard,
    },
}

local function socketIdFor(descriptor, side, index)
    local pairId = descriptor.pairId or descriptor.socketId
    local knownPair = pairId and MOUNT_IDS_BY_PAIR[pairId]
    if knownPair and knownPair[side] then
        return knownPair[side]
    end
    return (descriptor.socketId or pairId or ("socket_" .. index))
        .. "_" .. side
end

local function bounded(value, minimum, maximum, fallback)
    value = value == nil and fallback or value
    return math.max(minimum, math.min(maximum, value))
end

local function copyTable(source)
    local result = {}
    for key, value in pairs(source or {}) do
        if isPlainTable(value) then
            result[key] = copyTable(value)
        else
            result[key] = value
        end
    end
    return result
end

local function childRng(master)
    local child = RNG.Create(master:get64())
    assert(child, "capital hull generation could not create a child RNG")
    return child
end

local function normalForSurface(surfaceBand, sideSign)
    if surfaceBand == MountSurfaceBand.Bottom
        or surfaceBand == MountSurfaceBand.Ventral
        or surfaceBand == MountSurfaceBand.Underside
    then
        return Vec3f(0, -1, 0)
    elseif surfaceBand == MountSurfaceBand.Side then
        return Vec3f(sideSign, 0, 0)
    end
    return Vec3f(0, 1, 0)
end

--- Add bilateral weapon mount pads into `hull` and return structural socket
--- records whose `localPosition` lies strictly on a matching pad triangle.
local function addStructuralSockets(hull, dimensions, mountDecks)
    local sockets = {}
    local layout = mountDecks.sockets or DEFAULT_SOCKETS
    local halfBeam = dimensions.beam * 0.5

    for index, descriptor in ipairs(layout) do
        local surfaceBand = descriptor.surfaceBand or MountSurfaceBand.Top
        local z = descriptor.z
        if z == nil then
            local zone = descriptor.zone
            z = zone == MountZone.Fore and dimensions.length * 0.30
                or zone == MountZone.Aft and -dimensions.length * 0.30
                or 0
        end
        local xFactor = descriptor.xFactor
            or (surfaceBand == MountSurfaceBand.Side and 0.74 or 0.78)
        local centerX = halfBeam * xFactor
        local halfZ = descriptor.padHalfDepth or dimensions.length * 0.035
        local halfX = descriptor.padHalfWidth or dimensions.beam * 0.07
        local halfY = descriptor.padHalfHeight or dimensions.height * 0.10
        local centerY
        if surfaceBand == MountSurfaceBand.Bottom
            or surfaceBand == MountSurfaceBand.Ventral
            or surfaceBand == MountSurfaceBand.Underside
        then
            centerY = -dimensions.height * (descriptor.yFactor or 0.30)
        elseif surfaceBand == MountSurfaceBand.Side then
            centerY = dimensions.height * (descriptor.yFactor or 0)
            halfX = descriptor.padHalfWidth or dimensions.beam * 0.10
            halfY = descriptor.padHalfHeight or dimensions.height * 0.16
        else
            centerY = dimensions.height * (descriptor.yFactor or 0.30)
        end

        -- Use a uniform pad scale (sF == sA) so the mounting face is strictly
        -- planar and perpendicular to `normalForSurface`, satisfying
        -- HullMountDiscovery's `pointOnTriangle` check with zero error.
        local padScale = descriptor.foreScale or descriptor.aftScale or 0.96

        for _, side in ipairs({ MountSide.Port, MountSide.Starboard }) do
            local sideSign = side == MountSide.Port and -1 or 1
            local x = sideSign * centerX

            -- Structural socket pad at z (validated by HullMountDiscovery)
            hull:addBox({ x, centerY, z }, { halfX, halfY, halfZ }, {
                foreScale = padScale,
                aftScale = padScale,
                ao = 0.84,
            })

            -- Visual hardpoint collar at -z (where WeaponBattery:syncTurretTransforms
            -- places the rendered turret via RigidBodyComponent:toWorldScaled)
            if math.abs(z) > 0.05 then
                hull:addBox({ x, centerY, -z }, { halfX * 0.95, halfY * 0.95, halfZ * 0.95 }, {
                    foreScale = padScale,
                    aftScale = padScale,
                    ao = 0.82,
                })
            end

            local normal = normalForSurface(surfaceBand, sideSign)
            local surfaceX = x
            local surfaceY = centerY
            if surfaceBand == MountSurfaceBand.Side then
                surfaceX = x + sideSign * halfX * padScale
            elseif surfaceBand == MountSurfaceBand.Bottom
                or surfaceBand == MountSurfaceBand.Ventral
                or surfaceBand == MountSurfaceBand.Underside
            then
                surfaceY = centerY - halfY * padScale
            else
                surfaceY = centerY + halfY * padScale
            end

            local footprint = descriptor.footprintRadius
                or math.min(surfaceBand == MountSurfaceBand.Side and halfY or halfX, halfZ) * 0.72
            table.insert(sockets, {
                socketId = socketIdFor(descriptor, side, index),
                pairId = descriptor.pairId or descriptor.socketId or ("socket_" .. index),
                zone = descriptor.zone,
                side = side,
                surfaceBand = surfaceBand,
                mountSizeClass = descriptor.mountSizeClass,
                mountRole = descriptor.mountRole,
                allowedSizeClasses = descriptor.allowedSizeClasses
                    and copyTable(descriptor.allowedSizeClasses)
                    or nil,
                localPosition = Position(surfaceX, surfaceY, z),
                surfaceNormal = normal,
                footprintRadius = footprint,
                forwardClearance = descriptor.forwardClearance
                    or dimensions.length * 0.08,
                clearanceHeight = descriptor.clearanceHeight
                    or math.max(dimensions.height * 0.035, 0.02),
            })
        end
    end

    return sockets
end

---@param seed integer
---@param recipe table|nil
---@return table {mesh, meshes, generator, sockets, engines}
function CapitalHullGenerator:generate(seed, recipe)
    assert(seed ~= nil, "capital hull generation requires a seed")
    recipe = recipe or {}
    local archetype = recipe.archetype or "capital"
    local defaults = ShipModels.defaultDimensions(archetype)
    local dimensionsRecipe = recipe.dimensions or {}
    local dimensions = {
        length = bounded(dimensionsRecipe.length, 2.0, 40.0, defaults.length),
        beam = bounded(dimensionsRecipe.beam, 1.0, 20.0, defaults.beam),
        height = bounded(dimensionsRecipe.height, 0.7, 16.0, defaults.height),
    }
    local mountDecks = recipe.mountDecks or {}
    local master = RNG.Create(seed)
    assert(master, "capital hull generation could not create its master RNG")
    local frameRng = childRng(master)
    local deckRng = childRng(master)

    local hull = MeshBuilder.new()
    local glow = MeshBuilder.new()
    local trim = MeshBuilder.new()
    local engines = ShipModels.emitArchetype(archetype, hull, glow, dimensions, frameRng, trim)
    local sockets = addStructuralSockets(hull, dimensions, mountDecks)

    if mountDecks.jitter then
        -- Sample once per bilateral pair so mirrored socket capabilities remain equal.
        local jitterByPair = {}
        for _, socket in ipairs(sockets) do
            local pairId = socket.pairId or socket.socketId
            local jitter = jitterByPair[pairId]
            if jitter == nil then
                jitter = deckRng:getUniformRange(-mountDecks.jitter, mountDecks.jitter)
                jitterByPair[pairId] = jitter
            end
            socket.forwardClearance = math.max(0.05, socket.forwardClearance + jitter)
        end
    end

    -- Recipe-specified custom engine placements override archetype defaults
    if type(recipe.engines) == "table" and #recipe.engines > 0 then
        engines = {}
        for _, e in ipairs(recipe.engines) do
            engines[#engines + 1] = {
                x = (e.x or 0) * dimensions.beam,
                y = (e.y or 0) * dimensions.height,
                z = (e.z or -0.5) * dimensions.length,
                radius = (e.radius or 0.08) * dimensions.beam,
            }
        end
    end

    local hullMesh = hull:getMesh()
    local hullMat, glowMat, _, trimMat = ShipModels.materialsFor(archetype, recipe.faction, recipe.material)
    local meshes = MeshBuilder.assemble({
        { mesh = hullMesh, material = hullMat },
        { mesh = trim,     material = trimMat },
        { mesh = glow,     material = glowMat },
    })

    return {
        mesh = hullMesh,
        meshes = meshes,
        generator = {
            id = GENERATOR_ID,
            version = GENERATOR_VERSION,
            seed = seed,
            archetype = archetype,
            dimensions = copyTable(dimensions),
            socketCount = #sockets,
        },
        sockets = sockets,
        engines = engines,
    }
end

return CapitalHullGenerator
