--[[----------------------------------------------------------------------------
  test-hull-wreck-ahead.lua: wrecks made ahead of the loss (HullWreck.prepare,
  work, of): made over several frames, once a hull, and never missing.

  Usage:
      luajit tools/tests/test-hull-wreck-ahead.lua
------------------------------------------------------------------------------]]

---@type string
local repoRoot = (function()
    local thisFile = debug.getinfo(1, "S").source:gsub("^@", "")
    local dir = thisFile:match("^(.*)[/\\]tools[/\\]tests[/\\]test%-hull%-wreck%-ahead%.lua$")
    return dir or "."
end)()

package.path = table.concat({
    repoRoot .. "/script/?.lua",
    repoRoot .. "/script/?/__init__.lua",
    repoRoot .. "/tools/?.lua",
    package.path,
}, ";")

local HeadlessEnv = require("lib.headless_env")
HeadlessEnv.setup({ repoRoot = repoRoot, quietWarn = true })
HeadlessEnv.setGlobal("TimeStamp", {
    Now = function() return { getElapsedMs = function() return 1 end } end,
})
HeadlessEnv.setPreload("Shared.Gen.Models.MeshBuilder", function()
    return { assemble = function() return { {} } end }
end)

local HullWreck = require("Shared.Gen.Models.HullWreck")
local MeshBuilder = require("Shared.Gen.Models.MeshBuilder")

local passed, failed = 0, 0
---@param cond boolean
---@param msg string
local function check(cond, msg)
    if cond then
        passed = passed + 1
    else
        failed = failed + 1
        print("  FAIL  " .. msg)
    end
end

-- Making one takes three steps, and gives a list of its own
local begun, finished = 0, 0
---@type fun()
local pause = coroutine.yield
---@param _parts MeshWithMaterial[]
---@param _seed GameSeed
---@return MeshWithMaterial[]
function HullWreck.build(_parts, _seed)
    begun = begun + 1
    for _ = 1, 2 do
        if coroutine.running() then pause() end
    end
    finished = finished + 1
    return {}
end

-- (a list of one part of its own, from the stub)
local hull = MeshBuilder.assemble({})
HullWreck.prepare(hull)
HullWreck.prepare(hull)
check(begun == 0, "preparing does no work by itself")
HullWreck.work(0.5)
check(begun == 1 and finished == 0, "one frame begins it")
HullWreck.work(0.5)
HullWreck.work(0.5)
HullWreck.work(0.5)
check(begun == 1 and finished == 1, "it is finished frames later, and made once")
HullWreck.prepare(hull)
HullWreck.work(0.5)
check(begun == 1, "a hull that has a wreck is not prepared again")

local first = HullWreck.of(hull, 1)
check(begun == 1, "the loss takes the wreck that is ready")
for _ = 1, 3 do HullWreck.work(0.5) end
check(finished == 2, "and the way it should have broken is made for the next")
check(HullWreck.of(hull, 1) ~= first and HullWreck.of(hull, 3) == first, "which then gets it")

-- Its doors moved: another list, the same hull
check(HullWreck.of({ hull[1] }, 3) == first, "a ship whose doors moved is the same hull")

print(string.format("test-hull-wreck-ahead: %d passed, %d failed", passed, failed))
if failed > 0 then os.exit(1) end
