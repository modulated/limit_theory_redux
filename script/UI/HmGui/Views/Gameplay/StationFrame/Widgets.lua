-- Item icon atlas lookup, badges, stat tiles, progress bar, panel chrome,
-- sortable column headers, and composite layout helpers for StationFrame.

local Cache = require("Render.Cache")
local EdgeStyle = require("UI.HmGui.Styles.EdgeStyle")
local RichText = require("UI.HmGui.Components.Hud.RichText")
local Sfx = require("Shared.Audio.Sfx")
local LineIcon = require("UI.HmGui.Components.LineIcon")
local ItemIconAtlas = require("UI.HmGui.Views.Gameplay.ItemIconAtlas")
local Motion = require("UI.HmGui.Components.Motion")
local ItemTiers = require("Shared.Definitions.ItemTiers")
local State = require("UI.HmGui.Views.Gameplay.StationFrame.State")
local Format = require("UI.HmGui.Views.Gameplay.StationFrame.Format")
local Controls = require("UI.HmGui.Views.Gameplay.StationFrame.Controls")

local C, F, EC = State.C, State.F, State.EC
local TEXT_SORT = State.TEXT_SORT
local state = State.state
local px = State.px
local alpha = EdgeStyle.alpha
local txt, plainTxt, kicker = Controls.txt, Controls.plainTxt, Controls.label
local figureTxt, cell, flashed = Controls.figureTxt, Controls.cell, Controls.flashed
local rule, gap, clicked = Controls.rule, Controls.gap, Controls.clicked

local Widgets = {}

-- Packed item icon atlas (made by tools/art/item_renders.py).
--- The packed atlas texture and UV subrect `[u0, v0, u1, v1]` for an item,
--- or `nil, nil` when the item has no rendered icon in the atlas.
---@param item ItemDefinition|nil
---@return Tex2D|nil tex
---@return number[]|nil uv
function Widgets.itemTexture(item)
    if not item then return nil, nil end
    local uv = ItemIconAtlas.uvs[item.id]
    if not uv then return nil, nil end
    if state.atlasExists == nil then
        state.atlasExists = Cache.Texture ~= nil and Resource ~= nil and Resource.Exists(ResourceType.Tex2D, "item/atlas")
    end
    if not state.atlasExists then return nil, nil end
    return Cache.Texture("item/atlas", false), uv
end

local RESOURCE_GROUPS = {
    ["Ore"] = true, ["Raw Material"] = true, ["Refined Material"] = true,
    ["Gas"] = true, ["Waste"] = true,
}

--- Which icon an item gets (a LineIcon): "module", "ship", "resource" or
--- "cargo".
---@param item ItemDefinition|nil
---@return string
function Widgets.iconKind(item)
    if not item then return "cargo" end
    if item.group == "Module" or item.group == "Weapon" then return "module" end
    if item.group == "Ship Hull" or (item.group == "Structure" and item.displayName:find("Hull$")) then return "ship" end
    if RESOURCE_GROUPS[item.group] then return "resource" end
    return "cargo"
end

--- An item's picture `size` design pixels square, or its kind's line icon
--- where it has no picture.
---@param item ItemDefinition|nil
---@param size number design pixels
function Widgets.itemIcon(item, size)
    local tex, uv = Widgets.itemTexture(item)
    if tex then
        Gui:image(tex)
        if uv then
            Gui:setImageUv(uv[1], uv[2], uv[3], uv[4])
            Gui:setImageSmooth(true)
        end
        Gui:setFixedSize(px(size), px(size))
    else
        LineIcon.draw(Widgets.iconKind(item), px(size - 4), C.SUB)
    end
end

--- An item's picture in a hairline square, neutral (`iconBadge` for an item)
---@param itemOrId ItemRef|nil
---@param size number|nil design pixels (default 32)
function Widgets.itemBadge(itemOrId, size)
    local d = size or 32
    Gui:beginStackContainer()
    Gui:setFixedSize(px(d), px(d))
    Gui:setBorderWidth(1)
    Gui:setBorderColor(C.EDGE)
    Gui:setChildrenAlignment(AlignHorizontal.Center, AlignVertical.Center)
    Widgets.itemIcon(ItemTiers.resolveItem(itemOrId), d - 2)
    Gui:endContainer()
end

--- An item badge: its picture in a frame of its tier's colour
---@param item ItemDefinition|nil
---@param size? number
function Widgets.badge(item, size)
    local color = Format.itemColor(item)
    Gui:beginStackContainer()
    Gui:setFixedSize(px(size or 36), px(size or 36))
    Gui:setBackgroundColor(alpha(color, 0.14))
    Gui:setBorderWidth(1)
    Gui:setBorderColor(color)
    Gui:setChildrenAlignment(AlignHorizontal.Center, AlignVertical.Center)
    Widgets.itemIcon(item, math.floor((size or 36) * 0.9))
    Gui:endContainer()
end

--- A letter badge in a colour (a slot kind)
---@param value string|number
---@param color Color
---@param size? number
function Widgets.letter(value, color, size)
    Gui:beginStackContainer()
    Gui:setFixedSize(px(size or 32), px(size or 32))
    Gui:setBorderWidth(1)
    Gui:setBorderColor(color)
    txt(value, F.MONO_MED, 13, color)
    Gui:setAlignment(AlignHorizontal.Center, AlignVertical.Center)
    Gui:endContainer()
end

--- A kind's icon in a hairline square (what a row is: a crew, a module),
--- neutral: the icon tells the kind, not a colour.
---@param name string a LineIcon name
---@param size number|nil design pixels (default 32)
---@param color Color|nil the icon's tint (default SUB)
function Widgets.iconBadge(name, size, color)
    local d = size or 32
    Gui:beginStackContainer()
    Gui:setFixedSize(px(d), px(d))
    Gui:setBorderWidth(1)
    Gui:setBorderColor(C.EDGE)
    Gui:setChildrenAlignment(AlignHorizontal.Center, AlignVertical.Center)
    LineIcon.draw(name, px(d * 0.58), color or C.SUB)
    Gui:endContainer()
end

--- A name with a smaller line under it
---@param width number|nil
---@param top string|number
---@param bottom? string
---@param topColor? Color
---@param topFont? string
---@param align? AlignHorizontal
function Widgets.twoLine(width, top, bottom, topColor, topFont, align)
    Gui:beginVerticalContainer()
    if width then Gui:setFixedWidth(px(width)); Gui:setClipping(true) end
    if align then Gui:setChildrenAlignment(align, AlignVertical.Center) end
    Gui:setSpacing(px(1))
    txt(top, topFont or F.BODY, 14, topColor or C.TEXT)
    if bottom and bottom ~= "" then txt(bottom, F.BODY, 12, C.DIM) end
    Gui:endContainer()
end

--- Two lines of text led by a kind's icon (`twoLine` with an icon).
---@param width number|nil design width, icon included
---@param icon string a LineIcon name
---@param top string
---@param bottom string|nil
---@param topFont string|nil
function Widgets.iconLine(width, icon, top, bottom, topFont)
    local ICON, GAP = 22, 10
    Gui:beginHorizontalContainer()
    if width then Gui:setFixedWidth(px(width)) end
    Gui:setSpacing(px(GAP))
    Gui:setChildrenAlignment(AlignHorizontal.Left, AlignVertical.Center)
    LineIcon.draw(icon, px(ICON), C.SUB)
    Widgets.twoLine(width and (width - ICON - GAP) or nil, top, bottom, C.TEXT, topFont)
    Gui:endContainer()
end

--- A label over a value
---@param label string
---@param value string|number
---@param valueColor? Color
---@param align? AlignHorizontal
---@param size? number
function Widgets.stat(label, value, valueColor, align, size)
    Gui:beginVerticalContainer()
    Gui:setChildrenAlignment(align or AlignHorizontal.Left, AlignVertical.Center)
    Gui:setSpacing(px(4))
    kicker(label, C.DIM)
    figureTxt(value, F.MONO, size or 18, flashed(label, value, valueColor or C.TEXT))
    Gui:endContainer()
end

--- A tile: a label over a value, in a dark box
---@param width number|nil
---@param label string
---@param value string|number
---@param color? Color
function Widgets.tile(width, label, value, color)
    Gui:beginVerticalContainer()
    if width then Gui:setFixedWidth(px(width)) end
    Gui:setPadding(px(14), px(12))
    Gui:setSpacing(px(4))
    Gui:setBackgroundColor(C.TILE)
    Gui:setBorderWidth(1)
    Gui:setBorderColor(C.RULE)
    kicker(label, C.DIM)
    figureTxt(value, F.MONO, 18, flashed(label, value, color or C.TEXT))
    Gui:endContainer()
end

--- A bar: a share filled, in a dark trough; a change in it eases in
---@param width number|nil
---@param height number|nil
---@param frac number|nil
---@param color? Color
function Widgets.bar(width, height, frac, color)
    frac = Motion.ease(Motion.key("sf.bar"), math.max(0, math.min(1, frac or 0)))
    Gui:beginStackContainer()
    if width then Gui:setFixedWidth(px(width)) else Gui:setAlignment(AlignHorizontal.Stretch, AlignVertical.Top) end
    Gui:setFixedHeight(px(height or 4))
    Gui:setBackgroundColor(EC.track)
    if frac > 0 then
        Gui:beginStackContainer()
        Gui:setAlignment(AlignHorizontal.Left, AlignVertical.Stretch)
        Gui:setPercentWidth(math.max(0.5, frac * 100))
        Gui:setBackgroundColor(color or C.VALUE)
        Gui:endContainer()
    end
    Gui:endContainer()
end

--- Begin a panel of a fixed design size (nil: as its content); end it with
--- `endPanel`. opts: accent (an amber border), pad, spacing, fill (bg).
---@param width? number
---@param height? number
---@param opts? UIStationPanelOpts
function Widgets.panel(width, height, opts)
    opts = opts or {}
    Gui:beginVerticalContainer()
    if width then Gui:setFixedWidth(px(width)) end
    if height then Gui:setFixedHeight(px(height)) end
    Gui:setBackgroundColor(opts.fill or C.PANEL)
    if opts.accent then Gui:setBorderWidth(1); Gui:setBorderColor(C.ACCENT) end
    local pad = opts.pad
    if pad then Gui:setPadding(px(pad), px(opts.padY or pad)) end
    if opts.spacing then Gui:setSpacing(px(opts.spacing)) end
end
function Widgets.endPanel() Gui:endContainer() end

--- A panel's title bar: a heading, a note beside it, and room on the right
--- (`right`, a function drawing into it).
---@param title string
---@param note? string
---@param right? fun()
---@param size? number
function Widgets.titleBar(title, note, right, size)
    Gui:beginStackContainer()
    Gui:setAlignment(AlignHorizontal.Stretch, AlignVertical.Top)
    Gui:setPadding(px(14), px(12))
    Gui:beginHorizontalContainer()
    Gui:setAlignment(AlignHorizontal.Left, AlignVertical.Center)
    Gui:setChildrenAlignment(AlignHorizontal.Left, AlignVertical.Center)
    Gui:setSpacing(px(16))
    -- Capitals in: sentence case ("HANGAR" -> "Hangar"); a name keeps its
    -- own ("The Solaevane Concord")
    if not title:find("%l") then title = title:sub(1, 1):upper() .. title:sub(2):lower() end
    txt(title, F.BODY_SEMI, size and size - 1 or 18, C.TEXT)
    if note then txt(note, F.BODY, 13, C.DIM) end
    Gui:endContainer()
    if right then
        Gui:beginHorizontalContainer()
        Gui:setAlignment(AlignHorizontal.Right, AlignVertical.Center)
        Gui:setChildrenAlignment(AlignHorizontal.Right, AlignVertical.Center)
        Gui:setSpacing(px(8))
        right()
        Gui:endContainer()
    end
    Gui:endContainer()
    rule()
end

--- A table's column heads. cols: { { width, label, align, sortKey } }
--- When `sortState` ({ key, asc }) is passed, columns with a 4th `sortKey`
--- element are clickable and display ▲ / ▼ when active.
---@param cols UIStationColumnDef[]
---@param padX? number
---@param sortState? UISortState
function Widgets.columns(cols, padX, sortState)
    Gui:beginHorizontalContainer()
    Gui:setAlignment(AlignHorizontal.Stretch, AlignVertical.Top)
    Gui:setChildrenAlignment(AlignHorizontal.Left, AlignVertical.Center)
    Gui:setPadding(px(padX or 14), px(8))
    Gui:setSpacing(px(16))
    for _, c in ipairs(cols) do
        local sortKey = sortState and c[4]
        if sortState and sortKey then
            local active = sortState.key == sortKey
            local label = tostring(c[2]):upper() .. (active and (sortState.asc and " ▲" or " ▼") or "")
            local align = c[3] or AlignHorizontal.Left
            Gui:beginStackContainer()
            Gui:setFixedWidth(px(c[1]))
            Gui:setPadding(0, px(2))
            Gui:setChildrenAlignment(align, AlignVertical.Center)
            local hover = Gui:isMouseOver(FocusType.Mouse)
            if hover then Gui:setBackgroundColor(C.HOVER) end
            plainTxt(label, F.BODY_SEMI, State.type.label, active and C.VALUE or (hover and C.TEXT or C.DIM))
            Gui:setAlignment(align, AlignVertical.Center)
            Gui:endContainer()
            if clicked(hover) then
                Sfx.play("ui_click", 0.5)
                if sortState.key == sortKey then
                    sortState.asc = not sortState.asc
                else
                    sortState.key = sortKey
                    sortState.asc = TEXT_SORT[sortKey] == true
                end
            end
        else
            cell(c[1], tostring(c[2]):upper(), F.BODY_SEMI, State.type.label, C.DIM, c[3])
        end
    end
    Gui:endContainer()
    rule()
end

--- Text that wraps at a design width (measured, so it fills the width);
--- names in it are links
---@param width number design width
---@param value string|number
---@param size number|nil design size (14)
---@param color Color|nil
---@param font string|nil (F.BODY)
function Widgets.para(width, value, size, color, font)
    font = font or F.BODY
    local sizePx = math.max(State.MIN_EFFECTIVE_PX, px(math.max(State.type.caption, size or 14)))
    RichText.paragraph(tostring(value), font, sizePx, color or C.SUB, px(width), nil, px(3))
end

--- A compact bordered badge pill (e.g. a tier or status tag).
---@param label string
---@param color? Color
function Widgets.pill(label, color)
    local c = color or C.ACCENT
    Gui:beginStackContainer()
    Gui:setPadding(px(7), px(2))
    Gui:setBackgroundColor(alpha(c, 0.14))
    Gui:setBorderWidth(1)
    Gui:setBorderColor(c)
    -- `resolveFont` clamps design sizes below `StationFrame.type.caption` (12px).
    txt(label, F.MONO_MED, State.type.caption, c)
    Gui:setAlignment(AlignHorizontal.Center, AlignVertical.Center)
    Gui:endContainer()
end

---@class (exact) StationCalloutOpts
---@field bg? Color
---@field border? Color
---@field color? Color
---@field size? number
---@field font? string
---@field padX? number
---@field padY? number

--- A bordered callout box wrapping `text` at `width` design pixels.
---@param width number design wrap width for the text paragraph
---@param text string|number
---@param opts? StationCalloutOpts
function Widgets.callout(width, text, opts)
    local o = opts or {}
    Gui:beginHorizontalContainer()
    Gui:setPadding(px(o.padX or 12), px(o.padY or 10))
    Gui:setBackgroundColor(o.bg or C.TILE)
    Gui:setBorderWidth(1)
    Gui:setBorderColor(o.border or C.RULE)
    Widgets.para(width, text, o.size or 13, o.color or C.SUB, o.font)
    Gui:endContainer()
end

--- A fact on a line: a small label on the left, its value on the right, the
--- width of a panel's content (so every fact's value lines up on the right)
---@param width number design width
---@param label string
---@param value string
---@param color Color|nil the value's
function Widgets.pair(width, label, value, color)
    Gui:beginStackContainer()
    Gui:setFixedWidth(px(width))
    txt(tostring(label):upper(), F.BODY_SEMI, State.type.label, C.DIM)
    Gui:setAlignment(AlignHorizontal.Left, AlignVertical.Center)
    figureTxt(value, F.BODY_SEMI, 14, flashed(label, value, color or C.TEXT))
    Gui:setAlignment(AlignHorizontal.Right, AlignVertical.Center)
    Gui:endContainer()
end

--- A row of stat tiles of one width, `perRow` to a row, as many rows as it
--- takes, so their columns line up. stats: { { label, value, color } }
---@param width number design width of the whole grid
---@param stats { [1]: string, [2]: string, [3]?: Color|nil }[]
---@param perRow integer
function Widgets.tiles(width, stats, perRow)
    local gapW = 12
    -- A tile's border sits outside its fixed width: a pixel each side
    local tileW = math.floor((width - gapW * (perRow - 1)) / perRow - 2 / state.u)
    Gui:beginVerticalContainer()
    Gui:setSpacing(px(gapW))
    for start = 1, #stats, perRow do
        Gui:beginHorizontalContainer()
        Gui:setSpacing(px(gapW))
        for i = start, math.min(#stats, start + perRow - 1) do
            Widgets.tile(tileW, stats[i][1], stats[i][2], stats[i][3])
        end
        Gui:endContainer()
    end
    Gui:endContainer()
end

--- A panel's body: padded, stacked, the panel's width less its padding
--- (`StationFrame.BODY_PAD` each side). End it with `endBody`.
Widgets.BODY_PAD = 24
---@param spacing number|nil
function Widgets.body(spacing)
    Gui:beginVerticalContainer()
    Gui:setAlignment(AlignHorizontal.Stretch, AlignVertical.Top)
    Gui:setPadding(px(Widgets.BODY_PAD), px(18))
    Gui:setSpacing(px(spacing or 14))
end
function Widgets.endBody() Gui:endContainer() end

--- A figure inline, for a title bar's right side: a small label, its value
---@param label string
---@param value string
---@param color Color|nil the value's
function Widgets.figure(label, value, color)
    Gui:beginHorizontalContainer()
    Gui:setChildrenAlignment(AlignHorizontal.Left, AlignVertical.Center)
    Gui:setSpacing(px(6))
    kicker(label, C.DIM)
    figureTxt(value, F.BODY_SEMI, 13, flashed(label, value, color or C.TEXT))
    Gui:endContainer()
    gap(10, 1)
end

--- A section's heading inside a panel's body: a title, and a note after it
---@param title string sentence case
---@param note string|nil
function Widgets.heading(title, note)
    Gui:beginHorizontalContainer()
    Gui:setChildrenAlignment(AlignHorizontal.Left, AlignVertical.Center)
    Gui:setSpacing(px(12))
    txt(title, F.BODY_SEMI, 15, C.TEXT)
    if note then txt(note, F.BODY, 13, C.DIM) end
    Gui:endContainer()
end

--- Design widths of `n` buttons side by side with a gap that, borders and
--- all, fill exactly `width` (the last takes what rounding leaves)
---@param width number design width
---@param n integer
---@param gapWidth number|nil design gap (10)
---@return number[]
function Widgets.split(width, n, gapWidth)
    gapWidth = gapWidth or 10
    -- A button's border sits outside its fixed width: a pixel each side
    local edge = 2 / state.u
    local each = math.floor((width - gapWidth * (n - 1)) / n - edge)
    ---@type number[]
    local out = {}
    for i = 1, n do out[i] = each end
    out[n] = width - gapWidth * (n - 1) - (each + edge) * (n - 1) - edge
    return out
end

--- What an empty list says: a line on what is missing and a hint at how
--- to fill it, padded into the list's space
---@param width number|nil design width of the panel (default 520)
---@param title string
---@param hint string|nil
---@param icon string|nil a LineIcon name, dim beside it
function Widgets.empty(width, title, hint, icon)
    local w = width or 520
    Gui:beginHorizontalContainer()
    Gui:setPadding(px(24), px(22))
    Gui:setSpacing(px(14))
    Gui:setChildrenAlignment(AlignHorizontal.Left, AlignVertical.Top)
    if icon then
        Gui:beginStackContainer()
        Gui:setChildrenAlignment(AlignHorizontal.Center, AlignVertical.Center)
        LineIcon.draw(icon, px(26), C.DASH)
        Gui:endContainer()
    end
    Gui:beginVerticalContainer()
    Gui:setSpacing(px(6))
    txt(title, F.BODY_SEMI, 15, C.SUB)
    if hint then Widgets.para(w - 48 - (icon and 40 or 0), hint, 13, C.DIM) end
    Gui:endContainer()
    Gui:endContainer()
end

return Widgets
