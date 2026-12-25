--- How far off a target can get before its lock is lost.
---@class (exact) LockRange
---@field of fun(scan: number, reach: number, loudness: number): number
---@field MEDIUM number how loud an ordinary medium ship is, for the figure a ship page shows
local LockRange = {}

LockRange.MEDIUM = 0.5

--- Game units: further for a better set of sensors, and for a louder target.
---@param scan number the ship's scanRange, its hull's sensors included
---@param reach number the ship's signatureRange
---@param loudness number the target's, 0 to 1 (NpcSystem:loudness)
---@return number
function LockRange.of(scan, reach, loudness)
    return Config.game.sensors.lockRange * scan * reach * (0.25 + loudness)
end

return LockRange
