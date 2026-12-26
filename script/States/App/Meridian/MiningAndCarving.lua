-- Meridian domain controller: MiningAndCarving
-- Attached onto the Meridian state table by script/States/App/Meridian.lua.

---@param MeridianClass Meridian
---@param D MeridianDeps
return function(MeridianClass, D)
    -- Declared here so the methods below extend the class
    ---@class (exact) Meridian
    local Meridian = MeridianClass
    local HarvestState = D.HarvestState
    local FeedbackCue = D.FeedbackCue
    local ShipVoice = D.ShipVoice
    local PhysicsComponents = D.PhysicsComponents
    local ConstructComponents = D.ConstructComponents
    local AsteroidFieldSystem = D.AsteroidFieldSystem
    local MiningBeam = D.MiningBeam
    local PlayerCargo = D.PlayerCargo
    local PlayerFleet = D.PlayerFleet
    local CameraManager = D.CameraManager
    local ShipFlightSystem = D.ShipFlightSystem
    local PlayerStations = D.PlayerStations
    local SystemOverview = D.SystemOverview
    local Moons = require("Modules.CelestialObjects.Managers.Moons")
    local Planets = require("Modules.CelestialObjects.Managers.Planets")
    local MiningField = require("Modules.NPC.Managers.MiningField")
    local MiningClaims = require("Modules.Economy.Managers.MiningClaims")
    local Hulls = require("Shared.Registries.Hulls")
    local Units = require("Shared.Units")
    local ShipModels = require("Shared.Gen.Models.ShipModels")

--- How far off the crosshair a point is, as the angle (radians) between the
--- camera's view and the way to it; nil without a camera.
---@param p Position
---@return number|nil
local function offAim(p)
    local camEntity = CameraManager:getActiveCameraEntity()
    local camTransform = camEntity and camEntity:get(PhysicsComponents.Transform)
    if not camTransform then return nil end
    local cam = camTransform:getPos()
    local fwd = CameraManager:getViewRot():getForward()
    local rx, ry, rz = p.x - cam.x, p.y - cam.y, p.z - cam.z
    local len = math.sqrt(rx * rx + ry * ry + rz * rz)
    if len < 1e-6 then return 0 end
    return math.acos(math.max(-1, math.min(1, (rx * fwd.x + ry * fwd.y + rz * fwd.z) / len)))
end

-- A rock this close to the crosshair is the one being pointed at
local AIM_CONE = math.rad(20)

--- The rocks within the laser's reach (spawned asteroid infos), nearest first.
---@param reachScale number|nil
---@return { info: SpawnedAsteroidEntry, d: number }[]
function Meridian:rocksInReach(reachScale)
    ---@type { info: SpawnedAsteroidEntry, d: number }[]
    local out = {}
    local rbCmp = self.playerShip and self.playerShip:get(PhysicsComponents.RigidBody)
    local body = rbCmp and rbCmp:getRigidBody()
    if not body then return out end
    local pos = body:getPos()
    local range = Config.game.mining.playerRange * self:fitStat("scanRange", 1) * (reachScale or 1)
    for _, info in ipairs(AsteroidFieldSystem:getSpawnedEntities()) do
        if info.field and info.asteroid then
            local d = pos:distance(info.pos)
            if d <= self:rockRadius(info) + range then out[#out + 1] = { info = info, d = d } end
        end
    end
    table.sort(out, function(a, b) return a.d < b.d end)
    return out
end

--- Target the next rock in the laser's reach (Ctrl+Tab), nearest first,
--- round again after the farthest.
function Meridian:targetNextRock()
    if self.docked or not self.npcs or not self.npcs.mining then return end
    ---@type SpawnedAsteroidEntry[]
    local rocks = {}
    for _, r in ipairs(self:rocksInReach()) do
        local rock = self.npcs.mining:trackAsteroid(r.info.field, r.info.asteroid,
            { x = r.info.pos.x, y = r.info.pos.y, z = r.info.pos.z })
        if rock.yield >= 1 then rocks[#rocks + 1] = r.info end
    end
    if #rocks == 0 then
        self:blocked("No rock with ore left within the laser's reach.")
        return
    end
    local current = self.rockTarget and self.rockTarget.entity
    local nextIdx = 1
    for i, info in ipairs(rocks) do
        if current and current:isValid() and info.entity.id == current.id then
            nextIdx = i % #rocks + 1
            break
        end
    end
    -- One rock at a time: the last one picked this way goes
    if current and current:isValid() and current.id ~= rocks[nextIdx].entity.id then
        self:releaseTarget(current, true)
    end
    self:targetRock(rocks[nextIdx].entity)
end

--- A moon as mineableRock describes a rock: its deposit (Moons.deposit),
--- known from the start (a moon's make-up is plain to see), cut at its
--- surface by a Lunar Lance.
---@param moon Entity
---@return MineableRockInfo|nil
function Meridian:moonInfo(moon)
    local rb = moon and moon:isValid() and moon:get(PhysicsComponents.RigidBody)
    local body = rb and rb:getRigidBody()
    if not body then return nil end
    local info = { entity = moon, pos = body:getPos(), radius = body:getBoundingRadius(), moon = true,
        lance = "moon", rock = Moons.deposit(moon) }
    self:markSurveyed(info)
    return info
end

--- A planet as mineableRock describes a rock: its deposit (Planets.deposit),
--- known from the start, cut from orbit by a Planetary Lance. Nil for a
--- planet with no type.
---@param planet Entity
---@return MineableRockInfo|nil
function Meridian:planetInfo(planet)
    local rb = planet and planet:isValid() and planet:get(PhysicsComponents.RigidBody)
    local body = rb and rb:getRigidBody()
    local rock = body and Planets.deposit(planet)
    if not body or not rock then return nil end
    local info = { entity = planet, pos = body:getPos(), radius = body:getBoundingRadius(), planet = true,
        lance = "planet", rock = rock }
    self:markSurveyed(info)
    return info
end

--- The planet whose surface is within a Planetary Lance's reach, nearest
--- first; nil when there is none.
---@param reachScale number|nil
---@return MineableRockInfo|nil
function Meridian:planetInReach(reachScale)
    local here = self:shipPosition()
    if not here then return nil end
    local range = self:miningReach("planet") * (reachScale or 1)
    ---@type MineableRockInfo|nil
    local best
    ---@type number|nil
    local bestD
    for _, b in ipairs(self.travelBodies or {}) do
        if b.kind == "planet" then
            local info = self:planetInfo(b.entity)
            if info then
                local d = here:distance(info.pos) - info.radius
                if d <= range and (not bestD or d < bestD) then best, bestD = info, d end
            end
        end
    end
    return best
end

--- The moon whose surface is within a Lunar Lance's reach, nearest first;
--- nil when there is none.
---@param reachScale number|nil
---@return MineableRockInfo|nil
function Meridian:moonInReach(reachScale)
    local here = self:shipPosition()
    if not here then return nil end
    local range = self:miningReach("moon") * (reachScale or 1)
    ---@type MineableRockInfo|nil
    local best
    ---@type number|nil
    local bestD
    for _, b in ipairs(self.travelBodies or {}) do
        if b.kind == "moon" then
            local info = self:moonInfo(b.entity)
            if info then
                local d = here:distance(info.pos) - info.radius
                if d <= range and (not bestD or d < bestD) then best, bestD = info, d end
            end
        end
    end
    return best
end

---@param ignoreLaser boolean?
---@param reachScale number?
---@return MineableRockInfo|nil
function Meridian:mineableRock(ignoreLaser, reachScale)
    if self.docked or not self.playerShip or not self.npcs or not self.npcs.mining then return nil end
    -- A rock is just a rock without something to cut it with
    if not ignoreLaser and not self:miningMount(nil, "mining") then return nil end
    local rbCmp = self.playerShip:get(PhysicsComponents.RigidBody)
    local body = rbCmp and rbCmp:getRigidBody()
    if not body then return nil end
    -- In reach (a better sensor reaches further: Lodestar Scanner, Ship
    -- Sensor): the one under the crosshair, else the nearest
    local rocks = self:rocksInReach(reachScale)
    ---@type SpawnedAsteroidEntry|nil
    local best
    ---@type number|nil
    local bestAim
    for _, r in ipairs(rocks) do
        local aim = offAim(r.info.pos)
        if aim and aim <= AIM_CONE and (not bestAim or aim < bestAim) then
            best, bestAim = r.info, aim
        end
    end
    best = best or (rocks[1] and rocks[1].info)
    -- No rock near: a moon's or a planet's surface, for a survey (a laser
    -- cannot cut one)
    if not best then
        local surface = ignoreLaser and (self:moonInReach(reachScale) or self:planetInReach(reachScale))
        if surface and surface.rock.yield >= 1 then return surface end
        return nil
    end
    local rock = self.npcs.mining:trackAsteroid(best.field, best.asteroid,
        { x = best.pos.x, y = best.pos.y, z = best.pos.z })
    if rock.yield < 1 then return nil end
    return {
        entity = best.entity, field = best.field, asteroid = best.asteroid,
        pos = best.pos, scale = best.scale, rock = rock,
    }
end

--- Up to `units` of a rock's ore, cut and put in the hold.
---@param info MineableRockInfo
---@param units integer
---@return integer got
function Meridian:takeOre(info, units)
    ---@type integer
    local want = math.min(units, math.floor(info.rock.yield), PlayerCargo:get():getRoomFor(info.rock.itemId))
    local rock = info.rock
    local got, turned = 0, 0
    for _ = 1, want do
        if not self.npcs.mining:take(rock) then break end
        -- A rock a rift is turning gives some of both
        local owed = (rock.turnOwed or 0) + (rock.turning and rock.turnShare or 0)
        local other = owed >= 1 and rock.turning or nil
        if PlayerCargo:add(other and other.id or rock.itemId, 1) < 1 then
            rock.yield = rock.yield + 1
            MiningField.note(rock)
            break
        end
        rock.turnOwed = other and owed - 1 or owed
        if other then turned = turned + 1 end
        got = got + 1
    end
    if not info.lance then
        if got > turned then MiningClaims:taken(self, rock.itemId, got - turned) end
        if turned > 0 and rock.turning then MiningClaims:taken(self, rock.turning.id, turned) end
    end
    if turned > 0 and rock.turning then
        self:notify(string.format("+%d %s from the turning rock.", turned, rock.turning.displayName), { 0.80, 0.66, 1.00 })
    end
    if got > 0 then
        -- Immediate fracture / shrink check on the mined asteroid
        if not info.moon and info.field and info.asteroid then
            AsteroidFieldSystem:onAsteroidMined(info.field, info.asteroid, info.entity, self:shipPosition())
            info.scale = info.asteroid.scale * (info.asteroid.mineScale or 1.0)
        end
        -- A unit in the hold is the rock identified, whatever the scanner said
        if not self:knowsRock(info) then self:markSurveyed(info) end
        require("Modules.Exploration.Managers.SystemSurveyLog"):recordResource(
            self.currentSystemId or 1, info.rock.itemId, "ore", got - turned, self)
        if turned > 0 and rock.turning then
            require("Modules.Exploration.Managers.SystemSurveyLog"):recordResource(
                self.currentSystemId or 1, rock.turning.id, "ore", turned, self)
        end
        require("Modules.Progression.ProfessionTracks"):addXp("prospector", got * 2, self)
        local Academy = require("Modules.Progression.Academy")
        Academy:note("mine", got)
        if info.moon then Academy:note("moon", got) end
    end
    return got
end

--- Mining (E held): a unit of ore a second or so out of the nearest rock and
--- into the hold, while the key is down and the rock is in reach. The same
--- yield the NPC miners take from (`MiningField`), so a stripped rock is
--- stripped for everyone.
---@param dt number
function Meridian:updateMining(dt)
    if not self:isTravelGame() then return end
    if self:shouldAbortHarvesting() then
        local force = self.playerDead ~= nil or self.jump ~= nil or self.jumpDepart ~= nil or self.docked ~= nil
        self:stopAllHarvesting(force and { force = true } or nil)
        self:updateLanceRelease(dt)
        self.miningTarget, self.miningScan = nil, nil
        return
    end
    self:updateLanceRelease(dt)
    -- What is in reach, for the HUD: looking walks the spawned asteroids, so
    -- a few times a second, not once a frame
    self.miningScan = (self.miningScan or 0) - dt
    if self.miningScan <= 0 then
        self.miningScan = Config.game.mining.playerScanInterval
        self.miningTarget = self:miningMount(nil, "mining") and self:mineableRock()
            or self:miningMount(nil, "planet") and (self:planetInReach() or self:moonInReach())
            or self:miningMount(nil, "moon") and self:moonInReach() or nil
    end

    local state = self:harvestState()
    if state ~= HarvestState.Mining
        and state ~= HarvestState.Carving
        and state ~= HarvestState.LanceDeploy
        and state ~= HarvestState.LanceFiring then
        return
    end
    local job = self._harvestJob
    if not job then return end
    local isLance = state == HarvestState.LanceDeploy or state == HarvestState.LanceFiring
    local isCarve = state == HarvestState.Carving
    MiningBeam:update(dt)
    -- The lance holds the ship where it anchored: no drifting off the line
    if isLance then self:holdAnchor() end
    -- The laser has to still be there, and the rock still in reach with
    -- something left in it
    local def, _ = self:miningMount(job.mountId)
    if not def then
        self:stopMining("The mining laser is gone.")
        return
    end
    local info = job.rock
    if not info or not info.entity or not info.entity:isValid() or info.rock.yield < 1 then
        self:stopMining("Mining stopped: nothing left in the rock.")
        ShipVoice.play("asteroid_depleted")
        return
    end
    if not self:rockInReach(info) then
        self:stopMining(info.lance and string.format("Lance stopped: the %s has moved out of reach.", info.lance)
            or "Mining stopped: the rock is out of the laser's reach.")
        return
    end
    local hold = PlayerCargo:get()
    if not isCarve and hold:getRoomFor(info.rock.itemId) < 1 then
        self:stopMining("Mining stopped: the hold is full.", { 1.0, 0.4, 0.3 })
        ShipVoice.play("cargo_full")
        return
    end

    -- The permit ran out, or a previously unclaimed rock turned into claimed ore mid-cut
    if state == HarvestState.Mining and job.permitted and MiningClaims:rockPoaching(info.rock, self.simTime or 0) then
        local msg = job.hadPermit
            and "Mining stopped: your permit here has run out. Hold F for another."
            or "Mining stopped: this rock has turned into claimed ore. Hold F for a permit, or start the laser again to poach it."
        self:stopMining(msg, { 1.0, 0.75, 0.35 })
        return
    end
    -- Anchoring and charging: the beam comes on when that is done
    if state == HarvestState.LanceDeploy then
        local deploy = (job.deploy or 0) - dt
        job.deploy = deploy
        if deploy <= 0 then
            self:transitionHarvestState(HarvestState.LanceFiring, "lance deploy complete")
            MiningBeam:start(self.playerShip, info.entity, function()
                return self:bowMuzzle() or self:mountPosition(job.mountId)
            end, "lance", true)
        end
        return
    end

    -- Cavern Bore: structural plasma-arc excavation of a belt asteroid into a player Asteroid Hideout
    local cycle = self:miningCycle(def)
    local progress = (job.progress or 0) + dt
    job.progress = progress
    if isCarve then
        local frac = math.min(1, progress / math.max(cycle, 0.1))
        local stage = math.floor(frac * 4)
        if stage > (job.carveStage or 0) and stage < 4 then
            job.carveStage = stage
            if info.field and info.asteroid then
                -- Trigger visible rock-chip ejection and crevice crack glow while boring
                local origYield = info.rock.yield
                info.rock.yield = math.max(1, math.floor(origYield * (1 - stage * 0.2)))
                AsteroidFieldSystem:onAsteroidMined(info.field, info.asteroid, info.entity, self:shipPosition())
                info.rock.yield = origYield
            end
            self:notify(string.format("Cavern Bore: excavating interior tunnel — %d%%", stage * 25),
                { 1.0, 0.72, 0.32 })
        end
        if progress >= cycle then
            self:completeCarveHideout(job)
        end
        return
    end

    -- A cycle at a time: at the end of each the cut ore goes into the hold,
    -- and the next cycle starts on its own
    if progress < cycle then return end
    job.progress = 0
    local got = self:takeOre(info, def.tool.units or 1)
    if got > 0 then
        FeedbackCue.emit("harvest_cycle")
        -- What came up shows on the harvest readout (HarvestReadout), not the log
        job.gained = (job.gained or 0) + got
        if not info.moon and info.rock.yield < 1 then
            self:stopMining("Asteroid shattered — ore deposit depleted.")
            ShipVoice.play("asteroid_depleted")
        end
    end
end

--- The mining tool on a mount (the given one, or the first), or nil: a
--- mining laser (kind "mining"), a Lunar Lance ("moon") or a Planetary Lance
--- ("planet"); any when no kind is given.
---@param mountId string|nil
---@param kind "mining"|"moon"|"planet"|"carve"|nil
---@return FittingDefinition|nil def, string|nil mountId
function Meridian:miningMount(mountId, kind)
    local loadout = self.playerShip and self.playerShip:isValid()
        and self.playerShip:get(ConstructComponents.Loadout)
    if not loadout then return nil end
    ---@type string[]
    local ids = {}
    for id in pairs(loadout.weapons or {}) do ids[#ids + 1] = id end
    table.sort(ids)
    for _, id in ipairs(ids) do
        if not mountId or id == mountId then
            local def = loadout:getWeapon(id)
            local k = def and def.tool and def.tool.kind
            if (k == "mining" or k == "moon" or k == "planet" or k == "carve")
                and (not kind or k == kind) then
                return def, id
            end
        end
    end
    return nil
end

--- How long a mining cycle takes with this laser and this fit.
---@param def FittingDefinition
---@return number seconds
--- The rarer the ore, the longer a cycle (OreData.cutTime: ores.toml
--- [rarity], Config.game.mining.rarity); the ore is the job's rock's unless
--- given.
---@param itemId integer|nil
function Meridian:miningCycle(def, itemId)
    local job = self:miningJobInfo()
    itemId = itemId or (job and job.rock and job.rock.rock and job.rock.rock.itemId)
    ---@type number
    local cycle = (def.tool.cycle or 1) / self:toolRate(def.tool.kind)
    -- A lance's or Cavern Bore's cycle is the same whatever the body holds
    if def.tool.kind == "moon" or def.tool.kind == "planet" or def.tool.kind == "carve" then return cycle end
    return cycle * require("Shared.Data.OreData").cutTime(itemId)
end

--- How far off a surface a mining tool reaches: a laser's `playerRange`, a
--- lance's `lanceRange` off a moon or a planet (all times the fit's
--- scanRange).
---@param lance "moon"|"planet"|nil the body a lance is cutting (nil: a laser on a rock)
---@return number
function Meridian:miningReach(lance)
    local base = lance == "planet" and Config.game.planets.lanceRange
        or lance == "moon" and Config.game.moons.lanceRange
        or Config.game.mining.playerRange
    return base * self:fitStat("scanRange", 1)
end

--- Whether the active hull can anchor and power a lance of a kind: a Lunar
--- Lance ("moon") on a Bakunawa or a Jormungandr, a Planetary Lance
--- ("planet") only on a Jormungandr.
---@param kind "moon"|"planet"
---@return boolean
function Meridian:hasLanceFrame(kind)
    local active = PlayerFleet:active()
    local hull = active and Hulls:get(active.hullId)
    if not hull then return false end
    if kind == "planet" then return hull.planetFrame == true end
    return hull.lanceFrame == true
end

--- Lock the helm onto a body for a lance: the ship turns to face it and
--- holds there (the pilot cannot steer) until the lance stops and the
--- anchor lets go (`releaseSeconds`, Meridian:updateLanceRelease).
---@param info MineableRockInfo the body (moonInfo, planetInfo)
function Meridian:lockLance(info)
    if not self.player then return end
    self.player:setFacing(function()
        local ship = self.playerShip
        local rbCmp = ship and ship:isValid() and ship:get(PhysicsComponents.RigidBody)
        local body = rbCmp and rbCmp:getRigidBody()
        if not body or not info.entity or not info.entity:isValid() then return nil end
        local mrb = info.entity:get(PhysicsComponents.RigidBody)
        local mbody = mrb and mrb:getRigidBody()
        local there = mbody and mbody:getPos() or info.pos
        if not there then return nil end
        local here = body:getPos()
        local dx, dy, dz = there.x - here.x, there.y - here.y, there.z - here.z
        local len = math.sqrt(dx * dx + dy * dy + dz * dz)
        if len < 1e-6 then return nil end
        return Vec3f(dx / len, dy / len, dz / len)
    end)
end

--- The anchor letting go after the lance stopped: the ship stays held,
--- nose on the body, for `releaseSeconds`, then the helm is the pilot's.
---@param dt number
function Meridian:updateLanceRelease(dt)
    if self:harvestState() ~= HarvestState.LanceRelease then return end
    local job = self._harvestJob
    local left = ((job and job.releaseLeft) or 0) - dt
    if job then job.releaseLeft = left end
    if left > 0 then
        self:holdAnchor()
        return
    end
    self._harvestJob = nil
    self:transitionHarvestState(HarvestState.Idle, "anchor released")
    if self.player then self.player:setFacing(nil) end
    self:notify("Anchor released: the helm is yours.", { 0.78, 1.0, 0.86 })
end

--- Keep the ship still while the lance is anchored.
function Meridian:holdAnchor()
    local rbCmp = self.playerShip and self.playerShip:isValid() and self.playerShip:get(PhysicsComponents.RigidBody)
    local rb = rbCmp and rbCmp:getRigidBody()
    if rb then rb:setVelocity(Vec3f(0, 0, 0)) end
end

--- Whether a rock is within the laser's reach of the ship.
---@param info MineableRockInfo
---@return boolean
function Meridian:rockInReach(info)
    local rbCmp = self.playerShip and self.playerShip:get(PhysicsComponents.RigidBody)
    local body = rbCmp and rbCmp:getRigidBody()
    if not body or not info.pos then return false end
    -- A moon or a planet moves on its orbit: where it is now
    if info.lance and info.entity:isValid() then
        local mrb = info.entity:get(PhysicsComponents.RigidBody)
        local mbody = mrb and mrb:getRigidBody()
        if mbody then info.pos = mbody:getPos() end
    end
    return body:getPos():distance(info.pos) <= self:rockRadius(info) + self:miningReach(info.lance) * 1.05
end

--- How far a rock's surface reaches from its centre: the reach is measured
--- from there, so a big rock is mined from as far off its face as a small one.
---@param info MineableRockInfo|{ scale?: number, radius?: number, lance?: "moon"|"planet" }
---@return number
function Meridian:rockRadius(info)
    if info.lance then return info.radius or 0 end
    return (info.scale or 0) * (Config.game.mining.rockRadiusScale or 1.4)
end

--- The rock an asteroid entity is, as mineableRock describes it (nil if it
--- is not one of the spawned rocks).
---@param entity Entity
---@return MineableRockInfo|nil
function Meridian:rockInfoFor(entity)
    if Moons.isMoon(entity) then return self:moonInfo(entity) end
    if Planets.isPlanet(entity) then return self:planetInfo(entity) end
    if not entity or not self.npcs or not self.npcs.mining then return nil end
    for _, info in ipairs(AsteroidFieldSystem:getSpawnedEntities()) do
        if info.entity and info.entity.id == entity.id and info.field and info.asteroid then
            local rock = self.npcs.mining:trackAsteroid(info.field, info.asteroid,
                { x = info.pos.x, y = info.pos.y, z = info.pos.z })
            return { entity = info.entity, field = info.field, asteroid = info.asteroid,
                     pos = info.pos, scale = info.scale, rock = rock }
        end
    end
    return nil
end

--- Target a rock for the mining laser (the overview's Target on an asteroid).
---@param entity Entity
---@param name string|nil
function Meridian:targetRock(entity, name)
    local info = self:rockInfoFor(entity)
    if not info then return end
    -- The target goes by what it is (Vega II a, Vega III, an asteroid), not
    -- by what can be mined from it: that is said beside it
    local CelestialNames = require("Modules.CelestialObjects.Managers.CelestialNames")
    local title = (info.moon or info.planet) and CelestialNames:of(entity, info.moon and "Moon" or "Planet")
        or "Asteroid"
    if not self:addTarget({ entity = entity, kind = "rock", rock = info, name = title }) then return end
    self.rockTarget = info
    if info.moon then
        self:notify(string.format("Moon targeted: %s (%s)%s", title, info.rock.item,
            self:rockInReach(info) and "" or "  ·  out of a lance's reach"), { 0.8, 0.68, 0.52 })
        return
    end
    if info.planet then
        self:notify(string.format("Planet targeted: %s (%s)%s", title, info.rock.item,
            self:rockInReach(info) and "" or "  ·  out of a Planetary Lance's reach"), { 0.8, 0.68, 0.52 })
        return
    end
    self:notify(string.format("Rock targeted: %s%s", self:knowsRock(info) and info.rock.item or (name or "an unsurveyed rock"),
        self:rockInReach(info) and "" or "  ·  out of the laser's reach"), { 0.8, 0.68, 0.52 })
end

--- The mining laser, on or off (its action bar slot). It mines the targeted
--- rock, or the nearest in reach (which it then targets).
---@param mountId string|nil the laser's mount (nil: the first mining laser)
function Meridian:toggleMining(mountId)
    if self:isMining() then
        self:stopMining("Mining stopped.")
        return
    end
    if self.docked then
        self:blocked("Undock first.")
        return
    end
    ---@type MineableRockInfo|nil
    local info = self.rockTarget
    if info and (not info.entity:isValid() or info.rock.yield < 1) then
        self:releaseTarget(info.entity, true)
        info = nil
    end
    -- The tool for the target: a Planetary Lance for a planet, either lance
    -- for a moon, a laser for a rock
    ---@type FittingDefinition|nil
    local def
    ---@type string|nil
    local laserMount
    if mountId then
        def, laserMount = self:miningMount(mountId)
    else
        if info and info.planet then
            def, laserMount = self:miningMount(nil, "planet")
        elseif info and info.moon then
            def, laserMount = self:miningMount(nil, "moon")
            if not def then def, laserMount = self:miningMount(nil, "planet") end
        else
            def, laserMount = self:miningMount(nil, "mining")
        end
        if not def then def, laserMount = self:miningMount() end
    end
    if not def or not laserMount then
        self:blocked("No mining laser fitted: a Mining Laser goes on a weapon mount.")
        return
    end
    if def.tool.kind == "moon" or def.tool.kind == "planet" then
        self:startLance(laserMount, def.tool.kind, info and info.lance and info or nil)
        return
    end
    if def.tool.kind == "carve" then
        self:startCarve(laserMount, info)
        return
    end
    mountId = laserMount
    if info and info.planet then
        self:blocked("A mining laser cannot cut a planet: that takes a Planetary Lance on a Jormungandr.")
        return
    end
    if info and info.moon then
        self:blocked("A mining laser cannot cut a moon: that takes a Lunar Lance on a Bakunawa.")
        return
    end
    -- The rock targeted for mining, if there is one (targets are only ever
    -- the player's choice); else the nearest in reach, untargeted
    if info and not self:rockInReach(info) then
        self:blocked("The targeted rock is out of the laser's reach: approach it, or clear it from the targets to mine the nearest.")
        return
    end
    info = info or self:mineableRock()
    if not info then
        self:blocked("No rock in the mining laser's reach.")
        return
    end
    if PlayerCargo:get():getRoomFor(info.rock.itemId) < 1 then
        self:alert("HOLD FULL", "The hold is full.", { 1.0, 0.4, 0.3 })
        ShipVoice.play("cargo_full")
        return
    end
    -- Somebody's claim: said once, with the way to a permit
    if not MiningClaims:mayStart(self, info.rock) then return end
    local now = self.simTime or 0
    if not self:beginHarvestState(HarvestState.Mining, {
        mountId = mountId, rock = info, progress = 0,
        permitted = not MiningClaims:rockPoaching(info.rock, now),
        hadPermit = MiningClaims:permitLeft(now) > 0,
    }, "mining started") then
        return
    end
    MiningBeam:start(self.playerShip, info.entity, function()
        return self:mountPosition(mountId)
    end, "mining", false)
    FeedbackCue.emit("harvest_engage")
end

--- Fire a Cavern Bore at a belt asteroid to structurally hollow it out into a
--- concealed player Asteroid Hideout (requires 1 Hideout Anchor Kit in cargo).
---@param mountId string
---@param target MineableRockInfo|nil
function Meridian:startCarve(mountId, target)
    if target and (target.moon or target.planet) then
        self:blocked("A Cavern Bore hollows belt asteroids — target an asteroid in a belt.")
        return
    end
    local info = target
    if info and not self:rockInReach(info) then
        self:blocked("Targeted asteroid is out of Cavern Bore reach: close in on it.")
        return
    end
    info = info or self:mineableRock()
    if not info or info.moon or info.planet then
        self:blocked("No belt asteroid within Cavern Bore reach.")
        return
    end

    local kitDef = PlayerStations.kitOf("hideout")
    local hold = PlayerCargo:get()
    if not kitDef or hold:count(kitDef.id) < 1 then
        self:blocked("Need a Hideout Anchor Kit in your cargo hold to seal and anchor the carved cavern.")
        return
    end

    -- Ensure spacing from existing stations and gates so the carved hideout sits clear
    local rockPos = info.pos
    if not rockPos and info.entity and info.entity:isValid() then
        local rbCmp = info.entity:get(PhysicsComponents.RigidBody)
        local rb = rbCmp and rbCmp:getRigidBody()
        rockPos = rb and rb:getPos() or nil
    end
    if not rockPos then
        self:blocked("Could not lock onto asteroid coordinates.")
        return
    end
    local minSpace = (Config.game.outposts and Config.game.outposts.minSpacing) or Units.km(12)
    local places = self.npcs and self.npcs.places
    if places and places.docks then
        for _, dock in ipairs(places.docks) do
            if dock.position and rockPos:distance(dock.position) < minSpace then
                self:blocked("Too close to an existing station to carve a hidden hideout here.")
                return
            end
        end
    end

    if not self:beginHarvestState(HarvestState.Carving, {
        mountId = mountId,
        rock = info,
        progress = 0,
        carveStage = 0,
        kitItemId = kitDef.id,
        carvePos = rockPos,
    }, "carve started") then
        return
    end
    if self.rockTarget ~= info then self:targetRock(info.entity) end
    MiningBeam:start(self.playerShip, info.entity, function()
        return self:mountPosition(mountId)
    end, "lance", false)
    FeedbackCue.emit("harvest_engage")
    self:notify("Cavern Bore engaged — hollowing asteroid into a concealed Asteroid Hideout...",
        { 1.0, 0.72, 0.32 })
end

--- Finish structural carving: consume the Hideout Anchor Kit, clear the host rock,
--- deploy and spawn the player's permanent carved-cave Asteroid Hideout.
---@param job HarvestJob
function Meridian:completeCarveHideout(job)
    local info = job.rock
    local kitId = job.kitItemId
    local rockPos = job.carvePos or (info and info.pos)
    self:stopMining()
    if not rockPos or not kitId then return end

    local hold = PlayerCargo:get()
    if hold:remove(kitId, 1) < 1 then
        self:blocked("Hideout Anchor Kit missing from cargo hold — excavation aborted.")
        return
    end

    -- Clear the original belt rock so the carved-cave base replaces it cleanly
    if info and info.rock then
        info.rock.yield = 0
        if info.field and info.asteroid then
            AsteroidFieldSystem:onAsteroidMined(info.field, info.asteroid, info.entity, self:shipPosition())
        end
        if info.entity and info.entity:isValid() then
            self:releaseTarget(info.entity, true)
        end
    end

    local sysId = self.currentSystemId or 1
    local system = self.galaxy and self.galaxy.systems and self.galaxy.systems[sysId]
    local seedPart = (info and info.asteroid and tonumber(info.asteroid.rotSeed)) or math.floor((self.simTime or 0) * 100)
    local anchor = {
        id = string.format("c:%d:%d", sysId, math.floor(math.abs(seedPart))),
        position = { x = rockPos.x, y = rockPos.y, z = rockPos.z },
    }
    local record = PlayerStations:deploy("hideout", sysId, anchor, system and system.name)
    if not record then
        hold:add(kitId, 1)
        return
    end

    self:buildPlayerStation(record)
    local entry = self.playerStationEntities and self.playerStationEntities[#self.playerStationEntities]
    local places = self.npcs and self.npcs.places
    if entry and places then
        local dock = self:openPlayerStation(entry, places.docks)
        if dock then
            table.insert(places.stations, dock.position)
        end
    end
    require("Modules.Exploration.Managers.CapitalBerths"):enterSystem(self)
    SystemOverview:invalidate()
    if self.mapState then
        self.mapState._entityListBuilt = false
    end

    self:notify(string.format("%s hollowed and sealed — stealth transponder online, fence & 2 private lines active.",
        record.name), { 0.32, 0.96, 0.65 })
    ShipVoice.play("outpost_online")
    self:autosave()
end

--- Fire a lance at the given moon or planet, else the nearest in its reach:
--- a Lunar Lance ("moon") cuts moons, from a Bakunawa's or a Jormungandr's
--- frame; a Planetary Lance ("planet") cuts planets and moons, only from a
--- Jormungandr's. Only from a near stop: the ship anchors, the lance charges
--- for `deploySeconds`, then cuts a cycle at a time until stopped; the ship
--- is held still until then.
---@param mountId string the lance's mount
---@param kind "moon"|"planet" the lance's kind
---@param target MineableRockInfo|nil the targeted body (moonInfo, planetInfo)
function Meridian:startLance(mountId, kind, target)
    local cfg = Config.game.moons
    local lanceName = kind == "planet" and "Planetary Lance" or "Lunar Lance"
    if not self:hasLanceFrame(kind) then
        self:blocked(kind == "planet" and "A Planetary Lance needs a Jormungandr's frame to fire."
            or "A Lunar Lance needs a Bakunawa's anchoring frame to fire.")
        return
    end
    if target and target.planet and kind ~= "planet" then
        self:blocked("A Lunar Lance cannot cut a planet: that takes a Planetary Lance on a Jormungandr.")
        return
    end
    local info = target
    if not info then
        info = kind == "planet" and (self:planetInReach() or self:moonInReach()) or self:moonInReach()
    end
    if not info then
        self:blocked(kind == "planet"
            and string.format("No planet or moon within the Planetary Lance's reach (%d km off a planet).",
                math.floor(Units.toKm(self:miningReach("planet")) + 0.5))
            or string.format("No moon within the Lunar Lance's reach (%d km off the surface).",
                math.floor(Units.toKm(self:miningReach("moon")) + 0.5)))
        return
    end
    if not self:rockInReach(info) then
        self:blocked(string.format("The targeted %s is out of the %s's reach: close in on it.", info.lance, lanceName))
        return
    end
    if info.rock.yield < 1 then
        self:blocked(string.format("This %s's deposit is cut out for now: it grows back slowly.", info.lance))
        return
    end
    local ship = self.playerShip
    if not ship then return end
    ---@type { ProfileOf: fun(ship: Entity): { maxSpeed: number } }|nil
    local profile = ConstructComponents.FlightProfile
    local top = profile and profile.ProfileOf(ship).maxSpeed or Config.game.shipFlight.maxSpeedGame
    if ShipFlightSystem:getSpeed(ship) > cfg.anchorSpeed * top then
        self:blocked(string.format("Come to a stop to anchor the %s.", lanceName))
        return
    end
    if PlayerCargo:get():getRoomFor(info.rock.itemId) < 1 then
        self:alert("HOLD FULL", "The hold is full.", { 1.0, 0.4, 0.3 })
        ShipVoice.play("cargo_full")
        return
    end
    if not self:beginHarvestState(HarvestState.LanceDeploy, {
        mountId = mountId,
        rock = info,
        progress = 0,
        deploy = cfg.deploySeconds,
    }, "lance deploy started") then
        return
    end
    if self.rockTarget ~= info then self:targetRock(info.entity) end
    self:holdAnchor()
    self:lockLance(info)
    FeedbackCue.emit("harvest_engage")
    self:notify(string.format("Anchoring: the %s fires on %s in %ds.", lanceName, info.rock.item,
        math.floor(cfg.deploySeconds + 0.5)), { 0.78, 1.0, 0.86 })
end

--- Where the player's hull fires its bow weapon from (a lance's spinal
--- barrel), in the world; nil for a hull without one.
---@return Position|nil
function Meridian:bowMuzzle()
    local ship = self.playerShip
    if not (ship and ship:isValid()) then return nil end
    local rbCmp = ship:get(PhysicsComponents.RigidBody)
    local shipData = rbCmp and rbCmp:getRigidBody() and ship:get(ConstructComponents.ShipData)
    local meta = shipData and shipData:getGenerationMetadata()
    local reach = meta and ShipModels.BOW_MUZZLE[meta.archetype or ""]
    local length = meta and meta.dimensions and meta.dimensions.length
    if not (rbCmp and reach and length) then return nil end
    -- The hull's own space has its bow ahead (+z), as the engines' (ShipModels)
    return rbCmp:toWorldScaled(Vec3f(0, 0, length * 0.5 * reach))
end

--- Stop the mining laser, with a word why (nil: say nothing).
---@param why string|nil
---@param color number[]|nil
function Meridian:stopMining(why, color)
    if not self:isMining() then return end
    self:stopAllHarvesting({ why = why, color = color })
end

end
