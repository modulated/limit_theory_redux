local UIMouse = require("Input.UIMouse")
local MessageLogPanel = require("UI.HmGui.Views.Gameplay.MessageLogPanel")
local Sfx = require("Shared.Audio.Sfx")

-- Bottom-left HUD menu bar: quick-access buttons for Cargo (I), Ship (U),
-- Factions (Y), Overview (R), and Map (M), each displaying its hotkey badge
-- so players can click or learn the keyboard shortcuts at a glance.

local MenuBarPanel = {}

local WHITE = Color(0.94, 0.96, 1.00, 1.00)
local GREY = Color(0.76, 0.80, 0.86, 1.00)
local KEY_TEXT = Color(0.55, 0.82, 1.00, 1.00)
local KEY_BG = Color(0.06, 0.11, 0.17, 0.90)
local KEY_BORDER = Color(0.24, 0.42, 0.58, 0.65)
local BTN_BG = Color(0.02, 0.04, 0.07, 0.78)
local BTN_HOVER = Color(0.06, 0.12, 0.20, 0.90)
local BTN_ACTIVE = Color(0.07, 0.18, 0.28, 0.92)
local BORDER = Color(0.10, 0.60, 1.00, 0.35)
local BORDER_HOVER = Color(0.30, 0.80, 1.00, 0.80)
local BORDER_ACTIVE = Color(0.35, 0.92, 0.65, 0.85)
local NO_COLOR = Color(0, 0, 0, 0)

local function hudScale()
    return math.max(0.7, math.min(1.3, Window:height() / 1080)) * GameState.ui.hudScale
end

local function drawButton(key, label, active)
    Gui:beginHorizontalContainer()
    Gui:setFixedHeight(32)
    Gui:setPadding(8, 5)
    Gui:setSpacing(6)
    Gui:setChildrenAlignment(AlignHorizontal.Left, AlignVertical.Center)
    local hover = Gui:isMouseOver(FocusType.Mouse)
    Gui:setBackgroundColor(active and BTN_ACTIVE or (hover and BTN_HOVER or BTN_BG))
    Gui:setBorderWidth(1)
    Gui:setBorderColor(active and BORDER_ACTIVE or (hover and BORDER_HOVER or BORDER))

    -- Hotkey badge
    Gui:beginStackContainer()
    Gui:setFixedSize(20, 20)
    Gui:setBackgroundColor(KEY_BG)
    Gui:setBorderWidth(1)
    Gui:setBorderColor(active and BORDER_ACTIVE or KEY_BORDER)
    Gui:text(key, Cache.Font("FiraMono", 11), active and WHITE or KEY_TEXT)
    Gui:setAlignment(AlignHorizontal.Center, AlignVertical.Center)
    Gui:endContainer()

    -- Label
    Gui:text(label, Cache.Font("TitilliumWebSemiBold", 13), (active or hover) and WHITE or GREY)
    Gui:endContainer()

    return hover, hover and Input:mouse():isPressed(MouseControl.Left)
end

function MenuBarPanel.render()
    local game = LimitTheoryRedux
    if not (game and game.playerShip and game.isTravelGame and game:isTravelGame())
        or game.docked or game.hudHidden or (game.mapMode or 0) ~= 0 or game.pauseMenuOpen then
        return
    end

    local s = hudScale()
    local windows = game.windows or {}
    local anyHover = false
    local action = nil

    Gui:beginStackContainer()
    Gui:setScale(s)
    Gui:setAlignment(AlignHorizontal.Stretch, AlignVertical.Stretch)
    Gui:setChildrenAlignment(AlignHorizontal.Left, AlignVertical.Bottom)
    Gui:setPadding(24, 26)

    Gui:beginHorizontalContainer()
    local over = Gui:isMouseOver(FocusType.Scroll)
    Gui:setSpacing(6)
    Gui:setBackgroundColor(NO_COLOR)

    local items = {
        { key = "I", label = "Cargo",    active = windows.inventory == true, fn = function() game:toggleWindow("inventory") end },
        { key = "U", label = "Ship",     active = windows.character == true, fn = function() game:toggleWindow("character") end },
        { key = "Y", label = "Factions", active = windows.standings == true, fn = function() game:toggleWindow("standings") end },
        { key = "R", label = "Overview", active = game.overviewShown == true, fn = function() game:setOverview(not game.overviewShown) end },
        { key = "M", label = "Map",      active = false,                     fn = function() game:setMapMode(1) end },
        { key = "L", label = "Log",      active = MessageLogPanel.shown,     fn = function() MessageLogPanel.toggle() end },
    }

    for _, item in ipairs(items) do
        local h, clicked = drawButton(item.key, item.label, item.active)
        if h then anyHover = true end
        if clicked then action = item.fn end
    end

    Gui:endContainer()
    Gui:endContainer()

    if over or anyHover then UIMouse.claim() end
    if action then
        Sfx.play("ui_click", 0.7)
        action()
    end
end

return MenuBarPanel
