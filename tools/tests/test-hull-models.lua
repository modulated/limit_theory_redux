--[[----------------------------------------------------------------------------
  test-hull-models: every flyable hull's model has its middle on the keel,
  and takes its guns. Guns are mounted in pairs mirrored about the middle of
  the hull's mesh, so a hull that sticks out farther on one side than on the
  other can't be armed, nor can one whose shape pushes a pair in onto the
  keel (HullMountDiscovery). The game then flies it without guns.

  Usage:
      luajit tools/tests/test-hull-models.lua
----------------------------------------------------------------------------]]

---@type string
local repoRoot = (function()
    local thisFile = debug.getinfo(1, "S").source:gsub("^@", "")
    return thisFile:match("^(.*)[/\\]tools[/\\]tests[/\\]test%-hull%-models%.lua$") or "."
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
require("Shared.Definitions")

---@class (exact) HullTestVertex
---@field px number
---@field py number
---@field pz number

--- A mesh kept in Lua: its corners, its triangles and how far it reaches.
---@class (exact) HullTestMesh : Mesh
---@field __index? HullTestMesh
---@field count integer
---@field vertices table<integer, HullTestVertex>
---@field indices table<integer, integer>
---@field indexCount integer
---@field low number[]
---@field high number[]
---@field addVertex fun(self: HullTestMesh, x: number, y: number, z: number)
---@field addTri fun(self: HullTestMesh, a: integer, b: integer, c: integer)
---@field getVertexCount fun(self: HullTestMesh): integer
---@field getIndexCount fun(self: HullTestMesh): integer
---@field getVertex fun(self: HullTestMesh, index: integer): HullTestVertex
---@field getCenter fun(self: HullTestMesh): Vec3f
local HullTestMesh = {}
HullTestMesh.__index = HullTestMesh

---@return HullTestMesh
local function newMesh()
    return setmetatable({ count = 0, vertices = {}, indices = {}, indexCount = 0,
        low = { math.huge, math.huge, math.huge }, high = { -math.huge, -math.huge, -math.huge } }, HullTestMesh)
end

---@param x number
---@param y number
---@param z number
function HullTestMesh:addVertex(x, y, z)
    self.vertices[self.count] = { px = x, py = y, pz = z }
    self.count = self.count + 1
    for axis, value in ipairs({ x, y, z }) do
        self.low[axis], self.high[axis] = math.min(self.low[axis], value), math.max(self.high[axis], value)
    end
end

---@param a integer
---@param b integer
---@param c integer
function HullTestMesh:addTri(a, b, c)
    local n = self.indexCount
    self.indices[n], self.indices[n + 1], self.indices[n + 2] = a, b, c
    self.indexCount = n + 3
end

---@return integer
function HullTestMesh:getVertexCount() return self.count end

---@return integer
function HullTestMesh:getIndexCount() return self.indexCount end

---@param index integer
---@return HullTestVertex
function HullTestMesh:getVertex(index) return self.vertices[index] end

---@return Vec3f
function HullTestMesh:getCenter()
    return Vec3f((self.low[1] + self.high[1]) * 0.5, (self.low[2] + self.high[2]) * 0.5, (self.low[3] + self.high[3]) * 0.5)
end

HeadlessEnv.setGlobal("Mesh", { Create = newMesh })
HeadlessEnv.setGlobal("Quat", { FromLookUp = function() return {} end })
package.loaded["Shared.Helpers.MeshIndexData"] = {
    ---@param mesh HullTestMesh
    ---@param fn fun(indices: table<integer, integer>, count: integer)
    read = function(mesh, fn) fn(mesh.indices, mesh.indexCount) end,
}

local GunshipRecipe = require("Modules.NPC.Managers.GunshipRecipe")
local Hulls = require("Shared.Registries.Hulls")
local MeshBuilder = require("Shared.Gen.Models.MeshBuilder")
local ShipModels = require("Shared.Gen.Models.ShipModels")

local CapitalHullGenerator = require("Modules.Constructs.Managers.Generators.CapitalHullGenerator")
local HullMountDiscovery = require("Modules.Constructs.Managers.Generators.HullMountDiscovery")

-- Only the shapes matter here, not what they are made of
rawset(MeshBuilder, "assemble", function() return {} end)
rawset(ShipModels, "materialsFor", function() end)

local passed, failed = 0, 0
for _, hull in ipairs(Hulls:getAll()) do
    local recipe = GunshipRecipe.build(1, "player", { maxHealth = 1 }, hull)
    local archetype = assert(recipe.ship.config.generation.archetype)
    local mesh = newMesh()
    ShipModels.emitArchetype(archetype, MeshBuilder.new(mesh), MeshBuilder.new(),
        ShipModels.defaultDimensions(archetype), RNG.Create(1), MeshBuilder.new())
    local off = math.abs(mesh.low[1] + mesh.high[1]) * 0.5
    if mesh.count > 0 and off < 1e-5 then
        passed = passed + 1
        print("  PASS  " .. hull.name)
    else
        failed = failed + 1
        io.stderr:write(string.format("  FAIL  %s (%s): its middle is %.4f off the keel\n", hull.name, archetype, off))
    end

    local generated = CapitalHullGenerator:generate(1, recipe.ship.config.generation)
    local found = assert(recipe.mountDiscovery and recipe.mountDiscovery.options)
    local sockets = assert(generated.sockets)
    ---@type boolean, DiscoveredHullMount[]|string
    local ok, mounts = pcall(HullMountDiscovery.discover, HullMountDiscovery, generated.mesh, 1, nil, {
        minNormalDot = found.minNormalDot, mirrorTolerance = found.mirrorTolerance,
        requireStructuralSockets = found.requireStructuralSockets, structuralSockets = sockets,
    })
    if ok and type(mounts) == "table" and #mounts == #sockets then
        passed = passed + 1
        print("  PASS  " .. hull.name .. " takes its guns")
    else
        failed = failed + 1
        io.stderr:write(string.format("  FAIL  %s (%s) can't be armed: %s\n", hull.name, archetype, tostring(mounts)))
    end
end

print(string.format("\ntest-hull-models: %d passed, %d failed", passed, failed))
if failed > 0 then os.exit(1) end
