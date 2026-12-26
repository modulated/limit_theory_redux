-- Vec2i -----------------------------------------------------------------------
local ffi = require('ffi')
---@type FfiEmptyModule
local Vec2i
---@type FfiCtype<Vec2i>
local Vec2i_t

do -- Global Symbol Table
    Vec2i = {
    }

    local mt = {
        ---@param _t FfiEmptyModule
        ---@param ... FfiInitArg|Vec2i
        ---@return Vec2i
        __call = function(_t, ...) return Vec2i_t(...) end,
    }

    if onDef_Vec2i then onDef_Vec2i(Vec2i, mt) end
    Vec2i = setmetatable(Vec2i, mt)
end

do -- Metatype for class instances
    local t  = ffi.typeof('Vec2i')
    local mt = {
        __index = {
            ---@param x Vec2i
            ---@return Vec2i
            clone = function(x) return Vec2i_t(x) end,
        },
    }

    if onDef_Vec2i_t then onDef_Vec2i_t(t, mt) end
    Vec2i_t = ffi.metatype(t, mt)
end

return Vec2i
