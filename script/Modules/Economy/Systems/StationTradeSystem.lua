local Items = require("Shared.Registries.Items")
local Economy = require("Modules.Economy.Components")

--- A station's own side of the economy: what it holds, what it thinks things
--- are worth, what it is short of and what arrives from off screen.
---
--- Nothing here is a price the player pays. Prices are the order book's
--- (`Modules/Economy/Systems/MarketSystem.lua`); this is the station's
--- *valuation*, which is what it posts its own orders at. Each item it deals
--- in has a target stock, and `basePrice` is the item's base value scaled by
--- how far its shelves are from that target, so a refinery drowning in iron
--- values it at less than one that has run out. Production, the ore the
--- miners bring and every trade on the book move the stock, so the
--- valuations follow what the system is actually doing.
---@class StationTradeSystem
local StationTradeSystem = {}

--- The rebuild orders (Managers/Attrition), if the game has loaded them:
--- parts a station wants on top of its usual target.
---@return Attrition|nil
local function attrition()
    return package.loaded["Modules.Economy.Managers.Attrition"]
end

--- Extra units of an item a station wants for its rebuild orders.
---@param station StationEntity
---@param itemId integer
---@return number
local function wantedExtra(station, itemId)
    local a = attrition()
    if not a then return 0 end
    local units = a:wanted(station, itemId)
    if units <= 0 then return 0 end
    return units * Config.game.attrition.targetBoost
end

--- What a station trades in: everything it can make, everything those
--- recipes need, the ores of its system, plus a broader market catalog:
---   * Every station trades common refined minerals & Energy Cells so miners
---     and industrialists always have a liquid market.
---   * Primary Trade Hubs (`station.isTradeHub`) stock and post buy/sell orders
---     for all refined materials, consumables, data, T1 equipment, and starter/
---     mid-tier constructs (hulls & drones).
--- Built once per station.
---@param station StationEntity
---@return table<integer, boolean>
local function tradedItems(station)
    local traded = {}
    local productionCmp = station:get(Economy.Production)
    for _, recipe in ipairs(productionCmp and productionCmp:getRecipes() or {}) do
        for _, entry in ipairs(recipe.inputs) do traded[entry.item.id] = true end
        for _, entry in ipairs(recipe.outputs) do traded[entry.item.id] = true end
    end
    local stockCmp = station:get(Economy.Stock)
    for _, row in ipairs(stockCmp and stockCmp:list() or {}) do
        traded[row.item.id] = true
    end
    -- The parts its rebuild orders want
    local a = attrition()
    for itemId in pairs(a and a:wantedItems(station) or {}) do
        traded[itemId] = true
    end

    local isHub = station.isTradeHub == true
    for _, def in pairs(Items.byName) do
        local price = def.startEquilibriumPrice
        if price and price > 0 then
            local g = def.group
            local name = def.displayName or ""
            -- Prizes and faction gear are won or awarded, not traded
            local isMk2 = name:find("Mk II", 1, true) ~= nil or def.prize == true
            if g == "Refined Materials" or name == "Energy Cell" then
                traded[def.id] = true
            elseif isHub then
                if g == "Consumables" or g == "Data" or g == "Gases" then
                    traded[def.id] = true
                elseif g == "Equipment" and not isMk2 then
                    traded[def.id] = true
                elseif g == "Constructs" and price <= 150000 then
                    traded[def.id] = true
                end
            elseif g == "Equipment" and not isMk2 and price <= 8000 then
                -- Non-hub stations still trade basic fittings & tools
                traded[def.id] = true
            end
        end
    end
    return traded
end

--- The station's price table, made on demand and kept on the entity.
---@param station StationEntity
---@return table { traded = table<integer, boolean>, target = table<integer, number> }
local function book(station)
    local cmp = station:get(Economy.Stock)
    if not cmp then return { traded = {}, target = {} } end
    if cmp.tradeBook then return cmp.tradeBook end
    local cfg = Config.game.trade
    local traded = tradedItems(station)
    local target = {}
    for id in pairs(traded) do
        local def = Items:getDefinition(id)
        -- A target by value: a station keeps about as much *worth* of each
        -- thing, so it is not sitting on a thousand ship computers.
        local price = def and def.startEquilibriumPrice or cfg.defaultPrice
        target[id] = math.max(cfg.minTargetUnits, math.floor(cfg.targetValue / math.max(1, price)))
    end
    cmp.tradeBook = { traded = traded, target = target }
    return cmp.tradeBook
end

--- Forget the price table (after its recipes or its stock change in bulk).
---@param station StationEntity
function StationTradeSystem:invalidate(station)
    local cmp = station:get(Economy.Stock)
    if cmp then
        cmp.tradeBook = nil
        cmp.producedItems = nil
    end
end

--- How much of an item this station likes to keep on the shelves: the
--- target its prices are measured against, and what its production lines
--- treat as a full store.
---@param station StationEntity
---@param itemId integer
---@return number
function StationTradeSystem:targetStock(station, itemId)
    local cfg = Config.game.trade
    local target = book(station).target[itemId]
    if target then return target + wantedExtra(station, itemId) end
    local def = Items:getDefinition(itemId)
    local price = def and def.startEquilibriumPrice or cfg.defaultPrice
    return math.max(cfg.minTargetUnits, math.floor(cfg.targetValue / math.max(1, price)))
end

--- Does this station deal in the item at all?
---@param station StationEntity
---@param itemId integer
---@return boolean
function StationTradeSystem:trades(station, itemId)
    return book(station).traded[itemId] == true
end

--- Everything the station deals in, in item order, with what it holds and
--- what it reckons each is worth: `{ item, units, value }`.
---@param station StationEntity
---@return table[]
function StationTradeSystem:listing(station)
    local stockCmp = station:get(Economy.Stock)
    if not stockCmp then return {} end
    local rows = {}
    for id in pairs(book(station).traded) do
        local def = Items:getDefinition(id)
        if def then
            rows[#rows + 1] = {
                item = def,
                units = stockCmp:count(id),
                value = self:basePrice(station, id),
            }
        end
    end
    table.sort(rows, function(a, b) return a.item.id < b.item.id end)
    return rows
end

--- Frontier risk & black-market price multiplier for an item based on system
--- hostility (0..4) and whether the station is a pirate hideout. Shared by
--- live markets (`basePrice`) and offscreen ledgers (`GalaxyEconomy`).
---@param hostility integer|nil
---@param isHideout boolean|nil
---@param def ItemDefinition|nil
---@return number
function StationTradeSystem.frontierPriceFactor(hostility, isHideout, def)
    local hCfg = Config.game.trade and Config.game.trade.hostility
    if not hCfg or not def then return 1.0 end
    local h = hostility ~= nil and hostility or 1
    local g = def.group
    local mult = 1.0
    if g == "Equipment" or g == "Constructs" or g == "Consumables"
        or g == "Refined Materials" or g == "Data" then
        mult = mult * ((hCfg.finishedMult and hCfg.finishedMult[h]) or 1.0)
    elseif g == "Raw Materials" or g == "Gases" then
        mult = mult * ((hCfg.rawMult and hCfg.rawMult[h]) or 1.0)
    end
    if isHideout then
        if g == "Equipment" or g == "Constructs" or g == "Consumables" then
            mult = mult * (hCfg.hideoutBuyMult or 1.20)
        elseif g == "Raw Materials" or g == "Gases" then
            mult = mult * (hCfg.hideoutRawMult or 0.85)
        end
    end
    return mult
end

--- Offscreen freighter import scale for a system hostility level (0..4):
--- lawful ghost freighters rarely risk Contested or Lawless space.
---@param hostility integer|nil
---@return number
function StationTradeSystem.importScale(hostility)
    local hCfg = Config.game.trade and Config.game.trade.hostility
    local h = hostility ~= nil and hostility or 1
    return (hCfg and hCfg.importScale and hCfg.importScale[h]) or 1.0
end

--- What the station reckons an item is worth here: its base value, scaled by
--- frontier risk / hideout black-market pricing, active market events, and how
--- short of its target the shelves are. The station's own orders are posted
--- either side of this; the price anyone actually trades at is the book's.
---@param station StationEntity
---@param itemId integer
---@return number
function StationTradeSystem:basePrice(station, itemId)
    local cfg = Config.game.trade
    local def = Items:getDefinition(itemId)
    local base = def and def.startEquilibriumPrice or cfg.defaultPrice
    base = base * StationTradeSystem.frontierPriceFactor(station.systemHostility, station.isHideout, def)
    -- A market event in this system (a refinery fire, a mining boom)
    base = base * require("Modules.Economy.Managers.MarketEvents"):liveFactor(itemId)
    local b = book(station)
    local target = b.target[itemId]
    if not target or target <= 0 then return base end
    -- A rebuild order wants more of it than the shelves usually hold
    target = target + wantedExtra(station, itemId)
    local stockCmp = station:get(Economy.Stock)
    local units = stockCmp and stockCmp:count(itemId) or 0
    -- Scarcity: 1 at the target, above it when short, below when flooded.
    -- Bounded both ways so nothing becomes free or priceless.
    local scarcity = (target + cfg.priceSoftness) / (units + cfg.priceSoftness)
    scarcity = math.max(cfg.minScarcity, math.min(cfg.maxScarcity, scarcity))
    return base * scarcity
end







--- Put goods in a station's store without money changing hands (an NPC
--- miner unloading its hold, the initial stock).
---@param station StationEntity
---@param itemId integer
---@param units integer
---@return integer added
function StationTradeSystem:deliver(station, itemId, units)
    local stockCmp = station:get(Economy.Stock)
    if not stockCmp then return 0 end
    local added = stockCmp:add(itemId, units)
    if added > 0 and not self:trades(station, itemId) then
        self:invalidate(station)
    end
    return added
end

--- What a station's own lines can make.
---@param station StationEntity
---@return table<integer, boolean>
local function produced(station)
    local cmp = station:get(Economy.Stock)
    if cmp and cmp.producedItems then return cmp.producedItems end
    local made = {}
    local productionCmp = station:get(Economy.Production)
    for _, recipe in ipairs(productionCmp and productionCmp:getRecipes() or {}) do
        for _, entry in ipairs(recipe.outputs) do made[entry.item.id] = true end
    end
    if cmp then cmp.producedItems = made end
    return made
end

--- The trickle of goods a station cannot make itself and nothing local
--- brings it, and the surplus it ships out: what the freighters nobody sees unload. It only reaches a
--- fraction of the station's target, so an imported thing stays dear and a
--- local one stays the better buy — and it keeps a refinery from dying for
--- want of an input no station in the system produces.
---@param stations Entity[]
---@param dt number real seconds
function StationTradeSystem:update(stations, dt)
    local cfg = Config.game.trade
    if dt <= 0 then return end
    -- A share of the target a second: the same credits' worth of anything
    -- (a hold of ore, or a ship computer now and then), not so many units
    local baseShare = cfg.importShare * dt
    for _, station in ipairs(stations) do
        if station:isValid() then
            local stockCmp = station:get(Economy.Stock)
            if stockCmp then
                local b = book(station)
                local made = produced(station)
                local impScale = StationTradeSystem.importScale(station.systemHostility)
                local share = baseShare * impScale
                stockCmp.importAcc = stockCmp.importAcc or {}
                stockCmp.exportAcc = stockCmp.exportAcc or {}
                local outgoing = {}
                for id, target in pairs(b.target) do
                    local ceiling = math.floor(target * cfg.importFloor * impScale)
                    local held = stockCmp:count(id)
                    -- Not while a rebuild order wants it: the order would
                    -- eat the trickle as it came, and what nobody brings is
                    -- shipped in when the order gives up waiting (Attrition)
                    -- Nor at a pirate hideout (`station.isHideout`): the
                    -- lawful freighters do not call there; its goods come
                    -- with the pirate merchants (Attrition:supply)
                    if not made[id] and held < ceiling and wantedExtra(station, id) <= 0
                        and not station.isHideout then
                        local acc = (stockCmp.importAcc[id] or 0) + target * share
                        local whole = math.floor(acc)
                        stockCmp.importAcc[id] = acc - whole
                        -- Never past the ceiling, however long the step was
                        whole = math.min(whole, ceiling - held)
                        if whole > 0 then stockCmp:add(id, whole) end
                    end

                    -- And the other way: what the station holds beyond what
                    -- it wants is shipped out of the system (the freighters
                    -- nobody sees take it to market). Without this nothing
                    -- ever leaves a station but what the player buys: its
                    -- lines stop at the stock ceiling, its prices sink to the
                    -- glut bound and stay there, and the belts' ore piles up
                    -- for ever. The freighters carry a fixed share of the
                    -- target a second -- the same credits' worth of anything
                    -- -- not a share of the pile, so flooding a station with
                    -- one ore still drives its price down.
                    local surplusFloor = target * cfg.exportAbove + wantedExtra(station, id)
                    if held > surplusFloor and cfg.exportPerSecond > 0 then
                        local def = Items:getDefinition(id)
                        outgoing[#outgoing + 1] = {
                            id = id, units = target * cfg.exportPerSecond * dt,
                            spare = math.floor(held - surplusFloor),
                            price = def and def.startEquilibriumPrice or cfg.defaultPrice,
                        }
                    end
                end
                ---@cast stockCmp StockComponent
                self:ship(station, stockCmp, outgoing, dt)
            end
        end
    end
end

--- What a station of this kind ships out an hour, in credits' worth at
--- base prices (Config.game.trade.exportBudget): a trade hub's freighters
--- carry more than an ordinary station's, a hideout's hardly any.
---@param station StationEntity
---@return number
function StationTradeSystem:exportBudget(station)
    local budgets = Config.game.trade.exportBudget
    local kind = station.isHideout and "hideout" or station.isTradeHub and "tradeHub" or "standard"
    return budgets[kind] or budgets.standard
end

--- Ship a station's surplus out: each good up to its own rate
--- (`exportPerSecond` of its target), and all of them together no more than
--- the station's budget -- shared out in proportion when they want more. A
--- miner who floods every ore of the system in turn still only sells into
--- one station's worth of freighters.
---@param station StationEntity
---@param stockCmp StockComponent
---@param outgoing table[] { id, units (wanted this step), spare, price }
---@param dt number
function StationTradeSystem:ship(station, stockCmp, outgoing, dt)
    if #outgoing == 0 then return end
    local wanted = 0
    for _, out in ipairs(outgoing) do wanted = wanted + out.units * out.price end
    local budget = self:exportBudget(station) * dt / 3600
    local scale = wanted > budget and budget / wanted or 1
    for _, out in ipairs(outgoing) do
        local acc = (stockCmp.exportAcc[out.id] or 0) + out.units * scale
        local whole = math.floor(acc)
        stockCmp.exportAcc[out.id] = acc - whole
        whole = math.min(whole, out.spare)
        if whole > 0 then stockCmp:remove(out.id, whole) end
    end
end

--- Give a station its shop: the stock it opens with, around the target for
--- everything it deals in, and a little of the system's ore.
---@param station StationEntity
---@param rng RNG
---@param oreIds integer[]|nil the ores of this system, from its belts
function StationTradeSystem:stock(station, rng, oreIds)
    local stockCmp = station:get(Economy.Stock)
    if not stockCmp then
        stockCmp = station:add(Economy.Stock())
    end
    if not stockCmp then return end
    local cfg = Config.game.trade
    self:invalidate(station)

    -- The ore of the system, so there is something to buy on day one
    for _, id in ipairs(oreIds or {}) do
        local def = Items:getDefinition(id)
        if def then
            local price = def.startEquilibriumPrice or cfg.defaultPrice
            local target = math.max(cfg.minTargetUnits, math.floor(cfg.targetValue / math.max(1, price)))
            stockCmp:set(id, math.floor(target * rng:getUniformRange(cfg.startStockMin, cfg.startStockMax)))
        end
    end

    -- Whatever its recipes deal in
    self:invalidate(station)
    local b = book(station)
    for id, target in pairs(b.target) do
        if stockCmp:count(id) == 0 then
            stockCmp:set(id, math.floor(target * rng:getUniformRange(cfg.startStockMin, cfg.startStockMax)))
        end
    end
    self:invalidate(station)
end

return StationTradeSystem
