-- The docked screen's tabs, laid out like the station mockups (each draws
-- the whole main area of StationFrame, in design pixels at 1920 x 1080):
--
--   Hangar        the station hangar | a transfer column | the active ship
--                 and its hold; the player's other ships and hulls here
--   Market        browse | the item: its quote, the sell and buy orders,
--                 your orders | trade: buy or sell, now or as an order
--   Ship fitting  what the hangar has to fit | the ship's mounts and slots
--                 by kind | what the fit comes to, and the selected slot
--   Bounty board  the open bounties and your contracts | the one selected
--   Contracts     the station's requests and your contracts | the one selected
--
-- The other tabs (factory, nearby, forces) are the Station view's own, in a
-- panel of the same look.

local Items = require("Shared.Registries.Items")
local PlayerWallet = require("Modules.Economy.Managers.PlayerWallet")
local PlayerCargo = require("Modules.Economy.Managers.PlayerCargo")
local MarketSystem = require("Modules.Economy.Systems.MarketSystem")
local StationTradeSystem = require("Modules.Economy.Systems.StationTradeSystem")
local PlayerStations = require("Modules.Economy.Managers.PlayerStations")
local PlayerFactories = require("Modules.Economy.Managers.PlayerFactories")
local PlayerBlueprints = require("Modules.Economy.Managers.PlayerBlueprints")
local ProductionDefinition = require("Shared.Types.ProductionDefinition")
local BountyBoard = require("Modules.Economy.Managers.BountyBoard")
local ContractBoard = require("Modules.Economy.Managers.ContractBoard")
local MarketEvents = require("Modules.Economy.Managers.MarketEvents")
local MarketIntel = require("Modules.Economy.Managers.MarketIntel")
local PriceHistory = require("Modules.Economy.Managers.PriceHistory")
local StolenGoods = require("Modules.Economy.Managers.StolenGoods")
local ShipFittingSystem = require("Modules.Constructs.Systems.ShipFittingSystem")
local PlayerFleet = require("Modules.Constructs.Managers.PlayerFleet")
local Hulls = require("Shared.Registries.Hulls")
local StationFrame = require("UI.HmGui.Views.Gameplay.StationFrame")

local C, F = StationFrame.C, StationFrame.F
local px, txt, cell = StationFrame.px, StationFrame.txt, StationFrame.cell
local grouped, clip = StationFrame.grouped, StationFrame.clip
local button, rule = StationFrame.button, StationFrame.rule
local RIGHT = AlignHorizontal.Right

local StationTabs = {}

-- What each tab has picked, kept while the screen is open
local state = {
    hangar = { where = nil, itemId = nil, qty = nil, filter = "all" },
    market = { itemId = nil, side = "buy", qty = 1, price = nil, filter = "all", view = "book" },
    fitting = { slot = nil, filter = "all" },
    bounty = { index = 1 },
    contracts = { index = 1 },
    industry = { mode = "manufacture", filter = "all", recipeId = nil, runs = 1 },
}
StationTabs.state = state

local function game() return Meridian end
local function stationKey()
    local dock = game().docked
    return dock and dock.key or nil
end
local Sfx = require("Shared.Audio.Sfx")
local function notify(text, ok)
    Sfx.play(ok == false and "ui_error" or "ui_confirm", 0.75)
    game():notify(text, ok == false and { 1.0, 0.4, 0.3 } or { 0.6, 0.9, 1.0 })
end

--- How many of `units` a market here will take (nil reason: all). Hot
--- goods and contraband go through a hideout's fence, never a market.
local function lawfulLimit(itemId, units)
    local dock = game().docked
    local fenceHere = dock and dock.hideout
    if StolenGoods.isContraband(itemId) then
        return 0, fenceHere and "contraband: sell it to the fence" or "contraband: no lawful market touches it"
    end
    local key = stationKey()
    local hangar = key and PlayerFactories:hangar(key)
    local have = hangar and hangar:count(itemId) or 0
    local ok = math.min(units, StolenGoods:sellable(itemId, have, game().simTime or 0))
    if ok < units then
        return ok, fenceHere and "stolen goods are hot: sell them to the fence" or "stolen goods are hot: only a pirate fence buys them"
    end
    return units, nil
end

------------------------------------------------------------------------------
-- A typed whole number: an editable field per id, made again when a button
-- changes the number (and keeping what is typed otherwise)

local fields = {}
---@param id string
---@param value integer
---@param onTyped fun(n: integer)
---@return table UIComponent
local function numberField(id, value, onTyped)
    local f = fields[id]
    if f and f.value ~= value then f = nil end
    if not f then
        f = {
            value = value,
            view = UIComponent.TextView {
                text = tostring(value),
                editable = true,
                multiline = false,
                style = {
                    font = { size = px(16), family = "FiraMono" },
                    brush = C.TEXT,
                    selectionBrush = C.SELECT,
                    cursorBrush = C.TEXT,
                },
                width = px(90),
                backgroundColor = C.BG,
                align = { AlignHorizontal.Right, AlignVertical.Center },
                callback = function() end,
            },
        }
        fields[id] = f
    end
    local ok, typed = pcall(function() return require("ffi").string(f.view.state.textData():text()) end)
    local n = ok and tonumber((typed or ""):match("^%s*(%d+)%s*$"))
    if n and n >= 1 and n ~= f.value then
        n = math.min(n, 1000000000)
        f.value = n
        onTyped(n)
    end
    return f.view
end

------------------------------------------------------------------------------
-- Trading

local function buyNow(station, itemId, units)
    local def = Items:getDefinition(itemId)
    local result = MarketSystem:buyAtMarket(station, stationKey(), itemId, units)
    if result.filled > 0 then
        notify(string.format("Bought %d %s for %s (%.0f a unit)", result.filled, def.displayName,
            PlayerWallet.format(result.credits), result.average or 0))
    else
        notify("Nothing on offer: " .. (result.reason or "no sellers"), false)
    end
end

local function sellNow(station, itemId, units)
    local def = Items:getDefinition(itemId)
    local why
    units, why = lawfulLimit(itemId, units)
    if units <= 0 then
        notify("Cannot sell it here: " .. why, false)
        return
    end
    if why then notify(string.format("Selling only %d: %s.", units, why), false) end
    local result = MarketSystem:sellAtMarket(station, stationKey(), itemId, units)
    local sold = result.filled + (result.scrapped or 0)
    if sold > 0 then
        local note = (result.scrapped or 0) > 0
            and string.format(" (%d of it as scrap: nobody was bidding)", result.scrapped) or ""
        notify(string.format("Sold %d %s for %s, %.0f a unit%s", sold, def.displayName,
            PlayerWallet.format(result.credits), result.average or 0, note))
    else
        notify("Could not sell: " .. (result.reason or "nothing to sell"), false)
    end
end

local function placeOrder(station, side, itemId, units, price)
    if side == "sell" then
        local why
        units, why = lawfulLimit(itemId, units)
        if units <= 0 then
            notify("Cannot sell it here: " .. why, false)
            return
        end
    end
    local result = MarketSystem:placeOrder(station, stationKey(), side, itemId, units, price)
    if result.filled > 0 and result.resting then
        notify(string.format("%d filled at once, %d standing at %d", result.filled, result.resting.units, price))
    elseif result.filled > 0 then
        notify(string.format("Filled %d at an average of %.0f", result.filled, result.average or 0))
    elseif result.resting then
        notify(string.format("%s order standing: %d at %d", side == "buy" and "Buy" or "Sell",
            result.resting.units, price))
    else
        notify("Order refused: " .. (result.reason or "no"), false)
    end
end

--- Move goods between two stores; says what happened
local function move(item, from, to, units, what)
    if units < 1 then return end
    local taken = from:remove(item.id, units)
    local put = to:add(item.id, taken)
    if put < taken then from:add(item.id, taken - put) end
    if put > 0 then
        notify(string.format("Moved %d %s %s", put, item.displayName, what))
    else
        notify("No room for that.", false)
    end
end

--- What filling `units` at the market would cost (buying) or bring
--- (selling): walks the book's best orders. Returns credits, units filled.
local function marketFill(station, side, itemId, units)
    local book = MarketSystem:book(station)
    local orders = book:orders(side == "buy" and "sell" or "buy", itemId)
    local sorted = {}
    for _, o in ipairs(orders) do sorted[#sorted + 1] = o end
    table.sort(sorted, function(a, b)
        if side == "buy" then return a.price < b.price end
        return a.price > b.price
    end)
    local credits, filled = 0, 0
    for _, o in ipairs(sorted) do
        if filled >= units then break end
        if o.owner ~= "player" then
            local take = math.min(units - filled, o.units)
            credits = credits + take * o.price
            filled = filled + take
        end
    end
    return credits, filled
end

--- Who an order is from, in a word
local function ownerName(order)
    if order.owner == "player" then return "you" end
    if order.owner == "station" then return "this station" end
    if order.owner == "npc" then return "trader" end
    return tostring(order.owner or "-")
end

------------------------------------------------------------------------------
-- HANGAR

local HANGAR_FILTERS = {
    { id = "all", label = "ALL" },
    { id = "ore", label = "ORE & METALS" },
    { id = "equip", label = "EQUIPMENT" },
    { id = "cons", label = "CONSUMABLES" },
    { id = "other", label = "OTHER" },
}
local function hangarKind(item)
    local g = item.group or ""
    if g == "Raw Materials" or g == "Refined Materials" or g == "Gases" then return "ore" end
    if g == "Equipment" or g == "Constructs" then return "equip" end
    if g == "Consumables" or g == "Data" then return "cons" end
    return "other"
end

function StationTabs.hangar(station, W, H)
    local st = state.hangar
    local key = stationKey()
    local store = key and PlayerFactories:hangar(key)
    local hold = PlayerCargo:get()
    if not store then
        StationFrame.panel(W, H, { pad = 24 })
        txt("No hangar here.", F.BODY, 16, C.DIM)
        StationFrame.endPanel()
        return
    end

    local midW = 132
    local leftW = math.floor((W - midW - 48) * 0.58)
    local rightW = W - midW - 48 - leftW

    -- What the player's other ships and spare hulls here are
    local parked = PlayerFleet:parkedAt(key)
    local spareHulls = {}
    for _, row in ipairs(store:list()) do
        local itsHull = Hulls:forItem(row.item.id)
        if itsHull then spareHulls[#spareHulls + 1] = { hull = itsHull, units = row.units } end
    end
    local shipCards = #parked + #spareHulls
    local shipsH = shipCards > 0 and (70 + math.ceil(shipCards / 2) * 76) or 0
    local listH = H - (shipsH > 0 and shipsH + 16 or 0)

    -- The station hangar (hulls are in the berths beside it: STORED SHIPS)
    local all = {}
    for _, row in ipairs(store:list()) do
        if not store:isBerthed(row.item.id) then all[#all + 1] = row end
    end
    local rows = {}
    for _, row in ipairs(all) do
        if st.filter == "all" or hangarKind(row.item) == st.filter then rows[#rows + 1] = row end
    end
    local totalValue = 0
    for _, row in ipairs(all) do
        local q = station and MarketSystem:quote(station, row.item.id)
        totalValue = totalValue + (q and (q.bid or q.last) or 0) * row.units
    end

    Gui:beginVerticalContainer()
    Gui:setFixedWidth(px(leftW))
    Gui:setSpacing(px(16))
    StationFrame.panel(leftW, listH)
    StationFrame.titleBar("STATION HANGAR", string.format("%d stacks  ·  %s / %s t", #all,
        grouped(store:getUsedMass()), grouped(store:getCapacity() or 0)))
    Gui:beginStackContainer()
    Gui:setAlignment(AlignHorizontal.Stretch, AlignVertical.Top)
    Gui:setPadding(px(20), px(12))
    local pick = StationFrame.filters(HANGAR_FILTERS, st.filter)
    if pick then st.filter = pick end
    Gui:endContainer()
    rule()
    local nameW = leftW - 40 - 36 - 110 - 110 - 150 - 64
    StationFrame.columns({ { 36, "" }, { nameW, "ITEM" }, { 110, "QTY", RIGHT }, { 110, "MASS", RIGHT },
        { 150, "EST. VALUE", RIGHT } })
    local visible = math.max(1, math.floor((listH - 62 - 56 - 36 - 50 - 24) / 56))
    local first, last = StationFrame.list("hangar", #rows, visible, 56)
    if #rows == 0 then
        Gui:beginStackContainer()
        Gui:setPadding(px(20), px(14))
        txt(#all == 0 and "Nothing in your hangar here." or "Nothing of that kind.", F.BODY, 14, C.DIM)
        Gui:endContainer()
    end
    for i = first, last do
        local row = rows[i]
        local q = station and MarketSystem:quote(station, row.item.id)
        local price = q and (q.bid or q.last)
        local _, click = StationFrame.row(56, st.where == "hangar" and st.itemId == row.item.id)
        StationFrame.badge(row.item, 36)
        StationFrame.twoLine(nameW, clip(row.item.displayName, 34), row.item.group)
        cell(110, grouped(row.units), F.MONO, 14, C.TEXT, RIGHT)
        cell(110, grouped((row.item.mass or 0) * row.units) .. " t", F.MONO, 14, C.SUB, RIGHT)
        cell(150, price and grouped(price * row.units) or "-", F.MONO, 14, price and C.CYAN or C.DIM, RIGHT)
        StationFrame.endRow()
        if click then st.where, st.itemId, st.qty = "hangar", row.item.id, nil end
    end
    StationFrame.endList()
    StationFrame.more(#rows, last)
    StationFrame.footer("HANGAR TOTAL", grouped(totalValue) .. " CR")
    StationFrame.endPanel()

    -- Stored ships and hulls
    if shipsH > 0 then
        StationFrame.panel(leftW, shipsH, { pad = 20, padY = 16, spacing = 12 })
        txt("STORED SHIPS", F.HEAD, 16, C.SUB)
        local cards = {}
        for _, other in ipairs(parked) do
            local otherHull = PlayerFleet.hullOf(other)
            cards[#cards + 1] = {
                name = other.name,
                line = string.format("%s  ·  %s", otherHull and otherHull.displayName or "?", PlayerFleet.describe(other)),
                label = "BOARD",
                act = function() game():flyShip(other) end,
            }
        end
        for _, row in ipairs(spareHulls) do
            cards[#cards + 1] = {
                name = string.format("%s hull  x%d", row.hull.displayName, row.units),
                line = "A new ship starts with nothing in it",
                label = "FIT OUT",
                act = function() game():commissionHull(row.hull) end,
            }
        end
        local cardW = math.floor((leftW - 40 - 12) / 2)
        for i = 1, #cards, 2 do
            Gui:beginHorizontalContainer()
            Gui:setSpacing(px(12))
            for j = i, math.min(i + 1, #cards) do
                local card = cards[j]
                Gui:beginStackContainer()
                Gui:setFixedSize(px(cardW), px(64))
                Gui:setBackgroundColor(C.BG)
                Gui:setBorderWidth(1)
                Gui:setBorderColor(C.RULE)
                Gui:setPadding(px(16), 0)
                Gui:beginVerticalContainer()
                Gui:setAlignment(AlignHorizontal.Left, AlignVertical.Center)
                txt(clip(card.name, 30), F.HEAD_SEMI, 16, C.TEXT)
                txt(clip(card.line, 46), F.BODY, 12, C.DIM)
                Gui:endContainer()
                Gui:beginStackContainer()
                Gui:setAlignment(AlignHorizontal.Right, AlignVertical.Center)
                if button(card.label, { kind = "outline", height = 40, size = 14 }) then card.act() end
                Gui:endContainer()
                Gui:endContainer()
            end
            Gui:endContainer()
        end
        StationFrame.endPanel()
    end
    Gui:endContainer()

    -- The transfer column
    local item = st.itemId and Items:getDefinition(st.itemId)
    local from = st.where == "hold" and hold or store
    local have = item and from:count(item.id) or 0
    if item and have == 0 then st.itemId, item = nil, nil end
    Gui:beginVerticalContainer()
    Gui:setFixedSize(px(midW), px(H))
    Gui:setChildrenAlignment(AlignHorizontal.Center, AlignVertical.Center)
    Gui:setSpacing(px(14))
    txt("SELECTED", F.BODY_SEMI, 12, C.DIM)
    if item then
        StationFrame.badge(item, 44)
        txt(clip(item.displayName, 16), F.HEAD_SEMI, 15, C.AMBER)
        txt(st.where == "hold" and "in your hold" or "in the hangar", F.BODY, 12, C.DIM)
        st.qty = math.max(1, math.min(st.qty or have, have))
        txt("QTY", F.BODY_SEMI, 12, C.DIM)
        Gui:beginStackContainer()
        Gui:setFixedSize(px(110), px(40))
        Gui:setBackgroundColor(C.BG)
        Gui:setBorderWidth(1)
        Gui:setBorderColor(C.EDGE)
        numberField("hangarQty", st.qty, function(n) st.qty = math.min(n, have) end):render()
        Gui:setAlignment(AlignHorizontal.Right, AlignVertical.Center)
        Gui:endContainer()
        Gui:beginHorizontalContainer()
        Gui:setSpacing(px(4))
        if button("1", { width = 34, height = 30, size = 12, pad = 2 }) then st.qty = 1 end
        if button("½", { width = 34, height = 30, size = 12, pad = 2 }) then st.qty = math.max(1, math.floor(have / 2)) end
        if button("ALL", { width = 34, height = 30, size = 11, pad = 2 }) then st.qty = have end
        Gui:endContainer()
    else
        txt("Pick a row", F.BODY, 13, C.DIM)
    end
    if button("SHIP  >", { kind = "primary", width = 120, height = 52, size = 15,
            enabled = item ~= nil and st.where == "hangar" }) then
        move(item, store, hold, st.qty, "to the ship")
    end
    if button("<  HANGAR", { kind = "outline", width = 120, height = 52, size = 15,
            enabled = item ~= nil and st.where == "hold" }) then
        move(item, hold, store, st.qty, "to the hangar")
    end
    if item and st.where == "hangar" and station then
        if button("SELL ALL", { width = 120, height = 36, size = 12 }) then sellNow(station, item.id, have) end
    end
    Gui:endContainer()

    -- The active ship and its hold
    StationFrame.activeShip(rightW, H, {
        station = station,
        selected = st.where == "hold" and st.itemId or nil,
        onPick = function(id) st.where, st.itemId, st.qty = "hold", id, nil end,
        rows = math.floor((H - 380) / 56),
    })
end

------------------------------------------------------------------------------
-- MARKET

local MARKET_FILTERS = {
    { id = "all", label = "ALL" },
    { id = "hangar", label = "IN HANGAR" },
    { id = "cargo", label = "IN CARGO" },
}

--- The price history of a good here: an area chart, a column a sample, with
--- the price scale on the left and the time along the foot; hovering a
--- column reads it out.
---@param W number
---@param H number
---@param samples table|nil oldest first; false where there was no price
---@param at number|nil the time of the last sample
---@param color table
local function priceChart(W, H, samples, at, color)
    local cfgH = Config.game.priceHistory
    local axisW, footH = 76, 22
    local chartW, chartH = W - axisW - 8, H - footH - 6
    local n = samples and #samples or 0
    local lo, hi = math.huge, -math.huge
    for i = 1, n do
        local v = samples[i]
        if v then lo, hi = math.min(lo, v), math.max(hi, v) end
    end
    if lo > hi then
        Gui:beginStackContainer()
        Gui:setFixedSize(px(W), px(H))
        txt("No prices recorded yet: they are taken every minute.", F.BODY, 14, C.DIM)
        Gui:setAlignment(AlignHorizontal.Center, AlignVertical.Center)
        Gui:endContainer()
        return nil
    end
    -- Some room above and below, and never a flat line on the floor
    local span = math.max(hi - lo, hi * 0.1, 1)
    local bottom = math.max(0, lo - span * 0.25)
    local top = hi + span * 0.15
    local slots = cfgH.samples
    local colW = math.max(2, math.floor(chartW / slots))
    local hovered

    Gui:beginHorizontalContainer()
    Gui:setSpacing(px(8))
    -- The scale
    Gui:beginVerticalContainer()
    Gui:setFixedSize(px(axisW), px(chartH))
    for i = 0, 3 do
        local v = top - (top - bottom) * i / 3
        Gui:beginStackContainer()
        Gui:setFixedSize(px(axisW), px(math.floor(chartH / 4)))
        txt(grouped(math.floor(v + 0.5)), F.MONO, 12, C.DIM)
        Gui:setAlignment(AlignHorizontal.Right, i == 3 and AlignVertical.Bottom or AlignVertical.Top)
        Gui:endContainer()
    end
    Gui:endContainer()

    Gui:beginVerticalContainer()
    Gui:setSpacing(px(6))
    -- The columns, the newest at the right
    Gui:beginHorizontalContainer()
    Gui:setFixedSize(px(chartW), px(chartH))
    Gui:setBackgroundColor(C.BG)
    Gui:setBorderWidth(1)
    Gui:setBorderColor(C.RULE)
    Gui:setChildrenAlignment(AlignHorizontal.Right, AlignVertical.Bottom)
    Gui:beginStackContainer()
    Gui:setFixedSize(px(math.max(0, chartW - colW * n - 2)), px(1))
    Gui:endContainer()
    for i = 1, n do
        local v = samples[i]
        Gui:beginVerticalContainer()
        Gui:setFixedSize(px(colW), px(chartH - 2))
        Gui:setChildrenAlignment(AlignHorizontal.Stretch, AlignVertical.Bottom)
        local over = Gui:isMouseOver(FocusType.Mouse)
        if over then
            hovered = i
            Gui:setBackgroundColor(C.SELECT)
        end
        if v then
            local h = math.max(2, math.floor((chartH - 2) * (v - bottom) / (top - bottom)))
            local last = i == n
            -- The line: a bright cap; under it, the area
            Gui:beginStackContainer()
            Gui:setFixedSize(px(colW), px(2))
            Gui:setBackgroundColor((last or over) and C.TEXT or color)
            Gui:endContainer()
            Gui:beginStackContainer()
            Gui:setFixedSize(px(colW), px(math.max(0, h - 2)))
            Gui:setBackgroundColor(Color(color.r, color.g, color.b, (last or over) and 0.45 or 0.22))
            Gui:endContainer()
        end
        Gui:endContainer()
    end
    Gui:endContainer()
    -- The time along the foot
    Gui:beginHorizontalContainer()
    Gui:setFixedSize(px(chartW), px(footH))
    local minutes = math.floor(slots * cfgH.interval / 60)
    for i, label in ipairs({ string.format("-%d min", minutes), string.format("-%d min", math.floor(minutes / 2)), "now" }) do
        Gui:beginStackContainer()
        Gui:setFixedSize(px(math.floor(chartW / 3)), px(footH))
        txt(label, F.MONO, 12, C.DIM)
        Gui:setAlignment(i == 1 and AlignHorizontal.Left or (i == 2 and AlignHorizontal.Center or AlignHorizontal.Right),
            AlignVertical.Center)
        Gui:endContainer()
    end
    Gui:endContainer()
    Gui:endContainer()
    Gui:endContainer()
    if hovered and samples[hovered] then
        return samples[hovered], (n - hovered) * cfgH.interval
    end
    return nil
end

--- The history view: the chart and what moves the price here.
local function historyPanel(station, item, W, H)
    local g = game()
    local key = stationKey()
    StationFrame.panel(W, H)
    local samples, at = nil, nil
    if item and key then samples, at = PriceHistory:get(key, item.id) end
    local lo, hi, first, latest = math.huge, -math.huge, nil, nil
    for i = 1, samples and #samples or 0 do
        local v = samples[i]
        if v then
            lo, hi = math.min(lo, v), math.max(hi, v)
            first = first or v
            latest = v
        end
    end
    local change = first and latest and first > 0 and (latest - first) / first or nil
    StationFrame.titleBar("PRICE HISTORY", item and item.displayName or nil, function()
        if latest then
            txt(string.format("LOW %s", grouped(math.floor(lo + 0.5))), F.MONO, 13, C.SUB)
            txt(string.format("HIGH %s", grouped(math.floor(hi + 0.5))), F.MONO, 13, C.SUB)
            txt(string.format("%+.1f%%", (change or 0) * 100), F.MONO, 13,
                (change or 0) > 0.005 and C.AMBER or ((change or 0) < -0.005 and C.CYAN or C.SUB))
        end
    end)
    local events = item and MarketEvents:affecting(g.currentSystemId, item.id) or {}
    local eventsH = #events > 0 and (24 + 40 * #events) or 0
    Gui:beginVerticalContainer()
    Gui:setPadding(px(16), px(12))
    Gui:setSpacing(px(10))
    local chartH = H - 62 - 24 - eventsH - 30
    local value, ago = priceChart(W - 32, chartH, samples, at, C.AMBER)
    txt(value and string.format("%s CR  ·  %s", grouped(math.floor(value + 0.5)),
            ago == 0 and "the latest" or string.format("%d min ago", math.floor(ago / 60)))
        or "Point at the chart to read a price. Mid price between the best bid and ask, a sample a minute.",
        F.BODY, 12, value and C.TEXT or C.DIM)
    if #events > 0 then
        txt("WHAT IS MOVING IT", F.BODY_SEMI, 12, C.DIM)
        for _, e in ipairs(events) do
            local now = g.simTime or 0
            local w = MarketEvents.weight(e, now)
            local f = 1 + (e.factor - 1) * w
            Gui:beginStackContainer()
            Gui:setFixedSize(px(W - 32), px(34))
            Gui:setBackgroundColor(Color(C.AMBER.r, C.AMBER.g, C.AMBER.b, 0.08))
            Gui:setBorderWidth(1)
            Gui:setBorderColor(e.factor > 1 and C.AMBER or C.CYAN)
            Gui:setPadding(px(10), 0)
            txt(string.format("%s  ·  %s", e.title, e.text), F.BODY_SEMI, 13, e.factor > 1 and C.AMBER or C.CYAN)
            Gui:setAlignment(AlignHorizontal.Left, AlignVertical.Center)
            local left = math.max(0, e.endsAt - now)
            txt(string.format("x%.2f now  ·  %d:%02d left", f, math.floor(left / 60), math.floor(left % 60)),
                F.MONO, 12, C.SUB)
            Gui:setAlignment(AlignHorizontal.Right, AlignVertical.Center)
            Gui:endContainer()
        end
    end
    Gui:endContainer()
    StationFrame.endPanel()
end

function StationTabs.market(station, W, H)
    local st = state.market
    local key = stationKey()
    local store = key and PlayerFactories:hangar(key)
    local hold = PlayerCargo:get()
    local cfg = Config.game.market
    local owned = PlayerStations.isOwnedKey(key)

    -- Everything traded here, and what the player holds that is not
    local rows, seen = {}, {}
    for _, row in ipairs(MarketSystem:listing(station)) do
        seen[row.item.id] = true
        rows[#rows + 1] = { item = row.item, bid = row.bid, ask = row.ask, last = row.last }
    end
    for _, src in ipairs({ store, hold }) do
        for _, r in ipairs(src and src:list() or {}) do
            if not seen[r.item.id] then
                seen[r.item.id] = true
                rows[#rows + 1] = { item = r.item, scrap = true }
            end
        end
    end
    local shown = {}
    for _, row in ipairs(rows) do
        local inH = store and store:count(row.item.id) or 0
        local inC = hold:count(row.item.id)
        if st.filter == "all" or (st.filter == "hangar" and inH > 0) or (st.filter == "cargo" and inC > 0) then
            shown[#shown + 1] = row
        end
    end
    if not st.itemId or not seen[st.itemId] then st.itemId = rows[1] and rows[1].item.id or nil end

    local browseW, tradeW = 340, 400
    local midW = W - browseW - tradeW - 48

    -- Browse
    StationFrame.panel(browseW, H)
    Gui:beginVerticalContainer()
    Gui:setAlignment(AlignHorizontal.Stretch, AlignVertical.Top)
    Gui:setPadding(px(16), px(16))
    Gui:setSpacing(px(12))
    txt("BROWSE", F.HEAD, 19, C.TEXT)
    local pick = StationFrame.filters(MARKET_FILTERS, st.filter)
    if pick then st.filter = pick end
    Gui:endContainer()
    rule()
    local visible = math.max(1, math.floor((H - 120 - 30) / 58))
    local first, last = StationFrame.list("market", #shown, visible, 58)
    if #shown == 0 then
        Gui:beginStackContainer()
        Gui:setPadding(px(16), px(14))
        txt("Nothing here.", F.BODY, 14, C.DIM)
        Gui:endContainer()
    end
    for i = first, last do
        local row = shown[i]
        local _, click = StationFrame.row(58, st.itemId == row.item.id, 16, 10)
        StationFrame.twoLine(browseW - 32 - 100 - 10, clip(row.item.displayName, 24),
            row.scrap and "not traded here: scrap only" or row.item.group)
        local label = row.ask and ("ask " .. grouped(row.ask)) or (row.bid and ("bid " .. grouped(row.bid)) or "-")
        cell(100, label, F.MONO, 13, row.scrap and C.DIM or C.CYAN, RIGHT)
        StationFrame.endRow()
        if click and st.itemId ~= row.item.id then st.itemId, st.price = row.item.id, nil end
    end
    StationFrame.endList()
    StationFrame.more(#shown, last, 16)
    StationFrame.endPanel()

    local item = st.itemId and Items:getDefinition(st.itemId)
    local quote = item and MarketSystem:quote(station, item.id) or {}
    local inH = item and store and store:count(item.id) or 0
    local inC = item and hold:count(item.id) or 0

    -- The item, its orders, your orders
    Gui:beginVerticalContainer()
    Gui:setFixedSize(px(midW), px(H))
    Gui:setSpacing(px(16))
    local cardH = 210
    StationFrame.panel(midW, cardH)
    Gui:beginHorizontalContainer()
    Gui:setPadding(px(24), px(20))
    Gui:setSpacing(px(24))
    Gui:beginVerticalContainer()
    Gui:setFixedWidth(px(math.floor(midW * 0.46)))
    Gui:setSpacing(px(6))
    if item then
        txt((item.group or ""):upper(), F.BODY_SEMI, 12, C.DIM)
        txt(clip(item.displayName, 28), F.HEAD, 30, C.TEXT)
        txt(string.format("%s t / unit    Hangar %s    Cargo %s", grouped(item.mass or 0), grouped(inH), grouped(inC)),
            F.MONO, 13, C.SUB)
        StationFrame.gap(1, 8)
        Gui:beginHorizontalContainer()
        Gui:setSpacing(px(32))
        StationFrame.stat("BEST SELL", quote.ask and grouped(quote.ask) or "-", C.AMBER)
        StationFrame.stat("BEST BUY", quote.bid and grouped(quote.bid) or "-", C.CYAN)
        StationFrame.stat("LAST TRADE", quote.last and grouped(quote.last) or "-", C.TEXT)
        Gui:endContainer()
    else
        txt("Pick something to trade.", F.BODY, 15, C.DIM)
    end
    Gui:endContainer()
    -- Your orders here
    local mine = MarketSystem:playerOrders(station)
    Gui:beginVerticalContainer()
    Gui:setSpacing(px(6))
    txt(string.format("YOUR ORDERS HERE  ·  %d", #mine), F.BODY_SEMI, 12, C.DIM)
    if #mine == 0 then
        txt("None standing. Place one from the trade panel.", F.BODY, 13, C.DIM)
    end
    for i, order in ipairs(mine) do
        if i > 4 then
            txt(string.format("... and %d more", #mine - 4), F.BODY, 12, C.DIM)
            break
        end
        local def = Items:getDefinition(order.itemId)
        Gui:beginHorizontalContainer()
        Gui:setChildrenAlignment(AlignHorizontal.Left, AlignVertical.Center)
        Gui:setSpacing(px(10))
        cell(44, order.side == "buy" and "BUY" or "SELL", F.HEAD, 14, order.side == "buy" and C.CYAN or C.AMBER)
        cell(150, clip(def and def.displayName or "?", 18), F.BODY, 13, C.TEXT)
        cell(120, string.format("%s @ %s", grouped(order.units), grouped(order.price)), F.MONO, 13, C.SUB, RIGHT)
        if button("CANCEL", { height = 26, size = 11, pad = 8 }) then
            MarketSystem:cancel(station, key, order)
            notify("Order cancelled; the broker keeps the fee.")
        end
        Gui:endContainer()
    end
    Gui:endContainer()
    Gui:endContainer()
    StationFrame.endPanel()

    -- The sell and buy orders, or the price history
    local viewH = 40
    Gui:beginHorizontalContainer()
    Gui:setFixedHeight(px(viewH - 8))
    Gui:setSpacing(px(8))
    for _, v in ipairs({ { "book", "ORDER BOOK" }, { "history", "PRICE HISTORY" } }) do
        if button(v[2], { height = viewH - 8, size = 12, pad = 12, kind = st.view == v[1] and "on" or nil }) then
            st.view = v[1]
        end
    end
    local news = MarketEvents:affecting(game().currentSystemId)
    if #news > 0 then
        txt(string.format("  %d market event%s in this system", #news, #news == 1 and "" or "s"), F.BODY_SEMI, 12, C.AMBER)
    end
    Gui:endContainer()
    local bookW = math.floor((midW - 16) / 2)
    local bookH = H - cardH - 16 - viewH
    Gui:beginHorizontalContainer()
    Gui:setSpacing(px(16))
    local book = MarketSystem:book(station)
    if st.view == "history" then historyPanel(station, item, midW, bookH) end
    for _, side in ipairs(st.view == "history" and {} or { "sell", "buy" }) do
        local orders = {}
        for _, o in ipairs(item and book:orders(side, item.id) or {}) do orders[#orders + 1] = o end
        table.sort(orders, function(a, b)
            if side == "sell" then return a.price < b.price end
            return a.price > b.price
        end)
        local color = side == "sell" and C.AMBER or C.CYAN
        StationFrame.panel(bookW, bookH)
        Gui:beginHorizontalContainer()
        Gui:setPadding(px(20), px(14))
        Gui:setSpacing(px(10))
        Gui:setChildrenAlignment(AlignHorizontal.Left, AlignVertical.Center)
        Gui:beginStackContainer()
        Gui:setFixedSize(px(10), px(10))
        Gui:setBackgroundColor(color)
        Gui:endContainer()
        txt(side == "sell" and "SELL ORDERS" or "BUY ORDERS", F.HEAD, 16, C.TEXT)
        txt(side == "sell" and "you buy from these" or "you sell to these", F.BODY, 13, C.DIM)
        Gui:endContainer()
        rule()
        local fromW = bookW - 40 - 110 - 100 - 32
        StationFrame.columns({ { 110, "PRICE", RIGHT }, { 100, "QTY", RIGHT }, { fromW, "FROM" } })
        local vis = math.max(1, math.floor((bookH - 52 - 36 - 10) / 34))
        local f1, l1 = StationFrame.list("book" .. side, #orders, vis, 34)
        if #orders == 0 then
            Gui:beginStackContainer()
            Gui:setPadding(px(20), px(12))
            txt("None.", F.BODY, 13, C.DIM)
            Gui:endContainer()
        end
        for i = f1, l1 do
            local o = orders[i]
            local mineRow = o.owner == "player"
            local _, click = StationFrame.row(34, false)
            cell(110, grouped(o.price), F.MONO, 14, color, RIGHT)
            cell(100, grouped(o.units), F.MONO, 14, C.TEXT, RIGHT)
            cell(fromW, ownerName(o), F.BODY, 13, mineRow and C.AMBER or C.SUB)
            StationFrame.endRow()
            -- Clicking an order trades against it at its price
            if click then
                st.side = side == "sell" and "buy" or "sell"
                st.price = o.price
            end
        end
        StationFrame.endList()
        StationFrame.more(#orders, l1)
        StationFrame.endPanel()
    end
    Gui:endContainer()
    Gui:endContainer()

    -- Trade
    StationFrame.panel(tradeW, H, { pad = 20, spacing = 18 })
    Gui:beginHorizontalContainer()
    for _, side in ipairs({ "buy", "sell" }) do
        local on = st.side == side
        Gui:beginStackContainer()
        Gui:setFixedSize(px((tradeW - 40) / 2), px(44))
        local hover = Gui:isMouseOver(FocusType.Mouse)
        Gui:setBackgroundColor(on and (side == "buy" and C.CYAN or C.AMBER) or (hover and C.SELECT or C.NONE))
        Gui:setBorderWidth(1)
        Gui:setBorderColor(C.EDGE)
        txt(side:upper(), F.HEAD, 17, on and C.BG or C.SUB)
        Gui:setAlignment(AlignHorizontal.Center, AlignVertical.Center)
        Gui:endContainer()
        if hover and Input:mouse():isPressed(MouseControl.Left) and not on then st.side, st.price = side, nil end
    end
    Gui:endContainer()

    if not item then
        txt("Pick something to trade.", F.BODY, 14, C.DIM)
        StationFrame.endPanel()
        return
    end
    local buying = st.side == "buy"

    -- Where the goods are
    Gui:beginVerticalContainer()
    Gui:setSpacing(px(8))
    txt(buying and "DELIVERED TO" or "SOLD FROM", F.BODY_SEMI, 12, C.DIM)
    Gui:beginHorizontalContainer()
    Gui:setSpacing(px(8))
    local boxW = math.floor((tradeW - 40 - 8) / 2)
    StationFrame.tile(boxW, "STATION HANGAR", grouped(inH), buying and C.CYAN or C.TEXT)
    StationFrame.tile(boxW, "SHIP CARGO", grouped(inC), C.TEXT)
    Gui:endContainer()
    if not buying and inC > 0 then
        if button(string.format("MOVE %s FROM CARGO TO HANGAR", grouped(inC)), { height = 32, size = 12 }) then
            move(item, hold, store, inC, "to the hangar")
        end
    end
    Gui:endContainer()

    -- How many, at what
    local maxUnits = buying and 1000000 or math.max(1, inH)
    st.qty = math.max(1, math.min(st.qty or 1, buying and 1000000000 or math.max(1, inH)))
    local best = buying and (quote.ask or quote.bid or quote.last) or (quote.bid or quote.ask or quote.last)
    st.price = math.max(1, st.price or math.floor(best or item.startEquilibriumPrice or 10))
    Gui:beginVerticalContainer()
    Gui:setSpacing(px(8))
    txt("QUANTITY", F.BODY_SEMI, 12, C.DIM)
    Gui:beginHorizontalContainer()
    Gui:setSpacing(px(6))
    st.qty = math.max(1, StationFrame.stepper(st.qty, { { "-10", -10 }, { "-", -1 }, { "+", 1 }, { "+10", 10 } },
        numberField("marketQty", st.qty, function(n) st.qty = n end), 110))
    if button("MAX", { height = 40, size = 12, pad = 8 }) then
        if buying then
            local unitPrice = quote.ask or st.price
            st.qty = math.max(1, math.floor(PlayerWallet:get() / math.max(1, unitPrice)))
        else
            st.qty = math.max(1, inH)
        end
    end
    Gui:endContainer()
    txt("PRICE PER UNIT  (for an order)", F.BODY_SEMI, 12, C.DIM)
    local stepPrice = math.max(1, math.floor(st.price * 0.1))
    st.price = math.max(1, StationFrame.stepper(st.price,
        { { "-10%", -stepPrice, width = 56 }, { "-1", -1 }, { "+1", 1 }, { "+10%", stepPrice, width = 56 } }, nil, 110))
    Gui:endContainer()
    st.qty = math.min(st.qty, buying and 1000000000 or math.max(1, inH))

    -- What it comes to
    local now, nowUnits = marketFill(station, st.side, item.id, st.qty)
    local orderValue = st.price * st.qty
    local fee = owned and 0 or math.ceil(orderValue * cfg.brokerFee)
    local tax = (buying or owned) and 0 or math.ceil(orderValue * cfg.salesTax)
    local total = buying and (orderValue + fee) or (orderValue - fee - tax)
    StationFrame.panel(tradeW - 40, nil, { pad = 16, spacing = 10, fill = C.BG })
    local function line(label, value, color, size)
        Gui:beginStackContainer()
        Gui:setFixedWidth(px(tradeW - 72))
        txt(label, F.MONO, size or 14, C.DIM)
        Gui:setAlignment(AlignHorizontal.Left, AlignVertical.Center)
        txt(value, F.MONO, size or 14, color or C.TEXT)
        Gui:setAlignment(AlignHorizontal.Right, AlignVertical.Center)
        Gui:endContainer()
    end
    line(buying and "Market now" or "Market now",
        nowUnits > 0 and string.format("%s for %s", grouped(nowUnits), grouped(now)) or "no one", nowUnits > 0 and C.TEXT or C.DIM)
    line("Order subtotal", grouped(orderValue))
    line(string.format("Broker fee %.1f%%", owned and 0 or cfg.brokerFee * 100), grouped(fee))
    if not buying then line(string.format("Sales tax %.1f%%", owned and 0 or cfg.salesTax * 100), grouped(tax)) end
    line("Mass", grouped((item.mass or 0) * st.qty) .. " t")
    rule()
    line(buying and "ORDER TOTAL" or "ORDER NETS", grouped(total) .. " CR", buying and C.CYAN or C.AMBER, 17)
    StationFrame.endPanel()

    -- Do it
    local canNow = buying and (quote.ask ~= nil) or (inH > 0)
    if button(buying and string.format("BUY %s NOW", grouped(st.qty)) or string.format("SELL %s NOW", grouped(st.qty)),
            { kind = "primary", width = tradeW - 40, height = 52, size = 18, enabled = canNow }) then
        if buying then buyNow(station, item.id, st.qty) else sellNow(station, item.id, math.min(st.qty, inH)) end
    end
    local canOrder = buying and PlayerWallet:has(orderValue + fee) or (not buying and inH >= st.qty and PlayerWallet:has(fee))
    if button(string.format("PLACE %s ORDER AT %s", buying and "BUY" or "SELL", grouped(st.price)),
            { kind = "outline", width = tradeW - 40, height = 46, size = 15, enabled = canOrder }) then
        placeOrder(station, st.side, item.id, st.qty, st.price)
    end
    StationFrame.para(tradeW - 40, buying
        and "Bought goods go to your hangar here. Credits for an order are held until it fills, is cancelled or lapses."
        or "You sell from your hangar here: move goods out of the hold first. Goods for an order are held until it fills.",
        12, C.DIM)
    -- Stolen or contraband: what a lawful market here makes of it
    local now = game().simTime or 0
    local hot = StolenGoods:hot(item.id, now)
    if StolenGoods.isContraband(item.id) or hot > 0 then
        local text
        if StolenGoods.isContraband(item.id) then
            text = "CONTRABAND. No lawful market buys it, and a security scan confiscates it from your hold."
        else
            local left = math.max(0, (StolenGoods:coolsAt(item.id) or now) - now)
            text = string.format("%d HOT (stolen). %s Cools in %d:%02d; a scan confiscates it from your hold.", hot,
                (game().docked and game().docked.hideout) and "Sell it on the FENCE tab." or "No market buys it; a pirate fence will.",
                math.floor(left / 60), math.floor(left % 60))
        end
        Gui:beginHorizontalContainer()
        Gui:setPadding(px(12), px(10))
        Gui:setBackgroundColor(Color(C.RED.r, C.RED.g, C.RED.b, 0.10))
        Gui:setBorderWidth(1)
        Gui:setBorderColor(C.RED)
        StationFrame.para(tradeW - 64, text, 12, C.RED)
        Gui:endContainer()
    end
    StationFrame.endPanel()
end

------------------------------------------------------------------------------
-- SHIP FITTING

local FIT_FILTERS = {
    { id = "all", label = "ALL" },
    { id = "weapon", label = "GUNS" },
    { id = "tool", label = "TOOLS" },
    { id = "module", label = "MODULES" },
}
local function fitKind(def)
    if def.slot ~= "weapon" then return "module" end
    return def.tool and "tool" or "weapon"
end
local KIND_COLOR = { weapon = C.AMBER, tool = C.ORE, module = C.CYAN }
local KIND_LETTER = { weapon = "W", tool = "T", module = "M" }
local SIZE_ORDER = { sm = 1, m = 2, l = 3, xl = 4 }

function StationTabs.fitting(station, W, H)
    local st = state.fitting
    local g = game()
    local key = stationKey()
    local ship = g.playerShip
    local ConstructComponents = require("Modules.Constructs.Components")
    local loadout = ship and ship:isValid() and ship:get(ConstructComponents.Loadout)
    if not loadout then
        StationFrame.panel(W, H, { pad = 24 })
        txt("This ship cannot be refitted.", F.BODY, 16, C.DIM)
        StationFrame.endPanel()
        return
    end
    local hangar = key and PlayerFactories:hangar(key)
    local flying = PlayerFleet:active()
    local hull = PlayerFleet.hullOf(flying)

    local function refresh()
        PlayerFleet:record(ship)
        g:applyFitToShip()
    end

    -- The slots: mounts by size, then the module slots
    local slots = {}
    for _, mount in ipairs(ShipFittingSystem:mounts(ship)) do
        slots[#slots + 1] = { kind = "mount", id = "mount:" .. mount.mountId, mountId = mount.mountId,
            size = mount.sizeClass, fitted = loadout:getWeapon(mount.mountId) }
    end
    for slot = 1, loadout:getModuleSlots() do
        slots[#slots + 1] = { kind = "module", id = "module:" .. slot, slot = slot, fitted = loadout:getModule(slot) }
    end
    local selected = nil
    for _, s in ipairs(slots) do if s.id == st.slot then selected = s end end
    if not selected then selected = slots[1]; st.slot = selected and selected.id end

    local function fits(def, s)
        if s.kind == "mount" then return def.slot == "weapon" and ShipFittingSystem:weaponFits(def, s.size) end
        return def.slot == "module" and ShipFittingSystem:moduleFits(def, loadout.hullClass)
    end
    local function fitInto(def, s)
        local ok, reason
        if s.kind == "mount" then
            ok, reason = ShipFittingSystem:fitWeapon(ship, hangar, s.mountId, def)
        else
            ok, reason = ShipFittingSystem:fitModule(ship, hangar, s.slot, def)
        end
        notify(ok and string.format("%s fitted", def.displayName) or ("Cannot fit: " .. (reason or "no")), ok)
        if ok then refresh() end
    end
    local function unfit(s)
        local ok
        if s.kind == "mount" then ok = ShipFittingSystem:unfitWeapon(ship, hangar, s.mountId)
        else ok = ShipFittingSystem:unfitModule(ship, hangar, s.slot) end
        if ok then
            refresh()
            notify(string.format("%s back in the hangar", s.fitted and s.fitted.displayName or "It"))
        end
    end

    local leftW, rightW = 380, 400
    local midW = W - leftW - rightW - 48

    -- Modules in the hangar
    local avail = {}
    for _, row in ipairs(ShipFittingSystem:fittableFrom(ship, hangar)) do
        if st.filter == "all" or fitKind(row.fitting) == st.filter then avail[#avail + 1] = row end
    end
    StationFrame.panel(leftW, H)
    Gui:beginVerticalContainer()
    Gui:setAlignment(AlignHorizontal.Stretch, AlignVertical.Top)
    Gui:setPadding(px(16), px(16))
    Gui:setSpacing(px(12))
    txt("IN THE HANGAR", F.HEAD, 19, C.TEXT)
    local pick = StationFrame.filters(FIT_FILTERS, st.filter, 80)
    if pick then st.filter = pick end
    Gui:endContainer()
    rule()
    local visible = math.max(1, math.floor((H - 120 - 70) / 58))
    local first, last = StationFrame.list("fitAvail", #avail, visible, 58)
    if #avail == 0 then
        Gui:beginStackContainer()
        Gui:setPadding(px(16), px(14))
        txt("Nothing here to fit. Buy parts on the market.", F.BODY, 14, C.DIM)
        Gui:endContainer()
    end
    for i = first, last do
        local row = avail[i]
        local kind = fitKind(row.fitting)
        local good = selected and fits(row.fitting, selected)
        local _, click = StationFrame.row(58, false, 16, 12)
        StationFrame.letter(KIND_LETTER[kind], KIND_COLOR[kind], 32)
        StationFrame.twoLine(leftW - 32 - 32 - 60 - 24,
            clip(row.fitting.displayName, 26),
            kind == "module" and string.format("class %s  ·  %s", row.fitting.moduleClass or "S",
                clip(row.fitting:describeEffects(), 26))
                or string.format("%s mount", tostring(row.fitting.sizeClass or "any"):upper()),
            good and C.TEXT or C.SUB)
        cell(60, "x" .. grouped(row.units), F.MONO, 14, C.SUB, RIGHT)
        StationFrame.endRow()
        if click then
            -- Into the selected slot if it takes it, else the first free one that does
            local target = good and selected or nil
            if not target then
                for _, s in ipairs(slots) do
                    if not s.fitted and fits(row.fitting, s) then target = s break end
                end
            end
            if target then fitInto(row.fitting, target)
            else notify(string.format("No %s slot here takes %s", kind == "module" and "module" or "mount",
                row.fitting.displayName), false) end
        end
    end
    StationFrame.endList()
    StationFrame.more(#avail, last, 16)
    rule()
    Gui:beginStackContainer()
    Gui:setAlignment(AlignHorizontal.Stretch, AlignVertical.Bottom)
    Gui:setPadding(px(16), px(12))
    StationFrame.para(leftW - 32, "Click a part to fit it into the selected slot, or the first free slot that takes it.",
        13, C.DIM)
    Gui:endContainer()
    StationFrame.endPanel()

    -- The ship and its slots
    Gui:beginVerticalContainer()
    Gui:setFixedSize(px(midW), px(H))
    Gui:setSpacing(px(16))
    StationFrame.panel(midW, 96)
    Gui:beginStackContainer()
    Gui:setAlignment(AlignHorizontal.Stretch, AlignVertical.Stretch)
    Gui:setPadding(px(24), px(18))
    Gui:beginVerticalContainer()
    Gui:setAlignment(AlignHorizontal.Left, AlignVertical.Center)
    txt(flying and flying.name or "Your ship", F.HEAD, 28, C.TEXT)
    txt(hull and Hulls.describe(hull) or "", F.BODY, 14, C.DIM)
    Gui:endContainer()
    Gui:beginHorizontalContainer()
    Gui:setAlignment(AlignHorizontal.Right, AlignVertical.Center)
    Gui:setSpacing(px(16))
    txt(string.format("FIT: %s", PlayerFleet.describe(flying)), F.MONO, 13, C.CYAN)
    if button("STRIP ALL", { height = 38, size = 13, enabled = PlayerFleet.fittingCount(flying) > 0 }) then
        g:stripShip(flying)
    end
    Gui:endContainer()
    Gui:endContainer()
    StationFrame.endPanel()

    -- Groups: mounts by size, then modules
    local groups, byKey = {}, {}
    for _, s in ipairs(slots) do
        local gk = s.kind == "mount" and ("mount:" .. tostring(s.size)) or "module"
        if not byKey[gk] then
            byKey[gk] = {
                key = gk,
                label = s.kind == "mount" and string.format("%s MOUNTS  ·  GUNS & TOOLS", tostring(s.size or "any"):upper())
                    or string.format("MODULE SLOTS  ·  CLASS %s HULL", loadout.hullClass or "?"),
                color = s.kind == "mount" and C.AMBER or C.CYAN,
                order = s.kind == "mount" and (SIZE_ORDER[s.size] or 5) or 9,
                slots = {},
            }
            groups[#groups + 1] = byKey[gk]
        end
        table.insert(byKey[gk].slots, s)
    end
    table.sort(groups, function(a, b) return a.order < b.order end)
    local colW = math.floor((midW - 16) / 2)
    local columns = { {}, {} }
    local heights = { 0, 0 }
    for _, grp in ipairs(groups) do
        local hgt = 50 + #grp.slots * 60
        local c = heights[1] <= heights[2] and 1 or 2
        table.insert(columns[c], grp)
        heights[c] = heights[c] + hgt + 16
    end
    Gui:beginHorizontalContainer()
    Gui:setSpacing(px(16))
    Gui:setChildrenAlignment(AlignHorizontal.Left, AlignVertical.Top)
    for c = 1, 2 do
        Gui:beginVerticalContainer()
        Gui:setFixedWidth(px(colW))
        Gui:setSpacing(px(16))
        for _, grp in ipairs(columns[c]) do
            local used = 0
            for _, s in ipairs(grp.slots) do if s.fitted then used = used + 1 end end
            StationFrame.panel(colW, nil, { pad = 16, padY = 14, spacing = 8 })
            Gui:beginStackContainer()
            Gui:setFixedWidth(px(colW - 32))
            txt(grp.label, F.HEAD, 15, grp.color)
            Gui:setAlignment(AlignHorizontal.Left, AlignVertical.Center)
            txt(string.format("%d / %d", used, #grp.slots), F.MONO, 12, C.DIM)
            Gui:setAlignment(AlignHorizontal.Right, AlignVertical.Center)
            Gui:endContainer()
            for _, s in ipairs(grp.slots) do
                local on = s.id == st.slot
                Gui:beginStackContainer()
                Gui:setFixedSize(px(colW - 32), px(52))
                local hover = Gui:isMouseOver(FocusType.Mouse)
                Gui:setBackgroundColor(on and C.SELECT or (hover and C.HOVER or C.BG))
                Gui:setBorderWidth(1)
                Gui:setBorderColor(on and grp.color or (s.fitted and C.EDGE or C.DASH))
                if s.fitted then
                    Gui:beginStackContainer()
                    Gui:setAlignment(AlignHorizontal.Left, AlignVertical.Stretch)
                    Gui:setFixedWidth(px(3))
                    Gui:setBackgroundColor(grp.color)
                    Gui:endContainer()
                end
                Gui:beginVerticalContainer()
                Gui:setAlignment(AlignHorizontal.Left, AlignVertical.Center)
                Gui:setPadding(px(12), 0)
                txt(s.fitted and clip(s.fitted.displayName, 34) or (s.kind == "mount" and "Empty mount" or "Empty module slot"),
                    F.BODY_SEMI, 14, s.fitted and C.TEXT or C.DIM)
                txt(s.kind == "mount" and string.format("%s  ·  %s", ShipFittingSystem.formatMountName(s.mountId),
                        tostring(s.size or "any"):upper())
                    or (s.fitted and clip(s.fitted:describeEffects(), 44) or string.format("Slot %d", s.slot)),
                    F.MONO, 12, C.DIM)
                Gui:endContainer()
                Gui:endContainer()
                if hover and Input:mouse():isPressed(MouseControl.Left) then st.slot = s.id end
            end
            StationFrame.endPanel()
        end
        Gui:endContainer()
    end
    Gui:endContainer()
    Gui:endContainer()

    -- What the fit comes to, and the selected slot
    Gui:beginVerticalContainer()
    Gui:setFixedSize(px(rightW), px(H))
    Gui:setSpacing(px(16))
    local mountsUsed, mountsAll, modsUsed, modsAll = 0, 0, 0, 0
    for _, s in ipairs(slots) do
        if s.kind == "mount" then
            mountsAll = mountsAll + 1
            if s.fitted then mountsUsed = mountsUsed + 1 end
        else
            modsAll = modsAll + 1
            if s.fitted then modsUsed = modsUsed + 1 end
        end
    end
    local used, capacity = PlayerCargo:getLoad()
    StationFrame.panel(rightW, nil, { pad = 20, padY = 18, spacing = 12 })
    txt("RESOURCES", F.HEAD, 16, C.TEXT)
    for _, r in ipairs({
        { "MOUNTS", mountsUsed, mountsAll, "" },
        { "MODULE SLOTS", modsUsed, modsAll, "" },
        { "CARGO HOLD", used, capacity, " t" },
    }) do
        Gui:beginVerticalContainer()
        Gui:setSpacing(px(6))
        Gui:beginStackContainer()
        Gui:setFixedWidth(px(rightW - 40))
        txt(r[1], F.BODY_SEMI, 13, C.DIM)
        Gui:setAlignment(AlignHorizontal.Left, AlignVertical.Center)
        txt(string.format("%s / %s%s", grouped(r[2]), grouped(r[3]), r[4]), F.MONO, 13, C.TEXT)
        Gui:setAlignment(AlignHorizontal.Right, AlignVertical.Center)
        Gui:endContainer()
        local frac = r[3] > 0 and r[2] / r[3] or 0
        StationFrame.bar(rightW - 40, 8, frac, frac > 0.85 and C.AMBER or C.CYAN)
        Gui:endContainer()
    end
    StationFrame.endPanel()

    local stats = loadout.stats or {}
    StationFrame.panel(rightW, nil)
    for _, grp in ipairs({
        { "DEFENCE", { { grouped(stats.maxShield or 0), "Shield" }, { grouped(stats.armor or 0), "Armour" },
            { grouped(stats.maxHealth or 0), "Hull" } } },
        { "FLIGHT", { { string.format("x%.2f", stats.thrust or 1), "Thrust" }, { string.format("x%.2f", stats.turn or 1), "Turn" },
            { string.format("+%s t", grouped(stats.cargoMass or 0)), "Hold" } } },
    }) do
        Gui:beginVerticalContainer()
        Gui:setAlignment(AlignHorizontal.Stretch, AlignVertical.Top)
        Gui:setPadding(px(20), px(14))
        Gui:setSpacing(px(8))
        txt(grp[1], F.BODY_SEMI, 12, C.DIM)
        Gui:beginHorizontalContainer()
        for _, v in ipairs(grp[2]) do
            Gui:beginVerticalContainer()
            Gui:setFixedWidth(px(math.floor((rightW - 40) / 3)))
            txt(v[1], F.MONO_MED, 16, C.TEXT)
            txt(v[2], F.BODY, 12, C.DIM)
            Gui:endContainer()
        end
        Gui:endContainer()
        Gui:endContainer()
        rule()
    end
    StationFrame.endPanel()

    -- The selected slot
    StationFrame.panel(rightW, nil, { pad = 20, padY = 18, spacing = 10, accent = true })
    if selected then
        local f = selected.fitted
        txt(string.format("SELECTED SLOT  ·  %s", selected.kind == "mount"
            and (ShipFittingSystem.formatMountName(selected.mountId):upper()) or "MODULE"), F.BODY_SEMI, 12, C.AMBER)
        txt(f and clip(f.displayName, 28) or "Empty slot", F.HEAD, 22, C.TEXT)
        txt(f and (f.slot == "weapon" and string.format("%s mount%s", tostring(f.sizeClass or "any"):upper(),
                f.tool and "  ·  tool" or "") or string.format("class %s  ·  %s", f.moduleClass or "S", f:describeEffects()))
            or (selected.kind == "mount" and string.format("Takes a %s gun or tool",
                tostring(selected.size or "any"):upper()) or "Takes a module"), F.MONO, 13, C.SUB)
        StationFrame.para(rightW - 40, f and (f.description or "") or
            "Pick a part from the hangar on the left to fit it here.", 14, C.SUB)
        Gui:beginHorizontalContainer()
        Gui:setSpacing(px(8))
        if f then
            if button("UNFIT", { width = (rightW - 48) / 2, height = 44, size = 14 }) then unfit(selected) end
        end
        if button("BUY PARTS", { kind = "primary", width = (rightW - 48) / 2, height = 44, size = 14 }) then
            if StationTabs.goTo then StationTabs.goTo("market") end
        end
        Gui:endContainer()
    else
        txt("This hull has no slots.", F.BODY, 14, C.DIM)
    end
    StationFrame.endPanel()
    Gui:endContainer()
end

------------------------------------------------------------------------------
-- BOUNTY BOARD
--
-- Left: the open bounties (difficulty, target, last seen, reward), then
-- your contracts beside the requisitions (Mk II fittings for
-- commendations). Right: the one picked, its bundle and the way to take it.
-- Along the top: your vouchers to cash, commendations and notoriety.

local function tierColor(index)
    local c = BountyBoard.tierColor(index)
    return Color(c[1], c[2], c[3], 1)
end

function StationTabs.bounties(station, W, H)
    local st = state.bounty
    local g = game()
    BountyBoard:refresh(g)
    local offers = BountyBoard.offers
    local contracts = BountyBoard.contracts
    local maxC = Config.game.bounties.maxContracts
    local detailW = 460
    local leftW = W - detailW - 24
    st.index = math.max(1, math.min(st.index or 1, math.max(1, #offers)))
    local key = stationKey()
    local hangar = key and PlayerFactories:hangar(key)

    local bottomH = math.max(250, math.floor(H * 0.42))
    local tableH = H - bottomH - 16

    Gui:beginVerticalContainer()
    Gui:setFixedSize(px(leftW), px(H))
    Gui:setSpacing(px(16))

    -- The open bounties
    local count, owed, owedComm = BountyBoard:voucherTotal()
    StationFrame.panel(leftW, tableH)
    StationFrame.titleBar("OPEN BOUNTIES", string.format("%d posted  ·  in this system", #offers), function()
        txt(string.format("VOUCHERS %d (%s)", count, grouped(owed) .. " CR"), F.MONO, 13,
            count > 0 and C.AMBER or C.DIM)
        txt(string.format("COMMENDATIONS %d", BountyBoard.commendations), F.MONO, 13, C.CYAN)
        txt(string.format("NOTORIETY %d", BountyBoard.notoriety), F.MONO, 13, C.SUB)
    end)
    local nameW = leftW - 40 - 150 - 300 - 140 - 48
    StationFrame.columns({ { 150, "DIFFICULTY" }, { nameW, "TARGET" }, { 300, "LAST SEEN" },
        { 140, "REWARD", RIGHT } })
    local visible = math.max(1, math.floor((tableH - 62 - 36 - 20) / 58))
    local first, last = StationFrame.list("bounties", #offers, visible, 58)
    if #offers == 0 then
        Gui:beginStackContainer()
        Gui:setPadding(px(20), px(14))
        txt("Nothing posted just now.", F.BODY, 14, C.DIM)
        Gui:endContainer()
    end
    for i = first, last do
        local o = offers[i]
        local tc = tierColor(o.tier)
        local _, click = StationFrame.row(58, st.index == i)
        Gui:beginHorizontalContainer()
        Gui:setFixedWidth(px(150))
        Gui:setChildrenAlignment(AlignHorizontal.Left, AlignVertical.Center)
        Gui:setSpacing(px(8))
        Gui:beginStackContainer()
        Gui:setFixedSize(px(8), px(8))
        Gui:setBackgroundColor(tc)
        Gui:endContainer()
        txt(o.tierName:upper(), F.HEAD, 16, tc)
        Gui:endContainer()
        StationFrame.twoLine(nameW, "'" .. clip(o.callsign, 22) .. "'", o.nemesis and "NEMESIS  ·  it knows you" or o.kind,
            C.TEXT, F.HEAD_SEMI)
        cell(300, clip(o.area or "-", 38), F.BODY, 14, C.SUB)
        cell(140, grouped(o.reward), F.MONO, 15, C.AMBER, RIGHT)
        StationFrame.endRow()
        if click then st.index = i end
    end
    StationFrame.endList()
    StationFrame.more(#offers, last)
    StationFrame.endPanel()

    -- Contracts and requisitions, side by side
    local halfW = math.floor((leftW - 16) / 2)
    Gui:beginHorizontalContainer()
    Gui:setSpacing(px(16))
    StationFrame.panel(halfW, bottomH)
    StationFrame.titleBar("MY CONTRACTS", string.format("%d of %d", #contracts, maxC), nil, 17)
    Gui:beginVerticalContainer()
    Gui:setPadding(px(16), px(12))
    Gui:setSpacing(px(8))
    if #contracts == 0 then
        StationFrame.para(halfW - 32, "None. Take one from the board: its target is tracked in gold on the HUD and the maps. "
            .. "A kill gives a voucher; cash it at any station that is not a pirate's.", 13, C.DIM)
    end
    for _, c in ipairs(contracts) do
        local tc = tierColor(c.tier)
        Gui:beginStackContainer()
        Gui:setFixedSize(px(halfW - 32), px(52))
        Gui:setBackgroundColor(C.BG)
        Gui:setBorderWidth(1)
        Gui:setBorderColor(C.RULE)
        Gui:setPadding(px(12), 0)
        Gui:beginVerticalContainer()
        Gui:setAlignment(AlignHorizontal.Left, AlignVertical.Center)
        txt(string.format("%s '%s'", c.tierName or "?", clip(c.callsign, 20)), F.HEAD_SEMI, 15, tc)
        local where
        if c.revenge then
            where = "Hunting you"
        elseif c.record and c.record.fleeing then
            where = "Running for a gate!"
        elseif c.systemId and c.systemId ~= g.currentSystemId then
            local j = BountyBoard.jumpsBetween(g.galaxy, g.currentSystemId, c.systemId)
            where = string.format("In %s, %s", c.systemName or "?", j and (j .. (j == 1 and " jump" or " jumps")) or "?")
        else
            where = "Here: on your HUD"
        end
        if c.expiresAt then
            local left = math.max(0, c.expiresAt - (g.simTime or 0))
            where = where .. string.format("  ·  %d:%02d left", math.floor(left / 60), math.floor(left % 60))
        end
        txt(where, F.BODY, 12, c.record and c.record.fleeing and C.AMBER or C.DIM)
        Gui:endContainer()
        if not c.revenge then
            Gui:beginStackContainer()
            Gui:setAlignment(AlignHorizontal.Right, AlignVertical.Center)
            if button("ABANDON", { height = 30, size = 11, pad = 8 }) then BountyBoard:abandon(c) end
            Gui:endContainer()
        end
        Gui:endContainer()
    end
    Gui:endContainer()
    StationFrame.endPanel()

    -- Requisitions: Mk II fittings for commendations, into the hangar here
    local pool = BountyBoard.prizePool()
    StationFrame.panel(halfW, bottomH)
    StationFrame.titleBar("REQUISITIONS", string.format("%d commendations", BountyBoard.commendations), nil, 17)
    local reqVisible = math.max(1, math.floor((bottomH - 62 - 10) / 44))
    local rf, rl = StationFrame.list("requisitions", #pool, reqVisible, 44)
    for i = rf, rl do
        local f = pool[i]
        local price = BountyBoard.requisitionPrice(f)
        local can = BountyBoard.commendations >= price and hangar ~= nil
        local _, click = StationFrame.row(44, false, 16, 10)
        StationFrame.twoLine(halfW - 32 - 100 - 10, clip(f.displayName, 30),
            f.slot == "weapon" and (f.tool and "tool" or (tostring(f.sizeClass or ""):upper() .. " gun")) or "module")
        Gui:beginStackContainer()
        Gui:setFixedWidth(px(100))
        txt(string.format("%d CMD", price), F.MONO, 13, can and C.CYAN or C.DIM)
        Gui:setAlignment(AlignHorizontal.Right, AlignVertical.Center)
        Gui:endContainer()
        StationFrame.endRow()
        if click then
            local ok, why = BountyBoard:requisition(f, hangar)
            notify(ok and string.format("%s requisitioned: in your hangar here.", f.displayName)
                or ("Cannot requisition it: " .. (why or "no")), ok)
        end
    end
    StationFrame.endList()
    StationFrame.more(#pool, rl, 16)
    StationFrame.endPanel()
    Gui:endContainer()
    Gui:endContainer()

    -- The one picked
    local o = offers[st.index]
    StationFrame.panel(detailW, H, { pad = 24, padY = 22, spacing = 14 })
    if not o then
        txt("Nothing selected.", F.BODY, 15, C.DIM)
        StationFrame.endPanel()
        return
    end
    local t = BountyBoard.tier(o.tier)
    local tc = tierColor(o.tier)
    txt(string.format("%s  ·  %s", t.name:upper(), o.nemesis and "NEMESIS" or o.kind:upper()), F.HEAD, 16, tc)
    txt("'" .. o.callsign .. "'", F.HEAD, 32, C.TEXT)
    if o.nemesis then
        txt(string.format("Escaped you %d time(s), beaten you %d", o.nemesis.escapes or 0, o.nemesis.wins or 0),
            F.BODY_SEMI, 14, C.AMBER)
    end
    rule()
    local function pair(label, value, color)
        Gui:beginStackContainer()
        Gui:setFixedWidth(px(detailW - 48))
        txt(label, F.BODY_SEMI, 12, C.DIM)
        Gui:setAlignment(AlignHorizontal.Left, AlignVertical.Center)
        txt(value, F.BODY_SEMI, 14, color or C.TEXT)
        Gui:setAlignment(AlignHorizontal.Right, AlignVertical.Center)
        Gui:endContainer()
    end
    pair("LURKING", o.area or "-")
    local cfgB = Config.game.bounties
    local limit = cfgB.time.base + cfgB.time.perTier * o.tier
    pair("TIME", string.format("%d min to find it; it stays within %d jumps of here", math.floor(limit / 60), cfgB.range))
    pair("SHIP", string.format("%s, %d%% hull, %d%% shields", t.role == "pirateScout" and "Light raider" or "Gunship",
        math.floor((t.health or 1) * 100), math.floor((t.shield or 1) * 100)))
    pair("ESCORTS", (t.escorts or 0) == 0 and "none" or tostring(t.escorts))
    pair("WHEN BEATEN", (t.flee or 0) > 0 and string.format("runs below %d%% hull", math.floor(t.flee * 100)) or "fights to the end")
    rule()
    txt("THE BUNDLE  ·  paid when you cash the voucher", F.BODY_SEMI, 12, C.DIM)
    Gui:beginVerticalContainer()
    Gui:setSpacing(px(6))
    pair("Credits", grouped(t.credits) .. " CR", C.AMBER)
    pair("Security standing", string.format("+%.2f", t.standing), C.GREEN)
    pair("Commendations", string.format("+%d", t.commendations), C.CYAN)
    local prize = t.prize or 0
    pair("Prize in its wreck", prize >= 1 and string.format("a Mk II fitting%s", prize > 1 and string.format(", %d%% a second", math.floor((prize - 1) * 100)) or "")
        or string.format("%d%% chance of a Mk II fitting", math.floor(prize * 100)), C.TEXT)
    Gui:endContainer()
    rule()
    StationFrame.para(detailW - 48, "Its voucher is lost if your ship is. Hurt, it may run through a gate: follow it, "
        .. "you get more time. Out of range, or if it kills you, it comes back a tier harder. Let it go and the contract "
        .. "just lapses. Make enough of a name and the pirates send hunters after you.", 13, C.DIM)

    local hasWeapons = g.playerBattery ~= nil
    local ship = g.playerShip
    local loadout = ship and ship:isValid() and ship:get(require("Modules.Constructs.Components").Loadout)
    if loadout then
        hasWeapons = false
        for _, def in ipairs(loadout:listAll()) do
            if def.slot == "weapon" and def.weaponId and not def.tool then
                hasWeapons = true
                break
            end
        end
    end
    if not hasWeapons then
        Gui:beginHorizontalContainer()
        Gui:setPadding(px(12), px(10))
        Gui:setBackgroundColor(Color(C.AMBER.r, C.AMBER.g, C.AMBER.b, 0.10))
        Gui:setBorderWidth(1)
        Gui:setBorderColor(C.AMBER)
        StationFrame.para(detailW - 76, "Your ship has no guns fitted. Fit some before you engage.", 13, C.AMBER)
        Gui:endContainer()
    end

    if button("ACCEPT CONTRACT", { kind = "primary", width = detailW - 48, height = 52, size = 17,
            enabled = #contracts < maxC }) then
        local ok, why = BountyBoard:accept(o, g)
        g:notify(ok and string.format("Contract taken: %s '%s' -- tracked in gold on the HUD and the maps.",
            t.name, o.callsign) or ("Cannot take it: " .. (why or "no")),
            ok and { 1.0, 0.85, 0.35 } or { 1.0, 0.4, 0.3 })
    end
    StationFrame.endPanel()
end

------------------------------------------------------------------------------
-- Contracts: what this station asks for (couriers, procurement, mining,
-- escorts) above, your contracts below with the way to hand them in; the
-- one picked on the right.

local function kindColor(kind)
    local c = ContractBoard.kindColor(kind)
    return Color(c[1], c[2], c[3], 1)
end

local function clock(seconds)
    seconds = math.max(0, seconds)
    return string.format("%d:%02d", math.floor(seconds / 60), math.floor(seconds % 60))
end

--- Where a contract is handed in, for the lists.
local function contractWhere(g, k)
    if k.kind == "escort" then
        local r = k.record
        local c = r and r.convoy
        if c and c.ambushed then return "Under attack!", C.AMBER end
        if c and c.hold then return "Waiting for you to escort it", C.SUB end
        return "Under way to " .. ((k.escortTo and k.escortTo.label) or "?"), C.SUB
    end
    if ContractBoard.isMark(k.kind) then
        local r = k.record
        return (r and not r.dead and not r.removed) and "The mark is on your HUD" or "The mark is gone", C.SUB
    end
    local key, label, system = ContractBoard.handInAt(k)
    if key == stationKey() then return "Hand in here", C.GREEN end
    if system ~= g.currentSystemId then
        local j = BountyBoard.jumpsBetween(g.galaxy, g.currentSystemId, system)
        local s = g.galaxy and g.galaxy.systems[system]
        return string.format("At %s in %s, %s", label or "?", s and s.name or "?",
            j and (j .. (j == 1 and " jump" or " jumps")) or "?"), C.SUB
    end
    return "At " .. (label or "?") .. " (on your HUD)", C.SUB
end

function StationTabs.contracts(station, W, H)
    local st = state.contracts
    local g = game()
    local dock = g.docked
    local offers = ContractBoard:board(g, dock)
    local contracts = ContractBoard.contracts
    local maxC = Config.game.contracts.maxActive
    local detailW = 460
    local leftW = W - detailW - 24
    st.index = math.max(1, math.min(st.index or 1, math.max(1, #offers)))

    local bottomH = math.max(250, math.floor(H * 0.42))
    local tableH = H - bottomH - 16

    Gui:beginVerticalContainer()
    Gui:setFixedSize(px(leftW), px(H))
    Gui:setSpacing(px(16))

    -- What the station asks for
    local drawnAt = ContractBoard.boards[dock and dock.key or ""] and ContractBoard.boards[dock.key].drawnAt or 0
    StationFrame.panel(leftW, tableH)
    StationFrame.titleBar("STATION REQUESTS", string.format("%d posted  ·  new ones in %s", #offers,
        clock(Config.game.contracts.refresh - ((g.simTime or 0) - drawnAt))), function()
        txt(string.format("DONE %d", ContractBoard.completed), F.MONO, 13, C.SUB)
    end)
    local titleW = leftW - 40 - 150 - 110 - 140 - 48
    StationFrame.columns({ { 150, "KIND" }, { titleW, "REQUEST" }, { 110, "TIME", RIGHT }, { 140, "REWARD", RIGHT } })
    local visible = math.max(1, math.floor((tableH - 62 - 36 - 20) / 58))
    local first, last = StationFrame.list("contracts", #offers, visible, 58)
    if #offers == 0 then
        Gui:beginStackContainer()
        Gui:setPadding(px(20), px(14))
        txt("Nothing asked for just now.", F.BODY, 14, C.DIM)
        Gui:endContainer()
    end
    for i = first, last do
        local o = offers[i]
        local kc = kindColor(o.kind)
        local _, click = StationFrame.row(58, st.index == i)
        Gui:beginHorizontalContainer()
        Gui:setFixedWidth(px(150))
        Gui:setChildrenAlignment(AlignHorizontal.Left, AlignVertical.Center)
        Gui:setSpacing(px(8))
        Gui:beginStackContainer()
        Gui:setFixedSize(px(8), px(8))
        Gui:setBackgroundColor(kc)
        Gui:endContainer()
        txt(ContractBoard.KIND_NAMES[o.kind]:upper(), F.HEAD, 15, kc)
        Gui:endContainer()
        local sub = ContractBoard.carries(o.kind) and string.format("deposit %s CR", grouped(o.collateral))
            or (ContractBoard.isMark(o.kind) and (o.kind == "hit" and "a security captain: a serious crime" or "a trader: a crime"))
            or (o.kind == "escort" and string.format("%d ambush%s expected", o.ambushes, o.ambushes == 1 and "" or "es"))
            or (o.rare and "rare here: premium pay" or "for this station")
        StationFrame.twoLine(titleW, clip(o.title, 52), sub, C.TEXT, F.HEAD_SEMI)
        cell(110, clock(o.duration), F.MONO, 14, C.SUB, RIGHT)
        cell(140, grouped(o.reward), F.MONO, 15, C.AMBER, RIGHT)
        StationFrame.endRow()
        if click then st.index = i end
    end
    StationFrame.endList()
    StationFrame.more(#offers, last)
    StationFrame.endPanel()

    -- Your contracts
    StationFrame.panel(leftW, bottomH)
    StationFrame.titleBar("MY CONTRACTS", string.format("%d of %d", #contracts, maxC), nil, 17)
    local rowH = 56
    local myVisible = math.max(1, math.floor((bottomH - 62 - 10) / (rowH + 8)))
    local mf, ml = StationFrame.list("mycontracts", #contracts, myVisible, rowH + 8)
    if #contracts == 0 then
        Gui:beginStackContainer()
        Gui:setPadding(px(16), px(12))
        StationFrame.para(leftW - 32, "None. Take one from the requests above. Where to hand it in shows on the HUD "
            .. "and in this list; goods count from your hold and your hangar at that station.", 13, C.DIM)
        Gui:endContainer()
    end
    for i = mf, ml do
        local k = contracts[i]
        if k then
            local kc = kindColor(k.kind)
            local can, why = false, nil
            if k.kind ~= "escort" then can, why = ContractBoard:canDeliver(g, dock, k) end
            Gui:beginHorizontalContainer()
            Gui:setFixedSize(px(leftW - 32), px(rowH))
            Gui:setBackgroundColor(C.BG)
            Gui:setBorderWidth(1)
            Gui:setBorderColor(C.RULE)
            Gui:setPadding(px(12), 0)
            Gui:setChildrenAlignment(AlignHorizontal.Left, AlignVertical.Center)
            Gui:setSpacing(px(12))
            Gui:beginVerticalContainer()
            Gui:setFixedWidth(px(leftW - 32 - 24 - 150 - 140 - 24))
            txt(clip(k.title or "?", 64), F.HEAD_SEMI, 14, kc)
            local where, wc = contractWhere(g, k)
            if why and why:find("on hand") then where = where .. "  ·  " .. why end
            if k.expiresAt then where = where .. "  ·  " .. clock(k.expiresAt - (g.simTime or 0)) .. " left" end
            txt(where, F.BODY, 12, wc)
            Gui:endContainer()
            cell(150, grouped(k.reward) .. " CR", F.MONO, 14, C.AMBER, RIGHT)
            Gui:beginStackContainer()
            Gui:setFixedWidth(px(140))
            Gui:setAlignment(AlignHorizontal.Right, AlignVertical.Center)
            if k.kind ~= "escort" then
                if button(can and "HAND IN" or "ABANDON", { height = 30, size = 11, pad = 8,
                        kind = can and "primary" or nil }) then
                    if can then
                        local ok, err = ContractBoard:deliver(g, dock, k)
                        g:notify(ok and string.format("Contract done: +%s%s.", PlayerWallet.format(k.reward),
                            (k.collateral or 0) > 0 and string.format(" (deposit of %s back)", PlayerWallet.format(k.collateral)) or "")
                            or ("Cannot hand it in: " .. (err or "no")), ok and { 0.45, 0.95, 0.6 } or { 1.0, 0.4, 0.3 })
                    else
                        k.expiresAt = g.simTime or 0 -- lapses (a courier's deposit with it) on the next step
                        g:notify("Contract abandoned" .. ((k.collateral or 0) > 0 and ": the deposit is forfeit." or "."),
                            { 1.0, 0.6, 0.35 })
                    end
                end
            end
            Gui:endContainer()
            Gui:endContainer()
        end
    end
    StationFrame.endList()
    StationFrame.more(#contracts, ml, 16)
    StationFrame.endPanel()
    Gui:endContainer()

    -- The one picked
    local o = offers[st.index]
    StationFrame.panel(detailW, H, { pad = 24, padY = 22, spacing = 14 })
    if not o then
        txt("Nothing selected.", F.BODY, 15, C.DIM)
        StationFrame.endPanel()
        return
    end
    local kc = kindColor(o.kind)
    txt(ContractBoard.KIND_NAMES[o.kind]:upper() .. " CONTRACT", F.HEAD, 16, kc)
    StationFrame.para(detailW - 48, o.title, 22, C.TEXT)
    rule()
    local function pair(label, value, color)
        Gui:beginStackContainer()
        Gui:setFixedWidth(px(detailW - 48))
        txt(label, F.BODY_SEMI, 12, C.DIM)
        Gui:setAlignment(AlignHorizontal.Left, AlignVertical.Center)
        txt(value, F.BODY_SEMI, 14, color or C.TEXT)
        Gui:setAlignment(AlignHorizontal.Right, AlignVertical.Center)
        Gui:endContainer()
    end
    local item = o.itemId and Items:getDefinition(o.itemId)
    pair("FROM", o.issuerLabel or "-")
    pair("TIME", clock(o.duration))
    local note
    if ContractBoard.isMark(o.kind) then
        pair("MARK", o.markName or "?")
        pair("ESCORTS", tostring(o.escorts or 0), C.AMBER)
        note = "The mark is out there in this system when you accept: on your HUD. Destroy it before the time runs "
            .. "out; paid on the kill. It is a crime, and the law will know. Leave the system and the job is off."
    elseif ContractBoard.carries(o.kind) then
        local tonnes = o.units * (item and item.mass or 5)
        pair("TO", string.format("%s%s", o.destLabel or "?", o.jumps > 0 and string.format(", %d jump%s", o.jumps,
            o.jumps == 1 and "" or "s") or ", this system"))
        pair("CARGO", o.kind == "smuggle" and string.format("%d %s, %d t", o.units, item and item.displayName or "?", tonnes)
            or string.format("%d packages, %d t", o.units, tonnes))
        pair("DEPOSIT", grouped(o.collateral) .. " CR", C.AMBER)
        local free = PlayerCargo:get():getFreeMass()
        pair("ROOM IN YOUR HOLD", string.format("%d t", math.floor(free)), free >= tonnes and C.GREEN or C.RED)
        note = o.kind == "smuggle"
            and ("Contraband, in your hold now. A contact at the station named takes it. Keep clear of security: a "
                .. "scan confiscates it, and the deposit with it. Cloaking stops a scan.")
            or ("The cargo goes in your hold now. Hand it in at the station named, before the time is up, for the "
                .. "reward and your deposit back. Late, or with the ship lost, the deposit is forfeit.")
    elseif o.kind == "procure" or o.kind == "mining" then
        local have = PlayerCargo:get():count(o.itemId)
        local hangar = dock and dock.key and PlayerFactories:hangar(dock.key)
        have = have + (hangar and hangar:count(o.itemId) or 0)
        pair("WANTED", string.format("%d %s", o.units, item and item.displayName or "?"))
        pair("YOU HAVE HERE", tostring(have), have >= o.units and C.GREEN or C.SUB)
        if item and item.startEquilibriumPrice then
            pair("MARKET VALUE", grouped(o.units * item.startEquilibriumPrice) .. " CR")
        end
        note = o.kind == "mining" and (o.rare and "No belt in this system holds it: look in the systems around, or buy it there."
            or "Mined in this system's belts. Bring it here, in your hold or your hangar.")
            or "Bought anywhere or made: bring it here, in your hold or your hangar, before the time is up."
    elseif o.kind == "escort" then
        pair("TO", o.escortTo and o.escortTo.label or "?")
        pair("TRADER", "'" .. o.convoy .. "'")
        pair("AMBUSHES", string.format("%d expected", o.ambushes), C.AMBER)
        note = "The trader launches when you accept and keeps pace with you -- at warp speed too -- but waits while you "
            .. "are away. Pirates hold it up until they are beaten off. Paid when it arrives; lost if it is, or if you "
            .. "leave the system."
    end
    rule()
    pair("REWARD", grouped(o.reward) .. " CR", C.AMBER)
    pair("STANDING", string.format("+%.2f with the station's owners", Config.game.contracts.standing), C.GREEN)
    rule()
    StationFrame.para(detailW - 48, note or "", 13, C.DIM)
    local blockReason = nil
    if #contracts >= maxC then
        blockReason = string.format("Contract limit reached (%d / %d active).", #contracts, maxC)
    elseif ContractBoard.carries(o.kind) then
        local tonnes = o.units * (item and item.mass or 5)
        local free = PlayerCargo:get():getFreeMass()
        if not PlayerWallet:has(o.collateral or 0) then
            blockReason = string.format("Need %s CR for the deposit.", grouped(o.collateral or 0))
        elseif free < tonnes then
            blockReason = string.format("Not enough hold space (%d t needed, %d t free).", tonnes, math.floor(free))
        end
    end
    if blockReason then
        Gui:beginHorizontalContainer()
        Gui:setPadding(px(12), px(10))
        Gui:setBackgroundColor(Color(C.RED.r, C.RED.g, C.RED.b, 0.12))
        Gui:setBorderWidth(1)
        Gui:setBorderColor(C.RED)
        StationFrame.para(detailW - 76, blockReason, 13, C.RED)
        Gui:endContainer()
    end
    if button("ACCEPT CONTRACT", { kind = "primary", width = detailW - 48, height = 52, size = 17,
            enabled = blockReason == nil }) then
        local ok, why = ContractBoard:accept(g, dock, o)
        g:notify(ok and ("Contract taken: " .. o.title) or ("Cannot take it: " .. (why or "no")),
            ok and { 0.45, 0.95, 0.6 } or { 1.0, 0.4, 0.3 })
    end
    StationFrame.endPanel()
end

------------------------------------------------------------------------------
-- The fence (a pirate hideout): stolen goods and contraband bought at a
-- cut, contraband sold, and the law paid off.

local function fenceSell(itemId, units, price, hot, key)
    local hold = PlayerCargo:get()
    local hangar = key and PlayerFactories:hangar(key)
    local taken = hold:remove(itemId, units)
    if taken < units and hangar then taken = taken + hangar:remove(itemId, units - taken) end
    if taken <= 0 then return end
    if hot then StolenGoods:consume(itemId, taken) end
    local credits = math.floor(taken * price)
    PlayerWallet:add(credits, "Fence")
    local def = Items:getDefinition(itemId)
    notify(string.format("The fence takes %d %s: +%s, no questions asked.", taken, def and def.displayName or "?",
        PlayerWallet.format(credits)))
end

function StationTabs.fence(station, W, H)
    local g = game()
    local cfgH = Config.game.hideouts
    local key = stationKey()
    local hangar = key and PlayerFactories:hangar(key)
    local hold = PlayerCargo:get()
    local now = g.simTime or 0
    local leftW = math.floor(W * 0.56)
    local rightW = W - leftW - 24

    -- What the fence will take: hot goods and contraband, from the hold and
    -- the hangar here
    local rows, seen = {}, {}
    for _, src in ipairs({ hold, hangar }) do
        for _, r in ipairs(src and src:list() or {}) do
            local id = r.item.id
            if not seen[id] then
                seen[id] = true
                local have = hold:count(id) + (hangar and hangar:count(id) or 0)
                local contraband = StolenGoods.isContraband(id)
                local units = contraband and have or math.min(have, StolenGoods:hot(id, now))
                if units > 0 then
                    local base = r.item.startEquilibriumPrice or Config.game.trade.defaultPrice
                    rows[#rows + 1] = { item = r.item, units = units, contraband = contraband,
                        price = math.max(1, math.floor(base * (contraband and cfgH.contrabandSell or cfgH.fenceRate))) }
                end
            end
        end
    end
    table.sort(rows, function(a, b) return a.item.id < b.item.id end)

    StationFrame.panel(leftW, H)
    StationFrame.titleBar("THE FENCE", string.format("stolen goods at %d%%  ·  contraband at %d%%",
        math.floor(cfgH.fenceRate * 100), math.floor(cfgH.contrabandSell * 100)))
    local nameW = leftW - 40 - 90 - 110 - 130 - 130 - 40
    StationFrame.columns({ { nameW, "GOODS" }, { 90, "UNITS", RIGHT }, { 110, "EACH", RIGHT }, { 130, "TOTAL", RIGHT },
        { 130, "" } })
    local visible = math.max(1, math.floor((H - 62 - 36 - 20) / 52))
    local first, last = StationFrame.list("fence", #rows, visible, 52)
    if #rows == 0 then
        Gui:beginStackContainer()
        Gui:setPadding(px(20), px(14))
        StationFrame.para(leftW - 40, "Nothing hot and no contraband in your hold or your hangar here. Take a trader's "
            .. "cargo (H: hail it and demand it) or its wreck, and bring it here before it cools.", 14, C.DIM)
        Gui:endContainer()
    end
    for i = first, last do
        local r = rows[i]
        StationFrame.row(52, false)
        StationFrame.twoLine(nameW, clip(r.item.displayName, 28), r.contraband and "contraband" or "hot: stolen",
            r.contraband and C.CYAN or C.AMBER)
        cell(90, grouped(r.units), F.MONO, 14, C.TEXT, RIGHT)
        cell(110, grouped(r.price), F.MONO, 14, C.SUB, RIGHT)
        cell(130, grouped(r.units * r.price), F.MONO, 15, C.AMBER, RIGHT)
        Gui:beginStackContainer()
        Gui:setFixedWidth(px(130))
        Gui:setAlignment(AlignHorizontal.Right, AlignVertical.Center)
        if button("SELL ALL", { height = 30, size = 11, pad = 10, kind = "primary" }) then
            fenceSell(r.item.id, r.units, r.price, not r.contraband, key)
        end
        Gui:endContainer()
        StationFrame.endRow()
    end
    StationFrame.endList()
    StationFrame.more(#rows, last)
    StationFrame.endPanel()

    Gui:beginVerticalContainer()
    Gui:setFixedSize(px(rightW), px(H))
    Gui:setSpacing(px(16))

    -- Contraband for sale: into the hold
    local goods = {}
    for _, def in pairs(Items.byName or {}) do
        if StolenGoods.isContraband(def.id) then goods[#goods + 1] = def end
    end
    table.sort(goods, function(a, b) return a.id < b.id end)
    local buyH = math.max(220, math.floor(H * 0.5))
    StationFrame.panel(rightW, buyH)
    StationFrame.titleBar("CONTRABAND", "into your hold  ·  a scan takes it", nil, 17)
    Gui:beginVerticalContainer()
    Gui:setPadding(px(16), px(10))
    Gui:setSpacing(px(8))
    for _, def in ipairs(goods) do
        local price = math.max(1, math.floor((def.startEquilibriumPrice or 100) * cfgH.contrabandBuy))
        Gui:beginHorizontalContainer()
        Gui:setChildrenAlignment(AlignHorizontal.Left, AlignVertical.Center)
        Gui:setSpacing(px(10))
        StationFrame.twoLine(rightW - 32 - 110 - 150 - 20, clip(def.displayName, 24),
            string.format("%s t a unit  ·  you hold %d", grouped(def.mass or 1), hold:count(def.id)))
        cell(110, grouped(price) .. " CR", F.MONO, 14, C.AMBER, RIGHT)
        for _, n in ipairs({ 1, 5 }) do
            if button("BUY " .. n, { height = 30, size = 11, pad = 8 }) then
                if not PlayerWallet:has(price * n) then
                    notify("Not enough credits.", false)
                elseif hold:getFreeMass() < n * (def.mass or 1) then
                    notify("No room in the hold.", false)
                else
                    PlayerWallet:remove(price * n, "Contraband")
                    hold:add(def.id, n)
                    notify(string.format("Bought %d %s: in your hold.", n, def.displayName))
                end
            end
        end
        Gui:endContainer()
    end
    Gui:endContainer()
    StationFrame.endPanel()

    -- The law, paid off: every system's heat
    local Wanted = require("Modules.NPC.Wanted")
    local heatRows, total = {}, 0
    for systemId in pairs(Wanted.heat) do
        local fine = Wanted:fine(systemId)
        if fine > 0 then
            local s = g.galaxy and g.galaxy.systems[systemId]
            heatRows[#heatRows + 1] = { name = s and s.name or "?", stars = Wanted:stars(systemId), fine = fine }
            total = total + fine
        end
    end
    table.sort(heatRows, function(a, b) return a.fine > b.fine end)
    local bribe = math.floor(total * cfgH.bribeFactor)
    StationFrame.panel(rightW, H - buyH - 16, { pad = 20, padY = 16, spacing = 10 })
    txt("A WORD IN THE RIGHT EAR", F.HEAD, 16, C.TEXT)
    if #heatRows == 0 then
        StationFrame.para(rightW - 40, "The law has nothing on you just now.", 13, C.DIM)
    else
        for i, r in ipairs(heatRows) do
            if i > 4 then break end
            Gui:beginStackContainer()
            Gui:setFixedWidth(px(rightW - 40))
            txt(string.format("%s  %s", r.name, string.rep("*", r.stars)), F.BODY_SEMI, 13, C.RED)
            Gui:setAlignment(AlignHorizontal.Left, AlignVertical.Center)
            txt("fine " .. grouped(r.fine), F.MONO, 13, C.SUB)
            Gui:setAlignment(AlignHorizontal.Right, AlignVertical.Center)
            Gui:endContainer()
        end
        StationFrame.para(rightW - 40, string.format("The pirates know people: for %s they make every record of you "
            .. "go away, everywhere (%.0fx the fines).", grouped(bribe) .. " CR", cfgH.bribeFactor), 13, C.DIM)
        if button(string.format("BRIBE  %s", grouped(bribe) .. " CR"), { kind = "primary", width = rightW - 40,
                height = 44, size = 15, enabled = PlayerWallet:has(bribe) }) then
            if PlayerWallet:remove(bribe, "Bribe") then
                for systemId in pairs(Wanted.heat) do Wanted:clear(systemId) end
                notify("Paid. Somewhere, records vanish: you are wanted nowhere.")
            end
        end
    end
    StationFrame.endPanel()
    Gui:endContainer()
end

------------------------------------------------------------------------------
-- Industry: Direct Ore Reprocessing, Blueprint Library (with Mastery & BPCs),
-- live material checklist with one-click "Buy Missing", and Active Jobs.

local function recipeCategory(recipe)
    if recipe.class == ProductionDefinition.Class.Drydock then return "ships" end
    local out = recipe.outputs and recipe.outputs[1] and recipe.outputs[1].item
    if out and out.group == "Equipment" then return "gear" end
    if out and out.group == "Constructs" then return "ships" end
    return "parts"
end

local function recipeValue(entries, station)
    local total = 0
    for _, e in ipairs(entries or {}) do
        local p = station and StationTradeSystem:basePrice(station, e.item.id)
            or e.item.startEquilibriumPrice or Config.game.trade.defaultPrice
        total = total + p * e.count
    end
    return math.floor(total + 0.5)
end

function StationTabs.industry(station, W, H)
    local g = game()
    local key = stationKey()
    if not key then
        StationTabs.panelled("INDUSTRY", "not docked", nil, W, H)
        return
    end
    local st = state.industry
    local outpost = PlayerStations.isOwnedKey(key)
    local hangar = PlayerFactories:hangar(key)
    local allRecipes = PlayerFactories:offered(station, key)
    local ores = PlayerFactories:reprocessableOres(station, key)
    local yield, taxRate = PlayerFactories:reprocessRates(station, key)

    local gap = 24
    local leftW = math.floor(W * 0.44)
    local rightW = W - leftW - gap

    -- LEFT PANEL: Manufacturing Blueprints OR Ore Reprocessing
    StationFrame.panel(leftW, H)
    StationFrame.titleBar("INDUSTRY",
        outpost and "your outpost · 0% tax"
            or string.format("reprocess %d%% · fee %d%%", math.floor(yield * 100 + 0.5), math.floor(taxRate * 100 + 0.5)),
        function()
            if button("BLUEPRINTS", { height = 28, size = 12, pad = 10,
                    kind = st.mode == "manufacture" and "primary" or nil }) then
                st.mode = "manufacture"
            end
            local oreLabel = #ores > 0 and string.format("REPROCESS (%d)", #ores) or "REPROCESS"
            if button(oreLabel, { height = 28, size = 12, pad = 10,
                    kind = st.mode == "reprocess" and "primary" or nil }) then
                st.mode = "reprocess"
            end
        end)

    if st.mode == "reprocess" then
        -- Direct Ore Reprocessing view
        Gui:beginHorizontalContainer()
        Gui:setAlignment(AlignHorizontal.Stretch, AlignVertical.Top)
        Gui:setPadding(px(20), px(10))
        Gui:setSpacing(px(12))
        Gui:setChildrenAlignment(AlignHorizontal.Left, AlignVertical.Center)
        txt(string.format("Yield: %d%%   ·   Tax: %d%%   ·   Draws from hangar + ship hold",
            math.floor(yield * 100 + 0.5), math.floor(taxRate * 100 + 0.5)), F.BODY, 13, C.SUB)
        Gui:endContainer()
        rule()

        local qtyW, actW = 86, 132
        local oreW = leftW - 40 - 32 - qtyW - actW
        StationFrame.columns({
            { oreW, "ORE & YIELD PREVIEW" },
            { qtyW, "ON HAND", RIGHT },
            { actW, "ACTION", RIGHT },
        })
        local rowH = 56
        local vis = math.max(3, math.floor((H - 180) / (rowH + 1)))
        local first, last = StationFrame.list("indReprocess", #ores, vis, rowH + 1)
        if #ores == 0 then
            Gui:beginHorizontalContainer()
            Gui:setPadding(px(20), px(18))
            txt("No raw ore in hangar or ship hold. Mine asteroid belts to gather ore.", F.BODY, 14, C.DIM)
            Gui:endContainer()
        else
            for i = first, last do
                local row = ores[i]
                local prev = row.preview
                local outParts = {}
                for _, o in ipairs(prev and prev.outputs or {}) do
                    outParts[#outParts + 1] = string.format("%s ×%d", o.item.displayName, o.count)
                end
                local sub = #outParts > 0
                    and ("→ " .. table.concat(outParts, ", ") .. (prev.tax > 0 and string.format("  (fee %s CR)", grouped(prev.tax)) or ""))
                    or string.format("need %d for 1 batch", row.orePerBatch)
                StationFrame.row(rowH)
                StationFrame.twoLine(oreW, row.item.displayName, clip(sub, 44), C.TEXT, F.BODY_SEMI)
                cell(qtyW, tostring(row.total), F.MONO, 14, C.AMBER, RIGHT)
                Gui:beginStackContainer()
                Gui:setFixedWidth(px(actW))
                Gui:setAlignment(AlignHorizontal.Right, AlignVertical.Center)
                local canRep = prev and prev.batches > 0 and (prev.tax == 0 or PlayerWallet:has(prev.tax))
                if button("REPROCESS", { height = 30, size = 11, pad = 10, kind = canRep and "primary" or nil, enabled = canRep }) then
                    local ok, msg = PlayerFactories:reprocess(station, key, row.item.id, row.total)
                    notify(msg, ok)
                end
                Gui:endContainer()
                StationFrame.endRow()
            end
        end
        StationFrame.endList()
        StationFrame.more(#ores, last, 20)
    else
        -- Blueprint filter bar
        Gui:beginHorizontalContainer()
        Gui:setAlignment(AlignHorizontal.Stretch, AlignVertical.Top)
        Gui:setPadding(px(20), px(9))
        Gui:setSpacing(px(8))
        for _, f in ipairs({
            { id = "all", label = "ALL" },
            { id = "owned", label = "OWNED" },
            { id = "parts", label = "PARTS" },
            { id = "gear", label = "GEAR" },
            { id = "ships", label = "SHIPS" },
        }) do
            if button(f.label, { height = 26, size = 11, pad = 10,
                    kind = st.filter == f.id and "primary" or nil }) then
                st.filter = f.id
            end
        end
        Gui:endContainer()
        rule()

        local filtered = {}
        for _, r in ipairs(allRecipes) do
            local owned = outpost or PlayerBlueprints:canBuild(r.id)
            local cat = recipeCategory(r)
            if st.filter == "all"
                or (st.filter == "owned" and owned)
                or st.filter == cat then
                filtered[#filtered + 1] = r
            end
        end

        local statusW, readyW = 112, 74
        local nameW = leftW - 40 - 32 - statusW - readyW
        StationFrame.columns({
            { nameW, "BLUEPRINT" },
            { statusW, "LICENSE", RIGHT },
            { readyW, "RUNS", RIGHT },
        })
        local rowH = 48
        local vis = math.max(3, math.floor((H - 180) / (rowH + 1)))
        local first, last = StationFrame.list("indBlueprints", #filtered, vis, rowH + 1)
        if #filtered == 0 then
            Gui:beginHorizontalContainer()
            Gui:setPadding(px(20), px(18))
            txt("No blueprints match this filter.", F.BODY, 14, C.DIM)
            Gui:endContainer()
        else
            for i = first, last do
                local r = filtered[i]
                local owned = outpost or PlayerBlueprints:owns(r.id)
                local bpcRuns = PlayerBlueprints:copyRuns(r.id)
                local canRuns = PlayerFactories:runsPossible(key, r)
                local selected = st.recipeId == r.id
                local licLabel, licColor
                if outpost then
                    licLabel, licColor = "OUTPOST", C.CYAN
                elseif bpcRuns > 0 and not owned then
                    licLabel, licColor = string.format("BPC ×%d", bpcRuns), C.AMBER
                elseif owned then
                    local m = PlayerBlueprints:mastery(r.id)
                    licLabel = m.tier:upper()
                    licColor = m.tier == "Master" and C.CYAN or (m.tier == "Skilled" and C.GREEN or C.SUB)
                else
                    licLabel, licColor = grouped(PlayerBlueprints.licenseCost(r)) .. " CR", C.DIM
                end
                local _, clicked = StationFrame.row(rowH, selected)
                local outItem = r.outputs and r.outputs[1]
                local sub = outItem and string.format("Makes %s ×%d", outItem.item.displayName, outItem.count) or r.class
                StationFrame.twoLine(nameW, clip(r.displayName, 28), clip(sub, 32),
                    (owned or bpcRuns > 0) and C.TEXT or C.SUB, F.BODY_SEMI)
                cell(statusW, licLabel, F.MONO, 12, licColor, RIGHT)
                cell(readyW, canRuns > 0 and ("×" .. tostring(canRuns)) or "—", F.MONO, 13,
                    canRuns > 0 and C.GREEN or C.DIM, RIGHT)
                StationFrame.endRow()
                if clicked then
                    st.recipeId = r.id
                    st.runs = math.max(1, math.min(st.runs or 1, math.max(1, canRuns)))
                end
            end
        end
        StationFrame.endList()
        StationFrame.more(#filtered, last, 20)
    end
    StationFrame.endPanel()

    -- Find selected blueprint (default to first owned/buildable recipe)
    local chosen = nil
    for _, r in ipairs(allRecipes) do
        if r.id == st.recipeId then chosen = r break end
    end
    if not chosen then
        for _, r in ipairs(allRecipes) do
            if PlayerBlueprints:canBuild(r.id) and PlayerFactories:runsPossible(key, r) > 0 then
                chosen = r break
            end
        end
        chosen = chosen or allRecipes[1]
        st.recipeId = chosen and chosen.id or nil
        st.runs = 1
    end

    -- RIGHT COLUMN: Blueprint Detail (top) + Active Jobs (bottom)
    Gui:beginVerticalContainer()
    Gui:setFixedSize(px(rightW), px(H))
    Gui:setSpacing(px(16))

    local detailH = math.floor((H - 16) * 0.62)
    local jobsH = H - detailH - 16

    -- TOP: Selected Blueprint Detail
    StationFrame.panel(rightW, detailH, { pad = 22, padY = 18, spacing = 10 })
    if not chosen then
        txt("Select a blueprint on the left.", F.BODY, 15, C.DIM)
    else
        local owned = outpost or PlayerBlueprints:owns(chosen.id)
        local bpcRuns = PlayerBlueprints:copyRuns(chosen.id)
        local mastery = PlayerBlueprints:mastery(chosen.id)
        local useCopy = (not owned and bpcRuns > 0)
        local speedMult = useCopy and PlayerBlueprints.copyBonus().speedMult or (mastery.speedMult or 1.0)
        local runSecs = math.max(1, math.ceil(chosen.duration / (Config.game.production.timeScale * speedMult)))
        local fee = PlayerFactories:feeFor(chosen, key, useCopy)
        local inCost = recipeValue(chosen.inputs, station)
        local outVal = recipeValue(chosen.outputs, station)
        local profit = outVal - inCost - fee

        -- Header
        Gui:beginStackContainer()
        Gui:setFixedWidth(px(rightW - 44))
        txt(chosen.displayName:upper(), F.HEAD, 20, C.TEXT)
        Gui:setAlignment(AlignHorizontal.Left, AlignVertical.Center)
        local badgeText, badgeColor
        if outpost then
            badgeText, badgeColor = "OUTPOST LINE", C.CYAN
        elseif useCopy then
            badgeText, badgeColor = string.format("OVERCLOCKED BPC · %d RUNS", bpcRuns), C.AMBER
        elseif owned then
            badgeText = string.format("%s (%d runs)", mastery.tier:upper(), mastery.runs)
            badgeColor = mastery.tier == "Master" and C.CYAN or (mastery.tier == "Skilled" and C.GREEN or C.SUB)
        else
            badgeText, badgeColor = "SCHEMATIC LOCKED", C.AMBER
        end
        txt(badgeText, F.MONO, 12, badgeColor)
        Gui:setAlignment(AlignHorizontal.Right, AlignVertical.Center)
        Gui:endContainer()

        -- Economics summary strip
        Gui:beginHorizontalContainer()
        Gui:setSpacing(px(22))
        StationFrame.stat("INPUT COST", grouped(inCost) .. " CR", C.SUB, nil, 15)
        StationFrame.stat("OUTPUT VALUE", grouped(outVal) .. " CR", C.TEXT, nil, 15)
        StationFrame.stat("EST. PROFIT", (profit >= 0 and "+" or "") .. grouped(profit) .. " CR",
            profit >= 0 and C.GREEN or C.RED, nil, 15)
        StationFrame.stat("RUN TIME", runSecs .. "s", C.CYAN, nil, 15)
        StationFrame.stat("STATION FEE", fee > 0 and (grouped(fee) .. " CR") or "FREE",
            fee == 0 and C.GREEN or C.SUB, nil, 15)
        Gui:endContainer()
        rule()

        -- Material checklist
        local runs = math.max(1, st.runs or 1)
        local missingItems = {}
        local totalMissingCost = 0
        txt(string.format("MATERIALS FOR %d RUN%s (in hangar)", runs, runs == 1 and "" or "S"), F.BODY_SEMI, 12, C.DIM)
        for _, inp in ipairs(chosen.inputs) do
            local need = inp.count * runs
            local have = hangar:count(inp.item.id)
            local short = math.max(0, need - have)
            if short > 0 then
                missingItems[#missingItems + 1] = { item = inp.item, short = short }
                local ask = MarketSystem:quote(station, inp.item.id)
                local unitP = (ask and ask.ask) or StationTradeSystem:basePrice(station, inp.item.id)
                totalMissingCost = totalMissingCost + math.ceil(unitP * short)
            end
            Gui:beginStackContainer()
            Gui:setFixedWidth(px(rightW - 44))
            txt(inp.item.displayName, F.BODY, 14, short > 0 and C.TEXT or C.SUB)
            Gui:setAlignment(AlignHorizontal.Left, AlignVertical.Center)
            txt(string.format("%d / %d", have, need), F.MONO, 13, short > 0 and C.RED or C.GREEN)
            Gui:setAlignment(AlignHorizontal.Right, AlignVertical.Center)
            Gui:endContainer()
        end

        rule()

        -- Action bar: Unlock Schematic OR Run selector + Buy Missing + Start Job
        if not owned and bpcRuns <= 0 then
            local licCost = PlayerBlueprints.licenseCost(chosen)
            local canBuy = PlayerWallet:has(licCost)
            Gui:beginHorizontalContainer()
            Gui:setSpacing(px(14))
            Gui:setChildrenAlignment(AlignHorizontal.Left, AlignVertical.Center)
            if button(string.format("UNLOCK SCHEMATIC  ·  %s CR", grouped(licCost)), {
                    kind = "primary", height = 40, size = 14, pad = 18, enabled = canBuy }) then
                local ok, why = PlayerBlueprints:buyLicense(chosen)
                notify(ok and ("Unlocked schematic: " .. chosen.displayName) or ("Cannot unlock: " .. (why or "no")), ok)
            end
            txt("Permanent license · builds Mastery as you craft", F.BODY, 13, C.DIM)
            Gui:endContainer()
        else
            local free = PlayerFactories:freeLines(key)
            local canRuns = PlayerFactories:runsPossible(key, chosen)
            Gui:beginHorizontalContainer()
            Gui:setSpacing(px(10))
            Gui:setChildrenAlignment(AlignHorizontal.Left, AlignVertical.Center)
            txt("RUNS", F.BODY_SEMI, 12, C.DIM)
            if button("-", { height = 34, width = 32, size = 14 }) then
                st.runs = math.max(1, runs - 1)
            end
            cell(36, tostring(runs), F.MONO_MED, 15, C.TEXT, AlignHorizontal.Center)
            if button("+", { height = 34, width = 32, size = 14 }) then
                st.runs = math.min(useCopy and bpcRuns or 99, runs + 1)
            end
            if canRuns > 1 and button("MAX (" .. canRuns .. ")", { height = 34, size = 12, pad = 10 }) then
                st.runs = useCopy and math.min(canRuns, bpcRuns) or canRuns
            end

            if #missingItems > 0 then
                local buyLabel = string.format("BUY MISSING (~%s CR)", grouped(totalMissingCost))
                if button(buyLabel, { height = 34, size = 12, pad = 12, enabled = PlayerWallet:has(totalMissingCost) }) then
                    local boughtAll = true
                    for _, m in ipairs(missingItems) do
                        local res = MarketSystem:buyAtMarket(station, key, m.item.id, m.short)
                        if not res or (res.filled or 0) < m.short then boughtAll = false end
                    end
                    notify(boughtAll and "Bought missing materials into hangar."
                        or "Some materials were unavailable on this station's market.", boughtAll)
                end
            end

            local canStart = free > 0 and canRuns >= 1
            local startLabel = free <= 0 and "NO FREE LINES"
                or (useCopy and "START BPC JOB" or "START JOB")
            if button(startLabel, { kind = "primary", height = 36, size = 13, pad = 16, enabled = canStart }) then
                local ok, why = PlayerFactories:lease(key, chosen.id, runs, useCopy)
                notify(ok and string.format("Started %s (%d run%s).", chosen.displayName, runs, runs == 1 and "" or "s")
                    or ("Cannot start job: " .. (why or "no")), ok)
            end
            Gui:endContainer()
        end
    end
    StationFrame.endPanel()

    -- BOTTOM: Active Jobs
    local leases = PlayerFactories:status(key)
    local totalLines = outpost and PlayerStations:lines(key) or Config.game.factory.rentableLines
    StationFrame.panel(rightW, jobsH)
    StationFrame.titleBar("ACTIVE JOBS", string.format("%d of %d lines in use", #leases, totalLines))
    local jRowH = 48
    local jVis = math.max(1, math.floor((jobsH - 86) / (jRowH + 1)))
    local jFirst, jLast = StationFrame.list("indJobs", #leases, jVis, jRowH + 1)
    if #leases == 0 then
        Gui:beginHorizontalContainer()
        Gui:setPadding(px(20), px(16))
        txt("No jobs running. Reprocess ore or select a blueprint above to start manufacturing.", F.BODY, 14, C.DIM)
        Gui:endContainer()
    else
        local barW, stopW = 160, 82
        local jNameW = rightW - 40 - 32 - barW - stopW
        for i = jFirst, jLast do
            local lease = leases[i]
            local statusStr, statusCol
            if lease.running then
                statusStr = string.format("Building · %d%%", math.floor(lease.progress * 100))
                statusCol = C.CYAN
            elseif not lease.crewed then
                statusStr, statusCol = "Waiting: no station crew", C.AMBER
            elseif lease.hangarFull then
                statusStr, statusCol = "Paused: hangar full", C.RED
            else
                statusStr = "Waiting: " .. (PlayerFactories:missingFor(key, lease.recipe) or "inputs")
                statusCol = C.DIM
            end
            local runsTxt = lease.runs and string.format(" (%d left)", lease.runs) or " (repeating)"
            StationFrame.row(jRowH)
            StationFrame.twoLine(jNameW, clip(lease.recipe.displayName .. runsTxt, 34), clip(statusStr, 42), C.TEXT, F.BODY_SEMI)
            Gui:beginVerticalContainer()
            Gui:setFixedWidth(px(barW))
            Gui:setSpacing(px(4))
            StationFrame.bar(barW, 10, lease.progress, lease.running and C.CYAN or C.AMBER)
            Gui:endContainer()
            Gui:beginStackContainer()
            Gui:setFixedWidth(px(stopW))
            Gui:setAlignment(AlignHorizontal.Right, AlignVertical.Center)
            if button("STOP", { height = 28, size = 11, pad = 10 }) then
                PlayerFactories:release(key, lease.index)
                notify("Job stopped.")
            end
            Gui:endContainer()
            StationFrame.endRow()
        end
    end
    StationFrame.endList()
    StationFrame.more(#leases, jLast, 20)
    StationFrame.endPanel()

    Gui:endContainer()
end

------------------------------------------------------------------------------
-- Nearby markets: known stations within reach, best trade spreads, and active
-- market news — each in its own aligned, scrollable panel.

function StationTabs.nearby(station, W, H)
    local g = game()
    local galaxy = g.galaxy
    local systemId = g.currentSystemId or 1
    local now = g.simTime or 0
    local range = MarketIntel:getRange()

    local known = MarketIntel:nearby(galaxy, systemId, now)
    local spreads = MarketIntel:bestSpreads(galaxy, systemId, now, 20)
    local news = {}
    for _, e in ipairs(MarketEvents.events) do
        local j = BountyBoard.jumpsBetween(galaxy, systemId, e.systemId)
        if j and j <= Config.game.marketEvents.newsRange then
            news[#news + 1] = { e = e, j = j }
        end
    end
    table.sort(news, function(a, b) return a.j < b.j end)

    local gap = 24
    local leftW = math.floor(W * 0.48)
    local rightW = W - leftW - gap

    -- Left panel: Known markets
    StationFrame.panel(leftW, H)
    StationFrame.titleBar("KNOWN MARKETS",
        string.format("%d within %d jump%s", #known, range, range == 1 and "" or "s"))
    local distW, goodsW, updW = 76, 68, 116
    local stW = leftW - 40 - 48 - distW - goodsW - updW
    StationFrame.columns({
        { stW, "STATION" },
        { distW, "DIST", RIGHT },
        { goodsW, "GOODS", RIGHT },
        { updW, "UPDATED", RIGHT },
    })
    local rowH = 50
    local visible = math.max(3, math.floor((H - 132) / (rowH + 1)))
    local first, last = StationFrame.list("nearbyMarkets", #known, visible, rowH + 1)
    if #known == 0 then
        Gui:beginHorizontalContainer()
        Gui:setPadding(px(20), px(18))
        txt("No markets recorded yet. Dock at stations to log their prices.", F.BODY, 14, C.DIM)
        Gui:endContainer()
    else
        for i = first, last do
            local rec = known[i]
            local counted = 0
            for _ in pairs(rec.quotes) do counted = counted + 1 end
            local live = rec.jumps == 0
            StationFrame.row(rowH)
            StationFrame.twoLine(stW, clip(rec.label, 34), clip(rec.systemName, 34),
                live and C.TEXT or C.SUB, F.BODY_SEMI)
            cell(distW, live and "Here" or (rec.jumps .. "j"), F.MONO, 13, live and C.CYAN or C.SUB, RIGHT)
            cell(goodsW, tostring(counted), F.MONO, 13, C.SUB, RIGHT)
            cell(updW, live and "Live" or MarketIntel.describeAge(rec.age), F.MONO, 13,
                live and C.CYAN or C.DIM, RIGHT)
            StationFrame.endRow()
        end
    end
    StationFrame.endList()
    StationFrame.more(#known, last, 20)
    StationFrame.endPanel()

    -- Right column: Best spreads (top) + Market news (bottom)
    Gui:beginVerticalContainer()
    Gui:setFixedSize(px(rightW), px(H))
    Gui:setSpacing(px(16))

    local spreadH = math.floor((H - 16) * 0.62)
    local newsH = H - spreadH - 16

    -- Top: Best spreads
    StationFrame.panel(rightW, spreadH)
    StationFrame.titleBar("BEST SPREADS",
        #spreads > 0 and string.format("%d route%s", #spreads, #spreads == 1 and "" or "s") or "none")
    local marginW = 104
    local spAvail = rightW - 40 - 48 - marginW
    local itemW = math.floor(spAvail * 0.30)
    local legW = math.floor((spAvail - itemW) / 2)
    StationFrame.columns({
        { itemW, "ITEM" },
        { legW, "BUY" },
        { legW, "SELL" },
        { marginW, "MARGIN", RIGHT },
    })
    local spRowH = 52
    local spVis = math.max(2, math.floor((spreadH - 132) / (spRowH + 1)))
    local spFirst, spLast = StationFrame.list("nearbySpreads", #spreads, spVis, spRowH + 1)
    if #spreads == 0 then
        Gui:beginHorizontalContainer()
        Gui:setPadding(px(20), px(18))
        txt("Visit more stations to compare prices.", F.BODY, 14, C.DIM)
        Gui:endContainer()
    else
        for i = spFirst, spLast do
            local sp = spreads[i]
            StationFrame.row(spRowH)
            cell(itemW, clip(sp.item.displayName, 22), F.BODY_SEMI, 14, C.TEXT)
            StationFrame.twoLine(legW, grouped(sp.buyPrice) .. " CR",
                clip(sp.buyAt.label .. " · " .. sp.buyAt.systemName, 28), C.AMBER, F.MONO)
            StationFrame.twoLine(legW, grouped(sp.sellPrice) .. " CR",
                clip(sp.sellAt.label .. " · " .. sp.sellAt.systemName, 28), C.GREEN, F.MONO)
            cell(marginW, "+" .. grouped(sp.margin) .. " CR", F.MONO_MED, 14, C.TEXT, RIGHT)
            StationFrame.endRow()
        end
    end
    StationFrame.endList()
    StationFrame.more(#spreads, spLast, 20)
    StationFrame.endPanel()

    -- Bottom: Market news
    StationFrame.panel(rightW, newsH)
    StationFrame.titleBar("MARKET NEWS",
        #news > 0 and string.format("%d active", #news) or "quiet")
    local nDistW, nMultW, nLeftW = 64, 72, 72
    local evW = rightW - 40 - 48 - nDistW - nMultW - nLeftW
    StationFrame.columns({
        { evW, "EVENT" },
        { nDistW, "DIST", RIGHT },
        { nMultW, "PRICE", RIGHT },
        { nLeftW, "LEFT", RIGHT },
    })
    local nRowH = 52
    local nVis = math.max(1, math.floor((newsH - 132) / (nRowH + 1)))
    local nFirst, nLast = StationFrame.list("nearbyNews", #news, nVis, nRowH + 1)
    if #news == 0 then
        Gui:beginHorizontalContainer()
        Gui:setPadding(px(20), px(18))
        txt("No market events within news range.", F.BODY, 14, C.DIM)
        Gui:endContainer()
    else
        for i = nFirst, nLast do
            local n = news[i]
            local e = n.e
            local leftMin = math.max(1, math.ceil(math.max(0, e.endsAt - now) / 60))
            StationFrame.row(nRowH)
            StationFrame.twoLine(evW, clip(e.title, 44), clip(e.text, 64),
                e.factor > 1 and C.AMBER or C.GREEN, F.BODY_SEMI)
            cell(nDistW, n.j == 0 and "Here" or (n.j .. "j"), F.MONO, 13, n.j == 0 and C.CYAN or C.SUB, RIGHT)
            cell(nMultW, string.format("x%.1f", e.factor), F.MONO_MED, 13,
                e.factor > 1 and C.AMBER or C.GREEN, RIGHT)
            cell(nLeftW, leftMin .. "m", F.MONO, 13, C.DIM, RIGHT)
            StationFrame.endRow()
        end
    end
    StationFrame.endList()
    StationFrame.more(#news, nLast, 20)
    StationFrame.endPanel()

    Gui:endContainer()
end

------------------------------------------------------------------------------
-- The Station view's own tabs, in a panel

---@param title string
---@param note string|nil
---@param body table a UILayoutGrid
function StationTabs.panelled(title, note, body, W, H)
    StationFrame.panel(W, H)
    StationFrame.titleBar(title, note)
    Gui:beginVerticalContainer()
    Gui:setAlignment(AlignHorizontal.Stretch, AlignVertical.Stretch)
    Gui:setPadding(px(20), px(16))
    if body then body:render() end
    Gui:endContainer()
    StationFrame.endPanel()
end

return StationTabs
