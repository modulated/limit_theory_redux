local Component = require("Core.ECS.Component")
local StateMachine = require("Shared.Helpers.StateMachine")

---@enum AutoPilotMode
local AutoPilotMode = {
    Idle     = "idle",
    Approach = "approach",
    Orbit    = "orbit",
}

local MODE_TRANSITIONS = {
    [AutoPilotMode.Idle]     = { [AutoPilotMode.Approach] = true, [AutoPilotMode.Orbit] = true },
    [AutoPilotMode.Approach] = { [AutoPilotMode.Idle] = true, [AutoPilotMode.Orbit] = true },
    [AutoPilotMode.Orbit]    = { [AutoPilotMode.Idle] = true, [AutoPilotMode.Approach] = true },
}

---@param self AutoPilotComponent
local function initAutoPilotComponent(self)
    self:setComponentName("AutoPilot")

    self._fsm          = StateMachine.new("AutoPilot", AutoPilotMode.Idle, MODE_TRANSITIONS)
    self._active       = false
    self._targetEntity = nil
    self._targetPos    = nil     -- Position (f64)
    self._arrivalRange = 0
    self._elapsed      = 0
    self._localOffsetX = nil     -- for tracking targets on orbiting bodies
    self._localOffsetZ = nil
    self._parentEntity = nil

    -- Computed nav data (written by AutoPilotSystem, read by map/HUD)
    self.interceptPos  = nil     -- predicted intercept position
    self.distance      = 0       -- distance to target
    self.eta           = 0       -- estimated time of arrival (seconds)
    self._etaAge       = nil     -- seconds since the eta was worked out
    self.targetVelX    = 0       -- computed target velocity
    self.targetVelY    = 0
    self.targetVelZ    = 0
    self._prevTargetPos = nil    -- for velocity computation
end

--- What tells the autopilot it is getting nowhere (AutoPilotSystem.gettingNowhere).
---@class (exact) StuckWatch
---@field _stuckBest number|nil the least there has been left to go on the engines
---@field _stuckTime number|nil seconds since that got any less
---@field _bumpAge number|nil seconds since the ship touched something

---@class (exact) AutoPilotComponent: Component, StuckWatch
---@field _fsm StateMachine
---@field _active boolean
---@field _targetEntity Entity|nil
---@field _targetPos Position|nil
---@field _arrivalRange number
---@field _requestedArrival number|nil
---@field _elapsed number
---@field _mode string|nil
---@field _orbitRange number|nil
---@field _orbitNormal { x: number, y: number, z: number }|Vec3f|nil
---@field _localOffsetX number|nil
---@field _localOffsetZ number|nil
---@field _parentEntity Entity|nil
---@field _prevTargetPos Position|nil
---@field path FlightPathPlan|nil the way round what is between the ship and its target
---@field _nearby { balls: SidestepBall[], age: number, target: Position, ship: Position }|nil the rocks and stations to go round
---@field _wasRouted boolean|nil it has turned to miss one of them already
---@field _walled number|nil how far from the target they start, when there is no way in between them
---@field _pathAge number|nil seconds since the straight line was last looked at
---@field _pathBest number|nil the least there has been left to go along it
---@field _pathStall number|nil seconds since that got any less
---@field interceptPos Position|nil
---@field distance number
---@field eta number
---@field _etaAge number|nil
---@field _avoid SidestepBall[]|nil the things being passed
---@field targetVelX number
---@field targetVelY number
---@field targetVelZ number
---@field warpTargetMult number|nil
---@field warpBaseSpeed number|nil
---@field Mode table<string, AutoPilotMode>
local AutoPilotComponent = Subclass("AutoPilotComponent", Component, initAutoPilotComponent)

---@class (exact) AutoPilotComponent
---@overload fun(): AutoPilotComponent

AutoPilotComponent.Mode = AutoPilotMode

--- Clear transient flight/detour/avoidance/warp state whenever switching modes
--- or disengaging so stale state never leaks across autopilot engagements.
function AutoPilotComponent:clearFlightState()
    self._targetEntity = nil
    self._targetPos = nil
    self._requestedArrival = nil
    self._orbitRange = nil
    self._orbitNormal = nil
    self._parentEntity = nil
    self._localOffsetX = nil
    self._localOffsetZ = nil
    self._prevTargetPos = nil
    self._etaAge = nil
    self.eta = 0
    self._avoid = nil
    self._stuckBest, self._stuckTime, self._bumpAge = nil, nil, nil
    self.path = nil
    self._nearby, self._wasRouted, self._walled = nil, nil, nil
    self._pathAge = nil
    self._pathBest = nil
    self._pathStall = 0
    self.targetVelX = 0
    self.targetVelY = 0
    self.targetVelZ = 0
    self.warpTargetMult = nil
    self.warpBaseSpeed = nil
    self._elapsed = 0
end

--- Transition to a new AutoPilotMode (`idle`, `approach`, or `orbit`).
---@param mode string AutoPilotMode
---@param why string|nil
---@return boolean
function AutoPilotComponent:setMode(mode, why)
    local ok = self._fsm:to(mode, why)
    if ok then
        self._active = (mode ~= AutoPilotMode.Idle)
        self._mode = (mode == AutoPilotMode.Orbit) and "orbit" or nil
    end
    return ok
end

---@return string AutoPilotMode
function AutoPilotComponent:getMode()           return self._fsm:get() end

-- GETTERS
---@return boolean
function AutoPilotComponent:isActive()         return not self._fsm:is(AutoPilotMode.Idle) end
---@return Entity|nil
function AutoPilotComponent:getTargetEntity()  return self._targetEntity end
---@return Position|nil
function AutoPilotComponent:getTargetPos()     return self._targetPos end
---@return number
function AutoPilotComponent:getArrivalRange()  return self._arrivalRange end
---@return number
function AutoPilotComponent:getElapsed()       return self._elapsed end

-- SETTERS
---@param v boolean
function AutoPilotComponent:setActive(v)        self._active = v end
---@param v Entity|nil
function AutoPilotComponent:setTargetEntity(v)  self._targetEntity = v end
---@param v Position|nil
function AutoPilotComponent:setTargetPos(v)     self._targetPos = v end
---@param v number
function AutoPilotComponent:setArrivalRange(v)  self._arrivalRange = v end
---@param v number
function AutoPilotComponent:setElapsed(v)       self._elapsed = v end

--- Get target name for HUD display
---@return string
function AutoPilotComponent:getTargetName()
    if self._targetEntity then
        return tostring(self._targetEntity)
    elseif self._targetPos then
        return "Position"
    end
    return ""
end

return AutoPilotComponent
