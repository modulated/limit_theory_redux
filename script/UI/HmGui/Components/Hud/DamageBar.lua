--- A bar (shield, hull) that shows what a hit took from it: the lost piece
--- stays on the bar in white for a moment, then drains down to what is left.
--- Shots close together add up to one piece. A heavy hit makes the piece
--- swell and the bar shake, and a bar that empties flickers out.
---
--- `step` works out where it all is, `draw` draws it.

local E = require("UI.HmGui.Styles.EdgeStyle")

local C = E.color

---@class (exact) DamageBarState
---@field value number how full it is, 0 to 1
---@field tail number where the lost piece ends (`value`: there is none)
---@field seen number when it was last stepped
---@field heldFrom number when the piece on it began
---@field heldTill number when that starts to drain
---@field hitAt number the last hit
---@field heavyAt number the last heavy one
---@field emptyAt number when it ran out

---@class (exact) DamageBar
---@field HEAVY number
---@field new fun(value: number, now: number): DamageBarState
---@field step fun(bar: DamageBarState, value: number, now: number)
---@field shake fun(bar: DamageBarState): number
---@field swell fun(bar: DamageBarState, thickness: number): number
---@field jolt fun(bar: DamageBarState): number
---@field flicker fun(bar: DamageBarState): number
---@field draw fun(bar: DamageBarState, width: number, height: number, thickness: number, color: Color)
local DamageBar = {}

DamageBar.HEAVY = 0.12     -- of the whole bar, in one hit

local HIT = 0.01           -- less than this at once is wear (a beam), not a hit
local HOLD = 0.45          -- seconds a lost piece stays before it drains
local HOLD_MOST = 1.0      -- however many more hits land meanwhile
local DRAIN = 0.16         -- seconds for the piece to shrink to a third
local GONE = 0.003         -- a piece shorter than this is not drawn
local STALE = 0.5          -- unseen this long, it starts afresh
local SHAKE_TIME, SHAKE_PX = 0.3, 3
local SWELL_TIME, SWELL = 0.22, 0.27 -- (of its thickness, so two bars never meet)
local FLICKER_TIME = 0.9
local LONG_AGO = -1000

--- A bar that nothing has happened to yet.
---@param value number 0 to 1
---@param now number seconds
---@return DamageBarState
function DamageBar.new(value, now)
    return {
        value = value, tail = value, seen = now, heldFrom = LONG_AGO, heldTill = LONG_AGO,
        hitAt = LONG_AGO, heavyAt = LONG_AGO, emptyAt = LONG_AGO,
    }
end

--- Bring a bar up to `now`, when it is `value` full.
---@param bar DamageBarState
---@param value number 0 to 1
---@param now number seconds
function DamageBar.step(bar, value, now)
    value = math.max(0, math.min(1, value))
    local dt = now - bar.seen
    if dt < 0 or dt > STALE then
        -- (not on screen meanwhile: what it lost then is old news)
        bar.value, bar.tail = value, value
        bar.heldFrom, bar.heldTill = LONG_AGO, LONG_AGO
        bar.hitAt, bar.heavyAt, bar.emptyAt = LONG_AGO, LONG_AGO, LONG_AGO
    end
    bar.seen = now
    if now >= bar.heldTill then
        bar.tail = value + (bar.tail - value) * math.exp(-math.max(0, dt) / DRAIN)
    end

    local lost = bar.value - value
    if lost > 0 then
        local whole = bar.tail - bar.value < GONE
        bar.tail = math.max(bar.tail, bar.value)
        if lost >= HIT then
            if whole or now >= bar.heldTill then bar.heldFrom = now end
            bar.heldTill = math.min(now + HOLD, bar.heldFrom + HOLD_MOST)
            bar.hitAt = now
            if lost >= DamageBar.HEAVY then bar.heavyAt = now end
        end
        if value <= 0 then bar.emptyAt = now end
    end
    bar.value = value
    if bar.tail - value < GONE then bar.tail = value end
end

--- How far to the side a heavy hit has knocked it, in design pixels.
---@param bar DamageBarState
---@return number
function DamageBar.shake(bar)
    local age = bar.seen - bar.heavyAt
    if age >= SHAKE_TIME then return 0 end
    return math.sin(age * 75) * SHAKE_PX * (1 - age / SHAKE_TIME)
end

--- How far the lost piece bulges past the bar, above and below, after a
--- heavy hit, in design pixels.
---@param bar DamageBarState
---@param thickness number
---@return number
function DamageBar.swell(bar, thickness)
    local age = bar.seen - bar.heavyAt
    return age < SWELL_TIME and thickness * SWELL * (1 - age / SWELL_TIME) or 0
end

--- How far the brackets round the target jump out at a hit on it, in design
--- pixels.
---@param bar DamageBarState
---@return number
function DamageBar.jolt(bar)
    local age = bar.seen - bar.hitAt
    if age > 1 then return 0 end
    return (bar.heavyAt == bar.hitAt and 4 or 2) * math.exp(-age * 9)
end

--- How bright an emptied bar still flickers, 0 to 1.
---@param bar DamageBarState
---@return number
function DamageBar.flicker(bar)
    local age = bar.seen - bar.emptyAt
    if bar.value > 0 or age >= FLICKER_TIME then return 0 end
    return 0.75 * (1 - age / FLICKER_TIME) * (math.sin(age * 28) > 0 and 1 or 0.2)
end

--- Draw it in a box `width` x `height`, across the middle, `thickness` thick.
---@param bar DamageBarState
---@param width number
---@param height number
---@param thickness number
---@param color Color
function DamageBar.draw(bar, width, height, thickness, color)
    local dx = DamageBar.shake(bar)
    --- A stretch of it, from `from` to `to` (0 to 1).
    ---@param c Color
    ---@param from number
    ---@param to number
    ---@param weight number
    local function stretch(c, from, to, weight)
        if (to - from) * width < 0.5 then return end
        Gui:strokeBetween(c, from + dx / width, 0.5, to + dx / width, 0.5, 0, weight)
        Gui:setFixedSize(width, height)
        Gui:setAlignment(AlignHorizontal.Left, AlignVertical.Center)
    end
    Gui:beginStackContainer()
    Gui:setClipping(false)
    Gui:setFixedSize(width, height)
    stretch(C.track, 0, 1, thickness)
    local flicker = DamageBar.flicker(bar)
    if flicker > 0 then stretch(E.alpha(color, flicker), 0, 1, thickness) end
    stretch(color, 0, bar.value, thickness)
    stretch(C.white, bar.value, bar.tail, thickness + 2 + 2 * DamageBar.swell(bar, thickness))
    Gui:endContainer()
end

return DamageBar
