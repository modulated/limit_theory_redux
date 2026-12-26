-- AUTO GENERATED. DO NOT MODIFY!
---@meta

-- Payload value.
---@class (exact) Payload: ffi.cdata*
---@field FromLua fun(value: integer|uint64): Payload
---@field FromBool fun(value: boolean): Payload
---@field FromI64 fun(value: integer|int64): Payload
---@field FromF64 fun(value: number): Payload
---@field FromString fun(value: string): Payload
---@field FromBoolArray fun(value: boolean[], value_size: integer|uint64): Payload
---@field FromU8Array fun(value: integer[], value_size: integer|uint64): Payload
---@field FromI64Array fun(value: (integer|int64)[], value_size: integer|uint64): Payload
---@field FromF64Array fun(value: number[], value_size: integer|uint64): Payload
---@field FromStringArray fun(value: string[], value_size: integer|uint64): Payload
---@field FromTable fun(value: PayloadTable): Payload
Payload = {}

---@param value integer|uint64
---@return Payload
function Payload.FromLua(value) end

---@return uint64
function Payload:getLua() end

---@param value boolean
---@return Payload
function Payload.FromBool(value) end

---@return boolean
function Payload:getBool() end

---@return integer
function Payload:getI8() end

---@return integer
function Payload:getU8() end

---@return integer
function Payload:getI16() end

---@return integer
function Payload:getU16() end

---@return integer
function Payload:getI32() end

---@return integer
function Payload:getU32() end

---@param value integer|int64
---@return Payload
function Payload.FromI64(value) end

---@return int64
function Payload:getI64() end

---@return uint64
function Payload:getU64() end

---@return number
function Payload:getF32() end

---@param value number
---@return Payload
function Payload.FromF64(value) end

---@return number
function Payload:getF64() end

---@param value string
---@return Payload
function Payload.FromString(value) end

---@return string
function Payload:getString() end

---@param value boolean[]
---@param value_size integer|uint64
---@return Payload
function Payload.FromBoolArray(value, value_size) end

-- Address of the first element of the array (cast with ffi.cast) (valid for `array_len` elements while the payload lives).
---@return uint64
function Payload:getBoolArrayAddr() end

-- Address of the first element of the array (cast with ffi.cast) (valid for `array_len` elements while the payload lives).
---@return uint64
function Payload:getI8ArrayAddr() end

---@param value integer[]
---@param value_size integer|uint64
---@return Payload
function Payload.FromU8Array(value, value_size) end

-- Address of the first element of the array (cast with ffi.cast) (valid for `array_len` elements while the payload lives).
---@return uint64
function Payload:getU8ArrayAddr() end

-- Address of the first element of the array (cast with ffi.cast) (valid for `array_len` elements while the payload lives).
---@return uint64
function Payload:getI16ArrayAddr() end

-- Address of the first element of the array (cast with ffi.cast) (valid for `array_len` elements while the payload lives).
---@return uint64
function Payload:getU16ArrayAddr() end

-- Address of the first element of the array (cast with ffi.cast) (valid for `array_len` elements while the payload lives).
---@return uint64
function Payload:getI32ArrayAddr() end

-- Address of the first element of the array (cast with ffi.cast) (valid for `array_len` elements while the payload lives).
---@return uint64
function Payload:getU32ArrayAddr() end

---@param value (integer|int64)[]
---@param value_size integer|uint64
---@return Payload
function Payload.FromI64Array(value, value_size) end

-- Address of the first element of the array (cast with ffi.cast) (valid for `array_len` elements while the payload lives).
---@return uint64
function Payload:getI64ArrayAddr() end

-- Address of the first element of the array (cast with ffi.cast) (valid for `array_len` elements while the payload lives).
---@return uint64
function Payload:getU64ArrayAddr() end

-- Address of the first element of the array (cast with ffi.cast) (valid for `array_len` elements while the payload lives).
---@return uint64
function Payload:getF32ArrayAddr() end

---@param value number[]
---@param value_size integer|uint64
---@return Payload
function Payload.FromF64Array(value, value_size) end

-- Address of the first element of the array (cast with ffi.cast) (valid for `array_len` elements while the payload lives).
---@return uint64
function Payload:getF64ArrayAddr() end

---@param value string[]
---@param value_size integer|uint64
---@return Payload
function Payload.FromStringArray(value, value_size) end

-- Returns the string at `index` of a string array. Panics if out of range.
---@param index integer|uint64
---@return string
function Payload:getStringArrayItem(index) end

-- Number of elements of any array payload type. Zero for non-array payloads.
---@return uint64
function Payload:arrayLen() end

---@param value PayloadTable
---@return Payload
function Payload.FromTable(value) end

---@return PayloadTable
function Payload:getTable() end

---@return PayloadType
function Payload:getType() end
