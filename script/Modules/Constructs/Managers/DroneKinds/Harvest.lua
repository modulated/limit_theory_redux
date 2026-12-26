local Actions = require("Modules.NPC.Actions")
local Common = require("Modules.Constructs.Managers.DroneKinds.Common")
local ConstructComponents = require("Modules.Constructs.Components")
local MiningBeam = require("Modules.Constructs.Systems.MiningBeam")
local PlayerCargo = require("Modules.Economy.Managers.PlayerCargo")

--- What the harvesting drones share (Pickers, Gleaners, Gravediggers): each
--- flies to a source near the ship, works it for a while, and brings a load
--- back to the hold. What a load takes from the source is taken when it
--- lands, so a drone that is shot down on the way has cost the source nothing.

--- Something they can work.
---@class (exact) DroneDig
---@field key string the same source has the same key each time it is found
---@field at Position|NpcPoint its centre
---@field stand number how far from its centre they work
---@field seconds number how long a load takes, before the ship's own mining rate
---@field entity Entity|nil what the beam cuts; without one there is no beam
---@field style string|nil the beam's look (MiningBeam)
---@field itemId integer|nil what comes out, when that is known
---@field minVolume number|nil minimum free hold volume (m^3) when itemId is nil (default 1)
---@field land fun(from: NpcPoint): integer a load reaches the hold; `from` is where it was worked. Returns how much

---@class (exact) DroneTrade
---@field key DroneKind
---@field rate string the stat of the modules that speed this trade up (FittingDefinition.Stat)
---@field build NpcRoleStats
---@field verb string what one is doing at the source
---@field idle string what it says with nothing to work
---@field find fun(game: Meridian): DroneDig[] what there is to work, the best first

---@class (exact) DroneHarvest
---@field spec fun(trade: DroneTrade): DroneSpec
---@field racked fun(game: Meridian, key: DroneKind): integer
local Harvest = {}

---@return ConfigGameDroneHarvest
local function cfg() return Config.game.drones.harvest end

--- How many the ship's racks of a kind hold together.
---@param game Meridian
---@param key DroneKind
---@return integer
function Harvest.racked(game, key)
    local loadout = game.playerShip and game.playerShip:get(ConstructComponents.Loadout)
    if not loadout then return 0 end
    ---@type integer
    local n = 0
    for _, row in ipairs(loadout:listAbilities()) do
        local ability = row.fitting.ability
        if ability and ability.key == key then n = n + math.floor(ability.magnitude or 1) end
    end
    return n
end

--- How fast a trade's drones work: the ship's harvest speed, and what its
--- modules do for that trade alone (a hull's own knack stays with its tools).
---@param game Meridian
---@param stat string
---@return number
local function rate(game, stat)
    local loadout = game.playerShip and game.playerShip:get(ConstructComponents.Loadout)
    return math.max(0.1, game:fitStat("miningRate", 1) * (loadout and loadout:getStat(stat, 1) or 1))
end

--- Where a drone works its source: on the side the ship is on, a little apart
--- from the others.
---@param dig DroneDig
---@param here NpcPoint|Position
---@param slot integer
---@return NpcPoint
local function spot(dig, here, slot)
    local dx, dy, dz = here.x - dig.at.x, here.y - dig.at.y, here.z - dig.at.z
    local far = math.max(1e-6, math.sqrt(dx * dx + dy * dy + dz * dz))
    local a = slot * 2.39996
    local x, y, z = dx / far + math.cos(a) * 0.3, dy / far + math.sin(a * 1.7) * 0.2, dz / far + math.sin(a) * 0.3
    local k = dig.stand / math.max(1e-6, math.sqrt(x * x + y * y + z * z))
    return { x = dig.at.x + x * k, y = dig.at.y + y * k, z = dig.at.z + z * k }
end

--- Whether the player's hold has no room left for a dig's output.
---@param dig DroneDig
---@return boolean
local function holdFull(dig)
    local hold = PlayerCargo:get()
    if dig.itemId then return hold:getRoomFor(dig.itemId) < 1 end
    return hold:getFreeVolume() < (dig.minVolume or 1)
end

--- One kind of harvesting drone.
---@param trade DroneTrade
---@return DroneSpec
function Harvest.spec(trade)
    ---@type DroneDig[]
    local digs = {}
    local lookAt = 0
    local brought = 0

    --- Its source as last found, or nil when that is spent or out of range.
    ---@param key string|nil
    ---@return DroneDig|nil
    local function found(key)
        if not key then return nil end
        for _, dig in ipairs(digs) do
            if dig.key == key then return dig end
        end
        return nil
    end

    ---@param drone Drone
    local function land(drone)
        local dig = drone.dig
        if dig and drone.laden > 0 and drone.worked and not holdFull(dig) then
            brought = brought + dig.land(drone.worked)
        end
        drone.laden, drone.worked, drone.dig = 0, nil, nil
    end

    ---@type DroneSpec
    return {
        build = trade.build,
        count = function(game) return Harvest.racked(game, trade.key) end,
        job = function(drone, game)
            local ship, reach = assert(game.playerShip), cfg().reach
            if drone.laden > 0 then return Actions.MoveTo(ship, reach * 0.6, "Bringing a load") end
            local here = game:shipPosition()
            if drone.dig and here then
                local at = spot(drone.dig, here, drone.slot)
                if Common.apart(drone.record.body:getPos(), at) <= reach * 0.8 then return Actions.Wait(0.5, trade.verb) end
                return Actions.MoveTo(at, reach * 0.5, "Going to work")
            end
            return Actions.Orbit(ship, 0.30 + 0.05 * drone.slot, 7 + drone.slot, 2, trade.idle)
        end,
        launched = function() lookAt = 0 end,
        step = function(game)
            if Common.now(game) < lookAt then return end
            lookAt = Common.now(game) + 1
            digs = trade.find(game)
        end,
        update = function(game, drone, dt)
            local at, here = drone.record.body:getPos(), game:shipPosition()
            if not here then return nil end
            if drone.laden > 0 then
                if Common.apart(at, here) <= cfg().reach then
                    local dig = drone.dig
                    land(drone)
                    drone.record.pilot:clearActions(drone.record)
                    if dig and holdFull(dig) then
                        return string.format("The hold is full. The %ss are back aboard.", trade.build.label)
                    end
                end
                return nil
            end
            local dig = found(drone.dig and drone.dig.key)
            -- (they share out what there is, the nearest few)
            if not dig and #digs > 0 then dig = digs[(drone.slot - 1) % math.min(#digs, cfg().spread) + 1] end
            if (dig and dig.key) ~= (drone.dig and drone.dig.key) then
                drone.fed = 0
                drone.record.pilot:clearActions(drone.record)
            end
            drone.dig = dig
            local near = dig ~= nil and Common.apart(at, spot(dig, here, drone.slot)) <= cfg().reach
            if dig and near and dig.entity then
                local beam = drone.beam or MiningBeam.new()
                drone.beam = beam
                beam:start(drone.record.entity, dig.entity, nil, dig.style)
                beam:update(dt)
            elseif drone.beam then
                drone.beam:stop()
            end
            if not dig or not near then return nil end
            if holdFull(dig) then
                return string.format("The hold is full. The %ss are back aboard.", trade.build.label)
            end
            drone.fed = drone.fed + dt * rate(game, trade.rate)
            if drone.fed < dig.seconds then return nil end
            drone.fed, drone.laden = 0, 1
            drone.worked = { x = at.x, y = at.y, z = at.z }
            if drone.beam then drone.beam:stop() end
            drone.record.pilot:clearActions(drone.record)
            return nil
        end,
        home = land,
        tally = function() return brought > 0 and string.format("%d brought in", brought) or nil end,
        stop = function() digs, brought = {}, 0 end,
    }
end

return Harvest
