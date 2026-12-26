local S = require("UI.HmGui.Views.Gameplay.StationTabs.Shared")
local StationFrame = S.StationFrame
local C, F = StationFrame.C, StationFrame.F
local px, txt, button = StationFrame.px, StationFrame.txt, StationFrame.button
local EconomyComponents = require("Modules.Economy.Components")

------------------------------------------------------------------------------
-- THE FRONT PAGE: what docking opens. The station's name over the view of its
-- inside (UI/StationScene), and on both sides of it where to go: two groups on
-- each side, across from each other, every place with its icon and a line on
-- what waits there.

--- A place: a tab with a line about it.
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
---@field header UIStationHeaderArgs

---@class (exact) StationPlaceGroup
---@field label string
---@field places StationPlace[]

local StationIcon = require("UI.HmGui.Views.Gameplay.StationTabs.StationIcon")

local PLACE_H = 64     -- a place's row
local HEAD_H = 34      -- a group's name
local GROUP_GAP = 30   -- between a side's two groups
local LIST_W = 380
local ROW_PAD = 12
local ICON = 36
local TOP, BOTTOM = 176, 24 -- the station's name above, and room under the lists

--- Which places are together, in their order. The first two are the upper
--- groups, left and right, the others the lower ones: each pair has as many
--- places at most stations, and starts level at all of them.
---@type { label: string, tabs: string[] }[]
local GROUPS = {
    { label = "Trade", tabs = { "market", "fence", "conclave", "nearby", "storage" } },
    { label = "Ship", tabs = { "hangar", "refit", "crew" } },
    { label = "Work", tabs = { "contracts", "bounties", "cartographics", "academy" } },
    { label = "Station", tabs = { "factory", "logistics", "research", "equity", "factions", "relief" } },
}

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

--- The line under each place, by its tab.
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
    nearby = function() return "Markets and prices in reach" end,
    crew = function(_, dock)
        local berths = S.PlayerForces.maxPerBase()
        return string.format("%d of %s taken", berths - S.PlayerForces:room(dock.key), StationFrame.plural(berths, "berth"))
    end,
    cartographics = function() return "Sell what you have charted" end,
    storage = function(_, dock)
        local store = S.PlayerFactories:hangar(dock.key)
        ---@type integer
        local stacks = 0
        for _, row in ipairs(store and store:list() or {}) do
            if not store:isBerthed(row.item.id) then stacks = stacks + 1 end
        end
        return stacks == 0 and "Nothing stored" or StationFrame.plural(stacks, "stack") .. " stored"
    end,
    logistics = function() return "What your lines need" end,
    research = function() return "Your faction's projects" end,
    equity = function(_, dock)
        local held = require("Modules.Economy.Managers.StationEquity"):sharesIn(dock.key)
        return held > 0 and string.format("%.0f of 100 shares yours", held) or "Buy a share of the station"
    end,
    factions = function() return "Ranks, gear and standing" end,
    relief = function()
        local open = #require("Modules.Economy.Managers.Relief"):board()
        return open == 0 and "No appeals just now" or StationFrame.plural(open, "appeal") .. " open"
    end,
}

--- The places here, in their groups (one with none in it is left empty).
---@param tabs UIStationTabEntry[]
---@param station Entity
---@param dock StationDock
---@param g Meridian
---@return StationPlaceGroup[] groups as many as GROUPS, in its order
local function grouped(tabs, station, dock, g)
    ---@type table<string, UIStationTabEntry>
    local here = {}
    for _, tab in ipairs(tabs) do here[tab.id] = tab end
    ---@type StationPlaceGroup[]
    local groups = {}
    for i, group in ipairs(GROUPS) do
        ---@type StationPlace[]
        local places = {}
        for _, id in ipairs(group.tabs) do
            local tab = here[id]
            if tab then places[#places + 1] = { id = id, label = tab.label, note = NOTES[id](station, dock, g) } end
        end
        groups[i] = { label = group.label, places = places }
    end
    return groups
end

--- One side's two groups. The right one is the left one's mirror image.
---@param id string
---@param upper StationPlaceGroup
---@param lower StationPlaceGroup
---@param upperRows integer how many rows high the upper group stands, on both sides
---@param y number how far down it starts
---@param right boolean
---@param args StationFrontArgs
---@param key string
local function side(id, upper, lower, upperRows, y, right, args, key)
    local align = right and AlignHorizontal.Right or AlignHorizontal.Left
    Gui:beginVerticalContainer()
    Gui:setAlignment(align, AlignVertical.Top)
    Gui:setFixedWidth(px(LIST_W))
    -- (the rows' own margin hangs out, so their icons line up with the
    -- station's name and the way out)
    Gui:setMarginEx(right and 0 or px(-ROW_PAD), px(y), right and px(-ROW_PAD) or 0, 0)
    local total = #upper.places + #lower.places
    -- (as high as the names and the gap make it, too)
    local extra = 2 * HEAD_H + GROUP_GAP + (upperRows - #upper.places) * PLACE_H
    StationFrame.list(id, total, total, total > 0 and PLACE_H + extra / total or 0, key)
    for at, group in ipairs({ upper, lower }) do
        if #group.places > 0 then
            Gui:beginStackContainer()
            Gui:setAlignment(AlignHorizontal.Stretch, AlignVertical.Top)
            Gui:setFixedHeight(px(HEAD_H))
            Gui:setPadding(px(ROW_PAD), 0)
            txt(group.label, F.BODY_SEMI, 15, C.ACCENT)
            Gui:setAlignment(align, AlignVertical.Center)
            Gui:endContainer()
            StationFrame.rule(C.RULE)
        end
        for _, place in ipairs(group.places) do
            local hover, picked = StationFrame.row(PLACE_H - 1, false, ROW_PAD)
            Gui:beginHorizontalContainer()
            Gui:setFixedWidth(px(LIST_W - 2 * ROW_PAD))
            Gui:setChildrenAlignment(align, AlignVertical.Center)
            Gui:setSpacing(px(16))
            local color = hover and C.ACCENT_HI or C.TEXT
            local function icon() StationIcon.draw(place.id, px(ICON), color, hover, "front." .. place.id) end
            if not right then icon() end
            Gui:beginVerticalContainer()
            Gui:setChildrenAlignment(align, AlignVertical.Top)
            Gui:setSpacing(px(2))
            txt(place.label, F.HEAD, 20, color)
            txt(place.note, F.BODY, 14, C.SUB)
            Gui:endContainer()
            if right then icon() end
            Gui:endContainer()
            StationFrame.endRow()
            if picked then args.onTab(place.id) end
        end
        if at == 1 then StationFrame.gap(1, (upperRows - #group.places) * PLACE_H + GROUP_GAP) end
    end
    StationFrame.endList()
    Gui:endContainer()
end

---@param station Entity
---@param dock StationDock
---@param args StationFrontArgs
local function front(station, dock, args)
    local groups = grouped(args.tabs, station, dock, Meridian)

    -- Top: where, and what the pilot has
    Gui:beginVerticalContainer()
    Gui:setAlignment(AlignHorizontal.Left, AlignVertical.Top)
    Gui:setMarginEx(0, px(30), 0, 0)
    Gui:setSpacing(px(4))
    txt("Docked", F.BODY_SEMI, 14, C.ACCENT)
    txt(StationFrame.truncate(args.title, 1000, F.HEAD, 44), F.HEAD, 44, C.TEXT)
    txt(args.kind, F.BODY, 18, C.SUB)
    Gui:endContainer()
    StationFrame.headerRight(args.header)

    -- Both sides, as far down as leaves the same above and below
    local upperRows = math.max(#groups[1].places, #groups[2].places)
    local lowerRows = math.max(#groups[3].places, #groups[4].places)
    local high = 2 * HEAD_H + GROUP_GAP + (upperRows + lowerRows) * PLACE_H
    local room = Window:height() / StationFrame.scale() - StationFrame.logHeight() - TOP - BOTTOM
    local y = TOP + math.max(0, math.floor((room - high) / 2))
    StationFrame.linkSides("front.left", "front.right")
    side("front.left", groups[1], groups[3], upperRows, y, false, args, dock.key)
    side("front.right", groups[2], groups[4], upperRows, y, true, args, dock.key)

    -- Between them, at the foot: what the ship needs
    Gui:beginHorizontalContainer()
    Gui:setAlignment(AlignHorizontal.Center, AlignVertical.Bottom)
    Gui:setMarginEx(0, 0, 0, px(BOTTOM))
    Gui:setSpacing(px(12))
    for _, action in ipairs(args.actions) do
        if action.enabled and button(action.label, { height = 44, size = 15, pad = 18, key = action.key })
            and action.callback then
            action.callback()
        end
    end
    Gui:endContainer()
end

return front
