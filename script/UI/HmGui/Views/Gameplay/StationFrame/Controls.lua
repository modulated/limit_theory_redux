-- Low-level drawing primitives and interactive controls (button, segmented,
-- filters, chip, stepper, hold-to-confirm, and action failure feedback).

local EdgeStyle = require("UI.HmGui.Styles.EdgeStyle")
local RichText = require("UI.HmGui.Components.Hud.RichText")
local Sfx = require("Shared.Audio.Sfx")
local Motion = require("UI.HmGui.Components.Motion")
local ScrollBar = require("UI.HmGui.Components.ScrollBar")
local State = require("UI.HmGui.Views.Gameplay.StationFrame.State")
local Format = require("UI.HmGui.Views.Gameplay.StationFrame.Format")

local C, F, EC = State.C, State.F, State.EC
local UNITS = State.UNITS
local state = State.state
local px = State.px
local resolveFont = State.font
local alpha = EdgeStyle.alpha

local Controls = {}

--- Text in a font at a design size (or semantic role from `StationFrame.type`).
--- (names in it -- systems, stations, factions, items -- are links: RichText)
---@param value string|number
---@param name string the font
---@param size number|string
---@param color Color|nil
local function txt(value, name, size, color)
    RichText.text(value, resolveFont(name, size), color or C.TEXT)
end
Controls.txt = txt

--- Plain text in a font at a design size (no RichText link parsing).
--- Used for interactive controls so matched terms do not steal hover or clicks.
---@param value string|number
---@param name string the font
---@param size number|string
---@param color Color|nil
local function plainTxt(value, name, size, color)
    Gui:text(tostring(value), resolveFont(name, size), color or C.TEXT)
end
Controls.plainTxt = plainTxt

--- A small upper-case label: what a value or a section is
---@param value string
---@param color Color|nil
function Controls.label(value, color)
    txt(tostring(value):upper(), F.BODY_SEMI, State.type.label, color or C.DIM)
end

--- A figure and its unit ("9,500 cr", "+12.5k cr", "40 u", "1.2M m³"):
--- the number, then the unit. Nil for any other text.
---@param value string|number
---@return string|nil number, string|nil unit
local function splitUnit(value)
    if type(value) ~= "string" then return nil, nil end
    local num, unit = value:match("^([%+%-]?%d[%d,%.]*[kMB%%]?)%s+(%S+)$")
    if not num or not UNITS[unit] then return nil, nil end
    return num, unit
end

--- A figure in a font at a design size: its unit, if it has one, smaller
--- and dim after it (`splitUnit`); any other text as it is.
---@param value string|number
---@param name string the font
---@param size number
---@param color Color|nil
local function figureTxt(value, name, size, color)
    local num, unit = splitUnit(value)
    if not num or not unit then
        txt(value, name, size, color)
        return
    end
    Gui:beginHorizontalContainer()
    Gui:setChildrenAlignment(AlignHorizontal.Left, AlignVertical.Bottom)
    Gui:setSpacing(px(math.max(2, size * 0.25)))
    txt(num, name, size, color)
    txt(unit, F.BODY, math.max(State.type.caption, math.floor(size * 0.72 + 0.5)), C.DIM)
    Gui:endContainer()
end
Controls.figureTxt = figureTxt

--- Text in a box of a fixed design width, aligned in it; a figure's unit
--- shows dim after it (`figureTxt`).
---@param width number
---@param value string|number
---@param name string
---@param size number
---@param color? Color
---@param align? AlignHorizontal
function Controls.cell(width, value, name, size, color, align)
    Gui:beginStackContainer()
    Gui:setFixedWidth(px(width))
    Gui:setClipping(true)
    figureTxt(value, name, size, color)
    Gui:setAlignment(align or AlignHorizontal.Left, AlignVertical.Center)
    Gui:endContainer()
end

--- `color`, lit for a moment when `value` changes (keyed by `label`)
---@param label string
---@param value number|string|boolean|nil
---@param color Color
---@return Color
function Controls.flashed(label, value, color)
    local k = Motion.flash(Motion.key("sf." .. tostring(label)), value)
    return Motion.mix(color, C.ACCENT_HI, k * 0.85)
end

--- A horizontal rule as wide as its parent
---@param color? Color
---@param thickness? number
function Controls.rule(color, thickness)
    Gui:beginStackContainer()
    Gui:setAlignment(AlignHorizontal.Stretch, AlignVertical.Top)
    Gui:setFixedHeight(thickness or 1)
    Gui:setBackgroundColor(color or C.RULE)
    Gui:endContainer()
end

--- A gap
---@param w? number
---@param h? number
function Controls.gap(w, h)
    Gui:beginStackContainer()
    Gui:setFixedSize(px(w or 1), px(h or 1))
    Gui:endContainer()
end

-- A button's flash as it is pressed (Motion.press)
local PRESS_FILL = EC.pressFill
local PRESS_EDGE = EC.pressEdge

--- Whether the last-begun box was clicked (call right after beginning it)
---@param hover boolean
---@return boolean
local function clicked(hover)
    -- (not through a scroll bar: a press on one is the bar's)
    return hover and Input:mouse():isPressed(MouseControl.Left) and not ScrollBar.anyHovered()
end
Controls.clicked = clicked

--- How far a hold has come, as a fill over part of the current container
--- (sized as laid out last frame).
---@param progress number 0..1
---@param color Color
---@param up boolean it rises from the bottom, else it runs left to right
local function holdFill(progress, color, up)
    local size = Gui:containerSize()
    local w, h = size.x / Gui:containerScale(), size.y / Gui:containerScale()
    Gui:beginStackContainer()
    Gui:setFixedSize(up and w or w * progress, up and h * progress or h)
    Gui:setPosition(0, up and h * (1 - progress) or 0)
    Gui:setBackgroundColor(color)
    Gui:endContainer()
end

--- A key cap: `key` in mono in a hairline box (the shortcut beside what it
--- does). It fills up as the key is held (`progress`, 0..1).
---@param key string
---@param size number|nil
---@param progress number|nil
---@param fill Color|nil
function Controls.keycap(key, size, progress, fill)
    local held = (progress or 0) > 0
    Gui:beginStackContainer()
    Gui:setPadding(px(5), px(1))
    Gui:setBorderWidth(1)
    Gui:setBorderColor(held and (fill or C.ACCENT) or C.DASH)
    if held then holdFill(progress or 0, alpha(fill or C.ACCENT, 0.45), true) end
    txt(key, F.MONO, size or State.type.mono, held and C.TEXT or C.DIM)
    Gui:setAlignment(AlignHorizontal.Center, AlignVertical.Center)
    Gui:endContainer()
end

-- Failed actions: the reason shows in red beside the button that was
-- clicked, for a few seconds. Buttons are told apart by their order in
-- the frame and their label.
local FAIL_SECONDS = 4.5

--- Show `text` in red next to the button clicked this frame (if any).
---@param text string
function Controls.failed(text)
    if state.lastClick and state.lastClick.frame == state.frameNo then
        Sfx.play("ui_error", 0.7, 0.15)
        state.failure = { index = state.lastClick.index, label = state.lastClick.label, text = text, at = TimeStamp.Now() }
    end
end

---@param index integer
---@param label string
---@return string|nil
local function failureFor(index, label)
    local failure = state.failure
    if not failure or failure.index ~= index or failure.label ~= label then return nil end
    if TimeStamp.Now():getDifference(failure.at) > FAIL_SECONDS then
        state.failure = nil
        return nil
    end
    return failure.text
end

--- How far a hold button is held (0..1), and whether it went off this
--- frame. A press starts it, letting go or leaving the button stops it.
---@param key string
---@param hover boolean
---@return number progress, boolean fired, boolean tapped let go early
local function holdState(key, hover)
    local mouse = Input:mouse()
    if hover and mouse:isPressed(MouseControl.Left) then
        state.holding = { key = key, at = Motion.now(), fired = false }
        Sfx.play("ui_click", 0.4)
    end
    local holding = state.holding
    if not holding or holding.key ~= key then return 0, false, false end
    if not mouse:isDown(MouseControl.Left) or not hover then
        local early = not holding.fired
        state.holding = nil
        return 0, false, early
    end
    if holding.fired then return 1, false, false end
    local held = (Motion.now() - holding.at) / Config.ui.general.holdToConfirm
    if held >= 1 then
        holding.fired = true
        return 1, true, false
    end
    return held, false, false
end

--- A button. opts: kind ("primary", "outline", "on", "danger", or plain),
--- width, height, size, enabled, hold (hold-to-confirm), popupHold (floating
--- hold hint; defaults to true when `hold` is set unless explicitly false).
--- Returns whether clicked (or held through). All-caps labels use sentence case.
---@param label string
---@param opts? UIStationButtonOpts
---@return boolean
function Controls.button(label, opts)
    opts = opts or {}
    local enabled = opts.enabled ~= false
    local usePopupHold = opts.popupHold == true or (opts.hold == true and opts.popupHold ~= false)
    state.buttonNo = state.buttonNo + 1
    local index = state.buttonNo
    local why = not usePopupHold and failureFor(index, label) or nil
    if why then
        Gui:beginHorizontalContainer()
        Gui:setSpacing(px(12))
    end
    Gui:beginStackContainer()
    if opts.width then Gui:setFixedWidth(px(opts.width)) end
    Gui:setFixedHeight(px(opts.height or 34))
    ---@type number
    local pad = opts.pad ~= nil and math.max(0, opts.pad)
        or (opts.width and math.min(14, math.max(0, math.floor(opts.width / 8))) or 14)
    if opts.pad ~= nil and opts.width then pad = math.min(pad, math.max(0, math.floor((opts.width - 1) / 2))) end
    Gui:setPadding(px(pad), 0)
    local hover = enabled and Gui:isMouseOver(FocusType.Mouse) and not ScrollBar.anyHovered()
    -- Pressed: it lights up, and pulses brighter as it is clicked
    local glow = enabled and Motion.press("sf.button|" .. label, hover and not opts.hold) or 0
    ---@type Color
    local color
    if opts.kind == "primary" then
        Gui:setBackgroundColor(enabled and Motion.mix(hover and alpha(EC.teal, 0.34) or alpha(EC.teal, 0.20), PRESS_FILL, glow) or C.SELECT)
        Gui:setBorderWidth(1)
        Gui:setBorderColor(enabled and Motion.mix(hover and C.ACCENT_HI or C.ACCENT, PRESS_EDGE, glow) or C.RULE)
        color = enabled and C.TEXT or C.DIM
    elseif opts.kind == "outline" then
        Gui:setBackgroundColor(enabled and Motion.mix(hover and C.SELECT or C.NONE, PRESS_FILL, glow) or C.NONE)
        Gui:setBorderWidth(1)
        Gui:setBorderColor(enabled and Motion.mix(hover and C.ACCENT_HI or C.ACCENT, PRESS_EDGE, glow) or C.RULE)
        color = enabled and C.ACCENT or C.DIM
    elseif opts.kind == "danger" then
        Gui:setBackgroundColor(enabled and Motion.mix(hover and alpha(C.ERROR, 0.24) or alpha(C.ERROR, 0.10), alpha(C.ERROR, 0.45), glow) or C.NONE)
        Gui:setBorderWidth(1)
        Gui:setBorderColor(enabled and Motion.mix(hover and C.ERROR or alpha(C.ERROR, 0.65), C.ERROR, glow) or C.RULE)
        color = enabled and C.ERROR or C.DIM
    else
        local on = opts.kind == "on"
        Gui:setBackgroundColor(Motion.mix((on or hover) and C.SELECT or C.NONE, PRESS_FILL, glow * 0.8))
        Gui:setBorderWidth(1)
        Gui:setBorderColor(Motion.mix((on and enabled) and C.ACCENT or C.DASH, PRESS_EDGE, glow))
        color = not enabled and C.DIM or (on and C.ACCENT or C.TEXT)
    end
    ---@param size number
    local function labelText(size)
        local font = opts.font or F.BODY_SEMI
        local text = opts.plain and label or Format.sentence(label)
        plainTxt(text, font, size, color)
    end
    ---@type number
    local progress = 0
    local fired, tapped = false, false
    if opts.hold and enabled then
        progress, fired, tapped = holdState(index .. "|" .. label, hover)
        -- Held on the keyboard instead (its key): that shows too
        if opts.keyHeld then progress = math.max(progress, opts.keyHeld) end
    end
    -- How far it is held: its key cap fills up, or without one the button
    local holdColor = opts.kind == "danger" and C.ERROR or C.ACCENT_HI
    if progress > 0 and not opts.key then
        holdFill(progress, alpha(holdColor, 0.45), false)
        color = C.TEXT -- (it reads over the fill)
    end
    if opts.key then
        -- the label, and its key cap after it
        Gui:beginHorizontalContainer()
        Gui:setAlignment(AlignHorizontal.Center, AlignVertical.Center)
        Gui:setChildrenAlignment(AlignHorizontal.Center, AlignVertical.Center)
        Gui:setSpacing(px(8))
        labelText(math.max(State.type.caption, opts.size or State.type.body))
        Controls.keycap(opts.key, State.type.mono, progress, holdColor)
        Gui:endContainer()
    else
        labelText(math.max(12, opts.size or 13))
        Gui:setAlignment(AlignHorizontal.Center, AlignVertical.Center)
    end
    Gui:endContainer()
    if why then
        txt(why, F.BODY_SEMI, 13, C.ERROR)
        Gui:setAlignment(AlignHorizontal.Left, AlignVertical.Center)
        Gui:endContainer()
    end
    ---@type boolean
    local wasClicked
    if opts.hold then
        wasClicked = fired
        if tapped and not fired then
            if usePopupHold then
                local mp = Input:mouse():position()
                state.holdPopup = { text = "Hold to confirm", at = Motion.now(), x = mp and mp.x or nil, y = mp and mp.y or nil }
            else
                state.lastClick = { frame = state.frameNo, index = index, label = label }
                Controls.failed("Hold to confirm")
            end
        end
    else
        wasClicked = clicked(hover)
    end
    if fired then Sfx.play("ui_confirm", 0.6); state.holdPopup = nil end
    if wasClicked then
        if not opts.hold then Sfx.play("ui_click", 0.7) end
        state.lastClick = { frame = state.frameNo, index = index, label = label }
        if why then state.failure = nil end
    end
    return wasClicked
end

--- A segmented switch in one hairline frame; returns the id clicked, if any.
---@class (exact) StationOptionItem
---@field id string
---@field label string

---@param options StationOptionItem[] { id, label }
---@param current string
---@param opts { height?: number, size?: number, pad?: number }|nil { height, size, pad }
---@return string|nil
function Controls.segmented(options, current, opts)
    opts = opts or {}
    local picked = nil
    Gui:beginHorizontalContainer()
    Gui:setBorderWidth(1)
    Gui:setBorderColor(C.EDGE)
    for i, o in ipairs(options) do
        local on = o.id == current
        Gui:beginStackContainer()
        Gui:setFixedHeight(px(opts.height or 26))
        Gui:setPadding(px(opts.pad or 10), 0)
        local hover = not on and Gui:isMouseOver(FocusType.Mouse)
        Gui:setBackgroundColor(on and C.SELECT or (hover and C.HOVER or C.NONE))
        plainTxt(o.label, F.BODY_SEMI, opts.size or 12, on and C.ACCENT or (hover and C.TEXT or C.DIM))
        Gui:setAlignment(AlignHorizontal.Center, AlignVertical.Center)
        Gui:endContainer()
        if i < #options then
            Gui:beginStackContainer()
            Gui:setFixedWidth(1)
            Gui:setAlignment(AlignHorizontal.Left, AlignVertical.Stretch)
            Gui:setBackgroundColor(C.RULE)
            Gui:endContainer()
        end
        if clicked(hover) then Sfx.play("ui_hover", 0.75); picked = o.id end
    end
    Gui:endContainer()
    return picked
end

--- A row of filter chips; returns the one clicked, if any.
---@param list StationOptionItem[] { id, label }
---@param current string
---@return string|nil
---@param width number|nil each button's
function Controls.filters(list, current, width)
    local picked = nil
    Gui:beginHorizontalContainer()
    Gui:setSpacing(px(20))
    for _, f in ipairs(list) do
        local on = f.id == current
        Gui:beginStackContainer()
        if width then Gui:setFixedWidth(px(width)) end
        Gui:setFixedHeight(px(28))
        local hover = Gui:isMouseOver(FocusType.Mouse)
        plainTxt(f.label, F.BODY_SEMI, 13, (on or hover) and C.TEXT or C.DIM)
        Gui:setAlignment(AlignHorizontal.Left, AlignVertical.Center)
        if on then
            Gui:beginStackContainer()
            Gui:setAlignment(AlignHorizontal.Stretch, AlignVertical.Bottom)
            Gui:setFixedHeight(1)
            Gui:setBackgroundColor(C.ACCENT)
            Gui:endContainer()
        end
        Gui:endContainer()
        if clicked(hover) and not on then Sfx.play("ui_hover", 0.75); picked = f.id end
    end
    Gui:endContainer()
    return picked
end

--- A small bordered chip of text
---@param value string|number
---@param color Color|nil
function Controls.chip(value, color)
    Gui:beginStackContainer()
    Gui:setPadding(px(10), px(3))
    Gui:setBorderWidth(1)
    Gui:setBorderColor(C.EDGE)
    txt(value, F.MONO, 13, color or C.SUB)
    Gui:setAlignment(AlignHorizontal.Center, AlignVertical.Center)
    Gui:endContainer()
end

--- The stepper's geometry, the same for every stepper so they line up
--- when stacked: segment width, value width, height (design pixels)
Controls.STEP_W, Controls.STEP_VALUE_W, Controls.STEP_H = 52, 132, 40

--- One segment of a stepper: a label, lit under the cursor; returns clicked
---@param label string
---@param width number
---@return boolean
local function segment(label, width)
    Gui:beginStackContainer()
    Gui:setFixedSize(px(width), px(Controls.STEP_H))
    local hover = Gui:isMouseOver(FocusType.Mouse)
    Gui:setBackgroundColor(hover and C.SELECT or C.NONE)
    plainTxt(label, F.MONO, 13, hover and C.ACCENT or C.SUB)
    Gui:setAlignment(AlignHorizontal.Center, AlignVertical.Center)
    Gui:endContainer()
    local wasClicked = clicked(hover)
    if wasClicked then Sfx.tick() end
    return wasClicked
end

--- A thin vertical rule a stepper's height
local function divider()
    Gui:beginStackContainer()
    Gui:setFixedSize(1, px(Controls.STEP_H))
    Gui:setBackgroundColor(C.RULE)
    Gui:endContainer()
end

--- A number stepper: one hairline box of equal segments, [-10|-1| value |+1|+10],
--- the value right-aligned in the middle; returns the new value. Every
--- stepper has the same geometry (STEP_W, STEP_VALUE_W), so two stacked
--- line up segment for segment.
---@param value integer
---@param steps { [1]: string, [2]: integer }[] { label, delta } on either side (negatives first)
---@param field UIComponent|TextEntryField|nil a UIComponent to render in the middle (a text field)
---@return integer
function Controls.stepper(value, steps, field)
    local result = value
    Gui:beginHorizontalContainer()
    Gui:setChildrenAlignment(AlignHorizontal.Left, AlignVertical.Center)
    Gui:setBorderWidth(1)
    Gui:setBorderColor(C.DASH)
    for _, st in ipairs(steps) do
        if st[2] < 0 then
            if segment(st[1], Controls.STEP_W) then result = result + st[2] end
            divider()
        end
    end
    Gui:beginStackContainer()
    Gui:setFixedSize(px(Controls.STEP_VALUE_W), px(Controls.STEP_H))
    Gui:setBackgroundColor(C.TILE)
    Gui:setPadding(px(12), 0)
    if field then field:render() else txt(Format.grouped(value), F.MONO, 16, C.TEXT) end
    Gui:setAlignment(AlignHorizontal.Right, AlignVertical.Center)
    Gui:endContainer()
    for _, st in ipairs(steps) do
        if st[2] > 0 then
            divider()
            if segment(st[1], Controls.STEP_W) then result = result + st[2] end
        end
    end
    Gui:endContainer()
    return result
end

return Controls
