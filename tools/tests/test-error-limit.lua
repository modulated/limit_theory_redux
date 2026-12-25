--[[----------------------------------------------------------------------------
  test-error-limit: a handler that fails now and then loses its frame; one that
  keeps failing ends the game (Application.goesOn).
----------------------------------------------------------------------------]]

---@type string
local repoRoot = (function()
    local thisFile = debug.getinfo(1, "S").source:gsub("^@", "")
    return thisFile:match("^(.*)[/\\]tools[/\\]tests[/\\]test%-error%-limit%.lua$") or "."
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
for _, name in ipairs({ "Input.ActionBindings.AppActions", "Render.ShaderHotReload", "Shared.Tools.ShaderErrorOverlay",
    "Shared.Tools.RenderInfoOverlay", "Shared.Tools.HitchRecorder", "Input.ActionBindings.GeneralActions",
    "Input.CursorManager", "Core.Util.ErrorHandler" }) do
    HeadlessEnv.setPreload(name, function() return {} end)
end
local Application = require("States.Application")

---@type number[]
local rare = {}
for i = 1, 20 do assert(Application.goesOn(rare, i * 40), "an error every 40 seconds is lived with") end
---@type number[]
local often = {}
local lived = 0
while Application.goesOn(often, lived / 60) do lived = lived + 1 end
assert(lived == 3, "one every frame is not: " .. lived)
print("test-error-limit: passed")
