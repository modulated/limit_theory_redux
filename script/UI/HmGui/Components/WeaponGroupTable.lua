--- The ship's guns against the action bar: a row for each gun, a column for
--- each slot's key, and a tick where the gun is. A click on another column
--- moves the gun there: to fire with the guns in it, or on its own in the last
--- one, a new slot. A dash is a slot with something else in it. For setting up a ship with many guns at once;
--- in flight the slots are dragged instead (ActionBarPanel).
---
--- Drawn by the drawer's Ship tab and the station's Fitting tab, which scale
--- their pixels and fonts differently: each passes its own.
local E = require("UI.HmGui.Styles.EdgeStyle")
local Sfx = require("Shared.Audio.Sfx")
local PlayerFleet = require("Modules.Constructs.Managers.PlayerFleet")
local WeaponsPanel = require("UI.HmGui.Views.Gameplay.WeaponsPanel")
local ActionBar = require("Modules.Constructs.Managers.ActionBar")
local C = E.color

---@class (exact) WeaponGroupTableStyle
---@field px fun(size: number): number a length, in what the surrounding panel is drawn in
---@field font fun(size: number, strong: boolean): Font

---@class (exact) WeaponGroupTable
---@field ROW_H number
---@field HEAD_H number
---@field draw fun(game: Meridian, width: number, style: WeaponGroupTableStyle, first?: integer, last?: integer): integer
local WeaponGroupTable = { ROW_H = 28, HEAD_H = 26 }

local CELL_W = 34

--- Draw the table, or the rows `first`..`last` of it. Returns how many guns
--- there are.
---@param game Meridian
---@param width number
---@param style WeaponGroupTableStyle
---@param first? integer
---@param last? integer
---@return integer guns
function WeaponGroupTable.draw(game, width, style, first, last)
    local px, font = style.px, style.font
    local guns = game:shipGuns()
    local ship = PlayerFleet:active()
    local slots = math.min(ActionBar.slots(), (ship and ActionBar.count(ship) or 0) + 1)
    local bar = ship and ActionBar.of(ship) or {}
    local nameW = width - slots * CELL_W
    ---@type string|nil, integer|nil
    local moved, movedTo

    Gui:beginVerticalContainer()
    Gui:setSpacing(px(2))
    Gui:beginHorizontalContainer()
    Gui:setFixedHeight(px(WeaponGroupTable.HEAD_H))
    Gui:setSpacing(0)
    Gui:beginStackContainer()
    Gui:setFixedSize(px(nameW), px(WeaponGroupTable.HEAD_H))
    Gui:text("Gun", font(12, false), C.dim)
    Gui:setAlignment(AlignHorizontal.Left, AlignVertical.Center)
    Gui:endContainer()
    for slot = 1, slots do
        Gui:beginStackContainer()
        Gui:setFixedSize(px(CELL_W), px(WeaponGroupTable.HEAD_H))
        Gui:text(WeaponsPanel.slotKey(slot), font(12, true), C.sub)
        Gui:setAlignment(AlignHorizontal.Center, AlignVertical.Center)
        Gui:endContainer()
    end
    Gui:endContainer()

    for i = first or 1, math.min(#guns, last or #guns) do
        local gun = guns[i]
        local current = game:groupSlot(game:groupOf(gun.mountId))
        Gui:beginHorizontalContainer()
        Gui:setFixedHeight(px(WeaponGroupTable.ROW_H))
        Gui:setSpacing(0)
        Gui:beginStackContainer()
        Gui:setFixedSize(px(nameW), px(WeaponGroupTable.ROW_H))
        Gui:setClipping(true)
        Gui:text(E.truncate(string.format("%d  %s", i, gun.name), font(14, false), px(nameW - 8)), font(14, false), C.text)
        Gui:setAlignment(AlignHorizontal.Left, AlignVertical.Center)
        Gui:endContainer()
        for slot = 1, slots do
            local on = slot == current
            local taken = bar[slot] ~= nil and not game:groupInSlot(slot)
            local assignable = not on and not taken
            Gui:beginStackContainer()
            Gui:setFixedSize(px(CELL_W), px(WeaponGroupTable.ROW_H))
            local over = E.hover(assignable, "weaponGroup|" .. gun.mountId .. "|" .. slot)
            Gui:beginStackContainer()
            Gui:setFixedSize(px(CELL_W - 6), px(WeaponGroupTable.ROW_H - 4))
            Gui:setAlignment(AlignHorizontal.Center, AlignVertical.Center)
            Gui:setBackgroundColor(on and C.teal or (over and C.hover or C.none))
            Gui:setBorderWidth(1)
            Gui:setBorderColor(on and C.teal or C.hairSoft)
            if on then
                Gui:text("✓", font(14, true), C.ink)
                Gui:setAlignment(AlignHorizontal.Center, AlignVertical.Center)
            elseif taken then
                Gui:text("–", font(14, false), C.dim)
                Gui:setAlignment(AlignHorizontal.Center, AlignVertical.Center)
            end
            Gui:endContainer()
            Gui:endContainer()
            if over and Input:mouse():isPressed(MouseControl.Left) then
                moved, movedTo = gun.mountId, slot
            end
        end
        Gui:endContainer()
    end
    Gui:endContainer()
    if moved and movedTo then
        Sfx.play("ui_click", 0.7)
        game:moveGunToSlot(moved, movedTo)
    end
    return #guns
end

return WeaponGroupTable
