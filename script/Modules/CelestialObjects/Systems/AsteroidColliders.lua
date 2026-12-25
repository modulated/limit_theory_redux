--- What a real rock is solid as: the convex hull of the rock that is drawn,
--- stretched as it is drawn. (It was a sphere of the rock's scale. The meshes
--- reach only 0.3 to 0.85 of that, stretched up to twice as long as wide, so
--- a ship bumped into empty space beside a rock and sank into its long ends.)
local AsteroidMeshPool = require("Modules.CelestialObjects.Systems.AsteroidMeshPool")
local AsteroidVisuals  = require("Shared.Helpers.AsteroidVisuals")

---@class (exact) AsteroidColliders
---@field create fun(meshIdx: integer, sx: number, sy: number, sz: number): RigidBody
---@field span fun(asteroid: BeltAsteroidRecord): number
local AsteroidColliders = {}

-- The mesh the hull is made of: ~200 points, a tenth of a millisecond to wrap,
-- and the hull is within a few hundredths of the finest mesh's surface
local HULL_LOD = 5
-- The farthest any of the meshes reaches from its middle, at scale 1
local MESH_REACH = 0.9

--- A body in the shape of a rock, at scale 1.
---@param meshIdx integer its mesh in the pool
---@param sx number its stretch along each axis (AsteroidVisuals.shapeOf)
---@param sy number
---@param sz number
---@return RigidBody
function AsteroidColliders.create(meshIdx, sx, sy, sz)
    local source = AsteroidMeshPool:getLod(meshIdx, HULL_LOD)
    if not source then return RigidBody.CreateSphere() end
    -- (a copy: Mesh:clone shares its points with the pool's)
    local mesh = Mesh.Create()
    mesh:addMesh(source)
    mesh:scale(sx, sy, sz)
    return RigidBody.CreateConvexHullFromMesh(mesh)
end

--- How far from its middle a rock's longest end reaches, in game units.
---@param asteroid BeltAsteroidRecord
---@return number
function AsteroidColliders.span(asteroid)
    local sx, sy, sz = AsteroidVisuals.shapeOf(asteroid.rotSeed or 0, asteroid.mineStage)
    return (asteroid.scale or 0) * (asteroid.mineScale or 1) * MESH_REACH * math.max(sx, sy, sz)
end

return AsteroidColliders
