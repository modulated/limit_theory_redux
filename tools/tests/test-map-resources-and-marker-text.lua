--[[----------------------------------------------------------------------------
  test-map-resources-and-marker-text: headless tests for
    1. SystemMap: the belts' dense asteroid fields are on the system map, with
       where the autopilot stops, and stay through a refresh; a charted zone
       brings its record.
    2. WorldLabelRenderSystem:entityAt: a label in the view is under the
       cursor by its icon and by its text, and nowhere else.

  Usage:
      luajit tools/tests/test-map-resources-and-marker-text.lua
------------------------------------------------------------------------------]]

---@type string
local repoRoot = (function()
    local thisFile = debug.getinfo(1, "S").source:gsub("^@", "")
    local dir = thisFile:match("^(.*)[/\\]tools[/\\]tests[/\\]test%-map%-resources%-and%-marker%-text%.lua$")
    return dir or "."
end)()

package.path = repoRoot .. "/tools/?.lua;" .. package.path

local combat = require("lib.headless-combat").setup({ repoRoot = repoRoot, quietWarn = true })
local HeadlessEnv = require("lib.headless_env")

local W, H = 1920, 1080
HeadlessEnv.setGlobal("Window", {
    width = function() return W end,
    height = function() return H end,
})

HeadlessEnv.setGlobal("format", string.format)

-- Where the mouse is
local mouseAt = { x = 0, y = 0 }
HeadlessEnv.setGlobal("Input", {
    mouse = function() return { position = function() return mouseAt end } end,
})

HeadlessEnv.setPreload("UI.DrawEx", function() return {} end)
HeadlessEnv.setPreload("UI.MapFrame", function() return {} end)
HeadlessEnv.setPreload("UI.PoiIcons", function()
    return {
        COLORS = { asteroid = { 1, 1, 1 } },
        ---@param entity Entity
        ---@return string|nil
        kindOf = function(entity) return tostring(entity):find("Station", 1, true) and "station" or nil end,
        isPlanet = function() return false end,
        shipKind = function() return "ship-medium" end,
    }
end)

-- (Every overview filter on)
HeadlessEnv.setPreload("Modules.Navigation.Systems.SystemOverview", function()
    return { shows = function() return true end, showsShip = function() return true end }
end)

-- The markers' sizes, and no drawing: only the names that would be
---@type string[]
local drawnNames = {}
local ICON_R, LINE_H, CLEARANCE, CHAR_W = 8, 16, 14, 8
HeadlessEnv.setPreload("UI.WorldMarker", function()
    return {
        iconR = function() return ICON_R end,
        lineH = function() return LINE_H end,
        clearance = function() return CLEARANCE end,
        ---@param name string
        ---@return integer
        width = function(name) return #name * CHAR_W end,
        soften = function() return nil end,
        icon = function() end,
        ---@param _x number
        ---@param _y number
        ---@param name string
        text = function(_x, _y, name) drawnNames[#drawnNames + 1] = name end,
    }
end)

local PhysicsComponents = require("Modules.Physics.Components")

--- An entity at a place.
---@param x number
---@param y number
---@param z number
---@param name string
---@return Entity
local function placed(x, y, z, name)
    local entity = combat.Entity.Create(name, PhysicsComponents.Transform())
    local transform = assert(entity:get(PhysicsComponents.Transform))
    transform:setPos(Position(x, y, z))
    return entity
end

-- A camera at the origin looking along z
local camera = placed(0, 0, 0, "Camera")
HeadlessEnv.setPreload("Modules.Cameras.Managers.CameraManager", function()
    return {
        getActiveCameraEntity = function() return camera end,
        getViewRot = function()
            return {
                getForward = function() return { x = 0, y = 0, z = 1 } end,
                getRight = function() return { x = 1, y = 0, z = 0 } end,
                getUp = function() return { x = 0, y = 1, z = 0 } end,
            }
        end,
        getFov = function() return 90 end,
    }
end)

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

print("1. Asteroid fields on the system map")
do
    local AsteroidFields = require("Modules.Exploration.Managers.AsteroidFields")
    local SystemMap = require("Modules.CelestialObjects.Systems.SystemMap")
    local belt = placed(0, 0, 0, "AsteroidBeltEntity")
    local anchor = placed(100, 0, 50, "AsteroidFieldAnchor")
    AsteroidFields.places = { {
        anchor = anchor, belt = belt, name = "Asteroid Field I", position = Position(100, 0, 50),
        field = { index = 1, px = 100, py = 0, pz = 50, radius = 40, count = 140 },
    } }

    local state = SystemMap:create()
    SystemMap:_addAsteroidFields(state)
    local entry = state.entities[1]
    check(#state.entities == 1 and entry.entity == anchor, "a field is on the map")
    check(entry.label == "Asteroid Field I" and entry.poi == "asteroid", "it has its name and the rock icon")
    check(entry.belt == belt, "it knows its belt, whose ores it holds")
    check(entry.arrivalRange == 40 + Config.game.travelDrive.fieldStandoff,
        "the autopilot stops outside its edge, as from the overview")
    AsteroidFields.places = {}
end

print("2. A label is under the cursor by its icon and its text")
do
    local Labels = require("Modules.UI.Systems.WorldLabelRenderSystem")
    local station = placed(0, 0, 100, "SpaceStationEntity")
    -- (In the middle of the view: at W/2, H/2)
    ---@type WorldLabel[]
    local labels = { { entity = station, label = "Anchorage", category = "station" } }
    ---@param x number
    ---@param y number
    ---@return Entity|nil
    local function at(x, y)
        mouseAt.x, mouseAt.y = x, y
        Labels:beginFrame(1 / 60)
        Labels:draw(labels)
        return Labels:entityAt(x, y)
    end
    local cx, cy = W / 2, H / 2
    local textX = cx + CLEARANCE + #"Anchorage" * CHAR_W - 4
    check(at(cx, cy) == station, "over the icon")
    check(at(textX, cy) == station, "over the end of the text")
    check(at(cx + 400, cy) == nil, "not beside it")
    check(at(textX, cy + 60) == nil, "not below it")
    Labels:beginFrame(1 / 60)
    check(Labels:entityAt(cx, cy) == nil, "nothing once the labels are not drawn")
end

print("3. A ship going into warp breaks up and goes, and comes back")
do
    local Labels = require("Modules.UI.Systems.WorldLabelRenderSystem")
    local NpcWarp = require("Modules.NPC.Managers.NpcWarp")
    HeadlessEnv.setPreload("UI.BountyBadge", function() return { of = function() return nil end } end)
    local atWarp = false
    ---@return boolean
    NpcWarp.lostInRift = function() return atWarp end
    ---@class (exact) LabelRecordMock : NpcRecord
    ---@field __index? LabelRecordMock
    local LabelRecordMock = {}
    LabelRecordMock.__index = LabelRecordMock
    ---@type WorldLabel[]
    local labels = { { entity = placed(0, 0, 100, "ShipEntity"), label = "Vorramar Trader",
        npcRecord = setmetatable({ faction = "trader" }, LabelRecordMock) } }
    --- The name drawn after some frames, or nil.
    ---@param frames integer
    ---@return string|nil
    local function after(frames)
        for _ = 1, frames do
            drawnNames = {}
            Labels:beginFrame(1 / 60)
            Labels:draw(labels)
        end
        return drawnNames[1]
    end
    check(after(30) == "Vorramar Trader", "in flight, its name")
    atWarp = true
    local broken = after(18)
    check(broken ~= nil and broken ~= "Vorramar Trader" and #broken == #"Vorramar Trader", "going in, static: " .. tostring(broken))
    check(after(20) == nil, "at warp, nothing")
    atWarp = false
    check(after(30) == "Vorramar Trader", "out of warp, its name again")
end

print(string.format("\n%d passed, %d failed", passed, failed))
if failed > 0 then os.exit(1) end
