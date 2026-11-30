local S = require("UI.HmGui.Views.Gameplay.StationTabs.Shared")
local ProfessionTracks = require("Modules.Progression.ProfessionTracks")
local StationFrame = S.StationFrame
local C, F = StationFrame.C, StationFrame.F
local px, txt, cell = StationFrame.px, StationFrame.txt, StationFrame.cell
local rule = StationFrame.rule
local RIGHT = AlignHorizontal.Right

local function careerTab(station, W, H)
    local tracks = ProfessionTracks:all()
    StationFrame.panel(W, H)
    StationFrame.titleBar("CAREER  ·  PROFESSION TRACKS",
        "Passive bonuses earned automatically through mining, salvaging, industry, combat, and exploration")

    Gui:beginVerticalContainer()
    Gui:setAlignment(AlignHorizontal.Stretch, AlignVertical.Stretch)
    Gui:setPadding(px(24), px(18))
    Gui:setSpacing(px(14))

    local barW = math.floor(W - 96)
    for _, t in ipairs(tracks) do
        local col = Color(t.color[1] or 0.7, t.color[2] or 0.85, t.color[3] or 1.0, 1.0)
        Gui:beginVerticalContainer()
        Gui:setAlignment(AlignHorizontal.Stretch, AlignVertical.Top)
        Gui:setPadding(px(16), px(12))
        Gui:setSpacing(px(6))
        Gui:setBackgroundColor(Color(0.03, 0.05, 0.09, 0.80))
        Gui:setBorderWidth(1)
        Gui:setBorderColor(Color(t.color[1] or 0.3, t.color[2] or 0.7, t.color[3] or 1.0, 0.35))

        -- Header row: Track name + Rank title | XP progress
        Gui:beginHorizontalContainer()
        Gui:setAlignment(AlignHorizontal.Stretch, AlignVertical.Center)
        txt(string.format("%s  —  %s (Rank %d/%d)", t.name:upper(), t.title, t.rank, t.maxRank), F.HEAD, 16, col)
        Gui:beginHorizontalContainer()
        Gui:setAlignment(AlignHorizontal.Right, AlignVertical.Center)
        local xpText = t.nextXp and string.format("%d / %d XP", t.xp, t.nextXp) or string.format("%d XP (MAX)", t.xp)
        txt(xpText, F.MONO, 14, C.DIM)
        Gui:endContainer()
        Gui:endContainer()

        -- XP progress bar
        local frac = t.nextXp and math.min(1, t.xp / math.max(1, t.nextXp)) or 1
        local fillW = math.max(2, math.floor(barW * frac + 0.5))
        Gui:beginStackContainer()
        Gui:setFixedSize(px(barW), px(8))
        Gui:setBackgroundColor(Color(0.02, 0.04, 0.07, 0.95))
        Gui:beginStackContainer()
        Gui:setAlignment(AlignHorizontal.Left, AlignVertical.Stretch)
        Gui:setFixedSize(px(fillW), px(8))
        Gui:setBackgroundColor(col)
        Gui:endContainer()
        Gui:endContainer()

        -- Perk & description
        Gui:beginHorizontalContainer()
        Gui:setAlignment(AlignHorizontal.Stretch, AlignVertical.Center)
        txt("Active perk: " .. t.perk, F.MONO, 13, C.TEXT)
        Gui:beginHorizontalContainer()
        Gui:setAlignment(AlignHorizontal.Right, AlignVertical.Center)
        txt(t.description, F.BODY, 12, C.DIM)
        Gui:endContainer()
        Gui:endContainer()

        Gui:endContainer()
    end

    Gui:endContainer()
    StationFrame.endPanel()
end

return careerTab
