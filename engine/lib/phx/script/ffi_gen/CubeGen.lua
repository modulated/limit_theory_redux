-- AUTO GENERATED. DO NOT MODIFY!
-- CubeGen ---------------------------------------------------------------------
local Loader = {}

function Loader.declareType()
    ffi.cdef [[
        typedef struct CubeGen {} CubeGen;
    ]]

    return 1, 'CubeGen'
end

function Loader.defineType()
    local ffi = require('ffi')
    local libphx = require('libphx').lib
    local CubeGen

    do -- C Definitions
        ffi.cdef [[
            void     CubeGen_Free (CubeGen*);
            bool     CubeGen_Step (CubeGen*, Renderer* r, double budget);
            TexCube* CubeGen_Cube (CubeGen const*);
        ]]
    end

    do -- Global Symbol Table
        CubeGen = {}

        if onDef_CubeGen then onDef_CubeGen(CubeGen, mt) end
        CubeGen = setmetatable(CubeGen, mt)
    end

    do -- Metatype for class instances
        local t  = ffi.typeof('CubeGen')
        local mt = {
            __index = {
                step = libphx.CubeGen_Step,
                cube = function(self)
                    local _instance = libphx.CubeGen_Cube(self)
                    return Core.ManagedObject(_instance, libphx.TexCube_Free)
                end,
            },
        }

        if onDef_CubeGen_t then onDef_CubeGen_t(t, mt) end
        CubeGen_t = ffi.metatype(t, mt)
    end

    return CubeGen
end

return Loader
