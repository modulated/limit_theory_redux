local ConstructComponents = require("Modules.Constructs.Components")
local PhysicsComponents = require("Modules.Physics.Components")

--- The player's ship flown by something that is not the player: The Old
--- Pilot's one loop, and The Slingstone's throw (LandmarkScenes). The pilot's
--- stick and thrust do nothing meanwhile; the loop lets go at a touch of the
--- thrust, the throw when it is over.
---@class (exact) StrayHelm
---@field active StrayFlight|nil
---@field THROW { length: number, least: number, time: number }
---@field LOOP { time: number, ships: number, least: number }
---@field course fun(from: LandmarkPoint, dir: LandmarkPoint, solids: LandmarkSolid[], safe: (fun(p: LandmarkPoint): boolean)|nil): LandmarkPoint, number
---@field loopAt fun(loop: StrayLoop, u: number): LandmarkPoint, LandmarkPoint, LandmarkPoint
---@field loopFrom fun(from: LandmarkPoint, ahead: LandmarkPoint, up: LandmarkPoint, radius: number, lab: LandmarkPoint, labRadius: number): StrayLoop
---@field loop fun(game: Meridian, lab: LandmarkPoint, labRadius: number): boolean
---@field throw fun(game: Meridian, solids: LandmarkSolid[], safe: fun(p: LandmarkPoint): boolean): boolean
---@field letGo fun(game: Meridian)
---@field update fun(game: Meridian, dt: number)
local StrayHelm = {
    -- Game units: about half the way from a star to its first planets
    THROW = { length = 7.5e6, least = 1.5e6, time = 20 },
    -- `ships`: the loop's radius in ship lengths
    LOOP = { time = 17, ships = 7, least = 0.16 },
}

--- A circle flown nose first, from its foot and back to it.
---@class (exact) StrayLoop
---@field from LandmarkPoint
---@field ahead LandmarkPoint
---@field up LandmarkPoint towards its middle
---@field over number 1: the ship's own up, -1: its keel, is towards the middle
---@field radius number

---@class (exact) StrayFlight
---@field ship Entity
---@field body RigidBody
---@field elapsed number
---@field loop StrayLoop|nil what it flies; nil: it is thrown
---@field from LandmarkPoint where it took the ship
---@field dir LandmarkPoint|nil thrown: the way
---@field length number|nil thrown: how far
---@field handsOff boolean the pilot has let go of the thrust since it began

---@param e number 0..1
---@return number
local function ease(e)
    e = math.max(0, math.min(1, e))
    return e * e * e * (e * (e * 6 - 15) + 10)
end

---@param x number
---@param y number
---@param z number
---@return LandmarkPoint
local function unit(x, y, z)
    local n = math.max(1e-9, math.sqrt(x * x + y * y + z * z))
    return { x = x / n, y = y / n, z = z / n }
end

--- How far one can go from `from` along `dir` before coming within a solid's
--- reach. One already within a solid's reach is let out of it.
---@param from LandmarkPoint
---@param dir LandmarkPoint
---@param solids LandmarkSolid[]
---@return number
local function run(from, dir, solids)
    ---@type number
    local most = StrayHelm.THROW.length
    for _, s in ipairs(solids) do
        local x, y, z = s.pos.x - from.x, s.pos.y - from.y, s.pos.z - from.z
        local off2, along = x * x + y * y + z * z, x * dir.x + y * dir.y + z * dir.z
        local miss2, clear2 = off2 - along * along, s.clear * s.clear
        if along > 0 and miss2 < clear2 and off2 > clear2 then
            local reach = along - math.sqrt(clear2 - miss2)
            if reach < most then most = reach end
        end
    end
    return most
end

--- Which way and how far a throw goes: the way asked for, or the nearest to
--- it that is long enough and ends somewhere safe.
---@param from LandmarkPoint
---@param dir LandmarkPoint unit
---@param solids LandmarkSolid[]
---@param safe (fun(p: LandmarkPoint): boolean)|nil whether a ship may come out there
---@return LandmarkPoint dir, number length
function StrayHelm.course(from, dir, solids, safe)
    local side = math.abs(dir.y) < 0.95 and unit(-dir.z, 0, dir.x) or { x = 1, y = 0, z = 0 }
    local up = { x = side.y * dir.z - side.z * dir.y, y = side.z * dir.x - side.x * dir.z, z = side.x * dir.y - side.y * dir.x }
    ---@type LandmarkPoint, number
    local best, longest = dir, 0
    for step = 0, 18 do
        local tilt = math.rad(step * 5)
        for turn = 0, step == 0 and 0 or 7 do
            local a = turn * math.pi / 4
            local s, u, f = math.sin(tilt) * math.sin(a), math.sin(tilt) * math.cos(a), math.cos(tilt)
            local way = unit(dir.x * f + side.x * s + up.x * u, dir.y * f + side.y * s + up.y * u, dir.z * f + side.z * s + up.z * u)
            local length = run(from, way, solids)
            local out = { x = from.x + way.x * length, y = from.y + way.y * length, z = from.z + way.z * length }
            if not safe or safe(out) then
                if length >= StrayHelm.THROW.least then return way, length end
                if length > longest then best, longest = way, length end
            end
        end
    end
    return best, longest
end

--- Where the ship is on a loop, its way and its up, `u` of the way round.
---@param loop StrayLoop
---@param u number 0..1
---@return LandmarkPoint place, LandmarkPoint ahead, LandmarkPoint up
function StrayHelm.loopAt(loop, u)
    local a = u * 2 * math.pi
    local c, s = math.cos(a), math.sin(a)
    local p, f, w, r = loop.from, loop.ahead, loop.up, loop.radius
    local rise, on = r * (1 - c), r * s
    return { x = p.x + w.x * rise + f.x * on, y = p.y + w.y * rise + f.y * on, z = p.z + w.z * rise + f.z * on },
        { x = f.x * c + w.x * s, y = f.y * c + w.y * s, z = f.z * c + w.z * s },
        { x = (w.x * c - f.x * s) * loop.over, y = (w.y * c - f.y * s) * loop.over, z = (w.z * c - f.z * s) * loop.over }
end

--- The loop to fly from here: over the top, or under where the lab is in the way.
---@param from LandmarkPoint
---@param ahead LandmarkPoint unit
---@param up LandmarkPoint unit
---@param radius number
---@param lab LandmarkPoint
---@param labRadius number
---@return StrayLoop
function StrayHelm.loopFrom(from, ahead, up, radius, lab, labRadius)
    ---@type StrayLoop|nil
    local best = nil
    ---@type number
    local most = -1
    for _, over in ipairs({ 1, -1 }) do
        ---@type StrayLoop
        local loop = { from = from, ahead = ahead, up = { x = up.x * over, y = up.y * over, z = up.z * over }, over = over, radius = radius }
        ---@type number
        local room = math.huge
        for i = 0, 24 do
            local p = StrayHelm.loopAt(loop, i / 24)
            local d = math.sqrt((p.x - lab.x) ^ 2 + (p.y - lab.y) ^ 2 + (p.z - lab.z) ^ 2) - labRadius
            if d < room then room = d end
        end
        if room > radius * 0.25 then return loop end
        if room > most then best, most = loop, room end
    end
    return best or { from = from, ahead = ahead, up = up, over = 1, radius = radius }
end

--- Take the helm: no autopilot, no drive, nothing to run into.
---@param game Meridian
---@return StrayFlight|nil
local function take(game)
    local ship = game.playerShip
    local cmp = ship and ship:isValid() and ship:get(PhysicsComponents.RigidBody)
    local body = cmp and cmp:getRigidBody()
    if not ship or not body or StrayHelm.active then return nil end
    if game.playerDead or game.docked or game.jump or game.jumpDepart then return nil end
    if require("Modules.Exploration.Managers.BerthApproach").isActive() then return nil end
    game:clearArrivalAction()
    game:stopAllHarvesting({ force = true })
    require("Modules.Constructs.Systems.AutoPilotSystem"):disengage(ship)
    require("Modules.Constructs.Systems.TravelDriveSystem"):reset(ship)
    body:setCollidable(false)
    body:setVelocityA(Vec3f(0, 0, 0))
    game.player:setFacing(function() return nil end)
    local p = body:getPos()
    ---@type StrayFlight
    local flight = { ship = ship, body = body, from = { x = p.x, y = p.y, z = p.z }, elapsed = 0, handsOff = false }
    StrayHelm.active = flight
    return flight
end

--- Fly the ship through one loop where it is.
---@param game Meridian
---@param lab LandmarkPoint
---@param labRadius number
---@return boolean
function StrayHelm.loop(game, lab, labRadius)
    local flight = take(game)
    if not flight then return false end
    local rot = flight.body:getRot()
    local f, u = rot:getForward(), rot:getUp()
    local radius = math.max(StrayHelm.LOOP.least, flight.body:getBoundingRadius() * 2 * StrayHelm.LOOP.ships)
    flight.loop = StrayHelm.loopFrom(flight.from, unit(f.x, f.y, f.z), unit(u.x, u.y, u.z), radius, lab, labRadius)
    flight.body:setKinematic(true)
    return true
end

--- Throw the ship across the system, the way it is going.
---@param game Meridian
---@param solids LandmarkSolid[] what it is kept clear of
---@param safe fun(p: LandmarkPoint): boolean
---@return boolean
function StrayHelm.throw(game, solids, safe)
    local flight = take(game)
    if not flight then return false end
    local v = flight.body:getVelocity()
    local dir, length = StrayHelm.course(flight.from, unit(v.x, v.y, v.z), solids, safe)
    flight.dir, flight.length = dir, length
    return true
end

--- The pilot has the ship again.
---@param game Meridian
function StrayHelm.letGo(game)
    local flight = StrayHelm.active
    if not flight then return end
    StrayHelm.active = nil
    if game.player then game.player:setFacing(nil) end
    if not flight.ship:isValid() then return end
    local control = flight.ship:get(ConstructComponents.ShipFlightControl)
    if control then control.helmSpeed = nil end
    if flight.loop then flight.body:setKinematic(false) end
    flight.body:setCollidable(true)
    flight.body:setVelocity(Vec3f(0, 0, 0))
    flight.body:setVelocityA(Vec3f(0, 0, 0))
end

--- Whether the pilot is asking for the helm: thrust, pressed anew.
---@param flight StrayFlight
---@return boolean
local function touched(flight)
    local ShipActions = require("Input.ActionBindings.ShipActions")
    local pushed = math.abs(ShipActions.ThrustZ:get()) + math.abs(ShipActions.ThrustX:get())
        + math.abs(ShipActions.ThrustY:get()) > 0.3
    if not pushed then flight.handsOff = true end
    return pushed and flight.handsOff
end

--- Each frame in flight.
---@param game Meridian
---@param dt number
function StrayHelm.update(game, dt)
    local flight = StrayHelm.active
    if not flight or dt <= 0 then return end
    local ship, body = flight.ship, flight.body
    if ship ~= game.playerShip or not ship:isValid() or game.playerDead or game.docked or game.jump then
        StrayHelm.letGo(game)
        return
    end
    local drive = ship:get(ConstructComponents.TravelDrive)
    local driving = drive ~= nil and drive:getState() ~= "idle"
    local control = ship:get(ConstructComponents.ShipFlightControl)
    local loop, was = flight.loop, flight.elapsed
    flight.elapsed = was + dt
    if loop then
        if driving or (not game:isMapOpen() and touched(flight)) or flight.elapsed >= StrayHelm.LOOP.time then
            StrayHelm.letGo(game)
            return
        end
        local total = StrayHelm.LOOP.time
        local place, ahead, up = StrayHelm.loopAt(loop, ease(flight.elapsed / total))
        body:setPos(Position(place.x, place.y, place.z))
        body:setRot(Quat.FromLookUp(Vec3f(ahead.x, ahead.y, ahead.z), Vec3f(up.x, up.y, up.z)))
        if control then
            control.thrustInput = 0.75 * math.sin(math.pi * math.min(1, flight.elapsed / total))
            control.helmSpeed = 2 * math.pi * loop.radius * (ease(flight.elapsed / total) - ease(was / total)) / dt
        end
        return
    end
    local dir, length, total = flight.dir, flight.length, StrayHelm.THROW.time
    if not dir or not length or flight.elapsed >= total then
        StrayHelm.letGo(game)
        return
    end
    -- (the drive cannot be charged on the way)
    if driving then require("Modules.Constructs.Systems.TravelDriveSystem"):reset(ship) end
    body:setCollidable(false)
    -- (measured from where it is, so that drag costs it none of the way)
    local p, from = body:getPos(), flight.from
    local gone = (p.x - from.x) * dir.x + (p.y - from.y) * dir.y + (p.z - from.z) * dir.z
    local speed = math.max(0, length * ease(flight.elapsed / total) - gone) / dt
    body:setVelocity(Vec3f(dir.x * speed, dir.y * speed, dir.z * speed))
end

return StrayHelm
