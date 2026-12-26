-- AUTO GENERATED. DO NOT MODIFY!
-- Math ------------------------------------------------------------------------
local Loader = {}

function Loader.declareType()
    return 0, 'Math'
end

function Loader.defineType()
    local ffi = require('ffi')
    local libphx = require('libphx').lib
    local Math

    do -- C Definitions
        ffi.cdef [[
            double Math_Clamp   (double x, double a, double b);
            double Math_Clamp01 (double x);
            double Math_Round   (double x);
            double Math_Lerp    (double a, double b, double t);
            double Math_Sign    (double x);
        ]]
    end

    do -- Global Symbol Table
        Math = {
            Clamp   = libphx.Math_Clamp,
            Clamp01 = libphx.Math_Clamp01,
            Round   = libphx.Math_Round,
            Lerp    = libphx.Math_Lerp,
            Sign    = libphx.Math_Sign,
        }

        if onDef_Math then onDef_Math(Math, mt) end
        Math = setmetatable(Math, mt)
    end

    return Math
end

return Loader
