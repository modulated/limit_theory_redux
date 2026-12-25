local ConstructComponents = require("Modules.Constructs.Components")
local CoreComponents = require("Modules.Core.Components")
local Factions = require("Modules.NPC.Factions")
local GravityWellSystem = require("Modules.Physics.Systems.GravityWellSystem")
local NpcLifecycle = require("Modules.NPC.NpcLifecycle")

--- What the encounters of Modules/NPC/Encounters.lua share.
---@class (exact) EncounterCommon
---@field WARN number[]
---@field PALE number[]
---@field now fun(game: Meridian): number
---@field distance fun(a: NpcPoint, b: NpcPoint): number
---@field between fun(range: number[]): number
---@field levelOf fun(game: Meridian): integer
---@field away fun(at: NpcPoint, far: number): NpcPoint
---@field openSpace fun(from: NpcPoint, range: number[]): NpcPoint|nil
---@field playerSeen fun(game: Meridian): boolean
---@field hullLeft fun(entity: Entity): number
---@field prune fun(records: NpcRecord[]): integer
---@field side fun(record: NpcRecord, faction: string, armed: boolean)
---@field eachShip fun(game: Meridian, visit: fun(entity: Entity, at: Position, record: NpcRecord|nil))
local Common = {
    WARN = { 1.0, 0.45, 0.35 },
    PALE = { 0.75, 0.80, 0.85 },
}

---@param game Meridian
---@return number
function Common.now(game) return game.simTime or 0 end

---@param a NpcPoint
---@param b NpcPoint
---@return number
function Common.distance(a, b)
    local dx, dy, dz = a.x - b.x, a.y - b.y, a.z - b.z
    return math.sqrt(dx * dx + dy * dy + dz * dz)
end

---@param range number[]
---@return number
function Common.between(range) return range[1] + (range[2] - range[1]) * math.random() end

---@param game Meridian
---@return integer
function Common.levelOf(game)
    local _, hostility = game:currentHostility()
    return math.floor(hostility or 0)
end

--- A place `far` from `at`, off to one side.
---@param at NpcPoint
---@param far number
---@return NpcPoint
function Common.away(at, far)
    local a, lift = math.random() * 2 * math.pi, (math.random() - 0.5) * 0.4
    return { x = at.x + math.cos(a) * far, y = at.y + lift * far, z = at.z + math.sin(a) * far }
end

--- The same, clear of any planet's pull.
---@param from NpcPoint
---@param range number[]
---@return NpcPoint|nil
function Common.openSpace(from, range)
    for _ = 1, 10 do
        local at = Common.away(from, Common.between(range))
        if GravityWellSystem:depthAt(Position(at.x, at.y, at.z)) <= 0 then return at end
    end
    return nil
end

--- Whether anything can see the player's ship at all.
---@param game Meridian
---@return boolean
function Common.playerSeen(game)
    return game.playerShip ~= nil and not game.playerDead and not game.docked
        and not game.npcs.playerHidden and game.npcs.playerDetection > 0
end

--- The share of its hull a ship has left.
---@param entity Entity
---@return number
function Common.hullLeft(entity)
    local health = entity:get(CoreComponents.Health)
    return health and health:getMaxHealth() > 0 and health:getCurrentHealth() / health:getMaxHealth() or 1
end

--- Drop the dead from a list: how many of them were shot down.
---@param records NpcRecord[]
---@return integer
function Common.prune(records)
    local fell = 0
    for i = #records, 1, -1 do
        local r = records[i]
        if not NpcLifecycle:isAlive(r) or not NpcLifecycle:isAlive(r.entity) then
            if NpcLifecycle:isDead(r) then fell = fell + 1 end
            table.remove(records, i)
        end
    end
    return fell
end

--- Whose side a ship is on from here, and whether its guns are live. (Of
--- `Factions.Shape` it is on nobody's: no one attacks it.) The guns learn
--- whom to fire on from `Meridian:refreshHostilities`, once all have turned.
---@param record NpcRecord
---@param faction string
---@param armed boolean
function Common.side(record, faction, armed)
    record.faction = faction
    local targetable = record.entity:get(ConstructComponents.Targetable)
    if targetable then targetable:setTeam(faction) end
    if record.battery then
        record.battery.team = faction
        record.battery:setAIActive(armed)
    end
    record.pilot:clearActions(record)
end

--- Every ship flying here that isn't out of a rift, the player's among them.
---@param game Meridian
---@param visit fun(entity: Entity, at: Position, record: NpcRecord|nil)
function Common.eachShip(game, visit)
    for _, record in ipairs(game.npcs.records) do
        if record.faction ~= Factions.Rift and record.faction ~= Factions.Shape and not record.disguise
            and record.body and NpcLifecycle:isActive(record) then
            visit(record.entity, record.body:getPos(), record)
        end
    end
    local ship, here = game.playerShip, game:shipPosition()
    if ship and here and not game.playerDead and not game.docked then visit(ship, here, nil) end
end

return Common
