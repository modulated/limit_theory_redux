-- A Secure system with some fighting: two lawful ships shot down an hour,
-- rebuilt from the system's parts (Config.game.attrition). How many it builds
-- itself, and what hauling parts to it pays.
--
--     luajit tools/economy-sim.lua --config tools/economy-presets/secure-war.lua
return {
    seeds = 8,
    days = 1,
    combat = 2,
    prospector = true,
    trader = true,
    repairs = 2000,
}
