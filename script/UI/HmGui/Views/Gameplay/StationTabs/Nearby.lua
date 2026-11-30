local S = require("UI.HmGui.Views.Gameplay.StationTabs.Shared")
local Items, PlayerWallet, PlayerCargo = S.Items, S.PlayerWallet, S.PlayerCargo
local MarketSystem, StationTradeSystem = S.MarketSystem, S.StationTradeSystem
local PlayerStations, PlayerFactories, PlayerBlueprints = S.PlayerStations, S.PlayerFactories, S.PlayerBlueprints
local ProductionDefinition, BountyBoard, ContractBoard = S.ProductionDefinition, S.BountyBoard, S.ContractBoard
local MarketEvents, MarketIntel, PriceHistory, StolenGoods = S.MarketEvents, S.MarketIntel, S.PriceHistory, S.StolenGoods
local ShipFittingSystem, PlayerFleet, Hulls = S.ShipFittingSystem, S.PlayerFleet, S.Hulls
local StationFrame, Sfx, state = S.StationFrame, S.Sfx, S.state
local C, F = StationFrame.C, StationFrame.F
local px, txt, cell = StationFrame.px, StationFrame.txt, StationFrame.cell
local grouped, clip = StationFrame.grouped, StationFrame.clip
local button, rule = StationFrame.button, StationFrame.rule
local RIGHT = AlignHorizontal.Right
local game, stationKey, notify = S.game, S.stationKey, S.notify
local lawfulLimit, numberField = S.lawfulLimit, S.numberField
local buyNow, sellNow, placeOrder, move = S.buyNow, S.sellNow, S.placeOrder, S.move
local marketFill, ownerName = S.marketFill, S.ownerName

local StationTabs = {}
------------------------------------------------------------------------------
-- Nearby markets: known stations within reach, best trade spreads, and active
-- market news â€” each in its own aligned, scrollable panel.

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
                clip(sp.buyAt.label .. " Â· " .. sp.buyAt.systemName, 28), C.AMBER, F.MONO)
            StationFrame.twoLine(legW, grouped(sp.sellPrice) .. " CR",
                clip(sp.sellAt.label .. " Â· " .. sp.sellAt.systemName, 28), C.GREEN, F.MONO)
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


return StationTabs.nearby
