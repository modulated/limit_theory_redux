-- Stateful sorting, search inputs, keyboard-navigable rows, scrollable
-- lists, card strips, and list footers for StationFrame.

local EdgeStyle = require("UI.HmGui.Styles.EdgeStyle")
local RichText = require("UI.HmGui.Components.Hud.RichText")
local Sfx = require("Shared.Audio.Sfx")
local TextEntry = require("UI.HmGui.Components.TextEntry")
local ScrollBar = require("UI.HmGui.Components.ScrollBar")
local ItemTiers = require("Shared.Definitions.ItemTiers")
local ItemTooltip = require("UI.HmGui.Components.Hud.ItemTooltip")
local State = require("UI.HmGui.Views.Gameplay.StationFrame.State")
local Controls = require("UI.HmGui.Views.Gameplay.StationFrame.Controls")
local Widgets = require("UI.HmGui.Views.Gameplay.StationFrame.Widgets")

local C, F, EC = State.C, State.F, State.EC
local TEXT_SORT = State.TEXT_SORT
local state = State.state
local px = State.px
local txt, rule, clicked = Controls.txt, Controls.rule, Controls.clicked

local Lists = {}

Lists.twoLine = Widgets.twoLine

--- A list's sort (made the first time with `key` and `asc`, then kept).
---@param id string
---@param key string
---@param asc boolean|nil (default: A to Z for text keys, highest first else)
---@return StationSort
function Lists.sorter(id, key, asc)
    local s = state.sorts[id]
    if not s then
        if asc == nil then asc = TEXT_SORT[key] == true end
        s = { key = key, asc = asc }
        state.sorts[id] = s
    end
    return s
end

--- Put `rows` in `sort`'s order, in place: `by` gives each sort key's value
--- of a row (a number, or a lower-cased string); `tie` breaks ties (a name).
---@generic T
---@param rows T[]
---@param sort StationSort
---@param by table<string, fun(row: T): (number|string)>
---@param tie (fun(row: T): string)|nil
---@return T[]
function Lists.sortRows(rows, sort, by, tie)
    local get = by[sort.key]
    local n = #rows
    if not get or n < 2 then return rows end
    ---@type integer[]
    local order = {}
    ---@type (number|string)[]
    local keys = {}
    ---@type string[]
    local ties = {}
    local copy = { rows[1] }
    for i = 1, n do
        local r = rows[i]
        order[i] = i
        copy[i] = r
        keys[i] = get(r)
        if tie then ties[i] = tie(r) end
    end
    table.sort(order, function(a, b)
        local va, vb = keys[a], keys[b]
        if va == vb then
            if tie then return ties[a] < ties[b] end
            return false
        end
        if sort.asc then return va < vb end
        return va > vb
    end)
    for i = 1, n do rows[i] = copy[order[i]] end
    return rows
end

--- A one-line text box (`width` design pixels): `onTyped` hears each change
--- (TextEntry.text, in the station's look).
---@param id string
---@param value string
---@param width number
---@param onTyped fun(s: string)
---@return TextEntryField
function Lists.textField(id, value, width, onTyped)
    return TextEntry.text(id, value, {
        width = px(width),
        size = math.max(State.MIN_EFFECTIVE_PX, px(13)),
        color = C.TEXT,
        selection = C.SELECT,
    }, function(typed)
        Sfx.tick()
        onTyped(typed)
    end)
end

--- A list's search box: `hint` inside it while empty, a cross to clear it
--- (TextEntry.search, in the station's look). Returns what to look for,
--- trimmed and lower-cased ("" for everything).
---@param id string
---@param width number|nil design pixels (default 200)
---@param hint string|nil (default "Search")
---@return string
function Lists.search(id, width, hint)
    return TextEntry.search(id, {
        width = px(width or 200), height = px(28), hint = hint,
        font = State.font(F.BODY, 12),
        size = math.max(State.MIN_EFFECTIVE_PX, px(13)),
        pad = px(6),
        colors = {
            box = C.TILE, edge = C.RULE, edgeOn = C.VALUE, hint = C.DIM, text = C.TEXT,
            select = C.SELECT, cross = C.SUB, crossOn = C.TEXT,
        },
        onTyped = Sfx.tick,
    })
end

--- What a list's search box holds (as `search` returns it) without drawing
--- it: for filtering before the box is drawn.
---@param id string
---@return string
function Lists.query(id)
    return TextEntry.query(id)
end

--- Empty a list's search box.
---@param id string
function Lists.clearSearch(id)
    TextEntry.clearSearch(id)
end

--- Whether any of the texts holds `query` (from `search`; "" matches all).
---@param query string
---@param ... string|nil
---@return boolean
function Lists.matches(query, ...)
    if query == "" then return true end
    for i = 1, select("#", ...) do
        local s = select(i, ...)
        if s and s:lower():find(query, 1, true) then return true end
    end
    return false
end

--- Whether the mouse is inside the current container (as laid out last frame).
---@return boolean
local function mouseInside()
    local pos, size = Gui:containerPos(), Gui:containerSize()
    local m = Input:mouse():position()
    return m.x >= pos.x and m.y >= pos.y and m.x < pos.x + size.x and m.y < pos.y + size.y
end

--- One line of the list being drawn, counted for the keyboard's cursor (a
--- row counts itself; a line drawn without `row`, a section's head, calls
--- this): whether the cursor is on it, and whether Enter was pressed there.
---@return boolean keyed, boolean enter
function Lists.navSlot()
    local list = state.openLists[#state.openLists]
    if not list then return false, false end
    list.row = list.row + 1
    local keyed = list.keyed and state.nav.shown and list.row == list.cursor
    return keyed, keyed and state.nav.enter
end

--- Begin a table row: returns hovered, clicked. `selected` lights it (and
--- an amber bar on its left). End it with `endRow`.
---@param height number
---@param selected? boolean
---@param padX? number
---@param spacing? number
---@return boolean hovered, boolean clicked
function Lists.row(height, selected, padX, spacing)
    Gui:beginStackContainer()
    Gui:setAlignment(AlignHorizontal.Stretch, AlignVertical.Top)
    Gui:setFixedHeight(px(height))
    local hover = Gui:isMouseOver(FocusType.Mouse)
    -- An [Item] or RichText link in the row takes the hover from it: pointing
    -- at the name is still pointing at the row, and a click on it picks the row
    if not hover and (ItemTooltip.linkHeldMouse() or RichText.linkHeldMouse()) then hover = mouseInside() end
    -- On the list's scroll bar (which lies over the rows' right edge), or
    -- dragging it: the bar lights, not the row
    if ScrollBar.anyHovered() then hover = false end
    -- The keyboard's cursor, in the list with the keys
    local keyed, enter = Lists.navSlot()
    local mouseOver = hover
    if mouseOver then EdgeStyle.wantInteractCursor() end
    if keyed then
        hover = true
        Gui:setBorderWidth(1)
        Gui:setBorderColor(C.ACCENT)
    end
    Gui:setBackgroundColor(selected and C.SELECT or (hover and C.HOVER or C.NONE))
    if selected then
        Gui:beginStackContainer()
        Gui:setAlignment(AlignHorizontal.Left, AlignVertical.Stretch)
        Gui:setFixedWidth(px(3))
        Gui:setBackgroundColor(C.ACCENT)
        Gui:endContainer()
    end
    Gui:beginHorizontalContainer()
    Gui:setAlignment(AlignHorizontal.Left, AlignVertical.Center)
    Gui:setChildrenAlignment(AlignHorizontal.Left, AlignVertical.Center)
    Gui:setPadding(px(padX or 14), 0)
    Gui:setSpacing(px(spacing or 16))
    RichText.beginRow()
    if enter then
        Sfx.play("ui_click", 0.6)
        return hover, true
    end
    return hover, clicked(mouseOver)
end

function Lists.endRow()
    RichText.endRow()
    Gui:endContainer()
    Gui:endContainer()
    rule(C.ROW_RULE)
end

--- Two-line item cell with a tier-colored hoverable `[Item]` link on top
--- and a muted subtitle underneath.
---@param width number|nil design width
---@param itemOrId ItemRef|nil
---@param bottom string|nil subtitle
---@param maxChars integer|nil
---@param noIcon boolean|nil true where a badge already leads the row
function Lists.itemTwoLine(width, itemOrId, bottom, maxChars, noIcon)
    -- (no icon where a badge already leads the row)
    local ICON, GAP = noIcon and 0 or 26, noIcon and 0 or 10
    Gui:beginHorizontalContainer()
    if width then Gui:setFixedWidth(px(width)) end
    Gui:setSpacing(px(GAP))
    Gui:setChildrenAlignment(AlignHorizontal.Left, AlignVertical.Center)
    if not noIcon then Widgets.itemIcon(ItemTiers.resolveItem(itemOrId), ICON) end
    Gui:beginVerticalContainer()
    if width then Gui:setFixedWidth(px(width - ICON - GAP)) end
    Gui:setSpacing(px(1))
    ItemTooltip.link(itemOrId, { font = F.BODY_SEMI, size = px(14), maxChars = maxChars })
    if bottom and bottom ~= "" then txt(bottom, F.BODY, 12, C.DIM) end
    Gui:endContainer()
    Gui:endContainer()
end

-- Scrolling lists: the first row each list shows, moved by the wheel while
-- the cursor is over it or by dragging the scroll bar on its right edge.
local BAR_W, BAR_HIT = 4, 16 -- the scroll bar's width, and how wide a strip takes a press
local STRIP_WHEEL = 3 -- how many cards a notch of the wheel moves a row of them

--- Open a scrolling list in the container just begun: its wheel, keys and
--- scroll bar. `length` is its height (a row's width) in pixels; `across`
--- for a row of cards, which the left and right keys move along too.
--- `over`: the mouse is where the wheel moves it.
---@param id string
---@param total integer
---@param visible integer
---@param length number
---@param over boolean
---@param across? boolean
---@return integer first
local function openList(id, total, visible, length, over, across)
    local nav = state.nav
    local posState = { first = state.scrolls[id] or 1 }
    local maxFirst = math.max(1, total - visible + 1)
    if over then
        local wheel = Input:mouse():value(MouseControl.ScrollY)
        -- (a trackpad's sideways swipe moves a row too)
        if across and math.abs(wheel) <= 0.01 then wheel = -Input:mouse():value(MouseControl.ScrollX) end
        if math.abs(wheel) > 0.01 then
            local by = math.max(1, math.floor(math.abs(wheel))) * (across and math.min(STRIP_WHEEL, visible) or 1)
            posState.first = posState.first - (wheel > 0 and 1 or -1) * by
        end
    end
    -- The keys: the first list drawn has them unless another does, and the
    -- mouse moving over one gives them to it
    state.listsNow[#state.listsNow + 1] = id
    if not nav.list or (over and nav.mouseMoved) then nav.list = id end
    local keyed = nav.list == id
    local cursorState = { cursor = nav.cursor[id] or posState.first }
    local delta = across and nav.delta + nav.side or nav.delta
    if keyed and total > 0 then
        local before = cursorState.cursor
        cursorState.cursor = math.max(1, math.min(total, cursorState.cursor + delta + nav.page * visible))
        if cursorState.cursor ~= before then Sfx.play("ui_hover", 0.5, 0.03) end
        -- keep it in view
        if nav.shown and (delta ~= 0 or nav.page ~= 0) then
            if cursorState.cursor < posState.first then posState.first = cursorState.cursor end
            if cursorState.cursor > posState.first + visible - 1 then posState.first = cursorState.cursor - visible + 1 end
        end
    end
    local cursor = math.max(1, math.min(math.max(1, total), cursorState.cursor))
    nav.cursor[id] = cursor
    local first = math.max(1, math.min(posState.first, maxFirst))
    if maxFirst > 1 then
        local pos, size = Gui:containerPos(), Gui:containerSize()
        local hit = px(BAR_HIT) * Gui:containerScale()
        local x, y, w, h = pos.x + size.x - hit, pos.y, hit, size.y
        if across then x, y, w, h = pos.x, pos.y + size.y - hit, size.x, hit end
        local f = ScrollBar.drag("station:" .. id, x, y, w, h,
            (first - 1) / (maxFirst - 1), visible / total, across)
        if f then first = 1 + math.floor(f * (maxFirst - 1) + 0.5) end
    end
    state.scrolls[id] = first
    state.openLists[#state.openLists + 1] = {
        id = id, total = total, visible = visible, first = first, maxFirst = maxFirst,
        length = length, keyed = keyed, cursor = cursor, row = first - 1,
    }
    return first
end

--- Begin a list `visible` rows high (of `rowHeight`); returns the first and
--- last index to draw. End it with `endList`. With more rows than fit, a
--- scroll bar shows on its right edge.
---@param id string
---@param total integer
---@param visible integer
---@param rowHeight number
---@param resetKey? string
---@return integer first, integer last
function Lists.list(id, total, visible, rowHeight, resetKey)
    Gui:beginStackContainer()
    Gui:setAlignment(AlignHorizontal.Stretch, AlignVertical.Top)
    local height = px(visible * rowHeight)
    Gui:setFixedHeight(height)
    if resetKey ~= nil and state.scrollResetKeys[id] ~= resetKey then
        state.scrollResetKeys[id] = resetKey
        state.scrolls[id] = 1
        state.nav.cursor[id] = 1
    end
    local first = openList(id, total, visible, height, Gui:isMouseOver(FocusType.Scroll))
    Gui:beginVerticalContainer()
    Gui:setAlignment(AlignHorizontal.Stretch, AlignVertical.Top)
    return first, math.min(total, first + visible - 1)
end

local ARROW_W, ARROW_GAP = 64, 10 -- a card row's arrows, and the space to its cards

--- One end's arrow of a row of cards: which way it goes and how many cards
--- are past that end (dim, when there are none). Clicking it moves the row
--- by a page.
---@param id string the row's
---@param way integer -1 back, 1 on
---@param hidden integer how many cards are past this end
---@param page integer how many it moves by
---@param height number design px
local function stripArrow(id, way, hidden, page, height)
    local live = hidden > 0
    Gui:beginStackContainer()
    Gui:setFixedSize(px(ARROW_W), px(height))
    local hover = live and Gui:isMouseOver(FocusType.Mouse)
    Gui:setBackgroundColor(hover and EdgeStyle.alpha(EC.teal, 0.34) or (live and EdgeStyle.alpha(EC.teal, 0.16) or C.NONE))
    Gui:setBorderWidth(1)
    Gui:setBorderColor(live and C.ACCENT or C.RULE)
    Gui:beginVerticalContainer()
    Gui:setAlignment(AlignHorizontal.Center, AlignVertical.Center)
    Gui:setChildrenAlignment(AlignHorizontal.Center, AlignVertical.Center)
    Gui:setSpacing(px(8))
    Gui:beginStackContainer()
    Gui:setFixedSize(px(22), px(32))
    local x, tip = way < 0 and 1 or 0, way < 0 and 0 or 1
    Gui:triangle(live and C.ACCENT_HI or C.RULE, x, 0, tip, 0.5, x, 1, false)
    Gui:setAlignment(AlignHorizontal.Stretch, AlignVertical.Stretch)
    Gui:endContainer()
    if live then
        txt(hidden, F.BODY_SEMI, 18, C.TEXT)
        txt("more", F.BODY, 13, C.SUB)
    end
    Gui:endContainer()
    Gui:endContainer()
    if clicked(hover) then
        Sfx.play("ui_click", 0.6)
        state.scrolls[id] = math.max(1, (state.scrolls[id] or 1) + way * page) -- (openList keeps it in range)
    end
end

--- Begin a row of cards `cardW` wide across `width`; returns the first and
--- last index to draw. The wheel moves it, and where more cards than fit,
--- an arrow at each end says how many are past it and a scroll bar runs
--- along the bottom. Each card calls `navSlot`. End it with `endStrip`.
---@param id string
---@param total integer
---@param cardW number
---@param width number
---@param height number
---@param gap number
---@return integer first, integer last
function Lists.strip(id, total, cardW, width, height, gap)
    ---@type integer
    local visible = math.max(1, math.floor((width + gap) / (cardW + gap)))
    local inner = width
    local arrows = total > visible
    Gui:beginHorizontalContainer()
    Gui:setSpacing(px(ARROW_GAP))
    local over = Gui:isMouseOver(FocusType.Scroll) -- (the arrows too)
    if arrows then
        inner = width - 2 * (ARROW_W + ARROW_GAP)
        visible = math.max(1, math.floor((inner + gap) / (cardW + gap)))
        stripArrow(id, -1, math.min(state.scrolls[id] or 1, total - visible + 1) - 1, visible, height)
    end
    Gui:beginStackContainer()
    Gui:setFixedSize(px(inner), px(height))
    Gui:setClipping(true)
    local first = openList(id, total, visible, px(inner), over, true)
    Gui:beginHorizontalContainer()
    Gui:setAlignment(AlignHorizontal.Left, AlignVertical.Top)
    Gui:setSpacing(px(gap))
    -- (with one more, cut at the edge, where there is room for some of it)
    local part = inner - visible * (cardW + gap) > 24 and 1 or 0
    return first, math.min(total, first + visible - 1 + part)
end

---@param height number design px, as `strip` was given
function Lists.endStrip(height)
    Gui:endContainer()
    local l = table.remove(state.openLists)
    if l and l.maxFirst > 1 then
        ScrollBar.draw(l.length, px(BAR_W), (l.first - 1) / (l.maxFirst - 1), l.visible / l.total,
            ScrollBar.dragging("station:" .. l.id), ScrollBar.hovered("station:" .. l.id), true)
    end
    Gui:endContainer()
    if l and l.maxFirst > 1 then stripArrow(l.id, 1, l.maxFirst - l.first, l.visible, height) end
    Gui:endContainer()
end

--- End a list begun with `list`, with its scroll bar if it has more rows than fit.
function Lists.endList()
    Gui:endContainer()
    local l = table.remove(state.openLists)
    if l and l.maxFirst > 1 then
        ScrollBar.draw(px(BAR_W), l.length, (l.first - 1) / (l.maxFirst - 1), l.visible / l.total,
            ScrollBar.dragging("station:" .. l.id), ScrollBar.hovered("station:" .. l.id))
    end
    Gui:endContainer()
end

--- A line under a list saying how many more there are past it, if any
---@param total integer
---@param last integer
---@param padX? number
function Lists.more(total, last, padX)
    if total > last then
        Gui:beginStackContainer()
        Gui:setAlignment(AlignHorizontal.Stretch, AlignVertical.Top)
        Gui:setPadding(px(padX or 20), px(6))
        txt(string.format("%d more below", total - last), F.BODY, 12, C.DIM)
        Gui:setAlignment(AlignHorizontal.Center, AlignVertical.Center)
        Gui:endContainer()
    end
end

--- A total line at a panel's foot: a label on the left, a value on the right
---@param label string
---@param value string|number
---@param color? Color
function Lists.footer(label, value, color)
    rule()
    Gui:beginStackContainer()
    Gui:setAlignment(AlignHorizontal.Stretch, AlignVertical.Top)
    Gui:setPadding(px(20), px(12))
    txt(label, F.MONO, 14, C.DIM)
    Gui:setAlignment(AlignHorizontal.Left, AlignVertical.Center)
    txt(value, F.MONO, 14, color or C.VALUE)
    Gui:setAlignment(AlignHorizontal.Right, AlignVertical.Center)
    Gui:endContainer()
end

return Lists
