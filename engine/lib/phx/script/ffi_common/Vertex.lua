-- Vertex ----------------------------------------------------------------------
local ffi = require('ffi')
---@type FfiEmptyModule
local Vertex
---@type FfiCtype<Vertex>
local Vertex_t

do -- Global Symbol Table
    Vertex = {
    }

    local mt = {
        ---@param _t FfiEmptyModule
        ---@param ... FfiInitArg|Vertex
        ---@return Vertex
        __call = function(_t, ...) return Vertex_t(...) end,
    }

    if onDef_Vertex then onDef_Vertex(Vertex, mt) end
    Vertex = setmetatable(Vertex, mt)
end

do -- Metatype for class instances
    local t  = ffi.typeof('Vertex')
    local mt = {
        __index = {
            ---@param x Vertex
            ---@return Vertex
            clone = function(x) return Vertex_t(x) end,
        },
    }

    if onDef_Vertex_t then onDef_Vertex_t(t, mt) end
    Vertex_t = ffi.metatype(t, mt)
end

return Vertex
