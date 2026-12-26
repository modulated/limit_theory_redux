-- Box3i -----------------------------------------------------------------------
local ffi = require('ffi')
---@type FfiEmptyModule
local Box3i
---@type FfiCtype<Box3i>
local Box3i_t

do -- Global Symbol Table
    Box3i = {
    }

    local mt = {
        ---@param _t FfiEmptyModule
        ---@param ... FfiInitArg|Box3i
        ---@return Box3i
        __call = function(_t, ...) return Box3i_t(...) end,
    }

    if onDef_Box3i then onDef_Box3i(Box3i, mt) end
    Box3i = setmetatable(Box3i, mt)
end

do -- Metatype for class instances
    local t  = ffi.typeof('Box3i')
    local mt = {
        __index = {
            ---@param x Box3i
            ---@return Box3i
            clone = function(x) return Box3i_t(x) end,
        },
    }

    if onDef_Box3i_t then onDef_Box3i_t(t, mt) end
    Box3i_t = ffi.metatype(t, mt)
end

return Box3i
