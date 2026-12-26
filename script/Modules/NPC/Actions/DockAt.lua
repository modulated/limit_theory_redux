local Action = require("Modules.NPC.Actions.Action")
local DockGlide = require("Modules.NPC.Managers.DockGlide")

--- Fly to a station and dock (Legacy Actions/DockAt). Where the player can
--- see it, the station flies the ship into one of its ports (DockGlide);
--- elsewhere it goes to the docking point (above the station by its radius,
--- as Legacy put it) and is inside. A ship inside a station is
--- hidden, can't be targeted and doesn't move until it undocks. A station
--- that refuses the ship (its owner is hostile to the ship's faction) or is
--- gone ends the action without docking.
---@class (exact) NpcDockAt: NpcAction
---@field dock StationDock
local DockAt = Subclass("NpcDockAt", Action,
    ---@param self NpcDockAt
    ---@param dock StationDock
    function(self, dock)
    self.dock = dock -- a place: { entity, position, radius, faction }
end)

---@return string
function DockAt:getName() return "Docking" end

---@param npc NpcRecord
---@param ctx NpcSystem
---@param _dt number
function DockAt:onUpdate(npc, ctx, _dt)
    if not ctx:canDock(npc, self.dock) then
        self:finish(npc)
        return
    end
    local way = DockGlide.arrive(ctx, npc, self.dock)
    if way ~= "far" then
        npc.pilot:clearGoal()
        if way == "in" then
            ctx:dock(npc, self.dock)
            self:finish(npc)
        end
        return
    end
    local point = ctx:dockingPoint(self.dock)
    npc.pilot:setGoal(point, 0.05, 0.6)
    if ctx:distance(npc, point) <= self.dock.radius * 0.5 + 0.1 then
        ctx:dock(npc, self.dock)
        self:finish(npc)
    end
end

return DockAt
