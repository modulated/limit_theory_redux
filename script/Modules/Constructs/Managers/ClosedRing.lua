local AbilitySystem = require("Modules.Constructs.Systems.AbilitySystem")
local ConstructComponents = require("Modules.Constructs.Components")
local Factions = require("Modules.NPC.Factions")

--- An Ouroboros with its ring closed (its trait's `closedRing` ability).
---
--- No enemy near it can start a warp, and one that leaves the system by any
--- way at all comes out beside it instead. The ship at the middle is held as
--- fast as the rest: it can neither warp nor jump until the ring opens.
---@class (exact) ClosedRing
---@field closed fun(game: Meridian|nil): boolean
---@field update fun(game: Meridian)
---@field catch fun(game: Meridian|nil, record: NpcRecord): boolean
local ClosedRing = {}

--- How far to its side a ship it drags back comes out, in game units.
local BESIDE = 0.8
--- Seconds before the same ship is dragged back again.
local AGAIN = 5
--- How many it has dragged back.
---@type integer
local dragged = 0
local AMBER = { 1.0, 0.72, 0.25 }

--- Whether the player's ship has its ring closed.
---@param game Meridian|nil
---@return boolean
function ClosedRing.closed(game)
    local ship = game and game.playerShip
    return ship ~= nil and ship:isValid() and AbilitySystem:isActive(ship, "closedRing")
end

--- Each frame: enemies within reach stay held out of warp.
---@param game Meridian
function ClosedRing.update(game)
    if not ClosedRing.closed(game) or not game.npcs or not game.playerShip then return end
    local here = game:shipPosition()
    local loadout = game.playerShip:get(ConstructComponents.Loadout)
    local fitting = loadout and loadout:findAbility("closedRing")
    if not here or not fitting or not fitting.ability then return end
    local reach, untilTime = fitting.ability.magnitude or 30, Engine:getTime() + 1
    for _, record in ipairs(game.npcs.records) do
        if Factions.isHostile(record.faction, Factions.Player) and game.npcs:isAlive(record)
            and game.npcs:distance(record, here) <= reach
        then
            record._interdictedUntil = math.max(record._interdictedUntil or 0, untilTime)
        end
    end
end

--- A ship is about to leave the system. An enemy, with the ring closed, comes
--- out beside the player's ship instead.
---@param game Meridian|nil
---@param record NpcRecord
---@return boolean caught it isn't going anywhere
function ClosedRing.catch(game, record)
    if not game or not game.npcs or not ClosedRing.closed(game) then return false end
    if not Factions.isHostile(record.faction, Factions.Player) or not game.npcs:isAlive(record) then return false end
    local here = game:shipPosition()
    if not here then return false end
    -- (one that sits in a gate right beside the ship tries again every step)
    local now = Engine:getTime()
    if record.draggedAt and now - record.draggedAt < AGAIN then return true end
    record.draggedAt = now
    -- (each to its own side, so a group doesn't come out in one spot)
    dragged = dragged + 1
    local angle = dragged * 2.4
    local spot = Position(here.x + math.cos(angle) * BESIDE, here.y, here.z + math.sin(angle) * BESIDE)
    record.body:setPos(spot)
    record._interdictedUntil = now + 1
    game:notify(record.label .. " tried to leave, and came out beside you.", AMBER)
    return true
end

return ClosedRing
