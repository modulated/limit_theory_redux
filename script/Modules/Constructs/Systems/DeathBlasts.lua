---How ships and stations go: which way each one does, and playing it out.
---
---A blast takes the place of what was destroyed (`begin`). It draws the hull
---where it was while charges go off on it, then its real pieces (HullWreck)
---thrown apart, with the main explosion between, its sounds and its shaking of
---the camera, each in its time (Config.weapons.deathBlast). The entity itself
---is not touched, save a station's: whoever owns it hides or removes it.
---
---A ship that leaves a wreck to salvage gives it to its blast (`leave`), whose
---pieces then come to rest as that wreck, which only shows from then on.
---Pieces of any other ship fly off and burn out; a station's stay.
local Registry = require("Core.ECS.Registry")
local Entity = require("Core.ECS.Entity")
local PhysicsComponents = require("Modules.Physics.Components")
local RenderingComponents = require("Modules.Rendering.Components")
local ExplosionEffectEntity = require("Modules.Constructs.Entities.ExplosionEffectEntity")
local ExplosionEffectComponent = require("Modules.Constructs.Components.ExplosionEffectComponent")
local CameraImpulse = require("Modules.Cameras.Managers.CameraImpulse")
local HullWreck = require("Shared.Gen.Models.HullWreck")
local Sfx = require("Shared.Audio.Sfx")

--- A piece in flight. Its middle is in the hull's own units.
---@class (exact) BlastPiece
---@field entity Entity
---@field body RigidBody
---@field section WreckSection
---@field part BlastPart
---@field ox number where it is thrown (when it is not to rest as a wreck)
---@field oy number
---@field oz number
---@field axis Vec3f what it spins about
---@field spin number
---@field fire Entity|nil the flames off it

--- Something that breaks up as one: a ship, a station, a station's ring.
---@class (exact) BlastPart
---@field parts MeshWithMaterial[]
---@field style WreckStyle
---@field body RigidBody|nil where it is, if it goes on moving by itself
---@field shown Entity|nil what draws it, hidden once it is in pieces

---@class (exact) BlastHit
---@field at number
---@field x number where, in the hull's own units
---@field y number
---@field z number
---@field out Vec3f outwards, in the hull's own frame
---@field size number

---@class (exact) DeathBlast
---@field of Entity what was destroyed
---@field kind BlastKind
---@field spec ConfigDeathBlast
---@field sizeClass string
---@field station boolean
---@field frozen boolean its clock stands (the showcase)
---@field age number
---@field seed integer
---@field rng RNG
---@field pos Position
---@field rot Quat
---@field scale number the hull's units, in the world's
---@field half number the hull's half-length, in the world's units
---@field size number the main blast's
---@field vx number what is left of its way
---@field vy number
---@field vz number
---@field husk Entity|nil the hull while it is whole
---@field huskBody RigidBody|nil
---@field parts BlastPart[]
---@field open boolean its pieces are out
---@field alight boolean and trail fire
---@field pieces BlastPiece[]
---@field hits BlastHit[]
---@field nextHit integer
---@field nextBoom integer
---@field main Entity|nil
---@field riders { entity: Entity, x: number, y: number, z: number }[] effects that go with the hull
---@field hulk SalvageHulk|nil the wreck its pieces come to rest as
---@field wreck MeshWithMaterial[]|nil

---@class (exact) DeathBlasts
---@field live DeathBlast[]
---@field ruins Entity[] what is left of stations, till the system is left
---@field kindOf fun(entity: Entity, sizeClass: string): BlastKind
---@field styleOf fun(entity: Entity, sizeClass: string): WreckStyle
---@field begin fun(entity: Entity, sizeClass: string, seed: integer, velocity: Vec3f|nil, kind: BlastKind|nil): DeathBlast|nil
---@field watchFor fun(ship: Entity): number
---@field leave fun(blast: DeathBlast, hulk: SalvageHulk)
---@field place fun(blast: DeathBlast)
---@field update fun(dt: number)
---@field clear fun()
---@field freeze fun(blast: DeathBlast, frozen: boolean)
local DeathBlasts = { live = {}, ruins = {} }

-- Pieces that don't stay shrink away over this long at the end, seconds
local BURN_OUT = 1.3
-- What a hull's way is worth as it breaks up: how fast it slows, 1/s, and the
-- most it keeps (game units a second)
local DRAG, MOST_WAY = 1.1, 0.25
-- What making the pieces may take of a frame while a blast waits for them, ms
local MAKING = 2.5
-- A station's ring or arm smaller than this against it goes with the middle
local SMALL_PART = 0.35
-- How the lean of a warp breach's disc lies in the hull (blast_warp's TILT)
local WARP_TILT = 0.35

---@param sizeClass string
---@return BlastKind
local function kindBySize(sizeClass)
    if sizeClass == "small" then return "pop" end
    return sizeClass == "capital" and "warp" or "breach"
end

--- Whether any of these is remnant, raw or worked.
---@param stacks ItemStack[]
---@return boolean
local function hasRemnant(stacks)
    if #stacks == 0 then return false end
    local Items = require("Shared.Registries.Items")
    for _, stack in ipairs(stacks) do
        local def = Items:getDefinition(stack.id)
        if def and def.displayName:find("Remnant", 1, true) then return true end
    end
    return false
end

--- What the player's ship carries.
---@return ItemStack[]
local function playerCargo()
    ---@type ItemStack[]
    local out = {}
    for _, entry in ipairs(require("Modules.Economy.Managers.PlayerCargo"):list()) do
        if entry.item and (entry.units or 0) > 0 then out[#out + 1] = { id = entry.item.id, units = entry.units } end
    end
    return out
end

--- The way something goes.
---@param entity Entity
---@param sizeClass string
---@return BlastKind
function DeathBlasts.kindOf(entity, sizeClass)
    local of = Config.weapons.deathBlastOf
    if entity.stationArchetype then return of.station[entity.stationArchetype] or "hub" end
    local game = Meridian
    if game and game.playerShip == entity then
        local PlayerFleet = require("Modules.Constructs.Managers.PlayerFleet")
        local ship = PlayerFleet:active()
        local hull = ship and PlayerFleet.hullOf(ship)
        if hull and of.hull[hull.displayName] then return of.hull[hull.displayName] end
        if hasRemnant(playerCargo()) then return "annihilation" end
    elseif game and game.npcs then
        local record = game.npcs:recordOf(entity)
        if record then
            if of.role[record.role] then return of.role[record.role] end
            if hasRemnant(require("Modules.Economy.Managers.Manifests").carried(record)) then return "annihilation" end
        end
    end
    return kindBySize(sizeClass)
end

--- How a ship breaks up, to have its pieces ready (HullWreck.prepare).
---@param entity Entity
---@param sizeClass string
---@return WreckStyle
function DeathBlasts.styleOf(entity, sizeClass)
    return Config.weapons.deathBlast[DeathBlasts.kindOf(entity, sizeClass)].style
end

--- How long the player watches their ship go before the death screen comes
--- over it: till it has blown, and a moment more.
---@param ship Entity
---@return number seconds
function DeathBlasts.watchFor(ship)
    local targetable = ship:get(require("Modules.Constructs.Components").Targetable)
    if not targetable then return 0 end
    return Config.weapons.deathBlast[DeathBlasts.kindOf(ship, targetable:getSizeClass())].throws + 0.8
end

---@param entity Entity|nil
local function destroy(entity)
    if entity and entity:isValid() then Registry:destroyEntity(entity, Registry.DESTROY_MODE.DESTROY_CHILDREN) end
end

--- Meshes on a body of their own that nothing runs into.
---@param name string
---@param meshes MeshWithMaterial[]
---@return Entity, RigidBody
local function show(name, meshes)
    local entity = Entity.Create(name, PhysicsComponents.Transform(), PhysicsComponents.RigidBody(),
        RenderingComponents.Render(meshes))
    local body = RigidBody.CreateBox()
    body:setKinematic(true)
    body:setCollidable(false)
    local held, render = entity:get(PhysicsComponents.RigidBody), entity:get(RenderingComponents.Render)
    if held then held:setRigidBody(body) end
    if render then render:appearAtOnce() end
    return entity, body
end

--- Where the hull's charges go off: on its plating, spread along it (a
--- station's: over its outer parts, no two close), in no even order.
---@param blast DeathBlast
---@param hits ConfigDeathBlastHits
---@param mesh Mesh the hull's
---@return BlastHit[]
local function placeHits(blast, hits, mesh)
    local rng, count = blast.rng, mesh:getVertexCount()
    ---@type BlastHit[]
    local out = {}
    if count == 0 then return out end
    local reach = mesh:getRadius()
    for i = 1, hits.count do
        local share = hits.count > 1 and (i - 1) / (hits.count - 1) or 0
        local x, y, z, nx, ny, nz, best = 0, 0, 0, 0, 1, 0, -math.huge
        for _ = 1, blast.station and 40 or 24 do
            local v = mesh:getVertex(rng:getInt(0, count - 1))
            ---@type number
            local score
            if blast.station then
                -- Far out, and far from the others
                score = math.min(math.sqrt(v.px * v.px + v.pz * v.pz) / reach, 0.8)
                for _, other in ipairs(out) do
                    local dx, dy, dz = v.px - other.x, v.py - other.y, v.pz - other.z
                    score = score - 0.35 / (0.2 + math.sqrt(dx * dx + dy * dy + dz * dz) * 3 / reach)
                end
            else
                -- From the stern up to the bow, where the hull is widest
                local along = 0.80 * (1 - 2 * share) + 0.12 * rng:getUniformRange(-1, 1)
                score = math.sqrt(v.px * v.px + v.py * v.py) / reach - 4 * math.abs(v.pz / reach - along)
            end
            if score > best then
                best, x, y, z, nx, ny, nz = score, v.px, v.py, v.pz, v.nx, v.ny, v.nz
            end
        end
        -- Outwards: the way the plating faces, and away from the middle
        local len = math.max(math.sqrt(x * x + y * y + z * z), 1e-6)
        local ox, oy, oz = nx + 0.7 * x / len, ny + 0.7 * y / len, nz + (blast.station and 0.7 * z / len or 0)
        local l = math.max(math.sqrt(ox * ox + oy * oy + oz * oz), 1e-6)
        ---@type number
        local step = (hits.to - hits.from) / math.max(1, hits.count - 1)
        out[i] = {
            at = hits.from + step * (i - 1) + step * (blast.station and 0.42 or 0.22) * rng:getUniformRange(-1, 1),
            x = x, y = y, z = z, out = Vec3f(ox / l, oy / l, oz / l),
            size = blast.half * hits.size * rng:getUniformRange(0.65, blast.station and 1.5 or 1.25),
        }
    end
    table.sort(out, function(a, b) return a.at < b.at end)
    return out
end

--- The turning parts of a station that break up by themselves; the small ones
--- go with its middle.
---@param station Entity
---@param reach number
---@param parts BlastPart[]
local function addStationParts(station, reach, parts)
    local ConstructComponents = require("Modules.Constructs.Components")
    for entity, part in Registry:iterEntities(ConstructComponents.StationPart) do
        if part.station == station then
            local render = entity:get(RenderingComponents.Render)
            local held = entity:get(PhysicsComponents.RigidBody)
            local meshes = render and render:getMeshes()
            if render and held and meshes and meshes[1] then
                local big = meshes[1].mesh:getRadius() > reach * SMALL_PART
                parts[#parts + 1] = {
                    parts = big and meshes or {}, body = held:getRigidBody(), shown = entity,
                    style = math.abs(part.axis.z) > 0.7 and "sectorsZ" or "sectorsY",
                }
            end
        end
    end
end

---@param entity Entity
---@return DeathBlast|nil
local function blastOf(entity)
    for _, blast in ipairs(DeathBlasts.live) do
        if blast.of == entity then return blast end
    end
    return nil
end

--- What was destroyed goes now. Once each: asked again, its blast is given. A
--- station always goes the same way, by its own seed.
---@param entity Entity
---@param sizeClass string
---@param seed integer
---@param velocity Vec3f|nil the way it was going
---@param kind BlastKind|nil to go another way than its own
---@return DeathBlast|nil
function DeathBlasts.begin(entity, sizeClass, seed, velocity, kind)
    local running = blastOf(entity)
    if running then return running end
    local held = entity:get(PhysicsComponents.RigidBody)
    local body = held and held:getRigidBody()
    local preset = Config.weapons.deathExplosion[sizeClass]
    if not body or not preset then return nil end
    kind = kind or DeathBlasts.kindOf(entity, sizeClass)
    local spec = Config.weapons.deathBlast[kind]
    local at, station = body:getPos(), entity.stationArchetype ~= nil
    local own = station and entity:get(require("Modules.Core.Components").Seed)
    if own then seed = math.floor(tonumber(own:getSeed() % 2147483647) or seed) end
    local render = entity:get(RenderingComponents.Render)
    local meshes = not station and entity._baseRenderMeshes or render and render:getMeshes() or nil
    if meshes and not meshes[1] then meshes = nil end
    local scale = body:getScale()
    local half = meshes and meshes[1].mesh:getRadius() * scale or body:getBoundingRadius()
    local way = 0
    if velocity and not station then
        local speed = math.sqrt(velocity.x ^ 2 + velocity.y ^ 2 + velocity.z ^ 2)
        way = speed > 1e-6 and math.min(1, MOST_WAY / speed) or 0
    end
    ---@type DeathBlast
    local blast = {
        of = entity, kind = kind, spec = spec, sizeClass = sizeClass, station = station, frozen = false, age = 0,
        seed = seed, rng = RNG.Create(seed), pos = Position(at.x, at.y, at.z), rot = body:getRot(), scale = scale,
        half = half, size = math.max(half * spec.scale, preset.size),
        vx = velocity and velocity.x * way or 0, vy = velocity and velocity.y * way or 0,
        vz = velocity and velocity.z * way or 0,
        parts = {}, open = false, alight = false, pieces = {}, hits = {}, nextHit = 1, nextBoom = 1, riders = {},
    }
    if meshes then
        if spec.hits then blast.hits = placeHits(blast, spec.hits, meshes[1].mesh) end
        -- (one carved into an asteroid is too much rock to break: it stays)
        if not station then
            blast.parts[1] = { parts = meshes, style = spec.style }
            local drawn = render and render:getMeshes() or meshes
            blast.husk, blast.huskBody = show("DeathBlastHull", drawn)
        elseif entity.stationArchetype ~= "hideout" and entity.stationArchetype ~= "miningOutpost" then
            blast.parts[1] = { parts = meshes, style = spec.style, shown = entity }
            addStationParts(entity, meshes[1].mesh:getRadius(), blast.parts)
        end
        for _, part in ipairs(blast.parts) do
            if part.parts[1] then HullWreck.want(part.parts, part.style) end
        end
    end
    DeathBlasts.live[#DeathBlasts.live + 1] = blast
    DeathBlasts.place(blast)
    return blast
end

--- The wreck this one leaves: unseen till the blast has made it.
---@param blast DeathBlast
---@param hulk SalvageHulk
function DeathBlasts.leave(blast, hulk)
    if blast.station or blast.hulk then return end
    blast.hulk = hulk
    hulk.pos.x, hulk.pos.y, hulk.pos.z = blast.pos.x, blast.pos.y, blast.pos.z
    hulk.vx, hulk.vy, hulk.vz = hulk.vx + blast.vx, hulk.vy + blast.vy, hulk.vz + blast.vz
    hulk.lay, hulk.tumbleAngle = blast.rot, 0
    local render = hulk.entity and hulk.entity:isValid() and hulk.entity:get(RenderingComponents.Render)
    if render then render:setVisible(false) end
    if hulk.body then
        hulk.body:setPos(blast.pos)
        hulk.body:setRot(blast.rot)
        hulk.body:setCollidable(false)
    end
end

--- The blast's wreck, while there is one.
---@param blast DeathBlast
---@return SalvageHulk|nil
local function hulkOf(blast)
    local hulk = blast.hulk
    if hulk and hulk.body and hulk.entity and hulk.entity:isValid() then return hulk end
    blast.hulk = nil
    return nil
end

---@param entity Entity
---@param body RigidBody
---@param pos Position
---@param rot Quat
---@param scale number
local function put(entity, body, pos, rot, scale)
    body:setPos(pos)
    body:setRot(rot)
    body:setScale(scale)
    local transform = entity:get(PhysicsComponents.Transform)
    if transform then
        transform:setPos(pos)
        transform:setRot(rot)
        transform:setScale(scale)
    end
end

--- How far on the pieces are, 0 where they broke to 1 where they come to rest.
---@param blast DeathBlast
---@return number
local function flown(blast)
    local spec = blast.spec
    -- Between opening and being thrown they only part a little
    local parted = spec.throws > spec.opens and blast.kind ~= "annihilation"
        and 0.07 * (1 - math.exp(-6 * math.max(0, blast.age - spec.opens))) or 0
    return parted + (1 - parted) * (1 - math.exp(-spec.ease * math.max(0, blast.age - spec.throws)))
end

--- A capital's pieces wind into the ball at its middle, and come out of it
--- again. Returns how much of its size a piece has, and how far in it is.
---@param blast DeathBlast
---@return number size, number inwards
local function drawnIn(blast)
    local spec = blast.spec
    if blast.age < spec.throws then
        local u = math.max(0, math.min(1, (blast.age - spec.opens) / (spec.throws - spec.opens)))
        return 1 - 0.92 * u * u, u * u
    end
    return math.min(1, 0.08 + (blast.age - spec.throws) * 3), 0
end

--- Put the hull, or its pieces, where they are by now.
---@param blast DeathBlast
function DeathBlasts.place(blast)
    local hulk = hulkOf(blast)
    if hulk and hulk.body then
        blast.pos, blast.rot = hulk.body:getPos(), hulk.body:getRot()
    end
    local pos, rot, scale = blast.pos, blast.rot, blast.scale
    if blast.husk and blast.huskBody and blast.husk:isValid() then put(blast.husk, blast.huskBody, pos, rot, scale) end
    local s, spec = flown(blast), blast.spec
    local left = 1
    if not hulk and not blast.station then left = math.max(0, math.min(1, (spec.length - blast.age) / BURN_OUT)) end
    local whole, inwards = 1, 0
    if blast.kind == "warp" then whole, inwards = drawnIn(blast) end
    for _, piece in ipairs(blast.pieces) do
        local c = piece.section
        if piece.entity:isValid() then
            local base, at = rot, pos
            if piece.part.body then base, at = piece.part.body:getRot(), piece.part.body:getPos() end
            ---@type number, number, number, Quat
            local dx, dy, dz, turn
            if (hulk or blast.station) and not c.plate then
                dx, dy, dz = c.dx * s, c.dy * s, c.dz * s
                turn = Quat.FromAxisAngle(Vec3f(0, 1, 0), c.yaw * s) * Quat.FromAxisAngle(Vec3f(1, 0, 0), c.pitch * s)
                    * Quat.FromAxisAngle(Vec3f(0, 0, 1), c.roll * s)
            else
                dx, dy, dz = piece.ox * s, piece.oy * s, piece.oz * s
                turn = Quat.FromAxisAngle(piece.axis, piece.spin * s)
            end
            local mx, my, mz = c.x + dx, c.y + dy, c.z + dz
            if inwards > 0 then
                -- Round the disc's axis and in
                local wound = Quat.FromAxisAngle(Vec3f(0, math.cos(WARP_TILT), math.sin(WARP_TILT)), 3.4 * inwards)
                local v = wound:mulV(Vec3f(mx * (1 - inwards), my * (1 - inwards), mz * (1 - inwards)))
                mx, my, mz = v.x, v.y, v.z
                turn = wound * turn
            end
            local size = whole * (c.plate and math.max(0, math.min(1, (spec.length - blast.age) / BURN_OUT)) or left)
            local mid = base:mulV(Vec3f(mx * scale, my * scale, mz * scale))
            if piece.fire and piece.fire:isValid() then
                local transform = piece.fire:get(PhysicsComponents.Transform)
                if transform then transform:setPos(Position(at.x + mid.x, at.y + mid.y, at.z + mid.z)) end
            end
            -- The mesh is about the hull's middle, and turns about its own
            local lay = base * turn
            local off = lay:mulV(Vec3f(c.x * scale * size, c.y * scale * size, c.z * scale * size))
            local shown = math.max(size, 1e-3)
            put(piece.entity, piece.body,
                Position(at.x + mid.x - off.x, at.y + mid.y - off.y, at.z + mid.z - off.z), lay, scale * shown)
            local render = piece.entity:get(RenderingComponents.Render)
            if render then render:setVisible(size > 1e-2) end
        end
    end
    for i = #blast.riders, 1, -1 do
        local rider = blast.riders[i]
        local transform = rider and rider.entity:isValid() and rider.entity:get(PhysicsComponents.Transform)
        if not rider or not transform then
            table.remove(blast.riders, i)
        else
            local v = rot:mulV(Vec3f(rider.x * scale, rider.y * scale, rider.z * scale))
            transform:setPos(Position(pos.x + v.x, pos.y + v.y, pos.z + v.z))
        end
    end
end

---@param v Vec3f
---@return Vec3f one across it
local function across(v)
    local up = math.abs(v.y) < 0.9 and Vec3f(0, 1, 0) or Vec3f(1, 0, 0)
    local side = v:cross(up):normalize()
    return side:cross(v):normalize()
end

--- A charge goes off on the hull.
---@param blast DeathBlast
---@param hit BlastHit
local function strike(blast, hit)
    local spec = blast.spec
    local preset = Config.weapons.deathExplosion[blast.sizeClass]
    local burns = spec.hits and spec.hits.burns and math.max(0, spec.main - blast.age) or 0
    local out = blast.rot:mulV(hit.out):normalize()
    local entity = ExplosionEffectEntity(blast.seed + 101 * blast.nextHit, {
        kind = "burst", size = hit.size, duration = 1.3 + burns, extra = burns, bow = out, top = across(out),
        tint = Vec3f(1.0, 0.85, 0.62),
        lightIntensity = preset.lightIntensity * 0.6, lightRadius = math.max(preset.lightRadius * 0.6, hit.size * 2),
        lightColor = Color(1.0, 0.66, 0.36, 1.0),
    })
    blast.riders[#blast.riders + 1] = { entity = entity, x = hit.x, y = hit.y, z = hit.z }
end

local LIGHT = {
    pop = Color(1.0, 0.86, 0.72, 1.0), breach = Color(1.0, 0.62, 0.30, 1.0),
    annihilation = Color(0.72, 0.66, 1.0, 1.0), warp = Color(0.55, 0.52, 1.0, 1.0),
    hub = Color(1.0, 0.62, 0.32, 1.0), critical = Color(1.0, 0.90, 0.72, 1.0),
}

---@param blast DeathBlast
local function burst(blast)
    local preset = Config.weapons.deathExplosion[blast.sizeClass]
    local grown = blast.size / preset.size
    blast.main = ExplosionEffectEntity(blast.seed, {
        kind = blast.kind, size = blast.size, duration = blast.spec.lasts, hull = blast.half / blast.size,
        bow = blast.rot:mulV(Vec3f(0, 0, -1)):normalize(), top = blast.rot:mulV(Vec3f(0, 1, 0)):normalize(),
        lightColor = LIGHT[blast.kind], lightIntensity = preset.lightIntensity * math.sqrt(math.max(1, grown)),
        lightRadius = math.max(preset.lightRadius, blast.size * 2.2), flare = true,
    })
    blast.riders[#blast.riders + 1] = { entity = blast.main, x = 0, y = 0, z = 0 }
end

--- The hull comes apart, if its pieces have been made by now.
---@param blast DeathBlast
local function comeApart(blast)
    ---@type { part: BlastPart, sections: WreckSection[] }[]
    local ready = {}
    for i, part in ipairs(blast.parts) do
        ---@type WreckSection[]
        local sections = {}
        if part.parts[1] then
            local made, wreck = HullWreck.want(part.parts, part.style)
            if not made then return end
            sections = made
            if i == 1 then blast.wreck = wreck end
        end
        ready[i] = { part = part, sections = sections }
    end
    blast.open = true
    if #ready == 0 then return end
    destroy(blast.husk)
    blast.husk, blast.huskBody = nil, nil
    if blast.station then
        local held = blast.of:isValid() and blast.of:get(PhysicsComponents.RigidBody)
        local body = held and held:getRigidBody()
        if body then body:setCollidable(false) end
        for _, mount in ipairs(blast.of:isValid() and blast.of.stationGuns or {}) do
            local gun = mount.entity and mount.entity:isValid() and mount.entity:get(RenderingComponents.Render)
            if gun then gun:setVisible(false) end
        end
    end
    local rng, spec = blast.rng, blast.spec
    local half = blast.half / blast.scale
    for _, entry in ipairs(ready) do
        local part = entry.part
        local drawn = part.shown and part.shown:isValid() and part.shown:get(RenderingComponents.Render)
        if drawn then drawn:setVisible(false) end
        for _, section in ipairs(entry.sections) do
            local entity, body = show("DeathBlastPiece", section.meshes)
            -- Away from the middle, some more one way than the rest
            local far = math.max(math.sqrt(section.x ^ 2 + section.y ^ 2 + section.z ^ 2) / half, 1e-3)
            local go = half * spec.throw * rng:getUniformRange(0.6, 1.15) * (section.plate and 1.5 or 1)
            local x = section.x / half / far + rng:getUniformRange(-0.8, 0.8)
            local y = section.y / half / far + rng:getUniformRange(-0.8, 0.8)
            local z = section.z / half / far * math.min(1, far * 2) + rng:getUniformRange(-0.3, 0.3)
            local l = math.max(math.sqrt(x * x + y * y + z * z), 1e-3)
            ---@type BlastPiece
            local piece = {
                entity = entity, body = body, section = section, part = part,
                ox = x / l * go, oy = y / l * go, oz = z / l * go,
                axis = Vec3f(rng:getUniformRange(-1, 1), rng:getUniformRange(-1, 1), rng:getUniformRange(0.1, 1)):normalize(),
                spin = spec.spin * rng:getUniformRange(0.4, 1) * (section.plate and 3 or 1),
            }
            blast.pieces[#blast.pieces + 1] = piece
            if blast.station then DeathBlasts.ruins[#DeathBlasts.ruins + 1] = entity end
        end
    end
end

--- The pieces catch fire as they are thrown.
---@param blast DeathBlast
local function setAlight(blast)
    local flames, spec = blast.spec.flames, blast.spec
    if flames.tail <= 0 then return end
    local resting = hulkOf(blast) ~= nil or blast.station
    local tint = flames.tint
    for i, piece in ipairs(blast.pieces) do
        local c = piece.section
        local x, y, z = piece.ox, piece.oy, piece.oz
        if resting and not c.plate then x, y, z = c.dx, c.dy, c.dz end
        local base = piece.part.body and piece.part.body:getRot() or blast.rot
        local way = base:mulV(Vec3f(x, y, z + 1e-5)):normalize()
        piece.fire = ExplosionEffectEntity(blast.seed + 977 * i, {
            kind = "flame", size = c.radius * blast.scale * (blast.station and 0.8 or c.plate and 1.6 or 1.5),
            duration = (spec.length - spec.throws) * (blast.station and 0.9 or 0.75), extra = flames.tail,
            bow = way, top = across(way), tint = Vec3f(tint[1], tint[2], tint[3]),
            lightIntensity = 0, lightRadius = 0.01,
        })
    end
end

--- It is over: the wreck stands where its pieces came to rest.
---@param blast DeathBlast
local function finish(blast)
    local hulk = hulkOf(blast)
    if hulk and hulk.entity then
        local render = hulk.entity:get(RenderingComponents.Render)
        local wreck = blast.wreck
        if not wreck and blast.parts[1] then wreck = HullWreck.of(blast.parts[1].parts, blast.seed) end
        if render and wreck then
            render:setMeshes(wreck)
            render:setVisible(true)
            render:appearAtOnce()
        end
        if hulk.body then hulk.body:setCollidable(true) end
    end
    destroy(blast.husk)
    for _, piece in ipairs(blast.pieces) do
        if not blast.station or piece.section.plate then destroy(piece.entity) end
    end
end

--- Play one on. Returns whether it is over.
---@param blast DeathBlast
---@param dt number
---@return boolean
local function advance(blast, dt)
    if blast.frozen then return false end
    local spec, before = blast.spec, blast.age
    blast.age = before + dt
    if not hulkOf(blast) then
        blast.pos = Position(blast.pos.x + blast.vx * dt, blast.pos.y + blast.vy * dt, blast.pos.z + blast.vz * dt)
        local keep = math.exp(-DRAG * dt)
        blast.vx, blast.vy, blast.vz = blast.vx * keep, blast.vy * keep, blast.vz * keep
    end
    while blast.hits[blast.nextHit] and blast.hits[blast.nextHit].at <= blast.age do
        strike(blast, blast.hits[blast.nextHit])
        blast.nextHit = blast.nextHit + 1
    end
    local boom = spec.booms[blast.nextBoom]
    while boom and boom[1] <= blast.age do
        Sfx.playExplosion(blast.pos, boom[2])
        CameraImpulse.emit("explosion", nil, blast.pos, boom[2])
        blast.nextBoom = blast.nextBoom + 1
        boom = spec.booms[blast.nextBoom]
    end
    if not blast.main and blast.age >= spec.main then burst(blast) end
    if not blast.open and blast.age >= spec.opens then comeApart(blast) end
    -- (its pieces may be a little late)
    if blast.open and not blast.alight and blast.age >= spec.throws then
        blast.alight = true
        setAlight(blast)
    end
    if blast.age >= spec.length then
        finish(blast)
        return true
    end
    DeathBlasts.place(blast)
    return false
end

--- Play every blast on: once a frame, after the ships have moved.
---@param dt number
function DeathBlasts.update(dt)
    if dt <= 0 or #DeathBlasts.live == 0 then return end
    local waiting = false
    for i = #DeathBlasts.live, 1, -1 do
        if advance(DeathBlasts.live[i], dt) then table.remove(DeathBlasts.live, i) end
    end
    for _, blast in ipairs(DeathBlasts.live) do waiting = waiting or not blast.open end
    if waiting then HullWreck.work(MAKING) end
end

--- Everything goes at once: the system is left.
function DeathBlasts.clear()
    for _, blast in ipairs(DeathBlasts.live) do
        destroy(blast.husk)
        for _, piece in ipairs(blast.pieces) do
            destroy(piece.entity)
            destroy(piece.fire)
        end
        for _, rider in ipairs(blast.riders) do destroy(rider.entity) end
    end
    for _, ruin in ipairs(DeathBlasts.ruins) do destroy(ruin) end
    DeathBlasts.live, DeathBlasts.ruins = {}, {}
end

--- Stop a blast's clock, or set it going (the showcase).
---@param blast DeathBlast
---@param frozen boolean
function DeathBlasts.freeze(blast, frozen)
    blast.frozen = frozen
    for _, rider in ipairs(blast.riders) do
        local effect = rider.entity:isValid() and rider.entity:get(ExplosionEffectComponent)
        if effect then effect.frozen = frozen end
    end
    for _, piece in ipairs(blast.pieces) do
        local effect = piece.fire and piece.fire:isValid() and piece.fire:get(ExplosionEffectComponent)
        if effect then effect.frozen = frozen end
    end
end

return DeathBlasts
