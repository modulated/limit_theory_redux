local Common = require("Modules.NPC.Encounters.Common")
local ConstructComponents = require("Modules.Constructs.Components")
local CoreComponents = require("Modules.Core.Components")
local FeedbackCue = require("Shared.Audio.FeedbackCue")
local GravityWellSystem = require("Modules.Physics.Systems.GravityWellSystem")
local NpcLifecycle = require("Modules.NPC.NpcLifecycle")
local ResourceZones = require("Modules.Exploration.Managers.ResourceZones")

--- The Drowned Fleet: a line of Husks, lights on, flying a dead realm's
--- colours. It comes out of a rift of its own and stays by it.
---
--- It fights the way its crews were taught to. Every gun goes for the same
--- ship, the weakest in reach. One of its own that is badly hurt falls back
--- to the rift, mends there, and comes back. Close the rift, or rake it
--- empty, and nothing of it mends again.
---@class (exact) Drowned
---@field records NpcRecord[]
---@field home NpcPoint
---@field realm string
---@field rift ResourceZone|nil
---@field shut boolean|nil the rift is gone, and the player has been told
---@field prey Entity|nil
---@field lookAt number
---@field bornAt number
---@field foughtAt number when it last had prey
---@field mending table<NpcRecord, boolean>
---@field told boolean|nil the player knows that they mend

---@class (exact) DrownedFleet: Encounter
---@field fleet Drowned|nil
---@field come fun(game: Meridian, at: NpcPoint): Drowned|nil
local DrownedFleet = { fleet = nil }

--- Realms with nobody left in them.
local DEAD_REALMS = { "the Seventh Orrisane", "Old Dunmarrow", "the Kingdom Under Vael", "the First Tetrarchy", "Saltmourn That Was" }

local LOOK_EVERY = 2 -- seconds between looks for the weakest ship

---@return { from: integer, every: number[], retry: number, distance: number[], ships: integer, perLevel: number, reach: number, breaks: number, close: number, mend: number, mended: number, stay: number, idle: number }
local function cfg() return Config.game.encounters.drownedFleet end

---@param fleet Drowned
---@return boolean
local function mends(fleet)
    local rift = fleet.rift
    return rift ~= nil and rift.remaining > 0 and not rift.spentAt
end

--- What one of them does next (Think).
---@param record NpcRecord
---@return NpcAction
local function job(record)
    -- (required here: the actions reach back to the ships' systems)
    local Actions = require("Modules.NPC.Actions")
    local fleet = DrownedFleet.fleet
    if not fleet then return Actions.Wait(5, "Drifting") end
    if fleet.mending[record] then return Actions.Orbit(fleet.home, cfg().close * 0.5, 40, LOOK_EVERY, "Mending") end
    if fleet.prey and NpcLifecycle:isAlive(fleet.prey) then return Actions.Attack(fleet.prey) end
    return Actions.Orbit(fleet.home, 2, 80, LOOK_EVERY, "Holding the line")
end

--- It is here, and so is its rift.
---@param game Meridian
---@param at NpcPoint
---@return Drowned|nil
function DrownedFleet.come(game, at)
    local c, t = cfg(), Common.now(game)
    ---@type NpcRecord[]
    local records = {}
    local count = c.ships + math.floor(c.perLevel * Common.levelOf(game))
    local realm = DEAD_REALMS[math.random(#DEAD_REALMS)]
    for i = 0, count do
        local record = game.npcs:spawn(i == 0 and "drownedFlagship" or "drownedShip", game.npcs:near(at, 1.2),
            math.random(1, 2 ^ 30))
        if record then
            record.mind = job
            records[#records + 1] = record
        end
    end
    if #records == 0 then return nil end
    ResourceZones:tear(game, at, c.stay)
    ---@type ResourceZone|nil, number
    local rift, near = nil, 0.5
    for _, z in ipairs(ResourceZones.zones) do
        local d = z.kind == "rift" and Common.distance(z.position, at) or math.huge
        if d < near then rift, near = z, d end
    end
    DrownedFleet.fleet = {
        records = records, home = at, realm = realm, rift = rift, lookAt = 0, bornAt = t, foughtAt = t, mending = {},
    }
    return DrownedFleet.fleet
end

--- The ship they all go for: the weakest within reach of their rift.
---@param game Meridian
---@param fleet Drowned
---@return Entity|nil
local function weakest(game, fleet)
    ---@type Entity|nil, number
    local best, least = nil, math.huge
    Common.eachShip(game, function(entity, at, record)
        if Common.distance(at, fleet.home) > cfg().reach or (not record and not Common.playerSeen(game)) then return end
        local health = entity:get(CoreComponents.Health)
        local defense = entity:get(ConstructComponents.Defense)
        local left = (health and health:getCurrentHealth() or 0) + (defense and defense:getCurrentShield() or 0)
        -- (it doesn't change its mind over a scratch)
        if entity == fleet.prey then left = left * 0.8 end
        if left > 0 and left < least then best, least = entity, left end
    end)
    return best
end

--- One of them mends by the rift, or decides to.
---@param game Meridian
---@param fleet Drowned
---@param record NpcRecord
---@param dt number
local function tend(game, fleet, record, dt)
    local c = cfg()
    local flight = record.entity:get(ConstructComponents.ShipFlightControl)
    if flight then
        flight.waning = 1 - Config.game.riftEntities.well.weaken * GravityWellSystem:depthAt(record.body:getPos())
    end
    local left, able = Common.hullLeft(record.entity), mends(fleet)
    if fleet.mending[record] then
        if not able or left >= c.mended then
            fleet.mending[record] = nil
            record.pilot:clearActions(record)
        elseif Common.distance(record.body:getPos(), fleet.home) <= c.close then
            local health = record.entity:get(CoreComponents.Health)
            if health and not health:isDestroyed() then
                health:setCurrentHealth(math.min(health:getMaxHealth(),
                    health:getCurrentHealth() + health:getMaxHealth() * c.mend * dt))
            end
        end
    elseif able and left < c.breaks then
        fleet.mending[record] = true
        record.pilot:clearActions(record)
        if not fleet.told then
            fleet.told = true
            game:notify("A drowned warship is falling back to mend at its rift. Close the rift, or keep them from it.", Common.PALE)
        end
    end
end

function DrownedFleet.leave() DrownedFleet.fleet = nil end

---@param game Meridian
---@param dt number
local function arrive(game, dt)
    local Encounters = require("Modules.NPC.Encounters")
    local c, here = cfg(), game:shipPosition()
    if not here or not Common.playerSeen(game) or Common.levelOf(game) < c.from
        or not Encounters.due("drownedFleet", c.every, dt) then return end
    local at = Common.openSpace(here, c.distance)
    local fleet = at and DrownedFleet.come(game, at)
    if not at or not fleet then
        Encounters.retry("drownedFleet", c.retry)
        return
    end
    FeedbackCue.emit("rift_open")
    game:alert("DROWNED FLEET", string.format("The Drowned Fleet is here, in line, with every light on. It flies the colours of %s.",
        fleet.realm), Common.WARN)
end

---@param game Meridian
---@param dt number
function DrownedFleet.update(game, dt)
    local fleet = DrownedFleet.fleet
    if not fleet then
        arrive(game, dt)
        return
    end
    local c, t = cfg(), Common.now(game)
    Common.prune(fleet.records)
    if #fleet.records == 0 then
        DrownedFleet.fleet = nil
        game:alert("DROWNED FLEET", string.format("The last lights go out. %s is over.",
            (fleet.realm:gsub("^%l", string.upper))), Common.PALE)
        return
    end
    if t >= fleet.lookAt then
        fleet.lookAt = t + LOOK_EVERY
        local prey = weakest(game, fleet)
        if prey ~= fleet.prey then
            fleet.prey = prey
            for _, record in ipairs(fleet.records) do
                if not fleet.mending[record] then record.pilot:clearActions(record) end
            end
        end
        if prey then fleet.foughtAt = t end
    end
    for _, record in ipairs(fleet.records) do tend(game, fleet, record, dt) end
    if not fleet.shut and not mends(fleet) then
        fleet.shut = true
        game:notify("The Drowned Fleet's rift is gone. It can't mend any more.", Common.PALE)
    end
    if t - fleet.bornAt < c.stay and t - fleet.foughtAt < c.idle then return end
    for _, record in ipairs(fleet.records) do game.npcs:remove(record, "gone back") end
    DrownedFleet.fleet = nil
    game:logMessage("The Drowned Fleet turns in line, and goes back in.", Common.PALE)
end

return DrownedFleet
