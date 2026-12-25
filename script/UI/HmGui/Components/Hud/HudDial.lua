--- Shared circular HUD dial with external readout and keycap badge strips
--- (used by ActionBarPanel and WeaponsPanel).
---
--- Keeps the circular dial compact at 48 design pixels wide while placing
--- live numeric readouts (hit %, cooldown seconds) and keycap badges in
--- dedicated horizontal strips above and below the ring, so boosted 16-20px
--- mono text at 720p / low HUD scales never collides with the 38px arc or icon.
---
--- Hover tooltips are queued during dimmed bar rendering and flushed under
--- full group alpha (`Gui:setGroupAlpha(1)`), suppressed while `ContextMenu.isOpen()`.

local E = require("UI.HmGui.Styles.EdgeStyle")
local TooltipFrame = require("UI.HmGui.Components.Hud.TooltipFrame")
local TooltipOverlay = require("UI.HmGui.Components.Hud.TooltipOverlay")
local ContextMenu = require("UI.HmGui.Views.Gameplay.ContextMenu")

local C = E.color

local DISC_BG     = E.alpha(C.panel, 0.84)
local TRACK_COL   = E.alpha(C.white, 0.14)
local HOVER_WASH  = E.alpha(C.white, 0.09)
local HOVER_RING  = E.alpha(C.white, 0.65)
local BADGE_BG    = E.alpha(C.panel, 0.90)
local TIP_BG      = E.alpha(C.panel, 0.96)
local TIP_BORDER  = E.alpha(C.teal, 0.45)
local TIP_W       = 212

---@class (exact) HudDialTooltipSpec
---@field key? string stable HoverIntent identity key across per-frame status updates
---@field title string
---@field meta string
---@field metaColor Color
---@field hints string[]

---@class (exact) HudDialSpec
---@field size? number outer dial diameter in design pixels (default HudDial.SIZE)
---@field scale? number optional HUD scale override for strip height / mono font resolution
---@field showHoverRing? boolean whether to draw hover wash & outer ring on hover (default true)
---@field forceHoverRing? boolean always draw hover wash & outer ring (e.g. drag target)
---@field hoverRingColor? Color outer ring color when hovered or forced (default HOVER_RING)
---@field glow? number optional firing/active flash intensity in [0, 1]
---@field glowColor? Color optional flash halo color (default C.hostile)
---@field progressSweep? number clockwise progress arc sweep in degrees (0..360)
---@field progressColor? Color progress arc color
---@field progressThickness? number progress arc stroke width (default 2.8)
---@field sweepAngle? number optional moving sweep indicator start angle in degrees
---@field sweepSpan? number optional moving sweep indicator span in degrees
---@field sweepColor? Color optional moving sweep indicator color
---@field sweepThickness? number optional moving sweep indicator thickness (default 2.2)
---@field icon? Tex2D optional centered icon texture
---@field iconColor? Color optional centered icon tint color
---@field iconSize? number optional centered icon diameter (default floor(arcD * 0.64 + 0.5))
---@field key? string|nil keycap label shown in the bottom badge strip
---@field keyTextColor? Color keycap text color (default C.text)
---@field keyBorderColor? Color keycap border color (default C.dim)
---@field readout? string|nil live numeric readout shown in the top badge strip
---@field readoutColor? Color readout text color (default C.text)
---@field readoutBold? boolean use medium-weight FiraMono for readout (default false)
---@field tooltip? HudDialTooltipSpec|nil optional hover tooltip spec queued when hovered
---@field width? number the column's width (default `size`): room for `word` and `line`
---@field badge? string|nil a count on the dial's lower right ("x2")
---@field word? string|nil what it is doing, beside the keycap
---@field wordColor? Color
---@field line? string|nil a line of its own under the keycap (a weapon group's target)
---@field lineColor? Color

---@class (exact) HudDial
---@field SIZE number
---@field ARC_INSET number
---@field STRIP_GAP number
---@field STRIP_PAD_Y number
---@field stripHeight fun(scale?: number): number
---@field slotHeight fun(size?: number, scale?: number, lined?: boolean): number
---@field clearTooltip fun()
---@field queueTooltip fun(spec: HudDialTooltipSpec|nil)
---@field drawTooltip fun(spec: HudDialTooltipSpec|nil, alpha?: number)
---@field flushTooltip fun()
---@field draw fun(spec: HudDialSpec): boolean
local HudDial = {}

HudDial.SIZE = 48        -- outer dial diameter in 1080p design pixels
HudDial.ARC_INSET = 10   -- arc diameter = SIZE - ARC_INSET (38px) to prevent edge clipping
HudDial.STRIP_GAP = 2    -- vertical gap between badge strips and circular dial
HudDial.STRIP_PAD_Y = 2  -- 1px top + 1px bottom border height on badge pills

---@param color Color
---@param weight number
---@param d number diameter in design pixels
---@param from number start angle in degrees
---@param sweep number sweep angle in degrees
local function ring(color, weight, d, from, sweep)
    Gui:arc(color, weight, from, sweep)
    Gui:setFixedSize(d, d)
    Gui:setAlignment(AlignHorizontal.Center, AlignVertical.Center)
end

--- Height of a single external badge strip (readout or keycap) in design pixels,
--- dynamically sized from the active FiraMono line height so boosted 16-20px
--- text at 720p / low HUD scales never clips vertically.
---@param scale? number
---@return number
function HudDial.stripHeight(scale)
    local font = E.mono(E.type.mono, false, scale)
    return math.ceil(font:getLineHeight()) + HudDial.STRIP_PAD_Y
end

--- Composite vertical height of a dial column (readout strip + dial + keycap strip)
--- in design pixels; `lined` with the line under the keycap.
---@param size? number
---@param scale? number
---@param lined? boolean
---@return number
function HudDial.slotHeight(size, scale, lined)
    local d = size or HudDial.SIZE
    local stripH = HudDial.stripHeight(scale)
    return stripH + HudDial.STRIP_GAP + d + (HudDial.STRIP_GAP + stripH) * (lined and 2 or 1)
end

--- Clear any queued dial tooltip and dismiss an active dial tooltip immediately.
function HudDial.clearTooltip()
    TooltipOverlay.dismiss("dial")
end

--- Queue a hover tooltip to be rendered in the shared end-of-frame overlay pass.
---@param spec HudDialTooltipSpec|nil
function HudDial.queueTooltip(spec)
    if spec ~= nil then
        local key = "dial:" .. (spec.key or (spec.title .. "|" .. (spec.hints[1] or "")))
        TooltipOverlay.submit("dial", key, function(alpha)
            HudDial.drawTooltip(spec, alpha)
        end)
    end
end

--- Render a dial tooltip immediately at viewport-clamped cursor coordinates.
--- Suppressed whenever `ContextMenu.isOpen()` is true.
---@param spec HudDialTooltipSpec|nil
---@param alpha? number
function HudDial.drawTooltip(spec, alpha)
    if not spec or ContextMenu.isOpen() then return end

    local s = TooltipFrame.scale()
    local tipW = TooltipFrame.fitWidth(TIP_W, s)
    local innerW = tipW - 20

    local titleFont = TooltipFrame.font(E.type.caption, "medium", s)
    local metaFont = TooltipFrame.mono(E.type.mono, false, s)
    local hintFont = TooltipFrame.font(E.type.caption, "regular", s)
    local hints = spec.hints
    local hintCount = #hints
    -- padding (14) + border (2) + hairline (1) + gaps ((2 + hintCount) * 3) + text lines
    local tipH = 17 + (2 + hintCount) * 3
        + TooltipFrame.lineHeight(titleFont)
        + TooltipFrame.lineHeight(metaFont)
        + hintCount * TooltipFrame.lineHeight(hintFont)

    local opened = TooltipFrame.begin({
        width = tipW,
        boosted = true,
        height = tipH,
        scale = s,
        alpha = alpha,
        preferAbove = true,
        gapX = 12,
        gapY = 12,
        paddingX = 10,
        paddingY = 7,
        spacing = 3,
        bg = TIP_BG,
        borderColor = TIP_BORDER,
    })
    if not opened then return end

    Gui:text(E.truncate(spec.title, titleFont, innerW), titleFont, C.text)
    Gui:text(E.truncate(spec.meta, metaFont, innerW), metaFont, spec.metaColor)
    E.hairline(innerW)
    for i = 1, hintCount do
        Gui:text(E.truncate(hints[i], hintFont, innerW), hintFont, C.sub)
    end

    TooltipFrame.finish()
end

--- Flush via the shared end-of-frame tooltip overlay arbiter.
function HudDial.flushTooltip()
    TooltipOverlay.renderOverlay()
end

--- Draw a circular HUD dial with external top readout strip and bottom keycap
--- strip. Returns whether the cursor is over the slot column.
---@param spec HudDialSpec
---@return boolean over
function HudDial.draw(spec)
    local d = spec.size or HudDial.SIZE
    local w = spec.width or d
    local arcD = d - HudDial.ARC_INSET
    local stripH = HudDial.stripHeight(spec.scale)
    local monoFont = E.mono(E.type.mono, false, spec.scale)

    Gui:beginVerticalContainer()
    Gui:setClipping(false)
    Gui:setFixedWidth(w)
    Gui:setChildrenAlignment(AlignHorizontal.Center, AlignVertical.Center)
    Gui:setSpacing(HudDial.STRIP_GAP)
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

    -- 2. Circular dial stack (d x d, arcD = d - 10)
    Gui:beginStackContainer()
    Gui:setClipping(false)
    Gui:setFixedSize(d, d)

    -- Subtle dark circular backing disc inset cleanly inside the arc
    -- (a stroke is centred on its line: as wide as the disc is across, it leaves no hole)
    ring(DISC_BG, arcD * 0.58, arcD * 0.58, 0, 360)

    -- Hover wash and outer ring
    local showHover = spec.showHoverRing ~= false
    if spec.forceHoverRing or (over and showHover) then
        ring(HOVER_WASH, arcD * 0.58, arcD * 0.58, 0, 360)
        ring(spec.hoverRingColor or HOVER_RING, 1.6, arcD + 5, 0, 360)
    end

    -- Optional firing / active flash halo
    local glow = spec.glow or 0
    if glow > 0.02 then
        ring(E.alpha(spec.glowColor or C.hostile, 0.28 * glow), arcD * 0.40, arcD - 6, 0, 360)
    end

    -- Outer circular trough track (360 deg), inset so stroke & AA never clip
    ring(TRACK_COL, 2.2, arcD, 0, 360)

    -- Clockwise growing & filling cycle/progress arc (0 -> 360 deg from 12 o'clock)
    local progressSweep = spec.progressSweep or 0
    if progressSweep > 1.0 and spec.progressColor then
        ring(spec.progressColor, spec.progressThickness or 2.8, arcD, 0, progressSweep)
    end

    -- Optional moving sweep indicator (aiming turret or active module)
    if spec.sweepAngle ~= nil and spec.sweepSpan ~= nil and spec.sweepSpan > 0 and spec.sweepColor then
        ring(spec.sweepColor, spec.sweepThickness or 2.2, arcD, spec.sweepAngle, spec.sweepSpan)
    end

    -- Centered icon
    if spec.icon then
        local iconD = spec.iconSize or math.floor(arcD * 0.64 + 0.5)
        Gui:image(spec.icon)
        if spec.iconColor then
            Gui:setImageColor(spec.iconColor)
        end
        Gui:setFixedSize(iconD, iconD)
        Gui:setAlignment(AlignHorizontal.Center, AlignVertical.Center)
    end

    -- How many it stands for
    if spec.badge then
        Gui:beginStackContainer()
        Gui:setAlignment(AlignHorizontal.Right, AlignVertical.Bottom)
        Gui:setPadding(3, 0)
        Gui:setBackgroundColor(BADGE_BG)
        Gui:setBorderWidth(1)
        Gui:setBorderColor(spec.progressColor or C.dim)
        Gui:text(spec.badge, monoFont, C.text)
        Gui:endContainer()
    end

    Gui:endContainer()

    -- 3. Bottom keycap badge strip, and what it is doing beside it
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
        HudDial.queueTooltip(spec.tooltip)
    end

    return over
end

return HudDial
