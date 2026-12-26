--- Base of the NPC actions (the ECS port of Legacy/GameObjects/Action.lua).
---
--- An action runs while it is on top of its pilot's stack:
---   onStart(npc, ctx)        the first time it runs
---   onUpdate(npc, ctx, dt)   every frame it is on top; pops itself when done
---   onUpdatePassive(npc, ctx, dt)  every frame it is anywhere on the stack
---                            (a job watching for hostiles while it flies)
---   onStop(npc)              when it leaves the stack
---   errand(npc)              what a save keeps of it
---   getName()                what the pilot is doing, for labels
---
--- `npc` is NpcSystem's record of the ship (entity, body, pilot, faction);
--- `ctx` is NpcSystem itself: what the pilot can see and where it can go
--- (hostiles, positions, the system's places, an RNG).
--- A place in the system, as the pilots use it.
---@alias NpcPoint { x: number, y: number, z: number }

--- Where an action goes: a place, or a ship (an Entity) to follow.
---@alias NpcTarget Entity|NpcPoint

---@class (exact) NpcAction
---@field isAttack? boolean it is out to shoot `target`
---@field target? NpcTarget what it is about: a ship or a place
---@field started? boolean
---@field dock? StationDock the station it is about to dock at
---@field redirectTo? fun(self: NpcAction, dock: StationDock, position: NpcPoint|Position)
local Action = Class("NpcAction")

---@return string
function Action:getName() return "Busy" end
function Action:onStart(_npc, _ctx) end
function Action:onUpdate(_npc, _ctx, _dt) end
function Action:onUpdatePassive(_npc, _ctx, _dt) end
function Action:onStop(_npc) end

--- How a save keeps it (Errands): nil for what is not worth keeping.
---@param _npc NpcRecord
---@return SavedErrand|nil
function Action:errand(_npc) return nil end

--- Done: take this action off the pilot's stack.
---@param npc NpcRecord
function Action:finish(npc)
    if npc.pilot:currentAction() == self then
        npc.pilot:popAction(npc)
    end
end

return Action
