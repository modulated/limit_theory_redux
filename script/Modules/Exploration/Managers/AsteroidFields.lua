local Registry = require("Core.ECS.Registry")
local PhysicalEntity = require("Modules.PhysicalEntity")
local PhysicsComponents = require("Modules.Physics.Components")
local CoreComponents = require("Modules.Core.Components")
local Units = require("Shared.Units")
local CelestialComponents = require("Modules.CelestialObjects.Components")
local AsteroidColliders = require("Modules.CelestialObjects.Systems.AsteroidColliders")

--- The dense asteroid fields of the current system's belts, as places: one
--- invisible anchor per field (the way resource zones have theirs), so the
--- overview can list a field and the autopilot can fly to it. The rocks
--- themselves are the belt's (AsteroidBeltRenderer.generateBeltAsteroids);
--- AsteroidFieldSystem makes the near ones real as the ship arrives.
---@class (exact) AsteroidFieldPlace
---@field anchor Entity
---@field field AsteroidField
---@field belt Entity
---@field name string
---@field position Position
---@field stop { x: number, y: number, z: number, range: number }|nil the last way in asked about (a unit vector out from the middle), and where to stop on it

---@class (exact) AsteroidFields
---@field places AsteroidFieldPlace[]
---@field stopAlong fun(asteroids: BeltAsteroidRecord[], field: AsteroidField, ux: number, uy: number, uz: number, standoff: number, clearance: number): number
local AsteroidFields = {
    places = {},
}

-- Roman numerals for field names: a belt has a handful of fields
local NUMERALS = { "I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X", "XI", "XII" }

--- Where a belt's baked offsets are measured from: its parent body when it
--- has one (a planet's ring), else its own transform (AsteroidFieldSystem
--- resolves its rocks the same way).
---@param belt Entity
---@return number, number, number
local function originOf(belt)
    local source = belt
    local parentCmp = belt:get(CoreComponents.Parent)
    local parent = parentCmp and parentCmp:getParent()
    if parent and parent:get(PhysicsComponents.Transform) then source = parent end
    local t = source:get(PhysicsComponents.Transform)
    if not t then return 0, 0, 0 end
    local p = t:getPos()
    return p.x, p.y, p.z
end

--- Remove this system's anchors.
function AsteroidFields:clear()
    for _, place in ipairs(self.places) do
        if place.anchor and place.anchor:isValid() then
            Registry:destroyEntity(place.anchor, Enums.Registry.EntityDestroyMode.DestroyChildren)
        end
    end
    self.places = {}
end

--- Anchor the fields of the system's belts (game.beltEntities).
---@param game Meridian
function AsteroidFields:enterSystem(game)
    self:clear()
    local n = 0
    for _, belt in ipairs(game and game.beltEntities or {}) do
        local beltCmp = belt:isValid() and belt:get(CelestialComponents.AsteroidBelt)
        local fields = beltCmp and beltCmp:getFields() or {}
        if #fields > 0 then
            local ox, oy, oz = originOf(belt)
            for _, field in ipairs(fields) do
                n = n + 1
                local pos = Position(ox + field.px, oy + field.py, oz + field.pz)
                local anchor = PhysicalEntity("AsteroidFieldAnchor", 0x4F1E1D00 + n,
                    PhysicsComponents.RigidBody())
                -- A point to steer for, not something to hit
                local rb = RigidBody.CreateSphere()
                rb:setKinematic(true)
                rb:setCollidable(false)
                rb:setPos(pos)
                rb:setScale(1)
                local rbCmp = assert(anchor:get(PhysicsComponents.RigidBody))
                rbCmp:setRigidBody(rb)
                local tr = anchor:get(PhysicsComponents.Transform)
                if tr then tr:setPos(pos) end
                self.places[#self.places + 1] = {
                    anchor = anchor,
                    field = field,
                    belt = belt,
                    name = "Asteroid Field " .. (NUMERALS[n] or tostring(n)),
                    position = pos,
                }
            end
        end
    end
    if n > 0 then Log.Debug("AsteroidFields: %d fields anchored", n) end
end

-- Rocks this near the line a ship comes in on are in its way (game units)
local WAY_IN = Units.km(30)

--- How far from the middle of a field to stop, coming in along a line (a unit
--- vector out from the middle): `standoff` past its edge, or `clearance`
--- short of the first rock on that line, if one lies further out (the edge
--- is soft: one rock in ten is beyond it, some by nearly its radius again).
---@param asteroids BeltAsteroidRecord[] the belt's
---@param field AsteroidField
---@param ux number
---@param uy number
---@param uz number
---@param standoff number
---@param clearance number
---@return number
function AsteroidFields.stopAlong(asteroids, field, ux, uy, uz, standoff, clearance)
    local stop = field.radius + standoff
    for _, a in ipairs(asteroids) do
        if a.field == field.index then
            local x, y, z = a.px - field.px, a.py - field.py, a.pz - field.pz
            local out = x * ux + y * uy + z * uz
            local span = AsteroidColliders.span(a)
            if out + span + clearance > stop then
                local sx, sy, sz = x - ux * out, y - uy * out, z - uz * out
                if sx * sx + sy * sy + sz * sz < (WAY_IN + span) ^ 2 then stop = out + span + clearance end
            end
        end
    end
    return stop
end

--- How far from the middle of a field a ship flying to it stops: outside it,
--- with the rocks ahead (nil: not a field's anchor).
---@param entity Entity|nil
---@param from Position where the ship is
---@return number|nil
function AsteroidFields:stopFor(entity, from)
    if not entity then return nil end
    for _, place in ipairs(self.places) do
        if place.anchor.id == entity.id then
            local p = place.position
            local x, y, z = from.x - p.x, from.y - p.y, from.z - p.z
            local d = math.sqrt(x * x + y * y + z * z)
            if d < 1e-6 then x, y, z, d = 1, 0, 0, 1 end
            x, y, z = x / d, y / d, z / d
            local last = place.stop
            -- The way in hardly turns: worked out again only when it has
            if last and last.x * x + last.y * y + last.z * z > 0.99999 then return last.range end
            local beltCmp = place.belt:isValid() and place.belt:get(CelestialComponents.AsteroidBelt)
            local cfg = Config.game.travelDrive
            local range = AsteroidFields.stopAlong(beltCmp and beltCmp:getAsteroidData() or {}, place.field,
                x, y, z, cfg.fieldStandoff, cfg.fieldRockClearance)
            place.stop = { x = x, y = y, z = z, range = range }
            return range
        end
    end
    return nil
end

--- Whether a ship flying to a field has nowhere nearer to stop: it is where
--- it would stop already, or in among the rocks (false: not a field's anchor).
---@param entity Entity
---@param ship Entity
---@return boolean
function AsteroidFields:reached(entity, ship)
    for _, place in ipairs(self.places) do
        if place.anchor.id == entity.id then
            local rbCmp = ship:get(PhysicsComponents.RigidBody)
            local body = rbCmp and rbCmp:getRigidBody()
            if not body then return false end
            local pos = body:getPos()
            return pos:distance(place.position) <= (self:stopFor(entity, pos) or 0) + 1
        end
    end
    return false
end

--- The fields as overview entries (SystemOverview:refresh), under Asteroids.
---@param shipPos Position
---@return OverviewEntry[]
function AsteroidFields:overviewEntries(shipPos)
    ---@type OverviewEntry[]
    local out = {}
    if not shipPos then return out end
    for _, place in ipairs(self.places) do
        if place.anchor:isValid() then
            local p = place.position
            local dx, dy, dz = shipPos.x - p.x, shipPos.y - p.y, shipPos.z - p.z
            local radius = place.field.radius
            out[#out + 1] = {
                entity = place.anchor,
                name = place.name,
                kind = "Field",
                category = "asteroid",
                distance = math.max(0, math.sqrt(dx * dx + dy * dy + dz * dz) - radius),
                radius = radius,
                color = { 0.90, 0.55, 0.40 }, -- EdgeStyle rock
                asteroidField = place.field,
                -- Stop out past its edge (Config.game.travelDrive.fieldStandoff),
                -- looking in on the rocks, and fly the last stretch in
                arrivalRange = radius + Config.game.travelDrive.fieldStandoff,
            }
        end
    end
    return out
end

return AsteroidFields
