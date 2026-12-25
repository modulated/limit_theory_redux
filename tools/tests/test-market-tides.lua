--[[----------------------------------------------------------------------------
  test-market-tides: what a system's markets are like of themselves, how
  demand moves over hours, and what the player's own bulk sales do
  (Modules.Economy.Managers.MarketTides).
----------------------------------------------------------------------------]]

---@type string
local repoRoot = (function()
    local thisFile = debug.getinfo(1, "S").source:gsub("^@", "")
    return thisFile:match("^(.*)[/\\]tools[/\\]tests[/\\]test%-market%-tides%.lua$") or "."
end)()

package.path = table.concat({
    repoRoot .. "/tools/?.lua",
    repoRoot .. "/script/?.lua",
    repoRoot .. "/script/?/__init__.lua",
    package.path,
}, ";")

local env = require("lib.headless-economy").setup({ repoRoot = repoRoot })

local Economy = require("Modules.Economy.Components")
local Items = require("Shared.Registries.Items")
local Productions = require("Shared.Registries.Productions")
local MarketEvents = require("Modules.Economy.Managers.MarketEvents")
local MarketIntel = require("Modules.Economy.Managers.MarketIntel")
local MarketSystem = require("Modules.Economy.Systems.MarketSystem")
local MarketTides = require("Modules.Economy.Managers.MarketTides")
local PlayerWallet = require("Modules.Economy.Managers.PlayerWallet")
local StationTradeSystem = require("Modules.Economy.Systems.StationTradeSystem")

local passed, failed = 0, 0
---@param cond boolean
---@param msg string
local function check(cond, msg)
    if cond then
        passed = passed + 1
        print("  PASS  " .. msg)
    else
        failed = failed + 1
        io.stderr:write("  FAIL  " .. msg .. "\n")
    end
end

local cfg = Config.game.marketTides
local steel = assert(Items:getByName("Steel"))

check(MarketTides:factor(1, steel.id, 0) == 1, "without a galaxy nothing moves")
MarketTides:begin(42)

-- Strengths and shortages
---@type table<string, boolean>
local seen = {}
local lowest, highest = math.huge, 0
for system = 1, 40 do
    local plentiful, short = MarketTides:character(system)
    check(#plentiful == cfg.kinds and #short == cfg.kinds and plentiful[1] ~= short[1],
        "system " .. system .. " has strengths and shortages of its own")
    seen[table.concat(plentiful, "+") .. "/" .. table.concat(short, "+")] = true
    for hour = 0, 24 do
        local f = MarketTides:factor(system, steel.id, hour * 3600)
        lowest, highest = math.min(lowest, f), math.max(highest, f)
    end
end
local kinds = 0
for _ in pairs(seen) do kinds = kinds + 1 end
check(kinds > 25, "and systems differ (" .. kinds .. " of 40)")
check(lowest > 0.7 and highest < 1.4 and highest / lowest > 1.3,
    string.format("steel moves between %.2f and %.2f of its value", lowest, highest))

-- The same for the same game; steady from one minute to the next
local at = MarketTides:factor(3, steel.id, 7000)
MarketTides:reset()
MarketTides:begin(42)
check(MarketTides:factor(3, steel.id, 7000) == at, "the same game has the same prices")
local jump = 0
for t = 0, 36000, 60 do
    jump = math.max(jump, math.abs(MarketTides:factor(3, steel.id, t + 60) / MarketTides:factor(3, steel.id, t) - 1))
end
check(jump < 0.02, string.format("and they never leap (%.1f%% a minute at most)", jump * 100))
local up, down = 0, 0
for t = 0, 72000, 600 do
    local trend = MarketTides:trend(3, steel.id, t)
    if trend ~= "steady" then
        local later = MarketTides:factor(3, steel.id, t + cfg.trendAhead) > MarketTides:factor(3, steel.id, t)
        if later ~= (trend == "rising") then failed = failed + 1 end
        if trend == "rising" then up = up + 1 else down = down + 1 end
    end
end
check(up > 0 and down > 0, "demand is called rising and falling as it goes")

-- Crafts: worth making in most places, not in all, and not always
local pays, loses = 0, 0
for _, recipe in ipairs(Productions:getAll()) do
    if #recipe.inputs > 0 then
        for system = 1, 10 do
            local cost, worth = 0, 0
            for _, e in ipairs(recipe.inputs) do
                cost = cost + e.item.startEquilibriumPrice * MarketTides:factor(system, e.item.id, 5000) * e.count
            end
            for _, e in ipairs(recipe.outputs) do
                worth = worth + e.item.startEquilibriumPrice * MarketTides:factor(system, e.item.id, 5000) * e.count
            end
            if worth * 0.91 > cost * 1.07 then pays = pays + 1 else loses = loses + 1 end
        end
    end
end
local share = loses / (pays + loses)
check(share > 0.03 and share < 0.35, string.format("%.0f%% of crafts lose money where and when they are made", share * 100))

-- The player's bulk sales
local station = env.makeEntity("Works")
station:add(env.SeedStub(5))
station:add(env.StockComponent())
station:add(env.ProductionComponent())
station:add(env.WorkforceComponent(40))
station:add(env.OrderBookComponent())
StationTradeSystem:stock(station, RNG.Create(5), { steel.id })
MarketEvents.liveSystem, MarketEvents.now = 3, 1000
MarketSystem.now = 1000
local target = StationTradeSystem:targetStock(station, steel.id)
local stock = assert(station:get(Economy.Stock))
stock:remove(steel.id, stock:count(steel.id))
stock:add(steel.id, math.floor(target))
MarketSystem:refreshStation(station, 1000)
local before = MarketSystem:quote(station, steel.id)
local store = env.StockComponent()
store:add(steel.id, 100000)
---@return StockComponent
local function theStore() return store end
MarketSystem:setPlayerAccess({ hangar = theStore, cargo = theStore })
PlayerWallet:reset()
local sold = MarketSystem:sellAtMarket(station, "3:1", steel.id, math.floor(target * 0.5))
check(sold.filled + (sold.scrapped or 0) > 0, "the player sells a load")
stock:remove(steel.id, stock:count(steel.id))
stock:add(steel.id, math.floor(target)) -- used up since
MarketSystem:refreshStation(station, 1000)
local after = MarketSystem:quote(station, steel.id)
check(assert(after.bid) < assert(before.bid), string.format("it bids less for more (%d, was %d)", after.bid, before.bid))
check(after.ask == before.ask, "but asks what it did: nothing to gain by buying it back")
MarketTides:restore(MarketTides:snapshot())
check(MarketTides:bidFactor(3, steel.id, 1000) < 1, "a save remembers")
check(MarketTides:bidFactor(4, steel.id, 1000) == 1, "the next system never knew")
check(MarketTides:bidFactor(3, steel.id, 1000 + cfg.saleHalfLife * 8) == 1, "and it is forgotten in time")

-- Where to take what a craft makes
---@param key string
---@param bid number|nil
---@return MarketIntelNearbyRow
local function market(key, bid)
    return { key = key, label = key, systemId = 1, systemName = "Here", jumps = 0, at = 0, age = 0, quoteCount = 1,
        quotes = { [steel.id] = { bid = bid } } }
end
local goods = { { item = steel, count = 10 } }
local best, worth = MarketIntel.bestBuyer({ market("a", 90), market("b", 70), market("c") }, goods, "a")
check(best ~= nil and best.key == "b" and worth == 700, "the best buyer is the best of the others")
check(MarketIntel.bestBuyer({ market("c") }, goods, "a") == nil, "and nobody when nobody bids")

print(string.format("\n%d passed, %d failed", passed, failed))
if failed > 0 then os.exit(1) end
