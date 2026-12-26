--[[----------------------------------------------------------------------------
  test-station-space: by a station, ships run into the station and nothing
  else (Modules.Physics.StationSpace).
----------------------------------------------------------------------------]]

---@type string
local repoRoot = (function()
    local thisFile = debug.getinfo(1, "S").source:gsub("^@", "")
    return thisFile:match("^(.*)[/\\]tools[/\\]tests[/\\]test%-station%-space%.lua$") or "."
end)()

package.path = table.concat({
    repoRoot .. "/tools/?.lua",
    repoRoot .. "/script/?.lua",
    repoRoot .. "/script/?/__init__.lua",
    package.path,
}, ";")

local HeadlessCombat = require("lib.headless-combat")
local env = HeadlessCombat.setup({ repoRoot = repoRoot, quietWarn = true })
local StationSpace = require("Modules.Physics.StationSpace")

local passed, failed = 0, 0
---@param cond boolean
---@param msg string
local function check(cond, msg)
    if cond then
        passed = passed + 1
        print("  PASS  " .. msg)
    else
        failed = failed + 1
        io.stderr:write("  FAIL  " .. msg .. "\n")
    end
end

---@class (exact) StationSpaceMockBody : RigidBody
---@field __index? StationSpaceMockBody
---@field pos Position
---@field mask integer
local BodyMT = {}
BodyMT.__index = BodyMT
---@return Position
function BodyMT:getPos() return self.pos end
---@return number
function BodyMT:getBoundingRadius() return 0.5 end
---@param mask integer
function BodyMT:setCollisionMask(mask) self.mask = mask end

---@param x number
---@return StationSpaceMockBody
local function bodyAt(x)
    return setmetatable({ pos = Position(x, 0, 0), mask = StationSpace.EVERYTHING }, BodyMT)
end

local player, near, far = bodyAt(100), bodyAt(2), bodyAt(100.4)
local ship = {
    isValid = function() return true end,
    get = function() return { getRigidBody = function() return player end } end,
}
local valid = { isValid = function() return true end }
local game = env.makeMockGame({ seed = 1, currentSystemId = 1 })
rawset(game, "playerShip", ship)
rawset(game, "npcs", {
    places = { docks = { { position = Position(0, 0, 0), radius = 1 } } },
    records = { { entity = valid, body = near }, { entity = valid, body = far } },
})

StationSpace.reset()
StationSpace.update(game, 1)
check(player.mask == StationSpace.EVERYTHING, "out in space the player's ship meets everything")
check(near.mask == 0 and far.mask == StationSpace.EVERYTHING, "another ship by the station meets nothing")
player.pos = Position(3, 0, 0)
StationSpace.update(game, 1)
check(player.mask == StationSpace.STRUCTURE, "by the station the player's ship meets structures only")
player.pos = Position(100, 0, 0)
StationSpace.update(game, 1)
check(player.mask == StationSpace.STRUCTURE, "away again, not while it overlaps another ship")
far.pos = Position(200, 0, 0)
near.pos = Position(50, 0, 0)
StationSpace.update(game, 1)
check(player.mask == StationSpace.EVERYTHING and near.mask == StationSpace.EVERYTHING, "then everything again")

print(string.format("Station space: %d passed, %d failed", passed, failed))
if failed > 0 then os.exit(1) end
