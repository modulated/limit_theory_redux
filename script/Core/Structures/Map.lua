---@class Map: { [string]: fun(...: ClassMember|nil): ...: ClassMember|nil }
---@field __index fun<K, V>(t: MapInstance<K, V>, k: K): V
---@field [string] fun(...: ClassMember|nil): ...: ClassMember|nil
---@overload fun<K, V>(ctor: (fun(): V)|List): MapInstance<K, V>
local Map = Class("Map",
    ---@generic K, V
    ---@param self MapInstance<K, V>
    ---@param ctor fun(): V
    function(self, ctor)
        self.__ctor = ctor
    end)

---@class MapInstance<K, V>: { [K]: V }
---@field [K] V
---@field __ctor fun(): V

---@generic K, V
---@param t MapInstance<K, V>
---@param k K
---@return V
function Map.__index(t, k)
    local method = type(k) == "string" and Map[k] or nil
    if method ~= nil then
        return method
    end
    t[k] = t.__ctor()
    return t[k]
end

-- Return a shallow copy of the map
---@generic K, V
---@param self MapInstance<K, V>
---@return MapInstance<K, V>
function Map:clone()
    local clone = Map(self.__ctor)
    ---@type ClassMember|nil
    local k = next(self)
    while k ~= nil do
        rawset(clone, k, rawget(self, k))
        k = next(self, k)
    end
    return clone
end

---@generic K, V
---@param self MapInstance<K, V>
---@param other table<K, V>
---@return MapInstance<K, V>
function Map:iMerge(other)
    ---@type ClassMember|nil
    local k = next(other)
    while k ~= nil do
        rawset(self, k, rawget(other, k))
        k = next(other, k)
    end
    return self
end

return Map
