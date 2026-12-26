local BerthLanes = require("Modules.NPC.BerthLanes")
local BuildShapes = require("Modules.Physics.BuildShapes")
local CoreComponents = require("Modules.Core.Components")
local Entity = require("Core.ECS.Entity")
local Factions = require("Modules.NPC.Factions")
local Firepower = require("Modules.NPC.Firepower")
local NpcLifecycle = require("Modules.NPC.NpcLifecycle")
local PhysicsComponents = require("Modules.Physics.Components")
local Polities = require("Modules.NPC.Polities")
local RenderComponents = require("Modules.Rendering.Components")
local StationSieges = require("Modules.NPC.StationSieges")
local Worldbreaker = require("Modules.NPC.Worldbreaker")

--- The ships of a garrison (GarrisonSites, GarrisonModels). They lie in its
--- berths, dark, until someone it has guns for comes near or it is attacked.
--- Then they launch, a few at first and more as its hull goes, and when it is
--- quiet again they come back and lie down, each in the nearest berth that is
--- free (BerthLanes). One destroyed leaves a berth empty until another is sent
--- to take its place.
---
--- Its warships and escorts go first. A capital launches only when the foes
--- have the firepower between them (Firepower) to be worth it: a siege, or an
--- invasion.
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
---@field nextCapitalAt number
---@field countedAt number when `foes` was last counted
---@field foes number the firepower of the foes near it, all together
---@field called boolean its capitals have been called on since the alarm
---@field breaks number|nil when a station that has begun to blow up lets go of its ships

---@class (exact) GarrisonLosses
---@field count integer ships not yet replaced
---@field at number when the last was lost, or replaced

---@class (exact) GarrisonsSave
---@field losses table<string, table<string, GarrisonLosses>> by station key, and class of ship
---@field cold table<string, number> when a Worldbreaker can fire again, by station key

---@class (exact) Garrisons
---@field PLACE integer
---@field here GarrisonHere|nil
---@field losses table<string, table<string, GarrisonLosses>>
---@field reset fun()
---@field leave fun()
---@field moor fun(game: Meridian, station: Entity, key: string)
---@field job fun(npc: NpcRecord, ctx: NpcSystem): NpcAction|nil
---@field update fun(game: Meridian, dt: number)
---@field snapshot fun(): GarrisonsSave
---@field restore fun(state: GarrisonsSave|nil)
local Garrisons = { PLACE = require("Shared.Generation.StationNames").GARRISON, here = nil, losses = {} }

local WARN, PALE = { 1.0, 0.45, 0.35 }, { 0.75, 0.80, 0.85 }

-- Seconds between counts of the firepower around it
local COUNT_EVERY = 1

--- What lies in each class of berth, and who flies it (Config.game.npc.roles)
---@type table<string, { archetype: string, scale: number, role: string }>
local HULLS = {
    capital = { archetype = "capital", scale = 0.056, role = "garrisonCapital" },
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

--- How far from a station the pilots stay that are not docking (Avoidance),
--- and a little more.
---@param station Entity
---@return number
local function clearOf(station)
    local c = assert(Config.game.npc.avoidance)
    local rb = station:get(PhysicsComponents.RigidBody):getRigidBody()
    return rb:getBoundingRadius() * (1 + c.stationMargin) + c.minClearance + cfg().clear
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
    local place, turn = BerthLanes.placeOf(station, berth.spec)
    local body = BuildShapes.body(hull.mesh)
    body:setKinematic(true)
    body:setPos(place)
    body:setRot(turn)
    body:setScale(HULLS[berth.spec.class].scale)
    entity:get(PhysicsComponents.RigidBody):setRigidBody(body)
    game:addSceneEntity(entity, { addBody = true })
    berth.ship, berth.out, berth.homing = entity, nil, nil
end

--- Ships are sent to make up for the ones lost, one of each class at a time.
---@param key string
---@param class string
---@param now number
---@return integer lost how many are still missing
local function missing(key, class, now)
    local losses = Garrisons.losses[key]
    local loss = losses and losses[class]
    if not loss then return 0 end
    ---@type number
    local each = cfg().rebuild[class]
    local sent = math.floor((now - loss.at) / each)
    if sent > 0 then
        loss.count, loss.at = loss.count - sent, loss.at + sent * each
        if loss.count <= 0 then
            losses[class] = nil
            if not next(losses) then Garrisons.losses[key] = nil end
            return 0
        end
    end
    return loss.count
end

function Garrisons.reset()
    Garrisons.here, Garrisons.losses = nil, {}
    Worldbreaker.reset()
end

--- The player leaves the system (its scene goes, and the ships with it).
function Garrisons.leave()
    Garrisons.here = nil
    Worldbreaker.leave()
end

--- Put the ships in the berths of a garrison just built.
---@param game Meridian
---@param station Entity
---@param key string
function Garrisons.moor(game, station, key)
    ---@type GarrisonBerth[]
    local berths = {}
    ---@type table<string, integer>
    local gone = {}
    for class in pairs(HULLS) do gone[class] = missing(key, class, game.simTime or 0) end
    ---@type StationModelBerth[]
    local specs = station.stationBerths or {}
    for i, spec in ipairs(specs) do
        ---@type GarrisonBerth
        local berth = { spec = spec }
        berths[i] = berth
        local n = gone[spec.class] or 0
        if n > 0 then
            gone[spec.class] = n - 1
        else
            layDown(game, station, berth)
        end
    end
    Garrisons.here = { game = game, station = station, key = key, berths = berths, quietAt = -math.huge,
        alarmed = false, nextAt = 0, nextCapitalAt = 0, countedAt = -math.huge, foes = 0, called = false }
end

--- The foes near enough to launch at.
---@param here GarrisonHere
---@return Entity[]
local function foesOf(here)
    local battery = here.station.weaponBattery
    local at = here.station:get(PhysicsComponents.RigidBody):getRigidBody():getPos()
    ---@type WeaponContact[]
    local contacts = battery and battery.targetCandidates or {}
    ---@type Entity[]
    local foes = {}
    for _, contact in ipairs(contacts) do
        if contact.enabled and contact.position and apart(contact.position, at) < cfg().alarm then foes[#foes + 1] = contact.entity end
    end
    return foes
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
    return #foesOf(here) > 0
end

--- How many of its capitals the foes around it are worth.
---@param here GarrisonHere
---@param now number
---@return integer
local function capitalsWanted(here, now)
    local c = cfg().capitals
    if now - here.countedAt >= COUNT_EVERY then
        here.countedAt, here.foes = now, 0
        local power = Firepower.byShip(here.game)
        for _, foe in ipairs(foesOf(here)) do here.foes = here.foes + (power[foe.id] or 0) end
    end
    if here.foes < c.from then return 0 end
    return math.min(c.most, 1 + math.floor((here.foes - c.from) / c.each))
end

--- The ship in a berth launches.
---@param here GarrisonHere
---@param berth GarrisonBerth
---@param faction string
local function launch(here, berth, faction)
    local place, turn = BerthLanes.placeOf(here.station, berth.spec)
    local record = here.game.npcs:spawn(HULLS[berth.spec.class].role, place, math.random(1, 2 ^ 30), { faction = faction })
    if not record then return end
    if berth.ship then here.game:removeSceneEntity(berth.ship) end
    berth.ship, berth.out = nil, record
    -- (a ship is kept clear of the docks as it is spawned: this one starts in its own)
    record.body:setPos(place)
    record.body:setRot(turn)
    local dock = StationSieges.dockOf(here.game, here.station)
    if dock then
        record.pilot.glide = { dock = dock, lane = true,
            path = BerthLanes.launch(here.station, berth.spec, clearOf(here.station), record.pilot.stats.maxSpeed or 0.3), seconds = 0, elapsed = 0, lining = false }
    end
end

--- The berth a ship on its way home is to lie in: the nearest to it of its
--- class that is empty. A ship still out takes over the one it leaves.
---@param here GarrisonHere
---@param own GarrisonBerth
---@param ship NpcRecord
---@return GarrisonBerth
local function berthFor(here, own, ship)
    local from, clear = ship.body:getPos(), clearOf(here.station)
    local best, least = own, apart(from, BerthLanes.doorOf(here.station, own.spec, clear))
    for _, berth in ipairs(here.berths) do
        local free = not berth.ship and not (berth.out and berth.out.pilot.glide)
        if free and berth.spec.class == own.spec.class then
            local d = apart(from, BerthLanes.doorOf(here.station, berth.spec, clear))
            if d < least then best, least = berth, d end
        end
    end
    if best ~= own then
        own.out, own.homing, best.out, best.homing = best.out, best.homing, own.out, own.homing
    end
    return best
end

---@param here GarrisonHere
---@param berth GarrisonBerth
---@param now number
local function tend(here, berth, now)
    local ship = berth.out
    if not ship then return end
    if not NpcLifecycle:isAlive(ship) then
        berth.out, berth.homing = nil, nil
        local losses = Garrisons.losses[here.key] or {}
        local loss = losses[berth.spec.class]
        losses[berth.spec.class] = { count = (loss and loss.count or 0) + 1, at = loss and loss.at or now }
        Garrisons.losses[here.key] = losses
        return
    end
    local glide = ship.pilot.glide
    local homing = not here.alarmed or nil
    -- (one still in the station's hands goes on to the end of its lane)
    if homing ~= berth.homing and not glide then
        berth.homing = homing
        ship.pilot:clearActions(ship) -- it asks again (Garrisons.job)
    end
    if not berth.homing or glide then return end
    local from = ship.body:getPos()
    if apart(from, (BerthLanes.placeOf(here.station, berth.spec))) < 0.02 then
        here.game.npcs:remove(ship, "berthed")
        layDown(here.game, here.station, berth)
        return
    end
    local rb = here.station:get(PhysicsComponents.RigidBody):getRigidBody()
    local dock = StationSieges.dockOf(here.game, here.station)
    if not dock or apart(from, rb:getPos()) > clearOf(here.station) + cfg().home then return end
    local own = berthFor(here, berth, ship)
    ship.pilot.glide = { dock = dock, path = BerthLanes.home(ship, dock, own.spec, clearOf(here.station)), lane = true,
        seconds = 0, elapsed = 0, lining = false }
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
                -- Straight back: the station takes it from there, whichever side it is on
                local at, from = here.station:get(PhysicsComponents.RigidBody):getRigidBody():getPos(), npc.body:getPos()
                local k = clearOf(here.station) / math.max(1e-6, apart(at, from))
                return Actions.MoveTo({ x = at.x + (from.x - at.x) * k, y = at.y + (from.y - at.y) * k, z = at.z + (from.z - at.z) * k },
                    cfg().home * 0.5, "Returning to its berth")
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
---@param dt number
function Garrisons.update(game, dt)
    local here = Garrisons.here
    if not here or here.game ~= game or not here.station:isValid() then return end
    local now = game.simTime or 0
    if StationSieges.isLost(here.key) then
        -- Its ships go with it, as it bursts
        Worldbreaker.leave()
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
        here.alarmed, here.called = alarmed, false
        if alarmed then
            game:logMessage("The garrison is launching its ships.", WARN)
        else
            game:logMessage("The garrison has called its ships back.", PALE)
        end
    end
    Worldbreaker.update(game, here.station, here.key, alarmed, here.berths, dt)
    local out, capitals = 0, 0
    -- (a ship can change berths as it comes home, so the ones out are counted after)
    for _, berth in ipairs(here.berths) do tend(here, berth, now) end
    for _, berth in ipairs(here.berths) do
        if berth.out and berth.spec.class == "capital" then capitals = capitals + 1 elseif berth.out then out = out + 1 end
    end
    if not alarmed or not faction then return end
    if now >= here.nextCapitalAt and capitals < capitalsWanted(here, now) then
        for _, berth in ipairs(here.berths) do
            if berth.ship and berth.spec.class == "capital" then
                here.nextCapitalAt = now + cfg().capitals.every
                if not here.called then game:logMessage("The garrison is sending out its capital ships.", WARN) end
                here.called = true
                launch(here, berth, faction)
                return
            end
        end
    end
    if now < here.nextAt then return end
    local health = here.station:get(CoreComponents.Health)
    local hurt = health and 1 - health:getCurrentHealth() / health:getMaxHealth() or 0
    if out >= math.min(cfg().most, cfg().ships + math.floor(hurt * cfg().perHull)) then return end
    for _, berth in ipairs(here.berths) do
        if berth.ship and berth.spec.class ~= "capital" then
            here.nextAt = now + cfg().every
            launch(here, berth, faction)
            return
        end
    end
end

---@return GarrisonsSave
function Garrisons.snapshot()
    ---@type table<string, table<string, GarrisonLosses>>
    local losses = {}
    for key, lost in pairs(Garrisons.losses) do
        ---@type table<string, GarrisonLosses>
        local copy = {}
        for class, loss in pairs(lost) do copy[class] = { count = loss.count, at = loss.at } end
        losses[key] = copy
    end
    ---@type table<string, number>
    local cold = {}
    for key, at in pairs(Worldbreaker.cold) do cold[key] = at end
    return { losses = losses, cold = cold }
end

---@param state GarrisonsSave|nil
function Garrisons.restore(state)
    Garrisons.reset()
    if not state then return end
    for key, lost in pairs(state.losses) do
        ---@type table<string, GarrisonLosses>
        local copy = {}
        for class, loss in pairs(lost) do copy[class] = { count = loss.count, at = loss.at } end
        Garrisons.losses[key] = copy
    end
    for key, at in pairs(state.cold) do Worldbreaker.cold[key] = at end
end

return Garrisons
