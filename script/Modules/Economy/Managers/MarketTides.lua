local Items = require("Shared.Registries.Items")

--- What a system's markets are like of themselves (Config.game.marketTides).
---
--- Every system has lasting strengths and shortages: a couple of kinds of
--- goods are plentiful there and cheap, a couple are always short and dear.
--- On top of that the demand for each kind of goods, and for each item a
--- little, rises and falls over hours. So a craft that pays here now may lose
--- money next door, or here tonight. Both come from the game's seed and the
--- clock alone, so they are the same whether or not the player is there.
---
--- And the player's own sales are remembered: sell a lot of something in one
--- system and its stations bid less for it for a while. Only what they bid:
--- their asking price stays, or selling, buying back and waiting would pay.
---
--- `MarketEvents:factor` takes the first two in with the news.
---@class (exact) MarketTides
---@field seed integer|nil
---@field sold table<integer, table<integer, MarketTidesSale>>
---@field systems table<integer, MarketTidesSystem>
---@field step fun(now: number): integer
local MarketTides = {
    ---@type integer|nil the game's own (nil: no galaxy, every factor is 1)
    seed = nil,
    ---@type table<integer, table<integer, MarketTidesSale>> system -> item -> what the player sold
    sold = {},
    ---@type table<integer, MarketTidesSystem>
    systems = {},
}

--- What the player has sold of an item in a system, in shares of what a
--- station there keeps, as it stood at `at`.
---@class (exact) MarketTidesSale
---@field share number
---@field at number

---@class (exact) MarketTidesSystem
---@field lasting table<string, number> group -> factor
---@field plentiful string[]
---@field short string[]
---@field step integer the clock step `factors` is for
---@field factors table<integer, number> item -> factor

-- The kinds of goods a system can be strong in or short of, and their names
---@type { id: string, name: string }[]
local KINDS = {
    { id = "Ore", name = "ore" },
    { id = "Gases", name = "gases" },
    { id = "Raw Materials", name = "raw materials" },
    { id = "Refined Materials", name = "metals and alloys" },
    { id = "Components", name = "components" },
    { id = "Consumable", name = "consumables" },
    { id = "Module", name = "modules" },
    { id = "Weapon", name = "weapons" },
}
---@type table<string, integer>
local KIND_INDEX = {}
for i, kind in ipairs(KINDS) do KIND_INDEX[kind.id] = i end

local PRIME = 67108859

--- Seconds a factor holds before it is worked out again.
local STEP = 60

---@return MarketTidesConfig
local function cfg() return Config.game.marketTides end

--- A number 0..1 out of whole numbers, always the same for the same ones.
---@param a integer
---@param b integer
---@param c integer
---@return number
local function roll(a, b, c)
    -- (squares, under a prime small enough for them to stay whole numbers)
    ---@type number
    local h = a % PRIME
    h = (h * h + b * 7919 + 11) % PRIME
    h = (h * h + c * 104729 + 17) % PRIME
    h = (h * h + 7) % PRIME
    h = (h * h + 3) % PRIME
    return h / PRIME
end

function MarketTides:reset()
    self.sold = {}
    self.systems = {}
    self.seed = nil
end

--- The galaxy of a game's seed.
---@param seed integer
function MarketTides:begin(seed)
    self.seed = seed
    self.systems = {}
end

--- Choose a system's strengths and shortages.
---@param seed integer
---@param systemId integer
---@return MarketTidesSystem
local function chooseFor(seed, systemId)
    local c = cfg()
    ---@type { id: string, name: string, at: number }[]
    local order = {}
    for i, kind in ipairs(KINDS) do
        order[i] = { id = kind.id, name = kind.name, at = roll(seed, systemId, i) }
    end
    table.sort(order, function(a, b) return a.at < b.at end)
    ---@type MarketTidesSystem
    local sys = { lasting = {}, plentiful = {}, short = {}, step = -1, factors = {} }
    for i = 1, c.kinds do
        local plenty, short = order[i], order[#order + 1 - i]
        sys.lasting[plenty.id] = c.plentiful
        sys.plentiful[i] = plenty.name
        sys.lasting[short.id] = c.short
        sys.short[i] = short.name
    end
    MarketTides.systems[systemId] = sys
    return sys
end

--- A system's strengths and shortages, chosen the first time they are asked for.
-- (apart from what loads it: LuaJIT compiles no caller of a function that
-- holds closures, even where it returns before them)
---@param seed integer
---@param systemId integer
---@return MarketTidesSystem
local function systemOf(seed, systemId)
    return MarketTides.systems[systemId] or chooseFor(seed, systemId)
end

--- A slow swing between -1 and 1: two waves of different length, so it never
--- quite repeats.
---@param seed integer
---@param systemId integer
---@param what integer
---@param now number
---@return number
local function wave(seed, systemId, what, now)
    local c = cfg()
    local a = 2 * math.pi * (now / c.period + roll(seed, systemId, what))
    local b = 2 * math.pi * (now / (c.period * 2.7) + roll(seed, systemId, what + 5000))
    return math.sin(a) * 0.6 + math.sin(b) * 0.4
end

--- What it multiplies an item's value by, at `now`.
---@param seed integer
---@param systemId integer
---@param itemId integer
---@param now number
---@return number
local function work(seed, systemId, itemId, now)
    local def = Items:getDefinition(itemId)
    local kind = def and KIND_INDEX[def.group]
    if not def or not kind then return 1 end
    local c = cfg()
    return (systemOf(seed, systemId).lasting[def.group] or 1)
        * (1 + c.kindSwing * wave(seed, systemId, 100 + kind, now))
        * (1 + c.itemSwing * wave(seed, systemId, 1000 + itemId, now))
end

--- What a system's stations multiply an item's value by: its strengths and
--- shortages, and how the demand stands.
---@param systemId integer|nil
---@param itemId integer
---@param now number the game clock
---@return number
function MarketTides:factor(systemId, itemId, now)
    local seed = self.seed
    if not seed or not systemId then return 1 end
    local sys = systemOf(seed, systemId)
    local step = math.floor(now / STEP)
    if sys.step ~= step then
        sys.step = step
        sys.factors = {}
    end
    local f = sys.factors[itemId]
    if not f then
        f = work(seed, systemId, itemId, step * STEP)
        sys.factors[itemId] = f
    end
    return f
end

--- The clock step the factors are for: they hold still within one.
---@param now number
---@return integer
function MarketTides.step(now)
    return math.floor(now / STEP)
end

--- Which way the demand for an item is going in a system.
---@param systemId integer|nil
---@param itemId integer
---@param now number
---@return "rising"|"falling"|"steady"
function MarketTides:trend(systemId, itemId, now)
    local seed = self.seed
    if not seed or not systemId then return "steady" end
    local ahead = cfg().trendAhead
    local change = work(seed, systemId, itemId, now + ahead) / work(seed, systemId, itemId, now) - 1
    if change > cfg().trendAt then return "rising" end
    if change < -cfg().trendAt then return "falling" end
    return "steady"
end

--- Whether a system always has plenty of an item's kind, or is short of it.
---@param systemId integer
---@param itemId integer
---@return "plentiful"|"short"|nil
function MarketTides:standing(systemId, itemId)
    local seed = self.seed
    local def = Items:getDefinition(itemId)
    if not seed or not def then return nil end
    local lasting = systemOf(seed, systemId).lasting[def.group]
    if not lasting then return nil end
    return lasting < 1 and "plentiful" or "short"
end

--- What a system always has plenty of, and what it is always short of.
---@param systemId integer
---@return string[] plentiful
---@return string[] short
function MarketTides:character(systemId)
    local seed = self.seed
    if not seed then return {}, {} end
    local sys = systemOf(seed, systemId)
    return sys.plentiful, sys.short
end

------------------------------------------------------------------------------
-- The player's own sales
------------------------------------------------------------------------------

---@param sale MarketTidesSale
---@param now number
---@return number share what is left of it
local function left(sale, now)
    return sale.share * 0.5 ^ (math.max(0, now - sale.at) / cfg().saleHalfLife)
end

--- The player sold a station goods.
---@param systemId integer|nil
---@param itemId integer
---@param units integer
---@param target number what the station keeps of it
---@param now number the game clock
function MarketTides:sale(systemId, itemId, units, target, now)
    if not systemId or units <= 0 then return end
    local here = self.sold[systemId]
    if not here then
        here = {}
        self.sold[systemId] = here
    end
    local sale = here[itemId]
    here[itemId] = { share = (sale and left(sale, now) or 0) + units / math.max(1, target), at = now }
end

--- What the stations of a system multiply their bids for an item by, after
--- what the player has sold there.
---@param systemId integer|nil
---@param itemId integer
---@param now number the game clock
---@return number 1 - saleCut..1
function MarketTides:bidFactor(systemId, itemId, now)
    local here = systemId and self.sold[systemId]
    local sale = here and here[itemId]
    if not here or not sale then return 1 end
    local share = left(sale, now)
    if share < 0.01 then
        here[itemId] = nil
        return 1
    end
    return 1 - cfg().saleCut * share / (share + 1)
end

------------------------------------------------------------------------------
-- Saving: only the sales; the rest is the seed and the clock
------------------------------------------------------------------------------

---@class (exact) MarketTidesSaved
---@field system integer
---@field item integer
---@field share number
---@field at number

---@return MarketTidesSaved[]
function MarketTides:snapshot()
    ---@type MarketTidesSaved[]
    local out = {}
    for systemId, here in pairs(self.sold) do
        for itemId, sale in pairs(here) do
            out[#out + 1] = { system = systemId, item = itemId, share = sale.share, at = sale.at }
        end
    end
    return out
end

---@param saved MarketTidesSaved[]
function MarketTides:restore(saved)
    self.sold = {}
    for _, s in ipairs(saved) do
        local here = self.sold[s.system]
        if not here then
            here = {}
            self.sold[s.system] = here
        end
        here[s.item] = { share = s.share, at = s.at }
    end
end

return MarketTides
