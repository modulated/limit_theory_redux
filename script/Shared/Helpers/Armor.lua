--- What points of armor come to.
---@class (exact) Armor
---@field share fun(points: number): number
local Armor = {}

--- The share of hull damage that armor stops. Each point is worth less than
--- the one before: 10 stop half, 20 two thirds, and none ever stops it all.
---@param points number
---@return number share 0..1
function Armor.share(points)
    local p = math.max(0, points)
    return p / (10 + p)
end

return Armor
