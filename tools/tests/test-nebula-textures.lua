--[[----------------------------------------------------------------------------
  test-nebula-textures: a sky keeps what it is drawn from until it is drawn

  A sky is filled a few rows a frame behind the loading screen (TexGen.pause),
  and garbage is collected in between. A TexView does not keep its texture, so
  a colour table that nothing else holds is destroyed there, and the rest of
  the sky is drawn from a blank one: a square edge across it.

  Verifies:
    1. Every texture a sky's inputs view is still held while it is drawn.

  Usage:
      luajit tools/tests/test-nebula-textures.lua
------------------------------------------------------------------------------]]

local thisFile = debug.getinfo(1, "S").source:gsub("^@", "")
local repoRoot = thisFile:match("^(.*)[/\\]tools[/\\]tests[/\\][^/\\]+$") or "."
package.path = repoRoot .. "/tools/?.lua;" .. package.path

require("lib.headless-combat").setup({ repoRoot = repoRoot, quietWarn = true })
local HeadlessEnv = require("lib.headless_env")

--- A texture that is only known to be there or not.
---@class (exact) MockSkyTexture
---@field label string
---@field view fun(self: MockSkyTexture): string

--- The textures made, without keeping them.
---@type table<string, MockSkyTexture>
local alive = setmetatable({}, { __mode = "v" })
local made = 0

---@param label string
---@return MockSkyTexture
local function texture(label)
    made = made + 1
    ---@type MockSkyTexture
    local tex = {
        label = label .. made,
        view = function(self) return self.label end,
    }
    alive[tex.label] = tex
    return tex
end

local drawn, lost = 0, 0

---@class (exact) MockSkyGenOpts
---@field inputs { [1]: string, [2]: integer }[]

HeadlessEnv.setPreload("Shared.Generation.ColorLUT", function()
    return function() return texture("lut") end
end)
HeadlessEnv.setPreload("Shared.Generation.NebulaStats", function()
    return function() end
end)
HeadlessEnv.setGlobal("Vec4f",
    ---@param x number
    ---@param y number
    ---@param z number
    ---@param w number
    ---@return { x: number, y: number, z: number, w: number }
    function(x, y, z, w) return { x = x, y = y, z = z, w = w } end)
HeadlessEnv.setGlobal("TexFormat", { RG32F = 1, RGBA8 = 2, RGBA16F = 3 })
HeadlessEnv.setGlobal("Samplers", { LinearClamp = 1, Point = 2 })
HeadlessEnv.setGlobal("CubeFace", { Get = function() end })
HeadlessEnv.setGlobal("Tex2D", { Create = function() return texture("stats") end })
HeadlessEnv.setGlobal("Cache", {
    Shader = function()
        return { blockType = function() return function() return {} end end }
    end,
})
HeadlessEnv.setGlobal("TexGen", {
    ---@param opts MockSkyGenOpts
    ---@return { faceView: fun() }
    Cube = function(opts)
        -- (what a frame between two slices may do)
        collectgarbage()
        collectgarbage()
        drawn = drawn + 1
        for _, input in ipairs(opts.inputs) do
            if not alive[input[1]] then lost = lost + 1 end
        end
        return { faceView = function() end }
    end,
})
HeadlessEnv.setGlobal("Renderer", {
    readSync = function()
        return { rewind = function() end, readU8 = function() return 100 end }
    end,
})

local passed, failed = 0, 0
---@param label string
---@param ok boolean
local function check(label, ok)
    if ok then
        passed = passed + 1
    else
        failed = failed + 1
        print("FAIL  " .. label)
    end
end

-- 1. Held while drawn ---------------------------------------------------------
require("Shared.Generation.Nebula")(RNG.Create(7), 64)
check("the sky was drawn", drawn >= 3)
check(string.format("no texture is lost while the sky is drawn (%d were)", lost), lost == 0)

print(string.format("test-nebula-textures: %d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
