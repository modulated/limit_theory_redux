-- Docked station chrome: active ship panel, top header, tab strip,
-- main area sizing, and top-level draw() including the floating holdPopup.

local EdgeStyle = require("UI.HmGui.Styles.EdgeStyle")
local RichText = require("UI.HmGui.Components.Hud.RichText")
local PlayerWallet = require("Modules.Economy.Managers.PlayerWallet")
local PlayerCargo = require("Modules.Economy.Managers.PlayerCargo")
local PlayerFleet = require("Modules.Constructs.Managers.PlayerFleet")
local MarketSystem = require("Modules.Economy.Systems.MarketSystem")
local Sfx = require("Shared.Audio.Sfx")
local Motion = require("UI.HmGui.Components.Motion")
local UIJuice = require("UI.HmGui.Components.Hud.UIJuice")
local State = require("UI.HmGui.Views.Gameplay.StationFrame.State")
local Format = require("UI.HmGui.Views.Gameplay.StationFrame.Format")
local Controls = require("UI.HmGui.Views.Gameplay.StationFrame.Controls")
local Widgets = require("UI.HmGui.Views.Gameplay.StationFrame.Widgets")
local Lists = require("UI.HmGui.Views.Gameplay.StationFrame.Lists")
local LogBar = require("UI.HmGui.Views.Gameplay.StationFrame.LogBar")

local C, F, EC = State.C, State.F, State.EC
local state = State.state
local px = State.px
local grouped = Format.grouped
local txt, plainTxt, kicker = Controls.txt, Controls.plainTxt, Controls.label
local cell, rule, clicked = Controls.cell, Controls.rule, Controls.clicked
local keycap, button = Controls.keycap, Controls.button
local badge = Widgets.badge

local Chrome = {}

------------------------------------------------------------------------------
-- The active ship: who, how it is, and its hold (the Hangar tab's right side)

--- opts: station, selected (item id picked in the hold), onPick(itemId),
--- rows (how many hold rows fit)
---@param width number
---@param height number
---@param opts? UIStationActiveShipOpts
function Chrome.activeShip(width, height, opts)
    opts = opts or {}
    local game = Meridian
    Widgets.panel(width, height)

    -- Who
    Gui:beginVerticalContainer()
    Gui:setAlignment(AlignHorizontal.Stretch, AlignVertical.Top)
    Gui:setPadding(px(20), px(18))
    Gui:setSpacing(px(12))
    Gui:beginHorizontalContainer()
    Gui:setAlignment(AlignHorizontal.Stretch, AlignVertical.Top)
    Gui:setChildrenAlignment(AlignHorizontal.Left, AlignVertical.Center)
    Gui:setSpacing(px(12))
    txt("ACTIVE SHIP", F.BODY_SEMI, 12, C.VALUE)
    Gui:beginStackContainer()
    Gui:setFixedSize(px(width - 160), 1)
    Gui:setBackgroundColor(C.RULE)
    Gui:endContainer()
    Gui:endContainer()
    local ship = PlayerFleet:active()
    txt(ship and ship.name or "No ship", F.HEAD, 28, C.TEXT)
    txt(PlayerFleet.classLine(ship), F.BODY, 14, C.DIM)
    txt(PlayerFleet.describe(ship), F.MONO, 12, C.SUB)

    local entity = game.playerShip
    local CoreComponents = require("Modules.Core.Components")
    local ConstructComponents = require("Modules.Constructs.Components")
    local valid = entity ~= nil and entity:isValid()
    local health = valid and entity and entity:get(CoreComponents.Health)
    local defense = valid and entity and entity:get(ConstructComponents.Defense)
    local loadout = valid and entity and entity:get(ConstructComponents.Loadout)
    ---@param cur number
    ---@param max number|nil
    ---@return string
    local function pct(cur, max)
        if not max or max <= 0 then return "—" end
        return string.format("%d%%", math.floor(100 * cur / max + 0.5))
    end
    local fitted = loadout and PlayerFleet.fittingCount(loadout) or 0
    local tileW = math.floor((width - 40 - 24) / 3)
    Gui:beginHorizontalContainer()
    Gui:setSpacing(px(12))
    Widgets.tile(tileW, "HULL", health and pct(health:getCurrentHealth(), health:getMaxHealth()) or "—",
        health and health:getCurrentHealth() < health:getMaxHealth() and C.WARN or C.TEXT)
    Widgets.tile(tileW, "SHIELDS", defense and pct(defense:getCurrentShield(), defense:getMaxShield()) or "—")
    Widgets.tile(tileW, "FITTED", tostring(fitted))
    Gui:endContainer()
    Gui:endContainer()
    rule()

    -- The hold
    local used, capacity = PlayerCargo:getLoad()
    Gui:beginVerticalContainer()
    Gui:setAlignment(AlignHorizontal.Stretch, AlignVertical.Top)
    Gui:setPadding(px(20), px(14))
    Gui:setSpacing(px(10))
    Gui:beginStackContainer()
    Gui:setAlignment(AlignHorizontal.Stretch, AlignVertical.Top)
    txt("CARGO HOLD", F.HEAD, 17, C.TEXT)
    Gui:setAlignment(AlignHorizontal.Left, AlignVertical.Center)
    Gui:beginHorizontalContainer()
    Gui:setAlignment(AlignHorizontal.Right, AlignVertical.Center)
    txt(grouped(used), F.MONO, 14, C.TEXT)
    txt(" / " .. grouped(capacity) .. " m³", F.MONO, 14, C.DIM)
    Gui:endContainer()
    Gui:endContainer()
    local frac = capacity > 0 and used / capacity or 0
    Widgets.bar(nil, 2, frac, frac > 0.9 and C.WARN or C.ACCENT)
    Gui:endContainer()
    rule()
    local nameW = width - 40 - 44 - 90 - 80 - 48
    local holdSort = Lists.sorter("hold", "name")
    Widgets.columns({
        { 36, "" },
        { nameW, "ITEM", nil, "name" },
        { 90, "QTY", AlignHorizontal.Right, "units" },
        { 80, "VOLUME", AlignHorizontal.Right, "mass" },
    }, nil, holdSort)

    local rawRows = PlayerCargo:list()
    ---@type { item: ItemDefinition, units: integer }[]
    local rows = {}
    local value = 0
    for i, row in ipairs(rawRows) do
        rows[i] = row
        local quote = opts.station and MarketSystem:quote(opts.station, row.item.id)
        value = value + (quote and (quote.bid or quote.last) or 0) * row.units
    end
    ---@param row UIStockRow
    ---@return string
    local function name(row) return string.lower(row.item.displayName or "") end
    Lists.sortRows(rows, holdSort, {
        name = name,
        ---@param row UIStockRow
        ---@return integer
        units = function(row) return row.units or 0 end,
        ---@param row UIStockRow
        ---@return number
        mass = function(row) return (row.item.volume or row.item.mass or 0) * row.units end,
    }, name)
    local visible = math.max(1, opts.rows or 6)
    local first, last = Lists.list("hold", #rows, visible, State.CARD)
    if #rows == 0 then
        Widgets.empty(width, "The hold is empty",
            "Buy goods on the Market, or mine and salvage out there: what you carry shows here.", "cargo")
    end
    for i = first, last do
        local row = rows[i]
        local _, click = Lists.row(State.CARD, opts.selected == row.item.id)
        badge(row.item, 36)
        Lists.itemTwoLine(nameW, row.item, row.item.group, 26, true)
        cell(90, grouped(row.units), F.MONO, 14, C.TEXT, AlignHorizontal.Right)
        cell(80, grouped((row.item.volume or row.item.mass or 0) * row.units) .. " m³", F.MONO, 14, C.SUB, AlignHorizontal.Right)
        Lists.endRow()
        if click and opts.onPick then opts.onPick(row.item.id) end
    end
    Lists.endList()
    Lists.more(#rows, last)
    Lists.footer("CARGO VALUE HERE", PlayerWallet.format(value))

    Widgets.endPanel()
end

------------------------------------------------------------------------------
-- The header and the tab strip

local HEADER_H, TABS_H = 96, 44
local PAD = 64
local BODY_TOP, BODY_BOTTOM = 28, 20

--- A thin vertical rule, `h` design pixels tall
---@param h number
local function vrule(h)
    Gui:beginStackContainer()
    Gui:setFixedSize(1, px(h))
    Gui:setBackgroundColor(C.RULE)
    Gui:endContainer()
end

--- The right of the header (in a container `HEADER_H` tall): the wallet, the
--- hold, the ship and the way out. The same on the front page and over a tab.
---@param args UIStationHeaderArgs
local function headerRight(args)
    Gui:beginHorizontalContainer()
    Gui:setAlignment(AlignHorizontal.Right, AlignVertical.Center)
    Gui:setChildrenAlignment(AlignHorizontal.Right, AlignVertical.Center)
    Gui:setSpacing(px(28))
    -- Credits, cargo and ship: one figure each, the same way, so they line up
    local dispCredits, creditTint, deltaText, deltaCol = UIJuice.walletDisplay(PlayerWallet:get())
    local used, capacity = PlayerCargo:getLoad()
    local ship = PlayerFleet:active()
    ---@param label string
    ---@param drawValue fun()
    ---@param note? string
    ---@param noteColor? Color
    local function figure(label, drawValue, note, noteColor)
        Gui:beginVerticalContainer()
        Gui:setChildrenAlignment(AlignHorizontal.Right, AlignVertical.Center)
        Gui:setSpacing(px(4))
        Gui:beginHorizontalContainer()
        Gui:setSpacing(px(8))
        Gui:setChildrenAlignment(AlignHorizontal.Right, AlignVertical.Center)
        if note and noteColor then txt(note, F.BODY_SEMI, State.type.caption, noteColor) end
        kicker(label)
        Gui:endContainer()
        Gui:beginHorizontalContainer()
        Gui:setChildrenAlignment(AlignHorizontal.Right, AlignVertical.Center)
        drawValue()
        Gui:endContainer()
        Gui:endContainer()
    end
    figure("Credits", function()
        txt(PlayerWallet.format(dispCredits), F.BODY_SEMI, 18, creditTint or C.TEXT)
    end, deltaText, deltaCol)
    figure("Cargo", function()
        txt(grouped(used), F.BODY_SEMI, 18, C.TEXT)
        txt(" / " .. grouped(capacity) .. " m³", F.BODY_SEMI, 18, C.DIM)
    end)
    figure("Ship", function()
        txt(ship and ship.name or "—", F.BODY_SEMI, 18, C.TEXT)
    end)
    if args.onSetHome then
        local homeLabel = args.isHome and "HOME STATION" or "SET HOME"
        if button(homeLabel, { height = 36, size = 13, pad = 14, kind = args.isHome and "on" or nil }) then
            args.onSetHome()
        end
    end
    if button("UNDOCK", { height = 36, size = 13, pad = 14, hold = true, popupHold = true,
        key = args.undockKey, keyHeld = args.undockHeld }) and args.onUndock then
        args.onUndock()
    end
    Gui:endContainer()
end

--- The header's right side alone, across the top of the front page.
---@param args UIStationHeaderArgs
function Chrome.headerRight(args)
    Gui:beginStackContainer()
    Gui:setAlignment(AlignHorizontal.Stretch, AlignVertical.Top)
    Gui:setFixedHeight(px(HEADER_H))
    headerRight(args)
    Gui:endContainer()
end

---@param args UIStationHeaderArgs
local function header(args)
    Gui:beginStackContainer()
    Gui:setAlignment(AlignHorizontal.Stretch, AlignVertical.Top)
    Gui:setFixedHeight(px(HEADER_H))
    Gui:setPadding(px(PAD), 0)

    -- Left: docked where, and whose it is
    Gui:beginHorizontalContainer()
    Gui:setAlignment(AlignHorizontal.Left, AlignVertical.Center)
    Gui:setChildrenAlignment(AlignHorizontal.Left, AlignVertical.Center)
    Gui:setSpacing(px(28))
    Gui:beginVerticalContainer()
    Gui:setSpacing(px(4))
    kicker("Docked", C.ACCENT)
    txt(args.title or "Station", F.BODY_SEMI, 24, C.TEXT)
    Gui:endContainer()
    for _, f in ipairs(args.facts or {}) do
        vrule(40)
        Gui:beginVerticalContainer()
        Gui:setSpacing(px(4))
        kicker(f.label)
        txt(f.value, F.BODY, 14, f.color or C.SUB)
        Gui:endContainer()
    end
    Gui:endContainer()

    headerRight(args)
    Gui:endContainer()
end

---@param args UIStationTabStripArgs
local function tabStrip(args)
    Gui:beginStackContainer()
    Gui:setAlignment(AlignHorizontal.Stretch, AlignVertical.Top)
    Gui:setFixedHeight(px(TABS_H))
    Gui:setPaddingEx(px(PAD - 14), 0, px(PAD), 0)

    Gui:beginHorizontalContainer()
    Gui:setAlignment(AlignHorizontal.Left, AlignVertical.Stretch)
    Gui:setChildrenAlignment(AlignHorizontal.Left, AlignVertical.Center)
    -- Q and E step through the tabs: their caps at the strip's ends
    Gui:beginStackContainer()
    Gui:setMarginEx(px(14), 0, px(2), 0)
    keycap("Q", State.type.mono)
    Gui:endContainer()
    local tabCount = #(args.tabs or {})
    local tabPad = tabCount >= 12 and 10 or 14
    local divMargin = tabCount >= 12 and 4 or 6
    for _, tab in ipairs(args.tabs or {}) do
        local active = tab.id == args.active
        if tab.divider then
            -- Between groups: a short rule
            Gui:beginStackContainer()
            Gui:setFixedSize(1, px(TABS_H * 0.4))
            Gui:setAlignment(AlignHorizontal.Left, AlignVertical.Center)
            Gui:setMarginEx(px(divMargin), 0, px(divMargin), 0)
            Gui:setBackgroundColor(C.RULE)
            Gui:endContainer()
        end
        Gui:beginStackContainer()
        Gui:setFixedHeight(px(TABS_H))
        Gui:setPadding(px(tabPad), 0)
        local hover = EdgeStyle.hover(not active and args.onTab ~= nil)
        plainTxt(tab.label, F.BODY_SEMI, 13, active and C.TEXT or (hover and C.SUB or C.DIM))
        Gui:setAlignment(AlignHorizontal.Center, AlignVertical.Center)
        if active then
            Gui:beginStackContainer()
            Gui:setAlignment(AlignHorizontal.Stretch, AlignVertical.Bottom)
            Gui:setFixedHeight(px(2))
            Gui:setBackgroundColor(C.ACCENT)
            Gui:endContainer()
        end
        Gui:endContainer()
        if clicked(hover) and not active and args.onTab then
            Sfx.play("ui_hover", 0.75)
            state.holdPopup = nil
            args.onTab(tab.id)
        end
    end
    Gui:beginStackContainer()
    Gui:setMarginEx(px(2), 0, 0, 0)
    keycap("E", State.type.mono)
    Gui:endContainer()
    Gui:endContainer()

    Gui:beginHorizontalContainer()
    Gui:setAlignment(AlignHorizontal.Right, AlignVertical.Center)
    Gui:setSpacing(px(8))
    for _, action in ipairs(args.actions or {}) do
        if button(action.label, { enabled = action.enabled, height = 32, size = 12, key = action.key })
            and action.callback then
            action.callback()
        end
    end
    Gui:endContainer()

    Gui:endContainer()
end

------------------------------------------------------------------------------

--- The main area's size, in design pixels: what a tab lays itself out in.
---@return number width, number height
function Chrome.area()
    local sw, sh = Window:width() / state.u, Window:height() / state.u
    return math.floor(sw - 2 * PAD), math.floor(sh - HEADER_H - TABS_H - 2 - BODY_TOP - BODY_BOTTOM - LogBar.height())
end

---@class (exact) StationDrawArgs: UIStationHeaderArgs, UIStationTabStripArgs
---@field body? fun(width: number, height: number)
---@field log? MessageLogEntry[] the messages, for the bar along the foot
---@field logKey? string what opens it
---@field front? fun() the front page, in place of the header, the tabs and the body

--- Draw the docked screen, over what StationScene has put behind it.
---@param args StationDrawArgs { title, facts = {{label, value, color}}, tabs = {{id, label}},
---   active, onTab(id), actions = {{label, enabled, callback, key}}, onUndock(), undockKey,
---   body = function(width, height) drawing the tab in the main area }
function Chrome.draw(args)
    state.u = State.scale()
    state.frameNo, state.buttonNo = state.frameNo + 1, 0
    RichText.resetRow()
    State.readNav()
    -- Q / E: the tab before or after this one
    if state.nav.tab ~= 0 and args.onTab and args.tabs and #args.tabs > 1 then
        local at = 1
        for i, tab in ipairs(args.tabs) do if tab.id == args.active then at = i end end
        local tab = args.tabs[(at - 1 + state.nav.tab) % #args.tabs + 1]
        Sfx.play("ui_hover", 0.75)
        state.holdPopup = nil
        args.onTab(tab.id)
        args.active = tab.id
    end
    if args.active ~= state.lastActiveTab then
        state.lastActiveTab = args.active
        state.holdPopup = nil
    end
    Gui:beginStackContainer()
    Gui:setAlignment(AlignHorizontal.Stretch, AlignVertical.Stretch)
    Gui:setAlpha(Motion.appear("station"))

    -- The page, and the log under it: its room is not the page's
    Gui:beginStackContainer()
    Gui:setAlignment(AlignHorizontal.Stretch, AlignVertical.Stretch)
    Gui:setPaddingEx(0, 0, 0, px(LogBar.height()))
    if args.front then
        Gui:beginStackContainer()
        Gui:setAlignment(AlignHorizontal.Stretch, AlignVertical.Stretch)
        Gui:setPadding(px(PAD), 0)
        Gui:setAlpha(Motion.appear("station.tab." .. tostring(args.active)))
        args.front()
        Gui:endContainer()
    else
        Gui:beginVerticalContainer()
        Gui:setAlignment(AlignHorizontal.Stretch, AlignVertical.Stretch)
        header(args)
        rule()
        tabStrip(args)
        Gui:beginStackContainer()
        Gui:setAlignment(AlignHorizontal.Stretch, AlignVertical.Top)
        Gui:setPaddingEx(px(PAD), 0, px(PAD), 0)
        rule()
        Gui:endContainer()

        Gui:beginHorizontalContainer()
        Gui:setAlignment(AlignHorizontal.Stretch, AlignVertical.Stretch)
        Gui:setPaddingEx(px(PAD), px(BODY_TOP), px(PAD), px(BODY_BOTTOM))
        Gui:setChildrenAlignment(AlignHorizontal.Left, AlignVertical.Top)
        Gui:setSpacing(px(24))
        -- each tab fades in when it is picked
        Gui:setAlpha(Motion.appear("station.tab." .. tostring(args.active)))
        if args.body then
            local w, h = Chrome.area()
            args.body(w, h)
        end
        Gui:endContainer()

        Gui:endContainer()
    end
    Gui:endContainer()
    if args.log then LogBar.draw(args.log, PAD, args.logKey) end

    -- Floating hold-to-confirm popup anchored near the cursor (clamped to window bounds),
    -- falling back to below the top-right UNDOCK button when no pointer coordinates exist.
    local holdPopup = state.holdPopup
    if holdPopup then
        local age = Motion.now() - holdPopup.at
        if age >= 2.2 then
            state.holdPopup = nil
        else
            local fade = age > 1.7 and math.max(0, (2.2 - age) / 0.5) or 1
            local padX, padY = px(12), px(6)
            if holdPopup.x and holdPopup.y then
                local win = Window:size()
                local winW, winH = win.x, win.y
                local fontSize = math.max(State.MIN_EFFECTIVE_PX, px(math.max(State.type.caption, 12)))
                local ts = State.font(F.BODY_SEMI, 12):getSize(holdPopup.text)
                local popupW = ts.z + padX * 2 + 2
                local popupH = math.max(ts.w, fontSize) + padY * 2 + 2
                local margin = 8
                local gapX = 12

                local x = holdPopup.x + gapX
                if x + popupW > winW - margin then
                    x = holdPopup.x - popupW - gapX
                end
                local y = holdPopup.y - 6
                if y + popupH > winH - margin then
                    y = winH - popupH - margin
                end
                x = math.max(margin, math.min(winW - popupW - margin, x))
                y = math.max(margin, math.min(winH - popupH - margin, y))

                Gui:beginLayerAtPos(Vec2f(x, y))
                Gui:beginStackContainer()
                Gui:setAlignment(AlignHorizontal.Left, AlignVertical.Top)
                Gui:setPadding(padX, padY)
                Gui:setBackgroundColor(EdgeStyle.alpha(EC.bgSolid, 0.96 * fade))
                Gui:setBorderWidth(1)
                Gui:setBorderColor(EdgeStyle.alpha(C.ERROR, 0.85 * fade))
                txt(holdPopup.text, F.BODY_SEMI, 12, EdgeStyle.alpha(C.ERROR, fade))
                Gui:endContainer()
                Gui:endLayer()
            else
                Gui:beginStackContainer()
                Gui:setAlignment(AlignHorizontal.Right, AlignVertical.Top)
                Gui:setMarginEx(0, px(HEADER_H - 14), px(PAD), 0)
                Gui:setPadding(padX, padY)
                Gui:setBackgroundColor(EdgeStyle.alpha(EC.bgSolid, 0.96 * fade))
                Gui:setBorderWidth(1)
                Gui:setBorderColor(EdgeStyle.alpha(C.ERROR, 0.85 * fade))
                txt(holdPopup.text, F.BODY_SEMI, 12, EdgeStyle.alpha(C.ERROR, fade))
                Gui:endContainer()
            end
        end
    end

    Gui:endContainer()
end

return Chrome
