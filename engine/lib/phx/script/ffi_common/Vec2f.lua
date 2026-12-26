-- Vec2f -----------------------------------------------------------------------
local ffi = require('ffi')
---@type FfiEmptyModule
local Vec2f
---@type FfiCtype<Vec2f>
local Vec2f_t

do -- Global Symbol Table
    Vec2f = {
    }

    local mt = {
        ---@param _t FfiEmptyModule
        ---@param ... FfiInitArg|Vec2f
        ---@return Vec2f
        __call = function(_t, ...) return Vec2f_t(...) end,
    }

    if onDef_Vec2f then onDef_Vec2f(Vec2f, mt) end
    Vec2f = setmetatable(Vec2f, mt)
end

do -- Metatype for class instances
    local t  = ffi.typeof('Vec2f')
    local mt = {
        __index = {
            ---@param x Vec2f
            ---@return Vec2f
            clone = function(x) return Vec2f_t(x) end,
        },
    }

    if onDef_Vec2f_t then onDef_Vec2f_t(t, mt) end
    Vec2f_t = ffi.metatype(t, mt)
end

return Vec2f
