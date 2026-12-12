local Items = require("Shared.Registries.Items")
local Productions = require("Shared.Registries.Productions")

--- The economies of the systems the player is not in, kept going cheaply.
---
--- Only the system the player is in exists in full. Every other system the
--- player has been to keeps a ledger of its stations here: what each holds,
--- what it makes, and what it likes to keep on its shelves. Every
--- `Config.game.galaxyEconomy.interval` seconds each of those ledgers moves
--- on by the time gone by:
---
---  * its production lines run, off its own stock (inputs there, outputs
---    below the store's ceiling), as a station's lines do;
---  * what it cannot make trickles in as imports, up to a share of its target
---    (it has no ships: the live system's come through the gates, Freight);
---  * NPC trade evens its shelves out: every good drifts toward its target
---    (`settleTime`), which itself wanders by up to `noise` of it (demand
---    comes and goes), so a glut is sold off and a shortage restocked over
---    time, and prices move.
---
--- Prices come from the same scarcity rule the live markets use
--- (StationTradeSystem:basePrice). The market notes (MarketIntel) are kept
--- current from them, so the station screen shows what the markets of nearby
--- systems are doing now, within the datalink's reach. And a station the
--- player comes back to opens with the ledger's shelves, not fresh ones.
---
--- Systems never visited have no stations yet (a system's stations are built
--- with its planets). They get provisional ones instead (`seedGalaxy`), made
--- from the system's seed by the same rules -- what each makes, what it keeps
--- on its shelves, some of the local ore -- and kept going the same way. On
--- the first visit the real stations take the provisional shelves over for
--- every good they deal in too, so the prices carry on.
---@class GalaxyEconomy
local GalaxyEconomy = {
    ---@type table<string, table> station key -> ledger
    stations = {},
    timer = 0,
}

---@return table
local function cfg()
    return Config.game.galaxyEconomy
end

--- A new game: nothing kept.
function GalaxyEconomy:reset()
    self.stations = {}
    self.timer = 0
end

--- Write a station down as it leaves the scene (a jump).
---@param key string
---@param systemId integer
---@param label string
---@param station StationEntity
---@param now number the game clock
function GalaxyEconomy:record(key, systemId, label, station, now)
    local Economy = require("Modules.Economy.Components")
    local StationTradeSystem = require("Modules.Economy.Systems.StationTradeSystem")
    local stockCmp = station:get(Economy.Stock)
    if not key or not stockCmp then return end
    local ledger = {
        systemId = systemId,
        label = label,
        hostility = station.systemHostility,
        isHideout = station.isHideout or nil,
        at = now,
        stock = {},
        target = {},
        recipes = {},
        seed = (self.stations[key] and self.stations[key].seed) or (#key * 7919 + systemId * 104729),
    }
    for _, row in ipairs(StationTradeSystem:listing(station)) do
        ledger.target[row.item.id] = StationTradeSystem:targetStock(station, row.item.id)
    end
    for itemId, units in pairs(stockCmp.units or {}) do
        if units and units > 0 then ledger.stock[itemId] = units end
    end
    local productionCmp = station:get(Economy.Production)
    for _, line in ipairs(productionCmp and productionCmp:getLines() or {}) do
        if Productions:getDefinition(line.id) then
            ledger.recipes[#ledger.recipes + 1] = {
                id = line.id,
                acc = 0,
                flex = line.flex or nil,
            }
        end
    end
    self.stations[key] = ledger
end

--- A station that is not in any scene: enough of an entity for the station
--- rules (ProductionSystem:assign, StationTradeSystem:stock) to work on.
---@return table
--- A stand-in for a station entity of a system never visited: only its
--- components and the economy's fields, for the economy's systems to stock
--- and run. It is in no registry, so it has no id.
---@class VirtualStation
---@field comps table<table, table> component type -> component
---@field stationArchetype string|nil
---@field isTradeHub boolean|nil
---@field isHideout boolean|nil
---@field systemHostility integer|nil
---@field marketRefreshedAt number|nil
---@field exportAllowance number|nil credits' worth of surplus the markets beyond still take (Freight)
local VirtualStation = {}
VirtualStation.__index = VirtualStation

---@generic T
---@param component T
---@return T
function VirtualStation:add(component)
    self.comps[getmetatable(component)] = component
    return component
end

---@generic T
---@param componentType T
---@return T|nil
function VirtualStation:get(componentType)
    return self.comps[componentType]
end

---@return boolean
function VirtualStation:isValid() return true end

---@alias StationEntity Entity|VirtualStation

---@return VirtualStation
local function virtualStation()
    return setmetatable({ comps = {} }, VirtualStation)
end

--- Provisional stations for every system that has none kept (never
--- visited), but the one the player is in.
---@param galaxy table|nil
---@param currentSystemId integer
---@param now number
function GalaxyEconomy:seedGalaxy(galaxy, currentSystemId, now)
    if not galaxy or not galaxy.systems then return end
    local kept = {}
    for _, ledger in pairs(self.stations) do kept[ledger.systemId] = true end
    local Economy = require("Modules.Economy.Components")
    local ProductionSystem = require("Modules.Economy.Systems.ProductionSystem")
    local StationTradeSystem = require("Modules.Economy.Systems.StationTradeSystem")
    local StationNames = require("Shared.Generation.StationNames")
    local ores = require("Shared.Data.OreData").fallback()
    for _, system in ipairs(galaxy.systems) do
        if system.id ~= currentSystemId and not kept[system.id] then
            local rng = RNG.Create(math.floor((tonumber(system.seed) or system.id) + 7177))
            -- The local ore: a few of the known ores, by their weights
            local oreIds, picked = {}, {}
            local total = 0
            for _, ore in ipairs(ores) do total = total + ore.weight end
            for _ = 1, rng:getInt(2, 4) do
                local roll, acc = rng:getUniform() * total, 0
                for _, ore in ipairs(ores) do
                    acc = acc + ore.weight
                    if roll <= acc then
                        if not picked[ore.id] then picked[ore.id] = true; oreIds[#oreIds + 1] = ore.id end
                        break
                    end
                end
            end
            local usedNames = {}
            local archPool = { "tradeHub", "refinery", "shipyard" }
            for i = 1, rng:getInt(1, cfg().provisionalStations or 3) do
                local station = virtualStation()
                station:add(Economy.Stock())
                station.isTradeHub = (i == 1)
                station.stationArchetype = archPool[i] or "outpost"
                station.systemHostility = system.hostility
                ProductionSystem:assign(station, rng, i == 1 or station.stationArchetype == "shipyard", oreIds, station.stationArchetype)
                StationTradeSystem:stock(station, rng, oreIds)
                local key = string.format("%d:%d", system.id, i)
                local label = StationNames.forStation(system, i, {
                    station = station,
                    used = usedNames,
                })
                self:record(key, system.id, label, station, now)
                self.stations[key].provisional = true
            end
        end
    end
end

--- The player is in a system: its live stations have taken their ledgers
--- (`restore`); provisional ones with no real station to match are dropped,
--- and so are their market notes.
---@param systemId integer
function GalaxyEconomy:dropSystem(systemId)
    local MarketIntel = require("Modules.Economy.Managers.MarketIntel")
    for key, ledger in pairs(self.stations) do
        if ledger.systemId == systemId then
            self.stations[key] = nil
            if ledger.provisional then MarketIntel.stations[key] = nil end
        end
    end
end

--- A station built again (the player is back): it takes the ledger's
--- shelves, moved on to now. Returns whether there was a ledger.
---@param key string
---@param station Entity
---@param now number
---@return boolean
function GalaxyEconomy:restore(key, station, now)
    local ledger = key and self.stations[key]
    if not ledger then return false end
    local Economy = require("Modules.Economy.Components")
    local stockCmp = station:get(Economy.Stock)
    if not stockCmp then return false end
    self:advance(ledger, now)
    if ledger.provisional then
        -- The real station deals in its own goods: it takes the provisional
        -- shelves of those it shares, and keeps its own of the rest
        local StationTradeSystem = require("Modules.Economy.Systems.StationTradeSystem")
        for itemId, units in pairs(ledger.stock) do
            if StationTradeSystem:trades(station, itemId) then
                stockCmp.units[itemId] = math.floor(units)
            end
        end
    else
        stockCmp.units = {}
        for itemId, units in pairs(ledger.stock) do
            stockCmp.units[itemId] = math.floor(units)
        end
    end
    require("Modules.Economy.Systems.StationTradeSystem"):invalidate(station)
    -- The station is live again: the ledger goes until it leaves
    self.stations[key] = nil
    return true
end

--- A small, repeatable noise for a ledger: -1..1.
---@param ledger table
---@return number
local function noise(ledger)
    -- MINSTD: exact in doubles
    ledger.seed = (math.max(1, math.floor(ledger.seed)) * 48271) % 2147483647
    return (ledger.seed / 2147483647) * 2 - 1
end

--- Live scarcity + frontier risk + MarketEvents valuation of an item on a ledger.
---@param ledger table
---@param itemId integer
---@return number
local function ledgerPrice(ledger, itemId)
    local trade = Config.game.trade
    local def = Items:getDefinition(itemId)
    local base = def and def.startEquilibriumPrice or trade.defaultPrice
    local StationTradeSystem = package.loaded["Modules.Economy.Systems.StationTradeSystem"]
        or require("Modules.Economy.Systems.StationTradeSystem")
    base = base * StationTradeSystem.frontierPriceFactor(ledger.hostility, ledger.isHideout, def)
    local MarketEvents = package.loaded["Modules.Economy.Managers.MarketEvents"]
        or require("Modules.Economy.Managers.MarketEvents")
    local factor = (MarketEvents and MarketEvents.factor)
        and MarketEvents:factor(ledger.systemId, itemId) or 1
    local target = ledger.target[itemId]
    if not target or target <= 0 then return base * factor end
    local units = ledger.stock[itemId] or 0
    local scarcity = (target + trade.priceSoftness) / (units + trade.priceSoftness)
    scarcity = math.max(trade.minScarcity, math.min(trade.maxScarcity, scarcity))
    return base * scarcity * factor
end

--- Score and gate a ledger recipe by live profit margin and output shortage.
---@param ledger table
---@param recipe ProductionDefinition
---@return boolean shouldRun, number score
local function evaluateLedgerRecipe(ledger, recipe)
    local production = Config.game.production
    local stock = ledger.stock
    local inCost = 0
    for _, entry in ipairs(recipe.inputs) do
        inCost = inCost + ledgerPrice(ledger, entry.item.id) * entry.count
    end
    local outVal = 0
    local minFill = 1.5
    local nonWaste = 0
    for _, entry in ipairs(recipe.outputs) do
        if entry.item.group ~= "Waste" then
            nonWaste = nonWaste + 1
            local id = entry.item.id
            outVal = outVal + ledgerPrice(ledger, id) * entry.count
            local target = ledger.target[id]
            if target and target > 0 then
                local fill = (stock[id] or 0) / target
                if fill < minFill then minFill = fill end
            end
        end
    end
    if nonWaste == 0 then minFill = 1.0 end
    local minRatio = production.minProfitRatio or 0.95
    local urgentRatio = production.urgentStockRatio or 0.70
    local profitable = (inCost <= 0) or ((outVal / inCost) >= minRatio)
    local shouldRun = profitable or (minFill < urgentRatio)
    local dur = math.max(10, recipe.duration or 10)
    local score = math.max(-50, (outVal - inCost) / dur) + (1.5 - math.min(1.5, minFill)) * 25
    return shouldRun, score
end

--- Move a ledger on from its time to `now`.
---@param ledger table
---@param now number
function GalaxyEconomy:advance(ledger, now)
    local dt = math.min(now - (ledger.at or now), cfg().maxCatchUp)
    ledger.at = now
    if dt <= 0 then return end
    local production = Config.game.production
    local stock = ledger.stock

    -- Production: prioritize lines by live profit + scarcity before claiming shared inputs
    local made = {}
    local order = {}
    for _, line in ipairs(ledger.recipes) do
        local recipe = Productions:getDefinition(line.id)
        if recipe and recipe.duration > 0 then
            for _, entry in ipairs(recipe.outputs) do made[entry.item.id] = true end
            local _, score = evaluateLedgerRecipe(ledger, recipe)
            order[#order + 1] = { line = line, recipe = recipe, score = score }
        end
    end
    if #order > 1 then
        table.sort(order, function(a, b)
            if a.score ~= b.score then return a.score > b.score end
            return a.recipe.id < b.recipe.id
        end)
    end
    for _, item in ipairs(order) do
        local line, recipe = item.line, item.recipe
        line.acc = (line.acc or 0) + dt * production.timeScale / recipe.duration
        local runs = math.floor(line.acc)
        line.acc = line.acc - runs
        for _ = 1, math.min(runs, cfg().maxRunsPerStep) do
            local shouldRun = evaluateLedgerRecipe(ledger, recipe)
            if not shouldRun then break end
            local ok = true
            for _, entry in ipairs(recipe.inputs) do
                if (stock[entry.item.id] or 0) < entry.count then ok = false break end
            end
            for _, entry in ipairs(recipe.outputs) do
                if entry.item.group ~= "Waste" then
                    local target = ledger.target[entry.item.id]
                    if target and (stock[entry.item.id] or 0) >= target * production.stockCeiling then
                        ok = false
                    end
                end
            end
            if not ok then break end
            for _, entry in ipairs(recipe.inputs) do
                stock[entry.item.id] = stock[entry.item.id] - entry.count
            end
            for _, entry in ipairs(recipe.outputs) do
                if ledger.target[entry.item.id] then
                    stock[entry.item.id] = (stock[entry.item.id] or 0) + entry.count
                end
            end
        end
    end

    -- Imports and NPC trade, good by good (throttled in Contested/Lawless systems)
    local StationTradeSystem = package.loaded["Modules.Economy.Systems.StationTradeSystem"]
        or require("Modules.Economy.Systems.StationTradeSystem")
    local impScale = ledger.isHideout and 0 or StationTradeSystem.importScale(ledger.hostility)
    local settle = 1 - math.exp(-dt / cfg().settleTime)
    for itemId, target in pairs(ledger.target) do
        local held = stock[itemId] or 0
        if not made[itemId] and impScale > 0 then
            local ceiling = target * cfg().importFloor * impScale
            if held < ceiling then held = math.min(ceiling, held + target * cfg().importShare * impScale * dt) end
        end
        -- Toward the target, off it by a slow random walk of the good's own
        -- (demand comes and goes), so prices wander over hours
        ledger.drift = ledger.drift or {}
        local drift = (ledger.drift[itemId] or 0) + cfg().noise * math.sqrt(dt / 3600) * noise(ledger)
        drift = math.max(-cfg().noise, math.min(cfg().noise, drift))
        ledger.drift[itemId] = drift
        local aim = target * (1 + drift)
        held = held + (aim - held) * settle
        stock[itemId] = math.max(0, held)
    end
end

--- What a ledger's station would ask and bid for an item now (the live
--- markets' scarcity rule, the station's spread either side).
---@param ledger table
---@param itemId integer
---@return number|nil bid, number|nil ask
function GalaxyEconomy:quote(ledger, itemId)
    local trade = Config.game.trade
    local target = ledger.target[itemId]
    if not target then return nil, nil end
    local units = ledger.stock[itemId] or 0
    local price = ledgerPrice(ledger, itemId)
    local half = trade.spread * 0.5
    local bid = math.max(1, math.floor(price * (1 - half)))
    ---@type number|nil
    local ask = math.max(bid + 1, math.ceil(price * (1 + half)))
    -- Nothing on the shelves: nothing to sell
    if units < 1 then ask = nil end
    return bid, ask
end

--- Move modest regional trade flows across jump-gate links between offscreen
--- systems: when one system's station sits on a surplus (> 110% of target) and
--- a connected neighbor is short (< 90% of target), a fraction transfers across
--- the link, creating organic regional trade gradients and ripple effects.
---@param galaxy table|nil
---@param currentSystemId integer
function GalaxyEconomy:flowAcrossGates(galaxy, currentSystemId)
    if not galaxy or not galaxy.links then return end
    local bySys = {}
    for _, ledger in pairs(self.stations) do
        if ledger.systemId ~= currentSystemId then
            local list = bySys[ledger.systemId]
            if not list then
                list = {}
                bySys[ledger.systemId] = list
            end
            list[#list + 1] = ledger
        end
    end
    local flowShare = cfg().gateFlowShare or 0.12
    for _, link in pairs(galaxy.links) do
        local listA, listB = bySys[link.a], bySys[link.b]
        if listA and listB then
            local srcA, srcB = listA[1], listB[1]
            if srcA and srcB then
                for itemId, targetA in pairs(srcA.target) do
                    local targetB = srcB.target[itemId]
                    if targetA and targetB and targetA > 0 and targetB > 0 then
                        local heldA = srcA.stock[itemId] or 0
                        local heldB = srcB.stock[itemId] or 0
                        local ratioA = heldA / targetA
                        local ratioB = heldB / targetB
                        if ratioA > 1.10 and ratioB < 0.90 then
                            local surplus = heldA - targetA
                            local deficit = targetB - heldB
                            local move = math.min(surplus, deficit) * flowShare
                            if move >= 0.5 then
                                srcA.stock[itemId] = heldA - move
                                srcB.stock[itemId] = heldB + move
                            end
                        elseif ratioB > 1.10 and ratioA < 0.90 then
                            local surplus = heldB - targetB
                            local deficit = targetA - heldA
                            local move = math.min(surplus, deficit) * flowShare
                            if move >= 0.5 then
                                srcB.stock[itemId] = heldB - move
                                srcA.stock[itemId] = heldA + move
                            end
                        end
                    end
                end
            end
        end
    end
end

--- Each frame: every so often, move every ledger on, propagate cross-gate
--- regional trade flows, and refresh what the market notes say of it.
---@param dt number
---@param now number the game clock
---@param currentSystemId integer the system that is live (its stations have no ledger)
---@param galaxy table|nil optional galaxy graph for cross-gate trade flow
function GalaxyEconomy:update(dt, now, currentSystemId, galaxy)
    self.timer = self.timer - dt
    if self.timer > 0 then return end
    self.timer = cfg().interval
    local MarketIntel = require("Modules.Economy.Managers.MarketIntel")
    for _, ledger in pairs(self.stations) do
        if ledger.systemId ~= currentSystemId then
            self:advance(ledger, now)
        end
    end
    if galaxy then
        self:flowAcrossGates(galaxy, currentSystemId)
    end
    for key, ledger in pairs(self.stations) do
        if ledger.systemId ~= currentSystemId then
            local quotes = {}
            for itemId in pairs(ledger.target) do
                local bid, ask = self:quote(ledger, itemId)
                if bid or ask then quotes[itemId] = { bid = bid, ask = ask } end
            end
            MarketIntel.stations[key] = {
                systemId = ledger.systemId,
                label = ledger.label,
                at = now,
                quotes = quotes,
            }
        end
    end
end

--- For a save.
---@return table
function GalaxyEconomy:snapshot()
    return { stations = self.stations }
end

--- From a save.
---@param state table
function GalaxyEconomy:restoreState(state)
    self.stations = state.stations
    self.timer = 0
end

return GalaxyEconomy
