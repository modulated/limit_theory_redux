-- Station Showcase: a generated station next to the player's ship. The camera
-- starts orbiting it; Regenerate (B) builds a new one. (Was the StationTest
-- state.)

local StationGenerator = require("Modules.Constructs.Managers.Generators.StationGenerator")
local PhysicsComponents = require("Modules.Physics.Components")
local Helpers = require("Config.Scenarios.Helpers")

local STATION_SCALE = 0.3 -- the game's stations (about 3 km)
local ARCHETYPES = {
    { id = "tradeHub", label = "Trade Hub" },
    { id = "refinery", label = "Industrial Refinery" },
    { id = "shipyard", label = "Orbital Shipyard" },
    { id = "outpost",  label = "Frontier Outpost" },
    { id = "hideout",  label = "Pirate Hideout" },
}

local function spawnStation(game)
    local idx = game.scenarioData.archetypeIdx or 1
    local entry = ARCHETYPES[idx]
    local station = StationGenerator:createStation(game.rng:get31(), {
        archetype = entry.id,
        position = Position(0, 0, 0),
        scale = STATION_SCALE,
        isKinematic = true,
    })
    -- Placed once its size is known: three radii beyond the ship
    local radius = Helpers.radius(station)
    station:get(PhysicsComponents.RigidBody):getRigidBody():setPos(Helpers.outward(game, radius * 3))
    game:addSceneEntity(station, { label = entry.label, addBody = true })
    game.scenarioData.station = station
    game:setOrbitFocus(station, game:orbitDistances(radius))
end

return {
    name = "Station Showcase",
    description = "Generated stations up close; B cycles through all station archetypes.",
    stations = false,

    setup = function(game)
        game.scenarioData.archetypeIdx = 1
        spawnStation(game)
    end,

    regenerate = function(game)
        game:removeSceneEntity(game.scenarioData.station)
        game.scenarioData.archetypeIdx = (game.scenarioData.archetypeIdx or 1) % #ARCHETYPES + 1
        spawnStation(game)
    end,

    controls = {
        { keys = "B", action = "Next station archetype" },
    },

    overlayLines = function(game)
        local entry = ARCHETYPES[game.scenarioData.archetypeIdx or 1]
        return {
            "Station Showcase: " .. entry.label,
            "B: next station    C: camera / fly    Right mouse: orbit    Wheel: zoom",
        }
    end,
}
