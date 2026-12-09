local PhysicsComponents   = require("Modules.Physics.Components")
local ConstructComponents = require("Modules.Constructs.Components")

local cachedTravelDrive
local function getTravelDrive()
    if not cachedTravelDrive then
        cachedTravelDrive = require("Modules.Constructs.Systems.TravelDriveSystem")
    end
    return cachedTravelDrive
end

local cachedGravityWell
local function getGravityWell()
    if not cachedGravityWell then
        cachedGravityWell = require("Modules.Physics.Systems.GravityWellSystem")
    end
    return cachedGravityWell
end

local cachedWeaponSystem
local function getWeaponSystem()
    if not cachedWeaponSystem then
        cachedWeaponSystem = require("Modules.Constructs.Systems.WeaponSystem")
    end
    return cachedWeaponSystem
end

--- AutoPilot System — steers a ship toward a target entity or position.
--- Operates on the AutoPilotComponent attached to ship entities.
---@class AutoPilotSystem
---@field arrived Entity|nil the ship whose autopilot just got where it was going
local AutoPilotSystem = {}

--- Engage autopilot to fly toward an entity
---@param shipEntity Entity
---@param targetEntity Entity
---@param arrivalRange number|nil
function AutoPilotSystem:engageEntity(shipEntity, targetEntity, arrivalRange)
    local ap = shipEntity:get(ConstructComponents.AutoPilot)
    if not ap then return end

    local cfg = Config.game.autoPilot or {}
    ap:setActive(true)
    ap:setTargetEntity(targetEntity)
    ap:setTargetPos(nil)
    ap:setArrivalRange(arrivalRange or cfg.arrivalRange or 500)
    -- A range the caller asked for (docking, deploying) is where it stops
    ap._requestedArrival = arrivalRange
    ap._mode = nil
    ap._orbitRange = nil
    ap._orbitNormal = nil
    ap._parentEntity = nil
    ap._localOffsetX = nil
    ap._localOffsetZ = nil
    ap._prevTargetPos = nil
    ap._detourBody = nil
    ap._detourAxis = nil
    ap._detourStall = 0
    ap._detourBestDist = nil
    ap.targetVelX = 0
    ap.targetVelY = 0
    ap.targetVelZ = 0
    ap:setElapsed(0)
    Log.Info("AutoPilot: engaged to %s", tostring(targetEntity))
end

--- Engage autopilot to fly toward a position
---@param shipEntity Entity
---@param pos Position
---@param arrivalRange number|nil
---@param parentEntity Entity|nil Parent entity for tracking (e.g., planet for ring asteroids)
---@param localOffsetX number|nil Local X offset from parent
---@param localOffsetZ number|nil Local Z offset from parent
function AutoPilotSystem:engagePosition(shipEntity, pos, arrivalRange, parentEntity, localOffsetX, localOffsetZ)
    local ap = shipEntity:get(ConstructComponents.AutoPilot)
    if not ap then return end

    local cfg = Config.game.autoPilot or {}
    ap:setActive(true)
    ap:setTargetEntity(nil)
    ap:setTargetPos(pos)
    ap:setArrivalRange(arrivalRange or cfg.arrivalRange or 500)
    ap._requestedArrival = arrivalRange
    ap._mode = nil
    ap._orbitRange = nil
    ap._orbitNormal = nil
    ap:setElapsed(0)
    ap._parentEntity = parentEntity
    ap._localOffsetX = localOffsetX
    ap._localOffsetZ = localOffsetZ
    ap._prevTargetPos = nil
    ap._detourBody = nil
    ap._detourAxis = nil
    ap._detourStall = 0
    ap._detourBestDist = nil
    ap.targetVelX = 0
    ap.targetVelY = 0
    ap.targetVelZ = 0
    Log.Info("AutoPilot: engaged to position")
end

--- Whether the ship's autopilot last stopped because it got there (and not
--- because it was cancelled or gave up); asking clears it.
---@param shipEntity Entity
---@return boolean
function AutoPilotSystem:takeArrival(shipEntity)
    local arrived = self.arrived == shipEntity
    self.arrived = nil
    return arrived
end

--- Disengage autopilot
---@param shipEntity Entity
function AutoPilotSystem:disengage(shipEntity)
    local ap = shipEntity:get(ConstructComponents.AutoPilot)
    if not ap then return end

    if ap:isActive() then
        Log.Info("AutoPilot: disengaged")
    end
    ap:setActive(false)
    ap:setTargetEntity(nil)
    ap:setTargetPos(nil)
    ap._requestedArrival = nil
    ap._mode = nil
    ap._orbitRange = nil
    ap._orbitNormal = nil
    ap._parentEntity = nil
    ap._localOffsetX = nil
    ap._localOffsetZ = nil
    ap._prevTargetPos = nil
    ap._detourBody = nil
    ap._detourAxis = nil
    ap._detourStall = 0
    ap._detourBestDist = nil
    ap.targetVelX = 0
    ap.targetVelY = 0
    ap.targetVelZ = 0
    ap:setElapsed(0)

    -- Reset travel drive through component
    local drive = shipEntity:get(ConstructComponents.TravelDrive)
    if drive then
        drive:setState("idle")
        drive:setCurrentMult(1.0)
        drive:setChargeTime(0)
    end
end

--- Compute the optimal combat orbit radius for `shipEntity` around
--- `targetEntity` based on the shortest fitted weapon's effective range
--- (62% of max range so all mounted guns stay comfortably on target), clamped
--- safely clear of the target's hull.
---@param _shipEntity Entity
---@param targetEntity Entity|nil
---@param battery table|nil WeaponBattery
---@return number
function AutoPilotSystem:optimalOrbitRange(_shipEntity, targetEntity, battery)
    local targetRadius = 0
    if targetEntity and targetEntity:isValid() then
        local tRbCmp = targetEntity:get(PhysicsComponents.RigidBody)
        if tRbCmp and tRbCmp:getRigidBody() then
            targetRadius = tRbCmp:getRigidBody():getBoundingRadius() or 0
        else
            local tTransform = targetEntity:get(PhysicsComponents.Transform)
            if tTransform then targetRadius = tTransform:getScale() or 0 end
        end
    end
    local minClearance = math.max(0.65, targetRadius * 2.5 + 0.35)

    local minWeaponRange = math.huge
    if battery and battery.turrets then
        local WeaponSystem = getWeaponSystem()
        for _, mount in ipairs(battery.turrets) do
            if mount.component then
                local ok, spec = pcall(WeaponSystem.resolveWeapon, WeaponSystem, mount.component)
                if ok and spec and spec.range and spec.range > 0 then
                    minWeaponRange = math.min(minWeaponRange, spec.range)
                end
            end
        end
    end

    if minWeaponRange < math.huge then
        return math.max(minClearance, minWeaponRange * 0.62)
    end
    return math.max(minClearance, 1.8)
end

--- Engage autopilot to orbit a target entity at `orbitRange` (defaults to a
--- comfortable combat/inspection distance scaled to target size).
---@param shipEntity Entity
---@param targetEntity Entity
---@param orbitRange number|nil
function AutoPilotSystem:engageOrbit(shipEntity, targetEntity, orbitRange)
    local ap = shipEntity:get(ConstructComponents.AutoPilot)
    if not ap then return end
    ap:setActive(true)
    ap:setTargetEntity(targetEntity)
    ap:setTargetPos(nil)
    ap:setArrivalRange(0)
    ap._requestedArrival = nil
    ap._mode = "orbit"
    ap._orbitRange = orbitRange
    ap._orbitNormal = { x = 0, y = 1, z = 0 }
    ap._parentEntity = nil
    ap._localOffsetX = nil
    ap._localOffsetZ = nil
    ap._prevTargetPos = nil
    ap._detourBody = nil
    ap._detourAxis = nil
    ap._detourStall = 0
    ap._detourBestDist = nil
    ap.targetVelX = 0
    ap.targetVelY = 0
    ap.targetVelZ = 0
    ap:setElapsed(0)
    Log.Info("AutoPilot: orbiting %s", tostring(targetEntity))
end

--- Is autopilot currently orbiting a target?
---@param shipEntity Entity
---@return boolean
function AutoPilotSystem:isOrbiting(shipEntity)
    local ap = shipEntity and shipEntity:get(ConstructComponents.AutoPilot)
    return ap ~= nil and ap:isActive() and ap._mode == "orbit"
end

--- Is autopilot currently active for this ship?
---@param shipEntity Entity
---@return boolean
function AutoPilotSystem:isActive(shipEntity)
    local ap = shipEntity:get(ConstructComponents.AutoPilot)
    return ap and ap:isActive() or false
end

--- Get target name for HUD display
---@param shipEntity Entity
---@return string
function AutoPilotSystem:getTargetName(shipEntity)
    local ap = shipEntity:get(ConstructComponents.AutoPilot)
    return ap and ap:getTargetName() or ""
end

--- Get distance to autopilot target
---@param shipEntity Entity
---@return number distance, number speed
function AutoPilotSystem:getDistanceAndSpeed(shipEntity)
    local ap = shipEntity:get(ConstructComponents.AutoPilot)
    if not ap or not ap:isActive() then return 0, 0 end

    local rbCmp = shipEntity:get(PhysicsComponents.RigidBody)
    if not rbCmp then return 0, 0 end
    local rb = rbCmp:getRigidBody()
    if not rb then return 0, 0 end

    local shipPos = rb:getPos()
    local speed = rb:getSpeed()

    -- Get target position
    local targetPos = ap:getTargetPos()
    local targetEntity = ap:getTargetEntity()
    if targetEntity then
        local tRbCmp = targetEntity:get(PhysicsComponents.RigidBody)
        if tRbCmp and tRbCmp:getRigidBody() then
            targetPos = tRbCmp:getRigidBody():getPos()
        else
            local tTransform = targetEntity:get(PhysicsComponents.Transform)
            if tTransform then targetPos = tTransform:getPos() end
        end
    end

    if not targetPos then return 0, speed end

    local dx = targetPos.x - shipPos.x
    local dy = targetPos.y - shipPos.y
    local dz = targetPos.z - shipPos.z
    return math.sqrt(dx * dx + dy * dy + dz * dz), speed
end

--- A way round what is in the way. When the straight line from the ship to
--- `target` passes within a planet's, moon's or star's margin (the one the
--- travel drive drops out at, TravelDriveSystem), the first such body along
--- the way and a point beside it to fly at instead: off the body's centre on
--- the side the line already passes, far enough out that the course there
--- clears the margin. Re-planned every frame, the ship curves round the body
--- and makes for the target once the line is clear. The target itself (and a
--- body the target sits right against) does not count: that is where it goes.
---@param ap table the AutoPilot component (keeps the side chosen)
---@param shipPos Position
---@param target Position
---@param targetEntity Entity|nil
---@return Position|nil waypoint, string|nil name of the body
function AutoPilotSystem:detour(ap, shipPos, target, targetEntity)
    local TravelDriveSystem = getTravelDrive()
    local bodies = TravelDriveSystem.bodies or {}
    if #bodies == 0 then return nil end
    local drop = (Config.game.travelDrive or {}).dropOut or {}
    -- Generous clearance well outside TravelDriveSystem's drop-out shell so
    -- high-speed warp curves never clip a planet/star and abort warp.
    local margin = (drop.margin or 0.25) + 0.55
    local tx, ty, tz = target.x - shipPos.x, target.y - shipPos.y, target.z - shipPos.z
    local len = math.sqrt(tx * tx + ty * ty + tz * tz)
    if len < 1e-6 then return nil end
    local ux, uy, uz = tx / len, ty / len, tz / len

    local best, bestAlong, bestC, bestR, bestHard
    for _, b in ipairs(bodies) do
        local isTarget = targetEntity and b.entity and b.entity.id == targetEntity.id
        if not isTarget then
            local pos, radius = TravelDriveSystem.bodyPlace(b.entity)
            if pos and radius > 0 then
                local cx, cy, cz = pos.x - shipPos.x, pos.y - shipPos.y, pos.z - shipPos.z
                local hard = radius * (1 + margin)
                -- A target close by the body (a gate in its orbit): only its
                -- surface is in the way
                local gx, gy, gz = target.x - pos.x, target.y - pos.y, target.z - pos.z
                if gx * gx + gy * gy + gz * gz < hard * hard then hard = radius * 1.05 end
                -- Setting off from inside the margin: only a path into it counts
                if cx * cx + cy * cy + cz * cz < hard * hard then hard = radius * 1.02 end
                local along = cx * ux + cy * uy + cz * uz
                if along > 0 and along < len + radius then
                    local px, py, pz = cx - ux * along, cy - uy * along, cz - uz * along
                    local miss = math.sqrt(px * px + py * py + pz * pz)
                    if miss < hard and (not bestAlong or along < bestAlong) then
                        best, bestAlong, bestC, bestR, bestHard = b, along, pos, radius, hard
                    end
                end
            end
        end
    end
    if not best then
        ap._detourBody, ap._detourAxis = nil, nil
        return nil
    end

    -- Which way round: toward where the line already passes. Kept as the
    -- axis of the turn while the same body is in the way, so the ship goes
    -- on round the same way however it has turned (a fixed "side" lines up
    -- with the ship-to-body line once the ship is over the top, and is lost)
    local W = bestHard * 1.35
    local ex, ey, ez = bestC.x - shipPos.x, bestC.y - shipPos.y, bestC.z - shipPos.z
    local d = math.sqrt(ex * ex + ey * ey + ez * ez)
    ex, ey, ez = ex / d, ey / d, ez / d -- ship -> body
    local key = tostring(best.entity.id)
    local axis = ap._detourBody == key and ap._detourAxis or nil
    if not axis then
        local px, py, pz = ux * bestAlong - (bestC.x - shipPos.x),
            uy * bestAlong - (bestC.y - shipPos.y),
            uz * bestAlong - (bestC.z - shipPos.z)
        local pl = math.sqrt(px * px + py * py + pz * pz)
        if pl < bestR * 1e-3 then
            -- Straight through the middle: over the top (square to the
            -- line, toward +y, else +x)
            local qx, qy, qz = 0, 1, 0
            if math.abs(uy) > 0.9 then qx, qy, qz = 1, 0, 0 end
            local q = qx * ux + qy * uy + qz * uz
            px, py, pz = qx - ux * q, qy - uy * q, qz - uz * q
            pl = math.sqrt(px * px + py * py + pz * pz)
        end
        px, py, pz = px / pl, py / pl, pz / pl
        -- axis = (body -> ship) x side
        local rx, ry, rz = -ex, -ey, -ez
        local ax, ay, az = ry * pz - rz * py, rz * px - rx * pz, rx * py - ry * px
        local al = math.sqrt(ax * ax + ay * ay + az * az)
        if al < 1e-9 then return nil end
        axis = { x = ax / al, y = ay / al, z = az / al }
        ap._detourBody, ap._detourAxis = key, axis
    end
    -- The way round from here: axis x (body -> ship)
    local rx, ry, rz = -ex, -ey, -ez
    local fx = axis.y * rz - axis.z * ry
    local fy = axis.z * rx - axis.x * rz
    local fz = axis.x * ry - axis.y * rx
    local fl = math.sqrt(fx * fx + fy * fy + fz * fz)
    if fl < 1e-9 then return nil end
    fx, fy, fz = fx / fl, fy / fl, fz / fl
    local px, py, pz
    if d > W then
        local cosA = W / d
        local sinA = math.sqrt(math.max(0, 1 - cosA * cosA))
        -- From the body's centre: back toward the ship turned toward the side
        px = W * (-ex * cosA + fx * sinA)
        py = W * (-ey * cosA + fy * sinA)
        pz = W * (-ez * cosA + fz * sinA)
    else
        -- On the sphere (or inside it): a short step on round it. A point a
        -- quarter turn on would be a chord cutting back in through the body.
        local step = 0.35
        px = W * (-ex * math.cos(step) + fx * math.sin(step))
        py = W * (-ey * math.cos(step) + fy * math.sin(step))
        pz = W * (-ez * math.cos(step) + fz * math.sin(step))
    end
    return Position(bestC.x + px, bestC.y + py, bestC.z + pz),
        require("Modules.CelestialObjects.Managers.CelestialNames"):of(best.entity, best.kind)
end

--- How far the ship can go toward `target` before it enters a planet's,
--- moon's or star's drop-out margin (where the travel drive cuts out): the
--- end of the warp leg. nil when the way is clear to the target; 0 when the
--- ship is already inside one and heading further in. The target body
--- itself does not count.
---@param shipPos Position
---@param target Position
---@param targetEntity Entity|nil
---@return number|nil
function AutoPilotSystem:marginEntry(shipPos, target, targetEntity)
    local TravelDriveSystem = getTravelDrive()
    local margin = (((Config.game.travelDrive or {}).dropOut or {}).margin or 0.25)
    local tx, ty, tz = target.x - shipPos.x, target.y - shipPos.y, target.z - shipPos.z
    local len = math.sqrt(tx * tx + ty * ty + tz * tz)
    if len < 1e-6 then return nil end
    local ux, uy, uz = tx / len, ty / len, tz / len
    local nearest
    for _, b in ipairs(TravelDriveSystem.bodies or {}) do
        if not (targetEntity and b.entity and b.entity.id == targetEntity.id) then
            local pos, radius = TravelDriveSystem.bodyPlace(b.entity)
            if pos and radius > 0 then
                local safe = radius * (1 + margin)
                local cx, cy, cz = pos.x - shipPos.x, pos.y - shipPos.y, pos.z - shipPos.z
                local distSq = cx * cx + cy * cy + cz * cz
                local along = cx * ux + cy * uy + cz * uz
                if distSq < safe * safe then
                    -- Inside it already: it matters only if heading in
                    if along > 0 then return 0 end
                else
                    local missSq = distSq - along * along
                    if along > 0 and missSq < safe * safe then
                        local entry = along - math.sqrt(safe * safe - missSq)
                        if entry < len and (not nearest or entry < nearest) then nearest = entry end
                    end
                end
            end
        end
    end
    return nearest
end

function AutoPilotSystem:update(dt, shipEntity)
    if not shipEntity then return end

    local ap = shipEntity:get(ConstructComponents.AutoPilot)
    if not ap or not ap:isActive() then return end

    local rbCmp = shipEntity:get(PhysicsComponents.RigidBody)
    if not rbCmp then self:disengage(shipEntity); return end
    local rb = rbCmp:getRigidBody()
    if not rb then self:disengage(shipEntity); return end

    -- Get target position
    local targetEntity = ap:getTargetEntity()
    local targetPos = ap:getTargetPos()
    if targetEntity then
        local tRbCmp = targetEntity:get(PhysicsComponents.RigidBody)
        if tRbCmp and tRbCmp:getRigidBody() then
            targetPos = tRbCmp:getRigidBody():getPos()
        else
            local tTransform = targetEntity:get(PhysicsComponents.Transform)
            if tTransform then targetPos = tTransform:getPos() end
        end
    end

    -- Recompute position from parent + local offset (for orbiting targets)
    if ap._parentEntity and ap._localOffsetX then
        local pRb = ap._parentEntity:get(PhysicsComponents.RigidBody)
        if pRb and pRb:getRigidBody() then
            local pp = pRb:getRigidBody():getPos()
            targetPos = Position(pp.x + ap._localOffsetX, pp.y, pp.z + ap._localOffsetZ)
            ap:setTargetPos(targetPos)
        end
    end

    if not targetPos then self:disengage(shipEntity); return end

    local shipPos = rb:getPos()
    local speed = rb:getSpeed()

    -- Compute target velocity from position delta (works for kinematic bodies moved by setPos)
    if ap._prevTargetPos and dt > 0 then
        local tVelX = (targetPos.x - ap._prevTargetPos.x) / dt
        local tVelY = (targetPos.y - ap._prevTargetPos.y) / dt
        local tVelZ = (targetPos.z - ap._prevTargetPos.z) / dt
        -- Smooth velocity (low-pass filter to reduce jitter)
        local s = math.min(1, 5 * dt)
        ap.targetVelX = ap.targetVelX + (tVelX - ap.targetVelX) * s
        ap.targetVelY = ap.targetVelY + (tVelY - ap.targetVelY) * s
        ap.targetVelZ = ap.targetVelZ + (tVelZ - ap.targetVelZ) * s
    end
    ap._prevTargetPos = Position(targetPos.x, targetPos.y, targetPos.z)

    -- Quick distance check for approach mode
    local qdx = targetPos.x - shipPos.x
    local qdy = targetPos.y - shipPos.y
    local qdz = targetPos.z - shipPos.z
    local quickDist = math.sqrt(qdx*qdx + qdy*qdy + qdz*qdz)

    -- Lead prediction: aim where target WILL BE when we arrive
    -- Skip leading when close (within 5000 units) or inside any gravity well — fly direct
    local GravityWellSystem = getGravityWell()
    local closeApproach = quickDist < 5000
    local inGravityWell = GravityWellSystem:getZoneType() ~= "openSpace"
    local inTargetZone = closeApproach or inGravityWell

    local interceptPos = targetPos
    local tSpeed = math.sqrt(ap.targetVelX^2 + ap.targetVelY^2 + ap.targetVelZ^2)
    if tSpeed > 0.1 and not inTargetZone then
        -- Use expected cruise speed for ETA, not current speed
        -- Cruise = base flight speed × zone max drive multiplier
        local maxDriveMult = GravityWellSystem:getMaxDriveSpeed()
        local cfg = Config.game.shipFlight
        local baseCruise = cfg.thrustForward / (rb:getMass() * cfg.linearDrag)
        local expectedSpeed = math.max(speed, baseCruise * maxDriveMult * 0.5)

        local tdx = targetPos.x - shipPos.x
        local tdy = targetPos.y - shipPos.y
        local tdz = targetPos.z - shipPos.z
        local currentDist = math.sqrt(tdx*tdx + tdy*tdy + tdz*tdz)
        local eta = currentDist / math.max(1, expectedSpeed)

        -- Two-pass refinement
        for _ = 1, 2 do
            local lx = targetPos.x + ap.targetVelX * eta
            local ly = targetPos.y + ap.targetVelY * eta
            local lz = targetPos.z + ap.targetVelZ * eta
            local ldx = lx - shipPos.x
            local ldy = ly - shipPos.y
            local ldz = lz - shipPos.z
            eta = math.sqrt(ldx*ldx + ldy*ldy + ldz*ldz) / math.max(1, expectedSpeed)
        end

        -- Blend lead prediction: full lead when far, direct approach when close
        local leadBlend = math.min(1.0, currentDist / math.max(1, speed * 30))  -- fade over 30s travel

        interceptPos = Position(
            targetPos.x + ap.targetVelX * eta * leadBlend,
            targetPos.y + ap.targetVelY * eta * leadBlend,
            targetPos.z + ap.targetVelZ * eta * leadBlend)
    end

    -- Distance to ACTUAL target (for arrival check + drive decel)
    local actualTargetPos = ap._prevTargetPos or targetPos

    -- Unreachable target check: if the destination (e.g. a ship) lies inside
    -- a celestial body other than the target itself, cancel cleanly instead
    -- of endlessly orbiting the planet in warp.
    do
        local TravelDriveSystem = getTravelDrive()
        for _, b in ipairs(TravelDriveSystem.bodies or {}) do
            if b.entity ~= targetEntity then
                local bPos, bRadius = TravelDriveSystem.bodyPlace(b.entity)
                if bPos and bRadius > 0 then
                    local bx = actualTargetPos.x - bPos.x
                    local by = actualTargetPos.y - bPos.y
                    local bz = actualTargetPos.z - bPos.z
                    if (bx * bx + by * by + bz * bz) < (bRadius * 1.12) ^ 2 then
                        self:disengage(shipEntity)
                        if Meridian then
                            Meridian.course = nil
                            Meridian.pendingDock = nil
                            if Meridian.notify then
                                Meridian:notify("Unable to navigate toward target", { 1.0, 0.4, 0.3 })
                            end
                        end
                        return
                    end
                end
            end
        end
    end

    local adx = actualTargetPos.x - shipPos.x
    local ady = actualTargetPos.y - shipPos.y
    local adz = actualTargetPos.z - shipPos.z
    local actualDist = math.sqrt(adx * adx + ady * ady + adz * adz)

    -- Store nav data on component for map/HUD
    ap.interceptPos = interceptPos
    ap.distance = actualDist
    ap.eta = speed > 1 and actualDist / speed or 0

    -- Use actual distance for arrival/drive logic, intercept for steering
    local dist = actualDist

    -- Navigate toward intercept point
    targetPos = interceptPos

    -- Get target radius for safe distance
    local targetRadius = 0
    if targetEntity then
        local tRbCmp = targetEntity:get(PhysicsComponents.RigidBody)
        if tRbCmp and tRbCmp:getRigidBody() then
            targetRadius = tRbCmp:getRigidBody():getBoundingRadius()
        else
            local tTransform = targetEntity:get(PhysicsComponents.Transform)
            if tTransform then targetRadius = tTransform:getScale() end
        end
    end

    -- Safe arrival distance: 1.5x object radius, at least `minStandOff`.
    -- (It was at least 50 units, which at 10 km a unit is 500 km: any ship,
    -- rock or station nearer than that counted as reached on the first
    -- frame, and the autopilot let go without moving.)
    -- ...unless the caller asked to come closer than that: a dock must end
    -- within docking range, a deploy at its slot
    local minStandOff = (Config.game.autoPilot or {}).minStandOff or 0.5
    local safeRange = math.max(minStandOff, targetRadius * 1.5)
    if ap._requestedArrival and ap._requestedArrival > 0 then
        safeRange = math.min(safeRange, ap._requestedArrival)
    end

    local isOrbit = ap._mode == "orbit"
    local orbitRange = isOrbit and (ap._orbitRange or math.max(1.5, targetRadius * 2.8)) or nil

    -- Arrival check (orbit mode stays engaged and circles the target; approach
    -- mode waits until the ship has decelerated out of warp before snapping in)
    local cfg = Config.game.shipFlight
    local vel = rb:getVelocity()
    speed = rb:getSpeed()
    local driveCmp = shipEntity:get(ConstructComponents.TravelDrive)
    local driving = driveCmp and driveCmp:isActive()
    if not isOrbit and dist < safeRange then
        local maxArrivalSpeed = (cfg.maxSpeedGame or 1.0) * 2.5
        if (not driving and speed <= maxArrivalSpeed) or dist < safeRange * 0.45 then
            Log.Info("AutoPilot: arrived at destination (dist=%.0f, safe=%.0f)", dist, safeRange)
            self:disengage(shipEntity)
            self.arrived = shipEntity
            return
        end
    end

    local rot = rb:getRot()
    local fwd = rot:getForward()
    local rt  = rot:getRight()
    local up  = rot:getUp()

    -- Get target body's velocity — skip inside gravity wells (GravityWellSystem handles matching)
    local targetVelX, targetVelY, targetVelZ = 0, 0, 0
    if targetEntity and not inTargetZone then
        local tRbCmp = targetEntity:get(PhysicsComponents.RigidBody)
        if tRbCmp and tRbCmp:getRigidBody() then
            local tVel = tRbCmp:getRigidBody():getVelocity()
            targetVelX, targetVelY, targetVelZ = tVel.x, tVel.y, tVel.z
        end
    end

    -- Something big in the way: steer round it (the speed still goes by the
    -- distance to the target, so the ship does not brake at the detour)
    local waypoint, around = self:detour(ap, shipPos, targetPos, targetEntity)
    ap.detourPos, ap.detourAround = waypoint, around
    if waypoint then
        if not ap._detourBestDist or dist < ap._detourBestDist - 0.5 then
            ap._detourBestDist = dist
            ap._detourStall = 0
        else
            ap._detourStall = (ap._detourStall or 0) + dt
            if ap._detourStall > 14.0 then
                self:disengage(shipEntity)
                if Meridian then
                    Meridian.course = nil
                    Meridian.pendingDock = nil
                    if Meridian.notify then
                        Meridian:notify("Unable to navigate toward target", { 1.0, 0.4, 0.3 })
                    end
                end
                return
            end
        end
        targetPos = waypoint
    else
        ap._detourStall = 0
        ap._detourBestDist = nil
    end

    -- Compute DESIRED VELOCITY
    local desVelX, desVelY, desVelZ
    if isOrbit and not waypoint and dist < orbitRange * 2.5 then
        -- Smooth tangential orbit around the target at `orbitRange`
        local rx, ry, rz = shipPos.x - actualTargetPos.x, shipPos.y - actualTargetPos.y, shipPos.z - actualTargetPos.z
        local rLen = math.sqrt(rx * rx + ry * ry + rz * rz)
        if rLen < 1e-6 then rx, ry, rz, rLen = 1, 0, 0, 1 end
        local ux, uy, uz = rx / rLen, ry / rLen, rz / rLen

        local n = ap._orbitNormal or { x = 0, y = 1, z = 0 }
        local dot = math.abs(ux * n.x + uy * n.y + uz * n.z)
        local nx, ny, nz = n.x, n.y, n.z
        if dot > 0.92 then nx, ny, nz = 1, 0, 0 end
        -- Tangent = normalize(n x u)
        local tx = ny * uz - nz * uy
        local ty = nz * ux - nx * uz
        local tz = nx * uy - ny * ux
        local tLen = math.sqrt(tx * tx + ty * ty + tz * tz)
        if tLen < 1e-6 then tx, ty, tz, tLen = 0, 0, 1, 1 end
        tx, ty, tz = tx / tLen, ty / tLen, tz / tLen

        -- Blend radial correction so the ship curves smoothly onto the orbit ring
        local radErr = Math.Clamp((rLen - orbitRange) / math.max(orbitRange * 0.55, 0.5), -1.0, 1.0)
        local bx, by, bz = tx - ux * radErr, ty - uy * radErr, tz - uz * radErr
        local bLen = math.sqrt(bx * bx + by * by + bz * bz)
        if bLen < 1e-6 then bx, by, bz, bLen = tx, ty, tz, 1 end
        bx, by, bz = bx / bLen, by / bLen, bz / bLen

        local orbitSpeed = (cfg.maxSpeedGame or 1.0) * 0.78
        desVelX = bx * orbitSpeed + ap.targetVelX
        desVelY = by * orbitSpeed + ap.targetVelY
        desVelZ = bz * orbitSpeed + ap.targetVelZ
    else
        -- Direction to intercept point (for steering)
        local steerDx = targetPos.x - shipPos.x
        local steerDy = targetPos.y - shipPos.y
        local steerDz = targetPos.z - shipPos.z
        local steerDist = math.sqrt(steerDx*steerDx + steerDy*steerDy + steerDz*steerDz)
        if steerDist < 1e-6 then steerDist = 1e-6 end
        local dirX, dirY, dirZ = steerDx / steerDist, steerDy / steerDist, steerDz / steerDist

        -- Desired speed: deceleration curve
        local maxDecel = cfg.thrustForward / rb:getMass()
        local stopRef = isOrbit and orbitRange or safeRange
        local brakingDist = math.max(0, dist - stopRef)
        local desiredApproachSpeed = math.min(
            math.sqrt(2.0 * maxDecel * 0.5 * brakingDist),
            dist * 0.5
        )
        desVelX = dirX * desiredApproachSpeed + targetVelX
        desVelY = dirY * desiredApproachSpeed + targetVelY
        desVelZ = dirZ * desiredApproachSpeed + targetVelZ
    end

    -- Velocity error
    local errX = desVelX - vel.x
    local errY = desVelY - vel.y
    local errZ = desVelZ - vel.z
    local errLen = math.sqrt(errX * errX + errY * errY + errZ * errZ)

    -- Apply force to correct velocity error
    if driving then
        -- Under travel drive (which thrusts forward on its own): only nudge,
        -- as this always has
        if errLen > 0.1 then
            local corrX = errX / errLen
            local corrY = errY / errLen
            local corrZ = errZ / errLen
            local desiredDecel = math.min(errLen, speed * 0.5)
            local forceScale = desiredDecel * rb:getMass()
            rb:applyForce(Vec3f(corrX * forceScale, corrY * forceScale, corrZ * forceScale))
        end
    else
        -- Under the ship's own engines. The nudge above is proportional to
        -- the speed the ship already has, so from a standstill it gave no
        -- force at all, and never enough to beat the drag: the autopilot
        -- turned the ship toward its target and sat there. Now: close the
        -- velocity error in about half a second, plus the force that holds
        -- the wanted velocity against the drag, within what the engines give.
        local flightCfg = Config.game.shipFlight
        local ShipFlightSystem = require("Modules.Constructs.Systems.ShipFlightSystem")
        local mass = rb:getMass()
        local drag = flightCfg.linearDrag or 0
        local response = 6.0
        local fx = mass * (errX * response + drag * desVelX)
        local fy = mass * (errY * response + drag * desVelY)
        local fz = mass * (errZ * response + drag * desVelZ)
        local fLen = math.sqrt(fx * fx + fy * fy + fz * fz)
        local maxForce = flightCfg.thrustForward * ShipFlightSystem:thrustScale(shipEntity)
        if fLen > maxForce then
            local k = maxForce / fLen
            fx, fy, fz = fx * k, fy * k, fz * k
        end
        if fLen > 1e-9 then rb:applyForce(Vec3f(fx, fy, fz)) end
    end

    -- Steering: point ship toward desired velocity direction
    local desVelLen = math.sqrt(desVelX * desVelX + desVelY * desVelY + desVelZ * desVelZ)
    if desVelLen > 1 then
        local courseX = desVelX / desVelLen
        local courseY = desVelY / desVelLen
        local courseZ = desVelZ / desVelLen

        local crossX = fwd.y * courseZ - fwd.z * courseY
        local crossY = fwd.z * courseX - fwd.x * courseZ
        local crossZ = fwd.x * courseY - fwd.y * courseX

        local yawError   = Math.Clamp(-(up.x * crossX + up.y * crossY + up.z * crossZ) * 3, -1, 1)
        local pitchError = Math.Clamp((rt.x * crossX + rt.y * crossY + rt.z * crossZ) * 3, -1, 1)

        -- Turned at a rate, like manual flight (ShipFlightSystem: torque
        -- through a guessed inertia ran away on a long hull)
        require("Modules.Constructs.Systems.ShipFlightSystem"):steer(shipEntity, pitchError, yawError, dt)
    end

    -- Smart travel drive: unified ease-in / cruise / ease-out speed profile
    local drive = shipEntity:get(ConstructComponents.TravelDrive)
    if drive then
        local autoPilotCfg = Config.game.autoPilot or {}
        local travelDriveDelay = autoPilotCfg.travelDriveDelay or 5.0
        local enableTravelDrive = autoPilotCfg.enableTravelDrive ~= false
        local zoneMax = GravityWellSystem:getMaxDriveSpeed()

        -- Leave ~3.5 seconds of sublight flight between warp drop-out and the
        -- arrival/docking radius so the ship exits warp cleanly ahead of target.
        local stopRef = isOrbit and orbitRange or safeRange
        local drag = math.max(cfg.linearDrag or 2.0, 0.2)
        local baseSpeed = math.max(0.1, cfg.maxSpeedGame or 0.5)
        local sublightGlideTime = 3.5
        local dropOutDist = math.max(stopRef + baseSpeed * sublightGlideTime, stopRef * 2.5, 2.0)
        local driveEngageDist = math.max(dropOutDist * 2.5, 10.0)

        -- The warp leg ends where the way to the target enters a planet's
        -- drop-out margin (a gate orbiting close in): the drive winds down
        -- before it and is not engaged again past it, so it does not cut
        -- out there, re-engage, and cut out again
        local driveDist = dist
        if not waypoint then
            local entry = self:marginEntry(shipPos, actualTargetPos, targetEntity)
            if entry then driveDist = math.min(dist, entry) end
        end

        local remWarpDist = math.max(0, driveDist - dropOutDist)

        -- Cruise cap: scales smoothly with trip distance so interplanetary legs
        -- complete in ~12-18s without ever exceeding open-space limits.
        local cruiseMax = zoneMax
        if GravityWellSystem:getZoneType() == "openSpace" and remWarpDist > 0 then
            local targetCruiseMult = remWarpDist / (baseSpeed * 10.0)
            cruiseMax = math.max(cruiseMax, math.min(5e8, targetCruiseMult))
        end
        if waypoint then
            cruiseMax = math.min(cruiseMax, math.max(3.0, zoneMax * 0.35))
        end

        -- 1. Smooth log-space ease-in (cubic smoothstep over 4.5s)
        local activeTime = drive:getActiveTime() or 0
        local rampT = Math.Clamp(activeTime / 4.5, 0, 1)
        local easeIn = rampT * rampT * (3.0 - 2.0 * rampT)
        local easeInMult = (cruiseMax > 1.0) and (cruiseMax ^ easeIn) or 1.0

        -- 2. Physics-safe ease-out deceleration envelope:
        --    v_decel(s) = baseSpeed + s * (drag * 0.28)
        --    Required decel rate (0.28 * drag) is ~3.5x below drag alone (1.0 * drag),
        --    guaranteeing smooth, zero-overshoot deceleration from any speed (>50c)
        --    right down to sublight at dropOutDist.
        local targetWarpSpeed = baseSpeed + remWarpDist * (drag * 0.28)
        local decelMult = math.max(1.0, targetWarpSpeed / baseSpeed)

        local desiredMult = (remWarpDist > 0) and math.max(1.0, math.min(cruiseMax, easeInMult, decelMult)) or 1.0

        -- A margin ahead: off before the drive's own look-ahead would cut it
        local nearMargin = false
        if driveDist < dist then
            local dropCfg = (Config.game.travelDrive or {}).dropOut or {}
            local stopDist = speed * (1.5 / drag + (dropCfg.reaction or 0.4)) * 1.3
            nearMargin = driveDist < math.max(stopDist, dropOutDist)
        end

        if drive:isActive() then
            if driveDist <= dropOutDist or nearMargin then
                ap.warpTargetMult = nil
                drive:setState("decelerating")
            else
                -- Publish authoritative target multiplier so TravelDriveSystem
                -- tracks this ease-in/cruise/ease-out curve instead of ramping past it.
                ap.warpTargetMult = desiredMult
                ap.warpBaseSpeed = baseSpeed
            end
        else
            ap.warpTargetMult = nil
        end

        -- Engage drive when far enough and after delay
        local elapsed = ap:getElapsed() + dt
        ap:setElapsed(elapsed)

        -- Not toward a planet: the drive would only drop out again (the
        -- course is round anything in the way, so this waits for the turn)
        local headingClear = true
        if desVelLen > 1e-9 then
            local course = Vec3f(desVelX / desVelLen, desVelY / desVelLen, desVelZ / desVelLen)
            local f = rb:getRot():getForward()
            headingClear = (f.x * course.x + f.y * course.y + f.z * course.z) > 0.97
        end
        if enableTravelDrive and elapsed > travelDriveDelay and driveDist > driveEngageDist
            and headingClear and not nearMargin then
            if not drive:isActive() and drive:getState() == "idle" then
                drive:setState("charging")
                drive:setChargeTime(0)
            end
        end
    else
        ap:setElapsed(ap:getElapsed() + dt)
    end
end

return AutoPilotSystem
