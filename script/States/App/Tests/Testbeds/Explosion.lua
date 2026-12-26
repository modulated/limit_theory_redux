-- Explosion testbed: starts the game straight into the Explosion Showcase
-- scenario (Config/Scenarios/ExplosionShowcase.lua), the ways
-- ships and stations go, next to the player's ship to look at and tune.
--
-- Launch: tools/testbeds/run.sh explosion (Windows: tools\testbeds\run.ps1 explosion)
--         (or: cargo run -- Testbeds/Explosion)
-- Camera: the orbit camera circles the hull; C switches to flying your
--         own ship (and back round to the orbit camera).
-- Keys:   . destroy it | numpad 5 next kind | numpad Enter loop on/off
--         numpad . freeze | numpad 6 (held) run on while frozen
--         numpad 0 whole again | F5 reload shaders
--         Escape pause menu
local Game = require('States.App.Meridian')

Game.autostartScenario = require('Config.Scenarios.Developer').get('ExplosionShowcase')
Game.autostartSeed = 1 -- the same scene every run

return Game
