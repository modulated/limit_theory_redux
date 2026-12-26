--[[----------------------------------------------------------------------------
  test-mesh-bake-jobs: headless unit tests for non-blocking procedural mesh
  bake job helpers in PolyMesh.lua, AsteroidMesh.lua, and AsteroidBaseModels.lua.

  Usage:
      luajit tools/tests/test-mesh-bake-jobs.lua

  Exit status 1 on any assertion failure.
------------------------------------------------------------------------------]]

---@type string
local repoRoot = (function()
    local thisFile = debug.getinfo(1, "S").source:gsub("^@", "")
    local dir = thisFile:match("^(.*)[/\\]tools[/\\]tests[/\\]test%-mesh%-bake%-jobs%.lua$")
    return dir or "."
end)()

package.path = table.concat({
    repoRoot .. "/script/?.lua",
    repoRoot .. "/script/?/__init__.lua",
    repoRoot .. "/tools/?.lua",
    package.path,
}, ";")

local HeadlessEnv = require("lib.headless_env")
HeadlessEnv.setup({ repoRoot = repoRoot, quietWarn = true })

local passed = 0
local failed = 0

---@param cond boolean
---@param label string
local function check(cond, label)
    if cond then
        passed = passed + 1
    else
        failed = failed + 1
        io.stderr:write("FAIL: " .. label .. "\n")
    end
end

---@class (exact) MockBakeJob
---@field __index? MockBakeJob
---@field stepsRemaining integer
---@field totalSteps integer
---@field finished boolean
---@field budgets number[]
local MockBakeJob = {}
MockBakeJob.__index = MockBakeJob

---@param steps integer
---@return MockBakeJob
local function createMockBakeJob(steps)
    return setmetatable({
        stepsRemaining = steps,
        totalSteps = steps,
        finished = false,
        budgets = {},
    }, MockBakeJob)
end

---@param budget? number
---@return boolean
function MockBakeJob:step(budget)
    if self.finished then
        return true
    end
    self.budgets[#self.budgets + 1] = budget or 0.004
    self.stepsRemaining = self.stepsRemaining - 1
    if self.stepsRemaining <= 0 then
        self.finished = true
        return true
    end
    return false
end

---@return number
function MockBakeJob:progress()
    if self.finished then
        return 1.0
    end
    return (self.totalSteps - self.stepsRemaining) / self.totalSteps
end

function MockBakeJob:finish()
    self.stepsRemaining = 0
    self.finished = true
end

---@class (exact) MockMesh : Mesh
---@field __index? MockMesh
---@field verts number[][]
---@field indices integer[]
---@field splitNormalsCalls integer
---@field computeAOCalls integer
---@field aoJobCalls integer
---@field computeOcclusionCalls integer
---@field occlusionJobCalls integer
---@field centered boolean
---@field scaledBy number|nil
---@field lastJob MockBakeJob|nil
local MockMesh = {}
MockMesh.__index = MockMesh

---@type table<Mesh, MockMesh>
local mockMeshes = {}

---@return MockMesh
local function createMockMesh()
    local m = setmetatable({
        verts = {},
        indices = {},
        splitNormalsCalls = 0,
        computeAOCalls = 0,
        aoJobCalls = 0,
        computeOcclusionCalls = 0,
        occlusionJobCalls = 0,
        centered = false,
        scaledBy = nil,
        lastJob = nil,
    }, MockMesh)
    mockMeshes[m] = m
    return m
end

---@param x number
---@param y number
---@param z number
function MockMesh:addVertex(x, y, z)
    self.verts[#self.verts + 1] = { x, y, z }
end

---@param i0 integer
---@param i1 integer
---@param i2 integer
function MockMesh:addTri(i0, i1, i2)
    self.indices[#self.indices + 1] = i0
    self.indices[#self.indices + 1] = i1
    self.indices[#self.indices + 1] = i2
end

---@param _minDot number
function MockMesh:splitNormals(_minDot)
    self.splitNormalsCalls = self.splitNormalsCalls + 1
end

---@return number
function MockMesh:getRadius()
    return 2.0
end

---@param _radius number
function MockMesh:computeAO(_radius)
    self.computeAOCalls = self.computeAOCalls + 1
end

---@param _radius number
---@return MockBakeJob
function MockMesh:aoJob(_radius)
    self.aoJobCalls = self.aoJobCalls + 1
    local job = createMockBakeJob(3)
    self.lastJob = job
    return job
end

---@param _sdf { res: integer }
---@param _radius number
function MockMesh:computeOcclusion(_sdf, _radius)
    self.computeOcclusionCalls = self.computeOcclusionCalls + 1
end

---@param _sdf { res: integer }
---@param _radius number
---@return MockBakeJob
function MockMesh:occlusionJob(_sdf, _radius)
    self.occlusionJobCalls = self.occlusionJobCalls + 1
    local job = createMockBakeJob(2)
    self.lastJob = job
    return job
end

function MockMesh:center()
    self.centered = true
end

---@param s number
function MockMesh:scaleUniform(s)
    self.scaledBy = s
end

-- Install lightweight global shims for PolyMesh, AsteroidMesh, AsteroidBaseModels
HeadlessEnv.setGlobal("floor", math.floor)
HeadlessEnv.setGlobal("format", string.format)
HeadlessEnv.setGlobal("Vec3f",
    ---@param x number?
    ---@param y number?
    ---@param z number?
    ---@return { x: number, y: number, z: number }
    function(x, y, z)
        return { x = x or 0, y = y or 0, z = z or 0 }
    end
)
HeadlessEnv.setGlobal("Vec4f",
    ---@param x number?
    ---@param y number?
    ---@param z number?
    ---@param w number?
    ---@return { x: number, y: number, z: number, w: number }
    function(x, y, z, w)
        return { x = x or 0, y = y or 0, z = z or 0, w = w or 0 }
    end
)
HeadlessEnv.setGlobal("TexFormat", { R32F = 1 })
HeadlessEnv.setGlobal("Mesh", {
    Create = createMockMesh,
})

---@class (exact) MockLodEntry
---@field mesh MockMesh
---@field dMin number
---@field dMax number

---@class (exact) MockLodMesh : LodMesh
---@field __index? MockLodMesh
---@field entries MockLodEntry[]
local MockLodMeshMT = {}
MockLodMeshMT.__index = MockLodMeshMT

---@type table<LodMesh, MockLodMesh>
local mockLodMeshes = {}

HeadlessEnv.setGlobal("LodMesh", {
    Create = function()
        ---@type MockLodEntry[]
        local entries = {}
        local lod = setmetatable({
            entries = entries,
            ---@param _self MockLodMesh
            ---@param mesh Mesh
            ---@param dMin number
            ---@param dMax number
            add = function(_self, mesh, dMin, dMax)
                entries[#entries + 1] = { mesh = assert(mockMeshes[mesh]), dMin = dMin, dMax = dMax }
            end,
        }, MockLodMeshMT)
        mockLodMeshes[lod] = lod
        return lod
    end,
})

HeadlessEnv.setGlobal("SDF", {
    ---@param _tex { res: integer }
    ---@return { computeNormals: fun(_self: SDF), toMesh: fun(_self: SDF): MockMesh }
    FromTex3D = function(_tex)
        return {
            ---@param _self SDF
            computeNormals = function(_self) end,
            ---@param _self SDF
            ---@return MockMesh
            toMesh = function(_self)
                return createMockMesh()
            end,
        }
    end,
})

package.loaded["Core.ECS.Mesh.Util.GenUtil"] = {
    ---@param _shader Shader|string|nil
    ---@param res integer
    ---@param _fmt integer|nil
    ---@param _args table<string, number|string|boolean>|nil
    ---@return { res: integer }
    ShaderToTex3D = function(_shader, res, _fmt, _args)
        return { res = res }
    end,
}

-- 1. Test PolyMesh:finalizeJob
local PolyMesh = require("Render.PolyMesh")
local pm = PolyMesh()
pm:addVertex(0, 0, 0)
pm:addVertex(1, 0, 0)
pm:addVertex(0, 1, 0)
pm:addTri(0, 1, 2)

local pmJob = pm:finalizeJob(0.5)
check(pmJob.mesh ~= nil, "PolyMesh:finalizeJob returns job with mesh")
check(pmJob:progress() == 0.0, "PolyMeshFinalizeJob starts at progress 0")
check(not pmJob:step(0.002), "PolyMeshFinalizeJob step 1 not done")
check(not pmJob:step(0.002), "PolyMeshFinalizeJob step 2 not done")
check(pmJob:progress() > 0.5 and pmJob:progress() < 1.0, "PolyMeshFinalizeJob progress advances")
check(pmJob:step(0.002), "PolyMeshFinalizeJob step 3 finishes")
check(pmJob:progress() == 1.0, "PolyMeshFinalizeJob ends at progress 1.0")
local mockPmMesh = assert(mockMeshes[pmJob.mesh])
check(mockPmMesh.computeAOCalls == 0, "PolyMesh:finalizeJob never calls blocking computeAO")
check(mockPmMesh.aoJobCalls == 1, "PolyMesh:finalizeJob calls aoJob once")

-- 2. Test AsteroidMesh.generateJob and backward-compatible callable module
local AsteroidMesh = require("Core.ECS.Mesh.CelestialObjects.AsteroidMesh")
---@type number[][]
local testRanges = {
    { 0, 100 }, { 100, 200 }, { 200, 300 }, { 300, 400 },
    { 400, 500 }, { 500, 600 }, { 600, 700 }, { 700, 800 },
}

local syncLod = assert(mockLodMeshes[AsteroidMesh(42, testRanges)])
local syncEntries = syncLod.entries
check(#syncEntries == 8, "AsteroidMesh(seed, ranges) remains callable and builds 8 LODs")

local astJob = AsteroidMesh.generateJob(42, testRanges)
check(astJob:progress() == 0.0, "AsteroidMeshJob starts at progress 0")
local stepCount = 0
while not astJob:step(0.003) do
    stepCount = stepCount + 1
    if stepCount > 100 then
        break
    end
end
check(stepCount == 15, "AsteroidMeshJob steps incrementally across 8 LODs x 2 steps (15 false + 1 true)")
check(astJob:progress() == 1.0, "AsteroidMeshJob reaches progress 1.0")
local asyncLod = assert(mockLodMeshes[astJob.lodMesh])
local asyncEntries = asyncLod.entries
check(#asyncEntries == 8, "AsteroidMeshJob populates all 8 LODs")
check(asyncEntries[1].mesh.occlusionJobCalls == 1, "AsteroidMeshJob uses occlusionJob")
check(asyncEntries[1].mesh.computeOcclusionCalls == 0, "AsteroidMeshJob never calls blocking computeOcclusion")
check(asyncEntries[1].mesh.centered, "AsteroidMeshJob centers each LOD mesh")

-- 3. Test AsteroidBaseModels.generateJob
local mockMat = {
    params = function(_self) return { tintSeed = 0 } end,
    commit = function(_self) end,
}
package.loaded["Shared.Registries.Materials"] = {
    Asteroid = {
        instance = function(_self) return mockMat end,
    },
    DriveGlow = {},
    DriveMetal = {},
    StationWindow = {},
}
---@class (exact) MockMeshBuilder
---@field addBox fun()
---@field addQuad fun()
---@field addTri fun()
---@field addStrut fun()
---@field getMesh fun(): MockMesh

---@return MockMeshBuilder
local function mockBuilder()
    return {
        addBox = function() end,
        addQuad = function() end,
        addTri = function() end,
        addStrut = function() end,
        getMesh = function() return createMockMesh() end,
    }
end
package.loaded["Shared.Gen.Models.MeshBuilder"] = {
    new = mockBuilder,
    newBeacon = mockBuilder,
    metalMaterial = function() return mockMat end,
    shipTrim = function() return mockMat end,
    emissiveMaterial = function() return mockMat end,
    stationWindowMaterial = function() return mockMat end,
    lampHaloMaterial = function() return mockMat end,
    addHalo = function() end,
    beaconMaterial = function() return mockMat end,
    ---@param entries { mesh: Mesh, material: MaterialInstance }[]
    ---@return { mesh: Mesh, material: MaterialInstance }[]
    assemble = function(entries) return entries end,
}

local AsteroidBaseModels = require("Shared.Gen.Models.AsteroidBaseModels")
local baseJob = AsteroidBaseModels.generateJob(123, "miningOutpost", {})
check(baseJob.result == nil, "AsteroidBaseModelJob result is nil before completion")
check(not baseJob:step(0.004), "AsteroidBaseModelJob step 1 does not block")
check(baseJob:progress() > 0.0 and baseJob:progress() < 1.0, "AsteroidBaseModelJob progress increases")
check(baseJob:step(0.004), "AsteroidBaseModelJob step 2 completes")
check(baseJob:progress() == 1.0, "AsteroidBaseModelJob ends at progress 1.0")
check(baseJob.result ~= nil, "AsteroidBaseModelJob populates result")
if baseJob.result then
    check(baseJob.result.archetype == "miningOutpost", "AsteroidBaseModelJob preserves archetype")
    local rockMesh = assert(mockMeshes[baseJob.result.mesh])
    check(rockMesh.occlusionJobCalls == 1, "AsteroidBaseModelJob uses occlusionJob")
    check(rockMesh.computeOcclusionCalls == 0, "AsteroidBaseModelJob never calls blocking computeOcclusion")
    check(rockMesh.scaledBy == 10.2, "AsteroidBaseModelJob scales rock mesh after bake")
end

print(string.format("test-mesh-bake-jobs: %d passed, %d failed", passed, failed))
if failed > 0 then
    os.exit(1)
end
