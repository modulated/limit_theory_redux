local PhysicsComponents = require("Modules.Physics.Components")
local ConstructComponents = require("Modules.Constructs.Components")

--- EVE-style RPG turret hit & damage-quality calculation.
---
--- Hit chance is determined by:
---   1. Range vs weapon optimal + falloff
---   2. Target angular velocity (transversal speed / distance) vs turret tracking
---   3. Target size class (signature radius equivalent)
---
--- Returns a hit boolean and EVE-style damage quality multiplier:
---   Miss (0.0x) | Glancing (0.65x) | Hit (1.0x) | Penetrating (1.20x) | Wrecking (1.50x)
---@class TurretHitModel
local TurretHitModel = {}

local SIZE_SIG = {
    [Enums.Target.SizeClass.Small]   = 0.80,
    [Enums.Target.SizeClass.Medium]  = 1.05,
    [Enums.Target.SizeClass.Large]   = 1.45,
    [Enums.Target.SizeClass.Capital] = 2.00,
    small   = 0.80,
    medium  = 1.05,
    large   = 1.45,
    capital = 2.00,
}

local function entityKinematics(entity)
    if not entity or (entity.isValid and not entity:isValid()) then return nil, nil end
    local rbCmp = entity:get(PhysicsComponents.RigidBody)
    local body = rbCmp and rbCmp:getRigidBody()
    if body then
        local vel = body.getVelocity and body:getVelocity() or Vec3f(0, 0, 0)
        return body:getPos(), vel
    end
    local tr = entity:get(PhysicsComponents.Transform)
    return tr and tr:getPos() or nil, Vec3f(0, 0, 0)
end

--- Compute hit probability (0.08 .. 0.96) for a shot from `sourceShip` at `targetEntity`.
---@param sourceShip Entity|nil
---@param targetEntity Entity|nil
---@param weaponRange number|nil
---@param trackingSpeed number|nil rad/s (default 0.9)
---@return number chance
function TurretHitModel.hitChance(sourceShip, targetEntity, weaponRange, trackingSpeed)
    local sPos, sVel = entityKinematics(sourceShip)
    local tPos, tVel = entityKinematics(targetEntity)
    if not sPos or not tPos then return 0.82 end

    local dx = tPos.x - sPos.x
    local dy = tPos.y - sPos.y
    local dz = tPos.z - sPos.z
    local dist = math.sqrt(dx * dx + dy * dy + dz * dz)
    if dist < 1e-4 then return 0.92 end

    local range = math.max(1.5, weaponRange or 3.5)
    local optimal = range * 0.75
    local falloff = math.max(0.5, range * 0.40)
    local rangeExp = 0
    if dist > optimal then
        local over = (dist - optimal) / falloff
        rangeExp = over * over
    end

    -- Transversal (tangential) speed -> angular velocity
    local ux, uy, uz = dx / dist, dy / dist, dz / dist
    local rvx = (tVel.x or 0) - (sVel.x or 0)
    local rvy = (tVel.y or 0) - (sVel.y or 0)
    local rvz = (tVel.z or 0) - (sVel.z or 0)
    local radial = rvx * ux + rvy * uy + rvz * uz
    local tx, ty, tz = rvx - ux * radial, rvy - uy * radial, rvz - uz * radial
    local vTan = math.sqrt(tx * tx + ty * ty + tz * tz)
    local omega = vTan / math.max(dist, 0.35)

    local targetable = targetEntity and targetEntity:get(ConstructComponents.Targetable)
    local sig = SIZE_SIG[targetable and targetable:getSizeClass() or "medium"] or 1.0
    local track = (trackingSpeed or 0.85) * sig
    local trackRatio = omega / math.max(0.05, track)
    local trackExp = trackRatio * trackRatio

    local chance = 0.5 ^ (rangeExp + trackExp)
    -- Clamp so orbiting at optimal feels reliable (~80-95%) and extreme angles can still graze
    return math.max(0.10, math.min(0.95, chance))
end

--- Roll hit & EVE-style quality multiplier.
---@param sourceShip Entity|nil
---@param targetEntity Entity|nil
---@param weaponRange number|nil
---@param trackingSpeed number|nil
---@return boolean hit, number damageMult, string quality
function TurretHitModel.roll(sourceShip, targetEntity, weaponRange, trackingSpeed)
    local chance = TurretHitModel.hitChance(sourceShip, targetEntity, weaponRange, trackingSpeed)
    local r = math.random()
    if r > chance then
        return false, 0.0, "miss"
    end
    local q = r / math.max(1e-6, chance)
    if q < 0.08 then
        return true, 1.50, "wrecking"
    elseif q < 0.35 then
        return true, 1.20, "penetrating"
    elseif q < 0.82 then
        return true, 1.00, "hit"
    else
        return true, 0.65, "glancing"
    end
end

return TurretHitModel
