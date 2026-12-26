--- One slot of the action bar (used by ActionBarPanel and WeaponsPanel; its
--- brackets also by TargetsPanel): an
--- icon in a square of corner brackets, with an external readout and keycap
--- badge strips.
---
--- The brackets are the gauge, and every move they make says something:
---   `frameFill`    how far each corner's arms reach along the sides: 0 only
---                  the corners, 1 a closed square (time left, or a recharge)
---   `frameSpread`  how far the corners stand off: they close in on the icon
---                  as a gun takes aim, and jump out at a shot
---
--- Live numbers (hit %, seconds) and keycaps have strips of their own above
--- and below, so boosted 16-20px mono text at 720p / low HUD scales never
--- collides with the brackets or the icon.
---
--- Hover tooltips are queued during dimmed bar rendering and flushed under
--- full group alpha (`Gui:setGroupAlpha(1)`), suppressed while `ContextMenu.isOpen()`.

local E = require("UI.HmGui.Styles.EdgeStyle")
local TooltipFrame = require("UI.HmGui.Components.Hud.TooltipFrame")
local TooltipOverlay = require("UI.HmGui.Components.Hud.TooltipOverlay")
local ContextMenu = require("UI.HmGui.Views.Gameplay.ContextMenu")

local C = E.color

local BACK_BG     = E.alpha(C.panel, 0.62)
local TROUGH_COL  = E.alpha(C.white, 0.12)
local HOVER_WASH  = E.alpha(C.white, 0.09)
local HOVER_FRAME = E.alpha(C.white, 0.65)
local BADGE_BG    = E.alpha(C.panel, 0.90)
local TIP_BG      = E.alpha(C.panel, 0.96)
local TIP_BORDER  = E.alpha(C.teal, 0.45)
local TIP_MIN_W   = 212
local TIP_MAX_W   = 320
local TIP_PAD_X   = 10
local TIP_PAD_Y   = 7
local TIP_SPACING = 3
local TIP_BORDER_W = 1

---@class (exact) HudSlotTooltipSpec
---@field key? string stable HoverIntent identity key across per-frame status updates
---@field title string
---@field meta string
---@field metaColor Color
---@field hints string[]

---@class (exact) HudSlotSpec
---@field size? number outer slot width in design pixels (default HudSlot.SIZE)
---@field scale? number optional HUD scale override for strip height / mono font resolution
---@field showHover? boolean whether to light the slot on hover (default true)
---@field forceHover? boolean always light it (e.g. drag target)
---@field hoverColor? Color the outer frame's color when lit (default HOVER_FRAME)
---@field glow? number optional firing/locking flash intensity in [0, 1]
---@field glowColor? Color optional flash color (default C.hostile)
---@field frameColor? Color the brackets' color (none: no brackets)
---@field frameFill? number how closed the square is, 0 (corners) to 1 (default 0)
---@field frameSpread? number how far off the resting place the corners are, in design pixels (default 0)
---@field frameThickness? number bracket stroke width (default 1.8)
---@field frameTrough? boolean a faint closed square under the brackets (a gauge is running)
---@field icon? Tex2D optional centered icon texture
---@field iconColor? Color optional centered icon tint color
---@field iconSize? number optional centered icon diameter (default floor(frame * 0.64 + 0.5))
---@field key? string|nil keycap label shown in the bottom badge strip
---@field keyTextColor? Color keycap text color (default C.text)
---@field keyBorderColor? Color keycap border color (default C.dim)
---@field readout? string|nil live numeric readout shown in the top badge strip
---@field readoutColor? Color readout text color (default C.text)
---@field readoutBold? boolean use medium-weight FiraMono for readout (default false)
---@field tooltip? HudSlotTooltipSpec|nil optional hover tooltip spec queued when hovered
---@field width? number the column's width (default `size`): room for `word` and `line`
---@field word? string|nil what it is doing, beside the keycap
---@field wordColor? Color
---@field line? string|nil a line of its own under the keycap (a weapon group's target)
---@field lineColor? Color

---@class (exact) HudSlot
---@field SIZE number
---@field FRAME_INSET number
---@field CORNER number
---@field arm fun(half: number, fill: number): number
---@field STRIP_GAP number
---@field STRIP_PAD_Y number
---@field brackets fun(color: Color, weight: number, d: number, half: number, arm: number)
---@field stripHeight fun(scale?: number): number
---@field slotHeight fun(size?: number, scale?: number, lined?: boolean): number
---@field clearTooltip fun()
---@field queueTooltip fun(spec: HudSlotTooltipSpec|nil)
---@field drawTooltip fun(spec: HudSlotTooltipSpec|nil, alpha?: number)
---@field flushTooltip fun()
---@field draw fun(spec: HudSlotSpec): boolean
local HudSlot = {}

HudSlot.SIZE = 48        -- outer slot width in 1080p design pixels
HudSlot.FRAME_INSET = 10 -- the square at rest = SIZE - FRAME_INSET (38px): room to spread and for the count
HudSlot.CORNER = 5       -- how long a corner's arms are at the least
HudSlot.STRIP_GAP = 2    -- vertical gap between badge strips and the slot
HudSlot.STRIP_PAD_Y = 2  -- 1px top + 1px bottom border height on badge pills

--- How long each corner's arms are: from a bare corner to half a side, where
--- they meet and close the square.
---@param half number half the square's side
---@param fill number 0 to 1
---@return number
function HudSlot.arm(half, fill)
    local least = math.min(HudSlot.CORNER, half)
    return least + (half - least) * math.max(0, math.min(1, fill))
end

--- A straight stroke in the slot, in design pixels from its middle.
---@param color Color
---@param weight number
---@param d number the slot's width
---@param x0 number
---@param y0 number
---@param x1 number
---@param y1 number
local function stroke(color, weight, d, x0, y0, x1, y1)
    Gui:strokeBetween(color, 0.5 + x0 / d, 0.5 + y0 / d, 0.5 + x1 / d, 0.5 + y1 / d, 0, weight)
    Gui:setFixedSize(d, d)
    Gui:setAlignment(AlignHorizontal.Center, AlignVertical.Center)
end

--- Four corners of a square, their arms `arm` long.
---@param color Color
---@param weight number
---@param d number the slot's width
---@param half number half the square's side
---@param arm number
function HudSlot.brackets(color, weight, d, half, arm)
    local lap = weight * 0.5
    for sx = -1, 1, 2 do
        for sy = -1, 1, 2 do
            local x, y = sx * half, sy * half
            -- (one arm has the corner, the other starts beside it: a see-through color isn't laid on twice)
            stroke(color, weight, d, x + sx * lap, y, x - sx * arm, y)
            if arm > lap then stroke(color, weight, d, x, y - sy * lap, x, y - sy * arm) end
        end
    end
end

--- A filled square in the slot's middle.
---@param color Color
---@param side number
local function plate(color, side)
    Gui:beginStackContainer()
    Gui:setFixedSize(side, side)
    Gui:setAlignment(AlignHorizontal.Center, AlignVertical.Center)
    Gui:setBackgroundColor(color)
    Gui:endContainer()
end

--- Height of a single external badge strip (readout or keycap) in design pixels,
--- dynamically sized from the active FiraMono line height so boosted 16-20px
--- text at 720p / low HUD scales never clips vertically.
---@param scale? number
---@return number
function HudSlot.stripHeight(scale)
    local font = E.mono(E.type.mono, false, scale)
    return math.ceil(font:getLineHeight()) + HudSlot.STRIP_PAD_Y
end

--- Composite vertical height of a slot column (readout strip + slot + keycap strip)
--- in design pixels; `lined` with the line under the keycap.
---@param size? number
---@param scale? number
---@param lined? boolean
---@return number
function HudSlot.slotHeight(size, scale, lined)
    local d = size or HudSlot.SIZE
    local stripH = HudSlot.stripHeight(scale)
    return stripH + HudSlot.STRIP_GAP + d + (HudSlot.STRIP_GAP + stripH) * (lined and 2 or 1)
end

--- Clear any queued slot tooltip and dismiss an active one immediately.
function HudSlot.clearTooltip()
    TooltipOverlay.dismiss("slot")
end

--- Queue a hover tooltip to be rendered in the shared end-of-frame overlay pass.
---@param spec HudSlotTooltipSpec|nil
function HudSlot.queueTooltip(spec)
    if spec ~= nil then
        local key = "slot:" .. (spec.key or (spec.title .. "|" .. (spec.hints[1] or "")))
        TooltipOverlay.submit("slot", key, function(alpha)
            HudSlot.drawTooltip(spec, alpha)
        end)
    end
end

--- Render a slot tooltip immediately at viewport-clamped cursor coordinates.
--- Suppressed whenever `ContextMenu.isOpen()` is true.
---@param spec HudSlotTooltipSpec|nil
---@param alpha? number
function HudSlot.drawTooltip(spec, alpha)
    if not spec or ContextMenu.isOpen() then return end

    local s = TooltipFrame.scale()
    local minW = TooltipFrame.fitWidth(TIP_MIN_W, s)
    local maxW = TooltipFrame.fitWidth(TIP_MAX_W, s)

    local titleFont = TooltipFrame.font(E.type.caption, "medium", s)
    local metaFont = TooltipFrame.mono(E.type.mono, false, s)
    local hintFont = TooltipFrame.font(E.type.caption, "regular", s)
    local hints = spec.hints

    local padW = (TIP_PAD_X + TIP_BORDER_W) * 2
    local contentW = math.max(
        TooltipFrame.textWidth(titleFont, spec.title),
        TooltipFrame.textWidth(metaFont, spec.meta)
    )
    for i = 1, #hints do
        local hw = TooltipFrame.textWidth(hintFont, hints[i])
        if hw > contentW then contentW = hw end
    end

    local tipW = math.max(minW, math.min(maxW, math.ceil(contentW) + padW))
    local innerW = math.max(1, tipW - padW)

    ---@type string[]
    local wrappedHints = {}
    for i = 1, #hints do
        local lines = TooltipFrame.wrapText(hints[i], hintFont, innerW)
        for j = 1, #lines do
            wrappedHints[#wrappedHints + 1] = lines[j]
        end
    end

    local wrappedCount = #wrappedHints
    local chromeH = (TIP_PAD_Y + TIP_BORDER_W) * 2
    local tipH = chromeH
        + TooltipFrame.lineHeight(titleFont)
        + TooltipFrame.lineHeight(metaFont)
    if wrappedCount > 0 then
        -- hairline (1) + gaps ((2 + wrappedCount) * TIP_SPACING) + wrapped hint lines
        tipH = tipH + 1 + (2 + wrappedCount) * TIP_SPACING + wrappedCount * TooltipFrame.lineHeight(hintFont)
    else
        tipH = tipH + TIP_SPACING
    end
    tipH = math.ceil(tipH)

    local opened = TooltipFrame.begin({
        width = tipW,
        boosted = true,
        height = tipH,
        scale = s,
        alpha = alpha,
        preferAbove = true,
        gapX = 12,
        gapY = 12,
        paddingX = TIP_PAD_X,
        paddingY = TIP_PAD_Y,
        spacing = TIP_SPACING,
        bg = TIP_BG,
        borderColor = TIP_BORDER,
        borderWidth = TIP_BORDER_W,
    })
    if not opened then return end

    Gui:text(E.truncate(spec.title, titleFont, innerW), titleFont, C.text)
    Gui:text(E.truncate(spec.meta, metaFont, innerW), metaFont, spec.metaColor)
    if wrappedCount > 0 then
        E.hairline(innerW)
        for i = 1, wrappedCount do
            Gui:text(wrappedHints[i], hintFont, C.sub)
        end
    end

    TooltipFrame.finish()
end

--- Flush via the shared end-of-frame tooltip overlay arbiter.
function HudSlot.flushTooltip()
    TooltipOverlay.renderOverlay()
end

--- Draw a slot with its readout strip above and keycap strip below. Returns whether the cursor is over the slot column.
---@param spec HudSlotSpec
---@return boolean over
function HudSlot.draw(spec)
    local d = spec.size or HudSlot.SIZE
    local w = spec.width or d
    local side = d - HudSlot.FRAME_INSET
    local stripH = HudSlot.stripHeight(spec.scale)
    local monoFont = E.mono(E.type.mono, false, spec.scale)

    Gui:beginVerticalContainer()
    Gui:setClipping(false)
    Gui:setFixedWidth(w)
    Gui:setChildrenAlignment(AlignHorizontal.Center, AlignVertical.Center)
    Gui:setSpacing(HudSlot.STRIP_GAP)
    local over = Gui:isMouseOver(FocusType.Mouse)

    -- 1. Top readout strip (always reserves stripH for uniform row alignment)
    Gui:beginStackContainer()
    Gui:setClipping(false)
    Gui:setFixedSize(d, stripH)
    Gui:setChildrenAlignment(AlignHorizontal.Center, AlignVertical.Center)
    if spec.readout and spec.readout ~= "" then
        local readoutFont = spec.readoutBold and E.mono(E.type.mono, true, spec.scale) or monoFont
        local readoutCol = spec.readoutColor or C.text
        Gui:beginStackContainer()
        Gui:setAlignment(AlignHorizontal.Center, AlignVertical.Center)
        Gui:setPadding(3, 0)
        Gui:setBackgroundColor(BADGE_BG)
        Gui:setBorderWidth(1)
        Gui:setBorderColor(E.alpha(readoutCol, 0.55))
        Gui:text(spec.readout, readoutFont, readoutCol)
        Gui:endContainer()
    end
    Gui:endContainer()

    -- 2. The slot (d x d), in the middle of the column
    Gui:beginStackContainer()
    Gui:setClipping(false)
    Gui:setFixedSize(w, d)
    Gui:beginStackContainer()
    Gui:setClipping(false)
    Gui:setFixedSize(d, d)
    Gui:setAlignment(AlignHorizontal.Center, AlignVertical.Center)

    -- A dark plate, so the icon reads against anything behind it
    plate(BACK_BG, side)

    -- Hover wash and outer frame
    if spec.forceHover or (over and spec.showHover ~= false) then
        plate(HOVER_WASH, side)
        local lit = side * 0.5 + 3.5
        HudSlot.brackets(spec.hoverColor or HOVER_FRAME, 1.2, d, lit, lit)
    end

    -- Optional firing / locking flash
    local glow = spec.glow or 0
    if glow > 0.02 then
        plate(E.alpha(spec.glowColor or C.hostile, 0.26 * math.min(1, glow)), side - 4)
    end

    -- The brackets
    if spec.frameTrough then
        HudSlot.brackets(TROUGH_COL, 1.6, d, side * 0.5, side * 0.5)
    end
    if spec.frameColor then
        local half = side * 0.5 + (spec.frameSpread or 0)
        HudSlot.brackets(spec.frameColor, spec.frameThickness or 1.8, d, half, HudSlot.arm(half, spec.frameFill or 0))
    end

    -- Centered icon
    if spec.icon then
        local iconD = spec.iconSize or math.floor(side * 0.64 + 0.5)
        Gui:image(spec.icon)
        if spec.iconColor then
            Gui:setImageColor(spec.iconColor)
        end
        Gui:setFixedSize(iconD, iconD)
        Gui:setAlignment(AlignHorizontal.Center, AlignVertical.Center)
    end

    Gui:endContainer()

    Gui:endContainer()

    -- 3. Bottom keycap badge strip, and a word beside it
    Gui:beginHorizontalContainer()
    Gui:setClipping(false)
    Gui:setFixedHeight(stripH)
    Gui:setChildrenAlignment(AlignHorizontal.Center, AlignVertical.Center)
    Gui:setSpacing(5)
    if spec.key and spec.key ~= "" then
        Gui:beginStackContainer()
        Gui:setPadding(3, 0)
        Gui:setBackgroundColor(BADGE_BG)
        Gui:setBorderWidth(1)
        Gui:setBorderColor(spec.keyBorderColor or C.dim)
        Gui:text(spec.key, monoFont, spec.keyTextColor or C.text)
        Gui:endContainer()
    end
    if spec.word then
        Gui:text(spec.word, E.font(E.type.caption, "regular", spec.scale), spec.wordColor or C.sub)
    end
    Gui:endContainer()

    -- 4. A line of its own
    if spec.line then
        local font = E.font(E.type.caption, "regular", spec.scale)
        Gui:beginStackContainer()
        Gui:setClipping(false)
        Gui:setFixedSize(w, stripH)
        Gui:setChildrenAlignment(AlignHorizontal.Center, AlignVertical.Center)
        Gui:text(E.truncate(spec.line, font, w), font, spec.lineColor or C.sub)
        Gui:endContainer()
    end

    Gui:endContainer()

    if over and spec.tooltip then
        HudSlot.queueTooltip(spec.tooltip)
    end

    return over
end

return HudSlot
