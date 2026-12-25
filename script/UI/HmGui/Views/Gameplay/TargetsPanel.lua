local UIMouse = require("Input.UIMouse")
local GeneralActions = require("Input.ActionBindings.GeneralActions")
local ContextMenu = require("UI.HmGui.Views.Gameplay.ContextMenu")
local SystemOverview = require("Modules.Navigation.Systems.SystemOverview")
local PhysicsComponents = require("Modules.Physics.Components")
local ConstructComponents = require("Modules.Constructs.Components")
local CoreComponents = require("Modules.Core.Components")
local UniverseScaleConfig = require("Config.Gen.UniverseScaleConfig")
local HudLanes = require("UI.HmGui.Components.Hud.HudLanes")
local WeaponsPanel = require("UI.HmGui.Views.Gameplay.WeaponsPanel")

-- The targets, top centre: a card for each thing the player has targeted
-- (Meridian:targetList), ships and rocks. A card shows what it is,
-- how far, and how much is left of it (shield and hull, or ore) as text
-- and thin bars; the selected one (what a weapon group turned on fires at, or
-- the mining laser's rock) says so and is bright, the others dim. Under a ship
-- are the keys of the weapon groups firing at it.
--
--   left click    select it
--   X             clear it
--   right click   the menu: select, attack / hold fire, mine, look at,
--                 approach, show on map, clear
--
-- With the cursor free (the overview open, a window up), as the action bar.

local TargetsPanel = {}

local E = require("UI.HmGui.Styles.EdgeStyle")
local NpcWarp = require("Modules.NPC.Managers.NpcWarp")
local C = E.color

local CARD_W, CARD_H = 220, 72
local TOP_PAD = 22
local LANE_GAP = 8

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

--- Its shield and hull, two thin bars side by side; ore for a rock.
---@param game Meridian
---@param entry TargetListEntry
---@param dim boolean
---@param cardW number
local function drawStatus(game, entry, dim, cardW)
    local barW = (cardW - 4) / 2
    if entry.kind == "rock" then
        local rock = entry.rock and entry.rock.rock
        local job = game:miningJobInfo()
        local mining = job and job.rock
            and SystemOverview.same(job.rock.entity, entry.entity)
        E.bar(1, cardW, mining and C.teal or (dim and C.faint or C.rock))
        E.splitRow(cardW, string.upper(mining and "Mining" or "Rock"),
            string.upper(rock and string.format("%d units", math.floor(rock.yield)) or "-"), {
                leftFont = E.font(E.type.label, "medium"),
                leftColor = mining and C.teal or C.dim,
                rightFont = E.font(E.type.label, "medium"),
                rightColor = C.dim,
            })
        return
    end
    local defense = entry.entity:get(ConstructComponents.Defense)
    local health = entry.entity:get(CoreComponents.Health)
    local sh = defense and defense:getMaxShield() > 0 and defense:getCurrentShield() / defense:getMaxShield() or 0
    local hu = health and health:getMaxHealth() > 0 and health:getCurrentHealth() / health:getMaxHealth() or 0
    Gui:beginHorizontalContainer()
    Gui:setSpacing(4)
    E.bar(sh, barW, dim and C.faint or C.teal)
    E.bar(hu, barW, dim and C.faint or (hu < 0.35 and C.hostile or C.sub))
    Gui:endContainer()
    E.splitRow(cardW, string.upper(string.format("Shield %d", math.floor(sh * 100 + 0.5))),
        string.upper(string.format("Hull %d", math.floor(hu * 100 + 0.5))), {
            leftFont = E.font(E.type.label, "medium"),
            leftColor = C.dim,
            rightFont = E.font(E.type.label, "medium"),
            rightColor = C.dim,
        })
end

--- The keys of the guns firing at it (+: some off the action bar), and whether it is selected.
---@param entry TargetListEntry
---@param firing integer[]
---@param active boolean
---@param cardW number
local function drawGroups(entry, firing, active, cardW)
    local font = E.font(E.type.caption)
    Gui:beginStackContainer()
    Gui:setFixedWidth(cardW)
    Gui:beginHorizontalContainer()
    Gui:setAlignment(AlignHorizontal.Left, AlignVertical.Center)
    Gui:setSpacing(4)
    for _, group in ipairs(firing) do
        Gui:beginStackContainer()
        Gui:setPadding(4, 0)
        Gui:setBackgroundColor(C.teal)
        Gui:text(WeaponsPanel.keyOf(group) or "+", E.mono(E.type.mono), C.ink)
        Gui:endContainer()
    end
    if #firing == 0 and entry.kind == "ship" then Gui:text("No guns on it", font, C.dim) end
    Gui:endContainer()
    if active then
        Gui:text("Selected", font, C.text)
        Gui:setAlignment(AlignHorizontal.Right, AlignVertical.Center)
    end
    Gui:endContainer()
end

--- One target: its name and distance, its bars. The active one is bright;
--- one being attacked has an orange name. Returns what was clicked:
--- "card", "x", "menu" or nil.
---@param game Meridian
---@param entry TargetListEntry
---@return "card"|"x"|"menu"|nil, boolean
local function drawCard(game, entry)
    local active = game:isActiveTarget(entry)
    ---@type integer[]
    local firing = entry.kind == "ship" and game:groupsOn(entry.entity) or {}
    local attacking = #firing > 0
    local clicked = nil
    local cardW = E.fitWidth(CARD_W)
    local cardH = E.fitWidth(CARD_H)

    Gui:beginStackContainer()
    Gui:setFixedSize(cardW + 16, cardH)
    Gui:setPadding(8, 4)
    local hover = Gui:isMouseOver(FocusType.Mouse)
    Gui:setBackgroundColor(hover and C.hover or C.none)

    Gui:beginVerticalContainer()
    Gui:setAlignment(AlignHorizontal.Left, AlignVertical.Top)
    Gui:setSpacing(5)
    local nameColor = (attacking or (entry.kind == "ship" and game:isHostileFaction(entry.faction))) and C.hostile
        or (entry.kind == "rock" and C.rock or C.text)
    E.splitRow(cardW, entry.name or "target", not hover and distanceText(game, entry) or nil, {
        leftFont = E.font(E.type.title, active and "medium" or "regular"),
        leftColor = active and nameColor or C.dim,
        rightFont = E.mono(E.type.mono),
        rightColor = C.dim,
        rightWidth = hover and 20 or nil,
    })
    drawStatus(game, entry, not active, cardW)
    drawGroups(entry, firing, active, cardW)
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
    if #list == 0 then
        return
    end

    local s = E.hudScale()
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
    Gui:beginHorizontalContainer()
    Gui:setSpacing(16)
    for _, entry in ipairs(list) do
        if entry.entity:isValid() then
            local clicked, hover = drawCard(game, entry)
            if hover then over = true end
            if clicked then action, actionEntry = clicked, entry end
        end
    end
    Gui:endContainer()
    E.label(string.format("%d / %d locked", #list, game:maxTargets()), C.muted)
    local stackPos, stackSize = Gui:containerPos(), Gui:containerSize()
    local cardH = E.fitWidth(CARD_H, s)
    local labelH = math.ceil(E.effectiveSize(E.type.label, s) * 1.35)
    local fallbackBottom = HudLanes.toWindowPx(topY + cardH + 2 + labelH, s)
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
