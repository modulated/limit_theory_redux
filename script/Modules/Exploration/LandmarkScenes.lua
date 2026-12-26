local LandmarkModels = require("Shared.Gen.Models.LandmarkModels")
local PhysicalEntity = require("Modules.PhysicalEntity")
local PhysicsComponents = require("Modules.Physics.Components")
local Registry = require("Core.ECS.Registry")
local RenderingComponents = require("Modules.Rendering.Components")

--- What stands at the hidden places (Managers/Landmarks), and what it does.
--- A scene is there only while the player is near; it is built a step a
--- frame, so coming up on one never stops the game.
---@class (exact) LandmarkScenes
---@field new fun(place: Landmark, game: Meridian): LandmarkScene
---@field builders table<string, LandmarkBuilder>
local LandmarkScenes = {}

--- Set up a scene: queue its steps (`scene:later`), and return what it does
--- each frame, if anything.
---@alias LandmarkBuilder fun(scene: LandmarkScene, rng: RNG, game: Meridian): LandmarkStep|nil
---@alias LandmarkStep fun(game: Meridian, dt: number, d: number)

--- Something standing in a scene.
---@class (exact) LandmarkPart
---@field entity Entity
---@field body RigidBody
---@field x number off the place's middle
---@field y number
---@field z number
---@field inWorld boolean ships can run into it
---@field light PointLightComponent|nil

---@class (exact) LandmarkPartOpts
---@field at number[]|nil { x, y, z } off the place's middle
---@field scale number|nil
---@field rot Quat|nil
---@field solid boolean|nil ships can run into it
---@field light { color: number[], radius: number, power: number, flood: number|nil }|nil

---@class (exact) LandmarkScene
---@field place Landmark
---@field world Physics|nil
---@field parts LandmarkPart[]
---@field steps (fun())[] what is still to be built
---@field act LandmarkStep|nil
---@field __index LandmarkScene|nil
local Scene = {}
Scene.__index = Scene

-- How much more than an engine's glow the lights here may light a hull: there
-- is little else to see it by this far out
local LAMPLIGHT = 12

local UP = { 0, 1, 0 }

--- The way a hull at rest faces, its nose along (x, y, z).
---@param x number
---@param y number
---@param z number
---@return Quat
local function facing(x, y, z)
    return Quat.FromLook(Vec3f(x, y, z), Vec3f(UP[1], UP[2], UP[3]))
end

---@param x number
---@param y number
---@param z number
---@param angle number
---@return Quat
local function turned(x, y, z, angle)
    local n = math.sqrt(x * x + y * y + z * z)
    return Quat.FromAxisAngle(Vec3f(x / n, y / n, z / n), angle)
end

---@param rng RNG
---@return Quat
local function anyWay(rng)
    return turned(rng:getGaussian(), rng:getGaussian(), rng:getGaussian() + 1e-3, rng:getUniform() * 2 * math.pi)
end

--- Do this in a frame of its own.
---@param step fun()
function Scene:later(step)
    self.steps[#self.steps + 1] = step
end

---@param meshes MeshWithMaterial[]
---@param opts LandmarkPartOpts
---@return LandmarkPart
function Scene:add(meshes, opts)
    ---@type Component[]
    local comps = { PhysicsComponents.RigidBody(), RenderingComponents.Render(meshes) }
    local glow = opts.light
    ---@type PointLightComponent|nil
    local light = nil
    if glow then
        light = RenderingComponents.PointLight(Color(glow.color[1], glow.color[2], glow.color[3], 1), glow.radius, glow.power)
        light.flood = glow.flood or LAMPLIGHT
        comps[3] = light
    end
    local entity = PhysicalEntity("LandmarkPart", self.place.seed + #self.parts, unpack(comps))
    local body = RigidBody.CreateSphere()
    body:setKinematic(true)
    body:setCollidable(opts.solid == true)
    body:setScale(opts.scale or 1)
    assert(entity:get(PhysicsComponents.RigidBody)):setRigidBody(body)
    assert(entity:get(PhysicsComponents.Transform)):setScale(opts.scale or 1)
    local at = opts.at or { 0, 0, 0 }
    ---@type LandmarkPart
    local part = { entity = entity, body = body, x = at[1], y = at[2], z = at[3], inWorld = false, light = light }
    self.parts[#self.parts + 1] = part
    self:move(part, at[1], at[2], at[3])
    if opts.rot then self:turn(part, opts.rot) end
    if opts.solid and self.world then
        self.world:addRigidBody(body)
        part.inWorld = true
    end
    return part
end

---@param part LandmarkPart
---@param x number off the place's middle
---@param y number
---@param z number
function Scene:move(part, x, y, z)
    part.x, part.y, part.z = x, y, z
    local p = self.place.position
    local pos = Position(p.x + x, p.y + y, p.z + z)
    part.body:setPos(pos)
    assert(part.entity:get(PhysicsComponents.Transform)):setPos(pos)
end

---@param part LandmarkPart
---@param rot Quat
function Scene:turn(part, rot)
    part.body:setRot(rot)
    assert(part.entity:get(PhysicsComponents.Transform)):setRot(rot)
end

---@param game Meridian
---@param dt number
---@param d number how far off its middle the player is
function Scene:update(game, dt, d)
    local step = self.steps[1]
    if step then
        table.remove(self.steps, 1)
        step()
    elseif self.act then
        self.act(game, dt, d)
    end
end

function Scene:clear()
    for _, part in ipairs(self.parts) do
        if part.inWorld and self.world then self.world:removeRigidBody(part.body) end
        if part.entity:isValid() then
            Registry:destroyEntity(part.entity, Enums.Registry.EntityDestroyMode.DestroyChildren)
        end
    end
    self.parts, self.steps, self.act = {}, {}, nil
end

---@param place Landmark
---@param game Meridian
---@return LandmarkScene
function LandmarkScenes.new(place, game)
    ---@type LandmarkScene
    local scene = setmetatable({ place = place, world = game.world, parts = {}, steps = {} }, Scene)
    local build = LandmarkScenes.builders[place.def.id]
    if build then
        scene.act = build(scene, RNG.Create(place.seed), game)
    else
        Log.Warn("LandmarkScenes: nothing stands at '%s'", place.def.id)
    end
    return scene
end

--- A glow with nothing to show for it, so that what stands here can be seen
--- this far from the star.
---@param x number
---@param y number
---@param z number
---@param radius number
---@param power number
function Scene:glow(x, y, z, radius, power)
    self:add({}, { at = { x, y, z }, light = { color = { 0.80, 0.88, 1.0 }, radius = radius, power = power, flood = 3 * LAMPLIGHT } })
end

------------------------------------------------------------------------------
-- What several of them use

--- How fast the player's ship is going, game units a second.
---@param game Meridian
---@return number
local function speedOf(game)
    local cmp = game.playerShip and game.playerShip:get(PhysicsComponents.RigidBody)
    local body = cmp and cmp:getRigidBody()
    return body and body:getSpeed() or 0
end

--- The player's ship from the place's middle.
---@param scene LandmarkScene
---@param game Meridian
---@return number, number, number
local function shipFrom(scene, game)
    local s, p = game:shipPosition(), scene.place.position
    if not s then return 0, 0, 0 end
    return s.x - p.x, s.y - p.y, s.z - p.z
end

--- Whether a point is anywhere in the player's view.
---@param scene LandmarkScene
---@param x number off the place's middle
---@param y number
---@param z number
---@return boolean
local function inView(scene, x, y, z)
    local CameraManager = require("Modules.Cameras.Managers.CameraManager")
    local cam = CameraManager:getActiveCameraEntity()
    local t = cam and cam:get(PhysicsComponents.Transform)
    if not t then return true end
    local c, p, f = t:getPos(), scene.place.position, CameraManager:getViewRot():getForward()
    local dx, dy, dz = p.x + x - c.x, p.y + y - c.y, p.z + z - c.z
    local d = math.sqrt(dx * dx + dy * dy + dz * dz)
    return d < 1e-6 or (dx * f.x + dy * f.y + dz * f.z) / d > 0.45
end

---@param e number 0..1
---@return number
local function ease(e)
    e = math.max(0, math.min(1, e))
    return e * e * (3 - 2 * e)
end

---@param archetype string
---@param way integer
---@param seed integer
---@return MeshWithMaterial[]
local function wreckOf(archetype, way, seed)
    return require("Shared.Gen.Models.HullWreck").build(LandmarkModels.coldHull(archetype, way), seed)
end

------------------------------------------------------------------------------
-- The places

---@type table<string, LandmarkBuilder>
LandmarkScenes.builders = {}

--- Forty hulls of every kind in a perfect ring, noses to the middle.
---@param scene LandmarkScene
---@param rng RNG
function LandmarkScenes.builders.longTable(scene, rng)
    local KINDS = {
        { "fighter", 0.0150 }, { "trader", 0.0140 }, { "medium", 0.0150 }, { "miner", 0.0150 },
        { "compact", 0.0150 }, { "large", 0.0150 }, { "worker", 0.0165 }, { "phoenix", 0.0140 },
    }
    local RADIUS, COUNT = 0.52, 40
    scene:later(function() scene:glow(0, 0.12, 0, 0.9, 2) end)
    for k, kind in ipairs(KINDS) do
        local archetype, scale = kind[1], kind[2]
        assert(type(archetype) == "string" and type(scale) == "number")
        local way = rng:getInt(1, 1000)
        scene:later(function()
            local meshes = LandmarkModels.coldHull(archetype, way)
            for i = k - 1, COUNT - 1, #KINDS do
                local a = i / COUNT * 2 * math.pi
                local x, z = math.cos(a), math.sin(a)
                scene:add(meshes, { at = { x * RADIUS, 0, z * RADIUS }, scale = scale, rot = facing(-x, 0, -z), solid = true })
            end
        end)
    end
end

--- A station like any other, every window of it lit.
---@param scene LandmarkScene
---@param rng RNG
function LandmarkScenes.builders.litHouse(scene, rng)
    local seed = rng:getInt(1, 100000)
    scene:later(function()
        local StationModels = require("Shared.Gen.Models.StationModels")
        local model = StationModels.generate(seed, { archetype = "tradeHub", family = "skyline" })
        scene:add(LandmarkModels.lit(model.meshes), { scale = 0.55, solid = true,
            light = { color = { 1.0, 0.78, 0.46 }, radius = 1.6, power = 1.2 } })
    end)
end

--- The Vesperate's first house, and a hatch that came away.
---@param scene LandmarkScene
---@param rng RNG
function LandmarkScenes.builders.firstHouse(scene, rng)
    scene:later(function()
        scene:add(LandmarkModels.firstHouse(rng), { scale = 0.2, rot = turned(1, 0, 0.35, 0.3), solid = true })
        local cover = LandmarkModels.hatchCover()
        scene:add(cover, { scale = 0.2, at = { 0.27, 0.07, 0.12 }, rot = turned(0.3, 0.2, 1, 1.1) })
    end)
end

--- Small ships in a line. Whoever stops at its end is in it: a little later
--- the whole line moves up by one.
---@param scene LandmarkScene
---@param rng RNG
---@return LandmarkStep
function LandmarkScenes.builders.queue(scene, rng)
    local KINDS = { "fighter", "drone", "miner", "compact", "worker" }
    local COUNT, GAP, WAIT, MOVE = 15, 0.095, 3.0, 5.0
    local angle = rng:getUniform() * 2 * math.pi
    local x, z = math.cos(angle), math.sin(angle)
    ---@type LandmarkPart[], LandmarkPart[]
    local line, lamps = {}, {}
    local ways = rng:getInt(1, 1000)
    ---@param i integer
    ---@param along number how far the line has moved up
    ---@return number
    local function spot(i, along) return (COUNT / 2 - i) * GAP + along end
    for i = 1, COUNT do
        local kind = KINDS[rng:getInt(1, #KINDS)]
        local off, scale = rng:getUniformRange(-0.004, 0.004), rng:getUniformRange(0.0085, 0.0115)
        scene:later(function()
            line[i] = scene:add(LandmarkModels.coldHull(kind, ways), {
                at = { x * spot(i, 0), off, z * spot(i, 0) }, scale = scale, rot = facing(x, 0, z), solid = true })
            -- A running light over its back, as in any line of traffic
            lamps[i] = scene:add(LandmarkModels.lamp(), { at = { x * (spot(i, 0) - 0.012), 0.022, z * (spot(i, 0) - 0.012) },
                scale = 0.0065, light = { color = { 1.0, 0.76, 0.46 }, radius = 0.12, power = 0.6 } })
        end)
    end
    local along, from, moving, waited = 0, 0, 0, 0
    ---@param game Meridian
    ---@param dt number
    return function(game, dt)
        if moving > 0 then
            moving = math.max(0, moving - dt)
            along = from + GAP * ease(1 - moving / MOVE)
            for i, part in ipairs(line) do scene:move(part, x * spot(i, along), part.y, z * spot(i, along)) end
            for i, lamp in ipairs(lamps) do
                scene:move(lamp, x * (spot(i, along) - 0.012), lamp.y, z * (spot(i, along) - 0.012))
            end
            return
        end
        -- The next place in the line: behind the last ship
        local tail = spot(COUNT + 1, along)
        local sx, sy, sz = shipFrom(scene, game)
        local dx, dy, dz = sx - x * tail, sy, sz - z * tail
        local near = dx * dx + dy * dy + dz * dz < (1.6 * GAP) ^ 2
        waited = near and speedOf(game) < 0.01 and waited + dt or 0
        if waited >= WAIT then waited, from, moving = 0, along, MOVE end
    end
end

--- A hauler with its hold burst, and the letters that were in it.
---@param scene LandmarkScene
---@param rng RNG
---@return LandmarkStep
function LandmarkScenes.builders.letterBarge(scene, rng)
    local seed = rng:getInt(1, 1000)
    scene:later(function()
        scene:add(wreckOf("trader", 3, seed), { scale = 0.026, at = { 0, 0, 0.16 }, rot = facing(0.35, 0.1, 1), solid = true })
    end)
    ---@type LandmarkPart[]
    local clouds = {}
    for i = 1, 4 do
        scene:later(function()
            clouds[i] = scene:add(LandmarkModels.sheets(rng, 1500), { scale = 0.3 })
        end)
    end
    -- Each part of the cloud rocks its own way, so its sheets keep catching the light
    ---@type number
    local t = rng:getUniform() * 100
    ---@param _ Meridian
    ---@param dt number
    return function(_, dt)
        t = t + dt
        for i, cloud in ipairs(clouds) do
            local a = 0.10 * math.sin(t * (0.05 + 0.011 * i) + i * 1.7)
            scene:turn(cloud, turned(0.3 * i - 0.7, 1, 0.5 - 0.2 * i, a))
            scene:move(cloud, 0, 0.004 * math.sin(t * 0.13 + i), 0)
        end
    end
end

--- The wreck of the player's own ship, a hundred years old.
---@param scene LandmarkScene
---@param rng RNG
---@param game Meridian
function LandmarkScenes.builders.twin(scene, rng, game)
    local ship = game.playerShip
    local parts = ship and ship._baseRenderMeshes
    local cmp = ship and ship:get(PhysicsComponents.RigidBody)
    local body = cmp and cmp:getRigidBody()
    local scale = body and body:getScale() or 0.015
    scene:later(function()
        local HullWreck = require("Shared.Gen.Models.HullWreck")
        local meshes = parts and HullWreck.build(parts, 4409) or wreckOf("fighter", 1, 4409)
        scene:add(meshes, { scale = scale, rot = turned(0.4, 1, 0.2, 0.7), solid = true })
    end)
    scene:later(function()
        scene:glow(scale * 3, scale * 6, scale * 4, 0.3, 2)
        scene:add(LandmarkModels.plate(rng), { scale = scale * 1.2, at = { scale * 3.4, scale * 0.8, -scale }, rot = anyWay(rng) })
    end)
end

--- A pod with one chair in it. It sends, its light keeping time, until
--- somebody comes: then nothing. It starts again once they have left.
---@param scene LandmarkScene
---@param rng RNG
---@param game Meridian
---@return LandmarkStep
function LandmarkScenes.builders.emptyChair(scene, rng, game)
    local HUSH, WAKE = 0.9, 4.0
    -- Its open side, which is its back as a hull goes, is to the star, so the
    -- chair can be seen
    local star = game.starEntity and game.starEntity:get(PhysicsComponents.Transform)
    local p, s = scene.place.position, star and star:getPos() or Position(0, 0, 0)
    local dx, dy, dz = p.x - s.x, p.y - s.y, p.z - s.z
    local far = math.max(1, math.sqrt(dx * dx + dy * dy + dz * dz))
    local tilt = facing(dx / far, dy / far + 0.12, dz / far)
    ---@type LandmarkPart|nil
    local lamp = nil
    scene:later(function()
        scene:add(LandmarkModels.pod(), { scale = 0.045, rot = tilt, solid = true })
        -- The light over the seat has never gone out
        scene:add({}, { at = { -dx / far * 0.014, 0.012, -dz / far * 0.014 },
            light = { color = { 1.0, 0.86, 0.66 }, radius = 0.045, power = 0.5 } })
        lamp = scene:add(LandmarkModels.lamp(), { scale = 0.012, at = { 0, 0.046, 0.012 },
            light = { color = { 1.0, 0.74, 0.40 }, radius = 0.25, power = 3 } })
    end)
    ---@type number, boolean, number
    local t, quiet, level = rng:getUniform() * 10, false, 1
    ---@param _ Meridian
    ---@param dt number
    ---@param d number away from its middle
    return function(_, dt, d)
        t = t + dt
        if d < HUSH then quiet = true elseif d > WAKE then quiet = false end
        scene.place.quiet = quiet
        level = math.max(0, math.min(1, level + (quiet and -dt or dt) * 0.8))
        -- Three short, one long, and a wait
        local beat = t % 4.2
        local on = beat < 0.18 or (beat > 0.42 and beat < 0.60) or (beat > 0.84 and beat < 1.02) or (beat > 1.26 and beat < 2.0)
        if lamp and lamp.light then
            lamp.light:setIntensity(on and 3 * level or 0)
            lamp.body:setScale(on and level > 0.05 and 0.012 or 0.0001)
            assert(lamp.entity:get(PhysicsComponents.Transform)):setScale(on and level > 0.05 and 0.012 or 0.0001)
        end
    end
end

--- A Proctor's ship on a line to something far too small to have fought it.
---@param scene LandmarkScene
---@param rng RNG
function LandmarkScenes.builders.twoLamps(scene, rng)
    local warm = { color = { 1.0, 0.70, 0.36 }, radius = 0.3, power = 2.6 }
    local seed = rng:getInt(1, 1000)
    scene:later(function()
        scene:add(LandmarkModels.coldHull("medium", 11), { scale = 0.024, at = { -0.075, 0, 0 }, rot = facing(0.25, 0, 1), solid = true })
        scene:add(LandmarkModels.lamp(), { scale = 0.016, at = { -0.052, 0.028, 0.02 }, light = warm })
    end)
    scene:later(function()
        scene:add(wreckOf("drone", 5, seed), { scale = 0.010, at = { 0.085, -0.012, 0.012 }, rot = facing(-0.3, 0.2, 1), solid = true })
        scene:add(LandmarkModels.lamp(), { scale = 0.012, at = { 0.082, 0.008, 0.012 }, light = warm })
        scene:add(LandmarkModels.cable(1), { scale = 0.118, at = { -0.044, 0.002, 0.006 }, rot = facing(-0.118, 0.012, -0.006) })
    end)
end

--- A wreck and its loose plates. Whenever nobody is looking, one of them
--- has found its way to where it thinks it belongs.
---@param scene LandmarkScene
---@param rng RNG
---@return LandmarkStep
function LandmarkScenes.builders.mender(scene, rng)
    local SCALE, PLATES = 0.028, 12
    ---@type { part: LandmarkPart, homes: number[][], rots: Quat[], at: integer }[]
    local plates = {}
    local seed = rng:getInt(1, 1000)
    scene:later(function()
        scene:add(wreckOf("large", 7, seed), { scale = SCALE, rot = facing(0.2, 0.1, 1), solid = true })
        scene:glow(0.1, 0.16, 0.05, 0.5, 2)
    end)
    for i = 1, PLATES do
        scene:later(function()
            ---@type number[][]
            local homes = {}
            ---@type Quat[]
            local rots = {}
            for k = 1, 5 do
                -- The first is adrift; the rest are on the hull, more or less
                local a, along = rng:getUniform() * 2 * math.pi, rng:getUniformRange(-0.42, 0.42) * 5.6
                local r = k == 1 and rng:getUniformRange(2.4, 4.4) or rng:getUniformRange(0.75, 1.05)
                homes[k] = { math.cos(a) * r * SCALE, math.sin(a) * r * 0.7 * SCALE, along * SCALE }
                rots[k] = k == 1 and anyWay(rng) or turned(0, 0, 1, a - math.pi / 2 + rng:getUniformRange(-0.35, 0.35))
            end
            local part = scene:add(LandmarkModels.plate(rng), { scale = SCALE * 0.95, at = homes[1], rot = rots[1] })
            plates[i] = { part = part, homes = homes, rots = rots, at = 1 }
        end)
    end
    ---@type number, number
    local turn, away = 0, 0
    ---@param _ Meridian
    ---@param dt number
    ---@param d number away from its middle
    return function(_, dt, d)
        if d > 6 or #plates == 0 then return end
        away = inView(scene, 0, 0, 0) and 0 or away + dt
        -- Once for each time they look away
        if away >= 0.6 and away - dt < 0.6 then
            turn = turn % #plates + 1
            local plate = plates[turn]
            plate.at = plate.at % #plate.homes + 1
            local to = plate.homes[plate.at]
            scene:move(plate.part, to[1], to[2], to[3])
            scene:turn(plate.part, plate.rots[plate.at])
        end
    end
end

--- A ball of nothing, and the belt that keeps out of it.
---@param scene LandmarkScene
---@param rng RNG
---@return LandmarkStep
function LandmarkScenes.builders.hollow(scene, rng)
    local RADIUS = 0.6
    ---@type LandmarkPart[]
    local dust = {}
    for i = 1, 2 do
        scene:later(function()
            dust[i] = scene:add(LandmarkModels.gravel(rng, 5000), { scale = RADIUS })
        end)
    end
    for _ = 1, 9 do
        scene:later(function()
            local AsteroidMeshPool = require("Modules.CelestialObjects.Systems.AsteroidMeshPool")
            for _ = 1, 10 do
                local mesh = AsteroidMeshPool:getLod(rng:getInt(1, math.max(1, AsteroidMeshPool:getSize())), 0)
                if not mesh then return end
                local material = require("Shared.Registries.Materials").Asteroid:instance()
                material:params().tintSeed = rng:getUniform()
                material:commit()
                local size = 0.012 + 0.075 * rng:getUniform() ^ 2.6
                local rise = math.max(-0.95, math.min(0.95, rng:getGaussian() * 0.5))
                local a, flat = rng:getUniform() * 2 * math.pi, math.sqrt(1 - rise * rise)
                local r = RADIUS + size * 1.4 + 0.5 * rng:getUniform() ^ 2
                scene:add({ { mesh = mesh, material = material } }, { scale = size, rot = anyWay(rng), solid = true,
                    at = { math.cos(a) * flat * r, rise * r, math.sin(a) * flat * r } })
            end
        end)
    end
    ---@type number
    local t = 0
    ---@param _ Meridian
    ---@param dt number
    return function(_, dt)
        t = t + dt
        for i, part in ipairs(dust) do scene:turn(part, turned(0.06, 1, 0.04, t * (i == 1 and 0.004 or 0.0065))) end
    end
end

return LandmarkScenes
