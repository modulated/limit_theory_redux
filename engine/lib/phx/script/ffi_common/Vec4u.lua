-- Vec4u -----------------------------------------------------------------------
local ffi = require('ffi')
---@type FfiEmptyModule
local Vec4u
---@type FfiCtype<Vec4u>
local Vec4u_t

do -- Global Symbol Table
    Vec4u = {
    }

    local mt = {
        ---@param _t FfiEmptyModule
        ---@param ... FfiInitArg|Vec4u
        ---@return Vec4u
        __call = function(_t, ...) return Vec4u_t(...) end,
    }

    if onDef_Vec4u then onDef_Vec4u(Vec4u, mt) end
    Vec4u = setmetatable(Vec4u, mt)
end

do -- Metatype for class instances
    local t  = ffi.typeof('Vec4u')
    local mt = {
        __index = {
            ---@param x Vec4u
            ---@return Vec4u
            clone = function(x) return Vec4u_t(x) end,
        },
    }

    if onDef_Vec4u_t then onDef_Vec4u_t(t, mt) end
    Vec4u_t = ffi.metatype(t, mt)
end

return Vec4u
