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
        ---@param dock StationDock
        ---@return CapitalBerthRecord|nil
        eligibleBerth = function(dock) return capital and byDock[dock] or nil end,
    }
end)

HeadlessEnv.setPreload("Modules.Cameras.FreeLook", function() return { rest = 0 } end)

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
    ---@type number, number, number, number|nil
    local nearest, fastest, t, lastStep = math.huge, 0, 0, nil
    ---@type number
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
        local off = apart(p, berth.dock.position)
        if step > fastest then fastest = step end
        if off < nearest then nearest = off end
        last, lastStep = p, step
    end
    local rest, way, atRest = BerthApproach.at(path, total + STEP)
    if nearest < clear * 0.999 then faults[#faults + 1] = string.format("comes within %.2f of the station (%.2f)", nearest, clear) end
    if apart(rest, berth.position) > 1e-6 or not atRest then faults[#faults + 1] = "does not end in the berth" end
    if math.abs(math.abs(way.x * berth.right.x + way.y * berth.right.y + way.z * berth.right.z) - 1) > 1e-6 then
        faults[#faults + 1] = "is not in line with the hologram"
    end
    if total > 38 then faults[#faults + 1] = "takes too long" end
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
    -- The station: a bay to each side (+Z and -Z), and a cradle above the first
    local DockingPorts = require("Modules.Exploration.Managers.DockingPorts")
    ---@param kind "bay"|"cradle"|"door"
    ---@param y number
    ---@param side number
    ---@return StationModelPort
    local function portAt(kind, y, side)
        return { kind = kind, place = Vec3f(0, y, side * 6), out = Vec3f(0, 0, side), along = Vec3f(-side, 0, 0), half = 0.4, depth = 0.5 }
    end
    local ports = DockingPorts.fit({ portAt("bay", 0, 1), portAt("bay", 0, -1) })
    local stationBody = {
        getPos = function() return dock.position end, getRot = function() return Quat.Identity() end,
        getScale = function() return 0.5 end,
    }
    local station = {
        dockPorts = ports, isValid = function() return true end,
        ---@return { getRigidBody: fun(): { getPos: fun(): Position, getRot: fun(): Quat, getScale: fun(): number } }
        get = function() return { getRigidBody = function() return stationBody end } end,
    }
    rawset(dock, "entity", station)
    local b = berth.position
    local pos, kinematic = Position(b.x + 5, b.y + 1, b.z - 5), false
    local solid ---@type boolean|nil
    local rot, velocity = Quat.Identity(), Vec3f(0, 0, 0)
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
        getVelocity = function() return velocity end,
        ---@param v Vec3f
        setVelocity = function(_, v) velocity = v end, setVelocityA = function() end,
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
        ---@return { getRigidBody: fun(): { getPos: fun(): Position, setPos: fun(_: userdata, p: Position), getRot: fun(): Quat, setRot: fun(_: userdata, q: Quat), getSpeed: fun(): number, setKinematic: fun(_: userdata, k: boolean), setCollidable: fun(_: userdata, c: boolean), getBoundingRadius: fun(): number, getVelocity: fun(): Vec3f, setVelocity: fun(_: userdata, v: Vec3f), setVelocityA: fun() }, getBoundingBoxLocal: fun(): { lowerx: number, lowery: number, lowerz: number, upperx: number, uppery: number, upperz: number } }|nil
        get = function(_, kind) return kind == PhysicsComponents.RigidBody and component or nil end,
    }
    local held, docks, saves, refusal = false, 0, 0, nil ---@type boolean, integer, integer, string|nil
    -- Another ship, moved about below
    local otherPos = Position(b.x + 500, b.y, b.z)
    local other = {
        entity = { isValid = function() return true end },
        body = { getPos = function() return otherPos end, getBoundingRadius = function() return 0.2 end },
    }
    ---@class (exact) BerthMockPlayer
    ---@class (exact) BerthMockGame : Meridian
    ---@field __index? BerthMockGame
    local BerthMockGameMT = {}
    BerthMockGameMT.__index = BerthMockGameMT

    local game = setmetatable({
        npcs = { records = { other }, isDocked = function() return false end },
        playerShip = ship,
        playerHullClass = function() return "S" end,
        player = {
            ---@param _ BerthMockPlayer
            ---@param f Vec3f|nil
            setFacing = function(_, f) held = f ~= nil end,
        },
        notify = function() end, clearArrivalAction = function() end, stopAllHarvesting = function() end,
        isMapOpen = function() return false end,
        dockRefusal = function() return refusal end,
        autosave = function() saves = saves + 1 end,
        ---@param _ BerthMockGame
        ---@param done fun()
        fadeIntoDock = function(_, _, done) docks = docks + 1; done() end,
    }, BerthMockGameMT)

    -- A small ship: into the bay on its side of the station, quicker
    capital = false
    dock.key = "test_1"
    local d = dock.position
    pos = Position(d.x + 4, d.y + 1, d.z - 9)
    check(BerthApproach.begin(game, dock) and held and kinematic, "a small ship hands over the helm too")
    local small = assert(BerthApproach.active)
    check(not small.capital and small.path.roundTime + small.path.slideTime < 20,
        "and is in within 20 seconds: " .. small.path.roundTime + small.path.slideTime)
    ---@type number, number
    local peak, turned = 0, 0
    local entry = 0 ---@type number
    for _ = 1, 60 * 20 do
        local was, wasRot = pos, rot
        BerthApproach.update(game, STEP)
        local active = BerthApproach.active
        if active then
            peak = math.max(peak, active.speed)
            if active.elapsed <= small.path.roundTime then entry = active.speed end
            local dot = wasRot:getForward():dot(rot:getForward())
            turned = math.max(turned, math.acos(math.min(1, dot)) / STEP)
            if active.elapsed < 0.2 then check(apart(was, pos) / STEP < 0.2, "it starts off gently") end
        end
    end
    check(entry < peak * 0.75, string.format("it slows before it goes in: %.2f of at most %.2f", entry, peak))
    check(turned <= small.path.turnRate * 1.05, "and never swings round faster than it can turn")
    check(docks == 1 and apart(pos, Position(d.x, d.y, d.z - 3)) < 1e-3, "it docks in the nearer bay")
    check(small.path.facing.z > 0.999, "bow first")
    local place, out = BerthApproach.launch(game, dock)
    check(apart(place, pos) < 1e-3 and out.z < -0.999, "and leaves by the way it came in, bow out")
    local reach = assert(BerthApproach.leaving).reach
    velocity = Vec3f(0, 0, 0)
    BerthApproach.depart(game.playerShip, out, reach)
    BerthApproach.update(game, STEP)
    check(not solid, "not solid while it is in the bay")
    local first = velocity:length()
    for _ = 1, 60 * 12 do
        BerthApproach.update(game, STEP)
        pos = Position(pos.x + velocity.x * STEP, pos.y + velocity.y * STEP, pos.z + velocity.z * STEP)
    end
    check(first < 0.01 and velocity.z < -0.1, "it gathers speed from nothing")
    check(BerthApproach.departing == nil and apart(pos, place) >= reach, "until it is clear of the station")
    pos = Position(d.x, d.y, d.z - 9)
    BerthApproach.update(game, STEP)
    check(solid == true, "but clear of the station it is")

    -- A cradle, with another ship in it
    ports[2] = DockingPorts.fit({ portAt("cradle", 1, -1) })[1]
    local shown = true
    ---@class (exact) BerthMockHolder : NpcRecord
    ---@field __index? BerthMockHolder
    local BerthMockHolderMT = {}
    BerthMockHolderMT.__index = BerthMockHolderMT
    local holder = setmetatable({
        pilot = { slip = ports[2], docked = dock },
        entity = {
            isValid = function() return true end,
            get = function()
                return {
                    ---@param v boolean
                    setVisible = function(_, v) shown = v end,
                }
            end,
        },
    }, BerthMockHolderMT)
    ports[2].holder = holder
    docks = 0
    pos = Position(d.x + 2, d.y + 1, d.z - 9)
    BerthApproach.mouths = {}
    BerthApproach.begin(game, dock)
    check(assert(BerthApproach.active).berth.position.z > d.z, "it passes over a cradle that is taken")
    BerthApproach.clear(game)
    ports[1], ports[2] = ports[2], nil
    BerthApproach.begin(game, dock)
    local cradled = assert(BerthApproach.active)
    check(ports[1].holder == nil and holder.pilot.slip == nil and not shown, "or, with no other port, has it cleared")
    for _ = 1, 60 * 20 do BerthApproach.update(game, STEP) end
    check(docks == 1 and apart(pos, Position(d.x, d.y + 0.5, d.z - 3)) < 1e-3, "it is held in the cradle")
    check(math.abs(cradled.path.facing.x) > 0.999, "side on")
    docks, saves = 0, 0
    pos, kinematic, solid = Position(b.x + 5, b.y + 1, b.z - 5), false, true
    capital = true
    thrust = 1 -- (still on the throttle as it hands over)
    check(BerthApproach.begin(game, dock) and held and kinematic, "a capital hands over the helm")
    check(not solid, "and passes through other ships while the station has it")
    for _ = 1, 30 do BerthApproach.update(game, STEP) end
    check(BerthApproach.active ~= nil, "the throttle held as it began does not break it off")
    thrust = 0
    local early, clamps = BerthApproach.isClamped(), 0
    for _ = 1, 60 * 40 do
        BerthApproach.update(game, STEP)
        if BerthApproach.isClamped() then clamps = clamps + 1 end
    end
    check(not early and clamps > 0 and not BerthApproach.isClamped(), "the clamps close once it is at rest, and only then")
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

print("Ships nobody flies")
do
    local PhysicsComponents = require("Modules.Physics.Components")
    local RenderComp = require("Modules.Rendering.Components").Render
    local DockGlide = require("Modules.NPC.Managers.DockGlide")
    local DockingPorts = require("Modules.Exploration.Managers.DockingPorts")
    local berth = berthAt(5, 1.85)
    local dock = berth.dock
    local c = dock.position
    local stationBody = {
        getPos = function() return c end, getRot = function() return Quat.Identity() end, getScale = function() return 0.5 end,
    }
    ---@param kind "bay"|"cradle"|"door"
    ---@param side number
    ---@return StationModelPort
    local function portAt(kind, side)
        return { kind = kind, place = Vec3f(0, 0, side * 6), out = Vec3f(0, 0, side), along = Vec3f(-side, 0, 0), half = 0.4, depth = 0.5 }
    end
    local ports = DockingPorts.fit({ portAt("cradle", 1), portAt("door", 1) })
    rawset(dock, "entity", {
        dockPorts = ports, isValid = function() return true end,
        ---@return { getRigidBody: fun(): { getPos: fun(): Position, getRot: fun(): Quat, getScale: fun(): number } }
        get = function() return { getRigidBody = function() return stationBody end } end,
    })

    ---@class (exact) GlideMockShip : NpcRecord
    ---@field shown boolean
    ---@field at Position
    ---@field __index? GlideMockShip
    local GlideMockShipMT = {}
    GlideMockShipMT.__index = GlideMockShipMT
    ---@class (exact) GlideMockBody : RigidBody
    ---@field __index? GlideMockBody
    local GlideMockBodyMT = {}
    GlideMockBodyMT.__index = GlideMockBodyMT
    ---@class (exact) GlideMockPilot : PilotComponent
    ---@field __index? GlideMockPilot
    local GlideMockPilotMT = {}
    GlideMockPilotMT.__index = GlideMockPilotMT
    ---@class (exact) GlideMockBox
    ---@field getBoundingBoxLocal fun(): { lowerx: number, lowery: number, lowerz: number, upperx: number, uppery: number, upperz: number }
    ---@class (exact) GlideMockRender
    ---@field setVisible fun(self: GlideMockRender, v: boolean)
    ---@class (exact) GlideMockEntity : Entity
    ---@field __index? GlideMockEntity
    local GlideMockEntityMT = {}
    GlideMockEntityMT.__index = GlideMockEntityMT
    ---@param z number
    ---@return GlideMockShip
    local function shipAt(z)
        local npc = setmetatable({ shown = true, at = Position(c.x, c.y, c.z + z) }, GlideMockShipMT)
        npc.body = setmetatable({
            getPos = function() return npc.at end,
            ---@param _ GlideMockBody
            ---@param p Position
            setPos = function(_, p) npc.at = p end,
            getRot = function() return Quat.Identity() end, setRot = function() end,
        }, GlideMockBodyMT)
        local top = { dock = dock }
        npc.pilot = setmetatable({ velocity = { x = 0, y = 0, z = 0 }, currentAction = function() return top end },
            GlideMockPilotMT)
        ---@type GlideMockBox
        local box = { getBoundingBoxLocal = function()
            return { lowerx = -0.1, lowery = -0.05, lowerz = -0.2, upperx = 0.1, uppery = 0.05, upperz = 0.2 }
        end }
        ---@type GlideMockRender
        local render = {
            ---@param v boolean
            setVisible = function(_, v) npc.shown = v end,
        }
        npc.entity = setmetatable({
            isValid = function() return true end,
            ---@param _ GlideMockEntity
            ---@param kind ComponentType
            ---@return GlideMockBox|GlideMockRender|nil
            get = function(_, kind)
                if kind == PhysicsComponents.RigidBody then return box end
                return kind == RenderComp and render or nil
            end,
        }, GlideMockEntityMT)
        return npc
    end
    ---@class (exact) GlideMockSystem : NpcSystem
    ---@field __index? GlideMockSystem
    local GlideMockSystemMT = {}
    GlideMockSystemMT.__index = GlideMockSystemMT
    local eye = Position(c.x, c.y, c.z + 200)
    local ctx = setmetatable({
        player = {}, positionOf = function() return eye end,
        ---@param _ GlideMockSystem
        ---@param npc NpcRecord
        ---@param p Position
        ---@return number
        distance = function(_, npc, p) return apart(npc.body:getPos(), p) end,
        rng = { getInt = function() return 1 end },
    }, GlideMockSystemMT)

    ---@param npc NpcRecord
    ---@return integer steps
    local function comeIn(npc)
        local steps = 0
        while DockGlide.arrive(ctx, npc, dock) == "coming" and steps < 60 * 30 do
            DockGlide.step(ctx, npc, STEP)
            steps = steps + 1
        end
        return steps
    end

    local first, second = shipAt(8), shipAt(8.5)
    check(DockGlide.arrive(ctx, first, dock) == "far", "with nobody near, a ship docks as it always has")
    check(not DockGlide.leave(ctx, first, dock), "and leaves so")
    eye = Position(c.x, c.y, c.z + 12)
    first.at = Position(c.x, c.y, c.z + 40)
    check(DockGlide.arrive(ctx, first, dock) == "far", "it flies to the station itself")
    first.at = Position(c.x, c.y, c.z + 8)
    local steps = comeIn(first)
    check(steps > 60 and steps < 60 * 15 and DockGlide.arrive(ctx, first, dock) == "in", "then the station flies it in")
    check(apart(first.at, Position(c.x, c.y, c.z + 3)) < 1e-3 and ports[1].holder == first, "into the cradle")
    comeIn(second)
    check(second.pilot.slip == nil and second.at.z < c.z + 3 - 0.25 - 0.2, "the next goes through a hangar door, out of sight")
    first.pilot.glide, first.pilot.docked = nil, dock
    DockGlide.makeRoom(ports[1])
    check(not first.shown and first.pilot.slip == nil and ports[1].holder == nil, "one in a cradle makes room for another")

    check(DockGlide.leave(ctx, second, dock), "it comes out again")
    local inside = second.at
    for _ = 1, 60 * 7 do DockGlide.step(ctx, second, STEP) end
    check(second.pilot.glide == nil and second.at.z > c.z + dock.radius * 0.9 and inside.z < second.at.z, "clear of the station")
    check(second.pilot.velocity.z > 0, "still moving")

    local third = shipAt(8)
    DockGlide.arrive(ctx, third, dock)
    check(ports[1].holder == third, "a cradle is kept for the ship on its way to it")
    rawset(third.pilot, "currentAction", function() return nil end)
    check(not DockGlide.step(ctx, third, STEP) and ports[1].holder == nil, "and is free once it turns away")

    -- Cradles come in two sizes
    local small, large = portAt("cradle", 1), portAt("cradle", 1)
    small.half = 0.2
    local pair = DockingPorts.fit({ small, large })
    rawset(dock.entity, "dockPorts", pair)
    local ahead = Position(c.x, c.y, c.z + 9)
    check(DockingPorts.pick(dock, ahead, 0.15) == pair[1], "a small ship takes the small cradle")
    check(DockingPorts.pick(dock, ahead, 0.35) == pair[2], "a longer one takes the large")
    check(DockingPorts.takes(dock, pair[1], 0.05, 0.35) and not DockingPorts.takes(dock, pair[1], 0.05, 0.5),
        "a ship may stand out past the arms, but not far")
end

print(string.format("test-berth-approach: %d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
