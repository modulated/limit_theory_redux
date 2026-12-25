local UIMouse = require("Input.UIMouse")

-- The action bar, bottom centre: the number keys 1..8 and what is on each
-- (Meridian:actionSlot), as many slots as the ship has abilities on it. A slot is a dial
-- with its key and a picture of what is in it (HotbarMark), and round it what
-- it is doing: a module's cooldown and burn, the mining laser's cycle. Its
-- name is by the cursor.
--
-- A harvesting tool's readout (HarvestReadout) sits over the bar while it
-- runs, its own panel: it stays clear when the idle HUD dims (HudFocus).
--
-- The weapon groups follow the slots in the same row, after a gap and a rule,
-- in the same look, with their target's name under them (WeaponsPanel). They
-- are dragged onto one another to stack them.
--
-- With the cursor free (the overview open, a window up), a slot can be
-- clicked to use it, or dragged onto another slot to swap the two (onto an
-- empty slot, it moves there). The arrangement is the ship's own.

local ActionBarPanel = {}

local E = require("UI.HmGui.Styles.EdgeStyle")
local C = E.color
local GHOST_BG = E.alpha(C.panel, 0.92)

local GUNS_GAP = 14  -- between the slots and the guns, a rule in the middle
local ActionBar = require("Modules.Constructs.Managers.ActionBar")
local WeaponsPanel = require("UI.HmGui.Views.Gameplay.WeaponsPanel")
local HarvestReadout = require("UI.HmGui.Views.Gameplay.HarvestReadout")
local HotbarMark = require("UI.HmGui.Components.HotbarMark")
local HudDial = require("UI.HmGui.Components.Hud.HudDial")
local TooltipFrame = require("UI.HmGui.Components.Hud.TooltipFrame")
local GAP = 6
local HudFocus = require("UI.HmGui.Components.Hud.HudFocus")
local HudLanes = require("UI.HmGui.Components.Hud.HudLanes")
local DRAG_START = 6 -- pixels the cursor moves before a press is a drag

---@type table<integer, ActionSlotState>
local scratchSlots = {}

--- Compute the bar's design-pixel width for `nSlots` action slots and `nGroups` weapon groups.
---@param nSlots integer
---@param nGroups integer
---@param scale? number optional HUD scale (defaults to active EdgeStyle scale)
---@return number
function ActionBarPanel.estimateWidth(nSlots, nGroups, scale)
    local slotSize = E.fitWidth(WeaponsPanel.SIZE, scale)
    local w = 0
    if nSlots > 0 then
        w = w + nSlots * slotSize + (nSlots - 1) * GAP
    end
    if nGroups > 0 then
        if nSlots > 0 then
            w = w + GAP + GUNS_GAP + GAP
        end
        w = w + nGroups * E.fitWidth(WeaponsPanel.WIDTH, scale) + (nGroups - 1) * WeaponsPanel.GAP
    end
    return w
end

--- The press being followed: { slot, x, y, dragging }.
local press = nil

---@class (exact) GroupPress
---@field group integer the weapon group pressed
---@field single boolean Shift was held: one gun out of it, not all of them
---@field label string
---@field gun string the mount of the gun that would come out
---@field x number
---@field y number
---@field dragging boolean
---@field over integer|nil the group the cursor was over last frame

---@type GroupPress|nil the press on a weapon group's dial
local gunPress = nil

--- What is being dragged, by the cursor and inside the window.
---@param label string
---@param s number
local function drawGhost(label, s)
    local pos = Input:mouse():position()
    local ghostFont = E.font(E.type.caption, "medium", s)
    local padX, padY, border = 6, 4, 1
    local ghostW = math.ceil(TooltipFrame.textWidth(ghostFont, label)) + padX * 2 + border * 2
    local ghostH = math.ceil(TooltipFrame.lineHeight(ghostFont)) + padY * 2 + border * 2
    local gx, gy = TooltipFrame.clampPosition(pos.x, pos.y, ghostW * s, ghostH * s, {
        gapX = 10,
        offsetY = 10,
    })
    Gui:beginLayerAtPos(Vec2f(gx, gy))
    Gui:beginStackContainer()
    Gui:setScale(s)
    Gui:setPadding(padX, padY)
    Gui:setBackgroundColor(GHOST_BG)
    Gui:setBorderWidth(border)
    Gui:setBorderColor(C.tealSoft)
    Gui:text(label, ghostFont, C.text)
    Gui:endContainer()
    Gui:endLayer()
end

--- Clicks and drags on the weapon groups: a click fires or stops one, a drag
--- onto another stacks them, and a drag with Shift moves one gun.
---@param game Meridian
---@param groups WeaponGroupStatus[]
---@param over integer|nil the group under the cursor
local function handleGroups(game, groups, over)
    local mouse = Input:mouse()
    local pos = mouse:position()
    ---@type WeaponGroupStatus|nil
    local hovered
    for _, status in ipairs(groups) do if status.group == over then hovered = status end end
    if hovered and mouse:isPressed(MouseControl.Right) then
        WeaponsPanel.openMenu(hovered.group)
    elseif hovered and mouse:isPressed(MouseControl.Left) then
        local single = Input:isDown(Button.KeyboardShiftLeft) or Input:isDown(Button.KeyboardShiftRight)
        local gun = hovered.guns[#hovered.guns]
        gunPress = {
            group = hovered.group, single = single, gun = gun.mountId, x = pos.x, y = pos.y, dragging = false,
            label = (single or #hovered.guns == 1) and gun.name or string.format("Group %d", hovered.group),
        }
    end
    if not gunPress then return end
    gunPress.over = over
    if math.abs(pos.x - gunPress.x) + math.abs(pos.y - gunPress.y) > DRAG_START then gunPress.dragging = true end
    if mouse:isDown(MouseControl.Left) then return end
    local from = gunPress
    gunPress = nil
    if not from.dragging then
        if over == from.group then game:toggleWeaponGroup(from.group) end
    elseif from.single then
        if over ~= from.group then game:moveGun(from.gun, over) end
    elseif over and over ~= from.group then
        game:stackGroups(from.group, over)
    end
end

-- The clock the dials animate by
local clock = TimeStamp.Now()

--- What a slot is doing, in words.
---@param info ActionSlotState
---@return string
local function stateOf(info)
    local left = info.remaining > 0.05 and string.format(" · %.0f s", math.ceil(info.remaining)) or ""
    if info.active then return "Running" .. left end
    return info.ready and "Ready" or "Recharging" .. left
end

--- Build the tooltip spec for a hovered action slot.
---@param index integer
---@param info ActionSlotState
---@return HudDialTooltipSpec
local function buildTooltipSpec(index, info)
    return {
        title = info.name,
        meta = stateOf(info),
        metaColor = info.active and C.teal or C.sub,
        hints = { string.format("Key %d: use · Drag: move", index) },
    }
end

--- One slot, a shared HudDial like the guns' (WeaponsPanel.drawSlot): what is
--- in it as a picture, round it the cycle or cooldown filling clockwise, its
--- cooldown seconds in the top readout strip, and its key in the bottom badge
--- strip. Returns whether the cursor is over it.
---@param index integer
---@param info ActionSlotState|nil
---@param highlight boolean being dragged over
---@param slotSize number|nil outer slot width (defaults to EdgeStyle.fitWidth(WeaponsPanel.SIZE, scale))
---@param scale number|nil active HUD scale
---@return boolean
local function drawSlot(index, info, highlight, slotSize, scale)
    local d = slotSize or E.fitWidth(WeaponsPanel.SIZE, scale)
    local color = C.dim
    local progressSweep = 0
    local progressThickness = 2.0
    ---@type number|nil
    local sweepAngle = nil
    ---@type Tex2D|nil
    local iconTex = nil
    ---@type Color|nil
    local iconColor = nil
    ---@type string|nil
    local readout = nil

    if info then
        color = info.active and C.teal or (info.ready and C.text or C.dim)
        local cooling = not info.active and not info.ready
        progressSweep = 360
        if (info.active or cooling) and info.progress > 0 then
            progressSweep = math.min(1, info.progress) * 360
        end
        if cooling and info.progress <= 0 then
            progressSweep = 0
        end
        progressThickness = info.active and 3.4 or 2.0
        if info.active then
            sweepAngle = (clock:getElapsed() * 200) % 360
        end

        local seconds = cooling and info.remaining > 0.05
        iconTex = HotbarMark.texture(info.icon, info.kind)
        iconColor = E.alpha(color, seconds and 0.45 or 1)
        if seconds then
            readout = string.format("%.0f", math.ceil(info.remaining))
        end
    end

    return HudDial.draw({
        size = d,
        scale = scale,
        showHoverRing = (press ~= nil or info ~= nil),
        forceHoverRing = highlight,
        hoverRingColor = highlight and C.teal or C.sub,
        progressSweep = progressSweep,
        progressColor = color,
        progressThickness = progressThickness,
        sweepAngle = sweepAngle,
        sweepSpan = 40,
        sweepColor = C.white,
        sweepThickness = 2.2,
        icon = iconTex,
        iconColor = iconColor,
        key = tostring(index),
        keyTextColor = info and C.text or C.dim,
        keyBorderColor = color,
        readout = readout,
        readoutColor = C.text,
        readoutBold = true,
        tooltip = (info and not press) and buildTooltipSpec(index, info) or nil,
    })
end

function ActionBarPanel.render()
    local game = Meridian
    if not (game and game.playerShip and game.isTravelGame and game:isTravelGame())
        or (game.isFlightHudVisible and not game:isFlightHudVisible()
            or (not game.isFlightHudVisible and (game.docked or game.hudHidden))) then
        press, gunPress = nil, nil
        HudDial.clearTooltip()
        return
    end
    local most = ActionBar.slots()
    local slots = scratchSlots
    for i = most + 1, #slots do
        slots[i] = nil
    end
    -- As many slots as there are abilities: up to the last one filled (the
    -- keys stay theirs), one more while dragging so it can move there; none
    -- with nothing to put on the bar, the guns alone in the middle
    local n = 0
    for i = 1, most do
        slots[i] = game:actionSlot(i)
        if slots[i] then n = i end
    end
    if press and press.dragging then n = math.min(most, n + 1) end

    local s = E.hudScale()
    local slotSize = E.fitWidth(WeaponsPanel.SIZE, s)
    local guns = WeaponsPanel.groups()
    local slotH = HudDial.slotHeight(slotSize, s, guns ~= nil)
    local mouse = Input:mouse()
    local hovered = nil
    ---@type integer|nil
    local gunHovered = nil
    local over

    -- The harvest readout over the bar while a harvesting tool runs: a
    -- panel of its own, never dimmed with the idle HUD
    local harvestBottomMargin = 22 + slotH + 10
    Gui:setGroupAlpha(1)
    Gui:beginStackContainer()
    Gui:setScale(s)
    Gui:setAlignment(AlignHorizontal.Stretch, AlignVertical.Stretch)
    Gui:setChildrenAlignment(AlignHorizontal.Center, AlignVertical.Bottom)
    Gui:setPadding(0, harvestBottomMargin)
    local harvestRendered, harvestTopY, harvestEstH = HarvestReadout.render(game)
    if harvestRendered then
        local topY = harvestTopY
            or HudLanes.fromBottomWindowY(harvestBottomMargin + (harvestEstH or 84), s)
        HudLanes.reserveBottomCenterTop(topY)
    end
    Gui:endContainer()
    Gui:setGroupAlpha(HudFocus.last or 1)
    HudDial.clearTooltip()

    Gui:beginStackContainer()
    Gui:setScale(s)
    Gui:setAlignment(AlignHorizontal.Stretch, AlignVertical.Stretch)
    Gui:setChildrenAlignment(AlignHorizontal.Center, AlignVertical.Bottom)
    Gui:setPadding(0, 22)

    Gui:beginHorizontalContainer()
    over = Gui:isMouseOver(FocusType.Scroll)
    Gui:setChildrenAlignment(AlignHorizontal.Left, AlignVertical.Top)
    Gui:setSpacing(GAP)
    for i = 1, n do
        -- The slot a drag would land on is lit (last frame's hover)
        local target = (press and press.dragging and press.over == i and press.slot ~= i) == true
        if drawSlot(i, slots[i], target, slotSize, s) then hovered = i end
    end
    if guns and n > 0 then
        Gui:beginStackContainer()
        Gui:setFixedSize(GUNS_GAP, HudDial.slotHeight(slotSize, s))
        Gui:beginStackContainer()
        Gui:setFixedSize(1, slotSize - 12)
        Gui:setAlignment(AlignHorizontal.Center, AlignVertical.Center)
        Gui:setBackgroundColor(C.footLine)
        Gui:endContainer()
        Gui:endContainer()
    end
    if guns then
        Gui:beginHorizontalContainer()
        Gui:setSpacing(WeaponsPanel.GAP)
        Gui:setChildrenAlignment(AlignHorizontal.Left, AlignVertical.Top)
        local drag = gunPress and gunPress.dragging and gunPress or nil
        for _, status in ipairs(guns) do
            local lit = drag ~= nil and drag.over == status.group and drag.group ~= status.group
            if WeaponsPanel.drawGroup(status, slotSize, s, lit, drag ~= nil) then gunHovered = status.group end
        end
        Gui:endContainer()
    end
    local barPos, barSize = Gui:containerPos(), Gui:containerSize()
    local gunCount = guns and #guns or 0
    local fallbackW = HudLanes.toWindowPx(ActionBarPanel.estimateWidth(n, gunCount, s), s)
    ---@type number
    local leftX
    ---@type number
    local rightX
    if barSize.x > 0 then
        leftX = barPos.x
        rightX = barPos.x + barSize.x
    else
        local winW = Window:width()
        leftX = (winW - fallbackW) * 0.5
        rightX = leftX + fallbackW
    end
    if rightX > leftX then
        HudLanes.reserveBottomCenter(leftX, rightX)
    end
    if n > 0 or gunCount > 0 then
        local barTopY = barSize.y > 0 and barPos.y or HudLanes.fromBottomWindowY(22 + slotH, s)
        HudLanes.reserveBottomCenterTop(barTopY)
    end
    Gui:endContainer()
    Gui:endContainer()

    -- Full-opacity overlays (hover tooltips and clamped drag ghost), then
    -- restore idle HUD group alpha for subsequent HUD panels.
    Gui:setGroupAlpha(1)
    if not press and not gunPress then
        HudDial.flushTooltip()
    else
        HudDial.clearTooltip()
    end

    -- The slot being dragged, clamped to viewport bounds under the cursor
    if press and press.dragging and slots[press.slot] then
        drawGhost(slots[press.slot].name, s)
    elseif gunPress and gunPress.dragging then
        drawGhost(gunPress.label, s)
    end
    Gui:setGroupAlpha(HudFocus.last or 1)

    -- Clicks and drags
    if hovered and mouse:isPressed(MouseControl.Left) then
        local pos = mouse:position()
        press = { slot = hovered, x = pos.x, y = pos.y, dragging = false }
    end
    if press then
        press.over = hovered
        local pos = mouse:position()
        if not press.dragging and slots[press.slot]
            and math.abs(pos.x - press.x) + math.abs(pos.y - press.y) > DRAG_START then
            press.dragging = true
        end
        if not mouse:isDown(MouseControl.Left) then
            if press.dragging then
                if hovered and hovered ~= press.slot then game:moveAction(press.slot, hovered) end
            elseif hovered == press.slot then
                game:useAction(press.slot)
            end
            press = nil
        end
    end

    if guns then handleGroups(game, guns, gunHovered) else gunPress = nil end

    -- The bar has the mouse while the cursor is on it, and through a drag
    if over or hovered or gunHovered or press or gunPress then UIMouse.claim() end
end

return ActionBarPanel
