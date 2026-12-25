--- Where ships dock at a station: the bays, cradles and hangar doors built
--- into its model (StationKit), as places in the world.
---
--- Bays and doors take any number of ships. A cradle holds one, which lies in
--- it for all to see until it leaves, or until another ship needs the cradle.
local PhysicsComponents = require("Modules.Physics.Components")

--- One of a station's ports. `holder` is the ship that lies in it (a cradle).
---@class (exact) StationPort : StationModelPort
---@field holder NpcRecord|nil

--- A port as it stands in the world.
---@class (exact) PortPlace
---@field port StationPort
---@field place Position the middle of a ship that rests in it
---@field out Vec3f
---@field along Vec3f
---@field half number
---@field depth number

---@class (exact) DockingPorts
---@field fit fun(ports: StationModelPort[]): StationPort[]
---@field place fun(dock: StationDock, port: StationPort): PortPlace
---@field pick fun(dock: StationDock, from: Position|BerthPoint, length: number, forNpc?: boolean): StationPort|nil
---@field takes fun(dock: StationDock, port: StationPort, half: number, length: number): boolean
---@field run fun(dock: StationDock, at: PortPlace, length: number): number
local DockingPorts = {}

--- How far out a ship is clear of the station, in station radii
local CLEAR = 0.92

--- A station's own ports, from its model's (which it shares with others).
---@param ports StationModelPort[]
---@return StationPort[]
function DockingPorts.fit(ports)
    ---@type StationPort[]
    local own = {}
    for i, p in ipairs(ports) do
        own[i] = { kind = p.kind, place = p.place, out = p.out, along = p.along, half = p.half, depth = p.depth }
    end
    return own
end

---@param dock StationDock
---@param port StationPort
---@return PortPlace
function DockingPorts.place(dock, port)
    local rb = dock.entity:get(PhysicsComponents.RigidBody):getRigidBody()
    local pos, rot, scale = rb:getPos(), rb:getRot(), rb:getScale()
    local p = rot:mulV(Vec3f(port.place.x * scale, port.place.y * scale, port.place.z * scale))
    return {
        port = port, place = Position(pos.x + p.x, pos.y + p.y, pos.z + p.z),
        out = rot:mulV(port.out), along = rot:mulV(port.along), half = port.half * scale, depth = port.depth * scale,
    }
end

--- The port on the side of the station a ship is on. Doors are only for ships
--- nobody is flying, and only where the cradles are taken; the player's ship
--- gets a cradle even then (BerthApproach clears it).
---@param dock StationDock
---@param from Position|BerthPoint
---@param length number the ship's
---@param forNpc boolean|nil
---@return StationPort|nil
function DockingPorts.pick(dock, from, length, forNpc)
    ---@type StationPort|nil
    local best
    ---@type number
    local bestScore = math.huge
    for _, port in ipairs(dock.entity.dockPorts or {}) do
        if port.kind ~= "door" or forNpc then
            local at = DockingPorts.place(dock, port)
            local x, y, z = from.x - at.place.x, from.y - at.place.y, from.z - at.place.z
            local off = math.sqrt(x * x + y * y + z * z)
            -- (one that faces away is as far again as the way round to it)
            local facing = (x * at.out.x + y * at.out.y + z * at.out.z) / math.max(off, 1e-6)
            local score = off + dock.radius * (1 - facing) * 1.5
            if port.kind == "door" then score = score + dock.radius * 20 end
            if port.kind == "cradle" then
                -- (the arms reach a ship of about their size)
                local loose = at.half * 2 / math.max(length, 1e-6)
                score = score + dock.radius * (loose < 1 and 3 or (loose - 1) * 0.4)
            end
            if port.holder then score = score + dock.radius * 40 end
            if score < bestScore then best, bestScore = port, score end
        end
    end
    return best
end

--- Whether a ship can go in: past the sides of a bay, or without standing out
--- far beyond a cradle's arms.
---@param dock StationDock
---@param port StationPort
---@param half number half the ship's beam
---@param length number
---@return boolean
function DockingPorts.takes(dock, port, half, length)
    local room = DockingPorts.place(dock, port).half
    if port.kind == "cradle" then return length < room * 4 end
    return half < room
end

--- How far a ship flies straight to a port, from clear of the station.
---@param dock StationDock
---@param at PortPlace
---@param length number the ship's
---@return number
function DockingPorts.run(dock, at, length)
    local c, p, out = dock.position, at.place, at.out
    local x, y, z = p.x - c.x, p.y - c.y, p.z - c.z
    -- Where the way out leaves the sphere round the station
    local r = dock.radius * CLEAR
    local b, off = x * out.x + y * out.y + z * out.z, x * x + y * y + z * z
    local inside = b * b - off + r * r
    local reach = inside > 0 and math.sqrt(inside) - b or 0
    return math.max(length * 3, reach)
end

return DockingPorts
