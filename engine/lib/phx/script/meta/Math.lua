-- AUTO GENERATED. DO NOT MODIFY!
---@meta

---@class (exact) Math: ffi.cdata*
---@field Clamp fun(x: number, a: number, b: number): number
---@field Clamp01 fun(x: number): number
---@field Round fun(x: number): number
---@field Lerp fun(a: number, b: number, t: number): number
---@field Sign fun(x: number): number
Math = {}

---@param x number
---@param a number
---@param b number
---@return number
function Math.Clamp(x, a, b) end

---@param x number
---@return number
function Math.Clamp01(x) end

---@param x number
---@return number
function Math.Round(x) end

---@param a number
---@param b number
---@param t number
---@return number
function Math.Lerp(a, b, t) end

---@param x number
---@return number
function Math.Sign(x) end
