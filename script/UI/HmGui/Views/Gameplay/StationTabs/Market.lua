local S = require("UI.HmGui.Views.Gameplay.StationTabs.Shared")
local Items, PlayerWallet, PlayerCargo = S.Items, S.PlayerWallet, S.PlayerCargo
local MarketSystem = S.MarketSystem
local PlayerStations, PlayerFactories = S.PlayerStations, S.PlayerFactories
local MarketEvents, PriceHistory, StolenGoods = S.MarketEvents, S.PriceHistory, S.StolenGoods
local StationFrame, state = S.StationFrame, S.state
local C, F = StationFrame.C, StationFrame.F
local px, txt, cell = StationFrame.px, StationFrame.txt, StationFrame.cell
local grouped, clip = StationFrame.grouped, StationFrame.clip
local button, rule = StationFrame.button, StationFrame.rule
local RIGHT = AlignHorizontal.Right
local game, stationKey, notify = S.game, S.stationKey, S.notify
local numberField = S.numberField
local buyNow, sellNow, placeOrder, move = S.buyNow, S.sellNow, S.placeOrder, S.move
local marketFill, ownerName = S.marketFill, S.ownerName
local ItemTiers = require("Shared.Definitions.ItemTiers")

local StationTabs = {}
------------------------------------------------------------------------------
-- MARKET

local MARKET_FILTERS = {
    { id = "all", label = "ALL" },
    { id = "hangar", label = "IN HANGAR" },
    { id = "cargo", label = "IN CARGO" },
}

--- The broad kinds of goods, in the order the list shows them; each can be
--- switched off. Inside each, the goods are in sections (`sectionOf`).
local MARKET_KINDS = {
    { id = "ore", label = "ORE" },
    { id = "refined", label = "REFINED" },
    { id = "equipment", label = "EQUIPMENT" },
    { id = "goods", label = "GOODS" },
}
local KIND_ORDER = {}
for i, k in ipairs(MARKET_KINDS) do KIND_ORDER[k.id] = i end

--- Where an item sits in the market's list: its broad kind and its section.
---@param item ItemDefinition
---@return string kind one of MARKET_KINDS' ids
---@return string section
local function sectionOf(item)
    local fit = ItemTiers.fittingOf(item)
    if fit then
        if fit.slot == "weapon" then
            return "equipment", (fit.tool and fit.tool.kind) and "Tools" or "Weapons"
        end
        return "equipment", "Modules"
    end
    local g = tostring(item.group or "Other")
    if g == "Raw Materials" or g == "Gases" then return "ore", g end
    if g == "Refined Materials" then return "refined", g end
    if g == "Equipment" then return "equipment", "Other Equipment" end
    return "goods", g
end

--- The price history of a good here: an area chart, a column a sample, with
--- the price scale on the left and the time along the foot; hovering a
--- column reads it out.
---@param W number
---@param H number
---@param samples (number|false)[]|nil oldest first; false where there was no price
---@param _at number|nil the time of the last sample
---@param color Color
---@return number|nil price the hovered sample's
---@return number|nil age seconds since it was taken
local function priceChart(W, H, samples, _at, color)
    local cfgH = Config.game.priceHistory
    local axisW, footH = 76, 22
    local chartW, chartH = W - axisW - 8, H - footH - 6
    local list = samples or {}
    local n = #list
    local lo, hi = math.huge, -math.huge
    for i = 1, n do
        local v = list[i]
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
        local v = list[i]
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
    local price = hovered and list[hovered]
    if price then
        return price, (n - hovered) * cfgH.interval
    end
    return nil
end

--- The history view: the chart and what moves the price here.
local function historyPanel(_station, item, W, H)
    local g = game()
    local key = stationKey()
    StationFrame.panel(W, H)
    local samples, at = nil, nil
    if item and key then samples, at = PriceHistory:get(key, item.id) end
    local lo, hi, first, latest = math.huge, -math.huge, nil, nil
    if samples then
        for i = 1, #samples do
            local v = samples[i]
            if v then
                lo, hi = math.min(lo, v), math.max(hi, v)
                first = first or v
                latest = v
            end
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
        txt("MARKET EVENTS", F.BODY_SEMI, 12, C.DIM)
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

    -- Everything traded here (what the market here doesn't trade isn't listed)
    local rows, seen = {}, {}
    for _, row in ipairs(MarketSystem:listing(station)) do
        seen[row.item.id] = true
        rows[#rows + 1] = { item = row.item, bid = row.bid, ask = row.ask, last = row.last }
    end
    st.kinds = st.kinds or {}       -- kind id -> true when switched off
    st.collapsed = st.collapsed or {} -- section -> true when folded
    local shown = {}
    for _, row in ipairs(rows) do
        local inH = store and store:count(row.item.id) or 0
        local inC = hold:count(row.item.id)
        row.kind, row.section = sectionOf(row.item)
        if not st.kinds[row.kind]
            and (st.filter == "all" or (st.filter == "hangar" and inH > 0) or (st.filter == "cargo" and inC > 0)) then
            shown[#shown + 1] = row
        end
    end
    -- Kind, then section, then name
    table.sort(shown, function(a, b)
        if a.kind ~= b.kind then return KIND_ORDER[a.kind] < KIND_ORDER[b.kind] end
        if a.section ~= b.section then return a.section < b.section end
        return (a.item.displayName or "") < (b.item.displayName or "")
    end)
    -- The list's lines: a header for each section (click to fold it), then its goods
    local lines, counts = {}, {}
    for _, row in ipairs(shown) do counts[row.section] = (counts[row.section] or 0) + 1 end
    local lastSection
    for _, row in ipairs(shown) do
        if row.section ~= lastSection then
            lastSection = row.section
            lines[#lines + 1] = { header = row.section, count = counts[row.section] }
        end
        if not st.collapsed[row.section] then lines[#lines + 1] = row end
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
    -- The kinds of goods, each switched on or off
    Gui:beginHorizontalContainer()
    Gui:setSpacing(px(6))
    for _, k in ipairs(MARKET_KINDS) do
        if button(k.label, { kind = not st.kinds[k.id] and "on" or nil, height = 30, size = 12, pad = 10 }) then
            st.kinds[k.id] = not st.kinds[k.id] or nil
        end
    end
    Gui:endContainer()
    Gui:endContainer()
    rule()
    local ROW_H, HEAD_H = 58, 30
    local listH = H - 162 - 30
    local first = StationFrame.list("market", #lines, math.max(1, math.floor(listH / ROW_H)), ROW_H)
    if #lines == 0 then
        Gui:beginStackContainer()
        Gui:setPadding(px(16), px(14))
        txt(next(st.kinds) and "Nothing here. Switch a kind of goods back on above." or "Nothing here.",
            F.BODY, 14, C.DIM)
        Gui:endContainer()
    end
    -- As many lines as fit: headers are shorter than goods
    local used, last = 0, first - 1
    for i = first, #lines do
        local line = lines[i]
        local h = line.header and HEAD_H or ROW_H
        if used + h > listH then break end
        used, last = used + h, i
        if line.header then
            local folded = st.collapsed[line.header]
            Gui:beginStackContainer()
            Gui:setAlignment(AlignHorizontal.Stretch, AlignVertical.Top)
            Gui:setFixedHeight(px(HEAD_H))
            Gui:setPadding(px(16), 0)
            local hover = Gui:isMouseOver(FocusType.Mouse)
            Gui:setBackgroundColor(hover and C.HOVER or C.BG)
            txt(string.format("%s %s", folded and "+" or "-", line.header:upper()), F.BODY_SEMI, 12,
                hover and C.TEXT or C.SUB)
            Gui:setAlignment(AlignHorizontal.Left, AlignVertical.Center)
            txt(tostring(line.count), F.MONO, 12, C.DIM)
            Gui:setAlignment(AlignHorizontal.Right, AlignVertical.Center)
            Gui:endContainer()
            rule(C.ROW_RULE)
            if hover and Input:mouse():isPressed(MouseControl.Left) then
                st.collapsed[line.header] = not folded or nil
            end
        else
            local row = line
            local _, click = StationFrame.row(ROW_H, st.itemId == row.item.id, 16, 10)
            StationFrame.itemTwoLine(browseW - 32 - 100 - 10, row.item, row.section, 22)
            local label = row.ask and ("ask " .. grouped(row.ask)) or (row.bid and ("bid " .. grouped(row.bid)) or "-")
            cell(100, label, F.MONO, 13, C.CYAN, RIGHT)
            StationFrame.endRow()
            if click and st.itemId ~= row.item.id then st.itemId, st.price = row.item.id, nil end
        end
    end
    StationFrame.endList()
    StationFrame.more(#lines, last, 16)
    StationFrame.endPanel()

    local item = st.itemId and Items:getDefinition(st.itemId)
    local quote = item and MarketSystem:quote(station, item.id) or {}
    local inH = item and store and store:count(item.id) or 0
    local inC = item and hold:count(item.id) or 0

    -- The item, its orders, your orders
    Gui:beginVerticalContainer()
    Gui:setFixedSize(px(midW), px(H))
    Gui:setSpacing(px(16))
    local about = item and ItemTiers.describe(item)
    local description = about and about.description ~= "" and about.description or nil
    -- What it is: its attributes (a fitting's stats, as the refit screen
    -- lists them), its ability, and where it comes from
    local stats = about and about.stats or {}
    local STAT_COLS, STAT_H = 3, 22
    local statRows = math.min(6, math.ceil(#stats / STAT_COLS))
    local attrH = about and (40 + statRows * STAT_H + (about.ability and STAT_H or 0)) or 0
    local cardH = (description and 240 or 210) + attrH
    StationFrame.panel(midW, cardH)
    Gui:beginVerticalContainer()
    Gui:beginHorizontalContainer()
    Gui:setPadding(px(24), px(20))
    Gui:setSpacing(px(24))
    Gui:beginVerticalContainer()
    Gui:setFixedWidth(px(math.floor(midW * 0.46)))
    Gui:setSpacing(px(6))
    if item then
        local style = ItemTiers.styleOf(item)
        -- The group, and the tier pill the tooltip shows
        Gui:beginHorizontalContainer()
        Gui:setSpacing(px(10))
        Gui:setChildrenAlignment(AlignHorizontal.Left, AlignVertical.Center)
        txt((item.group or ""):upper(), F.BODY_SEMI, 12, C.DIM)
        Gui:beginStackContainer()
        Gui:setPadding(px(5), px(1))
        Gui:setBackgroundColor(style.bg)
        Gui:setBorderWidth(1)
        Gui:setBorderColor(style.border)
        txt(style.label, F.MONO, 10, style.color)
        Gui:endContainer()
        Gui:endContainer()
        -- The name in its tier's colour, as in the tooltip and the list
        txt(clip(item.displayName, 28), F.HEAD, 30, style.color)
        txt(string.format("%s t / unit    Hangar %s    Cargo %s", grouped(item.mass or 0), grouped(inH), grouped(inC)),
            F.MONO, 13, C.SUB)
        if description then
            StationFrame.para(math.floor(midW * 0.46), description, 13, C.SUB)
        end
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
        if button("CANCEL", { height = 26, size = 11, pad = 8 }) and key then
            MarketSystem:cancel(station, key, order)
            notify("Order cancelled; the broker keeps the fee.")
        end
        Gui:endContainer()
    end
    Gui:endContainer()
    Gui:endContainer()
    if about then
        rule()
        local colW = math.floor((midW - 48 - (STAT_COLS - 1) * 24) / STAT_COLS)
        Gui:beginVerticalContainer()
        Gui:setPadding(px(24), px(10))
        Gui:setSpacing(px(2))
        Gui:beginHorizontalContainer()
        Gui:setSpacing(px(16))
        txt(about.badge, F.BODY_SEMI, 12, C.DIM)
        txt(about.origin, F.BODY, 12, C.DIM)
        Gui:endContainer()
        if #stats == 0 then
            txt("A trade good: no attributes of its own.", F.BODY, 13, C.SUB)
        end
        for r = 0, statRows - 1 do
            Gui:beginHorizontalContainer()
            Gui:setFixedHeight(px(STAT_H))
            Gui:setSpacing(px(24))
            for k = 1, STAT_COLS do
                local stat = stats[r * STAT_COLS + k]
                Gui:beginStackContainer()
                Gui:setFixedWidth(px(colW))
                if stat then
                    txt(clip(stat.label, 22), F.BODY, 13, C.DIM)
                    Gui:setAlignment(AlignHorizontal.Left, AlignVertical.Center)
                    local tone = stat.tone == "good" and C.GREEN or (stat.tone == "warn" and C.RED or C.TEXT)
                    txt(clip(tostring(stat.value), 16), F.MONO, 13, tone)
                    Gui:setAlignment(AlignHorizontal.Right, AlignVertical.Center)
                end
                Gui:endContainer()
            end
            Gui:endContainer()
        end
        if about.ability then
            txt(about.ability, F.BODY_SEMI, 13, C.VIOLET)
        end
        Gui:endContainer()
    end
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
    local hot = StolenGoods.hot(store, item.id, now) + StolenGoods.hot(hold, item.id, now)
    if StolenGoods.isContraband(item.id) or hot > 0 then
        local text
        if StolenGoods.isContraband(item.id) then
            text = "CONTRABAND. No lawful market buys it, and a security scan confiscates it from your hold."
        else
            local cools = math.max(StolenGoods.coolsAt(store, item.id, now) or now, StolenGoods.coolsAt(hold, item.id, now) or now)
            local left = math.max(0, cools - now)
            text = string.format("%d HOT (stolen): %d in the hangar, %d in the hold. %s Cools in %d:%02d; a scan "
                .. "confiscates it from your hold.", hot, StolenGoods.hot(store, item.id, now), StolenGoods.hot(hold, item.id, now),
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


return StationTabs.market
