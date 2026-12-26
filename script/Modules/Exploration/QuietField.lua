--- The Quiet Field's hold on guns (LandmarkScenes): inside it none fires,
--- the player's or anyone's. The weapon system asks for every battery each
--- frame, so with no field about it costs one look at `at`.
---@class (exact) QuietField
---@field at LandmarkPoint|nil its middle, while the field is there
---@field radius number
---@field holds fun(body: RigidBody|nil): boolean
local QuietField = { radius = 0 }

--- Whether a ship or station there cannot fire.
---@param body RigidBody|nil
---@return boolean
function QuietField.holds(body)
    local at = QuietField.at
    if not at or not body then return false end
    local p = body:getPos()
    local dx, dy, dz = p.x - at.x, p.y - at.y, p.z - at.z
    return dx * dx + dy * dy + dz * dz < QuietField.radius * QuietField.radius
end

return QuietField
