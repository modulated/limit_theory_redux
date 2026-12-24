---Flat Structure-of-Arrays tracking buffers shared by WeaponBattery,
---WeaponTrackingSystem, WeaponSystem/Firing, and headless combat harnesses.
---
---Kept free of engine-only imports and WeaponBattery/WeaponSystem references so
---both runtime systems and lightweight duck-typed test harnesses can allocate
---buffers and materialize fire solutions without circular requires.
local ffi = require("ffi")

---@class (exact) WeaponTrackingBuffers
---@field capacity integer
---@field active boolean
---@field generation integer
---@field weapon WeaponDefinition[]
---@field targetBody (RigidBody|nil)[]
---@field swayBasis (BeamSwayBasis|nil)[]
---@field hasSolution integer[]
---@field aimReady integer[]
---@field modelCode integer[]
---@field hasTargetPointLocal integer[]
---@field hasSwayBasis integer[]
---@field ready integer[]
---@field fireable integer[]
---@field warmTime number[]
---@field srcX number[]
---@field srcY number[]
---@field srcZ number[]
---@field tgtX number[]
---@field tgtY number[]
---@field tgtZ number[]
---@field locX number[]
---@field locY number[]
---@field locZ number[]
---@field aimX number[]
---@field aimY number[]
---@field aimZ number[]
---@field offX number[]
---@field offY number[]
---@field offZ number[]
---@field angX number[]
---@field angY number[]
---@field solTime number[]
---@field solConf number[]
---@field swayPhase number[]
---@field swayTime number[]
---@field pdShotIndices integer[]
---@field planShotIndices integer[]
---@field planShots string[]
---@field pdPlan WeaponFirePlan
---@field firePlan WeaponFirePlan
---@field weaponByMount table<string, WeaponDefinition>
---@field losSrc Position
---@field losTgt Position

---@class (exact) WeaponTrackingBuffersModule
---@field MODEL_NAME_BY_CODE table<integer, string>
---@field allocate fun(mountCount: integer|nil): WeaponTrackingBuffers
---@field ensure fun(state: WeaponBattery, mountCount: integer|nil): WeaponTrackingBuffers
---@field materializeFireSolution fun(buf: WeaponTrackingBuffers|nil, mountIndex: integer): WeaponFireSolution|nil
---@field clearMount fun(buf: WeaponTrackingBuffers, mountIndex: integer, turret: TurretComponent)
local WeaponTrackingBuffers = {}

---@type table<integer, string>
local MODEL_NAME_BY_CODE = {
    [1] = "intercept",
    [2] = "closest-approach",
    [3] = "beam-direct",
}
WeaponTrackingBuffers.MODEL_NAME_BY_CODE = MODEL_NAME_BY_CODE

---Allocate a fresh 43-field Structure-of-Arrays tracking buffer layout for `mountCount` mounts.
---@param mountCount integer|nil
---@return WeaponTrackingBuffers
function WeaponTrackingBuffers.allocate(mountCount)
    local cap = math.max(1, mountCount or 0)
    local size = cap + 1
    ---@type WeaponTrackingBuffers
    return {
        capacity = cap,
        active = false,
        generation = 0,
        weapon = {},
        targetBody = {},
        swayBasis = {},
        hasSolution = ffi.new("uint8_t[?]", size),
        aimReady = ffi.new("uint8_t[?]", size),
        modelCode = ffi.new("uint8_t[?]", size),
        hasTargetPointLocal = ffi.new("uint8_t[?]", size),
        hasSwayBasis = ffi.new("uint8_t[?]", size),
        ready = ffi.new("uint8_t[?]", size),
        fireable = ffi.new("uint8_t[?]", size),
        warmTime = ffi.new("double[?]", size),
        srcX = ffi.new("double[?]", size),
        srcY = ffi.new("double[?]", size),
        srcZ = ffi.new("double[?]", size),
        tgtX = ffi.new("double[?]", size),
        tgtY = ffi.new("double[?]", size),
        tgtZ = ffi.new("double[?]", size),
        locX = ffi.new("double[?]", size),
        locY = ffi.new("double[?]", size),
        locZ = ffi.new("double[?]", size),
        aimX = ffi.new("double[?]", size),
        aimY = ffi.new("double[?]", size),
        aimZ = ffi.new("double[?]", size),
        offX = ffi.new("double[?]", size),
        offY = ffi.new("double[?]", size),
        offZ = ffi.new("double[?]", size),
        angX = ffi.new("double[?]", size),
        angY = ffi.new("double[?]", size),
        solTime = ffi.new("double[?]", size),
        solConf = ffi.new("double[?]", size),
        swayPhase = ffi.new("double[?]", size),
        swayTime = ffi.new("double[?]", size),
        pdShotIndices = {},
        planShotIndices = {},
        planShots = {},
        pdPlan = { shots = {}, nextIndex = 1, startIndex = 1 },
        firePlan = { shots = {}, nextIndex = 1, startIndex = 1 },
        weaponByMount = {},
        losSrc = Position(0, 0, 0),
        losTgt = Position(0, 0, 0),
    }
end

---Ensure `state.trackingBuffers` exists with capacity >= `mountCount`.
---@param state WeaponBattery
---@param mountCount integer|nil
---@return WeaponTrackingBuffers
function WeaponTrackingBuffers.ensure(state, mountCount)
    local cap = math.max(1, mountCount or 0)
    local buf = state.trackingBuffers
    if buf and buf.capacity >= cap then
        return buf
    end
    local newBuf = WeaponTrackingBuffers.allocate(cap)
    state.trackingBuffers = newBuf
    return newBuf
end

---Materialize a WeaponFireSolution table from flat tracking buffers (called only at spawn time or lazy inspection).
---@param buf WeaponTrackingBuffers|nil
---@param mountIndex integer
---@return WeaponFireSolution|nil
function WeaponTrackingBuffers.materializeFireSolution(buf, mountIndex)
    if not buf or not buf.active or buf.hasSolution[mountIndex] == 0 then
        return nil
    end
    local targetPointLocal = nil
    if buf.hasTargetPointLocal[mountIndex] == 1 then
        targetPointLocal = Vec3f(buf.locX[mountIndex], buf.locY[mountIndex], buf.locZ[mountIndex])
    end
    local swayBasis = nil
    if buf.hasSwayBasis[mountIndex] == 1 then
        swayBasis = buf.swayBasis[mountIndex]
    end
    return {
        time = buf.solTime[mountIndex],
        position = Position(buf.aimX[mountIndex], buf.aimY[mountIndex], buf.aimZ[mountIndex]),
        aimOffset = Vec3f(buf.offX[mountIndex], buf.offY[mountIndex], buf.offZ[mountIndex]),
        aimAngles = Vec3f(buf.angX[mountIndex], buf.angY[mountIndex], 0),
        targetPoint = Position(buf.tgtX[mountIndex], buf.tgtY[mountIndex], buf.tgtZ[mountIndex]),
        targetPointLocal = targetPointLocal,
        swayPhase = buf.swayPhase[mountIndex],
        swayTime = buf.swayTime[mountIndex],
        swayBasis = swayBasis,
        confidence = buf.solConf[mountIndex],
        model = MODEL_NAME_BY_CODE[buf.modelCode[mountIndex]] or "intercept",
    }
end

---Reset a mount's tracking state and warm-start timer when it has no target body.
---@param buf WeaponTrackingBuffers
---@param mountIndex integer
---@param turret TurretComponent
function WeaponTrackingBuffers.clearMount(buf, mountIndex, turret)
    turret.ready = false
    turret.fireSolution = nil
    buf.hasSolution[mountIndex] = 0
    buf.aimReady[mountIndex] = 0
    buf.modelCode[mountIndex] = 0
    buf.hasTargetPointLocal[mountIndex] = 0
    buf.hasSwayBasis[mountIndex] = 0
    buf.warmTime[mountIndex] = 0
end

return WeaponTrackingBuffers
