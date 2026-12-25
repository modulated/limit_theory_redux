--[[----------------------------------------------------------------------------
  test-action-bar-brackets: headless tests for the brackets round the action
  bar's slots (HudSlot) and what a gun's aim does to them (WeaponsPanel).

  Usage:
      luajit tools/tests/test-action-bar-brackets.lua
------------------------------------------------------------------------------]]

---@type string
local repoRoot = (function()
    local thisFile = debug.getinfo(1, "S").source:gsub("^@", "")
    return thisFile:match("^(.*)[/\\]tools[/\\]tests[/\\]test%-action%-bar%-brackets%.lua$") or "."
end)()

package.path = repoRoot .. "/tools/?.lua;" .. repoRoot .. "/script/?.lua;"
    .. repoRoot .. "/script/?/__init__.lua;" .. package.path

local HeadlessEnv = require("lib.headless_env")
require("lib.headless-combat").setup({ repoRoot = repoRoot, quietWarn = true })

HeadlessEnv.setPreload("UI.HmGui.Styles.EdgeStyle", function()
    return {
        color = setmetatable({}, { __index = function() return Color(1, 1, 1, 1) end }),
        alpha = function() return Color(1, 1, 1, 1) end,
    }
end)
HeadlessEnv.setPreload("UI.HmGui.Components.Hud.TooltipFrame", function() return {} end)
HeadlessEnv.setPreload("UI.HmGui.Views.Gameplay.ContextMenu", function() return {} end)
HeadlessEnv.setPreload("Render.Cache", function() return {} end)
HeadlessEnv.setPreload("Input.ControlsHelp", function() return {} end)
HeadlessEnv.setPreload("Input.ActionBindings.GeneralActions", function() return {} end)

rawset(_G, "TimeStamp", rawget(_G, "TimeStamp") or { Now = function() return { getElapsed = function() return 0 end } end })

local HudSlot = require("UI.HmGui.Components.Hud.HudSlot")
local WeaponsPanel = require("UI.HmGui.Views.Gameplay.WeaponsPanel")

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

---@param a number
---@param b number
---@return boolean
local function near(a, b) return math.abs(a - b) < 1e-6 end

print("1. The square of brackets")
do
    check(near(HudSlot.arm(19, 0), HudSlot.CORNER), "nothing left: only the corners")
    check(near(HudSlot.arm(19, 1), 19), "full: the arms meet and close the square")
    check(HudSlot.arm(19, 0.5) > HudSlot.arm(19, 0.4), "more left, longer arms")
    check(near(HudSlot.arm(19, 3), 19) and near(HudSlot.arm(19, -1), HudSlot.CORNER), "never past either end")
end

print("2. A gun taking aim")
do
    local onTarget = WeaponsPanel.aimSpread(0)
    local close, far = WeaponsPanel.aimSpread(math.rad(5)), WeaponsPanel.aimSpread(math.rad(40))
    check(onTarget < close and close < far, "the brackets close in as the gun comes round")
    check(near(WeaponsPanel.aimSpread(math.huge), WeaponsPanel.aimSpread(nil))
        and WeaponsPanel.aimSpread(nil) >= far, "no solution: all the way out")
    local half = (HudSlot.SIZE - HudSlot.FRAME_INSET) / 2
    check(half + WeaponsPanel.aimSpread(nil) <= HudSlot.SIZE / 2, "which is still inside the slot")
end

print("3. Moving smoothly, and the flash on target")
do
    ---@type number
    local now = 10
    local spread, lock = WeaponsPanel.settle(1, 4, "aiming", now)
    check(near(spread, 4) and near(lock, 0), "first drawn where it belongs")
    ---@type number, number
    local last, biggest = spread, 0
    for _ = 1, 60 do
        now = now + 1 / 60
        spread = WeaponsPanel.settle(1, -2, "aiming", now)
        biggest = math.max(biggest, math.abs(spread - last))
        last = spread
    end
    check(biggest < 1.5, "no jump when the goal does")
    check(math.abs(last + 2) < 0.01, "and it gets there")
    local from = now
    --- The flash after drawing the frames `first` to `final` from here.
    ---@param goal number
    ---@param state string
    ---@param first integer
    ---@param final integer
    ---@return number
    local function flashAfter(goal, state, first, final)
        for frame = first, final - 1 do WeaponsPanel.settle(1, goal, state, from + frame / 60) end
        local _, flash = WeaponsPanel.settle(1, goal, state, from + final / 60)
        return flash
    end
    check(near(flashAfter(-2, "ready", 1, 1), 1), "on target: it flashes")
    check(flashAfter(-2, "ready", 2, 91) < 0.01, "once")
    flashAfter(-2, "aiming", 92, 92)
    check(flashAfter(4, "out of range", 93, 93) < 0.01, "losing the target is no lock")
end

print(string.format("\ntest-action-bar-brackets: %d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
