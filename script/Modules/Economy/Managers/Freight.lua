local Items = require("Shared.Registries.Items")
local Economy = require("Modules.Economy.Components")
local StationTradeSystem = require("Modules.Economy.Systems.StationTradeSystem")

--- What comes into a system and what leaves it: on haulers, through the
--- gates. Nothing arrives at a station or leaves it unseen any more; a
--- hauler that jumps in carries an import run, one that jumps out an
--- export run (Config.game.freight).
---
---   import  the goods no station of the system makes, that a station is
---           short of (below `importBelow` of its target): filled toward
---           the target, the neediest first, up to the hauler's budget
---   export  what a station holds beyond `exportAbove` of its target, the
---           biggest pile first, up to the budget and what the markets
---           beyond take of the station (its allowance, `update`)
---
--- Either way the goods come from or go to the system at the other end of
--- the gate: the ledger of one of its stations (GalaxyEconomy), when it has
--- one. Shoot the hauler down and the goods are lost (or looted); a system
--- whose traders are kept away goes short.
---@class Freight
local Freight = {}

---@return table
local function cfg() return Config.game.freight end

--- Every item a station of the system makes.
---@param stations StationEntity[]
---@return table<integer, boolean>
function Freight.madeIn(stations)
    local made = {}
    for _, station in ipairs(stations) do
        local productionCmp = station:isValid() and station:get(Economy.Production)
        for _, recipe in ipairs(productionCmp and productionCmp:getRecipes() or {}) do
            for _, entry in ipairs(recipe.outputs) do made[entry.item.id] = true end
        end
    end
    return made
end

---@param id integer
---@return number
local function priceOf(id)
    local def = Items:getDefinition(id)
    return def and def.startEquilibriumPrice or Config.game.trade.defaultPrice
end

--- Fill a run from candidate lines `{ id, units, worth }`: the biggest worth
--- first, until the budget is spent (each line cut to what is left of it).
---@param lines table[]
---@param budget number
---@return CargoOrder[]
local function fill(lines, budget)
    table.sort(lines, function(a, b)
        if a.worth ~= b.worth then return a.worth > b.worth end
        return a.id < b.id
    end)
    local orders = {}
    for _, line in ipairs(lines) do
        if budget <= 0 or #orders >= cfg().maxLines then break end
        local price = priceOf(line.id)
        local units = math.min(line.units, math.floor(budget / math.max(1, price)))
        if units >= 1 then
            orders[#orders + 1] = { id = line.id, units = units }
            budget = budget - units * price
        end
    end
    return orders
end

---@param station StationEntity
---@param id integer
---@return boolean
local function rebuildWants(station, id)
    local Attrition = package.loaded["Modules.Economy.Managers.Attrition"]
    return Attrition ~= nil and Attrition:wanted(station, id) > 0
end

---@param station StationEntity
---@return boolean
local function lawful(station)
    return station:isValid() and not station.isHideout and station:get(Economy.Stock) ~= nil
end

--- A hauler's budget for one run.
---@param rng RNG
---@return number
function Freight.budget(rng)
    local b = cfg().budget
    return rng:getUniformRange(b[1], b[2])
end

--- An import run: the station that most needs what the system cannot make,
--- and the goods for it; nil when no station is short.
---@param stations StationEntity[]
---@param rng RNG
---@return StationEntity|nil, CargoOrder[]|nil
function Freight.importRun(stations, rng)
    local made = Freight.madeIn(stations)
    local best, bestLines, bestWorth = nil, nil, 0
    for _, station in ipairs(stations) do
        if lawful(station) then
            local stock = station:get(Economy.Stock)
            ---@cast stock StockComponent
            local lines, worth = {}, 0
            for _, row in ipairs(StationTradeSystem:listing(station)) do
                local id = row.item.id
                -- (not a part a rebuild order is waiting for: the order
                -- ships it in itself if the system never makes it, Attrition)
                if not made[id] and not rebuildWants(station, id) then
                    local target = StationTradeSystem:targetStock(station, id)
                    local held = stock:count(id)
                    if held < target * cfg().importBelow then
                        local units = math.floor(target * cfg().importTo - held)
                        local w = units * priceOf(id)
                        lines[#lines + 1] = { id = id, units = units, worth = w }
                        worth = worth + w
                    end
                end
            end
            if worth > bestWorth then best, bestLines, bestWorth = station, lines, worth end
        end
    end
    if not best or not bestLines then return nil, nil end
    local orders = fill(bestLines, Freight.budget(rng))
    if #orders == 0 then return nil, nil end
    return best, orders
end

--- What the markets beyond take of a station's surplus, in credits' worth
--- an hour (`exportBudget`, by kind of station).
---@param station StationEntity
---@return number
local function exportRate(station)
    local budgets = cfg().exportBudget
    return station.isTradeHub and budgets.tradeHub or budgets.standard
end

--- What a station may ship out now (an hour's worth at first).
---@param station StationEntity
---@return number
local function allowance(station)
    return station.exportAllowance or exportRate(station)
end

--- The markets beyond take a station's surplus at its export rate: an
--- allowance that builds up (to `exportBank` hours of it) and that the
--- haulers' export runs spend.
---@param stations StationEntity[]
---@param dt number
function Freight.update(stations, dt)
    for _, station in ipairs(stations) do
        if station:isValid() and not station.isHideout then
            local rate = exportRate(station)
            station.exportAllowance = math.min(rate * cfg().exportBank,
                allowance(station) + rate * dt / 3600)
        end
    end
end

--- An export run: the station with the most worth over its targets, and
--- that surplus, as much as its export allowance and the hauler's budget
--- take; nil when no station has any to ship.
---@param stations StationEntity[]
---@param rng RNG
---@return StationEntity|nil, CargoOrder[]|nil
function Freight.exportRun(stations, rng)
    local best, bestLines, bestWorth = nil, nil, 0
    for _, station in ipairs(stations) do
        if lawful(station) and allowance(station) >= cfg().minExportWorth then
            local stock = station:get(Economy.Stock)
            ---@cast stock StockComponent
            local lines, worth = {}, 0
            for _, row in ipairs(StationTradeSystem:listing(station)) do
                local id = row.item.id
                local spare = math.floor(stock:count(id) - StationTradeSystem:targetStock(station, id) * cfg().exportAbove)
                if spare >= 1 and row.item.group ~= "Waste" then
                    local w = spare * priceOf(id)
                    lines[#lines + 1] = { id = id, units = spare, worth = w }
                    worth = worth + w
                end
            end
            if worth > bestWorth then best, bestLines, bestWorth = station, lines, worth end
        end
    end
    if not best or not bestLines or bestWorth < cfg().minExportWorth then return nil, nil end
    local orders = fill(bestLines, math.min(Freight.budget(rng), allowance(best)))
    if #orders == 0 then return nil, nil end
    local spent = 0
    for _, order in ipairs(orders) do spent = spent + order.units * priceOf(order.id) end
    best.exportAllowance = allowance(best) - spent
    return best, orders
end

--- The ledgers of a system the player is not in (GalaxyEconomy), if any.
---@param systemId integer|nil
---@return table[]
local function ledgersOf(systemId)
    local GalaxyEconomy = package.loaded["Modules.Economy.Managers.GalaxyEconomy"]
    local out = {}
    if not GalaxyEconomy or not systemId then return out end
    for _, ledger in pairs(GalaxyEconomy.stations) do
        if ledger.systemId == systemId then out[#out + 1] = ledger end
    end
    return out
end

--- Goods carried out of the system arrive at the far end of the gate: in
--- the stock of the station of that system that has least of each.
---@param systemId integer|nil the gate's destination
---@param manifest CargoOrder[]|nil
function Freight.arriveAt(systemId, manifest)
    local ledgers = ledgersOf(systemId)
    if #ledgers == 0 or not manifest then return end
    for _, stack in ipairs(manifest) do
        local dest, least = nil, math.huge
        for _, ledger in ipairs(ledgers) do
            local held = ledger.stock[stack.id] or 0
            if ledger.target[stack.id] and held < least then dest, least = ledger, held end
        end
        dest = dest or ledgers[1]
        dest.stock[stack.id] = (dest.stock[stack.id] or 0) + stack.units
    end
end

--- Goods carried into the system come out of the system behind the gate:
--- taken from its stations' stock where they have it (an open galaxy has
--- more beyond, so a run is never cut short for want of them).
---@param systemId integer|nil the gate's destination
---@param orders CargoOrder[]
function Freight.departFrom(systemId, orders)
    local ledgers = ledgersOf(systemId)
    for _, order in ipairs(orders) do
        local need = order.units
        for _, ledger in ipairs(ledgers) do
            local held = ledger.stock[order.id] or 0
            local take = math.min(held, need)
            if take > 0 then
                ledger.stock[order.id] = held - take
                need = need - take
            end
            if need <= 0 then break end
        end
    end
end

return Freight
