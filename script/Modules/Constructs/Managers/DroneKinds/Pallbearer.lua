local Actions = require("Modules.NPC.Actions")
local Common = require("Modules.Constructs.Managers.DroneKinds.Common")
local Items = require("Shared.Registries.Items")
local Logistics = require("Modules.Economy.Managers.Logistics")
local PlayerFactories = require("Modules.Economy.Managers.PlayerFactories")
local PlayerStations = require("Modules.Economy.Managers.PlayerStations")
local Productions = require("Shared.Registries.Productions")

--- Pallbearers: haulers. They carry goods between the player's own stations
--- in the system: what one is short of, from one that has more than it needs
--- itself. A station needs what its lines take over the next few runs, and
--- the stock its Foremen keep.
---
--- The goods stay on the books of the station they came from until they are
--- handed over, so calling the drones back loses nothing. One shot down on
--- its way loses its load.
---@return { count: integer, hold: number, handling: number, reach: number, runs: integer }
local function cfg() return Config.game.drones.pallbearer end

--- What one is carrying, or on its way to fetch.
---@class (exact) PallbearerLoad
---@field item integer
---@field units integer
---@field from string the station's key
---@field to string
---@field taken boolean

---@type table<Drone, PallbearerLoad>
local loads = setmetatable({}, { __mode = "k" })
local carried = 0

---@param itemId integer
---@return integer units how many one can carry at once
local function lift(itemId)
    local def = Items:getDefinition(itemId)
    local volume = def and (def.volume or def.mass) or 0
    return volume > 0 and math.max(1, math.floor(cfg().hold / volume)) or 1
end

--- How close it comes to load: ships steer clear of a hull, so well off it.
---@param radius number the station's
---@return number
local function berth(radius) return radius * 1.2 + cfg().reach end

--- What a station wants to have in store, by item id.
---@param key string
---@return table<integer, integer>
local function needs(key)
    ---@type table<integer, integer>
    local want = {}
    for _, lease in ipairs(PlayerFactories:leases(key)) do
        local recipe = Productions:getDefinition(lease.id)
        local runs = math.min(lease.runs or cfg().runs, cfg().runs)
        for _, entry in ipairs(recipe and recipe.inputs or {}) do
            local id = entry.item.id
            want[id] = (want[id] or 0) + entry.count * runs
        end
    end
    for _, row in ipairs(Logistics:buffers(key)) do
        want[row.item.id] = math.max(want[row.item.id] or 0, row.target)
    end
    return want
end

--- What is already on its way out of a station, or into it.
---@param side "from"|"to"
---@param key string
---@param itemId integer
---@return integer
local function promised(side, key, itemId)
    ---@type integer
    local units = 0
    for _, load in pairs(loads) do
        if load[side] == key and load.item == itemId then units = units + load.units end
    end
    return units
end

--- The load that is missed the most, as a share of what its station wants.
---@param game Meridian
---@return PallbearerLoad|nil
local function nextLoad(game)
    ---@type { key: string, want: table<integer, integer> }[]
    local stations = {}
    for _, station in ipairs(PlayerStations:inSystem(game.currentSystemId or 1)) do
        local key = PlayerStations.keyOf(station.id)
        if game:basePlace(key) then stations[#stations + 1] = { key = key, want = needs(key) } end
    end
    ---@type PallbearerLoad|nil, number
    local best, emptiest = nil, 1
    for _, to in ipairs(stations) do
        local store = PlayerFactories:hangar(to.key)
        for id, want in pairs(to.want) do
            local have = store:count(id) + promised("to", to.key, id)
            local full = have / want
            local room = store:getRoomFor(id) - promised("to", to.key, id)
            if room > 0 and (full < emptiest or (best and full == emptiest and id < best.item)) then
                for _, from in ipairs(stations) do
                    local other = PlayerFactories:hangar(from.key)
                    local spare = other ~= store and other:count(id) - (from.want[id] or 0) - promised("from", from.key, id) or 0
                    if spare > 0 then
                        best = { item = id, units = math.min(want - have, spare, room, lift(id)), from = from.key, to = to.key, taken = false }
                        emptiest = full
                        break
                    end
                end
            end
        end
    end
    return best
end

---@param itemId integer
---@return string
local function named(itemId)
    local def = Items:getDefinition(itemId)
    return def and def.displayName or "goods"
end

---@type DroneSpec
return {
    build = {
        label = "Pallbearer", maxHealth = 420, maxShield = 0, shieldRegen = 0, scale = 0.010, gunship = false,
        sizeClass = "small", archetype = "pallbearer", maxSpeed = 1.2, accel = 0.6, turnRate = 2.0,
    },
    count = function() return cfg().count end,
    roams = true,
    refuse = function(game)
        ---@type table<StockComponent, boolean>
        local stores = {}
        local own, apart = 0, 0
        for _, station in ipairs(PlayerStations:inSystem(game.currentSystemId or 1)) do
            local store = PlayerFactories:hangar(PlayerStations.keyOf(station.id))
            own = own + 1
            if not stores[store] then apart = apart + 1 end
            stores[store] = true
        end
        if own < 2 then return "You need two stations of your own in this system." end
        if apart < 2 then return "Your stations share one store already." end
        return nil
    end,
    launched = function(drone) loads[drone] = nil end,
    job = function(drone, game)
        local load = loads[drone]
        if not load then return Actions.Wait(2, "Nothing to carry") end
        local key = load.taken and load.to or load.from
        local at, radius = game:basePlace(key)
        if not at then return Actions.Wait(1, "Nothing to carry") end
        local text = string.format(load.taken and "Carrying %s to %s" or "Fetching %s from %s", named(load.item), game:baseName(key))
        if Common.apart(drone.record.body:getPos(), at) <= berth(radius) then return Actions.Wait(1, text) end
        return Actions.MoveTo(at, berth(radius) - cfg().reach * 0.5, text)
    end,
    update = function(game, drone, dt)
        local load = loads[drone]
        if not load then
            if Common.now(game) < drone.thinkAt then return nil end
            drone.thinkAt = Common.now(game) + 2
            local fresh = nextLoad(game)
            if fresh then
                loads[drone] = fresh
                drone.fed = 0
                drone.record.pilot:clearActions(drone.record)
            end
            return nil
        end
        local at, radius = game:basePlace(load.taken and load.to or load.from)
        if not at or not game:basePlace(load.to) then
            loads[drone] = nil -- (the station is gone)
            return nil
        end
        if Common.apart(drone.record.body:getPos(), at) > berth(radius) then return nil end
        drone.fed = drone.fed + dt
        if drone.fed < cfg().handling then return nil end
        drone.fed = 0
        local from = PlayerFactories:hangar(load.from)
        if load.taken then
            carried = carried + from:moveTo(PlayerFactories:hangar(load.to), load.item, load.units, Common.now(game))
            loads[drone] = nil
            drone.thinkAt = 0
        else
            load.units = math.min(load.units, from:count(load.item))
            load.taken = true
            if load.units < 1 then loads[drone] = nil end
        end
        drone.record.pilot:clearActions(drone.record)
        return nil
    end,
    lost = function(game, drone)
        local load = loads[drone]
        loads[drone] = nil
        if load and load.taken then
            local gone = PlayerFactories:hangar(load.from):remove(load.item, load.units)
            if gone > 0 then
                game:logMessage(string.format("%d %s went with it.", gone, named(load.item)), { 1.0, 0.4, 0.3 })
            end
        end
        return nil
    end,
    tally = function()
        return carried > 0 and string.format("%d units carried", carried) or nil
    end,
    stop = function()
        for drone in pairs(loads) do loads[drone] = nil end
        carried = 0
    end,
}
