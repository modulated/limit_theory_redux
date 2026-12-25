---@generic T
---@overload fun(src: T, dst: LuaTable)
---@param src LuaTable
---@param dst LuaTable
local function copyPairs(src, dst)
    for key, value in pairs(src) do
        dst[key] = value
    end
end

---@generic T
---@overload fun(src: T, dst: LuaTable, seen: table<LuaTable, LuaTable>, cloneFn: fun(v: InspectVal, s: table<LuaTable, LuaTable>): InspectVal)
---@param src LuaTable
---@param dst LuaTable
---@param seen table<LuaTable, LuaTable>
---@param cloneFn fun(v: InspectVal, s: table<LuaTable, LuaTable>): InspectVal
local function deepCopyPairs(src, dst, seen, cloneFn)
    for key, value in pairs(src) do
        local clonedKey = cloneFn(key, seen)
        if clonedKey ~= nil then
            dst[clonedKey] = cloneFn(value, seen)
        end
    end
end

--- Return a shallow copy of a table, preserving its metatable.
---@generic T
---@param obj T
---@return T
function ShallowClone(obj)
    ---@type LuaTable
    local copy = {}
    copyPairs(obj, copy)

    -- Preserve the metatable
    setmetatable(copy, getmetatable(obj))

    return copy
end

---@generic T, K, V
---@param obj T
---@param seen table<table<K, V>, table<K, V>>?
---@return T
function DeepClone(obj, seen)
    if rawtype(obj) ~= "table" then
        return obj
    end

    if seen and seen[obj] then
        return seen[obj] -- Handle circular references
    end

    ---@type LuaTable
    local copy = {}
    seen = seen or {}
    seen[obj] = copy

    deepCopyPairs(obj, copy, seen, DeepClone)

    setmetatable(copy, getmetatable(obj)) -- Preserve metatable
    return copy
end
