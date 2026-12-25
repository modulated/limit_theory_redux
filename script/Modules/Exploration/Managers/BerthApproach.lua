--- A ship's way into a station: the station takes the helm and flies it in on
--- a smooth curve. A small, medium or large ship slows to rest at the nearest
--- side of the station (`mouth`), in a few seconds; it comes out there again
--- when it undocks (`launch`).
---
--- A capital ship goes into its berth: the station takes the helm, brings
--- the ship round to the end of the berth's hologram, slides it in alongside
--- and only then do the clamps close (Meridian:completeDockPlayer). The
--- hologram draws in from the station's size to the ship's as it comes.
---
--- The berth's long side runs past the station (`CapitalBerthRecord.right`),
--- so a ship comes in at one end and leaves by the other: it never has to
--- point its bow at the station, nor back out.
---
--- The ship is moved along a path worked out once (`plan`), as NPC ships are:
--- kinematic, and passing through other ships rather than striking them.
--- It is solid again once it is under its own helm and clear of them all.
local CapitalBerths       = require("Modules.Exploration.Managers.CapitalBerths")
local PhysicsComponents   = require("Modules.Physics.Components")
local ConstructComponents = require("Modules.Constructs.Components")

---@class (exact) BerthPoint
---@field x number
---@field y number
---@field z number

---@class (exact) BerthPath
---@field points BerthPoint[] from the ship to the end of the hologram
---@field lengths number[] how far along the path each point is
---@field length number of the way round (without the slide in)
---@field entry BerthPoint outside the hologram, in line with it
---@field berth BerthPoint its middle, where the ship comes to rest
---@field lane BerthPoint the way it slides in (a unit vector)
---@field slide number the length of the slide in
---@field startSpeed number the ship's speed as it hands over
---@field entrySpeed number its speed as the slide starts
---@field roundTime number seconds to the entry
---@field slideTime number seconds from there to rest
---@field turnRate number the most the ship turns at (rad/s)

---@class (exact) ActiveBerthing
---@field dock StationDock
---@field berth CapitalBerthRecord
---@field capital boolean it goes into the capital berth, not the station itself
---@field ship Entity
---@field path BerthPath
---@field elapsed number
---@field lining boolean its bow is coming round to the lane
---@field handsOff boolean the pilot has let go of the thrust since it began
---@field clamped boolean
---@field speed number

---@class (exact) BerthApproach
---@field active ActiveBerthing|nil
---@field ghost Entity|nil a ship out of its berth, or broken off, that is not solid yet
---@field mouths table<string, Vec3f> the way out of each station the player docked at, by its key
---@field plan fun(from: Position|BerthPoint, forward: Vec3f|BerthPoint, speed: number, berth: CapitalBerthRecord, length: number, pace?: number): BerthPath
---@field mouth fun(game: Meridian, dock: StationDock, from: Position, length: number): CapitalBerthRecord
---@field launch fun(game: Meridian, dock: StationDock): Position, Vec3f
---@field at fun(path: BerthPath, t: number): BerthPoint, BerthPoint, boolean
---@field fitTo fun(berth: CapitalBerthRecord, ship: Entity)
---@field begin fun(game: Meridian, dock: StationDock): boolean
---@field clear fun(game: Meridian)
---@field breakOff fun(game: Meridian, reason: string|nil)
---@field finish fun(game: Meridian)
---@field update fun(game: Meridian, dt: number)
---@field passThrough fun(ship: Entity)
---@field pushOff fun(ship: Entity)
---@field prompt fun(key: string): MeridianInteraction|nil
local BerthApproach = { active = nil, ghost = nil, mouths = {} }

local SAMPLES = 96
-- Seconds in the hologram, at rest, before the screen fades
local SETTLE_TIME = 1.1
-- The most the ship turns at (rad/s), and how quickly it takes up a turn
local TURN_RATE, TURN_GAIN = 0.85, 2.4
-- The turn a path is timed for, on average
local TURN_PLANNED = 0.42
-- It is in line with the hologram this long before it reaches it
local LINE_UP_TIME = 0.6
-- The slide in, in ship lengths, and the seconds it takes
local SLIDE_LENGTHS, SLIDE_TIME = 2.6, 5.5
-- How much quicker than a capital the smaller classes come in
local PACE = { S = 2.4, M = 2.1, L = 1.6 }
-- The nearest to a station's middle a ship docks, in station radii
local SKIN_LEAST = 0.55
-- Out of the station, in ship lengths a second
local LAUNCH_SPEED = 8
-- The hologram around the ship: its length, height and beam over the hull's
local FIT = { along = 1.2, up = 1.3, across = 1.3 }

local MESSAGE_COLOR = { 0.32, 0.90, 0.84 }

---@param x number
---@param y number
---@param z number
---@return BerthPoint
local function point(x, y, z) return { x = x, y = y, z = z } end

---@param a BerthPoint|Position|Vec3f
---@param b BerthPoint|Position|Vec3f
---@return number
local function distance(a, b)
    local x, y, z = a.x - b.x, a.y - b.y, a.z - b.z
    return math.sqrt(x * x + y * y + z * z)
end

--- A cubic from `a` to `b`, leaving along `ta` and arriving along `tb`.
---@param a BerthPoint
---@param ta BerthPoint
---@param b BerthPoint
---@param tb BerthPoint
---@param u number 0..1
---@return BerthPoint
local function hermite(a, ta, b, tb, u)
    local u2, u3 = u * u, u * u * u
    local h0, h1, h2, h3 = 2 * u3 - 3 * u2 + 1, u3 - 2 * u2 + u, 3 * u2 - 2 * u3, u3 - u2
    return point(
        h0 * a.x + h1 * ta.x + h2 * b.x + h3 * tb.x,
        h0 * a.y + h1 * ta.y + h2 * b.y + h3 * tb.y,
        h0 * a.z + h1 * ta.z + h2 * b.z + h3 * tb.z)
end

--- How far along (0..1) after `u` (0..1) of the time, starting and ending at
--- slopes `m0` and `m1`. Slopes up to 3 never run backwards.
---@param u number
---@param m0 number
---@param m1 number
---@return number
local function eased(u, m0, m1)
    local u2, u3 = u * u, u * u * u
    return (u3 - 2 * u2 + u) * m0 + (3 * u2 - 2 * u3) + (u3 - u2) * m1
end

--- The way from a ship to its berth.
---@param from Position|BerthPoint
---@param forward Vec3f|BerthPoint the way its bow points
---@param speed number
---@param berth CapitalBerthRecord
---@param length number the ship's
---@param pace number|nil how much quicker than a capital it flies (1)
---@return BerthPath
function BerthApproach.plan(from, forward, speed, berth, length, pace)
    pace = pace or 1
    local station, rest, right = berth.dock.position, berth.position, berth.right
    local start = point(from.x, from.y, from.z)
    local slide = length * SLIDE_LENGTHS
    -- In by the nearer end
    local side = (start.x - rest.x) * right.x + (start.y - rest.y) * right.y + (start.z - rest.z) * right.z
    local s = side >= 0 and -1 or 1
    local lane = point(right.x * s, right.y * s, right.z * s)
    local entry = point(rest.x - lane.x * slide, rest.y - lane.y * slide, rest.z - lane.z * slide)

    -- Clear of the station all the way (but no further out than the berth is)
    local clear = math.min(berth.radius * 1.2 + length * 0.5, distance(rest, station) * 0.97)
    local direct = distance(start, entry)

    -- Straight past the station's middle: go round by a point beside it
    ---@type BerthPoint|nil
    local via
    if direct > 1e-4 then
        local dx, dy, dz = (entry.x - start.x) / direct, (entry.y - start.y) / direct, (entry.z - start.z) / direct
        local along = (station.x - start.x) * dx + (station.y - start.y) * dy + (station.z - start.z) * dz
        if along > 0 and along < direct then
            local ox, oy, oz = start.x + dx * along - station.x, start.y + dy * along - station.y,
                start.z + dz * along - station.z
            local off = math.sqrt(ox * ox + oy * oy + oz * oz)
            if off < clear then
                if off < clear * 0.05 then
                    -- Dead centre: any side will do, so the lane's, square to the way there
                    local dot = lane.x * dx + lane.y * dy + lane.z * dz
                    ox, oy, oz = lane.x - dx * dot, lane.y - dy * dot, lane.z - dz * dot
                    off = math.sqrt(ox * ox + oy * oy + oz * oz)
                    if off < 0.05 then
                        dot = berth.up.x * dx + berth.up.y * dy + berth.up.z * dz
                        ox, oy, oz = berth.up.x - dx * dot, berth.up.y - dy * dot, berth.up.z - dz * dot
                        off = math.sqrt(ox * ox + oy * oy + oz * oz)
                    end
                end
                local k = clear * 1.2 / math.max(off, 1e-6)
                via = point(station.x + ox * k, station.y + oy * k, station.z + oz * k)
            end
        end
    end

    local away = math.min(direct * 0.8, length * 8)
    local leave = point(forward.x * away, forward.y * away, forward.z * away)
    local reach = math.min(direct * 0.8, length * 10)
    local arrive = point(lane.x * reach, lane.y * reach, lane.z * reach)
    ---@type BerthPoint[]
    local points = {}
    for i = 0, SAMPLES do
        local u = i / SAMPLES
        if via then
            local across = point((entry.x - start.x) * 0.5, (entry.y - start.y) * 0.5, (entry.z - start.z) * 0.5)
            points[i + 1] = u < 0.5 and hermite(start, leave, via, across, u * 2)
                or hermite(via, across, entry, arrive, u * 2 - 1)
        else
            points[i + 1] = hermite(start, leave, entry, arrive, u)
        end
    end

    -- Whatever still cuts the corner is pushed out, and the bend it leaves
    -- smoothed; a ship that starts closer in than that eases out first
    local startOff = distance(start, station)
    for pass = 1, 14 do
        for i = 2, SAMPLES do
            local p = points[i]
            local need = startOff < clear and startOff + (clear - startOff) * math.min(1, (i - 1) / SAMPLES * 4) or clear
            local off = distance(p, station)
            if off < need then
                local k = need / math.max(off, 1e-6)
                points[i] = point(station.x + (p.x - station.x) * k, station.y + (p.y - station.y) * k,
                    station.z + (p.z - station.z) * k)
            end
        end
        if pass < 14 then
            local before = points[1]
            for i = 2, SAMPLES do
                local p, after = points[i], points[i + 1]
                points[i] = point((before.x + 2 * p.x + after.x) * 0.25, (before.y + 2 * p.y + after.y) * 0.25,
                    (before.z + 2 * p.z + after.z) * 0.25)
                before = p
            end
        end
    end

    ---@type number[]
    local lengths = { 0 }
    for i = 2, #points do lengths[i] = lengths[i - 1] + distance(points[i - 1], points[i]) end
    local round = lengths[#lengths]
    -- All the turning there is on the way, for the time it takes: a ship that
    -- starts beside its berth has little way to go and a long way to turn
    local turning, was = 0, forward
    for i = 2, #points do
        local p, q = points[i - 1], points[i]
        local span = lengths[i] - lengths[i - 1]
        if span > 1e-9 then
            local way = point((q.x - p.x) / span, (q.y - p.y) / span, (q.z - p.z) / span)
            turning = turning + math.acos(math.max(-1, math.min(1, was.x * way.x + was.y * way.y + was.z * way.z)))
            was = way
        end
    end
    return {
        points = points, lengths = lengths, length = round,
        entry = entry, berth = point(rest.x, rest.y, rest.z), lane = lane, slide = slide,
        startSpeed = math.max(0, speed),
        -- From here it slows evenly to rest in the middle of the hologram
        entrySpeed = 2 * slide * pace / SLIDE_TIME,
        roundTime = math.min(14.0, math.max(3.0, 2.0 + 2.3 * math.sqrt(round), 1.5 + turning / TURN_PLANNED)) / pace,
        slideTime = SLIDE_TIME / pace,
        turnRate = TURN_RATE * pace,
    }
end

--- Where a ship on a path is after `t` seconds, and the way it is going.
---@param path BerthPath
---@param t number
---@return BerthPoint place, BerthPoint heading, boolean atRest
function BerthApproach.at(path, t)
    if t >= path.roundTime then
        local u = math.min(1, (t - path.roundTime) / path.slideTime)
        local done = path.slide * (1 - (1 - u) * (1 - u))
        local e, l = path.entry, path.lane
        return point(e.x + l.x * done, e.y + l.y * done, e.z + l.z * done), l, u >= 1
    end
    if path.length < 1e-6 then return path.entry, path.lane, false end
    local perSecond = path.roundTime / path.length
    local along = path.length * eased(math.max(0, t) / path.roundTime,
        math.min(3, path.startSpeed * perSecond), math.min(3, path.entrySpeed * perSecond))
    -- The stretch it is on (the lengths only grow)
    local lo, hi = 1, #path.points
    while hi - lo > 1 do
        local mid = math.floor((lo + hi) / 2)
        if path.lengths[mid] <= along then lo = mid else hi = mid end
    end
    local a, b = path.points[lo], path.points[hi]
    local span = path.lengths[hi] - path.lengths[lo]
    if span < 1e-9 then return a, path.lane, false end
    local k = math.max(0, math.min(1, (along - path.lengths[lo]) / span))
    local x, y, z = b.x - a.x, b.y - a.y, b.z - a.z
    return point(a.x + x * k, a.y + y * k, a.z + z * k), point(x / span, y / span, z / span), false
end

--- A ship's half sizes across, up and along, and how far the middle of its
--- height is above its centre.
---@param ship Entity
---@return number x, number y, number z, number lift
local function halfSizes(ship)
    local box = ship:get(PhysicsComponents.RigidBody):getBoundingBoxLocal()
    return math.max(math.abs(box.lowerx), math.abs(box.upperx)), (box.uppery - box.lowery) * 0.5,
        math.max(math.abs(box.lowerz), math.abs(box.upperz)), (box.uppery + box.lowery) * 0.5
end

--- Size the hologram for a ship: along its length, up, and across.
---@param berth CapitalBerthRecord
---@param ship Entity
function BerthApproach.fitTo(berth, ship)
    local x, y, z, lift = halfSizes(ship)
    berth.fitAlong, berth.fitUp, berth.fitAcross = z * FIT.along, y * FIT.up, x * FIT.across
    berth.fitLift = lift
end

--- How far out a station reaches along a way, over the breadth of a ship:
--- a station is all arms and hollows, and one ray slips between them.
---@param game Meridian
---@param dock StationDock
---@param out Vec3f
---@param length number the ship's
---@return number
local function skinAlong(game, dock, out, length)
    local body = dock.entity:get(PhysicsComponents.RigidBody)
    local rb = body and body:getRigidBody()
    if not game.world or not rb then return dock.radius end
    local across = Vec3f(out.z, 0, -out.x):normalize()
    local up = out:cross(across)
    local centre, reach, skin = dock.position, dock.radius * 1.5, dock.radius * SKIN_LEAST
    ---@param other RigidBody
    ---@return boolean
    local function isOther(other) return other ~= rb end
    for i = -1, 1 do
        for j = -1, 1 do
            local u, v = i * length * 0.6, j * length * 0.6
            local x, y, z = centre.x + across.x * u + up.x * v, centre.y + across.y * u + up.y * v,
                centre.z + across.z * u + up.z * v
            local hit = require("Shared.Helpers.RaycastHelper"):castSegment(game.world,
                Position(x + out.x * reach, y + out.y * reach, z + out.z * reach), Position(x, y, z), { shouldIgnore = isOther })
            if hit then
                local p = hit.position
                skin = math.max(skin, (p.x - x) * out.x + (p.y - y) * out.y + (p.z - z) * out.z)
            end
        end
    end
    return skin
end

--- Where a ship that is no capital comes to rest: just off the station, on
--- the side it is coming from.
---@param game Meridian
---@param dock StationDock
---@param from Position
---@param length number the ship's
---@return CapitalBerthRecord
function BerthApproach.mouth(game, dock, from, length)
    local centre = dock.position
    local x, y, z = from.x - centre.x, (from.y - centre.y) * 0.4, from.z - centre.z
    local off = math.sqrt(x * x + y * y + z * z)
    if off < 1e-6 then x, y, z, off = 0, 0, 1, 1 end
    local out = Vec3f(x / off, y / off, z / off)
    local rest = skinAlong(game, dock, out, length) + length * 0.6
    local position = Position(centre.x + out.x * rest, centre.y + out.y * rest, centre.z + out.z * rest)
    BerthApproach.mouths[dock.key] = out
    return {
        dock = dock, position = position, airlock = centre, radius = dock.radius, captureRadius = 0, halfSize = 0,
        right = out, up = Vec3f(0, 1, 0), phase = 0, fit = 0,
    }
end

--- Where a ship leaving a station starts, and the way it points: out by the
--- side it came in.
---@param game Meridian
---@param dock StationDock
---@return Position place
---@return Vec3f out
function BerthApproach.launch(game, dock)
    local out = BerthApproach.mouths[dock.key] or Vec3f(0, 0, 1)
    local reach = dock.radius * 2
    local p = dock.position
    local _, _, z = halfSizes(game.playerShip)
    local from = Position(p.x + out.x * reach, p.y + out.y * reach / 0.4, p.z + out.z * reach)
    return BerthApproach.mouth(game, dock, from, z * 2).position, BerthApproach.mouths[dock.key]
end

--- Send a ship out of the station it has just left, through whatever ships are
--- about.
---@param ship Entity
function BerthApproach.pushOff(ship)
    local rb = ship:get(PhysicsComponents.RigidBody):getRigidBody()
    local _, _, z = halfSizes(ship)
    local bow, speed = rb:getRot():getForward(), z * 2 * LAUNCH_SPEED
    rb:setVelocity(Vec3f(bow.x * speed, bow.y * speed, bow.z * speed))
    BerthApproach.passThrough(ship)
end

--- Hand the helm to the station. False: there is no berth here for this ship.
---@param game Meridian
---@param dock StationDock
---@return boolean
function BerthApproach.begin(game, dock)
    local ship = game.playerShip
    if not ship then return false end
    local capital = CapitalBerths.isCapitalHull()
    if capital and not CapitalBerths.berthForDock(dock) then return false end
    -- The controls go first: letting go of the drive changes the ship's speed
    game:clearArrivalAction()
    game:stopAllHarvesting({ force = true })
    require("Modules.Constructs.Systems.AutoPilotSystem"):disengage(ship)
    require("Modules.Constructs.Systems.TravelDriveSystem"):reset(ship)
    local rb = ship:get(PhysicsComponents.RigidBody):getRigidBody()
    local _, _, z = halfSizes(ship)
    local speed, forward = rb:getSpeed(), rb:getRot():getForward()
    local berth = assert(capital and CapitalBerths.berthForDock(dock) or BerthApproach.mouth(game, dock, rb:getPos(), z * 2))
    local path = BerthApproach.plan(rb:getPos(), forward, speed, berth, z * 2,
        not capital and PACE[game:playerHullClass()] or 1)
    if capital then BerthApproach.fitTo(berth, ship) end
    berth.lane = Vec3f(path.lane.x, path.lane.y, path.lane.z)
    BerthApproach.active = { dock = dock, berth = berth, capital = capital, ship = ship, path = path,
        elapsed = 0, lining = false, handsOff = false, clamped = false, speed = speed }
    rb:setKinematic(true)
    rb:setCollidable(false)
    BerthApproach.ghost = nil
    game.player:setFacing(function() return nil end)
    game:notify(string.format(capital and "%s has the helm: coming alongside the capital berth."
        or "%s has the helm: coming in to dock.", dock.label), MESSAGE_COLOR)
    return true
end

--- Let a ship pass through others until it is clear of them all.
---@param ship Entity
function BerthApproach.passThrough(ship)
    ship:get(PhysicsComponents.RigidBody):getRigidBody():setCollidable(false)
    BerthApproach.ghost = ship
end

--- Make the ship solid again as soon as it overlaps no other: any sooner and
--- the physics would throw the two apart.
---@param game Meridian
local function updateGhost(game)
    local ship = BerthApproach.ghost
    if not ship then return end
    if ship ~= game.playerShip or not ship:isValid() or game.playerDead or game.docked then
        BerthApproach.ghost = nil
        return
    end
    local rb = ship:get(PhysicsComponents.RigidBody):getRigidBody()
    local pos, radius = rb:getPos(), rb:getBoundingRadius()
    for _, record in ipairs(game.npcs and game.npcs.records or {}) do
        if record.entity:isValid() and not game.npcs:isDocked(record)
            and distance(pos, record.body:getPos()) < radius + record.body:getBoundingRadius() then
            return
        end
    end
    BerthApproach.ghost = nil
    -- (the travel drive makes the ship solid itself as it winds down)
    local drive = ship:get(ConstructComponents.TravelDrive)
    if not (drive and drive.phased) then rb:setCollidable(true) end
end

--- Forget the approach (the ship is lost, or the scene goes with it).
---@param game Meridian
function BerthApproach.clear(game)
    local a = BerthApproach.active
    if not a then return end
    BerthApproach.active = nil
    a.berth.lane = nil
    local flight = a.ship:isValid() and a.ship:get(ConstructComponents.ShipFlightControl)
    if flight then flight.helmSpeed = nil end
    if game.player then game.player:setFacing(nil) end
end

--- The pilot takes the helm back: the ship flies on from where it is.
---@param game Meridian
---@param reason string|nil said in the log
function BerthApproach.breakOff(game, reason)
    local a = BerthApproach.active
    if not a then return end
    BerthApproach.clear(game)
    local cmp = a.ship:isValid() and a.ship:get(PhysicsComponents.RigidBody)
    local rb = cmp and cmp:getRigidBody()
    if rb then
        rb:setKinematic(false)
        local bow = rb:getRot():getForward()
        rb:setVelocity(Vec3f(bow.x * a.speed, bow.y * a.speed, bow.z * a.speed))
        rb:setVelocityA(Vec3f(0, 0, 0))
        BerthApproach.passThrough(a.ship)
    end
    if reason then game:notify(reason, { 0.85, 0.75, 0.55 }) end
end

--- Straight to the end of it: the screen fades and the ship is docked.
---@param game Meridian
function BerthApproach.finish(game)
    local a = BerthApproach.active
    if not a or game.dockFade then return end
    game:fadeIntoDock(a.dock, function()
        BerthApproach.clear(game)
        game:autosave()
    end)
end

--- Whether the pilot is asking for the helm back: thrust, pressed anew (what
--- was held as the station took over does not count).
---@param a ActiveBerthing
---@return boolean
local function pilotPushes(a)
    local ShipActions = require("Input.ActionBindings.ShipActions")
    local pushed = math.abs(ShipActions.ThrustZ:get()) + math.abs(ShipActions.ThrustX:get())
        + math.abs(ShipActions.ThrustY:get()) > 0.3
    if not pushed then a.handsOff = true end
    return pushed and a.handsOff
end

--- The holograms draw in on a capital ship that is coming into them, or
--- still lies in one, and open up again behind it.
---@param game Meridian
---@param dt number
local function updateHolograms(game, dt)
    local a = BerthApproach.active
    local ship = game.playerShip
    local cmp = ship and ship:isValid() and ship:get(PhysicsComponents.RigidBody)
    local rb = cmp and cmp:getRigidBody()
    local pos = rb and rb:getPos()
    for _, berth in ipairs(CapitalBerths.berths) do
        local wanted = 0
        if a and a.berth == berth then
            wanted = 1
        elseif berth.fit > 0 and berth.fitAlong and pos and distance(pos, berth.position) < berth.fitAlong * 3 then
            wanted = 1 -- (just undocked: until it is out)
        end
        berth.fit = berth.fit + (wanted - berth.fit) * (1 - math.exp(-1.1 * dt))
        if math.abs(wanted - berth.fit) < 0.002 then berth.fit = wanted end
    end
end

--- Each frame, before the physics step.
---@param game Meridian
---@param dt number
function BerthApproach.update(game, dt)
    updateHolograms(game, dt)
    updateGhost(game)
    local a = BerthApproach.active
    if not a then return end
    local ship = a.ship
    if game.playerDead or game.docked or ship ~= game.playerShip or not ship:isValid() then
        BerthApproach.clear(game)
        return
    end
    if game.dockFade then return end
    if not a.dock.entity:isValid() then
        BerthApproach.breakOff(game, "The station is gone: you have the helm.")
        return
    end
    local refusal = game:dockRefusal(a.dock)
    if refusal then
        BerthApproach.breakOff(game, refusal)
        return
    end
    -- Another order (a course, the travel drive, a jump) or the pilot's own hand
    local drive = ship:get(ConstructComponents.TravelDrive)
    if game.jump or game.jumpDepart or (drive and drive:isActive())
        or require("Modules.Constructs.Systems.AutoPilotSystem"):isActive(ship)
        or (not game:isMapOpen() and pilotPushes(a)) then
        BerthApproach.breakOff(game, "Docking broken off: you have the helm.")
        return
    end

    a.elapsed = a.elapsed + dt
    local rb = ship:get(PhysicsComponents.RigidBody):getRigidBody()
    local was = rb:getPos()
    local place, heading, atRest = BerthApproach.at(a.path, a.elapsed)
    rb:setPos(Position(place.x, place.y, place.z))
    if dt > 0 then a.speed = distance(was, place) / dt end

    -- The bow follows the path, no faster than a capital turns, and comes
    -- round to the lane in time to be true as it reaches the hologram
    local up, lane = a.berth.up, a.path.lane
    if not a.lining then
        local bow = rb:getRot():getForward()
        local off = math.acos(math.max(-1, math.min(1, bow.x * lane.x + bow.y * lane.y + bow.z * lane.z)))
        a.lining = off / (a.path.turnRate * 0.75) + LINE_UP_TIME >= a.path.roundTime - a.elapsed
    end
    if a.lining then heading = lane end
    local ahead = Vec3f(heading.x, heading.y, heading.z)
    if math.abs(ahead:dot(up)) > 0.97 then up = rb:getRot():getUp() end
    local rot, wanted = rb:getRot(), Quat.FromLookUp(ahead, up)
    local dot = math.abs(rot.x * wanted.x + rot.y * wanted.y + rot.z * wanted.z + rot.w * wanted.w)
    local angle = 2 * math.acos(math.min(1, dot))
    if angle > 1e-4 then
        local step = math.min(angle * (1 - math.exp(-TURN_GAIN * a.path.turnRate / TURN_RATE * dt)), a.path.turnRate * dt)
        rb:setRot(rot:slerp(wanted, math.min(1, step / angle)))
    end

    -- Its drives: hard on the way round, a breath of them on the slide in
    local flight = ship:get(ConstructComponents.ShipFlightControl)
    if flight then
        flight.thrustInput = atRest and 0 or (a.elapsed < a.path.roundTime and 0.75 or 0.18)
        flight.boostInput = 0
        flight.helmSpeed = a.speed
    end

    if atRest and not a.clamped then
        a.clamped = true
        if a.capital then game:notify("In the berth: clamps closing.", MESSAGE_COLOR) end
    end
    if a.elapsed >= a.path.roundTime + a.path.slideTime + (a.capital and SETTLE_TIME or 0) then BerthApproach.finish(game) end
end

--- What the interact prompt says meanwhile.
---@param key string
---@return MeridianInteraction|nil
function BerthApproach.prompt(key)
    local a = BerthApproach.active
    if not a then return nil end
    return { kind = "berthing", key = key, position = a.berth.position, label = "Skip to docked",
        sub = a.clamped and "Clamps closing"
            or (a.capital and "Coming alongside" or "Coming in") .. "  ·  thrust to break off",
        subColor = MESSAGE_COLOR }
end

return BerthApproach
