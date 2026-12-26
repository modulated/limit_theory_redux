local CombatLog = require("Modules.Constructs.Systems.CombatLog")
local Common = require("Modules.NPC.Encounters.Common")
local ConstructComponents = require("Modules.Constructs.Components")
local CoreComponents = require("Modules.Core.Components")
local FeedbackCue = require("Shared.Audio.FeedbackCue")
local NpcLifecycle = require("Modules.NPC.NpcLifecycle")
local ResourceZones = require("Modules.Exploration.Managers.ResourceZones")
local Units = require("Shared.Units")

--- The Attendant: a tall upright figure, at a distance that never changes.
--- It comes only to the largest rifts, to a ship that has stayed by one a
--- long while.
---
--- It rarely fires. It closes the rift, and everyone inside its reach is
--- gone when it does. Hurting it badly enough makes it begin again; a rift
--- the player closes first leaves it nothing to attend. Out of its reach,
--- nothing happens to anyone.
---
--- It can be met again until it is beaten, and it is beaten once a game.
---@class (exact) AttendantFigure
---@field record NpcRecord
---@field rift ResourceZone
---@field bearing NpcPoint from the player's ship to it, of length 1
---@field closesAt number
---@field mark number the share of its hull at which it has to begin again
---@field warned integer how many of the warnings have been given
---@field strikesAt number

---@class (exact) Attendant: Encounter
---@field figure AttendantFigure|nil
---@field come fun(game: Meridian, rift: ResourceZone): AttendantFigure|nil
local Attendant = { figure = nil }

--- Seconds left at which it is said again.
local WARNINGS = { 40, 20, 10 }

local PALE = { 0.86, 0.84, 0.95 }

---@return { from: integer, every: number[], retry: number, rift: string, near: number, stands: number, reach: number, closes: integer, falters: number, strikes: number, strike: number }
local function cfg() return Config.game.encounters.attendant end

--- What it does (Think).
---@return NpcAction
local function job()
    -- (required here: the actions reach back to the ships' systems)
    return require("Modules.NPC.Actions").Wait(30, "Attending")
end

--- The largest rift in reach of the player's ship.
---@param here NpcPoint
---@return ResourceZone|nil
local function riftNear(here)
    local c = cfg()
    for _, z in ipairs(ResourceZones.zones) do
        if z.kind == "rift" and z.typeName == c.rift and z.remaining > 0 and not z.spentAt
            and Common.distance(here, z.position) <= c.near then
            return z
        end
    end
    return nil
end

--- Stand it where it belongs: as far from the player's ship as ever, upright.
---@param game Meridian
---@param figure AttendantFigure
local function stand(game, figure)
    local here = game:shipPosition()
    if not here or game.playerDead then return end
    local far, b = cfg().stands, figure.bearing
    figure.record.body:setPos(Position(here.x + b.x * far, here.y + b.y * far, here.z + b.z * far))
    figure.record.body:setRot(Quat.FromLookUp(Vec3f(-b.x, 0, -b.z), Vec3f(0, 1, 0)))
end

--- It is here, beyond the rift.
---@param game Meridian
---@param rift ResourceZone
---@return AttendantFigure|nil
function Attendant.come(game, rift)
    local here, c, t = game:shipPosition(), cfg(), Common.now(game)
    if not here then return nil end
    local dx, dz = rift.position.x - here.x, rift.position.z - here.z
    local d = math.sqrt(dx * dx + dz * dz)
    -- (level with the ship, whichever way that puts it)
    local bearing = d > 0.1 and { x = dx / d, y = 0, z = dz / d } or { x = 0, y = 0, z = -1 }
    local record = game.npcs:spawn("attendant",
        { x = here.x + bearing.x * c.stands, y = here.y, z = here.z + bearing.z * c.stands }, math.random(1, 2 ^ 30))
    if not record then return nil end
    record.mind = job
    Attendant.figure = {
        record = record, rift = rift, bearing = bearing, closesAt = t + c.closes, mark = 1 - c.falters, warned = 0,
        strikesAt = t + c.strikes,
    }
    stand(game, Attendant.figure)
    return Attendant.figure
end

function Attendant.leave() Attendant.figure = nil end

---@param game Meridian
---@param dt number
local function arrive(game, dt)
    local Encounters = require("Modules.NPC.Encounters")
    local c, here = cfg(), game:shipPosition()
    if Encounters.done.attendant or not here or not Common.playerSeen(game) or Common.levelOf(game) < c.from then return end
    local rift = riftNear(here)
    if not rift or not Encounters.due("attendant", c.every, dt) then return end
    if not Attendant.come(game, rift) then
        Encounters.retry("attendant", c.retry)
        return
    end
    FeedbackCue.emit("rift_open")
    game:alert("ATTENDANT", string.format("Something tall is standing beyond %s. It is closing it. Be %d km away in %d seconds.",
        rift.name, math.floor(c.reach / Units.km(1) + 0.5), c.closes), Common.WARN)
end

--- The rift is closed, and everyone inside its reach is gone.
---@param game Meridian
---@param figure AttendantFigure
local function close(game, figure)
    local at, gone, own = figure.rift.position, 0, false
    Common.eachShip(game, function(entity, where, record)
        if Common.distance(where, at) > cfg().reach or (not record and game.debugGod) then return end
        local health = entity:get(CoreComponents.Health)
        if not health or health:isDestroyed() then return end
        local hull = health:getCurrentHealth()
        health:setCurrentHealth(0)
        gone = gone + 1
        if not record then
            own = true
            CombatLog:reportHazard(entity, "The Attendant", hull, hull, true, game.simTime)
        end
    end)
    figure.rift.remaining = 0
    figure.rift.restless = 0
    ResourceZones:beginFade(figure.rift, nil)
    ResourceZones:syncPersisted(figure.rift)
    FeedbackCue.emit("rift_close")
    game.npcs:remove(figure.record, "done")
    Attendant.figure = nil
    if own then return end
    game:alert("ATTENDANT", gone > 0 and string.format("The rift is closed. %d ship%s near it, and %s gone.", gone,
        gone == 1 and " was" or "s were", gone == 1 and "it is" or "they are")
        or "The rift is closed, and there is nobody standing by it.", PALE)
end

--- Once in a while it does fire, at the largest ship it can reach.
---@param game Meridian
---@param figure AttendantFigure
local function strike(game, figure)
    local c = cfg()
    ---@type Entity|nil, number
    local best, most = nil, 0
    Common.eachShip(game, function(entity, where, record)
        if Common.distance(where, figure.rift.position) > c.reach or (not record and game.debugGod) then return end
        local health = entity:get(CoreComponents.Health)
        local size = health and not health:isDestroyed() and health:getMaxHealth() or 0
        if size > most then best, most = entity, size end
    end)
    local health = best and best:get(CoreComponents.Health)
    if not best or not health then return end
    local defense = best:get(ConstructComponents.Defense)
    local hull = defense and defense:applyDamage(c.strike) or c.strike
    -- (this one never kills: closing the rift is what does that)
    hull = math.min(hull, math.max(0, health:getCurrentHealth() - health:getMaxHealth() * 0.1))
    health:setCurrentHealth(health:getCurrentHealth() - hull)
    CombatLog:report(figure.record.entity, figure.record.faction, best, c.strike, hull, false, nil, "The Attendant")
end

---@param game Meridian
---@param dt number
function Attendant.update(game, dt)
    local figure = Attendant.figure
    if not figure then
        arrive(game, dt)
        return
    end
    local record, c, t = figure.record, cfg(), Common.now(game)
    if not NpcLifecycle:isAlive(record) or not NpcLifecycle:isAlive(record.entity) then
        Attendant.figure = nil
        if NpcLifecycle:isDead(record) then
            require("Modules.NPC.Encounters").done.attendant = true
            game:alert("ATTENDANT", "It bows, and folds, and there is only a splinter where it stood. Nothing will attend the rifts now.", PALE)
        end
        return
    end
    if figure.rift.remaining <= 0 or figure.rift.spentAt then
        game.npcs:remove(record, "nothing to attend")
        Attendant.figure = nil
        game:notify("The rift is gone. So is whoever was standing beyond it.", PALE)
        return
    end
    stand(game, figure)
    local left = Common.hullLeft(record.entity)
    if left <= figure.mark then
        figure.mark, figure.closesAt, figure.warned = left - c.falters, t + c.closes, 0
        game:notify(string.format("The Attendant falters, and begins again. %d seconds.", c.closes), PALE)
    end
    if t >= figure.closesAt then
        close(game, figure)
        return
    end
    local due = WARNINGS[figure.warned + 1]
    if due and figure.closesAt - t <= due then
        figure.warned = figure.warned + 1
        game:notify(string.format("The rift closes in %d seconds.", due), Common.WARN)
    end
    if t >= figure.strikesAt then
        figure.strikesAt = t + c.strikes
        strike(game, figure)
    end
end

return Attendant
