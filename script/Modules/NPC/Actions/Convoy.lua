local Action = require("Modules.NPC.Actions.Action")
local PhysicsComponents = require("Modules.Physics.Components")
local DockGlide = require("Modules.NPC.Managers.DockGlide")
local ConvoyLifecycle = require("Modules.NPC.ConvoyLifecycle")
local ConvoyLifecycleState = ConvoyLifecycle.State

--- A trader under the player's escort (ContractBoard's escort contracts)
--- running to a station or a gate. Meridian:updateEscorts sets its
--- pace and lifecycle state each step in `npc.convoy`:
---   speed     how fast it goes: its own, or the escort's when that is faster
---             (so it keeps up at warp speed)
---   lifecycle validated ConvoyLifecycle StateMachine (`waiting`, `escorting`,
---             `ambushed`, `arrived`, `abandoned`, `lost`)
--- It flies straight, setting its position itself, since a trader's thrust
--- could never keep up with a ship at warp. It only glides in `escorting`.
--- On arrival it transitions to `arrived` and docks or leaves through the gate.
---@class (exact) NpcConvoy: NpcAction
---@field to { position: NpcPoint|Position, dock: StationDock|nil, gate: JumpGatePlacement|nil }
---@field convoy NpcConvoyRun|nil
---@overload fun(self: NpcConvoy, to: { position: NpcPoint|Position, dock: StationDock|nil, gate: JumpGatePlacement|nil }): NpcConvoy
---@overload fun(to: { position: NpcPoint|Position, dock: StationDock|nil, gate: JumpGatePlacement|nil }): NpcConvoy
local Convoy = Subclass("NpcConvoy", Action,
    ---@param self NpcConvoy
    ---@param to { position: NpcPoint|Position, dock: StationDock|nil, gate: JumpGatePlacement|nil }
    function(self, to)
    self.dock = to.dock
    self.to = to -- { position, dock = place|nil, gate = place|nil }
end)

---@return string
function Convoy:getName()
    local c = self.convoy
    if not c then return "Under escort" end
    local st = ConvoyLifecycle.status(nil, c)
    if st == ConvoyLifecycleState.Ambushed then return "Under attack" end
    if st == ConvoyLifecycleState.Waiting then return "Waiting for its escort" end
    return "Under escort"
end

---@param x number
---@param y number
---@param z number
---@return number
local function length(x, y, z) return math.sqrt(x * x + y * y + z * z) end

---@param dock StationDock
---@param position NpcPoint|Position
function Convoy:redirectTo(dock, position)
    self.dock = dock
    self.to.dock = dock
    self.to.gate = nil
    self.to.position = position
end

---@param npc NpcRecord
---@param ctx NpcSystem
---@param dt number
function Convoy:onUpdate(npc, ctx, dt)
    local c = npc.convoy
    self.convoy = c
    if not c or ConvoyLifecycle.isTerminal(c) then
        self:finish(npc)
        return
    end
    local targetDock = self.to.dock
    if targetDock then
        local StationSieges = require("Modules.NPC.StationSieges")
        local lost = (targetDock.key and StationSieges.isLost(targetDock.key))
            or not targetDock.entity
            or not targetDock.entity:isValid()
        if lost then
            ConvoyLifecycle.transition(c, ConvoyLifecycleState.Abandoned, "destination station lost")
            self:finish(npc)
            return
        end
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
    -- Its station flies it in, where the player can see it (DockGlide)
    if self.dock and ctx:canDock(npc, self.dock) then
        local way = DockGlide.arrive(ctx, npc, self.dock)
        if way == "coming" then return end
        if way == "in" then dist = 0 end
    end
    if dist <= arriveAt then
        ConvoyLifecycle.transition(c, ConvoyLifecycleState.Arrived, "reached destination")
        if self.to.dock then
            if ctx:canDock(npc, self.to.dock) then ctx:dock(npc, self.to.dock) end
        elseif self.to.gate then
            if ctx.markLeaving then
                ctx:markLeaving(npc, self.to.gate)
            else
                npc.pilot.leaving = true
                npc.leftVia = self.to.gate
            end
        end
        self:finish(npc)
        return
    end
    if not ConvoyLifecycle.isEscorting(c) or dt <= 0 then return end
    -- Round planets and stations on the way (Avoidance), by no more than is
    -- left to go
    local step = math.min((c.speed or npc.pilot.stats.maxSpeed) * dt, dist - arriveAt * 0.5)
    ctx.flight:glide(npc.entity.id, npc.body, goal.x, goal.y, goal.z, 0, step, npc.pilot.stats.turnRate, dt)
    local transform = npc.entity:get(PhysicsComponents.Transform)
    if transform then transform:setPos(npc.body:getPos()) end
end

return Convoy
