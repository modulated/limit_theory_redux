--[[----------------------------------------------------------------------------
  test-berth-approach: a capital ship's way into its berth
  (Modules.Exploration.Managers.BerthApproach): clear of the station from
  wherever it starts, in line with the hologram, to rest in the middle of it.

  Usage:
      luajit tools/tests/test-berth-approach.lua
----------------------------------------------------------------------------]]

---@type string
local repoRoot = (function()
    local thisFile = debug.getinfo(1, "S").source:gsub("^@", "")
    return thisFile:match("^(.*)[/\\]tools[/\\]tests[/\\]test%-berth%-approach%.lua$") or "."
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

---@type table<StationDock, CapitalBerthRecord>
local byDock = {}
local capital = true
HeadlessEnv.setPreload("Modules.Exploration.Managers.CapitalBerths", function()
    return {
        berths = {},
        ---@param dock StationDock
        ---@return CapitalBerthRecord|nil
        berthForDock = function(dock) return byDock[dock] end,
        isCapitalHull = function() return capital end,
    }
end)

local BerthApproach = require("Modules.Exploration.Managers.BerthApproach")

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

---@class (exact) BerthMockStationDock : StationDock
---@field __index? BerthMockStationDock
local BerthMockStationDockMT = {}
BerthMockStationDockMT.__index = BerthMockStationDockMT

--- A berth as CapitalBerths places one, `offset` radii out along +X.
---@param radius number
---@param offset number
---@return CapitalBerthRecord
local function berthAt(radius, offset)
    local dock = setmetatable({ position = Position(100, 20, -50), radius = radius }, BerthMockStationDockMT)
    ---@type CapitalBerthRecord
    local berth = {
        dock = dock,
        position = Position(100 + radius * offset, 20, -50),
        airlock = Position(100 + radius * 0.95, 20, -50),
        radius = radius,
        captureRadius = radius * 1.45,
        halfSize = radius * 0.55,
        right = Vec3f(0, 0, 1),
        up = Vec3f(0, 1, 0),
        phase = 0,
        fit = 0,
    }
    byDock[dock] = berth
    return berth
end

---@param a BerthPoint|Position
---@param b BerthPoint|Position
---@return number
local function apart(a, b)
    return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 + (a.z - b.z) ^ 2)
end

---@param n number
---@return boolean
local function finite(n) return n == n and math.abs(n) < 1e9 end

local STEP = 1 / 60

--- Fly a path, and say what went wrong with it.
---@param berth CapitalBerthRecord
---@param from Position
---@param forward Vec3f
---@param speed number
---@param length number
---@return string[] faults, BerthPath path
local function fly(berth, from, forward, speed, length)
    local path = BerthApproach.plan(from, forward, speed, berth, length)
    ---@type string[]
    local faults = {}
    local clear = math.min(berth.radius * 1.2, apart(berth.position, berth.dock.position) * 0.9, apart(from, berth.dock.position))
    local last = BerthApproach.at(path, 0)
    if apart(last, from) > 1e-6 then faults[#faults + 1] = "does not start at the ship" end
    local total = path.roundTime + path.slideTime
    local nearest, fastest, t, lastStep = math.huge, 0, 0, nil
    local jerk = 0
    while t < total do
        t = t + STEP
        local p, way = BerthApproach.at(path, t)
        if not (finite(p.x) and finite(p.y) and finite(p.z)) then
            faults[#faults + 1] = "is not a number at " .. t
            break
        end
        if math.abs(math.sqrt(way.x ^ 2 + way.y ^ 2 + way.z ^ 2) - 1) > 1e-3 then faults[#faults + 1] = "heading not a unit vector" end
        local step = apart(p, last) / STEP
        if lastStep then jerk = math.max(jerk, math.abs(step - lastStep)) end
        fastest, nearest, last, lastStep = math.max(fastest, step), math.min(nearest, apart(p, berth.dock.position)), p, step
    end
    local rest, way, atRest = BerthApproach.at(path, total + STEP)
    if nearest < clear * 0.999 then faults[#faults + 1] = string.format("comes within %.2f of the station (%.2f)", nearest, clear) end
    if apart(rest, berth.position) > 1e-6 or not atRest then faults[#faults + 1] = "does not end in the berth" end
    if math.abs(math.abs(way.x * berth.right.x + way.y * berth.right.y + way.z * berth.right.z) - 1) > 1e-6 then
        faults[#faults + 1] = "is not in line with the hologram"
    end
    if total > 20 then faults[#faults + 1] = "takes too long" end
    if jerk > math.max(0.4, fastest * 0.12) then faults[#faults + 1] = string.format("jumps in speed by %.2f", jerk) end
    return faults, path
end

print("Every way in: clear of the station, smooth, in line, at rest in the berth")
for _, station in ipairs({ { "a trade hub", 5.57, 1.85 }, { "a small station", 0.8, 1.85 }, { "a mining outpost", 3.0, 1.75 } }) do
    local berth = berthAt(station[2], station[3])
    local c, r = berth.dock.position, station[2]
    local tried, bad = 0, {} ---@type integer, string[]
    -- All round the station, near and far, facing every way
    for ring = 1, 3 do
        local out = r * ({ 1.3, 2.4, 3.9 })[ring]
        for a = 0, 11 do
            for _, lift in ipairs({ -0.6, 0, 0.6 }) do
                local angle, flat = a / 12 * math.pi * 2, math.cos(lift)
                local from = Position(c.x + math.cos(angle) * flat * out, c.y + math.sin(lift) * out, c.z + math.sin(angle) * flat * out)
                for _, bow in ipairs({ Vec3f(1, 0, 0), Vec3f(-1, 0, 0), Vec3f(0, 0, 1), Vec3f(0, -1, 0) }) do
                    tried = tried + 1
                    for _, fault in ipairs((fly(berth, from, bow, 0.03, 0.54))) do
                        bad[#bad + 1] = string.format("ring %d, %d/12, lift %.1f: %s", ring, a, lift, fault)
                    end
                end
            end
        end
    end
    check(#bad == 0, string.format("%s: %d starts%s", station[1], tried,
        #bad > 0 and string.format(", %d faults, e.g. %s", #bad, bad[1]) or ""))
end

do
    local berth = berthAt(5.57, 1.85)
    local b, right = berth.position, berth.right
    local _, one = fly(berth, Position(b.x + 4, b.y, b.z - 6), Vec3f(-1, 0, 0), 0, 0.5)
    local _, other = fly(berth, Position(b.x + 4, b.y, b.z + 6), Vec3f(-1, 0, 0), 0, 0.5)
    check(one.lane.z * right.z > 0 and other.lane.z * right.z < 0, "it comes in by the nearer end")
    local faults = fly(berth, Position(b.x, b.y, b.z), Vec3f(0, 0, 1), 0, 0.5)
    check(#faults == 0, "a ship already in the berth can still be brought in: " .. table.concat(faults, ", "))
    local far = fly(berth, Position(berth.dock.position.x - 20, b.y, b.z), Vec3f(1, 0, 0), 0, 0.5)
    check(#far == 0, "from dead behind the station it goes round: " .. table.concat(far, ", "))
    local fast = fly(berth, Position(b.x + 8, b.y + 2, b.z - 9), Vec3f(-1, 0, 0), 2.5, 0.5)
    check(#fast == 0, "a ship at speed is taken up without a jolt: " .. table.concat(fast, ", "))
end

print("The helm")
do
    local PhysicsComponents = require("Modules.Physics.Components")
    HeadlessEnv.setPreload("Modules.Constructs.Systems.AutoPilotSystem", function()
        return { disengage = function() end, isActive = function() return false end }
    end)
    HeadlessEnv.setPreload("Modules.Constructs.Systems.TravelDriveSystem", function() return { reset = function() end } end)
    local thrust = 0
    local axis = { get = function() return thrust end }
    local none = { get = function() return 0 end }
    HeadlessEnv.setPreload("Input.ActionBindings.ShipActions", function()
        return { ThrustZ = axis, ThrustX = none, ThrustY = none }
    end)

    local berth = berthAt(5.57, 1.85)
    local dock = berth.dock
    dock.label = "Testhaven"
    rawset(dock, "entity", { isValid = function() return true end, get = function() return nil end })
    local b = berth.position
    local pos, kinematic = Position(b.x + 5, b.y + 1, b.z - 5), false
    local solid ---@type boolean|nil
    local rot = Quat.Identity()
    local body = {
        getPos = function() return pos end,
        ---@param p Position
        setPos = function(_, p) pos = p end,
        getRot = function() return rot end,
        ---@param q Quat
        setRot = function(_, q) rot = q end,
        getSpeed = function() return 0 end,
        ---@param k boolean
        setKinematic = function(_, k) kinematic = k end,
        ---@param c boolean
        setCollidable = function(_, c) solid = c end,
        getBoundingRadius = function() return 0.3 end,
        setVelocity = function() end, setVelocityA = function() end,
    }
    local component = {
        getRigidBody = function() return body end,
        getBoundingBoxLocal = function()
            return { lowerx = -0.12, lowery = -0.08, lowerz = -0.26, upperx = 0.12, uppery = 0.08, upperz = 0.26 }
        end,
    }
    local ship = {
        isValid = function() return true end,
        ---@param kind ComponentType
        ---@return { getRigidBody: fun(): { getPos: fun(): Position, setPos: fun(_: userdata, p: Position), getRot: fun(): Quat, setRot: fun(_: userdata, q: Quat), getSpeed: fun(): number, setKinematic: fun(_: userdata, k: boolean), setCollidable: fun(_: userdata, c: boolean), getBoundingRadius: fun(): number, setVelocity: fun(), setVelocityA: fun() }, getBoundingBoxLocal: fun(): { lowerx: number, lowery: number, lowerz: number, upperx: number, uppery: number, upperz: number } }|nil
        get = function(_, kind) return kind == PhysicsComponents.RigidBody and component or nil end,
    }
    local held, docks, saves, refusal = false, 0, 0, nil ---@type boolean, integer, integer, string|nil
    -- Another ship, moved about below
    local otherPos = Position(b.x + 500, b.y, b.z)
    local other = {
        entity = { isValid = function() return true end },
        body = { getPos = function() return otherPos end, getBoundingRadius = function() return 0.2 end },
    }
    ---@class (exact) BerthMockGame : Meridian
    ---@field __index? BerthMockGame
    local BerthMockGameMT = {}
    BerthMockGameMT.__index = BerthMockGameMT

    local game = setmetatable({
        npcs = { records = { other }, isDocked = function() return false end },
        playerShip = ship,
        playerHullClass = function() return "S" end,
        player = { setFacing = function(_, f) held = f ~= nil end },
        notify = function() end, clearArrivalAction = function() end, stopAllHarvesting = function() end,
        isMapOpen = function() return false end,
        dockRefusal = function() return refusal end,
        autosave = function() saves = saves + 1 end,
        fadeIntoDock = function(_, _, done) docks = docks + 1; done() end,
    }, BerthMockGameMT)

    -- A small ship: straight to the station's side, quicker
    capital = false
    dock.key = "test_1"
    check(BerthApproach.begin(game, dock) and held and kinematic, "a small ship hands over the helm too")
    local small = assert(BerthApproach.active)
    check(not small.capital and small.path.roundTime + small.path.slideTime < 8,
        "and is in within 8 seconds: " .. small.path.roundTime + small.path.slideTime)
    for _ = 1, 60 * 8 do BerthApproach.update(game, STEP) end
    local d = dock.position
    local off = math.sqrt((pos.x - d.x) ^ 2 + (pos.y - d.y) ^ 2 + (pos.z - d.z) ^ 2)
    check(docks == 1 and off > dock.radius and off < dock.radius * 1.5, "it docks just off the station: " .. off)
    local place, out = BerthApproach.launch(game, dock)
    check(math.abs(place.x - pos.x) + math.abs(place.y - pos.y) + math.abs(place.z - pos.z) < 0.05,
        "and leaves from the side it came in")
    check(out.x * (place.x - d.x) + out.y * (place.y - d.y) + out.z * (place.z - d.z) > 0, "pointing out")
    docks, saves = 0, 0
    pos, kinematic, solid = Position(b.x + 5, b.y + 1, b.z - 5), false, true
    capital = true
    thrust = 1 -- (still on the throttle as it hands over)
    check(BerthApproach.begin(game, dock) and held and kinematic, "a capital hands over the helm")
    check(not solid, "and passes through other ships while the station has it")
    for _ = 1, 30 do BerthApproach.update(game, STEP) end
    check(BerthApproach.active ~= nil, "the throttle held as it began does not break it off")
    thrust = 0
    for _ = 1, 60 * 25 do BerthApproach.update(game, STEP) end
    check(docks == 1 and saves == 1 and BerthApproach.active == nil and not held, "it docks once, and saves then")
    check(apart(pos, berth.position) < 1e-3, "in the middle of the hologram")
    check(math.abs(rot:getForward():dot(berth.right)) > 0.999, "lying along it")

    pos = Position(b.x + 5, b.y + 1, b.z - 5)
    BerthApproach.begin(game, dock)
    BerthApproach.update(game, STEP)
    thrust = 1
    otherPos = Position(pos.x + 0.4, pos.y, pos.z)
    BerthApproach.update(game, STEP)
    check(BerthApproach.active == nil and not kinematic and not held and docks == 1, "thrust takes the helm back")
    BerthApproach.update(game, STEP)
    check(not solid, "broken off inside another ship, it is not solid yet")
    otherPos = Position(pos.x + 0.6, pos.y, pos.z)
    BerthApproach.update(game, STEP)
    check(solid, "it is once the two are apart")
    thrust = 0

    BerthApproach.begin(game, dock)
    refusal = "Closed"
    BerthApproach.update(game, STEP)
    check(BerthApproach.active == nil and not kinematic and docks == 1, "a station that turns it away lets it go")
    refusal = nil

    BerthApproach.begin(game, dock)
    rawset(game, "playerDead", {})
    BerthApproach.update(game, STEP)
    check(BerthApproach.active == nil and docks == 1, "a ship lost on the way in never docks")
end

print(string.format("test-berth-approach: %d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
