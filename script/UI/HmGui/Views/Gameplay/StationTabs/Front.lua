local S = require("UI.HmGui.Views.Gameplay.StationTabs.Shared")
local StationFrame = S.StationFrame
local C, F = StationFrame.C, StationFrame.F
local px, txt, button = StationFrame.px, StationFrame.txt, StationFrame.button
local EconomyComponents = require("Modules.Economy.Components")

------------------------------------------------------------------------------
-- THE FRONT PAGE: what docking opens. The station's name over the view of its
-- inside (UI/StationScene), the places most visits are for with a line on
-- what waits in each, the rest as small buttons under them, and the way out.

--- A place on the list: a tab with a line about it.
---@class (exact) StationPlace
---@field id string the tab
---@field label string
---@field note string

---@class (exact) StationFrontArgs
---@field title string
---@field kind string what sort of station it is, and whose ("Trade hub  ·  Free Traders")
---@field tabs UIStationTabEntry[] every tab here, in the strip's order
---@field onTab fun(id: string)
---@field actions UIStationTabAction[] what can be done at once (repairs, ammunition)
---@field undockKey string|nil
---@field undockHeld number|nil
---@field onUndock fun()

local PLACE_H = 66     -- a place's row
local LIST_W = 440
local PER_ROW = 4      -- small buttons in a row

--- The goods with someone selling, counted once for each state of the book.
---@class (exact) StationGoodsCount
---@field book OrderBookComponent|nil
---@field version integer
---@field goods integer
---@type StationGoodsCount
local counted = { book = nil, version = -1, goods = 0 }

---@param station Entity
---@return integer
local function goodsOnSale(station)
    local book = station:get(EconomyComponents.OrderBook)
    if not book then return 0 end
    local version = book.version or 0
    if counted.book ~= book or counted.version ~= version then
        ---@type integer
        local goods = 0
        for _, itemId in ipairs(book:items()) do
            if book:ask(itemId) then goods = goods + 1 end
        end
        counted.book, counted.version, counted.goods = book, version, goods
    end
    return counted.goods
end

--- The line under each place, by its tab. A tab with none here is among the
--- small buttons instead.
---@type table<string, fun(station: Entity, dock: StationDock, g: Meridian): string>
local NOTES = {
    market = function(station)
        local goods = goodsOnSale(station)
        return goods == 0 and "Nothing on sale" or StationFrame.plural(goods, "good") .. " on sale"
    end,
    fence = function() return "Buys what no one else will" end,
    conclave = function() return "Instruments for sale" end,
    hangar = function(_, dock)
        local ships = #S.PlayerFleet:parkedAt(dock.key)
        return ships == 0 and "No other ships here" or StationFrame.plural(ships, "ship") .. " berthed"
    end,
    refit = function(_, _, g)
        local missing = g:hullRepairQuote()
        return missing > 0 and "Hull damaged" or "Hull intact"
    end,
    contracts = function(_, dock, g)
        local note = string.format("%d open", #S.ContractBoard:board(g, dock))
        ---@type integer
        local due = 0
        for _, k in ipairs(S.ContractBoard.contracts) do
            if S.ContractBoard:canDeliver(g, dock, k) then due = due + 1 end
        end
        return due > 0 and string.format("%s  ·  %d to hand in", note, due) or note
    end,
    bounties = function(_, _, g)
        S.BountyBoard:refresh(g)
        local note = string.format("%d posted", #S.BountyBoard.offers)
        local vouchers = S.BountyBoard:voucherTotal()
        return vouchers > 0 and string.format("%s  ·  %s to cash", note, StationFrame.plural(vouchers, "voucher")) or note
    end,
    factory = function(_, dock)
        ---@type integer
        local running = 0
        for _, lease in ipairs(S.PlayerFactories:leases(dock.key)) do
            if lease.running then running = running + 1 end
        end
        return running == 0 and "No jobs running" or StationFrame.plural(running, "job") .. " running"
    end,
    academy = function() return "Lessons still to finish" end,
}

--- The tabs here, parted into the places on the list and the rest.
---@param tabs UIStationTabEntry[]
---@param station Entity
---@param dock StationDock
---@param g Meridian
---@return StationPlace[] places, UIStationTabEntry[] rest
local function parted(tabs, station, dock, g)
    ---@type StationPlace[]
    local places = {}
    ---@type UIStationTabEntry[]
    local rest = {}
    for _, tab in ipairs(tabs) do
        local note = NOTES[tab.id]
        if note then
            places[#places + 1] = { id = tab.id, label = tab.label, note = note(station, dock, g) }
        elseif tab.id ~= "front" then
            rest[#rest + 1] = tab
        end
    end
    return places, rest
end

---@param station Entity
---@param dock StationDock
---@param args StationFrontArgs
local function front(station, dock, args)
    local places, rest = parted(args.tabs, station, dock, Meridian)

    -- Top: where
    Gui:beginVerticalContainer()
    Gui:setAlignment(AlignHorizontal.Left, AlignVertical.Top)
    Gui:setSpacing(px(4))
    txt("Docked", F.BODY_SEMI, 14, C.ACCENT)
    txt(StationFrame.truncate(args.title, 1100, F.HEAD, 46), F.HEAD, 46, C.TEXT)
    txt(args.kind, F.BODY, 18, C.SUB)
    StationFrame.gap(1, 28)

    -- The places
    Gui:beginVerticalContainer()
    Gui:setFixedWidth(px(LIST_W))
    local first, last = StationFrame.list("front", #places, #places, PLACE_H, dock.key)
    for i = first, last do
        local place = places[i]
        local _, picked = StationFrame.row(PLACE_H, false, 16)
        Gui:beginVerticalContainer()
        Gui:setSpacing(px(3))
        txt(place.label, F.HEAD, 22, C.TEXT)
        txt(place.note, F.BODY, 14, C.SUB)
        Gui:endContainer()
        StationFrame.endRow()
        if picked then args.onTab(place.id) end
    end
    StationFrame.endList()
    Gui:endContainer()

    -- And the rest
    StationFrame.gap(1, 14)
    for from = 1, #rest, PER_ROW do
        Gui:beginHorizontalContainer()
        Gui:setSpacing(px(8))
        for i = from, math.min(#rest, from + PER_ROW - 1) do
            if button(rest[i].label, { height = 30, size = 13 }) then args.onTab(rest[i].id) end
        end
        Gui:endContainer()
        StationFrame.gap(1, 4)
    end
    Gui:endContainer()

    -- Bottom right (the message log has the left): what the ship needs, and
    -- the way out
    Gui:beginHorizontalContainer()
    Gui:setAlignment(AlignHorizontal.Right, AlignVertical.Bottom)
    Gui:setChildrenAlignment(AlignHorizontal.Left, AlignVertical.Center)
    Gui:setSpacing(px(12))
    for _, action in ipairs(args.actions) do
        if action.enabled and button(action.label, { height = 44, size = 15, pad = 18, key = action.key })
            and action.callback then
            action.callback()
        end
    end
    if button("UNDOCK", { kind = "primary", height = 44, size = 17, pad = 22, hold = true, popupHold = true,
        key = args.undockKey, keyHeld = args.undockHeld }) then
        args.onUndock()
    end
    Gui:endContainer()
end

return front
