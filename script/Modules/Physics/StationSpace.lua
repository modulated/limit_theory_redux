local PhysicsComponents = require("Modules.Physics.Components")

--- The space round a station: the only things a ship runs into there are the
--- station itself and the worlds. Other ships, rocks and wreckage pass
--- through the player's ship, and through one another, so nothing knocks a
--- ship about as it docks. Weapons hit as they do anywhere.
---
--- Bodies belong to every collision group but STRUCTURE (rigid_body.rs);
--- stations, planets, moons and stars are marked as belonging to that too
--- (`mark`), and a ship by a station meets nothing else.
---@class (exact) StationSpace
---@field ship Entity|nil the player's ship, while it meets structures only
---@field npcs table<RigidBody, boolean> the other ships that meet nothing
---@field timer number
---@field EVERYTHING integer
---@field STRUCTURE integer
---@field mark fun(body: RigidBody)
---@field contains fun(docks: StationDock[], place: Position): boolean
---@field reset fun()
---@field update fun(game: Meridian, dt: number)
local StationSpace = { npcs = {}, timer = 0, EVERYTHING = 0xFFFFFFFF, STRUCTURE = 0x80000000 }

local NOTHING = 0
-- Seconds between looks at where everyone is
local EVERY = 0.25

---@param a Position
---@param b Position
---@return number
local function distance(a, b)
    local x, y, z = a.x - b.x, a.y - b.y, a.z - b.z
    return math.sqrt(x * x + y * y + z * z)
end

--- A station, a planet, a moon or a star: solid to every ship everywhere.
---@param body RigidBody
function StationSpace.mark(body) body:setCollisionGroup(StationSpace.EVERYTHING) end

--- Whether a place is by a station: a little beyond where a ship may dock.
---@param docks StationDock[]
---@param place Position
---@return boolean
function StationSpace.contains(docks, place)
    local radii = Config.game.docking.clearRadii
    for _, dock in ipairs(docks) do
        if distance(place, dock.position) < dock.radius * radii then return true end
    end
    return false
end

function StationSpace.reset()
    StationSpace.ship = nil
    StationSpace.npcs = {}
    StationSpace.timer = 0
end

--- Each frame; it looks a few times a second.
---@param game Meridian
---@param dt number
function StationSpace.update(game, dt)
    StationSpace.timer = StationSpace.timer - dt
    if StationSpace.timer > 0 or not game.npcs then return end
    StationSpace.timer = EVERY
    local docks = game.npcs.places and game.npcs.places.docks or {}
    local ship = game.playerShip
    local cmp = ship and ship:isValid() and ship:get(PhysicsComponents.RigidBody)
    local body = cmp and cmp:getRigidBody()
    local pos = body and body:getPos()
    local reach = body and body:getBoundingRadius() or 0
    local touching = false
    ---@type table<RigidBody, boolean>
    local passing = {}
    for _, record in ipairs(game.npcs.records) do
        if record.entity:isValid() then
            local place = record.body:getPos()
            if StationSpace.contains(docks, place) then
                passing[record.body] = true
                if not StationSpace.npcs[record.body] then record.body:setCollisionMask(NOTHING) end
            elseif StationSpace.npcs[record.body] then
                record.body:setCollisionMask(StationSpace.EVERYTHING)
            end
            if pos and distance(pos, place) < reach + record.body:getBoundingRadius() then touching = true end
        end
    end
    StationSpace.npcs = passing
    if not body or not pos then return end
    if StationSpace.contains(docks, pos) then
        if StationSpace.ship ~= ship then
            StationSpace.ship = ship
            body:setCollisionMask(StationSpace.STRUCTURE)
        end
    elseif StationSpace.ship == ship and not touching then
        -- (not while it overlaps another: the physics would throw them apart)
        StationSpace.ship = nil
        body:setCollisionMask(StationSpace.EVERYTHING)
    end
end

return StationSpace
