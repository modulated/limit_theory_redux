---@class (exact) Iterator
---@generic T

---@generic K, V
---@overload fun(t: table<K, V>): (fun(): V)
---@param t LuaTable
---@return fun(): InspectVal
function Iterator(t)
    ---@type LuaKey[]
    local keys = {}
    for key in pairs(t) do
        table.insert(keys, key)
    end
    local i = 0
    local n = #keys
    return function()
        i = i + 1
        if i <= n then return t[keys[i]] end
        return nil
    end
end

---@class (exact) IteratorIndexed
---@generic T

---@generic K, V
---@overload fun(t: table<K, V>): (fun(): K, V)
---@param t LuaTable
---@return fun(): LuaKey|nil, InspectVal
function IteratorIndexed(t)
    ---@type LuaKey[]
    local keys = {}
    for key in pairs(t) do
        table.insert(keys, key)
    end
    local i = 0
    local n = #keys
    return function()
        i = i + 1
        if i <= n then return keys[i], t[keys[i]] end
        return nil, nil
    end
end

--[[
    example of usage:

    function Entity:iterAssets()
        return Iterator(self:getAssets())
    end
]]
