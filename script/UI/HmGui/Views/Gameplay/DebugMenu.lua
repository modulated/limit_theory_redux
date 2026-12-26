local UIMouse = require("Input.UIMouse")
local CursorManager = require("Input.CursorManager")
local Sfx = require("Shared.Audio.Sfx")
local Hulls = require("Shared.Registries.Hulls")
local Items = require("Shared.Registries.Items")
local ItemTiers = require("Shared.Definitions.ItemTiers")
local Factions = require("Modules.NPC.Factions")
local SkyEvents = require("Modules.CelestialObjects.Managers.SkyEvents")
local PlayerWallet = require("Modules.Economy.Managers.PlayerWallet")
local PlayerFleet = require("Modules.Constructs.Managers.PlayerFleet")
local ItemTooltip = require("UI.HmGui.Components.Hud.ItemTooltip")
local TextEntry = require("UI.HmGui.Components.TextEntry")
local ScrollBar = require("UI.HmGui.Components.ScrollBar")
local LineIcon = require("UI.HmGui.Components.LineIcon")
local Motion = require("UI.HmGui.Components.Motion")
local StationFrame = require("UI.HmGui.Views.Gameplay.StationFrame")
local E = require("UI.HmGui.Styles.EdgeStyle")
local C = E.color

-- The debug menu (~): for testing, not for play. A drawer on the right edge
-- of the screen, in the look of the left one (WindowsPanel):
--
--   +----------------------------------------------+
--   | DEBUG  [ search everything            x ]  ~ |
--   +-----------+----------------------------------+
--   | Ship      |  [Aegis Cell]        +1 +10 +100 |
--   | Hulls     |  [Arc Lance]         +1 +10 +100 |
--   | Spawn     |  ...                             |
--   | Systems   |                                  |
--   | All items |                                  |
--   | Ore  ...  |                                  |
--   +-----------+----------------------------------+
--
-- Everything it can do is one line (DebugEntry) of one section, and the
-- search looks through all of them at once; the sections then say how many
-- they hold of what was found, and a click on one narrows it to that. The
-- game's own (Meridian:debug*) does the work. Drawn over the flight view
-- and the station screen alike.

--- One button at the end of a line.
---@class (exact) DebugButton
---@field label string
---@field width number
---@field on? fun(game: Meridian): boolean lit while true
---@field run fun(game: Meridian)

--- One line of the menu.
---@class (exact) DebugEntry
---@field section string
---@field text string
---@field note? string a dim word or two after the text
---@field item? ItemDefinition drawn as its icon and link
---@field value? fun(game: Meridian): string a figure in place of the note
---@field find string what the search looks in, lower case
---@field buttons DebugButton[]

--- A section's head among the results, or an entry.
---@class (exact) DebugRow
---@field head? string
---@field count? integer
---@field entry? DebugEntry

---@class (exact) DebugMenu
---@field SEARCH_ID string
---@field section string the section open while nothing is searched for
---@field narrowed string|nil the one the results are narrowed to
---@field first integer the first row shown
---@field entries fun(game: Meridian): DebugEntry[]
---@field sections fun(list: DebugEntry[]): string[]
---@field matching fun(list: DebugEntry[], query: string): DebugEntry[]
---@field rows fun(list: DebugEntry[], section: string|nil): DebugRow[]
---@field render fun()
local DebugMenu = {
    SEARCH_ID = "debug",
    section = "Ship",
    narrowed = nil,
    first = 1,
}

local SHIP, HULLS, SPAWN, SYSTEMS = "Ship", "Hulls", "Spawn", "Systems"
local ALL_ITEMS = "All items"

-- Design pixels
local WIDTH = 720      -- the drawer, fade included
local FADE = 60        -- how much of it fades into the screen
local PAD = 20
local INNER = WIDTH - FADE - PAD
local RAIL = 156       -- the sections
local GAP = 20
local LIST = INNER - RAIL - GAP
local GUTTER = E.SCROLLBAR_GUTTER
local TOP, BOTTOM = 16, 70 -- from the screen's (the row of keys stays clear)
local HEAD_H = 48
local ROW_H = 32
local RAIL_H = 27

------------------------------------------------------------------------------
-- What there is

---@param section string
---@param text string
---@param note string|nil
---@param buttons DebugButton[]
---@param words string|nil more for the search to find it by
---@return DebugEntry
local function entry(section, text, note, buttons, words)
    return {
        section = section, text = text, note = note, buttons = buttons,
        find = table.concat({ text, section, note or "", words or "" }, " "):lower(),
    }
end

---@param list DebugEntry[]
local function addShip(list)
    ---@param text string
    ---@param words string
    ---@param run fun(game: Meridian)
    local function act(text, words, run)
        list[#list + 1] = entry(SHIP, text, nil, { { label = "Do it", width = 64, run = run } }, words)
    end
    act("Arm every mount", "weapons guns fit", function(game) game:debugArmShip() end)
    act("Repair and recharge", "heal hull shield health", function(game) game:debugRepair() end)
    list[#list + 1] = entry(SHIP, "God mode", "nothing hurts you", { {
        label = "On", width = 64,
        on = function(game) return game.debugGod == true end,
        run = function(game) game.debugGod = not game.debugGod end,
    } }, "invulnerable")
    list[#list + 1] = entry(SHIP, "Reveal ships", "whatever your sensors see", { {
        label = "On", width = 64,
        on = function() return Config.game.debug ~= nil and Config.game.debug.revealShips == true end,
        run = function() Config.game.debug.revealShips = not Config.game.debug.revealShips end,
    } }, "sensors show npcs")
    ---@type DebugButton[]
    local sights = {}
    ---@param label string
    ---@param kind SkyKind
    ---@param age number|nil
    local function sight(label, kind, age)
        sights[#sights + 1] = { label = label, width = 78, run = function() SkyEvents:force(kind, age) end }
    end
    sight("Supernova", "supernova")
    sight("Remnant", "supernova", 14400)
    sight("Comet", "comet", 300)
    sight("New star", "birth")
    sight("Pulsar", "pulsar")
    sight("Meteor", "meteor")
    list[#list + 1] = entry(SHIP, "Sky", "put one in view", sights, "supernova comet pulsar meteor star nebula")
    ---@type DebugButton[]
    local sums = {}
    ---@param label string
    ---@param n integer
    local function give(label, n)
        ---@param game Meridian
        local function run(game) game:debugGiveCredits(n) end
        sums[#sums + 1] = { label = label, width = 52, run = run }
    end
    give("+10k", 10000)
    give("+100k", 100000)
    give("+1M", 1000000)
    give("+10M", 10000000)
    local credits = entry(SHIP, "Credits", nil, sums, "money wallet cash")
    ---@return string
    credits.value = function() return PlayerWallet.format(PlayerWallet:get()) end
    list[#list + 1] = credits
end

---@param list DebugEntry[]
local function addHulls(list)
    for _, hull in ipairs(Hulls:getAll()) do
        list[#list + 1] = entry(HULLS, hull.displayName, string.format("%s  %s", hull.class, hull.role or ""), { {
            label = "Fly", width = 64,
            on = function()
                local flown = PlayerFleet.hullOf(PlayerFleet:active())
                return flown ~= nil and flown.id == hull.id
            end,
            run = function(game) game:debugFlyHull(hull) end,
        } }, "fly ship class")
    end
end

---@param list DebugEntry[]
local function addSpawns(list)
    ---@type DebugEntry[]
    local found = {}
    for role, def in pairs(Config.game.npc.roles or {}) do
        -- (roles are named in the config: "blockadeRunner" reads as two words)
        local name = role:gsub("(%l)(%u)", "%1 %2"):lower()
        name = name:sub(1, 1):upper() .. name:sub(2)
        found[#found + 1] = entry(SPAWN, name, def.faction and Factions.name(def.faction) or nil, { {
            label = "Spawn", width = 64, run = function(game) game:debugSpawn(role) end,
        } }, role .. " npc")
    end
    table.sort(found, function(a, b) return a.text < b.text end)
    for _, e in ipairs(found) do list[#list + 1] = e end
end

---@param list DebugEntry[]
---@param galaxy Galaxy|nil
local function addSystems(list, galaxy)
    for _, system in ipairs(galaxy and galaxy.systems or {}) do
        list[#list + 1] = entry(SYSTEMS, system.name, nil, { {
            label = "Jump", width = 64,
            on = function(game) return game.currentSystemId == system.id end,
            run = function(game) game:debugJump(system.id) end,
        } }, "jump travel")
    end
end

---@param list DebugEntry[]
local function addItems(list)
    ---@type DebugEntry[]
    local found = {}
    for _, def in pairs(Items.byName) do
        if def.group and def.group ~= "Currency" then
            ---@type DebugButton[]
            local buttons = {}
            for i, n in ipairs({ 1, 10, 100 }) do
                ---@param game Meridian
                local function run(game) game:debugGiveItem(def, n) end
                buttons[i] = { label = "+" .. n, width = 30 + 7 * i, run = run }
            end
            -- Found by its tier, and what its tooltip says it does, too
            ---@type string[]
            local words = { "t" .. ItemTiers.tierOf(def), def.name }
            local card = ItemTiers.describe(def)
            if card then
                words[#words + 1] = card.group
                words[#words + 1] = card.badge
                for _, stat in ipairs(card.stats) do words[#words + 1] = stat.label end
            end
            local e = entry(def.group, def.displayName, nil, buttons, table.concat(words, " "))
            e.item = def
            found[#found + 1] = e
        end
    end
    table.sort(found, function(a, b)
        if a.section ~= b.section then return a.section < b.section end
        if a.text ~= b.text then return a.text < b.text end
        return a.find < b.find
    end)
    for _, e in ipairs(found) do list[#list + 1] = e end
end

---@type DebugEntry[]|nil
local known = nil
---@type Galaxy|nil
local knownGalaxy = nil

--- Everything the menu can do, section by section (made once a galaxy).
---@param game Meridian
---@return DebugEntry[]
function DebugMenu.entries(game)
    if known and knownGalaxy == game.galaxy then return known end
    ---@type DebugEntry[]
    local list = {}
    addShip(list)
    addHulls(list)
    addSpawns(list)
    addSystems(list, game.galaxy)
    addItems(list)
    known, knownGalaxy = list, game.galaxy
    return list
end

--- The sections of a list, in its order.
---@param list DebugEntry[]
---@return string[]
function DebugMenu.sections(list)
    ---@type string[]
    local names = {}
    for _, e in ipairs(list) do
        if names[#names] ~= e.section then names[#names + 1] = e.section end
    end
    return names
end

--- The entries that hold every word of `query` ("" is all of them), in any
--- order; in each section the ones whose name starts with it come first,
--- then the ones with it anywhere in their name.
---@param list DebugEntry[]
---@param query string lower case
---@return DebugEntry[]
function DebugMenu.matching(list, query)
    if query == "" then return list end
    ---@type string[]
    local words = {}
    for word in query:gmatch("%S+") do words[#words + 1] = word end
    ---@param e DebugEntry
    ---@return boolean
    local function has(e)
        for _, word in ipairs(words) do
            if not e.find:find(word, 1, true) then return false end
        end
        return true
    end
    ---@type DebugEntry[]
    local found = {}
    ---@type DebugEntry[], DebugEntry[], DebugEntry[]
    local first, named, rest = {}, {}, {}
    ---@type string|nil
    local section = nil
    local function flush()
        for _, part in ipairs({ first, named, rest }) do
            for _, e in ipairs(part) do found[#found + 1] = e end
        end
        first, named, rest = {}, {}, {}
    end
    for _, e in ipairs(list) do
        if e.section ~= section then
            flush()
            section = e.section
        end
        if has(e) then
            local at = e.text:lower():find(query, 1, true)
            local part = at == 1 and first or (at and named or rest)
            part[#part + 1] = e
        end
    end
    flush()
    return found
end

--- The rows to show of a list: one section's, or every one's (nil; or every
--- item's) under a head each.
---@param list DebugEntry[]
---@param section string|nil
---@return DebugRow[]
function DebugMenu.rows(list, section)
    ---@type DebugRow[]
    local rows = {}
    ---@type DebugRow|nil
    local head = nil
    for _, e in ipairs(list) do
        if section == nil or (section == ALL_ITEMS and e.item) then
            if not head or head.head ~= e.section then
                head = { head = e.section, count = 0 }
                rows[#rows + 1] = head
            end
            head.count = head.count + 1
            rows[#rows + 1] = { entry = e }
        elseif section == e.section then
            rows[#rows + 1] = { entry = e }
        end
    end
    return rows
end

------------------------------------------------------------------------------
-- Drawing it

---@return boolean
local function pressed()
    return Input:mouse():isPressed(MouseControl.Left)
end

--- One section in the rail; returns whether it was clicked.
---@param name string
---@param count integer
---@param on boolean
---@return boolean
local function railRow(name, count, on)
    local live = count > 0
    Gui:beginStackContainer()
    Gui:setFixedSize(RAIL, RAIL_H)
    local hover = live and Gui:isMouseOver(FocusType.Mouse)
    if hover then
        Sfx.hover("debug.rail|" .. name)
        CursorManager:want("interact")
    end
    Gui:setBackgroundColor(on and C.tealWash or (hover and C.hover or C.none))
    Gui:beginStackContainer()
    Gui:setFixedSize(2, RAIL_H)
    Gui:setAlignment(AlignHorizontal.Left, AlignVertical.Top)
    Gui:setBackgroundColor(on and C.teal or C.none)
    Gui:endContainer()
    Gui:beginStackContainer()
    Gui:setPadding(10, 0)
    Gui:setAlignment(AlignHorizontal.Left, AlignVertical.Center)
    E.splitRow(RAIL - 20, name, tostring(count), {
        leftFont = E.font(E.type.body, "medium"),
        leftColor = not live and C.disabled or ((on or hover) and C.text or C.sub),
        rightColor = on and C.value or C.dim,
    })
    Gui:endContainer()
    Gui:endContainer()
    local click = hover and pressed()
    if click then Sfx.play("ui_click", 0.6) end
    return click
end

--- The sections, with how many of `found` each holds; returns the one
--- clicked, or `false` for all the results.
---@param all DebugEntry[]
---@param found DebugEntry[]
---@param searching boolean
---@param open string|nil
---@return string|false|nil
local function rail(all, found, searching, open)
    ---@type table<string, integer>
    local counts = {}
    local items = 0
    for _, e in ipairs(found) do
        counts[e.section] = (counts[e.section] or 0) + 1
        if e.item then items = items + 1 end
    end
    ---@type string|false|nil
    local picked = nil
    Gui:beginVerticalContainer()
    Gui:setFixedWidth(RAIL)
    Gui:setSpacing(1)
    if searching then
        if railRow("All results", #found, open == nil) then picked = false end
        E.gap(1, 8)
    end
    for _, name in ipairs({ SHIP, HULLS, SPAWN, SYSTEMS }) do
        if railRow(name, counts[name] or 0, open == name) then picked = name end
    end
    E.gap(1, 8)
    if railRow(ALL_ITEMS, items, open == ALL_ITEMS) then picked = ALL_ITEMS end
    for _, name in ipairs(DebugMenu.sections(all)) do
        if name ~= SHIP and name ~= HULLS and name ~= SPAWN and name ~= SYSTEMS then
            if railRow(name, counts[name] or 0, open == name) then picked = name end
        end
    end
    Gui:endContainer()
    return picked
end

--- An item's picture, or its kind's line icon where it has none.
---@param item ItemDefinition
local function itemIcon(item)
    Gui:beginStackContainer()
    Gui:setFixedSize(24, 24)
    Gui:setChildrenAlignment(AlignHorizontal.Center, AlignVertical.Center)
    local tex, uv = StationFrame.itemTexture(item)
    if tex and uv then
        Gui:image(tex)
        Gui:setImageUv(uv[1], uv[2], uv[3], uv[4])
        Gui:setImageSmooth(true)
        Gui:setFixedSize(24, 24)
    else
        LineIcon.draw(StationFrame.iconKind(item), 18, C.sub)
    end
    Gui:endContainer()
end

---@param game Meridian
---@param e DebugEntry
---@param width number
local function entryRow(game, e, width)
    local buttonsW = 0
    for _, b in ipairs(e.buttons) do buttonsW = buttonsW + b.width + 6 end -- (4 apart, and their borders)
    E.splitRow(width, function(availW)
        Gui:beginHorizontalContainer()
        Gui:setAlignment(AlignHorizontal.Left, AlignVertical.Center)
        Gui:setChildrenAlignment(AlignHorizontal.Left, AlignVertical.Center)
        Gui:setSpacing(8)
        if e.item then
            itemIcon(e.item)
            ItemTooltip.link(e.item, { size = E.type.body, maxChars = 38 })
        else
            local font = E.font(E.type.body, "medium")
            Gui:text(E.truncate(e.text, font, availW), font, C.text)
            local note = e.value and e.value(game) or e.note
            if note then
                Gui:text(note, e.value and E.mono(E.type.mono) or E.font(E.type.caption), e.value and C.gold or C.dim)
            end
        end
        Gui:endContainer()
    end, function()
        Gui:beginHorizontalContainer()
        Gui:setSpacing(4)
        for _, b in ipairs(e.buttons) do
            local on = b.on ~= nil and b.on(game)
            if E.rowButton(b.label == "On" and not on and "Off" or b.label, b.width, on, true, 22,
                    e.section .. "|" .. e.find .. "|" .. b.label) then
                Sfx.play("ui_click", 0.6)
                b.run(game)
            end
        end
        Gui:endContainer()
    end, { rightWidth = buttonsW, height = ROW_H })
end

--- The rows, as many as fit; the wheel and the bar move through the rest.
---@param game Meridian
---@param rows DebugRow[]
---@param height number
local function rowList(game, rows, height)
    local visible = math.max(1, math.floor(height / ROW_H))
    local maxFirst = math.max(1, #rows - visible + 1)
    Gui:beginStackContainer()
    Gui:setFixedSize(LIST, height)
    Gui:setClipping(true)
    if Gui:isMouseOver(FocusType.Scroll) then
        local wheel = Input:mouse():value(MouseControl.ScrollY)
        if math.abs(wheel) > 0.01 then
            local by = math.max(1, math.floor(math.abs(wheel))) * 3
            DebugMenu.first = DebugMenu.first - (wheel > 0 and by or -by)
        end
    end
    DebugMenu.first = math.max(1, math.min(DebugMenu.first, maxFirst))
    if maxFirst > 1 then
        local pos, size = Gui:containerPos(), Gui:containerSize()
        local hit = GUTTER * Gui:containerScale()
        local f = ScrollBar.drag("debug", pos.x + size.x - hit, pos.y, hit, size.y,
            (DebugMenu.first - 1) / (maxFirst - 1), visible / #rows)
        if f then DebugMenu.first = 1 + math.floor(f * (maxFirst - 1) + 0.5) end
    end
    local width = LIST - GUTTER

    Gui:beginVerticalContainer()
    Gui:setAlignment(AlignHorizontal.Left, AlignVertical.Top)
    for i = DebugMenu.first, math.min(#rows, DebugMenu.first + visible - 1) do
        local row = rows[i]
        Gui:beginStackContainer()
        Gui:setFixedSize(width, ROW_H)
        Gui:setChildrenAlignment(AlignHorizontal.Left, AlignVertical.Center)
        if row.entry then
            entryRow(game, row.entry, width)
        else
            E.splitRow(width, (row.head or ""):upper(), tostring(row.count or 0), {
                height = ROW_H,
                leftFont = E.font(E.type.label, "medium"),
                leftColor = C.dim,
                rightColor = C.dim,
            })
        end
        Gui:beginStackContainer()
        Gui:setFixedSize(width, 1)
        Gui:setAlignment(AlignHorizontal.Left, AlignVertical.Bottom)
        Gui:setBackgroundColor(row.head and C.hair or C.hairSoft)
        Gui:endContainer()
        Gui:endContainer()
    end
    if #rows == 0 then
        Gui:text("Nothing by that name.", E.font(E.type.body), C.dim)
    end
    Gui:endContainer()

    if maxFirst > 1 then
        ScrollBar.draw(4, height, (DebugMenu.first - 1) / (maxFirst - 1), visible / #rows,
            ScrollBar.dragging("debug"), ScrollBar.hovered("debug"))
    end
    Gui:endContainer()
end

--- Where what is clicked goes, or what a section is.
---@param game Meridian
---@param open string|nil
---@return string
local function hintOf(game, open)
    if open == nil then return "In all of it; pick a section to narrow it down" end
    if open == SHIP then
        local ship = PlayerFleet:active()
        local hull = PlayerFleet.hullOf(ship)
        return string.format("Flying %s (%s)", ship and ship.name or "-", hull and hull.displayName or "-")
    end
    if open == HULLS then return "A new, empty ship of it, where you are" end
    if open == SPAWN then return "Beside you, with its escorts" end
    if open == SYSTEMS then return game.docked and "Undock first" or "Straight there: no gate, no fuel" end
    return game.docked and "Items go into this station's storage" or "Items go into the ship's hold, room or not"
end

-- What was worked out for the search and section shown, until one changes
---@type string|nil
local lastShown = nil
---@type DebugEntry[]
local lastAll, found = {}, {}
---@type DebugRow[]
local rows = {}
---@type string
local lastQuery = ""

function DebugMenu.render()
    local game = Meridian
    if not (game and game:isDebugMenuOpen() and game.playerShip) or game:isPaused() then return end
    local s = E.hudScale()
    local height = Window:height() / s - TOP - BOTTOM

    Gui:beginStackContainer()
    Gui:setScale(s)
    Gui:setAlignment(AlignHorizontal.Stretch, AlignVertical.Stretch)
    Gui:setChildrenAlignment(AlignHorizontal.Right, AlignVertical.Top)
    Gui:setPaddingEx(0, TOP, 0, BOTTOM)

    Gui:beginStackContainer()
    Gui:setFixedSize(WIDTH, height)
    local over = Gui:isMouseOver(FocusType.Scroll)
    -- Solid, unlike the left drawer: the overview or a station's page is
    -- under it, and would read through
    Gui:beginStackContainer()
    Gui:setAlignment(AlignHorizontal.Stretch, AlignVertical.Stretch)
    Gui:setBackgroundColor(C.bgDeep)
    Gui:setBackgroundFade("right", WIDTH - FADE, FADE)
    Gui:endContainer()
    Gui:setAlpha(Motion.appear("debug"))

    Gui:beginVerticalContainer()
    Gui:setAlignment(AlignHorizontal.Right, AlignVertical.Top)
    Gui:setFixedWidth(INNER + PAD)

    Gui:beginHorizontalContainer()
    Gui:setFixedSize(INNER, HEAD_H)
    Gui:setSpacing(GAP)
    Gui:setChildrenAlignment(AlignHorizontal.Left, AlignVertical.Center)
    Gui:beginHorizontalContainer()
    Gui:setFixedWidth(RAIL)
    Gui:setSpacing(8)
    Gui:setChildrenAlignment(AlignHorizontal.Left, AlignVertical.Center)
    Gui:text("DEBUG", E.font(E.type.title, "medium"), C.text)
    E.keycap("~")
    Gui:endContainer()
    local query = TextEntry.search(DebugMenu.SEARCH_ID, {
        width = LIST - 2, height = 28,
        hint = "Search items, hulls, ships, systems...",
        font = E.font(E.type.body, nil, s),
        size = E.effectiveSize(E.type.body, s),
        pad = 10,
        colors = {
            box = C.panel, edge = C.edge, edgeOn = C.teal, hint = C.dim, text = C.text,
            select = E.alpha(C.teal, 0.30), cross = C.dim, crossOn = C.text,
        },
        onTyped = Sfx.tick,
    })
    Gui:endContainer()
    E.hairline(INNER)
    E.gap(1, 12)

    -- A new search is of everything
    if query ~= lastQuery then DebugMenu.narrowed, lastQuery = nil, query end
    local searching = query ~= ""
    local open = DebugMenu.section ---@type string|nil
    if searching then open = DebugMenu.narrowed end
    local shown = query .. "|" .. (open or "")
    local all = DebugMenu.entries(game)
    if shown ~= lastShown or all ~= lastAll then
        lastShown, lastAll = shown, all
        DebugMenu.first = 1
        found = DebugMenu.matching(all, query)
        rows = DebugMenu.rows(found, open)
    end
    local bodyH = height - HEAD_H - 1 - 12 - PAD
    Gui:beginHorizontalContainer()
    Gui:setSpacing(GAP)
    Gui:setChildrenAlignment(AlignHorizontal.Left, AlignVertical.Top)
    local picked = rail(all, found, searching, open)
    Gui:beginVerticalContainer()
    Gui:setSpacing(6)
    Gui:text(hintOf(game, open), E.font(E.type.caption), C.dim)
    rowList(game, rows, bodyH - 24)
    Gui:endContainer()
    Gui:endContainer()

    Gui:endContainer()
    Gui:endContainer()
    Gui:endContainer()

    if picked ~= nil then
        if searching then
            DebugMenu.narrowed = picked or nil
        elseif picked then
            DebugMenu.section = picked
        end
    end
    if over then UIMouse.claim() end
end

return DebugMenu
