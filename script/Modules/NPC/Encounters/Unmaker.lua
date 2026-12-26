local CombatLog = require("Modules.Constructs.Systems.CombatLog")
local Common = require("Modules.NPC.Encounters.Common")
local ConstructComponents = require("Modules.Constructs.Components")
local CoreComponents = require("Modules.Core.Components")
local NpcLifecycle = require("Modules.NPC.NpcLifecycle")
local Units = require("Shared.Units")

--- The Unmaker: a place where the stars are missing. It doesn't move, and it
--- doesn't shoot. It empties every ship near it: shields and weapon power
--- first, slowly to begin with and then faster, and at last the hull. A ship
--- that pulls back recovers, so a fleet has to come at it in waves.
---
--- It can be met again until it is beaten, and it is beaten once a game.
---@class (exact) UnmakerPlace
---@field record NpcRecord
---@field leavesAt number
---@field grip table<Entity, number> how far each ship is under it, 0..1
---@field told boolean|nil the player was told to pull back, this time
---@field dealt number damage to the player's ship not in the log yet
---@field tellAt number

---@class (exact) Unmaker: Encounter
---@field place UnmakerPlace|nil
---@field come fun(game: Meridian, at: NpcPoint): UnmakerPlace|nil
local Unmaker = { place = nil }

local COLD = { 0.66, 0.70, 0.86 }

---@return { from: integer, every: number[], retry: number, distance: number[], stay: number, reach: number, builds: number, clears: number, shields: number, power: number, hull: number, bites: number }
local function cfg() return Config.game.encounters.unmaker end

--- What it does (Think).
---@return NpcAction
local function job()
    -- (required here: the actions reach back to the ships' systems)
    return require("Modules.NPC.Actions").Wait(30, "Waiting")
end

--- It is here.
---@param game Meridian
---@param at NpcPoint
---@return UnmakerPlace|nil
function Unmaker.come(game, at)
    local record = game.npcs:spawn("unmaker", at, math.random(1, 2 ^ 30))
    if not record then return nil end
    record.mind = job
    Unmaker.place = { record = record, leavesAt = Common.now(game) + cfg().stay, grip = {}, dealt = 0, tellAt = 0 }
    return Unmaker.place
end

function Unmaker.leave() Unmaker.place = nil end

---@param game Meridian
---@param dt number
local function arrive(game, dt)
    local Encounters = require("Modules.NPC.Encounters")
    local c, here = cfg(), game:shipPosition()
    if Encounters.done.unmaker or not here or not Common.playerSeen(game) or Common.levelOf(game) < c.from
        or not Encounters.due("unmaker", c.every, dt) then return end
    local at = Common.openSpace(here, c.distance)
    if not at or not Unmaker.come(game, at) then
        Encounters.retry("unmaker", c.retry)
        return
    end
    game:alert("UNMAKER", "There is a place in this system where the stars are missing. They were there before.", COLD)
end

--- What a ship loses to it in a step.
---@param game Meridian
---@param place UnmakerPlace
---@param entity Entity
---@param grip number
---@param dt number
local function empty(game, place, entity, grip, dt)
    local c = cfg()
    local defense = entity:get(ConstructComponents.Defense)
    local shield = defense and defense:getCurrentShield() or 0
    if defense then defense:setCurrentShield(math.max(0, shield - defense:getMaxShield() * c.shields * grip * dt)) end
    local capacitor = entity:get(ConstructComponents.WeaponCapacitor)
    if capacitor then
        for _, bank in ipairs(capacitor:getBanks()) do
            bank.charge = math.max(0, bank.charge - bank.maxCharge * c.power * grip * dt)
        end
    end
    if shield > 0 or grip < c.bites then return end
    local health = entity:get(CoreComponents.Health)
    if not health or health:isDestroyed() then return end
    local hull = health:getMaxHealth() * c.hull * grip * dt
    health:setCurrentHealth(math.max(0, health:getCurrentHealth() - hull))
    if entity ~= game.playerShip and not health:isDestroyed() then return end
    -- (the player's losses are told once a second, not each step)
    if entity == game.playerShip then
        place.dealt = place.dealt + hull
        if Common.now(game) < place.tellAt and not health:isDestroyed() then return end
        hull, place.dealt, place.tellAt = place.dealt, 0, Common.now(game) + 1
    end
    CombatLog:report(place.record.entity, place.record.faction, entity, hull, hull, health:isDestroyed(), nil, "The Unmaker")
end

---@param game Meridian
---@param place UnmakerPlace
---@param dt number
local function reach(game, place, dt)
    local c, at = cfg(), place.record.body:getPos()
    ---@type table<Entity, boolean>
    local near = {}
    Common.eachShip(game, function(entity, where, record)
        if Common.distance(where, at) > c.reach or (not record and game.debugGod) then return end
        near[entity] = true
        local grip = math.min(1, (place.grip[entity] or 0) + dt / c.builds)
        place.grip[entity] = grip
        empty(game, place, entity, grip, dt)
        if not record and not place.told and grip >= c.bites * 0.8 then
            place.told = true
            game:alert("UNMAKER", string.format("It is emptying the ship. Pull back %d km from it until it lets go.",
                math.floor(c.reach / Units.km(1) + 0.5)), Common.WARN)
        end
    end)
    for entity, grip in pairs(place.grip) do
        if not near[entity] then
            local left = grip - dt / c.clears
            place.grip[entity] = left > 0 and left or nil
            if left <= 0 and entity == game.playerShip and place.told then
                place.told = nil
                game:notify("The Unmaker has let go. The ship can go in again.", COLD)
            end
        end
    end
end

---@param game Meridian
---@param dt number
function Unmaker.update(game, dt)
    local place = Unmaker.place
    if not place then
        arrive(game, dt)
        return
    end
    local record = place.record
    if not NpcLifecycle:isAlive(record) or not NpcLifecycle:isAlive(record.entity) then
        Unmaker.place = nil
        if NpcLifecycle:isDead(record) then
            require("Modules.NPC.Encounters").done.unmaker = true
            game:alert("UNMAKER", "The stars come back, one at a time. The Unmaker is gone, and there was only one.", Common.PALE)
        end
        return
    end
    reach(game, place, dt)
    if Common.now(game) < place.leavesAt then return end
    game.npcs:remove(record, "gone")
    Unmaker.place = nil
    game:logMessage("The missing stars are back. Whatever stood in front of them will do it again somewhere else.", COLD)
end

return Unmaker
