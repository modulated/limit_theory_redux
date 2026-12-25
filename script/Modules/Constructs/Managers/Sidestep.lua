--- The course past a thing in the way: along the line that just clears a ball
--- round it, on the side the ship is already on. Worked out afresh each frame
--- from where the ship is, it bends smoothly round the thing and never flicks
--- from one side to the other (AutoPilotSystem:clearAhead).
---
--- Plain numbers only (no engine types): it runs in the tests as it is.

--- A thing in the way, and how far from its middle to pass.
---@class (exact) SidestepBall
---@field x number
---@field y number
---@field z number
---@field r number

---@class (exact) Sidestep
---@field blocks fun(pos: PathPoint|Position, dx: number, dy: number, dz: number, reach: number, ball: SidestepBall): boolean
---@field course fun(pos: PathPoint|Position, dx: number, dy: number, dz: number, ball: SidestepBall): number, number, number
---@field still fun(pos: PathPoint|Position, dx: number, dy: number, dz: number, reach: number, balls: SidestepBall[]): SidestepBall[]
---@field keep fun(balls: SidestepBall[], ball: SidestepBall)
---@field past fun(pos: PathPoint|Position, dx: number, dy: number, dz: number, balls: SidestepBall[]): number, number, number
local Sidestep = {}

--- Whether going `reach` along a course (a unit vector) comes inside the ball.
---@param pos PathPoint|Position
---@param dx number
---@param dy number
---@param dz number
---@param reach number
---@param ball SidestepBall
---@return boolean
function Sidestep.blocks(pos, dx, dy, dz, reach, ball)
    local cx, cy, cz = ball.x - pos.x, ball.y - pos.y, ball.z - pos.z
    local along = cx * dx + cy * dy + cz * dz
    if along <= 0 or reach <= 0 then return false end
    along = math.min(along, reach)
    local ox, oy, oz = cx - dx * along, cy - dy * along, cz - dz * along
    return ox * ox + oy * oy + oz * oz < ball.r * ball.r
end

--- The course (a unit vector) turned just enough to clear the ball. Inside
--- it already: along its surface, and out.
---@param pos PathPoint|Position
---@param dx number
---@param dy number
---@param dz number
---@param ball SidestepBall
---@return number, number, number
function Sidestep.course(pos, dx, dy, dz, ball)
    local cx, cy, cz = ball.x - pos.x, ball.y - pos.y, ball.z - pos.z
    local d = math.sqrt(cx * cx + cy * cy + cz * cz)
    if d < 1e-9 then return dx, dy, dz end
    cx, cy, cz = cx / d, cy / d, cz / d
    -- The way along the ball's surface nearest the course
    local toward = dx * cx + dy * cy + dz * cz
    local sx, sy, sz = dx - cx * toward, dy - cy * toward, dz - cz * toward
    local s = math.sqrt(sx * sx + sy * sy + sz * sz)
    if s < 1e-4 then
        -- Dead ahead: over the top of it (or beside it, going straight up)
        local ux, uy, uz = 0, 1, 0
        if math.abs(cy) > 0.9 then ux, uy, uz = 1, 0, 0 end
        local up = ux * cx + uy * cy + uz * cz
        sx, sy, sz = ux - cx * up, uy - cy * up, uz - cz * up
        s = math.sqrt(sx * sx + sy * sy + sz * sz)
    end
    sx, sy, sz = sx / s, sy / s, sz / s
    if d <= ball.r then
        local out = 1.5 * (ball.r - d) / ball.r
        local x, y, z = sx - cx * out, sy - cy * out, sz - cz * out
        local l = math.sqrt(x * x + y * y + z * z)
        return x / l, y / l, z / l
    end
    -- Just past its edge, unless the course clears it already
    local sin = ball.r / d
    local cos = math.sqrt(1 - sin * sin)
    if toward <= cos then return dx, dy, dz end
    return cx * cos + sx * sin, cy * cos + sy * sin, cz * cos + sz * sin
end

--- Those of the balls the straight way still runs into.
---@param pos PathPoint|Position
---@param dx number
---@param dy number
---@param dz number
---@param reach number
---@param balls SidestepBall[]
---@return SidestepBall[]
function Sidestep.still(pos, dx, dy, dz, reach, balls)
    ---@type SidestepBall[]
    local out = {}
    for _, ball in ipairs(balls) do
        if Sidestep.blocks(pos, dx, dy, dz, reach, ball) then out[#out + 1] = ball end
    end
    return out
end

--- Add a ball to a list, in place of the one it was (a rock drifts a little
--- from one look to the next). No more than the latest few.
---@param balls SidestepBall[]
---@param ball SidestepBall
function Sidestep.keep(balls, ball)
    for i, other in ipairs(balls) do
        local x, y, z = other.x - ball.x, other.y - ball.y, other.z - ball.z
        if x * x + y * y + z * z < (ball.r * 0.25) ^ 2 then
            balls[i] = ball
            return
        end
    end
    if #balls >= 4 then table.remove(balls, 1) end
    balls[#balls + 1] = ball
end

--- The course past all of them: turned past the nearest first, then past any
--- that leads into.
---@param pos PathPoint|Position
---@param dx number
---@param dy number
---@param dz number
---@param balls SidestepBall[]
---@return number, number, number
function Sidestep.past(pos, dx, dy, dz, balls)
    ---@param b SidestepBall
    ---@return number
    local function gap(b)
        local x, y, z = b.x - pos.x, b.y - pos.y, b.z - pos.z
        return math.sqrt(x * x + y * y + z * z) - b.r
    end
    table.sort(balls, function(a, b) return gap(a) < gap(b) end)
    for _, ball in ipairs(balls) do
        if Sidestep.blocks(pos, dx, dy, dz, math.huge, ball) then
            dx, dy, dz = Sidestep.course(pos, dx, dy, dz, ball)
        end
    end
    return dx, dy, dz
end

return Sidestep
