--[[----------------------------------------------------------------------------
  test-station-models: every family of station (StationModels) is about as
  big as the others, stays within what it may cost to draw, and has a plain
  core for ships to run into that reaches as far as it looks; and which
  family a trade hub belongs to.

  Usage:
      luajit tools/tests/test-station-models.lua
----------------------------------------------------------------------------]]

---@type string
local repoRoot = (function()
    local thisFile = debug.getinfo(1, "S").source:gsub("^@", "")
    return thisFile:match("^(.*)[/\\]tools[/\\]tests[/\\]test%-station%-models%.lua$") or "."
end)()

package.path = table.concat({
    repoRoot .. "/tools/?.lua",
    repoRoot .. "/script/?.lua",
    repoRoot .. "/script/?/__init__.lua",
    package.path,
}, ";")

local HeadlessEnv = require("lib.headless_env")
HeadlessEnv.setup({ repoRoot = repoRoot, loadGameConfig = true, quietWarn = true })
require("Core.LuaExtensions.TableEx")

--- A mesh that only keeps how much there is of it and how far it reaches.
---@class (exact) StationTestMesh : Mesh
---@field __index? StationTestMesh
---@field vertices integer
---@field triangles integer
---@field reach number
---@field sum number
local StationTestMesh = {}
StationTestMesh.__index = StationTestMesh

---@type table<Mesh, StationTestMesh>
local stationMeshes = {}

---@param x number
---@param y number
---@param z number
function StationTestMesh:addVertex(x, y, z)
    self.vertices = self.vertices + 1
    self.reach = math.max(self.reach, math.sqrt(x * x + y * y + z * z))
    self.sum = self.sum + x + 3 * y + 7 * z
end

function StationTestMesh:addTri() self.triangles = self.triangles + 1 end

---@return integer
function StationTestMesh:getVertexCount() return self.vertices end

---@return integer
function StationTestMesh:getIndexCount() return self.triangles * 3 end

---@param s number
function StationTestMesh:scaleUniform(s) self.reach = self.reach * s end

HeadlessEnv.setGlobal("Mesh", {
    ---@return StationTestMesh
    Create = function()
        local m = setmetatable({ vertices = 0, triangles = 0, reach = 0, sum = 0 }, StationTestMesh)
        stationMeshes[m] = m
        return m
    end,
})

-- Only the shapes matter here, not what they are made of
package.loaded["Shared.Registries.Materials"] = { DriveGlow = {}, DriveMetal = {}, StationWindow = {} }
local MeshBuilder = require("Shared.Gen.Models.MeshBuilder")
for _, name in ipairs({ "metalMaterial", "shipTrim", "emissiveMaterial", "stationWindowMaterial", "lampHaloMaterial",
    "beaconMaterial" }) do
    rawset(MeshBuilder, name, function() return {} end)
end
local StationModels = require("Shared.Gen.Models.StationModels")

local passed, failed = 0, 0
---@param ok boolean
---@param message string
local function check(ok, message)
    if ok then
        passed = passed + 1
        print("  PASS  " .. message)
    else
        failed = failed + 1
        io.stderr:write("  FAIL  " .. message .. "\n")
    end
end

---@param meshes MeshWithMaterial[]
---@return integer triangles
---@return number reach
---@return number sum
local function measure(meshes)
    local triangles, reach, sum = 0, 0, 0
    for _, entry in ipairs(meshes) do
        local mesh = assert(stationMeshes[entry.mesh])
        triangles, reach, sum = triangles + mesh.triangles, math.max(reach, mesh.reach), sum + mesh.sum
    end
    return triangles, reach, sum
end

local STATIONS = {
    { archetype = "tradeHub", family = "skyline" }, { archetype = "tradeHub", family = "vigil" },
    { archetype = "tradeHub", family = "lantern" }, { archetype = "refinery" }, { archetype = "shipyard" },
    { archetype = "outpost" }, { archetype = "hideout" }, { archetype = "observatory" },
    { archetype = "garrison", family = "ravelin", guns = 15, batteries = 9, berths = 18 },
    { archetype = "garrison", family = "columbarium", guns = 14, batteries = 8, berths = 30 },
    { archetype = "garrison", family = "culverin", guns = 14, batteries = 8, berths = 12 },
}
for _, config in ipairs(STATIONS) do
    local name = config.family or config.archetype
    -- (the seeds StationGenerator makes its three variants from)
    ---@type table<number, boolean>
    local shapes = {}
    local variants = 0
    for variant = 0, 2 do
        local seed = variant * 104729 + 31
        local model = StationModels.generate(seed, config)
        local triangles, reach, sum = measure(model.meshes)
        for _, part in ipairs(model.parts) do triangles = triangles + (measure(part.meshes)) end
        local core = assert(stationMeshes[model.mesh])
        local label = string.format("%s %d: ", name, variant)
        check(triangles > 10000 and triangles < 100000, label .. triangles .. " triangles")
        check(core.triangles > 50 and core.triangles < 4000, label .. core.triangles .. " triangles in its core")
        check(core.reach > 8 and core.reach < 12.5, label .. string.format("its core reaches %.1f", core.reach))
        check(reach < core.reach * 1.35, label .. string.format("nothing on it reaches far past that (%.1f)", reach))
        check(#model.hardpoints == (config.guns or 8), label .. string.format("has places for %d guns", #model.hardpoints))
        local batteries = 0
        for _, gun in ipairs(model.hardpoints) do
            if gun.house and gun.forward and (gun.mountRole == "heavy" or name == "culverin" and gun.mountRole == "capital-heavy") then batteries = batteries + 1 end
        end
        check(batteries == (config.batteries or 0), label .. string.format("%d of them batteries", batteries))
        local berths = model.berths or {}
        check(#berths >= (config.berths or 0) and (config.berths ~= nil or #berths == 0), label .. string.format("berths %d ships", #berths))
        local seated = true
        for _, gun in ipairs(model.hardpoints) do
            local p = gun.localPosition
            seated = seated and gun.seated == true and math.sqrt(p.x * p.x + p.y * p.y + p.z * p.z) < reach + 0.5
        end
        check(seated, label .. "all of them on the station")
        check(model.archetype == config.archetype, label .. "keeps its archetype")
        local _, _, again = measure(StationModels.generate(seed, config).meshes)
        check(again == sum and sum == sum, label .. "is the same every time")
        if not shapes[sum] then variants = variants + 1 end
        shapes[sum] = true
    end
    check(variants == 3, name .. " comes in three variants")
end

check(StationModels.hubFamily(true, 2) == "lantern", "a hub that refines remnant is a Lantern")
check(StationModels.hubFamily(true, 5) == "lantern", "at a crossroads too")
check(StationModels.hubFamily(false, 4) == "vigil", "the hub of a crossroads is a Vigil")
check(StationModels.hubFamily(false, 3) == "skyline", "any other is a Skyline")

print(string.format("\ntest-station-models: %d passed, %d failed", passed, failed))
if failed > 0 then os.exit(1) end
