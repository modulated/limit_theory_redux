---@generic K, V
---@overload fun(tbl: table<K, V>): integer
---@param tbl LuaTable
---@return integer
local function countKeys(tbl)
    local count = 0
    for _ in pairs(tbl) do
        count = count + 1
    end
    return count
end

--- Attach a `__len` metamethod to `tbl` that counts all key-value pairs.
---@generic K, V
---@param tbl table<K, V>
function SetLengthMetamethod(tbl)
    local mt = getmetatable(tbl) or {}
    ---@return integer
    mt.__len = function()
        return countKeys(tbl)
    end
    setmetatable(tbl, mt)
end
