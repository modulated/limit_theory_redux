local UIMouse = require("Input.UIMouse")

-- The action bar, bottom centre: the number keys 1..8 and what is on each, in
-- one row. A slot is a picture of what is in it with its key, in brackets that
-- show what it is doing: a module's time left and recharge, the mining laser's
-- cycle (Meridian:actionSlot), a group of guns taking aim, firing and reloading
-- (WeaponsPanel). Its name is by the cursor.
--
-- A harvesting tool's readout (HarvestReadout) sits over the bar while it
-- runs, its own panel: it stays clear when the idle HUD dims (HudFocus).
--
--   click, or its key    start it, or stop it when it is running
--   drag                 onto another slot: the two swap places
--   Shift-drag           guns onto guns: they fire together, from one slot
--   right click          the menu: the same by name, taking guns apart, and
--                        what there was no slot for
--
-- Only the slots with something in them are shown, in the middle of the screen
-- whatever their number. The arrangement is the ship's own.

local ActionBarPanel = {}

local E = require("UI.HmGui.Styles.EdgeStyle")
local C = E.color
local GHOST_BG = E.alpha(C.panel, 0.92)

local ActionBar = require("Modules.Constructs.Managers.ActionBar")
local WeaponsPanel = require("UI.HmGui.Views.Gameplay.WeaponsPanel")
local HarvestReadout = require("UI.HmGui.Views.Gameplay.HarvestReadout")
local HotbarMark = require("UI.HmGui.Components.HotbarMark")
local HudSlot = require("UI.HmGui.Components.Hud.HudSlot")
local TooltipFrame = require("UI.HmGui.Components.Hud.TooltipFrame")
local ContextMenu = require("UI.HmGui.Views.Gameplay.ContextMenu")
local AbilitySystem = require("Modules.Constructs.Systems.AbilitySystem")
local GAP = 4
local COLUMN = 64    -- a slot's column: room for the word under it
local HudFocus = require("UI.HmGui.Components.Hud.HudFocus")
local HudLanes = require("UI.HmGui.Components.Hud.HudLanes")
local DRAG_START = 6 -- pixels the cursor moves before a press is a drag

--- The bar's design-pixel width with this many slots.
---@param n integer
---@param scale? number optional HUD scale (defaults to active EdgeStyle scale)
---@return number
function ActionBarPanel.estimateWidth(n, scale)
    return n * E.fitWidth(COLUMN, scale) + math.max(0, n - 1) * GAP
end

---@class (exact) SlotPress
---@field slot integer the slot pressed
---@field join boolean Shift was held: guns dropped on guns join them
---@field x number
---@field y number
---@field dragging boolean
---@field over integer|nil the slot the cursor was over last frame

---@type SlotPress|nil the press being followed
local press = nil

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

--- The menu on a slot: what a click and a drag do, by name, and what there was
--- no slot for.
---@param game Meridian
---@param slot integer
local function openMenu(game, slot)
    ---@return WeaponGroupStatus|nil
    local function guns()
        local group = game:groupInSlot(slot)
        for _, status in ipairs(group and game:weaponGroupStatus() or {}) do
            if status.group == group then return status end
        end
        return nil
    end
    ---@return ContextMenuAction[]
    local function build()
        ---@type ContextMenuAction[]
        local items = {}
        local status, info = guns(), game:actionSlot(slot)
        if status then
            local group = status.group
            items[1] = { label = status.order and "Stop firing" or "Fire at the selected target",
                run = function() game:toggleWeaponGroup(group) end }
            for other = 1, ActionBar.slots() do
                local there = game:groupInSlot(other)
                if there and there ~= group then
                    items[#items + 1] = { label = string.format("Group with key %s", WeaponsPanel.slotKey(other)),
                        run = function() game:stackGroups(group, there) end }
                end
            end
            if #status.guns > 1 then
                ---@type table<string, boolean>
                local listed = {}
                for _, gun in ipairs(status.guns) do
                    if not listed[gun.name] then
                        listed[gun.name] = true
                        items[#items + 1] = { label = "Remove one " .. gun.name,
                            run = function() game:moveGun(gun.mountId, nil) end }
                    end
                end
                items[#items + 1] = { label = "Split into separate slots", run = function() game:splitGroup(group) end }
            end
        elseif info then
            items[1] = { label = info.active and "Stop" or "Start", enabled = info.active or info.ready,
                run = function() game:useAction(slot) end }
        end
        for _, entry in ipairs(game:offBar()) do
            items[#items + 1] = { label = string.format("Put %s here", entry.name),
                run = function() game:placeAction(slot, entry.ref) end }
        end
        return items
    end
    local status, info = guns(), game:actionSlot(slot)
    local title = status and WeaponsPanel.contents(status.guns) or info and info.name or ""
    ContextMenu.open(title, build, { alive = function() return not game.docked end })
end

--- Clicks and drags on the bar.
---@param game Meridian
---@param hovered integer|nil the slot under the cursor
local function handlePress(game, hovered)
    local mouse = Input:mouse()
    local pos = mouse:position()
    if hovered and not ContextMenu.isOpen() then
        if mouse:isPressed(MouseControl.Right) then
            if not game:slotJam(hovered) then
                openMenu(game, hovered)
            end
        elseif mouse:isPressed(MouseControl.Left) then
            local shift = Input:isDown(Button.KeyboardShiftLeft) or Input:isDown(Button.KeyboardShiftRight)
            press = { slot = hovered, join = shift, x = pos.x, y = pos.y, dragging = false }
        end
    end
    if not press then return end
    press.over = hovered
    if math.abs(pos.x - press.x) + math.abs(pos.y - press.y) > DRAG_START then press.dragging = true end
    if mouse:isDown(MouseControl.Left) then return end
    local from = press
    press = nil
    if not from.dragging then
        if hovered == from.slot then game:useAction(from.slot) end
    elseif hovered and hovered ~= from.slot then
        local guns, onto = game:groupInSlot(from.slot), game:groupInSlot(hovered)
        if from.join and guns and onto then
            game:stackGroups(guns, onto)
        else
            game:moveAction(from.slot, hovered)
        end
    end
end

--- What a slot is doing, in words.
---@param info ActionSlotState
---@return string
local function stateOf(info)
    local left = info.remaining > 0.05 and string.format(" · %.0fs", math.ceil(info.remaining)) or ""
    if info.active then return "Running" .. left end
    return info.ready and "Ready" or "Recharging" .. left
end

--- Build the tooltip spec for a hovered action slot.
---@param index integer
---@param info ActionSlotState
---@return HudSlotTooltipSpec
local function buildTooltipSpec(index, info)
    ---@type string
    local actionHint
    if info.active and info.kind == "module" and not AbilitySystem:canEnd((info.icon:gsub("^ability_", ""))) then
        actionHint = "Runs until duration ends"
    else
        local use = info.active and "stop" or "start"
        actionHint = string.format("Click or %s: %s", WeaponsPanel.slotKey(index), use)
    end
    return {
        key = "slot:" .. tostring(index),
        title = info.name,
        meta = stateOf(info),
        metaColor = info.active and C.teal or C.sub,
        hints = {
            actionHint,
            "Drag: move  ·  Right click: more",
        },
    }
end

--- One slot, a tool, a module or empty, a shared HudSlot like the guns' (WeaponsPanel.drawGroup): what is
--- in it as a picture in a square of brackets. While it runs the square opens
--- as its time runs out, and it closes again as it recharges; ready, only the
--- corners show. The seconds are above it, its key below. Returns whether the
--- cursor is over it.
---@param index integer
---@param info ActionSlotState|nil
---@param highlight boolean being dragged over
---@param slotSize number outer slot width
---@param width number its column's
---@param scale number active HUD scale
---@return boolean
local function drawSlot(index, info, highlight, slotSize, width, scale)
    local color = C.dim
    local fill = 0
    local thickness = 1.8
    local gauge = false
    ---@type Tex2D|nil
    local iconTex = nil
    ---@type Color|nil
    local iconColor = nil
    ---@type string|nil
    local readout = nil

    if info then
        color = info.active and C.teal or (info.ready and C.text or C.dim)
        local cooling = not info.active and not info.ready
        gauge = info.active or cooling
        -- (running with no end to it: closed)
        fill = gauge and info.progress or 0
        thickness = info.active and 2.6 or 1.8

        local seconds = cooling and info.remaining > 0.05
        iconTex = HotbarMark.texture(info.icon, info.kind)
        iconColor = E.alpha(color, seconds and 0.45 or 1)
        if seconds then
            readout = string.format("%.0fs", math.ceil(info.remaining))
        elseif info.active and info.kind == "module" and info.remaining > 0.05 then
            readout = string.format("%.0fs", math.ceil(info.remaining))
        end
    end

    return HudSlot.draw({
        size = slotSize,
        width = width,
        scale = scale,
        showHover = (press ~= nil or info ~= nil),
        forceHover = highlight,
        hoverColor = highlight and C.teal or C.sub,
        frameColor = info and color or E.alpha(C.dim, 0.3),
        frameFill = fill,
        frameThickness = thickness,
        frameTrough = gauge,
        icon = iconTex,
        iconColor = iconColor,
        key = WeaponsPanel.slotKey(index),
        keyTextColor = info and C.text or C.dim,
        keyBorderColor = info and color or E.alpha(C.dim, 0.5),
        readout = readout,
        readoutColor = C.text,
        readoutBold = true,
        tooltip = (info and not press) and buildTooltipSpec(index, info) or nil,
    })
end

--- A slot something is jamming: closed, crossed off by a word, with the
--- seconds left of it.
---@param index integer
---@param title string
---@param iconTex Tex2D|nil
---@param left number seconds
---@param slotSize number
---@param width number
---@param scale number
---@return boolean
local function drawJammed(index, title, iconTex, left, slotSize, width, scale)
    local secs = math.ceil(left)
    return HudSlot.draw({
        size = slotSize,
        width = width,
        scale = scale,
        showHover = false,
        frameColor = C.hostile,
        frameFill = 1,
        frameThickness = 2.6,
        icon = iconTex,
        iconColor = E.alpha(C.dim, 0.45),
        key = WeaponsPanel.slotKey(index),
        keyTextColor = C.dim,
        keyBorderColor = C.hostile,
        readout = string.format("%.0fs", secs),
        readoutColor = C.hostile,
        readoutBold = true,
        line = "Jammed",
        lineColor = C.hostile,
        tooltip = (not press) and {
            key = "jammed:" .. tostring(index),
            title = title,
            meta = string.format("Jammed · %.0fs", secs),
            metaColor = C.hostile,
            hints = {
                "Slot is jammed and cannot be activated until it clears.",
            },
        } or nil,
    })
end

function ActionBarPanel.render()
    local game = Meridian
    if not (game and game.playerShip and game.isTravelGame and game:isTravelGame())
        or (game.isFlightHudVisible and not game:isFlightHudVisible()
            or (not game.isFlightHudVisible and (game.docked or game.hudHidden))) then
        press = nil
        HudSlot.clearTooltip()
        return
    end
    -- (what is shown: the filled slots)
    ---@type integer[]
    local shown = {}
    ---@type table<integer, WeaponGroupStatus>
    local guns = {}
    for _, status in ipairs(game:weaponGroupStatus()) do guns[status.group] = status end
    for i = 1, ActionBar.slots() do
        local group = game:groupInSlot(i)
        if group and guns[group] or game:actionSlot(i) then shown[#shown + 1] = i end
    end

    local s = E.hudScale()
    local slotSize, column = E.fitWidth(HudSlot.SIZE, s), E.fitWidth(COLUMN, s)
    local slotH = HudSlot.slotHeight(slotSize, s, true)
    ---@type integer|nil
    local hovered = nil
    ---@type string|nil what is being dragged
    local held = nil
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

    Gui:beginStackContainer()
    Gui:setScale(s)
    Gui:setAlignment(AlignHorizontal.Stretch, AlignVertical.Stretch)
    Gui:setChildrenAlignment(AlignHorizontal.Center, AlignVertical.Bottom)
    Gui:setPadding(0, 22)

    Gui:beginHorizontalContainer()
    over = Gui:isMouseOver(FocusType.Scroll)
    Gui:setChildrenAlignment(AlignHorizontal.Left, AlignVertical.Top)
    Gui:setSpacing(GAP)
    for _, i in ipairs(shown) do
        -- The slot a drag would land on is lit (last frame's hover)
        local target = press ~= nil and press.dragging and press.over == i and press.slot ~= i
        local group = game:groupInSlot(i)
        local status = group and guns[group]
        ---@type ActionSlotState|nil
        local info = nil
        ---@type boolean
        local on
        local jam = game:slotJam(i)
        if jam then
            info = not status and game:actionSlot(i) or nil
            local title = status and WeaponsPanel.contents(status.guns)
                or (info and info.name)
                or ("Slot " .. WeaponsPanel.slotKey(i))
            local iconTex = status and WeaponsPanel.icon(status.lead.classKey)
                or (info and HotbarMark.texture(info.icon, info.kind)) or nil
            on = drawJammed(i, title, iconTex, jam, slotSize, column, s)
        elseif status then
            on = WeaponsPanel.drawGroup(status, i, slotSize, column, s, target, press ~= nil)
        else
            info = game:actionSlot(i)
            on = drawSlot(i, info, target, slotSize, column, s)
        end
        if on then hovered = i end
        if press and press.slot == i then held = status and WeaponsPanel.contents(status.guns) or info and info.name end
    end
    local barPos, barSize = Gui:containerPos(), Gui:containerSize()
    local fallbackW = HudLanes.toWindowPx(ActionBarPanel.estimateWidth(#shown, s), s)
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
    if #shown > 0 then
        HudLanes.reserveBottomCenterTop(barSize.y > 0 and barPos.y or HudLanes.fromBottomWindowY(22 + slotH, s))
    end
    Gui:endContainer()
    Gui:endContainer()

    if press then HudSlot.clearTooltip() end

    -- Full-opacity clamped drag ghost, then restore idle HUD group alpha
    -- for subsequent HUD panels. Slot tooltips render in the shared
    -- end-of-frame TooltipOverlay pass.
    Gui:setGroupAlpha(1)
    if press and press.dragging and held then
        local onto = press.over and press.over ~= press.slot and game:groupInSlot(press.over)
        drawGhost(press.join and onto and game:groupInSlot(press.slot) and "Fire together" or held, s)
    end
    Gui:setGroupAlpha(HudFocus.last or 1)

    handlePress(game, hovered)

    -- The bar has the mouse while the cursor is on it, and through a drag
    if over or hovered or press then UIMouse.claim() end
end

return ActionBarPanel
