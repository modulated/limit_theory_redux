--[[----------------------------------------------------------------------------
  test-label-slots: headless tests for the text beside the view's markers
  (UI/LabelSlots), and for the ships the rift hides (NpcWarp.lostInRift).

  Usage:
      luajit tools/tests/test-label-slots.lua
------------------------------------------------------------------------------]]

---@type string
local repoRoot = (function()
    local thisFile = debug.getinfo(1, "S").source:gsub("^@", "")
    return thisFile:match("^(.*)[/\\]tools[/\\]tests[/\\]test%-label%-slots%.lua$") or "."
end)()

package.path = repoRoot .. "/tools/?.lua;" .. repoRoot .. "/script/?.lua;"
    .. repoRoot .. "/script/?/__init__.lua;" .. package.path

require("lib.headless-combat").setup({ repoRoot = repoRoot, quietWarn = true })

local LabelSlots = require("UI.LabelSlots")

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

local DT = 1 / 60
local OFFSETS = { 0, -18, 18 }

---@param px number
---@param py number
---@return LabelSpot
local function spotAt(px, py)
    return { px = px, py = py, width = 100, height = 20, lift = 10, clearance = 15, scale = 1,
        screenW = 1000, screenH = 800, force = false }
end

--- Draw one label for some frames; the blocker is what is in its way.
---@param slots LabelSlots
---@param frames integer
---@param spot LabelSpot
---@param blocker number[]|nil
---@param wanted boolean|nil
---@return number|nil x, number y, number alpha, number biggest the furthest it moved in one frame
local function run(slots, frames, spot, blocker, wanted)
    ---@type number|nil, number, number
    local x, y, alpha = nil, 0, 0
    ---@type number|nil
    local lastY = nil
    ---@type number
    local biggest = 0
    for _ = 1, frames do
        slots:begin(DT)
        ---@type number[][]
        local occupied = {}
        if blocker then occupied[1] = blocker end
        x, y, alpha = slots:place("a", spot, occupied, wanted ~= false)
        if x and lastY then biggest = math.max(biggest, math.abs(y - lastY)) end
        lastY = x and y or nil
    end
    return x, y, alpha, biggest
end

print("1. A label keeps its place")
do
    local slots = LabelSlots.new(OFFSETS)
    local spot = spotAt(300, 400)
    local x, y, alpha = run(slots, 1, spot)
    check(x == 315 and y == 400 and alpha < 0.5, "it starts beside its icon, faint")
    local _
    _, _, alpha = run(slots, 20, spot)
    check(alpha == 1, "and fades in")

    local inTheWay = { 300, 395, 450, 405 }
    _, y = run(slots, 10, spot, inTheWay)
    check(y == 400, "something passing in front does not move it")
    run(slots, 5, spot)
    local biggest
    _, y, alpha, biggest = run(slots, 90, spot, inTheWay)
    check(math.abs(y - 382) < 0.5, "something staying there does")
    check(biggest < 5, string.format("it slides (%.1f pixels a frame at most)", biggest))
    check(alpha == 1, "showing all the while")

    _, y = run(slots, 30, spot)
    check(math.abs(y - 382) < 0.5, "it does not hurry back")
    _, y = run(slots, 90, spot)
    check(math.abs(y - 400) < 0.5, "but does once its place has been free a while")
end

print("2. It keeps up with its icon")
do
    local slots = LabelSlots.new(OFFSETS)
    run(slots, 30, spotAt(100, 100))
    local x, y = run(slots, 1, spotAt(600, 700))
    check(x == 615 and y == 700, "however fast that goes")
end

print("3. The side it is on")
do
    local slots = LabelSlots.new(OFFSETS)
    run(slots, 30, spotAt(870, 400))
    local x = run(slots, 60, spotAt(880, 400))
    check(x ~= nil and math.abs(x - 765) < 0.5, "left of the icon by the right edge")
    x = run(slots, 60, spotAt(870, 400))
    check(x ~= nil and x < 870, "it does not flip back on the edge of it")
    x = run(slots, 60, spotAt(700, 400))
    check(x ~= nil and math.abs(x - 715) < 0.5, "but does with room to spare")
end

print("4. No room, or not wanted")
do
    local slots = LabelSlots.new(OFFSETS)
    local spot = spotAt(300, 400)
    local wall = { 300, 300, 450, 500 }
    run(slots, 30, spot)
    local x = run(slots, 60, spot, wall)
    check(x == nil, "with no room it goes")
    x = run(slots, 5, spot)
    check(x == nil, "it waits for room to stay")
    x = run(slots, 30, spot)
    check(x ~= nil, "and comes back")
    local _, _, alpha = run(slots, 3, spot, nil, false)
    check(alpha > 0 and alpha < 1, "no longer wanted, it fades")
    spot.force = true
    x = run(slots, 60, spot, wall)
    check(x ~= nil, "a threat's shows with no room")
end

print("5. The rift hides a ship at warp")
do
    local NpcWarp = require("Modules.NPC.Managers.NpcWarp")
    local Factions = require("Modules.NPC.Factions")
    ---@param at string its drive's phase
    ---@param more? { faction: string|nil, isGuard: boolean|nil, charge: NpcRecord|nil, wake: boolean|nil }
    ---@return NpcRecord
    local function ship(at, more)
        ---@class (exact) WarpRecordMock : NpcRecord
        ---@field __index? WarpRecordMock
        local WarpRecordMock = {}
        WarpRecordMock.__index = WarpRecordMock
        ---@class (exact) WarpPilotMock : PilotComponent
        ---@field __index? WarpPilotMock
        local WarpPilotMock = {}
        WarpPilotMock.__index = WarpPilotMock
        ---@class (exact) WarpFsmMock : StateMachine
        ---@field __index? WarpFsmMock
        local WarpFsmMock = {}
        WarpFsmMock.__index = WarpFsmMock
        ---@param phase string
        ---@return boolean
        function WarpFsmMock:is(phase) return phase == at end
        local extra = more or {}
        return setmetatable({
            faction = extra.faction or "trader", isGuard = extra.isGuard, charge = extra.charge, wake = extra.wake,
            pilot = setmetatable({ warp = { fsm = setmetatable({}, WarpFsmMock), charge = 0, mult = 1, scan = 0 } }, WarpPilotMock),
        }, WarpRecordMock)
    end
    check(NpcWarp.lostInRift(ship("active")), "at warp")
    check(not NpcWarp.lostInRift(ship("charging")), "not while its drive charges")
    check(not NpcWarp.lostInRift(ship("idle")), "nor in ordinary flight")
    check(NpcWarp.lostInRift(ship("idle", { isGuard = true, charge = ship("active") })), "a guard in its charge's wake too")
    check(not NpcWarp.lostInRift(ship("active", { faction = Factions.Player })), "never the player's own")
    check(not NpcWarp.lostInRift(ship("active", { wake = true })), "nor one whose wake is followed")
end

print(string.format("\n%d passed, %d failed", passed, failed))
if failed > 0 then os.exit(1) end
