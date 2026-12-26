-- ShapeCastResult -------------------------------------------------------------
local ffi = require('ffi')
---@type FfiEmptyModule
local ShapeCastResult
---@type FfiCtype<ShapeCastResult>
local ShapeCastResult_t

do -- Global Symbol Table
    ShapeCastResult = {
    }

    local mt = {
        ---@param _t FfiEmptyModule
        ---@param ... FfiInitArg|ShapeCastResult
        ---@return ShapeCastResult
        __call = function(_t, ...) return ShapeCastResult_t(...) end,
    }

    if onDef_ShapeCastResult then onDef_ShapeCastResult(ShapeCastResult, mt) end
    ShapeCastResult = setmetatable(ShapeCastResult, mt)
end

do -- Metatype for class instances
    local t  = ffi.typeof('ShapeCastResult')
    local mt = {
        __index = {
            ---@param x ShapeCastResult
            ---@return ShapeCastResult
            clone = function(x) return ShapeCastResult_t(x) end,
        },
    }

    if onDef_ShapeCastResult_t then onDef_ShapeCastResult_t(t, mt) end
    ShapeCastResult_t = ffi.metatype(t, mt)
end

return ShapeCastResult
