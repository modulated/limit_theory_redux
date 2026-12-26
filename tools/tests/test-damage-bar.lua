--[[----------------------------------------------------------------------------
  test-damage-bar: headless tests for the bars of the target cards: the piece
  a hit takes stays, then drains (DamageBar), and how the cards wrap
  (TargetsPanel.rowsOf).

  Usage:
      luajit tools/tests/test-damage-bar.lua
------------------------------------------------------------------------------]]

---@type string
local repoRoot = (function()
    local thisFile = debug.getinfo(1, "S").source:gsub("^@", "")
    return thisFile:match("^(.*)[/\\]tools[/\\]tests[/\\]test%-damage%-bar%.lua$") or "."
end)()

package.path = repoRoot .. "/tools/?.lua;" .. repoRoot .. "/script/?.lua;"
    .. repoRoot .. "/script/?/__init__.lua;" .. package.path

local HeadlessEnv = require("lib.headless_env")
require("lib.headless-combat").setup({ repoRoot = repoRoot, quietWarn = true })

HeadlessEnv.setPreload("UI.HmGui.Styles.EdgeStyle", function()
    return {
        color = setmetatable({}, { __index = function() return Color(1, 1, 1, 1) end }),
        alpha = function() return Color(1, 1, 1, 1) end,
        type = { mono = 12, title = 14 },
    }
end)
for _, name in ipairs({ "Input.UIMouse", "Input.ActionBindings.GeneralActions", "UI.HmGui.Views.Gameplay.ContextMenu",
    "Modules.Navigation.Systems.SystemOverview", "UI.HmGui.Components.Hud.HudLanes", "UI.HmGui.Components.Hud.HudSlot",
    "UI.HmGui.Views.Gameplay.WeaponsPanel", "Modules.Exploration.Managers.ResourceZones", "UI.PoiIcons", "Render.Cache",
    "Modules.NPC.Managers.NpcWarp" }) do
    HeadlessEnv.setPreload(name, function() return {} end)
end
rawset(_G, "TimeStamp", rawget(_G, "TimeStamp") or { Now = function() return { getElapsed = function() return 0 end } end })

local DamageBar = require("UI.HmGui.Components.Hud.DamageBar")
local TargetsPanel = require("UI.HmGui.Views.Gameplay.TargetsPanel")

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

--- Step a bar at 60 frames a second, holding `value`.
---@param bar DamageBarState
---@param value number
---@param seconds number
local function hold(bar, value, seconds)
    local from = bar.seen
    for i = 1, math.floor(seconds * 60 + 0.5) do DamageBar.step(bar, value, from + i / 60) end
end

print("1. A hit")
do
    local bar = DamageBar.new(1, 10)
    hold(bar, 1, 0.5)
    check(bar.tail == 1 and DamageBar.jolt(bar) == 0, "nothing lost, nothing shown")
    hold(bar, 0.95, 1 / 60)
    check(bar.value == 0.95 and bar.tail == 1, "the bar is right at once, the lost piece stays on it")
    check(DamageBar.jolt(bar) > 0 and DamageBar.swell(bar, 11) == 0 and DamageBar.shake(bar) == 0, "a light hit does not shake it")
    hold(bar, 0.95, 0.4)
    check(bar.tail == 1, "it holds for a moment")
    hold(bar, 0.95, 0.15)
    check(bar.tail < 1 and bar.tail > 0.95, "then drains")
    hold(bar, 0.95, 1)
    check(bar.tail == 0.95, "down to what is left")
end

print("2. Shots close together")
do
    local bar = DamageBar.new(1, 0)
    for i = 1, 3 do hold(bar, 1 - i * 0.05, 0.3) end
    check(bar.tail == 1 and math.abs(bar.value - 0.85) < 1e-9, "add up to one piece")
    for i = 4, 8 do hold(bar, 1 - i * 0.05, 0.3) end
    check(bar.tail < 1, "but it does not wait for ever for a fast gun")
    check(bar.tail > bar.value, "and there is still a piece to see")
end

print("3. A beam, a little every frame")
do
    local bar = DamageBar.new(1, 0)
    for i = 1, 120 do hold(bar, 1 - i * 0.002, 1 / 60) end
    check(DamageBar.jolt(bar) == 0, "never knocks the brackets")
    check(bar.tail - bar.value < 0.05, "and leaves no growing piece behind")
end

print("4. A heavy hit")
do
    local bar = DamageBar.new(1, 0)
    hold(bar, 0.6, 1 / 60)
    check(DamageBar.swell(bar, 11) > 0, "the piece swells")
    hold(bar, 0.6, 0.05)
    check(DamageBar.shake(bar) ~= 0, "the bar shakes")
    hold(bar, 0.6, 0.5)
    check(DamageBar.swell(bar, 11) == 0 and DamageBar.shake(bar) == 0, "and settles")
end

print("5. Run out")
do
    local bar = DamageBar.new(0.2, 0)
    hold(bar, 0, 1 / 60)
    check(DamageBar.flicker(bar) > 0, "it flickers out")
    hold(bar, 0, 1.2)
    check(DamageBar.flicker(bar) == 0, "and stays dark")
    hold(bar, 0.3, 1 / 60)
    check(bar.value == 0.3 and bar.tail == 0.3, "recharging is no hit")
end

print("6. Out of sight")
do
    local bar = DamageBar.new(1, 0)
    DamageBar.step(bar, 0.3, 20)
    check(bar.tail == 0.3 and DamageBar.jolt(bar) == 0 and DamageBar.shake(bar) == 0, "what it lost meanwhile is not shown as a hit")
end

print("7. The cards in rows")
do
    local eight = { 216, 312, 216, 216, 216, 216, 216, 216 }
    local rows = TargetsPanel.rowsOf(eight, 1280)
    local total = 0
    for _, n in ipairs(rows) do total = total + n end
    check(#rows == 2 and total == 8, "eight targets take two rows at 1080p, none left out")
    check(#TargetsPanel.rowsOf({ 312, 216 }, 1280) == 1, "two take one")
    check(#TargetsPanel.rowsOf({ 312, 216 }, 100) == 2, "a narrow screen: one to a row")
end

print(string.format("\ntest-damage-bar: %d passed, %d failed", passed, failed))
if failed > 0 then os.exit(1) end
