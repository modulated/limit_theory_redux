local Action = require("Modules.NPC.Actions.Action")
local PhysicsComponents = require("Modules.Physics.Components")

--- A trader under the player's escort (ContractBoard's escort contracts)
--- running to a station or a gate. Meridian:updateEscorts sets its
--- pace each step in `npc.convoy`:
---   speed   how fast it goes: its own, or the escort's when that is faster
---           (so it keeps up at warp speed)
---   hold    true: it waits (the escort is away, or pirates are on it)
--- It flies straight, setting its position itself, since a trader's thrust
--- could never keep up with a ship at warp. On arrival it docks, or leaves
--- through the gate; `npc.convoy.arrived` says so.
---@class NpcConvoy: NpcAction
---@field to { position: NpcPoint, dock: StationDock|nil, gate: JumpGatePlacement|nil }
local Convoy = Subclass("NpcConvoy", Action, function(self, to)
    self.to = to -- { position, dock = place|nil, gate = place|nil }
end)

function Convoy:getName()
    local c = self.convoy
    if c and c.ambushed then return "Under attack" end
    if c and c.hold then return "Waiting for its escort" end
    return "Under escort"
end

local function length(x, y, z) return math.sqrt(x * x + y * y + z * z) end

function Convoy:onUpdate(npc, ctx, dt)
    local c = npc.convoy
    self.convoy = c
    if not c or c.abandoned then
        self:finish(npc)
        return
    end
    local v = npc.pilot.velocity
    v.x, v.y, v.z = 0, 0, 0
    npc.pilot:clearGoal()
    local pos = npc.body:getPos()
    local goal = self.to.position
    local arriveAt = self.to.dock and (self.to.dock.radius * 0.5 + 0.1) or (self.to.gate and self.to.gate.radius * 0.6) or 0.5
    local dx, dy, dz = goal.x - pos.x, goal.y - pos.y, goal.z - pos.z
    local dist = length(dx, dy, dz)
    c.remaining = dist
    if dist <= arriveAt then
        c.arrived = true
        if self.to.dock then
            if ctx:canDock(npc, self.to.dock) then ctx:dock(npc, self.to.dock) end
        elseif self.to.gate then
            npc.pilot.leaving = true
            npc.leftVia = self.to.gate
        end
        self:finish(npc)
        return
    end
    if c.hold or dt <= 0 then return end
    -- Round planets and stations on the way (Avoidance): toward the way
    -- round, by no more than is left to go
    local step = math.min((c.speed or npc.pilot.stats.maxSpeed) * dt, dist - arriveAt * 0.5)
    local way = ctx.obstacles and require("Modules.NPC.Managers.Avoidance").waypoint(npc, pos, goal, ctx.obstacles)
    if way then
        local wx, wy, wz = way.x - pos.x, way.y - pos.y, way.z - pos.z
        local wd = length(wx, wy, wz)
        if wd > 1e-9 then
            dx, dy, dz, dist = wx, wy, wz, wd
            -- At warp pace, never past the turn in one step
            step = math.min(step, wd)
        end
    end
    local k = step / dist
    local p = Position(pos.x + dx * k, pos.y + dy * k, pos.z + dz * k)
    npc.body:setPos(p)
    local transform = npc.entity:get(PhysicsComponents.Transform)
    if transform then transform:setPos(p) end
    local look = Vec3f(dx / dist, dy / dist, dz / dist)
    local up = math.abs(look.y) > 0.99 and Vec3f(1, 0, 0) or Vec3f(0, 1, 0)
    local f = 1 - math.exp(-npc.pilot.stats.turnRate * dt)
    npc.body:setRot(npc.body:getRot():slerp(Quat.FromLookUp(look, up), f))
end

return Convoy
