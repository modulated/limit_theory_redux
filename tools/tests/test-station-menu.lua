--[[----------------------------------------------------------------------------
  test-station-menu: the docked screen's front page and its log: every place
  has an icon and a group, an icon's movement plays once and comes to rest, and
  the log's messages keep whole in their columns.

  Usage:
      luajit tools/tests/test-station-menu.lua

  Exit status 1 on any assertion failure.
------------------------------------------------------------------------------]]

package.path = table.concat({ "script/?.lua", "script/?/__init__.lua", "tools/?.lua", package.path }, ";")

local HeadlessEnv = require("lib.headless_env")
HeadlessEnv.setup({ repoRoot = ".", quietWarn = true })
HeadlessEnv.setPreload("Render.Cache", function() return {} end)
local clock = 10
HeadlessEnv.setPreload("UI.HmGui.Components.Motion", function() return { now = function() return clock end } end)

local StationIcon = require("UI.HmGui.Views.Gameplay.StationTabs.StationIcon")
local Sheet = require("UI.HmGui.Views.Gameplay.StationTabs.StationIconSheet")
local Copy = require("Shared.Copy")

local passed, failed = 0, 0
---@param ok boolean
---@param what string
local function check(ok, what)
    if ok then
        passed = passed + 1
    else
        failed = failed + 1
        print("FAIL " .. what)
    end
end

-- Every tab can be gone to from the front page, once, with an icon
local file = assert(io.open("script/UI/HmGui/Views/Gameplay/StationTabs/Front.lua"))
local source = file:read("*a")
file:close()
---@type string
local groups = assert(source:match("local GROUPS = (%b{})"))
---@type string
local notes = assert(source:match("local NOTES = (%b{})"))
for tab in pairs(Copy.STATION_TABS) do
    if tab ~= "front" then
        check(StationIcon.has(tab), tab .. " has an icon")
        local times = select(2, groups:gsub('"' .. tab .. '"', ""))
        check(times == 1, tab .. " is in one group")
        check(notes:find("\n    " .. tab .. " = function", 1, true) ~= nil, tab .. " has a line about it")
    end
end
---@type table<integer, string>
local taken = {}
for tab, row in pairs(Sheet.rows) do
    check(row >= 0 and row < Sheet.count and not taken[row], tab .. " has a row of its own")
    taken[row] = tab
end

-- An icon: at rest, once through when pointed at, and at rest again
check(StationIcon.frame("a", false) == 0, "at rest until it is pointed at")
check(StationIcon.frame("a", true) == 0, "it starts from rest")
clock = clock + StationIcon.SECONDS / 2 + 1e-6
check(StationIcon.frame("a", true) == Sheet.frames / 2, "half way through")
check(StationIcon.frame("b", false) == 0, "and no other moves")
clock = clock + StationIcon.SECONDS / 4
check(StationIcon.frame("a", false) == Sheet.frames * 3 / 4, "it runs on when the cursor goes")
clock = clock + StationIcon.SECONDS
check(StationIcon.frame("a", true) == 0, "it comes to rest")
clock = clock + 0.1
check(StationIcon.frame("a", true) == 0, "and stays there while pointed at") -- (`on` was seen going off and on)
StationIcon.frame("a", false)
StationIcon.frame("a", true)
clock = clock + StationIcon.SECONDS / 2 + 1e-6
check(StationIcon.frame("a", true) > 0, "pointed at again, it plays again")

-- The log
HeadlessEnv.setPreload("UI.HmGui.Styles.EdgeStyle", function() return { color = {}, type = {} } end)
HeadlessEnv.setPreload("UI.HmGui.Components.Hud.RichText", function() return {} end)
HeadlessEnv.setPreload("Shared.Audio.Sfx", function() return {} end)
HeadlessEnv.setPreload("UI.HmGui.Views.Gameplay.StationFrame.State", function()
    return { C = {}, F = {}, EC = {}, px = function() end, state = { logOpen = false } }
end)
HeadlessEnv.setPreload("UI.HmGui.Views.Gameplay.StationFrame.Format", function() return {} end)
HeadlessEnv.setPreload("UI.HmGui.Views.Gameplay.StationFrame.Controls", function() return {} end)
local LogBar = require("UI.HmGui.Views.Gameplay.StationFrame.LogBar")
local State = require("UI.HmGui.Views.Gameplay.StationFrame.State")

---@param heights integer[]
---@return string "column of each message that shows"
local function flow(heights)
    ---@type string[]
    local out = {}
    for i, place in ipairs(LogBar.flow(heights, 4, 2)) do
        check(place.entry == i, "in their order")
        out[i] = tostring(place.column)
    end
    return table.concat(out)
end
check(flow({ 1, 1, 1, 1, 1, 1, 1, 1, 1 }) == "11112222", "single lines fill both columns")
check(flow({ 1, 1, 1, 2, 1 }) == "11122", "a long one goes to the next column whole")
check(flow({ 9, 1 }) == "12", "one longer than a column has it to itself")
check(flow({}) == "", "none")
local closed = LogBar.height()
State.state.logOpen = true
check(LogBar.height() > closed and closed > 0, "open, it takes more of the page")

print(string.format("test-station-menu: %d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
