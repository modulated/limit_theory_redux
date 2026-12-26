-- AUTO GENERATED. DO NOT MODIFY!
---@meta

---@class (exact) Bit: ffi.cdata*
---@field And64 fun(x: integer|uint64, y: integer|uint64): uint64
---@field Or64 fun(x: integer|uint64, y: integer|uint64): uint64
---@field Not64 fun(x: integer|uint64): uint64
---@field Has64 fun(x: integer|uint64, y: integer|uint64): boolean
---@field HasAny64 fun(x: integer|uint64, y: integer|uint64): boolean
---@field Bitmask64 fun(pos: integer): uint64
Bit = {}

---@param x integer|uint64
---@param y integer|uint64
---@return uint64
function Bit.And64(x, y) end

---@param x integer|uint64
---@param y integer|uint64
---@return uint64
function Bit.Or64(x, y) end

---@param x integer|uint64
---@return uint64
function Bit.Not64(x) end

---@param x integer|uint64
---@param y integer|uint64
---@return boolean
function Bit.Has64(x, y) end

---@param x integer|uint64
---@param y integer|uint64
---@return boolean
function Bit.HasAny64(x, y) end

---@param pos integer
---@return uint64
function Bit.Bitmask64(pos) end
