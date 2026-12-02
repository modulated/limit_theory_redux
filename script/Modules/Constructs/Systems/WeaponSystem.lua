---Weapon firing: fire planning, capacitor budgets, aim and shot spawning.
---
---Consumes the targets and aim solutions produced by AIWeaponSystem and
---WeaponTrackingSystem, then decides what fires when: fire modes and burst
---sequences, capacitor reservation/commit per shot, line-of-sight and range
---gates, turret slew limits, and target choice (battery focus vs per-mount).
---Shots are handed to the host state through its spawnProjectile/spawnBeam
---callbacks, which must run ProjectileSystem/BeamSystem afterwards (tick
---order is owned by the host state; see AIWeaponSystem.lua).
---@class WeaponSystem
---@field buildTargetSurface fun(self: WeaponSystem, ...): any
---@field chooseBestTarget fun(self: WeaponSystem, ...): any
---@field selectNearestTarget fun(self: WeaponSystem, ...): any
---@field selectPriorityTarget fun(self: WeaponSystem, ...): any
---@field selectFireMode fun(self: WeaponSystem, ...): any
---@field releaseStateCapacitorReservation fun(self: WeaponSystem, ...): any
---@field sampleTargetPoint fun(self: WeaponSystem, ...): any
---@field targetPointToWorld fun(self: WeaponSystem, ...): any
---@field applyAccuracy fun(self: WeaponSystem, ...): any
---@field aimTurret fun(self: WeaponSystem, ...): any
---@field update fun(self: WeaponSystem, ...): any
---@overload fun(): WeaponSystem
local WeaponSystem = Class("WeaponSystem", function() end)

local ffi = require("ffi")
local WeaponRegistry = require("Shared.Registries.WeaponRegistry")
local WeaponResolver = require("Shared.Content.WeaponResolver")
local PointLightEffectEntity = require("Modules.Constructs.Entities.PointLightEffectEntity")
local PhysicsComponents = require("Modules.Physics.Components")
local RaycastHelper = require("Shared.Helpers.RaycastHelper")
local BeamAimHelper = require("Shared.Helpers.BeamAimHelper")
local WeaponMountSizing = require("Shared.Helpers.WeaponMountSizing")
local NULL_RIGID_BODY = ffi.cast("RigidBody*", nil)
local ROOT_EPSILON = 0.000001

local function clamp(value, minimum, maximum)
    return math.max(minimum, math.min(maximum, value))
end

---@param turret table
---@return table
function WeaponSystem:resolveWeapon(turret)
    assert(turret, "weapon resolution requires a turret")
    local weapon = WeaponResolver:resolve({
        weaponId = turret.weaponId,
        weaponRef = turret.weaponRef,
    })
    if turret.weaponRef and not weapon then
        error("unregistered procedural weapon: "
            .. tostring(turret.weaponRef.canonicalKey), 0)
    end
    assert(weapon, "unregistered weapon: " .. tostring(turret.weaponId))
    return weapon
end

local function wrapAngle(angle)
    while angle > math.pi do
        angle = angle - 2 * math.pi
    end
    while angle < -math.pi do
        angle = angle + 2 * math.pi
    end
    return angle
end

local function stepAngle(current, target, maximumDelta)
    local delta = wrapAngle(target - current)
    if math.abs(delta) <= maximumDelta then
        return target
    end
    return current + (delta > 0 and maximumDelta or -maximumDelta)
end


local Deps = {
    ffi = ffi,
    WeaponRegistry = WeaponRegistry,
    WeaponResolver = WeaponResolver,
    PointLightEffectEntity = PointLightEffectEntity,
    PhysicsComponents = PhysicsComponents,
    RaycastHelper = RaycastHelper,
    BeamAimHelper = BeamAimHelper,
    WeaponMountSizing = WeaponMountSizing,
    NULL_RIGID_BODY = NULL_RIGID_BODY,
    ROOT_EPSILON = ROOT_EPSILON,
    clamp = clamp,
    wrapAngle = wrapAngle,
    stepAngle = stepAngle,
}

for _, modName in ipairs({ "Ballistics", "Capacitor", "Targeting", "Firing" }) do
    require("Modules.Constructs.Systems.WeaponSystem." .. modName)(WeaponSystem, Deps)
end

function WeaponSystem:directionToAngles(direction)
    assert(direction)

    local horizontal = math.sqrt(direction.x * direction.x + direction.z * direction.z)
    if horizontal < ROOT_EPSILON and math.abs(direction.y) < ROOT_EPSILON then
        return 0, 0
    end

    return math.atan2(-direction.x, -direction.z), math.atan2(direction.y, horizontal)
end

return WeaponSystem()
