local MenuStyle = require("UI.HmGui.Styles.MenuStyle")
local Common = require("UI.HmGui.Components.MainMenu.MenuWidgets.Common")
local TextEntry = require("UI.HmGui.Components.TextEntry")
local MenuDropdown = require("UI.HmGui.Components.MainMenu.MenuWidgets.Dropdown")
local MenuOverlay = require("UI.HmGui.Components.MainMenu.MenuWidgets.Overlay")
local C = MenuStyle.color
local widget, isEnabled, checkHover = Common.widget, Common.isEnabled, Common.hover

---@alias MenuNavItem { title: string, callback: fun(), enabled: (fun(): boolean)|nil }

---The sidebar's nav list: items in sentence case on the left, the selected
---one lit by a teal bar at its left edge and a teal wash, and a hovered or
---keyboard-focused item highlighted with a softer neutral wash.
---An item with `enabled` (a function) that answers false is drawn dimmed and
---cannot be clicked or focused by keyboard navigation.
---@alias MenuNavArgs { y: number|nil, items: MenuNavItem[], selected: integer|(fun(): integer|nil)|nil, align: string|nil, itemHeight: number|nil, size: number|nil, indent: number|nil, keyboard: boolean|nil }

---@param v integer|(fun(): integer|nil)|nil
---@return integer|nil
local function resolveSelected(v)
    if type(v) == "function" then
        return v()
    end
    return v
end

---@param items MenuNavItem[]
---@param index integer|nil
---@return boolean
local function isItemEnabled(items, index)
    if not index then return false end
    local item = items[index]
    return item ~= nil and isEnabled(item.enabled)
end

---@param items MenuNavItem[]
---@return integer|nil
local function firstEnabled(items)
    for index, item in ipairs(items) do
        if isEnabled(item.enabled) then
            return index
        end
    end
    return nil
end

---@param items MenuNavItem[]
---@param current integer|nil
---@param delta integer
---@return integer|nil
local function stepFocus(items, current, delta)
    local count = #items
    if count == 0 then return nil end
    if not current then
        if delta >= 0 then
            return firstEnabled(items)
        end
        for index = count, 1, -1 do
            if isEnabled(items[index].enabled) then
                return index
            end
        end
        return nil
    end
    for step = 1, count do
        local candidate = ((current - 1 + delta * step) % count) + 1
        if isEnabled(items[candidate].enabled) then
            return candidate
        end
    end
    return nil
end

---@return boolean
local function isKeyboardSuspended()
    return TextEntry.typing() or MenuDropdown.hasOpen() or MenuOverlay.hasOpen()
end

---@param args MenuNavArgs
---@return MenuWidget
local function Nav(args)
    local navY = args.y or MenuStyle.sidebar.navY
    local itemHeight = args.itemHeight or MenuStyle.sidebar.navItemHeight
    local size = (args.size or MenuStyle.sidebar.navFontSize) * 0.72
    local indent = args.indent or 28
    local keyboardEnabled = args.keyboard ~= false
    ---@type integer|nil
    local focused = nil
    ---@type integer|nil
    local lastSelected = nil

    return widget(function(_self, ctx)
        local width = MenuStyle.SIDEBAR_WIDTH
        local selected = resolveSelected(args.selected)
        local items = args.items
        local suspended = not keyboardEnabled or isKeyboardSuspended()

        if keyboardEnabled then
            if selected ~= lastSelected then
                lastSelected = selected
                if isItemEnabled(items, selected) then
                    focused = selected
                end
            end
            if not isItemEnabled(items, focused) then
                if isItemEnabled(items, selected) then
                    focused = selected
                else
                    focused = firstEnabled(items)
                end
            end
        end

        ---@type MenuNavItem|nil
        local activated = nil
        if not suspended then
            if Input:isPressed(Button.KeyboardDown) then
                focused = stepFocus(items, focused, 1)
            elseif Input:isPressed(Button.KeyboardUp) then
                focused = stepFocus(items, focused, -1)
            elseif (Input:isPressed(Button.KeyboardEnter) or Input:isPressed(Button.KeyboardNumpadEnter))
                and not (Input:isDown(Button.KeyboardAltLeft) or Input:isDown(Button.KeyboardAltRight)) then
                if focused and isItemEnabled(items, focused) then
                    activated = items[focused]
                end
            end
        end

        for index, item in ipairs(items) do
            MenuStyle.beginAt(ctx, 0, navY + (index - 1) * itemHeight, width, itemHeight)
            local enabled = isEnabled(item.enabled)
            local hover = checkHover(enabled)
            if hover and keyboardEnabled then
                focused = index
            end
            local isSelected = index == selected
            local isFocused = keyboardEnabled and enabled and index == focused
            if isSelected then
                Gui:setBackgroundColor(C.listSelected)
                Gui:rect()
                Gui:setAlignment(AlignHorizontal.Left, AlignVertical.Stretch)
                Gui:setFixedWidth(MenuStyle.line(2, ctx.s))
                Gui:setBackgroundColor(C.heading)
            elseif hover or isFocused then
                Gui:setBackgroundColor(C.listHover)
                if isFocused then
                    Gui:rect()
                    Gui:setAlignment(AlignHorizontal.Left, AlignVertical.Stretch)
                    Gui:setFixedWidth(MenuStyle.line(2, ctx.s))
                    Gui:setBackgroundColor(C.heading)
                end
            end
            Gui:text(item.title, MenuStyle.fontOf((isSelected or isFocused) and "medium" or "regular", size),
                (not enabled and C.disabled) or ((isSelected or hover or isFocused) and C.textHover) or C.label)
            Gui:setAlignment(AlignHorizontal.Left, AlignVertical.Center)
            Gui:setMarginEx(indent, 0, 0, 0)
            Gui:endContainer()
            if hover and MenuStyle.clicked() then
                activated = item
            end
        end

        if activated then
            MenuStyle.playClick()
            activated.callback()
        end
    end)
end

-- Add to the global UIComponent table
UIComponent.MenuNav = Nav

return Nav
