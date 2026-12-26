-- Manual LuaLS type definitions for LuaJIT ffi.new C-array allocations.
-- Kept in meta_manual/ so luajit-ffi-gen never overwrites them.

---@meta

---@class (exact) FfiNumberArray: ffi.cdata*
---@field [integer] number

---@class (exact) FfiIntegerArray: ffi.cdata*
---@field [integer] integer

---@class (exact) FfiUint64Array: ffi.cdata*
---@field [integer] uint64

---@alias FfiInitScalar integer|number|boolean|string|ffi.cdata*
---@alias FfiInitArg FfiInitScalar|table<string|integer, FfiInitScalar|table<string|integer, FfiInitScalar>>

---@alias FfiNumericConstPtr "uint8_t const*"|"int8_t const*"|"int16_t const*"|"uint16_t const*"|"int32_t const*"|"uint32_t const*"|"int64_t const*"|"uint64_t const*"|"float const*"|"double const*"

---@class (exact) Engine: ffi.cdata*

---@class (exact) FfiCtype<T> : ffi.ctype*
---@overload fun(...: FfiInitArg|T): T

---@class (exact) ffilib
---@field new fun(ct: ffi.ct*, nelem?: FfiInitArg, init?: FfiInitArg, ...: FfiInitArg): ffi.cdata*
---@field cast fun(ct: "Engine*", init: number|ffi.cdata*): Engine
---@field cast fun(ct: "Payload*", init: number|ffi.cdata*): Payload
---@field cast fun(ct: FfiNumericConstPtr, init: number|uint64|int64|ffi.cdata*): FfiNumberArray
---@field cast fun(ct: ffi.ct*, init: FfiInitArg|uint64|int64|(fun(...: FfiInitArg|uint64|int64|nil): FfiInitArg|uint64|int64|nil)|nil): ffi.cdata*
---@field typeof fun(ct: "Box3d"): FfiCtype<Box3d>
---@field typeof fun(ct: "Box3f"): FfiCtype<Box3f>
---@field typeof fun(ct: "Box3i"): FfiCtype<Box3i>
---@field typeof fun(ct: "Collision"): FfiCtype<Collision>
---@field typeof fun(ct: "Color"): FfiCtype<Color>
---@field typeof fun(ct: "Position"): FfiCtype<Position>
---@field typeof fun(ct: "RayCastResult"): FfiCtype<RayCastResult>
---@field typeof fun(ct: "ShapeCastResult"): FfiCtype<ShapeCastResult>
---@field typeof fun(ct: "Vec2d"): FfiCtype<Vec2d>
---@field typeof fun(ct: "Vec2f"): FfiCtype<Vec2f>
---@field typeof fun(ct: "Vec2i"): FfiCtype<Vec2i>
---@field typeof fun(ct: "Vec2u"): FfiCtype<Vec2u>
---@field typeof fun(ct: "Vec3d"): FfiCtype<Vec3d>
---@field typeof fun(ct: "Vec3f"): FfiCtype<Vec3f>
---@field typeof fun(ct: "Vec3i"): FfiCtype<Vec3i>
---@field typeof fun(ct: "Vec3u"): FfiCtype<Vec3u>
---@field typeof fun(ct: "Vec4d"): FfiCtype<Vec4d>
---@field typeof fun(ct: "Vec4f"): FfiCtype<Vec4f>
---@field typeof fun(ct: "Vec4i"): FfiCtype<Vec4i>
---@field typeof fun(ct: "Vec4u"): FfiCtype<Vec4u>
---@field typeof fun(ct: "Vertex"): FfiCtype<Vertex>
---@field typeof fun(ct: ffi.ct*, ...: FfiInitArg): ffi.ctype*
---@field metatype fun<T, M>(ct: FfiCtype<T>, metatable: M): FfiCtype<T>
---@field metatype fun<M>(ct: ffi.ct*, metatable: M): ffi.ctype*
local ffi = {}

---@overload fun(ct: "double[?]"|"float[?]", nelem: integer, init?: number, ...: number): FfiNumberArray
---@overload fun(ct: "uint8_t[?]"|"int32_t[?]"|"uint32_t[?]"|"int8_t[?]"|"int16_t[?]"|"uint16_t[?]", nelem: integer, init?: integer, ...: integer): FfiIntegerArray
---@overload fun(ct: "uint8_t[32]", init?: integer, ...: integer): FfiIntegerArray
---@overload fun(ct: "uint64_t[?]", nelem: integer, init?: integer|uint64, ...: integer|uint64): FfiUint64Array
---@overload fun(ct: "uint64_t", init: integer|uint64): uint64
---@overload fun(ct: "uint64_t"): uint64
---@param ct ffi.ct*
---@param nelem? FfiInitArg
---@param init? FfiInitArg
---@param ... FfiInitArg
---@return ffi.cdata*
function ffi.new(ct, nelem, init, ...) end
