local CombatLog = require("Modules.Constructs.Systems.CombatLog")
local CombatStatusHelper = require("Modules.Constructs.Systems.CombatStatusHelper")
local ConstructComponents = require("Modules.Constructs.Components")
local CoreComponents = require("Modules.Core.Components")
local Deception = require("Modules.Constructs.Systems.Deception")
local Factions = require("Modules.NPC.Factions")
local FeedbackCue = require("Shared.Audio.FeedbackCue")
local GravityWellSystem = require("Modules.Physics.Systems.GravityWellSystem")
local NpcLifecycle = require("Modules.NPC.NpcLifecycle")
local ResourceZones = require("Modules.Exploration.Managers.ResourceZones")
local WeaponClassData = require("Shared.Data.WeaponClassData")
local WeaponRegistry = require("Shared.Registries.WeaponRegistry")

--- What comes out of rifts (Config.game.riftEntities): sometimes when one is
--- raked until it opens or torn open by a weapon, and once in a long while
--- out of one nobody touched. It goes for whoever is near.
---
---   Motes  drifts of cold sparks that turn together. They swarm the
---          brightest ship, drink its weapon capacitor dry, then start on the
---          shield and the hull. Flak scatters them; a ship that goes quiet
---          loses them to a brighter one.
---   Husk   a lost ship flying again, with its own guns: badly, then better.
---   Gaunt  long, folded, and quick. It hunts large and capital ships, folds
---          the distance to them, and tears at them close by. It doesn't see
---          anything smaller.
---
--- (The Caller and the Follower come here once they show themselves:
--- RiftHunters.)
---
--- They weaken in gravity, and it burns them: the nearest planet is a way out.
---@alias RiftComer "motes"|"husk"|"gaunt"
---@alias RiftKind RiftComer|"caller"|"follower"

---@class (exact) RiftBrood what came out of a rift together
---@field kind RiftKind
---@field records NpcRecord[]
---@field home NpcPoint where it came out
---@field bornAt number
---@field fedAt number when it last had prey
---@field foldAt number when a Gaunt can fold the distance again
---@field prey Entity|nil
---@field lookAt number when it looks for prey again
---@field scatterUntil number
---@field felt boolean|nil the player was told of the drain
---@field dealt number damage not told to the combat log yet
---@field dealtHull number
---@field tellAt number when it is told next

---@class (exact) RiftEmergence something on its way
---@field kind RiftComer
---@field at NpcPoint
---@field due number

---@class (exact) RiftTear a weapon's hit that may tear a rift, until the step is over
---@field at NpcPoint
---@field lasts number
---@field byPlayer boolean

---@class (exact) RiftEntities
---@field broods RiftBrood[]
---@field coming RiftEmergence[]
---@field tears RiftTear[]
---@field timer number|nil seconds to the next that comes by itself
---@field systemId integer|nil the system all this is in
---@field adopt fun(game: Meridian, kind: RiftKind, record: NpcRecord)
---@field reset fun()
---@field omen fun(game: Meridian, zone: ResourceZone): RiftComer|nil
---@field trace fun(game: Meridian, zone: ResourceZone): string
---@field opened fun(game: Meridian, zone: ResourceZone)
---@field stir fun(game: Meridian, at: NpcPoint)
---@field emerge fun(game: Meridian, kind: RiftComer, at: NpcPoint): RiftBrood|nil
---@field surprise fun(game: Meridian): RiftBrood|nil
---@field struck fun(target: Entity, shooter: Entity|nil, weaponId: integer|string|nil, at: NpcPoint)
---@field job fun(npc: NpcRecord, ctx: NpcSystem): NpcAction
---@field update fun(game: Meridian, dt: number)
local RiftEntities = { broods = {}, coming = {}, tears = {}, timer = nil, systemId = nil }

local WARN, COLD = { 1.0, 0.45, 0.35 }, { 0.66, 0.86, 1.00 }

--- What a Husk may have been: hull model, and its size
local LOST_SHIPS = {
    { archetype = "compact", sizeClass = "small", tough = 0.6 },
    { archetype = "medium", sizeClass = "medium", tough = 1 },
    { archetype = "large", sizeClass = "large", tough = 1.7 },
}

--- How bright each size of ship is to Motes, before what it is doing
local BRIGHTNESS = { small = 0.3, medium = 0.5, large = 0.7, capital = 0.9 }

--- What the log says when one gives up
---@type table<RiftKind, string>
local GONE = {
    motes = "The Motes thin out, and are gone.",
    husk = "The Husk goes dark, and is gone.",
    gaunt = "The Gaunt folds itself away, and is gone.",
    caller = "The Caller goes quiet, and is gone.",
    follower = "The Follower drops back, out of sight.",
}

--- What they are called in the combat log and when they come
---@type table<RiftComer, { name: string, trace: string, unasked: string, warning: string }>
local COMERS = {
    motes = { name = "Motes", trace = "one peak, Motes", unasked = "Motes have", warning = "Motes. They go for the brightest ship." },
    husk = { name = "Husk", trace = "two peaks, a Husk", unasked = "A Husk has", warning = "A Husk. It is still learning to fly." },
    gaunt = { name = "Gaunt", trace = "one long peak, a Gaunt", unasked = "A Gaunt has",
        warning = "A Gaunt. It hunts large and capital ships, and sees nothing smaller." },
}

--- The sizes of ship a Gaunt sees
local GAUNT_SEES = { large = true, capital = true }

local LOOK_EVERY = 3 -- seconds between looks for prey

---@return ConfigGameRiftEntities
local function cfg() return Config.game.riftEntities end

---@param game Meridian
---@return number
local function now(game) return game.simTime or 0 end

---@param a NpcPoint
---@param b NpcPoint
---@return number
local function distance(a, b)
    local dx, dy, dz = a.x - b.x, a.y - b.y, a.z - b.z
    return math.sqrt(dx * dx + dy * dy + dz * dz)
end

--- The system's hostility level, from 0.
---@param game Meridian
---@return integer
local function levelOf(game)
    local _, hostility = game:currentHostility()
    return math.floor(hostility or 0)
end

--- How likely something comes when a rift opens here.
---@param game Meridian
---@return number
local function chanceOf(game)
    local list = cfg().chance
    return list[math.max(1, math.min(#list, levelOf(game) + 1))]
end

---@param game Meridian
---@param roll number 0..1
---@return RiftComer
local function kindOf(game, roll)
    local c = cfg()
    if levelOf(game) >= c.gaunt.from and roll < c.gaunts then return "gaunt" end
    return roll < c.husks and "husk" or "motes"
end

function RiftEntities.reset()
    RiftEntities.broods, RiftEntities.coming, RiftEntities.tears = {}, {}, {}
    RiftEntities.timer, RiftEntities.systemId = nil, nil
end

--- What is behind a rift, waiting: settled by where it stands, so that a
--- Rift Flux Spectrometer can read it before anyone rakes too hard.
---@param game Meridian
---@param zone ResourceZone
---@return RiftComer|nil
function RiftEntities.omen(game, zone)
    local p = zone.position
    local mark = math.abs(p.x * 7.3 + p.y * 13.7 + p.z * 29.1) + (game.currentSystemId or 1) * 7919
    local r = RNG.Create(math.floor(mark % 2147483646) + 1)
    if r:getUniform() >= chanceOf(game) then return nil end
    return kindOf(game, r:getUniform())
end

--- A rift's trace on the spectrometer.
---@param game Meridian
---@param zone ResourceZone
---@return string
function RiftEntities.trace(game, zone)
    local kind = RiftEntities.omen(game, zone)
    if not kind then return "flat, nothing waiting" end
    return COMERS[kind].trace
end

---@param game Meridian
---@param kind RiftComer
---@param at NpcPoint
local function expect(game, kind, at)
    RiftEntities.coming[#RiftEntities.coming + 1] = {
        kind = kind, at = { x = at.x, y = at.y, z = at.z }, due = now(game) + cfg().delay,
    }
end

--- A rift raked too hard has opened.
---@param game Meridian
---@param zone ResourceZone
function RiftEntities.opened(game, zone)
    local kind = RiftEntities.omen(game, zone)
    if not kind then return end
    expect(game, kind, zone.position)
    game:alert("RIFT", "Something is coming through.", WARN)
end

--- A rift was torn open here: something may come through it.
---@param game Meridian
---@param at NpcPoint
function RiftEntities.stir(game, at)
    if math.random() < chanceOf(game) then expect(game, kindOf(game, math.random()), at) end
end

---@param kind RiftKind
---@param records NpcRecord[]
---@param at NpcPoint
---@param t number
---@return RiftBrood
local function enlist(kind, records, at, t)
    ---@type RiftBrood
    local brood = { kind = kind, records = records, home = at, bornAt = t, fedAt = t, foldAt = t + cfg().gaunt.fold.every, lookAt = 0,
        scatterUntil = 0,
        dealt = 0, dealtHull = 0, tellAt = 0 }
    RiftEntities.broods[#RiftEntities.broods + 1] = brood
    return brood
end

--- It is here.
---@param game Meridian
---@param kind RiftComer
---@param at NpcPoint
---@return RiftBrood|nil
function RiftEntities.emerge(game, kind, at)
    if not game.npcs then return nil end
    local c, level, t = cfg(), levelOf(game), now(game)
    ---@type NpcRecord[]
    local records = {}
    if kind == "motes" then
        local count = math.random(c.motes.count[1], c.motes.count[2]) + math.floor(c.motes.perLevel * level)
        for _ = 1, count do
            records[#records + 1] = game.npcs:spawn("motes", game.npcs:near(at, 0.6), math.random(1, 2 ^ 30))
        end
    elseif kind == "gaunt" then
        records[1] = game.npcs:spawn("gaunt", at, math.random(1, 2 ^ 30))
    else
        local was = LOST_SHIPS[math.random(level >= 2 and #LOST_SHIPS or 2)]
        local role = Config.game.npc.roles.husk
        records[1] = game.npcs:spawn("husk", at, math.random(1, 2 ^ 30), {
            faction = role.faction, archetype = was.archetype, sizeClass = was.sizeClass,
            maxHealth = math.floor((role.maxHealth or 0) * was.tough * (1 + c.husk.perLevel * level)),
        })
    end
    if #records == 0 then return nil end
    return enlist(kind, records, at, t)
end

--- One that hunts has shown itself: it fights as the others do from here.
---@param game Meridian
---@param kind RiftKind
---@param record NpcRecord
function RiftEntities.adopt(game, kind, record)
    local p = record.body:getPos()
    enlist(kind, { record }, { x = p.x, y = p.y, z = p.z }, now(game))
end

--- The brood a ship belongs to.
---@param record NpcRecord
---@return RiftBrood|nil
local function broodOf(record)
    for _, brood in ipairs(RiftEntities.broods) do
        for _, r in ipairs(brood.records) do
            if r == record then return brood end
        end
    end
    return nil
end

--- Whether they can see the player's ship at all.
---@param game Meridian
---@return boolean
local function playerSeen(game)
    return game.playerShip ~= nil and not game.playerDead and not game.docked
        and not game.npcs.playerHidden and game.npcs.playerDetection > 0
end

--- Whom a brood goes for: Motes the brightest ship in reach, a Husk the
--- nearest, a Gaunt the nearest large one, and a Follower nobody but the
--- player.
---@param game Meridian
---@param brood RiftBrood
---@param from NpcPoint
---@return Entity|nil
local function findPrey(game, brood, from)
    local reach = cfg().reach
    ---@type Entity|nil, number
    local best, most = nil, 0
    ---@param entity Entity
    ---@param at NpcPoint|nil
    ---@param bright number
    ---@param seen number how far off it shows, as a share
    local function weigh(entity, at, bright, seen)
        local d = at and distance(from, at) or math.huge
        if d > reach * seen then return end
        local score = brood.kind == "motes" and bright * seen * (1 - 0.4 * d / reach) or 1 - d / (reach * 1.01)
        if score > most then best, most = entity, score end
    end
    ---@param size string|integer|nil
    ---@return boolean
    local function sees(size) return brood.kind ~= "gaunt" or GAUNT_SEES[tostring(size)] == true end
    for _, record in ipairs(game.npcs.records) do
        if brood.kind ~= "follower" and sees(record.pilot.stats.sizeClass) and record.faction ~= Factions.Rift and record.faction ~= Factions.Shape and not record.disguise and NpcLifecycle:isActive(record) and record.body then
            weigh(record.entity, record.body:getPos(), (game.npcs:loudness(record)), 1)
        end
    end
    local ship = game.playerShip
    if ship and playerSeen(game) then
        local targetable = ship:get(ConstructComponents.Targetable)
        local size = targetable and targetable:getSizeClass() or "medium"
        if not sees(size) then return best end
        local bright = BRIGHTNESS[tostring(size)] or 0.5
        if game.playerBattery and game.playerBattery:isFiring() then bright = bright + 0.35 end
        weigh(ship, game:shipPosition(), bright, game.npcs.playerDetection * Deception.signature(game))
    end
    return best
end

--- One comes out of a rift nobody touched, if there is a ship near one.
---@param game Meridian
---@return RiftBrood|nil
function RiftEntities.surprise(game)
    local c = cfg().surprise
    if not game.npcs or levelOf(game) < c.from then return nil end
    ---@type ResourceZone[]
    local near = {}
    for _, z in ipairs(ResourceZones.zones) do
        if z.kind == "rift" and z.remaining >= 1 then
            local here = game:shipPosition()
            local close = here ~= nil and playerSeen(game) and distance(here, z.position) <= c.reach
            for _, record in ipairs(game.npcs.records) do
                if close then break end
                close = NpcLifecycle:isActive(record) and record.body ~= nil
                    and distance(record.body:getPos(), z.position) <= c.reach
            end
            if close then near[#near + 1] = z end
        end
    end
    if #near == 0 then return nil end
    local zone = near[math.random(#near)]
    local kind = kindOf(game, math.random())
    local brood = RiftEntities.emerge(game, kind, zone.position)
    if not brood then return nil end
    local here = game:shipPosition()
    if here and distance(here, zone.position) <= c.reach then
        FeedbackCue.emit("rift_open")
        game:alert("RIFT", string.format("%s come out of %s. Nobody touched it.", COMERS[kind].unasked, zone.name), WARN)
    else
        game:logMessage(string.format("Distress call from near %s: \"Nobody touched it. Nobody touched it.\"", zone.name), COLD)
    end
    return brood
end

--- A shot hit something: flak scatters Motes, and a warhead of raw remnant
--- may tear a rift. (The rift waits for `update`: this is called from the
--- middle of the shots' step.)
---@param target Entity
---@param shooter Entity|nil
---@param weaponId integer|string|nil
---@param at NpcPoint
function RiftEntities.struck(target, shooter, weaponId, at)
    local game = Meridian
    if not game or type(weaponId) ~= "number" then return end
    local weapon = WeaponRegistry:get(math.floor(weaponId))
    if weapon and weapon.tears and math.random() < (weapon.tearChance or 0) then
        RiftEntities.tears[#RiftEntities.tears + 1] = {
            at = { x = at.x, y = at.y, z = at.z }, lasts = weapon.tears,
            byPlayer = shooter ~= nil and shooter == game.playerShip,
        }
    end
    if #RiftEntities.broods == 0 then return end
    local profile = WeaponClassData.forWeaponId(weaponId)
    if not profile or not profile.antiSwarm then return end
    for _, brood in ipairs(RiftEntities.broods) do
        for _, record in ipairs(brood.kind == "motes" and brood.records or {}) do
            if record.entity == target and now(game) >= brood.scatterUntil then
                brood.scatterUntil = now(game) + cfg().motes.scatter
                for _, mote in ipairs(brood.records) do
                    if NpcLifecycle:isAlive(mote) then mote.pilot:clearActions(mote) end
                end
                return
            end
        end
    end
end

--- What something out of a rift does next (Think).
---@param npc NpcRecord
---@param ctx NpcSystem
---@return NpcAction
function RiftEntities.job(npc, ctx)
    -- (required here: the actions reach back to the ships' systems)
    local Actions = require("Modules.NPC.Actions")
    local brood = broodOf(npc)
    local game = ctx.game
    if not brood then return Actions.Wait(5, "Drifting") end
    if now(game) < brood.scatterUntil and npc.body then
        local p, dir, far = npc.body:getPos(), ctx.rng:getDir3(), cfg().motes.flee
        return Actions.MoveTo({ x = p.x + dir.x * far, y = p.y + dir.y * far, z = p.z + dir.z * far }, 0.5, "Scattering")
    end
    local prey = brood.prey
    if prey and NpcLifecycle:isAlive(prey) then
        if brood.kind == "gaunt" then return Actions.Orbit(prey, cfg().gaunt.range * 0.4, 4, LOOK_EVERY, "Hunting") end
        if brood.kind ~= "motes" then return Actions.Attack(prey) end
        return Actions.Orbit(prey, cfg().motes.range * 0.4, 6, LOOK_EVERY, "Swarming")
    end
    return Actions.Orbit(brood.home, 1.5, 45, LOOK_EVERY, "Drifting")
end

---@param banks { charge: number }[]
---@param asked number
---@return number|nil remainingFraction nil when the capacitor absorbed the full drain
local function drainCapacitor(banks, asked)
    ---@type number
    local want = asked
    for _, bank in ipairs(banks) do
        ---@type number
        local take = want < bank.charge and want or bank.charge
        bank.charge = bank.charge - take
        want = want - take
        if want <= 0 then return nil end
    end
    return want / (asked > 1e-6 and asked or 1e-6)
end

--- Motes on a ship: its weapon capacitor first, then the shield, then the
--- hull. (A Gaunt has no use for the capacitor.)
---@param game Meridian
---@param brood RiftBrood
---@param record NpcRecord
---@param prey Entity
---@param amount number seconds of it, by how strong they are here
local function drink(game, brood, record, prey, amount)
    local motes = brood.kind == "motes"
    local c = motes and cfg().motes or cfg().gaunt
    local isPlayer = prey == game.playerShip
    if isPlayer and game.debugGod then return end
    if isPlayer and not brood.felt then
        brood.felt = true
        game:notify(motes and "The Motes are drinking the weapon capacitor. Flak scatters them, and gravity weakens them."
            or "The Gaunt is tearing at the ship. It folds back when you run: hold it off, or find gravity.", COLD)
    end
    ---@type number
    local thirst = 1 -- how much of it the capacitor couldn't give
    local capacitor = motes and prey:get(ConstructComponents.WeaponCapacitor)
    if capacitor then
        local remaining = drainCapacitor(capacitor:getBanks(), cfg().motes.drain * amount)
        if not remaining then return end
        thirst = remaining
    end
    -- The ship gives the rest
    local health = prey:get(CoreComponents.Health)
    if not health or health:isDestroyed() then return end
    local damage = c.bite * amount * thirst
    local hull = damage
    local defense = prey:get(ConstructComponents.Defense)
    if defense then hull = defense:applyDamage(damage) end
    if hull > 0 then health:setCurrentHealth(math.max(0, health:getCurrentHealth() - hull)) end
    -- (told once a second, not each step)
    brood.dealt, brood.dealtHull = brood.dealt + damage, brood.dealtHull + hull
    if now(game) >= brood.tellAt or health:isDestroyed() then
        CombatLog:report(record.entity, record.faction, prey, brood.dealt, brood.dealtHull, health:isDestroyed(), nil,
            motes and COMERS.motes.name or COMERS.gaunt.name)
        brood.dealt, brood.dealtHull, brood.tellAt = 0, 0, now(game) + 1
    end
end

--- Gravity weakens it, and burns it (never quite to nothing); a Husk's aim
--- comes back to it.
---@param brood RiftBrood
---@param record NpcRecord
---@param age number
---@param dt number
---@return number strength 0..1
local function wane(brood, record, age, dt)
    local c = cfg()
    local depth = GravityWellSystem:depthAt(record.body:getPos())
    local strength = 1 - c.well.weaken * depth
    local flight = record.entity:get(ConstructComponents.ShipFlightControl)
    if flight then
        flight.waning = strength
        if brood.kind == "husk" then
            flight.unsteady = math.min(1, c.husk.clumsy + (1 - c.husk.clumsy) * age / c.husk.learns)
        end
    end
    local health = depth > 0 and record.entity:get(CoreComponents.Health)
    if health and not health:isDestroyed() then
        local least = health:getMaxHealth() * 0.05
        if health:getCurrentHealth() > least then
            health:setCurrentHealth(math.max(least,
                health:getCurrentHealth() - health:getMaxHealth() * c.well.burn * depth * dt))
        end
    end
    return strength
end

--- A Gaunt folds the distance: far from its prey one moment, beside it the
--- next. Interdiction and gravity stop it.
---@param game Meridian
---@param brood RiftBrood
---@param record NpcRecord
---@param at NpcPoint its prey's place
local function fold(game, brood, record, at)
    local c = cfg().gaunt
    local p = record.body:getPos()
    local d = distance(p, at)
    if now(game) < brood.foldAt or d <= c.range * 1.5 or GravityWellSystem:depthAt(p) > 0
        or CombatStatusHelper.isInterdicted(record) then return end
    brood.foldAt = now(game) + c.fold.every
    -- (as far as it can, and never on top of the ship)
    local left = math.max(c.range * 0.6, d - c.fold.reach)
    local k = left / d
    record.body:setPos(Position(at.x + (p.x - at.x) * k, at.y + (p.y - at.y) * k, at.z + (p.z - at.z) * k))
end

--- One brood's step.
---@param game Meridian
---@param brood RiftBrood
---@param dt number
---@return boolean stays
local function live(game, brood, dt)
    local c, t = cfg(), now(game)
    for i = #brood.records, 1, -1 do
        local r = brood.records[i]
        if not NpcLifecycle:isAlive(r) or not NpcLifecycle:isAlive(r.entity) then table.remove(brood.records, i) end
    end
    local first = brood.records[1]
    if not first then return false end
    if t >= brood.lookAt then
        brood.lookAt = t + LOOK_EVERY
        local prey = findPrey(game, brood, first.body:getPos())
        if prey ~= brood.prey then
            brood.prey = prey
            for _, r in ipairs(brood.records) do r.pilot:clearActions(r) end
        end
        if prey then brood.fedAt = t end
    end
    if t - brood.bornAt > c.stay or t - brood.fedAt > c.idle then
        local here = game:shipPosition()
        if here and distance(here, first.body:getPos()) <= c.reach then
            game:logMessage(GONE[brood.kind], COLD)
        end
        for _, r in ipairs(brood.records) do game.npcs:remove(r, "gone back") end
        return false
    end
    local prey = brood.prey
    local at = prey and NpcLifecycle:isAlive(prey) and game.npcs:positionOf(prey) or nil
    for _, r in ipairs(brood.records) do
        local strength = wane(brood, r, t - brood.bornAt, dt)
        local bites = brood.kind == "motes" and c.motes.range or brood.kind == "gaunt" and c.gaunt.range or 0
        if prey and at and bites > 0 and t >= brood.scatterUntil and (prey ~= game.playerShip or playerSeen(game)) then
            if brood.kind == "gaunt" then fold(game, brood, r, at) end
            if distance(r.body:getPos(), at) <= bites then drink(game, brood, r, prey, strength * dt) end
        end
    end
    return true
end

--- A hit that tears a rift open, now that the shots' step is over.
---@param game Meridian
---@param tear RiftTear
local function rip(game, tear)
    if GravityWellSystem:depthAt(Position(tear.at.x, tear.at.y, tear.at.z)) > 0 then
        if tear.byPlayer then game:notify("Gravity holds the wall here. No rift opens.", COLD) end
        return
    end
    ResourceZones:tear(game, tear.at, tear.lasts)
    FeedbackCue.emit("rift_open")
    game:alert("RIFT", "A rift has been torn open.", WARN)
    if tear.byPlayer then
        require("Modules.NPC.Reputation"):modify("vesperate", -0.04)
        require("Modules.NPC.RiftHunters").opened(game)
    end
    RiftEntities.stir(game, tear.at)
end

--- Each step.
---@param game Meridian
---@param dt number
function RiftEntities.update(game, dt)
    if not game.npcs or not game:isTravelGame() or not game.galaxy then
        RiftEntities.tears = {}
        return
    end
    if RiftEntities.systemId ~= game.currentSystemId then
        if RiftEntities.systemId then -- (left behind)
            RiftEntities.broods, RiftEntities.coming, RiftEntities.tears = {}, {}, {}
        end
        RiftEntities.systemId = game.currentSystemId
    end
    if #RiftEntities.tears > 0 then
        local tears = RiftEntities.tears
        RiftEntities.tears = {}
        for _, tear in ipairs(tears) do rip(game, tear) end
    end
    for i = #RiftEntities.coming, 1, -1 do
        local e = RiftEntities.coming[i]
        if now(game) >= e.due then
            table.remove(RiftEntities.coming, i)
            if RiftEntities.emerge(game, e.kind, e.at) then game:alert("RIFT", COMERS[e.kind].warning, WARN) end
        end
    end
    for i = #RiftEntities.broods, 1, -1 do
        if not live(game, RiftEntities.broods[i], dt) then table.remove(RiftEntities.broods, i) end
    end
    if game.playerDead then return end
    local c = cfg().surprise
    if not RiftEntities.timer then RiftEntities.timer = c.every[1] + (c.every[2] - c.every[1]) * math.random() end
    RiftEntities.timer = RiftEntities.timer - dt
    if RiftEntities.timer > 0 then return end
    RiftEntities.timer = not RiftEntities.surprise(game) and c.retry or nil
end

return RiftEntities
