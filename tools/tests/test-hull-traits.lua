--[[----------------------------------------------------------------------------
  test-hull-traits: what the lore's hulls do by themselves (hulls.toml
  `traits`), and hulls with a lone gun on the centreline.

  Usage:
      luajit tools/tests/test-hull-traits.lua
----------------------------------------------------------------------------]]

---@type string
local repoRoot = (function()
    local thisFile = debug.getinfo(1, "S").source:gsub("^@", "")
    return thisFile:match("^(.*)[/\\]tools[/\\]tests[/\\]test%-hull%-traits%.lua$") or "."
end)()

package.path = table.concat({
    repoRoot .. "/tools/?.lua",
    repoRoot .. "/script/?.lua",
    repoRoot .. "/script/?/__init__.lua",
    package.path,
}, ";")

local HeadlessCombat = require("lib.headless-combat")
local env = HeadlessCombat.setup({ repoRoot = repoRoot, quietWarn = true })

local HeadlessEnv = require("lib.headless_env")
-- Light stubs, so NpcSystem runs headless
HeadlessEnv.setPreload("Modules.Constructs.Managers.ArmedShipBuilder", function() return { destroy = function() end } end)
HeadlessEnv.setPreload("Modules.CelestialObjects.Managers.Planets", function() return { update = function() end } end)

local ConstructComponents = require("Modules.Constructs.Components")
local CoreComponents = require("Modules.Core.Components")
local ShipFittingSystem = require("Modules.Constructs.Systems.ShipFittingSystem")
local AbilitySystem = require("Modules.Constructs.Systems.AbilitySystem")
local PlayerFleet = require("Modules.Constructs.Managers.PlayerFleet")
local ActionBar = require("Modules.Constructs.Managers.ActionBar")
local Hulls = require("Shared.Registries.Hulls")
local ModuleTraits = require("Modules.Constructs.Systems.ModuleTraits")
local FlightModifierHelper = require("Modules.Constructs.Systems.FlightModifierHelper")
local Factions = require("Modules.NPC.Factions")
local NpcComponents = require("Modules.NPC.Components")
local NpcSystem = require("Modules.NPC.Systems.NpcSystem")

local Armor = require("Shared.Helpers.Armor")
local Fittings = require("Shared.Registries.Fittings")
local FitPreview = require("UI.HmGui.Views.Gameplay.StationTabs.FitPreview")
local CarrierBays = require("Modules.Constructs.Managers.CarrierBays")
local ClosedRing = require("Modules.Constructs.Managers.ClosedRing")
local CombatStatusHelper = require("Modules.Constructs.Systems.CombatStatusHelper")
local LoadoutRangePolicy = require("Shared.Helpers.LoadoutRangePolicy")
local PlayerArmy = require("Modules.NPC.PlayerArmy")
local StarHazard = require("Modules.Exploration.Managers.StarHazard")
local Deception = require("Modules.Constructs.Systems.Deception")
local GravityWellSystem = require("Modules.Physics.Systems.GravityWellSystem")
local PlayerCargo = require("Modules.Economy.Managers.PlayerCargo")
local ResourceZones = require("Modules.Exploration.Managers.ResourceZones")
local WeaponBattery = require("Modules.Constructs.Systems.WeaponBattery")
local Items = require("Shared.Registries.Items")

local passed, failed = 0, 0
---@param cond boolean
---@param msg string
local function check(cond, msg)
    if cond then
        passed = passed + 1
        print("  PASS  " .. msg)
    else
        failed = failed + 1
        io.stderr:write("  FAIL  " .. msg .. "\n")
    end
end

---@param name string
---@return HullDefinition
local function hull(name) return (assert(Hulls:getByName(name), name)) end

--- A ship flying a hull, with nothing fitted.
---@param name string
---@param role? integer which of its hull's traits
---@return Entity ship, LoadoutComponent loadout
local function flying(name, role)
    PlayerFleet:reset(name)
    local record = assert(PlayerFleet:active())
    record.role = role
    local ship = env.makeMockShip({ name = name, hullClass = "M", moduleSlots = 6, health = 1000, shield = 1000,
        shieldRegen = 10, armor = 0, pos = { x = 0, y = 0, z = 0 } })
    local loadout = assert(ship:get(ConstructComponents.Loadout))
    loadout.trait = PlayerFleet.traitOf(record)
    ShipFittingSystem:apply(ship)
    return ship, loadout
end

---@class (exact) HullTraitMockHandle : ConstructHandle
---@field __index? HullTraitMockHandle
local HullTraitMockHandleMT = {}
HullTraitMockHandleMT.__index = HullTraitMockHandleMT

---@class (exact) HullTraitMockLabel : WorldLabel
---@field __index? HullTraitMockLabel
local HullTraitMockLabelMT = {}
HullTraitMockLabelMT.__index = HullTraitMockLabelMT

---@class (exact) HullTraitMockBattery : WeaponBattery
---@field __index? HullTraitMockBattery
local HullTraitMockBatteryMT = {}
HullTraitMockBatteryMT.__index = HullTraitMockBatteryMT

---@class (exact) HullTraitMockZone : ResourceZone
---@field __index? HullTraitMockZone
local HullTraitMockZoneMT = {}
HullTraitMockZoneMT.__index = HullTraitMockZoneMT

--- A game around `ship`, with an NPC system in it.
---@param ship Entity
---@return Meridian meridian, NpcSystem npcs
local function gameWith(ship)
    AbilitySystem:reset()
    local game = env.makeMockGame({ playerShip = ship, seed = 11, simTime = 100 })
    local npcs = NpcSystem(game)
    npcs:setPlayer(ship)
    game.npcs = npcs
    HeadlessEnv.setGlobal("Meridian", game)
    return game, npcs
end

--- An NPC among them, `x` game units off.
---@param npcs NpcSystem
---@param x number
---@param role string
---@param faction string
---@return NpcRecord
local function npcAt(npcs, x, role, faction)
    local ship = env.makeMockShip({ name = role, pos = { x = x, y = 0, z = 0 }, health = 100, shield = 100, team = faction })
    local handle = setmetatable({ entity = ship }, HullTraitMockHandleMT)
    local label = setmetatable({ entity = ship, label = role }, HullTraitMockLabelMT)
    ---@type NpcRecord
    local record = {
        faction = faction,
        role = role,
        toughness = 200,
        handle = handle,
        entity = ship,
        body = assert(ship:get(env.PhysicsComponents.RigidBody)):getRigidBody(),
        pilot = NpcComponents.Pilot(role, Config.game.npc.roles[role]),
        cargo = { count = 0, capacity = 20 },
        label = role,
        labelEntry = label,
    }
    npcs.records[#npcs.records + 1] = record
    npcs.byEntity[ship] = record
    return record
end

---@param a number
---@param b number
---@return boolean
local function near(a, b) return math.abs(a - b) < 1e-3 end

print("1. Traits and the fit")
do
    local _, wisp = flying("Wisp")
    check(wisp:getStat("thrust", 1) == 1.5 and wisp:getStat("turn", 1) == 1.2, "a Wisp flies half as fast again")
    check(#wisp:listAll() == 0, "its trait is no part to take off")
    check(#ActionBar.refs(wisp) == 0, "and nothing to press")
    local _, selkie = flying("Selkie")
    check(table.concat(ActionBar.refs(selkie), " ") == "h:1" and ActionBar.fitting(selkie, "h:1") == selkie.trait,
        "a Selkie's false skin is on the action bar")
    check(selkie:findAbility("falseFace") == selkie.trait and selkie:getStat("hiddenCargo", 0) == 1200,
        "found like a module's, with its hidden hold")
    local _, plain = flying("Harpy")
    check(plain.trait == nil and #ActionBar.refs(plain) == 0, "a plain hull has none")
end

print("2. One gun")
do
    local wisp = hull("Wisp")
    check(Hulls.mountCount(wisp) == 1 and Hulls.describe(wisp):find("1×M mounts", 1, true) ~= nil,
        "a Wisp has a single mount")
    check(Hulls.mountCount(hull("Gorgon")) == 4, "a pair is still two")
    check(ShipFittingSystem.formatMountName("fore_outer_center") == "Centerline Bow Outer", "the refit screen says where")
end

print("3. Keening Array")
do
    local ship, loadout = flying("Banshee")
    local meridian, npcs = gameWith(ship)
    check(loadout:getStat("hush", 0) > 0, "it drowns out distress calls")
    check(not AbilitySystem:trigger(ship, "wail", meridian), "nothing to wail at")
    local close, far, friend = npcAt(npcs, 5, "pirate", Factions.Pirate), npcAt(npcs, 8, "pirate", Factions.Pirate),
        npcAt(npcs, 2, "security", Factions.Security)
    check(AbilitySystem:trigger(ship, "wail", meridian), "wails")
    ---@param record NpcRecord
    ---@return number
    local function aim(record) return FlightModifierHelper.jam(record.entity) end
    check(aim(close) == 0.5 and aim(far) == 1 and aim(friend) == 1, "halves the aim of enemies within 60 km, and no one else's")
end

print("4. Stilling Gaze")
do
    local ship = flying("Gorgon")
    local prey = env.makeMockShip({ name = "Prey", pos = { x = 2, y = 0, z = 0 } })
    ModuleTraits.gaze(prey, ship, ModuleTraits.GAZE_TIME / 2)
    check(near(FlightModifierHelper.gaze(prey), 1 - 0.85 / 2), "half the time takes half of it")
    for _ = 1, 10 do ModuleTraits.gaze(prey, ship, 1) end
    check(near(FlightModifierHelper.gaze(prey), 0.15) and near(FlightModifierHelper.abilitySpeedMultiplier(prey), 0.15),
        "never more than 85%")
    assert(prey:get(ConstructComponents.ShipFlightControl)).gazeUntil = Engine:getTime() - 1
    check(FlightModifierHelper.gaze(prey) == 1, "it flies free once out of the beams")
    ModuleTraits.gaze(prey, (flying("Harpy")), 5)
    check(FlightModifierHelper.gaze(prey) == 1, "another hull's beams slow nothing")
end

print("5. Chimera")
do
    local _, gunship = flying("Chimera")
    check(gunship:getStat("weaponDamage", 1) == 1.15, "a gunship to begin with")
    local _, hauler = flying("Chimera", 2)
    check(hauler:getStat("cargoMass", 0) == gunship:getStat("cargoMass", 0) + 6000 and hauler:getStat("weaponDamage", 1) == 1, "or a hauler")
    local ship, mender = flying("Chimera", 3)
    local meridian, npcs = gameWith(ship)
    check(mender:findAbility("mend") ~= nil and not AbilitySystem:trigger(ship, "mend", meridian), "or a repair ship: nothing hurt")
    local friend, foe = npcAt(npcs, 1, "security", Factions.Security), npcAt(npcs, 1, "pirate", Factions.Pirate)
    ---@type HealthComponent[]
    local hulls = {}
    for i, entity in ipairs({ ship, friend.entity, foe.entity }) do
        hulls[i] = assert(entity:get(CoreComponents.Health))
        hulls[i]:setCurrentHealth(hulls[i]:getMaxHealth() * 0.5)
    end
    check(AbilitySystem:trigger(ship, "mend", meridian), "welds")
    check(near(hulls[1]:getCurrentHealth() / hulls[1]:getMaxHealth(), 0.7)
        and near(hulls[2]:getCurrentHealth() / hulls[2]:getMaxHealth(), 0.7)
        and near(hulls[3]:getCurrentHealth() / hulls[3]:getMaxHealth(), 0.5), "itself and its friends, not its enemies")
end

print("6. Roc")
do
    local ship, loadout = flying("Roc")
    local meridian, npcs = gameWith(ship)
    check(loadout:findAbility("launchBays") ~= nil, "it has bays")
    ---@param self NpcSystem
    ---@param role string
    ---@param at NpcPoint|Position
    ---@return NpcRecord|nil
    npcs.spawn = function(self, role, at) return npcAt(self, at.x, role, Factions.Player) end
    check(AbilitySystem:trigger(ship, "launchBays", meridian) and #CarrierBays.out == 2, "two fighters go out")
    local first, second = CarrierBays.out[1], CarrierBays.out[2]
    check(assert(assert(first.assignment).escort)() == npcs.player, "and guard the ship that sent them")
    check(not AbilitySystem:trigger(ship, "launchBays", meridian), "the bays need a moment")
    AbilitySystem:reset()
    local realDead, realAlive = NpcSystem.isDead, NpcSystem.isAlive
    ---@param record NpcRecord
    ---@return boolean
    NpcSystem.isDead = function(_, record) return record == first end
    ---@param record NpcRecord
    ---@return boolean
    NpcSystem.isAlive = function(_, record) return record ~= first end
    CarrierBays.update(meridian)
    local record = assert(PlayerFleet:active())
    check(#CarrierBays.out == 1 and CarrierBays.out[1] == second and record.baysEmpty == 1, "a lost one leaves its bay empty")
    ---@type NpcRecord|nil
    local taken
    ---@param gone NpcRecord
    npcs.remove = function(_, gone) taken = gone end
    check(AbilitySystem:trigger(ship, "launchBays", meridian) and taken == second and #CarrierBays.out == 0, "the same command calls the other back")
    AbilitySystem:reset()
    check(AbilitySystem:trigger(ship, "launchBays", meridian) and #CarrierBays.out == 1, "and only that one can go out again")
    CarrierBays.refill(meridian)
    check(#CarrierBays.out == 0 and record.baysEmpty == nil, "until docking fills the bays")
    NpcSystem.isDead, NpcSystem.isAlive = realDead, realAlive
end

print("7. Cyclops")
do
    local cyclops = hull("Cyclops")
    check(cyclops.sockets[1].centre == true and cyclops.sockets[1].mountSizeClass == Enums.Weapon.MountSizeClass.C and cyclops.sockets[1].arc == 80,
        "one capital gun on the centreline, facing forward")
    local ship, loadout = flying("Cyclops")
    local meridian = gameWith(ship)
    -- (`fitStat` belongs to the game's state, which this mock is not)
    ---@param stat string
    ---@param base number
    ---@return number
    meridian.fitStat = function(_, stat, base) return loadout:getStat(stat, base) end
    local body = assert(ship:get(env.PhysicsComponents.RigidBody)):getRigidBody()
    local ahead = body:getRot():getForward()
    ---@param by number
    ---@return NpcPoint
    local function along(by) return { x = ahead.x * by, y = ahead.y * by, z = ahead.z * by } end
    check(Deception.astern(meridian, along(-3)) and not Deception.astern(meridian, along(3)), "it can't see behind itself")
    --- Something to aim at, `by` ahead.
    ---@param by number
    ---@return WeaponContact
    local function contactAt(by)
        local at = along(by)
        return { id = ship.id, entity = ship, body = body, enabled = true, team = "", sizeClass = "", label = "",
            healthFraction = 1, frame = 0, position = Position(at.x, at.y, at.z) }
    end
    local contacts = { contactAt(-3), contactAt(3) }
    local battery = setmetatable({ shipBody = body }, HullTraitMockBatteryMT)
    local origin = Position(0, 0, 0)
    local turret = ConstructComponents.Turret("m", origin, { weaponId = 1, yawMin = -math.rad(80), yawMax = math.rad(80) })
    local reach = WeaponBattery.inArc(battery, turret, origin, contacts)
    check(#reach == 1 and reach[1] == contacts[2], "its gun looks only for what is ahead")
    check(#WeaponBattery.inArc(battery, ConstructComponents.Turret("n", origin, { weaponId = 1 }), origin, contacts) == 2,
        "any other gun turns all the way round")
end

print("8. Nidhogg")
do
    local ship, loadout = flying("Nidhogg")
    local meridian = gameWith(ship)
    check(loadout:getStat("shroudedHold", 0) == 1, "raw remnant keeps in its hold")
    local at = Position(0, 0, 0)
    ---@return Position
    meridian.shipPosition = function() return at end
    local raw, water = assert(Items:getByName("Raw Remnant")), assert(Items:getByName("Stillwater"))
    local refined = assert(Items:getByName("Refined Remnant"))
    local depth, realDepth = 0, GravityWellSystem.depthAt
    ---@return number
    GravityWellSystem.depthAt = function() return depth end
    ResourceZones.zones = {}
    check(not AbilitySystem:trigger(ship, "riftRefine", meridian), "an empty hold refines nothing")
    PlayerCargo:add(raw.id, 27)
    PlayerCargo:add(water.id, 54)
    depth = 0.4
    check(not AbilitySystem:trigger(ship, "riftRefine", meridian) and PlayerCargo:count(raw.id) == 27, "nor does it work in gravity")
    depth = 0
    check(AbilitySystem:trigger(ship, "riftRefine", meridian) and PlayerCargo:count(refined.id) == 8
        and PlayerCargo:count(raw.id) == 15 and PlayerCargo:count(water.id) == 30, "four batches in open space")
    AbilitySystem:reset()
    local Rifts = require("Modules.Exploration.Managers.Rifts")
    local realAt = Rifts.at
    local rift = setmetatable({ kind = "rift" }, HullTraitMockZoneMT)
    ---@return HullTraitMockZone, number
    Rifts.at = function() return rift, 1 end
    check(AbilitySystem:trigger(ship, "riftRefine", meridian) and PlayerCargo:count(refined.id) == 20, "half as much again beside a rift")
    Rifts.at, GravityWellSystem.depthAt = realAt, realDepth
end

print("9. Cetus")
do
    local ship = flying("Cetus")
    local meridian = gameWith(ship)
    local battery = setmetatable({ ship = ship }, HullTraitMockBatteryMT)
    local flight = assert(ship:get(ConstructComponents.ShipFlightControl))
    check(near(LoadoutRangePolicy.batteryRangeScale(battery), 1), "its guns reach as far as any")
    check(AbilitySystem:trigger(ship, "siegeAnchors", meridian), "the anchors go down")
    check(near(LoadoutRangePolicy.batteryRangeScale(battery), 1.6), "and its guns reach 60% farther")
    check(near(FlightModifierHelper.abilitySpeedMultiplier(ship), 0), "but it can't move")
    AbilitySystem:update(ship, 41)
    check(flight.siegeRange == nil and FlightModifierHelper.abilitySpeedMultiplier(ship) == 1, "until they come up")
end

print("10. Ouroboros")
do
    local ship = flying("Ouroboros")
    local meridian, npcs = gameWith(ship)
    local close, far = npcAt(npcs, 20, "pirateRaider", "pirate"), npcAt(npcs, 60, "pirateRaider", "pirate")
    local trader = npcAt(npcs, 10, "trader", "civilian")
    ClosedRing.update(meridian)
    check(not CombatStatusHelper.isInterdicted(close), "with the ring open, enemies warp as they like")
    npcs:markLeaving(far)
    check(far.pilot.leaving, "and leave as they like")
    far = npcAt(npcs, 60, "pirateRaider", "pirate")
    check(AbilitySystem:trigger(ship, "closedRing", meridian), "the ring closes")
    ClosedRing.update(meridian)
    check(CombatStatusHelper.isInterdicted(close) and not CombatStatusHelper.isInterdicted(far)
        and not CombatStatusHelper.isInterdicted(trader), "enemies within 300 km are held, and no one else")
    npcs:markLeaving(far)
    check(not far.pilot.leaving and npcs:distance(far, { x = 0, y = 0, z = 0 }) < 1,
        "one that leaves comes out beside the ship")
    npcs:markLeaving(trader)
    check(trader.pilot.leaving, "a trader goes on its way")
    check(GravityWellSystem:interdictorLabel(meridian) ~= nil, "and the ship itself can't warp")
    AbilitySystem:update(ship, 61)
    npcs:markLeaving(far)
    check(far.pilot.leaving and GravityWellSystem:interdictorLabel(meridian) == nil, "the ring opens again")
end

print("11. Apophis")
do
    local ship, loadout = flying("Apophis")
    local meridian = gameWith(ship)
    check(loadout:getStat("starward", 0) == 0.9, "its sails take most of a star's heat")
    local lump = assert(Items:getByName("Heliophos"))
    local heat, realHeat = 0, StarHazard.heatAt
    ---@return number, number
    StarHazard.heatAt = function() return heat, 5 end
    check(not AbilitySystem:trigger(ship, "pressSunlight", meridian), "far from a star it presses nothing")
    heat = 0.05
    check(AbilitySystem:trigger(ship, "pressSunlight", meridian) and PlayerCargo:count(lump.id) == 1, "one lump at the edge of the heat")
    AbilitySystem:reset()
    heat = 0.6
    check(AbilitySystem:trigger(ship, "pressSunlight", meridian) and PlayerCargo:count(lump.id) == 4, "three farther in")
    AbilitySystem:reset()
    heat = 1
    check(AbilitySystem:trigger(ship, "pressSunlight", meridian) and PlayerCargo:count(lump.id) == 8, "and never more than four")
    ---@param _ Meridian
    ---@param stat string
    ---@param base number|nil
    ---@return number
    meridian.fitStat = function(_, stat, base) return loadout:getStat(stat, base) end
    local defense = assert(ship:get(ConstructComponents.Defense))
    defense:setCurrentShield(defense:getMaxShield())
    StarHazard:update(meridian, 1)
    check(near(1 - defense:getCurrentShield() / defense:getMaxShield(), Config.game.starHazard.shieldDrain * 0.1),
        "it burns at a tenth of the rate")
    StarHazard.heatAt = realHeat
end

print("12. Tiamat")
do
    local _, loadout = flying("Tiamat")
    check(loadout:getStat("jumpRange", 0) > 0 and loadout:getStat("cradles", 0) == 1, "it jumps with no drive fitted")
    PlayerArmy:reset()
    local waiting, guarding = assert(PlayerArmy:createFleet("First", 1)), assert(PlayerArmy:createFleet("Second", 1))
    for i, fleet in ipairs({ waiting, guarding }) do
        ---@type ArmyShip
        local ship = { id = i, name = "Ship", classKey = "frigate", hp = 100, maxHp = 100, power = 1, upkeep = 1,
            archetype = "small", sizeClass = "small" }
        fleet.ships = { ship }
    end
    guarding.order = "garrison"
    check(PlayerArmy:follow(1, 5) == 1 and waiting.systemId == 5 and guarding.systemId == 1,
        "a waiting fleet follows it through, and a garrison stays")
    PlayerArmy:reset()
end

print("13. What each hull is for")
do
    -- What the texts claim, against every other hull
    ---@type HullDefinition|nil
    local largestHold
    local fastest, biggest = 0, 0
    for _, h in ipairs(Hulls:getAll()) do
        if h.name ~= "Wisp" then fastest = math.max(fastest, h.speed) end
        if (h.cargoCapacity or 0) > biggest then largestHold, biggest = h, h.cargoCapacity end
        local size = Hulls.SIGNATURE[h.class]
        check(h.signature == size or h.signature < size, h.name .. " is noticed by its size, or less")
    end
    check(hull("Wisp").speed >= fastest, "a Wisp is half as fast again as any other hull")
    check(largestHold == hull("Behemoth"), "a Behemoth has the biggest hold")
    ---@param name string
    ---@param kind string
    ---@return number
    local function rate(name, kind) return Hulls.toolRate(hull(name), kind) end
    check(rate("Scarab", "mining") == 1.5 and rate("Scarab", "scoop") == 1, "a Scarab is quick on rock alone")
    check(rate("Phoenix", "scoop") == 1.45 and rate("Phoenix", "collector") == 1.45 and rate("Phoenix", "mining") == 1,
        "a Phoenix on gas and starlight")
    check(rate("Sphinx", "salvage") == 1.25 and rate("Sphinx", "mining") == 1, "a Sphinx on salvage")
    check(rate("Bakunawa", "moon") == 1.5 and rate("Bakunawa", "planet") == 1, "a Bakunawa on moons")
    check(rate("Jormungandr", "planet") == 1.25 and rate("Jormungandr", "moon") == 1, "a Jormungandr on planets")
    check(Hulls.toolRate(nil, "mining") == 1 and Hulls.toolRate(hull("Scarab"), "harrow") == 1, "and nothing else is touched")
    for _, socket in ipairs(hull("Imp").sockets) do check(tostring(socket.mountSizeClass):upper() == "S", "an Imp has small mounts") end
    local gun = Fittings:getByName("Starbolt Turret")
    check(gun ~= nil and tostring(gun.sizeClass):upper() == "S", "and the gun a new game gives fits them")
end

print("14. The older hulls' own traits")
do
    ---@param name string
    ---@param key string
    ---@return number
    local function stat(name, key)
        local _, loadout = flying(name)
        return loadout:getStat(key, 0)
    end
    check(near(stat("Imp", "hullThrust"), 0.3) and near(stat("Minotaur", "hullThrust"), 0.25), "Imp and Minotaur run harder hurt")
    check(near(stat("Griffin", "learnedResist"), 0.25), "a Griffin learns")
    check(near(stat("Manticore", "weaponDamage"), 1.15), "a Manticore hits harder")
    check(near(stat("Basilisk", "weaponRange"), 1.25) and near(stat("Basilisk", "weaponTracking"), 0.8), "a Basilisk reaches farther")
    check(stat("Hydra", "exposedArmor") == 10, "a Hydra's armor thickens with its shield down")
    check(stat("Leviathan", "dread") > 0 and stat("Sphinx", "crowsight") > 0, "a Leviathan is dreaded, a Sphinx sees fights")
    check(stat("Wraith", "hiddenCargo") == 400 and near(stat("Jormungandr", "wellThrust"), 0.4),
        "a Wraith hides cargo, a Jormungandr climbs wells")

    local ship, loadout = flying("Titan")
    local meridian = gameWith(ship)
    ---@type { x: number, z: number }[]
    local slots = {}
    ---@param npcs NpcSystem
    ---@param role string
    ---@param pos { x: number, y: number, z: number }
    ---@return NpcRecord
    meridian.npcs.spawn = function(npcs, role, pos) return npcAt(npcs, pos.x, role, Factions.Player) end
    check(loadout:findAbility("launchBays") == loadout.trait and AbilitySystem:trigger(ship, "launchBays", meridian),
        "a Titan launches")
    for _, record in ipairs(CarrierBays.out) do slots[#slots + 1] = record.assignment.slot end
    check(#slots == 4, "four fighters")
    local apart = true
    for i = 1, #slots do
        for j = i + 1, #slots do
            apart = apart and (math.abs(slots[i].x - slots[j].x) + math.abs(slots[i].z - slots[j].z)) > 0.2
        end
    end
    check(apart, "each in its own place")
    CarrierBays.reset()
    AbilitySystem:reset()

    -- With its doors: they open first, the fighters rise out, and they shut
    ---@type table<integer, MeshWithMaterial>
    local steps = {}
    ---@type ShipDoors
    local doors = {
        steps = 4, bays = { { -1, 0, -1 }, { 1, 0, -1 }, { -1, 0, 1 }, { 1, 0, 1 } },
        at = function(self, step)
            steps[step] = steps[step] or { mesh = {}, material = {}, doors = self }
            return steps[step]
        end,
    }
    local shared = { doors:at(0) }
    ship._baseRenderMeshes = shared
    check(AbilitySystem:trigger(ship, "launchBays", meridian) and #CarrierBays.out == 0, "nothing flies through a shut door")
    check(CarrierBays.toggle(meridian, 4) == nil, "nor twice while it opens")
    CarrierBays.update(meridian, 1)
    check(#CarrierBays.out == 0 and ship._baseRenderMeshes[1] ~= steps[0], "the doors swing")
    CarrierBays.update(meridian, 1)
    check(#CarrierBays.out == 4 and ship._baseRenderMeshes[1] == steps[4], "and once they stand open, four go")
    check(CarrierBays.out[1].rising ~= nil and CarrierBays.out[1].rising.bay ~= assert(CarrierBays.out[2].rising).bay,
        "each out of its own hangar")
    for _ = 1, 8 do CarrierBays.update(meridian, 1) end
    check(ship._baseRenderMeshes[1] == steps[0] and CarrierBays.out[1].rising == nil, "the doors shut behind them")
    check(#shared == 1 and shared[1] == steps[0], "and no other Titan's doors moved")
    CarrierBays.reset()
end

print("15. Hull flight, signature and cargo weight")
do
    local ship, loadout = flying("Leviathan")
    local h = hull("Leviathan")
    loadout.hullSpeed, loadout.hullTurn, loadout.hullSignature = h.speed, h.turn, h.signature
    ShipFittingSystem:apply(ship)
    check(near(loadout:getStat("thrust", 1), 0.7) and near(loadout:getStat("turn", 1), 0.9), "the hull's own speed and turning are in the fit")
    check(near(loadout:getStat("signature", 1), 1.6), "and its signature")
    loadout.hullSensor = h.sensor
    ShipFittingSystem:apply(ship)
    check(near(loadout:getStat("scanRange", 1), 1.3), "and its sensors")
    local LockRange = require("Shared.Helpers.LockRange")
    local Units = require("Shared.Units")
    check(near(LockRange.of(1, 1, LockRange.MEDIUM), Units.km(7.5e7)), "a plain hull holds a medium ship to 75 million km")
    local shown = FitPreview.figures({ scanRange = 2, warpSpool = 1 }, {}, 0, hull("Sphinx"))
    check(near(shown.lockRange, Units.km(1.5e8)), "twice the sensors hold it twice as far")
    check(near(shown.warpSpool, 1.22), "a hull's own bonus is in the figures shown")
    local best = Hulls:getAll()[1]
    for _, other in ipairs(Hulls:getAll()) do if other.sensor > best.sensor then best = other end end
    check(best.name == "Sphinx", "the recon hull has the best sensors")
    local _, npcs = gameWith(ship)
    npcs:setPlayerVisibility(false, 1, false, 1.6)
    local seen = false
    for _, contact in ipairs(npcs:contacts()) do
        if contact == npcs.player then seen = contact.detection == 1.6 end
    end
    check(seen, "others notice it that much farther off")
    npcs:setPlayerVisibility(false, 1, false, 0.45)
    local hunter = npcAt(npcs, 50, "pirate", Factions.Pirate)
    check(npcs:canSee(hunter, ship), "a small signature doesn't throw off a ship already after it")

    PlayerCargo:reset()
    local stock = PlayerCargo:get()
    stock:setCapacity(1e6)
    stock:add(assert(Items:getByName("Steel")).id, 3000)
    PlayerFleet:reset("Hydra")
    local plain = PlayerCargo:weightPenalty("L")
    PlayerFleet:reset("Behemoth")
    local freighter = PlayerCargo:weightPenalty("L")
    check(near(freighter.ratio, plain.ratio * 0.25) and freighter.flightMult > plain.flightMult, "a Behemoth feels a quarter of its load")
    PlayerCargo:reset()
end

print("16. Armor as a share")
do
    check(near(Armor.share(0), 0) and near(Armor.share(10), 0.5) and near(Armor.share(30), 0.75), "10 points stop half, 30 three quarters")
    local figures = FitPreview.figures({ armor = 15, exposedArmor = 10 }, {}, 0)
    ---@type table<string, string>
    local shown = {}
    for _, row in ipairs(FitPreview.rows("defense", figures, figures)) do shown[row.label] = row.after end
    check(shown["Armor"] == "60%" and shown["Armor, Shield Down"] == "71%", "the refit screen shows what it stops")
end

print("17. Modules for one tool, and for going unnoticed")
do
    local ship = flying("Griffin")
    ---@param name string
    ---@return table<string, number>
    local function with(name)
        local def = assert(Fittings:getByName(name), name)
        return ShipFittingSystem:computeStats(ship, { def })
    end
    local bare = ShipFittingSystem:computeStats(ship, {})
    local rig = with("Delver's Rig")
    check(near(rig.rockRate, 1.45) and rig.miningRate == 1 and rig.gasRate == nil, "a Delver's Rig is quick on rock alone")
    local bellows = with("Great Bellows")
    check(near(bellows.gasRate, 1.35) and near(bellows.starRate, 1.35) and bellows.rockRate == nil, "Great Bellows on gas and starlight")
    check(near(with("Ragpicker's Rig").salvageRate, 1.3), "a Ragpicker's Rig on salvage")
    local before, after = FitPreview.figures(bare, {}, 0), FitPreview.figures(with("Nocturne Veil"), {}, 0)
    local gains, costs = FitPreview.changes(before, after, 9)
    ---@param rows FitRow[]
    ---@param label string
    ---@return boolean
    local function has(rows, label)
        for _, row in ipairs(rows) do if row.label == label then return true end end
        return false
    end
    check(has(gains, "Noticed From") and not has(costs, "Noticed From"), "to be noticed from less far is a gain")
    local lit = FitPreview.figures(with("Watchfire Beacon"), {}, 0)
    local _, price = FitPreview.changes(before, lit, 9)
    check(has(price, "Noticed From"), "and from farther a cost")
end

print("18. Only what has to be outside shows on the hull")
do
    local ModuleModels = require("Shared.Gen.Models.ModuleModels")
    for name, look in pairs({ ["Lodestar Scanner"] = "sensor", ["Emberwake Burner"] = "thruster", ["Mending Litany"] = "repair",
        ["Barred Threshold"] = "projector", ["Pickers"] = "rack" }) do
        local kind = ModuleModels.classify(Fittings:getByName(name))
        check(kind == look, name .. " shows a " .. look)
    end
    for _, name in ipairs({ "Aegis Cell", "Gravewrought Plating", "Pulse Drive", "Vault Pod", "Runed Core", "Starfold Drive",
        "Last Light", "Aegis Citadel Core" }) do
        check(ModuleModels.classify(Fittings:getByName(name)) == nil, name .. " is all inside")
    end
end

print(string.format("\ntest-hull-traits: %d passed, %d failed", passed, failed))
if failed > 0 then os.exit(1) end
