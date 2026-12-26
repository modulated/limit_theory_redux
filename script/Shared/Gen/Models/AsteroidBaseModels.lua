--- Carved-Cave Asteroid Base Models ("hideout" Pirate Den & "miningOutpost").
--- A hollow asteroid carved on the GPU (sdf/asteroid_cave), with a deck in its
--- cavern and works bolted to its rock, from the same kit as the stations
--- (StationKit): a mine's are the Scaffold's, a den's were stolen from one.
---
--- Local footprint spans ~9.5 units radius to match StationModels and existing
--- station scale, docking distances, and CapitalBerths framing.
local GenUtil     = require("Core.ECS.Mesh.Util.GenUtil")
local MeshBuilder = require("Shared.Gen.Models.MeshBuilder")
local Materials   = require("Shared.Registries.Materials")
local StationKit  = require("Shared.Gen.Models.StationKit")

local AsteroidBaseModels = {}

-- Local scale mapping unit [-1, 1] SDF coordinates to station local units (~9.5 radius)
local ROCK_SCALE = 10.2
local SDF_RES    = 64

---@type table<string, StationLook>
local LOOKS = {
    hideout = {
        finish = 4, hullTex = "03", trimTex = "01",
        paint = { 0.78, 0.22, 0.16, 1 }, warm = { 1.00, 0.58, 0.28 },
        accent = { 1.00, 0.34, 0.16 }, beacon = { 1.00, 0.28, 0.14 },
    },
    miningOutpost = {
        finish = 3, hullTex = "02_tan",
        paint = { 0.92, 0.56, 0.14, 1 }, warm = { 1.00, 0.70, 0.36 },
        accent = { 0.32, 0.90, 0.84 }, beacon = { 1.00, 0.50, 0.20 },
    },
}

--- Where the carved tunnel and cavern sit, in station local units.
---@class (exact) AsteroidCaveGeom
---@field mouthZ number
---@field elbowX number
---@field elbowZ number
---@field cavernX number
---@field cavernY number
---@field cavernZ number
---@field tunnelR number
---@field cavernRx number
---@field cavernRy number
---@field cavernRz number
---@field hasShaft boolean
---@field seed number

--- Build the unbaked host asteroid mesh and SDF volume from sdf/asteroid_cave.glsl.
---@param rng RNG
---@param archetype string "hideout"|"miningOutpost"
---@return Mesh rockMesh, Tex3D density, AsteroidCaveGeom caveGeom
local function buildCarvedRockUnbaked(rng, archetype)
    local isMining = (archetype == "miningOutpost")
    local seed = rng:getUniformRange(1.0, 999.0)

    -- Tunnel & cavern layout in SDF [-1, 1] coordinates (mouth opens along -Z)
    local bendX = isMining and 0.0 or ((rng:getUniform() > 0.5 and 1 or -1) * 0.10)
    local tunnelR = isMining and 0.23 or 0.19
    local flare = isMining and 0.12 or 0.09
    local shaftR = isMining and 0.11 or 0.0

    local mouthA = Vec4f(0.0, 0.0, -1.18, tunnelR)
    local elbowB = Vec4f(bendX, 0.0, -0.42, flare)
    local entryC = Vec4f(bendX * 0.5, 0.0, 0.04, 0.14)
    local cavernC = Vec4f(bendX * 0.35, 0.0, 0.12, shaftR)
    local cavernR = isMining
        and Vec4f(0.42, 0.30, 0.44, 0.024)
        or  Vec4f(0.38, 0.26, 0.40, 0.024)

    local args = {
        rockParams   = Vec4f(seed, isMining and 0.86 or 0.84, 0.85, isMining and 0.45 or 0.70),
        tunnelA      = mouthA,
        tunnelB      = elbowB,
        tunnelC      = entryC,
        cavernCenter = cavernC,
        cavernRadii  = cavernR,
    }

    local density = GenUtil.ShaderToTex3D("sdf/asteroid_cave", SDF_RES, TexFormat.R32F, args)
    local field = SDF.FromTex3D(density)
    field:computeNormals()
    local mesh = field:toMesh()

    ---@type AsteroidCaveGeom
    local caveGeom = {
        mouthZ   = -0.78 * ROCK_SCALE,
        elbowX   = bendX * ROCK_SCALE,
        elbowZ   = -0.42 * ROCK_SCALE,
        cavernX  = cavernC.x * ROCK_SCALE,
        cavernY  = cavernC.y * ROCK_SCALE,
        cavernZ  = cavernC.z * ROCK_SCALE,
        tunnelR  = tunnelR * ROCK_SCALE,
        cavernRx = cavernR.x * ROCK_SCALE,
        cavernRy = cavernR.y * ROCK_SCALE,
        cavernRz = cavernR.z * ROCK_SCALE,
        hasShaft = shaftR > 0.005,
        seed     = seed,
    }
    return mesh, density, caveGeom
end

--- Build the carved host asteroid mesh from sdf/asteroid_cave.glsl synchronously.
---@param rng RNG
---@param archetype string "hideout"|"miningOutpost"
---@return Mesh rockMesh, AsteroidCaveGeom caveGeom
local function buildCarvedRock(rng, archetype)
    local mesh, density, caveGeom = buildCarvedRockUnbaked(rng, archetype)
    mesh:computeOcclusion(density, 0.12)
    mesh:scaleUniform(ROCK_SCALE)
    return mesh, caveGeom
end

--- The deck in the cavern, girders under its roof, and a ribbed tunnel out to
--- the mouth.
---@param k StationKit
---@param cave AsteroidCaveGeom
---@param lit number how much of it is lit
local function buildCaveInterior(k, cave, lit)
    local cx, cy, cz = cave.cavernX, cave.cavernY, cave.cavernZ
    local floorY, ceilY = cy - cave.cavernRy * 0.68, cy + cave.cavernRy * 0.62
    local w, l = cave.cavernRx * 0.95, cave.cavernRz * 1.05
    k:within({ cx, floorY, cz }, 0, function()
        local deck = k:solid(k.hull, StationKit.slab(0.12), { { -0.34, w * 0.9, l * 0.9 }, { -0.22, w, l }, { 0.22, w, l }, { 0.28, w * 0.97, l * 0.97 } })
        k:dress({ deck[2] }, 11, lit, 2.4, 0.4)
        for _, side in ipairs({ -1, 1 }) do
            k:strut(k.trim, { side * w * 0.9, 0.42, -l * 0.8 }, { side * w * 0.9, 0.42, l * 0.8 }, 0.04, 5)
            for i = 0, 9 do
                local z = l * 0.8 * (i / 4.5 - 1)
                k:strut(k.trim, { side * w * 0.9, 0.26, z }, { side * w * 0.9, 0.42, z }, 0.03, 4)
                k:light(k.accent, k:point(side * w * 0.55, 0.29, z), { 0.03, 0.012, 0.09 })
            end
        end
        k:cargo({ -w * 0.80, 0.46, l * 0.34 }, { 3, 2, 3 }, 5)
        k:cargo({ w * 0.62, 0.46, l * 0.10 }, { 4, 2, 2 }, 9)
    end)
    for i = -1, 1 do
        local z = cz + i * l * 0.36
        k:girder({ cx - w * 0.9, ceilY, z }, { cx + w * 0.9, ceilY, z }, 0.36, 12, 0.025)
        for n = -2, 2 do k:light(k.warm, { cx + n * w * 0.34, ceilY - 0.21, z }, { 0.09, 0.015, 0.04 }) end
    end
    -- Ribs down the tunnel, a pair of lamps on each
    local r = cave.tunnelR * 1.04
    for i = 2, 6 do
        local u = i / 7
        local x, z = cave.elbowX * math.sin(u * math.pi), cave.mouthZ + (cz - cave.mouthZ) * u
        k:within({ x, cy, z }, StationKit.ALONG_Z, function()
            k:solid(k.trim, StationKit.ring(16), { { -0.10, r }, { 0.10, r }, { 0.10, r * 0.90 }, { -0.10, r * 0.90 } }, "closed")
        end)
        for _, side in ipairs({ -1, 1 }) do
            k:light(k.warm, { x + side * r * 0.84, cy + r * 0.24, z }, { 0.03, 0.07, 0.03 })
            k:light(k.accent, { x + side * r * 0.62, cy - r * 0.62, z }, { 0.03, 0.02, 0.10 })
        end
    end
end

--- A pirate den: blast doors on the mouth, and whatever could be carried
--- off, bolted to the rock.
---@param k StationKit
---@param cave AsteroidCaveGeom
---@param rng RNG
local function buildPirateDenKit(k, cave, rng)
    local mz, r = cave.mouthZ, cave.tunnelR
    -- The doors stand half open
    for _, side in ipairs({ -1, 1 }) do
        k:within({ 0, side * r * 1.12, mz + 0.1 }, StationKit.ALONG_Z, function()
            local door = k:solid(k.hull, StationKit.slab(0.3), { { -0.28, r * 1.30, r * 0.36 }, { -0.16, r * 1.42, r * 0.44 },
                { 0.30, r * 1.42, r * 0.44 } })
            k:dress(door, 21 + side, 0, 5, 0.3)
        end)
        k:strut(k.trim, { side * r * 1.32, -r * 1.3, mz + 0.1 }, { side * r * 1.32, r * 1.3, mz + 0.1 }, 0.14, 8)
        k:lamp(side * r * 1.32, 0.5, mz - 0.10, 0.05)
        k:lamp(side * r * 1.32, -0.5, mz - 0.10, 0.05)
    end
    -- A command bunker over it, dug in, with a gun deck to either side
    k:module({ 0.4, 5.2, -5.0 }, { 1.9, 1.0, 1.5 }, 1, 0.40)
    k:module({ 0.1, 6.5, -4.3 }, { 1.1, 0.7, 1.0 }, 2, 0.55)
    k:module({ -6.6, 1.0, -3.4 }, { 1.0, 0.9, 1.1 }, 3, 0.25)
    k:module({ 6.5, -1.2, -3.2 }, { 1.0, 0.8, 1.2 }, 4, 0.25)
    k:girder({ -6.4, 1.4, -3.6 }, { -1.4, 5.0, -5.2 }, 0.5, 11, 0.03)
    k:girder({ 6.4, -0.8, -3.6 }, { 2.2, 4.8, -5.2 }, 0.5, 11, 0.03)
    k:tank({ -7.2, -1.6, 0.6 }, 0.8, 0.9, 5)
    k:tank({ 7.4, 1.6, 0.4 }, 0.7, 1.0, 6)
    k:strut(k.trim, { -7.2, -0.5, 0.6 }, { -6.4, 1.0, -2.4 }, 0.10, 6)
    k:strut(k.trim, { 7.4, 0.4, 0.4 }, { 6.5, -0.8, -2.2 }, 0.10, 6)
    -- Loot, lashed down on ledges
    for i, at in ipairs({ { -6.4, -3.6, 1.8, 0.5 }, { 5.8, 4.4, 1.4, -0.5 }, { 1.2, 7.2, 1.2, 0.2 } }) do
        k:within({ at[1], at[2], at[3] }, at[4], function()
            local pad = k:solid(k.hull, StationKit.slab(0.15), { { -0.7, 1.0, 1.5 }, { -0.2, 1.3, 1.8 }, { 0, 1.3, 1.8 } })
            k:dress({ pad[2] }, 30 + i, 0, 4, 0.3)
            k:cargo({ -0.62, 0.18, -1.1 }, { 4, 3, 2 }, 31 + i * 9)
        end)
    end
    for i = 1, 4 do
        local a = (i - 1) * 1.55 + rng:getUniformRange(0.15, 0.55)
        k:mast(math.cos(a) * 4.6, 5.4, math.sin(a) * 4.2, rng:getUniformRange(3.2, 4.8), 0.045)
    end
end

--- A mine: a headframe over the mouth, a smelter on one flank and its tanks
--- on the other.
---@param k StationKit
---@param cave AsteroidCaveGeom
local function buildMiningOutpostKit(k, cave)
    local mz, r = cave.mouthZ, cave.tunnelR * 1.24
    for _, side in ipairs({ -1, 1 }) do
        k:girder({ side * r, -r * 1.2, mz }, { side * r, r * 1.5, mz }, 0.42, 14, 0.028)
        k:girder({ side * r, r * 1.4, mz }, { side * r * 0.9, r * 1.9, mz + 3.0 }, 0.36, 7, 0.024)
        k:lamp(side * r, r * 1.62, mz, 0.05)
    end
    k:girder({ -r * 1.15, r * 1.5, mz }, { r * 1.15, r * 1.5, mz }, 0.5, 13, 0.03)
    k:girder({ -r * 1.15, -r * 1.2, mz }, { r * 1.15, -r * 1.2, mz }, 0.42, 13, 0.028)
    for i = -3, 3 do k:light(k.warm, { i * r * 0.28, r * 1.5 - 0.28, mz }, { 0.10, 0.015, 0.05 }) end
    k:module({ 0, r * 1.5 + 0.7, mz + 0.3 }, { 0.9, 0.5, 0.7 }, 1, 0.7)
    k:mast(0.4, r * 1.5 + 1.2, mz + 0.3, 1.6, 0.03)

    -- The smelter, sunk into the starboard flank
    k:module({ 6.9, 1.2, -0.8 }, { 1.5, 1.7, 2.0 }, 2, 0.40)
    k:module({ 6.6, 3.2, -0.4 }, { 1.0, 0.7, 1.2 }, 3, 0.55)
    k:module({ 7.2, -0.9, 0.6 }, { 1.0, 0.8, 1.0 }, 4, 0.30)
    k:flareStack(7.4, 3.0, -1.6, 3.6)
    k:girder({ 6.6, 1.6, -2.6 }, { r + 0.2, r * 1.2, mz + 0.4 }, 0.5, 9, 0.03)
    -- Tanks to port, piped into the rock, and ore boxed up beside them
    k:tank({ -7.2, 0.9, -1.4 }, 1.1, 1.2, 5)
    k:tank({ -7.0, 0.7, 1.4 }, 0.95, 1.1, 6)
    for _, at in ipairs({ { 2.0, -1.4 }, { 1.6, 1.4 } }) do
        k:strut(k.trim, { -7.0, at[1], at[2] }, { -3.4, at[1] - 0.2, at[2] * 0.7 }, 0.14, 8)
    end
    k:strut(k.trim, { -8.0, -0.6, -1.4 }, { -8.0, -0.6, 1.4 }, 0.08, 6)
    k:girder({ -7.2, -1.4, -2.8 }, { -7.2, -1.4, 3.2 }, 0.8, 9, 0.035)
    k:cargo({ -7.8, -0.8, -2.4 }, { 7, 2, 2 }, 7)

    if cave.hasShaft then
        -- The shaft's collar, on top
        k:within({ cave.cavernX, 6.9, cave.cavernZ }, 0, function()
            local collar = k:solid(k.hull, StationKit.ring(24), { { -0.8, 2.0 }, { 0.2, 1.9 }, { 0.3, 1.6 }, { -0.8, 1.6 } }, "closed")
            k:dress({ collar[1] }, 40, 0.3, 4, 0.2)
            for i = 0, 11 do
                local a = i / 12 * 2 * math.pi
                k:light(k.warm, k:point(math.cos(a) * 1.75, 0.27, math.sin(a) * 1.75), { 0.05, 0.02, 0.05 })
            end
        end)
    end
    k:strut(k.trim, { 0, 5.2, 4.2 }, { 0, 8.6, 4.2 }, 0.13, 8)
    k:turning({ 0, 8.7, 4.2 }, { 0, 1, 0 }, 0.55, function(radar)
        radar:girder({ -1.5, 0, 0 }, { 1.5, 0, 0 }, 0.34, 9, 0.022)
        radar:lamp(-1.5, 0, 0, 0.05)
        radar:lamp(1.5, 0, 0, 0.05)
    end)
end

---@class (exact) AsteroidBaseModelResult : StationModel
---@field cave AsteroidCaveGeom where it is hollow

--- Assemble interior structures, surface kits, materials, and animated parts
--- around a finished carved rock mesh.
---@param rockMesh Mesh
---@param cave AsteroidCaveGeom
---@param archetype string "hideout"|"miningOutpost"
---@param rng RNG
---@param config { material?: MaterialInstance, paintColor?: number[] }
---@return AsteroidBaseModelResult
local function assembleAsteroidBase(rockMesh, cave, archetype, rng, config)
    local isMining = archetype == "miningOutpost"
    local kit = StationKit.new()
    buildCaveInterior(kit, cave, isMining and 0.5 or 0.3)
    if isMining then buildMiningOutpostKit(kit, cave) else buildPirateDenKit(kit, cave, rng) end
    -- Guns on pylons that stand clear of the rock
    for _, gun in ipairs({ { 5, 1 }, { 1, 1 }, { 3, 1 }, { 7, 1 }, { 0, -1 }, { 4, -1 }, { 2, -1 } }) do
        local x, y, z = math.cos(gun[1] * math.pi / 4) * 0.89, gun[2] * 0.45, math.sin(gun[1] * math.pi / 4) * 0.89
        kit:gun({ x * 10.2, y * 10.2, z * 10.2 }, { x * 6.5, y * 6.5, z * 6.5 }, gun[2] < 0 and { 0, -1, 0 } or nil)
    end

    local rockMat = Materials.Asteroid:instance()
    local rockParams = rockMat:params()
    rockParams.tintSeed = (cave.seed % 100.0) / 100.0
    rockMat:commit()

    -- The way in is the tunnel: there is room for any ship
    kit.ports[1] = { kind = "bay", place = { 0, 0, cave.mouthZ + 1.2 }, out = { 0, 0, -1 }, along = { 1, 0, 0 },
        half = cave.tunnelR * 0.6, depth = 2.6 }

    local works, parts, _, hardpoints, ports = kit:finish(LOOKS[archetype], 1, config.material)
    local meshes = MeshBuilder.assemble({ { mesh = rockMesh, material = rockMat } })
    for _, mesh in ipairs(works) do meshes[#meshes + 1] = mesh end

    return {
        mesh      = rockMesh,
        meshes    = meshes,
        archetype = archetype,
        parts     = parts,
        hardpoints = hardpoints,
        ports     = ports,
        cave      = cave,
    }
end

---@class (exact) AsteroidBaseModelJob
---@field __index AsteroidBaseModelJob
---@field result AsteroidBaseModelResult|nil
---@field _rockMesh Mesh|nil
---@field _density Tex3D|nil
---@field _cave AsteroidCaveGeom
---@field _archetype string
---@field _rng RNG
---@field _config { material?: MaterialInstance, paintColor?: number[] }
---@field _bakeJob MeshBakeJob|nil
local AsteroidBaseModelJob = {}
AsteroidBaseModelJob.__index = AsteroidBaseModelJob

function AsteroidBaseModelJob:_finalizeAssembly()
    if self.result then
        return
    end
    local rockMesh = self._rockMesh
    if rockMesh then
        rockMesh:scaleUniform(ROCK_SCALE)
        self.result = assembleAsteroidBase(rockMesh, self._cave, self._archetype, self._rng, self._config)
    end
    self._rockMesh = nil
    self._density = nil
    self._bakeJob = nil
end

--- Advance carved-rock SDF occlusion baking by up to `budget` seconds of
--- estimated GPU work without blocking. Returns `true` once `self.result` is ready.
---@param budget? number
---@return boolean
function AsteroidBaseModelJob:step(budget)
    if self.result then
        return true
    end
    local job = self._bakeJob
    if not job or job:step(budget or 0.004) then
        self:_finalizeAssembly()
        return true
    end
    return false
end

---@return number
function AsteroidBaseModelJob:progress()
    if self.result then
        return 1.0
    end
    local job = self._bakeJob
    return job and (job:progress() * 0.95) or 0.0
end

--- Finish any remaining occlusion baking synchronously and return the model bundle.
---@return AsteroidBaseModelResult
function AsteroidBaseModelJob:finish()
    if not self.result then
        local job = self._bakeJob
        if job then
            job:finish()
        end
        self:_finalizeAssembly()
    end
    return assert(self.result, "AsteroidBaseModelJob:finish produced no result")
end

--- Start a non-blocking carved-cave asteroid base generation job.
---@param seed GameSeed
---@param archetype string "hideout"|"miningOutpost"
---@param config { material?: MaterialInstance, paintColor?: number[] }|nil { material?, paintColor? }
---@return AsteroidBaseModelJob
function AsteroidBaseModels.generateJob(seed, archetype, config)
    local resolvedConfig = config or {}
    local resolvedArchetype = (archetype == "miningOutpost") and "miningOutpost" or "hideout"
    local rng = RNG.Create(seed or 1)
    local rockMesh, density, cave = buildCarvedRockUnbaked(rng, resolvedArchetype)
    local bakeJob = rockMesh:occlusionJob(density, 0.12)
    return setmetatable({
        result     = nil,
        _rockMesh  = rockMesh,
        _density   = density,
        _cave      = cave,
        _archetype = resolvedArchetype,
        _rng       = rng,
        _config    = resolvedConfig,
        _bakeJob   = bakeJob,
    }, AsteroidBaseModelJob)
end

--- Generate a carved-cave asteroid base model bundle matching StationModels.generate's return shape.
---@param seed GameSeed
---@param archetype string "hideout"|"miningOutpost"
---@param config { material?: MaterialInstance, paintColor?: number[] }|nil { material?, paintColor? }
---@return AsteroidBaseModelResult
function AsteroidBaseModels.generate(seed, archetype, config)
    local resolvedConfig = config or {}
    local resolvedArchetype = (archetype == "miningOutpost") and "miningOutpost" or "hideout"
    local rng = RNG.Create(seed or 1)

    local rockMesh, cave = buildCarvedRock(rng, resolvedArchetype)
    return assembleAsteroidBase(rockMesh, cave, resolvedArchetype, rng, resolvedConfig)
end

return AsteroidBaseModels
