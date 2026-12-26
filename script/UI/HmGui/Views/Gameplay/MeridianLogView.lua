local E = require("UI.HmGui.Styles.EdgeStyle")
local LandmarkData = require("Shared.Data.LandmarkData")
local Landmarks = require("Modules.Exploration.Managers.Landmarks")
local LineIcon = require("UI.HmGui.Components.LineIcon")
local MeridianChart = require("UI.MeridianChart")
local RichText = require("UI.HmGui.Components.Hud.RichText")

--- The Meridian Log's page beside its chart (UI/MeridianChart): the place
--- the arm points at. Its picture, its name and system, one line, and the
--- lore card that finding it changed.
local MeridianLogView = {}

local C = E.color

-- Each picture's width over its height (res/tex2d/landmark)
local PICTURE = 16 / 9
local EDGE = E.rgb({ 0.50, 0.65, 0.71 }, 0.5)
local LORE_BG, LORE_EDGE = E.alpha(C.lore, 0.07), E.alpha(C.lore, 0.30)

---@type table<string, RichTextHolder>
local holders = {}

---@param key string
---@param text string
---@param size number
---@param color Color
---@param width number
local function para(key, text, size, color, width)
    holders[key] = holders[key] or {}
    RichText.paragraph(text, "Roboto", E.effectiveSize(size), color, width, holders[key], 3)
end

---@param game Meridian
---@param find LandmarkFind
---@param width number
local function page(game, find, width)
    local def = LandmarkData.byId(find.id)
    if not def then return end

    Gui:beginStackContainer()
    Gui:setFixedSize(width, math.floor(width / PICTURE))
    Gui:setBorderWidth(1)
    Gui:setBorderColor(EDGE)
    Gui:image(Cache.Texture("landmark/" .. def.id, true))
    Gui:setImageSmooth(true)
    Gui:setFixedSize(width, math.floor(width / PICTURE))
    Gui:endContainer()

    local system = game.galaxy and game.galaxy.systems[find.system]
    Gui:beginVerticalContainer()
    Gui:setChildrenAlignment(AlignHorizontal.Left, AlignVertical.Top)
    Gui:setSpacing(5)
    E.splitRow(width, def.name, system and system.name or "", {
        leftFont = E.font(24), leftColor = C.textBright, rightFont = E.font(13), rightColor = C.dim,
    })
    para("line:" .. def.id, def.line, 15, C.sub, width)
    Gui:endContainer()

    -- What it changed: the same words the card has now
    if def.word and def.text then
        Gui:beginVerticalContainer()
        Gui:setFixedWidth(width)
        Gui:setChildrenAlignment(AlignHorizontal.Left, AlignVertical.Top)
        Gui:setPadding(16, 13)
        Gui:setSpacing(7)
        Gui:setBackgroundColor(LORE_BG)
        Gui:setBorderWidth(1)
        Gui:setBorderColor(LORE_EDGE)
        Gui:beginHorizontalContainer()
        Gui:setChildrenAlignment(AlignHorizontal.Left, AlignVertical.Center)
        Gui:setSpacing(7)
        LineIcon.draw("flame", 16, C.value)
        Gui:text(def.word, E.font(15, "medium"), C.lore)
        Gui:endContainer()
        para("text:" .. def.id, def.text, 14, C.sub, width - 32)
        Gui:endContainer()
    end
end

--- Drawn with the maps' panels (MapOverlays).
---@param game Meridian
function MeridianLogView.render(game)
    local frame = MeridianChart.place(Window:width(), Window:height())
    ---@type LandmarkFind|nil
    local shown = nil
    for _, find in ipairs(Landmarks.found) do
        if find.id == MeridianChart.picked then shown = find end
    end
    Gui:beginLayer()
    Gui:beginStackContainer()
    Gui:setScale(frame.s)
    Gui:setAlignment(AlignHorizontal.Stretch, AlignVertical.Stretch)
    Gui:setChildrenAlignment(AlignHorizontal.Left, AlignVertical.Center)
    Gui:setPaddingEx(frame.panelX / frame.s, 0, 0, 0)
    Gui:beginVerticalContainer()
    Gui:setFixedWidth(MeridianChart.PANEL_W)
    Gui:setChildrenAlignment(AlignHorizontal.Left, AlignVertical.Top)
    Gui:setSpacing(16)
    if shown then
        -- (a little in, so that its right edge is not cut off)
        page(game, shown, MeridianChart.PANEL_W - 4)
    else
        Gui:text("Nothing charted yet.", E.font(18), C.sub)
    end
    Gui:endContainer()
    Gui:endContainer()
    Gui:endLayer()
end

return MeridianLogView
