-- AUTO GENERATED. DO NOT MODIFY!
-- Bit -------------------------------------------------------------------------
local Loader = {}

function Loader.declareType()
    return 0, 'Bit'
end

function Loader.defineType()
    local ffi = require('ffi')
    local libphx = require('libphx').lib
    local Bit

    do -- C Definitions
        ffi.cdef [[
            uint64 Bit_And64     (uint64 x, uint64 y);
            uint64 Bit_Or64      (uint64 x, uint64 y);
            uint64 Bit_Not64     (uint64 x);
            bool   Bit_Has64     (uint64 x, uint64 y);
            bool   Bit_HasAny64  (uint64 x, uint64 y);
            uint64 Bit_Bitmask64 (uint32 pos);
        ]]
    end

    do -- Global Symbol Table
        Bit = {
            And64     = libphx.Bit_And64,
            Or64      = libphx.Bit_Or64,
            Not64     = libphx.Bit_Not64,
            Has64     = libphx.Bit_Has64,
            HasAny64  = libphx.Bit_HasAny64,
            Bitmask64 = libphx.Bit_Bitmask64,
        }

        if onDef_Bit then onDef_Bit(Bit, mt) end
        Bit = setmetatable(Bit, mt)
    end

    return Bit
end

return Loader
