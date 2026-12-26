local CameraManager = require("Modules.Cameras.Managers.CameraManager")
local CombatLog = require("Modules.Constructs.Systems.CombatLog")
local ConstructComponents = require("Modules.Constructs.Components")
local CoreComponents = require("Modules.Core.Components")
local Economy = require("Modules.Economy.Components")
local Entity = require("Core.ECS.Entity")
local Items = require("Shared.Registries.Items")
local ModuleTraits = require("Modules.Constructs.Systems.ModuleTraits")
local PhysicsComponents = require("Modules.Physics.Components")
local Pipelines = require("Render.Pipelines")
local Preload = require("Render.Preload")
local Primitive = require("Shared.Gen.Primitive")
local Registry = require("Core.ECS.Registry")
local RenderComponents = require("Modules.Rendering.Components")
local SceneDepth = require("Render.SceneDepth")
local Sfx = require("Shared.Audio.Sfx")
local ShipVoice = require("Shared.Audio.ShipVoice")
local StationTurn = require("Modules.NPC.StationTurn")
local ffi = require("ffi")

--- The great gun of a culverin (GarrisonModels): a remnant cannon. It takes
--- the whole shield off a capital ship at one blow, and kills most ships
--- under that. It charges for all to see, burns for a few seconds, hotter as
--- it goes on, and then is cold for minutes. Each shot burns Heliophos off the
--- station's own shelves: with none left it is silent.
---
--- The barrel is fixed: the whole station turns to bring it to bear
--- (StationTurn), on the largest foe about, large ships and capitals only. It
--- begins to charge as it comes into line, and burns everyone hostile who is
--- in the way. It is slow to turn: whoever goes round it fast enough is safe,
--- and a capital can be fitted against it (ModuleTraits.wardOf).
--- When it is quiet again it turns back to how it stood.
---@class (exact) WorldbreakerShot
---@field target Entity|nil who it was aimed at; it goes on without them
---@field t number seconds since it began to charge
---@field fired boolean
---@field tick number until it next does damage
---@field drawn Entity

---@class (exact) Worldbreaker
---@field shot WorldbreakerShot|nil
---@field station Entity|nil the one that has it
---@field rest Quat|nil how that stood before it was turned
---@field spin number how fast it is turning now (rad/s)
---@field target Entity|nil who it is turning to
---@field starved boolean it has said that it has nothing to burn
---@field fuel fun(): ItemDefinition
---@field cold table<string, number> when each can fire again, by station key
---@field reset fun()
---@field leave fun()
---@field update fun(game: Meridian, station: Entity, key: string, awake: boolean, berths: GarrisonBerth[], dt: number)
local Worldbreaker = { shot = nil, station = nil, rest = nil, spin = 0, target = nil, starved = false, cold = {} }

local NAME = "Worldbreaker"
local WARN = { 1.0, 0.45, 0.35 }
-- Seconds between one burn of its damage and the next
local TICK = 0.25
-- The quad it is drawn on: half its width, and how far it starts behind the
-- muzzle, over the bore
local WIDE, BEHIND = 9, 9
-- Seconds the beam takes to die away
local DIES = 0.5

---@return ConfigGameWorldbreaker
local function cfg() return Config.game.garrisons.worldbreaker end

--- What it burns.
---@return ItemDefinition
function Worldbreaker.fuel() return (assert(Items:getByName(cfg().fuel.item))) end

--- The station's shelves, when there is enough on them for a shot.
---@param station Entity
---@return StockComponent|nil
local function loaded(station)
    local stock = station:get(Economy.Stock)
    return stock and stock:count(Worldbreaker.fuel().id) >= cfg().fuel.units and stock or nil
end

---@type Mesh|nil
local quad
---@type Shader|nil
local shader
---@type ShaderBlockType<DrawBlockData>|nil
local DrawBlock

local function ensureAssets()
    if quad then return end
    quad = Primitive.Billboard(-1, 0, 1, 1)
    shader = Cache.Shader("billboard/axis_draw", "effect/worldbreaker_draw")
    DrawBlock = shader:blockType("DrawBlock")
end
Preload.Add(ensureAssets)

--- Where its muzzle is, the way its barrel points, and half its bore.
---@param station Entity
---@return Position at
---@return Vec3f out
---@return number bore
local function muzzleOf(station)
    local muzzle = assert(station.stationMuzzle)
    local rb = station:get(PhysicsComponents.RigidBody):getRigidBody()
    local pos, rot, scale = rb:getPos(), rb:getRot(), rb:getScale()
    local p = rot:mulV(Vec3f(muzzle.place.x * scale, muzzle.place.y * scale, muzzle.place.z * scale))
    return Position(pos.x + p.x, pos.y + p.y, pos.z + p.z), rot:mulV(muzzle.out), muzzle.bore * scale
end

--- How strong the beam is.
---@param shot WorldbreakerShot
---@return number
local function strengthOf(shot)
    local c = cfg()
    local t = shot.t - c.charge
    if t < 0 then return 0 end
    return math.min(1, t / 0.12) * math.min(1, math.max(0, (c.seconds + DIES - t) / DIES))
end

---@param station Entity
---@param shot WorldbreakerShot
---@param blendMode BlendMode
local function draw(station, shot, blendMode)
    if blendMode ~= BlendMode.Additive or not station:isValid() then return end
    ensureAssets()
    local c = cfg()
    local at, way, bore = muzzleOf(station)
    local beam, back = strengthOf(shot), bore * BEHIND
    local eye = CameraManager:getEye()
    local start = Vec3f(at.x - way.x * back - eye.x, at.y - way.y * back - eye.y, at.z - way.z * back - eye.z)
    local matrix = Matrix.LookUp(start, -way, Math.OrthoVector(way))
    local pass = Renderer:currentPass()
    ---@cast shader -nil
    ---@cast DrawBlock -nil
    ---@cast quad -nil
    pass:setPipeline(Pipelines.get(shader, Pipelines.Additive))
    SceneDepth.bind(pass, 0)
    local d = pass:alloc(DrawBlock)
    ffi.copy(d.mWorld, matrix, 64)
    local user = d.drawUser
    user[0], user[1], user[2], user[3] = shot.fired and beam or math.min(1, shot.t / c.charge), beam, math.max(0, shot.t - c.charge), back
    user[4], user[5], user[6], user[7] = bore * WIDE, c.range + back, bore, 3.7
    pass:drawMesh(quad)
end

---@param a Vec3f
---@param b Vec3f
---@return number radians
local function between(a, b) return math.acos(math.max(-1, math.min(1, a:dot(b)))) end

--- Turn the station a little towards a heading, gathering speed and losing it
--- gently.
---@param game Meridian
---@param station Entity
---@param want Quat
---@param most number how fast it may turn
---@param berths GarrisonBerth[]
---@param dt number
local function swing(game, station, want, most, berths, dt)
    local rot = station:get(PhysicsComponents.RigidBody):getRigidBody():getRot()
    local dot = math.abs(rot.x * want.x + rot.y * want.y + rot.z * want.z + rot.w * want.w)
    local off = 2 * math.acos(math.min(1, dot))
    if off < 1e-4 or dt <= 0 or StationTurn.held(station) then
        Worldbreaker.spin = 0
        return
    end
    -- (as fast as it can still stop from, so it keeps up with a ship that moves)
    local gathers = cfg().gathers
    Worldbreaker.spin = math.min(most, math.sqrt(2 * gathers * off), Worldbreaker.spin + gathers * dt)
    StationTurn.to(game, station, rot:slerp(want, math.min(1, Worldbreaker.spin * dt / off)), berths)
end

--- How the station stands with its barrel along `way`, upright.
---@param station Entity
---@param way Vec3f
---@return Quat
local function facing(station, way)
    local up = Vec3f(0, 1, 0)
    return Quat.FromLookUp(way, up) * Quat.FromLookUp(assert(station.stationMuzzle).out, up):inverse()
end

--- The foes in its reach: those the station's other guns may fire at.
---@param game Meridian
---@param station Entity
---@param at Position
---@param visit fun(foe: WeaponContact, way: Vec3f, distance: number)
local function eachFoe(game, station, at, visit)
    local battery = station.weaponBattery
    ---@type WeaponContact[]
    local contacts = battery and battery.targetCandidates or {}
    for _, foe in ipairs(contacts) do
        local p = foe.position
        if p and foe.enabled and foe.entity:isValid() and not (foe.entity == game.playerShip and game.playerDead) then
            local x, y, z = p.x - at.x, p.y - at.y, p.z - at.z
            local d = math.sqrt(x * x + y * y + z * z)
            if d > 1e-3 and d < cfg().range then visit(foe, Vec3f(x / d, y / d, z / d), d) end
        end
    end
end

--- The one worth firing at: the toughest of the capitals, or else of the
--- large ships, less what they are warded. None too steeply above it or below.
---@param game Meridian
---@param station Entity
---@return Entity|nil
local function choose(game, station)
    local at = station:get(PhysicsComponents.RigidBody):getRigidBody():getPos()
    ---@type Entity|nil, number
    local best, most = nil, 0
    eachFoe(game, station, at, function(foe, way)
        if foe.sizeClass ~= "capital" and foe.sizeClass ~= "large" or math.abs(way.y) > math.sin(cfg().tilt) then return end
        local worth = game:shipToughness(foe.entity) * (1 - ModuleTraits.wardOf(foe.entity)) * (foe.sizeClass == "capital" and 100 or 1)
        if worth > most then best, most = foe.entity, worth end
    end)
    return best
end

--- Everyone hostile in the beam burns.
---@param game Meridian
---@param station Entity
---@param t number seconds it has burned
local function burn(game, station, t)
    local c = cfg()
    local heat = c.damage * TICK * (c.kindles + 2 * (1 - c.kindles) * math.min(1, t / c.seconds))
    local at, out = muzzleOf(station)
    local WeaponClassData = require("Shared.Data.WeaponClassData")
    eachFoe(game, station, at, function(foe, way, distance)
        local off = between(way, out)
        local body = foe.entity:get(PhysicsComponents.RigidBody)
        local reach = c.width + (body and body:getRigidBody():getBoundingRadius() or 0) * 0.6
        if off > math.pi / 2 or math.sin(off) * distance > reach then return end
        local health = foe.entity:get(CoreComponents.Health)
        local own = foe.entity == game.playerShip
        if not health or health:isDestroyed() or (own and game.debugGod) then return end
        local damage = ModuleTraits.incoming(foe.entity, heat, "worldbreaker")
        local defense = foe.entity:get(ConstructComponents.Defense)
        local hull = defense and defense:applyDamage(damage, WeaponClassData.class("laser"), foe.sizeClass) or damage
        health:setCurrentHealth(health:getCurrentHealth() - hull)
        local owner = station:get(ConstructComponents.Targetable)
        CombatLog:report(station, owner and owner:getTeam() or nil, foe.entity, damage, hull, health:isDestroyed(), nil, NAME)
        local p = assert(foe.position)
        require("Modules.Constructs.Entities.ExplosionEffectEntity")(math.random(1, 2 ^ 30), {
            kind = "burst", position = Position(p.x, p.y, p.z), size = reach * 0.8, duration = 1.1, bow = -way,
            top = (math.abs(way.y) < 0.9 and Vec3f(way.z, 0, -way.x) or Vec3f(0, way.z, -way.y)):normalize(),
            tint = Vec3f(0.80, 0.74, 1.0), lightColor = Color(0.80, 0.74, 1.0, 1.0), lightIntensity = 6, lightRadius = reach * 5,
        })
    end)
end

local function stop()
    local shot = Worldbreaker.shot
    Worldbreaker.shot = nil
    if shot and shot.drawn:isValid() then Registry:destroyEntity(shot.drawn, Enums.Registry.EntityDestroyMode.DestroyChildren) end
end

function Worldbreaker.leave()
    stop()
    Worldbreaker.station, Worldbreaker.rest, Worldbreaker.target, Worldbreaker.spin = nil, nil, nil, 0
    Worldbreaker.starved = false
end

function Worldbreaker.reset()
    Worldbreaker.leave()
    Worldbreaker.cold = {}
end

---@param game Meridian
---@param station Entity
---@param target Entity
local function begin(game, station, target)
    local at, _, bore = muzzleOf(station)
    ---@type WorldbreakerShot
    local shot = {
        target = target, t = 0, fired = false, tick = 0,
        drawn = Entity.Create("WorldbreakerBeam", PhysicsComponents.Transform(),
            RenderComponents.PointLight(Color(0.72, 0.62, 1.0, 1.0), bore * 14, 0),
            RenderComponents.Render(function(_, blendMode)
                if Worldbreaker.shot then draw(station, Worldbreaker.shot, blendMode) end
            end)),
    }
    Worldbreaker.shot = shot
    assert(shot.drawn:get(PhysicsComponents.Transform)):setPos(at)
    Sfx.playSpatial("warp_charge", at, 1.0, 0.5, 0.6)
    local own = target == game.playerShip
    if own or game:isPlayerUnit(target) then
        game:alert("WORLDBREAKER", string.format("The great gun is aimed at %s. It fires in %d seconds: get out of its line.",
            own and "you" or "one of yours", cfg().charge), WARN)
        ShipVoice.play("under_attack")
    else
        game:logMessage("The garrison's Worldbreaker is charging.", WARN)
    end
end

--- Each step, for the culverin of the system the player is in.
---@param game Meridian
---@param station Entity
---@param key string
---@param awake boolean its garrison is fighting
---@param berths GarrisonBerth[]
---@param dt number
function Worldbreaker.update(game, station, key, awake, berths, dt)
    if not station.stationMuzzle then return end
    local rb = station:get(PhysicsComponents.RigidBody):getRigidBody()
    if Worldbreaker.station ~= station then
        Worldbreaker.leave()
        Worldbreaker.station, Worldbreaker.rest = station, rb:getRot()
    end
    local c, now, shot = cfg(), game.simTime or 0, Worldbreaker.shot
    -- (one that has begun to burn burns on, whatever becomes of the target)
    if not awake and not (shot and shot.fired) then
        stop()
        Worldbreaker.target = nil
        swing(game, station, assert(Worldbreaker.rest), c.turns, berths, dt)
        return
    end
    if not shot and now < (Worldbreaker.cold[key] or 0) then return end
    if not (shot and shot.fired) and not loaded(station) then
        stop()
        Worldbreaker.target = nil
        if not Worldbreaker.starved and choose(game, station) then
            Worldbreaker.starved = true
            game:logMessage(string.format("The garrison's Worldbreaker is silent: it has no %s to burn.", Worldbreaker.fuel().displayName), WARN)
        end
        return
    end
    Worldbreaker.starved = false
    if not (shot and shot.fired) then
        -- Another, if the one it was after is gone
        local health = Worldbreaker.target and Worldbreaker.target:isValid() and Worldbreaker.target:get(CoreComponents.Health)
        if not health or health:isDestroyed() then Worldbreaker.target = choose(game, station) end
    end
    local target = Worldbreaker.target
    local held = target and target:isValid() and target:get(PhysicsComponents.RigidBody)
    local off = math.huge
    if held then
        -- (along the barrel, which does not run through the middle of the station)
        local muzzle, bore = muzzleOf(station)
        local p = held:getRigidBody():getPos()
        local centre = rb:getPos()
        local ahead = (muzzle.x - centre.x) * bore.x + (muzzle.y - centre.y) * bore.y + (muzzle.z - centre.z) * bore.z
        local at = { x = muzzle.x - bore.x * ahead, y = muzzle.y - bore.y * ahead, z = muzzle.z - bore.z * ahead }
        local way = Vec3f(p.x - at.x, p.y - at.y, p.z - at.z):normalize()
        swing(game, station, facing(station, way), shot and shot.fired and c.sweeps or c.turns, berths, dt)
        local _, out = muzzleOf(station)
        off = between(way, out)
    end
    if not shot then
        if target and off < c.begins then begin(game, station, target) end
        return
    end
    -- It charges, and holds its fire until it is in line
    if not shot.fired then
        if not target then
            stop()
            return
        end
        shot.target = target
        shot.t = math.min(shot.t + dt, off < c.inLine and math.huge or c.charge - 0.01)
    else
        shot.t = shot.t + dt
    end
    local at = muzzleOf(station)
    assert(shot.drawn:get(PhysicsComponents.Transform)):setPos(at)
    local light = shot.drawn:get(RenderComponents.PointLight)
    if light then light:setIntensity(shot.fired and 26 * strengthOf(shot) or 9 * (shot.t / c.charge) ^ 2) end
    if shot.t < c.charge then return end
    if not shot.fired then
        shot.fired = true
        assert(loaded(station)):remove(Worldbreaker.fuel().id, c.fuel.units)
        Worldbreaker.cold[key] = now + c.reload
        Sfx.playSpatial("jump_transit", at, 1.4, 0.5, 0.5)
        require("Modules.Cameras.Managers.CameraImpulse").emit("jumpArrive", 1, at)
    end
    if shot.t < c.charge + c.seconds then
        shot.tick = shot.tick - dt
        if shot.tick <= 0 then
            shot.tick = shot.tick + TICK
            burn(game, station, shot.t - c.charge)
        end
    elseif shot.t > c.charge + c.seconds + DIES then
        stop()
        Worldbreaker.target = nil
    end
end

return Worldbreaker
