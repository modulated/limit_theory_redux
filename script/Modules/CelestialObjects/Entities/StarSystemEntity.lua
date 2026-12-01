local PhysicalEntity = require("Modules.PhysicalEntity")

---@alias StarSystemEntity Entity
---@param seed integer
---@return Entity
return function(seed)
    return PhysicalEntity("StarSystemEntity", seed)
end
