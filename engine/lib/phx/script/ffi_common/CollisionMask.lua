-- CollisionMask ---------------------------------------------------------------
---@type CollisionMask
local CollisionMask

do -- Global Symbol Table
    CollisionMask = {
    }

    ---@type FfiMetatable<CollisionMask>
    local mt = {}

    if onDef_CollisionMask then onDef_CollisionMask(CollisionMask, mt) end
    CollisionMask = setmetatable(CollisionMask, mt)
end

return CollisionMask
