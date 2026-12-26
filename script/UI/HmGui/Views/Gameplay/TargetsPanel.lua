local UIMouse = require("Input.UIMouse")
local GeneralActions = require("Input.ActionBindings.GeneralActions")
local ContextMenu = require("UI.HmGui.Views.Gameplay.ContextMenu")
local SystemOverview = require("Modules.Navigation.Systems.SystemOverview")
local PhysicsComponents = require("Modules.Physics.Components")
local ConstructComponents = require("Modules.Constructs.Components")
local CoreComponents = require("Modules.Core.Components")
local UniverseScaleConfig = require("Config.Gen.UniverseScaleConfig")
local HudLanes = require("UI.HmGui.Components.Hud.HudLanes")
local HudSlot = require("UI.HmGui.Components.Hud.HudSlot")
local DamageBar = require("UI.HmGui.Components.Hud.DamageBar")
local WeaponsPanel = require("UI.HmGui.Views.Gameplay.WeaponsPanel")
local ResourceZones = require("Modules.Exploration.Managers.ResourceZones")
local PoiIcons = require("UI.PoiIcons")
local Cache = require("Render.Cache")

-- The targets, top centre: a card for each thing the player has targeted
-- (Meridian:targetList), ships, rocks and the rest. A card has its icon in a
-- square of corner brackets, what it is, how far, and a bar and a number for
-- how much is left of it: "50% S" of its shield and "100% H" of its hull, or
-- a rock's units. The bars show what each hit took (DamageBar).
--
-- What a card says without a word, and without color alone:
--   big, long brackets     the selected target: what a weapon group turned on
--                          fires at, or the mining laser's rock
--   small but bright, with the player's guns are firing at it: the keys of
--   keys under the bars    their weapon groups
--   small and dim          neither
--
--   left click    select it
--   X             clear it (in place of the distance, the cursor on the card)
--   right click   the menu: select, attack / hold fire, mine, look at,
--                 approach, show on map, clear
--
-- With the cursor free (the overview open, a window up), as the action bar.

local TargetsPanel = {}

local E = require("UI.HmGui.Styles.EdgeStyle")
local NpcWarp = require("Modules.NPC.Managers.NpcWarp")
local C = E.color

local TOP_PAD = 22
local LANE_GAP = 8
local CARD_GAP = 16
local PAD = 6              -- inside a card's edge
local SIDE_ROOM = 640      -- the overview's and the side panels' share of the screen's width
local KEY_ROW = 18

--- A card's sizes, in design pixels.
---@class (exact) TargetCardSize
---@field width number
---@field square number the icon's bracketed square
---@field bar number how thick the bars are
---@field number number the numbers' size
---@field name number the name's size
---@field row number how far apart the bars are, at least

---@type TargetCardSize
local SELECTED = { width = 312, square = 64, bar = 11, number = 15, name = 16, row = 19 }
---@type TargetCardSize
local OTHERS = { width = 216, square = 44, bar = 6, number = E.type.mono, name = E.type.title, row = 14 }

local clock = TimeStamp.Now()

--- What each target's bars are up to, by entity id.
---@class (exact) TargetBars
---@field shield DamageBarState
---@field hull DamageBarState

---@type table<string, TargetBars>
local bars = {}

---@param entity Entity
---@return Position|nil, number
local function place(entity)
    local rbCmp = entity:get(PhysicsComponents.RigidBody)
    local body = rbCmp and rbCmp:getRigidBody()
    if body then return body:getPos(), body:getBoundingRadius() or 0 end
    local t = entity:get(PhysicsComponents.Transform)
    return t and t:getPos(), 0
end

--- How far to it, surface to ship; or that it is at warp.
---@param game Meridian
---@param entry TargetListEntry
---@return string
local function distanceText(game, entry)
    local record = entry.kind == "ship" and game.npcs and game.npcs:recordOf(entry.entity)
    if record and NpcWarp.inRift(record) then return "In warp" end
    local here = game.playerShip and place(game.playerShip)
    local there, radius = place(entry.entity)
    radius = entry.kind == "rock" and entry.rock and game:rockRadius(entry.rock) or game:targetEdge(entry.entity, radius)
    if not here or not there then return "" end
    local dx, dy, dz = there.x - here.x, there.y - here.y, there.z - here.z
    return UniverseScaleConfig:formatDistance(math.max(0, math.sqrt(dx * dx + dy * dy + dz * dz) - radius))
end

--- How much is left of a part of it, 0 to 1.
---@param left number
---@param most number
---@return number
local function share(left, most) return most > 0 and left / most or 0 end

--- A ship's bars, brought up to `now`; nil for what has neither shield nor hull.
---@param entity Entity
---@param now number
---@return TargetBars|nil, boolean shielded
local function barsOf(entity, now)
    local defense = entity:get(ConstructComponents.Defense)
    local health = entity:get(CoreComponents.Health)
    if not health or health:getMaxHealth() <= 0 then return nil, false end
    local shielded = defense ~= nil and defense:getMaxShield() > 0
    local shield = defense and share(defense:getCurrentShield(), defense:getMaxShield()) or 0
    local hull = share(health:getCurrentHealth(), health:getMaxHealth())
    local key = tostring(entity.id)
    local own = bars[key]
    if not own then
        own = { shield = DamageBar.new(shield, now), hull = DamageBar.new(hull, now) }
        bars[key] = own
    end
    DamageBar.step(own.shield, shield, now)
    DamageBar.step(own.hull, hull, now)
    return own, shielded
end

--- Forget the bars of what is no longer a target.
---@param list TargetListEntry[]
local function forgetOthers(list)
    ---@type table<string, TargetBars>
    local kept = {}
    for _, entry in ipairs(list) do
        local key = tostring(entry.entity.id)
        kept[key] = bars[key]
    end
    bars = kept
end

--- A card's rows are as tall as their text, at a small HUD scale.
---@param size TargetCardSize
---@return number
local function rowHeight(size)
    return math.max(size.row, math.ceil(E.mono(size.number):getLineHeight()))
end

---@param size TargetCardSize
---@return number
local function nameHeight(size)
    return math.ceil(math.max(E.font(size.name, "medium"):getLineHeight(), E.mono(E.type.mono):getLineHeight()))
end

--- How tall a card is: the keys' row is kept for a ship with no guns on it,
--- so nothing below moves as they open up.
---@param size TargetCardSize
---@return number
local function cardHeight(size)
    local rows = nameHeight(size) + 2 * rowHeight(size) + 4 + math.max(KEY_ROW, rowHeight(OTHERS))
    return PAD * 2 + math.max(size.square, rows)
end

--- One bar with its number after it.
---@param bar DamageBarState
---@param text string
---@param color Color
---@param textColor Color
---@param size TargetCardSize
---@param width number
local function drawRow(bar, text, color, textColor, size, width)
    local h = rowHeight(size)
    local font = E.mono(size.number)
    local numberW = math.ceil(font:getSize("100% H").z)
    Gui:beginHorizontalContainer()
    Gui:setClipping(false)
    Gui:setSpacing(0)
    DamageBar.draw(bar, math.max(1, width - numberW - 8), h, size.bar, color)
    Gui:beginStackContainer()
    Gui:setFixedSize(numberW + 8, h)
    Gui:text(text, font, textColor)
    Gui:setAlignment(AlignHorizontal.Right, AlignVertical.Center)
    Gui:endContainer()
    Gui:endContainer()
end

---@param value number 0 to 1
---@return integer percent never 0 while something is left
local function percent(value)
    ---@type integer
    local whole = math.floor(value * 100 + 0.5)
    return value > 0 and math.max(1, whole) or whole
end

--- What is left of it, a row each: shield and hull, or a rock's ore.
---@param entry TargetListEntry
---@param own TargetBars|nil
---@param shielded boolean
---@param mining boolean
---@param lit boolean
---@param size TargetCardSize
---@param width number
---@param now number
local function drawStatus(entry, own, shielded, mining, lit, size, width, now)
    local textColor = lit and C.text or C.dim
    if entry.kind == "rock" then
        local rock = entry.rock and entry.rock.rock
        if rock then
            drawRow(DamageBar.new(share(rock.yield, rock.yieldMax), now), string.format("%d", math.floor(rock.yield)),
                mining and C.teal or (lit and C.rock or E.alpha(C.rock, 0.6)), textColor, size, width)
        end
    elseif own then
        if shielded then
            drawRow(own.shield, string.format("%d%% S", percent(own.shield.value)),
                lit and C.teal or C.tealSoft, textColor, size, width)
        end
        drawRow(own.hull, string.format("%d%% H", percent(own.hull.value)),
            own.hull.value < 0.35 and (lit and C.hostile or C.hostileSoft) or (lit and C.muted or C.disabled),
            textColor, size, width)
    end
end

--- The icon in its square of brackets: long ones round the selected target.
---@param entry TargetListEntry
---@param active boolean
---@param lit boolean
---@param color Color
---@param jolt number
---@param side number
local function drawSquare(entry, active, lit, color, jolt, side)
    Gui:beginStackContainer()
    Gui:setClipping(false)
    Gui:setFixedSize(side, side)
    Gui:setBackgroundColor(E.alpha(C.panel, 0.62))
    local half = side * 0.5 + jolt
    HudSlot.brackets(active and C.text or (lit and C.sub or C.muted), active and 2 or 1.4, side, half,
        active and side * 0.32 or 6)
    ---@type string|nil
    local kind = "asteroid"
    if entry.kind ~= "rock" then
        kind = PoiIcons.kindOfEntry({ entity = entry.entity, resourceZone = ResourceZones:zoneOf(entry.entity),
            salvage = entry.kind == "salvage" })
    end
    if kind then
        Gui:image(Cache.Texture("poi-icon/" .. kind, true))
        Gui:setImageColor(lit and color or E.alpha(color, 0.65))
        Gui:setFixedSize(math.floor(side * 0.78), math.floor(side * 0.78))
        Gui:setAlignment(AlignHorizontal.Center, AlignVertical.Center)
    end
    Gui:endContainer()
end

--- The keys of the guns firing at it (+: some off the action bar), or that
--- it is being mined.
---@param firing integer[]
---@param mining boolean
local function drawKeys(firing, mining)
    Gui:beginHorizontalContainer()
    Gui:setSpacing(4)
    for _, group in ipairs(firing) do
        Gui:beginStackContainer()
        Gui:setPadding(4, 0)
        Gui:setBackgroundColor(C.teal)
        Gui:text(WeaponsPanel.keyOf(group) or "+", E.mono(E.type.mono), C.ink)
        Gui:endContainer()
    end
    if mining then Gui:text("Mining", E.font(E.type.caption), C.teal) end
    Gui:endContainer()
end

--- One target. Returns what was clicked: "card", "x", "menu" or nil.
---@param game Meridian
---@param entry TargetListEntry
---@param now number
---@return "card"|"x"|"menu"|nil, boolean
local function drawCard(game, entry, now)
    local active = game:isActiveTarget(entry)
    local size = active and SELECTED or OTHERS
    ---@type integer[]
    local firing = entry.kind ~= "rock" and game:groupsOn(entry.entity) or {}
    local mining = false
    if entry.kind == "rock" then
        local job = game:miningJobInfo()
        mining = job ~= nil and job.rock ~= nil and SystemOverview.same(job.rock.entity, entry.entity)
    end
    local lit = active or mining or #firing > 0
    ---@type TargetBars|nil, boolean
    local own, shielded = nil, false
    if entry.kind ~= "rock" then own, shielded = barsOf(entry.entity, now) end
    local jolt = own and math.max(DamageBar.jolt(own.shield), DamageBar.jolt(own.hull)) or 0

    local clicked = nil
    local cardW, square = E.fitWidth(size.width), E.fitWidth(size.square)
    local bodyW = cardW - 2 * PAD - square - 12

    Gui:beginStackContainer()
    Gui:setClipping(false)
    Gui:setFixedSize(cardW, cardHeight(size))
    Gui:setPadding(PAD, PAD)
    local hover = Gui:isMouseOver(FocusType.Mouse)
    Gui:setBackgroundColor(hover and C.hover or C.none)

    local color = (#firing > 0 or (entry.kind == "ship" and game:isHostileFaction(entry.faction))) and C.hostile
        or (entry.kind == "rock" and C.rock or C.text)
    Gui:beginHorizontalContainer()
    Gui:setClipping(false)
    Gui:setAlignment(AlignHorizontal.Left, AlignVertical.Top)
    Gui:setSpacing(12)
    drawSquare(entry, active, lit, color, jolt, square)
    Gui:beginVerticalContainer()
    Gui:setClipping(false)
    Gui:setSpacing(0)
    E.splitRow(bodyW, entry.name or "target", not hover and distanceText(game, entry) or nil, {
        height = nameHeight(size),
        leftFont = E.font(size.name, active and "medium" or "regular"),
        leftColor = lit and color or C.dim,
        rightFont = E.mono(E.type.mono),
        rightColor = lit and C.text or C.dim,
        rightWidth = hover and 20 or nil,
    })
    drawStatus(entry, own, shielded, mining, lit, size, bodyW, now)
    if mining or #firing > 0 then
        E.gap(1, 4)
        drawKeys(firing, mining)
    end
    Gui:endContainer()
    Gui:endContainer()

    -- The x, top right in place of the distance, while the cursor is on it
    Gui:beginStackContainer()
    Gui:setFixedSize(18, 18)
    Gui:setAlignment(AlignHorizontal.Right, AlignVertical.Top)
    local overX = Gui:isMouseOver(FocusType.Mouse)
    if hover or overX then
        Gui:text("x", E.mono(E.type.mono), overX and C.hostile or C.dim)
        Gui:setAlignment(AlignHorizontal.Center, AlignVertical.Center)
    end
    Gui:endContainer()

    Gui:endContainer()

    local mouse = Input:mouse()
    if overX and mouse:isPressed(MouseControl.Left) then
        clicked = "x"
    elseif hover and mouse:isPressed(MouseControl.Left) then
        clicked = "card"
    elseif (hover or overX) and mouse:isPressed(MouseControl.Right) then
        clicked = "menu"
    end
    return clicked, hover or overX
end

--- The targets in rows, as many to a row as fit between the side panels.
---@param widths number[] each card's, in order
---@param room number
---@return integer[] rows how many are in each
function TargetsPanel.rowsOf(widths, room)
    ---@type integer[]
    local rows = {}
    local used = 0
    for _, w in ipairs(widths) do
        if #rows > 0 and used + CARD_GAP + w <= room then
            rows[#rows] = rows[#rows] + 1
            used = used + CARD_GAP + w
        else
            rows[#rows + 1] = 1
            used = w
        end
    end
    return rows
end

--- What can be done to a target, in menu order.
---@param game Meridian
---@param entry TargetListEntry a target list entry (Meridian:targetList)
---@return ContextMenuAction[]
local function actionsFor(game, entry)
    ---@type ContextMenuAction[]
    local items = {}
    ---@param label string
    ---@param run fun()
    ---@param binding ActionBinding|nil its key while the menu is open (as in OverviewPanel's)
    local function add(label, run, binding) items[#items + 1] = { label = label, run = run, binding = binding } end
    local active = game:isActiveTarget(entry)

    if entry.kind == "ship" then
        if not active then add("Select", function() game:activateTarget(entry) end) end
        if game:isAttacking(entry.entity) then
            add("Hold fire", function() game:holdFire(entry) end)
        else
            add("Attack with every group", function() game:attackTarget(entry.entity, entry.name, entry.faction) end)
        end
        -- Orbit at optimal: what the V key does for the locked target
        if game:isOrbitingEntity(entry.entity) then
            add("Stop orbiting", function() game:orbitAtOptimal(entry.entity) end, GeneralActions.OrbitTarget)
        else
            add(string.format("Orbit at optimal (%s)",
                UniverseScaleConfig:formatDistance(game:orbitRangeFor(entry.entity))),
                function() game:orbitAtOptimal(entry.entity) end, GeneralActions.OrbitTarget)
        end
    else
        if not active then add("Make mining target", function() game:activateTarget(entry) end) end
        local job = game:miningJobInfo()
        local mining = job and job.rock
            and SystemOverview.same(job.rock.entity, entry.entity)
        if mining then
            add("Stop mining", function() game:stopMining("Mining stopped.") end)
        elseif game:miningMount() then
            add("Mine", function()
                game:activateTarget(entry)
                if game:isMining() then game:stopMining() end
                game:toggleMining()
            end)
        end
    end

    if SystemOverview.same(game.lookingAt, entry.entity) then
        add("Stop looking", function() game:lookAtShip(true) end, GeneralActions.MessageLog)
    else
        add("Look at", function() game:lookAt(entry.entity, entry.name) end, GeneralActions.MessageLog)
    end
    add("Approach", function() game:approach(entry.entity, entry.name) end, GeneralActions.Interact)
    add("Show on map", function() game:showOnMap(entry.entity, entry.name) end, GeneralActions.CycleMapMode)
    add("Clear target", function() game:releaseTarget(entry.entity) end, GeneralActions.TargetNearest)
    return items
end

--- Close the menu (Escape). Returns whether one was open.
---@return boolean
function TargetsPanel.closeMenu()
    return ContextMenu.close()
end

function TargetsPanel.render()
    local game = Meridian
    if not (game and game.playerShip and game.isTravelGame and game:isTravelGame())
        or (game.isFlightHudVisible and not game:isFlightHudVisible()
            or (not game.isFlightHudVisible and (game.docked or game.hudHidden))) then
        return
    end
    local list = game:targetList()
    forgetOthers(list)
    ---@type TargetListEntry[]
    local shown = {}
    ---@type number[]
    local widths = {}
    for _, entry in ipairs(list) do
        if entry.entity:isValid() then
            shown[#shown + 1] = entry
            widths[#widths + 1] = E.fitWidth(game:isActiveTarget(entry) and SELECTED.width or OTHERS.width)
        end
    end
    if #shown == 0 then return end

    local now = clock:getElapsed()
    local s = E.hudScale()
    local rows = TargetsPanel.rowsOf(widths, Window:width() / s - SIDE_ROOM)
    local topY = HudLanes.topCenterNextY(TOP_PAD, LANE_GAP, s)
    local over = false
    local action, actionEntry = nil, nil

    Gui:beginStackContainer()
    Gui:setScale(s)
    Gui:setAlignment(AlignHorizontal.Stretch, AlignVertical.Stretch)
    Gui:setChildrenAlignment(AlignHorizontal.Center, AlignVertical.Top)
    Gui:setPaddingEx(0, topY, 0, 0)

    Gui:beginVerticalContainer()
    Gui:setChildrenAlignment(AlignHorizontal.Center, AlignVertical.Top)
    Gui:setSpacing(2)
    local first, tall = 1, 0
    for _, count in ipairs(rows) do
        ---@type number
        local rowH = 0
        Gui:beginHorizontalContainer()
        Gui:setClipping(false)
        Gui:setSpacing(CARD_GAP)
        for i = first, first + count - 1 do
            local entry = shown[i]
            rowH = math.max(rowH, cardHeight(game:isActiveTarget(entry) and SELECTED or OTHERS))
            local clicked, hover = drawCard(game, entry, now)
            if hover then over = true end
            if clicked then action, actionEntry = clicked, entry end
        end
        Gui:endContainer()
        first, tall = first + count, tall + rowH + 2
    end
    E.label(string.format("%d / %d locked", #list, game:maxTargets()), C.muted)
    local stackPos, stackSize = Gui:containerPos(), Gui:containerSize()
    local labelH = math.ceil(E.effectiveSize(E.type.label, s) * 1.35)
    local fallbackBottom = HudLanes.toWindowPx(topY + tall + labelH, s)
    local bottomY = (stackSize.y > 0) and (stackPos.y + stackSize.y) or fallbackBottom
    HudLanes.reserveTopCenter(bottomY)
    Gui:endContainer()
    Gui:endContainer()

    if action == "x" and actionEntry then
        game:releaseTarget(actionEntry.entity)
    elseif action == "card" and actionEntry then
        game:activateTarget(actionEntry)
    elseif action == "menu" and actionEntry then
        local entity = actionEntry.entity
        ContextMenu.open(actionEntry.name or "target", function()
            local entry = game:findTarget(entity)
            return entry and actionsFor(game, entry) or {}
        end, {
            alive = function() return game:findTarget(entity) ~= nil and entity:isValid() end,
            info = actionEntry.kind ~= "rock" and { kind = "ship", entity = entity, name = actionEntry.name or "Ship" } or nil,
        })
    end

    if over then UIMouse.claim() end
end

return TargetsPanel
