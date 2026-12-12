local Registry = require("Core.ECS.Registry")
local Physics = require("Modules.Physics.Components")
local Constructs = require("Modules.Constructs.Components")
local CameraManager = require("Modules.Cameras.Managers.CameraManager")

--- StationMotionSystem — animates every station's moving parts (`StationPart`:
--- spinning habitat rings, rotating radar dishes) about its parent station's
--- local axes in closed form. Respects pause, skips far stations once placed,
--- and cleans up orphans when a station is destroyed.
---@class StationMotionSystem
local StationMotionSystem = {
    simTime = 0,
    subscribed = false,
}

local TAU = 2 * math.pi
local SEEN_DIST_SQ = 120 * 120 -- ~120 GU (~1,200 km)
local placedFrom = setmetatable({}, { __mode = "k" })

--- Ensure the system is subscribed to `Event.PreRender` (idempotent).
function StationMotionSystem:init()
    if self.subscribed then return end
    self.subscribed = true
    EventBus:subscribe(Event.PreRender, self, self.onPreRender)
end

---@param e EventData
function StationMotionSystem:onPreRender(e)
    local dt = e and e:deltaTime() or 0
    if not (GameState and GameState.paused) then
        self.simTime = (self.simTime + math.min(0.1, math.max(0, dt))) % 36000
    end
    self:update()
end

--- Place every moving station part; destroy orphans whose parent station is gone.
function StationMotionSystem:update()
    local t = self.simTime
    local eye = CameraManager:getEye()
    local orphans

    for entity, part in Registry:iterEntities(Constructs.StationPart) do
        local station = part.station
        if not (station and station:isValid()) then
            orphans = orphans or {}
            orphans[#orphans + 1] = entity
        else
            local stationRb = station:get(Physics.RigidBody)
            local parent = stationRb and stationRb:getRigidBody()
            local own = entity:get(Physics.RigidBody)
            local rb = own and own:getRigidBody()
            if parent and rb then
                local p, s = parent:getPos(), parent:getScale()
                local last = placedFrom[entity]
                local near = true
                if eye then
                    local dx, dy, dz = p.x - eye.x, p.y - eye.y, p.z - eye.z
                    near = (dx * dx + dy * dy + dz * dz) < SEEN_DIST_SQ
                end
                if near or not last or last[1] ~= p.x or last[2] ~= p.y or last[3] ~= p.z or last[4] ~= s then
                    local rot = parent:getRot()
                    local piv = part.pivot
                    local at = rot:mulV(Vec3f(piv.x * s, piv.y * s, piv.z * s))
                    rb:setPos(Position(p.x + at.x, p.y + at.y, p.z + at.z))
                    rb:setScale(s)
                    local angle = (part.sign * part.rate * t + part.phase) % TAU
                    rb:setRot(rot * Quat.FromAxisAngle(part.axis, angle))
                    if not last then
                        placedFrom[entity] = { p.x, p.y, p.z, s }
                    else
                        last[1], last[2], last[3], last[4] = p.x, p.y, p.z, s
                    end
                end
            end
        end
    end

    if orphans then
        for _, entity in ipairs(orphans) do
            if entity:isValid() then Registry:destroyEntity(entity) end
        end
    end
end

return StationMotionSystem
