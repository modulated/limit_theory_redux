local Factions = require("Modules.NPC.Factions")
local NpcLifecycle = require("Modules.NPC.NpcLifecycle")
local PlayerForces = require("Modules.Economy.Managers.PlayerForces")

--- Drones the player left in another system. One waits where it was, marked
--- on the map, and flying up to it brings it aboard. Left too long, or near a
--- rift, it turns: something else flies it, under its old name, and it hunts
--- the player's ships.
---
--- A module's drones are left when the ship jumps with them out of reach. An
--- Assault Drone told to stay in a system without its home waits there too
--- (PlayerForces has it until it turns).
---@return { reach: number, turns: number, nearRift: number, rift: number, wakes: number, strike: number, pickUp: number }
local function cfg() return Config.game.lostDrones end

---@class (exact) LostDroneSave
---@field name string
---@field kind DroneKind|nil the module it flies from; nil: an Assault Drone
---@field systemId integer
---@field at NpcPoint
---@field turnsAt number the game time it turns at
---@field turned boolean

---@class (exact) LostDrone: LostDroneSave
---@field record NpcRecord|nil it, while the player is in its system
---@field wakesAt number|nil turned: when it shows itself

---@class (exact) LostDronesSave
---@field drones LostDroneSave[]
---@field units { id: integer, turnsAt: number }[]

---@class (exact) LostDrones
---@field drones LostDrone[]
---@field units table<integer, number> the Assault Drones left somewhere, and when each turns
---@field systemId integer|nil the system their ships are in
---@field lookAt number
---@field reset fun()
---@field leave fun(game: Meridian)
---@field update fun(game: Meridian)
---@field marks fun(): table<integer, string>
---@field snapshot fun(): LostDronesSave
---@field restore fun(state: LostDronesSave)
local LostDrones = { drones = {}, units = {}, systemId = nil, lookAt = 0 }

local PALE = { 0.80, 0.86, 0.95 }
local WARN = { 1.0, 0.4, 0.3 }

---@param game Meridian
---@return number
local function now(game) return game.simTime or 0 end

---@param a NpcPoint|Position
---@param b NpcPoint|Position
---@return number
local function apart(a, b)
    local dx, dy, dz = a.x - b.x, a.y - b.y, a.z - b.z
    return math.sqrt(dx * dx + dy * dy + dz * dz)
end

---@param game Meridian
---@param systemId integer
---@return string
local function systemName(game, systemId)
    local system = game.galaxy and game.galaxy.systems[systemId]
    return system and system.name or "another system"
end

--- When one left at a place in the current system turns.
---@param game Meridian
---@param at NpcPoint|Position
---@return number
local function turnsAt(game, at)
    for _, zone in ipairs(require("Modules.Exploration.Managers.ResourceZones").zones) do
        if zone.kind == "rift" and apart(zone.position, at) <= cfg().rift then return now(game) + cfg().nearRift end
    end
    return now(game) + cfg().turns
end

function LostDrones.reset()
    LostDrones.drones, LostDrones.units = {}, {}
    LostDrones.systemId, LostDrones.lookAt = nil, 0
end

--- The ship jumps: what is out of its reach stays behind.
---@param game Meridian
function LostDrones.leave(game)
    local here, systemId = game:shipPosition(), game.currentSystemId
    if not here or not systemId then return end
    -- Those that waited here know the player was by
    for _, lost in ipairs(LostDrones.drones) do
        if lost.systemId == systemId and not lost.turned then lost.turnsAt = turnsAt(game, lost.at) end
    end
    local Drones = require("Modules.Constructs.Managers.Drones")
    for _, drone in ipairs(Drones.strays(here, cfg().reach)) do
        local p, name = drone.record.body:getPos(), drone.record.label
        LostDrones.drones[#LostDrones.drones + 1] = {
            name = name, kind = drone.kind, systemId = systemId, at = { x = p.x, y = p.y, z = p.z },
            turnsAt = turnsAt(game, p), turned = false,
        }
        Drones.leave(game, drone)
        game:logMessage(string.format("%s was left behind in %s. It waits there, for a while.", name, systemName(game, systemId)), PALE)
    end
    for _, unit in ipairs(PlayerForces:inSystem(systemId)) do
        local at = unit.at
        if unit.kind == PlayerForces.Kind.Drone and at and PlayerForces.isLeftBehind(unit) then
            LostDrones.units[unit.id] = turnsAt(game, at)
        end
    end
end

--- What a turned one does (Think): the nearest of the player's ships.
---@param game Meridian
---@param npc NpcRecord
---@param home NpcPoint
---@return NpcAction
local function hunt(game, npc, home)
    local Actions = require("Modules.NPC.Actions")
    ---@type Entity|nil, number
    local prey, nearest = nil, math.huge
    local p = npc.body:getPos()
    for _, record in ipairs(game.npcs.records) do
        if record.faction == Factions.Player and record.body and NpcLifecycle:isActive(record) then
            local d = apart(p, record.body:getPos())
            if d < nearest then prey, nearest = record.entity, d end
        end
    end
    local ship, here = game.playerShip, game:shipPosition()
    if ship and here and not game.playerDead and not game.docked and not game.npcs.playerHidden then
        local d = apart(p, here)
        if d < nearest then prey, nearest = ship, d end
    end
    if not prey then return Actions.Orbit(home, 1.5, 45, 4, "Drifting") end
    if nearest > cfg().strike then return Actions.MoveTo(prey, cfg().strike * 0.5, "Hunting") end
    return Actions.Attack(prey)
end

--- Put one in the scene.
---@param game Meridian
---@param lost LostDrone
local function show(game, lost)
    local seed = math.random(1, 2 ^ 30)
    if lost.turned then
        local record = game.npcs:spawn("lostDrone", lost.at, seed)
        if not record then return end
        record.label = lost.name
        ---@return NpcAction
        record.mind = function() return hunt(game, record, lost.at) end
        lost.record = record
        game:alert("LOST DRONE", string.format("%s is still out here. Something else is flying it.", lost.name), WARN)
        return
    end
    local record = game.npcs:spawn("drone", lost.at, seed, lost.kind and require("Modules.Constructs.Managers.Drones").buildOf(lost.kind))
    if not record then return end
    record.label = lost.name
    record.carried = true
    ---@return NpcAction
    record.mind = function() return require("Modules.NPC.Actions").Wait(5, "Waiting for you") end
    lost.record = record
end

--- The Assault Drones that were left: one picked up is no longer lost, one
--- whose time has come is no longer the player's.
---@param game Meridian
local function lookAfterUnits(game)
    for id, at in pairs(LostDrones.units) do
        local unit = PlayerForces:get(id)
        if not unit or not PlayerForces.isLeftBehind(unit) then
            LostDrones.units[id] = nil
        elseif now(game) >= at and unit.systemId ~= game.currentSystemId then
            LostDrones.units[id] = nil
            LostDrones.drones[#LostDrones.drones + 1] = {
                name = unit.name, systemId = unit.systemId, at = unit.at or { x = 0, y = 0, z = 0 }, turnsAt = at, turned = true,
            }
            PlayerForces:remove(id)
            game:logMessage(string.format("%s has stopped answering from %s.", unit.name, systemName(game, unit.systemId)), WARN)
        end
    end
end

--- One in the system the player is in.
---@param game Meridian
---@param lost LostDrone
---@return boolean stays
local function here(game, lost)
    local record = lost.record
    if not record then
        if lost.turned then
            local wakes = lost.wakesAt or now(game) + cfg().wakes
            lost.wakesAt = wakes
            if now(game) < wakes or game.docked then return true end
        end
        show(game, lost)
        return true
    end
    if not NpcLifecycle:isAlive(record) then
        game:logMessage(string.format(lost.turned and "%s is at rest." or "%s was destroyed while it waited.", lost.name),
            lost.turned and PALE or WARN)
        return false
    end
    local at = game:shipPosition()
    if lost.turned or game.playerDead or not at or apart(at, record.body:getPos()) > cfg().pickUp then return true end
    game.npcs:remove(record, "back aboard")
    if lost.kind then require("Modules.Constructs.Managers.Drones").returned(lost.kind) end
    game:logMessage(string.format("%s is back aboard.", lost.name), PALE)
    return false
end

--- Each step (it looks once a second).
---@param game Meridian
function LostDrones.update(game)
    if not game.npcs or not game.galaxy or not game:isTravelGame() then return end
    if LostDrones.systemId ~= game.currentSystemId then
        LostDrones.systemId = game.currentSystemId
        for _, lost in ipairs(LostDrones.drones) do lost.record, lost.wakesAt = nil, nil end
    elseif math.abs(LostDrones.lookAt - now(game)) <= 1 and now(game) < LostDrones.lookAt then
        return
    end
    LostDrones.lookAt = now(game) + 1
    lookAfterUnits(game)
    for i = #LostDrones.drones, 1, -1 do
        local lost = LostDrones.drones[i]
        if lost.systemId == game.currentSystemId then
            if not here(game, lost) then table.remove(LostDrones.drones, i) end
        elseif not lost.turned and now(game) >= lost.turnsAt then
            lost.turned = true
            game:logMessage(string.format("%s has stopped answering from %s.", lost.name, systemName(game, lost.systemId)), WARN)
        end
    end
end

--- What the galaxy map writes by a system.
---@return table<integer, string>
function LostDrones.marks()
    ---@type table<integer, { waiting: integer, silent: integer, name: string }>
    local by = {}
    ---@param systemId integer
    ---@param name string
    ---@param turned boolean
    local function count(systemId, name, turned)
        local mark = by[systemId] or { waiting = 0, silent = 0, name = name }
        by[systemId] = mark
        if turned then mark.silent = mark.silent + 1 else mark.waiting = mark.waiting + 1 end
    end
    for _, lost in ipairs(LostDrones.drones) do count(lost.systemId, lost.name, lost.turned) end
    for id in pairs(LostDrones.units) do
        local unit = PlayerForces:get(id)
        if unit then count(unit.systemId, unit.name, false) end
    end
    ---@type table<integer, string>
    local marks = {}
    for systemId, mark in pairs(by) do
        if mark.waiting + mark.silent == 1 then
            marks[systemId] = mark.name .. (mark.silent == 1 and ": no answer" or ": waiting")
        elseif mark.silent == 0 then
            marks[systemId] = string.format("%d drones waiting", mark.waiting)
        elseif mark.waiting == 0 then
            marks[systemId] = string.format("%d drones: no answer", mark.silent)
        else
            marks[systemId] = string.format("%d drones waiting, %d: no answer", mark.waiting, mark.silent)
        end
    end
    return marks
end

---@return LostDronesSave
function LostDrones.snapshot()
    ---@type LostDroneSave[]
    local drones = {}
    for _, lost in ipairs(LostDrones.drones) do
        drones[#drones + 1] = { name = lost.name, kind = lost.kind, systemId = lost.systemId,
            at = { x = lost.at.x, y = lost.at.y, z = lost.at.z }, turnsAt = lost.turnsAt, turned = lost.turned }
    end
    ---@type { id: integer, turnsAt: number }[]
    local units = {}
    for id, at in pairs(LostDrones.units) do units[#units + 1] = { id = id, turnsAt = at } end
    table.sort(units, function(a, b) return a.id < b.id end)
    return { drones = drones, units = units }
end

---@param state LostDronesSave
function LostDrones.restore(state)
    LostDrones.reset()
    for _, saved in ipairs(state.drones) do
        LostDrones.drones[#LostDrones.drones + 1] = { name = saved.name, kind = saved.kind, systemId = saved.systemId,
            at = saved.at, turnsAt = saved.turnsAt, turned = saved.turned }
    end
    for _, unit in ipairs(state.units) do LostDrones.units[unit.id] = unit.turnsAt end
end

return LostDrones
