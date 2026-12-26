local Common = require("Modules.Constructs.Managers.DroneKinds.Common")
local NpcSystem = require("Modules.NPC.Systems.NpcSystem")

--- The drones a ship's modules fly beside it. The same command that sends a
--- kind out calls it back. How each kind flies is in its own file
--- (DroneKinds/); this launches them, calls them back and builds lost ones
--- again.
---
--- A ship flies only so many at once, by its size, over all its modules
--- (Config.game.drones.control). The fighters a carrier's own bays launch
--- don't count (CarrierBays).
---
--- One that is lost is built again aboard after a while, or on docking. None
--- are saved: a loaded game, or another system, has them all aboard.
---@alias DroneKind "familiar"|"carrionDrones"|"grotesques"|"choir"|"repairDrone"|"pickers"|"gleaners"|"gravediggers"|"lanterns"|"pallbearers"

---@class (exact) Drone
---@field kind DroneKind
---@field record NpcRecord
---@field slot integer its place in the flock
---@field target Entity|nil the ship it has gone for
---@field thinkAt number when it next makes up its mind
---@field wreck SalvageHulk|nil what it is feeding on
---@field fed number seconds it has fed for
---@field laden number what it is bringing back: a share of the hull, or 1 with a load for the hold
---@field dig DroneDig|nil what it is harvesting
---@field worked NpcPoint|nil where it worked for the load it carries
---@field beam MiningBeam|nil its cutting beam

---@class (exact) Drones
---@field out Drone[]
---@field readyAt table<DroneKind, number[]> when each lost one is built again
---@field control fun(game: Meridian): integer
---@field toggle fun(game: Meridian, kind: DroneKind): string|nil, string|nil
---@field bringIn fun(game: Meridian, kind: DroneKind|nil)
---@field recall fun(game: Meridian, kind: DroneKind|nil): integer
---@field refill fun(game: Meridian)
---@field update fun(game: Meridian, dt: number)
---@field reset fun()
---@field roams fun(drone: Drone): boolean whether it goes far from the ship
---@field strays fun(here: Position, reach: number): Drone[]
---@field leave fun(game: Meridian, drone: Drone)
---@field returned fun(kind: DroneKind)
---@field buildOf fun(kind: DroneKind): NpcRoleStats
local Drones = { out = {}, readyAt = {} }

---@type table<DroneKind, DroneSpec>
local KINDS = {
    familiar = require("Modules.Constructs.Managers.DroneKinds.Familiar"),
    carrionDrones = require("Modules.Constructs.Managers.DroneKinds.Carrion"),
    grotesques = require("Modules.Constructs.Managers.DroneKinds.Grotesque"),
    choir = require("Modules.Constructs.Managers.DroneKinds.Choir"),
    repairDrone = require("Modules.Constructs.Managers.DroneKinds.Mender"),
    pickers = require("Modules.Constructs.Managers.DroneKinds.Picker"),
    gleaners = require("Modules.Constructs.Managers.DroneKinds.Gleaner"),
    gravediggers = require("Modules.Constructs.Managers.DroneKinds.Gravedigger"),
    lanterns = require("Modules.Constructs.Managers.DroneKinds.Lantern"),
    pallbearers = require("Modules.Constructs.Managers.DroneKinds.Pallbearer"),
}
local PALE = { 0.80, 0.86, 0.95 }
local RED = { 1.0, 0.4, 0.3 }

---@param kind DroneKind
---@return string|nil
local function nameOf(kind) return KINDS[kind].build.label end

---@param drone Drone
---@return boolean
function Drones.roams(drone) return KINDS[drone.kind].roams == true end

--- How many drones the ship can fly at once.
---@param game Meridian
---@return integer
function Drones.control(game)
    local control = Config.game.drones.control
    return control[game:playerHullClass()] or control.S
end

---@param kind DroneKind
---@return integer
local function flying(kind)
    local n = 0
    for _, drone in ipairs(Drones.out) do
        if drone.kind == kind then n = n + 1 end
    end
    return n
end

--- When the lost ones of a kind are built again.
---@param kind DroneKind
---@return number[]
local function lostOf(kind)
    local lost = Drones.readyAt[kind]
    if not lost then
        lost = {}
        Drones.readyAt[kind] = lost
    end
    return lost
end

--- How many of a kind are aboard and whole.
---@param game Meridian
---@param kind DroneKind
---@return integer
local function aboard(game, kind)
    local lost = lostOf(kind)
    for i = #lost, 1, -1 do
        -- (more than a whole wait away: it was lost in another game)
        local left = lost[i] - Common.now(game)
        if left <= 0 or left > Config.game.drones.rebuild then table.remove(lost, i) end
    end
    return KINDS[kind].count(game) - #lost
end

--- It is no longer out.
---@param i integer its place in Drones.out
local function drop(i)
    local drone = table.remove(Drones.out, i)
    if drone.beam then drone.beam:stop() end
end

--- What a kind did while it was out, to say after something else.
---@param kind DroneKind
---@return string
local function deeds(kind)
    local tally = KINDS[kind].tally
    local did = tally and tally()
    return did and "  ·  " .. did or ""
end

--- What a drone does (Think).
---@param drone Drone
---@param game Meridian
---@return NpcAction
local function job(drone, game)
    local ship = game.playerShip
    if not ship or not ship:isValid() then return require("Modules.NPC.Actions").Wait(1) end
    if Common.dead(drone.target) then drone.target = nil end
    return KINDS[drone.kind].job(drone, game)
end

--- Send a kind out, or call back the ones that are.
---@param game Meridian
---@param kind DroneKind
---@return string|nil said, string|nil problem
function Drones.toggle(game, kind)
    local spec, name = KINDS[kind], nameOf(kind)
    if flying(kind) > 0 then
        local n = flying(kind)
        Drones.bringIn(game, kind)
        local did = deeds(kind)
        Drones.recall(game, kind)
        return (n == 1 and name .. " back aboard" or string.format("%d %ss back aboard", n, name)) .. did
    end
    local here = game:shipPosition()
    if not here or not game.npcs then return nil, "not here" end
    local problem = spec.refuse and spec.refuse(game)
    if problem then return nil, problem end
    local ready = aboard(game, kind)
    if ready < 1 then
        return nil, string.format("%s: building another, %.0fs", name, math.max(1, lostOf(kind)[1] - Common.now(game)))
    end
    local control = Drones.control(game)
    local free = control - #Drones.out
    if free < 1 then
        return nil, string.format("This ship can fly %d drones at once. Call some back first.", control)
    end
    local sent = 0
    for i = 1, math.min(ready, free) do
        local a = i * 2.39996
        local record = game.npcs:spawn("drone", { x = here.x + math.cos(a) * 0.4, y = here.y - 0.08, z = here.z + math.sin(a) * 0.4 },
            math.random(1, 2 ^ 30), spec.build)
        if record then
            record.carried = true
            ---@type Drone
            local drone = { kind = kind, record = record, slot = i, thinkAt = 0, fed = 0, laden = 0 }
            ---@return NpcAction
            record.mind = function() return job(drone, game) end
            if spec.launched then spec.launched(drone) end
            Drones.out[#Drones.out + 1] = drone
            sent = sent + 1
        end
    end
    if sent == 0 then return nil, "no room to launch" end
    local said = sent == 1 and name .. " away" or string.format("%d %ss away", sent, name)
    if ready > free then said = string.format("%s: this ship can fly %d drones at once", said, control) end
    return said
end

--- What they carry goes aboard with them.
---@param game Meridian
---@param kind DroneKind|nil
function Drones.bringIn(game, kind)
    if game.playerDead then return end
    for _, drone in ipairs(Drones.out) do
        local home = KINDS[drone.kind].home
        if home and (not kind or drone.kind == kind) and NpcSystem:isAlive(drone.record) then home(drone) end
    end
end

--- Bring them back aboard: one kind, or all of them.
---@param game Meridian
---@param kind DroneKind|nil
---@return integer count how many came back
function Drones.recall(game, kind)
    local back = 0
    for i = #Drones.out, 1, -1 do
        local drone = Drones.out[i]
        if not kind or drone.kind == kind then
            drop(i)
            if game.npcs and NpcSystem:isAlive(drone.record) then
                game.npcs:remove(drone.record, "back aboard")
                back = back + 1
            end
        end
    end
    for each, spec in pairs(KINDS) do
        if spec.stop and flying(each) == 0 then spec.stop() end
    end
    return back
end

--- Docked: they land, and lost ones are replaced.
---@param game Meridian
function Drones.refill(game)
    Drones.bringIn(game)
    Drones.recall(game)
    Drones.readyAt = {}
end

--- The rest of a kind come home by themselves.
---@param game Meridian
---@param kind DroneKind
---@param why string
local function homeAll(game, kind, why)
    Drones.bringIn(game, kind)
    local did = deeds(kind)
    if Drones.recall(game, kind) > 0 then game:logMessage(why .. did, PALE) end
end

--- Each frame.
---@param game Meridian
---@param dt number
function Drones.update(game, dt)
    if #Drones.out == 0 then return end
    local ship = game.playerShip
    if game.playerDead or not ship or not ship:isValid() or not game.npcs then
        Drones.recall(game)
        return
    end
    for kind, spec in pairs(KINDS) do
        if spec.step and flying(kind) > 0 then spec.step(game, dt) end
    end
    ---@type { kind: DroneKind, why: string }[]
    local home = {}
    for i = #Drones.out, 1, -1 do
        local drone = Drones.out[i]
        local record, spec = drone.record, KINDS[drone.kind]
        ---@type string|nil
        local why
        if NpcSystem:isDead(record) then
            drop(i)
            table.insert(lostOf(drone.kind), Common.now(game) + Config.game.drones.rebuild)
            game:logMessage(record.label .. " was destroyed. Another is being built aboard.", RED)
            why = spec.lost and spec.lost(game, drone)
        elseif NpcSystem:isRemoved(record) then
            drop(i)
        else
            why = spec.update(game, drone, dt)
        end
        if why then home[#home + 1] = { kind = drone.kind, why = why } end
    end
    for _, call in ipairs(home) do homeAll(game, call.kind, call.why) end
    for kind, spec in pairs(KINDS) do
        if spec.stop and flying(kind) == 0 then spec.stop() end
    end
end

--- The ones out further than `reach` from the ship.
---@param here Position
---@param reach number
---@return Drone[]
function Drones.strays(here, reach)
    ---@type Drone[]
    local far = {}
    for _, drone in ipairs(Drones.out) do
        if NpcSystem:isAlive(drone.record) and Common.apart(drone.record.body:getPos(), here) > reach then far[#far + 1] = drone end
    end
    return far
end

--- The ship jumps without one (LostDrones): another is built aboard.
---@param game Meridian
---@param drone Drone
function Drones.leave(game, drone)
    for i, other in ipairs(Drones.out) do
        if other == drone then
            drop(i)
            table.insert(lostOf(drone.kind), Common.now(game) + Config.game.drones.rebuild)
            return
        end
    end
end

--- One left behind is aboard again: there is no need to build another.
---@param kind DroneKind
function Drones.returned(kind) table.remove(lostOf(kind)) end

---@param kind DroneKind
---@return NpcRoleStats
function Drones.buildOf(kind) return KINDS[kind].build end

--- Another system, or another game: any that were out are aboard.
function Drones.reset()
    for i = #Drones.out, 1, -1 do drop(i) end
    for _, spec in pairs(KINDS) do
        if spec.stop then spec.stop() end
    end
end

return Drones
