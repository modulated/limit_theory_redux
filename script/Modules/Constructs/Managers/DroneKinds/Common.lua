local Factions = require("Modules.NPC.Factions")
local NpcSystem = require("Modules.NPC.Systems.NpcSystem")

--- What the kinds of drone (Drones.lua) share.
---@class (exact) DroneCommon
---@field now fun(game: Meridian): number
---@field apart fun(a: NpcPoint|Position, b: NpcPoint|Position): number
---@field isPrey fun(game: Meridian, record: NpcRecord, range: number): boolean
---@field dead fun(target: Entity|nil): boolean
local Common = {}

--- One kind of drone: what it is, and how it flies. The manager launches it,
--- counts it, builds it again when it is lost and calls it back.
---@class (exact) DroneSpec
---@field build NpcRoleStats
---@field count fun(game: Meridian): integer how many are aboard, all told
---@field refuse nil|fun(game: Meridian): string|nil why it won't go out now
---@field launched nil|fun(drone: Drone) one has been launched
---@field job fun(drone: Drone, game: Meridian): NpcAction what it does (Think)
---@field step nil|fun(game: Meridian, dt: number) once a frame, while any of the kind are out
---@field update fun(game: Meridian, drone: Drone, dt: number): string|nil each one, each frame; a text sends it home, saying that
---@field stop nil|fun() none of the kind are out any more
---@field home nil|fun(drone: Drone) one is about to come aboard, with what it carries
---@field tally nil|fun(): string|nil what they did while they were out
---@field roams boolean|nil it goes far from the ship: never hurried back to its side
---@field lost nil|fun(game: Meridian, drone: Drone): string|nil one was shot down; a text sends the rest home, saying that

---@param game Meridian
---@return number
function Common.now(game) return game.simTime or 0 end

---@param a NpcPoint|Position
---@param b NpcPoint|Position
---@return number
function Common.apart(a, b)
    local dx, dy, dz = a.x - b.x, a.y - b.y, a.z - b.z
    return math.sqrt(dx * dx + dy * dy + dz * dz)
end

--- An enemy within `range` of the ship.
---@param game Meridian
---@param record NpcRecord
---@param range number
---@return boolean
function Common.isPrey(game, record, range)
    local here = game:shipPosition()
    return here ~= nil and record.body ~= nil and NpcSystem:isAlive(record)
        and Factions.isHostile(Factions.Player, record.faction) and Common.apart(here, record.body:getPos()) <= range
end

--- Whether what it was after is gone.
---@param target Entity|nil
---@return boolean
function Common.dead(target) return target ~= nil and not NpcSystem:isAlive(target) end

return Common
