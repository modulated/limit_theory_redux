local Common = require("Modules.NPC.Encounters.Common")
local ConstructComponents = require("Modules.Constructs.Components")
local Copy = require("Shared.Copy")
local CoreComponents = require("Modules.Core.Components")
local Factions = require("Modules.NPC.Factions")
local NpcLifecycle = require("Modules.NPC.NpcLifecycle")
local PlayerCargo = require("Modules.Economy.Managers.PlayerCargo")
local PlayerForces = require("Modules.Economy.Managers.PlayerForces")

--- The Drifter: a shimmering mass the size of a station. It crosses a system
--- slowly, going nowhere, and barely notices anyone. Shields fail near it.
---
--- Nothing hurts it until enough ships hold it at once, each with a
--- Leviathan Harpoon. The player's own is a fitted module; every warship of
--- theirs close enough fires with it, as long as there is a spare harpoon in
--- the hold for each. While it is held it can be shot like anything else, and
--- it drags at the ships that hold it.
---@class (exact) DrifterBeast
---@field record NpcRecord
---@field goal NpcPoint where it is going
---@field leavesAt number
---@field holds table<Entity, number> the ships that hold it, and until when
---@field held boolean enough of them do
---@field near boolean|nil the player has been told what it does

---@class (exact) Drifter: Encounter
---@field beast DrifterBeast|nil
---@field come fun(game: Meridian, at: NpcPoint, goal: NpcPoint): DrifterBeast|nil
---@field harpoon fun(game: Meridian, lasts: number): string
---@field holders fun(game: Meridian): integer
local Drifter = { beast = nil }

local COLD = { 0.66, 0.86, 1.00 }

---@return { from: integer, every: number[], retry: number, distance: number[], stay: number, reach: number, drain: number, holds: integer, throw: number, line: number, drag: number, spares: number }
local function cfg() return Config.game.encounters.drifter end

--- Whether anything hurts it: only while it is held.
---@param beast DrifterBeast
---@param open boolean
local function setOpen(beast, open)
    beast.held = open
    local flight = beast.record.entity:get(ConstructComponents.ShipFlightControl)
    if flight then flight.damageBarrierMult = not open and 0 or nil end
    Common.side(beast.record, open and Factions.Rift or Factions.Shape, false)
end

--- What it does (Think).
---@return NpcAction
local function job()
    -- (required here: the actions reach back to the ships' systems)
    local Actions = require("Modules.NPC.Actions")
    local beast = Drifter.beast
    if not beast or beast.held then return Actions.Wait(2, "Held") end
    return Actions.MoveTo(beast.goal, 5, "Drifting")
end

--- It is here, on its way to `goal`.
---@param game Meridian
---@param at NpcPoint
---@param goal NpcPoint
---@return DrifterBeast|nil
function Drifter.come(game, at, goal)
    local record = game.npcs:spawn("drifter", at, math.random(1, 2 ^ 30))
    if not record then return nil end
    record.mind = job
    record.noWarp = true
    ---@type DrifterBeast
    local beast = { record = record, goal = goal, leavesAt = Common.now(game) + cfg().stay, holds = {}, held = false }
    Drifter.beast = beast
    setOpen(beast, false)
    game:refreshHostilities()
    return beast
end

--- How many ships hold it now.
---@param game Meridian
---@return integer
function Drifter.holders(game)
    local beast = Drifter.beast
    if not beast then return 0 end
    local t, at, n = Common.now(game), beast.record.body:getPos(), 0
    for entity, untilTime in pairs(beast.holds) do
        local where = NpcLifecycle:isAlive(entity) and game.npcs:positionOf(entity)
        if t >= untilTime or not where or Common.distance(where, at) > cfg().line then
            beast.holds[entity] = nil
        else
            n = n + 1
        end
    end
    return n
end

--- One of the player's own warships, near enough to fire on it.
---@param record NpcRecord
---@param at NpcPoint
---@return boolean
local function ownNear(record, at)
    local warship = record.armyShip ~= nil or (record.unit ~= nil and PlayerForces.isCombat(record.unit.kind))
    return warship and record.body ~= nil and NpcLifecycle:isActive(record)
        and Common.distance(record.body:getPos(), at) <= cfg().throw
end

--- The player's harpoon has gone in, and their warships' with it.
---@param game Meridian
---@param lasts number
---@return string what came of it, for the log
function Drifter.harpoon(game, lasts)
    local beast = assert(Drifter.beast, "there is a Drifter to harpoon")
    local till, at = Common.now(game) + lasts, beast.record.body:getPos()
    local playerShip = game.playerShip
    if playerShip then beast.holds[playerShip] = till end
    local item = require("Shared.Registries.Items"):getByName("Leviathan Harpoon")
    ---@type integer
    local spare = item and PlayerCargo:count(item.id) or 0
    local wanting = 0
    for _, record in ipairs(game.npcs.records) do
        if ownNear(record, at) then
            if spare > 0 then
                spare = spare - 1
                beast.holds[record.entity] = till
            else
                wanting = wanting + 1
            end
        end
    end
    local n, need = Drifter.holders(game), cfg().holds
    if n >= need then
        return string.format("%s %s the Drifter for %s",
            Copy.plural(n, "harpoon"), n == 1 and "holds" or "hold", Copy.durationSeconds(lasts))
    end
    return string.format("%d of %s in the Drifter. %s", n, Copy.plural(need, "harpoon"),
        wanting > 0 and "More of your warships could fire, but there are no spare harpoons in the hold for them"
            or "It takes more of your warships beside it")
end

function Drifter.leave() Drifter.beast = nil end

---@param game Meridian
---@param dt number
local function arrive(game, dt)
    local Encounters = require("Modules.NPC.Encounters")
    local c, here = cfg(), game:shipPosition()
    if not here or not Common.playerSeen(game) or Common.levelOf(game) < c.from
        or not Encounters.due("drifter", c.every, dt) then return end
    local at = Common.openSpace(here, c.distance)
    -- (past the ship, and on out the other side)
    local goal = at and { x = 2 * here.x - at.x, y = 2 * here.y - at.y, z = 2 * here.z - at.z }
    if not at or not goal or not Drifter.come(game, at, goal) then
        Encounters.retry("drifter", c.retry)
        return
    end
    game:alert("DRIFTER", "Something the size of a station is crossing the system. It hasn't noticed you.", COLD)
end

--- Shields fail near it, and it drags at whoever holds it.
---@param game Meridian
---@param beast DrifterBeast
---@param dt number
local function wear(game, beast, dt)
    local c, at = cfg(), beast.record.body:getPos()
    Common.eachShip(game, function(entity, where, record)
        if Common.distance(where, at) > c.reach or (not record and game.debugGod) then return end
        local defense = entity:get(ConstructComponents.Defense)
        if defense then
            defense:setCurrentShield(math.max(0, defense:getCurrentShield() - defense:getMaxShield() * c.drain * dt))
        end
        if not record and not beast.near then
            beast.near = true
            game:notify(string.format("Shields are failing near the Drifter. Nothing hurts it until %d ships hold it with "
                .. "Leviathan Harpoons.", c.holds), COLD)
        end
        if not beast.held or not beast.holds[entity] then return end
        -- (never the last of the hull: the drag alone sinks nobody)
        local health = entity:get(CoreComponents.Health)
        if health and Common.hullLeft(entity) > c.spares then
            health:setCurrentHealth(health:getCurrentHealth() - health:getMaxHealth() * c.drag * dt)
        end
    end)
end

---@param game Meridian
---@param dt number
function Drifter.update(game, dt)
    local beast = Drifter.beast
    if not beast then
        arrive(game, dt)
        return
    end
    local record = beast.record
    if not NpcLifecycle:isAlive(record) or not NpcLifecycle:isAlive(record.entity) then
        Drifter.beast = nil
        if NpcLifecycle:isDead(record) then
            game:alert("DRIFTER", "The Drifter comes apart, slowly, and goes dark.", Common.PALE)
        end
        return
    end
    local open = Drifter.holders(game) >= cfg().holds
    if open ~= beast.held then
        setOpen(beast, open)
        game:refreshHostilities()
        if open then
            game:alert("DRIFTER", "The Drifter is held. Fire everything.", Common.WARN)
        else
            game:notify("The Drifter has pulled free. Nothing hurts it now.", COLD)
        end
    end
    wear(game, beast, dt)
    if beast.held then return end
    if Common.now(game) < beast.leavesAt and Common.distance(record.body:getPos(), beast.goal) > 6 then return end
    game.npcs:remove(record, "drifted off")
    Drifter.beast = nil
    game:logMessage("The Drifter fades out, the way a star does at dawn.", COLD)
end

return Drifter
