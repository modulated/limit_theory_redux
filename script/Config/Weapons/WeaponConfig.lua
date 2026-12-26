require("Shared.Definitions.WeaponDefs")
require("Shared.Definitions.WeaponDefs")

-- Target-priority tuning for weapon AI (X4-style threat scoring).
-- Keyed by weapon combatRole; values are per-contact-sizeClass multipliers.
-- Higher = more attractive. Consumed by WeaponSystem:chooseBestTarget.
Config.weapons.targetPriorityByRole = {
    [Enums.Weapon.CombatRole.PointDefense] = {
        small = 4.0,
        medium = 2.0,
        large = 0.5,
        capital = 0.25,
    },
    [Enums.Weapon.CombatRole.Line] = {
        small = 1.0,
        medium = 1.5,
        large = 2.0,
        capital = 2.5,
    },
    [Enums.Weapon.CombatRole.Heavy] = {
        small = 0.75,
        medium = 1.5,
        large = 2.0,
        capital = 2.5,
    },
    [Enums.Weapon.CombatRole.Missile] = {
        small = 1.0,
        medium = 1.5,
        large = 2.0,
        capital = 2.0,
    },
    [Enums.Weapon.CombatRole.CapitalHeavy] = {
        small = 0.5,
        medium = 1.0,
        large = 2.0,
        capital = 3.0,
    },
}

-- What each size class adds to its death blast: the least it is across (game
-- units; the impact effects are about 0.2-0.4), so a small ship's is still seen
-- from its fight's distance, and the light it throws.
Config.weapons.deathExplosion = {
    small   = { size = 0.20, lightIntensity = 6.5,  lightRadius = 0.50 },
    medium  = { size = 0.30, lightIntensity = 10.5, lightRadius = 0.80 },
    large   = { size = 0.46, lightIntensity = 15.0, lightRadius = 1.15 },
    capital = { size = 0.80, lightIntensity = 22.0, lightRadius = 1.75 },
}

-- The ways to go (DeathBlasts). Times are seconds from the killing blow, and
-- the shaders of the same names (effect/blast_*.glsl) keep to them.
--   scale     how big the blast is against the half-length of what goes
--   hits      charges going off on the hull first: how many, from when to when,
--             and how big against the half-length (`burns`: they burn on)
--   main      when the main blast starts, and how long it is drawn (`lasts`)
--   opens     when the hull comes apart; its pieces fly from `throws` on
--   style     how it comes apart (HullWreck)
--   throw     how far the pieces go that don't stay as a wreck, in half-lengths
--   ease      how soon they slow, 1/s;  spin  how much they turn, radians
--   booms     what is heard and felt: when, and how big (a size class)
--   flames    the pieces trail fire: how long the tails are (0: none), and the colour
--   length    when it is over
Config.weapons.deathBlast = {
    -- A small ship: two raking hits, a cracked reactor, one hard white blow
    pop = {
        scale = 3.2, main = 0.62, lasts = 3.0, opens = 0.62, throws = 0.84, style = "broken",
        hits = { count = 2, from = 0.12, to = 0.32, size = 0.75, burns = false },
        throw = 2.6, ease = 1.15, spin = 5.0, flames = { tail = 1.5, tint = { 1, 1, 1 } },
        booms = { { 0.12, "small" }, { 0.62, "small" }, { 0.84, "medium" } }, length = 3.6,
    },
    -- A medium or large ship: a run of blasts up the hull, then it bursts
    breach = {
        scale = 2.0, main = 1.42, lasts = 3.6, opens = 1.42, throws = 1.42, style = "broken",
        hits = { count = 9, from = 0.30, to = 1.18, size = 0.42, burns = false },
        throw = 1.7, ease = 0.85, spin = 2.6, flames = { tail = 1.8, tint = { 1, 1, 1 } },
        booms = { { 0.30, "small" }, { 0.54, "small" }, { 0.74, "small" }, { 0.96, "small" }, { 1.42, "large" } },
        length = 5.0,
    },
    -- Remnant aboard: a black ball eats the ship, shuts, and gives it back as light
    annihilation = {
        scale = 1.6, main = 0.50, lasts = 5.4, opens = 2.75, throws = 3.12, style = "bitten",
        throw = 1.2, ease = 0.70, spin = 1.6, flames = { tail = 1.0, tint = { 0.75, 0.55, 1.5 } },
        booms = { { 0.50, "small" }, { 1.05, "small" }, { 1.60, "medium" }, { 2.12, "medium" }, { 3.12, "capital" } },
        length = 6.0,
    },
    -- A capital: its drive chamber draws the hull in, then lets go
    warp = {
        scale = 1.25, main = 0.0, lasts = 5.6, opens = 0.80, throws = 2.15, style = "broken",
        throw = 1.6, ease = 0.80, spin = 1.4, flames = { tail = 0, tint = { 1, 1, 1 } },
        booms = { { 0.80, "small" }, { 1.70, "medium" }, { 2.15, "capital" } }, length = 5.8,
    },
    -- A station: uneven blasts over its outer parts, then its middle goes and
    -- throws them outwards
    hub = {
        scale = 0.72, main = 3.30, lasts = 4.4, opens = 3.42, throws = 3.42, style = "sectorsY",
        hits = { count = 9, from = 0.45, to = 3.02, size = 0.24, burns = true },
        throw = 1.0, ease = 0.55, spin = 1.0, flames = { tail = 1.6, tint = { 1, 1, 1 } },
        booms = { { 0.45, "medium" }, { 1.10, "medium" }, { 1.70, "large" }, { 2.10, "medium" }, { 2.92, "large" },
            { 3.30, "capital" }, { 3.46, "capital" } }, length = 7.8,
    },
    -- A refinery, shipyard or garrison: light through the plates, then all of it at once
    critical = {
        scale = 0.72, main = 0.0, lasts = 5.4, opens = 2.10, throws = 2.10, style = "sectorsY",
        throw = 1.0, ease = 0.50, spin = 1.2, flames = { tail = 1.2, tint = { 1, 1, 1 } },
        booms = { { 0.60, "small" }, { 1.30, "medium" }, { 2.10, "capital" }, { 2.24, "capital" } }, length = 6.4,
    },
}

-- Who goes which way, where it isn't by size (small: pop, medium and large:
-- breach, capital: warp). Anything with remnant aboard is an annihilation.
Config.weapons.deathBlastOf = {
    -- Haulers, miners and rakers by their role (npcs.toml)...
    role = {
        miner = "annihilation", trader = "annihilation", blockadeRunner = "annihilation", pirateMiner = "annihilation",
        pirateMerchant = "annihilation", hiredMiner = "annihilation", hiredTrader = "annihilation",
        hiredHarvester = "annihilation", hiredLunar = "annihilation", lunarOperation = "annihilation",
        remnantEater = "annihilation",
    },
    -- ...and the player's by their hull (hulls.toml)
    hull = {
        Scarab = "annihilation", Behemoth = "annihilation", Phoenix = "annihilation", Bakunawa = "annihilation",
        Jormungandr = "annihilation", Nidhogg = "annihilation",
    },
    station = { refinery = "critical", shipyard = "critical", garrison = "critical" },
}
