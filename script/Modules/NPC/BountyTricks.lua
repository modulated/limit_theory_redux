local Actions = require("Modules.NPC.Actions")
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
--- Tricks: every target has one, a tougher one two, a nemesis one more
--- (BountyBoard.tricksOf: always the same for a name). The board never says
--- which: the player finds out in the fight.
---
--- - vanish: hurt, it cloaks and leaves false copies on the sensors. A pulse
---   tells them apart, and so does a scan of the right one.
--- - help: at half hull it calls for more ships. Kill it first, or jam it.
--- - traps: it waits among asteroids, drops mines behind it, and breaks for
---   the nearest rocks or gravity well when hurt.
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

---@class (exact) BountyTricks
---@field hunts table<BountyContract, BountyHunt>
---@field mines BountyMine[]
---@field helper { record: NpcRecord, leavesAt: number }|nil someone the player let go, paying it back
---@field copySerial integer
---@field createCopy fun(at: NpcPoint): Entity, RigidBody
---@field createMine fun(at: NpcPoint): Entity, RigidBody
---@field destroyEntity fun(entity: Entity)
---@field blast fun(game: Meridian, at: NpcPoint)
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
    copySerial = 0,
}

local WARN, GOLD, GOOD = Common.WARN, { 1.0, 0.82, 0.3 }, { 0.45, 0.95, 0.6 }
local MINE_COLOR = { 1.0, 0.30, 0.20 }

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

--- Take one of them out of the scene.
---@param entity Entity
function BountyTricks.destroyEntity(entity)
    if entity:isValid() then Registry:destroyEntity(entity, Enums.Registry.EntityDestroyMode.DestroyChildren) end
end

--- A mine goes off.
---@param game Meridian
---@param at NpcPoint
function BountyTricks.blast(game, at)
    local combat = game.weaponCombat
    if combat then
        combat.explosions[#combat.explosions + 1] = require("Modules.Constructs.Entities.ExplosionEffectEntity")(
            BountyTricks.copySerial, { position = Position(at.x, at.y, at.z), size = 0.04, duration = 1.4,
                flare = false, lightIntensity = 1.5, lightRadius = 0.6 })
    end
    require("Shared.Audio.Sfx").playExplosion(at, "small")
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
local function attack(game, record)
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
    if NpcLifecycle:isAlive(hunt.record) then attack(game, hunt.record) end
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
        and not hunt.callEnds and not hunt.offerEnds then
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
            attack(game, friend)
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

--- A mine reaches a ship: a share of all it can take, shield first.
---@param mine BountyMine
---@param target Entity
local function strike(mine, target)
    local health, defense = target:get(CoreComponents.Health), target:get(ConstructComponents.Defense)
    if not health or health:isDestroyed() then return end
    local damage = tricks().traps.damage * (health:getMaxHealth() + (defense and defense:getMaxShield() or 0))
    local hull = defense and defense:applyDamage(damage) or damage
    if hull > 0 then health:setCurrentHealth(math.max(0, health:getCurrentHealth() - hull)) end
    require("Modules.Constructs.Systems.CombatLog"):report(mine.owner.entity, mine.faction, target, damage, hull,
        health:isDestroyed(), nil, "Mine")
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
                if not game.debugGod then strike(mine, ship) end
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
    if hull <= c.coverHull and not hunt.covered and not record.fleeing then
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
    attack(game, hunt.record)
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
    if not near or hull > c.hull or hunt.hiddenUntil or hunt.callEnds or record.fleeing then return end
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
            BountyBoard:abandon(contract)
            -- Nobody says which it will be
            if math.random() < events().bribe.owes then
                BountyBoard.nemeses[contract.callsign] = nil
                table.insert(BountyBoard.debts, { callsign = contract.callsign, tier = contract.tier })
            else
                BountyBoard:promote(contract, "escaped")
            end
            BountyTricks.sendAway(game, record)
            return true
        end
    end
    return false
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
    attack(game, hunt.record)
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
    if up and contract.event == "caught" and away <= events().caught.reach then
        contract.event = nil
        caught(game, contract, hunt)
    elseif up and contract.event == "setup" and away <= events().setup.reach then
        contract.event = nil
        spring(game, contract, hunt)
    end
    local near = up and away <= tricks().reach
    if contract.event == "bribe" or hunt.offerEnds then stepBribe(game, contract, hunt, near, hull) end
    for _, trick in ipairs(BountyBoard.tricksOf(contract)) do
        if trick == "vanish" then
            stepVanish(game, contract, hunt, near, hull, dt)
        elseif trick == "help" then
            stepHelp(game, contract, hunt, near, hull)
        else
            stepTraps(game, contract, hunt, near, hull, away)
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
            end
            step(game, contract, hunt, dt)
        end
    end
    for contract, hunt in pairs(BountyTricks.hunts) do
        if not live[contract] then
            for _, copy in ipairs(hunt.copies) do dropCopy(copy) end
            BountyTricks.hunts[contract] = nil
        end
    end
    stepMines(game, dt)
    stepDebts(game)
end

--- The system goes: everything that was in it goes with it.
function BountyTricks.clear()
    for _, copy in ipairs(BountyTricks.copies()) do dropCopy(copy) end
    BountyTricks.hunts = {}
    for i = #BountyTricks.mines, 1, -1 do removeMine(i) end
    BountyTricks.helper = nil
end

function BountyTricks.reset()
    BountyTricks.clear()
    BountyTricks.copySerial = 0
end

return BountyTricks
