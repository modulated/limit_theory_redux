local BuildShapes = require("Modules.Physics.BuildShapes")
local CoreComponents = require("Modules.Core.Components")
local Entity = require("Core.ECS.Entity")
local Factions = require("Modules.NPC.Factions")
local NpcLifecycle = require("Modules.NPC.NpcLifecycle")
local PhysicsComponents = require("Modules.Physics.Components")
local Polities = require("Modules.NPC.Polities")
local RenderComponents = require("Modules.Rendering.Components")
local StationSieges = require("Modules.NPC.StationSieges")

--- The ships of a garrison (GarrisonSites, GarrisonModels). They lie in its
--- berths, dark, until someone it has guns for comes near or it is attacked.
--- Then they launch, a few at first and more as its hull goes, and when it is
--- quiet again they come back and lie down. One destroyed leaves its berth
--- empty until another is sent to take its place.
---
--- Only its warships and escorts launch: the capitals wait on navigators.
---@class (exact) GarrisonBerth
---@field spec StationModelBerth
---@field ship Entity|nil the hull that lies in it
---@field out NpcRecord|nil the same ship, flying
---@field homing boolean|nil called back

--- The garrison of the system the player is in.
---@class (exact) GarrisonHere
---@field game Meridian
---@field station Entity
---@field key string
---@field berths GarrisonBerth[]
---@field quietAt number when it was last under threat
---@field alarmed boolean
---@field nextAt number when the next ship can launch
---@field breaks number|nil when a station that has begun to blow up lets go of its ships

---@class (exact) GarrisonLosses
---@field count integer ships not yet replaced
---@field at number when the last was lost, or replaced

---@class (exact) GarrisonsSave
---@field losses table<string, GarrisonLosses> by station key

---@class (exact) Garrisons
---@field PLACE integer
---@field here GarrisonHere|nil
---@field losses table<string, GarrisonLosses>
---@field reset fun()
---@field leave fun()
---@field moor fun(game: Meridian, station: Entity, key: string)
---@field job fun(npc: NpcRecord, ctx: NpcSystem): NpcAction|nil
---@field doorOf fun(station: Entity, spec: StationModelBerth): Position
---@field update fun(game: Meridian)
---@field snapshot fun(): GarrisonsSave
---@field restore fun(state: GarrisonsSave|nil)
local Garrisons = { PLACE = require("Shared.Generation.StationNames").GARRISON, here = nil, losses = {} }

local WARN, PALE = { 1.0, 0.45, 0.35 }, { 0.75, 0.80, 0.85 }

--- What lies in each class of berth, and who flies it (Config.game.npc.roles;
--- nobody: it stays)
---@type table<string, { archetype: string, scale: number, role: string|nil }>
local HULLS = {
    capital = { archetype = "capital", scale = 0.056 },
    warship = { archetype = "titan", scale = 0.042, role = "garrisonWarship" },
    escort = { archetype = "compact", scale = 0.028, role = "garrisonEscort" },
}

---@type table<string, GeneratedShipGeometry>
local hulls = {}

---@return ConfigGameGarrisons
local function cfg() return Config.game.garrisons end

--- A hull to lie in a berth: every one of its class is the same mesh.
---@param class string
---@return GeneratedShipGeometry
local function hullOf(class)
    local hull = hulls[class]
    if not hull then
        hull = require("Shared.Gen.Models.ShipModels").build(4201, HULLS[class].archetype, { faction = Factions.Security })
        hulls[class] = hull
    end
    return hull
end

--- Where a berth is, and how a ship lies in it.
---@param station Entity
---@param spec StationModelBerth
---@return Position
---@return Quat
local function placeOf(station, spec)
    local rb = station:get(PhysicsComponents.RigidBody):getRigidBody()
    local pos, rot, scale = rb:getPos(), rb:getRot(), rb:getScale()
    local p = rot:mulV(Vec3f(spec.place.x * scale, spec.place.y * scale, spec.place.z * scale))
    return Position(pos.x + p.x, pos.y + p.y, pos.z + p.z), rot * Quat.FromLookUp(spec.out, spec.up)
end

--- How far from a station the pilots stay that are not docking (Avoidance),
--- and a little more.
---@param station Entity
---@return number
local function clearOf(station)
    local c = assert(Config.game.npc.avoidance)
    local rb = station:get(PhysicsComponents.RigidBody):getRigidBody()
    return rb:getBoundingRadius() * (1 + c.stationMargin) + c.minClearance + cfg().clear
end

--- Where a ship lines up to back into its berth: straight out from it, clear
--- of the station.
---@param station Entity
---@param spec StationModelBerth
---@return Position
function Garrisons.doorOf(station, spec)
    local centre = station:get(PhysicsComponents.RigidBody):getRigidBody():getPos()
    local berth, turn = placeOf(station, spec)
    ---@type Vec3f, number
    local out, far = assert(turn:getForward()), clearOf(station)
    local x, y, z = berth.x - centre.x, berth.y - centre.y, berth.z - centre.z
    local along = x * out.x + y * out.y + z * out.z
    local run = math.sqrt(math.max(0, along * along + far * far - x * x - y * y - z * z)) - along
    return Position(berth.x + out.x * run, berth.y + out.y * run, berth.z + out.z * run)
end

---@param a Position
---@param b Position
---@return number
local function apart(a, b)
    local x, y, z = a.x - b.x, a.y - b.y, a.z - b.z
    return math.sqrt(x * x + y * y + z * z)
end

---@param game Meridian
---@param station Entity
---@param berth GarrisonBerth
local function layDown(game, station, berth)
    local hull = hullOf(berth.spec.class)
    local entity = Entity.Create("BerthedShip", PhysicsComponents.Transform(), PhysicsComponents.RigidBody(),
        RenderComponents.Render(hull.meshes))
    local place, turn = placeOf(station, berth.spec)
    local body = BuildShapes.body(hull.mesh)
    body:setKinematic(true)
    body:setPos(place)
    body:setRot(turn)
    body:setScale(HULLS[berth.spec.class].scale)
    entity:get(PhysicsComponents.RigidBody):setRigidBody(body)
    game:addSceneEntity(entity, { addBody = true })
    berth.ship, berth.out, berth.homing = entity, nil, nil
end

--- Ships are sent to make up for the ones lost, one every `rebuild` seconds.
---@param key string
---@param now number
---@return integer lost how many are still missing
local function missing(key, now)
    local loss = Garrisons.losses[key]
    if not loss then return 0 end
    local sent = math.floor((now - loss.at) / cfg().rebuild)
    if sent > 0 then
        loss.count, loss.at = loss.count - sent, loss.at + sent * cfg().rebuild
        if loss.count <= 0 then
            Garrisons.losses[key] = nil
            return 0
        end
    end
    return loss.count
end

function Garrisons.reset()
    Garrisons.here, Garrisons.losses = nil, {}
end

--- The player leaves the system (its scene goes, and the ships with it).
function Garrisons.leave() Garrisons.here = nil end

--- Put the ships in the berths of a garrison just built.
---@param game Meridian
---@param station Entity
---@param key string
function Garrisons.moor(game, station, key)
    ---@type GarrisonBerth[]
    local berths = {}
    local gone = missing(key, game.simTime or 0)
    ---@type StationModelBerth[]
    local specs = station.stationBerths or {}
    for i, spec in ipairs(specs) do
        ---@type GarrisonBerth
        local berth = { spec = spec }
        berths[i] = berth
        if HULLS[spec.class].role and gone > 0 then
            gone = gone - 1
        else
            layDown(game, station, berth)
        end
    end
    Garrisons.here = { game = game, station = station, key = key, berths = berths, quietAt = -math.huge, alarmed = false, nextAt = 0 }
end

--- Whether there is someone for its ships to fight.
---@param here GarrisonHere
---@param now number
---@return boolean
local function threatened(here, now)
    local watch = StationSieges.watched[here.station]
    if watch and now - watch.hitAt < cfg().calm then return true end
    local siege = StationSieges.siege
    if siege and siege.records and #siege.records > 0 then return true end
    local battery = here.station.weaponBattery
    local at = here.station:get(PhysicsComponents.RigidBody):getRigidBody():getPos()
    ---@type WeaponContact[]
    local contacts = battery and battery.targetCandidates or {}
    for _, contact in ipairs(contacts) do
        local p = contact.position
        if contact.enabled and p then
            local x, y, z = p.x - at.x, p.y - at.y, p.z - at.z
            if x * x + y * y + z * z < cfg().alarm * cfg().alarm then return true end
        end
    end
    return false
end

--- The ship in a berth launches.
---@param here GarrisonHere
---@param berth GarrisonBerth
---@param role string
---@param faction string
local function launch(here, berth, role, faction)
    local place, turn = placeOf(here.station, berth.spec)
    local record = here.game.npcs:spawn(role, place, math.random(1, 2 ^ 30), { faction = faction })
    if not record then return end
    if berth.ship then here.game:removeSceneEntity(berth.ship) end
    berth.ship, berth.out = nil, record
    -- (a ship is kept clear of the docks as it is spawned: this one starts in its own)
    record.body:setPos(place)
    record.body:setRot(turn)
    local dock = StationSieges.dockOf(here.game, here.station)
    if dock then
        record.pilot.glide = { dock = dock, from = place, out = turn:getForward(), run = cfg().run, seconds = cfg().seconds,
            elapsed = 0, lining = false }
    end
end

---@param here GarrisonHere
---@param berth GarrisonBerth
---@param now number
local function tend(here, berth, now)
    local ship = berth.out
    if not ship then return end
    if not NpcLifecycle:isAlive(ship) then
        berth.out, berth.homing = nil, nil
        local loss = Garrisons.losses[here.key]
        Garrisons.losses[here.key] = { count = (loss and loss.count or 0) + 1, at = loss and loss.at or now }
        return
    end
    local homing = not here.alarmed or nil
    if homing ~= berth.homing then
        berth.homing = homing
        ship.pilot:clearActions(ship) -- it asks again (Garrisons.job)
        ship.pilot.glide = nil
    end
    if not berth.homing then return end
    if ship.pilot.glide then return end
    local place, turn = placeOf(here.station, berth.spec)
    local from = ship.body:getPos()
    if apart(from, place) < 0.05 then
        here.game.npcs:remove(ship, "berthed")
        layDown(here.game, here.station, berth)
    elseif apart(from, Garrisons.doorOf(here.station, berth.spec)) < cfg().home then
        local dock = StationSieges.dockOf(here.game, here.station)
        if dock then
            ship.pilot.glide = { dock = dock, from = from, to = place, turn = turn, seconds = cfg().backing, elapsed = 0,
                lining = false }
        end
    end
end

--- Where a ship of the garrison goes (Think); nil for one that is not.
---@param npc NpcRecord
---@param ctx NpcSystem
---@return NpcAction|nil
function Garrisons.job(npc, ctx)
    local here = Garrisons.here
    if not here or not here.station:isValid() then return nil end
    for _, berth in ipairs(here.berths) do
        if berth.out == npc then
            local Actions = require("Modules.NPC.Actions")
            if berth.homing then
                local door = Garrisons.doorOf(here.station, berth.spec)
                return Actions.MoveTo({ x = door.x, y = door.y, z = door.z }, cfg().home * 0.5, "Returning to its berth")
            end
            local foe = ctx:findHostile(npc, cfg().alarm)
            if foe then return Actions.Attack(foe, { entity = here.station, distance = cfg().alarm }) end
            local rb = here.station:get(PhysicsComponents.RigidBody):getRigidBody()
            local at = rb:getPos()
            return Actions.Orbit({ x = at.x, y = at.y, z = at.z }, clearOf(here.station) + cfg().standoff, 60, 5, "Defending the garrison")
        end
    end
    return nil
end

--- Each step.
---@param game Meridian
function Garrisons.update(game)
    local here = Garrisons.here
    if not here or here.game ~= game or not here.station:isValid() then return end
    local now = game.simTime or 0
    if StationSieges.isLost(here.key) then
        -- Its ships go with it, as it bursts
        here.breaks = here.breaks or now + Config.weapons.deathBlast.critical.opens
        if now >= here.breaks then
            for _, berth in ipairs(here.berths) do
                if berth.ship then game:removeSceneEntity(berth.ship) end
            end
            Garrisons.here = nil
        end
        return
    end
    if threatened(here, now) then here.quietAt = now end
    local owner = Polities:ownerOf(game.currentSystemId or 1)
    local faction = owner and owner.kind == Factions.Security and owner.id or nil
    local alarmed = now - here.quietAt < cfg().calm and faction ~= nil and StationSieges.closedFor(here.key, now) == nil
    if alarmed ~= here.alarmed then
        here.alarmed = alarmed
        if alarmed then
            game:logMessage("The garrison is launching its ships.", WARN)
        else
            game:logMessage("The garrison has called its ships back.", PALE)
        end
    end
    local out = 0
    for _, berth in ipairs(here.berths) do
        tend(here, berth, now)
        if berth.out then out = out + 1 end
    end
    if not alarmed or not faction or now < here.nextAt then return end
    local health = here.station:get(CoreComponents.Health)
    local hurt = health and 1 - health:getCurrentHealth() / health:getMaxHealth() or 0
    if out >= math.min(cfg().most, cfg().ships + math.floor(hurt * cfg().perHull)) then return end
    for _, berth in ipairs(here.berths) do
        local role = HULLS[berth.spec.class].role
        if berth.ship and role then
            here.nextAt = now + cfg().every
            launch(here, berth, role, faction)
            return
        end
    end
end

---@return GarrisonsSave
function Garrisons.snapshot()
    ---@type table<string, GarrisonLosses>
    local losses = {}
    for key, loss in pairs(Garrisons.losses) do losses[key] = { count = loss.count, at = loss.at } end
    return { losses = losses }
end

---@param state GarrisonsSave|nil
function Garrisons.restore(state)
    Garrisons.reset()
    if not state then return end
    for key, loss in pairs(state.losses) do
        Garrisons.losses[key] = { count = math.floor(tonumber(loss.count) or 0), at = tonumber(loss.at) or 0 }
    end
end

return Garrisons
