--- NPC ships fly into a station and out again as the player's does
--- (BerthApproach): into a hangar bay and on through its curtain, side on
--- into a cradle, where they lie until they leave, or alongside in the
--- capital berth. Only where the player is near enough to see it: elsewhere
--- they dock and undock at once.
local PhysicsComponents = require("Modules.Physics.Components")
local BerthApproach     = require("Modules.Exploration.Managers.BerthApproach")
local CapitalBerths     = require("Modules.Exploration.Managers.CapitalBerths")
local DockingPorts      = require("Modules.Exploration.Managers.DockingPorts")
local RenderComp        = require("Modules.Rendering.Components").Render

--- What a ship can lie in while it is docked: a cradle, or a capital berth.
---@alias DockSlip StationPort|CapitalBerthRecord

--- A ship on its way in or out.
---@class (exact) NpcGlide
---@field dock StationDock
---@field slip DockSlip|nil what it is to lie in, or lay in
---@field path BerthPath|nil the way in
---@field from Position|nil the way out: where it starts,
---@field out Vec3f|nil which way it goes,
---@field run number|nil and how far
---@field to Position|nil or where it backs into (Garrisons),
---@field turn Quat|nil and how it lies there
---@field seconds number
---@field elapsed number
---@field lining boolean

---@class (exact) DockGlide
---@field arrive fun(ctx: NpcSystem, npc: NpcRecord, dock: StationDock): "far"|"coming"|"in"
---@field leave fun(ctx: NpcSystem, npc: NpcRecord, dock: StationDock): boolean
---@field step fun(ctx: NpcSystem, npc: NpcRecord, dt: number): boolean
---@field makeRoom fun(slip: DockSlip)
---@field drop fun(npc: NpcRecord)
---@field show fun(npc: NpcRecord, shown: boolean)
local DockGlide = {}

--- How near the player has to be to the station, and the ship to it, in
--- station radii
local SEEN, HANDOVER = 9, 2
--- How much quicker than a capital they come in
local PACE = 1.3
--- Seconds on the way out
local OUT_TIME = 6

---@param a Position|{ x: number, y: number, z: number }
---@param b Position
---@return number
local function apart(a, b)
    local x, y, z = a.x - b.x, a.y - b.y, a.z - b.z
    return math.sqrt(x * x + y * y + z * z)
end

--- Show or hide a ship, with whatever is on its mounts.
---@param npc NpcRecord
---@param shown boolean
function DockGlide.show(npc, shown)
    if not npc.entity:isValid() then return end
    local render = npc.entity:get(RenderComp)
    if render then render:setVisible(shown) end
    for _, turret in ipairs(npc.entity.turretHandles or {}) do
        local mounted = turret.entity and turret.entity:isValid() and turret.entity:get(RenderComp)
        if mounted then mounted:setVisible(shown) end
    end
end

--- Whether the player could see a ship dock here.
---@param ctx NpcSystem
---@param dock StationDock
---@return boolean
local function isSeen(ctx, dock)
    local rb = dock.entity:isValid() and dock.entity:get(PhysicsComponents.RigidBody)
    local eye = ctx.player and ctx:positionOf(ctx.player.entity)
    return rb ~= nil and rb ~= false and eye ~= nil and apart(eye, dock.position) < dock.radius * SEEN
end

--- A ship lets go of what it lies in.
---@param npc NpcRecord
local function letGo(npc)
    local slip = npc.pilot.slip
    if slip and slip.holder == npc then slip.holder = nil end
    npc.pilot.slip = nil
end

--- Clear a cradle or a berth for another ship: the one that lies in it is
--- taken into the station.
---@param slip DockSlip
function DockGlide.makeRoom(slip)
    local holder = slip.holder
    slip.holder = nil
    if not holder or holder.pilot.slip ~= slip then return end
    holder.pilot.slip = nil
    if holder.pilot.docked then DockGlide.show(holder, false) end
end

--- Give up the way in or out: the ship flies on by itself from where it is.
---@param npc NpcRecord
function DockGlide.drop(npc)
    npc.pilot.glide = nil
    letGo(npc)
end

--- A ship on its way to dock. "far": it still has to fly there itself, or
--- dock as ships out of sight do. "coming": the station is flying it in.
--- "in": it is there.
---@param ctx NpcSystem
---@param npc NpcRecord
---@param dock StationDock
---@return "far"|"coming"|"in"
function DockGlide.arrive(ctx, npc, dock)
    local pilot = npc.pilot
    local glide = pilot.glide
    if glide and glide.dock == dock and glide.path then
        return glide.elapsed >= glide.path.roundTime + glide.path.slideTime and "in" or "coming"
    end
    if glide or pilot.warp or not isSeen(ctx, dock) or ctx:distance(npc, dock.position) > dock.radius * HANDOVER then
        return "far"
    end
    local half, length = BerthApproach.sizeOf(npc.entity)
    local from = npc.body:getPos()
    ---@type CapitalBerthRecord|nil
    local berth
    ---@type DockSlip|nil
    local slip
    local port = DockingPorts.pick(dock, from, length, true)
    if port and DockingPorts.takes(dock, port, half, length) then
        berth = BerthApproach.mouth(dock, port, npc.entity, true)
        if port.kind == "cradle" then slip = port end
    else
        berth = CapitalBerths.berthForDock(dock)
        slip = berth
        if not berth or berth.holder or berth.lane then return "far" end
    end
    local v = pilot.velocity
    if slip then slip.holder, pilot.slip = npc, slip end
    pilot.glide = {
        dock = dock, slip = slip, seconds = 0, elapsed = 0, lining = false,
        path = BerthApproach.plan(from, npc.body:getRot():getForward(), math.sqrt(v.x * v.x + v.y * v.y + v.z * v.z),
            berth, length, slip == berth and 1 or PACE),
    }
    return "coming"
end

--- A docked ship starts on its way out. False: nobody is there to see it.
---@param ctx NpcSystem
---@param npc NpcRecord
---@param dock StationDock
---@return boolean
function DockGlide.leave(ctx, npc, dock)
    local slip = npc.pilot.slip
    letGo(npc)
    npc.pilot.glide = nil
    if not isSeen(ctx, dock) then return false end
    local half, length = BerthApproach.sizeOf(npc.entity)
    local lane = slip and CapitalBerths.berthForDock(dock)
    if lane and lane == slip then
        -- (a capital in its berth: on past the station, the way it lies)
        local bow, p = npc.body:getRot():getForward(), lane.position
        npc.pilot.glide = { dock = dock, from = Position(p.x, p.y, p.z), out = Vec3f(bow.x, bow.y, bow.z),
            run = length * 4, seconds = OUT_TIME * PACE, elapsed = 0, lining = false }
        return true
    end
    -- Out of the cradle it lies in, or else on any side of the station: ships
    -- that went inside are all in there together
    ---@type StationPort|nil
    local port
    local ports = dock.entity.dockPorts or {}
    local first = #ports > 0 and ctx.rng:getInt(1, #ports) or 0
    for i = 0, #ports - 1 do
        local p = ports[(first + i - 1) % #ports + 1]
        if p and (p == slip or not slip and not port and p.kind ~= "cradle") then port = p end
    end
    if not port or not DockingPorts.takes(dock, port, half, length) then return false end
    local berth = BerthApproach.mouth(dock, port, npc.entity, true)
    npc.pilot.glide = { dock = dock, from = berth.position, out = berth.right, run = berth.run,
        seconds = OUT_TIME, elapsed = 0, lining = false }
    if not slip then npc.body:setRot(Quat.FromLookUp(berth.right, Vec3f(0, 1, 0))) end
    return true
end

--- Fly a ship the station has the helm of. False: it flies itself.
---@param _ctx NpcSystem
---@param npc NpcRecord
---@param dt number
---@return boolean
function DockGlide.step(_ctx, npc, dt)
    local pilot = npc.pilot
    local glide = pilot.glide
    if not glide then return false end
    if not glide.dock.entity:isValid() then
        DockGlide.drop(npc)
        return false
    end
    glide.elapsed = glide.elapsed + dt
    local rb, v = npc.body, pilot.velocity
    local was = rb:getPos()
    if glide.path then
        -- (another order: it breaks off)
        local top = pilot:currentAction()
        if not (top and top.dock == glide.dock) then
            DockGlide.drop(npc)
            return false
        end
        local _, lining = BerthApproach.fly(rb, glide.path, glide.elapsed, glide.lining, dt)
        glide.lining = lining
    elseif glide.to then
        local from, to, turn = assert(glide.from), assert(glide.to), assert(glide.turn)
        local u = math.min(1, glide.elapsed / glide.seconds)
        local by = u * u * (3 - 2 * u)
        rb:setPos(Position(from.x + (to.x - from.x) * by, from.y + (to.y - from.y) * by, from.z + (to.z - from.z) * by))
        rb:setRot(u >= 1 and turn or rb:getRot():slerp(turn, 1 - math.exp(-1.2 * dt)))
        if u >= 1 then pilot.glide = nil end
    else
        local from, out = assert(glide.from), assert(glide.out)
        local u = math.min(1, glide.elapsed / glide.seconds)
        local by = (glide.run or 0) * u * u
        rb:setPos(Position(from.x + out.x * by, from.y + out.y * by, from.z + out.z * by))
        -- (out of a cradle it comes round once it is clear of the arms)
        if u > 0.25 then
            rb:setRot(rb:getRot():slerp(Quat.FromLookUp(out, Vec3f(0, 1, 0)), 1 - math.exp(-2.5 * dt)))
        end
        if u >= 1 then pilot.glide = nil end
    end
    if dt > 0 then
        local now = rb:getPos()
        v.x, v.y, v.z = (now.x - was.x) / dt, (now.y - was.y) / dt, (now.z - was.z) / dt
    end
    local transform = npc.entity:get(PhysicsComponents.Transform)
    if transform then transform:setPos(rb:getPos()) end
    return true
end

return DockGlide
