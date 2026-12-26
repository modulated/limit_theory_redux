--[[----------------------------------------------------------------------------
  test-asteroid-mesh-pool: the meshes asteroids share
  (Modules.CelestialObjects.Systems.AsteroidMeshPool). LodMesh:add takes the
  mesh it is given, so the pool must never give away one it goes on lending:
  whoever borrowed it next would read freed memory.

  Usage:
      luajit tools/tests/test-asteroid-mesh-pool.lua
----------------------------------------------------------------------------]]

---@type string
local repoRoot = (function()
    local thisFile = debug.getinfo(1, "S").source:gsub("^@", "")
    return thisFile:match("^(.*)[/\\]tools[/\\]tests[/\\]test%-asteroid%-mesh%-pool%.lua$") or "."
end)()

package.path = table.concat({
    repoRoot .. "/tools/?.lua",
    repoRoot .. "/script/?.lua",
    repoRoot .. "/script/?/__init__.lua",
    package.path,
}, ";")

local HeadlessCombat = require("lib.headless-combat")
HeadlessCombat.setup({ repoRoot = repoRoot, quietWarn = true })
local HeadlessEnv = require("lib.headless_env")

--- A mesh that remembers whether it was given away.
---@class (exact) PoolMockMesh
---@field given boolean
---@field clone fun(): PoolMockMesh

---@return PoolMockMesh
local function newMesh()
    return { given = false, clone = newMesh }
end

---@class (exact) PoolMockLodMesh
---@field add fun(self: PoolMockLodMesh, mesh: PoolMockMesh)
---@field get fun(): PoolMockMesh

---@return PoolMockLodMesh
local function newLodMesh()
    return {
        ---@param mesh PoolMockMesh
        add = function(_, mesh)
            assert(not mesh.given, "a mesh is given away twice")
            mesh.given = true
        end,
        -- (as the engine does: a new handle each time)
        get = newMesh,
    }
end

HeadlessEnv.setGlobal("LodMesh", { Create = newLodMesh })
HeadlessEnv.setGlobal("Mesh", { Load = newMesh })
HeadlessEnv.setGlobal("File", { Exists = function() return true end })

local AsteroidMeshPool = require("Modules.CelestialObjects.Systems.AsteroidMeshPool")

local passed, failed = 0, 0
---@param cond boolean
---@param msg string
local function check(cond, msg)
    if cond then
        passed = passed + 1
        print("  PASS  " .. msg)
    else
        failed = failed + 1
        print("  FAIL  " .. msg)
    end
end

AsteroidMeshPool:init(3)
local lent = AsteroidMeshPool:getLod(1, 5)
local entity = AsteroidMeshPool:getEntityLodMesh(1)
check(entity ~= nil and entity == AsteroidMeshPool:getEntityLodMesh(4), "asteroids of one shape share their levels")
check(lent ~= nil and lent == AsteroidMeshPool:getLod(1, 5), "a level is lent out again and again")
local kept = true
for shape = 1, 3 do
    AsteroidMeshPool:getEntityLodMesh(shape)
    for lod = 0, 7 do
        local mesh = AsteroidMeshPool:getLod(shape, lod)
        kept = kept and mesh ~= nil and rawget(mesh, "given") == false
    end
end
check(kept, "and none the pool lends out is ever given away")

print(string.format("\ntest-asteroid-mesh-pool: %d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
