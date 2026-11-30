--! this can be split up better
Config.game = {
    boostCost              = 20,

    explosionSize          = 64,

    autoTarget             = false,

    droneType              = 1, -- 1 = mining drone, 2 = combat drone
    droneDamage            = 10,
    droneTarget            = nil,
    droneSize              = 75,
    droneSpeed             = 50,
    droneRange             = 5000,

    missileDamage          = 80,
    missileTarget          = nil,
    missileSize            = 100,
    missileSpeed           = 100,
    missileRange           = 10000,

    torpedoDamage          = 250,
    torpedoTarget          = nil,
    torpedoSize            = 64,
    torpedoSpeed           = 30,
    torpedoRange           = 14000,

    weaponGroup            = 1,

    shieldColor            = Color(0.2, 0.5, 1.0, 1.0),

    enemies                = 0,
    friendlies             = 0,
    squadSizeEnemy         = 8,
    squadSizeFriendly      = 8,

    spawnDistance          = 2000,
    friendlySpawnCount     = 10,
    timeScaleShipEditor    = 0.0,

    aiFire                 = function(dt, rng) return rng:getExp() ^ 2 < dt end,

    autonavRanges          = { 200, -- Unknown
        0,                          -- Reserved
        0,                          -- Star Sector
        0,                          -- Star System
        2000,                       -- Zone
        1e7,                        -- Star (TODO: radius + offset)
        10000,                      -- Planet (TODO: radius + offset)
        300,                        -- Asteroid
        500,                        -- Jumpgate
        2000,                       -- Station
        100 },                      -- Ship

    dockRange              = 50,

    shipFlight = (function()
        local ScaleConfig = require("Config.Gen.UniverseScaleConfig")

        -- Define desired real-world values
        local maxSpeedReal    = 8800     -- m/s max speed (~8.8 km/s for fighter)
        local accelTimeReal   = 8.0      -- seconds to reach max speed
        local lateralRatio    = 0.5      -- lateral/vertical thrust vs forward
        local verticalRatio   = 0.25     -- vertical thrust vs forward

        -- Convert to game units using ScaleConfig
        local maxSpeedGame = ScaleConfig:toGameUnits(maxSpeedReal, "starSystem")
        local accelGame    = maxSpeedGame / accelTimeReal

        -- Derive physics values
        -- Mass from hull config (Solo = index 1)
        local mass = 5000
        local drag = 2.0
        local thrust = maxSpeedGame * mass * drag

        -- Torque from mass: gives ~10 rad/s² angular acceleration (responsive but not spinny)
        -- Torque: tuned empirically. The equilibrium turn rate is:
        --   ω_max = torque / (I × angularDrag)
        -- where I = 2/5 × m × r² (tiny at small globalScale).
        -- angularDrag dominates the feel; torque sets responsiveness.
        local torque = 50

        return {
            -- Auto-computed from desired speed/acceleration
            thrustForward  = thrust,
            thrustRight    = thrust * lateralRatio,
            thrustUp       = thrust * verticalRatio,

            -- Rotational torques (derived from mass × desired angular acceleration)
            torquePitch    = torque,
            torqueYaw      = torque,
            torqueRoll     = torque * 0.6,

            -- Auto-computed physics
            linearDrag     = drag,
            angularDrag    = 20.0,

            -- Steering is a rate request, not an acceleration one
            -- (ShipFlightSystem.applySteering): the fastest the ship will
            -- turn, in radians a second, and how hard it pushes to get there
            -- (torque = clamp(rate error x gain) x torque). The rate is what
            -- stops a held turn from winding the ship up into a spin; the
            -- gain is the responsiveness -- higher snaps to the rate, lower
            -- eases into it.
            maxTurnRate    = 1.8,
            turnRateGain   = 6.0,
            -- How fast the turn rate can change (rad/s²; fitted modules
            -- scale it), and the roll rate as a share of maxTurnRate. The
            -- rate is set on the body directly, so the hull's size and
            -- shape do not change how it handles.
            maxTurnAccel   = 8.0,
            rollRateShare  = 0.6,

            -- How the mouse steers (chase and first person).
            --   "virtual": a virtual joystick. Moving the mouse moves a stick
            --     (shown on the HUD); how far it is from the centre is the
            --     turn rate, so centred is straight ahead and the same place
            --     is always the same turn. It stays where it is left. Full
            --     deflection is `stickRadius` of the window height of mouse
            --     travel; within `stickDeadZone` of the centre the ship holds
            --     its heading. Reads only the mouse's movement, so it works
            --     with a confined cursor and over remote desktop.
            --   "movement": push the mouse to hold a turn, which decays back
            --     to straight when the mouse stops (`steeringDecay`).
            --   "cursor": the OS cursor's distance from the middle of the
            --     screen is the turn rate (chase only; needs a cursor that
            --     stays where it is put).
            chaseSteering  = "virtual",
            stickRadius    = 0.22,
            stickDeadZone  = 0.18,
            stickCurve     = 1.6,
            steeringDecay  = 4.0,

            -- Input inversion
            invertYaw      = false,
            invertPitch    = false,

            -- Reference values for other systems
            maxSpeedGame   = maxSpeedGame,
            maxSpeedReal   = maxSpeedReal,
        }
    end)(),

    -- Ship hull classes (from legacy, indexed by Enums.ShipHulls)
    -- Solo=1, Small=2, Compact=3, Medium=4, Large=5, VeryLarge=6
    shipHulls = {
        -- Scaled for globalScale 0.0001 (1 game unit = 10km)
        -- Solo ~50m, Small ~100m, Compact ~150m, Medium ~200m, Large ~300m, VeryLarge ~500m
        scale  = { 0.005, 0.01, 0.015, 0.02, 0.03, 0.05 },
        radius = { 0.003, 0.005, 0.008, 0.012, 0.018, 0.025 },
        mass   = { 5000, 10000, 18000, 30000, 50000, 100000 },
        drag   = { 2.0, 2.0, 2.0, 2.0, 2.0, 2.0 },
        -- Translation speed multiplier (smaller = less lateral/vertical for big ships)
        tranM  = { 0.8, 0.2, 0.1, 0.06, 0.03, 0.0 },
        -- Maneuverability multiplier (pitch/yaw/roll scaling)
        manuM  = { 0.3, 0.5, 0.2, 0.1, 0.06, 1.5 },
    },

    travelDrive = {
        chargeRequired  = 3.0,     -- seconds holding T to activate
        speedMultiplier = 40000,   -- adjusted for higher base thrust
        rampUpSpeed     = 0.3,
        rampDownSpeed   = 1.5,

        -- Max speed multiplier per zone type
        maxSpeedByZone = {
            moon      = 200,
            planet    = 2000,
            star      = 8000,
            openSpace = 40000,
        },

        -- The drive drops out by itself just short of a planet, moon or star
        -- in the ship's path (TravelDriveSystem): far enough out that the
        -- ship, coasting down under its drag, stops clear of the surface.
        -- Smaller things -- stations, rocks, ships -- the ship passes
        -- through while the drive is engaged.
        dropOut = {
            margin   = 0.25, -- clearance kept above the surface, in radii
            reaction = 0.4,  -- seconds of travel allowed on top of the coast
        },
    },

    -- The galaxy around the played star system: other systems as nodes, and
    -- the jump-gate network between them (Modules/Navigation). Only the
    -- played system is generated in full; the others are names, seeds and
    -- positions until something travels there.
    galaxy = {
        systemCount       = { min = 10, max = 16 }, -- including the played system
        -- Nodes closer than this fraction of the universe radius are re-rolled
        -- (up to `placementTries` times), so systems don't clump.
        minSeparation     = 0.25,
        placementTries    = 30,
        -- On top of the spanning tree that keeps every system reachable: links
        -- to each system's nearest neighbours, while both ends have room.
        nearestLinks      = 2,
        maxLinksPerSystem = 4,
        -- A neighbour farther than this many times the system's nearest one
        -- gets no extra link (keeps the graph local; the tree still links it).
        maxLinkStretch    = 2.5,
        -- The star-system ruleset of each system other than the one the game
        -- started in (which is the scenario's), picked by weight from the
        -- system's seed. Frontier: three to six planets and one or two
        -- belts (the career's start); Standard: three to eight planets and up
        -- to three belts, so more GPU memory (each planet past the first two
        -- has a half-size surface texture). Planet types by orbit:
        -- Config/Gen/Rulesets/PlanetTables.lua.
        rulesets = {
            { name = "Frontier",                   weight = 4 },
            { name = "StandardSolarSystem",        weight = 2 },
            { name = "StandardBinarySolarSystem",  weight = 1 },
            { name = "StandardTrinarySolarSystem", weight = 1 },
        },
    },

    -- The jump drive (a capital's C module, res/data/modules.toml): from the
    -- galaxy map, to any system within its reach (the fit's jumpRange, in
    -- shares of the galaxy's radius), gate or no gate. It charges for
    -- `spoolTime` seconds (docking calls it off), burns `fuelPerRadius` of
    -- the fuel item per galaxy radius jumped (at least `minFuel`) from the
    -- hold, and needs `cooldown` seconds before it can jump again. The ship
    -- arrives in the system's open space, not at a gate.
    jumpDrive = {
        spoolTime     = 10,
        cooldown      = 120,
        fuelItem      = "Radioactive Isotopes",
        fuelPerRadius = 120,
        minFuel       = 10,
    },

    -- Jump gates in the played system, one per link of its node.
    jumpGates = {
        -- How many of the system's points of interest (planets, asteroid
        -- belts) the gates gather at; the gates are shared out between them.
        pointsOfInterest = { min = 1, max = 2 },
        radius           = 0.4,  -- ring radius in game units (~4 km)
        -- Distance from a planet, in planet radii (stations sit at 2.5).
        planetDistance   = 4.0,
        -- Distance from an asteroid belt's centre line, in belt widths.
        beltDistance     = 0.75,
        -- Distance from the star, in star radii, when the system has no
        -- planets or belts.
        starDistance     = 6.0,
        -- Up or down from the point of interest's plane, as a fraction of
        -- the distance above.
        heightJitter     = 0.15,
        -- J jumps through the nearest gate within this distance of its
        -- centre; a course's autopilot jumps on its own once this close.
        activationRange  = 8.0,
        -- A gate takes a ship only out of warp speed and below this many
        -- times its normal top speed (the autopilot slows for it), and
        -- spools up for this long before the jump.
        entrySpeed       = 1.6,
        spoolTime        = 1.5,
        -- Where a jump arrives: this many ring radii out from the arrival
        -- gate, on the side away from the system the ship came from.
        arrivalDistance  = 4.0,
        -- Seconds the screen fades back in after a jump.
        fadeTime         = 1.0,
    },

    -- Factions (Modules/NPC/Factions.lua): a faction is also the ship's
    -- Targetable team. `hostileTo`: the factions its ships attack.
    factions = {
        player   = { name = "You",      color = { 0.3, 1.0, 0.45 }, hostileTo = { pirate = true } },
        security = { name = "Security", color = { 0.35, 0.65, 1.0 }, hostileTo = { pirate = true } },
        -- Traders' own ships are unarmed; their mercenaries fight pirates
        trader   = { name = "Trader",   color = { 0.85, 0.85, 0.7 }, hostileTo = { pirate = true } },
        pirate   = { name = "Pirate",   color = { 1.0, 0.3, 0.25 },
                     hostileTo = { player = true, security = true, trader = true } },
    },

    -- The player's standing with each faction (Modules/NPC/Reputation.lua),
    -- on Legacy's disposition scale (dispoMin..dispoMax, thresholds below).
    reputation = {
        initial = { security = 0.2, trader = 0.3, pirate = -0.6 },
        killPenalty    = 0.25, -- destroying a ship of a faction
        enemyKillBonus = 0.05, -- ...to each faction hostile to it
        damagePenalty  = 0.01, -- per hit on a ship of a faction
        -- An attack asks before it can turn a faction hostile: when the next
        -- kill plus this many hits would cross Config.game.dispoHostileThreshold
        hostilityWarningHits = 3,
    },

    -- How dangerous each star system is (galaxy map colour, arrival banner,
    -- and which NPCs it has: ships per role of Config.game.npc.roles; escorts
    -- come with the ships they guard). The first system is `homeLevel`; the
    -- others are picked by weight, with the weights moving toward the
    -- dangerous end with jumps from home (`distanceBias` per jump).
    hostility = {
        homeLevel    = 1,
        distanceBias = 0.6,
        levels = {
            -- Level 0, below the rest: only a start asks for it (the Sandbox's
            -- home system). Index 0 keeps it out of the random picks for the
            -- other systems, which go through levels 1 and up.
            [0] = { name = "Peaceful", description = "Quiet space. The odd pirate scout, easily seen off.",
              color = { 0.55, 0.95, 0.85 }, weight = 0,
              npcs = { security = 3, trader = 6, pirate = 0, pirateScout = 2, pirateMerchant = 0,
                       miner = 6, worker = 6 } },
            { name = "Secure", description = "Security patrols. Pirates are rarely seen.",
              color = { 0.35, 0.75, 1.0 }, weight = 3,
              npcs = { security = 3, trader = 3, pirate = 0, pirateMerchant = 0, miner = 2, worker = 4 } },
            { name = "Guarded", description = "Patrolled. Expect the odd pirate.",
              color = { 0.45, 0.9, 0.5 },  weight = 3,
              npcs = { security = 2, trader = 2, pirate = 1, pirateMerchant = 0, miner = 2, worker = 3 } },
            { name = "Contested", description = "Pirates and security fight over this system.",
              color = { 1.0, 0.75, 0.25 }, weight = 2,
              npcs = { security = 1, trader = 1, pirate = 3, pirateMerchant = 1, miner = 1, worker = 1 } },
            { name = "Lawless", description = "No security. Pirates attack on sight.",
              color = { 1.0, 0.3, 0.25 },  weight = 1,
              npcs = { security = 0, trader = 1, pirate = 4, pirateMerchant = 2, miner = 0, worker = 0 } },
        },
    },

    -- NPC ships (Modules/NPC), by role: each role is a faction's kind of ship
    -- with its job (NPC/Jobs/Think). Speeds in game units/s (the player's
    -- ship tops out at ~0.9 without boost), accel in units/s², turn as a rate.
    --   faction     Config.game.factions entry (who it fights, its colour)
    --   label       shown on the ship and the maps
    --   gunship     armed (GunshipRecipe); otherwise an unarmed hauler
    --   detectRange armed ships attack hostiles this close
    --   fleeFrom, fleeRange   haulers run from these factions this close
    --   stops       haulers' trade stops: "stations" or "hideouts" (gates, belts, planets)
    --   escorts     {min, max, role}: ships of `role` guarding each one
    --   sensor      detection range multiplier (Legacy Sensor rating; default 1)
    --   job         "mine" for miners, "work" for workers; otherwise by role (Jobs/Think)
    --   cargo       units a hauler's hold takes (miners)
    npc = {
        -- Pathing round planets, moons, the star and stations
        -- (Modules/NPC/Managers/Avoidance.lua): the clearance kept, in the
        -- obstacle's radii, plus `minClearance` game units
        avoidance = {
            bodyMargin    = 0.15,
            stationMargin = 0.4,
            minClearance  = 0.3,
        },
        roles = {
            security = {
                faction = "security", label = "Security",
                gunship = true, scale = 0.03, sizeClass = "medium",
                maxHealth = 700, maxShield = 150, shieldRegen = 10,
                maxSpeed = 0.6, accel = 0.2, turnRate = 1.0,
                detectRange = 7.0, sensor = 1.25,
            },
            miner = {
                faction = "trader", label = "Miner", job = "mine",
                gunship = false, hull = 3, scale = 0.03, sizeClass = "medium",
                maxHealth = 600, maxShield = 120, shieldRegen = 5,
                maxSpeed = 0.20, accel = 0.06, turnRate = 0.5,
                fleeFrom = { "pirate" }, fleeRange = 3.0,
                cargo = 60,  -- units of ore a load: about a sixth of the player's hold (it was
                             -- 12, from before the ore fed a real economy)
                escorts = { min = 0, max = 1, role = "mercenary" },
            },
            worker = {
                -- The hands that keep the stations' factory floors running:
                -- they fly in, dock, work a shift and move on (Jobs/Work).
                faction = "trader", label = "Worker", job = "work",
                gunship = false, hull = 3, scale = 0.022, sizeClass = "small",
                maxHealth = 350, maxShield = 70, shieldRegen = 4,
                maxSpeed = 0.28, accel = 0.10, turnRate = 0.75,
                fleeFrom = { "pirate" }, fleeRange = 3.0,
                escorts = { min = 0, max = 1, role = "mercenary" },
            },
            trader = {
                faction = "trader", label = "Trader",
                gunship = false, hull = 3, scale = 0.035, sizeClass = "medium",
                maxHealth = 950, maxShield = 220, shieldRegen = 8,
                maxSpeed = 0.22, accel = 0.06, turnRate = 0.45,
                fleeFrom = { "pirate" }, fleeRange = 3.0,
                stops = "stations",
                escorts = { min = 0, max = 2, role = "mercenary" },
            },
            mercenary = {
                faction = "trader", label = "Mercenary",
                gunship = true, scale = 0.022, sizeClass = "medium",
                maxHealth = 450, maxShield = 100, shieldRegen = 8,
                -- A little faster than the haulers, to keep up and catch up
                maxSpeed = 0.45, accel = 0.20, turnRate = 1.2,
                detectRange = 5.0,
                -- Guards stay this close to their charge (chasing no further)
                leash = 4.0,
            },
            pirate = {
                faction = "pirate", label = "Pirate",
                gunship = true, scale = 0.025, sizeClass = "medium",
                maxHealth = 280, maxShield = 50, shieldRegen = 3,
                maxSpeed = 0.44, accel = 0.20, turnRate = 1.1,
                detectRange = 6.0,
            },
            -- The player's own (Modules/Economy/Managers/PlayerForces.lua):
            -- an unmanned gunship launched from an outpost, and a gun for hire
            drone = {
                faction = "player", label = "Drone",
                gunship = true, scale = 0.022, sizeClass = "small",
                maxHealth = 650, maxShield = 220, shieldRegen = 12,
                maxSpeed = 0.75, accel = 0.3, turnRate = 1.4,
                detectRange = 6.0, sensor = 1.2,
            },
            hiredMercenary = {
                faction = "player", label = "Mercenary",
                gunship = true, scale = 0.025, sizeClass = "medium",
                maxHealth = 500, maxShield = 120, shieldRegen = 8,
                maxSpeed = 0.6, accel = 0.25, turnRate = 1.2,
                detectRange = 5.5,
            },
            -- A green pirate in a light ship: what a peaceful system sees
            pirateScout = {
                faction = "pirate", label = "Pirate scout",
                gunship = true, scale = 0.02, sizeClass = "small",
                maxHealth = 150, maxShield = 25, shieldRegen = 2,
                maxSpeed = 0.48, accel = 0.2, turnRate = 1.0,
                detectRange = 3.5,
            },
            pirateMerchant = {
                faction = "pirate", label = "Pirate merchant",
                gunship = false, hull = 3, scale = 0.03, sizeClass = "medium",
                maxHealth = 600, maxShield = 120, shieldRegen = 5,
                maxSpeed = 0.26, accel = 0.08, turnRate = 0.55,
                fleeFrom = { "security", "player" }, fleeRange = 3.5,
                stops = "hideouts",
                escorts = { min = 0, max = 1, role = "pirate" },
            },
        },
        -- Every `replenishInterval` seconds one missing ship (below the
        -- level's count) arrives through a gate, with its escorts.
        replenishInterval = 45,
        -- A destroyed NPC's wreck goes after its explosion.
        wreckTime = 3.0,
        -- How far a system's NPCs start from their spot.
        spawnSpread = 1.5,
    },

    -- The player's targets (Meridian:maxTargets, TargetsPanel): how
    -- many the ship can hold, base + perMount for each weapon or tool mount,
    -- kept within min..cap. The guns spread over the ones being attacked.
    targeting = {
        base     = 1,
        perMount = 1,
        min      = 2,
        cap      = 8,
    },

    -- Mining (Modules/NPC/Managers/MiningField.lua, Jobs/Mining.lua): rocks
    -- picked from each belt, their ore by weight, units by rock size.
    mining = {
        rocksPerBelt    = 24,
        unitsPerScale   = 0.004, -- a rock of this scale holds one unit
        regrowPerSecond = 0.02,  -- units a rock grows back per second
        timePerUnit     = 3.0,   -- seconds a miner takes per unit of common ore
        -- How much longer the rarer ores take to cut, by tier (the tiers are
        -- in res/data/ores.toml [rarity]): for the NPC miners and the
        -- player's laser alike. Rarer ore pays a little more per hour.
        rarity = { common = 1.0, uncommon = 1.4, rare = 3.0, exotic = 7.0 },
        sellTime        = 8.0,   -- seconds docked to sell the hold
        playerRange     = 1.8,   -- how close the player's ship mines a rock from (beyond its surface)
        rockRadiusScale = 1.4,   -- a rock's surface reaches this far out, in its scale (the
                                 -- meshes are lumpy: well past a sphere of radius `scale`)
        playerScanInterval = 0.3, -- seconds between looks for a rock in reach
        -- What the rocks hold is data: res/data/ores.toml
    },

    -- Credits (Modules/Economy/Managers/PlayerWallet.lua): bounties and repairs.
    -- A bounty is paid for the killing blow on a ship whose faction the
    -- `bountyIssuer` is hostile to (an outlaw), by the ship's role.
    -- The economies of the systems the player is not in, kept going cheaply
    -- (Modules/Economy/Managers/GalaxyEconomy.lua): every `interval` seconds
    -- each station of a visited system runs its lines off its own stock,
    -- takes in imports, and has its shelves drift toward their targets over
    -- `settleTime` seconds (+-`noise` of the target, so prices wander). At
    -- most `maxCatchUp` seconds are made up at a time.
    galaxyEconomy = {
        interval       = 60,
        settleTime     = 3600,
        noise          = 0.15,
        maxCatchUp     = 6 * 3600,
        maxRunsPerStep = 200,
        -- A system never visited has 1..this many provisional stations
        provisionalStations = 3,
    },

    -- Market events (Modules/Economy/Managers/MarketEvents.lua): every so
    -- often something happens in a system within `range` jumps of the
    -- player -- a refinery fire, a mining boom -- and for a while every
    -- station there values some goods at `factor` times what it would
    -- (easing in and out over `ramp` of the time). Posted as news within
    -- `newsRange` jumps. Each kind picks `count` goods of its `groups`.
    marketEvents = {
        interval  = { 240, 480 },   -- seconds between events
        maxActive = 4,
        range     = 3,
        newsRange = 3,
        ramp      = 0.15,
        kinds = {
            { id = "fire", weight = 3, groups = { "Refined Materials" }, count = { 1, 2 },
              factor = { 1.6, 2.4 }, duration = { 900, 1800 },
              title = "Refinery fire in %s", text = "Output halted: %s prices climbing" },
            { id = "boom", weight = 3, groups = { "Raw Materials" }, count = { 1, 2 },
              factor = { 0.45, 0.7 }, duration = { 900, 2100 },
              title = "Mining boom in %s", text = "Rich strikes flood the market: %s prices falling" },
            { id = "famine", weight = 2, groups = { "Consumables" }, count = { 1, 2 },
              factor = { 1.8, 2.6 }, duration = { 600, 1500 },
              title = "Supply crisis in %s", text = "Stores running low: %s wanted at any price" },
            -- Only in the systems the player is not in: in the live one the
            -- real losses drive the demand for parts (`attrition`)
            { id = "raids", weight = 2, groups = { "Equipment" }, count = { 2, 3 }, offscreenOnly = true,
              factor = { 1.4, 1.9 }, duration = { 900, 1800 },
              title = "Pirate raids around %s", text = "Security re-arming: %s in demand" },
            { id = "gasGlut", weight = 1, groups = { "Gases" }, count = { 1, 2 },
              factor = { 0.5, 0.75 }, duration = { 900, 1800 },
              title = "Gas glut in %s", text = "A new skimmer fleet: %s cheap" },
            { id = "dataRush", weight = 1, groups = { "Data" }, count = { 1, 1 },
              factor = { 1.5, 2.2 }, duration = { 600, 1200 },
              title = "Research rush in %s", text = "The labs pay well for %s" },
        },
    },

    -- The law (Modules/NPC/Wanted.lua). Crimes against lawful ships (the
    -- `lawful` factions) heat up the system they happen in; heat makes
    -- stars at `stars` and cools at `decay` a second (`awayDecay` while the
    -- player is in another system). One star: security attacks on sight
    -- and a lawful station takes the fine (`finePerHeat`) before docking;
    -- `refuseAt` stars: lawful stations refuse to dock; `huntersAt`: security
    -- hunters come every `hunterInterval` seconds. Every crime is a little
    -- standing with the pirates (`pirateStanding` a point of heat).
    wanted = {
        lawful    = { security = true, trader = true },
        crimes    = { hit = 3, kill = 35, killSecurity = 50, demand = 25, contraband = 20, stolen = 12 },
        stars     = { 10, 30, 60, 100, 160 },
        maxHeat   = 200,
        decay     = 0.06,
        awayDecay = 0.15,
        finePerHeat = 40,
        refuseAt  = 3,
        huntersAt = 3,
        hunterInterval = { 150, 300 },
        pirateStanding = 0.003,
    },

    -- Piracy (Meridian:hailTarget, H): hail a targeted cargo ship
    -- within `hailRange` and demand its cargo. Whether it gives in turns on
    -- `threat`: the player's ship (hull + shields, more for each gun)
    -- against it and its escorts. Below `fightBelow` an escorted ship
    -- fights, an unescorted one runs; between, it may do either; it gives in
    -- at `complyAt` and above. Giving in drops `share` of a cargo roll (its
    -- loot table, rolled `rolls` times, scrap left out). Every demand of a
    -- lawful ship is a crime (Config.game.wanted.crimes.demand).
    piracy = {
        hailRange  = 6.0,
        roles      = { trader = true, miner = true, worker = true, pirateMerchant = true },
        gunWeight  = 0.35,
        armedWeight = 1.5,
        fightBelow = 0.8,
        complyAt   = 2.0,
        rolls      = 3,
        share      = 0.6,
        leave      = { "Hull Scrap", "Salvaged Electronics" },
    },

    -- Stolen goods and contraband (Modules/Economy/Managers/StolenGoods.lua).
    -- What the player takes from a lawful ship -- a demand, its wreck -- is
    -- hot for `hotTime` seconds: no lawful market buys it. Contraband (the
    -- `contrabandGroup`) never is. A security ship within `scanRange` of
    -- the player for `scanTime` seconds scans the hold (each ship once in
    -- `scanCooldown`); hot goods or contraband found are confiscated, and it
    -- is a crime. Cloaked or wanted (they shoot instead), no scan.
    smuggling = {
        hotTime         = 1800,
        contrabandGroup = "Contraband",
        scanRange       = 3.0,
        scanTime        = 4.0,
        scanCooldown    = 600,
    },

    -- Pirate hideouts: in a system at least `minHostility` dangerous, one
    -- station in `chance` is secretly the pirates'. It looks like any other
    -- until the player comes within `revealRange` of it, or the pirates are
    -- no longer hostile (they tell you). It docks the player when the
    -- pirates are not hostile, or when the player is wanted in its system.
    -- It rebuilds the pirates lost in its system (`attrition`) and takes no
    -- lawful imports: its goods come with the pirate merchants, who unload
    -- their cargo of parts there (`manifests`), and with the pirates who
    -- bring home what they took from the haulers they shot down -- the supply
    -- lines a player can cut.
    -- Its fence buys stolen goods at `fenceRate` of their base price and
    -- contraband at `contrabandSell`, sells contraband at `contrabandBuy`;
    -- a bribe clears the player's heat everywhere for `bribeFactor` times
    -- the fines. Its job board (ContractBoard) posts pirate work.
    hideouts = {
        minHostility   = 3,
        chance         = 0.75,
        revealRange    = 12.0,
        fenceRate      = 0.6,
        contrabandSell = 0.85,
        contrabandBuy  = 1.0,
        contrabandStock = { 10, 40 },
        bribeFactor    = 2.0,
        -- `procure`: the parts of the pirate ships the hideout is rebuilding
        -- (gun-running), else what its lines are short of
        weights        = { raid = 3, hit = 2, smuggle = 3, procure = 2 },
        raid  = { base = 3000, perEscort = 1500, escorts = { 0, 2 }, time = 1200 },
        hit   = { base = 6000, perEscort = 2000, escorts = { 1, 2 }, time = 1500 },
        smuggle = { units = { 4, 16 }, rewardShare = 1.2, base = 1500, perJump = 1500,
                    collateral = 1.0, time = { base = 600, perJump = 420 } },
        standing = 0.04,
    },

    -- Price history (Modules/Economy/Managers/PriceHistory.lua): every
    -- station's price for each good it deals in, every `interval` seconds,
    -- the last `samples` kept (the market tab's chart).
    priceHistory = {
        interval = 60,
        samples  = 90,
    },

    -- How a career grows (Modules/Economy/Managers/PlayerBlueprints.lua): the
    -- schematics it starts with, what running one teaches, and the
    -- limited-run copies won from bounty targets.
    progression = {
        -- A new career owns every schematic of these classes whose run makes at
        -- most `maxOutputValue` (the basic alloys and materials, so a miner can
        -- turn to industry at once), plus any named in `include`
        starterSchematics = { classes = { "Factory" }, maxOutputValue = 350, include = {} },
        -- Mastery of an owned schematic, by completed runs: faster runs, a
        -- smaller station cut, a chance of a unit over. Highest tier first
        -- matched from the top; the names are what the Industry tab shows.
        mastery = {
            { tier = "Master",  runs = 10, speed = 1.2, fee = 0.6, bonusChance = 0.1 },
            { tier = "Skilled", runs = 3,  speed = 1.1, fee = 0.8, bonusChance = 0.0 },
            { tier = "Novice",  runs = 0,  speed = 1.0, fee = 1.0, bonusChance = 0.0 },
        },
        -- Overclocked copies (BPCs): this much faster, and the station's cut times
        -- `fee` (0: none)
        copies = { speed = 1.25, fee = 0.0 },
        -- A bounty target's wreck: `chance` of a copy of a Factory or Drydock
        -- schematic whose run makes at least `minOutputValue`, for `runs` runs
        copyDrops = { chance = 0.45, runs = { 1, 3 }, minOutputValue = 400 },
    },

    -- What the fighting costs (Modules/Economy/Managers/Attrition.lua): a
    -- lawful ship shot down opens a rebuild order at one of the system's
    -- stations for the parts below. The station bids for them over the odds
    -- and its lines make them, it takes them out of stock as they come in,
    -- and the role's replacement waits until the ship is built (or until
    -- `maxWait`, when the parts nobody brought are shipped in from outside).
    -- A pirate's order goes to the system's hideout (Config.game.hideouts),
    -- whose parts come with the pirate merchants; a system with no hideout
    -- gets its pirates from outside, as ever. Roles not listed are not rebuilt.
    attrition = {
        enabled       = true,
        targetBoost   = 1.0,   -- a part still wanted counts this many times on top of the target
        buildSeconds  = 60,    -- from the last part in to the ship out
        maxWait       = 600,   -- seconds before the faction ships the rest in itself
        maxOpen       = 8,     -- orders at once in a system; past it, losses are shipped in
        respawnNeedsParts = true, -- a lost ship's replacement waits for its order
        -- About 20k of parts for a patrol ship, 7-16k for the civilians
        losses = {
            security = {
                { "Steel", 40 }, { "Armour Plating", 2 }, { "Ship Weapon, Pulse Turret", 2 },
                { "Shield Capacitor", 1 }, { "Manoeuvring Thrusters", 1 }, { "Ship Computer", 1 },
            },
            mercenary = {
                { "Steel", 20 }, { "Armour Plating", 1 }, { "Ship Weapon, Pulse Turret", 1 },
                { "Shield Capacitor", 1 },
            },
            trader = {
                { "Steel", 60 }, { "Armour Plating", 1 }, { "Cargo Pod", 2 },
                { "Manoeuvring Thrusters", 1 }, { "Ship Computer", 1 },
            },
            miner = {
                { "Steel", 40 }, { "Mining Laser", 1 }, { "Cargo Pod", 1 }, { "Manoeuvring Thrusters", 1 },
            },
            worker = {
                { "Steel", 20 }, { "Manoeuvring Thrusters", 1 }, { "Ship Computer", 1 },
            },
            -- The pirates' (at a hideout): lighter, cheaper ships
            pirate = {
                { "Steel", 15 }, { "Armour Plating", 1 }, { "Ship Weapon, Pulse Turret", 1 },
            },
            pirateScout = {
                { "Steel", 8 }, { "Ship Weapon, Pulse Turret", 1 },
            },
            pirateMerchant = {
                { "Steel", 30 }, { "Cargo Pod", 1 }, { "Manoeuvring Thrusters", 1 },
            },
        },
    },

    economy = {
        startingCredits = 1000,
        hullRepairCost  = 2.0,   -- credits per point of hull where the station has no plating
        -- Repairs are made of Armour Plating out of the docked station's
        -- stock (Modules/Economy/Managers/Repairs.lua): this many hull points
        -- a plate, at the station's own valuation of plating (dearer when it
        -- is short). With none on its shelves it repairs at `hullRepairCost`
        -- times `noPlatingMarkup` instead.
        hullPerPlating  = 500,   -- ~2.3 credits a point at plating's usual price
        noPlatingMarkup = 2.0,
        bountyIssuer    = "security",
        -- (A pirate's wreck sells for about as much again; with economy-sim
        -- --hunter at 600/300/200 hunting paid ~14k an hour)
        bounties        = { pirate = 400, pirateMerchant = 250, pirateScout = 150 },
        defaultBounty   = 250,   -- an outlaw of a role not listed
    },

    -- Station shops (Modules/Economy/Systems/StationTradeSystem.lua). A
    -- station's price for a thing is its equilibrium price (ItemDefs) scaled
    -- by how far its shelves are from the target it likes to keep, so what
    -- its factories make gets cheaper and what they eat gets dearer.
    --
    -- Measured with `luajit tools/economy-sim.lua --config
    -- tools/economy-presets/tuning.lua` (8 seeds, 2 days), which runs this
    -- economy headless. At these values, credits an hour (median):
    --   mining one ore for the whole run ~1,800
    --   hauling ~2,700
    --   bounty hunting in a Contested system (--level 3 --hunter) ~6,800
    --   mining the ore with the best bid each load (--smart) ~6,900
    --   working the contract boards (--contractor) ~10,000 (courier and
    --     escort ~8,500 each; mining and procure pay more an hour but only
    --     when a station is short)
    -- A station's surplus export has a budget by station kind
    -- (exportBudget): without it every surplus good had its own freighters
    -- and the market-reading miner made ~31,000. Retune with the tool, not
    -- by eye.
    trade = {
        targetValue     = 12000, -- credits' worth of each thing a station likes to keep
        minTargetUnits  = 4,     -- ...but at least this many units of it
        priceSoftness   = 25,    -- units added to both sides of the scarcity ratio
        minScarcity     = 0.35,  -- a glut never takes the price below this much of equilibrium
        maxScarcity     = 2.5,   -- ...nor a shortage above this much
        spread          = 0.09,  -- the house's cut either side of the price
        unwantedFactor  = 0.5,   -- what a station pays for something it has no use for
        buyCeiling      = 4.0,   -- a station stops buying a thing at this many targets
        defaultPrice    = 100,   -- for an item with no equilibrium price
        startStockMin   = 0.4,   -- a new station opens with this fraction of target...
        startStockMax   = 1.4,   -- ...to this much
        importShare     = 0.00005, -- the share of its target a station imports a second of what it
                                   -- cannot make: the same worth of anything (about two hours to
                                   -- the floor). It was 0.02 units a second of anything, so 72
                                   -- ship computers an hour arrived as readily as 72 ore
        importFloor     = 0.35,  -- ...up to this fraction of its target, and no further
        exportAbove     = 1.0,   -- a station ships out what it holds beyond this many targets...
        exportPerSecond = 0.00015, -- ...this share of the target a second (0 for never): about
                                   -- 6k credits' worth an hour of each good at most...
        -- ...and all its goods together no more than this many credits' worth an
        -- hour (at base prices), by the kind of station: the freighters a trade
        -- hub draws carry more than an ordinary station's, and a pirate hideout
        -- ships out little. Without a station-wide budget every surplus good had
        -- its own freighters, and a miner rotating through the system's ores sold
        -- into all of them (~31k an hour, economy-sim --prospector --smart)
        exportBudget = { tradeHub = 5000, standard = 2500, hideout = 1000 },
    },

    -- The market (Modules/Economy/Systems/MarketSystem.lua). Every station
    -- has an order book and a price is whatever someone will pay: a station
    -- bids for what its lines need and offers what it is sitting on, priced
    -- from `trade` below (its own opinion of what things are worth), and
    -- everyone else trades against those orders or posts their own. A trade
    -- happens at the price of the order that was already there, so
    -- undercutting works.
    market = {
        brokerFee      = 0.02,   -- of an order's value, to place it (not refunded)
        salesTax       = 0.03,   -- of what a sale brings in
        orderLifetime  = 3600.0, -- game seconds an order stands for
        refreshInterval = 45.0,  -- game seconds between a station re-posting its orders
        stationMargin  = 0.10,   -- how far a station's own orders sit either side of its valuation
                                 -- (with the export budget, 0.12 left hauling under 1k an hour
                                 -- and 0.08 let it pay 6.5k)
        orderShare     = 0.5,    -- the share of its shortfall or surplus it puts on the book at once
        reserveShare   = 0.5,    -- the share of its target it keeps back rather than offering
        scrapFactor    = 0.1,    -- what a station pays for something nobody bid for (a last
                                 -- resort: at 0.25 dumping one ore paid ~10k an hour)
        remoteJumps    = 3,      -- jumps away whose books can still be read (a module may raise it)
    },

    -- Stations making things (Modules/Economy/Systems/ProductionSystem.lua).
    -- The recipes are res/data/recipes.toml; `timeScale`
    -- compresses Legacy's durations (4 s to 4 hours) into a session.
    production = {
        timeScale      = 20.0, -- game seconds of production per real second
        stockCeiling   = 1.5,  -- a line stops once its outputs pile past this many targets
                               -- (at 3 what a station makes sat at the glut price for good)
        maxLineInputValue = 6000, -- credits' worth of input per run a station can keep up with
        -- Hands. A line runs only when it has `workersPerLine` of them: a
        -- station's own standing crew plus the workers docked there
        -- (Jobs/Work). A Lawless system spawns none, so its factories stand
        -- idle until someone flies workers in.
        workersPerLine = 1,
        stationCrew    = 3,     -- hands a station has of its own (one spare for a rented
                                -- line at a station of three lines in a Secure system)
        shiftSeconds   = 240.0, -- how long a worker stays docked
        linesMin       = 2,    -- recipes besides the powerplant
        linesMax       = 3,
        refineryChance = 0.6,  -- a line is a refinery this often, else a factory
        solarChance    = 0.75, -- the powerplant is a solar array this often (it needs no fuel)
        localRefineryChance = 0.85, -- a refinery line runs on a locally mined ore this often
        drydockChance  = 0.25, -- the chance the one allowed station also builds hulls
    },

    -- Fitting out a ship (Modules/Constructs/Systems/ShipFittingSystem.lua).
    -- Weapons go in the hull's mounts, modules in its slots; every one of
    -- them is an item bought or made (res/data/modules.toml).
    -- Refitting is free, but only at a station, out of its hangar.
    fitting = {
        startingHull  = "Small Hull", -- the hull a new game flies (Shared/Definitions/HullDefs.lua)
        -- What a new game's first ship comes fitted with, by fitting name.
        -- Every ship after it starts empty: a fit belongs to the ship it is
        -- on (Modules/Constructs/Managers/PlayerFleet.lua).
        startingModules = { "Shield Capacitor" },
        -- ...and on its mounts (the mining laser is a tool on a mount)
        startingWeapons = { "Mining Laser" },
    },

    -- The player's own industry (Modules/Economy/Managers/PlayerFactories.lua):
    -- a hangar at every station used, and lines rented from the station's own
    -- floor. A rented line takes its inputs from the hangar and puts the
    -- outputs back in it; the station takes a cut of each finished run.
    factory = {
        rentableLines     = 3,     -- lines a station will rent out
        rentChoices       = 12,    -- legacy fallback
        rentShare         = 0.12,  -- the station's cut of what a run is worth
        rentMinFee        = 5,     -- ...but never less than this
        -- A permanent schematic (Managers/PlayerBlueprints.lua licenseCost)
        -- costs what this many runs of it earn at equilibrium prices, so
        -- every licence of a class pays back after as many runs. It used to
        -- be 2.5x a run's output, which paid back after 5 to 50 runs.
        licence = {
            paybackRuns    = { Factory = 8, Drydock = 3 },
            minMarginShare = 0.08, -- a thin-margin recipe is priced off this share of its output a run
            minimum        = 400,
        },
        hangarCapacity    = 25000, -- mass a hangar holds (the ship's hold is 2,400)
        offlineCatchUpMax = 3600,  -- seconds of production credited on coming back
        reprocessBaseYield = 0.72, -- base mineral recovery at NPC stations
        reprocessOutpostYield = 0.88, -- bonus yield at player-owned outposts
        reprocessTax      = 0.05,  -- station reprocessing fee share of output value
    },

    -- What the player's ship can carry (mass, Modules/Economy/Components/StockComponent).
    cargo = {
        holdCapacity = 2400, -- the gunship's hold: ~400 units of ore
    },

    -- Docking (F): stations belong to `owner` and take ships whose faction
    -- it isn't hostile to (for the player: standing with the owner).
    docking = {
        owner       = "security",
        rangeFactor = 4.0, -- dock from this many station radii away
    },

    -- The player's cloak (X; Legacy Elements/Components/Cloak): while it is
    -- on, weapons can't lock on, NPCs notice the ship only at a fraction of
    -- their range, and the ship's own turrets hold fire. It runs on its own
    -- charge, which drains while cloaked and refills while not.
    cloak = {
        maxCharge      = 15.0, -- seconds of cloak when full
        rechargeRate   = 0.5,  -- seconds of cloak regained per second
        minCharge      = 3.0,  -- needed to switch it on
        detection      = 0.2,  -- NPCs see a cloaked ship this fraction as far
    },

    -- The player's own stations (Modules/Economy/Managers/PlayerStations.lua).
    -- Each kind is deployed from its kit; all have a hangar, a market whose
    -- orders are the owner's (NPCs that are not hostile to the player trade
    -- there), and the owner's own production lines in its specialisation.
    outposts = {
        kinds = {
            refinery = {
                name = "Refinery Outpost", kit = "RefineryOutpostKit",
                classes = { "Refinery", "Powerplant" }, lines = 4,
                description = "Refines ore and makes energy: four lines of its own.",
            },
            manufacturing = {
                name = "Manufacturing Outpost", kit = "ManufacturingOutpostKit",
                classes = { "Factory", "Drydock" }, lines = 4,
                description = "Builds parts, modules, weapons and hulls: four lines of its own.",
            },
            trading = {
                name = "Trading Post", kit = "SpaceStationSmall",
                classes = {}, lines = 0,
                description = "A market and storage, and nothing else to run.",
            },
        },
        -- The order the kinds are offered in
        order = { "refinery", "manufacturing", "trading" },
        -- Where they may stand: slots on the ring generated stations sit on
        -- around each planet, and along each asteroid belt
        orbitSlots = 6,
        beltSlots = 8,
        -- How close the ship must be to a slot to deploy there, and how far a
        -- slot must be from any other station or gate to be free (game units)
        deployRange = 4.0,
        minSpacing = 1.2,
        -- The market: miners sell into the owner's bids for their ore at or
        -- above this share of its base price (they go elsewhere for less);
        -- traders buy from the owner's listings at up to this share of the
        -- base price, spending up to `traderBudget` a visit
        minerMinPrice = 0.6,
        traderMaxMarkup = 1.3,
        traderBudget = 20000,
        -- An outpost's size, as a share of a generated station's
        scale = 0.8,
        -- Its defences: an armed platform beside it, in the player's colours,
        -- that engages whatever the player is hostile to. The outpost itself
        -- cannot be destroyed; the platform can. Repairs at the outpost cost
        -- the hull rate (economy.hullRepairCost), and a platform shot down
        -- costs `rebuildCost` to put back.
        defense = {
            maxHealth = 1500, maxShield = 400, shieldRegen = 12,
            scale = 0.04, sizeClass = "large",
            offset = 2.2,         -- from the outpost's centre, in its radii
            rebuildCost = 60000,
        },
    },

    -- Sensors (Meridian:mapNpcs): a ship within `range` game units
    -- (10 km each; times the fitted scanRange stat) is identified on the maps,
    -- the overview and in space. Beyond it, it is only a signature: a marker at
    -- a rough position (off by `noiseShare` of the distance, at most
    -- `maxNoise`, drawn afresh every `refresh` seconds) with a strength by
    -- hull size, and no name or faction -- something to hunt down.
    --
    -- How loud a ship is (NpcSystem:loudness, 0..1: its size, and firing,
    -- mining, running hard; a pirate lying in wait among the rocks is quiet)
    -- scales all three: it is identified within range x (0.6 + 0.8 x loud),
    -- shows as a signature at all within detectRange x (0.25 + loud), and is
    -- placed off by noiseShare x (1.5 - loud) of the distance. The fit's
    -- scanRange widens both ranges, signatureRange the second,
    -- signatureAccuracy divides the error.
    --
    -- To scale: 1 AU is about 15 million game units, so these are a planet's
    -- neighbourhood (identify, ~1M km) and a good part of the system (detect,
    -- ~3 AU for an ordinary ship, ~1.4 AU for a pirate hiding in a field).
    sensors = {
        range       = 6.0e4,  -- ~600k km base identify range (scaled by scanRange & loudness)
        detectRange = 2.5e6,  -- ~0.17 AU base radar signature threshold (scaled by scanRange * signatureRange)
        noiseShare  = 0.10,
        maxNoise    = 3.5e5,  -- ~3.5M km max signature offset
        refresh     = 5,
        markers     = 6,   -- signatures marked at the screen's edge, nearest first
        -- Loudness under each threshold reads as this word
        strength    = { { 0.25, "Faint" }, { 0.5, "Moderate" }, { 0.8, "Strong" }, { 9, "Loud" } },
    },

    -- Testing aids. revealShips: every NPC ship is identified whatever the
    -- sensors say, hostiles are drawn big and red on the maps, listed first
    -- in the overview, and marked at the screen's edge; and a census of the
    -- NPCs is logged every `censusInterval` seconds (how many there are, how
    -- many the maps list, the nearest hostile). Off for normal play.
    debug = {
        revealShips    = false,
        -- Log every NPC removal and why, and the call stack of anything
        -- else that destroys an NPC ship's entity
        traceNpcLoss   = false,
    },

    -- The stations' bounty board (Modules/Economy/Managers/BountyBoard.lua):
    -- named pirates in the system, at this many times their usual bounty
    -- Bounty contracts (Modules/Economy/Managers/BountyBoard.lua). A
    -- contract's target is a named pirate built for it, of a difficulty
    -- (`tiers`, Petty to Kingpin): tougher, bigger and better escorted up the
    -- list. Killing it gives a voucher, cashed on docking at any station that
    -- is not a pirate's (lost if the ship is), worth the tier's bundle:
    -- credits, standing with security, commendations (spent on the bounty
    -- board's requisitions). Its wreck drops prizes: Mk II fittings, with
    -- `prize` chance (over 1: one sure, the rest a chance of another), a gun
    -- `weaponShare` of the time.
    --
    -- A badly hurt target may run for a gate (`flee`: below this share of
    -- its hull); one that gets away, or kills the player, comes back a tier
    -- up as a nemesis (posted again, or hunting the player). Once the
    -- player's notoriety (the tiers of the targets they killed, added up)
    -- reaches `revenge.notoriety`, pirates come for them in systems of
    -- hostility `revenge.minHostility` or more, every `revenge.interval`
    -- seconds or so, led by a nemesis if there is one.
    bounties = {
        maxOffers        = 3,
        maxContracts     = 3,
        tiers = {
            { name = "Petty",     role = "pirateScout", health = 1.0, shield = 1.0, escorts = 0,
              credits = 1500,  standing = 0.03, commendations = 1,  prize = 0.30, weaponShare = 0.2, flee = 0.00 },
            { name = "Scoundrel", role = "pirate",      health = 1.15, shield = 1.15, escorts = 0,
              credits = 3000,  standing = 0.05, commendations = 2,  prize = 0.55, weaponShare = 0.3, flee = 0.25 },
            { name = "Rogue",     role = "pirate",      health = 1.5, shield = 1.4, escorts = 1,
              credits = 5500,  standing = 0.08, commendations = 3,  prize = 0.80, weaponShare = 0.4, flee = 0.30 },
            { name = "Notorious", role = "pirate",      health = 2.0, shield = 1.8, escorts = 2, scale = 1.15,
              credits = 9000,  standing = 0.11, commendations = 5,  prize = 1.00, weaponShare = 0.5, flee = 0.30 },
            { name = "Warlord",   role = "pirate",      health = 3.2, shield = 2.6, escorts = 3, scale = 1.3,
              credits = 16000, standing = 0.15, commendations = 8,  prize = 1.50, weaponShare = 0.6, flee = 0.25 },
            { name = "Kingpin",   role = "pirate",      health = 4.8, shield = 3.8, escorts = 4, scale = 1.5,
              credits = 28000, standing = 0.20, commendations = 12, prize = 2.20, weaponShare = 0.7, flee = 0.20 },
        },
        -- The tiers a system's board posts, by its hostility level
        tiersByHostility = { [0] = { 1, 2 }, [1] = { 1, 2 }, [2] = { 1, 3 }, [3] = { 2, 5 }, [4] = { 3, 6 } },
        -- Across systems: a contract is the target's record, not its ship,
        -- so it lasts through jumps. It runs `time.base + time.perTier x
        -- tier` seconds (game time), then lapses (no penalty). Its target
        -- stays within `range` jumps of the system that posted it: fleeing
        -- through a gate it waits, hurt, in the next system (the contract
        -- gaining `chaseBonus` seconds), unless that is beyond `range` --
        -- then it got away (a nemesis). While the player is elsewhere it may
        -- move on to a neighbouring system in range: every `wander.interval`
        -- seconds, a `wander.chance` of it. Boards post targets up to
        -- `postRange` jumps away (`postHereChance` of them in the system).
        time         = { base = 900, perTier = 180 },
        chaseBonus   = 240,
        range        = 2,
        postRange    = 2,
        postHereChance = 0.6,
        wander       = { interval = 300, chance = 0.35 },
        warnAt       = 90,   -- a word when this many seconds are left
        -- A nemesis is posted on a board this often (each refresh, if not already)
        nemesisPostChance = 0.5,
        -- The requisitions: Mk II fittings for commendations, by kind
        requisitionPrice = { module = 4, weaponM = 6, weaponL = 10, weaponXL = 16, tool = 4 },
        revenge = {
            notoriety    = 10,
            minHostility = 2,
            interval     = { min = 240, max = 480 },
            distance     = 4.5,  -- how far from the player they arrive (game units: inside a pirate's detection range)
        },
    },

    -- Station contracts (Modules/Economy/Managers/ContractBoard.lua): what a
    -- station asks of the player. Each station's board posts
    -- `offersPerStation`, drawn afresh every `refresh` seconds:
    --   courier   carry sealed cargo to a station up to `range` jumps away;
    --             a deposit (`collateral` x the reward) is held until it is
    --             delivered, and lost with the cargo or the deadline
    --   procure   bring N of a good this station's lines use, here
    --   mining    bring N of an ore here; one this system's belts do not
    --             have pays a rare premium
    --   escort    see a named trader safely to another station or out
    --             through a gate; pirates ambush it on the way. It keeps
    --             pace with the player while they stay close and waits
    --             while they do not
    -- Rewards are paid on delivery (escorts on arrival), with standing with
    -- the station's owner. Deadlines in game seconds.
    contracts = {
        offersPerStation = 4,
        refresh          = 600,
        maxActive        = 5,
        range            = 2,
        weights          = { courier = 3, procure = 3, mining = 2, escort = 2, salvage = 2 },
        standing         = 0.03,
        courier = {
            packages   = { 2, 12 },      -- 5 t each
            -- (Retuned with economy-sim --contractor: at 1000 and 25 a hop
            -- inside the system paid ~50k an hour of flying)
            base       = 150, perJump = 1200, perTonne = 5,
            collateral = 2.0,           -- the deposit, times the reward
            time       = { base = 480, perJump = 360 },
        },
        -- Procurement is the station's real wants: the parts of a ship it is
        -- rebuilding (Attrition) first, at `rebuildPremium`, else an input it is
        -- short of; only failing both a good its lines use at random
        -- (Hauling with a bonus: the goods are bought at the market; at
        -- 2000-15000 and 1.25-1.6 it paid 60-110k an hour)
        -- Priced off the station's valuation of the good now (ContractBoard:draw)
        procure = { value = { 1000, 6000 }, premium = { 1.0, 1.1 }, time = { 720, 1500 },
                    rebuildPremium = { 1.1, 1.25 } },
        mining = {
            units = { 20, 120 },
            -- A local ore's premium is on the station's valuation of it now,
            -- a rare one's on its base value (ContractBoard:draw)
            -- (economy-sim --contractor: at 1.2-1.35 on a station short of the ore
            -- a mining contract paid ~30k an hour of cutting)
            localPremium = { 1.0, 1.1 }, rarePremium = { 1.4, 1.8 },
            time = { 900, 1800 },
        },
        escort = {
            base         = 750, perAmbush = 750, -- (1500 each paid ~19k an hour)
            ambushes     = { 1, 2 },     -- one more in contested and lawless space
            pirates      = { 1, 3 },     -- per ambush
            traderHealth = 3.0,          -- the convoy ship's hull and shields, times a trader's
            leash        = 12,           -- it keeps pace while the player is this near (or
            leashSeconds = 2.5,          -- this many seconds of the player's travel)
            time         = 1200,
        },
    },

    -- The action bar (Modules/Constructs/Managers/ActionBar.lua): how many
    -- slots, on the number keys from 1
    actionBar = {
        slots = 8,
    },

    -- What wrecks leave (Modules/Economy/Systems/LootSystem.lua; what is in
    -- them: res/data/loot.toml). The player's ship draws canisters in from
    -- `tractorRange` and loads them at `collectRange` (game units).
    -- What the haulers carry (Modules/Economy/Managers/Manifests.lua). A
    -- trader comes in with `value` credits' worth of `kinds` goods of
    -- `groups`; a pirate merchant with the parts the pirates' rebuilds call
    -- for (attrition.losses, in proportion), which it unloads at the hideout.
    -- A miner's cargo is its ore. When a ship is destroyed, `survival` of each
    -- stack it carried comes through as loot and the rest burns. A pirate
    -- that kills a lawful hauler in a system with a hideout takes that share
    -- aboard and flies it home to the hideout (Jobs/Pillage) instead.
    manifests = {
        survival = { 0.2, 0.3 },
        roles = {
            trader = { value = { 3000, 9000 }, kinds = { 2, 4 },
                       groups = { "Refined Materials", "Consumables", "Equipment" } },
            pirateMerchant = { value = { 6000, 10000 }, pirateParts = true },
        },
    },

    loot = {
        lifetime            = 300,   -- seconds a canister floats before it is gone
        tractorRange        = 1.5,
        collectRange        = 0.12,
        pullSpeed           = 0.6,   -- units/s at the edge of the range (3x close in)
        fullWarningInterval = 5,     -- seconds between "hold full" warnings at one canister
        scale               = 0.006,
        color               = { 1.0, 0.75, 0.25 },
        lightRadius         = 0.08,
        lightIntensity      = 2.0,
    },

    -- The ships that work for the player (Modules/Economy/Managers/
    -- PlayerForces.lua): combat drones, built (res/data/recipes.toml: the
    -- Combat Drone Drydock) and launched from an outpost's hangar, and
    -- mercenaries hired at an outpost. Each guards its home outpost or
    -- patrols all of the player's outposts in the system (the Forces tab).
    -- They fly as npc.roles.drone and npc.roles.hiredMercenary.
    forces = {
        maxPerOutpost = 6,         -- ships one outpost can be home to
        guardRadius   = 3.0,       -- how far around its outpost a guard flies
        wageInterval  = 60,        -- seconds of game time between paydays
        drone = { item = "Combat Drone", role = "drone" },
        mercenary = {
            role = "hiredMercenary",
            hireCost = 8000,       -- credits, once
            wagePerHour = 1500,    -- credits per hour of game time
        },
    },

    -- The overview (O): what is in the system, nearest first
    -- (Modules/Navigation/Systems/SystemOverview.lua,
    -- UI/HmGui/Views/Gameplay/OverviewPanel.lua).
    overview = {
        refreshInterval  = 0.25, -- seconds between rebuilds of the list
        -- Base asteroid radar range (game units, 10 km each) and cap, scaled
        -- by the ship's `scanRange` stat and boosted further by a Survey Scanner.
        asteroidRange    = 45.0,
        maxAsteroids     = 60,
        surveyRangeBonus = 2.2,
        surveyMaxBonus   = 2.0,
        maxRows          = 18,   -- rows in view at once; the wheel scrolls the rest
    },

    -- The player's armed ship in the travel scenarios (those with stations):
    -- a small gunship whose turrets engage hostile ships by themselves.
    playerGunship = {
        enabled = true,
        scale = 0.02,
        maxHealth = 1500, maxShield = 300, shieldRegen = 15,
        -- Turning torque multiplier: "auto" keeps the fighter's turning feel
        -- (scaled by (radius / fighter radius)², see ShipFlightSystem); a
        -- number sets it directly, if the gunship turns too fast or slow.
        turnScale = "auto",
    },

    autoPilot = {
        arrivalRange      = 500,    -- distance to target to consider arrived
        -- The nearest the autopilot stops to a target, in game units (10 km
        -- each), whatever its size, unless the caller asks for closer (a
        -- dock, a gate, a deploy). Otherwise it stops at 1.5 target radii.
        minStandOff       = 0.5,
        travelDriveDelay  = 5.0,    -- seconds before auto-engaging travel drive
        enableTravelDrive = true,   -- auto-engage travel drive during autopilot
    },

    -- Salvage Sites and Resource Zones (Gas Fields, Pulsar / Radiation Anomalies)
    -- are configured in res/data/salvage.toml and res/data/zones.toml
    -- (loaded by script/Shared/Data/ExplorationData.lua).

    chaseCamera = {
        minRadius      = 0.5,    -- Min zoom (multiplier on ship radius)
        maxRadius      = 8.0,    -- Max zoom
        defaultRadius  = 1.0,    -- Default zoom
        zoomSpeed      = 0.15,   -- Zoom per scroll tick
    },

    -- Orbit camera (chase view of the player ship)
    orbitCamera = {
        distance     = 0.015,    -- Default follow distance
        minDistance  = 0.005,
        maxDistance  = 5.0,
        smoothing    = 0.1,
        zoomSpeed    = 0.01,
        zoomRatio    = 0.15,     -- Each zoom step changes the distance by this fraction (overrides zoomSpeed)
    },

    -- Free camera (unattached fly-around view)
    freeCamera = {
        moveSpeed      = 1.0,
        fastMultiplier = 100.0,
        mouseSensitivity = 0.003,
    },

    -- Texture quality (cube map resolution for planet/moon surfaces). The game sets
    -- both from the Texture Quality setting (`UserSettings.applyTextureQuality`).
    planetTexRes       = 1024,
    moonTexRes         = 1024,

    dispoMin               = -1.0,
    dispoNeutral           = 0.0,
    dispoMax               = 1.0,
    dispoHostileThreshold  = -0.3333333,
    dispoFriendlyThreshold = 0.3333333,
    dispoName              = { "hostile",
        "neutral",
        "friendly" },
}
