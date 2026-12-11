-- Ship Showcase: the player's own ship to look at. The camera starts orbiting
-- it; Regenerate (B) builds a new hull of the next type. C cycles the cameras
-- as always, so the hull can be flown too. (Was the ShipTest state.)

local Helpers = require("Config.Scenarios.Helpers")

-- Ship archetype, shipType, and scale index (into Config.game.shipHulls)
local HULLS = {
    { name = "Fighter / Solo",       shipType = Enums.ShipType.Fighter, hull = 1, archetype = "solo" },
    { name = "Small Gunship",        shipType = Enums.ShipType.Capital, hull = 2, archetype = "small" },
    { name = "Pirate Raider",        shipType = Enums.ShipType.Capital, hull = 2, archetype = "pirate" },
    { name = "Security Corvette",    shipType = Enums.ShipType.Capital, hull = 3, archetype = "security" },
    { name = "Assault Drone",         shipType = Enums.ShipType.Capital, hull = 1, archetype = "drone" },
    { name = "Industrial Miner",     shipType = Enums.ShipType.Basic,   hull = 3, archetype = "miner" },
    { name = "Cargo Freighter",      shipType = Enums.ShipType.Basic,   hull = 4, archetype = "trader" },
    { name = "Orbital Worker Tug",   shipType = Enums.ShipType.Basic,   hull = 2, archetype = "worker" },
    { name = "Medium Cruiser",       shipType = Enums.ShipType.Capital, hull = 4, archetype = "medium" },
    { name = "Large Battleship",     shipType = Enums.ShipType.Capital, hull = 5, archetype = "large" },
    { name = "Capital Dreadnought",  shipType = Enums.ShipType.Capital, hull = 6, archetype = "capital" },
    { name = "Defense Platform",     shipType = Enums.ShipType.Capital, hull = 5, archetype = "defensePlatform" },
}

local function focus(game)
    game:setOrbitFocus(game.playerShip, game:orbitDistances(Helpers.radius(game.playerShip)))
end

return {
    name = "Ship Showcase",
    description = "Your ship up close; B cycles through all placeholder ship archetypes.",

    setup = function(game)
        game.scenarioData.hull = 1 -- the game builds a fighter
        focus(game)
    end,

    regenerate = function(game)
        local data = game.scenarioData
        data.hull = data.hull % #HULLS + 1
        local hull = HULLS[data.hull]
        game:replacePlayerShip(hull.shipType, hull.hull, game.rng:get31(), hull.archetype)
        focus(game)
    end,

    controls = {
        { keys = "B", action = "Next ship archetype" },
    },

    overlayLines = function(game)
        return {
            "Ship Showcase: " .. HULLS[game.scenarioData.hull].name,
            "B: next hull    C: camera / fly    Right mouse: orbit    Wheel: zoom",
        }
    end,
}
