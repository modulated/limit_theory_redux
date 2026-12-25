--[[----------------------------------------------------------------------------
  test-context-menu-keys: the right-click menu's keys. What each key does for
  each kind of thing in the overview, and that a menu takes only its own keys.

  Usage:
      luajit tools/tests/test-context-menu-keys.lua

  Exit status 1 on any assertion failure.
------------------------------------------------------------------------------]]

---@type string
local repoRoot = (function()
    local thisFile = debug.getinfo(1, "S").source:gsub("^@", "")
    local dir = thisFile:match("^(.*)[/\\]tools[/\\]tests[/\\]test%-context%-menu%-keys%.lua$")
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

local passed, failed = 0, 0

---@param cond boolean
---@param what string
local function check(cond, what)
    if cond then
        passed = passed + 1
    else
        failed = failed + 1
        io.stderr:write("FAIL: " .. what .. "\n")
    end
end

---@class (exact) StubBinding
---@field name string
---@field deviceBindings { keyboard: { key: string }[] }
---@field consumed boolean
---@field consume fun(self: StubBinding)

---@class (exact) StubAction
---@field label string
---@field enabled boolean|nil
---@field binding StubBinding|nil
---@field run fun()

---@class (exact) MenuUnderTest
---@field open fun(title: string, actions: StubAction[], opts: { x: number, y: number })
---@field close fun(): boolean
---@field isOpen fun(): boolean
---@field readKeys fun(): StubBinding|nil

---@class (exact) StubEntity
---@field isValid fun(): boolean

---@class (exact) Thing an overview entry, with the fields a case needs
---@field entity? StubEntity
---@field name? string
---@field kind? string
---@field category string
---@field faction? string
---@field dock? { key: string, faction: string }
---@field gate? { destination: nil }
---@field salvageCache? { id: integer }
---@field anomaly? { key: integer, analysed: boolean }
---@field signature? boolean
---@field estimate? { x: number }
---@field resourceZone? { kind: string, radius: number }
---@field harvestable? boolean
---@field running? boolean

---@class (exact) PanelUnderTest
---@field openMenu fun(entry: Thing, x: number, y: number)

---@class (exact) StubPlan
---@field anchors boolean|nil
---@field inReach fun(): boolean
---@field start fun()

---@class (exact) StubShip
---@field isValid fun(): boolean
---@field get fun(self: StubShip, component: string): StubComponent

---@class (exact) StubComponent
---@field isActive fun(): boolean
---@field getRigidBody fun(): StubBody

---@class (exact) StubBody
---@field getVelocity fun(): { x: number, y: number, z: number }
---@field setVelocity fun(self: StubBody, v: { x: number, y: number, z: number })

---@class (exact) PilotUnderTest
---@field playerShip StubShip|nil
---@field arrivalAction { kind: string }|nil
---@field notify fun(self: PilotUnderTest, text: string)|nil
---@field harvest fun(self: PilotUnderTest, entity: StubEntity, name: string, plan: StubPlan)|nil
---@field processArrivalAction fun(self: PilotUnderTest, dt: number)|nil

---@type table<string, StubBinding>
local actions = {}
for name, key in pairs({ Interact = "F", AutoPilotToggle = "N", TargetNearest = "Tab", OrbitTarget = "V",
                         SensorScan = "G", MessageLog = "L", CycleMapMode = "M", Jump = "J", Inventory = "I" }) do
    actions[name] = {
        name = name, deviceBindings = { keyboard = { { key = key } } }, consumed = false,
        ---@param self StubBinding
        consume = function(self) self.consumed = true end,
    }
end

---@type string|nil
local down = nil
HeadlessEnv.setGlobal("Input", {
    ---@param _ userdata
    ---@param key string
    ---@return boolean
    isPressed = function(_, key) return key == down end,
})
HeadlessEnv.setGlobal("Config", { game = {
    loot = { tractorRange = 4 }, sensors = { approach = { arrival = 0.5 } }, overview = {},
    moons = { anchorSpeed = 0.08 }, shipFlight = { maxSpeedGame = 1 },
} })

local color = setmetatable({}, { __index = function() return {} end })
---@generic T
---@param name string
---@param module T
local function stub(name, module) rawset(package.loaded, name, module) end
stub("Input.ActionBindings.GeneralActions", actions)
stub("Input.ControlsHelp", { keyOf = function() return "K" end })
stub("Input.UIMouse", {})
stub("UI.HmGui.Styles.EdgeStyle", { color = color, alpha = function() return {} end, type = {} })
stub("UI.HmGui.Components.Motion", {})
stub("UI.HmGui.Components.TextEntry", {})
stub("UI.HmGui.Components.LineIcon", { CATEGORY = {} })
stub("UI.HmGui.Components.Hud.HudLanes", {})
stub("UI.BountyBadge", {})
stub("Config.Gen.UniverseScaleConfig", { formatDistance = function() return "1 km" end })
stub("Modules.NPC.Polities", { PLAYER = "me" })
stub("Modules.Constructs.Components", {})
stub("Modules.Navigation.Systems.SystemOverview", { same = function(a, b) return a ~= nil and a == b end })
stub("Modules.Sensors.SignalTracker", { tracks = {}, shipKey = function() return "ship" end })
stub("Modules.Exploration.Managers.UnstableAnomalies", { inRange = function() return nil end })
stub("Modules.Exploration.Managers.ResourceZones", { KINDS = { gas = { enter = "Fly into the cloud" } } })
stub("Shared.Data.ExplorationData", { salvage = function() return { cacheScanRange = 2 } end })
---@type string[]
local did = {}
stub("UI.HmGui.Views.Gameplay.ShowInfo", {
    action = function()
        return { label = "Show info", binding = actions.Inventory, run = function() did[#did + 1] = "info" end }
    end,
})

-- The game: each thing asked of it is noted, each question answered no
local game = setmetatable({ currentSystemId = 1 }, {
    ---@param _ userdata
    ---@param method string
    ---@return nil|fun(_game: userdata, entry: Thing): ({ here: string, go: string, stop: string, running: boolean, inReach: fun(): boolean, halt: fun() }|nil)|fun(): string[]|fun(): nil|fun()
    __index = function(_, method)
        if method == "docked" or method == "lookingAt" or method == "playerShip" then return nil end
        if method == "harvestPlanFor" then
            ---@param _game userdata
            ---@param entry Thing
            ---@return { here: string, go: string, stop: string, running: boolean, inReach: fun(): boolean, halt: fun() }|nil
            return function(_game, entry)
                return entry.harvestable and { here = "Mine", go = "Approach and mine", stop = "Stop mining",
                    running = entry.running == true, inReach = function() return false end,
                    halt = function() did[#did + 1] = "halt" end } or nil
            end
        end
        if method == "deployableKinds" then return function() return {} end end
        if method:match("^is") or method == "insideZone" or method:match("InRange$") or method:match("Mount$") or method:match("^orbitRange")
            or method == "shipPosition" then
            return function() return nil end
        end
        return function() did[#did + 1] = method end
    end,
})
HeadlessEnv.setGlobal("Meridian", game)

-- By way of package.loaded: the stubs here stand in for the game's own types
require("UI.HmGui.Views.Gameplay.OverviewPanel")
local VIEWS = "UI.HmGui.Views.Gameplay."
---@type MenuUnderTest
local ContextMenu = package.loaded[VIEWS .. "ContextMenu"]
---@type PanelUnderTest
local OverviewPanel = package.loaded[VIEWS .. "OverviewPanel"]

local alive = true
---@param fields Thing
---@return Thing
local function thing(fields)
    fields.entity = { isValid = function() return alive end }
    fields.name, fields.kind = fields.name or "Thing", fields.kind or "Other"
    return fields
end

--- Open the menu on `entry`, press `key`: what the game was asked to do.
---@param entry Thing
---@param key string
---@return string
local function press(entry, key)
    did, down = {}, nil
    ContextMenu.close()
    OverviewPanel.openMenu(entry, 0, 0)
    down = key
    ContextMenu.readKeys()
    down = nil
    return table.concat(did, " ")
end

---@param label string
---@param entry Thing
---@param expected table<string, string>
local function expect(label, entry, expected)
    for key, what in pairs(expected) do
        local got = press(entry, key)
        check(got == what, string.format("%s, %s: %s (got '%s')", label, key, what == "" and "nothing" or what, got))
    end
end

expect("station", thing({ category = "station", dock = { key = "a", faction = "them" } }),
    { F = "dockAt", N = "approach", L = "lookAt", M = "showOnMap", I = "info", J = "", X = "" })
expect("gate", thing({ category = "gate", gate = { destination = nil } }), { F = "jumpVia", N = "approach", J = "", M = "showOnMap" })
expect("planet", thing({ category = "planet", kind = "Planet" }), { F = "approach", N = "", M = "showOnMap" })
expect("ship", thing({ category = "ship", faction = "them" }),
    { F = "approach", Tab = "lockTarget", V = "orbitAtOptimal", J = "" })
expect("rock", thing({ category = "asteroid" }), { F = "approach", Tab = "targetRock" })
expect("rock it can mine", thing({ category = "asteroid", harvestable = true }),
    { F = "harvest", N = "approach", Tab = "targetRock" })
expect("rock being mined", thing({ category = "asteroid", harvestable = true, running = true }), { F = "halt" })
expect("gas cloud, no tool", thing({ category = "resource", resourceZone = { kind = "gas", radius = 2 } }), { F = "approach" })
expect("cache", thing({ category = "salvage", salvageCache = { id = 1 } }), { F = "approach", N = "approach" })
expect("anomaly", thing({ category = "anomaly", anomaly = { key = 1, analysed = true } }), { F = "approach" })
expect("last sighting", thing({ category = "ship", signature = true, estimate = { x = 1 } }), { F = "approachPoint" })

-- The key is the menu's: consumed, and the menu gone
local station = thing({ category = "station", dock = { key = "a", faction = "them" } })
actions.Interact.consumed = false
OverviewPanel.openMenu(station, 0, 0)
down = "F"
check(ContextMenu.readKeys() == actions.Interact, "the key taken is returned")
check(actions.Interact.consumed, "and used up for the frame")
check(not ContextMenu.isOpen(), "the menu closes")
check(ContextMenu.readKeys() == nil, "with no menu, no key is taken")

-- A key it has no row for stays the game's
OverviewPanel.openMenu(station, 0, 0)
actions.Jump.consumed, down = false, "J"
check(ContextMenu.readKeys() == nil and not actions.Jump.consumed and ContextMenu.isOpen(), "other keys are left alone")

-- A row that can't be used now, and a thing that is gone
did, down = {}, "N"
ContextMenu.open("x", { { label = "No", enabled = false, binding = actions.AutoPilotToggle, run = function() did[1] = "ran" end } }, { x = 0, y = 0 })
check(ContextMenu.readKeys() == nil and #did == 0, "a disabled row's key does nothing")
OverviewPanel.openMenu(station, 0, 0)
alive, down = false, "F"
check(ContextMenu.readKeys() == nil, "nor does any once the thing is gone")

-- Approach and harvest (OverviewAndAutopilot): the tool starts on getting there
---@type PilotUnderTest
local pilot = {}
local flying, warping, speed, near = false, false, 0, false
---@type StubShip
local ship = {
    isValid = function() return true end,
    get = function()
        return {
            isActive = function() return warping end,
            getRigidBody = function()
                return {
                    getVelocity = function() return { x = speed, y = 0, z = 0 } end,
                    ---@param v { x: number, y: number, z: number }
                    setVelocity = function(_, v) speed = v.x end,
                }
            end,
        }
    end,
}
HeadlessEnv.setGlobal("Vec3f",
    ---@param x number
    ---@param y number
    ---@param z number
    ---@return { x: number, y: number, z: number }
    function(x, y, z) return { x = x, y = y, z = z } end
)
stub("deps", {
    PhysicsComponents = { RigidBody = "body" }, ConstructComponents = { TravelDrive = "drive" },
    AutoPilotSystem = {
        engageEntity = function() flying = true end,
        isActive = function() return flying end,
        disengage = function() flying = false end,
    },
    ShipFlightSystem = { getSpeed = function() return speed end },
    SystemOverview = { same = function(a, b) return a == b end },
})
HeadlessEnv.setPreload("Modules.Exploration.Managers.AsteroidFields", function()
    return { reached = function() return false end }
end)
require("States.App.Meridian.OverviewAndAutopilot")
---@type fun(class: PilotUnderTest, deps: { AutoPilotSystem: { isActive: fun(): boolean } })
local attach = package.loaded["States.App.Meridian.OverviewAndAutopilot"]
attach(pilot, package.loaded["deps"])
pilot.playerShip = ship
local started = 0
---@type string[]
local notes = {}
---@param text string
function pilot:notify(text) notes[#notes + 1] = text end
local rock = { isValid = function() return true end }
---@param anchors boolean|nil
local function go(anchors)
    flying, warping, speed, near, started, notes = false, false, 0, false, 0, {}
    pilot:harvest(rock, "Rock", { anchors = anchors, inReach = function() return near end,
        start = function() started = started + 1 end })
end

go()
check(flying and started == 0, "out of reach: the ship flies there first")
pilot:processArrivalAction(0.1)
check(started == 0 and pilot.arrivalAction ~= nil, "not before it is in reach")
near, warping = true, true
pilot:processArrivalAction(0.1)
check(started == 0, "nor in warp")
warping = false
pilot:processArrivalAction(0.1)
pilot:processArrivalAction(0.1)
check(started == 1 and pilot.arrivalAction == nil, "in reach, it starts, once")

go()
flying = false
pilot:processArrivalAction(0.1)
check(started == 0 and pilot.arrivalAction == nil and #notes == 2, "stopped on the way: it says so, and lets it go")

go(true)
near, speed = true, 1
pilot:processArrivalAction(0.1)
check(started == 0, "a lance waits for the ship to arrive")
flying = false
for _ = 1, 60 do pilot:processArrivalAction(0.1) end
check(started == 1 and speed < 0.08, "then for it to come to rest")

near, started = true, 0
pilot:harvest(rock, "Rock", { inReach = function() return true end, start = function() started = 1 end })
check(started == 1, "already in reach: at once")

print(string.format("test-context-menu-keys: %d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
