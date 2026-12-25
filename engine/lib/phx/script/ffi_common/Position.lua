-- Position -----------------------------------------------------------------------
local ffi = require('ffi')
---@type Vec3Module<Position>
local Position
---@type FfiCtype<Position>
local Position_t

do -- Global Symbol Table
    Position = {
    }

    local mt = {
        ---@param _t Vec3Module<Position>
        ---@param ... FfiInitArg|Position
        ---@return Position
        __call = function(_t, ...) return Position_t(...) end,
    }

    if onDef_Position then onDef_Position(Position, mt) end
    Position = setmetatable(Position, mt)
end

do -- Metatype for class instances
    local t  = ffi.typeof('Position')
    local mt = {
        __index = {
            ---@param x Position
            ---@return Position
            clone = function(x) return Position_t(x) end,
        },
    }

    if onDef_Position_t then onDef_Position_t(t, mt) end
    Position_t = ffi.metatype(t, mt)
end

return Position
