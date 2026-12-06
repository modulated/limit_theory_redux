-- Scenarios: how a game starts. New Game lists them (in this order) and the
-- game state (Meridian) builds and runs the one picked: a star system from
-- a ruleset, the player's ship, the stations, and whatever the scenario adds.
-- After that it is the normal game: the player's ship and cameras, the HUD,
-- the pause menu, the maps.
--
-- The startup config loader skips this folder (like Rulesets): scenarios hold
-- code and are only loaded through this list.
--
-- A scenario is a table; every field is optional except `name`:
--
--   name         shown in the New Game list
--   description  one line under the list
--   ruleset      the star system (default: Rulesets.SinglePlanetWithBelt)
--   orbits       planets and moons move along their orbits (default: false)
--   stations     the stations near planets (default: true)
--   gates        the jump gates to the neighbouring star systems (default:
--                true; scenarios without stations get none either)
--   combat       the travel game's combat (default: true; scenarios without
--                stations get none either): NPC ships by the system's
--                hostility (Modules/NPC), and the player flies an armed
--                gunship
--   spawnShip(game)        where the player's ship starts: a Position, or nil
--                          for the default (next to the belt rock nearest the
--                          first planet)
--   setup(game)            spawns the scenario's own things; runs after the
--                          star system, the player's ship and the stations
--   update(game, dt)       each simulation step, before the physics step
--   postUpdate(game, dt)   each simulation step, after the physics step
--   onInput(game, dt)      the scenario's own keys (not while paused or in a map)
--   regenerate(game)       what Regenerate (B) does (default: a new seed, and
--                          everything is built again)
--   overlayLines(game)     the scenario's text (what it shows, its keys): a list
--                          of lines, shown by the HUD under its zone line;
--                          called every frame
--   hud          UI components the HUD draws with its own while the scenario
--                runs (each with its own `visible`); the scenario feeds them,
--                e.g. from `update`
--   controls     the scenario's own keys for the Controls screen (pause menu):
--                { { keys = "B", action = "New planet" }, ... }
--   teardown(game)         undo what setup changed outside the scene (things
--                          added with `game:addSceneEntity` are removed anyway)
--   start        what a new game starts with, each field optional (default:
--                Config.game.fitting and Config.game.economy):
--                { credits, hull (a hull name), weapons, modules (fitting
--                names), homeLevel (the first system's hostility level; 0
--                is Peaceful) }
--
-- `game` is the game state. What a scenario uses of it:
--   game.world, game.constructManager, game.seed, game.rng, game.universe,
--   game.planets, game.starEntity, game.starSystem, game.galaxy (the
--   systems and gate network, see Modules/Navigation), game.jumpGates,
--   game.playerShip, game.player (the
--   PlayerController), game.weaponCombat (runs armed ships: add a ship's
--   WeaponBattery with game.weaponCombat:addBattery(battery); it is cleared
--   with the scene), game.scenarioData (a table of the scenario's own, new
--   for every start), game:addSceneEntity(entity, label),
--   game:removeSceneEntity(entity), game:setOrbitFocus(entity, distances),
--   game:regenerate().

--- What a new game of a scenario starts with, in place of
--- Config.game.fitting/economy's defaults.
---@class ScenarioStart
---@field credits number|nil
---@field hull string|nil the hull's name
---@field weapons string[]|nil fitting names
---@field modules string[]|nil fitting names
---@field homeLevel integer|nil the home system's Config.game.hostility level

---@class Scenario
---@field id string the file name, set by this list
---@field name string
---@field description string|nil
---@field start ScenarioStart|nil
---@field ruleset Ruleset|nil
---@field orbits boolean|nil
---@field stations boolean|nil
---@field gates boolean|nil
---@field combat boolean|nil
---@field spawnShip (fun(game: Meridian): Position|nil)|nil where the player's ship starts (default: Meridian:defaultShipSpawn)
---@field setup fun(game: Meridian)|nil
---@field update fun(game: Meridian, dt: number)|nil
---@field postUpdate fun(game: Meridian, dt: number)|nil
---@field onInput fun(game: Meridian, dt: number)|nil
---@field regenerate fun(game: Meridian)|nil
---@field overlayLines (fun(game: Meridian): string[]|nil)|nil
---@field hud UIComponent[]|nil
---@field controls { keys: string, action: string }[]|nil
---@field teardown fun(game: Meridian)|nil

local ids = {
    "Sandbox",
    "SinglePlanetWithBelt",
    "StandardSolarSystem",
    "BinaryStarSystem",
    "TrinaryStarSystem",
    "WeaponTestbed",
    "ExplosionShowcase",
    "SensorTestbed",
    "SpeedFeelTest",
    "ShipShowcase",
    "StationShowcase",
    "JumpGateShowcase",
    "MoonShowcase",
    "PlanetShowcase",
    "PhysicsTest",
    "CameraTest",
}

---@class Scenarios: Scenario[]
---@field default Scenario
---@field find fun(id: string|nil): Scenario|nil
local Scenarios = {}
for i, id in ipairs(ids) do
    local scenario = require("Config.Scenarios." .. id)
    scenario.id = id
    Scenarios[i] = scenario
end

---The scenario New Game starts with, and the menu background's star system.
Scenarios.default = Scenarios[1]

---The scenario with this id (its file name), or nil.
---@param id string|nil
---@return Scenario|nil
function Scenarios.find(id)
    for _, scenario in ipairs(Scenarios) do
        if scenario.id == id then
            return scenario
        end
    end
    return nil
end

return Scenarios
