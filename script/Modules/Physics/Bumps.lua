--- What a bump does to the player's ship: a nudge, not a trampoline.
---
--- The change of velocity a contact makes points away from the surface that
--- was hit. Along it the ship is stopped and comes off gently; across it the
--- ship slides on. (The whole change used to be held to a share of the speed,
--- which could be less than it took to stop: the ship sank into the rock step
--- after step and was then thrown out of it. The spin was put back to what the
--- steering had set, which is raised to make up for the drag of the step that
--- had just been taken: every step in contact turned the ship a third faster,
--- until it tumbled end over end.)
---@class (exact) BumpLimits
---@field bumpSpin number the fastest a contact leaves the ship turning, rad/s
---@field bumpPushOff number the speed it comes off a surface with, game units/s
---@field restitution number plus this share of the speed it hit with

---@class (exact) Bumps
---@field soften fun(v0: Vec3f, v1: Vec3f, spin0: Vec3f, spin1: Vec3f, kept: number, limits: BumpLimits): Vec3f|nil, Vec3f|nil
local Bumps = {}

-- A change of speed in one step smaller than this (game units/s) may be the
-- engines and the drag as much as the contact, and is left alone
local SLIGHT = 0.04

---@param v Vec3f
---@return number
local function length(v) return math.sqrt(v.x * v.x + v.y * v.y + v.z * v.z) end

--- The spin and the velocity to give the ship after a step in which it
--- touched something, from what they were before it and after it (each nil:
--- as they are).
---@param v0 Vec3f
---@param v1 Vec3f
---@param spin0 Vec3f
---@param spin1 Vec3f
---@param kept number the share of a spin the drag leaves in one step
---@param limits BumpLimits
---@return Vec3f|nil spin
---@return Vec3f|nil velocity
function Bumps.soften(v0, v1, spin0, spin1, kept, limits)
    ---@type Vec3f|nil, Vec3f|nil
    local spin, vel
    local turning = length(spin1)
    if length(spin0) * kept > limits.bumpSpin then
        -- Turning already, as it is steered: what the contact added is dropped
        spin = Vec3f(spin0.x * kept, spin0.y * kept, spin0.z * kept)
    elseif turning > limits.bumpSpin then
        local k = limits.bumpSpin / turning
        spin = Vec3f(spin1.x * k, spin1.y * k, spin1.z * k)
    end

    local dx, dy, dz = v1.x - v0.x, v1.y - v0.y, v1.z - v0.z
    local change = math.sqrt(dx * dx + dy * dy + dz * dz)
    if change > SLIGHT then
        local nx, ny, nz = dx / change, dy / change, dz / change
        local before = v0.x * nx + v0.y * ny + v0.z * nz
        local after = v1.x * nx + v1.y * ny + v1.z * nz
        local off = math.max(before, limits.bumpPushOff + limits.restitution * math.max(0, -before))
        if after > off then
            local k = after - off
            vel = Vec3f(v1.x - nx * k, v1.y - ny * k, v1.z - nz * k)
        end
    end
    return spin, vel
end

return Bumps
