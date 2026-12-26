--[[----------------------------------------------------------------------------
  test-gates: the three designs of jump gate (GateModels) look the same from
  front and back and leave their opening clear; every galaxy has all three, in
  lands of about one size (GateLands); and a gate's fire looks different in
  each state (GateWindow).

  Usage:
      luajit tools/tests/test-gates.lua
----------------------------------------------------------------------------]]

---@type string
local repoRoot = (function()
    local thisFile = debug.getinfo(1, "S").source:gsub("^@", "")
    return thisFile:match("^(.*)[/\\]tools[/\\]tests[/\\]test%-gates%.lua$") or "."
end)()

package.path = repoRoot .. "/tools/?.lua;" .. package.path
local HeadlessWorld = require("lib.headless-world")
HeadlessWorld.setup({ repoRoot = repoRoot, loadGameConfig = true, quietWarn = true })
require("Shared.Definitions")
local HeadlessEnv = require("lib.headless_env")

--- A mesh that only keeps how much there is of it and where it lies.
---@class (exact) GateTestMesh : Mesh
---@field __index? GateTestMesh
---@field vertices integer
---@field triangles integer
---@field front number
---@field back number
---@field reach number
---@field inner number how near the axis it comes
local GateTestMesh = {}
GateTestMesh.__index = GateTestMesh

---@type table<Mesh, GateTestMesh>
local gateMeshes = {}

---@param x number
---@param y number
---@param z number
function GateTestMesh:addVertex(x, y, z)
    local r = math.sqrt(x * x + y * y)
    self.vertices = self.vertices + 1
    self.front, self.back = math.max(self.front, z), math.max(self.back, -z)
    self.reach, self.inner = math.max(self.reach, r), math.min(self.inner, r)
end

function GateTestMesh:addTri() self.triangles = self.triangles + 1 end

---@return integer
function GateTestMesh:getVertexCount() return self.vertices end

---@return integer
function GateTestMesh:getIndexCount() return self.triangles * 3 end

---@param s number
function GateTestMesh:scaleUniform(s)
    self.front, self.back, self.reach, self.inner = self.front * s, self.back * s, self.reach * s, self.inner * s
end

HeadlessEnv.setGlobal("Mesh", {
    ---@return GateTestMesh
    Create = function()
        local m = setmetatable({ vertices = 0, triangles = 0, front = 0, back = 0, reach = 0, inner = math.huge }, GateTestMesh)
        gateMeshes[m] = m
        return m
    end,
})

-- Only the shapes matter here, not what they are made of
package.loaded["Shared.Registries.Materials"] = { DriveGlow = {}, DriveMetal = {}, StationWindow = {} }
HeadlessEnv.setPreload("Render.Cache", function() return {} end)
HeadlessEnv.setPreload("Modules.Cameras.Managers.CameraManager", function() return {} end)
HeadlessEnv.setPreload("Shared.Gen.Primitive", function() return {} end)
local MeshBuilder = require("Shared.Gen.Models.MeshBuilder")
for _, name in ipairs({ "metalMaterial", "shipTrim", "emissiveMaterial", "stationWindowMaterial", "lampHaloMaterial",
    "beaconMaterial" }) do
    rawset(MeshBuilder, name, function() return {} end)
end

local GateModels = require("Shared.Gen.Models.GateModels")
local GateLands = require("Modules.Navigation.Managers.GateLands")
local GateWindow = require("Modules.Navigation.GateWindow")
local GalaxyGenerator = require("Modules.Navigation.Managers.GalaxyGenerator")
local UniverseScaleConfig = require("Config.Gen.UniverseScaleConfig")

---@type integer, integer
local passed, failed = 0, 0

---@param ok boolean
---@param what string
local function check(ok, what)
    if ok then
        passed = passed + 1
    else
        failed = failed + 1
        print("FAIL: " .. what)
    end
end

-- The models
for _, design in ipairs(GateModels.DESIGNS) do
    local meshes, frame = GateModels.build(design, 137)
    ---@type integer
    local triangles = 0
    ---@type number, number, number
    local front, back, inner = 0, 0, math.huge
    for _, part in ipairs(meshes) do
        local m = assert(gateMeshes[part.mesh])
        triangles = triangles + m.triangles
        front, back, inner = math.max(front, m.front), math.max(back, m.back), math.min(inner, m.inner)
    end
    local core, opening = assert(gateMeshes[frame]), GateModels.openings[design]
    check(triangles > 10000 and triangles < 100000, string.format("%s: %d triangles", design, triangles))
    check(core.triangles > 100 and core.triangles < 4000, string.format("%s: %d triangles for ships to run into", design, core.triangles))
    check(math.abs(front - back) < 0.05, string.format("%s: as deep in front as behind (%.2f, %.2f)", design, front, back))
    check(core.inner > opening.radius * 0.88, string.format("%s: its body leaves the opening clear (%.2f)", design, core.inner))
    check(inner > opening.radius * 0.75, string.format("%s: nothing hangs far into the opening (%.2f)", design, inner))
    check(core.reach > 1.1 and core.reach < 2.1, string.format("%s: reaches %.2f", design, core.reach))
end

-- The lands
do
    ---@type string|nil
    local bad = nil
    ---@type table<GateDesign, boolean>
    local atHome = {}
    for seed = 1, 60 do
        local galaxy = GalaxyGenerator:generate(seed * 977, { position = Position(0, 0, 0), name = "Home" },
            UniverseScaleConfig.universe, Config.game.galaxy)
        local designs, again = GateLands.designs(galaxy), GateLands.designs(galaxy)
        ---@type table<GateDesign, integer>
        local count = { hearth = 0, threshold = 0, crescents = 0 }
        for _, system in ipairs(galaxy.systems) do
            local design = designs[system.id]
            count[design] = count[design] + 1
            if again[system.id] ~= design then bad = "not the same twice" end
        end
        atHome[designs[1]] = true
        local most = math.max(count.hearth, count.threshold, count.crescents)
        local least = math.min(count.hearth, count.threshold, count.crescents)
        if least < 1 or most - least > 1 then bad = string.format("lands of %d to %d systems", least, most) end
    end
    check(bad == nil, "every galaxy has three lands of one size" .. (bad and ": " .. bad or ""))
    check(atHome.hearth and atHome.threshold and atHome.crescents, "the home system can lie in any of them")
end

-- The fire
do
    local bright, guttering = GateWindow.target("bright", 0.8), GateWindow.target("guttering", 0.2)
    local ember, dark = GateWindow.target("ember", 0), GateWindow.target("dark", 0)
    check(bright.opened == 1 and bright.torn == 0 and bright.spent == 0, "a bright gate stands open and steady")
    check(guttering.opened == 1 and guttering.torn == 1, "a guttering one is torn")
    check(ember.opened == 0 and ember.spent == 1, "one on embers is shut, with coals round it")
    check(dark.opened == 0 and dark.spent == 0, "and nothing burns in a dark one")
end

print(string.format("test-gates: %d passed, %d failed", passed, failed))
if failed > 0 then os.exit(1) end
