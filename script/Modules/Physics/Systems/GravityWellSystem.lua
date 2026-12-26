local CoreComponents    = require("Modules.Core.Components")
local PhysicsComponents = require("Modules.Physics.Components")
local SpatialComponents = require("Modules.Spatial.Components")
local ScaleConfig       = require("Config.Gen.UniverseScaleConfig")
local Sfx               = require("Shared.Audio.Sfx")

--- Gravity Well System: which body's well the player's ship is in, and
--- what that well does (Config.game.gravityWells):
---  * it carries the ship along with the body as it orbits;
---  * it caps the travel drive's speed and makes it slower to charge;
---  * hostile ships close by can interdict the drive while you are in it;
---  * it hides the ships deep in it from sensors.
--- It does not pull: a ship in it is in orbit with the body, as the stations
--- there are, so one left alone stays where it is.
---@class (exact) GravityWellZone
---@field entity Entity
---@field parentEntity Entity
---@field parentName string
---@field zoneType string
---@field radius number

---@class (exact) GravityWellSystem
---@field zones GravityWellZone[]
---@field currentZone GravityWellZone|nil
---@field currentZoneType string
---@field prevBodyPositions table<Entity, Position>
---@field depth number how deep the ship is in its deepest well, 0..1
---@field deepZone GravityWellZone|nil that well
---@field _interdictAt number|nil
---@field _interdictLabel string|nil
---@field shipPos Position|nil
---@field prevZoneBody Entity|nil
---@overload fun(): GravityWellSystem
local GravityWellSystem = Class("GravityWellSystem",
    ---@param self GravityWellSystem
    function(self)
    self.zones = {}           -- collected zones: { entity, parentEntity, parentName, zoneType, radius }
    ---@type GravityWellZone|nil
    self.currentZone = nil    -- the zone the ship is currently in
    self.currentZoneType = "openSpace"
    self.prevBodyPositions = {} -- for velocity matching
    self.depth = 0
    ---@type GravityWellZone|nil
    self.deepZone = nil
end)

-- Where a body is, for the length of one step of a loop: every ship at warp
-- asks after every well, every frame
local there = Position()

--- Where a well's body is (good until the next is asked for), and its radius
--- (its transform's scale, or its body's bounding radius).
---@param zone { parentEntity: Entity }
---@return Position|nil, number
local function bodyOf(zone)
    local entity = zone.parentEntity
    if not entity:isValid() then return nil, 0 end
    local rbCmp = entity:get(PhysicsComponents.RigidBody)
    local rb = rbCmp and rbCmp:getRigidBody()
    local transform = entity:get(PhysicsComponents.Transform)
    ---@type number
    local radius = transform and transform:getScale() or 0
    if rb then
        local rbRadius = rb:getBoundingRadius() or 0
        if rbRadius > radius then radius = rbRadius end
    end
    local pos = (rb and rb:getPos(there)) or (transform and transform:getPos())
    return pos, radius
end

--- Collect all zones from the entity hierarchy
---@param rootEntity Entity
function GravityWellSystem:collectZones(rootEntity)
    self.zones = {}
    self:_walkForZones(rootEntity, nil, nil)
    Log.Debug("GravityWellSystem: found %d zones", #self.zones)
end

---@param entity Entity
---@param _parentEntity Entity|nil
---@param _parentName string|nil
function GravityWellSystem:_walkForZones(entity, _parentEntity, _parentName)
    local name = tostring(entity)

    -- Detect zone type from entity name
    local zoneType = nil
    local bodyName = nil
    local CelestialNames = require("Modules.CelestialObjects.Managers.CelestialNames")
    if name:find("StarEntity") then
        zoneType = "star"; bodyName = CelestialNames:of(entity, "Star")
    elseif name:find("PlanetEntity") then
        zoneType = "planet"; bodyName = CelestialNames:of(entity, "Planet")
    elseif name:find("MoonEntity") then
        zoneType = "moon"; bodyName = CelestialNames:of(entity, "Moon")
    end

    -- Find zone radius: use the declared zone, but for planets expand to cover all moons
    local childrenCmp = entity:get(CoreComponents.Children)
    if childrenCmp then
        local zoneRadius = nil
        local outermostMoonOrbit = 0

        for child in childrenCmp:iterChildren() do
            local childName = tostring(child)
            if childName:find("ZoneEntity") then
                local shapeCmp = child:get(SpatialComponents.Shape)
                if shapeCmp then
                    zoneRadius = shapeCmp:getRadius()
                end
            elseif childName:find("MoonEntity") then
                -- Track outermost moon orbit
                local orbitCmp = child:get(SpatialComponents.Orbit)
                if orbitCmp then
                    local r = orbitCmp:getOrbitRadius() or 0
                    if r > outermostMoonOrbit then outermostMoonOrbit = r end
                end
                self:_walkForZones(child, entity, bodyName)
            else
                self:_walkForZones(child, entity, bodyName)
            end
        end

        -- For planets: zone must be at least outermost moon orbit * 1.5
        if zoneType == "planet" and outermostMoonOrbit > 0 then
            local moonBasedRadius = outermostMoonOrbit * 1.5
            if zoneRadius then
                if moonBasedRadius > zoneRadius then zoneRadius = moonBasedRadius end
            else
                zoneRadius = moonBasedRadius
            end
        end

        if zoneRadius and zoneType then
            table.insert(self.zones, {
                zoneEntity   = entity,
                parentEntity = entity,
                parentName   = bodyName,
                zoneType     = zoneType,
                radius       = zoneRadius,
            })
        end
    end

    -- Also recurse if this entity has no zone children but has children
    if not childrenCmp then return end
end

--- Update: detect which zone the ship is in, apply velocity matching
---@param _dt number
---@param shipEntity Entity
function GravityWellSystem:update(_dt, shipEntity)
    if not shipEntity or #self.zones == 0 then
        self.depth, self.deepZone = 0, nil
        return
    end

    local shipRbCmp = shipEntity:get(PhysicsComponents.RigidBody)
    if not shipRbCmp then return end
    local shipRb = shipRbCmp:getRigidBody()
    if not shipRb then return end
    local shipPos = shipRb:getPos()
    self.shipPos = shipPos -- cache for getMaxDriveSpeed

    -- Find innermost zone the ship is inside
    local bestZone = nil
    local bestRadius = math.huge

    for _, zone in ipairs(self.zones) do
        local parentRbCmp = zone.parentEntity:get(PhysicsComponents.RigidBody)
        if parentRbCmp then
            local parentRb = parentRbCmp:getRigidBody()
            if parentRb then
                local parentPos = parentRb:getPos(there)
                local dist = shipPos:distance(parentPos)

                if dist < zone.radius and zone.radius < bestRadius then
                    bestZone = zone
                    bestRadius = zone.radius
                end
            end
        end
    end

    -- Update current zone
    local prevZoneType = self.currentZoneType
    if bestZone then
        self.currentZone = bestZone
        self.currentZoneType = bestZone.zoneType
    else
        self.currentZone = nil
        self.currentZoneType = "openSpace"
    end

    -- Log zone transitions; crossing into a well or out to open space
    -- sounds (going from one well to a nested one does not)
    if self.currentZoneType ~= prevZoneType then
        if self.currentZone then
            Log.Debug("Entered %s gravity well (%s)", self.currentZone.parentName, self.currentZoneType)
        else
            Log.Debug("Entered open space")
        end
        local cue = Config.game.gravityWells.cue
        if prevZoneType == "openSpace" then
            Sfx.play("well_enter", cue.edgeGain, 1.0)
        elseif not self.currentZone then
            Sfx.play("well_exit", cue.edgeGain, 1.0)
        end
    end

    -- Velocity matching: move ship with the body it's orbiting near
    -- Only apply delta if we were in the SAME zone last frame (prevents teleporting on zone entry)
    if bestZone and self.prevZoneBody == bestZone.parentEntity then
        local key = bestZone.parentEntity
        local parentRb = bestZone.parentEntity:get(PhysicsComponents.RigidBody):getRigidBody()
        local currentPos = parentRb:getPos()

        local prevPos = self.prevBodyPositions[key]
        if prevPos then
            local dx = currentPos.x - prevPos.x
            local dy = currentPos.y - prevPos.y
            local dz = currentPos.z - prevPos.z

            -- Clamp delta to prevent teleporting (max ~1000 units per frame)
            local maxDelta = 1000
            dx = Math.Clamp(dx, -maxDelta, maxDelta)
            dy = Math.Clamp(dy, -maxDelta, maxDelta)
            dz = Math.Clamp(dz, -maxDelta, maxDelta)

            if math.abs(dx) > 0.01 or math.abs(dy) > 0.01 or math.abs(dz) > 0.01 then
                shipRb:setPos(Position(shipPos.x + dx, shipPos.y + dy, shipPos.z + dz))
            end
        end
    end

    -- How deep; deep in, a slow low thrum
    self.depth, self.deepZone = self:depthAt(shipPos)
    local cue = Config.game.gravityWells.cue
    if self.depth >= cue.thrumDepth then
        Sfx.play("well_thrum", cue.thrumGain * self.depth, cue.thrumEvery)
    end

    -- Update previous body position for next frame's delta
    if bestZone then
        local parentRb = bestZone.parentEntity:get(PhysicsComponents.RigidBody):getRigidBody()
        local key = bestZone.parentEntity
        self.prevBodyPositions[key] = parentRb:getPos(self.prevBodyPositions[key])
    end
    self.prevZoneBody = bestZone and bestZone.parentEntity or nil
end

--- How deep `pos` is in a well: 0 at the zone's edge, 1 at the surface
--- (log scale), and the zone. The deepest well wins.
---@param pos Position
---@return number depth
---@return GravityWellZone|nil zone
function GravityWellSystem:depthAt(pos)
    local best, bestZone = 0, nil
    for _, zone in ipairs(self.zones) do
        local c, r = bodyOf(zone)
        if c and r > 0 and zone.radius > r then
            local d = math.max(pos:distance(c), r)
            if d < zone.radius then
                local depth = math.log(zone.radius / d) / math.log(zone.radius / r)
                if depth > best then best, bestZone = depth, zone end
            end
        end
    end
    return math.min(1, best), bestZone
end

--- How many seconds the travel drive takes to charge at `pos`.
---@param pos Position|nil
---@return number
function GravityWellSystem:chargeTimeAt(pos)
    local base = Config.game.travelDrive.chargeRequired
    if not pos then return base end
    local depth, zone = self:depthAt(pos)
    local extra = zone and Config.game.gravityWells.charge[zone.zoneType] or 0
    return base * (1 + extra * depth)
end

--- The hostile armed ship interdicting the player's drive, or nil: one
--- within range that can see the ship, while the ship is deep enough in a
--- well. Its label is the second result.
---@param game Meridian
---@return NpcRecord|nil record, string|nil label
function GravityWellSystem:interdictor(game)
    -- Tied to another ship: held wherever they are
    local tied = require("Modules.Constructs.Systems.Deception").tethered(game)
    if tied then return tied, tied.label or "a tethered ship" end
    local cfg = Config.game.gravityWells.interdiction
    if self.depth < cfg.minDepth then return nil end
    local npcs, ship = game.npcs, game.playerShip
    if not npcs or not ship or not ship:isValid() then return nil end
    local here = game:shipPosition()
    if not here then return nil end
    local Factions = require("Modules.NPC.Factions")
    local range = ScaleConfig:toGameUnits(cfg.range, "starSystem")
    ---@type NpcRecord|nil
    local best
    ---@type number|nil
    local bestD
    for _, record in ipairs(npcs.records) do
        if record.battery and not record.dead and not record.removed
            and record.entity and record.entity:isValid()
            and Factions.isHostile(record.faction, Factions.Player)
        then
            local pos = npcs:positionOf(record.entity)
            local d = math.huge
            if pos then
                local dx, dy, dz = pos.x - here.x, pos.y - here.y, pos.z - here.z
                d = math.sqrt(dx * dx + dy * dy + dz * dz)
            end
            if d <= range and (not bestD or d < bestD) and npcs:canSee(record, ship) then
                best, bestD = record, d
            end
        end
    end
    return best, best and (best.label or "a hostile ship") or nil
end

--- Who is interdicting the player's drive now (a label), or nil: checked
--- at most four times a second.
---@param game Meridian|nil
---@return string|nil
function GravityWellSystem:interdictorLabel(game)
    if require("Modules.Constructs.Managers.ClosedRing").closed(game) then return "your own closed ring" end
    if not game then return nil end
    local now = game.simTime or 0
    if self._interdictAt and now - self._interdictAt < 0.25 and now >= self._interdictAt then
        return self._interdictLabel
    end
    self._interdictAt = now
    local _, label = self:interdictor(game)
    self._interdictLabel = label
    return label
end

--- How deep the player's ship is in a well, for the flight HUD's depth
--- arc (0 out of every well).
---@return number depth 0..1
function GravityWellSystem:playerDepth()
    if not self.deepZone then return 0 end
    return self.depth
end

--- Get current zone type ("openSpace", "star", "planet", "moon")
---@return string
function GravityWellSystem:getZoneType()
    return self.currentZoneType
end

--- Get current zone name for HUD display
---@return string
function GravityWellSystem:getZoneName()
    if self.currentZone then
        return self.currentZone.parentName .. " (" .. self.currentZoneType .. ")"
    end
    return "Open Space"
end

--- Get max travel drive speed — smooth linear falloff based on distance to nearest body
--- Far away = full speed, close to body = zone minimum speed
---@return number maxSpeed
function GravityWellSystem:getMaxDriveSpeed()
    if not self.shipPos then return Config.game.travelDrive.maxSpeedByZone.openSpace end
    return (self:driveLimitAt(self.shipPos))
end

--- The drive speed allowed at a place, and whether it is out of every
--- zone: what getMaxDriveSpeed and the zone type say at the ship, anywhere
--- (the autopilot's time estimate looks along the way with it).
---@param pos Position
---@return number maxSpeed
---@return boolean openSpace
function GravityWellSystem:driveLimitAt(pos)
    local cfg = Config.game.travelDrive.maxSpeedByZone
    local maxSpeed, openSpace = cfg.openSpace, true

    -- Find the strongest influence (closest body relative to its zone radius)
    for _, zone in ipairs(self.zones) do
        local parentRbCmp = zone.parentEntity:get(PhysicsComponents.RigidBody)
        if parentRbCmp then
            local parentRb = parentRbCmp:getRigidBody()
            if parentRb then
                local dist = pos:distance(parentRb:getPos(there))
                local radius = zone.radius
                if dist < radius then openSpace = false end

                -- Influence extends to 2x zone radius (smooth approach)
                local influenceRadius = radius * 2.0
                if dist < influenceRadius then
                    -- t: 0 at body center, 1 at edge of influence
                    local t = Math.Clamp(dist / influenceRadius, 0, 1)

                    -- Smooth interpolation: zone min speed at center → open space at edge
                    local zoneMin = cfg[zone.zoneType] or cfg.openSpace
                    local zoneSpeed = zoneMin + (cfg.openSpace - zoneMin) * t * t

                    -- Take the most restrictive (lowest) speed
                    if zoneSpeed < maxSpeed then
                        maxSpeed = zoneSpeed
                    end
                end
            end
        end
    end

    return maxSpeed, openSpace
end

return GravityWellSystem()
