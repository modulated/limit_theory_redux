--- Text entry: every box the player types into, one way.
---
--- - `TextEntry.text(id, value, opts, onTyped)`: a line of text
--- - `TextEntry.number(id, value, opts, onTyped)`: a whole number, digits
---   only, shown with thousands commas
--- - `TextEntry.search(id, opts)`: a list's search box, its hint inside it
---   while empty and a drawn cross to clear it; returns what to look for
---
--- `text` and `number` return the box to `:render()` where it goes (inside a
--- container the caller sizes). Each is one widget, always the same: the
--- engine keeps the keyboard with a widget by its place among its siblings,
--- so anything drawn before a box must not come and go while it is typed in
--- (a hint drawn before it only while it was empty lost the box its
--- keyboard at the first letter, and the keys went to the game). A search
--- box draws its hint after the field for that reason.
---
--- While a box has the keyboard (`TextEntry.typing`) the game's keys read
--- nothing (ActionBinding ignores the keyboard), Escape and Enter let go of
--- the box (`TextEntry.blur`) rather than close the screen behind it.

local TextView = require("UI.HmGui.Components.Default.TextView")
local LineIcon = require("UI.HmGui.Components.LineIcon")
local CursorManager = require("Input.CursorManager")
local E = require("UI.HmGui.Styles.EdgeStyle")
local C = E.color

local TextEntry = {}

---@class (exact) TextEntryOptions
---@field width number pixels
---@field height number|nil pixels
---@field size number|nil font size (default 13)
---@field family string|nil font (default Roboto; a number FiraMono)
---@field color Color|nil the text and the cursor
---@field selection Color|nil
---@field background Color|nil
---@field align { [1]: AlignHorizontal, [2]: AlignVertical }|nil
---@field onSubmit (fun(value: string))|nil
---@field onCancel (fun())|nil

---@class (exact) TextEntryField
---@field value string|number the value the box last showed or was typed
---@field width number
---@field height number|nil
---@field size number
---@field family string
---@field onSubmit (fun(value: string))|nil
---@field onCancel (fun())|nil
---@field view UIComponentTextView
---@field render fun(self: TextEntryField)

---@type table<string, TextEntryField>
local fields = {}

-- Let go of the box with the keyboard at its next draw
local blurWanted = false

local DEFAULT_TEXT = C.text
local DEFAULT_SELECT = E.alpha(C.teal, 0.30)

--- Resolve a requested font size against `EdgeStyle.MIN_EFFECTIVE_PX` using
--- the active `Gui:containerScale()` (or 1.0 when pre-scaled), so no field
--- renders below 11 on-screen pixels.
---@param size number|nil
---@return number
local function resolveFontSize(size)
    local resolved = size or 13
    local scale = 1
    if Gui and Gui.containerScale then
        local cs = Gui:containerScale()
        if cs and cs > 0 then
            scale = cs
        end
    end
    if resolved * scale < E.MIN_EFFECTIVE_PX then
        resolved = math.ceil(E.MIN_EFFECTIVE_PX / scale)
    end
    return resolved
end

--- Whether a box has the keyboard: the game's keys are the box's.
---@return boolean
function TextEntry.typing()
    return TextView.typing()
end

--- Let go of the box that has the keyboard (Escape, Enter, a screen closed).
function TextEntry.blur()
    blurWanted = true
end

--- After the box's widget is drawn (it is the last one): Escape or Enter,
--- or a blur asked for, lets go of the keyboard.
---@param field TextEntryField
local function afterDraw(field)
    if not Gui:hasFocus() then return end
    local enter = Input:isPressed(Button.KeyboardEnter) or Input:isPressed(Button.KeyboardNumpadEnter)
    local escape = Input:isPressed(Button.KeyboardEscape)
    if blurWanted or enter or escape then
        Gui:setFocus(false)
        blurWanted = false
        if enter then
            if field.onSubmit then field.onSubmit(tostring(field.value)) end
        elseif escape then
            if field.onCancel then field.onCancel() end
        end
    end
end

---@param text string
---@param opts TextEntryOptions
---@param size number
---@param family string
---@param number boolean
---@return TextEntryField
local function newField(text, opts, size, family, number)
    ---@type TextEntryField
    local field = {
        value = text,
        width = opts.width,
        height = opts.height,
        size = size,
        family = family,
        onSubmit = opts.onSubmit,
        onCancel = opts.onCancel,
        view = UIComponent.TextView {
            text = text,
            editable = true,
            multiline = false,
            style = {
                font = { size = size, family = family },
                brush = opts.color or DEFAULT_TEXT,
                selectionBrush = opts.selection or DEFAULT_SELECT,
                cursorBrush = opts.color or DEFAULT_TEXT,
            },
            width = opts.width,
            height = opts.height,
            backgroundColor = opts.background or C.none,
            align = opts.align or { AlignHorizontal.Left, AlignVertical.Center },
            callback = function() end,
        },
        render = function(self)
            if number then TextView.number(self.view) end
            self.view:render()
            if number then TextView.number(self.view) end
            afterDraw(self)
        end,
    }
    return field
end

--- A line of text; `onTyped` hears each change. A `value` other than the
--- one the box last showed (set from outside) replaces what is in it.
---@param id string
---@param value string|nil
---@param opts TextEntryOptions
---@param onTyped fun(s: string)
---@return TextEntryField
function TextEntry.text(id, value, opts, onTyped)
    local str = value or ""
    local size = resolveFontSize(opts.size)
    local family = opts.family or "Roboto"
    local f = fields[id] ---@type TextEntryField|nil
    if f and f.value ~= str then f = nil end
    if f then
        local current = str
        ---@type boolean, string
        local ok, typed = pcall(function() return require("ffi").string(f.view.state.textData():text()) end)
        if ok and typed and typed ~= f.value then
            current = typed
            f.value = typed
            onTyped(typed)
        end
        if f.width ~= opts.width or f.height ~= opts.height or f.size ~= size or f.family ~= family then
            f = newField(current, opts, size, family, false)
            fields[id] = f
        end
    else
        f = newField(str, opts, size, family, false)
        fields[id] = f
    end
    f.onSubmit = opts.onSubmit
    f.onCancel = opts.onCancel
    return f
end

--- A whole number at least `min` (default 1) and at most `max` (default a
--- billion), digits only, shown with its commas; `onTyped` hears each
--- change. A `value` other than the box's (a stepper) replaces it.
---@param id string
---@param value number
---@param opts TextEntryOptions
---@param onTyped fun(n: integer)
---@param min integer|nil
---@param max integer|nil
---@return TextEntryField
function TextEntry.number(id, value, opts, onTyped, min, max)
    local size = resolveFontSize(opts.size)
    local family = opts.family or "FiraMono"
    local f = fields[id] ---@type TextEntryField|nil
    if f and f.value ~= value then f = nil end
    if f then
        local current = value
        local n = TextView.number(f.view)
        if n and n >= (min or 1) and n ~= f.value then
            n = math.min(n, max or 1000000000)
            current = n
            f.value = n
            onTyped(n)
        end
        if f.width ~= opts.width or f.height ~= opts.height or f.size ~= size or f.family ~= family then
            f = newField(TextView.grouped(current), opts, size, family, true)
            f.value = current
            fields[id] = f
        end
    else
        f = newField(TextView.grouped(value), opts, size, family, true)
        f.value = value
        fields[id] = f
    end
    f.onSubmit = opts.onSubmit
    f.onCancel = opts.onCancel
    return f
end

------------------------------------------------------------------------------
-- Search boxes

---@type table<string, string>
local searches = {}
---@type table<string, boolean>
local searchFocus = {}
---@type table<string, boolean>
local searchCrossHover = {}

---@class (exact) TextEntrySearchOptions
---@field width number pixels
---@field height number pixels
---@field hint string|nil (default "Search")
---@field font Font the hint's
---@field size number the text's font size
---@field pad number pixels inside the box
---@field colors { box: Color, edge: Color, edgeOn: Color, hint: Color, text: Color, select: Color, cross: Color, crossOn: Color }
---@field onTyped fun()|nil a change (a sound)

--- A list's search box: the hint inside it while empty, a drawn cross at
--- its right end to clear it while not. Returns what to look for, trimmed
--- and lower-cased ("" for everything).
---@param id string
---@param o TextEntrySearchOptions
---@return string
function TextEntry.search(id, o)
    local value = searches[id] or ""
    local focused = searchFocus[id] == true
    local overCrossLast = value ~= "" and searchCrossHover[id] == true
    local c = o.colors
    local crossW = o.height
    Gui:beginStackContainer()
    Gui:setFixedSize(o.width, o.height)
    local hoverOuter = Gui:isMouseOver(FocusType.Mouse)
    if hoverOuter and not overCrossLast then
        CursorManager:want("text")
    end
    Gui:setBackgroundColor(c.box)
    Gui:setBorderWidth(1)
    Gui:setBorderColor((focused or value ~= "") and c.edgeOn or c.edge)

    -- The field first, so it keeps its place whatever is drawn after it
    Gui:beginStackContainer()
    Gui:setAlignment(AlignHorizontal.Left, AlignVertical.Stretch)
    Gui:setPaddingEx(o.pad, 0, o.pad, 0)
    TextEntry.text("search:" .. id, value, {
        -- (no height: a box taller than its text draws the text at its top)
        width = o.width - crossW - o.pad * 2,
        size = o.size,
        color = c.text,
        selection = c.select,
    }, function(typed)
        searches[id] = typed
        if o.onTyped then o.onTyped() end
    end):render()
    if hoverOuter and not overCrossLast and Input:mouse():isPressed(MouseControl.Left) then
        Gui:setFocus(true)
    end
    searchFocus[id] = Gui:hasFocus()
    Gui:endContainer()

    -- The hint, over the empty field (always a widget: "" while typed in)
    Gui:text(value == "" and (o.hint or "Search") or "", o.font, c.hint)
    Gui:setAlignment(AlignHorizontal.Left, AlignVertical.Center)
    Gui:setMarginEx(o.pad + 1, 0, 0, 0)

    -- The cross: a drawn ×, lit under the mouse (an empty widget while
    -- there is nothing to clear)
    Gui:beginStackContainer()
    Gui:setFixedSize(crossW, o.height)
    Gui:setAlignment(AlignHorizontal.Right, AlignVertical.Center)
    Gui:setChildrenAlignment(AlignHorizontal.Center, AlignVertical.Center)
    if value ~= "" then
        local over = Gui:isMouseOver(FocusType.Mouse)
        searchCrossHover[id] = over
        if over then CursorManager:want("interact") end
        LineIcon.draw("close", math.floor(o.height * 0.42), over and c.crossOn or c.cross,
            math.max(1.5, o.height / 14))
        if over and Input:mouse():isPressed(MouseControl.Left) then
            searches[id] = ""
            if o.onTyped then o.onTyped() end
        end
    else
        searchCrossHover[id] = false
    end
    Gui:endContainer()

    Gui:endContainer()
    return TextEntry.query(id)
end

--- What a search box holds (as `search` returns it) without drawing it.
---@param id string
---@return string
function TextEntry.query(id)
    return ((searches[id] or ""):match("^%s*(.-)%s*$") or ""):lower()
end

--- Empty a search box.
---@param id string
function TextEntry.clearSearch(id)
    searches[id] = ""
    searchFocus[id] = false
    searchCrossHover[id] = false
end

return TextEntry
