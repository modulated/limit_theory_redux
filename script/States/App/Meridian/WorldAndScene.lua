-- Meridian domain controller: WorldAndScene
-- Attached onto the Meridian state table by script/States/App/Meridian.lua.

---@class (exact) WorldAndSceneMockDeps
---@field Registry Registry
---@field CoreComponents table<string, Component>
---@field PhysicsComponents table<string, Component>
---@field ConstructComponents table<string, Component>
---@field EconomyComponents table<string, Component>
---@field Polities Polities
---@field Factions Factions
---@field WeaponBattery WeaponBattery|fun(armed: ArmedShipConstruction|WeaponBatteryConstruction, opts?: WeaponBatteryOptions): WeaponBattery
---@field StationGenerator { createStation: fun<S>(self: S, seed: integer, cfg: { archetype?: string, family?: string, position?: Position, scale?: number }): Entity }
---@field StationNames { forStation: fun<S>(system: S, idx: integer): string }
---@field LunarOps { at: fun(): LunarOp|nil }
---@field ProductionSystem { standingCrew: fun(): integer, assign: fun() }
---@field StationTradeSystem { stock: fun() }
---@field PlayerStations { inSystem: fun(): PlayerStation[] }

---@overload fun(MeridianClass: Meridian, D: WorldAndSceneMockDeps)
---@param MeridianClass Meridian
---@param D MeridianDeps
return function(MeridianClass, D)
    -- Declared here so the methods below extend the class
    ---@class (exact) Meridian
    local Meridian = MeridianClass
    local UIViewInGame = D.UIViewInGame
    local Registry = D.Registry
    local CoreComponents = D.CoreComponents
    local PhysicsComponents = D.PhysicsComponents
    local ConstructComponents = D.ConstructComponents
    local CelestialComponents = D.CelestialComponents
    local EconomyComponents = D.EconomyComponents
    local CameraManager = D.CameraManager
    local GravityWellSystem = D.GravityWellSystem
    local AsteroidFieldSystem = D.AsteroidFieldSystem
    local SystemOverview = D.SystemOverview
    local UniverseManager = D.UniverseManager
    local SolarSystemVisualizer = D.SolarSystemVisualizer
    local CoordinateRebaser = D.CoordinateRebaser
    local OrbitalSystem = D.OrbitalSystem
    local SystemMap = D.SystemMap
    local StationGenerator = D.StationGenerator
    local StationNames = D.StationNames
    local PlayerStations = D.PlayerStations
    local BountyBoard = D.BountyBoard
    local ContractBoard = D.ContractBoard
    local SalvageSites = D.SalvageSites
    local ResourceZones = D.ResourceZones
    local MarketEvents = D.MarketEvents
    local Attrition = D.Attrition
    local Copy = require("Shared.Copy")
    local Demand = D.Demand
    local Freight = D.Freight
    local PriceHistory = D.PriceHistory
    local Wanted = D.Wanted
    local PlayerForces = D.PlayerForces
    local LootSystem = D.LootSystem
    local GalaxyMap = D.GalaxyMap
    local Reputation = D.Reputation
    local Polities = D.Polities
    local EnginePlumeSystem = D.EnginePlumeSystem
    local PlayerWallet = D.PlayerWallet
    local PlayerCargo = D.PlayerCargo
    local PlayerFactories = D.PlayerFactories
    local MarketSystem = D.MarketSystem
    local GalaxyEconomy = D.GalaxyEconomy
    local MarketIntel = D.MarketIntel
    local StationTradeSystem = D.StationTradeSystem
    local ProductionSystem = D.ProductionSystem
    local LunarOps = D.LunarOps
    local Factions = D.Factions
    local GunshipRecipe = D.GunshipRecipe
    local PlayerFleet = D.PlayerFleet
    local AbilitySystem = D.AbilitySystem
    local Fittings = D.Fittings
    local ArmedShipBuilder = D.ArmedShipBuilder
    local HullSizeClass = require("Shared.Helpers.HullSizeClass")
    local WeaponBattery = D.WeaponBattery
    local releaseGpuMemory = D.releaseGpuMemory

---@return string
---@param index integer the station's place in its system
---@param systemId integer|nil default the current system
function Meridian:stationKey(index, systemId)
    return string.format("%d:%d", systemId or self.currentSystemId or 1, index)
end

--- The NPC ships the current system's hostility calls for.
function Meridian:populateSystem()
    require("Modules.Constructs.Managers.CarrierBays").reset()
    require("Modules.Constructs.Managers.Drones").reset()
    self.npcs:clear()
    if not self:isTravelGame() then return end
    local places = { stations = {}, gates = self.jumpGates or {}, pointsOfInterest = {} }
    for _, station in ipairs(self.stations or {}) do
        local rbCmp = station:get(PhysicsComponents.RigidBody)
        if rbCmp and rbCmp:getRigidBody() then
            table.insert(places.stations, rbCmp:getRigidBody():getPos())
        end
    end
    for _, planet in ipairs(self.planets or {}) do
        local transform = planet:get(PhysicsComponents.Transform)
        if transform then
            local p = transform:getPos()
            local r = math.max(transform:getScale() or 0, 1.0)
            local safe = r * 2.2 + 3.0
            table.insert(places.pointsOfInterest, Position(p.x + safe, p.y, p.z))
        end
    end
    -- (No belt here: a belt rings the star, so its centre is the star's.
    -- Pirates lie in wait among a belt's rocks instead: Think.lurkSpot.)
    -- Nothing in the star's radiation (StarHazard.keepOut)
    local StarHazard = require("Modules.Exploration.Managers.StarHazard")
    ---@type Position[]
    local pois = places.pointsOfInterest
    for i, p in ipairs(pois) do
        local safe = StarHazard.keepOut(self, p)
        pois[i] = Position(safe.x, safe.y, safe.z)
    end
    -- Stations are docks (Legacy Dockable), owned by Config.game.docking.owner
    local system = self.galaxy and self.galaxy.systems[self.currentSystemId]
    ---@type table<string, boolean>
    local usedStationNames = {}
    places.docks = {}
    for listed, station in ipairs(self.stations or {}) do
        local index = station.stationPlace or listed
        local rbCmp = station:get(PhysicsComponents.RigidBody)
        local body = rbCmp and rbCmp:getRigidBody()
        if body then
            -- The key the player's hangar and leases are filed under: the
            -- system and the station's place in it, which is stable because
            -- a system's stations are built from the system's own seed
            local key = self:stationKey(index)
            local label = StationNames.forStation(system, index, {
                station = station,
                fallbackSeed = self.seed,
                used = usedStationNames,
            })
            for _, entry in ipairs(self.labeledEntities or {}) do
                if entry.entity == station then
                    entry.label = label
                    break
                end
            end
            table.insert(places.docks, {
                entity = station,
                label = label,
                key = key,
                position = body:getPos(),
                radius = body:getBoundingRadius(),
                -- (a garrison is the realm's own)
                faction = Factions.here(station.stationArchetype == "garrison" and Factions.Security or Config.game.docking.owner),
                observatory = station.stationArchetype == "observatory" or nil,
            })
            -- The orders the player left here, back in the book, and (loading)
            -- the stock the save had
            MarketSystem:unpark(station, key)
            -- Back in a system: the shelves as the background economy left
            -- them (a save's, for the system it was saved in, win)
            GalaxyEconomy:restore(key, station, self.simTime or 0)
            self:applySavedStationStock(station, key)
            -- What the player's lines made here while they were away
            for _, event in ipairs(PlayerFactories:catchUp(station, key, self.simTime or 0)) do
                self:logMessage(event.text, { 0.6, 0.9, 1.0 })
            end
        end
    end
    -- A dangerous system may hide a pirate hideout among its stations
    self:markHideout(places.docks)
    -- The player's outposts are docks too, filed under their own keys
    for _, entry in ipairs(self.playerStationEntities or {}) do
        local dock = self:openPlayerStation(entry, places.docks)
        if dock then table.insert(places.stations, dock.position) end
    end
    places.belts = self.beltEntities or {}
    -- The background economy: this system's live now (its stations took
    -- their ledgers above), every other system has stations to keep going,
    -- visited or not
    GalaxyEconomy:dropSystem(self.currentSystemId or 1)
    GalaxyEconomy:seedGalaxy(self.galaxy, self.currentSystemId or 1, self.simTime or 0)
    self.npcs:setPlaces(places)
    self.npcs:setPlayer(self.playerShip)
    self:updatePlayerVisibility()

    system = self.galaxy and self.galaxy.systems[self.currentSystemId]
    local level, hostilityIdx = self:currentHostility()
    require("Modules.Economy.Managers.MiningClaims"):enterSystem(self.currentSystemId or 1, hostilityIdx or 0)
    if level then
        self.npcs:populate(level, system and system.seed or assert(self.seed, "a system is populated after the game's seed is set"),
            self.currentSystemId or 1, self.simTime or 0)
    end
    -- The player's own ships in this system, back at their posts
    self:spawnPlayerForces()
    -- A capital's moon mining operation, anchored off its moon
    self:spawnLunarOperation()
    -- Salvage sites, resource zones & unstable anomalies in this system
    SalvageSites:enterSystem(self)
    -- The belts' dense asteroid fields, as places to fly to (before the zones: a
    -- rift may open beside one, and turn it)
    require("Modules.Exploration.Managers.AsteroidFields"):enterSystem(self)
    ResourceZones:enterSystem(self)
    require("Modules.Exploration.Managers.OreTurning"):enterSystem(self)
    require("Modules.Exploration.Managers.CapitalBerths"):enterSystem(self)
    require("Modules.Exploration.Managers.UnstableAnomalies"):enterSystem(self)
    require("Modules.Exploration.Managers.SurveyMarkers"):enterSystem(self)
    require("Modules.Exploration.Managers.Landmarks"):enterSystem(self)
    -- Bounty targets in this system: built where they were
    BountyBoard:enterSystem(self)
    ContractBoard:enterSystem(self)
    require("Modules.NPC.StationSieges").enter(self)
end

--- A station destroyed: its hulk stays where it is, dark, and out of every
--- list a station is in.
---@param entity Entity
---@param label string what it is called now
function Meridian:retireStation(entity, label)
    for i = #(self.stations or {}), 1, -1 do
        if self.stations[i] == entity then table.remove(self.stations, i) end
    end
    table.insert(self.sceneEntities, { entity = entity, ownsBody = true })
    if entity.weaponBattery then
        self.weaponCombat:removeBattery(entity.weaponBattery)
        entity.weaponBattery = nil
    end
    local health, targetable = entity:get(CoreComponents.Health), entity:get(ConstructComponents.Targetable)
    if health then health:setCurrentHealth(0) end
    if targetable then targetable:setEnabled(false) end
    for _, entry in ipairs(self.labeledEntities or {}) do
        if entry.entity == entity then entry.label, entry.color = label, { 0.55, 0.58, 0.62 } end
    end
    if self:isTarget(entity) then self:releaseTarget(entity, true) end
    SystemOverview:invalidate()
end

--- A new game starts in a new galaxy, in its first
--- system, with no course.
function Meridian:resetGalaxy()
    self.galaxy = nil
    require("Modules.NPC.Polities"):reset()
    self.currentSystemId = 1
    self.course = nil
    self.jump = nil
    Reputation:reset()
    require("UI.HmGui.Views.Gameplay.AckAlertsPanel").clear()
    BountyBoard:reset()
    ContractBoard:reset()
    require("Modules.NPC.FactionRanks"):reset()
    SalvageSites:reset()
    ResourceZones:reset()
    require("Modules.Exploration.Managers.Rifts").reset()
    require("Modules.Exploration.Managers.OreTurning"):reset()
    require("Modules.CelestialObjects.Managers.SkyEvents"):reset()
    require("Modules.Economy.Managers.MiningClaims"):reset()
    require("Modules.NPC.Managers.MiningField").reset()
    require("Modules.Exploration.Managers.UnstableAnomalies"):reset()
    require("Modules.Sensors.SignalTracker"):reset()
    self._cachedMapNpcs = nil
    require("Modules.Sensors.PirateIntel"):reset()
    require("Modules.Exploration.Managers.AsteroidFields"):clear()
    require("Modules.Exploration.Managers.SurveyMarkers"):clear()
    require("Modules.Exploration.Managers.Landmarks"):reset()
    require("UI.MeridianChart").reset()
    require("Modules.Progression.ProfessionTracks"):reset()
    Wanted:reset()
    self.revengeTimer = nil
    MarketSystem:resetParked()
    -- Which factions the player chose to turn against: asked afresh each game
    self.hostilityAccepted = {}
    self.revealedHideouts = {}
    PlayerWallet:reset()
    -- What the start gives (Config/Scenarios: `start`), else GameConfig's
    local start = self.scenario and self.scenario.start or {}
    if start.credits then PlayerWallet.balance = start.credits end
    PlayerCargo:reset()
    PlayerFactories:reset()
    PlayerStations:reset()
    PlayerForces:reset()
    MarketIntel:reset()
    require("Modules.Exploration.Managers.SystemSurveyLog"):reset()
    require("Modules.Economy.Managers.ShipInsurance"):reset()
    require("Modules.NPC.PlayerFaction"):reset()
    require("Modules.NPC.PlayerArmy"):reset()
    require("Modules.NPC.SovereignCampaign"):reset()
    require("Modules.Economy.Managers.Relief"):reset()
    require("Modules.Economy.Managers.StationEquity"):reset()
    require("Modules.NPC.Infamy"):reset()
    require("Modules.NPC.Renown"):reset()
    require("Modules.NPC.PirateLord"):reset()
    require("Modules.NPC.SovereignResearch"):reset()
    require("Modules.Economy.Managers.Logistics"):reset()
    require("Modules.Economy.Managers.MarketNews"):reset()
    require("Modules.Progression.Academy"):reset()
    GalaxyEconomy:reset()
    MarketEvents:reset()
    require("Modules.Economy.Managers.MarketTides"):reset()
    require("Modules.Navigation.Managers.GateRaids").reset()
    require("Modules.Navigation.Managers.Navigators").reset()
    require("Modules.NPC.Proctors").reset()
    require("Modules.NPC.StrayRaids").reset()
    require("Modules.NPC.RiftEntities").reset()
    require("Modules.NPC.RiftHunters").reset()
    require("Modules.NPC.BountyTricks").reset()
    require("Modules.NPC.Hunts").reset()
    require("Modules.NPC.Residents").reset()
    LootSystem.waiting = nil
    require("Modules.NPC.LostDrones").reset()
    require("Modules.NPC.Outcasts").reset()
    require("Modules.NPC.Encounters").reset()
    require("Modules.NPC.StationSieges").reset()
    require("Modules.NPC.Garrisons").reset()
    Attrition:reset()
    Demand:reset()
    Freight.reset()
    PriceHistory:reset()
    self:connectMarket()
    -- The ship a new game starts in: empty slots but for what it comes with
    AbilitySystem:reset()
    require("Modules.Constructs.Systems.Deception").reset()
    PlayerFleet:reset(start.hull or Config.game.fitting.startingHull)
    for _, name in ipairs(start.modules or Config.game.fitting.startingModules) do
        local def = Fittings:getByName(name)
        if def then
            PlayerFleet:grantModule(def)
        else
            Log.Warn("The starting modules name no fitting: %s", tostring(name))
        end
    end
    -- Guns go in mounts, which only exist once the ship is built: they are
    -- put in the first that takes them then (PlayerFleet:restore)
    for _, name in ipairs(start.weapons or Config.game.fitting.startingWeapons or {}) do
        local def = Fittings:getByName(name)
        if not (def and PlayerFleet:grantWeapon(def)) then
            Log.Warn("The starting weapons name no weapon: %s", tostring(name))
        end
    end
    self.simTime = 0
    self.messageLog = {}
    self.messageLogVersion = 0
    self.docked = nil
    self.cloak = { charge = Config.game.cloak.maxCharge, active = false }
    if self.galaxyMapState then GalaxyMap:reset(self.galaxyMapState) end
end

--- Run the scenario's setup (after the scene and the player controller exist).
function Meridian:setupScenario()
    ---@type MeridianScenarioData
    local scenarioData = {}
    self.scenarioData = scenarioData
    -- The speed effects, as Settings has them (a scenario may try others)
    require('Modules.Rendering.Systems.SpeedFeelSystem'):enable(self)
    if self.scenario.setup then
        self.scenario.setup(self)
    end
    -- The scenario's text, which the HUD shows under its zone line
    local overlayLines = self.scenario.overlayLines
    UIViewInGame:setOverlayLines(overlayLines and function() return overlayLines(self) end or nil)
    -- Scenario HUD components (e.g. SensorTestbed), or Meridian's live tactical sensor HUD
    local MeridianSensors = require("Modules.Sensors.MeridianSensors")
    UIViewInGame:setScenarioHud(MeridianSensors:setup(self))
end

--- Orbits, gravity wells and the maps' entity lists, after the scene changed.
function Meridian:collectSceneSystems()
    self.orbiters, self.followers = OrbitalSystem:collectOrbiters(self.universe)
    GravityWellSystem:collectZones(self.universe)
    self.mapState._entityListBuilt = false
    SystemMap:collectEntities(self.mapState, self.universe, self.playerShip, self:refreshMapNpcs())
end

--- Generate the universe through UniverseManager + SolarSystemVisualizer.
---@param ruleset Ruleset
---@param seed GameSeed the star system's seed
function Meridian:generateUniverse(ruleset, seed)
    self.universe = UniverseManager:createUniverse(ruleset, seed)

    if not self.universe then
        Log.Error("Failed to generate universe!")
        return
    end

    -- Rebase all entities to star-system-local coordinates (near origin)
    self.systemOrigin = CoordinateRebaser:rebaseStarSystem(self.universe)
    self.starSystem = nil
    local universeChildren = self.universe:get(CoreComponents.Children)
    if universeChildren then
        for child in universeChildren:iterChildren() do
            if tostring(child):find("StarSystemEntity") then
                self.starSystem = child
                break
            end
        end
    end

    SolarSystemVisualizer:materialize(self.universe, self.world)

    self.planets = {}
    self.labeledEntities = {}
    self.beltEntities = {}
    self.starEntity = nil
    self.travelBodies = {}
    self:nameCelestials()
    self:collectEntities(self.universe)
    -- The planets, moons and star the travel drive drops out short of
    require("Modules.Constructs.Systems.TravelDriveSystem"):setBodies(self.travelBodies)
end

--- Something a scenario added to the scene: it is removed with the scene
--- (Back to Main Menu, a jump), and labelled if it has a label.
---@param entity Entity
---@param options { label: string|nil, addBody: boolean|nil, bodyAdded: boolean|nil }|nil addBody: put its rigid body into the physics world (and take it out again on removal); bodyAdded: it is in the world already (take it out on removal)
function Meridian:addSceneEntity(entity, options)
    options = options or {}
    local ownsBody = options.bodyAdded == true
    if options.addBody then
        local rbCmp = entity:get(PhysicsComponents.RigidBody)
        if rbCmp and rbCmp:getRigidBody() then
            self.world:addRigidBody(rbCmp:getRigidBody())
            ownsBody = true
        end
    end
    table.insert(self.sceneEntities, { entity = entity, ownsBody = ownsBody })
    if options.label then
        table.insert(self.labeledEntities, { entity = entity, label = options.label })
    end
end

--- A construct (ConstructManager handle) a scenario added: destroyed with the
--- scene, and labelled if it has a label.
---@param handle ConstructHandle
---@param label string|nil
function Meridian:addSceneConstruct(handle, label)
    table.insert(self.sceneConstructs, handle)
    if label then
        table.insert(self.labeledEntities, { entity = handle.root, label = label })
    end
end

---@param labels { entity: Entity, label: string }[]|nil
---@param entity Entity
local function forgetLabel(labels, entity)
    if not labels then return end
    for i = #labels, 1, -1 do
        if labels[i].entity == entity then
            table.remove(labels, i)
        end
    end
end

--- Remove something `addSceneEntity` added, now.
---@param entity Entity
function Meridian:removeSceneEntity(entity)
    for i, item in ipairs(self.sceneEntities) do
        if item.entity == entity then
            if item.ownsBody then
                local rbCmp = entity:get(PhysicsComponents.RigidBody)
                if rbCmp and rbCmp:getRigidBody() then
                    self.world:removeRigidBody(rbCmp:getRigidBody())
                end
            end
            table.remove(self.sceneEntities, i)
            break
        end
    end
    forgetLabel(self.labeledEntities, entity)
    if self.player and self.player:getOrbitTarget() == entity then
        self.player:setOrbitTarget(nil)
    end
    Registry:destroyEntity(entity, Enums.Registry.EntityDestroyMode.DestroyChildren)
end

--- Destroy a construct `addSceneConstruct` added, now.
---@param handle ConstructHandle
function Meridian:removeSceneConstruct(handle)
    for i, h in ipairs(self.sceneConstructs) do
        if h == handle then
            table.remove(self.sceneConstructs, i)
            break
        end
    end
    forgetLabel(self.labeledEntities, handle.root)
    if self.player and self.player:getOrbitTarget() == handle.root then
        self.player:setOrbitTarget(nil)
    end
    self.constructManager:destroy(handle)
end

--- Start the orbit camera around an entity (a scenario's planet, station...).
---@param entity Entity
---@param distances OrbitDistances|nil zoom range, see `orbitDistances`
function Meridian:setOrbitFocus(entity, distances)
    self.player:setOrbitTarget(entity, distances)
    -- From the lit side: a little off the sun's direction, from slightly above
    local sun = CameraManager:getStarDir()
    self.player:setOrbitAngles(math.atan2(sun.x, sun.z) + 0.5, 0.25)
    self.player:setMode(Enums.CameraMode.Orbit)
end

--- A zoom range for orbiting something of this radius.
---@param radius number
---@return OrbitDistances
function Meridian:orbitDistances(radius)
    return {
        distance    = radius * 3.0,
        minDistance = radius * 1.2,
        maxDistance = radius * 40.0,
        zoomRatio   = 0.15,
    }
end

--- Remove what a game built: the scenario's things, the stations, the star
--- system and (unless kept) the player's ship.
---@param keepShip boolean|nil
function Meridian:destroyScene(keepShip)
    require('Modules.Rendering.Systems.SpeedFeelSystem'):disable()
    require('Modules.Cameras.Managers.CameraImpulse').reset(true)
    -- The overview's list and anything it set going belong to this system
    SystemOverview:invalidate()
    -- What the ship was doing goes with the scene: the laser's rock and its
    -- beam, a jump drive's charge
    self:stopAllHarvesting({ force = true })
    self:stopLunarBeams()
    self:cancelDockFade()
    require("Modules.Exploration.Managers.BerthApproach").clear(self)
    require("Modules.Physics.StationSpace").reset()
    if not self.jump then
        self:resetJumpState()
    else
        self.driveJump = nil
        self.gateSpool = nil
    end
    self.lookingAt = nil
    self:clearArrivalAction()
    self:clearAllTargets()
    self.confirmation = nil
    if self.scenario and self.scenario.teardown then
        self.scenario.teardown(self)
    end
    -- Beams, projectiles and effect lights, before the ships they came from
    if self.weaponCombat then
        self.weaponCombat:clear()
    end
    EnginePlumeSystem:clear()
    -- Bounty targets remembered (where, how hurt) before their ships go
    BountyBoard:leaveSystem(self)
    require("Modules.NPC.BountyTricks").clear()
    -- An escort under way here ends with the system
    for _, m in ipairs(ContractBoard:leaveSystem(self)) do self:notify(m.text, m.color) end
    if self.npcs then
        self.npcs:clear()
    end
    self._cachedMapNpcs = nil
    self.forceRecords = {}
    -- The board's offers are the system's; the contracts go on (their
    -- targets remembered above)
    BountyBoard:resetSystem()
    for _, n in pairs(BountyBoard.nemeses) do n.posted = nil end
    -- Canisters float in this system's space, and go with it
    LootSystem:clear()
    SalvageSites:clear()
    ResourceZones:clear()
    require("Modules.Exploration.Managers.CapitalBerths"):clear()
    require("Modules.Exploration.Managers.UnstableAnomalies"):clear()
    -- What the sensors made of this system's signals goes with it
    require("Modules.Sensors.SignalTracker"):reset()
    require("Modules.Sensors.PirateIntel"):reset()
    require("Modules.Exploration.Managers.AsteroidFields"):clear()
    require("Modules.Exploration.Managers.SurveyMarkers"):clear()
    require("Modules.Exploration.Managers.Landmarks"):clear()
    -- Before the things it may follow go
    if self.player then
        self.player:setOrbitTarget(nil)
    end

    for i = #(self.sceneEntities or {}), 1, -1 do
        self:removeSceneEntity(self.sceneEntities[i].entity)
    end
    for i = #(self.sceneConstructs or {}), 1, -1 do
        self:removeSceneConstruct(self.sceneConstructs[i])
    end

    require("Modules.NPC.StationSieges").leave()
    require("Modules.NPC.Garrisons").leave()
    for listed, station in ipairs(self.stations or {}) do
        local index = station.stationPlace or listed
        -- The player's orders here wait for the station to come back (their
        -- escrow with them), rather than going with its book
        MarketSystem:park(station, self:stationKey(index))
        local rbCmp = station:get(PhysicsComponents.RigidBody)
        if rbCmp and rbCmp:getRigidBody() then
            self.world:removeRigidBody(rbCmp:getRigidBody())
        end
        Registry:destroyEntity(station, Enums.Registry.EntityDestroyMode.DestroyChildren)
    end
    self.stations = {}
    -- The rebuild orders were these stations'; what they still wanted is
    -- shipped in off screen; their people and builders stay with them
    Attrition:reset()
    Demand:reset()
    for _, entry in ipairs(self.playerStationEntities or {}) do
        self:removeOutpostDefense(entry)
        MarketSystem:park(entry.entity, PlayerStations.keyOf(entry.record.id))
        local rbCmp = entry.entity:get(PhysicsComponents.RigidBody)
        if rbCmp and rbCmp:getRigidBody() then
            self.world:removeRigidBody(rbCmp:getRigidBody())
        end
        Registry:destroyEntity(entry.entity, Enums.Registry.EntityDestroyMode.DestroyChildren)
    end
    self.playerStationEntities = {}

    -- The gates are children of the star system: the universe takes their
    -- entities with it below, but their bodies have to leave the world first.
    for _, gate in ipairs(self.jumpGates or {}) do
        local rbCmp = gate.entity:get(PhysicsComponents.RigidBody)
        if rbCmp and rbCmp:getRigidBody() then
            self.world:removeRigidBody(rbCmp:getRigidBody())
        end
    end
    self.jumpGates = {}
    self.gateWatch = nil
    self.starSystem = nil

    AsteroidFieldSystem:cleanup(self.world)

    if self.universe then
        Registry:destroyEntity(self.universe, Enums.Registry.EntityDestroyMode.DestroyChildren)
        self.universe = nil
    end

    if not keepShip then
        if self.playerShipHandle then
            self.constructManager:destroy(self.playerShipHandle)
        elseif self.playerShip then
            Registry:destroyEntity(self.playerShip, Enums.Registry.EntityDestroyMode.DestroyChildren)
        end
        self.playerShipHandle = nil
        self.playerShip = nil
    end

    self.planets = {}
    self.labeledEntities = {}
    self.starEntity = nil
    self.beltEntities = {}

    releaseGpuMemory()
end

--- Name the system's celestials (Vega, Vega II, Vega II a) after its star
--- system; everything that shows one asks CelestialNames. Run when the
--- system is built, and again once a new game's galaxy exists (it is made
--- after the first system, and gives the system its name): the labels in
--- space and the overview take the names then.
function Meridian:nameCelestials()
    if not self.universe then return end
    local CelestialNames = require("Modules.CelestialObjects.Managers.CelestialNames")
    local system = self.galaxy and self.galaxy.systems and self.galaxy.systems[self.currentSystemId]
    CelestialNames:name(self.universe, system and system.name or nil)
    for _, entry in ipairs(self.labeledEntities or {}) do
        entry.label = CelestialNames:of(entry.entity, entry.label) or entry.label
    end
    SystemOverview:invalidate()
end

--- Walk the generated universe and collect planets/labels/star/belts.
---@param entity Entity
function Meridian:collectEntities(entity)
    local name = tostring(entity)
    -- The label in space: the celestial's chart name, or what kind it is
    -- until it has one (never `name`, the entity's type and id, which is
    -- for code: "PlanetEntity(57)")
    local CelestialNames = require("Modules.CelestialObjects.Managers.CelestialNames")
    local label = CelestialNames:of(entity, CelestialNames.kindOf(entity) or "Unknown")

    local bodies = self.travelBodies or {}
    self.travelBodies = bodies
    if name:find("PlanetEntity") then
        table.insert(self.planets, entity)
        table.insert(self.labeledEntities, { entity = entity, label = label })
        table.insert(bodies, { entity = entity, kind = "planet" })
    elseif name:find("MoonEntity") then
        -- (labelled only near its planet: Moons.shown)
        table.insert(self.labeledEntities, { entity = entity, label = label, isMoon = true })
        table.insert(bodies, { entity = entity, kind = "moon" })
    elseif name:find("StarEntity") then
        self.starEntity = entity
        table.insert(bodies, { entity = entity, kind = "star" })
    elseif name:find("AsteroidBeltEntity") then
        table.insert(self.beltEntities, entity)
    end

    local childrenCmp = entity:get(CoreComponents.Children)
    if childrenCmp then
        for child in childrenCmp:iterChildren() do
            self:collectEntities(child)
        end
    end
end

--- Where the player's ship starts when the scenario doesn't say: next to the
--- belt rock nearest the first planet (so the first thing the player sees is
--- a rock up close, with the ring/planet nearby); without rocks, just outside
--- the first planet; without planets, well clear of the star.
---@return Position
function Meridian:defaultShipSpawn()
    local cfg = self.cfg
    local planet = self.planets and self.planets[1]

    if planet then
        local planetPos = planet:get(PhysicsComponents.Transform):getPos()

        -- Nearest belt asteroid to the planet: belt data is baked
        -- relative to the belt's render origin (the parent body when one
        -- exists, else the belt's own transform).
        local beltEntity = self.beltEntities and self.beltEntities[1]
        local beltCmp = beltEntity and beltEntity:get(CelestialComponents.AsteroidBelt)
        local asteroids = beltCmp and beltCmp:getAsteroidData() or {}

        local ox, oy, oz = 0, 0, 0
        if beltEntity then
            local originEntity = beltEntity
            local parentCmp = beltEntity:get(CoreComponents.Parent)
            if parentCmp then
                local p = parentCmp:getParent()
                if p and p:get(PhysicsComponents.Transform) then originEntity = p end
            end
            local t = originEntity:get(PhysicsComponents.Transform)
            if t then local p = t:getPos() ox, oy, oz = p.x, p.y, p.z end
        end

        local bestIdx, bestDistSq = 1, math.huge
        for i = 1, #asteroids do
            ---@type { px: number, py: number, pz: number, scale: number }
            local a = asteroids[i]
            local dx = (ox + a.px) - planetPos.x
            local dy = (oy + a.py) - planetPos.y
            local dz = (oz + a.pz) - planetPos.z
            local d = dx * dx + dy * dy + dz * dz
            if d < bestDistSq then bestDistSq = d; bestIdx = i end
        end

        ---@type { px: number, py: number, pz: number, scale: number }|nil
        local a = asteroids[bestIdx]
        if a then
            -- Just off the rock's surface, on the side away from the planet
            local ax, ay, az = ox + a.px, oy + a.py, oz + a.pz
            local clearDist = a.scale * 2.0
            local px, py, pz = planetPos.x, planetPos.y, planetPos.z
            ---@type number
            local nx = ax - px
            ---@type number
            local ny = ay - py
            ---@type number
            local nz = az - pz
            local len = math.sqrt(nx * nx + ny * ny + nz * nz)
            if len > 1e-9 then nx, ny, nz = nx / len, ny / len, nz / len end
            return Position(ax + nx * clearDist, ay + ny * clearDist, az + nz * clearDist)
        end

        -- No rocks: just outside the planet, on its side away from the star
        local radius = planet:get(PhysicsComponents.Transform):getScale()
        local sx, sy, sz = 0, 0, 0
        if self.starEntity then
            local t = self.starEntity:get(PhysicsComponents.Transform)
            if t then
                local p = t:getPos()
                sx, sy, sz = p.x, p.y, p.z
            end
        end
        ---@type number
        local nx = planetPos.x - sx
        ---@type number
        local ny = planetPos.y - sy
        ---@type number
        local nz = planetPos.z - sz
        local len = math.sqrt(nx * nx + ny * ny + nz * nz)
        if len > 1e-9 then nx, ny, nz = nx / len, ny / len, nz / len else nx, ny, nz = 1, 0, 0 end
        local d = radius * cfg.shipSpawnOffset
        return Position(planetPos.x + nx * d, planetPos.y + ny * d, planetPos.z + nz * d)
    end

    -- No planets: well clear of the star (it sits at the origin otherwise)
    if self.starEntity then
        local t = self.starEntity:get(PhysicsComponents.Transform)
        if t then
            local p = t:getPos()
            return Position(p.x + t:getScale() * cfg.starSpawnOffset, p.y, p.z)
        end
    end
    return Position(0, 0, 0)
end

--- Spawn the player's ship where the scenario says, or at the default spot.
function Meridian:spawnPlayerShip()
    local spawnPos = self.scenario.spawnShip and self.scenario.spawnShip(self) or self:defaultShipSpawn()
    self:createPlayerShip(spawnPos, Enums.ShipType.Fighter, 1, self.rng:get31())
end

--- Build a flyable ship for the player.
---@param position Position
---@param shipType integer Enums.ShipType
---@param hullIdx integer index into Config.game.shipHulls (size and mass)
---@param seed GameSeed
---@param archetype string|nil a model archetype
function Meridian:createPlayerShip(position, shipType, hullIdx, seed, archetype)
    local flightCfg = Config.game.shipFlight
    local hullCfg = Config.game.shipHulls

    -- The travel game: an armed gunship (its turrets engage hostile ships by
    -- themselves). Anything else, or a gunship that fails to build: the
    -- plain ship asked for.
    self.playerBattery = nil
    local gunship = self:isTravelGame() and Config.game.playerGunship.enabled
        and self:buildPlayerGunship(position, seed)
    if gunship then
        self.playerShipHandle = gunship.shipHandle
    else
        self.playerShipHandle = self.constructManager:createShip({
            seed = seed,
            shipType = shipType,
            config = {
                position = position,
                scale = hullCfg.scale[hullIdx],
                isKinematic = false,
                archetype = archetype,
                -- The Legacy basic and capital generators size the hull by its
                -- index; the fighter's has its own size
                hull = shipType ~= Enums.ShipType.Fighter and hullIdx or nil,
            },
        })
    end
    self.playerShip = self.playerShipHandle.root
    -- What placeShipAtArrival rebuilds after a jump
    self.playerShipSpec = { shipType = shipType, hullIdx = hullIdx, seed = seed }

    self.playerShip:add(ConstructComponents.TravelDrive())
    self.playerShip:add(ConstructComponents.AutoPilot())
    local flightCtrl = ConstructComponents.ShipFlightControl()
    self.playerShip:add(flightCtrl)

    local rbCmp = assert(self.playerShip:get(PhysicsComponents.RigidBody), "a ship has a rigid body")
    local rb = rbCmp:getRigidBody()
    rb:setMass(hullCfg.mass[hullIdx])
    rb:setDrag(flightCfg.linearDrag, flightCfg.angularDrag)
    rb:setFriction(0)
    rb:setRestitution(flightCfg.restitution or 0.15)
    rb:setSleepThreshold(0, 0)

    if self:isTravelGame() then
        -- NPCs see it, pirates shoot at it, and its death ends the game
        local activeHull = PlayerFleet.hullOf(PlayerFleet:active())
        self.playerShip:add(ConstructComponents.Targetable(
            Factions.Player,
            HullSizeClass.forHull(activeHull)))
        if self.npcs then self.npcs:setPlayer(self.playerShip) end
    end
    if gunship then
        -- Turn like the fighter: torque scaled by the size difference
        local turnScaleCfg = Config.game.playerGunship.turnScale
        ---@type number
        local turnScale
        if turnScaleCfg == "auto" then
            local ratio = rb:getBoundingRadius() / hullCfg.radius[hullIdx]
            turnScale = math.max(1, math.min(400, ratio * ratio))
        else
            turnScale = assert(tonumber(turnScaleCfg), 'playerGunship.turnScale is a number or "auto"')
        end
        flightCtrl.torqueScale = turnScale
        -- This ship's own fit goes back on: its guns, its modules and the
        -- stats they come to (PlayerFleet outlives the entity). Anything the
        -- hull has no room for goes into the station's hangar when there is
        -- one, and into the hold otherwise.
        local spare = self.docked and self.docked.key and PlayerFactories:hangar(self.docked.key)
            or PlayerCargo:get()
        local returned, lost = PlayerFleet:restore(self.playerShip, gunship.turrets, spare)
        if returned > lost then
            local kept = returned - lost
            self:notify(string.format("%s would not fit this hull; %s in %s.",
                Copy.plural(kept, "fitting"), kept == 1 and "it is" or "they are",
                spare == PlayerCargo:get() and "the hold" or "storage"),
                { 1.0, 0.7, 0.3 })
        end
        if lost > 0 then
            self:notify(string.format("No room for %s; %s gone.",
                Copy.plural(lost, "unfitted part"), lost == 1 and "it is" or "they are"),
                { 1.0, 0.4, 0.3 })
        end
        self:applyFitToShip()
        -- Only the mounts with a gun in them shoot: an empty mount has no
        -- weapon to resolve, so the battery is built from the armed ones. A
        -- ship with nothing fitted flies unarmed.
        -- Every mount, tools included (the battery has only the guns): the
        -- mining beam starts from its laser's
        self.playerMounts = gunship and gunship.turretsById or nil
        local armed = self:armedConstruction(gunship)
        if armed then
            self.playerBattery = self.weaponCombat:addBattery(WeaponBattery(armed, {
                name = "Your ship",
                aiActive = true,
                team = Factions.Player,
                hostileTeams = Factions.hostileTeams(Factions.Player),
                magazine = require("Modules.Constructs.Systems.Magazine"),
            }))
        end
        -- The mounts the battery doesn't move (the mining laser's, empty
        -- ones, or all of them when unarmed) still have to ride the ship,
        -- or they hang where it spawned
        if self.playerTurretRiders then self.weaponCombat:removeRiders(self.playerTurretRiders) end
        ---@type table<string, boolean>
        local batteryMounts = {}
        for _, mountId in ipairs(armed and armed.mountIds or {}) do batteryMounts[mountId] = true end
        self.playerTurretRiders = self.weaponCombat:addRiders(gunship, batteryMounts)
    end

    Log.Debug("Player ship spawned at (%.1f, %.1f, %.1f)", position.x, position.y, position.z)
end

--- The construction a weapon battery should be built from: the same ship,
--- with only the mounts that have a gun in them.
---
--- A turret has to name a weapon it can resolve, so an empty mount cannot
--- simply be left blank -- it is left out of the battery instead, and its
--- turret neither tracks nor fires. Nothing fitted at all means no battery:
--- the ship is unarmed until something goes in a mount.
---@param construction ArmedShipConstruction|nil
---@return ArmedShipConstruction|nil
function Meridian:armedConstruction(construction)
    if not construction then return nil end
    local loadout = construction.ship:get(ConstructComponents.Loadout)
    if not loadout then return construction end
    ---@type WeaponMount[]
    local turrets = {}
    ---@type table<string, WeaponMount>
    local turretsById = {}
    ---@type string[]
    local mountIds = {}
    for _, turret in ipairs(construction.turrets or {}) do
        local mountId = turret.component and turret.component:getMountId() or turret.mountId
        -- A gun, not a tool: the mining laser's mount is not in the battery
        local def = mountId and loadout:getWeapon(mountId)
        if def and def.weaponId then
            turrets[#turrets + 1] = turret
            turretsById[mountId] = turret
            mountIds[#mountIds + 1] = mountId
        end
    end
    if #turrets == 0 then
        Log.Debug("A ship of the player's has no gun in its mounts: flying unarmed")
        return nil
    end
    if #turrets == #(construction.turrets or {}) then return construction end
    ---@type ArmedShipConstruction
    local armed = {
        seed = construction.seed,
        streams = construction.streams,
        shipHandle = construction.shipHandle,
        ship = construction.ship,
        shipBody = construction.shipBody,
        shipRadius = construction.shipRadius,
        shipData = construction.shipData,
        discoveredMounts = construction.discoveredMounts,
        discovery = construction.discovery,
        mounts = construction.mounts,
        mountIds = mountIds,
        loadout = construction.loadout,
        loadoutByMount = construction.loadoutByMount,
        turrets = turrets,
        turretsById = turretsById,
        generatedWeapons = construction.generatedWeapons,
        trackingModule = construction.trackingModule,
        control = construction.control,
        capacitor = construction.capacitor,
        weaponTrackingComponent = construction.weaponTrackingComponent,
        targeting = construction.targeting,
        defaultWeapon = construction.defaultWeapon,
        defaultIdentity = construction.defaultIdentity,
        beamMountCount = construction.beamMountCount,
        projectileMountCount = construction.projectileMountCount,
    }
    return armed
end

--- The player's gunship (an ArmedShipBuilder construction), or nil if it
--- could not be built (logged; the caller builds the plain ship instead).
---@param position Position
---@param seed GameSeed
---@return ArmedShipConstruction|nil construction
function Meridian:buildPlayerGunship(position, seed)
    local cfg = Config.game.playerGunship
    -- The hull being flown decides the mounts, the capacitor, the stats and
    -- the size; the fit decides everything else (PlayerFleet, HullDefs)
    local hull = PlayerFleet.hullOf(PlayerFleet:active())
    local stats = hull and PlayerFleet:stats()
        or { maxHealth = cfg.maxHealth, maxShield = cfg.maxShield, shieldRegen = cfg.shieldRegen }
    ---@type boolean, ArmedShipConstruction|string
    local ok, result = pcall(function()
        return ArmedShipBuilder:build(GunshipRecipe.build(seed, Factions.Player, stats, hull), {
            constructManager = self.constructManager,
            shipConfig = {
                position = position,
                scale = PlayerFleet:scale(cfg.scale),
                isKinematic = false,
            },
        })
    end)
    if not ok then
        Log.Warn("Player gunship could not be built, flying the plain ship: %s", tostring(result))
        return nil
    end
    ---@cast result -string
    result.shipBody:setCollidable(true)
    return result
end

--- Swap the player's ship for a new one in the same place (a scenario's
--- showcase of hulls, say).
---@param shipType integer Enums.ShipType
---@param hullIdx integer index into Config.game.shipHulls
---@param seed GameSeed
---@param archetype string|nil a model archetype
function Meridian:replacePlayerShip(shipType, hullIdx, seed, archetype)
    local oldBody = self.playerShip:get(PhysicsComponents.RigidBody):getRigidBody()
    local position = oldBody:getPos()
    -- The orbit camera goes back to following the ship (the new one)
    if self.player:getOrbitTarget() == self.playerShip then
        self.player:setOrbitTarget(nil)
    end
    self.constructManager:destroy(self.playerShipHandle)
    self:createPlayerShip(Position(position.x, position.y, position.z), shipType, hullIdx, seed, archetype)
    self.player:setShip(self.playerShip)
end

local STATION_BASE_TURRETS = {
    tradeHub = 4,
    shipyard = 4,
    refinery = 3,
    hideout = 3,
    miningOutpost = 2,
    outpost = 2,
    observatory = 3,
}

--- Resolve a spawned station's combat team from hideout seizure state,
--- current system polity ownership, or the default security fallback.
---@param station Entity
---@param stationIndex integer|nil
---@return string
function Meridian:resolveStationTeam(station, stationIndex)
    if station.stationArchetype == "hideout" or station.isHideout == true then
        local index = station.stationPlace or stationIndex
        local key = index and self:stationKey(index) or nil
        if key and require("Modules.NPC.PirateLord").seized[key] then
            return Factions.Player
        end
        return Factions.here(Factions.Pirate, self.currentSystemId)
    end
    local owner = self.currentSystemId and Polities:ownerOf(self.currentSystemId) or nil
    if owner and owner.isPlayer then
        return Factions.Player
    elseif owner and owner.id then
        return owner.id
    end
    return Factions.Security
end

--- Attach a lightweight kinematic WeaponBattery to a spawned station.
--- Scales turret count by stationArchetype and systemHostility, and resolves
--- team/hostileTeams through Meridian:resolveStationTeam.
---@param station Entity
---@param stationLabel string
---@param hostilityIdx integer|nil
---@param stationIndex integer|nil
---@return WeaponBattery|nil
function Meridian:attachStationWeaponBattery(station, stationLabel, hostilityIdx, stationIndex)
    if not self.weaponCombat then return nil end
    local rbCmp = station:get(PhysicsComponents.RigidBody)
    local body = rbCmp and rbCmp:getRigidBody()
    local hardpoints = station.turretHardpoints
    if not rbCmp or not body or not hardpoints or #hardpoints == 0 then return nil end

    local team = self:resolveStationTeam(station, stationIndex)

    local targetable = station:get(ConstructComponents.Targetable)
    if targetable then
        targetable:setTeam(team)
    end
    local hostileTeams = Factions.hostileTeams(team)

    local WeaponRegistry = require("Shared.Registries.WeaponRegistry")
    ---@type integer
    local weaponId
    if team == Factions.Player then
        weaponId = Enums.Weapon.Type.LaserGreen
    elseif Factions.isPirate(team) then
        weaponId = Enums.Weapon.Type.Laser
    else
        weaponId = Enums.Weapon.Type.LaserBlue
    end
    local weapon = WeaponRegistry:get(weaponId)
    if not weapon then
        local ids = WeaponRegistry:getIds()
        weaponId = ids and ids[1]
        weapon = weaponId and WeaponRegistry:get(weaponId) or nil
    end
    if not weapon then return nil end

    -- A garrison mans every gun it has, and each kind of mount has a weapon of its own
    ---@type table<string, WeaponDefinition>
    local gunOf = {}
    if station.stationArchetype == "garrison" then
        local guns, types, MountRole = Config.game.garrisons.guns, Enums.Weapon.Type, Enums.Weapon.MountRole
        gunOf = {
            [MountRole.Heavy] = assert(WeaponRegistry:get(types[guns.heavy])),
            [MountRole.CapitalHeavy] = assert(WeaponRegistry:get(types[guns.siege])),
            point_defense = assert(WeaponRegistry:get(types[guns.quick])),
        }
    end
    local baseCount = next(gunOf) and #hardpoints or STATION_BASE_TURRETS[station.stationArchetype or "outpost"] or 2
    local hostilityBonus = math.max(0, math.floor(((hostilityIdx or 1) - 1) * 0.75))
    local turretCount = math.max(1, math.min(#hardpoints, baseCount + hostilityBonus))

    local TurretEntity = require("Modules.Constructs.Entities.TurretEntity")
    local WeaponModels = require("Shared.Gen.Models.WeaponModels")
    --- What a gun on a hardpoint looks like: a battery's gun house, or the weapon's own turret
    ---@param hp StationTurretHardpoint
    ---@param gun WeaponDefinition
    ---@return MeshWithMaterial[]
    local function meshesOf(hp, gun)
        if hp.house then return require("Shared.Gen.Models.GarrisonModels").gunHouse(hp.barrels or 2) end
        ---@type boolean, MeshWithMaterial[]|string
        local ok, turretMeshes = pcall(WeaponModels.getTurretMeshes, gun)
        return ok and type(turretMeshes) == "table" and turretMeshes or {}
    end
    local identityRot = Quat and Quat.Identity and Quat.Identity() or { x = 0, y = 0, z = 0, w = 1 }
    ---@param surfaceNormal Vec3f|nil
    ---@param forward Vec3f|nil where it looks at rest
    ---@return Quat
    local function turretLocalRotation(surfaceNormal, forward)
        if not (surfaceNormal and Quat and Quat.FromLookUp and Vec3f) then
            return identityRot
        end
        local nx, ny, nz = surfaceNormal.x, surfaceNormal.y, surfaceNormal.z
        local len = math.sqrt(nx * nx + ny * ny + nz * nz)
        if len < 1e-6 then
            return identityRot
        end
        nx, ny, nz = nx / len, ny / len, nz / len
        local rx, ry, rz = 0, 0, -1
        if math.abs(nz) > 0.99 then
            rx, ry, rz = 1, 0, 0
        end
        if forward then rx, ry, rz = forward.x, forward.y, forward.z end
        local d = rx * nx + ry * ny + rz * nz
        local fx, fy, fz = rx - d * nx, ry - d * ny, rz - d * nz
        local fLen = math.sqrt(fx * fx + fy * fy + fz * fz)
        if fLen < 1e-6 then
            return identityRot
        end
        return Quat.FromLookUp(Vec3f(fx / fLen, fy / fLen, fz / fLen), Vec3f(nx, ny, nz))
    end
    local stationScale = self.cfg and self.cfg.stationScale or 1

    local radius = rbCmp.getRadius and rbCmp:getRadius() or (body.getBoundingRadius and body:getBoundingRadius()) or 1.0
    local bodyScale = math.max((body.getScale and body:getScale()) or (self.cfg and self.cfg.stationScale) or 1.0, 0.0001)
    local minLocalDist = (radius / bodyScale) * 1.06

    ---@type string[]
    local mountIds = {}
    ---@type WeaponMount[]
    local turrets = {}
    ---@type table<string, WeaponMount>
    local turretsById = {}
    ---@type { mountId: string, weapon: WeaponDefinition }[]
    local loadout = {}
    for idx = 1, turretCount do
        local hp = hardpoints[idx]
        local lp = hp.localPosition
        local lpDist = math.sqrt(lp.x * lp.x + lp.y * lp.y + lp.z * lp.z)
        local bodyLocalPos = lp
        if not hp.seated and lpDist > 0.0001 and lpDist < minLocalDist then
            local s = minLocalDist / lpDist
            bodyLocalPos = Position(lp.x * s, lp.y * s, lp.z * s)
        end
        local localRot = turretLocalRotation(hp.surfaceNormal, hp.forward)
        local gun = gunOf[hp.mountRole] or weapon
        local worldPos = rbCmp.toWorldScaled and rbCmp:toWorldScaled(bodyLocalPos) or body:getPos()
        local turretEnt = TurretEntity(hp.mountId, bodyLocalPos, meshesOf(hp, gun), {
            position = worldPos,
            localRotation = localRot,
            scale = hp.house and hp.house * bodyScale or math.max(gun.turretScale or 1, stationScale * 0.6),
            weaponId = gun.id,
            weaponRef = gun.weaponRef,
            -- (a gun house is seated in its drum)
            pitchMin = hp.house and -math.rad(16) or nil,
            pitchMax = hp.house and math.rad(62) or nil,
            mountSizeClass = hp.mountSizeClass or "M",
            mountRole = hp.mountRole or "point_defense",
            traverseRate = gun.tracking and gun.tracking.traverseRate,
        })
        Registry:attachEntity(station, turretEnt)
        local turretCmp = turretEnt:get(ConstructComponents.Turret)
        local turretRbCmp = turretEnt:get(PhysicsComponents.RigidBody)
        local turretBody = turretRbCmp and turretRbCmp:getRigidBody()
        if turretCmp and turretBody then
            ---@type WeaponMount
            local mountRecord = {
                mountId = hp.mountId,
                entity = turretEnt,
                component = turretCmp,
                body = turretBody,
                localPosition = Vec3f(bodyLocalPos.x, bodyLocalPos.y, bodyLocalPos.z),
                bodyLocalPosition = bodyLocalPos,
                localRotation = localRot,
                surfaceNormal = hp.surfaceNormal,
                mountSizeClass = hp.mountSizeClass or "M",
                mountRole = hp.mountRole or "point_defense",
                parentBody = body,
                weaponId = gun.id,
                weaponRef = gun.weaponRef,
            }
            mountIds[#mountIds + 1] = hp.mountId
            turrets[#turrets + 1] = mountRecord
            turretsById[hp.mountId] = mountRecord
            loadout[#loadout + 1] = { mountId = hp.mountId, weapon = gun }
        end
    end
    if #mountIds == 0 then return nil end
    station.stationGuns = turrets

    local fireMode = (weapon.firePolicy and weapon.firePolicy.defaultMode) or Enums.Weapon.FireMode.Volley
    local control = station:add(ConstructComponents.WeaponControl(fireMode, mountIds))
    if not control then return nil end
    local charge, recharge = 80.0 * turretCount, 24.0 * turretCount
    if next(gunOf) then
        -- Enough to keep every gun firing
        local shot, second = 0, 0
        for _, entry in ipairs(loadout) do
            local cost = entry.weapon.capacitorCost or 0
            shot, second = shot + cost, second + cost / math.max(0.05, entry.weapon.cooldown or 1)
        end
        charge, recharge = shot * 3, second * Config.game.garrisons.charge
    end
    local capacitor = station:add(ConstructComponents.WeaponCapacitor({
        banks = {
            {
                id = "station_defense",
                maxCharge = charge,
                chargeRate = recharge,
            },
        },
    }))
    local trackingCmp = station:add(ConstructComponents.WeaponTracking({}))
    local targeting = station:add(ConstructComponents.Targeting(weapon.range))
    if targeting then
        targeting:setAutoAcquireEnabled(true)
    end

    ---@type WeaponBatteryConstruction
    local construction = {
        ship = station,
        shipHandle = { root = station, rigidBody = body, bodyComponent = rbCmp },
        shipBody = body,
        shipRadius = radius,
        control = control,
        capacitor = capacitor,
        weaponTrackingComponent = trackingCmp,
        targeting = targeting,
        turrets = turrets,
        turretsById = turretsById,
        mountIds = mountIds,
        loadout = loadout,
        defaultWeapon = weapon,
    }

    local battery = self.weaponCombat:addBattery(WeaponBattery(construction, {
        name = (stationLabel or "Station") .. " battery",
        aiActive = true,
        team = team,
        hostileTeams = hostileTeams,
    }))
    station.weaponBattery = battery
    return battery
end

--- Spawn stations near planets.
function Meridian:spawnStations()
    self.stations = {}
    local StationSieges = require("Modules.NPC.StationSieges")
    -- What this system's moons hold, for the lunar operations and crews
    -- (before the trade hub is given its lines)
    self:recordMoons()
    local cfg = self.cfg

    local system = self.galaxy and self.galaxy.systems[self.currentSystemId]
    ---@type table<string, boolean>
    local usedNames = {}
    local numStations = math.min(cfg.maxStations, #self.planets)
    -- (the Conclave's observatory comes after the rest, by the last planet)
    local Observatories = require("Modules.Exploration.Managers.Observatories")
    local observatory = numStations > 0 and Observatories.at(self.galaxy, self.currentSystemId or 1)
    for i = 1, numStations + (observatory and 1 or 0) do
        local planet = self.planets[math.min(i, #self.planets)]
        local transform = planet:get(PhysicsComponents.Transform)
        ---@cast transform -nil
        local planetPos = transform:getPos()
        local planetScale = transform:getScale()

        local orbitDist = planetScale * cfg.stationOrbitMult
        local angle = (i - 1) * math.pi * 0.7
        if i > numStations then angle = (#self.planets - 1) * math.pi * 0.7 + math.pi end
        local stationPos = Position(
            planetPos.x + math.cos(angle) * orbitDist,
            planetPos.y,
            planetPos.z + math.sin(angle) * orbitDist
        )

        local hasHideout = self.systemHasHideout and self:systemHasHideout(numStations)
        ---@type string
        local stationArchetype
        if i > numStations then
            stationArchetype = "observatory"
        elseif i == 1 then
            stationArchetype = "tradeHub"
        elseif hasHideout and i == numStations then
            stationArchetype = "hideout"
        elseif i == 2 then
            stationArchetype = "refinery"
        elseif i == 3 then
            stationArchetype = "shipyard"
        else
            stationArchetype = "miningOutpost"
        end
        -- (each from a stream of its own, so one destroyed leaves the others
        -- as they were)
        local rng = RNG.Create(self.rng:get31())
        if StationSieges.isLost(self:stationKey(i)) then
            StationNames.forStation(system, i, { fallbackSeed = self.seed, used = usedNames })
            goto continue
        end
        -- The first still standing is the system's trade hub
        local isHub = #self.stations == 0 and stationArchetype ~= "hideout" and stationArchetype ~= "observatory"
        local _, hostilityIdx = self:currentHostility()
        local RemnantOps = require("Modules.Economy.Managers.RemnantOps")
        local remnantLine = isHub and RemnantOps.supplies(self.galaxy,
            self.currentSystemId or 1, hostilityIdx) or nil
        local station = StationGenerator:createStation(rng:get31(), {
            archetype = stationArchetype,
            family = stationArchetype == "tradeHub"
                and require("Shared.Gen.Models.StationModels").hubFamily(remnantLine ~= nil, system and #system.links or 0) or nil,
            position = stationPos,
            scale = cfg.stationScale,
            isKinematic = true,
        })

        local stationRbCmp = station:get(PhysicsComponents.RigidBody)
        if stationRbCmp and stationRbCmp:getRigidBody() then
            self.world:addRigidBody(stationRbCmp:getRigidBody())
        end

        -- A shop and a factory floor: what it makes, and what it opens with
        -- (the ores of this system, so there is something to trade on day one)
        station:add(EconomyComponents.Stock())
        station:add(EconomyComponents.Workforce(ProductionSystem.standingCrew(station.stationArchetype)))
        station:add(EconomyComponents.OrderBook())
        station.stationPlace = i
        station.isTradeHub = isHub
        StationSieges.fit(station, stationArchetype, self:stationKey(i))
        station.systemHostility = hostilityIdx
        station.systemRuleset = system and system.ruleset and system.ruleset.name or nil
        local oreIds = self:systemOreIds()
        local op = isHub and LunarOps.at(self.currentSystemId or 1)
        station.lunarMineral = op and op.itemId or nil
        station.remnantSupply = remnantLine
        station.gatefireSupply = isHub
            and (remnantLine ~= nil or RemnantOps.hasNearbySupply(self.galaxy, self.currentSystemId or 1, hostilityIdx))
            or nil
        ProductionSystem:assign(station, rng, isHub or station.stationArchetype == "shipyard", oreIds, station.stationArchetype)
        StationTradeSystem:stock(station, rng, oreIds)

        table.insert(self.stations, station)
        local stationLabel = StationNames.forStation(system, i, {
            station = station,
            fallbackSeed = self.seed,
            used = usedNames,
        })
        self:attachStationWeaponBattery(station, stationLabel, hostilityIdx, i)
        table.insert(self.labeledEntities, { entity = station, label = stationLabel, category = "station" })
        ---@type { tick?: fun(p?: number) }|nil
        local ls = package.loaded["UI.LoadingScreen"]
        if ls and ls.tick and numStations > 0 then
            ls.tick(0.65 + 0.08 * (i / numStations))
        end
        ::continue::
    end
    self.stationPlaces = numStations
    self:spawnGarrison(usedNames)
    self:spawnPlayerStations()
end

--- The realm's garrison, in the systems that have one (GarrisonSites). It is
--- in no planet's place, so whether there is one changes nothing about the
--- system's other stations.
---@param usedNames table<string, boolean>
function Meridian:spawnGarrison(usedNames)
    local Garrisons = require("Modules.NPC.Garrisons")
    local StationSieges = require("Modules.NPC.StationSieges")
    local systemId = self.currentSystemId or 1
    local family, planet = Polities.garrisons[systemId], self.planets[1]
    local key = self:stationKey(Garrisons.PLACE)
    if not family or not planet or StationSieges.isLost(key) then return end
    local system = self.galaxy and self.galaxy.systems[systemId]
    local transform = assert(planet:get(PhysicsComponents.Transform))
    local at, far = transform:getPos(), transform:getScale() * Config.game.garrisons.distance
    -- On the far side of the planet from the trade hub, its armour outwards
    local rng = RNG.Create(math.floor((tonumber(system and system.seed) or systemId) + 9176))
    local angle = math.pi + rng:getUniformRange(-0.5, 0.5)
    local x, z = math.cos(angle), math.sin(angle)
    local turn = require("Shared.Gen.Models.GarrisonModels").FAMILIES[family].faces
    local station = StationGenerator:createStation(rng:get31(), {
        archetype = "garrison", family = family, scale = self.cfg.stationScale, isKinematic = true,
        position = Position(at.x + x * far, at.y, at.z + z * far),
        rotation = Quat.FromAxisAngle(Vec3f(0, 1, 0), math.atan2(-x, -z) + turn),
    })
    self.world:addRigidBody(station:get(PhysicsComponents.RigidBody):getRigidBody())
    local _, hostilityIdx = self:currentHostility()
    station:add(EconomyComponents.Stock())
    station:add(EconomyComponents.Workforce(ProductionSystem.standingCrew("garrison")))
    station:add(EconomyComponents.OrderBook())
    station.stationPlace, station.isTradeHub = Garrisons.PLACE, false
    station.systemHostility = hostilityIdx
    station.systemRuleset = system and system.ruleset and system.ruleset.name or nil
    StationSieges.fit(station, "garrison", key)
    local oreIds = self:systemOreIds()
    ProductionSystem:assign(station, rng, false, oreIds, "garrison")
    StationTradeSystem:stock(station, rng, oreIds)
    if station.stationMuzzle then
        -- A shot or more for its great gun
        local fuel = Config.game.garrisons.worldbreaker.fuel
        assert(station:get(EconomyComponents.Stock)):set(require("Modules.NPC.Worldbreaker").fuel().id, fuel.units * rng:getInt(1, fuel.keeps))
    end
    table.insert(self.stations, station)
    local label = StationNames.forStation(system, Garrisons.PLACE, { station = station, fallbackSeed = self.seed, used = usedNames })
    self:attachStationWeaponBattery(station, label, hostilityIdx, Garrisons.PLACE)
    table.insert(self.labeledEntities, { entity = station, label = label, category = "station" })
    Garrisons.moor(self, station, key)
end

--- The player's outposts in this system (PlayerStations), built from their
--- records where they were deployed. They are kept apart from
--- `self.stations`, whose keys are their places in the generated list.
function Meridian:spawnPlayerStations()
    self.playerStationEntities = self.playerStationEntities or {}
    ---@type { tick?: fun(p?: number) }|nil
    local ls = package.loaded["UI.LoadingScreen"]
    for _, record in ipairs(PlayerStations:inSystem(self.currentSystemId or 1)) do
        self:buildPlayerStation(record)
        if ls and ls.tick then ls.tick() end
    end
end

--- Build one outpost's entity: a station of its own seed, a book for its
--- market and a store (empty: an outpost's goods are the owner's, in its
--- hangar). No crew and no production of its own: its lines are the owner's.
---@param record PlayerStation
---@return Entity station
function Meridian:buildPlayerStation(record)
    local p = record.position
    local archetype = "outpost"
    if record.kind == "hideout" then
        archetype = "hideout"
    elseif record.kind == "refinery" and type(record.anchorId) == "string" and record.anchorId:sub(1, 2) == "b:" then
        archetype = "miningOutpost"
    end
    local station = StationGenerator:createStation(1000003 * record.id + 17, {
        archetype = archetype,
        position = Position(p.x, p.y, p.z),
        scale = self.cfg.stationScale * (Config.game.outposts.scale or 0.8),
        isKinematic = true,
    })
    local rbCmp = station:get(PhysicsComponents.RigidBody)
    if rbCmp and rbCmp:getRigidBody() then
        self.world:addRigidBody(rbCmp:getRigidBody())
    end
    station:add(EconomyComponents.Stock())
    station:add(EconomyComponents.OrderBook())
    ---@type OutpostEntry
    local entry = { entity = station, record = record }
    table.insert(self.playerStationEntities, entry)
    local r, g, b = Factions.color(Factions.Player)
    table.insert(self.labeledEntities, { entity = station, label = record.name, color = { r, g, b }, category = "station" })
    self:buildOutpostDefense(entry)
    return station
end

------------------------------------------------------------------------------
-- Bumps: a knock, not a tumble
------------------------------------------------------------------------------

local ffi = require("ffi")
local Bumps = require("Modules.Physics.Bumps")

--- The address of a rigid body, to compare two (cdata of either kind).
---@param body RigidBody|ffi.cdata*|nil
---@return ffi.cdata*|nil
local function addressOf(body)
    return body ~= nil and ffi.cast("uintptr_t", body) or nil
end

--- The player's hull's body, and its spin and velocity before the physics
--- step (`softenCollisions` compares them after).
function Meridian:beforeCollisions()
    local rbCmp = self.playerShip and self.playerShip:isValid() and self.playerShip:get(PhysicsComponents.RigidBody)
    local rb = rbCmp and rbCmp:getRigidBody()
    local pre = self.preStep or {}
    self.preStep = pre
    pre.rb = rb or nil
    if not rb then return end
    pre.spin = rb:getVelocityA(pre.spin)
    pre.vel = rb:getVelocity(pre.vel)
end

--- After the physics step: if the player's hull touched anything, it comes
--- off it gently and without a tumble (Modules/Physics/Bumps.lua).
---@param dt number the step's
function Meridian:softenCollisions(dt)
    local pre = self.preStep
    local rb = pre and pre.rb
    local spin0 = pre and pre.spin
    local v0 = pre and pre.vel
    if not rb or not spin0 or not v0 then return end
    local me = addressOf(rb)
    local touched = false
    ---@type RigidBody|nil
    local otherBody = nil
    local collision = Collision()
    while self.world:getNextCollision(collision) do
        local b0, b1 = collision.body0, collision.body1
        local b0Me = addressOf(b0) == me or (b0 ~= nil and b0:getParentBody() ~= nil and addressOf(b0:getParentBody()) == me)
        local b1Me = addressOf(b1) == me or (b1 ~= nil and b1:getParentBody() ~= nil and addressOf(b1:getParentBody()) == me)
        if b0Me then
            touched, otherBody = true, b1
            break
        elseif b1Me then
            touched, otherBody = true, b0
            break
        end
    end
    if not touched then return end
    -- Soft muted shield deflection bump on contact (longer cooldown so grazing rocks doesn't spam)
    require("Shared.Audio.Sfx").play("shield_fizz", 0.32, 0.85)
    -- Localized shield hex ripple at the contact side
    local now = self.simTime or 0
    if self.playerShip and self.playerShip:isValid() and now - (self._lastBumpShieldAt or -10) >= 0.45 then
        self._lastBumpShieldAt = now
        local shipPos = rb:getPos()
        ---@type number
        local dx = 0
        ---@type number
        local dy = 0
        ---@type number
        local dz = 1
        if otherBody then
            local oPos = otherBody:getPos()
            dx, dy, dz = oPos.x - shipPos.x, oPos.y - shipPos.y, oPos.z - shipPos.z
            local len = math.sqrt(dx * dx + dy * dy + dz * dz)
            if len > 1e-6 then dx, dy, dz = dx / len, dy / len, dz / len end
        end
        local r = rb:getBoundingRadius() * 1.05
        local hitPos = Position(shipPos.x + dx * r, shipPos.y + dy * r, shipPos.z + dz * r)
        local ImpactEffectEntity = require("Modules.Constructs.Entities.ImpactEffectEntity")
        self._bumpImpactSerial = (self._bumpImpactSerial or 900000) + 1
        ImpactEffectEntity(self._bumpImpactSerial, {
            position = hitPos,
            color = Color(0.35, 0.78, 1.0, 1.0),
            intensity = 0.0,
            radius = 0.001,
            duration = 0.55,
            shieldOf = self.playerShip,
        })
    end

    local cfg = Config.game.shipFlight
    local spin, vel = Bumps.soften(v0, rb:getVelocity(), spin0, rb:getVelocityA(),
        1 / (1 + dt * (cfg.angularDrag or 0)),
        { bumpSpin = cfg.bumpSpin, bumpPushOff = cfg.bumpPushOff, restitution = cfg.restitution })
    if spin then rb:setVelocityA(spin) end
    if vel then rb:setVelocity(vel) end
    require("Modules.Constructs.Systems.AutoPilotSystem"):bumped(self.playerShip)
end

end
