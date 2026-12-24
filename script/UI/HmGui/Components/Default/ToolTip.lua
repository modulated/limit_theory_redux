local Cache = require("Render.Cache")
local ComponentFactory = require("UI.HmGui.UICore.ComponentFactory")
local EdgeStyle = require("UI.HmGui.Styles.EdgeStyle")
local TooltipFrame = require("UI.HmGui.Components.Hud.TooltipFrame")
local C = EdgeStyle.color

---@class (exact) UIComponentToolTipFactory: metatable
---@field new fun(self: UIComponentToolTipFactory, args: UIComponentToolTipConstructor): UIComponentToolTip
---@overload fun(args: UIComponentToolTipConstructor): UIComponentToolTip
local ToolTip = setmetatable({}, ComponentFactory.meta)
ToolTip.__index = ToolTip

local LINE_SPACING = 2

---@type table<string, string>
local ROBOTO_WEIGHT = {
    Roboto = "regular",
    RobotoLight = "light",
    RobotoMedium = "medium",
    RobotoBold = "bold",
    RobotoThin = "thin",
    regular = "regular",
    light = "light",
    medium = "medium",
    bold = "bold",
    thin = "thin",
}

---@param fontName string
---@param size number
---@param scale number
---@return Font
local function resolveFont(fontName, size, scale)
    local weight = ROBOTO_WEIGHT[fontName]
    if weight then
        return TooltipFrame.font(size, weight, scale)
    end
    if fontName == "FiraMono" or fontName == "FiraMonoMedium" then
        return TooltipFrame.mono(size, fontName == "FiraMonoMedium", scale)
    end
    return Cache.Font(fontName, EdgeStyle.effectiveSize(size, scale))
end

---@class (exact) UIComponentToolTipState
---@field visible fun(): boolean
---@field text? fun(): string
---@field font fun(): string
---@field size fun(): number
---@field scale? fun(): number
---@field color fun(): Color
---@field padding fun(): { [1]: number, [2]: number }
---@field backgroundColor fun(): Color
---@field borderWidth fun(): number
---@field borderColor fun(): Color
---@field align fun(): UIAlign

---@class (exact) UIComponentToolTip: UIComponent
---@field state UIComponentToolTipState
---@field render fun(self: UIComponentToolTip) renders the text

---@class (exact) UIComponentToolTipConstructor
---@field visible? boolean|(fun(): boolean)
---@field text? string|(fun(): string)
---@field font? string|(fun(): string)
---@field size? number|(fun(): number)
---@field scale? number|(fun(): number)
---@field color? Color|(fun(): Color)
---@field padding? { [1]: number, [2]: number }|(fun(): { [1]: number, [2]: number })
---@field backgroundColor? Color|(fun(): Color)
---@field borderWidth? number|(fun(): number)
---@field borderColor? Color|(fun(): Color)
---@field align? UIAlign|(fun(): UIAlign)

---@generic T
---@param v T|(fun(): T)
---@return fun(): T
local function get(v)
    return function()
        if type(v) == "function" then return v() end
        return v
    end
end

---@generic T
---@param v T|(fun(): T)|nil
---@return (fun(): T)|nil
local function opt(v)
    if v == nil then return nil end
    return get(v)
end

-- Shows a tool tip message in a separate layout if mouse is hovering over previous element.
-- The text may have several lines separated by "\n". The tool tip stays inside the window.
-- This component cannot be used on its own but as a part of another one. See Button for example.
-- Add ToolTip as a parameter to the existing component, initialize it (at least text field)
-- and then call its render function after element for wich you want to show a tool tip,
-- in case of Button that its outer container.
---@param args UIComponentToolTipConstructor
---@return UIComponentToolTip
function ToolTip.new(_, args)
    assert(args, "ToolTip needs its arguments")

    ---@type UIComponentToolTipState
    local state = {
        visible = get(args.visible == nil and true or args.visible),
        text = opt(args.text),
        font = get(args.font or "Roboto"),
        size = get(args.size or 14),
        scale = opt(args.scale),
        color = get(args.color or C.text),
        padding = get(args.padding or { 10, 10 }),
        backgroundColor = get(args.backgroundColor or C.bgSolid),
        borderWidth = get(args.borderWidth or 1),
        borderColor = get(args.borderColor or C.edgeBright),
        align = get(args.align or { AlignHorizontal.Left, AlignVertical.Center }),
    }

    ---@param self UIComponentToolTip
    local function render(self)
        local textFn = self.state.text
        if not self.state.visible() or not textFn or not Gui:isMouseOver(FocusType.Mouse) then
            return
        end

        local scaleFn = self.state.scale
        local requestedScale = scaleFn and scaleFn() or nil
        ---@type number
        local scale = 1
        if requestedScale and requestedScale > 0 then
            scale = requestedScale
        elseif Gui and Gui.containerScale then
            local cs = Gui:containerScale()
            if cs and cs > 0 then
                scale = cs
            end
        end

        local requestedSize = self.state.size()
        local font = resolveFont(self.state.font(), requestedSize, scale)
        local padding = self.state.padding()
        local borderWidth = self.state.borderWidth()
        local align = self.state.align()

        -- A text widget draws a single line, so every "\n" starts a text widget
        -- of its own. Each is measured like the text widget measures itself.
        ---@type string[]
        local lines = {}
        local textWidth, textHeight = 0, 0
        for line in (tostring(textFn()) .. "\n"):gmatch("(.-)\n") do
            local size = font:getSize2(line)
            lines[#lines + 1] = line
            textWidth = math.max(textWidth, size.x)
            textHeight = textHeight + size.y
        end

        -- HmGui::scaled_font rounds font.size() * scale to the nearest integer px;
        -- account for upward rounding so clipped tooltip cards never trim the last glyph.
        local designPx = EdgeStyle.effectiveSize(requestedSize, scale)
        local renderedPx = math.max(1, math.floor(designPx * scale + 0.5))
        local roundSlack = math.max(1, renderedPx / (designPx * scale))
        local measuredW = math.ceil(textWidth * roundSlack) + 2
        local measuredH = math.ceil(textHeight * roundSlack) + math.max(0, #lines - 1) * LINE_SPACING

        local boxWidth = measuredW + 2 * (padding[1] + borderWidth)
        local boxHeight = measuredH + 2 * (padding[2] + borderWidth)

        local opened = TooltipFrame.begin({
            width = boxWidth,
            height = boxHeight,
            boosted = true,
            scale = scale,
            paddingX = padding[1],
            paddingY = padding[2],
            spacing = LINE_SPACING,
            bg = self.state.backgroundColor(),
            borderWidth = borderWidth,
            borderColor = self.state.borderColor(),
        })
        if not opened then return end

        local color = self.state.color()
        for _, line in ipairs(lines) do
            Gui:text(line, font, color)
            Gui:setAlignment(align[1], align[2])
        end

        TooltipFrame.finish()
    end

    ---@type UIComponentToolTip
    local newToolTip = { state = state, render = render }
    return newToolTip
end

-- Add to global UIComponent table
UIComponent.ToolTip = ToolTip

return ToolTip
