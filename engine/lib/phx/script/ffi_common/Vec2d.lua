-- Vec2d -----------------------------------------------------------------------
local ffi = require('ffi')
---@type FfiEmptyModule
local Vec2d
---@type FfiCtype<Vec2d>
local Vec2d_t

do -- Global Symbol Table
    Vec2d = {
    }

    local mt = {
        ---@param _t FfiEmptyModule
        ---@param ... FfiInitArg|Vec2d
        ---@return Vec2d
        __call = function(_t, ...) return Vec2d_t(...) end,
    }

    if onDef_Vec2d then onDef_Vec2d(Vec2d, mt) end
    Vec2d = setmetatable(Vec2d, mt)
end

do -- Metatype for class instances
    local t  = ffi.typeof('Vec2d')
    local mt = {
        __index = {
            ---@param x Vec2d
            ---@return Vec2d
            clone = function(x) return Vec2d_t(x) end,
        },
    }

    if onDef_Vec2d_t then onDef_Vec2d_t(t, mt) end
    Vec2d_t = ffi.metatype(t, mt)
end

return Vec2d
