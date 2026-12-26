-- CollisionGroup --------------------------------------------------------------
---@type CollisionGroup
local CollisionGroup

do -- Global Symbol Table
    CollisionGroup = {
    }

    ---@type FfiMetatable<CollisionGroup>
    local mt = {}

    if onDef_CollisionGroup then onDef_CollisionGroup(CollisionGroup, mt) end
    CollisionGroup = setmetatable(CollisionGroup, mt)
end

return CollisionGroup
