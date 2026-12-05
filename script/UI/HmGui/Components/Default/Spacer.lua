local meta = {
    __call = function(cls, ...)
        return cls:new(...)
    end
}

---@class UIComponentSpacerFactory
---@overload fun(args: UIComponentSpacerConstructor): UIComponentSpacer
local Spacer = setmetatable({}, meta)
Spacer.__index = Spacer

---@class UIComponentSpacer: UIComponent
---@field size number
---@field render function renders the spacer

---@class UIComponentSpacerConstructor
---@field size number

---returns a spacer object
---@param args UIComponentSpacerConstructor
---@return UIComponentSpacer
function Spacer.new(_, args)
    assert(args, "Spacer needs its arguments")

    ---@class UIComponentSpacer
    local newSpacer = {}
    newSpacer.size = args.size

    newSpacer.render = function(_self)
        Gui:setSpacing(newSpacer.size)
    end

    return newSpacer
end

-- Add to global UIComponent table
UIComponent.Spacer = Spacer

return Spacer
