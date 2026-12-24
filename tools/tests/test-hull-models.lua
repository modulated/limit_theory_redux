--[[----------------------------------------------------------------------------
  test-hull-models: every flyable hull's model has its middle on the keel.
  Guns are mounted in pairs mirrored about the middle of the hull's mesh, so a
  hull that sticks out farther on one side than on the other can't be armed
  (HullMountDiscovery).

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

--- A mesh that only keeps how far it reaches to either side.
---@class (exact) WidthMesh
---@field __index? WidthMesh
---@field count integer
---@field least number
---@field most number
---@field addVertex fun(self: WidthMesh, x: number)
---@field addTri fun(self: WidthMesh)
---@field getVertexCount fun(self: WidthMesh): integer
local WidthMesh = {}
WidthMesh.__index = WidthMesh

---@return WidthMesh
local function newMesh() return setmetatable({ count = 0, least = math.huge, most = -math.huge }, WidthMesh) end

---@param x number
function WidthMesh:addVertex(x)
    self.count = self.count + 1
    self.least, self.most = math.min(self.least, x), math.max(self.most, x)
end

function WidthMesh:addTri() end

---@return integer
function WidthMesh:getVertexCount() return self.count end

HeadlessEnv.setGlobal("Mesh", { Create = newMesh })

local GunshipRecipe = require("Modules.NPC.Managers.GunshipRecipe")
local Hulls = require("Shared.Registries.Hulls")
local MeshBuilder = require("Shared.Gen.Models.MeshBuilder")
local ShipModels = require("Shared.Gen.Models.ShipModels")

local passed, failed = 0, 0
for _, hull in ipairs(Hulls:getAll()) do
    local recipe = GunshipRecipe.build(1, "player", { maxHealth = 1 }, hull)
    local archetype = assert(recipe.ship.config.generation.archetype)
    local mesh = newMesh()
    ShipModels.emitArchetype(archetype, MeshBuilder.new(mesh --[[@as Mesh]]), MeshBuilder.new(),
        ShipModels.defaultDimensions(archetype), RNG.Create(1), MeshBuilder.new())
    local off = math.abs(mesh.least + mesh.most) * 0.5
    if mesh.count > 0 and off < 1e-5 then
        passed = passed + 1
        print("  PASS  " .. hull.name)
    else
        failed = failed + 1
        io.stderr:write(string.format("  FAIL  %s (%s): its middle is %.4f off the keel\n", hull.name, archetype, off))
    end
end

print(string.format("\ntest-hull-models: %d passed, %d failed", passed, failed))
if failed > 0 then os.exit(1) end
