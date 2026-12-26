local Actions = require("Modules.NPC.Actions")
local BountyMoves = require("Modules.NPC.BountyMoves")
local BountyBoard = require("Modules.Economy.Managers.BountyBoard")
local Comms = require("Modules.NPC.Comms")
local Common = require("Modules.NPC.Encounters.Common")
local ConstructComponents = require("Modules.Constructs.Components")
local CoreComponents = require("Modules.Core.Components")
local Deception = require("Modules.Constructs.Systems.Deception")
local Factions = require("Modules.NPC.Factions")
local GravityWellSystem = require("Modules.Physics.Systems.GravityWellSystem")
local NpcLifecycle = require("Modules.NPC.NpcLifecycle")
local PhysicsComponents = require("Modules.Physics.Components")
local PlayerWallet = require("Modules.Economy.Managers.PlayerWallet")
local Registry = require("Core.ECS.Registry")
local SignalTracker = require("Modules.Sensors.SignalTracker")

--- What a bounty target does besides shoot, and what else a hunt may turn
--- out to be (Config.game.bounties.tricks, .events).
---
--- Tricks: none for the least of them, up to three for a dreadnought, and a
--- nemesis one more (BountyBoard.tricksOf: always the same for a name). The
--- board never says which: the player finds out in the fight.
---
--- - vanish: hurt, it cloaks and leaves false copies on the sensors. A pulse
---   tells them apart, and so does a scan of the right one.
--- - help: at half hull it calls for more ships. Kill it first, or jam it.
--- - traps: it waits among asteroids, drops mines behind it, and breaks for
---   the nearest rocks or gravity well when hurt.
--- - link: its escorts feed its shield, which holds while one of them is by
---   it. Kill them first, or draw it away from them.
--- - overload: it stops firing to charge its guns, fires them all at several
---   times their strength, and is weak for a while after.
--- - turrets: it has set guns round the place where the player finds it.
--- - swarm: it sends out small drones that eat the player's shield. They die
---   with it.
--- - last, mirror, jam: BountyMoves.
---
--- Events: some hunts have one, and the board says nothing about it.
---
--- - bribe: nearly beaten, it offers to pay to be let go. Hail it to accept.
---   It owes the player for that, or comes back worse.
--- - caught: the player finds it in the middle of something.
--- - setup: the posting is bait. Its friends come in, and the reward goes up.
---@class (exact) BountyFalseCopy
---@field key string its track
---@field entity Entity what the sensors hang it on
---@field body RigidBody
---@field drift NpcPoint how it moves, a second
---@field label string what the sensors call it: the same as the real one
---@field sizeClass string|nil

---@class (exact) BountyMine
---@field owner NpcRecord
---@field faction string
---@field entity Entity
---@field body RigidBody
---@field label WorldLabel
---@field laidAt number

--- One hunt, while its target is in the player's system.
---@class (exact) BountyHunt
---@field record NpcRecord
---@field vanishAt number when it can next vanish
---@field vanishes integer how often it has
---@field hiddenUntil number|nil
---@field lastSeen NpcPoint|nil where it vanished
---@field copies BountyFalseCopy[]
---@field callEnds number|nil it is calling for help until then
---@field called boolean|nil it has made its one call
---@field mineAt number when it can next lay a mine
---@field mines integer how many it has laid
---@field covered boolean|nil it has made its run for cover
---@field offerEnds number|nil its offer stands until then
---@field offerHull number|nil its hull when it made it
---@field offerCredits integer|nil
---@field fleeAt number|nil what the offer put off
---@field freighter NpcRecord|nil whoever it was robbing
---@field fought boolean|nil the player is close, and it has been hit
---@field linked NpcRecord[]|nil the escorts that feed its shield
---@field tethers table<NpcRecord, MiningBeam>|nil what is seen of that
---@field linkHeld boolean|nil
---@field surge BountySurge|nil its overload, while it lasts
---@field surgeAt number|nil when it can next overload
---@field guns NpcRecord[]|nil the turrets it set
---@field gunsDown boolean|nil
---@field swarm NpcRecord[]|nil the drones it sent out
---@field swarms integer|nil how often it has
---@field swarmAt number|nil when it can next send some
---@field at NpcPoint|nil where it was last
---@field move BountyMove|nil what it is doing with its ship (BountyMoves), one thing at a time
---@field due table<string, number>|nil when it can next do each

---@class (exact) BountySurge
---@field phase "charge"|"fire"|"weak"
---@field began number
---@field ends number
---@field glow Entity|nil the light of its guns

--- A bribed target flying to a gate before its debt or nemesis is committed.
---@class (exact) BountyDeparting
---@field record NpcRecord
---@field contract BountyContract
---@field callsign string
---@field tier integer
---@field hull number baseline hull fraction when the bribe was accepted
---@field guardHulls table<NpcRecord, number> baseline hull fractions for surviving guards
---@field outcome "debt"|"nemesis"

---@class (exact) BountyTricks
---@field hunts table<BountyContract, BountyHunt>
---@field mines BountyMine[]
---@field helper { record: NpcRecord, leavesAt: number }|nil someone the player let go, paying it back
---@field dark NpcRecord[] turrets whose owner is gone
---@field departing BountyDeparting[] bribed targets flying to a gate
---@field copySerial integer
---@field createCopy fun(at: NpcPoint): Entity, RigidBody
---@field createMine fun(at: NpcPoint): Entity, RigidBody
---@field createGlow fun(at: NpcPoint, color?: number[]): Entity
---@field createTether fun(): MiningBeam
---@field destroyEntity fun(entity: Entity)
---@field blast fun(game: Meridian, at: NpcPoint, size?: number)
---@field shine fun(game: Meridian, glow: Entity|nil, record: NpcRecord, away: number, intensity: number)
---@field hit fun(by: NpcRecord, target: Entity, share: number, weapon: string)
---@field engage fun(game: Meridian, record: NpcRecord)
---@field cover fun(game: Meridian, from: NpcPoint, reach: number): NpcPoint|nil, "rocks"|"well"|nil
---@field sendAway fun(game: Meridian, record: NpcRecord)
---@field reset fun()
---@field clear fun()
---@field hidden fun(record: NpcRecord|nil): boolean
---@field lastSeen fun(record: NpcRecord): NpcPoint|nil
---@field copies fun(): BountyFalseCopy[]
---@field pulsed fun(game: Meridian): boolean
---@field scanned fun(game: Meridian, track: SignalTrack): boolean
---@field answer fun(game: Meridian, record: NpcRecord): boolean
---@field claimed fun(game: Meridian, contract: BountyContract)
---@field lay fun(game: Meridian, record: NpcRecord)
---@field update fun(game: Meridian, dt: number)
local BountyTricks = {
    ---@type table<BountyContract, BountyHunt>
    hunts = {},
    ---@type BountyMine[]
    mines = {},
    helper = nil,
    ---@type NpcRecord[]
    dark = {},
    ---@type BountyDeparting[]
    departing = {},
    copySerial = 0,
}

local WARN, GOLD, GOOD = Common.WARN, { 1.0, 0.82, 0.3 }, { 0.45, 0.95, 0.6 }
local MINE_COLOR = { 1.0, 0.30, 0.20 }
local FEEDING = "Feeding a shield"
local GLOW_COLOR = { 1.0, 0.55, 0.18 }

---@return BountyTricksConfig
local function tricks() return Config.game.bounties.tricks end
---@return BountyEventsConfig
local function events() return Config.game.bounties.events end

------------------------------------------------------------------------------
-- What it is made of: entities (replaced by the tests, which have no engine)

---@param at NpcPoint
---@return Entity entity, RigidBody body
function BountyTricks.createCopy(at)
    local entity = require("Modules.PhysicalEntity")("FalseContact", BountyTricks.copySerial, PhysicsComponents.RigidBody())
    local body = RigidBody.CreateSphere()
    body:setKinematic(true)
    body:setCollidable(false)
    body:setPos(Position(at.x, at.y, at.z))
    assert(entity:get(PhysicsComponents.RigidBody)):setRigidBody(body)
    assert(entity:get(PhysicsComponents.Transform)):setPos(Position(at.x, at.y, at.z))
    return entity, body
end

---@param at NpcPoint
---@return Entity entity, RigidBody body
function BountyTricks.createMine(at)
    local Rendering = require("Modules.Rendering.Components")
    local size = tricks().traps.size
    local entity = require("Modules.PhysicalEntity")("SpaceMine", BountyTricks.copySerial, PhysicsComponents.RigidBody(),
        Rendering.PointLight(Color.from(MINE_COLOR, 1.0), 0.6, 1.5),
        Rendering.Render(require("Shared.Gen.Models.PropModels").getLootCanisterModel(MINE_COLOR)))
    local body = RigidBody.CreateBox()
    body:setKinematic(true)
    body:setCollidable(false)
    body:setPos(Position(at.x, at.y, at.z))
    body:setScale(size)
    assert(entity:get(PhysicsComponents.RigidBody)):setRigidBody(body)
    local transform = assert(entity:get(PhysicsComponents.Transform))
    transform:setPos(Position(at.x, at.y, at.z))
    transform:setScale(size)
    return entity, body
end

--- The light of guns about to go off, and the like.
---@param at NpcPoint
---@param color number[]|nil
---@return Entity
function BountyTricks.createGlow(at, color)
    local Rendering = require("Modules.Rendering.Components")
    local entity = require("Modules.PhysicalEntity")("GunGlow", BountyTricks.copySerial,
        Rendering.PointLight(Color.from(color or GLOW_COLOR, 1.0), 0.6, 0))
    assert(entity:get(PhysicsComponents.Transform)):setPos(Position(at.x, at.y, at.z))
    return entity
end

--- The beam an escort feeds a shield through.
---@return MiningBeam
function BountyTricks.createTether() return require("Modules.Constructs.Systems.MiningBeam").new() end

--- Take one of them out of the scene.
---@param entity Entity
function BountyTricks.destroyEntity(entity)
    if entity:isValid() then Registry:destroyEntity(entity, Enums.Registry.EntityDestroyMode.DestroyChildren) end
end

--- Such a light where the player sees it, on their side of the ship.
---@param game Meridian
---@param glow Entity|nil
---@param record NpcRecord
---@param away number
---@param intensity number
function BountyTricks.shine(game, glow, record, away, intensity)
    local here = game:shipPosition()
    local transform = glow and glow:get(PhysicsComponents.Transform)
    local light = glow and glow:get(require("Modules.Rendering.Components").PointLight)
    if here and transform and away > 0 then
        local p, k = record.body:getPos(), record.body:getBoundingRadius() * 1.4 / away
        transform:setPos(Position(p.x + (here.x - p.x) * k, p.y + (here.y - p.y) * k, p.z + (here.z - p.z) * k))
    end
    if light then light:setIntensity(intensity) end
end

--- Something goes off: a mine, or as big as `size`.
---@param game Meridian
---@param at NpcPoint
---@param size number|nil
function BountyTricks.blast(game, at, size)
    local k = (size or 0.04) / 0.04
    local combat = game.weaponCombat
    if combat then
        combat.explosions[#combat.explosions + 1] = require("Modules.Constructs.Entities.ExplosionEffectEntity")(
            BountyTricks.copySerial, { position = Position(at.x, at.y, at.z), size = 0.04 * k, duration = 1.4 * math.sqrt(k),
                flare = false, lightIntensity = 1.5 * k, lightRadius = 0.6 * k })
    end
    require("Shared.Audio.Sfx").playExplosion(at, k > 2 and "large" or "small")
end

---@param entity Entity
---@param body RigidBody
---@param by NpcPoint
local function shift(entity, body, by)
    local p = body:getPos()
    local at = Position(p.x + by.x, p.y + by.y, p.z + by.z)
    body:setPos(at)
    local transform = entity:get(PhysicsComponents.Transform)
    if transform then transform:setPos(at) end
end

------------------------------------------------------------------------------
-- Vanish and decoys

---@param record NpcRecord|nil
---@return BountyHunt|nil
local function huntOf(record)
    if not record then return nil end
    for _, hunt in pairs(BountyTricks.hunts) do
        if hunt.record == record then return hunt end
    end
    return nil
end

--- Whether a target is cloaked: the sensors can't tell it from its copies.
---@param record NpcRecord|nil
---@return boolean
function BountyTricks.hidden(record)
    local hunt = huntOf(record)
    return hunt ~= nil and hunt.hiddenUntil ~= nil
end

---@param record NpcRecord
---@return NpcPoint|nil
function BountyTricks.lastSeen(record)
    local hunt = huntOf(record)
    return hunt and hunt.lastSeen
end

---@return BountyFalseCopy[]
function BountyTricks.copies()
    ---@type BountyFalseCopy[]
    local out = {}
    for _, hunt in pairs(BountyTricks.hunts) do
        for _, copy in ipairs(hunt.copies) do out[#out + 1] = copy end
    end
    return out
end

---@param copy BountyFalseCopy
local function dropCopy(copy)
    SignalTracker.tracks[copy.key] = nil
    if SignalTracker.selected == copy.key then
        SignalTracker.selected, SignalTracker.scanning = nil, false
    end
    BountyTricks.destroyEntity(copy.entity)
end

--- Send a ship at the player, guns live.
---@param game Meridian
---@param record NpcRecord
function BountyTricks.engage(game, record)
    if record.battery then record.battery:setAIActive(true) end
    if not game.playerShip or game.npcs:isFighting(record) or record.fleeing then return end
    record.pilot:clearActions(record)
    record.pilot:pushAction(Actions.Attack(game.playerShip))
end

--- It is seen again, and its copies are gone.
---@param game Meridian
---@param hunt BountyHunt
local function uncloak(game, hunt)
    hunt.hiddenUntil = nil
    for _, copy in ipairs(hunt.copies) do dropCopy(copy) end
    hunt.copies = {}
    hunt.vanishAt = Common.now(game) + tricks().vanish.every
    if NpcLifecycle:isAlive(hunt.record) then BountyTricks.engage(game, hunt.record) end
end

---@param game Meridian
---@param contract BountyContract
---@param hunt BountyHunt
local function vanish(game, contract, hunt)
    local c, record = tricks().vanish, hunt.record
    local at = record.body:getPos()
    hunt.vanishes = hunt.vanishes + 1
    hunt.hiddenUntil = Common.now(game) + c.lasts
    hunt.lastSeen = { x = at.x, y = at.y, z = at.z }
    -- The sensors start from nothing: its track, and the player's lock on it
    SignalTracker.tracks[SignalTracker.shipKey(record.entity)] = nil
    if game:isTarget(record.entity) then game:releaseTarget(record.entity, true) end
    for _ = 1, c.copies do
        BountyTricks.copySerial = BountyTricks.copySerial + 1
        local dir = Common.away({ x = 0, y = 0, z = 0 }, 1)
        local far, pace = 0.5 + math.random(), c.drift * (0.7 + 0.6 * math.random())
        local entity, body = BountyTricks.createCopy({ x = at.x + dir.x * far, y = at.y + dir.y * far, z = at.z + dir.z * far })
        hunt.copies[#hunt.copies + 1] = {
            key = "copy:" .. BountyTricks.copySerial, entity = entity, body = body,
            drift = { x = dir.x * pace, y = dir.y * pace, z = dir.z * pace },
            label = string.format("'%s' (estimate)", contract.callsign), sizeClass = record.pilot.stats.sizeClass,
        }
    end
    if record.battery then record.battery:setAIActive(false) end
    -- (one already running for a gate keeps running)
    if game.playerShip and not record.fleeing then
        record.pilot:clearActions(record)
        record.pilot:pushAction(Actions.Flee(game.playerShip, c.away, c.lasts))
    end
    Comms.emitBountyLine(game, record, contract, "vanish")
    game:alert("TARGET CLOAKED", string.format("'%s' has vanished among %d signals. A pulse will show which is real.",
        contract.callsign, c.copies + 1), WARN)
end

--- The player's pulse went out: whatever hides within its reach is found.
---@param game Meridian
---@return boolean found
function BountyTricks.pulsed(game)
    local here, found = game:shipPosition(), false
    if not here then return false end
    for contract, hunt in pairs(BountyTricks.hunts) do
        if hunt.hiddenUntil and Common.distance(hunt.record.body:getPos(), here) <= tricks().vanish.pulseReach then
            uncloak(game, hunt)
            found = true
            game:notify(string.format("The pulse finds '%s'. The false signals fade.", contract.callsign), GOLD)
        end
    end
    return found
end

--- A scan has named a signal: a false copy (gone, and not named), or the
--- target itself.
---@param game Meridian
---@param track SignalTrack
---@return boolean falseCopy
function BountyTricks.scanned(game, track)
    for contract, hunt in pairs(BountyTricks.hunts) do
        for i, copy in ipairs(hunt.copies) do
            if copy.key == track.key then
                table.remove(hunt.copies, i)
                dropCopy(copy)
                game:notify("A false signal. Nothing is there.", GOLD)
                return true
            end
        end
        if hunt.hiddenUntil and SignalTracker.shipKey(hunt.record.entity) == track.key then
            uncloak(game, hunt)
            game:notify(string.format("The scan finds '%s'. The false signals fade.", contract.callsign), GOLD)
        end
    end
    return false
end

---@param game Meridian
---@param contract BountyContract
---@param hunt BountyHunt
---@param near boolean the player is in the fight
---@param hull number
---@param dt number
local function stepVanish(game, contract, hunt, near, hull, dt)
    local c, t = tricks().vanish, Common.now(game)
    if hunt.hiddenUntil then
        for _, copy in ipairs(hunt.copies) do
            shift(copy.entity, copy.body, { x = copy.drift.x * dt, y = copy.drift.y * dt, z = copy.drift.z * dt })
        end
        if t >= hunt.hiddenUntil then uncloak(game, hunt) end
    elseif near and hull <= c.hull and hunt.vanishes < c.times and t >= hunt.vanishAt
        and not hunt.callEnds and not BountyMoves.busy(hunt) then
        vanish(game, contract, hunt)
    end
end

------------------------------------------------------------------------------
-- Call for help

--- Whether the player is drowning out a ship's comms: a Hushbox near it, or
--- a wail or a Silence Engine still on it.
---@param game Meridian
---@param record NpcRecord
---@return boolean
local function jammed(game, record)
    if Deception.hushed(game, record.body:getPos()) then return true end
    if record.silencedUntil and Common.now(game) < record.silencedUntil then return true end
    local flight = record.entity:get(ConstructComponents.ShipFlightControl)
    return flight ~= nil and flight.jamMult ~= nil and Engine:getTime() <= (flight.jamUntil or 0)
end

--- Ships of a target's clan come in from out of sight, straight at the player.
---@param game Meridian
---@param contract BountyContract
---@param record NpcRecord
---@param count integer
local function reinforce(game, contract, record, count)
    local tier = BountyBoard.tier(contract.tier)
    local at = Common.away(record.body:getPos(), tricks().help.distance)
    for i = 1, count do
        local role = tier.escortRoles and (tier.escortRoles[i] or tier.escortRoles[#tier.escortRoles]) or "pirateScout"
        local friend = game.npcs:spawn(role, game.npcs:near(at, 0.8), math.random(1, 2 ^ 30), { faction = record.faction })
        if friend then
            -- (its guards from here: they stay in its fight, and leave when it does)
            game.npcs:assignGuard(friend, record)
            BountyTricks.engage(game, friend)
        end
    end
end

---@param game Meridian
---@param contract BountyContract
---@param hunt BountyHunt
---@param near boolean
---@param hull number
local function stepHelp(game, contract, hunt, near, hull)
    local c, t, record = tricks().help, Common.now(game), hunt.record
    if hunt.callEnds then
        if jammed(game, record) then
            hunt.callEnds = nil
            game:notify(string.format("The call from '%s' is jammed. Nobody heard it.", contract.callsign), GOOD)
        elseif t >= hunt.callEnds then
            hunt.callEnds = nil
            reinforce(game, contract, record, c.ships)
            game:alert("REINFORCEMENTS", string.format("Friends of '%s' have arrived.", contract.callsign), WARN)
        end
    elseif near and not hunt.called and not hunt.hiddenUntil and not hunt.offerEnds and hull <= c.hull then
        hunt.called = true
        hunt.callEnds = t + c.takes
        Comms.emitBountyLine(game, record, contract, "help")
        game:alert("CALLING FOR HELP", string.format("'%s' is calling for help: %d seconds. Finish it, or jam it.",
            contract.callsign, c.takes), WARN)
    end
end

------------------------------------------------------------------------------
-- Traps and terrain

---@param index integer
local function removeMine(index)
    local mine = table.remove(BountyTricks.mines, index)
    local labels = Meridian and Meridian.labeledEntities or {}
    for i = #labels, 1, -1 do
        if labels[i] == mine.label then table.remove(labels, i) end
    end
    BountyTricks.destroyEntity(mine.entity)
end

--- Leave a mine where a ship is.
---@param game Meridian
---@param record NpcRecord
function BountyTricks.lay(game, record)
    BountyTricks.copySerial = BountyTricks.copySerial + 1
    local p = record.body:getPos()
    local entity, body = BountyTricks.createMine({ x = p.x, y = p.y, z = p.z })
    ---@type WorldLabel
    local label = { entity = entity, label = "Mine", color = MINE_COLOR }
    if game.labeledEntities then table.insert(game.labeledEntities, label) end
    table.insert(BountyTricks.mines, { owner = record, faction = record.faction, entity = entity, body = body,
        label = label, laidAt = Common.now(game) })
end

--- Take a share of all a ship can take, shield first.
---@param by NpcRecord
---@param target Entity
---@param share number
---@param weapon string
function BountyTricks.hit(by, target, share, weapon)
    local health, defense = target:get(CoreComponents.Health), target:get(ConstructComponents.Defense)
    if not health or health:isDestroyed() then return end
    local damage = share * (health:getMaxHealth() + (defense and defense:getMaxShield() or 0))
    local hull = defense and defense:applyDamage(damage) or damage
    if hull > 0 then health:setCurrentHealth(math.max(0, health:getCurrentHealth() - hull)) end
    require("Modules.Constructs.Systems.CombatLog"):report(by.entity, by.faction, target, damage, hull,
        health:isDestroyed(), nil, weapon)
end

--- Mines wake to the player's ship, creep after it, and go off beside it.
---@param game Meridian
---@param dt number
local function stepMines(game, dt)
    local c, t = tricks().traps, Common.now(game)
    local here = game:shipPosition()
    local ship = game.playerShip
    local seen = here ~= nil and ship ~= nil and not game.playerDead and not game.docked
    for i = #BountyTricks.mines, 1, -1 do
        local mine = BountyTricks.mines[i]
        local age = t - mine.laidAt
        if age > c.lasts then
            removeMine(i)
        elseif here and ship and seen and age >= c.arms then
            local p = mine.body:getPos()
            local d = Common.distance(p, here)
            if d <= c.blast then
                BountyTricks.blast(game, { x = p.x, y = p.y, z = p.z })
                removeMine(i)
                if not game.debugGod then BountyTricks.hit(mine.owner, ship, c.damage, "Mine") end
            elseif d <= c.wakes then
                local k = c.speed * dt / d
                shift(mine.entity, mine.body, { x = (here.x - p.x) * k, y = (here.y - p.y) * k, z = (here.z - p.z) * k })
            end
        end
    end
end

--- The nearest cover to run to: rocks of a belt or a ring, or the inside of
--- a planet's or moon's gravity well.
---@param game Meridian
---@param from NpcPoint
---@param reach number
---@return NpcPoint|nil spot
---@return "rocks"|"well"|nil kind
function BountyTricks.cover(game, from, reach)
    local CelestialComponents = require("Modules.CelestialObjects.Components")
    ---@type NpcPoint|nil, "rocks"|"well"|nil
    local best, kind = nil, nil
    local nearest = reach
    for _, belt in ipairs(game.npcs.places and game.npcs.places.belts or {}) do
        local cmp = belt:isValid() and belt:get(CelestialComponents.AsteroidBelt)
        local rocks = cmp and cmp:getAsteroidData()
        if rocks then
            -- (a ring's rocks are placed from the planet it goes round)
            local parent = belt:get(CoreComponents.Parent)
            local around = parent and parent:getParent()
            local transform = around and around:get(PhysicsComponents.Transform) or belt:get(PhysicsComponents.Transform)
            local o = transform and transform:getPos() or Position(0, 0, 0)
            for _, rock in ipairs(rocks) do
                if rock.px then
                    local spot = { x = o.x + rock.px, y = o.y + rock.py, z = o.z + rock.pz }
                    local d = Common.distance(spot, from)
                    if d < nearest then best, kind, nearest = spot, "rocks", d end
                end
            end
        end
    end
    for _, zone in ipairs(GravityWellSystem.zones or {}) do
        local transform = zone.zoneType ~= "star" and zone.parentEntity:isValid()
            and zone.parentEntity:get(PhysicsComponents.Transform)
        if transform then
            local at, deep = transform:getPos(), math.max(transform:getScale() * 1.8, zone.radius * 0.4)
            local d = Common.distance(at, from)
            if d > deep and d - deep < nearest then
                local k = deep / d
                best = { x = at.x + (from.x - at.x) * k, y = at.y + (from.y - at.y) * k, z = at.z + (from.z - at.z) * k }
                kind, nearest = "well", d - deep
            end
        end
    end
    return best, kind
end

---@param game Meridian
---@param contract BountyContract
---@param hunt BountyHunt
---@param near boolean
---@param hull number
---@param away number how far off the player is
local function stepTraps(game, contract, hunt, near, hull, away)
    local c, t, record = tricks().traps, Common.now(game), hunt.record
    if not near or hunt.hiddenUntil or hunt.offerEnds then return end
    if hull <= c.hull and hunt.mines < c.count and t >= hunt.mineAt and away <= c.reach then
        if hunt.mines == 0 then
            Comms.emitBountyLine(game, record, contract, "traps")
            game:notify(string.format("'%s' is dropping mines. Keep clear of them.", contract.callsign), WARN)
        end
        hunt.mines, hunt.mineAt = hunt.mines + 1, t + c.every
        BountyTricks.lay(game, record)
    end
    if hull <= c.coverHull and not hunt.covered and not BountyMoves.busy(hunt) then
        hunt.covered = true
        local spot, kind = BountyTricks.cover(game, record.body:getPos(), c.coverReach)
        if not spot then return end
        -- Its fight goes on from there
        record.lurkSpot = kind == "rocks" and spot or nil
        record.pilot:clearActions(record)
        if game.playerShip then record.pilot:pushAction(Actions.Attack(game.playerShip)) end
        record.pilot:pushAction(Actions.MoveTo(spot, 0.8, "Running for cover"))
        game:notify(string.format(kind == "rocks" and "'%s' is breaking for the asteroids."
            or "'%s' is diving into a gravity well.", contract.callsign), GOLD)
    end
end

------------------------------------------------------------------------------
-- Shield link

---@param hunt BountyHunt
local function dropTethers(hunt)
    for _, beam in pairs(hunt.tethers or {}) do beam:stop() end
    hunt.tethers = {}
end

---@param game Meridian
---@param contract BountyContract
---@param hunt BountyHunt
---@param dt number
local function stepLink(game, contract, hunt, dt)
    local record = hunt.record
    local defense = record.entity:get(ConstructComponents.Defense)
    if not hunt.fought or not defense or defense:getMaxShield() <= 0 then return end
    local first = hunt.linked == nil
    -- (those it came with: whoever it calls in later only fights)
    local linked = hunt.linked or { unpack(record.guards or {}) }
    hunt.linked = linked
    local tethers = hunt.tethers or {}
    hunt.tethers = tethers
    local at, holds, left = record.body:getPos(), false, 0
    for i, guard in ipairs(linked) do
        local alive = NpcLifecycle:isActive(guard) and NpcLifecycle:isAlive(guard)
        if alive then left = left + 1 end
        -- They keep beside it, and shoot from there
        local doing = guard.pilot:currentAction()
        if alive and (not doing or doing:getName() ~= FEEDING) then
            guard.pilot:clearActions(guard)
            guard.pilot:pushAction(Actions.Orbit(record.entity, 0.5 + 0.1 * i, 14 + 3 * i, 30, FEEDING))
        end
        local beam = tethers[guard]
        -- (a little further to break it than to make it)
        local reach = tricks().link.reach * (beam and 1.2 or 1)
        if alive and not hunt.hiddenUntil and Common.distance(guard.body:getPos(), at) <= reach then
            holds = true
            if not beam then
                beam = BountyTricks.createTether()
                tethers[guard] = beam
                beam:start(guard.entity, record.entity, nil, "link")
            end
            beam:update(dt)
        elseif beam then
            beam:stop()
            tethers[guard] = nil
        end
    end
    if holds then defense:setCurrentShield(defense:getMaxShield()) end
    if first and holds then
        Comms.emitBountyLine(game, record, contract, "link")
        game:alert("SHIELD LINK", string.format("The escorts of '%s' are holding its shield up. Kill them first, or draw it away from them.",
            contract.callsign), WARN)
    elseif hunt.linkHeld and not holds and not hunt.hiddenUntil then
        game:notify(string.format(left == 0 and "The escorts of '%s' are gone. Its shield can fall."
            or "'%s' is too far from its escorts. Its shield can fall.", contract.callsign), GOOD)
    end
    hunt.linkHeld = holds
end

------------------------------------------------------------------------------
-- Overload

--- Its guns are its own again.
---@param hunt BountyHunt
local function calm(hunt)
    local surge = hunt.surge
    if not surge then return end
    hunt.surge = nil
    if surge.glow then BountyTricks.destroyEntity(surge.glow) end
    local flight = hunt.record.entity:isValid() and hunt.record.entity:get(ConstructComponents.ShipFlightControl)
    if flight then flight.weaponOverclockDmg, flight.damageBarrierMult = nil, nil end
end

---@param game Meridian
---@param contract BountyContract
---@param hunt BountyHunt
---@param away number
local function stepOverload(game, contract, hunt, away)
    local c, t, record = tricks().overload, Common.now(game), hunt.record
    local surge = hunt.surge
    if not surge then
        if not hunt.fought or away > tricks().fight or BountyMoves.busy(hunt) then return end
        local startsAt = hunt.surgeAt or t + c.first
        hunt.surgeAt = startsAt
        if t < startsAt then return end
        BountyTricks.copySerial = BountyTricks.copySerial + 1
        local p = record.body:getPos()
        hunt.surge = { phase = "charge", began = t, ends = t + c.charge,
            glow = BountyTricks.createGlow({ x = p.x, y = p.y, z = p.z }) }
        if record.battery then record.battery:setAIActive(false) end
        Comms.emitBountyLine(game, record, contract, "overload")
        require("Shared.Audio.Sfx").play("salvo_warning", 0.85, 0.25)
        game:alert("GUNS OVERLOADING", string.format("'%s' is charging everything it has: %d seconds. Boost aside or get behind something.",
            contract.callsign, c.charge), WARN)
        return
    end
    if hunt.offerEnds or record.fleeing then
        calm(hunt)
        hunt.surgeAt = t + c.every
        return
    end
    local flight = record.entity:get(ConstructComponents.ShipFlightControl)
    if surge.phase == "charge" then
        BountyTricks.shine(game, surge.glow, record, away, c.glow * math.min(1, (t - surge.began) / c.charge) ^ 2)
        if t < surge.ends then return end
        surge.phase, surge.ends = "fire", t + c.fires
        if record.battery then record.battery:setAIActive(true) end
    end
    -- (each step: the ship's own bracing and salvos write to these too)
    if surge.phase == "fire" then
        if flight then flight.weaponOverclockDmg = c.power end
        if t < surge.ends then return end
        surge.phase, surge.ends = "weak", t + c.weak
        if surge.glow then BountyTricks.destroyEntity(surge.glow) end
        surge.glow = nil
        if flight then flight.weaponOverclockDmg = nil end
        if record.battery then record.battery:setAIActive(false) end
        game:notify(string.format("'%s' is spent for %d seconds: its guns are cold and it takes more damage.",
            contract.callsign, c.weak), GOOD)
    end
    if flight then flight.damageBarrierMult = c.soft end
    if t < surge.ends then return end
    calm(hunt)
    hunt.surgeAt = t + c.every
    if record.battery then record.battery:setAIActive(true) end
end

------------------------------------------------------------------------------
-- Turrets

---@param game Meridian
---@param contract BountyContract
---@param hunt BountyHunt
local function setGuns(game, contract, hunt)
    local c, record = tricks().turrets, hunt.record
    local base = Config.game.npc.roles[c.role]
    local at, tier = record.body:getPos(), contract.tier
    local count = c.perTier[tier] or c.perTier[#c.perTier] or 0
    ---@type NpcRecord[]
    local guns = {}
    hunt.guns = guns
    local turn = math.random() * 2 * math.pi
    for i = 1, count do
        local a = turn + i / count * 2 * math.pi
        local gun = game.npcs:spawn(c.role,
            { x = at.x + math.cos(a) * c.ring, y = at.y + (i % 2 - 0.5) * c.ring * 0.4, z = at.z + math.sin(a) * c.ring },
            math.random(1, 2 ^ 30), {
                faction = record.faction,
                maxHealth = (base.maxHealth or 500) * (1 + c.tougher * (tier - 1)),
                offenseTier = math.max(1, math.min(4, math.floor((tier + 1) / 2))),
            })
        if gun then
            guns[#guns + 1] = gun
            ---@return NpcAction
            gun.mind = function(self)
                local ship, here = game.playerShip, game:shipPosition()
                if hunt.guns and ship and here and Common.playerSeen(game)
                    and Common.distance(self.body:getPos(), here) <= c.reach then
                    return Actions.Attack(ship)
                end
                return Actions.Wait(2, "Standing watch")
            end
        end
    end
    if #guns == 0 then return end
    Comms.emitBountyLine(game, record, contract, "turrets")
    game:alert("GUN TURRETS", string.format("'%s' has set %d gun turrets here. Take them out, or fight it out of their reach.",
        contract.callsign, #guns), WARN)
end

---@param game Meridian
---@param contract BountyContract
---@param hunt BountyHunt
---@param up boolean
---@param away number
local function stepTurrets(game, contract, hunt, up, away)
    if not hunt.guns then
        if up and away <= tricks().turrets.arrives then setGuns(game, contract, hunt) end
        return
    end
    if hunt.gunsDown or #hunt.guns == 0 then return end
    for _, gun in ipairs(hunt.guns) do
        if NpcLifecycle:isAlive(gun) then return end
    end
    hunt.gunsDown = true
    game:notify("The turrets are down.", GOOD)
end

--- Turrets nobody commands any more stay dark, and go once out of sight.
---@param game Meridian
local function stepDark(game)
    local here = game:shipPosition()
    for i = #BountyTricks.dark, 1, -1 do
        local gun = BountyTricks.dark[i]
        if not NpcLifecycle:isAlive(gun) then
            table.remove(BountyTricks.dark, i)
        elseif here and Common.distance(gun.body:getPos(), here) > tricks().turrets.arrives then
            table.remove(BountyTricks.dark, i)
            game.npcs:remove(gun, "its owner is gone")
        end
    end
end

------------------------------------------------------------------------------
-- Drone swarm

---@param game Meridian
---@param contract BountyContract
---@param hunt BountyHunt
local function launch(game, contract, hunt)
    local c, record = tricks().swarm, hunt.record
    local out = hunt.swarm or {}
    hunt.swarm = out
    for i = 1, c.count do
        local drone = game.npcs:spawn(c.role, game.npcs:near(record.body:getPos(), 0.2), math.random(1, 2 ^ 30),
            { faction = record.faction })
        if drone then
            drone.minor = true
            out[#out + 1] = drone
            ---@return NpcAction
            drone.mind = function()
                local ship = game.playerShip
                if ship and Common.playerSeen(game) then
                    return Actions.Orbit(ship, c.bites * (0.3 + 0.05 * i), 3 + 0.4 * i, 3, "Swarming")
                end
                return Actions.Orbit(record.entity, 0.4, 10, 3, "Circling")
            end
        end
    end
    Comms.emitBountyLine(game, record, contract, "swarm")
    game:alert("DRONE SWARM", string.format("'%s' has sent out %d drones to eat your shield. Flak clears them, and they die with their ship.",
        contract.callsign, c.count), WARN)
end

---@param game Meridian
---@param contract BountyContract
---@param hunt BountyHunt
---@param hull number
---@param away number
---@param dt number
local function stepSwarm(game, contract, hunt, hull, away, dt)
    local c, t = tricks().swarm, Common.now(game)
    local here, ship = game:shipPosition(), game.playerShip
    local out, near = hunt.swarm or {}, 0
    for i = #out, 1, -1 do
        if not NpcLifecycle:isAlive(out[i]) then
            table.remove(out, i)
        elseif here and Common.distance(out[i].body:getPos(), here) <= c.bites then
            near = near + 1
        end
    end
    -- Only ever the shield: the hull is left for its guns
    local defense = near > 0 and ship and not game.debugGod and not game.docked and not game.playerDead
        and ship:get(ConstructComponents.Defense)
    if defense and defense:getCurrentShield() > 0 then
        defense:applyDamage(math.min(defense:getCurrentShield(), defense:getMaxShield() * c.drain * near * dt))
    end
    local sent = hunt.swarms or 0
    if hunt.fought and away <= tricks().fight and hull <= c.hull and sent < c.times and #out == 0
        and t >= (hunt.swarmAt or 0) and not hunt.hiddenUntil and not hunt.offerEnds then
        hunt.swarms, hunt.swarmAt = sent + 1, t + c.every
        launch(game, contract, hunt)
    end
end

--- A hunt is over: what the target left in the scene goes with it.
---@param game Meridian|nil nil: the scene is going, and its ships with it
---@param hunt BountyHunt
local function close(game, hunt)
    for _, copy in ipairs(hunt.copies) do dropCopy(copy) end
    hunt.copies = {}
    dropTethers(hunt)
    calm(hunt)
    BountyMoves.close(game, hunt)
    local swarm, guns = hunt.swarm or {}, hunt.guns or {}
    hunt.swarm, hunt.guns = nil, nil
    if not game then return end
    for _, drone in ipairs(swarm) do
        if NpcLifecycle:isAlive(drone) then
            local p = drone.body:getPos()
            BountyTricks.blast(game, { x = p.x, y = p.y, z = p.z })
            game.npcs:remove(drone, "its ship is gone")
        end
    end
    for _, gun in ipairs(guns) do
        if NpcLifecycle:isAlive(gun) then
            if gun.battery then gun.battery:setAIActive(false) end
            gun.pilot:clearActions(gun)
            BountyTricks.dark[#BountyTricks.dark + 1] = gun
        end
    end
end

------------------------------------------------------------------------------
-- The bribe

--- It keeps fighting: the offer ran out, or was answered with a shot.
---@param game Meridian
---@param contract BountyContract
---@param hunt BountyHunt
local function withdraw(game, contract, hunt)
    hunt.offerEnds = nil
    hunt.record.fleeAt = hunt.fleeAt
    Comms.emitBountyLine(game, hunt.record, contract, "bribe_refused")
    hunt.record.pilot:clearActions(hunt.record)
    BountyTricks.engage(game, hunt.record)
end

---@param game Meridian
---@param contract BountyContract
---@param hunt BountyHunt
---@param near boolean
---@param hull number
local function stepBribe(game, contract, hunt, near, hull)
    local c, t, record = events().bribe, Common.now(game), hunt.record
    if hunt.offerEnds then
        if t >= hunt.offerEnds or hull < (hunt.offerHull or 0) - 0.02 then withdraw(game, contract, hunt) end
        return
    end
    if not near or hull > c.hull or hunt.callEnds or BountyMoves.busy(hunt) then return end
    contract.event = nil
    hunt.offerEnds, hunt.offerHull = t + c.stands, hull
    hunt.offerCredits = math.floor(contract.reward * c.share / 50 + 0.5) * 50
    hunt.fleeAt, record.fleeAt = record.fleeAt, nil
    if record.battery then record.battery:setAIActive(false) end
    record.pilot:clearActions(record)
    record.pilot:pushAction(Actions.Wait(c.stands + 1, "Waiting for an answer"))
    local pay = PlayerWallet.format(hunt.offerCredits)
    Comms.emitBountyLine(game, record, contract, "bribe", { reward = pay })
    game:alert("AN OFFER", string.format("'%s' offers %s to be let go. Target and hail it to accept. Shoot to refuse.",
        contract.callsign, pay), GOLD)
end

--- Record the rolled outcome of a bribed target once it safely leaves.
---@param entry BountyDeparting
local function commitDeparting(entry)
    if entry.outcome == "debt" then
        BountyBoard.nemeses[entry.callsign] = nil
        table.insert(BountyBoard.debts, { callsign = entry.callsign, tier = entry.tier })
    else
        BountyBoard:promote(entry.contract, "escaped")
    end
end

--- The player hails a ship: if it is waiting for an answer, this is a yes.
---@param game Meridian
---@param record NpcRecord
---@return boolean answered
function BountyTricks.answer(game, record)
    for contract, hunt in pairs(BountyTricks.hunts) do
        if hunt.record == record and hunt.offerEnds then
            local pay = hunt.offerCredits or 0
            PlayerWallet:add(pay, string.format("Bribe: '%s'", contract.callsign))
            Comms.emitBountyLine(game, record, contract, "bribe_taken")
            game:notify(string.format("'%s' pays %s and leaves. The contract is off.", contract.callsign,
                PlayerWallet.format(pay)), GOLD)
            BountyTricks.hunts[contract] = nil
            close(game, hunt)
            BountyBoard:abandon(contract)
            record.bribed = true
            ---@type table<NpcRecord, number>
            local guardHulls = {}
            for _, guard in ipairs(record.guards or {}) do
                guard.bribed = true
                if NpcLifecycle:isAlive(guard) then
                    guardHulls[guard] = Common.hullLeft(guard.entity)
                end
            end
            -- Nobody says which it will be; committed only once it leaves alive
            ---@type BountyDeparting
            local entry = {
                record = record,
                contract = contract,
                callsign = contract.callsign,
                tier = contract.tier,
                hull = Common.hullLeft(record.entity),
                guardHulls = guardHulls,
                outcome = math.random() < events().bribe.owes and "debt" or "nemesis",
            }
            BountyTricks.departing[#BountyTricks.departing + 1] = entry
            BountyTricks.sendAway(game, record)
            return true
        end
    end
    return false
end

--- Watch bribed targets heading for a gate: commit if they exit alive, discard
--- if they die, and re-arm the party if the player betrays the deal.
---@param game Meridian
local function stepDeparting(game)
    for i = #BountyTricks.departing, 1, -1 do
        local entry = BountyTricks.departing[i]
        local record = entry.record
        if record.dead then
            table.remove(BountyTricks.departing, i)
        elseif record.removed then
            table.remove(BountyTricks.departing, i)
            commitDeparting(entry)
        else
            local attacked = Common.hullLeft(record.entity) < entry.hull - 0.02
            if not attacked then
                for guard, baseHull in pairs(entry.guardHulls) do
                    if guard.dead or (NpcLifecycle:isAlive(guard) and Common.hullLeft(guard.entity) < baseHull - 0.02) then
                        attacked = true
                        break
                    end
                end
            end
            if attacked then
                table.remove(BountyTricks.departing, i)
                game:notify(string.format("'%s' breaks off its retreat and opens fire!", entry.callsign), WARN)
                record.fleeing = nil
                record.pilot:clearActions(record)
                BountyTricks.engage(game, record)
                for _, guard in ipairs(record.guards or {}) do
                    if NpcLifecycle:isAlive(guard) then
                        guard.fleeing = nil
                        guard.pilot:clearActions(guard)
                        BountyTricks.engage(game, guard)
                    end
                end
            end
        end
    end
end

--- A ship and its guards stop fighting and leave through the nearest gate.
---@param game Meridian
---@param record NpcRecord
function BountyTricks.sendAway(game, record)
    ---@type JumpGatePlacement|nil
    local gate
    local nearest = math.huge
    for _, g in ipairs(game.npcs.places and game.npcs.places.gates or {}) do
        local d = Common.distance(record.body:getPos(), g.position)
        if d < nearest then gate, nearest = g, d end
    end
    ---@type NpcRecord[]
    local party = { record }
    for _, guard in ipairs(record.guards or {}) do party[#party + 1] = guard end
    for _, r in ipairs(party) do
        if NpcLifecycle:isAlive(r) then
            if not gate then
                game.npcs:remove(r, "let go")
            else
                if r.battery then r.battery:setAIActive(false) end
                r.fleeAt = nil
                r.pilot:clearActions(r)
                r.pilot:pushAction(Actions.LeaveSystem(gate))
            end
        end
    end
end

--- Someone the player let go sees them in trouble, and comes.
---@param game Meridian
local function stepDebts(game)
    local helper, t = BountyTricks.helper, Common.now(game)
    if helper then
        if not NpcLifecycle:isAlive(helper.record) then
            BountyTricks.helper = nil
        elseif t >= helper.leavesAt then
            BountyTricks.helper = nil
            BountyTricks.sendAway(game, helper.record)
        end
        return
    end
    local here, ship = game:shipPosition(), game.playerShip
    if #BountyBoard.debts == 0 or not here or not ship or game.docked or game.playerDead
        or Common.hullLeft(ship) > events().bribe.repayHull then return end
    for _, foe in ipairs(game.npcs.records) do
        if NpcLifecycle:isActive(foe) and not NpcLifecycle:isDead(foe) and game.npcs:isAttacking(foe, ship) then
            local debt = table.remove(BountyBoard.debts, 1)
            local role = BountyBoard.tier(debt.tier).role or "pirate"
            local record = game.npcs:spawn(role, Common.away(here, 3), math.random(1, 2 ^ 30))
            if not record then return end
            record.label = string.format("'%s'", debt.callsign)
            record.labelEntry.label = record.label
            Common.side(record, Factions.Player, true)
            record.pilot:pushAction(Actions.Attack(foe.entity))
            game:refreshHostilities()
            BountyTricks.helper = { record = record, leavesAt = t + events().bribe.helps }
            game:alert("A DEBT REPAID", string.format("'%s': \"You let me go once. Now we're even.\"", debt.callsign), GOOD)
            return
        end
    end
end

------------------------------------------------------------------------------
-- Wrong place, wrong time

--- A pirate clan at odds with this one.
---@param faction string
---@return string|nil
local function rivalOf(faction)
    for _, other in ipairs(Factions.all()) do
        if other ~= faction and Factions.isPirate(other) and Factions.polity(other) and Factions.isHostile(faction, other) then
            return other
        end
    end
    return nil
end

--- The player comes upon it busy: robbing a freighter, fighting another
--- clan, or beside a rift that has just torn open.
---@param game Meridian
---@param contract BountyContract
---@param hunt BountyHunt
local function caught(game, contract, hunt)
    local record, c = hunt.record, events().caught
    local p = record.body:getPos()
    local at = Common.away(p, c.distance)
    ---@type "convoy"|"clans"|"rift"
    local what = ({ "convoy", "clans", "rift" })[math.random(1, 3)]
    local rival = what == "clans" and rivalOf(record.faction) or nil
    if what == "rift" and GravityWellSystem:depthAt(Position(p.x, p.y, p.z)) <= 0 then
        require("Modules.Exploration.Managers.ResourceZones"):tear(game, at, Config.game.jumpDrive.tearLasts)
        require("Modules.NPC.RiftEntities").emerge(game, "motes", at)
        game:alert("RIFT", string.format("A rift has torn open beside '%s'.", contract.callsign), WARN)
    elseif rival then
        for _ = 1, c.rivals do
            local foe = game.npcs:spawn("pirate", game.npcs:near(at, 0.8), math.random(1, 2 ^ 30), { faction = rival })
            if foe then foe.pilot:pushAction(Actions.Attack(record.entity)) end
        end
        game:notify(string.format("'%s' is already in a fight, with %s.", contract.callsign, Factions.name(rival)), GOLD)
    else
        local base = Config.game.npc.roles.trader
        local freighter = game.npcs:spawn("trader", at, math.random(1, 2 ^ 30), { maxHealth = (base.maxHealth or 300) * c.freighterHull })
        if not freighter then return end
        hunt.freighter = freighter
        record.pilot:clearActions(record)
        record.pilot:pushAction(Actions.Attack(freighter.entity))
        game:notify(string.format("'%s' is robbing a freighter. Save it and its owners will be grateful.",
            contract.callsign), GOLD)
    end
end

--- A target is dead by the player's hand: whoever it was robbing says thanks.
---@param game Meridian
---@param contract BountyContract
function BountyTricks.claimed(game, contract)
    local hunt = BountyTricks.hunts[contract]
    local freighter = hunt and hunt.freighter
    if not freighter or not NpcLifecycle:isAlive(freighter) then return end
    local pay = math.floor(contract.reward * events().caught.thanks / 50 + 0.5) * 50
    PlayerWallet:add(pay, "Freighter saved")
    require("Modules.NPC.Reputation"):modify(freighter.faction, events().caught.standing)
    game:notify(string.format("The freighter got away. Its owners send %s.", PlayerWallet.format(pay)), GOOD)
end

------------------------------------------------------------------------------
-- It was a setup

---@param game Meridian
---@param contract BountyContract
---@param hunt BountyHunt
local function spring(game, contract, hunt)
    local c = events().setup
    contract.reward = math.floor(contract.reward * c.reward / 50 + 0.5) * 50
    Comms.emitBountyLine(game, hunt.record, contract, "setup")
    reinforce(game, contract, hunt.record, c.ships)
    BountyTricks.engage(game, hunt.record)
    game:alert("IT WAS A SETUP", string.format("'%s' was waiting with friends. The board now pays %s.",
        contract.callsign, PlayerWallet.format(contract.reward)), WARN)
end

------------------------------------------------------------------------------

---@param game Meridian
---@param contract BountyContract
---@param hunt BountyHunt
---@param dt number
local function step(game, contract, hunt, dt)
    local here, record = game:shipPosition(), hunt.record
    if not here or not record.body then return end
    local away = Common.distance(record.body:getPos(), here)
    local hull = Common.hullLeft(record.entity)
    local up = not game.docked and not game.playerDead
    local at, p = hunt.at or { x = 0, y = 0, z = 0 }, record.body:getPos()
    at.x, at.y, at.z = p.x, p.y, p.z
    hunt.at = at
    if up and contract.event == "caught" and away <= events().caught.reach then
        contract.event = nil
        caught(game, contract, hunt)
    elseif up and contract.event == "setup" and away <= events().setup.reach then
        contract.event = nil
        spring(game, contract, hunt)
    end
    local near = up and away <= tricks().reach
    if not hunt.fought and up and away <= tricks().fight then
        local defense = record.entity:get(ConstructComponents.Defense)
        hunt.fought = hull < 0.999 or defense ~= nil and defense:getCurrentShield() < defense:getMaxShield() * 0.99
    end
    if contract.event == "bribe" or hunt.offerEnds then stepBribe(game, contract, hunt, near, hull) end
    for _, trick in ipairs(BountyBoard.tricksOf(contract)) do
        if trick == "vanish" then
            stepVanish(game, contract, hunt, near, hull, dt)
        elseif trick == "help" then
            stepHelp(game, contract, hunt, near, hull)
        elseif trick == "traps" then
            stepTraps(game, contract, hunt, near, hull, away)
        elseif trick == "link" then
            stepLink(game, contract, hunt, dt)
        elseif trick == "overload" then
            stepOverload(game, contract, hunt, away)
        elseif trick == "turrets" then
            stepTurrets(game, contract, hunt, up, away)
        elseif trick == "last" then
            BountyMoves.last(game, contract, hunt, hull, away)
        elseif trick == "mirror" then
            BountyMoves.mirror(game, contract, hunt, away)
        elseif trick == "jam" then
            BountyMoves.jam(game, contract, hunt, away)
        else
            stepSwarm(game, contract, hunt, hull, away, dt)
        end
    end
    require("Shared.Helpers.CloakVisuals").update(record.entity, hunt.hiddenUntil ~= nil, false, dt)
end

--- Each step.
---@param game Meridian
---@param dt number
function BountyTricks.update(game, dt)
    if not game.npcs or not game:isTravelGame() then return end
    ---@type table<BountyContract, boolean>
    local live = {}
    -- (a copy of the list: an event may end a contract)
    for _, contract in ipairs({ unpack(BountyBoard.contracts) }) do
        local record = contract.record
        if record and NpcLifecycle:isActive(record) and NpcLifecycle:isAlive(record.entity) then
            live[contract] = true
            local hunt = BountyTricks.hunts[contract]
            if not hunt or hunt.record ~= record then
                hunt = { record = record, vanishAt = 0, vanishes = 0, copies = {}, mineAt = 0, mines = 0 }
                BountyTricks.hunts[contract] = hunt
                -- (one that will blow itself up doesn't run for a gate first)
                for _, trick in ipairs(BountyBoard.tricksOf(contract)) do
                    if trick == "last" then record.fleeAt = nil end
                end
            end
            step(game, contract, hunt, dt)
        end
    end
    for contract, hunt in pairs(BountyTricks.hunts) do
        if not live[contract] then
            BountyTricks.hunts[contract] = nil
            close(game, hunt)
        end
    end
    stepDark(game)
    stepMines(game, dt)
    stepDeparting(game)
    stepDebts(game)
end

--- The system goes: everything that was in it goes with it.
function BountyTricks.clear()
    for _, entry in ipairs(BountyTricks.departing) do
        if not entry.record.dead then commitDeparting(entry) end
    end
    BountyTricks.departing = {}
    for _, hunt in pairs(BountyTricks.hunts) do close(nil, hunt) end
    BountyTricks.hunts, BountyTricks.dark = {}, {}
    for i = #BountyTricks.mines, 1, -1 do removeMine(i) end
    BountyTricks.helper = nil
    require("Modules.Constructs.Managers.SlotJam").clear()
end

function BountyTricks.reset()
    BountyTricks.departing = {}
    BountyTricks.clear()
    BountyTricks.copySerial = 0
end

return BountyTricks
