--[[----------------------------------------------------------------------------
  test-station-scene: which view of its inside a station has (always the same
  one, of its own kind, and all of them in use), and the size the view is
  drawn at as the frame rate falls.

  Usage:
      luajit tools/tests/test-station-scene.lua

  Exit status 1 on any assertion failure.
------------------------------------------------------------------------------]]

package.path = table.concat({ "script/?.lua", "script/?/__init__.lua", "tools/?.lua", package.path }, ";")

local HeadlessEnv = require("lib.headless_env")
HeadlessEnv.setup({ repoRoot = ".", quietWarn = true })
HeadlessEnv.setPreload("Render.Cache", function() return {} end)
HeadlessEnv.setPreload("Render.Pipelines", function() return {} end)

local StationScene = require("UI.StationScene")

local failures = 0
---@param ok boolean
---@param what string
local function check(ok, what)
    if ok then return end
    failures = failures + 1
    print("FAIL " .. what)
end

-- Every kind's scenes are all in use, by its own stations only
for kind, scenes in pairs(StationScene.KINDS) do
    ---@type table<string, integer>
    local seen = {}
    for i = 1, 300 do
        local key = string.format("system:%d/station:%d", 7000 + i * 13, i % 9)
        local scene = StationScene.pick(kind, key)
        seen[scene] = (seen[scene] or 0) + 1
        check(scene == StationScene.pick(kind, key), kind .. ": the same station, the same view")
    end
    ---@type integer
    local used = 0
    for _, scene in ipairs(scenes) do
        used = used + (seen[scene] or 0)
        check((seen[scene] or 0) > 50, string.format("%s: %s is seen (%d of 300)", kind, scene, seen[scene] or 0))
        local file = io.open("res/shader/fragment/station/" .. scene .. ".glsl")
        check(file ~= nil, scene .. " has its shader")
        if file then file:close() end
    end
    check(used == 300, kind .. ": only its own views")
end

-- A kind with no views of its own (or none known) has an outpost's
for _, kind in ipairs({ "miningOutpost", "" }) do
    check(StationScene.pick(kind, "a") == StationScene.pick("outpost", "a"), "an outpost's view for '" .. kind .. "'")
end
check(StationScene.pick(nil, "a") == StationScene.pick("outpost", "a"), "an outpost's view for none")

-- The size: kept while frames are quick, a step down when slow, to a still
check(StationScene.settle(4, 1 / 60, 5) == 4, "quick frames keep the size")
check(StationScene.settle(4, 1 / 15, 5) == 3, "slow frames take a step off")
check(StationScene.settle(1, 1 / 15, 5) == 0, "slow at the smallest: a still picture")
check(StationScene.settle(0, 1 / 15, 5) == 0, "a still picture stays one")
check(StationScene.settle(5, 1 / 60, 3) == 3, "never over the setting's largest")

if failures > 0 then
    print(string.format("%d failed", failures))
    os.exit(1)
end
print("station scenes: ok")
