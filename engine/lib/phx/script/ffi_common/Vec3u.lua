-- Vec3u -----------------------------------------------------------------------
local ffi = require('ffi')
---@type FfiEmptyModule
local Vec3u
---@type FfiCtype<Vec3u>
local Vec3u_t

do -- Global Symbol Table
    Vec3u = {
    }

    local mt = {
        ---@param _t FfiEmptyModule
        ---@param ... FfiInitArg|Vec3u
        ---@return Vec3u
        __call = function(_t, ...) return Vec3u_t(...) end,
    }

    if onDef_Vec3u then onDef_Vec3u(Vec3u, mt) end
    Vec3u = setmetatable(Vec3u, mt)
end

do -- Metatype for class instances
    local t  = ffi.typeof('Vec3u')
    local mt = {
        __index = {
            ---@param x Vec3u
            ---@return Vec3u
            clone = function(x) return Vec3u_t(x) end,
        },
    }

    if onDef_Vec3u_t then onDef_Vec3u_t(t, mt) end
    Vec3u_t = ffi.metatype(t, mt)
end

return Vec3u
