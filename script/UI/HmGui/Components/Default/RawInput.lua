local meta = {
    __call = function(cls, ...)
        return cls:new(...)
    end
}

---@class UIRawInputFactory
---@overload fun(args: UIRawInputConstructor): UIRawInput
local RawInput = setmetatable({}, meta)
RawInput.__index = RawInput

---@class UIRawInput: UIComponent
---@field widthInLayout number
---@field heightInLayout number
---@field render function renders the spacer

---@class UIRawInputConstructor
---@field widthInLayout? number|(fun(): number)
---@field heightInLayout? number|(fun(): number)
---@field fn function

---returns a spacer object
---@param args UIRawInputConstructor
---@return UIRawInput
function RawInput.new(_, args)
    assert(args, "RawInput needs its arguments")

    ---@class UIRawInput
    local newRawInput = {}
    newRawInput.state = UICore.ComponentState {
        widthInLayout = args.widthInLayout,
        heightInLayout = args.heightInLayout
    }

    newRawInput.render = function(self)
        args:fn()
    end

    return newRawInput
end

-- Add to global UIComponent table
UIComponent.RawInput = RawInput

return RawInput
