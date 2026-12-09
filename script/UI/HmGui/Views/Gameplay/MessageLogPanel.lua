local UIMouse = require("Input.UIMouse")

-- Bottom-left scrollable message log (chat-box style), sitting right above
-- MenuBarPanel. Captures every Meridian:notify() message with a
-- timestamp so the player can scroll back and review alerts at any time.

local ItemTooltip = require("UI.HmGui.Components.Hud.ItemTooltip")

local MessageLogPanel = {
    shown = true,
    expanded = false,
}

local WHITE = Color(0.92, 0.95, 0.98, 1.00)
local DIM = Color(0.55, 0.60, 0.68, 1.00)
local ACCENT = Color(0.35, 0.78, 1.00, 1.00)
local BG = Color(0.02, 0.04, 0.07, 0.56)
local BG_HOVER = Color(0.02, 0.04, 0.07, 0.82)
local HEADER_BG = Color(0.04, 0.08, 0.13, 0.72)
local BORDER = Color(0.10, 0.60, 1.00, 0.30)
local BORDER_HOVER = Color(0.25, 0.72, 1.00, 0.65)
local RULE = Color(0.10, 0.60, 1.00, 0.22)
local TRACK_BG = Color(1.00, 1.00, 1.00, 0.08)
local THUMB_BG = Color(0.35, 0.78, 1.00, 0.55)

local WIDTH = 376
local LINE_H = 18
local COMPACT_LINES = 4
local EXPANDED_LINES = 13
local WRAP_CHARS = 44

local scrollBack = 0 -- lines scrolled up from the newest line (0 = pinned to bottom)
local lastCount = 0

local function hudScale()
    return math.max(0.7, math.min(1.3, Window:height() / 1080)) * GameState.ui.hudScale
end

local function formatTime(seconds)
    seconds = math.max(0, math.floor(seconds or 0))
    local m = math.floor(seconds / 60)
    local s = seconds % 60
    if m >= 60 then
        return string.format("%d:%02d:%02d", math.floor(m / 60), m % 60, s)
    end
    return string.format("%02d:%02d", m, s)
end

--- Wrap a message into visual lines of at most `chars` characters.
local function wrapText(text, chars)
    local lines, line = {}, ""
    for word in tostring(text or ""):gmatch("%S+") do
        if #line + #word + 1 > chars and #line > 0 then
            lines[#lines + 1] = line
            line = word
        else
            line = #line > 0 and (line .. " " .. word) or word
        end
    end
    if #line > 0 then lines[#lines + 1] = line end
    if #lines == 0 then lines[1] = "" end
    return lines
end

--- Flatten `messageLog` into wrapped display lines.
local function buildLines(log)
    local out = {}
    for _, entry in ipairs(log) do
        local stamp = formatTime(entry.at)
        local wrapped = wrapText(entry.text, WRAP_CHARS)
        local c = entry.color or { 0.9, 0.9, 0.9 }
        local col = Color(c[1], c[2], c[3], 1.0)
        for i, text in ipairs(wrapped) do
            out[#out + 1] = {
                stamp = i == 1 and stamp or "",
                text = text,
                color = col,
            }
        end
    end
    return out
end

--- The screen y (pixels) of the log's top edge, or of the menu bar's when the
--- log is hidden: the ship panel sits above it.
function MessageLogPanel.top()
    local s = hudScale()
    if not MessageLogPanel.shown then return Window:height() - 54 * s end
    local visible = MessageLogPanel.expanded and EXPANDED_LINES or COMPACT_LINES
    -- bottom padding, header, rule, body and the two border lines
    return Window:height() - (62 + 24 + 1 + visible * LINE_H + 10 + 2) * s
end

function MessageLogPanel.toggle()
    MessageLogPanel.shown = not MessageLogPanel.shown
end

function MessageLogPanel.render()
    if not MessageLogPanel.shown then return end
    local game = Meridian
    if not (game and game.playerShip and game.isTravelGame and game:isTravelGame())
        or game.docked or game.hudHidden or (game.mapMode or 0) ~= 0 or game.pauseMenuOpen then
        return
    end

    local log = game.messageLog or {}
    local lines = buildLines(log)
    local total = #lines
    local visible = MessageLogPanel.expanded and EXPANDED_LINES or COMPACT_LINES
    local maxScroll = math.max(0, total - visible)

    -- If user is scrolled back and new messages arrive, keep their view anchored
    if scrollBack > 0 and total > lastCount then
        scrollBack = math.min(maxScroll, scrollBack + (total - lastCount))
    end
    lastCount = total
    scrollBack = math.max(0, math.min(maxScroll, scrollBack))

    local s = hudScale()
    local clickedExpand, clickedBottom, clickedHide = false, false, false

    Gui:beginStackContainer()
    Gui:setScale(s)
    Gui:setAlignment(AlignHorizontal.Stretch, AlignVertical.Stretch)
    Gui:setChildrenAlignment(AlignHorizontal.Left, AlignVertical.Bottom)
    Gui:setPadding(24, 62) -- sits cleanly above MenuBarPanel (24 + 30 + 8)

    Gui:beginVerticalContainer()
    Gui:setFixedWidth(WIDTH)
    local over = Gui:isMouseOver(FocusType.Scroll)
    Gui:setBackgroundColor(over and BG_HOVER or BG)
    Gui:setBorderWidth(1)
    Gui:setBorderColor(over and BORDER_HOVER or BORDER)

    -- Mouse wheel scrolling while cursor is over the log
    if over and maxScroll > 0 then
        local wheel = Input:mouse():value(MouseControl.ScrollY)
        if math.abs(wheel) > 0.01 then
            local step = math.max(1, math.floor(math.abs(wheel) * 2 + 0.5))
            scrollBack = math.max(0, math.min(maxScroll, scrollBack + (wheel > 0 and step or -step)))
        end
    end

    -- Header bar
    Gui:beginStackContainer()
    Gui:setFixedSize(WIDTH - 2, 24)
    Gui:setPadding(8, 2)
    Gui:setBackgroundColor(HEADER_BG)

    Gui:beginHorizontalContainer()
    Gui:setAlignment(AlignHorizontal.Left, AlignVertical.Center)
    Gui:setChildrenAlignment(AlignHorizontal.Left, AlignVertical.Center)
    Gui:setSpacing(8)
    Gui:text("MESSAGE LOG", Cache.Font("RajdhaniBold", 13), ACCENT)
    Gui:text(tostring(#log), Cache.Font("FiraMono", 11), DIM)
    if scrollBack > 0 then
        Gui:text("· scrolled", Cache.Font("TitilliumWeb", 11), DIM)
    end
    Gui:endContainer()

    -- Header controls (right): jump to latest, expand/shrink, hide
    Gui:beginHorizontalContainer()
    Gui:setAlignment(AlignHorizontal.Right, AlignVertical.Center)
    Gui:setChildrenAlignment(AlignHorizontal.Right, AlignVertical.Center)
    Gui:setSpacing(6)
    local mousePressed = Input:mouse():isPressed(MouseControl.Left)

    if scrollBack > 0 then
        Gui:beginStackContainer()
        Gui:setFixedSize(44, 18)
        local h = Gui:isMouseOver(FocusType.Mouse)
        Gui:setBackgroundColor(h and BORDER or HEADER_BG)
        Gui:text("LATEST", Cache.Font("FiraMono", 10), h and WHITE or ACCENT)
        Gui:setAlignment(AlignHorizontal.Center, AlignVertical.Center)
        Gui:endContainer()
        if h and mousePressed then clickedBottom = true end
    end

    Gui:beginStackContainer()
    Gui:setFixedSize(20, 18)
    local hExp = Gui:isMouseOver(FocusType.Mouse)
    Gui:setBackgroundColor(hExp and BORDER or HEADER_BG)
    Gui:text(MessageLogPanel.expanded and "-" or "+", Cache.Font("FiraMono", 12), hExp and WHITE or DIM)
    Gui:setAlignment(AlignHorizontal.Center, AlignVertical.Center)
    Gui:endContainer()
    if hExp and mousePressed then clickedExpand = true end

    Gui:beginStackContainer()
    Gui:setFixedSize(20, 18)
    local hHide = Gui:isMouseOver(FocusType.Mouse)
    Gui:setBackgroundColor(hHide and BORDER or HEADER_BG)
    Gui:text("x", Cache.Font("FiraMono", 11), hHide and WHITE or DIM)
    Gui:setAlignment(AlignHorizontal.Center, AlignVertical.Center)
    Gui:endContainer()
    if hHide and mousePressed then clickedHide = true end

    Gui:endContainer()
    Gui:endContainer()

    -- Rule
    Gui:beginStackContainer()
    Gui:setFixedSize(WIDTH - 2, 1)
    Gui:setBackgroundColor(RULE)
    Gui:endContainer()

    -- Scrollable body + slim scrollbar
    local bodyH = visible * LINE_H + 10
    Gui:beginHorizontalContainer()
    Gui:setFixedSize(WIDTH - 2, bodyH)
    Gui:setPadding(8, 5)
    Gui:setSpacing(6)

    Gui:beginVerticalContainer()
    Gui:setFixedSize(WIDTH - 28, visible * LINE_H)
    if total == 0 then
        Gui:text("No messages yet.", Cache.Font("TitilliumWeb", 12), DIM)
    else
        local lastIdx = total - scrollBack
        local firstIdx = math.max(1, lastIdx - visible + 1)
        for i = firstIdx, lastIdx do
            local row = lines[i]
            Gui:beginHorizontalContainer()
            Gui:setFixedHeight(LINE_H)
            Gui:setSpacing(6)
            Gui:setChildrenAlignment(AlignHorizontal.Left, AlignVertical.Center)
            Gui:beginStackContainer()
            Gui:setFixedWidth(42)
            if row.stamp ~= "" then
                Gui:text(row.stamp, Cache.Font("FiraMono", 10), DIM)
                Gui:setAlignment(AlignHorizontal.Left, AlignVertical.Center)
            end
            Gui:endContainer()
            ItemTooltip.renderTextWithLinks(row.text, "TitilliumWeb", 13, row.color)
            Gui:endContainer()
        end
    end
    Gui:endContainer()

    -- Slim scrollbar indicator on the right
    if maxScroll > 0 then
        local trackH = visible * LINE_H
        local thumbH = math.max(14, math.floor(trackH * (visible / total)))
        local frac = 1.0 - (scrollBack / maxScroll) -- 0 = top (oldest), 1 = bottom (newest)
        local thumbY = math.floor((trackH - thumbH) * frac)
        Gui:beginStackContainer()
        Gui:setFixedSize(4, trackH)
        Gui:setBackgroundColor(TRACK_BG)
        Gui:beginStackContainer()
        Gui:setFixedSize(4, thumbH)
        Gui:setAlignment(AlignHorizontal.Left, AlignVertical.Top)
        Gui:setMarginEx(0, thumbY, 0, 0)
        Gui:setBackgroundColor(THUMB_BG)
        Gui:endContainer()
        Gui:endContainer()
    end

    Gui:endContainer()
    Gui:endContainer()
    Gui:endContainer()

    if over then UIMouse.claim() end
    if clickedBottom then scrollBack = 0 end
    if clickedExpand then MessageLogPanel.expanded = not MessageLogPanel.expanded end
    if clickedHide then MessageLogPanel.shown = false end
end

return MessageLogPanel
