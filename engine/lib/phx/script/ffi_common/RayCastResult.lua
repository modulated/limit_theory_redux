-- RayCastResult ---------------------------------------------------------------
local ffi = require('ffi')
---@type FfiEmptyModule
local RayCastResult
---@type FfiCtype<RayCastResult>
local RayCastResult_t

do -- Global Symbol Table
    RayCastResult = {
    }

    local mt = {
        ---@param _t FfiEmptyModule
        ---@param ... FfiInitArg|RayCastResult
        ---@return RayCastResult
        __call = function(_t, ...) return RayCastResult_t(...) end,
    }

    if onDef_RayCastResult then onDef_RayCastResult(RayCastResult, mt) end
    RayCastResult = setmetatable(RayCastResult, mt)
end

do -- Metatype for class instances
    local t  = ffi.typeof('RayCastResult')
    local mt = {
        __index = {
            ---@param x RayCastResult
            ---@return RayCastResult
            clone = function(x) return RayCastResult_t(x) end,
        },
    }

    if onDef_RayCastResult_t then onDef_RayCastResult_t(t, mt) end
    RayCastResult_t = ffi.metatype(t, mt)
end

return RayCastResult
