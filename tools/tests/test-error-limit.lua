--[[----------------------------------------------------------------------------
  test-error-limit: a handler that fails now and then loses its frame; one that
  keeps failing ends the game (Application.goesOn). A part of the UI that
  fails is left out for a while, and the others are drawn (UICore/View).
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
    "Input.CursorManager", "UI.HmGui.UICore.ComponentFactory" }) do
    HeadlessEnv.setPreload(name, function() return {} end)
end
local reports = 0
HeadlessEnv.setPreload("Core.Util.ErrorHandler", function()
    ---@param e string
    ---@return string
    return function(e)
        reports = reports + 1
        return e
    end
end)
local Application = require("States.Application")

---@type number[]
local rare = {}
for i = 1, 20 do assert(Application.goesOn(rare, i * 40), "an error every 40 seconds is lived with") end
---@type number[]
local often = {}
local lived = 0
while Application.goesOn(often, lived / 60) do lived = lived + 1 end
assert(lived == 3, "one every frame is not: " .. lived)

-- The UI: one part fails, the rest is drawn, and it rests longer each time
local Survive = require("Core.Util.Survive")
rawset(_G, "UICore", {})
local unwound, time = 0, 0
rawset(_G, "Gui", { unwind = function() unwound = unwound + 1 end })
rawset(_G, "Profiler", { Depth = function() return 0 end, Unwind = function() end })
rawset(_G, "Engine", { getTime = function() return time end })
local View = require("UI.HmGui.UICore.View")
local drawn, tries = 0, 0
---@return UIComponent
local function broken()
    tries = tries + 1
    error("broken")
end
---@class (exact) PartMock : UIComponent
---@field __index? PartMock
---@type PartMock
local part = setmetatable({}, { __index = { render = function() drawn = drawn + 1 end } })
local contents = { broken, part }

assert(not pcall(View.renderContents, contents), "in a test the error is raised")
Survive.enabled, tries = true, 0
for i = 0, 100 do
    time = i / 10
    View.renderContents(contents)
end
assert(drawn == 101, "the other part is drawn every frame: " .. drawn)
-- At 0, 2 and 6 s (it rests 2, 4, then 8 s)
assert(tries == 3 and reports == 3 and unwound == 3, "tried again after a rest: " .. tries)
Survive.enabled = false
print("test-error-limit: passed")
