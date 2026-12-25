-- Vec2u -----------------------------------------------------------------------
local ffi = require('ffi')
---@type FfiEmptyModule
local Vec2u
---@type FfiCtype<Vec2u>
local Vec2u_t

do -- Global Symbol Table
    Vec2u = {
    }

    local mt = {
        ---@param _t FfiEmptyModule
        ---@param ... FfiInitArg|Vec2u
        ---@return Vec2u
        __call = function(_t, ...) return Vec2u_t(...) end,
    }

    if onDef_Vec2u then onDef_Vec2u(Vec2u, mt) end
    Vec2u = setmetatable(Vec2u, mt)
end

do -- Metatype for class instances
    local t  = ffi.typeof('Vec2u')
    local mt = {
        __index = {
            ---@param x Vec2u
            ---@return Vec2u
            clone = function(x) return Vec2u_t(x) end,
        },
    }

    if onDef_Vec2u_t then onDef_Vec2u_t(t, mt) end
    Vec2u_t = ffi.metatype(t, mt)
end

return Vec2u
