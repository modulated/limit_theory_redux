-- Color -----------------------------------------------------------------------
local ffi = require('ffi')
---@type ColorModule
local Color
---@type FfiCtype<Color>
local Color_t

do -- Global Symbol Table
    Color = {
    }

    local mt = {
        ---@param _t ColorModule
        ---@param ... FfiInitArg|Color
        ---@return Color
        __call = function(_t, ...) return Color_t(...) end,
    }

    if onDef_Color then onDef_Color(Color, mt) end
    Color = setmetatable(Color, mt)
end

do -- Metatype for class instances
    local t  = ffi.typeof('Color')
    local mt = {
        __index = {
            ---@param x Color
            ---@return Color
            clone = function(x) return Color_t(x) end,
        },
    }

    if onDef_Color_t then onDef_Color_t(t, mt) end
    Color_t = ffi.metatype(t, mt)
end

return Color
