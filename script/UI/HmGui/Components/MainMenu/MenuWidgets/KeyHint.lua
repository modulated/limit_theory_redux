local AppActions = require("Input.ActionBindings.AppActions")
local ControlsHelp = require("Input.ControlsHelp")
local EdgeStyle = require("UI.HmGui.Styles.EdgeStyle")
local MenuStyle = require("UI.HmGui.Styles.MenuStyle")
local Common = require("UI.HmGui.Components.MainMenu.MenuWidgets.Common")
local C = MenuStyle.color
local widget = Common.widget

---A keycap hint matching `Paused.lua` and `Controls.lua` (`[Esc] back`).
---Defaults to the active Escape binding from `ControlsHelp.keyOf(AppActions.Escape)`
---unless `key` is explicitly provided (e.g. `"Any key"` for the screensaver).
---@alias MenuKeyHintArgs { x: number, y: number, w: number|nil, h: number|nil, align: string|nil, key: string|(fun(): string)|nil, label: string|(fun(): string), size: number|nil, visible: (fun(): boolean)|nil }

---@param args MenuKeyHintArgs
---@return MenuWidget
local function KeyHint(args)
    local align = args.align or "left"
    local hAlign = ({ left = AlignHorizontal.Left, right = AlignHorizontal.Right, center = AlignHorizontal.Center })[align]
        or AlignHorizontal.Left
    local size = args.size or 15
    local h = args.h or 28

    return widget(function(_self, ctx)
        if args.visible and not args.visible() then
            return
        end
        if args.w then
            MenuStyle.beginAt(ctx, args.x, args.y, args.w, h)
        else
            MenuStyle.beginAt(ctx, args.x, args.y)
            Gui:setFixedHeight(h)
        end
        Gui:beginHorizontalContainer()
        Gui:setAlignment(hAlign, AlignVertical.Center)
        Gui:setSpacing(8)
        Gui:setChildrenAlignment(AlignHorizontal.Left, AlignVertical.Center)
        local keyText = args.key and Common.string(args.key) or (ControlsHelp.keyOf(AppActions.Escape) or "Esc")
        EdgeStyle.keycap(keyText)
        Gui:text(Common.string(args.label), MenuStyle.fontOf("regular", size), C.dim)
        Gui:endContainer()
        Gui:endContainer()
    end)
end

-- Add to the global UIComponent table
UIComponent.MenuKeyHint = KeyHint

return KeyHint
