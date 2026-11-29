-- A Contested system with a pirate hideout: six ships lost an hour, the
-- pirates rebuilt at the hideout from what their merchants bring. Add
-- `--merchants 0` after it to see the supply line cut.
--
--     luajit tools/economy-sim.lua --config tools/economy-presets/contested-hideout.lua
--     luajit tools/economy-sim.lua --config tools/economy-presets/contested-hideout.lua --merchants 0
return {
    seeds = 8,
    days = 1,
    level = 3,
    hideout = true,
    combat = 6,
}
