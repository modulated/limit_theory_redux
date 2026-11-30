-- Meridian: the main game state. Flow: main menu (HmGui) -> New Game
-- -> startGame(seed) builds the scene through UniverseManager + Rulesets
-- + SolarSystemVisualizer, then renders via RenderCoreSystem with HUD,
-- system maps, and player ship control.
Namespace.LoadInline('Legacy')
Namespace.LoadInline('Legacy.Systems')

Meridian = require('States.Application')

-- Sound / persistence
local SoundManager = require('Legacy.Systems.SFX.SoundManager')
local UIMouse = require("Input.UIMouse")
local MusicPlayer = require('Shared.Audio.MusicPlayer')
local MusicDirector = require('Shared.Audio.MusicDirector')
local Sfx = require('Shared.Audio.Sfx')
local InitFiles = require('Legacy.Systems.Files.InitFiles')
local UserSettings = require('Shared.UserSettings')

-- UI pages (HmGui): the Main_Menu page before a game, the Gameplay page in
-- game (In_Game view with the HUD text, Paused and Controls views for the pause
-- menu). The maps and world labels are still drawn by the state's onRender
-- through the rendering systems.
local UIRouter = require('UI.HmGui.UICore.UIRouter')
local UIPageMainMenu = require('UI.HmGui.Pages.MainMenu')
local UIPageGameplay = require('UI.HmGui.Pages.Gameplay')
local UIViewInGame = require('UI.HmGui.Views.Gameplay.InGame')
local ApplicationBindings = require('States.ApplicationBindings')

-- ECS registry, physics/construct/celestial components, camera manager,
-- render core, player controller, and the simulation systems the scene
-- runs on.
local Registry = require('Core.ECS.Registry')
local CoreComponents = require('Modules.Core.Components')
local PhysicsComponents = require('Modules.Physics.Components')
local ConstructComponents = require('Modules.Constructs.Components')
local CelestialComponents = require('Modules.CelestialObjects.Components')
local CameraManager = require('Modules.Cameras.Managers.CameraManager')
local CameraEntity = require('Modules.Cameras.Entities').Camera
local RenderCoreSystem = require('Modules.Rendering.Systems.RenderCoreSystem')
local PlayerController = require('Modules.Constructs.Systems.PlayerController')
local AutoPilotSystem = require('Modules.Constructs.Systems.AutoPilotSystem')
local ShipFlightSystem = require('Modules.Constructs.Systems.ShipFlightSystem')
local GravityWellSystem = require('Modules.Physics.Systems.GravityWellSystem')
local CelestialLightingSystem = require('Modules.Rendering.Systems.CelestialLightingSystem')
local LensFlareSystem = require('Modules.Rendering.Systems.LensFlareSystem')
local WorldLabelRenderSystem = require('Modules.UI.Systems.WorldLabelRenderSystem')
local AsteroidFieldSystem = require('Modules.CelestialObjects.Systems.AsteroidFieldSystem')
local GeneralActions = require('Input.ActionBindings.GeneralActions')
local CursorManager = require('Input.CursorManager')
local SystemOverview = require('Modules.Navigation.Systems.SystemOverview')
local SaveGame = require('Shared.Save.SaveGame')
local Rulesets = require('Config.Gen.Rulesets')
local UniverseManager = require('Modules.CelestialObjects.Managers.UniverseManager')
local SolarSystemVisualizer = require('Modules.CelestialObjects.Managers.SolarSystemVisualizer')
local CoordinateRebaser = require('Modules.CelestialObjects.Managers.CoordinateRebaser')
local OrbitalSystem = require('Modules.CelestialObjects.Systems.OrbitalSystem')
local SystemMap = require('Modules.CelestialObjects.Systems.SystemMap')
local SystemMap3D = require('Modules.CelestialObjects.Systems.SystemMap3D')
local MemoryReporter = require('Modules.Profiling.MemoryReporter')
local ConstructManager = require('Modules.Constructs.Managers.ConstructManager')
local StationGenerator = require('Modules.Constructs.Managers.Generators.StationGenerator')
local StationNames = require('Shared.Generation.StationNames')
local PlayerStations = require('Modules.Economy.Managers.PlayerStations')
local ActionBar = require('Modules.Constructs.Managers.ActionBar')
local MiningBeam = require('Modules.Constructs.Systems.MiningBeam')
local BountyBoard = require('Modules.Economy.Managers.BountyBoard')
local ContractBoard = require('Modules.Economy.Managers.ContractBoard')
local SalvageSites = require('Modules.Exploration.Managers.SalvageSites')
local ResourceZones = require('Modules.Exploration.Managers.ResourceZones')
local MarketEvents = require('Modules.Economy.Managers.MarketEvents')
local Attrition = require('Modules.Economy.Managers.Attrition')
local Repairs = require('Modules.Economy.Managers.Repairs')
local Manifests = require('Modules.Economy.Managers.Manifests')
local PriceHistory = require('Modules.Economy.Managers.PriceHistory')
local Wanted = require('Modules.NPC.Wanted')
local StolenGoods = require('Modules.Economy.Managers.StolenGoods')
local Actions = require('Modules.NPC.Actions')
local PlayerForces = require('Modules.Economy.Managers.PlayerForces')
local LootSystem = require('Modules.Economy.Systems.LootSystem')
local LootData = require('Shared.Data.LootData')
local Items = require('Shared.Registries.Items')
local GalaxyGenerator = require('Modules.Navigation.Managers.GalaxyGenerator')
local JumpGateGenerator = require('Modules.Navigation.Managers.JumpGateGenerator')
local JumpGateSystem = require('Modules.Navigation.Systems.JumpGateSystem')
local GalaxyMap = require('Modules.Navigation.Systems.GalaxyMap')
local NpcSystem = require('Modules.NPC.Systems.NpcSystem')
local Reputation = require('Modules.NPC.Reputation')
local CombatLog = require('Modules.Constructs.Systems.CombatLog')
local EnginePlumeSystem = require('Modules.Rendering.Systems.EnginePlumeSystem')
local WeaponSystem = require('Modules.Constructs.Systems.WeaponSystem')
local PlayerWallet = require('Modules.Economy.Managers.PlayerWallet')
local PlayerCargo = require('Modules.Economy.Managers.PlayerCargo')
local PlayerFactories = require('Modules.Economy.Managers.PlayerFactories')
local MarketSystem = require('Modules.Economy.Systems.MarketSystem')
local GalaxyEconomy = require('Modules.Economy.Managers.GalaxyEconomy')
local MarketIntel = require('Modules.Economy.Managers.MarketIntel')
local StationTradeSystem = require('Modules.Economy.Systems.StationTradeSystem')
local ProductionSystem = require('Modules.Economy.Systems.ProductionSystem')
local EconomyComponents = require('Modules.Economy.Components')
local AsteroidOre = require('Shared.Helpers.AsteroidOre')
local CoreComponentsAll = require('Modules.Core.Components')
local RenderComponent = require('Modules.Rendering.Components').Render
local Factions = require('Modules.NPC.Factions')
local GunshipRecipe = require('Modules.NPC.Managers.GunshipRecipe')
local PlayerFleet = require('Modules.Constructs.Managers.PlayerFleet')
local ShipFittingSystem = require('Modules.Constructs.Systems.ShipFittingSystem')
local AbilitySystem = require('Modules.Constructs.Systems.AbilitySystem')
local Hulls = require('Shared.Definitions.HullDefs')
local Fittings = require('Shared.Registries.Fittings')
local ArmedShipBuilder = require('Modules.Constructs.Managers.ArmedShipBuilder')
local WeaponBattery = require('Modules.Constructs.Systems.WeaponBattery')
local DrawEx = require('UI.DrawEx')
local LoadingScreen = require('UI.LoadingScreen')
local GameFlow = require('States.App.GameFlow')
local Phase = GameFlow.Phase
local MapFrame = require('UI.MapFrame')
local UniverseScaleConfig = require('Config.Gen.UniverseScaleConfig')
local WeaponCombatSystem = require('Modules.Constructs.Systems.WeaponCombatSystem')
local ExplosionEffectSystem = require('Modules.Constructs.Systems.ExplosionEffectSystem')

-- Skybox. This state also draws from the light-transport nebula, which the
-- Legacy namespace load used to register.
local Skybox = require('Shared.Generation.Skybox')
require('Shared.Generation.Nebula2')

-- How a game starts (New Game's Scenario list)
local Scenarios = require('Config.Scenarios')

local rng = RNG.FromTime()

-- Scene tuning: spawn placement + station layout for this state. Camera
-- defaults and ship scale live in the generic game config (orbitCamera,
-- freeCamera, shipHulls).
local SceneConfig = {
    defaultSeed        = 12345,

    -- Ship spawn
    shipSpawnOffset    = 1.3,     -- Multiplier of planet radius (just outside the surface), without belt rocks
    starSpawnOffset    = 3.0,     -- Multiplier of star radius, without planets

    -- Station spawn
    maxStations        = 2,       -- Max stations to spawn (limited by planet count)
    stationScale       = 0.3,     -- ~3km station
    stationOrbitMult   = 2.5,     -- Multiplier of planet radius for station orbit distance
}

--- Free the GPU memory of a scene that was just destroyed. Its textures and
--- meshes are freed by the finalizers of their Lua objects, and the frame GC is
--- paced by Lua memory, which barely sees them (a planet's surface texture is
--- tens of MB on the GPU and a few bytes in Lua): without a full collection,
--- building a few star systems in a row runs out of GPU memory.
-- Frames between tearing a scene down and building it again (Regenerate): the
-- renderer keeps up to three frames in flight.
local REBUILD_DELAY_FRAMES = 4
-- Seconds the name and hostility of a system just entered stay on screen
local SYSTEM_BANNER_TIME = 6.0

-- Standing changes reach the game state (registered once; the state is a
-- single object)
local reputationListening = false

local function releaseGpuMemory()
    collectgarbage('collect')
    collectgarbage('collect') -- the second pass runs the finalizers queued by the first
end

local function setMenuScale()
    -- sizes for background star system
    Config.gen.scaleSystem    = Config.gen.scaleSystemBack
    Config.gen.scalePlanet    = Config.gen.scalePlanetBack
    Config.gen.scalePlanetMod = Config.gen.scalePlanetModBack
    GameState.render.zNear    = Config.gen.zNearBack
    GameState.render.zFar     = Config.gen.zFarBack
end

local function setGameScale()
    -- Use the "real" system generation sizes for a gameplay star system
    Config.gen.scaleSystem    = Config.gen.scaleSystemReal
    Config.gen.scalePlanet    = Config.gen.scalePlanetReal
    Config.gen.scalePlanetMod = Config.gen.scalePlanetModReal
    GameState.render.zNear    = Config.gen.zNearReal
    GameState.render.zFar     = Config.gen.zFarReal
end

---@diagnostic disable-next-line: duplicate-set-field
function Meridian:onInit()
    -- Two actions on one key: said once, at start-up (Input/BindingConflicts)
    require("Input.BindingConflicts").report()
    -- Where the game is in its life: one state, checked moves (GameFlow)
    self.flow = GameFlow.new()
    self:traceNpcLoss()
    -- Expose the scene builder to the main menu (New Game button)
    GameState.startGame = function(seed, scenario) self:requestNewGame(seed, scenario) end

    -- Presentation: borderless fullscreen with VSync off, unless user.ini says
    -- otherwise (exclusive mode forces a mode switch that lowers frame rates).
    UserSettings.useGameDisplayDefaults()
    -- Before user.ini: init lists the soundtracks that its menuTheme is matched
    -- against. The tracks get the saved volumes in loadMusic below.
    MusicPlayer:init()
    InitFiles:readUserInits()

    Window:setSize(GameState.render.resX, GameState.render.resY)
    Window:setCenteredPosition()
    -- Display mode, VSync, field of view, brightness, bloom, smoothing, texture quality
    UserSettings.applyAll()

    Window:setCursorPosition(Vec2f(GameState.ui.cursorX, GameState.ui.cursorY))
    SoundManager:init()
    MusicPlayer:loadMusic()
    -- Captures (MERIDIAN_CAPTURE) are silent: nobody listens to them, and the
    -- render validation runs a dozen in a row. (Not saved: captures never
    -- write user.ini.)
    if os.getenv('MERIDIAN_CAPTURE') then
        self:soundOff()
    end

    self:initMainMenu(true)
end

function Meridian:initMainMenu(isAppInit)
    GameState:SetState(Enums.GameStates.MainMenu)
    setMenuScale()

    -- Register UI pages once
    if isAppInit then
        UIRouter:addPage(UIPageMainMenu)
        UIRouter:addPage(UIPageGameplay)
    end
    Input:setCursorVisible(true)

    -- Capture variant (render validation): MERIDIAN_CAPTURE_VIEW picks the menu view, only under MERIDIAN_CAPTURE.
    UIPageMainMenu:setView(os.getenv('MERIDIAN_CAPTURE') and os.getenv('MERIDIAN_CAPTURE_VIEW') or "Title")

    -- Straight into a game, skipping the main menu: LTR_AUTOSTART=1 (with
    -- LTR_SCENARIO=<scenario id>, else the default scenario), or a test state
    -- that set `autostartScenario` (Testbeds/WeaponSystem, PlanetTest...).
    -- Under MERIDIAN_CAPTURE, MERIDIAN_CAPTURE_SEED fixes the seed.
    local autostart = isAppInit and self.autostartScenario
    if isAppInit and not autostart and os.getenv("LTR_AUTOSTART") == "1" then
        local id = os.getenv("LTR_SCENARIO")
        autostart = Scenarios.find(id)
        if not autostart then
            if id then Log.Warn("LTR_SCENARIO: there is no scenario '%s', starting the default one", id) end
            autostart = Scenarios.default
        end
    end
    if autostart then
        local seed = os.getenv('MERIDIAN_CAPTURE') and tonumber(os.getenv('MERIDIAN_CAPTURE_SEED'))
        self:startGame(seed or self.autostartSeed or rng:get64(), autostart)
    else
        -- Menu phase: spawn a star system behind the menu (the legacy
        -- GameView background path is gone; the modern pipeline renders it).
        self:createMenuBackground()
        UIRouter:setCurrentPage("Main_Menu")
    end
end

--- Spawn the menu background star system through the modern scene pipeline
--- (UniverseManager + Rulesets + SolarSystemVisualizer) with its own camera,
--- mirroring the camera pattern of the working testbed states.
function Meridian:createMenuBackground()
    if self.menuWorld then return end

    self.world = Physics.Create()
    self.menuWorld = self.world

    -- Skybox + universe at menu scale (Config.gen scaleSystemBack etc.)
    setMenuScale()
    -- Capture variant (render validation): MERIDIAN_CAPTURE_SEED fixes the menu scene, only under MERIDIAN_CAPTURE.
    self.menuSeed = os.getenv('MERIDIAN_CAPTURE') and tonumber(os.getenv('MERIDIAN_CAPTURE_SEED')) or rng:get64()
    self.seed = self.menuSeed
    self:createSkybox()
    -- (Its seed: a ruleset need not carry one of its own; Frontier does not)
    self:generateUniverse(Scenarios.default.ruleset, self.menuSeed)

    -- Orbit camera around the first planet (same registration pattern as
    -- PlanetTest: no controller, transform driven by updateMenuCamera).
    local camEntity = CameraEntity()
    CameraManager:registerCamera("MenuCamera", camEntity)
    CameraManager:setActiveCamera("MenuCamera")

    local planetPos = Position(0, 0, 0)
    local planetRadius = 100
    if self.planets and self.planets[1] then
        local planet = self.planets[1]
        local t = planet:get(PhysicsComponents.Transform)
        if t then
            planetPos = t:getPos()
            planetRadius = math.max(t:getScale(), 100)
        end
    end
    self.menuPlanetPos = planetPos
    self.menuOrbitAngle = 0.0
    self.menuOrbitSpeed = 0.02
    self.menuOrbitPitch = 0.25
    self.menuOrbitRadius = planetRadius * 4.0
    self:updateMenuCamera(0)
end

--- Advance the menu camera on its orbit around the menu planet.
---@param dt number
function Meridian:updateMenuCamera(dt)
    if not self.menuWorld then return end

    self.menuOrbitAngle = self.menuOrbitAngle + (self.menuOrbitSpeed * (dt or 0))

    local camEntity = CameraManager:getActiveCameraEntity()
    if not camEntity then return end
    local transform = camEntity:get(PhysicsComponents.Transform)
    if not transform then return end

    local r = self.menuOrbitRadius
    local x = math.cos(self.menuOrbitAngle) * r
    local y = math.sin(self.menuOrbitPitch) * r
    local z = math.sin(self.menuOrbitAngle) * r
    local targetPos = Vec3f(self.menuPlanetPos.x, self.menuPlanetPos.y, self.menuPlanetPos.z)
    local camPos = Vec3f(targetPos.x + x, targetPos.y + y, targetPos.z + z)

    transform:setPos(Position(camPos.x, camPos.y, camPos.z))
    local lookDir = (targetPos - camPos):normalize()
    transform:setRot(Quat.FromLook(lookDir, Vec3f(0, 1, 0)))
end

--- Tear down the menu background before the game builds its own scene.
function Meridian:cleanupMenuBackground()
    if not self.menuWorld then return end

    if self.universe then
        -- Bodies must leave the physics world before their entities die.
        local bodies = {}
        for entity, rbCmp in Registry:iterEntities(PhysicsComponents.RigidBody) do
            local rb = rbCmp and rbCmp:getRigidBody()
            if rb then
                table.insert(bodies, { entity = entity, rb = rb })
            end
        end
        for _, b in ipairs(bodies) do
            self.menuWorld:removeRigidBody(b.rb)
        end
        Registry:destroyEntity(self.universe, Enums.Registry.EntityDestroyMode.DestroyChildren)
    end

    -- The skybox entity is standalone (not attached to the universe).
    if self.skybox then
        Registry:destroyEntity(self.skybox, Enums.Registry.EntityDestroyMode.DestroyChildren)
        self.skybox = nil
    end

    self.universe = nil
    self.planets = {}
    self.labeledEntities = {}
    self.beltEntities = {}
    self.starEntity = nil
    self.menuWorld = nil
    self.world = nil

    releaseGpuMemory()
end

--- Open the in-game pause menu (Escape). The Gameplay page's Paused view
--- provides Return to Game / Controls / Back to Main Menu / Exit.
function Meridian:openPauseMenu()
    self.pauseMenuOpen = true
    GameState:Pause()
    -- Free the cursor (visible, no grab): gameplay runs FPS-style Locked,
    -- which pins the cursor and makes the Paused view unclickable.
    CursorManager:free()
    UIPageGameplay:setView("Paused")
end

--- Close the in-game pause menu and resume the sim.
function Meridian:closePauseMenu()
    self.pauseMenuOpen = false
    self.controlsOpen = false
    self.settingsOpen = false
    require("UI.HmGui.Views.MainMenu.Settings").exit = nil
    self.saveSlotsMode = nil
    GameState:Unpause()
    if self.docked then
        -- Back to the station screen, which is where the game was
        self:openStationScreen()
        return
    end
    UIPageGameplay:setView("In_Game")
    -- Re-apply the gameplay cursor state for the current camera mode
    -- (Locked/Confined/Free), same pattern as the map-mode close path.
    if self.player then
        self.player:setMode(self.player:getMode())
    end
end

--- Show the Controls (help) screen; the game stays paused.
--- The Settings screen from the pause menu (Options); its Back comes here.
function Meridian:openSettings()
    local SettingsView = require("UI.HmGui.Views.MainMenu.Settings")
    self.settingsOpen = true
    SettingsView.exit = function() self:closeSettings() end
    UIPageGameplay:setView("Settings")
end

function Meridian:closeSettings()
    local SettingsView = require("UI.HmGui.Views.MainMenu.Settings")
    self.settingsOpen = false
    SettingsView.exit = nil
    UIPageGameplay:setView("Paused")
end

function Meridian:openControls()
    self.controlsOpen = true
    UIPageGameplay:setView("Controls")
end

--- Back from the Controls screen to the pause menu.
function Meridian:closeControls()
    self.controlsOpen = false
    UIPageGameplay:setView("Paused")
end

--- P freezes the sim without opening the pause menu.
function Meridian:togglePause()
    if self.pauseMenuOpen then return end
    if GameState.paused then GameState:Unpause() else GameState:Pause() end
end

function Meridian:toggleHUD()
    self.hudHidden = not self.hudHidden
end

--- Tear down the gameplay scene and return to the main menu.
function Meridian:returnToMainMenu()
    if self.playerDead then
        self.hudHidden = self.playerDead.hudWasHidden or false
        self.playerDead = nil
    end
    self:endGame()
    -- The menu needs a free cursor (closePauseMenu re-applied the gameplay
    -- capture); release it before switching back to the menu.
    CursorManager:free()
    self:initMainMenu()
end

--- End the game in progress: its systems stop and its scene goes. What
--- follows is the main menu, or (loading a save) another game.
function Meridian:endGame()
    self.docked = nil
    self:closePauseMenu()

    if self._simTunnel then
        EventBus:unsubscribe(self._simTunnel)
        self._simTunnel = nil
    end
    if self._postSimTunnel then
        EventBus:unsubscribe(self._postSimTunnel)
        self._postSimTunnel = nil
    end

    self:destroyScene()
    self.weaponCombat = nil
    RenderCoreSystem:setDebugPhysics(nil)
    -- The menu makes a skybox of its own
    if self.skybox then
        Registry:destroyEntity(self.skybox, Enums.Registry.EntityDestroyMode.DestroyChildren)
        self.skybox = nil
    end

    self.scenario = nil
    self.rebuildInFrames = nil
    UIViewInGame:setPlayer(nil)
    UIViewInGame:setOverlayLines(nil)
    self.mapMode = 0
    self.playerShip = nil
    self.overviewShown = false
    self.flow:to(Phase.Menu, "game ended")
end

------------------------------------------------------------------------------
-- Saving and loading (Shared/Save/SaveGame.lua: what is kept and how)
------------------------------------------------------------------------------

--- Save the game into a slot.
---@param slot string
---@param quiet boolean|nil no message on success (the autosave)
---@return boolean ok
---@return string|nil problem
function Meridian:saveGame(slot, quiet)
    if not self.playerShip or not self.playerShip:isValid() then return false, "no game to save" end
    if not self.flow:is(Phase.InSystem, Phase.Docked) then
        return false, "not now (" .. self.flow.phase .. ")"
    end
    local ok, problem = SaveGame.save(self, slot)
    if ok then
        if not quiet then
            self:notify(string.format("Saved: %s", SaveGame.SLOT_NAMES[slot] or slot), { 0.6, 0.9, 1.0 })
        end
    else
        Log.Error("Save to %s failed: %s", slot, tostring(problem))
        self:notify("Could not save: " .. tostring(problem), { 1.0, 0.4, 0.3 })
    end
    return ok, problem
end

--- Load a slot: the game in progress (if any) ends, and the saved one is
--- made again from its seed and put back as it was.
---@param slot string
---@return boolean ok
---@return string|nil problem
function Meridian:loadGame(slot)
    -- Who asked (a menu button, a key, the death screen): in the log, so a
    -- load nobody meant can be traced to its caller
    Log.Info("Load of %s asked for (phase %s)%s", tostring(slot), self.flow and self.flow.phase or "?",
        (debug.traceback("", 2):gsub("\n%s*", " <- "):sub(1, 400)))
    if not self.flow:can(Phase.Loading) then
        return false, "not now (" .. self.flow.phase .. ")"
    end
    local meta, state, fromBackup = SaveGame.read(slot)
    if not meta then
        local problem = tostring(state)
        Log.Warn("Load of %s failed: %s", slot, problem)
        SaveGame.lastProblem = string.format("%s: %s", SaveGame.SLOT_NAMES[slot] or slot, problem)
        if self.playerShip then self:notify("Could not load: " .. problem, { 1.0, 0.4, 0.3 }) end
        return false, problem
    end
    SaveGame.lastProblem = nil

    -- The scene in hand goes now and the saved one is built a few frames
    -- later, as Regenerate and a jump do: the GPU frees the old scene's
    -- textures only once the frames that drew them are done, and building at
    -- once would need room for both
    if self._simTunnel then self:endGame() end
    self:cleanupMenuBackground()
    if GameState.paused then GameState:Unpause() end
    self.flow:to(Phase.Loading, SaveGame.SLOT_NAMES[slot] or slot)
    LoadingScreen.show({
        kind = "load",
        title = "Loading",
        subtitle = SaveGame.SLOT_NAMES[slot] or slot,
        minTime = 1.2,
        steps = { "Reading the save", "Rebuilding the star system", "Restoring your ship and holdings" },
    })
    self.pendingLoad = {
        state = state,
        seed = SaveGame.unpackSeed(state.game.seed),
        scenario = Scenarios.find(state.game and state.game.scenario) or Scenarios.default,
        slot = slot,
        fromBackup = fromBackup,
        frames = REBUILD_DELAY_FRAMES,
    }
    return true
end

--- Run a build (a new game, a load, a jump) a stage a frame behind the
--- loading screen: `fn` runs as a coroutine, handing the frame back at each
--- LoadingScreen.stage, so the screen keeps moving and its bar follows the
--- work. Meanwhile the simulation and the scene's drawing wait
--- (`buildTask`); onInput runs the next stage each frame.
---@param fn function
function Meridian:runBuild(fn)
    self.buildTask = coroutine.create(fn)
    self:stepBuild()
end

--- The build's next stage. An error in it is raised here, with the
--- build's own traceback.
function Meridian:stepBuild()
    local task = self.buildTask
    if not task then return end
    LoadingScreen.inTask = true
    local ok, problem = coroutine.resume(task)
    LoadingScreen.inTask = false
    if coroutine.status(task) == "dead" then self.buildTask = nil end
    if not ok then
        self.buildTask = nil
        error(debug.traceback(task, tostring(problem)), 0)
    end
end

--- A new game from the menu: the loading screen goes up, and the game is
--- built behind it once it has been seen (`pendingStart`, onInput).
---@param seed any
---@param scenario table|nil
function Meridian:requestNewGame(seed, scenario)
    Log.Info("New game asked for: scenario %s, seed %s (phase %s)", scenario and scenario.id or "default",
        tostring(seed), self.flow.phase)
    if not self.flow:to(Phase.Starting, "new game") then
        Log.Warn("New game refused: the game is %s", self.flow.phase)
        return
    end
    LoadingScreen.show({
        kind = "new",
        title = "New game",
        subtitle = scenario and scenario.name and ("Scenario: " .. scenario.name) or nil,
        minTime = 1.4,
        steps = { "Charting the galaxy", "Forming the star system", "Building stations", "Fuelling your ship" },
    })
    self.pendingStart = { seed = seed, scenario = scenario, frames = REBUILD_DELAY_FRAMES }
end

--- The second half of a load: build the saved game.
function Meridian:finishLoadGame()
    local pending = self.pendingLoad
    self.pendingLoad = nil
    self:runBuild(function()
        self.loading = true
        self:startGame(pending.seed, pending.scenario, pending.state)
        self.loading = false
        -- A save in another system goes on to it (a jump, its own build)
        if not self.jump then LoadingScreen.finish() end
        local name = SaveGame.SLOT_NAMES[pending.slot] or pending.slot
        self:notify(string.format("Loaded: %s%s", name,
            pending.fromBackup and " (its last save was damaged: the one before it was loaded)" or ""),
            pending.fromBackup and { 1.0, 0.7, 0.3 } or { 0.6, 0.9, 1.0 })
    end)
end

--- Save into the autosave slot (on docking), quietly. Not while a save is
--- being loaded (that docking is the load's own).
function Meridian:autosave()
    if self.loading then return end
    self:saveGame("autosave", true)
end

--- The pause menu's Save and Load screens.
---@param mode string "save" or "load"
function Meridian:openSaveSlots(mode)
    SaveGame.invalidate()
    self.saveSlotsMode = mode
    UIPageGameplay:setView("SaveSlots")
end

--- Back from them to the pause menu.
function Meridian:closeSaveSlots()
    self.saveSlotsMode = nil
    UIPageGameplay:setView("Paused")
end

--- Start a game: the scenario's star system (ruleset-driven generation, then
--- materialization of planets/rings/belts), the player's ship, the stations
--- and the scenario's own things; then the systems that run it.
---@param seed integer|nil nil = a random seed
---@param scenario Scenario|nil nil = the default scenario
---@param seed any the game's seed (nil: a new one)
---@param scenario Scenario|nil
---@param load table|nil a saved game's state (SaveGame): the game is the
---  saved one, made again from its seed and put back as it was
function Meridian:startGame(seed, scenario, load)
    -- A death is over with the old game (its controller and ship go with it)
    if self.playerDead then
        self.hudHidden = self.playerDead.hudWasHidden or false
        self.playerDead = nil
    end
    setGameScale()
    GameState:SetState(Enums.GameStates.InGame)

    -- In-game soundtrack: queue every non-menu track and play one.
    MusicDirector:start(self)

    -- Drop the menu background (its universe/world/camera) before building
    -- the gameplay scene.
    self:cleanupMenuBackground()

    self.cfg = SceneConfig
    self.scenario = scenario or Scenarios.default
    Log.Info("Starting %s: scenario %s, seed %s", load and "a saved game" or "a new game",
        self.scenario.id or "?", tostring(seed))
    -- The scenario the game began as: a jump replaces self.scenario with a
    -- plain description, and a save has to name the scenario it came from
    self.startScenarioId = self.scenario.id
    -- Bodies stay at their generated positions unless the scenario has
    -- orbits (see onStateSim)
    self.staticStarSystem = not self.scenario.orbits
    -- Random universe each game: a nil seed means "surprise me", never a
    -- fixed default (the same universe on every New Game would be stale).
    self.seed = seed or rng:get64()
    self.rng = RNG.Create(self.seed)
    -- The Draw HUD setting; V still toggles the HUD during the game.
    self.hudHidden = not GameState.ui.drawHud
    self.world = Physics.Create()
    self.constructManager = ConstructManager(Registry, self.world)
    -- Every armed ship's weapons (WeaponBattery) run through this
    self.weaponCombat = WeaponCombatSystem(self.world)
    -- The star system's NPC ships (combat scenarios only)
    self.npcs = NpcSystem(self)
    if not reputationListening then
        reputationListening = true
        Reputation:onChange(function(faction, old, new) self:onReputationChanged(faction, old, new) end)
        Wanted:onChange(function(systemId, old, new) self:onWantedChanged(systemId, old, new) end)
        CombatLog:onHit(function(event) self:onCombatHit(event); self:battleText(event) end)
        CombatLog:onKill(function(event) self:onCombatKill(event) end)
    end
    RenderCoreSystem:setDebugPhysics(self.world)

    LoadingScreen.stage("Charting the galaxy", 0.10)
    self:createSkybox()
    self:resetGalaxy()
    -- A saved game: what the player owns and has done goes back before
    -- anything is built, so the ship is built in the saved hull
    if load then
        LoadingScreen.stage("Restoring your holdings", 0.18)
        SaveGame.restoreManagers(self, load)
    end
    self:buildScene()
    LoadingScreen.stage("Taking the helm", 0.92)

    -- Player controller owns camera modes, input routing, and ship reference
    local orbit = Config.game.orbitCamera
    local free = Config.game.freeCamera
    self.player = PlayerController(self.playerShip, {
        orbit = {
            distance    = orbit.distance,
            minDistance = orbit.minDistance,
            maxDistance = orbit.maxDistance,
            zoomSpeed   = orbit.zoomSpeed,
            zoomRatio   = orbit.zoomRatio,
            smoothing   = orbit.smoothing,
        },
        free = {
            moveSpeed      = free.moveSpeed,
            fastMultiplier = free.fastMultiplier,
            mouseSensitivity = free.mouseSensitivity,
        },
    })
    UIViewInGame:setPlayer(self.player)

    -- System maps
    self.mapState = SystemMap:create()
    self.map3DState = SystemMap3D:create()
    SystemMap3D:setSkybox(self.map3DState, self.skybox)
    self.galaxyMapState = GalaxyMap:create()
    self.mapMode = 0  -- 0=off, 1=2D, 2=3D, 3=galaxy

    self:setupScenario()
    self:collectSceneSystems()

    self._simTunnel = EventBus:subscribe(Event.Sim, self, self.onStateSim)
    self._postSimTunnel = EventBus:subscribe(Event.PostSim, self, self.onStatePostSim)

    -- Swap the menu for the Gameplay page. Its In_Game view draws on top of
    -- the HUD and labels that the state's onRender draws.
    UIRouter:setCurrentPage("Gameplay")
    UIPageGameplay:setView("In_Game")

    -- The game is up (a load may now dock, or jump to its saved system)
    self.flow:to(Phase.InSystem, "game built")
    if load then self:finishLoad(load) end
end

--- The rest of loading, once the game's own start has run: into the saved
--- system the way a jump goes (if the save was elsewhere), and the ship where
--- it was.
---@param state table
function Meridian:finishLoad(state)
    local saved = state.game and state.game.system or 1
    if self.galaxy and saved ~= self.currentSystemId and self.galaxy.systems[saved] then
        -- The rebuild a jump does (finishJump), arriving where the save was
        -- rather than at a gate
        self.flow:to(Phase.Jumping, "to the saved system")
        self.jump = { from = nil, to = saved, name = self.galaxy.systems[saved].name,
                      frames = REBUILD_DELAY_FRAMES, arrival = state.player or {} }
        self:destroyScene(true)
        if self.skybox then
            Registry:destroyEntity(self.skybox, Enums.Registry.EntityDestroyMode.DestroyChildren)
            self.skybox = nil
        end
        UIViewInGame:setPlayer(nil)
        return
    end
    self:placeShipFromSave(state.player or {})
    self:dockFromSave(state.player or {})
end

--- The ship where the save had it (a new one of the saved kind, at rest).
---@param player table { position, forward }
function Meridian:placeShipFromSave(player)
    local p, f = player.position, player.forward
    if not p then return end
    self:respawnPlayerShip(Position(p.x, p.y, p.z), f and Vec3f(f.x, f.y, f.z) or nil)
end

--- Docked again at the station the save was docked at.
---@param player table { docked = station key }
function Meridian:dockFromSave(player)
    if not player.docked then return end
    local places = self.npcs and self.npcs.places
    for _, dock in ipairs(places and places.docks or {}) do
        if dock.key == player.docked then
            self:dockPlayer(dock)
            return
        end
    end
    Log.Warn("Load: the station the save was docked at (%s) is not here", tostring(player.docked))
end

--- A saved game's stock for a station of the saved system, as it is built.
---@param station Entity
---@param key string
function Meridian:applySavedStationStock(station, key)
    local saved = self.savedStationStock and self.savedStationStock[key]
    if not saved then return end
    self.savedStationStock[key] = nil
    local stock = station:get(EconomyComponents.Stock)
    if not stock then return end
    stock.units = {}
    for itemId, n in pairs(saved.units or {}) do stock.units[itemId] = n end
end

--- The skybox for a seed (default `self.seed`): nebula, stars, light direction.
---@param seed integer|nil
function Meridian:createSkybox(seed)
    self.skybox = Skybox.Create(seed or self.seed)
end

--- The star system, the player's ship and the stations, from the scenario.
function Meridian:buildScene()
    self.sceneEntities = {}
    self.sceneConstructs = {}
    LoadingScreen.stage("Forming the star system", 0.25)
    self:generateUniverse(self.scenario.ruleset or Scenarios.default.ruleset, self.seed)
    LoadingScreen.stage("Fuelling your ship", 0.55)
    self:spawnPlayerShip()
    LoadingScreen.stage("Building stations", 0.65)
    if self.scenario.stations ~= false then
        self:spawnStations()
    else
        self.stations = {}
    end
    LoadingScreen.stage("Opening the gates", 0.75)
    self.jumpGates = {}
    if self.scenario.gates ~= false and self.scenario.stations ~= false then
        self:spawnJumpGates()
    end
    self.gateWatch = JumpGateSystem:watch(self.jumpGates)
    LoadingScreen.stage("Ships under way", 0.82)
    self:populateSystem()
    -- The system's banner at the start of a game too
    self.systemBanner = self.galaxy and SYSTEM_BANNER_TIME or nil
end

--- Whether this is the travel game (the star-system scenarios): stations,
--- gates, NPCs, combat and the player's gunship. The showcases and tests
--- leave it out.
---@return boolean
function Meridian:isTravelGame()
    return self.scenario ~= nil and self.scenario.stations ~= false and self.scenario.combat ~= false
end

--- The current system's hostility level (Config.game.hostility.levels).
---@return table|nil level, integer|nil index
function Meridian:currentHostility()
    local levels = Config.game.hostility.levels
    local system = self.galaxy and self.galaxy.systems[self.currentSystemId]
    local index = system and system.hostility or Config.game.hostility.homeLevel
    return levels[index], index
end

--- A line under the HUD for a few seconds (standing changes and the like).
---@param text string
---@param color table|nil {r, g, b}
function Meridian:notify(text, color)
    local c = color or { 0.9, 0.9, 0.9 }
    self.messages = self.messages or {}
    table.insert(self.messages, { text = text, color = c, time = 5.0 })
    while #self.messages > 4 do table.remove(self.messages, 1) end
    self.messageLog = self.messageLog or {}
    table.insert(self.messageLog, { text = text, color = c, at = self.simTime or 0 })
    while #self.messageLog > 120 do table.remove(self.messageLog, 1) end
end

--- A standing changed: who shoots whom changes with it, and the player hears
--- about it.
function Meridian:onReputationChanged(faction, old, new)
    self:refreshHostilities()
    -- A crime's few points with the pirates go unannounced
    if Wanted.quiet then return end
    local r, g, b = Factions.color(faction)
    local delta = new - old
    self:notify(string.format("%s standing %s%.2f (%s)", Factions.name(faction),
        delta >= 0 and "+" or "", delta, Reputation:describe(faction)), { r, g, b })
end

--- Wanted stars changed in a system: security turns on the player (or
--- stops), and the player hears about it.
function Meridian:onWantedChanged(systemId, old, new)
    if systemId ~= self.currentSystemId then return end
    self:refreshHostilities()
    if new > old then
        self:notify(string.format("WANTED %s  ·  %s", string.rep("*", new),
            new >= Config.game.wanted.huntersAt and "security hunters are coming for you"
            or (new == 1 and "security will attack on sight; lawful stations fine you" or "the law is after you")),
            { 1.0, 0.35, 0.3 })
    elseif new == 0 then
        self:notify("You are no longer wanted here.", { 0.6, 0.9, 1.0 })
    end
end

--- Who shoots whom, after a standing or the law changed.
function Meridian:refreshHostilities()
    if self.npcs then self.npcs:refreshHostility() end
    if self.playerBattery then
        local set = {}
        for _, team in ipairs(Factions.hostileTeams(Factions.Player)) do set[team] = true end
        self.playerBattery.hostileTeams = set
    end
    -- The outposts' guns engage whom the player is hostile to
    for _, entry in ipairs(self.playerStationEntities or {}) do
        local battery = entry.defense and entry.defense.battery
        if battery then
            local set = {}
            for _, team in ipairs(Factions.hostileTeams(Factions.Player)) do set[team] = true end
            battery.hostileTeams = set
        end
    end
end

--- A hit the weapons landed (CombatLog): the player's hits on an NPC cost
--- standing with its faction (once a second per ship, not per bolt).
---@param event table
function Meridian:onCombatHit(event)
    if self.playerShip and (event.attacker == self.playerShip or event.target == self.playerShip) then
        local isHull = (event.hullDamage or 0) > 0.5
        local incoming = event.target == self.playerShip
        Sfx.play(isHull and "hull_hit" or "shield_hit", incoming and 0.85 or 0.50, 0.08)
        if incoming then
            Sfx.play("player_hit", isHull and 1.0 or 0.75, 0.12)
        end
    end
    if not self.playerShip or event.attacker ~= self.playerShip or not self.npcs then return end
    local record = self.npcs:recordOf(event.target)
    -- The player's own ships: friendly fire costs no standing with anyone
    if not record or record.faction == Factions.Player then return end
    local now = self.simTime or 0
    if not record.blamedAt or now - record.blamedAt >= 1.0 then
        record.blamedAt = now
        Reputation:playerDamaged(record.faction)
        -- Shooting at lawful ships is a crime (not at security already
        -- after the player: that is self-defence)
        if Wanted.isLawful(record.faction) and not (record.faction == Factions.Security and Wanted:stars() >= 1) then
            Wanted:crime("hit")
        end
    end
end

--- A killing blow (CombatLog). The player's: standing moves (the faction
--- likes the player less, its enemies more), and an outlaw's (a ship whose
--- faction the bounty issuer is hostile to) bounty is paid.
---@param event table
function Meridian:onCombatKill(event)
    if self.playerShip and (event.attacker == self.playerShip or event.target == self.playerShip) then
        Sfx.play("explosion", 0.95, 0.15)
    end
    if not self.npcs then return end
    -- Who shot whom down, NPC or not: a pirate that kills a hauler takes
    -- its cargo home (onNpcDestroyed)
    local victim = self.npcs:recordOf(event.target)
    if victim then victim.killer = self.npcs:recordOf(event.attacker) end
    -- An outpost's guns or one of the player's own ships: an outlaw's
    -- bounty is the owner's; no standing moves
    if self:isOutpostDefense(event.attacker) or self:isPlayerUnit(event.attacker) then
        local record = self.npcs:recordOf(event.target)
        local economy = Config.game.economy
        local contract, voucher = BountyBoard:claim(record)
        if contract then self:announceVoucher(contract, voucher) end
        if record and Factions.isHostile(economy.bountyIssuer, record.faction) then
            local bounty = economy.bounties[record.role] or economy.defaultBounty
            PlayerWallet:add(bounty, "Bounty (outpost defences): " .. record.label)
            self:notify(string.format("Your forces destroyed %s: bounty +%s", record.label,
                PlayerWallet.format(bounty)), { 1.0, 0.85, 0.35 })
        end
        return
    end
    if not self.playerShip or event.attacker ~= self.playerShip then return end
    local record = self.npcs:recordOf(event.target)
    if not record then return end
    record.killedByPlayer = true
    local contract, voucher = BountyBoard:claim(record)
    if contract then self:announceVoucher(contract, voucher) end
    local economy = Config.game.economy
    if Factions.isHostile(economy.bountyIssuer, record.faction) then
        local bounty = economy.bounties[record.role] or economy.defaultBounty
        PlayerWallet:add(bounty, "Bounty: " .. record.label)
        self:notify(string.format("Bounty +%s: %s destroyed", PlayerWallet.format(bounty), record.label),
            { 1.0, 0.85, 0.35 })
    else
        self:notify(record.label .. " destroyed", { 0.9, 0.9, 0.9 })
    end
    Reputation:playerDestroyed(record.faction)
    -- Killing a lawful ship is a crime; security's own the worst
    if Wanted.isLawful(record.faction) then
        Wanted:crime(record.faction == Factions.Security and "killSecurity" or "kill")
    end
end

--- A bounty target down: its voucher, to cash at a station.
function Meridian:announceVoucher(contract, voucher)
    self:notify(string.format("%s '%s' destroyed: voucher for %s, +%d commendations, standing  ·  cash it at any station",
        contract.tierName or "Bounty", contract.callsign, PlayerWallet.format(voucher.credits),
        voucher.commendations), { 1.0, 0.85, 0.35 })
    if contract.nemesis then
        self:notify(string.format("Your nemesis '%s' is finished.", contract.callsign), { 1.0, 0.85, 0.35 })
    end
    -- A limited-run copy of a schematic in the wreck, now and then
    -- (Config.game.progression.copyDrops)
    local drops = Config.game.progression.copyDrops
    if math.random() < drops.chance then
        local PlayerBlueprints = require("Modules.Economy.Managers.PlayerBlueprints")
        local drop = PlayerBlueprints:randomDrop()
        if drop then
            local runs = math.random(drops.runs[1], drops.runs[2])
            PlayerBlueprints:grantCopy(drop.id, runs)
            local bonus = PlayerBlueprints.copyBonus()
            self:notify(string.format("Salvaged Overclocked BPC: %s (×%d runs · %d%% fee, +%d%% speed)",
                drop.displayName, runs, math.floor(bonus.feeMult * 100 + 0.5),
                math.floor((bonus.speedMult - 1) * 100 + 0.5)), { 0.45, 0.95, 0.65 })
        end
    end
end

--- The station the player is docked at, if it keeps a shop (an NPC
--- station; not one of the player's outposts or a hideout).
---@return Entity|nil
function Meridian:dockedShop()
    local dock = self.docked
    if not dock or dock.outpost or dock.hideout or not dock.entity or not dock.entity:isValid() then
        return nil
    end
    return dock.entity
end

--- The hull points missing, what repairing them all would cost here, and
--- of what (Repairs: the station's Armour Plating, else dear).
---@return number missing, number cost, table|nil quote
function Meridian:hullRepairQuote()
    local health = self.playerShip and self.playerShip:get(CoreComponentsAll.Health)
    if not health then return 0, 0, nil end
    local missing = math.floor(health:getMaxHealth() - health:getCurrentHealth())
    if missing <= 0 then return 0, 0, nil end
    local quote = Repairs:quote(self:dockedShop(), missing)
    return missing, quote.cost, quote
end

--- Repair the hull at the station (docked): as much as the credits pay for,
--- out of the station's plating where it has some.
function Meridian:repairHull()
    local health = self.playerShip:get(CoreComponentsAll.Health)
    local missing = self:hullRepairQuote()
    if missing <= 0 then
        self:notify("The hull needs no repair.", { 0.6, 0.9, 1.0 })
        return
    end
    local station = self:dockedShop()
    local points = Repairs:affordable(station, missing, PlayerWallet:get())
    if points <= 0 then
        self:notify("Not enough credits to repair the hull.", { 1.0, 0.4, 0.3 })
        return
    end
    local cost = Repairs:quote(station, points).cost
    if not PlayerWallet:remove(cost, "Hull repair") then return end
    local quote = Repairs:apply(station, points)
    health:setCurrentHealth(health:getCurrentHealth() + points)
    self:notify(string.format("Hull repaired %d/%d for %s (%s)", math.floor(health:getCurrentHealth()),
        math.floor(health:getMaxHealth()), PlayerWallet.format(cost), Repairs.describe(quote)), { 0.6, 0.9, 1.0 })
end

--- The rock the player's ship could mine now: the nearest spawned asteroid
--- within range of the ship, with something left in it.
---@param ignoreLaser boolean|nil true to find a rock even with nothing to cut it with
---@param reachScale number|nil further than the laser can cut (a scanner reads at range)
---@return table|nil info { entity, field, asteroid, pos, scale, rock }
function Meridian:mineableRock(ignoreLaser, reachScale)
    if self.docked or not self.playerShip or not self.npcs or not self.npcs.mining then return nil end
    -- A rock is just a rock without something to cut it with
    if not ignoreLaser and not self:miningMount() then return nil end
    local rbCmp = self.playerShip:get(PhysicsComponents.RigidBody)
    local body = rbCmp and rbCmp:getRigidBody()
    if not body then return nil end
    local pos = body:getPos()
    local cfg = Config.game.mining
    local best, bestDist
    for _, info in ipairs(AsteroidFieldSystem:getSpawnedEntities()) do
        if info.field and info.asteroid then
            -- A better sensor reaches further (Survey Scanner, Ship Sensor)
            local reach = self:rockRadius(info)
                + cfg.playerRange * self:fitStat("scanRange", 1) * (reachScale or 1)
            local d = pos:distance(info.pos)
            if d <= reach and (not bestDist or d < bestDist) then
                best, bestDist = info, d
            end
        end
    end
    if not best then return nil end
    local rock = self.npcs.mining:trackAsteroid(best.field, best.asteroid,
        { x = best.pos.x, y = best.pos.y, z = best.pos.z })
    if rock.yield < 1 then return nil end
    return {
        entity = best.entity, field = best.field, asteroid = best.asteroid,
        pos = best.pos, scale = best.scale, rock = rock,
    }
end

--- Mining (E held): a unit of ore a second or so out of the nearest rock and
--- into the hold, while the key is down and the rock is in reach. The same
--- yield the NPC miners take from (`MiningField`), so a stripped rock is
--- stripped for everyone.
---@param dt number
function Meridian:updateMining(dt)
    if not self:isTravelGame() then return end
    if self.docked or self.mapMode ~= 0 or self.jump then
        if self.miningJob then self:stopMining() end
        self.miningTarget, self.miningScan, self.miningNoLaserHint = nil, nil, false
        return
    end
    -- What is in reach, for the HUD: looking walks the spawned asteroids, so
    -- a few times a second, not once a frame
    self.miningScan = (self.miningScan or 0) - dt
    if self.miningScan <= 0 then
        self.miningScan = Config.game.mining.playerScanInterval
        if self:miningMount() then
            self.miningTarget = self:mineableRock()
            self.miningNoLaserHint = false
        else
            self.miningTarget = nil
            self.miningNoLaserHint = self:mineableRock(true) ~= nil
        end
    end

    local job = self.miningJob
    if not job then return end
    MiningBeam:update(dt)
    -- The laser has to still be there, and the rock still in reach with
    -- something left in it
    local def, mountId = self:miningMount(job.mountId)
    if not def then
        self:stopMining("The mining laser is gone.")
        return
    end
    local info = job.rock
    if not info or not info.entity or not info.entity:isValid() or info.rock.yield < 1 then
        self:stopMining("Mining stopped: nothing left in the rock.")
        return
    end
    if not self:rockInReach(info) then
        self:stopMining("Mining stopped: the rock is out of the laser's reach.")
        return
    end
    local hold = PlayerCargo:get()
    if hold:getRoomFor(info.rock.itemId) < 1 then
        self:stopMining("Mining stopped: the hold is full.", { 1.0, 0.4, 0.3 })
        return
    end

    -- A cycle at a time: at the end of each the cut ore goes into the hold,
    -- and the next cycle starts on its own
    local cycle = self:miningCycle(def)
    job.progress = job.progress + dt
    if job.progress < cycle then return end
    job.progress = 0
    local want = math.min(def.tool.units, math.floor(info.rock.yield), hold:getRoomFor(info.rock.itemId))
    local got = 0
    for _ = 1, want do
        if not self.npcs.mining:take(info.rock) then break end
        if PlayerCargo:add(info.rock.itemId, 1) < 1 then
            info.rock.yield = info.rock.yield + 1
            break
        end
        got = got + 1
    end
    if got > 0 then
        -- A unit in the hold is the rock identified, whatever the scanner said
        if not self:knowsRock(info) then self:markSurveyed(info) end
        self:notify(string.format("+%d %s  ·  hold %s", got, info.rock.item, PlayerCargo:describeLoad()),
            { 0.5, 1.0, 0.7 })
    end
end

--- The mining laser on a mount (the given one, or the first), or nil.
---@param mountId string|nil
---@return FittingDefinition|nil def, string|nil mountId
function Meridian:miningMount(mountId)
    local loadout = self.playerShip and self.playerShip:isValid()
        and self.playerShip:get(ConstructComponents.Loadout)
    if not loadout then return nil end
    local ids = {}
    for id in pairs(loadout.weapons or {}) do ids[#ids + 1] = id end
    table.sort(ids)
    for _, id in ipairs(ids) do
        if not mountId or id == mountId then
            local def = loadout:getWeapon(id)
            if def and def.tool and def.tool.kind == "mining" then return def, id end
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
    local job = self.miningJob
    itemId = itemId or (job and job.rock and job.rock.rock and job.rock.rock.itemId)
    return def.tool.cycle / math.max(0.1, self:fitStat("miningRate", 1))
        * require("Shared.Data.OreData").cutTime(itemId)
end

--- Whether a rock is within the laser's reach of the ship.
---@param info table
---@return boolean
function Meridian:rockInReach(info)
    local rbCmp = self.playerShip and self.playerShip:get(PhysicsComponents.RigidBody)
    local body = rbCmp and rbCmp:getRigidBody()
    if not body or not info.pos then return false end
    local reach = self:rockRadius(info) + Config.game.mining.playerRange * self:fitStat("scanRange", 1)
    return body:getPos():distance(info.pos) <= reach * 1.05
end

--- How far a rock's surface reaches from its centre: the reach is measured
--- from there, so a big rock is mined from as far off its face as a small one.
---@param info table
---@return number
function Meridian:rockRadius(info)
    return (info.scale or 0) * (Config.game.mining.rockRadiusScale or 1.4)
end

--- The rock an asteroid entity is, as mineableRock describes it (nil if it
--- is not one of the spawned rocks).
---@param entity Entity
---@return table|nil
function Meridian:rockInfoFor(entity)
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
    if not self:addTarget({ entity = entity, kind = "rock", rock = info,
        name = self:knowsRock(info) and info.rock.item or (name or "Rock") }) then return end
    self.rockTarget = info
    self:notify(string.format("Rock targeted: %s%s", self:knowsRock(info) and info.rock.item or (name or "an unsurveyed rock"),
        self:rockInReach(info) and "" or "  ·  out of the laser's reach"), { 0.8, 0.68, 0.52 })
end

--- The mining laser, on or off (its action bar slot). It mines the targeted
--- rock, or the nearest in reach (which it then targets).
---@param mountId string
function Meridian:toggleMining(mountId)
    if self.miningJob then
        self:stopMining("Mining stopped.")
        return
    end
    if self.docked then
        self:notify("Undock first.", { 1.0, 0.7, 0.3 })
        return
    end
    local def, laserMount = self:miningMount(mountId)
    if not def then return end
    mountId = laserMount
    local info = self.rockTarget
    if info and (not info.entity:isValid() or info.rock.yield < 1) then
        self:releaseTarget(info.entity, true)
        info = nil
    end
    -- The rock targeted for mining, if there is one (targets are only ever
    -- the player's choice); else the nearest in reach, untargeted
    if info and not self:rockInReach(info) then
        self:notify("The targeted rock is out of the laser's reach: approach it, or clear it from the targets to mine the nearest.",
            { 1.0, 0.7, 0.3 })
        return
    end
    info = info or self:mineableRock()
    if not info then
        self:notify("No rock in the mining laser's reach.", { 1.0, 0.7, 0.3 })
        return
    end
    if PlayerCargo:get():getRoomFor(info.rock.itemId) < 1 then
        self:notify("The hold is full.", { 1.0, 0.4, 0.3 })
        return
    end
    if self.salvageJob then self:stopSalvage() end
    self.miningJob = { mountId = mountId, rock = info, progress = 0 }
    MiningBeam:start(self.playerShip, info.entity, function()
        return self:mountPosition(mountId)
    end)
    self:notify(string.format("Mining %s: a cycle every %.1fs",
        self:knowsRock(info) and info.rock.item or "an unsurveyed rock", self:miningCycle(def)),
        { 0.5, 1.0, 0.7 })
end

--- Where a mount on the player's ship is in the world now, or nil.
---@param mountId string|nil
---@return Position|nil
function Meridian:mountPosition(mountId)
    local mount = mountId and self.playerMounts and self.playerMounts[mountId]
    local rbCmp = self.playerShip and self.playerShip:isValid()
        and self.playerShip:get(PhysicsComponents.RigidBody)
    if not mount or not rbCmp or not rbCmp:getRigidBody() then return nil end
    local localPos = mount.bodyLocalPosition or mount.localPosition
    if not localPos then return nil end
    return rbCmp:toWorldScaled(localPos)
end

--- Stop the mining laser, with a word why (nil: say nothing).
---@param why string|nil
---@param color table|nil
function Meridian:stopMining(why, color)
    self.miningJob = nil
    MiningBeam:stop()
    if why then self:notify(why, color or { 0.75, 0.8, 0.85 }) end
end

------------------------------------------------------------------------------
-- Salvaging (Modules/Exploration/Managers/SalvageSites.lua)
------------------------------------------------------------------------------

--- The Salvager Beam on a mount (the given one, or the first), or nil.
---@param mountId string|nil
---@return FittingDefinition|nil def, string|nil mountId
function Meridian:salvageMount(mountId)
    local loadout = self.playerShip and self.playerShip:isValid()
        and self.playerShip:get(ConstructComponents.Loadout)
    if not loadout then return nil end
    local ids = {}
    for id in pairs(loadout.weapons or {}) do ids[#ids + 1] = id end
    table.sort(ids)
    for _, id in ipairs(ids) do
        if not mountId or id == mountId then
            local def = loadout:getWeapon(id)
            if def and def.tool and def.tool.kind == "salvage" then return def, id end
        end
    end
    return nil
end

--- How long one salvage cycle takes with this Salvager Beam and fit.
---@param def FittingDefinition
---@return number seconds
function Meridian:salvageCycle(def)
    return def.tool.cycle / math.max(0.1, self:fitStat("miningRate", 1))
end

--- Target a salvageable wreck/hulk (from Overview or world).
---@param entity Entity
---@param name string|nil
function Meridian:targetSalvage(entity, name)
    local hulk = SalvageSites:hulkInfoFor(entity)
    if not hulk then return end
    if not self:addTarget({ entity = entity, kind = "salvage", hulk = hulk,
        name = name or (hulk.site and hulk.site.archetypeLabel .. " Wreck" or "Salvage Hulk") }) then return end
    self.salvageTarget = hulk
    local inReach = SalvageSites:hulkInReach(self:shipPosition(), hulk, self:fitStat("scanRange", 1))
    self:notify(string.format("Wreck targeted: %s (%d charges)%s",
        name or "Salvage Hulk", hulk.charges, inReach and "" or "  ·  out of salvager reach"),
        { 0.30, 0.92, 0.85 })
end

--- Start or stop the Salvager Beam on the given mount (action bar slot).
---@param mountId string|nil
function Meridian:toggleSalvage(mountId)
    if self.salvageJob then
        self:stopSalvage("Salvaging stopped.")
        return
    end
    if self.docked then
        self:notify("Undock first.", { 1.0, 0.7, 0.3 })
        return
    end
    local def, beamMount = self:salvageMount(mountId)
    if not def then return end
    mountId = beamMount
    local shipPos = self:shipPosition()
    local scan = self:fitStat("scanRange", 1)

    local hulk = self.salvageTarget
    if hulk and (not hulk.entity or not hulk.entity:isValid() or hulk.charges < 1) then
        if hulk.entity then self:releaseTarget(hulk.entity, true) end
        self.salvageTarget = nil
        hulk = nil
    end
    if hulk and not SalvageSites:hulkInReach(shipPos, hulk, scan) then
        self:notify("Targeted wreck is out of salvager reach: approach closer.", { 1.0, 0.7, 0.3 })
        return
    end
    hulk = hulk or SalvageSites:nearestHulk(shipPos, scan)
    if not hulk then
        self:notify("No salvageable wreck in reach.", { 1.0, 0.7, 0.3 })
        return
    end
    if self.miningJob then self:stopMining() end
    self.salvageJob = { mountId = mountId, hulk = hulk, progress = 0 }
    MiningBeam:start(self.playerShip, hulk.entity, function()
        return self:mountPosition(mountId)
    end, "salvage")
    self:notify(string.format("Salvaging %s (%d charges left): a cycle every %.1fs",
        hulk.site and hulk.site.archetypeLabel or "Wreck", hulk.charges, self:salvageCycle(def)),
        { 0.30, 0.94, 0.86 })
end

--- Stop the Salvager Beam.
---@param why string|nil
---@param color table|nil
function Meridian:stopSalvage(why, color)
    self.salvageJob = nil
    MiningBeam:stop()
    if why then self:notify(why, color or { 0.75, 0.8, 0.85 }) end
end

--- Each frame: advance active Salvager Beam cycle and update SalvageSites.
---@param dt number
function Meridian:updateSalvage(dt)
    if not self:isTravelGame() then return end
    SalvageSites:update(self, dt)
    if self.docked or self.mapMode ~= 0 or self.jump then
        if self.salvageJob then self:stopSalvage() end
        return
    end
    local job = self.salvageJob
    if not job then return end
    MiningBeam:update(dt)
    local def = self:salvageMount(job.mountId)
    if not def then
        self:stopSalvage("The salvager beam is gone.")
        return
    end
    local hulk = job.hulk
    if not hulk or not hulk.entity or not hulk.entity:isValid() or hulk.charges < 1 then
        self:stopSalvage("Salvaging complete: wreck stripped clean.")
        return
    end
    if not SalvageSites:hulkInReach(self:shipPosition(), hulk, self:fitStat("scanRange", 1)) then
        self:stopSalvage("Salvaging stopped: wreck out of reach.")
        return
    end
    local cycle = self:salvageCycle(def)
    job.progress = job.progress + dt
    if job.progress < cycle then return end
    job.progress = 0
    SalvageSites:salvageCycle(self, hulk, def.tool.units or 1)
    if hulk.charges < 1 then
        self:stopSalvage("Wreck stripped clean.", { 0.45, 0.95, 0.65 })
    end
end

------------------------------------------------------------------------------
-- Gas Scooping & Cosmic Radiation Collection (ResourceZones.lua)
------------------------------------------------------------------------------

function Meridian:toolMountOfKind(kind, mountId)
    local loadout = self.playerShip and self.playerShip:isValid()
        and self.playerShip:get(ConstructComponents.Loadout)
    if not loadout then return nil end
    local ids = {}
    for id in pairs(loadout.weapons or {}) do ids[#ids + 1] = id end
    table.sort(ids)
    for _, id in ipairs(ids) do
        if not mountId or id == mountId then
            local def = loadout:getWeapon(id)
            if def and def.tool and def.tool.kind == kind then return def, id end
        end
    end
    return nil
end

function Meridian:toggleScoop(mountId)
    local def, id = self:toolMountOfKind("scoop", mountId)
    local label = (def and def.displayName) or "Gas Scoop"
    if self.scoopJob then
        self:stopScoop(label .. " disengaged.")
        return
    end
    if self.docked then
        self:notify("Undock first.", { 1.0, 0.7, 0.3 })
        return
    end
    if not def then return end
    local zone = ResourceZones:activeGasZone(self:shipPosition())
    if not zone then
        self:notify("Fly inside a Gas Field cloud to engage " .. label .. ".", { 1.0, 0.7, 0.3 })
        return
    end
    self.scoopJob = { mountId = id, zone = zone, progress = 0, label = label }
    self:notify(string.format("%s active in %s (%s) — drift/orbit for faster intake.",
        label, zone.name, zone.primaryItem), zone.color)
end

function Meridian:stopScoop(why, color)
    self.scoopJob = nil
    if why then self:notify(why, color or { 0.75, 0.8, 0.85 }) end
end

function Meridian:toggleCollector(mountId)
    local def, id = self:toolMountOfKind("collector", mountId)
    local label = (def and def.displayName) or "Radiation Collector"
    if self.collectorJob then
        self:stopCollector(label .. " disengaged.")
        return
    end
    if self.docked then
        self:notify("Undock first.", { 1.0, 0.7, 0.3 })
        return
    end
    if not def then return end
    local zone, intensity = ResourceZones:activeRadiationZone(self:shipPosition())
    if not zone then
        self:notify("Fly into a Pulsar / Radiation Anomaly zone to engage " .. label .. ".", { 1.0, 0.7, 0.3 })
        return
    end
    self.collectorJob = { mountId = id, zone = zone, progress = 0, label = label }
    self:notify(string.format("%s active in %s (%.1fx flux) — watch your shields!",
        label, zone.name, intensity), zone.color)
end

function Meridian:stopCollector(why, color)
    self.collectorJob = nil
    if why then self:notify(why, color or { 0.75, 0.8, 0.85 }) end
end

function Meridian:updateResourceHarvesting(dt)
    if not self:isTravelGame() then return end
    ResourceZones:update(self, dt)
    if self.docked or self.mapMode ~= 0 or self.jump then
        if self.scoopJob then self:stopScoop() end
        if self.collectorJob then self:stopCollector() end
        return
    end
    local shipPos = self:shipPosition()
    local rate = math.max(0.1, self:fitStat("miningRate", 1))

    -- Gas Scoop job
    if self.scoopJob then
        local job = self.scoopJob
        local def = self:toolMountOfKind("scoop", job.mountId)
        local label = (def and def.displayName) or job.label or "Gas Scoop"
        local zone = ResourceZones:activeGasZone(shipPos)
        if not def then
            self:stopScoop(label .. " removed.")
        elseif not zone then
            self:stopScoop(label .. " stopped: left gas cloud.")
        else
            job.zone = zone
            -- Flying/orbiting inside the cloud boosts ram-scoop intake speed
            local rbCmp = self.playerShip and self.playerShip:get(PhysicsComponents.RigidBody)
            local body = rbCmp and rbCmp:getRigidBody()
            local vel = body and body:getVelocity()
            local speed = vel and math.sqrt(vel.x * vel.x + vel.y * vel.y + vel.z * vel.z) or 0
            local moveBonus = require("Shared.Data.ExplorationData").zones().gas.moveSpeedBonus or 0.45
            local moveMult = 1 + math.min(1, speed / 0.12) * moveBonus
            local cycle = def.tool.cycle / (rate * moveMult)
            job.progress = job.progress + dt
            if job.progress >= cycle then
                job.progress = 0
                if not ResourceZones:scoopCycle(self, zone, def.tool.units or 2) or zone.remaining < 1 then
                    self:stopScoop(zone.remaining < 1 and "Gas cloud depleted." or nil)
                end
            end
        end
    end

    -- Radiation Collector job
    if self.collectorJob then
        local job = self.collectorJob
        local def = self:toolMountOfKind("collector", job.mountId)
        local label = (def and def.displayName) or job.label or "Radiation Collector"
        local zone, intensity = ResourceZones:activeRadiationZone(shipPos)
        if not def then
            self:stopCollector(label .. " removed.")
        elseif not zone then
            self:stopCollector(label .. " stopped: left radiation zone.")
        else
            job.zone = zone
            local cycle = def.tool.cycle / (rate * (0.75 + 0.25 * intensity))
            job.progress = job.progress + dt
            if job.progress >= cycle then
                job.progress = 0
                if not ResourceZones:collectCycle(self, zone, def.tool.units or 2, intensity) or zone.remaining < 1 then
                    self:stopCollector(zone.remaining < 1 and "Radiation anomaly subsided." or nil)
                end
            end
        end
    end
end

------------------------------------------------------------------------------
-- The action bar (Modules/Constructs/Managers/ActionBar.lua)
------------------------------------------------------------------------------

--- What the ship can do on command, in bar order: tools on mounts, then
--- active modules by slot.
---@return string[] refs
function Meridian:actionRefs()
    local refs = {}
    local loadout = self.playerShip and self.playerShip:isValid()
        and self.playerShip:get(ConstructComponents.Loadout)
    if not loadout then return refs end
    local mounts = {}
    for id in pairs(loadout.weapons or {}) do mounts[#mounts + 1] = id end
    table.sort(mounts)
    for _, id in ipairs(mounts) do
        local def = loadout:getWeapon(id)
        if def and def.tool then refs[#refs + 1] = ActionBar.mountRef(id) end
    end
    for slot = 1, loadout:getModuleSlots() do
        local def = loadout:getModule(slot)
        if def and def:isActive() then refs[#refs + 1] = ActionBar.moduleRef(slot) end
    end
    return refs
end

--- Keep the flown ship's bar in step with its fit (cheap: called each frame).
function Meridian:syncActionBar()
    local ship = PlayerFleet:active()
    if ship then ActionBar.sync(ship, self:actionRefs()) end
end

--- What is in a bar slot and what it is doing, for the HUD:
--- { ref, name, kind ("module"|"tool"), ready, active, progress (0..1),
---   remaining (s) } or nil for an empty slot.
---@param index integer
---@return table|nil
function Meridian:actionSlot(index)
    local ship = PlayerFleet:active()
    local ref = ship and ActionBar.of(ship)[index]
    if not ref then return nil end
    local loadout = self.playerShip and self.playerShip:isValid()
        and self.playerShip:get(ConstructComponents.Loadout)
    if not loadout then return nil end
    local kind, where = ActionBar.parse(ref)
    if kind == "mount" then
        local def = loadout:getWeapon(where)
        if not def then return nil end
        if def.tool and def.tool.kind == "salvage" then
            local job = self.salvageJob
            local running = job ~= nil and job.mountId == where
            local cyc = self:salvageCycle(def)
            return {
                ref = ref, name = def.displayName, kind = "tool", ready = true, active = running,
                progress = running and math.min(1, job.progress / cyc) or 0,
                remaining = running and math.max(0, cyc - job.progress) or 0,
            }
        elseif def.tool and def.tool.kind == "scoop" then
            local job = self.scoopJob
            local running = job ~= nil and job.mountId == where
            local cyc = def.tool.cycle / math.max(0.1, self:fitStat("miningRate", 1))
            return {
                ref = ref, name = def.displayName, kind = "tool", ready = true, active = running,
                progress = running and math.min(1, job.progress / cyc) or 0,
                remaining = running and math.max(0, cyc - job.progress) or 0,
            }
        elseif def.tool and def.tool.kind == "collector" then
            local job = self.collectorJob
            local running = job ~= nil and job.mountId == where
            local cyc = def.tool.cycle / math.max(0.1, self:fitStat("miningRate", 1))
            return {
                ref = ref, name = def.displayName, kind = "tool", ready = true, active = running,
                progress = running and math.min(1, job.progress / cyc) or 0,
                remaining = running and math.max(0, cyc - job.progress) or 0,
            }
        end
        local job = self.miningJob
        local running = job ~= nil and job.mountId == where
        return {
            ref = ref, name = def.displayName, kind = "tool", ready = true, active = running,
            progress = running and math.min(1, job.progress / self:miningCycle(def)) or 0,
            remaining = running and math.max(0, self:miningCycle(def) - job.progress) or 0,
        }
    elseif kind == "module" then
        local def = loadout:getModule(where)
        if not def then return nil end
        for _, row in ipairs(AbilitySystem:status(self.playerShip)) do
            if row.slot == where then
                local cooling = not row.ready and row.cooldown > 0
                return {
                    ref = ref, name = def.displayName, kind = "module", ready = row.ready,
                    active = row.active > 0,
                    progress = cooling and (1 - row.remaining / row.cooldown) or 0,
                    remaining = row.active > 0 and row.active or row.remaining,
                }
            end
        end
        return { ref = ref, name = def.displayName, kind = "module", ready = true, active = false,
                 progress = 0, remaining = 0 }
    end
    return nil
end

--- What to call a ship or station in the HUD: an NPC's label, a station's,
--- "you" for the player's ship.
---@param entity Entity|nil
---@return string
function Meridian:contactName(entity)
    if not entity then return "?" end
    if self.playerShip and entity.id == self.playerShip.id then return "you" end
    local record = self.npcs and self.npcs:recordOf(entity)
    if record and record.label then return record.label end
    local places = self.npcs and self.npcs.places
    for _, dock in ipairs(places and places.docks or {}) do
        if dock.entity and dock.entity.id == entity.id then return dock.label or "station" end
    end
    for _, entry in ipairs(self.targets or {}) do
        if entry.entity and entry.entity.id == entity.id and entry.name then return entry.name end
    end
    return "target"
end

--- The weapons in the ship's mounts and what each is doing, for the HUD's
--- weapon bar: { mountId, name, size, state, firing, progress (reload,
--- 0..1), remaining (s), target (name) }, in mount order.
---
--- state is one of "firing", "reloading", "ready", "aiming", "no sight",
--- "out of range", "no target", "holding" (weapons off, the trigger free).
---@return table[]
function Meridian:weaponMounts()
    local battery = self.playerBattery
    if not battery or not battery.mountIds then return {} end
    local loadout = self.playerShip and self.playerShip:isValid()
        and self.playerShip:get(ConstructComponents.Loadout)
    local beaming = {}
    for _, beam in ipairs(battery.beams or {}) do
        if beam.mountId then beaming[beam.mountId] = true end
    end
    local aiOn = battery.control and battery.control:isActive()
    local triggerHeld = battery.control and battery.control.triggerHeld
    local list = {}
    for _, mountId in ipairs(battery.mountIds) do
        local mount = battery.turretsById[mountId]
        local turret = mount and mount.component
        if turret then
            local def = loadout and loadout:getWeapon(mountId)
            local ok, weapon = pcall(WeaponSystem.resolveWeapon, WeaponSystem, turret)
            weapon = ok and weapon or nil
            local cooldownMax = weapon and weapon.cooldown or 0
            local cooldown = turret.cooldown or 0
            local targetEntity = battery:getMountTarget(mountId)
            local firing = (turret.shotGlow or 0) > 0 or beaming[mountId] == true
            local state
            if firing then
                state = "firing"
            elseif cooldown > 0.05 then
                state = "reloading"
            elseif not targetEntity then
                state = "no target"
            elseif not aiOn and not triggerHeld then
                state = "holding"
            elseif turret.inRange == false then
                state = "out of range"
            elseif turret.hasLineOfSight == false then
                state = "no sight"
            elseif turret.ready == false then
                state = "aiming"
            else
                state = "ready"
            end
            list[#list + 1] = {
                mountId = mountId,
                name = def and def.name or (weapon and weapon.name) or mountId,
                size = weapon and weapon.mountSizeClass,
                state = state,
                firing = firing,
                glow = turret.shotGlow or 0,
                progress = cooldownMax > 0 and math.max(0, math.min(1, 1 - cooldown / cooldownMax)) or 1,
                remaining = cooldown,
                target = targetEntity and self:contactName(targetEntity) or nil,
                hostile = targetEntity ~= nil,
            }
        end
    end
    return list
end

--- A hit for the battle text: the player's weapons' hits on others, others'
--- on the player, and kills either way. Hits from one weapon on one target
--- in quick succession (a beam's ticks, a burst) are added up into one line.
---@param event table CombatLog's
function Meridian:battleText(event)
    local ship = self.playerShip
    if not ship or not event.target then return end
    local outgoing = event.attacker and event.attacker.id == ship.id
    local incoming = event.target.id == ship.id
    if not outgoing and not incoming then return end
    self.battleLog = self.battleLog or {}
    local now = self.simTime or 0
    local weaponName = event.weapon
    if outgoing and event.mountId then
        local loadout = ship:get(ConstructComponents.Loadout)
        local def = loadout and loadout:getWeapon(event.mountId)
        weaponName = def and def.name or weaponName
    end
    local who = outgoing and self:contactName(event.target) or self:contactName(event.attacker)
    local key = string.format("%s|%s|%s", outgoing and "out" or "in",
        tostring(event.mountId or weaponName), who)
    local entry
    for i = #self.battleLog, 1, -1 do
        local e = self.battleLog[i]
        if e.key == key and now - e.updated < 0.6 and not e.killed then entry = e break end
    end
    if not entry then
        entry = { key = key, born = now, damage = 0, hull = 0, hits = 0,
                  outgoing = outgoing, weapon = weaponName or "weapon", who = who }
        table.insert(self.battleLog, entry)
        if #self.battleLog > 24 then table.remove(self.battleLog, 1) end
    end
    entry.updated = now
    entry.damage = entry.damage + (event.damage or 0)
    entry.hull = entry.hull + (event.hullDamage or 0)
    entry.hits = entry.hits + 1
    if event.killed then
        entry.killed = true
        table.insert(self.battleLog, {
            key = key .. "|kill", born = now, updated = now, kill = true, outgoing = outgoing,
            weapon = weaponName or "weapon", who = who, damage = 0, hull = 0, hits = 0,
        })
    end
end

--- Use what is in a bar slot (its number key, or a click on it).
---@param index integer
function Meridian:useAction(index)
    local ship = PlayerFleet:active()
    local ref = ship and ActionBar.of(ship)[index]
    if not ref then
        self:notify(string.format("Slot %d of the action bar is empty.", index), { 0.7, 0.7, 0.7 })
        return
    end
    local kind, where = ActionBar.parse(ref)
    if kind == "mount" then
        local loadout = self.playerShip and self.playerShip:isValid()
            and self.playerShip:get(ConstructComponents.Loadout)
        local def = loadout and loadout:getWeapon(where)
        if def and def.tool and def.tool.kind == "salvage" then
            self:toggleSalvage(where)
        elseif def and def.tool and def.tool.kind == "scoop" then
            self:toggleScoop(where)
        elseif def and def.tool and def.tool.kind == "collector" then
            self:toggleCollector(where)
        else
            self:toggleMining(where)
        end
    elseif kind == "module" then
        self:fireModule(where)
    end
end

--- Drag one bar slot onto another (the HUD's action bar).
---@param from integer
---@param to integer
function Meridian:moveAction(from, to)
    local ship = PlayerFleet:active()
    if ship then ActionBar.move(ship, from, to) end
end

--- What the pilots can see of the player's ship: nothing while it is docked,
--- a fraction of their range while it is cloaked.
function Meridian:updatePlayerVisibility()
    if not self.npcs then return end
    local cloaked = self.cloak and self.cloak.active
    self.npcs:setPlayerVisibility(self.docked ~= nil, cloaked and Config.game.cloak.detection or 1)
end

--- The station the player can dock at now: the nearest one in range whose
--- owner isn't hostile to the player. Second result: the nearest in range
--- that refuses (to say why).
---@return table|nil dock, table|nil refused
function Meridian:dockInRange()
    local places = self.npcs and self.npcs.places
    if not places or not places.docks or not self.playerShip then return nil end
    local pos = self.playerShip:get(PhysicsComponents.RigidBody):getRigidBody():getPos()
    local best, refused, bestDist = nil, nil, math.huge
    for _, dock in ipairs(places.docks) do
        if dock.entity:isValid() then
            local d = pos:distance(dock.position)
            if d <= dock.radius * Config.game.docking.rangeFactor and d < bestDist then
                if self:dockRefusal(dock) then
                    refused = dock
                else
                    best, bestDist = dock, d
                end
            end
        end
    end
    return best, refused
end

--- Whether a station turns the player away, and why: its owner is hostile,
--- or the player is wanted here (Config.game.wanted: a fine they cannot pay,
--- or too many stars). Nil: welcome. The pirates ask no questions, and an
--- outpost is the player's own.
---@param dock table
---@return string|nil reason
function Meridian:dockRefusal(dock)
    if dock.outpost or dock.faction == Factions.Player then return nil end
    -- A hideout: open to the pirates' friends, and to anyone the law here
    -- is after
    if dock.hideout then
        if Reputation:isHostile(Factions.Pirate) and Wanted:stars() < 1 then
            return "The pirates won't let you in: they don't trust you. Crimes earn their trust; being wanted here gets you in."
        end
        return nil
    end
    if Reputation:isHostile(dock.faction) then
        return Factions.name(dock.faction) .. " refuse you docking."
    end
    if dock.faction == Factions.Pirate then return nil end
    local stars = Wanted:stars()
    if stars >= Config.game.wanted.refuseAt then
        return string.format("Wanted (%d stars): the stations here refuse you. Lie low, leave, or bribe a pirate.", stars)
    end
    if stars >= 1 and not PlayerWallet:has(Wanted:fine()) then
        return string.format("Wanted: docking means paying your fine of %s, and you cannot.",
            PlayerWallet.format(Wanted:fine()))
    end
    return nil
end

--- Dock the player's ship (Legacy Dockable:addDocked): inside the station,
--- hidden, out of reach; hull and shields repaired; the camera orbits the
--- station.
---@param dock table
function Meridian:dockPlayer(dock)
    if not self.flow:to(Phase.Docked, dock.label) then return end
    -- The travel drive cannot stay engaged (nor the ship passing through
    -- things) inside a station
    require("Modules.Constructs.Systems.TravelDriveSystem"):reset(self.playerShip)
    if self.cloak.active then self:setCloak(false) end
    AutoPilotSystem:disengage(self.playerShip)
    self.course = nil
    local rb = self.playerShip:get(PhysicsComponents.RigidBody):getRigidBody()
    rb:setKinematic(true)
    rb:setPos(Position(dock.position.x, dock.position.y, dock.position.z))
    local render = self.playerShip:get(RenderComponent)
    if render then render:setVisible(false) end
    local targetable = self.playerShip:get(ConstructComponents.Targetable)
    if targetable then targetable:setEnabled(false) end
    if self.playerBattery then self.playerBattery:setAIActive(false) end

    -- Shields recharge free at a station; the hull costs (R, repairHull)
    local defense = self.playerShip:get(ConstructComponents.Defense)
    if defense then defense:setCurrentShield(defense:getMaxShield()) end

    self.docked = dock
    self:updatePlayerVisibility()
    self:setOrbitFocus(dock.entity, self:orbitDistances(dock.radius))
    self:notify("Docked. Shields recharged.", { 0.6, 0.9, 1.0 })
    -- Wanted here: a lawful station takes the fine first (dockRefusal
    -- made sure it can be paid)
    if dock.faction ~= Factions.Pirate and not dock.outpost and Wanted:stars() >= 1 then
        local fine = Wanted:fine()
        if PlayerWallet:remove(fine, "Fine") then
            Wanted:clear()
            self:notify(string.format("Fine of %s paid: you are no longer wanted here.", PlayerWallet.format(fine)),
                { 1.0, 0.75, 0.35 })
        end
    end
    -- Bounty vouchers are cashed at any station that is not a pirate's
    if dock.faction ~= Factions.Pirate then
        local paid = BountyBoard:cash()
        if paid then
            self:notify(string.format("%d bounty voucher(s) cashed: +%s, +%d commendations, security standing +%.2f",
                paid.count, PlayerWallet.format(paid.credits), paid.commendations, paid.standing), { 1.0, 0.85, 0.35 })
        end
    end
    -- Station contracts to hand in here
    local due = 0
    for _, k in ipairs(ContractBoard.contracts) do
        if ContractBoard:canDeliver(self, dock, k) then due = due + 1 end
    end
    if due > 0 then
        self:notify(string.format("%d contract(s) can be handed in here: the Contracts tab.", due), { 0.45, 0.95, 0.6 })
    end
    self:recordMarketIntel()
    -- The station's own screen: its market, its production and the way out
    self:openStationScreen()
end

--- Where the market moves the player's goods: the hangar at the station
--- being traded with, and the ship's hold. Set once, before any trading.
function Meridian:connectMarket()
    MarketSystem:setPlayerAccess({
        hangar = function(key) return key and PlayerFactories:hangar(key) or nil end,
        cargo = function() return PlayerCargo:get() end,
    })
end

--- This system's stations by key, for the market and the player's lines.
---@return Entity[] stations, table<Entity, string> keys
function Meridian:marketStations()
    local stations, keys = {}, {}
    local places = self.npcs and self.npcs.places
    for _, dock in ipairs(places and places.docks or {}) do
        if dock.key and dock.entity:isValid() then
            stations[#stations + 1] = dock.entity
            keys[dock.entity] = dock.key
        end
    end
    return stations, keys
end

--- What the player knows of this system's books, written down so the markets
--- of nearby systems can be read from the station screen later.
function Meridian:recordMarketIntel()
    local places = self.npcs and self.npcs.places
    for _, dock in ipairs(places and places.docks or {}) do
        if dock.key and dock.entity:isValid() then
            local book = dock.entity:get(EconomyComponents.OrderBook)
            if book then
                MarketIntel:record(dock.key, self.currentSystemId or 1, dock.label,
                    book, self.simTime or 0)
            end
        end
    end
end

--- Take one of the player's other ships, parked at this station. The ship
--- being flown is left here with its fittings in it, and the one taken comes
--- with whatever is in its own mounts and slots: a fit belongs to a ship, so
--- nothing moves between them (`PlayerFleet`).
---@param ship PlayerShip
---@return boolean taken
function Meridian:flyShip(ship)
    if not ship then return false end
    if not self.docked then
        self:notify("Ships are changed at a station.", { 1.0, 0.7, 0.3 })
        return false
    end
    -- The button that calls this is drawn by the station screen, and the
    -- change destroys the ship the screen is reading: it happens on the next
    -- simulation step instead, with the screen between frames.
    self.pendingShipChange = { ship = ship }
    return true
end

--- Make a ship of a hull in this station's hangar and fly it. The hull item
--- is spent, the new ship has nothing in it, and the ship being flown stays
--- here with its fit.
---@param hull HullDefinition
---@return boolean commissioned
function Meridian:commissionHull(hull)
    if not hull then return false end
    if not self.docked then
        self:notify("A hull is fitted out at a station.", { 1.0, 0.7, 0.3 })
        return false
    end
    self.pendingShipChange = { hull = hull }
    return true
end

------------------------------------------------------------------------------
-- The debug menu (~, UI/HmGui/Views/Gameplay/DebugMenu.lua): for testing
------------------------------------------------------------------------------

function Meridian:toggleDebugMenu()
    self.debugMenuOpen = not self.debugMenuOpen
end

---@param n number
function Meridian:debugGiveCredits(n)
    PlayerWallet:add(n, "Debug")
    self:notify(string.format("Debug: +%s", PlayerWallet.format(n)), { 1.0, 0.6, 0.25 })
end

--- Units of an item into the hold (the hangar when docked), room or not.
---@param def ItemDefinition
---@param n integer
function Meridian:debugGiveItem(def, n)
    local store = self.docked and self.docked.key and PlayerFactories:hangar(self.docked.key) or PlayerCargo:get()
    store:restore(def.id, n)
    self:notify(string.format("Debug: +%d %s (%s)", n, def.displayName, self.docked and "hangar" or "hold"),
        { 1.0, 0.6, 0.25 })
end

--- A new, empty ship of a hull, flown where the ship is now (docked or not).
---@param hull HullDefinition
function Meridian:debugFlyHull(hull)
    self.pendingShipChange = { debugHull = hull }
end

--- The best weapon that fits in every mount of the ship (tools stay), then
--- the ship rebuilt so every mount is in its battery.
function Meridian:debugArmShip()
    local ship = PlayerFleet:active()
    if not ship or not self.playerShip then return end
    PlayerFleet:record(self.playerShip)
    local order = { sm = 1, m = 2, l = 3, xl = 4 }
    local weapons = {}
    for _, def in ipairs(Fittings:getAll()) do
        if def:isWeapon() and not def:isTool() then weapons[#weapons + 1] = def end
    end
    local armed = 0
    for _, mount in ipairs(ShipFittingSystem:mounts(self.playerShip)) do
        local current = ship.weapons[mount.mountId] and Fittings:get(ship.weapons[mount.mountId])
        if not (current and current:isTool()) then
            local best = nil
            for _, def in ipairs(weapons) do
                if ShipFittingSystem:weaponFits(def, mount.sizeClass) and (not best
                        or (order[def.sizeClass] or 0) > (order[best.sizeClass] or 0)) then
                    best = def
                end
            end
            if best then
                ship.weapons[mount.mountId] = best.id
                armed = armed + 1
            end
        end
    end
    self.pendingShipChange = { debugRebuild = true }
    self:notify(string.format("Debug: %d mount(s) armed", armed), { 1.0, 0.6, 0.25 })
end

function Meridian:debugRepair()
    if not self.playerShip then return end
    local health = self.playerShip:get(CoreComponentsAll.Health)
    if health then health:setCurrentHealth(health:getMaxHealth()) end
    local defense = self.playerShip:get(ConstructComponents.Defense)
    if defense then defense:setCurrentShield(defense:getMaxShield()) end
end

--- An NPC of a role beside the ship.
---@param role string
function Meridian:debugSpawn(role)
    local here = self:shipPosition()
    if not (here and self.npcs) then return end
    self.npcs:spawnWithEscorts(role, self.npcs:near(here, 3))
    self:notify("Debug: spawned a " .. role, { 1.0, 0.6, 0.25 })
end

--- Straight to a system: no gate, no drive, no fuel.
---@param systemId integer
function Meridian:debugJump(systemId)
    if systemId == self.currentSystemId or not self.galaxy then return end
    if self.docked then
        self:notify("Debug: undock first.", { 1.0, 0.6, 0.25 })
        return
    end
    self.debugMenuOpen = false
    self:startJump({ destination = self.galaxy.systems[systemId] }, true)
end

--- Carry out a queued change of ship (`flyShip`, `commissionHull`), between
--- frames.
function Meridian:processShipChange()
    local pending = self.pendingShipChange
    if not pending then return end
    self.pendingShipChange = nil
    -- The debug menu's: a new ship of a hull, or the same one rebuilt, where
    -- it is, docked or not
    if pending.debugHull or pending.debugRebuild then
        local rb = self.playerShip and self.playerShip:get(PhysicsComponents.RigidBody)
        rb = rb and rb:getRigidBody()
        if not rb then return end
        local p, facing = rb:getPos(), rb:getRot():getForward()
        if pending.debugHull then
            PlayerFleet:record(self.playerShip)
            local ship = PlayerFleet:commission(pending.debugHull, nil)
            if ship then PlayerFleet:setActive(ship, nil) end
        end
        local dock = self.docked
        self:respawnPlayerShip(Position(p.x, p.y, p.z), facing)
        if dock then self:dockPlayer(dock) end
        if pending.debugHull then
            self:notify("Debug: now flying a " .. pending.debugHull.displayName, { 1.0, 0.6, 0.25 })
        end
        return
    end
    local dock = self.docked
    if not dock then
        self:notify("Ships are changed at a station.", { 1.0, 0.7, 0.3 })
        return false
    end
    local hangar = dock.key and PlayerFactories:hangar(dock.key)
    -- What is on the ship now is what it keeps, whoever fitted it
    PlayerFleet:record(self.playerShip)
    local previous = PlayerFleet:active()

    local ship = pending.ship
    if pending.hull then
        -- A hull out of the hangar becomes a ship of the player's
        if not hangar or hangar:count(pending.hull.itemId) < 1 then
            self:notify("That hull is not in this hangar.", { 1.0, 0.4, 0.3 })
            return false
        end
        if hangar:remove(pending.hull.itemId, 1) < 1 then
            self:notify("That hull is not in this hangar.", { 1.0, 0.4, 0.3 })
            return false
        end
        ship = PlayerFleet:commission(pending.hull, dock.key)
        if not ship then
            hangar:add(pending.hull.itemId, 1)
            self:notify("That hull cannot be made into a ship.", { 1.0, 0.4, 0.3 })
            return false
        end
    end

    local ok, reason = PlayerFleet:setActive(ship, dock.key)
    if not ok then
        self:notify("Cannot take that ship: " .. (reason or "no"), { 1.0, 0.4, 0.3 })
        return false
    end

    -- Rebuild the ship where it is docked, in the new frame
    local body = self.playerShip and self.playerShip:get(PhysicsComponents.RigidBody)
    local rb = body and body:getRigidBody()
    local position = rb and rb:getPos() or Position(dock.position.x, dock.position.y, dock.position.z)
    self:respawnPlayerShip(Position(position.x, position.y, position.z), nil)
    -- Docked again: the new ship is inside the station, as the old one was
    self:dockPlayer(dock)
    self:notify(string.format("Now flying %s (%s stays here%s)", ship.name,
        previous and previous.name or "nothing",
        previous and PlayerFleet.fittingCount(previous) > 0 and ", fitted as it is" or ""),
        { 0.6, 0.9, 1.0 })
    return true
end

--- Take everything out of one of the player's ships and leave it in this
--- station's hangar.
---@param ship PlayerShip
---@return boolean stripped
function Meridian:stripShip(ship)
    local dock = self.docked
    if not ship then return false end
    if not dock then
        self:notify("A ship is stripped at a station.", { 1.0, 0.7, 0.3 })
        return false
    end
    local hangar = dock.key and PlayerFactories:hangar(dock.key)
    if ship.id == (PlayerFleet.activeId or -1) then PlayerFleet:record(self.playerShip) end
    local taken, reason = PlayerFleet:strip(ship, hangar, self.playerShip)
    if taken < 1 then
        self:notify("Nothing came off: " .. (reason or "no"), { 1.0, 0.7, 0.3 })
        return false
    end
    if ship.id == (PlayerFleet.activeId or -1) then self:applyFitToShip() end
    self:notify(string.format("%s stripped: %d fitting(s) in the hangar.", ship.name, taken),
        { 0.6, 0.9, 1.0 })
    return true
end

--- Give a ship's bare hull back as an item to sell. Only an empty ship, and
--- not the one being flown.
---@param ship PlayerShip
---@return boolean done
function Meridian:decommissionShip(ship)
    local dock = self.docked
    if not ship or not dock then return false end
    local hangar = dock.key and PlayerFactories:hangar(dock.key)
    local ok, reason = PlayerFleet:decommission(ship, hangar)
    if not ok then
        self:notify("Cannot break that ship up: " .. (reason or "no"), { 1.0, 0.4, 0.3 })
        return false
    end
    self:notify(string.format("%s broken up: the hull is in the hangar.", ship.name),
        { 0.6, 0.9, 1.0 })
    return true
end

--- The autopilot's colour in the messages the overview's actions leave.
local AUTOPILOT_MESSAGE_COLOR = { 0.51, 0.92, 1.0 }

------------------------------------------------------------------------------
-- The overview: what is in the system, and what to do about it
-- (Modules/Navigation/Systems/SystemOverview.lua lists it,
-- UI/HmGui/Views/Gameplay/OverviewPanel.lua draws it)
------------------------------------------------------------------------------

--- Whether the overview can be up at all: in flight, with no map, no pause
--- menu and no jump under way. Docked, the station screen has the cursor.
---@return boolean
function Meridian:overviewAvailable()
    return self.playerShip ~= nil and self.playerShip:isValid()
        and not self.docked and (self.mapMode or 0) == 0
        and not self.pauseMenuOpen and not self.jump
end

--- Whether the overview is on the screen now.
---@return boolean
function Meridian:overviewShowing()
    return self.overviewShown == true and self:overviewAvailable()
end

--- The in-flight windows (WindowsPanel): which are open.
---@param id string "inventory", "character" or "standings"
function Meridian:toggleWindow(id)
    self.windows = self.windows or {}
    self.windows[id] = not self.windows[id]
end

--- Whether any window is on the screen now (in flight, no map or menu).
---@return boolean
function Meridian:windowsShowing()
    if not (self.windows and self:overviewAvailable()) then return false end
    for _, open in pairs(self.windows) do
        if open then return true end
    end
    return false
end

--- Escape in flight: put away what is open on the screen, one layer a
--- press -- a question (answered no), the overview's context menu, then
--- every window and the expanded overview together. Returns whether there
--- was anything; with nothing open, Escape brings up the game menu instead.
---@return boolean
function Meridian:dismissOpenUI()
    if self.debugMenuOpen then
        self.debugMenuOpen = false
        return true
    end
    if self:confirmationShowing() then
        self:answerConfirmation(false)
        return true
    end
    if require("UI.HmGui.Views.Gameplay.OverviewPanel").closeMenu() then
        return true
    end
    if require("UI.HmGui.Views.Gameplay.TargetsPanel").closeMenu() then
        return true
    end
    local closed = false
    if self:windowsShowing() then
        for id, open in pairs(self.windows) do
            if open then self.windows[id] = false end
        end
        closed = true
    end
    if self:overviewShowing() then
        self:setOverview(false)
        closed = true
    end
    return closed
end

--- Open or close the overview.
---@param shown boolean
function Meridian:setOverview(shown)
    self.overviewShown = shown and true or false
    if self.overviewShown then SystemOverview:update(self, 0, true) end
end

--- Each frame: the cursor and the mouse go to the overview while it shows
--- and back to the camera when it goes, the list stays current, and the
--- things the overview started (a look, a dock or a jump on arrival) are
--- seen through.
---@param dt number
function Meridian:updateOverview(dt)
    -- The cursor is the UI's while the overview or a question is on screen
    local overview = self:overviewShowing()
    local showing = overview or self:confirmationShowing() or self:windowsShowing()
        or (self.debugMenuOpen and not self.docked)
    if showing ~= (self.overviewHoldsCursor == true) then
        self.overviewHoldsCursor = showing
        if self.player then self.player:setMouseSteering(not showing) end
        -- Closed in flight: the camera's own cursor comes back. (Closed by
        -- docking or a map: whatever opened takes the cursor itself.)
        if not showing and self.player and not self.docked and (self.mapMode or 0) == 0 then
            self.player:setMode(self.player:getMode())
        end
    end
    if showing then
        -- Freed every frame, since a camera switch re-grabs it
        CursorManager:free()
    end
    -- The list is kept current whenever it is on screen, brief or expanded
    if self:overviewAvailable() then SystemOverview:update(self, dt) end

    -- A look at something ends when it goes, or when the camera leaves it.
    -- Docking and jumping take the camera themselves: the look is just
    -- forgotten, and the camera left to them.
    if self.lookingAt then
        if self.docked or self.jump then
            self.lookingAt, self.lookReturnMode = nil, nil
        elseif not self.lookingAt:isValid()
                or (self.player and self.player:getMode() ~= Enums.CameraMode.Orbit) then
            self:lookAtShip()
        end
    end
    self:processArrivalAction()
    self:updateTargeting()
end

--- The radius to frame an entity by.
---@param entity Entity
---@return number
local function radiusOf(entity)
    local rbCmp = entity:get(PhysicsComponents.RigidBody)
    local body = rbCmp and rbCmp:getRigidBody()
    if body then return body:getBoundingRadius() end
    local transform = entity:get(PhysicsComponents.Transform)
    return transform and transform:getScale() or 1
end

--- Point the orbit camera at something: it circles that, framed by its size,
--- until the player stops looking (the overview's menu) or switches camera.
--- The orbit camera is not a piloting one, so the ship flies on its
--- autopilot or not at all while the player looks.
---@param entity Entity
---@param name string|nil for the message
function Meridian:lookAt(entity, name)
    if not entity or not entity:isValid() or not self.player then return end
    if SystemOverview.same(entity, self.playerShip) then
        self:lookAtShip(true)
        return
    end
    -- The camera to go back to: the one the player was in before the first
    -- look, not a look before this one
    if not self.lookingAt then self.lookReturnMode = self.player:getMode() end
    self.lookingAt = entity
    self:setOrbitFocus(entity, self:orbitDistances(math.max(radiusOf(entity), 1e-3)))
    if name then
        self:notify(string.format("Looking at %s  ·  Stop looking from the overview", name),
            { 0.6, 0.9, 1.0 })
    end
end

--- The orbit camera back on the player's own ship.
---@param returnToCamera boolean|nil also go back to the camera the player
---  was in before looking (Stop looking); nil when the player has already
---  switched camera themselves
function Meridian:lookAtShip(returnToCamera)
    local mode = self.lookReturnMode
    self.lookingAt, self.lookReturnMode = nil, nil
    if not self.player then return end
    self.player:setOrbitTarget(nil)
    if returnToCamera and mode and mode ~= self.player:getMode() then
        self.player:setMode(mode)
    end
end

--- Fly to something on the autopilot. It stops short of it by its size.
---@param entity Entity
---@param name string|nil for the message
---@param arrivalRange number|nil stop this close (default: by the target's size)
---@return boolean engaged
function Meridian:approach(entity, name, arrivalRange)
    if not entity or not entity:isValid() or not self.playerShip then return false end
    if self.docked then
        self:notify("Undock first.", { 1.0, 0.7, 0.3 })
        return false
    end
    self.arrivalAction = nil
    -- A course between systems is left alone: if this is the course's gate
    -- the jump keeps it, and any other gate drops it (startJump)
    AutoPilotSystem:engageEntity(self.playerShip, entity, arrivalRange)
    if name then self:notify("Autopilot: approaching " .. name, AUTOPILOT_MESSAGE_COLOR) end
    return true
end

--- Dock at a station: now, if it is in range; otherwise fly there and dock
--- on arrival.
---@param dock table the station's dock record (npcs.places.docks)
function Meridian:dockAt(dock)
    if not dock or not dock.entity:isValid() then return end
    local inRange, refused = self:dockInRange()
    if inRange and SystemOverview.same(inRange.entity, dock.entity) then
        self:dockPlayer(dock)
        self:autosave()
        return
    end
    if refused and SystemOverview.same(refused.entity, dock.entity) then
        self:notify(self:dockRefusal(refused) or "Docking refused.", { 1.0, 0.4, 0.3 })
        return
    end
    -- Stop well inside docking range, so the dock happens on arrival
    if self:approach(dock.entity, nil, dock.radius * Config.game.docking.rangeFactor * 0.7) then
        self.arrivalAction = { kind = "dock", entity = dock.entity }
        self:notify(string.format("Autopilot: docking at %s", dock.label), AUTOPILOT_MESSAGE_COLOR)
    end
end

--- Jump through a gate: now, if it is in range; otherwise fly there and
--- jump on arrival.
---@param gate JumpGatePlacement
function Meridian:jumpVia(gate)
    if not gate or not gate.entity:isValid() then return end
    local near = self:gateInRange()
    if near and SystemOverview.same(near.entity, gate.entity) then
        self:startJump(near)
        return
    end
    -- Into the gate's activation range, where the jump happens
    if self:approach(gate.entity, nil, Config.game.jumpGates.activationRange * 0.5) then
        self.arrivalAction = { kind = "jump", entity = gate.entity }
        self:notify(string.format("Autopilot: jumping to %s", gate.destination.name),
            AUTOPILOT_MESSAGE_COLOR)
    end
end

--- What the overview asked to happen on arrival: dock or jump the moment
--- the ship is in range, and let it go if the autopilot stops short (it
--- arrived somewhere else, or the player took the controls).
function Meridian:processArrivalAction()
    local action = self.arrivalAction
    if not action then return end
    if self.docked or self.jump or not action.entity:isValid() or not self.playerShip then
        self.arrivalAction = nil
        return
    end
    if action.kind == "dock" then
        local dock, refused = self:dockInRange()
        if dock and SystemOverview.same(dock.entity, action.entity) then
            self.arrivalAction = nil
            AutoPilotSystem:disengage(self.playerShip)
            self:dockPlayer(dock)
            self:autosave()
            return
        end
        if refused and SystemOverview.same(refused.entity, action.entity) then
            self.arrivalAction = nil
            AutoPilotSystem:disengage(self.playerShip)
            self:notify(self:dockRefusal(refused) or "Docking refused.", { 1.0, 0.4, 0.3 })
            return
        end
    elseif action.kind == "deploy" then
        if self:shipDistanceTo(action.anchor.position) <= Config.game.outposts.deployRange then
            self.arrivalAction = nil
            AutoPilotSystem:disengage(self.playerShip)
            self:finishDeploy(action.kind_, action.anchor)
            return
        end
    elseif action.kind == "jump" then
        local gate = self:gateInRange()
        if gate and SystemOverview.same(gate.entity, action.entity) then
            self.arrivalAction = nil
            self:startJump(gate)
            return
        end
    end
    if not AutoPilotSystem:isActive(self.playerShip) then
        self.arrivalAction = nil
        local stopped = {
            dock = "Stopped short of the station: not docking.",
            jump = "Stopped short of the gate: not jumping.",
            deploy = "Stopped short of the slot: not deploying.",
        }
        self:notify(stopped[action.kind] or "Autopilot stopped.", { 1.0, 0.7, 0.3 })
    end
end

------------------------------------------------------------------------------
-- Deploying an outpost (PlayerStations): a kit, a free slot on a planet's
-- station ring or along a belt, and the ship there
------------------------------------------------------------------------------

--- How far the player's ship is from a position (math.huge without a ship).
---@param p table { x, y, z }
---@return number
function Meridian:shipDistanceTo(p)
    local rbCmp = self.playerShip and self.playerShip:get(PhysicsComponents.RigidBody)
    local body = rbCmp and rbCmp:getRigidBody()
    if not body then return math.huge end
    local pos = body:getPos()
    local dx, dy, dz = pos.x - p.x, pos.y - p.y, pos.z - p.z
    return math.sqrt(dx * dx + dy * dy + dz * dz)
end

--- Where a kind's kit is to be had in this system: the hold first, then
--- the player's hangars at the stations here.
---@param kind string
---@return table|nil source { kind ("hold"|"hangar"), stock (StockComponent), key, label }
function Meridian:kitSource(kind)
    local def = PlayerStations.kitOf(kind)
    if not def then return nil end
    if PlayerCargo:count(def.id) > 0 then
        return { kind = "hold", stock = PlayerCargo:get(), label = "your hold" }
    end
    local places = self.npcs and self.npcs.places
    for _, dock in ipairs(places and places.docks or {}) do
        local record = dock.key and PlayerFactories.stations[dock.key]
        if record and record.hangar:count(def.id) > 0 then
            return { kind = "hangar", stock = record.hangar, key = dock.key,
                     label = "your hangar at " .. dock.label }
        end
    end
    return nil
end

--- The outpost kinds the player could deploy here and now, in
--- Config.game.outposts.order: { kind, name, source }.
---@return table[]
function Meridian:deployableKinds()
    local list = {}
    if not self:isTravelGame() then return list end
    for _, kind in ipairs(Config.game.outposts.order) do
        local cfg = PlayerStations.kindOf(kind)
        local source = cfg and self:kitSource(kind)
        if source then list[#list + 1] = { kind = kind, name = cfg.name, source = source } end
    end
    return list
end

--- Deploy an outpost of `kind` at the nearest free slot of a planet or a
--- belt: now, if the ship is at it; otherwise fly there and deploy on
--- arrival (processArrivalAction).
---@param kind string
---@param parent Entity a planet or an asteroid belt
---@param parentName string|nil
function Meridian:deployOutpost(kind, parent, parentName)
    local cfg = PlayerStations.kindOf(kind)
    if not cfg or not parent or not parent:isValid() or not self.playerShip then return end
    if self.docked then
        self:notify("Undock first.", { 1.0, 0.7, 0.3 })
        return
    end
    if not self:kitSource(kind) then
        self:notify(string.format("No %s here: carry one in your hold, or keep one in a hangar in this system.",
            PlayerStations.kitOf(kind).name), { 1.0, 0.7, 0.3 })
        return
    end
    local rbCmp = self.playerShip:get(PhysicsComponents.RigidBody)
    local from = rbCmp:getRigidBody():getPos()
    local anchor = PlayerStations:nearestFreeAnchor(self, parent, from)
    if not anchor then
        self:notify(string.format("No free slot at %s.", parentName or "that"), { 1.0, 0.7, 0.3 })
        return
    end
    if self:shipDistanceTo(anchor.position) <= Config.game.outposts.deployRange then
        self:finishDeploy(kind, anchor)
        return
    end
    self.arrivalAction = nil
    local p = anchor.position
    AutoPilotSystem:engagePosition(self.playerShip, Position(p.x, p.y, p.z),
        Config.game.outposts.deployRange * 0.5)
    self.arrivalAction = { kind = "deploy", kind_ = kind, anchor = anchor, entity = parent }
    self:notify(string.format("Autopilot: deploying a %s at %s", cfg.name, parentName or "the slot"),
        AUTOPILOT_MESSAGE_COLOR)
end

--- The ship is at the slot: spend the kit, record the outpost and build it.
---@param kind string
---@param anchor table
function Meridian:finishDeploy(kind, anchor)
    local source = self:kitSource(kind)
    local def = PlayerStations.kitOf(kind)
    if not source or not def then
        self:notify("The kit is gone: not deploying.", { 1.0, 0.7, 0.3 })
        return
    end
    -- Someone may have taken the slot meanwhile (another outpost)
    for _, other in ipairs(PlayerStations:anchors(self)) do
        if other.id == anchor.id and not other.free then
            self:notify("That slot is taken now: not deploying.", { 1.0, 0.7, 0.3 })
            return
        end
    end
    if source.stock:remove(def.id, 1) < 1 then return end
    local system = self.galaxy and self.galaxy.systems[self.currentSystemId]
    local record = PlayerStations:deploy(kind, self.currentSystemId or 1, anchor, system and system.name)
    if not record then
        source.stock:add(def.id, 1)
        return
    end
    local station = self:buildPlayerStation(record)
    local entry = self.playerStationEntities[#self.playerStationEntities]
    local places = self.npcs and self.npcs.places
    if places then
        local dock = self:openPlayerStation(entry, places.docks)
        if dock then table.insert(places.stations, dock.position) end
    end
    SystemOverview:invalidate()
    if self.mapState then
        self.mapState._entityListBuilt = false
        self.mapState._dotCache = nil
    end
    self:notify(string.format("%s deployed (the kit from %s). Dock to set up its lines and market.",
        record.name, source.label), { 0.3, 1.0, 0.45 })
    Log.Info("Outpost: %s (%s) at %s in system %d", record.name, kind, anchor.id, record.systemId)
    self:autosave()
    return station
end

------------------------------------------------------------------------------
-- Targeting: the ship the player has locked, and whether to attack it
------------------------------------------------------------------------------

--- Lock a ship. The player's turrets put every mount that can reach it on
--- it, instead of spreading over whatever is near -- if it is a ship they
--- would engage anyway (one whose faction is hostile). A ship that is not
--- hostile is only marked and followed on the HUD: shooting it is Attack.
---@param entity Entity
---@param name string|nil
---@param faction string|nil the ship's faction (Attack's warning needs it)
function Meridian:lockTarget(entity, name, faction)
    if not entity or not entity:isValid() then return end
    if SystemOverview.same(entity, self.playerShip) then return end
    if not self:addTarget({ entity = entity, kind = "ship", name = name or "target", faction = faction }) then
        return
    end
    self.target = entity
    self.targetName = name or "target"
    self.targetFaction = faction
    -- A new lock is not an attack on it, even if the last one was
    self.attacking = false
    self:notify(string.format("Target locked: %s", self.targetName), { 1.0, 0.85, 0.35 })
end

--- Lock a ship and open fire on it, hostile or not. Shooting a ship whose
--- faction is not hostile costs standing with that faction, hit by hit
--- (Reputation), and enough of it turns the whole faction against the
--- player -- which the player is asked to confirm before it can happen
--- (see `updateTargeting`).
---@param entity Entity
---@param name string|nil
---@param faction string|nil the ship's faction
function Meridian:attackTarget(entity, name, faction)
    if not entity or not entity:isValid() then return end
    self:lockTarget(entity, name, faction)
    if not SystemOverview.same(self.target, entity) then return end
    self.attacking = true
    local entry = self:findTarget(entity)
    if entry then entry.attack = true end
    local who = faction and Factions.name(faction) or "its faction"
    self:notify(string.format("Attacking %s: every hit costs standing with %s", self.targetName, who),
        { 1.0, 0.45, 0.35 })
end

--- Let go of the active ship target.
function Meridian:clearTarget()
    if self.target then
        self:releaseTarget(self.target)
    end
    self.target, self.targetName, self.targetFaction, self.attacking = nil, nil, nil, false
end

--- Whether an entity is among the targets.
---@param entity Entity|nil
---@return boolean
function Meridian:isTarget(entity)
    return self:findTarget(entity) ~= nil
end

------------------------------------------------------------------------------
-- The target list (TargetsPanel): what the player has targeted, ships and
-- rocks, only ever by their own choice (the overview's Target, Tab). One
-- ship is the active target -- the guns' focus, `self.target` -- and one
-- rock the mining laser's, `self.rockTarget`. A target goes when it is
-- cleared (its X, or Clear target), destroyed or mined out, and they all go
-- on docking or jumping.
------------------------------------------------------------------------------

---@return table[] { entity, kind = "ship"|"rock", name, faction, rock }
function Meridian:targetList()
    self.targets = self.targets or {}
    return self.targets
end

---@param entity Entity|nil
---@return table|nil entry, integer|nil index
function Meridian:findTarget(entity)
    if not entity then return nil end
    for i, t in ipairs(self:targetList()) do
        if SystemOverview.same(t.entity, entity) then return t, i end
    end
    return nil
end

--- Add a target (or refresh it). With the list full, the oldest that is not
--- active makes room. Returns the entry.
---@param entry table
---@return table|nil
function Meridian:addTarget(entry)
    if not entry.entity or not entry.entity:isValid() then return nil end
    local list = self:targetList()
    local existing = self:findTarget(entry.entity)
    if existing then
        for k, v in pairs(entry) do existing[k] = v end
        return existing
    end
    local max = self:maxTargets()
    if #list >= max then
        for i, t in ipairs(list) do
            if not self:isActiveTarget(t) then
                table.remove(list, i)
                break
            end
        end
        if #list >= max then
            self:notify("The target list is full.", { 1.0, 0.7, 0.3 })
            return nil
        end
    end
    list[#list + 1] = entry
    return entry
end

--- How many targets the ship can hold: more for a ship with more mounts
--- (Config.game.targeting) -- a bigger, better-armed hull tracks more, and
--- its guns spread over them.
---@return integer
function Meridian:maxTargets()
    local cfg = Config.game.targeting or {}
    local mounts = 0
    local loadout = self.playerShip and self.playerShip:isValid()
        and self.playerShip:get(ConstructComponents.Loadout)
    if loadout then
        for _ in pairs(loadout.weapons or {}) do mounts = mounts + 1 end
    end
    local n = (cfg.base or 1) + (cfg.perMount or 1) * mounts
    return math.max(cfg.min or 2, math.min(cfg.cap or 8, math.floor(n)))
end

--- Whether a target entry is the active ship target or the mining target.
---@param entry table
---@return boolean
function Meridian:isActiveTarget(entry)
    if entry.kind == "rock" then
        return self.rockTarget ~= nil and SystemOverview.same(self.rockTarget.entity, entry.entity)
    end
    return SystemOverview.same(self.target, entry.entity)
end

--- Make a target the active one of its kind.
---@param entry table
function Meridian:activateTarget(entry)
    if not entry or not entry.entity:isValid() then return end
    if entry.kind == "rock" then
        self.rockTarget = entry.rock or self:rockInfoFor(entry.entity)
    elseif not SystemOverview.same(self.target, entry.entity) then
        self.target, self.targetName, self.targetFaction = entry.entity, entry.name, entry.faction
        self.attacking = false
    end
end

--- Clear a target (its X). Clearing the rock being mined stops the laser;
--- clearing the active ship stops the attack on it.
---@param entity Entity
---@param quiet boolean|nil say nothing
function Meridian:releaseTarget(entity, quiet)
    local entry, index = self:findTarget(entity)
    if index then table.remove(self:targetList(), index) end
    if SystemOverview.same(self.target, entity) then
        self.target, self.targetName, self.targetFaction, self.attacking = nil, nil, nil, false
    end
    if self.rockTarget and SystemOverview.same(self.rockTarget.entity, entity) then
        self.rockTarget = nil
    end
    local job = self.miningJob
    if job and job.rock and SystemOverview.same(job.rock.entity, entity) then
        self:stopMining()
    end
    if entry and not quiet then
        self:notify(string.format("Target cleared: %s", entry.name or "target"), { 0.75, 0.8, 0.85 })
    end
end

--- Stop shooting at a target the player chose to attack (it stays a target).
---@param entry table
function Meridian:holdFire(entry)
    entry.attack = false
    if SystemOverview.same(self.target, entry.entity) then self.attacking = false end
    self:notify(string.format("Holding fire on %s.", entry.name or "the target"), { 0.75, 0.8, 0.85 })
end

--- Every target gone (docking, a jump, a new scene).
function Meridian:clearAllTargets()
    self.targets = {}
    self.rockTarget = nil
    self.target, self.targetName, self.targetFaction, self.attacking = nil, nil, nil, false
end

--- Each frame: targets that have gone (destroyed, mined out) leave the list.
function Meridian:pruneTargets()
    local list = self:targetList()
    if #list == 0 then return end
    if self.docked or self.jump then
        self:clearAllTargets()
        return
    end
    -- A smaller ship (a change of hull, a gun taken out) holds fewer
    local max = self:maxTargets()
    for i = #list, 1, -1 do
        if #list <= max then break end
        if not self:isActiveTarget(list[i]) then table.remove(list, i) end
    end
    for i = #list, 1, -1 do
        local t = list[i]
        local gone = not t.entity:isValid()
        local minedOut = not gone and t.kind == "rock" and t.rock and t.rock.rock and t.rock.rock.yield < 1
        if gone or minedOut then
            table.remove(list, i)
            if self.rockTarget and SystemOverview.same(self.rockTarget.entity, t.entity) then
                self.rockTarget = nil
            end
            if minedOut then
                self:notify(string.format("Target cleared: %s, mined out", t.name or "rock"), { 0.75, 0.8, 0.85 })
            end
        end
    end
end

--- Lock the nearest hostile ship (Tab). Pressed again with one locked, the
--- next nearest after it, round to the nearest again: a way through every
--- hostile in the system without the mouse.
function Meridian:targetNearestHostile()
    if not self.playerShip or not self.playerShip:isValid() or not self.npcs then return end
    local rbCmp = self.playerShip:get(PhysicsComponents.RigidBody)
    local here = rbCmp and rbCmp:getRigidBody() and rbCmp:getRigidBody():getPos()
    if not here then return end
    local hostiles = {}
    -- Only what the sensors have identified (a signature is not a target yet)
    for _, npc in ipairs(self:mapNpcs()) do
        if not npc.signature and npc.faction and npc.entity:isValid() and Factions.isHostile(npc.faction, Factions.Player) then
            local body = npc.entity:get(PhysicsComponents.RigidBody)
            local pos = body and body:getRigidBody() and body:getRigidBody():getPos()
            if pos then
                local dx, dy, dz = pos.x - here.x, pos.y - here.y, pos.z - here.z
                hostiles[#hostiles + 1] = { npc = npc, d = dx * dx + dy * dy + dz * dz }
            end
        end
    end
    if #hostiles == 0 then
        self:notify("No hostile ship within sensor range.", { 0.75, 0.8, 0.85 })
        return
    end
    table.sort(hostiles, function(a, b) return a.d < b.d end)
    local pick = 1
    for i, h in ipairs(hostiles) do
        if SystemOverview.same(self.target, h.npc.entity) then
            pick = i % #hostiles + 1
            break
        end
    end
    local npc = hostiles[pick].npc
    self:lockTarget(npc.entity, npc.label, npc.faction)
end

--- Whether attacking a ship of this faction could turn the faction hostile
--- soon: the next kill, and a few hits besides, would take the standing
--- past the hostile line. A kill is the big step (Config.game.reputation
--- .killPenalty against 0.01 a hit), so the question has to be asked before
--- the ship dies, not when the line is already crossed.
---@param faction string|nil
---@return boolean
function Meridian:attackRisksHostility(faction)
    if not faction or Reputation:isHostile(faction) then return false end
    local cfg = Config.game.reputation
    local margin = cfg.killPenalty + (cfg.hostilityWarningHits or 3) * cfg.damagePenalty
    return Reputation:get(faction) - margin < Config.game.dispoHostileThreshold
end

--- Ask before an attack turns a faction hostile. The turrets hold fire on
--- the target until the player answers: Keep attacking accepts that faction
--- turning (it is not asked about again this game), Hold fire stops the
--- attack and keeps the lock.
function Meridian:askHostilityConfirmation()
    local faction, name = self.targetFaction, self.targetName or "the target"
    local factionName = Factions.name(faction)
    -- The stations belong to one faction (Config.game.docking.owner): only
    -- turning that one closes them
    local docking = Config.game.docking and Config.game.docking.owner
    local consequence = faction == docking
        and "their ships will attack you on sight, and the stations will refuse you docking."
        or "their ships will attack you on sight."
    self.confirmation = {
        kind = "hostility",
        faction = faction,
        title = string.format("Turn %s hostile?", factionName),
        lines = {
            string.format("Keep attacking %s, and %s will turn hostile:", name, factionName),
            consequence,
            string.format("Standing now %+.2f; hostile below %+.2f.",
                Reputation:get(faction), Config.game.dispoHostileThreshold),
            "Your guns hold fire on it until you choose.",
        },
        confirm = "Keep attacking",
        cancel = "Hold fire",
        onConfirm = function()
            self.hostilityAccepted[faction] = true
            self:notify(string.format("Attacking %s: %s will turn hostile.", name, factionName),
                { 1.0, 0.45, 0.35 })
        end,
        onCancel = function()
            self.attacking = false
            self:notify(string.format("Holding fire on %s.", name), { 0.75, 0.8, 0.85 })
        end,
    }
end

--- The player answered the confirmation on screen.
---@param confirmed boolean
function Meridian:answerConfirmation(confirmed)
    local confirmation = self.confirmation
    if not confirmation then return end
    self.confirmation = nil
    local run = confirmed and confirmation.onConfirm or confirmation.onCancel
    if run then run() end
end

--- Whether a confirmation is on the screen now (in flight; it waits through
--- a map or the pause menu).
---@return boolean
function Meridian:confirmationShowing()
    return self.confirmation ~= nil and self.playerShip ~= nil
        and not self.docked and (self.mapMode or 0) == 0 and not self.pauseMenuOpen
end

--- Each frame: drop a target that has gone, and tell the turrets about the
--- one that has not. The battery is rebuilt with the ship (an undock, a
--- jump, a change of ship), so this is set every frame rather than once.
function Meridian:updateTargeting()
    self:pruneTargets()
    if self.target and (not self.target:isValid() or self.docked or self.jump) then
        local name = self.targetName
        local destroyed = not self.target:isValid()
        self.target, self.targetName, self.targetFaction, self.attacking = nil, nil, nil, false
        if destroyed and name then
            self:notify(string.format("Target lost: %s", name), { 0.75, 0.8, 0.85 })
        end
    end

    -- Before an attack can turn a faction hostile, hold fire and ask
    local firing = self.attacking and self.target ~= nil
    self.hostilityAccepted = self.hostilityAccepted or {}
    local faction = self.targetFaction
    if firing and faction and not self.hostilityAccepted[faction]
            and self:attackRisksHostility(faction) then
        firing = false
        if not self.confirmation then self:askHostilityConfirmation() end
    end
    -- A question about an attack that is no longer going on is withdrawn
    local asking = self.confirmation
    if asking and asking.kind == "hostility"
            and (not self.attacking or not self.target or asking.faction ~= faction) then
        self.confirmation = nil
    end

    local battery = self.playerBattery
    if battery then
        battery.focusTargetEntity = self.target
        battery.attackEntity = firing and self.target or nil
        -- The guns spread over every ship target they may shoot: hostile
        -- ones, and the others the player chose to attack (once any question
        -- of turning their faction hostile is answered). The active target
        -- comes first, so with more mounts than targets it gets the spare.
        local engaged, extra = {}, battery.attackEntities
        for i = #extra, 1, -1 do extra[i] = nil end
        if self.target and (firing or self:isHostileFaction(self.targetFaction)) then
            engaged[1] = self.target
        end
        for _, t in ipairs(self:targetList()) do
            if t.kind == "ship" and t.entity:isValid() and not SystemOverview.same(t.entity, self.target) then
                if self:isHostileFaction(t.faction) then
                    engaged[#engaged + 1] = t.entity
                elseif t.attack and t.faction and (self.hostilityAccepted[t.faction]
                        or not self:attackRisksHostility(t.faction)) then
                    engaged[#engaged + 1] = t.entity
                    extra[#extra + 1] = t.entity
                end
            end
        end
        local focus = battery.mountFocus
        for k in pairs(focus) do focus[k] = nil end
        if #engaged > 1 then
            for i, mountId in ipairs(battery.mountIds or {}) do
                focus[mountId] = engaged[(i - 1) % #engaged + 1]
            end
        end
    end
end

---@param faction string|nil
---@return boolean
function Meridian:isHostileFaction(faction)
    return faction ~= nil and Factions.isHostile(faction, Factions.Player) == true
end

--- What the HUD says about the target: its name, how far, and how much
--- shield and hull it has left.
---@return string|nil text
---@return table|nil color
function Meridian:targetReadout()
    local target = self.target
    if not target or not target:isValid() or not self.playerShip then return nil end
    local function place(entity)
        local rbCmp = entity:get(PhysicsComponents.RigidBody)
        local body = rbCmp and rbCmp:getRigidBody()
        return body and body:getPos(), body and body:getBoundingRadius() or 0
    end
    local here = place(self.playerShip)
    local there, radius = place(target)
    local parts = { (self.attacking and "ATTACKING  " or "TARGET  ") .. (self.targetName or "") }
    if here and there then
        local dx, dy, dz = there.x - here.x, there.y - here.y, there.z - here.z
        local d = math.max(0, math.sqrt(dx * dx + dy * dy + dz * dz) - radius)
        parts[#parts + 1] = UniverseScaleConfig:formatDistance(d)
    end
    local defense = target:get(ConstructComponents.Defense)
    if defense and defense:getMaxShield() > 0 then
        parts[#parts + 1] = string.format("shield %d%%",
            math.floor(100 * defense:getCurrentShield() / defense:getMaxShield() + 0.5))
    end
    local health = target:get(CoreComponents.Health)
    if health and health:getMaxHealth() > 0 then
        parts[#parts + 1] = string.format("hull %d%%",
            math.floor(100 * health:getCurrentHealth() / health:getMaxHealth() + 0.5))
    end
    return table.concat(parts, "  ·  "),
        self.attacking and { 1.0, 0.45, 0.35 } or { 1.0, 0.85, 0.35 }
end

------------------------------------------------------------------------------
-- The system map, from elsewhere
------------------------------------------------------------------------------

--- Open the 2D system map, its list of things rebuilt. (The M key's first
--- step, and Show on map.)
function Meridian:openSystemMap()
    SystemMap3D:deactivate(self.map3DState)
    self.mapMode = 1
    self.mapState.enabled = true
    self.map3DState.enabled = false
    self.galaxyMapState.enabled = false
    self.mapState._entityListBuilt = false
    self.mapState._dotCache = nil
    SystemMap:collectEntities(self.mapState, self.universe, self.playerShip, self:mapNpcs())
    CursorManager:free()
end

--- Open the system map with something selected: the map follows the
--- selection, so it is centred and its details are up, and the autopilot
--- key there flies to it as usual.
---@param entity Entity
---@param name string|nil
function Meridian:showOnMap(entity, name)
    if not entity or not entity:isValid() or not self.mapState then return end
    self:openSystemMap()
    -- The map's own entry for it when it has one (planets, stations, gates,
    -- ships); an asteroid streamed in around the ship is not in the map's
    -- list, so it gets an entry of its own to follow
    for _, entry in ipairs(self.mapState.entities or {}) do
        if SystemOverview.same(entry.entity, entity) then
            self.mapState.selected = entry
            return
        end
    end
    local rbCmp = entity:get(PhysicsComponents.RigidBody)
    local body = rbCmp and rbCmp:getRigidBody()
    local transform = entity:get(PhysicsComponents.Transform)
    local pos = body and body:getPos() or (transform and transform:getPos())
    if not pos then return end
    self.mapState.selected = {
        entity = entity,
        label = name or "Selected",
        pos = pos,
        scale = body and body:getBoundingRadius() or 0,
        color = { 0.8, 0.7, 0.5 },
        size = 3,
    }
end

--- Fire the active module in a slot (the number keys). A slot with nothing
--- in it, or a passive module, says so rather than doing nothing silently.
---@param slot integer
function Meridian:fireModule(slot)
    if not self.playerShip or not self.playerShip:isValid() then return end
    local loadout = self.playerShip:get(ConstructComponents.Loadout)
    local fitting = loadout and loadout:getModule(slot)
    if not fitting then
        self:notify(string.format("Slot %d is empty.", slot), { 0.7, 0.7, 0.7 })
        return
    end
    if not fitting:isActive() then
        self:notify(string.format("%s works on its own.", fitting.displayName), { 0.7, 0.7, 0.7 })
        return
    end
    local fired, reason = AbilitySystem:trigger(self.playerShip, fitting.ability.key, self)
    if not fired and reason then
        self:notify(reason, { 1.0, 0.7, 0.3 })
    end
end

--- What the fit changes beyond the ship's own components: the hold's
--- capacity, which lives with the player, not the hull.
function Meridian:applyFitToShip()
    if not self.playerShip or not self.playerShip:isValid() then return end
    local loadout = self.playerShip:get(ConstructComponents.Loadout)
    if not loadout then return end
    local added = loadout:getStat("cargoMass", 0)
    PlayerCargo:setCapacity(Config.game.cargo.holdCapacity + added)
    -- How far out the order books can be read is a fitted thing too: a
    -- datalink in a module slot buys a wider view of the market
    MarketIntel:setRange(math.floor(loadout:getStat("marketReach",
        Config.game.market.remoteJumps)))
end

--- What the fit says about a stat, or the default when nothing is fitted.
---@param stat string
---@param fallback number
---@return number
function Meridian:fitStat(stat, fallback)
    local loadout = self.playerShip and self.playerShip:isValid()
        and self.playerShip:get(ConstructComponents.Loadout)
    if not loadout then return fallback end
    return loadout:getStat(stat, fallback)
end

--- Whether the player knows what a rock holds. A rock is just a rock until
--- a Survey Scanner reads it, or until the laser has cut a unit out of it
--- and the hold says what came up.
---@param info table|nil the rock, from `mineableRock`
---@return boolean
function Meridian:knowsRock(info)
    if not info or not info.rock then return false end
    return (self.surveyedRocks or {})[info.rock] == true
end

--- Note that a rock's contents are known (a survey, or a unit mined out).
---@param info table|nil
function Meridian:markSurveyed(info)
    if not info or not info.rock then return end
    self.surveyedRocks = self.surveyedRocks or {}
    self.surveyedRocks[info.rock] = true
end

--- The module the player has fitted for an ability, or nil.
---@param abilityKey string
---@return FittingDefinition|nil fitting, integer|nil slot the key it is on
function Meridian:fittedAbility(abilityKey)
    local loadout = self.playerShip and self.playerShip:isValid()
        and self.playerShip:get(ConstructComponents.Loadout)
    if not loadout then return nil end
    return loadout:findAbility(abilityKey)
end

--- The player's rented lines at this system's stations, after the stations'
--- own lines have claimed the crew (ProductionSystem:update).
---@param dt number
function Meridian:updatePlayerFactories(dt)
    local places = self.npcs and self.npcs.places
    for _, dock in ipairs(places and places.docks or {}) do
        if dock.key and dock.entity:isValid() then
            for _, event in ipairs(PlayerFactories:update(dock.entity, dock.key, dt)) do
                self:notify(event.text, { 1.0, 0.7, 0.3 })
            end
            PlayerFactories:mark(dock.key, self.simTime or 0)
        end
    end
end

--- Open the docked station's screen (the market). The cursor is freed: the
--- screen is clicked, not flown.
function Meridian:openStationScreen()
    if not self.docked then return end
    self:closeMap()
    CursorManager:free()
    UIPageGameplay:setView("Station")
end

--- Whether the station screen is the view that should be up.
---@return boolean
function Meridian:stationScreenOpen()
    return self.docked ~= nil and not self.pauseMenuOpen
end

--- Undock (Legacy Undock): the ship (a new one of the same kind, at rest)
--- comes out above the station, and the chase camera takes over again.
function Meridian:undockPlayer()
    local dock = self.docked
    if not dock then return end
    local p = dock.position
    local position = Position(p.x, p.y + dock.radius * 1.5 + 0.05, p.z + dock.radius * 0.5)
    self.flow:to(Phase.InSystem, "undocked")
    self.docked = nil
    UIPageGameplay:setView("In_Game")
    self:respawnPlayerShip(position, Vec3f(0, 0, -1))
    self.player:setShip(self.playerShip)
    self.player:setOrbitTarget(nil)
    self.player:setMode(Enums.CameraMode.Chase)
    self.npcs:setPlayer(self.playerShip)
    self:updatePlayerVisibility()
    self.mapState._entityListBuilt = false
end

--- Switch the cloak on or off (Legacy Elements/Components/Cloak): while on,
--- weapons can't lock on to the ship, NPCs notice it only close by, and its
--- turrets hold fire.
---@param active boolean
function Meridian:setCloak(active)
    if active and (self.docked or self.cloak.charge < Config.game.cloak.minCharge) then return end
    self.cloak.active = active
    local targetable = self.playerShip and self.playerShip:get(ConstructComponents.Targetable)
    if targetable then targetable:setEnabled(not active) end
    if self.playerBattery then self.playerBattery:setAIActive(not active) end
    self:updatePlayerVisibility()
end

--- The cloak's charge drains while it is on and refills while it is off.
---@param dt number
function Meridian:updateCloak(dt)
    local cloak, cfg = self.cloak, Config.game.cloak
    if not cloak then return end
    if cloak.active then
        cloak.charge = cloak.charge - dt
        if cloak.charge <= 0 then
            cloak.charge = 0
            self:setCloak(false)
            self:notify("Cloak drained.", { 0.7, 0.7, 1.0 })
        end
    else
        cloak.charge = math.min(cfg.maxCharge, cloak.charge + cfg.rechargeRate * dt)
    end
end

--- The NPC ships for the system maps ({entity, label, color} each).
---@return table[]
function Meridian:mapNpcs()
    local entries = self.npcs and self.npcs:mapEntries() or {}
    local here = self:shipPosition()
    if not here then return entries end
    local cfg = Config.game.sensors
    local scan = self:fitStat("scanRange", 1)
    local reach = self:fitStat("signatureRange", 1)
    local accuracy = math.max(0.1, self:fitStat("signatureAccuracy", 1))
    local bucket = math.floor((self.simTime or 0) / cfg.refresh)
    local out = {}
    for _, npc in ipairs(entries) do
        local record = npc.record
        local rbCmp = npc.entity:get(PhysicsComponents.RigidBody)
        local body = rbCmp and rbCmp:getRigidBody()
        local p = body and body:getPos()
        local d = p and math.sqrt((p.x - here.x) ^ 2 + (p.y - here.y) ^ 2 + (p.z - here.z) ^ 2) or 0
        local loud = record and self.npcs:loudness(record) or 0.5
        local contract = BountyBoard:contractOn(record)
        local identifyAt = cfg.range * scan * (0.6 + 0.8 * loud)
        local detectAt = cfg.detectRange * scan * reach * (0.25 + loud)
        local reveal = Config.game.debug and Config.game.debug.revealShips
        if reveal or npc.faction == Factions.Player or d <= identifyAt then
            if contract then
                -- Identified: named for the contract, in gold
                npc = {
                    entity = npc.entity, faction = npc.faction, role = npc.role, record = record,
                    sizeClass = npc.sizeClass, color = { 1.0, 0.82, 0.3 },
                    label = string.format("BOUNTY: %s '%s'", npc.label or "Pirate", contract.callsign),
                    bounty = true,
                }
            end
            out[#out + 1] = npc
        elseif contract or d <= detectAt then
            -- A signature: a rough place (the same for `refresh` seconds, then
            -- drawn afresh), a strength by how loud it is, nothing else. A
            -- contracted ship is tracked wherever it is.
            local noise = math.min(d * cfg.noiseShare * (1.5 - loud), cfg.maxNoise) / accuracy
            -- Entity ids are 64-bit integers (FFI cdata): reduced and made a
            -- plain number before any maths
            local idNum = tonumber(npc.entity.id % 1000003) or 0
            local function jitter(channel)
                local v = math.sin(idNum * 12.9898 + bucket * 78.233 + channel * 37.719) * 43758.5453
                return (v - math.floor(v)) * 2 - 1
            end
            local strength = "Moderate"
            for _, step in ipairs(cfg.strength) do
                if loud < step[1] then strength = step[2] break end
            end
            out[#out + 1] = {
                entity = npc.entity, signature = true, sizeClass = npc.sizeClass, loudness = loud,
                label = contract and string.format("Bounty '%s' (%s signature)", contract.callsign, strength:lower())
                    or (strength .. " signature"),
                color = contract and { 1.0, 0.82, 0.3 } or { 0.85, 0.75, 0.45 },
                offset = { x = jitter(1) * noise, y = jitter(2) * noise * 0.3, z = jitter(3) * noise },
                bounty = contract ~= nil,
            }
        end
    end
    for _, s in ipairs(SalvageSites:mapEntries(self)) do
        out[#out + 1] = s
    end
    for _, z in ipairs(ResourceZones:mapEntries(self)) do
        out[#out + 1] = z
    end
    return out
end
--- every bounty target), as a small diamond where the sensors put it when it
--- is on screen, and as an arrow at the screen's edge pointing the way to it
--- when it is not, with the distance. Bounty targets in gold.
---@param w number
---@param h number
---@param font string
function Meridian:drawSignatureMarkers(w, h, font)
    local contacts = self.sensorContacts
    local here = self:shipPosition()
    if not contacts or #contacts == 0 or not here then return end
    local camEntity = CameraManager:getActiveCameraEntity()
    local camTransform = camEntity and camEntity:get(PhysicsComponents.Transform)
    if not camTransform then return end
    local cam = camTransform:getPos()
    local rot = CameraManager:getViewRot()
    local fwd, rt, up = rot:getForward(), rot:getRight(), rot:getUp()
    local tanHalf = math.tan(math.rad(CameraManager:getFov()) / 2)
    local aspect = w / h

    -- Nearest first, bounty targets always
    local list = {}
    for _, c in ipairs(contacts) do
        local rbCmp = c.entity:isValid() and c.entity:get(PhysicsComponents.RigidBody)
        local body = rbCmp and rbCmp:getRigidBody()
        if body then
            local p = body:getPos()
            local x, y, z = p.x + c.offset.x, p.y + c.offset.y, p.z + c.offset.z
            local d = math.sqrt((x - here.x) ^ 2 + (y - here.y) ^ 2 + (z - here.z) ^ 2)
            list[#list + 1] = { c = c, x = x, y = y, z = z, d = d }
        end
    end
    table.sort(list, function(a, b)
        local ap, bp = a.c.bounty or a.c.hostile, b.c.bounty or b.c.hostile
        if ap ~= bp then return ap == true end
        return a.d < b.d
    end)

    local margin = 46
    local cx, cy = w / 2, h / 2
    for i, m in ipairs(list) do
        if i > Config.game.sensors.markers and not (m.c.bounty or m.c.hostile) then break end
        local color = (m.c.hostile and { r = 1.0, g = 0.25, b = 0.2, a = 1.0 })
            or (m.c.bounty and { r = 1.0, g = 0.82, b = 0.3, a = 0.95 })
            or (m.c.salvage and { r = 0.25, g = 0.92, b = 0.86, a = 0.92 })
            or (m.c.resourceZone and { r = (m.c.color and m.c.color[1]) or 0.72, g = (m.c.color and m.c.color[2]) or 0.50, b = (m.c.color and m.c.color[3]) or 1.0, a = 0.92 })
            or { r = 0.9, g = 0.78, b = 0.45, a = 0.8 }
        local rx, ry, rz = m.x - cam.x, m.y - cam.y, m.z - cam.z
        local depth = rx * fwd.x + ry * fwd.y + rz * fwd.z
        local sx = (rx * rt.x + ry * rt.y + rz * rt.z)
        local sy = (rx * up.x + ry * up.y + rz * up.z)
        local px, py
        local onScreen = false
        if depth > 0 then
            px = cx + sx / (depth * tanHalf * aspect) * cx
            py = cy - sy / (depth * tanHalf) * cy
            onScreen = px > margin and px < w - margin and py > margin and py < h - margin
        end
        local dist = UniverseScaleConfig:formatDistance(m.d)
        if onScreen then
            -- Only draw on-screen marker/text for unidentified sensor signatures;
            -- identified ships already have a single clean WorldLabelRenderSystem label.
            if m.c.signature then
                DrawEx.Ring(px, py, 9, color, m.c.bounty)
                DrawEx.Point(px, py, 3, color)
                DrawEx.TextAlpha(font, m.c.label .. "  " .. dist, 11, px - 140, py + 10, 280, 14,
                    color.r, color.g, color.b, color.a, 0.5, 0.5)
            end
        else
            -- Off screen (or behind): an arrow at the edge, pointing the way
            local dx, dy = sx, -sy
            if depth <= 0 then dx, dy = -dx, -dy end
            local len = math.sqrt(dx * dx + dy * dy)
            if len < 1e-6 then dx, dy, len = 0, 1, 1 end
            dx, dy = dx / len, dy / len
            -- The edge of the screen, less the margin, along that direction
            local tx = dx ~= 0 and (cx - margin) / math.abs(dx) or math.huge
            local ty = dy ~= 0 and (cy - margin) / math.abs(dy) or math.huge
            local t = math.min(tx, ty)
            local ex, ey = cx + dx * t, cy + dy * t
            local nx, ny = -dy, dx
            DrawEx.Tri(ex + dx * 12, ey + dy * 12, ex + nx * 7, ey + ny * 7, ex - nx * 7, ey - ny * 7, color)
            DrawEx.TextAlpha(font, dist, 10, ex - dx * 26 - 60, ey - dy * 22 - 7, 120, 14,
                color.r, color.g, color.b, color.a, 0.5, 0.5)
        end
    end
end

--- The radial guides: round the reticle, a chevron for each thing being
--- hunted -- the locked targets (the selected one larger and brighter), the
--- bounty contracts (in their difficulty's colour), a revenge hunter --
--- pointing the way to turn to it, with its name and distance beside. A
--- faint ring carries them while there is any. A guide fades as its target
--- comes near the crosshair (you are on it).
---@param w number
---@param h number
---@param font string
function Meridian:drawRadialGuides(w, h, font)
    local here = self:shipPosition()
    if not here then return end
    -- What to point at: { entity, label, color, size }
    local items, seen = {}, {}
    local function add(entity, label, color, size)
        if not entity or not entity:isValid() then return end
        local key = tostring(entity.id)
        if seen[key] then return end
        seen[key] = true
        items[#items + 1] = { entity = entity, label = label, color = color, size = size }
    end
    if self.target and self.target:isValid() then
        add(self.target, self.targetName or "Target", { r = 0.45, g = 0.95, b = 1.0, a = 1.0 }, 1.35)
    end
    for _, c in ipairs(BountyBoard.contracts) do
        local r = c.record
        if r and not r.dead and not r.removed then
            local tc = BountyBoard.tierColor(c.tier)
            add(r.entity, string.format("%s '%s'", c.tierName or "Bounty", c.callsign),
                { r = tc[1], g = tc[2], b = tc[3], a = 1.0 }, 1.15)
        end
    end
    -- Station contracts: the trader under escort, the station to deliver to
    local docksByKey
    for _, k in ipairs(ContractBoard.contracts) do
        local kc = ContractBoard.kindColor(k.kind)
        local color = { r = kc[1], g = kc[2], b = kc[3], a = 1.0 }
        local r = k.record
        if r and not r.dead and not r.removed and not (r.pilot and r.pilot.docked) then
            add(r.entity, k.markName and ("Mark: " .. k.markName) or string.format("Convoy '%s'", k.convoy or "?"), color, 1.1)
        elseif k.kind ~= "escort" then
            local key, _, system = ContractBoard.handInAt(k)
            if system == self.currentSystemId then
                if not docksByKey then
                    docksByKey = {}
                    for _, d in ipairs(self.npcs and self.npcs.places and self.npcs.places.docks or {}) do
                        if d.key then docksByKey[d.key] = d end
                    end
                end
                local d = docksByKey[key]
                if d then
                    add(d.entity, string.format("%s: %s", ContractBoard.KIND_NAMES[k.kind], d.label or "?"), color, 0.95)
                end
            end
        end
    end
    for _, entry in ipairs(self.targets or {}) do
        add(entry.entity, entry.name or "Target", { r = 1.0, g = 0.35, b = 0.3, a = 0.9 }, 1.0)
    end
    if #items == 0 then return end

    local camEntity = CameraManager:getActiveCameraEntity()
    local camTransform = camEntity and camEntity:get(PhysicsComponents.Transform)
    if not camTransform then return end
    local cam = camTransform:getPos()
    local rot = CameraManager:getViewRot()
    local fwd, rt, up = rot:getForward(), rot:getRight(), rot:getUp()
    local tanHalf = math.tan(math.rad(CameraManager:getFov()) / 2)
    local aspect = w / h
    local cx, cy = w / 2, h / 2
    local R = h * 0.15

    DrawEx.Ring(cx, cy, R, { r = 0.7, g = 0.85, b = 1.0, a = 0.10 }, false)
    for _, it in ipairs(items) do
        local rbCmp = it.entity:get(PhysicsComponents.RigidBody)
        local body = rbCmp and rbCmp:getRigidBody()
        if body then
            local p = body:getPos()
            local rx, ry, rz = p.x - cam.x, p.y - cam.y, p.z - cam.z
            local depth = rx * fwd.x + ry * fwd.y + rz * fwd.z
            local sx = rx * rt.x + ry * rt.y + rz * rt.z
            local sy = rx * up.x + ry * up.y + rz * up.z
            local dx, dy, onAxis
            if depth > 0 then
                -- Where it is on screen, from the centre
                dx = sx / (depth * tanHalf * aspect) * cx
                dy = -sy / (depth * tanHalf) * cy
                onAxis = math.sqrt(dx * dx + dy * dy)
            else
                -- Behind: the way round
                dx, dy = sx, -sy
                onAxis = math.huge
            end
            local len = math.sqrt(dx * dx + dy * dy)
            if len < 1e-6 then dx, dy, len = 0, -1, 1 end
            dx, dy = dx / len, dy / len
            -- On it (near the crosshair): the guide fades away
            local fade = math.min(1, math.max(0, (onAxis - R * 0.5) / (R * 0.6)))
            if fade > 0.02 then
                local c = it.color
                local col = { r = c.r, g = c.g, b = c.b, a = c.a * fade }
                local s = 9 * it.size
                local ex, ey = cx + dx * R, cy + dy * R
                local nx, ny = -dy, dx
                -- A chevron pointing out, a short tick inside it
                DrawEx.Tri(ex + dx * s * 1.6, ey + dy * s * 1.6, ex + nx * s, ey + ny * s, ex - nx * s, ey - ny * s, col)
                DrawEx.Line(cx + dx * (R - 10), cy + dy * (R - 10), ex, ey, { r = c.r, g = c.g, b = c.b, a = 0.5 * fade }, false)
                local d = math.sqrt((p.x - here.x) ^ 2 + (p.y - here.y) ^ 2 + (p.z - here.z) ^ 2)
                local text = string.format("%s  %s", it.label, UniverseScaleConfig:formatDistance(d))
                -- Beside the chevron, on its outer side
                local tx, ty = ex + dx * (s * 1.6 + 16), ey + dy * (s * 1.6 + 12)
                DrawEx.TextAlpha(font, text, 11, tx - 130, ty - 7, 260, 14, c.r, c.g, c.b, 0.9 * fade, 0.5, 0.5)
            end
        end
    end
end

--- Testing (debug.traceNpcLoss): anything other than NpcSystem that
--- destroys an NPC ship's entity is logged with its call stack.
function Meridian:traceNpcLoss()
    if not (Config.game.debug and Config.game.debug.traceNpcLoss) or self.npcLossHooked then return end
    self.npcLossHooked = true
    local Reg = require("Core.ECS.Registry")
    local original = Reg.destroyEntity
    local game = self
    Reg.destroyEntity = function(registry, entity, mode)
        local npcs = game.npcs
        if npcs and entity and entity.id then
            for _, record in ipairs(npcs.records or {}) do
                if record.entity and record.entity.id == entity.id and not record.removing then
                    Log.Warn("NPC ship destroyed from outside NpcSystem: %s (%s)\n%s",
                        tostring(record.label), tostring(record.role), debug.traceback("", 2))
                    break
                end
            end
        end
        return original(registry, entity, mode)
    end
end

--- Where a ship was last seen, in words, for the bounty board.
---@param record table
---@return string
function Meridian:lastSeenArea(record)
    local p = record.body and record.body:getPos()
    if not p then return "somewhere in the system" end
    return self:areaOf(p, record.lurkSpot)
end

--- A place in the system, in words: nearest which station or gate (and in
--- an asteroid field, if `lurk`).
---@param p table {x, y, z}
---@param lurk any|nil
---@return string
function Meridian:areaOf(p, lurk)
    local best, bestD = nil, math.huge
    local places = self.npcs and self.npcs.places or {}
    for _, dock in ipairs(places.docks or {}) do
        local q = dock.position
        local d = (p.x - q.x) ^ 2 + (p.y - q.y) ^ 2 + (p.z - q.z) ^ 2
        if d < bestD then best, bestD = dock.label, d end
    end
    for _, gate in ipairs(places.gates or {}) do
        local q = gate.position
        local d = (p.x - q.x) ^ 2 + (p.y - q.y) ^ 2 + (p.z - q.z) ^ 2
        if d < bestD then best, bestD = "the gate to " .. (gate.destination and gate.destination.name or "?"), d end
    end
    if lurk then
        return "in an asteroid field" .. (best and (", nearest " .. best) or "")
    end
    return best and ("near " .. best) or "somewhere in the system"
end

--- Build a bounty target: a pirate of its tier (tougher and bigger up the
--- list, Config.game.bounties.tiers) where the offer says it lurks, named
--- for it, with its escorts, ready to run when badly hurt.
---@param offer table { tier, callsign, spot }
---@return table|nil record
function Meridian:spawnBountyTarget(offer)
    if not self.npcs or not offer.spot then return nil end
    local t = BountyBoard.tier(offer.tier)
    local base = Config.game.npc.roles[t.role]
    if not base then return nil end
    self.bountyRng = self.bountyRng or RNG.Create((self.seed or 1) + 131)
    local big = (t.scale or 1) >= 1.3
    local record = self.npcs:spawn(t.role, offer.spot, self.bountyRng:get64(), {
        maxHealth = (base.maxHealth or 300) * (t.health or 1),
        maxShield = (base.maxShield or 0) * (t.shield or 1),
        shieldRegen = (base.shieldRegen or 0) * (t.shield or 1),
        scale = (base.scale or 0.025) * (t.scale or 1),
        sizeClass = big and "large" or base.sizeClass,
    })
    if not record then return nil end
    record.label = string.format("%s '%s'", t.name, offer.callsign)
    record.labelEntry.label = record.label
    record.bountyTier = offer.tier
    if (t.flee or 0) > 0 then record.fleeAt = t.flee end
    for _ = 1, t.escorts or 0 do
        local guard = self.npcs:spawn("pirate", self.npcs:near(offer.spot, 0.6), self.bountyRng:get64())
        if guard then self.npcs:assignGuard(guard, record) end
    end
    return record
end

--- A bounty target ran for a gate: say so, so the player can cut it off.
function Meridian:onBountyFleeing(record, gate)
    local contract = BountyBoard:contractOn(record)
    if not contract then return end
    self:notify(string.format("'%s' is running for the gate to %s!", contract.callsign,
        gate.destination and gate.destination.name or "?"), { 1.0, 0.7, 0.3 })
end

--- An escort contract's trader, launched from the station that posted it,
--- bound for its destination (Actions.Convoy, paced by updateEscorts).
---@param offer table the contract
---@param dock table the station's dock place
---@return table|nil record
function Meridian:spawnConvoy(offer, dock)
    if not self.npcs or not self.npcs.places then return nil end
    local places, t = self.npcs.places, offer.escortTo
    local to
    if t.kind == "station" then
        for _, d in ipairs(places.docks or {}) do
            if d.key == t.key then to = { position = self.npcs:dockingPoint(d), dock = d } end
        end
    else
        for _, g in ipairs(places.gates or {}) do
            if g.destination and g.destination.id == t.gateTo then to = { position = g.position, gate = g } end
        end
    end
    if not to then return nil end
    local ec = Config.game.contracts.escort
    local base = Config.game.npc.roles.trader
    self.convoyRng = self.convoyRng or RNG.Create((self.seed or 1) + 173)
    local start = self.npcs:dockingPoint(dock)
    local record = self.npcs:spawn("trader", start, self.convoyRng:get64(), {
        maxHealth = base.maxHealth * ec.traderHealth,
        maxShield = (base.maxShield or 0) * ec.traderHealth,
    })
    if not record then return nil end
    record.label = string.format("Convoy '%s'", offer.convoy)
    record.labelEntry.label = record.label
    -- The route split into stretches, an ambush at the end of some of them
    local marks = {}
    for i = 1, offer.ambushes do
        marks[i] = 0.2 + 0.6 * (i - 0.5 + (self.convoyRng:getUniform() - 0.5) * 0.6) / offer.ambushes
    end
    table.sort(marks)
    local dx, dy, dz = to.position.x - start.x, to.position.y - start.y, to.position.z - start.z
    record.convoy = {
        contract = offer, total = math.sqrt(dx * dx + dy * dy + dz * dz), marks = marks, nextMark = 1,
        hold = true, speed = base.maxSpeed, ambushers = {},
    }
    record.pilot:clearActions(record)
    record.pilot:pushAction(Actions.Convoy(to))
    return record
end

--- Each step: the escorted traders' pace (the escort's speed while close,
--- waiting while not), the ambushes on their way, and how they end.
---@param dt number
function Meridian:updateEscorts(dt)
    local ec = Config.game.contracts.escort
    for _, k in ipairs(ContractBoard.contracts) do
        local record = k.record
        local c = record and record.convoy
        if c and not k.over then
            local ended
            if record.dead or record.removed and not c.arrived then
                ended = "lost"
            elseif c.arrived then
                ended = "arrived"
            end
            if ended == "lost" then
                k.over = true
                ContractBoard:finish(k, false)
                Reputation:modify(Factions.Trader or "trader", -Config.game.contracts.standing)
                self:notify(string.format("'%s' was destroyed. The escort contract failed.", k.convoy), { 1.0, 0.4, 0.3 })
            elseif ended == "arrived" then
                k.over = true
                PlayerWallet:add(k.reward, "Escort contract")
                ContractBoard:finish(k, true)
                self:notify(string.format("'%s' arrived safely: +%s.", k.convoy, PlayerWallet.format(k.reward)),
                    { 0.45, 0.95, 0.6 })
            else
                -- Pace: as fast as the escort, while it is close
                local ship = self.playerShip
                local rb = ship and ship:get(PhysicsComponents.RigidBody)
                local body = rb and rb:getRigidBody()
                local speed = body and body:getSpeed() or 0
                local d = math.huge
                if body and not self.docked and not self.playerDead then
                    local p, q = body:getPos(), record.body:getPos()
                    d = math.sqrt((p.x - q.x) ^ 2 + (p.y - q.y) ^ 2 + (p.z - q.z) ^ 2)
                end
                c.escortDist = d
                local leash = math.max(ec.leash, speed * ec.leashSeconds)
                -- Ambushers still about hold it up
                local alive = 0
                for _, a in ipairs(c.ambushers) do
                    if not a.dead and not a.removed then alive = alive + 1 end
                end
                if c.ambushed and alive == 0 then
                    c.ambushed = false
                    self:notify(string.format("The ambush on '%s' is beaten off.", k.convoy), { 0.45, 0.95, 0.6 })
                end
                c.hold = d > leash or alive > 0
                c.speed = math.max(Config.game.npc.roles.trader.maxSpeed, speed)
                if not c.hold and not c.departedSaid then
                    c.departedSaid = true
                    self:notify(string.format("'%s' is under way — stay close to escort it.", k.convoy),
                        { 0.45, 0.95, 0.6 })
                end
                if not c.hold and c.waitingSaid then c.waitingSaid = nil end
                if c.hold and alive == 0 and d < math.huge and not c.waitingSaid and d > leash * 3 then
                    c.waitingSaid = true
                    self:notify(string.format("'%s' is waiting for its escort.", k.convoy), { 0.75, 0.85, 1.0 })
                end
                -- Its next ambush, at its mark along the way
                local mark = c.marks[c.nextMark]
                if mark and c.remaining and c.total > 0 and 1 - c.remaining / c.total >= mark then
                    c.nextMark = c.nextMark + 1
                    c.ambushed = true
                    local q = record.body:getPos()
                    local n = self.convoyRng:getInt(ec.pirates[1], ec.pirates[2])
                    for _ = 1, n do
                        local pirate = self.npcs:spawn("pirate", self.npcs:near(q, 3.0), self.convoyRng:get64())
                        if pirate then
                            pirate.pilot:clearActions(pirate)
                            pirate.pilot:pushAction(Actions.Attack(record.entity))
                            c.ambushers[#c.ambushers + 1] = pirate
                        end
                    end
                    self:notify(string.format("Pirates ambush '%s'!", k.convoy), { 1.0, 0.45, 0.3 })
                end
            end
        end
    end
end

--- The pirates come for a notorious player (Config.game.bounties.revenge):
--- every few minutes in a dangerous enough system, a hunter -- a nemesis
--- if there is one -- and its escorts arrive close by and attack. Its kill
--- earns a voucher like a contract's.
---@param dt number
function Meridian:updateRevenge(dt)
    local cfg = Config.game.bounties.revenge
    if not cfg or BountyBoard.notoriety < cfg.notoriety then return end
    if self.docked or self.playerDead or not self.npcs or not self.npcs.places or not self:isTravelGame() then return end
    local _, hostility = self:currentHostility()
    if (hostility or 0) < cfg.minHostility then return end
    self.bountyRng = self.bountyRng or RNG.Create((self.seed or 1) + 131)
    if not self.revengeTimer then
        self.revengeTimer = self.bountyRng:getUniformRange(cfg.interval.min, cfg.interval.max)
    end
    self.revengeTimer = self.revengeTimer - dt
    if self.revengeTimer > 0 then return end
    self.revengeTimer = self.bountyRng:getUniformRange(cfg.interval.min, cfg.interval.max)
    -- One hunt at a time
    for _, c in ipairs(BountyBoard.contracts) do
        if c.revenge and not c.record.dead and not c.record.removed then return end
    end
    local here = self:shipPosition()
    if not here then return end
    local nemesis = BountyBoard:topNemesis()
    local tierCount = #Config.game.bounties.tiers
    local tier = nemesis and nemesis.tier
        or math.min(tierCount, 2 + math.floor((BountyBoard.notoriety - cfg.notoriety) / 10))
    local callsign = nemesis and nemesis.callsign or BountyBoard:newCallsign()
    local dir = self.bountyRng:getDir3()
    local spot = { x = here.x + dir.x * cfg.distance, y = here.y + dir.y * cfg.distance * 0.3,
                   z = here.z + dir.z * cfg.distance }
    local record = self:spawnBountyTarget({ tier = tier, callsign = callsign, spot = spot })
    if not record then return end
    BountyBoard:track(record, tier, callsign, nemesis)
    -- Straight at the player, and its escorts with it
    local Actions = require("Modules.NPC.Actions")
    record.pilot:clearActions(record)
    record.pilot:pushAction(Actions.Attack(self.playerShip))
    local t = BountyBoard.tier(tier)
    self:notify(nemesis
        and string.format("Your nemesis '%s' (%s) has come for revenge!", callsign, t.name)
        or string.format("The pirates have sent '%s' (%s) after you!", callsign, t.name),
        { 1.0, 0.4, 0.3 })
end

--- Each step: the law. Heat cools; with enough stars here, security
--- hunters come for the player every few minutes (Config.game.wanted).
---@param dt number
function Meridian:updateWanted(dt)
    Wanted.systemId = self.currentSystemId
    Wanted:update(dt)
    local cfg = Config.game.wanted
    local stars = Wanted:stars()
    if stars < cfg.huntersAt or self.docked or self.playerDead or not self.npcs or not self:isTravelGame() then
        self.hunterTimer = nil
        return
    end
    self.lawRng = self.lawRng or RNG.Create((self.seed or 1) + 191)
    -- The first wave soon after the stars are earned, the next ones later
    self.hunterTimer = (self.hunterTimer or cfg.hunterInterval[1] * 0.25) - dt
    if self.hunterTimer > 0 then return end
    self.hunterTimer = self.lawRng:getUniformRange(cfg.hunterInterval[1], cfg.hunterInterval[2])
    local here = self:shipPosition()
    if not here then return end
    local dir = self.lawRng:getDir3()
    local spot = { x = here.x + dir.x * 4.5, y = here.y + dir.y * 1.2, z = here.z + dir.z * 4.5 }
    local count = stars - cfg.huntersAt + 2
    local base = Config.game.npc.roles.security
    for _ = 1, count do
        local hunter = self.npcs:spawn("security", self.npcs:near(spot, 1.0), self.lawRng:get64(), {
            maxHealth = (base.maxHealth or 500) * (1 + 0.25 * (stars - cfg.huntersAt)),
            label = "Security Hunter",
        })
        if hunter then
            hunter.pilot:clearActions(hunter)
            hunter.pilot:pushAction(Actions.Attack(self.playerShip))
        end
    end
    self:notify(string.format("Security hunters (%d) have found you!", count), { 1.0, 0.35, 0.3 })
end

--- Each step: security ships close to the player scan the hold
--- (Config.game.smuggling): a few seconds in range, then hot goods and
--- contraband are confiscated, and it is a crime. Not while cloaked, docked
--- or already wanted (security shoots then).
---@param dt number
function Meridian:updateScans(dt)
    local cfg = Config.game.smuggling
    if self.docked or self.playerDead or not self.npcs or (self.cloak and self.cloak.active)
        or Wanted:stars() >= 1 or not self:isTravelGame() then
        self.scan = nil
        return
    end
    local here = self:shipPosition()
    if not here then return end
    local now = self.simTime or 0
    -- The nearest security ship in range that may scan
    local scanner, best = nil, cfg.scanRange
    for _, record in ipairs(self.npcs.records) do
        if record.faction == Factions.Security and not record.dead and not record.removed
            and not (record.pilot and record.pilot.docked)
            and (not record.scannedAt or now - record.scannedAt >= cfg.scanCooldown) then
            local q = record.body:getPos()
            local d = math.sqrt((here.x - q.x) ^ 2 + (here.y - q.y) ^ 2 + (here.z - q.z) ^ 2)
            if d <= best then scanner, best = record, d end
        end
    end
    if not scanner then
        if self.scan then self.scan = nil end
        return
    end
    if not self.scan or self.scan.record ~= scanner then
        self.scan = { record = scanner, t = 0 }
        self:notify(string.format("%s is scanning your hold...", scanner.label), { 0.75, 0.85, 1.0 })
    end
    self.scan.t = self.scan.t + dt
    if self.scan.t < cfg.scanTime then return end
    scanner.scannedAt = now
    self.scan = nil
    local hold = PlayerCargo:get()
    local found = StolenGoods:findIn(hold, now)
    if #found == 0 then
        self:notify("Scan clean.", { 0.6, 0.9, 1.0 })
        return
    end
    local taken, contraband = {}, false
    for _, f in ipairs(found) do
        local units = hold:remove(f.itemId, f.units)
        if f.contraband then contraband = true else StolenGoods:consume(f.itemId, units) end
        taken[#taken + 1] = { id = f.itemId, units = units }
    end
    Wanted:crime(contraband and "contraband" or "stolen")
    self:notify(string.format("Security found %s in your hold: confiscated, and you are wanted.",
        LootSystem.describe(taken)), { 1.0, 0.4, 0.3 })
end

--- A dangerous system's pirate hideout (Config.game.hideouts): one of its
--- stations, picked from the system's seed, so it is the same one every
--- visit. It passes for an ordinary station until revealed.
---@param docks table[] this system's stations' docks
function Meridian:markHideout(docks)
    local cfg = Config.game.hideouts
    local system = self.galaxy and self.galaxy.systems[self.currentSystemId]
    local _, hostility = self:currentHostility()
    if not system or (hostility or 0) < cfg.minHostility or #docks < 2 then return end
    local seed = tonumber(tostring(system.seed or self.currentSystemId):match("%d+")) or 1
    local roll = (((seed % 2147483646) + 1) * 48271 % 2147483647) / 2147483647
    if roll >= cfg.chance then return end
    local dock = docks[#docks]
    dock.faction = Factions.Pirate
    dock.hideout = true
    -- No lawful imports: its goods come with the pirate merchants
    if dock.entity then dock.entity.isHideout = true end
    self.revealedHideouts = self.revealedHideouts or {}
    if self.revealedHideouts[dock.key] then self:revealHideout(dock, true) end
end

--- A hideout found out: named for what it is, from now on.
---@param dock table
---@param quiet boolean|nil
function Meridian:revealHideout(dock, quiet)
    self.revealedHideouts = self.revealedHideouts or {}
    self.revealedHideouts[dock.key] = true
    local system = self.galaxy and self.galaxy.systems[self.currentSystemId]
    dock.label = StationNames.forHideout(system, dock.key)
    dock.revealed = true
    for _, entry in ipairs(self.labeledEntities or {}) do
        if entry.entity == dock.entity then
            entry.label = dock.label
            entry.color = { 1.0, 0.35, 0.3 }
        end
    end
    if not quiet then
        self:notify("That station is a pirate hideout. They fence stolen goods, sell contraband and hire.",
            { 1.0, 0.55, 0.35 })
    end
end

--- Each step: a hidden hideout gives itself away to a player who comes
--- close, or whom the pirates have come to trust.
function Meridian:updateHideouts()
    local places = self.npcs and self.npcs.places
    local here = self:shipPosition()
    for _, dock in ipairs(places and places.docks or {}) do
        if dock.hideout and not dock.revealed then
            local near = here and dock.position and here:distance(dock.position) <= Config.game.hideouts.revealRange
            if near or not Reputation:isHostile(Factions.Pirate) then self:revealHideout(dock) end
        end
    end
end

--- A hideout job's mark (ContractBoard raid / hit): a trader going about its
--- business, or a security captain on patrol, with escorts.
---@param offer table
---@return table|nil record
function Meridian:spawnMark(offer)
    local places = self.npcs and self.npcs.places
    if not places then return nil end
    self.lawRng = self.lawRng or RNG.Create((self.seed or 1) + 191)
    local spot
    if offer.kind == "raid" then
        local lawful = {}
        for _, d in ipairs(places.docks or {}) do
            if not d.hideout and not d.outpost then lawful[#lawful + 1] = d end
        end
        if #lawful == 0 then return nil end
        spot = self.npcs:dockingPoint(lawful[self.lawRng:getInt(1, #lawful)])
    else
        local gates = places.gates or {}
        if #gates == 0 then return nil end
        local g = gates[self.lawRng:getInt(1, #gates)]
        spot = self.npcs:near(g.position, (g.radius or 1) * 3 + 2)
    end
    local role = offer.kind == "raid" and "trader" or "security"
    local base = Config.game.npc.roles[role]
    local record = self.npcs:spawn(role, spot, self.lawRng:get64(), offer.kind == "hit" and {
        maxHealth = (base.maxHealth or 500) * 1.5, maxShield = (base.maxShield or 0) * 1.5,
    } or nil)
    if not record then return nil end
    record.label = offer.kind == "raid" and string.format("Trader '%s'", offer.markName) or offer.markName
    record.labelEntry.label = record.label
    record.markContract = offer
    for _ = 1, offer.escorts or 0 do
        local guard = self.npcs:spawn(offer.kind == "raid" and "mercenary" or "security",
            self.npcs:near(spot, 0.6), self.lawRng:get64())
        if guard then self.npcs:assignGuard(guard, record) end
    end
    return record
end

--- Each step: the hideout jobs' marks -- destroyed (paid) or gone through a
--- gate (failed).
function Meridian:updateMarks()
    for _, k in ipairs(ContractBoard.contracts) do
        local r = k.record
        if ContractBoard.isMark(k.kind) and r and not k.over then
            if r.dead then
                k.over = true
                PlayerWallet:add(k.reward, "Hideout job")
                ContractBoard:finish(k, true)
                self:notify(string.format("%s done: '%s' is destroyed. +%s from the pirates.",
                    ContractBoard.KIND_NAMES[k.kind], k.markName or "?", PlayerWallet.format(k.reward)), { 1.0, 0.6, 0.4 })
            elseif r.removed then
                k.over = true
                ContractBoard:finish(k, false)
                self:notify(string.format("'%s' got away: the %s is off.", k.markName or "?",
                    ContractBoard.KIND_NAMES[k.kind]:lower()), { 1.0, 0.45, 0.35 })
            end
        end
    end
end

--- How tough a ship is: its hull and shields at full.
---@param entity Entity
---@return number
function Meridian:shipToughness(entity)
    if not entity or not entity:isValid() then return 0 end
    local health = entity:get(CoreComponents.Health)
    local defense = entity:get(ConstructComponents.Defense)
    return (health and health:getMaxHealth() or 0) + (defense and defense:getMaxShield() or 0)
end

--- What a hailed ship makes of the player: the player's ship (tougher with
--- each gun) against it and its escorts (armed ones count for more).
---@param record table the NPC
---@return number threat 1 = an even match
function Meridian:threatTo(record)
    local cfg = Config.game.piracy
    local guns = #self:weaponMounts()
    local mine = self:shipToughness(self.playerShip) * (1 + cfg.gunWeight * guns)
    local theirs = self:shipToughness(record.entity) * (record.battery and cfg.armedWeight or 1)
    for _, guard in ipairs(record.guards or {}) do
        if not guard.dead and not guard.removed then
            theirs = theirs + self:shipToughness(guard.entity) * (guard.battery and cfg.armedWeight or 1)
        end
    end
    if guns == 0 then mine = mine * 0.1 end
    return mine / math.max(1, theirs)
end

--- H: hail the targeted cargo ship and demand its cargo (Config.game.piracy).
--- It gives in (dumps part of its hold: stolen goods), runs for a gate, or
--- fights (its escorts first), by how outmatched it is. A demand of a lawful
--- ship is a crime, whatever it answers.
function Meridian:hailTarget()
    local cfg = Config.game.piracy
    if not self:isTravelGame() or self.docked or self.playerDead or not self.npcs then return end
    local record = self.target and self.target:isValid() and self.npcs:recordOf(self.target)
    if not record or record.dead or record.removed or (record.pilot and record.pilot.docked) then
        self:notify("Hail: target a cargo ship first.", { 0.8, 0.8, 0.8 })
        return
    end
    if not cfg.roles[record.role] or record.convoy then
        self:notify(record.label .. " has no cargo for you.", { 0.8, 0.8, 0.8 })
        return
    end
    if record.hailed then
        self:notify(record.label .. " won't answer you again.", { 0.8, 0.8, 0.8 })
        return
    end
    local here = self:shipPosition()
    local there = record.body:getPos()
    local d = here and math.sqrt((here.x - there.x) ^ 2 + (here.y - there.y) ^ 2 + (here.z - there.z) ^ 2) or math.huge
    if d > cfg.hailRange then
        self:notify(string.format("Too far to hail %s: close to %.0f.", record.label, cfg.hailRange), { 0.8, 0.8, 0.8 })
        return
    end
    record.hailed = true
    self.lawRng = self.lawRng or RNG.Create((self.seed or 1) + 191)
    local threat = self:threatTo(record)
    local comply = threat >= cfg.complyAt
    if not comply and threat >= cfg.fightBelow then
        comply = self.lawRng:getUniform() < (threat - cfg.fightBelow) / (cfg.complyAt - cfg.fightBelow)
    end
    -- The crime: reported whatever it answers (a pirate's merchant only
    -- minds for its own faction)
    if Wanted.isLawful(record.faction) then
        Wanted:crime("demand")
        Reputation:modify(record.faction, -0.05)
    else
        Reputation:modify(record.faction, -0.05)
    end
    if comply then
        local leave = {}
        for _, name in ipairs(cfg.leave) do
            local def = Items:getByName(name)
            if def then leave[def.id] = true end
        end
        local byId = {}
        for _ = 1, cfg.rolls do
            local ok, rolled = pcall(LootData.roll, record.role, self.lawRng)
            for _, e in ipairs(ok and rolled or {}) do
                if not leave[e.id] then byId[e.id] = (byId[e.id] or 0) + e.units end
            end
        end
        local contents = {}
        for id, units in pairs(byId) do
            units = math.max(1, math.floor(units * cfg.share))
            contents[#contents + 1] = { id = id, units = units }
        end
        table.sort(contents, function(a, b) return a.id < b.id end)
        if #contents == 0 then
            self:notify(string.format("%s: \"We're running empty! Take it up with the station.\"", record.label),
                { 0.9, 0.85, 0.6 })
            return
        end
        LootSystem:attach(self.world, self)
        local hot = Wanted.isLawful(record.faction)
        LootSystem:drop({ x = there.x, y = there.y - 0.3, z = there.z }, contents, hot)
        self:notify(string.format("%s gives in and dumps its cargo: %s%s.", record.label,
            LootSystem.describe(contents), hot and " (stolen: hot)" or ""), { 1.0, 0.75, 0.35 })
        return
    end
    -- It won't: its escorts (or its own guns) answer, else it runs
    local fighters = {}
    for _, guard in ipairs(record.guards or {}) do
        if not guard.dead and not guard.removed and guard.battery then fighters[#fighters + 1] = guard end
    end
    if record.battery then fighters[#fighters + 1] = record end
    if #fighters > 0 then
        for _, f in ipairs(fighters) do
            f.grudge = true
            if f.battery.hostileTeams then f.battery.hostileTeams[Factions.Player] = true end
            f.pilot:clearActions(f)
            f.pilot:pushAction(Actions.Attack(self.playerShip))
        end
        self:notify(string.format("%s refuses -- its escorts open fire!", record.label), { 1.0, 0.4, 0.3 })
    else
        local gates = self.npcs.places and self.npcs.places.gates or {}
        local best, bestD = nil, math.huge
        for _, gate in ipairs(gates) do
            local q = gate.position
            local gd = (there.x - q.x) ^ 2 + (there.y - q.y) ^ 2 + (there.z - q.z) ^ 2
            if gd < bestD then best, bestD = gate, gd end
        end
        if best then
            record.pilot:clearActions(record)
            record.pilot:pushAction(Actions.LeaveSystem(best))
        end
        self:notify(string.format("%s refuses and runs%s!", record.label,
            best and (" for the gate to " .. best.destination.name) or ""), { 1.0, 0.6, 0.35 })
    end
end

--- How far the ship's sensors identify a ship (Config.game.sensors; a
--- better sensor fit reaches further).
---@return number game units
function Meridian:sensorRange()
    return Config.game.sensors.range * self:fitStat("scanRange", 1)
end

--- The player's ship's position, or nil.
---@return Position|nil
function Meridian:shipPosition()
    local rbCmp = self.playerShip and self.playerShip:isValid() and self.playerShip:get(PhysicsComponents.RigidBody)
    local body = rbCmp and rbCmp:getRigidBody()
    return body and body:getPos() or nil
end

--- A few times a second: ships beyond sensor range lose their labels in
--- space (they are only signatures on the maps and the overview).
---@param dt number
function Meridian:updateSensors(dt)
    self.sensorTimer = (self.sensorTimer or 0) - dt
    if self.sensorTimer > 0 or not self.npcs then return end
    self.sensorTimer = 0.25
    -- What the sensors make of every ship: identified ones keep their label
    -- in space; signatures lose it (and a lock on one is dropped)
    local identified = {}
    local contacts = {}
    for _, entry in ipairs(self:mapNpcs()) do
        if entry.signature then
            contacts[#contacts + 1] = entry
        else
            identified[entry.entity.id] = true
        end
    end
    -- Testing (debug.revealShips): every hostile is marked like a contact,
    -- in red, wherever it is
    local reveal = Config.game.debug and Config.game.debug.revealShips
    if reveal then
        for _, entry in ipairs(self:mapNpcs()) do
            if not entry.signature and self:isHostileFaction(entry.faction) then
                contacts[#contacts + 1] = {
                    entity = entry.entity, label = entry.label or "Hostile", hostile = true,
                    offset = { x = 0, y = 0, z = 0 },
                }
            end
        end
    end
    self.sensorContacts = contacts
    for _, npc in ipairs(self.npcs:mapEntries()) do
        local entry = npc.record and npc.record.labelEntry
        if entry then
            local hidden = not identified[npc.entity.id]
            if hidden and not entry.hidden then
                if self.target and self:isTarget(npc.entity) then self:clearTarget() end
            end
            entry.hidden = hidden
            -- Contract priority: overwrite standard faction label for bounty/contract ships
            local bc = BountyBoard:contractOn(npc.record)
            if bc then
                local tc = BountyBoard.tierColor(bc.tier)
                npc.record.label = string.format("Bounty: '%s'", bc.callsign)
                entry.label = npc.record.label
                entry.color = { tc[1], tc[2], tc[3] }
            elseif npc.record.convoy and npc.record.convoy.contract then
                npc.record.label = string.format("Escort: '%s'", npc.record.convoy.contract.convoy or "Convoy")
                entry.label = npc.record.label
                entry.color = { 0.45, 0.95, 0.60 }
            end
        end
    end
    local void, escaped, followed = BountyBoard:voidGone(self)
    for _, k in ipairs(followed) do
        self:notify(string.format("'%s' fled to %s: follow it through the gate (contract +%d s).", k.callsign,
            k.systemName or "?", Config.game.bounties.chaseBonus or 0), { 1.0, 0.8, 0.35 })
    end
    for _, gone in ipairs(void) do
        self:notify(string.format("Bounty contract void: '%s' is gone.", gone), { 0.75, 0.75, 0.75 })
    end
    for _, n in ipairs(escaped) do
        self:notify(string.format("'%s' got away. It will remember you: a %s nemesis now.", n.callsign,
            BountyBoard.tier(n.tier).name), { 1.0, 0.55, 0.3 })
    end
end

--- The key a generated station's player-side things are filed under (its
--- hangar, leases and waiting orders): the system and the station's place in
--- it, which is stable because a system's stations are built from the
--- system's own seed, in the same order every time.
---@param index integer
---@param systemId integer|nil default the current system
---@return string
function Meridian:stationKey(index, systemId)
    return string.format("%d:%d", systemId or self.currentSystemId or 1, index)
end

--- The NPC ships the current system's hostility calls for.
function Meridian:populateSystem()
    self.npcs:clear()
    if not self:isTravelGame() then return end
    local places = { stations = {}, gates = self.jumpGates or {}, pointsOfInterest = {} }
    for _, station in ipairs(self.stations or {}) do
        local rbCmp = station:get(PhysicsComponents.RigidBody)
        if rbCmp and rbCmp:getRigidBody() then
            table.insert(places.stations, rbCmp:getRigidBody():getPos())
        end
    end
    for _, list in ipairs({ self.planets or {}, self.beltEntities or {} }) do
        for _, entity in ipairs(list) do
            local transform = entity:get(PhysicsComponents.Transform)
            if transform then table.insert(places.pointsOfInterest, transform:getPos()) end
        end
    end
    -- Stations are docks (Legacy Dockable), owned by Config.game.docking.owner
    local system = self.galaxy and self.galaxy.systems[self.currentSystemId]
    local usedStationNames = {}
    places.docks = {}
    for index, station in ipairs(self.stations or {}) do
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
                faction = Config.game.docking.owner,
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
                self:notify(event.text, { 0.6, 0.9, 1.0 })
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

    local system = self.galaxy and self.galaxy.systems[self.currentSystemId]
    local level, hostilityIdx = self:currentHostility()
    require("Shared.Helpers.AsteroidOre").setHostility(hostilityIdx)
    if level then
        self.npcs:populate(level, system and system.seed or self.seed)
    end
    -- The player's own ships in this system, back at their posts
    self:spawnPlayerForces()
    -- Salvage sites & resource zones in this system
    SalvageSites:enterSystem(self)
    ResourceZones:enterSystem(self)
    -- Bounty targets in this system: built where they were
    BountyBoard:enterSystem(self)
    ContractBoard:enterSystem(self)
end

--- A new game or a regenerated one starts in a new galaxy, in its first
--- system, with no course.
function Meridian:resetGalaxy()
    self.galaxy = nil
    self.currentSystemId = 1
    self.course = nil
    self.jump = nil
    Reputation:reset()
    BountyBoard:reset()
    ContractBoard:reset()
    SalvageSites:reset()
    ResourceZones:reset()
    Wanted:reset()
    StolenGoods:reset()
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
    GalaxyEconomy:reset()
    MarketEvents:reset()
    Attrition:reset()
    PriceHistory:reset()
    self:connectMarket()
    -- A new galaxy's rocks are all unread
    self.surveyedRocks = {}
    -- The ship a new game starts in: empty slots but for what it comes with
    AbilitySystem:reset()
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
    self.messages = {}
    self.messageLog = {}
    self.docked = nil
    self.cloak = { charge = Config.game.cloak.maxCharge, active = false }
    if self.galaxyMapState then GalaxyMap:reset(self.galaxyMapState) end
end

--- Run the scenario's setup (after the scene and the player controller exist).
function Meridian:setupScenario()
    self.scenarioData = {}
    -- The speed effects, as Settings has them (a scenario may try others)
    require('Modules.Rendering.Systems.SpeedFeelSystem'):enable(self)
    if self.scenario.setup then
        self.scenario.setup(self)
    end
    -- The scenario's text, which the HUD shows under its zone line
    local overlayLines = self.scenario.overlayLines
    UIViewInGame:setOverlayLines(overlayLines and function() return overlayLines(self) end or nil)
end

--- Orbits, gravity wells and the maps' entity lists, after the scene changed.
function Meridian:collectSceneSystems()
    self.orbiters, self.followers = OrbitalSystem:collectOrbiters(self.universe)
    GravityWellSystem:collectZones(self.universe)
    self.mapState._entityListBuilt = false
    self.mapState._dotCache = nil
    SystemMap:collectEntities(self.mapState, self.universe, self.playerShip, self:mapNpcs())
    SystemMap3D:collectEntities(self.map3DState, self.universe, self.playerShip, self:mapNpcs())
end

--- Generate the universe through UniverseManager + SolarSystemVisualizer.
---@param ruleset Ruleset
---@param seed integer the star system's seed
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
--- (Back to Main Menu, Regenerate), and labelled if it has a label.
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
---@param handle table
---@param label string|nil
function Meridian:addSceneConstruct(handle, label)
    table.insert(self.sceneConstructs, handle)
    if label then
        table.insert(self.labeledEntities, { entity = handle.root, label = label })
    end
end

local function forgetLabel(labels, entity)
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
---@param handle table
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
---@param distances table|nil zoom range, see `orbitDistances`
function Meridian:setOrbitFocus(entity, distances)
    self.player:setOrbitTarget(entity, distances)
    -- From the lit side: a little off the sun's direction, from slightly above
    local sun = CameraManager:getStarDir()
    self.player:setOrbitAngles(math.atan2(sun.x, sun.z) + 0.5, 0.25)
    self.player:setMode(Enums.CameraMode.Orbit)
end

--- A zoom range for orbiting something of this radius.
---@param radius number
---@return table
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
    -- The overview's list and anything it set going belong to this system
    SystemOverview:invalidate()
    -- What the ship was doing goes with the scene: the laser's rock and its
    -- beam, a jump drive's charge
    if self.miningJob then self:stopMining() end
    MiningBeam:stop()
    self.driveJump = nil
    self.gateSpool = nil
    self.lookingAt, self.arrivalAction = nil, nil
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
    -- An escort under way here ends with the system
    for _, m in ipairs(ContractBoard:leaveSystem(self)) do self:notify(m.text, m.color) end
    if self.npcs then
        self.npcs:clear()
    end
    self.forceRecords = {}
    -- The board's offers are the system's; the contracts go on (their
    -- targets remembered above)
    BountyBoard:resetSystem()
    for _, n in pairs(BountyBoard.nemeses) do n.posted = nil end
    -- Canisters float in this system's space, and go with it
    LootSystem:clear()
    SalvageSites:clear(self)
    ResourceZones:clear(self)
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

    for index, station in ipairs(self.stations or {}) do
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
    -- shipped in off screen
    Attrition:reset()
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
    self.surveyedRocks = {}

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
        entry.label = CelestialNames:of(entry.entity, entry.label)
    end
    SystemOverview:invalidate()
end

--- Walk the generated universe and collect planets/labels/star/belts.
---@param entity Entity
function Meridian:collectEntities(entity)
    local name = tostring(entity)
    -- The label in space: the celestial's name (its type name otherwise)
    local label = require("Modules.CelestialObjects.Managers.CelestialNames"):of(entity, name)

    local bodies = self.travelBodies or {}
    self.travelBodies = bodies
    if name:find("PlanetEntity") then
        table.insert(self.planets, entity)
        table.insert(self.labeledEntities, { entity = entity, label = label })
        table.insert(bodies, { entity = entity, kind = "planet" })
    elseif name:find("MoonEntity") then
        table.insert(self.labeledEntities, { entity = entity, label = label })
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
            local a = asteroids[i]
            local dx = (ox + a.px) - planetPos.x
            local dy = (oy + a.py) - planetPos.y
            local dz = (oz + a.pz) - planetPos.z
            local d = dx * dx + dy * dy + dz * dz
            if d < bestDistSq then bestDistSq = d; bestIdx = i end
        end

        local a = asteroids[bestIdx]
        if a then
            -- Just off the rock's surface, on the side away from the planet
            local ax, ay, az = ox + a.px, oy + a.py, oz + a.pz
            local clearDist = a.scale * 2.0
            local px, py, pz = planetPos.x, planetPos.y, planetPos.z
            local nx, ny, nz = ax - px, ay - py, az - pz
            local len = math.sqrt(nx * nx + ny * ny + nz * nz)
            if len > 1e-9 then nx, ny, nz = nx / len, ny / len, nz / len end
            return Position(ax + nx * clearDist, ay + ny * clearDist, az + nz * clearDist)
        end

        -- No rocks: just outside the planet, on its side away from the star
        local radius = planet:get(PhysicsComponents.Transform):getScale()
        local sx, sy, sz = 0, 0, 0
        if self.starEntity then
            local p = self.starEntity:get(PhysicsComponents.Transform):getPos()
            sx, sy, sz = p.x, p.y, p.z
        end
        local nx, ny, nz = planetPos.x - sx, planetPos.y - sy, planetPos.z - sz
        local len = math.sqrt(nx * nx + ny * ny + nz * nz)
        if len > 1e-9 then nx, ny, nz = nx / len, ny / len, nz / len else nx, ny, nz = 1, 0, 0 end
        local d = radius * cfg.shipSpawnOffset
        return Position(planetPos.x + nx * d, planetPos.y + ny * d, planetPos.z + nz * d)
    end

    -- No planets: well clear of the star (it sits at the origin otherwise)
    if self.starEntity then
        local t = self.starEntity:get(PhysicsComponents.Transform)
        local p = t:getPos()
        return Position(p.x + t:getScale() * cfg.starSpawnOffset, p.y, p.z)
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
---@param seed integer
function Meridian:createPlayerShip(position, shipType, hullIdx, seed)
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

    local rbCmp = self.playerShip:get(PhysicsComponents.RigidBody)
    local rb = rbCmp:getRigidBody()
    rb:setMass(hullCfg.mass[hullIdx])
    rb:setDrag(flightCfg.linearDrag, flightCfg.angularDrag)
    rb:setFriction(0)
    rb:setSleepThreshold(0, 0)

    if self:isTravelGame() then
        -- NPCs see it, pirates shoot at it, and its death ends the game
        self.playerShip:add(ConstructComponents.Targetable(Factions.Player, Enums.Target.SizeClass.Medium))
        if self.npcs then self.npcs:setPlayer(self.playerShip) end
    end
    if gunship then
        -- Turn like the fighter: torque scaled by the size difference
        local turnScale = Config.game.playerGunship.turnScale
        if turnScale == "auto" then
            local ratio = rb:getBoundingRadius() / hullCfg.radius[hullIdx]
            turnScale = math.max(1, math.min(400, ratio * ratio))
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
            self:notify(string.format("%d fitting(s) would not fit this hull; they are in %s.",
                returned - lost, spare == PlayerCargo:get() and "the hold" or "the hangar"),
                { 1.0, 0.7, 0.3 })
        end
        if lost > 0 then
            self:notify(string.format("No room for %d unfitted part(s) -- they are gone.", lost),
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
            }))
        end
    end

    Log.Info("Player ship spawned at (%.1f, %.1f, %.1f)", position.x, position.y, position.z)
end

--- The construction a weapon battery should be built from: the same ship,
--- with only the mounts that have a gun in them.
---
--- A turret has to name a weapon it can resolve, so an empty mount cannot
--- simply be left blank -- it is left out of the battery instead, and its
--- turret neither tracks nor fires. Nothing fitted at all means no battery:
--- the ship is unarmed until something goes in a mount.
---@param construction table the ArmedShipBuilder construction
---@return table|nil
function Meridian:armedConstruction(construction)
    if not construction then return nil end
    local loadout = self.playerShip and self.playerShip:get(ConstructComponents.Loadout)
    if not loadout then return construction end
    local turrets, turretsById, mountIds = {}, {}, {}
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
        Log.Info("The player's ship has nothing in its mounts: flying unarmed")
        return nil
    end
    if #turrets == #(construction.turrets or {}) then return construction end
    local armed = {}
    for key, value in pairs(construction) do armed[key] = value end
    armed.turrets = turrets
    armed.turretsById = turretsById
    armed.mountIds = mountIds
    return armed
end

--- The player's gunship (an ArmedShipBuilder construction), or nil if it
--- could not be built (logged; the caller builds the plain ship instead).
---@param position Position
---@param seed integer
---@return table|nil construction
function Meridian:buildPlayerGunship(position, seed)
    local cfg = Config.game.playerGunship
    -- The hull being flown decides the mounts, the capacitor, the stats and
    -- the size; the fit decides everything else (PlayerFleet, HullDefs)
    local hull = PlayerFleet.hullOf(PlayerFleet:active())
    local stats = hull and PlayerFleet:stats() or cfg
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
        Log.Error("Player gunship could not be built, flying the plain ship: %s", tostring(result))
        return nil
    end
    result.shipBody:setCollidable(true)
    return result
end

--- Swap the player's ship for a new one in the same place (a scenario's
--- showcase of hulls, say).
---@param shipType integer Enums.ShipType
---@param hullIdx integer index into Config.game.shipHulls
---@param seed integer
function Meridian:replacePlayerShip(shipType, hullIdx, seed)
    local oldBody = self.playerShip:get(PhysicsComponents.RigidBody):getRigidBody()
    local position = oldBody:getPos()
    -- The orbit camera goes back to following the ship (the new one)
    if self.player:getOrbitTarget() == self.playerShip then
        self.player:setOrbitTarget(nil)
    end
    self.constructManager:destroy(self.playerShipHandle)
    self:createPlayerShip(Position(position.x, position.y, position.z), shipType, hullIdx, seed)
    self.player:setShip(self.playerShip)
end

--- Spawn stations near planets.
function Meridian:spawnStations()
    self.stations = {}
    local cfg = self.cfg

    local system = self.galaxy and self.galaxy.systems[self.currentSystemId]
    local usedNames = {}
    local numStations = math.min(cfg.maxStations, #self.planets)
    for i = 1, numStations do
        local planet = self.planets[i]
        local transform = planet:get(PhysicsComponents.Transform)
        local planetPos = transform:getPos()
        local planetScale = transform:getScale()

        local orbitDist = planetScale * cfg.stationOrbitMult
        local angle = (i - 1) * math.pi * 0.7
        local stationPos = Position(
            planetPos.x + math.cos(angle) * orbitDist,
            planetPos.y,
            planetPos.z + math.sin(angle) * orbitDist
        )

        local station = StationGenerator:createStation(self.rng:get31(), {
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
        station:add(EconomyComponents.Workforce(Config.game.production.stationCrew))
        station:add(EconomyComponents.OrderBook())
        station.isTradeHub = (i == 1)
        local oreIds = self:systemOreIds()
        ProductionSystem:assign(station, self.rng, i == 1, oreIds)
        StationTradeSystem:stock(station, self.rng, oreIds)

        table.insert(self.stations, station)
        local stationLabel = StationNames.forStation(system, i, {
            station = station,
            fallbackSeed = self.seed,
            used = usedNames,
        })
        table.insert(self.labeledEntities, { entity = station, label = stationLabel })
    end
    self:spawnPlayerStations()
end

--- The player's outposts in this system (PlayerStations), built from their
--- records where they were deployed. They are kept apart from
--- `self.stations`, whose keys are their places in the generated list.
function Meridian:spawnPlayerStations()
    self.playerStationEntities = self.playerStationEntities or {}
    for _, record in ipairs(PlayerStations:inSystem(self.currentSystemId or 1)) do
        self:buildPlayerStation(record)
    end
end

--- Build one outpost's entity: a station of its own seed, a book for its
--- market and a store (empty: an outpost's goods are the owner's, in its
--- hangar). No crew and no production of its own: its lines are the owner's.
---@param record PlayerStation
---@return Entity station
function Meridian:buildPlayerStation(record)
    local p = record.position
    local station = StationGenerator:createStation(1000003 * record.id + 17, {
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
    local entry = { entity = station, record = record }
    table.insert(self.playerStationEntities, entry)
    local r, g, b = Factions.color(Factions.Player)
    table.insert(self.labeledEntities, { entity = station, label = record.name, color = { r, g, b } })
    self:buildOutpostDefense(entry)
    return station
end

------------------------------------------------------------------------------
-- An outpost's defences: an armed platform beside it. The station is safe;
-- its guns can fall, and are repaired or rebuilt at the station.
------------------------------------------------------------------------------

local DEFENSE_SIZE_CLASS = {
    small = Enums.Target.SizeClass.Small,
    medium = Enums.Target.SizeClass.Medium,
    large = Enums.Target.SizeClass.Large,
}

--- Build an outpost's defence platform, unless it was shot down (then it
--- waits for a rebuild). Its hull and shields are the record's, as saved.
---@param entry table { entity, record }
function Meridian:buildOutpostDefense(entry)
    local record = entry.record
    record.defense = record.defense or {}
    if record.defense.destroyed or not self.weaponCombat or not self.constructManager then return end
    local cfg = Config.game.outposts.defense
    local rbCmp = entry.entity:get(PhysicsComponents.RigidBody)
    local body = rbCmp and rbCmp:getRigidBody()
    if not body then return end
    local p, radius = body:getPos(), body:getBoundingRadius()
    local position = Position(p.x + radius * cfg.offset, p.y, p.z)
    local ok, construction = pcall(function()
        return ArmedShipBuilder:build(GunshipRecipe.build(1000003 * record.id + 29, Factions.Player, cfg), {
            constructManager = self.constructManager,
            shipConfig = { position = position, scale = cfg.scale, isKinematic = true },
        })
    end)
    if not ok then
        Log.Error("Outpost %s: its defences could not be built: %s", record.name, tostring(construction))
        return
    end
    construction.shipBody:setCollidable(true)
    local ship = construction.ship
    ship:add(ConstructComponents.Targetable(Factions.Player,
        DEFENSE_SIZE_CLASS[cfg.sizeClass] or Enums.Target.SizeClass.Large))
    local battery = self.weaponCombat:addBattery(WeaponBattery(construction, {
        name = record.name .. " defences",
        aiActive = true,
        team = Factions.Player,
        hostileTeams = Factions.hostileTeams(Factions.Player),
    }))
    -- As saved: a battered platform comes back battered
    local health = ship:get(CoreComponentsAll.Health)
    local defense = ship:get(ConstructComponents.Defense)
    if health and record.defense.hull then
        health:setCurrentHealth(math.max(1, math.min(record.defense.hull, health:getMaxHealth())))
    end
    if defense and record.defense.shield then
        defense:setCurrentShield(math.min(record.defense.shield, defense:getMaxShield()))
    end
    local r, g, b = Factions.color(Factions.Player)
    local label = { entity = ship, label = record.name .. " Defences", color = { r, g, b } }
    table.insert(self.labeledEntities, label)
    entry.defense = { handle = construction.shipHandle, entity = ship, battery = battery, label = label }
end

--- Take an outpost's platform out of the scene (a jump, or a wreck cleared).
---@param entry table
function Meridian:removeOutpostDefense(entry)
    local d = entry.defense
    if not d then return end
    entry.defense = nil
    for i = #(self.labeledEntities or {}), 1, -1 do
        if self.labeledEntities[i] == d.label then table.remove(self.labeledEntities, i) end
    end
    if d.battery then d.battery:setAIActive(false) end
    if self.player and self.player:getOrbitTarget() == d.entity then self.player:setOrbitTarget(nil) end
    if self.constructManager and d.handle then self.constructManager:destroy(d.handle) end
end

--- Each frame: the platforms' shields recharge, their state is kept on the
--- records (what a save writes), and one shot down goes after its wreck.
---@param dt number
function Meridian:updateOutpostDefenses(dt)
    for _, entry in ipairs(self.playerStationEntities or {}) do
        local d = entry.defense
        if d then
            if d.wreck then
                d.wreck = d.wreck - dt
                if d.wreck <= 0 then self:removeOutpostDefense(entry) end
            elseif d.entity:isValid() then
                local health = d.entity:get(CoreComponentsAll.Health)
                local defense = d.entity:get(ConstructComponents.Defense)
                if defense then defense:update(dt) end
                local state = entry.record.defense
                state.hull = health and health:getCurrentHealth() or state.hull
                state.shield = defense and defense:getCurrentShield() or state.shield
                if health and health:isDestroyed() then
                    state.destroyed, state.hull, state.shield = true, 0, 0
                    if d.battery then d.battery:setAIActive(false) end
                    d.wreck = Config.game.npc.wreckTime
                    self:notify(string.format("%s: its defences have been destroyed. Rebuild them there.",
                        entry.record.name), { 1.0, 0.4, 0.3 })
                end
            end
        end
    end
end

------------------------------------------------------------------------------
-- The player's forces (PlayerForces): drones and mercenaries, flown as NPC
-- gunships of the player's side while the player is in their system
------------------------------------------------------------------------------

--- Where an outpost is, for its units.
---@param key string
---@return table|nil position, number radius
function Meridian:outpostPlace(key)
    local entry = self:outpostEntry(key)
    local rbCmp = entry and entry.entity:get(PhysicsComponents.RigidBody)
    local body = rbCmp and rbCmp:getRigidBody()
    if not body then return nil, 0 end
    return body:getPos(), body:getBoundingRadius()
end

--- The round a unit flies: four points about its outpost (guard), or every
--- outpost of the player's in the system (patrol).
---@param unit PlayerUnit
---@return table[] positions
function Meridian:unitNodes(unit)
    local nodes = {}
    local function around(key, reach)
        local p, radius = self:outpostPlace(key)
        if not p then return end
        local r = math.max(reach, radius * 2)
        -- Each unit starts its round at a different quarter, so they spread out
        for i = 0, 3 do
            local a = (i + unit.id) * math.pi / 2
            nodes[#nodes + 1] = { x = p.x + math.cos(a) * r, y = p.y, z = p.z + math.sin(a) * r }
        end
    end
    if unit.order == PlayerForces.Order.Patrol then
        for _, entry in ipairs(self.playerStationEntities or {}) do
            local p, radius = self:outpostPlace(PlayerStations.keyOf(entry.record.id))
            if p then
                local a = unit.id * 1.7
                local r = radius * 2.5
                nodes[#nodes + 1] = { x = p.x + math.cos(a) * r, y = p.y, z = p.z + math.sin(a) * r }
            end
        end
        if #nodes > 1 then return nodes end
        nodes = {}
    end
    around(unit.homeKey, Config.game.forces.guardRadius)
    return nodes
end

--- Fly one unit: an NPC gunship of its role near its outpost, with its
--- order as its job and its hull and shields as last seen.
---@param unit PlayerUnit
---@return table|nil record
function Meridian:spawnUnit(unit)
    if not self.npcs or not self:isTravelGame() then return nil end
    local home, radius = self:outpostPlace(unit.homeKey)
    if not home then
        Log.Warn("Forces: %s has no outpost to come back to (%s)", unit.name, tostring(unit.homeKey))
        return nil
    end
    local forces = Config.game.forces
    local role = unit.kind == PlayerForces.Kind.Drone and forces.drone.role or forces.mercenary.role
    local a = unit.id * 2.39996
    local r = radius * 2.2
    local spot = { x = home.x + math.cos(a) * r, y = home.y + radius * 0.5, z = home.z + math.sin(a) * r }
    local record = self.npcs:spawn(role, spot, 7919 * unit.id + 101)
    if not record then return nil end
    record.unit = unit
    record.label = unit.name
    record.assignment = { nodes = function() return self:unitNodes(unit) end }
    local health = record.entity:get(CoreComponentsAll.Health)
    local defense = record.entity:get(ConstructComponents.Defense)
    if health and unit.hull then health:setCurrentHealth(math.max(1, math.min(unit.hull, health:getMaxHealth()))) end
    if defense and unit.shield then defense:setCurrentShield(math.min(unit.shield, defense:getMaxShield())) end
    self.forceRecords = self.forceRecords or {}
    self.forceRecords[unit.id] = record
    return record
end

--- The player's units in this system, after it was built.
function Meridian:spawnPlayerForces()
    self.forceRecords = {}
    for _, unit in ipairs(PlayerForces:inSystem(self.currentSystemId or 1)) do
        self:spawnUnit(unit)
    end
end

--- Each frame: wages, the units' state onto their records, and the ones
--- that were destroyed off the books.
---@param dt number
function Meridian:updatePlayerForces(dt)
    self.wageTimer = (self.wageTimer or 0) - dt
    if self.wageTimer <= 0 then
        self.wageTimer = Config.game.forces.wageInterval
        local events, left = PlayerForces:payWages(self.simTime or 0)
        for _, event in ipairs(events) do self:notify(event.text, { 1.0, 0.6, 0.3 }) end
        for _, id in ipairs(left) do
            local record = self.forceRecords and self.forceRecords[id]
            if record and not record.removed then self.npcs:remove(record, "wages unpaid") end
            if self.forceRecords then self.forceRecords[id] = nil end
        end
    end
    for id, record in pairs(self.forceRecords or {}) do
        local unit = PlayerForces:get(id)
        if not unit or record.removed then
            self.forceRecords[id] = nil
        elseif record.dead then
            PlayerForces:remove(id)
            self.forceRecords[id] = nil
            self:notify(string.format("%s was destroyed.", unit.name), { 1.0, 0.4, 0.3 })
        elseif record.entity:isValid() then
            local health = record.entity:get(CoreComponentsAll.Health)
            local defense = record.entity:get(ConstructComponents.Defense)
            unit.hull = health and health:getCurrentHealth() or unit.hull
            unit.shield = defense and defense:getCurrentShield() or unit.shield
        end
    end
end

--- A ship died: it leaves a canister of what its role's loot table rolls
--- (res/data/loot.toml). The player's own ships leave nothing.
---@param record table NpcSystem's record
function Meridian:onNpcDestroyed(record)
    -- Only a ship that was shot to pieces: one whose entity is already gone
    -- (removed, not killed) has no wreck, and its body may be freed with it
    if record.unit or not record.body or not record.entity:isValid() then return end
    local health = record.entity:get(CoreComponentsAll.Health)
    if not (health and health:isDestroyed()) then return end
    self:onShipLost(record)
    self.lootRng = self.lootRng or RNG.Create((self.seed or 1) + 77)
    local ok, contents = pcall(LootData.roll, record.role, self.lootRng)
    if not ok then
        Log.Error("Loot: %s", tostring(contents))
        return
    end
    -- A bounty target's prizes: Mk II fittings
    if record.bountyTier then
        for _, prize in ipairs(BountyBoard.rollPrizes(record.bountyTier, self.lootRng)) do
            contents[#contents + 1] = prize
        end
    end
    -- What it was carrying: a share comes through the wreck. A pirate that
    -- shot a lawful hauler down takes that share aboard and flies it home to
    -- the hideout (Jobs/Pillage); otherwise it floats in the canister
    local cargo = Manifests.survivors(record, self.lootRng)
    if #cargo > 0 and not self:pillage(record, cargo) then
        for _, entry in ipairs(cargo) do contents[#contents + 1] = entry end
    end
    local p = record.body:getPos()
    LootSystem:attach(self.world, self)
    -- The wreck of a lawful ship the player destroyed: its cargo is stolen
    LootSystem:drop({ x = p.x, y = p.y, z = p.z }, contents, record.killedByPlayer and Wanted.isLawful(record.faction))
end

--- A pirate shot down a lawful hauler: it takes what came through the wreck
--- aboard and goes home with it, if the system has a hideout for it to go
--- to. Returns whether it took the cargo.
---@param victim table the wreck's record
---@param cargo table[] { {id, units} }
---@return boolean taken
function Meridian:pillage(victim, cargo)
    local pirate = victim.killer
    if not pirate or pirate.dead or pirate.removed or pirate.faction ~= Factions.Pirate then return false end
    if victim.faction == Factions.Pirate or not pirate.entity:isValid() then return false end
    local home
    for _, dock in ipairs(self.npcs.places and self.npcs.places.docks or {}) do
        if dock.hideout and self.npcs:canDock(pirate, dock) then home = dock break end
    end
    if not home then return false end
    pirate.plunder = pirate.plunder or {}
    Manifests.merge(pirate.plunder, cargo)
    -- Off home now: Think gives it the run (Jobs/Pillage) next
    pirate.pilot:clearActions(pirate)
    pirate.pilot:clearGoal()
    return true
end

--- The system's stations that rebuild a faction's ships: the hideouts for
--- the pirates, every other station (not the player's) for the rest.
---@param pirate boolean
---@return Entity[]
function Meridian:rebuildStations(pirate)
    local hideout = {}
    for _, dock in ipairs(self.npcs and self.npcs.places and self.npcs.places.docks or {}) do
        if dock.hideout and dock.entity then hideout[dock.entity] = true end
    end
    local out = {}
    for _, station in ipairs(self.stations or {}) do
        if (hideout[station] == true) == pirate then out[#out + 1] = station end
    end
    return out
end

--- A ship shot down here: its faction orders the parts to build it again at
--- one of its stations in the system (Attrition) -- a pirate at the hideout,
--- if there is one -- and the news says so (not of a hideout still hidden).
---@param record table the NPC's record
function Meridian:onShipLost(record)
    local pirate = record.faction == Factions.Pirate
    local order = Attrition:lose(record.role, self:rebuildStations(pirate), record.label)
    if not order then return end
    local where
    -- Its contract board is drawn again on the next look, with the parts
    for _, dock in ipairs(self.npcs and self.npcs.places and self.npcs.places.docks or {}) do
        if dock.entity == order.station then
            where = dock
            if dock.key then ContractBoard.boards[dock.key] = nil end
        end
    end
    if where and where.hideout and not where.revealed then return end
    self:notify(string.format("%s lost: %s rebuilding it, wants %s", record.label or record.role,
        self:contactName(order.station), Attrition.describe(order)),
        pirate and { 1.0, 0.55, 0.35 } or { 0.95, 0.75, 0.35 })
end

--- Each frame: canisters drift in to the ship and into the hold, with a
--- word when something was collected or would not fit.
---@param dt number
function Meridian:updateLoot(dt)
    if #LootSystem.canisters == 0 then return end
    local shipPos
    if self.playerShip and not self.docked and not self.jump then
        local rbCmp = self.playerShip:get(PhysicsComponents.RigidBody)
        local body = rbCmp and rbCmp:getRigidBody()
        shipPos = body and body:getPos()
    end
    for _, event in ipairs(LootSystem:update(dt, shipPos, PlayerCargo:get(), self.simTime or 0)) do
        -- Taken from a lawful ship: hot for a while
        if event.hot then
            for _, t in ipairs(event.taken or {}) do StolenGoods:add(t.id, t.units, self.simTime or 0) end
        end
        self:notify(event.text, event.color)
    end
end

--- Whether an entity is one of the player's units.
---@param entity Entity|nil
---@return boolean
function Meridian:isPlayerUnit(entity)
    if not entity or not entity.id then return false end
    for _, record in pairs(self.forceRecords or {}) do
        if record.entity and record.entity.id == entity.id then return true end
    end
    return false
end

--- A unit's state for the Forces tab: { hull, maxHull, shield, maxShield,
--- here (flying in this system) }.
---@param unit PlayerUnit
---@return table
function Meridian:unitStatus(unit)
    local record = self.forceRecords and self.forceRecords[unit.id]
    local status = { here = record ~= nil }
    local stats = Config.game.npc.roles[unit.kind == PlayerForces.Kind.Drone
        and Config.game.forces.drone.role or Config.game.forces.mercenary.role]
    status.maxHull, status.maxShield = stats.maxHealth, stats.maxShield
    status.hull, status.shield = unit.hull or stats.maxHealth, unit.shield or stats.maxShield
    if record and record.entity:isValid() then
        local health = record.entity:get(CoreComponentsAll.Health)
        local defense = record.entity:get(ConstructComponents.Defense)
        if health then status.hull, status.maxHull = health:getCurrentHealth(), health:getMaxHealth() end
        if defense then status.shield, status.maxShield = defense:getCurrentShield(), defense:getMaxShield() end
    end
    return status
end

--- The drone item, and the hangar of the outpost the player is docked at.
---@return ItemDefinition|nil, StockComponent|nil, string|nil key
function Meridian:droneStock()
    local key = self.docked and self.docked.key
    if not PlayerStations.isOwnedKey(key) then return nil, nil, nil end
    return Items:getByName(Config.game.forces.drone.item), PlayerFactories:hangar(key), key
end

--- Launch a drone from the docked outpost's hangar.
function Meridian:launchDrone()
    local def, hangar, key = self:droneStock()
    if not def or not hangar then return end
    if hangar:count(def.id) < 1 then
        self:notify("No " .. def.displayName .. " in this hangar.", { 1.0, 0.7, 0.3 })
        return
    end
    local unit, reason = PlayerForces:launchDrone(self.currentSystemId or 1, key)
    if not unit then
        self:notify("Cannot launch: " .. reason, { 1.0, 0.4, 0.3 })
        return
    end
    hangar:remove(def.id, 1)
    self:spawnUnit(unit)
    self:notify(string.format("%s launched: guarding %s.", unit.name, self.docked.label), { 0.3, 1.0, 0.45 })
end

--- Hire a mercenary at the docked outpost.
function Meridian:hireMercenary()
    local key = self.docked and self.docked.key
    if not PlayerStations.isOwnedKey(key) then return end
    local unit, reason = PlayerForces:hireMercenary(self.currentSystemId or 1, key, self.simTime or 0)
    if not unit then
        self:notify("Cannot hire: " .. reason, { 1.0, 0.4, 0.3 })
        return
    end
    self:spawnUnit(unit)
    local cfg = Config.game.forces.mercenary
    self:notify(string.format("%s hired for %s, at %s an hour: guarding %s.", unit.name,
        PlayerWallet.format(cfg.hireCost), PlayerWallet.format(cfg.wagePerHour), self.docked.label),
        { 0.3, 1.0, 0.45 })
end

--- Guard or patrol.
---@param unit PlayerUnit
---@param order string
function Meridian:setUnitOrder(unit, order)
    PlayerForces:setOrder(unit.id, order)
    local record = self.forceRecords and self.forceRecords[unit.id]
    -- The current round is dropped; Think gives the new one
    if record and not record.dead and not record.removed then
        record.pilot:clearActions(record)
        record.pilot:clearGoal()
    end
end

--- A drone back into its outpost's hangar (it must be here and docked with
--- the player at its outpost), or a mercenary paid off.
---@param unit PlayerUnit
function Meridian:releaseUnit(unit)
    local record = self.forceRecords and self.forceRecords[unit.id]
    if unit.kind == PlayerForces.Kind.Drone then
        local def, hangar, key = self:droneStock()
        if not def or key ~= unit.homeKey or not record then
            self:notify("A drone is recalled at its own outpost, while it is in the system.", { 1.0, 0.7, 0.3 })
            return
        end
        if hangar:add(def.id, 1) < 1 then
            self:notify("No room in the hangar for the drone.", { 1.0, 0.4, 0.3 })
            return
        end
        self:notify(unit.name .. " recalled to the hangar.", { 0.6, 0.9, 1.0 })
    else
        self:notify(unit.name .. " paid off and gone.", { 0.6, 0.9, 1.0 })
    end
    PlayerForces:remove(unit.id)
    if record and not record.removed then self.npcs:remove(record, "recalled or paid off") end
    if self.forceRecords then self.forceRecords[unit.id] = nil end
end

--- Whether an entity is one of the outposts' defence platforms.
---@param entity Entity|nil
---@return boolean
function Meridian:isOutpostDefense(entity)
    if not entity then return false end
    for _, entry in ipairs(self.playerStationEntities or {}) do
        if entry.defense and entry.defense.entity.id == entity.id then return true end
    end
    return false
end

--- The scene entry of the outpost at `key`, if it is in this system.
---@param key string
---@return table|nil
function Meridian:outpostEntry(key)
    for _, entry in ipairs(self.playerStationEntities or {}) do
        if PlayerStations.keyOf(entry.record.id) == key then return entry end
    end
    return nil
end

--- The state of an outpost's defences and what putting them right costs.
---@param key string
---@return table|nil { destroyed, hull, maxHull, shield, maxShield, cost }
function Meridian:outpostDefenseQuote(key)
    local entry = self:outpostEntry(key)
    if not entry then return nil end
    local cfg = Config.game.outposts.defense
    local state = entry.record.defense or {}
    if state.destroyed or not entry.defense then
        return { destroyed = true, hull = 0, maxHull = cfg.maxHealth, shield = 0,
                 maxShield = cfg.maxShield, cost = cfg.rebuildCost }
    end
    local health = entry.defense.entity:get(CoreComponentsAll.Health)
    local defense = entry.defense.entity:get(ConstructComponents.Defense)
    local hull = health and health:getCurrentHealth() or 0
    local maxHull = health and health:getMaxHealth() or cfg.maxHealth
    return {
        destroyed = false, hull = hull, maxHull = maxHull,
        shield = defense and defense:getCurrentShield() or 0,
        maxShield = defense and defense:getMaxShield() or cfg.maxShield,
        cost = math.ceil((maxHull - hull) * Config.game.economy.hullRepairCost),
    }
end

--- Repair an outpost's platform, or rebuild one that was shot down.
---@param key string
function Meridian:repairOutpostDefense(key)
    local entry = self:outpostEntry(key)
    local quote = self:outpostDefenseQuote(key)
    if not entry or not quote then return end
    if quote.cost <= 0 then
        self:notify("The defences need no repair.", { 0.6, 0.9, 1.0 })
        return
    end
    if not PlayerWallet:remove(quote.cost, quote.destroyed and "Outpost defences rebuilt"
            or "Outpost defences repaired") then
        self:notify("Not enough credits.", { 1.0, 0.4, 0.3 })
        return
    end
    if quote.destroyed then
        self:removeOutpostDefense(entry)
        entry.record.defense = {}
        self:buildOutpostDefense(entry)
        self:notify(string.format("%s: defences rebuilt for %s", entry.record.name,
            PlayerWallet.format(quote.cost)), { 0.3, 1.0, 0.45 })
    else
        local health = entry.defense.entity:get(CoreComponentsAll.Health)
        health:setCurrentHealth(health:getMaxHealth())
        entry.record.defense.hull = health:getMaxHealth()
        self:notify(string.format("%s: defences repaired for %s", entry.record.name,
            PlayerWallet.format(quote.cost)), { 0.6, 0.9, 1.0 })
    end
end

--- The dock record of an outpost, as `npcs.places.docks` keeps them.
---@param entry table { entity, record }
---@return table|nil dock
function Meridian:playerStationDock(entry)
    local rbCmp = entry.entity:get(PhysicsComponents.RigidBody)
    local body = rbCmp and rbCmp:getRigidBody()
    if not body then return nil end
    return {
        entity = entry.entity,
        label = entry.record.name,
        key = PlayerStations.keyOf(entry.record.id),
        position = body:getPos(),
        radius = body:getBoundingRadius(),
        faction = Factions.Player,
        outpost = entry.record,
    }
end

--- Open the doors of an outpost that has just been built: its dock, the
--- owner's orders back in its book, what its lines made meanwhile.
---@param entry table { entity, record }
---@param docks table[] the list to add the dock to
---@return table|nil dock
function Meridian:openPlayerStation(entry, docks)
    local dock = self:playerStationDock(entry)
    if not dock then return nil end
    table.insert(docks, dock)
    MarketSystem:unpark(entry.entity, dock.key)
    for _, event in ipairs(PlayerFactories:catchUp(entry.entity, dock.key, self.simTime or 0)) do
        self:notify(event.text, { 0.6, 0.9, 1.0 })
    end
    return dock
end

--- The ores of this system's belts and rings, by item id: what its stations
--- deal in besides what they make.
---@return integer[]
function Meridian:systemOreIds()
    local seen, ids = {}, {}
    for _, belt in ipairs(self.beltEntities or {}) do
        for _, ore in ipairs(AsteroidOre.forField(belt)) do
            if not seen[ore.def.id] then
                seen[ore.def.id] = true
                ids[#ids + 1] = ore.def.id
            end
        end
    end
    return ids
end

--- The galaxy around the first star system (made once per game: jumps keep
--- it) and the current system's jump gates, one per link, gathered at one or
--- two planets or belts.
function Meridian:spawnJumpGates()
    if not self.starSystem then return end

    if not self.galaxy then
        -- A seed of its own, next to the game seed (RNG.Create mixes the
        -- seed, so neighbouring seeds give unrelated streams)
        self.galaxy = GalaxyGenerator:generate(self.seed + 1, { position = self.systemOrigin },
            UniverseScaleConfig.universe, Config.game.galaxy)
        self:assignRulesets()
        for _, line in ipairs(GalaxyGenerator:describe(self.galaxy)) do
            Log.Info("Galaxy: %s", line)
        end
        -- The first system has its name now
        self:nameCelestials()
    end

    local system = self.galaxy.systems[self.currentSystemId]
    self.jumpGates = JumpGateGenerator:createGates({
        seed = system.seed + 2,
        galaxy = self.galaxy,
        systemId = system.id,
        starSystem = self.starSystem,
        planets = self.planets or {},
        belts = self.beltEntities or {},
        star = self.starEntity,
        world = self.world,
        cfg = Config.game.jumpGates,
    })
    -- Each gate's label says, in its colour, how dangerous the other side is
    local levels = Config.game.hostility.levels
    for _, gate in ipairs(self.jumpGates) do
        local level = levels[gate.destination.hostility] or levels[1]
        table.insert(self.labeledEntities, {
            entity = gate.entity,
            label = string.format("Gate to %s · %s", gate.destination.name, level.name),
            color = level.color,
        })
    end
end

--- Each galaxy system's seed and ruleset: the first is the game's own star
--- system (the game seed, the scenario's ruleset); the others pick a ruleset
--- by weight (Config.game.galaxy.rulesets) from their seed.
function Meridian:assignRulesets()
    local choices = Config.game.galaxy.rulesets
    local total = 0
    for _, choice in ipairs(choices) do total = total + choice.weight end

    for _, system in ipairs(self.galaxy.systems) do
        if system.id == 1 then
            system.seed = self.seed
            system.ruleset = self.scenario.ruleset or Scenarios.default.ruleset
        else
            local pick = RNG.Create(system.seed):getUniformRange(0, total)
            for _, choice in ipairs(choices) do
                pick = pick - choice.weight
                if pick <= 0 or choice == choices[#choices] then
                    system.ruleset = Rulesets[choice.name]
                    break
                end
            end
        end
    end
    self:assignHostility()
end

--- Each galaxy system's hostility level (an index into
--- Config.game.hostility.levels): the first system's is `homeLevel`; the
--- others pick by weight, the weights leaning toward the dangerous levels
--- the more jumps a system is from the first.
function Meridian:assignHostility()
    local cfg = Config.game.hostility
    for _, system in ipairs(self.galaxy.systems) do
        if system.id == 1 then
            -- The start may ask for its own (the Sandbox's: Peaceful)
            local start = self.scenario and self.scenario.start
            system.hostility = start and start.homeLevel or cfg.homeLevel
        else
            local route = GalaxyGenerator:route(self.galaxy, 1, system.id)
            local jumps = route and #route or 1
            local weights, total = {}, 0
            for i, level in ipairs(cfg.levels) do
                weights[i] = level.weight * (1 + cfg.distanceBias * jumps) ^ (i - 1)
                total = total + weights[i]
            end
            local pick = RNG.Create(system.seed + 5):getUniformRange(0, total)
            system.hostility = #cfg.levels
            for i, w in ipairs(weights) do
                pick = pick - w
                if pick <= 0 then
                    system.hostility = i
                    break
                end
            end
        end
    end
end

--- Follow a route through the galaxy: autopilot to the gate of the next
--- system on it; arriving there jumps (see `updateJumps`), and in each new
--- system the course carries on until the last.
---@param route integer[] the systems after the current one
function Meridian:setCourse(route)
    if not route or #route == 0 then
        self.course = nil
        return
    end
    self.course = route
    self:continueCourse()
end

--- Autopilot to the gate of the course's next system, if there is one here.
function Meridian:continueCourse()
    if not self.course or #self.course == 0 or not self.gateWatch then
        self.course = nil
        return
    end
    local gate = JumpGateSystem:gateTo(self.gateWatch, self.course[1])
    if not gate then
        Log.Warn("Course: no gate to %s here", self.galaxy.systems[self.course[1]].name)
        self.course = nil
        return
    end
    AutoPilotSystem:engageEntity(self.playerShip, gate.entity,
        Config.game.jumpGates.activationRange * 0.5)
end

--- Whether the ship is slow enough to go through a gate: out of warp speed
--- (not engaged, charging down or still winding down) and near its normal
--- top speed. A gate does not take a ship at warp: it slows first.
---@return boolean
function Meridian:slowEnoughForGate()
    local ship = self.playerShip
    local drive = ship and ship:get(ConstructComponents.TravelDrive)
    local state = drive and drive:getState() or "idle"
    if state == "active" or state == "decelerating" then return false end
    local rb = ship:get(PhysicsComponents.RigidBody):getRigidBody()
    local cfg = Config.game.jumpGates
    return rb:getSpeed() <= Config.game.shipFlight.maxSpeedGame * (cfg.entrySpeed or 1.6)
end

--- Each simulation step: a jump when the ship flew through a gate, or when
--- the course's autopilot brought it to the gate it heads for. Either way
--- only out of warp and at flight speed: at warp the ring is flown through
--- and the course's gate passed, the autopilot slows and comes back. Then
--- the gate spools up for a moment (`gateSpool`, its line on the HUD)
--- before the jump, rather than cutting from warp to the loading screen.
---@param dt number|nil
function Meridian:updateJumps(dt)
    if self.jump or not self.gateWatch or #self.gateWatch.gates == 0 then return end
    local rb = self.playerShip:get(PhysicsComponents.RigidBody):getRigidBody()
    local pos = rb:getPos()
    local cfg = Config.game.jumpGates

    -- A gate spooling up: it goes when the time is up, unless the ship left
    local spool = self.gateSpool
    if spool then
        local c = spool.gate.position
        local dx, dy, dz = pos.x - c.x, pos.y - c.y, pos.z - c.z
        if dx * dx + dy * dy + dz * dz > (cfg.activationRange * 1.6) ^ 2 then
            self.gateSpool = nil
            self:notify("Left the gate's field: jump cancelled.", { 1.0, 0.75, 0.35 })
        else
            spool.left = spool.left - (dt or 0)
            if spool.left <= 0 then
                self.gateSpool = nil
                self:startJump(spool.gate)
                return
            end
        end
        JumpGateSystem:update(self.gateWatch, pos) -- keep its sides current
        return
    end

    local slow = self:slowEnoughForGate()
    local lastPos = self.gateWatch.lastPos
    local crossed = JumpGateSystem:update(self.gateWatch, pos)
    if crossed and slow then
        self:spoolGate(crossed)
        return
    end

    if self.course and #self.course > 0 and slow then
        local gate = JumpGateSystem:gateTo(self.gateWatch, self.course[1])
        if gate and JumpGateSystem:passedWithin(gate, lastPos, pos, cfg.activationRange) then
            self:spoolGate(gate)
        end
    end
end

--- The gate takes the ship: a moment's spool-up, then the jump.
---@param gate JumpGatePlacement
function Meridian:spoolGate(gate)
    local time = Config.game.jumpGates.spoolTime or 1.5
    if time <= 0 then
        self:startJump(gate)
        return
    end
    self.gateSpool = { gate = gate, left = time, total = time }
end

--- The nearest gate, if it is close enough to jump through with J.
---@return JumpGatePlacement|nil
function Meridian:gateInRange()
    if not self.gateWatch or not self.playerShip then return nil end
    local pos = self.playerShip:get(PhysicsComponents.RigidBody):getRigidBody():getPos()
    local gate, dist = JumpGateSystem:nearest(self.gateWatch, pos)
    if gate and dist < Config.game.jumpGates.activationRange then return gate end
    return nil
end

------------------------------------------------------------------------------
-- The jump drive (Config.game.jumpDrive): a capital's way between systems
-- without a gate
------------------------------------------------------------------------------

--- How far the fitted jump drive reaches, in shares of the galaxy's radius
--- (0: no drive).
---@return number
function Meridian:jumpDriveReach()
    return self:fitStat("jumpRange", 0) or 0
end

--- How far a system is from this one, in shares of the galaxy's radius.
---@param targetId integer
---@return number|nil
function Meridian:galaxyDistance(targetId)
    local galaxy = self.galaxy
    local here = galaxy and galaxy.systems[self.currentSystemId]
    local there = galaxy and galaxy.systems[targetId]
    if not here or not there or not galaxy.radius or galaxy.radius <= 0 then return nil end
    local a, b = here.position, there.position
    return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 + (a.z - b.z) ^ 2) / galaxy.radius
end

--- The fuel a jump to a system takes.
---@param targetId integer
---@return integer units, ItemDefinition|nil fuel
function Meridian:jumpDriveFuel(targetId)
    local cfg = Config.game.jumpDrive
    local fuel = Items:getByName(cfg.fuelItem)
    local d = self:galaxyDistance(targetId) or 0
    return math.max(cfg.minFuel or 0, math.ceil(d * cfg.fuelPerRadius)), fuel
end

--- Whether the drive can jump to a system now, and if not, why.
---@param targetId integer|nil
---@return boolean, string|nil reason
function Meridian:canDriveJump(targetId)
    local reach = self:jumpDriveReach()
    if reach <= 0 then return false, "no jump drive fitted (a capital's C module)" end
    if self.flow and not self.flow:is(Phase.InSystem) then return false, "not now" end
    if not targetId or targetId == self.currentSystemId then return false, "you are in that system" end
    if self.docked then return false, "undock first" end
    if self.jump then return false, "already jumping" end
    local d = self:galaxyDistance(targetId)
    if not d then return false, "no such system" end
    if d > reach then
        return false, string.format("out of reach (%.0f%% of the drive's range)", 100 * d / reach)
    end
    local left = (self.jumpDriveReady or 0) - (self.simTime or 0)
    if left > 0 then return false, string.format("the drive is cooling down: %ds", math.ceil(left)) end
    local units, fuel = self:jumpDriveFuel(targetId)
    if not fuel or PlayerCargo:get():count(fuel.id) < units then
        return false, string.format("needs %d %s in the hold", units, Config.game.jumpDrive.fuelItem)
    end
    return true
end

--- What the galaxy map says about jumping to a system with the drive.
---@param targetId integer
---@return string|nil text, table|nil color
function Meridian:jumpDriveLine(targetId)
    if self:jumpDriveReach() <= 0 or targetId == self.currentSystemId then return nil end
    if self.driveJump then
        return string.format("Jump drive charging: %ds", math.ceil(self.driveJump.time)), { 0.6, 0.9, 1.0 }
    end
    local ok, reason = self:canDriveJump(targetId)
    if ok then
        local units = self:jumpDriveFuel(targetId)
        return string.format("J: jump drive (%d %s)", units, Config.game.jumpDrive.fuelItem), { 0.4, 1.0, 0.6 }
    end
    return "Jump drive: " .. reason, { 1.0, 0.6, 0.4 }
end

--- Start the drive's charge toward a system.
---@param targetId integer
function Meridian:engageJumpDrive(targetId)
    if self.driveJump then
        self.driveJump = nil
        self:notify("Jump drive charge cancelled.", { 0.75, 0.8, 0.85 })
        return
    end
    local ok, reason = self:canDriveJump(targetId)
    if not ok then
        self:notify("Jump drive: " .. reason, { 1.0, 0.6, 0.4 })
        return
    end
    self.driveJump = { to = targetId, time = Config.game.jumpDrive.spoolTime }
    self:notify(string.format("Jump drive charging for %s: %ds", self.galaxy.systems[targetId].name,
        Config.game.jumpDrive.spoolTime), { 0.6, 0.9, 1.0 })
end

--- Each frame: the charge runs down, and at its end the ship jumps.
---@param dt number
function Meridian:updateJumpDrive(dt)
    local charge = self.driveJump
    if not charge then return end
    if self.docked or self.jump or not self.playerShip then
        self.driveJump = nil
        return
    end
    charge.time = charge.time - dt
    if charge.time > 0 then return end
    self.driveJump = nil
    -- Checked again: the hold or the fit may have changed while it charged
    local ok, reason = self:canDriveJump(charge.to)
    if not ok then
        self:notify("Jump drive: " .. reason, { 1.0, 0.6, 0.4 })
        return
    end
    local units, fuel = self:jumpDriveFuel(charge.to)
    PlayerCargo:get():remove(fuel.id, units)
    self.jumpDriveReady = (self.simTime or 0) + Config.game.jumpDrive.cooldown
    self:startJump({ destination = self.galaxy.systems[charge.to] }, true)
end

--- Jump through a gate: the screen goes dark, this star system goes, and a
--- few frames later (the GPU frees the old system's memory meanwhile) the
--- destination is built and the ship arrives at its gate back.
---@param gate JumpGatePlacement|{ destination: table } (the jump drive: no gate)
---@param drive boolean|nil by the jump drive: the ship arrives in open space
function Meridian:startJump(gate, drive)
    self.gateSpool = nil
    if not self.flow:to(Phase.Jumping, gate.destination and gate.destination.name) then return end
    local from = self.currentSystemId
    local to = gate.destination.id
    Log.Info("Jump: %s -> %s", self.galaxy.systems[from].name, gate.destination.name)

    if self.course and self.course[1] == to then
        table.remove(self.course, 1)
        if #self.course == 0 then self.course = nil end
    elseif self.course then
        self.course = nil -- flew off course
    end
    AutoPilotSystem:disengage(self.playerShip)

    -- The stations left behind go on in the background (GalaxyEconomy)
    local places = self.npcs and self.npcs.places
    for _, dock in ipairs(places and places.docks or {}) do
        if dock.key and dock.entity:isValid() and not PlayerStations.isOwnedKey(dock.key) then
            GalaxyEconomy:record(dock.key, from, dock.label, dock.entity, self.simTime or 0)
        end
    end

    -- Close any map (a course can jump while one is open)
    self:closeMap()

    -- Leaving the scenario's own system ends the scenario: its things go
    -- with the scene (destroyScene runs its teardown), and from the next
    -- system on it is plain travel (finishJump).
    self.jump = { from = from, to = to, name = gate.destination.name, frames = REBUILD_DELAY_FRAMES, drive = drive }
    local destination = self.galaxy.systems[to]
    local levels = Config.game.hostility.levels
    local level = destination and levels[destination.hostility] or levels[1]
    LoadingScreen.show({
        kind = "jump",
        title = (drive and "Jump drive: " or "Jumping to ") .. gate.destination.name,
        subtitle = level and (level.name:upper() .. " SPACE" .. (level.description and ("  ·  " .. level.description) or "")) or nil,
        color = level and level.color or nil,
        minTime = 1.6,
        steps = { "Entering the gate's field", "Crossing", "Forming " .. gate.destination.name, "Arriving" },
    })
    self:destroyScene(true)
    if self.skybox then
        Registry:destroyEntity(self.skybox, Enums.Registry.EntityDestroyMode.DestroyChildren)
        self.skybox = nil
    end
    UIViewInGame:setPlayer(nil)
end

--- The second half of a jump: build the destination system around the ship.
function Meridian:finishJump()
    local jump = self.jump
    local system = self.galaxy.systems[jump.to]
    self.currentSystemId = jump.to

    self.scenario = {
        name = self.scenario.name,
        ruleset = self.scenario.ruleset,
        orbits = self.scenario.orbits,
    }
    UIViewInGame:setOverlayLines(nil)

    LoadingScreen.stage("Crossing", 0.12)
    self.rng = RNG.Create(system.seed)
    self:createSkybox(system.seed)
    SystemMap3D:setSkybox(self.map3DState, self.skybox)

    self.sceneEntities = {}
    self.sceneConstructs = {}
    LoadingScreen.stage("Forming " .. (system.name or "the system"), 0.25)
    self:generateUniverse(system.ruleset, system.seed)
    LoadingScreen.stage("Building stations", 0.58)
    self:spawnStations()
    LoadingScreen.stage("Opening the gates", 0.70)
    self:spawnJumpGates()
    self.gateWatch = JumpGateSystem:watch(self.jumpGates)
    LoadingScreen.stage("Arriving", 0.78)

    if jump.arrival then
        -- A loaded game arriving where it was saved
        self:placeShipFromSave(jump.arrival)
        if not jump.arrival.position then self:placeShipAtArrival(nil) end
    elseif jump.drive then
        -- The jump drive: in the system's open space, no gate
        self:placeShipAtArrival(nil)
    else
        self:placeShipAtArrival(jump.from)
    end
    self.player:setShip(self.playerShip)
    UIViewInGame:setPlayer(self.player)
    LoadingScreen.stage("Ships under way", 0.86)
    self:populateSystem()
    self:collectSceneSystems()

    self.jump = nil
    self.flow:to(Phase.InSystem, "arrived")
    self.jumpFade = nil -- the loading screen fades out over the arrival
    self.systemBanner = SYSTEM_BANNER_TIME
    if jump.arrival then
        self:dockFromSave(jump.arrival)
    else
        self:continueCourse()
    end
end

--- Put the player's ship (a new one of the same kind: it arrives at rest)
--- just outside the gate that leads back to `fromId`, on the far side from
--- that system, facing away from the gate.
---@param fromId integer
function Meridian:placeShipAtArrival(fromId)
    local cfg = Config.game.jumpGates
    local gate = JumpGateSystem:gateTo(self.gateWatch, fromId)
    local position, facing
    if gate then
        local a, d = gate.axis, gate.radius * cfg.arrivalDistance
        position = Position(gate.position.x - a.x * d, gate.position.y - a.y * d, gate.position.z - a.z * d)
        facing = Vec3f(-a.x, -a.y, -a.z)
    else
        position = self:defaultShipSpawn()
    end

    self:respawnPlayerShip(position, facing)

    -- Where and by which gate the ship arrived (for JumpTest)
    self.lastArrival = { position = position, gate = gate }
    JumpGateSystem:reset(self.gateWatch)
end

------------------------------------------------------------------------------
-- The ship lost
--
-- When the hull reaches zero the ship blows up (WeaponCombatSystem's death
-- explosion) and is gone: hidden, frozen where it died, out of the fight,
-- its guns silent. Nothing flies any more; the camera goes to the orbit view
-- round the wreck so the player can swing it about (right mouse) and see
-- what happened, while the screen fades down (DeathPanel) and offers the
-- last save or the main menu. Escape and the pause menu still work.

--- Once a frame: has the ship just been lost? And the death's clock.
---@param dt number
function Meridian:checkPlayerDeath(dt)
    if self.playerDead then
        self.playerDead.time = self.playerDead.time + dt
        return
    end
    if self.docked or self.debugGod or not self:isTravelGame() then return end
    local ship = self.playerShip
    local health = ship and ship:isValid() and ship:get(CoreComponentsAll.Health)
    if health and health:isDestroyed() then self:enterDeath() end
end

--- The ship is lost: take it out of the world and the player out of it.
function Meridian:enterDeath()
    local ship = self.playerShip
    local attacker = CombatLog:getLastAttacker(ship)
    self.playerDead = {
        time = 0,
        killer = attacker and self:contactName(attacker) or nil,
        canLoad = SaveGame.latest() ~= nil,
        hudWasHidden = self.hudHidden,
    }
    Log.Info("The player's ship was destroyed%s", attacker and (" by " .. self.playerDead.killer) or "")
    -- The vouchers aboard go with it; a bounty target that did it remembers
    self.playerDead.lostVouchers = BountyBoard:loseVouchers()
    local killerRecord = attacker and self.npcs and self.npcs:recordOf(attacker)
    local killerContract = killerRecord and BountyBoard:contractOn(killerRecord)
    if killerContract then
        local n = BountyBoard:promote(killerContract, "won")
        BountyBoard:abandon(killerContract)
        self.playerDead.nemesis = string.format("'%s' will remember this: a %s nemesis now.", n.callsign,
            BountyBoard.tier(n.tier).name)
    end

    -- What it was doing stops
    AutoPilotSystem:disengage(ship)
    require("Modules.Constructs.Systems.TravelDriveSystem"):reset(ship)
    if self.miningJob then self:stopMining() end
    MiningBeam:stop()
    if self.cloak then self.cloak.active = false end
    self.course = nil
    self.driveJump = nil
    self.gateSpool = nil
    self.debugMenuOpen = false
    self:dismissOpenUI()

    -- Gone: unseen, untouchable, out of the fight, its guns silent
    local render = ship:get(RenderComponent)
    if render then render:setVisible(false) end
    for _, mount in pairs(self.playerMounts or {}) do
        local turretRender = mount.entity and mount.entity:isValid() and mount.entity:get(RenderComponent)
        if turretRender then turretRender:setVisible(false) end
    end
    local targetable = ship:get(ConstructComponents.Targetable)
    if targetable then targetable:setEnabled(false) end
    local rb = ship:get(PhysicsComponents.RigidBody)
    rb = rb and rb:getRigidBody()
    if rb then
        rb:setCollidable(false)
        rb:setKinematic(true) -- held where it died
    end
    if self.playerBattery then
        self.weaponCombat:removeBattery(self.playerBattery)
        self.playerBattery = nil
    end

    -- The player only looks: the orbit camera round the wreck, no flying
    self.player.dead = true
    self.player:setOrbitTarget(nil)
    self.player:setMode(Enums.CameraMode.Orbit)
    self.hudHidden = true
end

--- A ship again (loading a game builds a new one; the debug menu's fly-a-
--- hull too): the controls come back.
function Meridian:leaveDeath()
    local dead = self.playerDead
    if not dead then return end
    self.playerDead = nil
    self.hudHidden = dead.hudWasHidden or false
    if self.player then
        self.player.dead = false
        self.player:setMode(Enums.CameraMode.Chase)
    end
end

--- The death screen's Load Last Save: the most recent save of any slot.
function Meridian:loadLastSave()
    local slot = SaveGame.latest()
    if not slot then
        self:notify("No save to load.", { 1.0, 0.4, 0.3 })
        return
    end
    self:loadGame(slot)
end

--- Replace the player's ship with a new one of the same kind (at rest,
--- whole) at `position`, facing `facing` (nil: as built).
---@param position Position
---@param facing Vec3f|nil
function Meridian:respawnPlayerShip(position, facing)
    local spec = self.playerShipSpec
    if self.player:getOrbitTarget() == self.playerShip then
        self.player:setOrbitTarget(nil)
    end
    if self.playerBattery then
        self.weaponCombat:removeBattery(self.playerBattery)
        self.playerBattery = nil
    end
    self.constructManager:destroy(self.playerShipHandle)
    self:createPlayerShip(position, spec.shipType, spec.hullIdx, spec.seed)
    if facing then
        local up = math.abs(facing.y) > 0.99 and Vec3f(1, 0, 0) or Vec3f(0, 1, 0)
        self.playerShip:get(PhysicsComponents.RigidBody):getRigidBody():setRot(Quat.FromLookUp(facing, up))
    end
    if self.cloak then self.cloak.active = false end
    -- A new ship is a live one (the debug menu's fly-a-hull after a death)
    if self.playerDead then self:leaveDeath() end
    -- The controls, the camera, the NPCs and the HUD follow the new ship:
    -- left on the old (destroyed) one, nothing the player pressed moved it
    self.player:setShip(self.playerShip)
    if self.npcs then self.npcs:setPlayer(self.playerShip) end
    UIViewInGame:setPlayer(self.player)
    self:updatePlayerVisibility()
end

--- The frame over an open map: which map, its controls, how to leave.
function Meridian:drawMapFrame()
    if self.mapMode == 0 or self.pauseMenuOpen then return end
    MapFrame.draw(self.mapMode, self.galaxy and 3 or 2, 0, 0, Window:width(), Window:height())
end

--- Close whichever map is open; the ship's controls come back next frame.
--- Open a map by number (1 the 2D system map, 2 the 3D one, 3 the galaxy;
--- 0 closes): M cycles through them, the map's tabs pick one.
---@param mode integer
function Meridian:setMapMode(mode)
    self.mapMode = mode
    self.mapState.enabled = (self.mapMode == 1)
    self.map3DState.enabled = (self.mapMode == 2)
    self.galaxyMapState.enabled = (self.mapMode == 3)

    if self.mapMode == 1 then
        self:openSystemMap()
    elseif self.mapMode == 2 then
        SystemMap3D:collectEntities(self.map3DState, self.universe, self.playerShip, self:mapNpcs())
        SystemMap3D:activate(self.map3DState)
    else
        SystemMap3D:deactivate(self.map3DState)
        if self.mapMode == 3 then
            GalaxyMap:open(self.galaxyMapState, self.galaxy, self.currentSystemId, self.course)
            CursorManager:free()
        else
            self.mapClosedFrame = true
        end
    end
end

function Meridian:closeMap()
    if self.mapMode == 0 then return end
    SystemMap3D:deactivate(self.map3DState)
    self.mapState.enabled = false
    self.map3DState.enabled = false
    self.galaxyMapState.enabled = false
    self.mapMode = 0
    self.mapClosedFrame = true
end

--- The navigation overlay: the jump's fade, the banner of the system just
--- entered (its name and how dangerous it is), and the lines under the HUD
--- (the system and its hostility, a gate in range, the course).
function Meridian:drawNavigation()
    local w, h = Window:width(), Window:height()
    local levels = Config.game.hostility.levels
    local font = 'Unageo-Medium'

    -- The loading screen covers the jump itself
    if self.jump and LoadingScreen.active() then return end
    if self.jump or (self.jumpFade and self.jumpFade > 0) then
        local alpha = self.jump and 1.0 or math.min(1.0, self.jumpFade / Config.game.jumpGates.fadeTime)
        DrawEx.SimpleRect(0, 0, w, h, Color(0, 0, 0, alpha))
        if self.jump then
            local destination = self.galaxy.systems[self.jump.to]
            local level = levels[destination.hostility] or levels[1]
            DrawEx.TextAlpha(font, "Jumping to " .. self.jump.name, 24,
                0, h * 0.42, w, 40, 0.6, 0.9, 1.0, alpha, 0.5, 0.5)
            DrawEx.TextAlpha(font, level.name:upper() .. " SPACE", 18,
                0, h * 0.42 + 44, w, 30, level.color[1], level.color[2], level.color[3], alpha, 0.5, 0.5)
            return
        end
    end

    if not self.galaxy then return end
    local level = self:currentHostility() or levels[1]
    local c = level.color
    local name = self.galaxy.systems[self.currentSystemId].name

    -- The banner after arriving: fades out over its last second
    if self.systemBanner and self.systemBanner > 0 and self.mapMode == 0 and not self.pauseMenuOpen then
        local alpha = math.min(1.0, self.systemBanner)
        local y = h * 0.16
        DrawEx.SimpleRect(0, y - 12, w, 104, Color(0, 0, 0, 0.45 * alpha))
        DrawEx.SimpleRect(0, y - 12, w, 2, Color(c[1], c[2], c[3], 0.8 * alpha))
        DrawEx.SimpleRect(0, y + 90, w, 2, Color(c[1], c[2], c[3], 0.8 * alpha))
        DrawEx.TextAlpha(font, name, 30, 0, y, w, 40, 1.0, 1.0, 1.0, alpha, 0.5, 0.5)
        DrawEx.TextAlpha(font, level.name:upper() .. " SPACE", 20, 0, y + 40, w, 26,
            c[1], c[2], c[3], alpha, 0.5, 0.5)
        DrawEx.TextAlpha(font, level.description or "", 13, 0, y + 66, w, 20,
            0.85, 0.85, 0.85, alpha, 0.5, 0.5)
    end

    if self.mapMode ~= 0 or self.hudHidden or self.pauseMenuOpen then return end
    -- (The system and its hostility are top left: StatusPanel)
    local lines = {}
    -- The locked target, under the system line: who, how far, how hurt
    -- The target and the notifications go nearer the middle of the screen
    -- (below the reticle), the standing lines above the action bar
    local centre = {}
    if self.docked then
        local missing, cost = self:hullRepairQuote()
        local repair = missing > 0 and string.format("hull repair %s on the station screen", PlayerWallet.format(cost))
            or "Hull intact"
        table.insert(lines, { text = "Docked  ·  " .. repair .. "  ·  F: undock", color = { 0.6, 0.9, 1.0 } })
    elseif self:isTravelGame() then
        local dock = self:dockInRange()
        if dock then
            table.insert(lines, { text = "F: dock", color = { 0.6, 0.9, 1.0 } })
        end
        if self.driveJump and self.galaxy then
            table.insert(lines, { text = string.format("JUMP DRIVE  ·  %s in %ds  ·  J on the galaxy map cancels",
                self.galaxy.systems[self.driveJump.to].name, math.ceil(self.driveJump.time)), color = { 0.6, 0.9, 1.0 } })
        end
        -- Mining: the laser's cycle, or what is in reach of it
        local job = self.miningJob
        local laser, laserMount = self:miningMount()
        local barSlot = laserMount and PlayerFleet:active()
            and ActionBar.slotOf(PlayerFleet:active(), ActionBar.mountRef(laserMount))
        if job then
            local def = self:miningMount(job.mountId)
            local info = job.rock
            local pct = def and math.floor(100 * job.progress / self:miningCycle(def)) or 0
            table.insert(lines, {
                text = string.format("Mining %s  %d%%  ·  %d left in the rock  ·  hold %s%s",
                    self:knowsRock(info) and info.rock.item or "an unsurveyed rock", pct,
                    math.floor(info.rock.yield), PlayerCargo:describeLoad(),
                    barSlot and string.format("  ·  %d: stop", barSlot) or ""),
                color = { 0.5, 1.0, 0.7 },
            })
        else
            local rock = self.miningTarget
            if not rock and not laser and self.miningNoLaserHint then
                table.insert(lines, { text = "A rock, and nothing fitted to cut it: a Mining Laser goes on a weapon mount",
                    color = { 1.0, 0.7, 0.3 } })
            end
            if rock and laser then
                local what = self:knowsRock(rock)
                    and string.format("%s (%d left)", rock.rock.item, math.floor(rock.rock.yield))
                    or "an unsurveyed rock"
                local scanner, scannerSlot = self:fittedAbility("surveyScan")
                local scan = (not self:knowsRock(rock) and scanner)
                    and string.format("  ·  survey it from the action bar") or ""
                table.insert(lines, {
                    text = string.format("In reach: %s  ·  %s%s", what,
                        barSlot and string.format("%d: mine", barSlot) or "put the mining laser on the action bar",
                        scan),
                    color = { 0.6, 0.9, 1.0 },
                })
            end
        end
    end
    if self.cloak and self:isTravelGame() then
        local cfg = Config.game.cloak
        if self.cloak.active then
            table.insert(lines, { text = string.format("CLOAKED  %.0fs  ·  X: decloak", self.cloak.charge),
                color = { 0.7, 0.7, 1.0 } })
        elseif self.cloak.charge < cfg.maxCharge then
            table.insert(lines, { text = string.format("Cloak charging %d%%", math.floor(100 * self.cloak.charge / cfg.maxCharge)),
                color = { 0.55, 0.55, 0.8 } })
        end
    end
    -- Bounty targets in other systems: where, how far, how long is left
    for _, k in ipairs(BountyBoard.contracts) do
        if not k.revenge and k.systemId and k.systemId ~= self.currentSystemId and k.expiresAt then
            local jumps = BountyBoard.jumpsBetween(self.galaxy, self.currentSystemId, k.systemId)
            local left = math.max(0, k.expiresAt - (self.simTime or 0))
            local tc = BountyBoard.tierColor(k.tier)
            table.insert(lines, {
                text = string.format("%s '%s'  ·  in %s, %s  ·  %d:%02d left", k.tierName or "Bounty", k.callsign,
                    k.systemName or "?", jumps and string.format("%d jump%s", jumps, jumps == 1 and "" or "s") or "?",
                    math.floor(left / 60), math.floor(left % 60)),
                color = { tc[1], tc[2], tc[3] },
            })
        end
    end
    -- Station contracts to finish in other systems, and their time
    for _, k in ipairs(ContractBoard.contracts) do
        local _, handLabel, system = ContractBoard.handInAt(k)
        if system and system ~= self.currentSystemId and k.expiresAt then
            local jumps = BountyBoard.jumpsBetween(self.galaxy, self.currentSystemId, system)
            local left = math.max(0, k.expiresAt - (self.simTime or 0))
            local kc = ContractBoard.kindColor(k.kind)
            local s = self.galaxy and self.galaxy.systems[system]
            table.insert(lines, {
                text = string.format("%s  ·  %s in %s, %s  ·  %d:%02d left", ContractBoard.KIND_NAMES[k.kind],
                    handLabel or "?", s and s.name or "?",
                    jumps and string.format("%d jump%s", jumps, jumps == 1 and "" or "s") or "?",
                    math.floor(left / 60), math.floor(left % 60)),
                color = { kc[1], kc[2], kc[3] },
            })
        end
    end
    if self.gateSpool then
        local sp = self.gateSpool
        table.insert(lines, {
            text = string.format("ENTERING GATE  ·  %s in %.1fs", sp.gate.destination.name, math.max(0, sp.left)),
            color = { 0.75, 0.92, 1.0 },
        })
    end
    local gate = not self.gateSpool and self:gateInRange()
    if gate and not self.docked then
        local gl = levels[gate.destination.hostility] or levels[1]
        table.insert(lines, {
            text = string.format("J: jump to %s (%s)", gate.destination.name, gl.name),
            color = { 0.6, 0.9, 1.0 },
        })
    end
    if self.course and #self.course > 0 then
        local names = {}
        for _, id in ipairs(self.course) do table.insert(names, self.galaxy.systems[id].name) end
        table.insert(lines, { text = "Course: " .. table.concat(names, " > "), color = { 0.6, 0.9, 1.0 } })
    end
    for _, message in ipairs(self.messages or {}) do
        table.insert(centre, { text = message.text, color = message.color, alpha = math.min(1, message.time) })
    end
    -- Fixed non-overlapping vertical zones in the centre column:
    --   1. Center navigation circle radial HUD (Shield left, Hull right, Speed bottom)
    --   2. Notifications / target box: strictly below the radial speed readout
    --   3. Bottom status lines: anchored just above the weapon/action bars
    local hudScale = math.max(0.7, math.min(1.3, h / 1080)) * GameState.ui.hudScale
    local weaponBar = self.playerBattery and self.playerBattery.mountIds and #self.playerBattery.mountIds > 0
    local lineStep = math.floor(20 * hudScale)
    local notifStep = math.floor(21 * hudScale)
    local barTop = h - (26 + 64 + 14 + (weaponBar and 72 or 0)) * hudScale

    -- Draw the radial flight HUD around the centre navigation circle
    local radialBottom = h * 0.5 + 70 * hudScale
    if self.playerShip and self.playerShip:isValid() and not self.docked and not self.playerDead then
        radialBottom = self:drawRadialFlightHud(w, h, font, hudScale)
    end

    local notifMinTop = radialBottom + 10 * hudScale
    local bottom = barTop

    -- Cap bottom status lines so they never push up into the notification zone
    local maxStatusLines = math.min(#lines, math.max(0, math.floor((bottom - notifMinTop - 44 * hudScale) / math.max(1, lineStep))))
    local statusStart = #lines - maxStatusLines + 1
    local top = bottom - maxStatusLines * lineStep
    for i = 1, maxStatusLines do
        local line = lines[statusStart + i - 1]
        DrawEx.TextAlpha(font, line.text, 14, 0, top + (i - 1) * lineStep, w, lineStep - 2,
            line.color[1], line.color[2], line.color[3], 0.9 * (line.alpha or 1), 0.5, 0.5)
    end

    -- Notifications & target info: strictly inside [notifMinTop, top - 10*s]
    local notifMaxBottom = top - 10 * hudScale
    local availNotifH = notifMaxBottom - notifMinTop
    if #centre > 0 and availNotifH >= notifStep then
        local maxNotifs = math.max(1, math.min(#centre, math.floor(availNotifH / math.max(1, notifStep))))
        local notifStart = #centre - maxNotifs + 1
        local boxH = maxNotifs * notifStep + math.floor(10 * hudScale)
        local boxW = math.min(w * 0.46, 560 * hudScale)
        local boxX = (w - boxW) * 0.5
        local boxY = notifMinTop
        DrawEx.SimpleRect(boxX, boxY, boxW, boxH, Color(0.02, 0.04, 0.07, 0.56))
        DrawEx.SimpleBorder(1, boxX, boxY, boxW, boxH, Color(0.20, 0.30, 0.42, 0.35))
        for i = 1, maxNotifs do
            local line = centre[notifStart + i - 1]
            DrawEx.TextAlpha(font, line.text, 15, boxX, boxY + 5 * hudScale + (i - 1) * notifStep,
                boxW, notifStep - 2, line.color[1], line.color[2], line.color[3],
                0.95 * (line.alpha or 1), 0.5, 0.5)
        end
    end

    -- Signatures: the nearest few marked on screen, or at its edge
    if self:isTravelGame() and not self.docked then self:drawSignatureMarkers(w, h, font) end
    -- What is being hunted: guides round the reticle pointing the way
    if self:isTravelGame() and not self.docked and not self.playerDead then self:drawRadialGuides(w, h, font) end

    -- The virtual stick (shipFlight.chaseSteering = "virtual"): where the
    -- mouse has the stick, about the centre, and the dead zone round it
    if self.player and self.player:isPiloting() and not self.player.mouseSteeringOff
        and (Config.game.shipFlight.chaseSteering or "virtual") == "virtual"
        and not require("Modules.Cameras.FreeLook").held
        and not AutoPilotSystem:isActive(self.playerShip) then
        local sx, sy, dead = ShipFlightSystem:stick(self.playerShip)
        local radius = h * (Config.game.shipFlight.stickRadius or 0.22)
        local cx, cy = w / 2, h / 2
        DrawEx.Ring(cx, cy, math.max(4, dead * radius), { r = 0.6, g = 0.85, b = 1.0, a = 0.35 }, false)
        DrawEx.Ring(cx, cy, radius, { r = 0.6, g = 0.85, b = 1.0, a = 0.10 }, false)
        local live = math.sqrt(sx * sx + sy * sy) >= dead
        local px, py = cx + sx * radius, cy - sy * radius
        if live then
            DrawEx.Line(cx, cy, px, py, { r = 0.6, g = 0.85, b = 1.0, a = 0.30 }, false)
        end
        DrawEx.Point(px, py, 5, live and { r = 0.5, g = 1.0, b = 0.75, a = 0.9 }
            or { r = 0.6, g = 0.85, b = 1.0, a = 0.6 })
    end

    -- Credits, the hold and the standings are in their windows (I, U, Y);
    -- the modules are on the action bar
end

--- Draw a smooth segmented radial arc from `a0` to `a1` (radians, screen Y down).
local function drawArc(cx, cy, r, a0, a1, width, color, segs)
    segs = segs or 20
    local prevX = cx + math.cos(a0) * r
    local prevY = cy + math.sin(a0) * r
    for i = 1, segs do
        local a = a0 + (a1 - a0) * (i / segs)
        local nx = cx + math.cos(a) * r
        local ny = cy + math.sin(a) * r
        DrawEx.SimpleLine(prevX, prevY, nx, ny, color, width)
        prevX, prevY = nx, ny
    end
end

--- Radial flight HUD wrapped around the centre navigation circle:
---   * Left arc:   SHIELD (fills bottom -> top, cyan)
---   * Right arc:  HULL   (fills bottom -> top, green -> amber -> red)
---   * Bottom arc: SPEED  (fills left -> right, blue -> cyan boost -> white warp)
--- Returns the bottom Y coordinate below the speed readout so notifications
--- below never overlap.
function Meridian:drawRadialFlightHud(w, h, font, s)
    local ship = self.playerShip
    local R = h * (Config.game.shipFlight.stickRadius or 0.22)
    local cx = w * 0.5
    local cy = h * 0.5
    local stroke = math.max(3, 5 * s)
    local trough = Color(0.08, 0.13, 0.20, 0.45)
    local rad = math.rad

    -- Shield (left arc: 150 deg -> 210 deg, fills upward)
    local defense = ship:get(ConstructComponents.Defense)
    local maxSh = defense and defense:getMaxShield() or 0
    local curSh = defense and defense:getCurrentShield() or 0
    local shFrac = maxSh > 0 and math.max(0, math.min(1, curSh / maxSh)) or 0
    drawArc(cx, cy, R, rad(150), rad(210), stroke + 2, trough, 24)
    if shFrac > 0.005 then
        drawArc(cx, cy, R, rad(150), rad(150 + 60 * shFrac), stroke, Color(0.31, 0.82, 0.91, 0.90), 24)
    end
    local shPct = maxSh > 0 and string.format("%d%%", math.floor(shFrac * 100 + 0.5)) or "—"
    DrawEx.TextAlpha(font, "SHD " .. shPct, math.floor(12 * s), cx - R - 88 * s, cy - 8 * s, 74 * s, 16 * s,
        0.38, 0.86, 0.95, 0.88, 1.0, 0.5)

    -- Hull (right arc: 30 deg -> -30 deg, fills upward)
    local health = ship:get(CoreComponents.Health)
    local maxHu = health and health:getMaxHealth() or 1
    local curHu = health and math.max(0, health:getCurrentHealth()) or 0
    local huFrac = maxHu > 0 and math.max(0, math.min(1, curHu / maxHu)) or 0
    local huCol = huFrac < 0.25 and Color(1.00, 0.36, 0.30, 0.92)
        or (huFrac < 0.50 and Color(0.95, 0.66, 0.23, 0.92) or Color(0.36, 0.84, 0.54, 0.90))
    drawArc(cx, cy, R, rad(30), rad(-30), stroke + 2, trough, 24)
    if huFrac > 0.005 then
        drawArc(cx, cy, R, rad(30), rad(30 - 60 * huFrac), stroke, huCol, 24)
    end
    local huPct = string.format("%d%%", math.floor(huFrac * 100 + 0.5))
    DrawEx.TextAlpha(font, "HULL " .. huPct, math.floor(12 * s), cx + R + 14 * s, cy - 8 * s, 78 * s, 16 * s,
        huCol.r, huCol.g, huCol.b, 0.88, 0.0, 0.5)

    -- Speed (bottom arc: 118 deg -> 62 deg, fills left -> right)
    local speed = ShipFlightSystem:getSpeed(ship) or 0
    local drive = ship:get(ConstructComponents.TravelDrive)
    local dState = drive and drive:getState() or "idle"
    local travel = dState == "active" or dState == "decelerating"
    local maxV = Config.game.shipFlight.maxSpeedGame or 1
    local boostV = maxV * 3
    local topV = math.max(maxV * GravityWellSystem:getMaxDriveSpeed(), boostV * 1.001)
    local spFrac
    if speed <= maxV then
        spFrac = 0.6 * (speed / math.max(1e-6, maxV))
    elseif speed <= boostV then
        spFrac = 0.6 + 0.2 * ((speed - maxV) / math.max(1e-6, boostV - maxV))
    else
        spFrac = 0.8 + 0.2 * math.max(0, math.min(1, math.log(speed / boostV) / math.log(topV / boostV)))
    end
    spFrac = math.max(0, math.min(1, spFrac))
    local boosting = not travel and speed > maxV * 1.05
    local spCol = travel and Color(0.94, 0.97, 1.00, 0.95)
        or (boosting and Color(0.35, 0.92, 1.00, 0.95) or Color(0.45, 0.72, 1.00, 0.90))
    drawArc(cx, cy, R, rad(118), rad(62), stroke + 2, trough, 22)
    if spFrac > 0.005 then
        drawArc(cx, cy, R, rad(118), rad(118 - 56 * spFrac), stroke, spCol, 22)
    end

    -- Speed readout neatly below the bottom arc
    local speedY = cy + R + 8 * s
    local speedTxt = UniverseScaleConfig:formatSpeed(speed)
    if travel or boosting then
        speedTxt = speedTxt .. (travel and "  WARP" or "  BOOST")
    end
    DrawEx.TextAlpha(font, speedTxt, math.floor(13 * s), cx - 80 * s, speedY, 160 * s, 16 * s,
        spCol.r, spCol.g, spCol.b, 0.92, 0.5, 0.5)

    return speedY + 20 * s
end

---@param data EventData
function Meridian:onRender(data)
    -- A build under way: the scene is half made (no player controller yet,
    -- say), so only the loading screen over it
    if self.buildTask then
        self:immediateUI(function()
            Gui:draw()
            LoadingScreen.draw()
        end)
        return
    end
    if not self.playerShip then
        -- Menu phase: the background star system renders through the modern
        -- core first; the HmGui pages draw on top via Gui:draw below.
        if self.menuWorld then
            self:updateMenuCamera(data:deltaTime())
            CelestialLightingSystem:update(self.starEntity)
            RenderCoreSystem:render(data)
        end
        self:immediateUI(function()
            Gui:draw()
            LoadingScreen.draw()
        end)
        return
    end

    CelestialLightingSystem:update(self.starEntity)
    if self.jumpFade then
        self.jumpFade = self.jumpFade - data:deltaTime()
        if self.jumpFade <= 0 then self.jumpFade = nil end
    end
    for i = #(self.messages or {}), 1, -1 do
        local message = self.messages[i]
        message.time = message.time - data:deltaTime()
        if message.time <= 0 then table.remove(self.messages, i) end
    end
    if self.systemBanner and not self.jump then
        self.systemBanner = self.systemBanner - data:deltaTime()
        if self.systemBanner <= 0 then self.systemBanner = nil end
    end

    -- The HUD text (In_Game view) hides with the HUD toggle and in the 3D map.
    UIViewInGame:setHudShown(not self.hudHidden and self.mapMode ~= 2)

    if self.docked and self.mapMode == 0 then
        -- Docked: the station screen is the whole picture. Nothing of the
        -- world is drawn (the scene, its flares, the names over ships and
        -- planets, the navigation lines), so none of it shows through or
        -- pokes out over the screen; the world goes on underneath.
        self:immediateUI(function()
            Gui:draw()
            LoadingScreen.draw()
        end)
    elseif self.mapMode == 2 then
        SystemMap3D:collectEntities(self.map3DState, self.universe, self.playerShip, self:mapNpcs())
        SystemMap3D:render(self.map3DState, data)

        self:immediateUI(function()
            -- The flare goes under the HUD and the pause menu
            LensFlareSystem:draw(self.starEntity, self.labeledEntities)
            Gui:draw()
            SystemMap3D:renderOverlay(self.map3DState, 0, 0, Window:width(), Window:height())
            self:drawMapFrame()
            LoadingScreen.draw()
        end)
    else
        RenderCoreSystem:render(data)

        self:immediateUI(function()
            -- The flares go under the HUD and the pause menu
            LensFlareSystem:draw(self.starEntity, self.labeledEntities)
            ExplosionEffectSystem:drawFlares()
            Gui:draw()
            -- These draw after Gui:draw, so they'd sit on top of the pause menu
            -- and the Controls screen: hide them while those are open.
            local showHud = not self.hudHidden and not self.pauseMenuOpen
            -- Name labels next to planets, stations and the nearest asteroids:
            -- the Show HUD Indicator Names setting.
            local showLabels = showHud and GameState.ui.showIndicatorNames
            if showLabels then
                WorldLabelRenderSystem:draw(self.labeledEntities)
            end

            local spawned = AsteroidFieldSystem:getSpawnedEntities()
            if #spawned > 0 and showLabels then
                local eye = CameraManager:getEye()
                if eye then
                    for _, aInfo in ipairs(spawned) do
                        aInfo._dist = (aInfo.pos.x - eye.x)^2 + (aInfo.pos.z - eye.z)^2
                    end
                    table.sort(spawned, function(a, b) return a._dist < b._dist end)
                end
                local asteroidLabels = {}
                for i = 1, math.min(10, #spawned) do
                    table.insert(asteroidLabels, {
                        entity = spawned[i].entity,
                        label = spawned[i].label,
                    })
                end
                WorldLabelRenderSystem:draw(asteroidLabels, 20000)
            end

            self:drawNavigation()
            if self.mapMode == 3 then
                GalaxyMap:draw(self.galaxyMapState, 0, 0, Window:width(), Window:height())
            end

            if self.mapMode == 1 then
                local ap = self.playerShip:get(ConstructComponents.AutoPilot)
                if ap and ap:isActive() then
                    local tPos = ap:getTargetPos()
                    local tEnt = ap:getTargetEntity()
                    if tEnt then
                        local tRb = tEnt:get(PhysicsComponents.RigidBody)
                        if tRb and tRb:getRigidBody() then tPos = tRb:getRigidBody():getPos() end
                    end
                    self.mapState.autopilotTargetPos = tPos
                    self.mapState.autopilotPos = ap.interceptPos or tPos
                else
                    self.mapState.autopilotPos = nil
                    self.mapState.autopilotTargetPos = nil
                end
                SystemMap:collectEntities(self.mapState, self.universe, self.playerShip, self:mapNpcs())
                SystemMap:draw(self.mapState, 0, 0, Window:width(), Window:height())
            end
            self:drawMapFrame()
            LoadingScreen.draw()
        end)
    end
end

---@param data EventData
function Meridian:onInput(data)
    -- The flow and the flags it stands for agree (logged once if not; not
    -- mid-build, when the flags are half set)
    if self.flow and not self.buildTask then self.flow:check(self) end
    -- A build under way (a new game, a load, a jump): its next stage, and
    -- nothing else meanwhile
    if self.buildTask then
        self:stepBuild()
        return
    end
    -- A load waits a few frames between the old scene going and the saved one
    -- being built (loadGame); nothing else happens meanwhile
    if self.pendingLoad then
        self.pendingLoad.frames = self.pendingLoad.frames - 1
        if self.pendingLoad.frames <= 0 and LoadingScreen.ready() then self:finishLoadGame() end
        return
    end
    -- A new game from the menu: built once its loading screen has been seen
    if self.pendingStart then
        self.pendingStart.frames = self.pendingStart.frames - 1
        if self.pendingStart.frames <= 0 and LoadingScreen.ready() then
            local pending = self.pendingStart
            self.pendingStart = nil
            self:runBuild(function()
                self:startGame(pending.seed, pending.scenario)
                LoadingScreen.finish()
            end)
        end
        return
    end

    if self:handleAppInput() then return end

    -- Regenerate waits a few frames between tearing down and building
    if self.rebuildInFrames then
        self.rebuildInFrames = self.rebuildInFrames - 1
        if self.rebuildInFrames <= 0 then
            self.rebuildInFrames = nil
            self:finishRegenerate()
        end
    end

    if self.jump then
        self.jump.frames = self.jump.frames - 1
        if self.jump.frames <= 0 and LoadingScreen.ready() and not self.buildTask then
            self:runBuild(function()
                self:finishJump()
                LoadingScreen.finish()
            end)
        end
        return
    end

    if not self.playerShip then return end
    local dt = data:deltaTime()

    -- Escape first puts away what is open (dismissOpenUI), then toggles the
    -- pause menu (Return to Game / Controls / Back to Main Menu / Exit); from
    -- the Controls screen it goes back to the pause menu.
    if Input:isPressed(ApplicationBindings.Escape) then
        if self.controlsOpen then
            self:closeControls()
        elseif self.settingsOpen then
            -- Back, asking about unsaved changes first
            require("UI.HmGui.Views.MainMenu.Settings").back()
        elseif self.saveSlotsMode then
            self:closeSaveSlots()
        elseif self.mapMode ~= 0 and not self.pauseMenuOpen then
            self:closeMap()
        elseif self.pauseMenuOpen then
            self:closePauseMenu()
        elseif not self:dismissOpenUI() then
            -- Nothing open to put away: the game menu
            self:openPauseMenu()
        end
    end
    if self.pauseMenuOpen then return end
    -- Typing in a field (an order's units): the keys are the field's
    if Gui:hasActiveInput() then return end
    -- ~: the debug menu
    if Input:isPressed(Button.KeyboardBackquote) then self:toggleDebugMenu() end
    -- The ship lost: nothing but the camera (and the death screen's buttons)
    if self.playerDead then return end

    GeneralActions.CycleMapMode:update(dt)
    GeneralActions.AutoPilotToggle:update(dt)
    GeneralActions.OrbitTarget:update(dt)
    GeneralActions.OrbitHold:update(dt)
    GeneralActions.Regenerate:update(dt)
    GeneralActions.ReloadShaders:update(dt)
    GeneralActions.Jump:update(dt)
    GeneralActions.Dock:update(dt)
    GeneralActions.Cloak:update(dt)
    GeneralActions.Overview:update(dt)
    GeneralActions.Inventory:update(dt)
    GeneralActions.Character:update(dt)
    GeneralActions.Standings:update(dt)
    GeneralActions.MessageLog:update(dt)
    GeneralActions.TargetNearest:update(dt)
    GeneralActions.QuickSave:update(dt)
    GeneralActions.QuickLoad:update(dt)
    for slot, binding in ipairs({ GeneralActions.Module1, GeneralActions.Module2,
                                  GeneralActions.Module3, GeneralActions.Module4,
                                  GeneralActions.Module5, GeneralActions.Module6,
                                  GeneralActions.Module7, GeneralActions.Module8 }) do
        binding:update(dt)
        if binding:isPressed() and not self.docked then
            self:useAction(slot)
        end
    end

    if GeneralActions.CycleMapMode:isPressed() then
        -- 2D map, 3D map, then the galaxy map when there is a galaxy
        self:setMapMode((self.mapMode + 1) % (self.galaxy and 4 or 3))
    elseif self.mapMode ~= 0 and Input:mouse():isPressed(MouseControl.Left) then
        -- A click on a tab of the map's top bar opens that map
        local pos = Input:mouse():position()
        local tab = MapFrame.tabAt(pos.x, pos.y)
        if tab and tab ~= self.mapMode then self:setMapMode(tab) end
    end

    if self.mapClosedFrame and self.mapMode == 0 then
        self.mapClosedFrame = false
        self.player:setMode(self.player:getMode())
    end

    -- The jump drive charges with a map open too (it is set from the galaxy map)
    self:updateJumpDrive(dt)

    if self.mapMode > 0 then
        local ctrl = self.player:getActiveController()
        if ctrl and ctrl:isEnabled() then ctrl:disable() end
        self.player:setInputBlocked(true)

        if self.mapMode == 3 then
            GalaxyMap:updateInput(self.galaxyMapState, dt)

            -- J: the jump drive to the selected system
            if GeneralActions.Jump:isPressed() and self.galaxyMapState.selectedId then
                self:engageJumpDrive(self.galaxyMapState.selectedId)
            end
            local route = self.galaxyMapState.route
            if GeneralActions.AutoPilotToggle:isPressed() and route and #route > 0 then
                self:setCourse(route)
                self.mapMode = 0
                self.galaxyMapState.enabled = false
                self.mapClosedFrame = true
            end
        elseif self.mapMode == 1 then
            SystemMap:updateInput(self.mapState, dt)

            if GeneralActions.AutoPilotToggle:isPressed() and self.mapState.selected then
                local sel = self.mapState.selected
                if sel.clickPos then
                    local parentEnt = sel._parentEntity
                    local localX = sel._clickLocalX
                    local localZ = sel._clickLocalZ
                    AutoPilotSystem:engagePosition(self.playerShip, sel.clickPos, nil, parentEnt, localX, localZ)
                else
                    AutoPilotSystem:engageEntity(self.playerShip, sel.entity)
                end
                self.mapMode = 0
                self.mapState.enabled = false
                self.mapClosedFrame = true
            end
        else
            SystemMap3D:updateInput(self.map3DState, dt)

            if GeneralActions.AutoPilotToggle:isPressed() and self.map3DState.selected then
                AutoPilotSystem:engageEntity(self.playerShip, self.map3DState.selected.entity)
                self.mapMode = 0
                self.map3DState.enabled = false
                SystemMap3D:deactivate(self.map3DState)
                self.mapClosedFrame = true
            end
        end
        return
    else
        self.player:setInputBlocked(false)
    end

    if GeneralActions.AutoPilotToggle:isPressed() then
        if AutoPilotSystem:isActive(self.playerShip) then
            AutoPilotSystem:disengage(self.playerShip)
            self.course = nil -- cancelling the autopilot cancels the course
        end
    end

    if GeneralActions.OrbitTarget:isPressed() and not self.docked and self.mapMode == 0 and self.playerShip then
        self.holdOrbitActive = false
        if AutoPilotSystem:isOrbiting(self.playerShip) then
            AutoPilotSystem:disengage(self.playerShip)
            self:notify("Orbit disengaged.", { 0.75, 0.85, 1.0 })
        elseif self.target and self.target:isValid() then
            self.course = nil
            self.pendingDock = nil
            local opt = AutoPilotSystem:optimalOrbitRange(self.playerShip, self.target, self.playerBattery)
            AutoPilotSystem:engageOrbit(self.playerShip, self.target, opt)
            self:notify(string.format("Orbiting target at %s (O or N to cancel).",
                UniverseScaleConfig:formatDistance(opt)), { 0.51, 0.92, 1.0 })
        else
            self:notify("Lock a target first to orbit it.", { 1.0, 0.75, 0.35 })
        end
    end

    -- Hold V to orbit locked target at optimal weapon range; release to resume manual flight
    if not self.docked and self.mapMode == 0 and self.playerShip then
        if GeneralActions.OrbitHold:isDown() then
            if self.target and self.target:isValid() then
                local ap = self.playerShip:get(ConstructComponents.AutoPilot)
                if not self.holdOrbitActive or not AutoPilotSystem:isOrbiting(self.playerShip)
                    or (ap and ap:getTargetEntity() ~= self.target) then
                    self.course = nil
                    self.pendingDock = nil
                    local opt = AutoPilotSystem:optimalOrbitRange(self.playerShip, self.target, self.playerBattery)
                    AutoPilotSystem:engageOrbit(self.playerShip, self.target, opt)
                    self.holdOrbitActive = true
                end
            elseif GeneralActions.OrbitHold:isPressed() then
                self:notify("Lock a target first (Tab or click) to orbit it.", { 1.0, 0.75, 0.35 })
            end
        elseif self.holdOrbitActive then
            self.holdOrbitActive = false
            if AutoPilotSystem:isOrbiting(self.playerShip) then
                AutoPilotSystem:disengage(self.playerShip)
            end
        end
    elseif self.holdOrbitActive then
        self.holdOrbitActive = false
    end

    if GeneralActions.Jump:isPressed() and not self.docked and self.mapMode == 0 and not self.gateSpool then
        local gate = self:gateInRange()
        if gate then
            if self:slowEnoughForGate() then
                self:spoolGate(gate)
            else
                self:notify("Too fast for the gate: drop out of warp speed and slow down.", { 1.0, 0.75, 0.35 })
            end
        end
    end

    for _, w in ipairs({ { GeneralActions.Inventory, "inventory" }, { GeneralActions.Character, "character" },
                         { GeneralActions.Standings, "standings" } }) do
        if w[1]:isPressed() and self:overviewAvailable() and self:isTravelGame() then self:toggleWindow(w[2]) end
    end

    if GeneralActions.Overview:isPressed() and self:overviewAvailable() then
        self:setOverview(not self.overviewShown)
    end

    if GeneralActions.MessageLog:isPressed() and not self.docked and self.mapMode == 0 and self:isTravelGame() then
        require("UI.HmGui.Views.Gameplay.MessageLogPanel").toggle()
    end

    if GeneralActions.TargetNearest:isPressed() and self:isTravelGame() and not self.docked then
        self:targetNearestHostile()
    end

    -- F4 quicksaves, Ctrl+F4 quickloads (checked first: F4 alone is down too)
    local ctrl = Input:isDown(Button.KeyboardControlLeft) or Input:isDown(Button.KeyboardControlRight)
    if GeneralActions.QuickLoad:isPressed() then
        self:loadGame("quicksave")
        return
    elseif GeneralActions.QuickSave:isPressed() and not ctrl then
        self:saveGame("quicksave")
    end

    if GeneralActions.Dock:isPressed() and self:isTravelGame() then
        if self.docked then
            self:undockPlayer()
        else
            local dock, refused = self:dockInRange()
            if dock then
                self:dockPlayer(dock)
                self:autosave()
            elseif refused then
                self:notify(self:dockRefusal(refused) or "Docking refused.", { 1.0, 0.4, 0.3 })
            end
        end
    end

    if GeneralActions.Hail:isPressed() and self:isTravelGame() and not self.docked then
        self:hailTarget()
    end

    if GeneralActions.Cloak:isPressed() and self:isTravelGame() then
        if self.cloak.active then
            self:setCloak(false)
        elseif self.cloak.charge < Config.game.cloak.minCharge then
            self:notify("Cloak still charging.", { 0.7, 0.7, 1.0 })
        else
            self:setCloak(true)
        end
    end

    if self.scenario.onInput then
        self.scenario.onInput(self, dt)
    end

    if GeneralActions.Regenerate:isPressed() then
        self:regenerateScenario()
    end

    if GeneralActions.ReloadShaders:isPressed() then
        local Material = require("Shared.Rendering.Material")
        Cache.ReloadShaders()
        Material.ReloadAll()
    end
end

---@param data EventData
function Meridian:onStateSim(data)
    if not self.playerShip or self.jump or self.buildTask then return end
    local dt = data:deltaTime()

    -- Static star system: skip orbital motion so bodies stay at their
    -- generated positions (deterministic scene while orbital mechanics
    -- are still being developed). Asteroid fields still follow parents.
    -- Every step of the sim is its own profiler scope (F10, or the stats
    -- server's /profile.json): the gameplay scripts are the main thread's
    -- largest cost, and without these the whole frame reads as one block.
    if not self.staticStarSystem then
        Profiler.Begin('Sim.Orbits')
        OrbitalSystem:update(self.orbiters, dt, self.followers)
        Profiler.End()
    end
    Profiler.Begin('Sim.AsteroidFields')
    AsteroidFieldSystem:updatePositions()
    Profiler.End()
    Profiler.Begin('Sim.GravityWells')
    GravityWellSystem:update(dt, self.playerShip)
    Profiler.End()
    Profiler.Begin('Sim.AsteroidSpawns')
    AsteroidFieldSystem:update(dt, self.beltEntities, self.world, self.playerShip)
    Profiler.End()
    Profiler.Begin('Sim.MapTrails')
    SystemMap3D:updateTrails(self.map3DState, dt)
    Profiler.End()

    MemoryReporter:update(dt)

    Profiler.Begin('Sim.Player')
    self:checkPlayerDeath(dt)
    self.player:update(dt)
    self:updateCloak(dt)
    self:syncActionBar()
    self:updateSensors(dt)
    self:updateMining(dt)
    self:updateSalvage(dt)
    self:updateResourceHarvesting(dt)
    if not self.playerDead then AbilitySystem:update(self.playerShip, dt) end
    self:updateRevenge(dt)
    self:updateWanted(dt)
    StolenGoods:update(self.simTime or 0)
    self:updateScans(dt)
    -- Contracts run out; targets elsewhere may move on
    for _, m in ipairs(BountyBoard:update(self, dt)) do self:notify(m.text, m.color) end
    -- Station contracts run out; escorted traders keep pace and get ambushed
    for _, m in ipairs(ContractBoard:update(self, dt)) do self:notify(m.text, m.color) end
    self:updateEscorts(dt)
    self:updateMarks()
    self:updateHideouts()
    -- A ship the refit screen asked for: the rebuild happens here, not inside
    -- the screen's own draw
    self:processShipChange()
    -- The overview: its list, the cursor it holds, and what it set going
    self:updateOverview(dt)
    self.simTime = (self.simTime or 0) + dt
    -- News: market events start and end; one here re-prices the stations
    for _, m in ipairs(MarketEvents:update(self, self.simTime)) do self:notify(m.text, m.color) end
    if MarketEvents.liveChanged then
        MarketEvents.liveChanged = nil
        for _, d in ipairs(self.npcs and self.npcs.places and self.npcs.places.docks or {}) do
            if d.entity and d.entity:isValid() then d.entity.marketRefreshedAt = nil end
        end
    end
    -- The other systems' markets, in the background
    GalaxyEconomy:update(dt, self.simTime, self.currentSystemId or 1)
    -- Dynamic procedural soundtrack reacts to combat, warp, docking and system mood
    MusicDirector:update(self, dt)
    -- The player's shields recharge (DefenseComponent:update had no caller)
    local playerDefense = self.playerShip:get(ConstructComponents.Defense)
    if playerDefense and not self.docked and not self.playerDead then playerDefense:update(dt) end
    -- Debug: nothing hurts the ship
    if self.debugGod then self:debugRepair() end
    Profiler.End()
    -- NPC ships fly (kinematic) before the physics step, like scenario things
    Profiler.Begin('Sim.NPCs')
    self.npcs:update(dt)
    self:updateOutpostDefenses(dt)
    self:updatePlayerForces(dt)
    self:updateLoot(dt)
    Profiler.End()
    -- The stations' factory floors, and the goods they cannot make arriving
    Profiler.Begin('Sim.Economy')
    ProductionSystem:update(self.stations or {}, dt)
    self:updatePlayerFactories(dt)
    StationTradeSystem:update(self.stations or {}, dt)
    -- Ships lost here being built again out of the stations' stock
    for _, order in ipairs(Attrition:update(dt)) do
        if order.role == "security" and not order.shippedIn then
            self:notify(string.format("%s has rebuilt a patrol ship from local parts", self:contactName(order.station)),
                { 0.6, 0.9, 1.0 })
        end
    end
    -- The books: lapsed orders go, and the stations re-post theirs as their
    -- stock moves
    local stations, keys = self:marketStations()
    MarketSystem:update(stations, keys, dt, self.simTime or 0)
    PriceHistory:update(self, dt, self.simTime or 0)
    self.marketIntelTimer = (self.marketIntelTimer or 0) - dt
    if self.marketIntelTimer <= 0 then
        self.marketIntelTimer = Config.game.market.refreshInterval
        self:recordMarketIntel()
    end
    Profiler.End()
    if self.scenario.update then
        Profiler.Begin('Sim.Scenario')
        self.scenario.update(self, dt)
        Profiler.End()
    end
    -- Weapons: targets and turrets before the physics step, AI, aim and
    -- firing right after it (shots in flight: onStatePostSim)
    Profiler.Begin('Sim.Weapons.PreUpdate')
    self.weaponCombat:preUpdate(dt)
    Profiler.End()
    Profiler.Begin('Sim.Physics')
    self.world:update(dt)
    Profiler.End()
    self:updateJumps(dt)
    if self.jump then return end -- the scene (and the scenario) just went
    Profiler.Begin('Sim.Weapons.Turrets')
    self.weaponCombat:syncTurrets()
    Profiler.End()
    Profiler.Begin('Sim.Weapons.Update')
    self.weaponCombat:update(dt)
    Profiler.End()
    if self.scenario.postUpdate then
        Profiler.Begin('Sim.Scenario.Post')
        self.scenario.postUpdate(self, dt)
        Profiler.End()
    end
end

---@param data EventData
function Meridian:onStatePostSim(data)
    if not self.playerShip or self.jump or self.buildTask then return end
    -- Projectiles, beams, expired effect lights
    Profiler.Begin('Sim.Weapons.PostUpdate')
    self.weaponCombat:postUpdate(data:deltaTime())
    Profiler.End()
    -- Explosions age, and go when they are done
    Profiler.Begin('Sim.Explosions')
    ExplosionEffectSystem:update(data:deltaTime())
    Profiler.End()
    -- Engine plumes: every ship's, by how hard it is pushing (after the
    -- step, so they sit where the ships ended up)
    Profiler.Begin('Sim.EnginePlumes')
    local ships = self.plumeShips or {}
    self.plumeShips = ships
    local n = 0
    if not self.docked and not self.playerDead then
        n = n + 1
        ships[n] = ships[n] or {}
        ships[n].entity, ships[n].team = self.playerShip, Factions.Player
    end
    for _, record in ipairs(self.npcs and self.npcs.records or {}) do
        if record.entity and not record.dead and not record.removed then
            n = n + 1
            ships[n] = ships[n] or {}
            ships[n].entity, ships[n].team = record.entity, record.faction
        end
    end
    for i = #ships, n + 1, -1 do ships[i] = nil end
    EnginePlumeSystem:update(data:deltaTime(), ships)
    Profiler.End()
end

--- Regenerate (B): what the scenario does for it, or by default a new seed
--- and everything built again.
function Meridian:regenerateScenario()
    if self.scenario.regenerate then
        self.scenario.regenerate(self)
    else
        self.seed = self.rng:get31()
        self:regenerate()
    end
end

--- Build the star system, the player's ship, the stations and the scenario's
--- things again from `self.seed` (Regenerate picks a new seed first).
---
--- The old scene goes now and the new one comes a few frames later: the GPU
--- frees the old scene's textures only once the frames that drew them are
--- done, and building at once would need room for both (a Standard Solar
--- System alone takes about 4 GB).
function Meridian:regenerate()
    if not self.flow:to(Phase.Rebuilding, "regenerate") then return end
    self:destroyScene()
    UIViewInGame:setPlayer(nil) -- no ship for the HUD meanwhile
    self.rebuildInFrames = REBUILD_DELAY_FRAMES
end

--- The second half of `regenerate`: build the scene again.
function Meridian:finishRegenerate()
    self.rng = RNG.Create(self.seed)
    self:resetGalaxy()
    self:buildScene()
    self.flow:to(Phase.InSystem, "rebuilt")
    self.player:setShip(self.playerShip)
    UIViewInGame:setPlayer(self.player)
    self:setupScenario()
    self:collectSceneSystems()
end

function Meridian:soundOn()
    GameState.audio.soundEnabled = true
    MusicPlayer:setVolume(MusicPlayer.lastVolume)
end

function Meridian:soundOff()
    GameState.audio.soundEnabled = false
    MusicPlayer:setVolume(0)
end

--* any operations we want to do before exiting the game
function Meridian:exit()
    -- Update Session vars ; temporary until we have a save state
    GameState.player.startupCamera = GameState.player.currentCamera
    -- Write player-specific game variables to preserve them across gameplay sessions
    InitFiles:writeUserInits()

    Engine:exit()
end

return Meridian
