-- The run Config.game.trade's numbers were set with (see the note above
-- `trade` in script/Config/General/GameConfig.lua): what mining, hauling and
-- a rented line pay over two days, in eight systems.
--
--     luajit tools/economy-sim.lua --config tools/economy-presets/tuning.lua
return {
    seeds = 8,
    days = 2,
    prospector = true,
    trader = true,
    crafter = true,
}
