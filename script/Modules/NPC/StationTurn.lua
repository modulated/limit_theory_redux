local BerthLanes = require("Modules.NPC.BerthLanes")
local BerthApproach = require("Modules.Exploration.Managers.BerthApproach")
local PhysicsComponents = require("Modules.Physics.Components")

--- Turns a station about its middle, and what belongs to it: the ships in its
--- berths and its cradles, and the ways in and out that ships are flying.
--- (Its guns, its docks and its berths are worked out from where it is.)
---@class (exact) StationTurn
---@field held fun(station: Entity): boolean
---@field to fun(game: Meridian, station: Entity, rot: Quat, berths: GarrisonBerth[])
local StationTurn = {}

--- A way in turns with the station near it, and not at all this many of its
--- radii out: a ship that far off is not swept round with it.
local NEAR, FAR = 1.15, 2.6

--- Whether it has to hold still: the player is on the way into it.
---@param station Entity
---@return boolean
function StationTurn.held(station)
    local coming = BerthApproach.active
    return coming ~= nil and coming.dock.entity == station
end

---@param game Meridian
---@param station Entity
---@param rot Quat how it is to stand
---@param berths GarrisonBerth[]
function StationTurn.to(game, station, rot, berths)
    local rb = station:get(PhysicsComponents.RigidBody):getRigidBody()
    local by, centre, radius = rot * rb:getRot():inverse(), rb:getPos(), rb:getBoundingRadius()
    rb:setRot(rot)
    ---@generic P : BerthPoint|Position
    ---@param p P
    ---@return P
    local function carry(p)
        local x, y, z = p.x - centre.x, p.y - centre.y, p.z - centre.z
        local off = math.sqrt(x * x + y * y + z * z) / radius
        local share = math.max(0, math.min(1, (FAR - off) / (FAR - NEAR)))
        if share > 0 then
            local q = by:mulV(Vec3f(x, y, z))
            p.x, p.y, p.z = p.x + (q.x - x) * share, p.y + (q.y - y) * share, p.z + (q.z - z) * share
        end
        return p
    end
    ---@param v BerthPoint|Vec3f
    local function swing(v)
        local q = by:mulV(Vec3f(v.x, v.y, v.z))
        v.x, v.y, v.z = q.x, q.y, q.z
    end
    ---@param body RigidBody
    local function move(body)
        body:setPos(carry(body:getPos()))
        body:setRot(by * body:getRot())
    end
    for _, berth in ipairs(berths) do
        local held = berth.ship and berth.ship:isValid() and berth.ship:get(PhysicsComponents.RigidBody)
        if held then
            local place, turn = BerthLanes.placeOf(station, berth.spec)
            held:getRigidBody():setPos(place)
            held:getRigidBody():setRot(turn)
        end
    end
    ---@type table<DockSlip, boolean>
    local own = {}
    for _, port in ipairs(station.dockPorts or {}) do own[port] = true end
    for _, record in ipairs(game.npcs and game.npcs.records or {}) do
        local glide, slip = record.pilot.glide, record.pilot.slip
        if glide and glide.dock.entity == station then
            local path = glide.path
            if path then
                -- (some of its points are the same ones twice)
                ---@type table<BerthPoint, boolean>
                local done = {}
                for _, p in ipairs(path.points) do
                    if not done[p] then carry(p) end
                    done[p] = true
                end
                if not done[path.entry] then carry(path.entry) end
                done[path.entry] = true
                if not done[path.berth] then carry(path.berth) end
                swing(path.lane)
                if path.facing ~= path.lane then swing(path.facing) end
            else
                if glide.from then carry(glide.from) end
                if glide.out then swing(glide.out) end
            end
            move(record.body)
        elseif record.pilot.docked and slip and own[slip] then
            move(record.body)
        end
    end
end

return StationTurn
