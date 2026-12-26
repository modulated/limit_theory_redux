--- AsteroidMeshPool — shared pool of asteroid LodMeshes.
--- Loads pre-generated meshes from res/mesh/asteroid/.
--- If not found on disk, generates and saves them for next time.
local Loaded = require("Shared.Helpers.Loaded")

---@class (exact) AsteroidMeshPool
---@field getLodRanges fun(): { [1]: number, [2]: number }[]
local AsteroidMeshPool = {}

---@type LodMesh[]
local pool = {}
local poolSize = 0

local MESH_DIR = "res/mesh/asteroid"
local LOD_COUNT = 8

--- LOD distance ranges (RAW units) — single source of truth shared by the
--- pool, the generator (AsteroidMesh.lua, via getLodRanges()) and
--- AsteroidBeltRenderer. LodMesh:add squares these internally; get()
--- takes the squared distance. LOD 0 = highest detail, used up to 2000
--- units from the camera.
local LOD_RANGES = {
    { 0,       2000 },
    { 2000,    8000 },
    { 8000,    30000 },
    { 30000,   100000 },
    { 100000,  500000 },
    { 500000,  2000000 },
    { 2000000, 10000000 },
    { 10000000, 1e16 },
}

--- Radius-normalized LOD distance ranges (multiples of worldRadius) for
--- entity rendering in RenderCoreSystem (which queries LodMesh:get with
--- d^2 / worldRadius^2). The final tier is unbounded so far asteroids stay
--- on lod7 instead of falling back to lod0.
local ENTITY_LOD_RANGES = {
    { 0,   15 },
    { 15,  30 },
    { 30,  60 },
    { 60,  120 },
    { 120, 240 },
    { 240, 480 },
    { 480, 960 },
    { 960, math.huge },
}

--- Expose the LOD ranges (single source of truth) for the belt renderer,
--- benchmark tooling and the asteroid mesh generator.
---@return { [1]: number, [2]: number }[] Array of { min, max } raw-unit ranges (LOD 0 first)
function AsteroidMeshPool.getLodRanges()
    return LOD_RANGES
end

--- Initialize the pool with N asteroid mesh variants
---@param count? number Number of variants (default 8)
---@param baseSeed? number Base seed for generation (default 42)
function AsteroidMeshPool:init(count, baseSeed)
    count = count or 8
    baseSeed = baseSeed or 42

    if poolSize >= count then return end

    for i = 1, count do
        local lodMesh = LodMesh.Create()
        local allLoaded = true

        -- Try loading pre-cached LOD meshes from disk
        for lod = 0, LOD_COUNT - 1 do
            local path = string.format("%s/asteroid_%02d_lod%d.mesh", MESH_DIR, i, lod)
            if File.Exists(path) then
                local mesh = Mesh.Load(path)
                local r = LOD_RANGES[lod + 1]
                lodMesh:add(mesh, r[1], r[2])
            else
                allLoaded = false
                break
            end
        end

        if allLoaded then
            pool[i] = lodMesh
        else
            -- Generate and save
            Log.Info("AsteroidMeshPool: generating variant %d of %d (first run)", i, count)
            local seed = math.floor(baseSeed + i * 7919)
            local GenerateAsteroidMesh = require("Core.ECS.Mesh.CelestialObjects.AsteroidMesh")
            pool[i] = GenerateAsteroidMesh(seed, LOD_RANGES)

            -- Save each LOD level to disk for next time
            -- Query by the MIDPOINT of each RAW distance range, squared
            -- (get() takes squared distance; add() squares the range ends).
            for lod = 0, LOD_COUNT - 1 do
                local r = LOD_RANGES[lod + 1]
                local mid = (r[1] + r[2]) * 0.5
                local mesh = pool[i]:get(mid * mid)
                if mesh then
                    local path = string.format("%s/asteroid_%02d_lod%d.mesh", MESH_DIR, i, lod)
                    mesh:save(path)
                end
            end
        end
        local ls = Loaded.get("UI.LoadingScreen")
        if ls and ls.tick then ls.tick() end
    end

    poolSize = count
end

--- Get a mesh variant by index (1-based, wraps around)
---@param index number
---@return LodMesh
function AsteroidMeshPool:get(index)
    if poolSize == 0 then self:init() end
    return pool[((index - 1) % poolSize) + 1]
end

--- Get a mesh variant based on a seed (deterministic selection)
---@param seed GameSeed
---@return LodMesh
function AsteroidMeshPool:getFromSeed(seed)
    if poolSize == 0 then self:init() end
    local idx = (math.abs(tonumber(seed) or 0) % poolSize) + 1
    return pool[idx]
end

---@type table<number, Mesh>
local lodCache = {}
---@type table<integer, LodMesh>
local entityLodPool = {}

--- Get a cached Mesh for a pool variant at a specific 0-based LOD level
--- (0 = highest detail, 2..3 = lightweight chunk for flying fragments).
---@param index integer 1-based pool index (wraps)
---@param lodLevel integer|nil 0-based LOD index (default 0)
---@return Mesh|nil
function AsteroidMeshPool:getLod(index, lodLevel)
    if poolSize == 0 then self:init() end
    local vIdx = ((math.floor(index or 1) - 1) % poolSize) + 1
    local lod = math.max(0, math.min(LOD_COUNT - 1, math.floor(lodLevel or 0)))
    local key = vIdx * 16 + lod
    if lodCache[key] then return lodCache[key] end
    local lm = pool[vIdx]
    if not lm then return nil end
    local r = LOD_RANGES[lod + 1]
    local mid = (r[1] + r[2]) * 0.5
    local m = lm:get(mid * mid)
    lodCache[key] = m
    return m
end

--- Get a cached radius-normalized LodMesh for a pool variant, suitable for
--- RenderComponent (RenderCoreSystem queries with d^2 / worldRadius^2).
---@param index integer 1-based pool index (wraps)
---@return LodMesh|nil
function AsteroidMeshPool:getEntityLodMesh(index)
    if poolSize == 0 then self:init() end
    if poolSize == 0 then return nil end
    local vIdx = ((math.floor(index or 1) - 1) % poolSize) + 1
    if entityLodPool[vIdx] then return entityLodPool[vIdx] end
    if not pool[vIdx] then return nil end
    local lm = LodMesh.Create()
    local added = false
    for lod = 0, LOD_COUNT - 1 do
        local mesh = self:getLod(vIdx, lod)
        if mesh then
            local r = ENTITY_LOD_RANGES[lod + 1]
            -- (a copy, which shares the points: `add` takes the mesh it is given,
            -- and this one is still the pool's)
            lm:add(mesh:clone(), r[1], r[2])
            added = true
        end
    end
    if not added then return nil end
    entityLodPool[vIdx] = lm
    return lm
end

--- Get pool size
---@return integer
function AsteroidMeshPool:getSize()
    return poolSize
end

--- Clear the pool
function AsteroidMeshPool:clear()
    pool = {}
    lodCache = {}
    entityLodPool = {}
    poolSize = 0
end

return AsteroidMeshPool
