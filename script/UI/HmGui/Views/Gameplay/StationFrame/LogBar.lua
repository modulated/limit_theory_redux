--- The message log along the foot of the docked screen, as wide as the screen:
--- a bar with the latest message on it, and opened (L, or a click) the last of
--- them, newest first, side by side in columns. It takes its room from the
--- page above (`LogBar.height`) and never lies over it.
local EdgeStyle = require("UI.HmGui.Styles.EdgeStyle")
local RichText = require("UI.HmGui.Components.Hud.RichText")
local Sfx = require("Shared.Audio.Sfx")
local State = require("UI.HmGui.Views.Gameplay.StationFrame.State")
local Format = require("UI.HmGui.Views.Gameplay.StationFrame.Format")
local Controls = require("UI.HmGui.Views.Gameplay.StationFrame.Controls")

local C, F, EC = State.C, State.F, State.EC
local px = State.px
local txt, plainTxt = Controls.txt, Controls.plainTxt

---@class (exact) LogBarPlace
---@field entry integer which of the messages, counted from the newest
---@field column integer

---@class (exact) LogBar
---@field height fun(): number
---@field flow fun(heights: integer[], rows: integer, columns: integer): LogBarPlace[]
---@field draw fun(log: MessageLogEntry[]|nil, pad: number, key: string|nil)
local LogBar = {}

local BAR_H = 40
local ROWS, COLUMNS = 4, 2
local LINE_H = 24
local PAD_Y = 12
local GAP = 48
local STAMP_W = 64
local SIZE = 14

---@type MessageLogEntry[]
local NONE = {}
local back = 0 -- messages scrolled past, from the newest

--- Its height, in design pixels.
---@return number
function LogBar.height()
    return BAR_H + (State.state.logOpen and (ROWS * LINE_H + 2 * PAD_Y) or 0)
end

--- Which messages fit, each whole and in one column. One longer than a column
--- has one to itself (and is cut off).
---@param heights integer[] each message's lines, the first to show first
---@param rows integer
---@param columns integer
---@return LogBarPlace[]
function LogBar.flow(heights, rows, columns)
    ---@type LogBarPlace[]
    local out = {}
    ---@type integer, integer
    local column, used = 1, 0
    for i, lines in ipairs(heights) do
        lines = math.min(lines, rows)
        if used + lines > rows then column, used = column + 1, 0 end
        if column > columns then break end
        out[#out + 1] = { entry = i, column = column }
        used = used + lines
    end
    return out
end

--- A message's lines, its time beside the first.
---@param entry MessageLogEntry
---@param width number design pixels
---@param most integer
local function message(entry, width, most)
    local MessageLogPanel = require("UI.HmGui.Views.Gameplay.MessageLogPanel")
    local font = State.font(F.BODY, SIZE)
    local color = MessageLogPanel.color(entry)
    for i, line in ipairs(RichText.layout(entry, entry.text, font, px(width - STAMP_W - 40))) do
        if i > most then break end
        Gui:beginHorizontalContainer()
        Gui:setFixedHeight(px(LINE_H))
        Gui:setChildrenAlignment(AlignHorizontal.Left, AlignVertical.Center)
        Gui:beginStackContainer()
        Gui:setFixedWidth(px(STAMP_W))
        if i == 1 then
            plainTxt(MessageLogPanel.stamp(entry), F.MONO, 13, C.DIM)
            Gui:setAlignment(AlignHorizontal.Left, AlignVertical.Center)
        end
        Gui:endContainer()
        RichText.renderLine(line, font, color)
        -- the same line again: how many times
        if i == 1 and (entry.count or 1) > 1 then
            Controls.gap(8, 1)
            plainTxt("×" .. entry.count, F.MONO, 13, C.ACCENT)
        end
        Gui:endContainer()
    end
end

--- The bar: what it is, the latest message, and the way it opens.
---@param log MessageLogEntry[]
---@param pad number
---@param width number design pixels
---@param key string|nil what opens it
local function bar(log, pad, width, key)
    local open = State.state.logOpen
    Gui:beginStackContainer()
    Gui:setAlignment(AlignHorizontal.Stretch, AlignVertical.Top)
    Gui:setFixedHeight(px(BAR_H))
    Gui:setPadding(px(pad), 0)
    local hover = EdgeStyle.hover(true)
    if hover then Gui:setBackgroundColor(C.HOVER) end

    Gui:beginHorizontalContainer()
    Gui:setAlignment(AlignHorizontal.Left, AlignVertical.Center)
    Gui:setChildrenAlignment(AlignHorizontal.Left, AlignVertical.Center)
    Gui:setSpacing(px(12))
    plainTxt("Log", F.BODY_SEMI, SIZE, hover and C.TEXT or C.SUB)
    if key then Controls.keycap(key) end
    local latest = log[#log]
    if latest and not open then
        Controls.gap(4, 1)
        message(latest, width - 320, 1)
    end
    Gui:endContainer()

    Gui:beginHorizontalContainer()
    Gui:setAlignment(AlignHorizontal.Right, AlignVertical.Center)
    Gui:setChildrenAlignment(AlignHorizontal.Right, AlignVertical.Center)
    Gui:setSpacing(px(12))
    if open and back > 0 then
        plainTxt(string.format("%d newer above", back), F.BODY, 13, C.VALUE)
    else
        plainTxt(Format.plural(#log, "message"), F.BODY, 13, C.DIM)
    end
    -- An arrow: the way it goes
    Gui:beginStackContainer()
    Gui:setFixedSize(px(12), px(7))
    local tip, foot = open and 1 or 0, open and 0 or 1
    Gui:strokeBetween(hover and C.TEXT or C.SUB, 0, foot, 0.5, tip, 0, px(2))
    Gui:setAlignment(AlignHorizontal.Stretch, AlignVertical.Stretch)
    Gui:strokeBetween(hover and C.TEXT or C.SUB, 0.5, tip, 1, foot, 0, px(2))
    Gui:setAlignment(AlignHorizontal.Stretch, AlignVertical.Stretch)
    Gui:endContainer()
    Gui:endContainer()
    Gui:endContainer()
    -- (a name in the message is a link of its own)
    if Controls.clicked(hover) and not RichText.linkHeldMouse() then
        Sfx.play("ui_click", 0.5)
        State.state.logOpen = not open
    end
end

--- Draw it across the foot of the screen, its text `pad` design pixels in.
---@param log MessageLogEntry[]|nil
---@param pad number
---@param key string|nil what opens it
function LogBar.draw(log, pad, key)
    RichText.refresh()
    log = log or NONE
    local open = State.state.logOpen
    local width = Window:width() / State.state.u - 2 * pad
    Gui:beginVerticalContainer()
    Gui:setAlignment(AlignHorizontal.Stretch, AlignVertical.Bottom)
    Gui:setFixedHeight(px(LogBar.height()))
    Gui:setBackgroundColor(EdgeStyle.alpha(EC.panel, 0.86))
    Controls.rule(C.RULE)
    bar(log, pad, width, key)
    if not open then back = 0 end
    if open then
        Gui:beginHorizontalContainer()
        Gui:setAlignment(AlignHorizontal.Stretch, AlignVertical.Top)
        Gui:setFixedHeight(px(ROWS * LINE_H + PAD_Y))
        Gui:setPaddingEx(px(pad), px(2), px(pad), 0)
        Gui:setSpacing(px(GAP))
        if Gui:isMouseOver(FocusType.Scroll) then
            local wheel = Input:mouse():value(MouseControl.ScrollY)
            if math.abs(wheel) > 0.01 then back = back + (wheel > 0 and -1 or 1) end
        end
        back = math.max(0, math.min(back, #log - 1))
        local each = (width - GAP * (COLUMNS - 1)) / COLUMNS
        local font = State.font(F.BODY, SIZE)
        ---@type integer[]
        local heights = {}
        for i = #log - back, math.max(1, #log - back - ROWS * COLUMNS + 1), -1 do
            heights[#heights + 1] = #RichText.layout(log[i], log[i].text, font, px(each - STAMP_W - 40))
        end
        local places = LogBar.flow(heights, ROWS, COLUMNS)
        for column = 1, COLUMNS do
            Gui:beginVerticalContainer()
            Gui:setFixedWidth(px(each))
            if #log == 0 and column == 1 then txt("No messages yet.", F.BODY, SIZE, C.DIM) end
            for _, place in ipairs(places) do
                if place.column == column then message(log[#log - back - place.entry + 1], each, ROWS) end
            end
            Gui:endContainer()
        end
        Gui:endContainer()
    end
    Gui:endContainer()
end

return LogBar
