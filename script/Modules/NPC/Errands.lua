local Actions = require("Modules.NPC.Actions")
local Marauding = require("Modules.NPC.Jobs.Marauding")
local Patrolling = require("Modules.NPC.Jobs.Patrolling")
local Transport = require("Modules.NPC.Jobs.Transport")

--- What a ship of the system is in the middle of, kept with the save
--- (Residents) so that it carries on where it was: a hauler to the stations
--- still ahead of it with the goods meant for each, a patrol round the rest
--- of its round, a pirate at its hunting ground, a worker on the rest of its
--- shift. Miners, guards and pirates with plunder aboard need nothing kept:
--- what they carry and who they guard says what they do next.

--- A stop still ahead of a hauler: a station (its key) or a place.
---@class (exact) SavedStop
---@field dock string|nil
---@field at NpcPoint|nil
---@field load CargoOrder[]|nil
---@field deliver CargoOrder[]|nil

---@class (exact) SavedErrand
---@field kind "haul"|"leave"|"patrol"|"maraud"|"shift"
---@field name string|nil a haul's
---@field stops SavedStop[]|nil a haul's
---@field gate integer|nil the system whose gate it leaves by
---@field nodes NpcPoint[]|nil what is left of a patrol's round
---@field at NpcPoint|nil a hunting ground
---@field radius number|nil
---@field dock string|nil the station of a shift
---@field seconds number|nil what is left of it

---@class (exact) Errands
---@field save fun(npc: NpcRecord): SavedErrand|nil
---@field resume fun(npc: NpcRecord, errand: SavedErrand, places: SystemPlaces)
local Errands = {}

---@param npc NpcRecord
---@return SavedErrand|nil
function Errands.save(npc)
    for _, action in ipairs(npc.pilot.actions) do
        local errand = action:errand(npc)
        if errand then return errand end
    end
    return nil
end

---@param places SystemPlaces
---@param key string|nil
---@return StationDock|nil
local function dockBy(places, key)
    for _, dock in ipairs(places.docks or {}) do
        if key and dock.key == key then return dock end
    end
    return nil
end

--- Set a ship back to what it was doing. What is gone since (a station, a
--- gate) is left out; with nothing left of it, the pilot thinks of something
--- else.
---@param npc NpcRecord
---@param errand SavedErrand
---@param places SystemPlaces
function Errands.resume(npc, errand, places)
    ---@type JumpGatePlacement|nil
    local gate
    for _, g in ipairs(places.gates or {}) do
        if errand.gate and g.destination.id == errand.gate then gate = g end
    end
    if errand.kind == "haul" then
        ---@type (NpcPoint|TransportStop)[]
        local stops = {}
        for _, stop in ipairs(errand.stops or {}) do
            local dock = dockBy(places, stop.dock)
            if dock then
                stops[#stops + 1] = { dock = dock, load = stop.load, deliver = stop.deliver }
            elseif stop.at then
                stops[#stops + 1] = stop.at
            end
        end
        if #stops > 0 or gate then npc.pilot:pushAction(Transport(stops, gate, errand.name)) end
    elseif errand.kind == "leave" and gate then
        npc.pilot:pushAction(Actions.LeaveSystem(gate))
    elseif errand.kind == "patrol" and errand.nodes then
        npc.pilot:pushAction(Patrolling(errand.nodes))
    elseif errand.kind == "maraud" and errand.at then
        npc.pilot:pushAction(Marauding(errand.at, errand.radius or 1))
    elseif errand.kind == "shift" then
        local dock = dockBy(places, errand.dock)
        if dock then npc.shiftLeft = { dock = dock, seconds = errand.seconds or 0 } end
    end
end

return Errands
