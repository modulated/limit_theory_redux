-- Vec3f -----------------------------------------------------------------------
local ffi = require('ffi')
---@type Vec3Module<Vec3f>
local Vec3f
---@type FfiCtype<Vec3f>
local Vec3f_t

do -- Global Symbol Table
    Vec3f = {
    }

    local mt = {
        ---@param _t Vec3Module<Vec3f>
        ---@param ... FfiInitArg|Vec3f
        ---@return Vec3f
        __call = function(_t, ...) return Vec3f_t(...) end,
    }

    if onDef_Vec3f then onDef_Vec3f(Vec3f, mt) end
    Vec3f = setmetatable(Vec3f, mt)
end

do -- Metatype for class instances
    local t  = ffi.typeof('Vec3f')
    local mt = {
        __index = {
            ---@param x Vec3f
            ---@return Vec3f
            clone = function(x) return Vec3f_t(x) end,
        },
    }

    if onDef_Vec3f_t then onDef_Vec3f_t(t, mt) end
    Vec3f_t = ffi.metatype(t, mt)
end

return Vec3f
