local ActionBar = require("Modules.Constructs.Managers.ActionBar")
local Actions = require("Modules.NPC.Actions")
local Comms = require("Modules.NPC.Comms")
local Common = require("Modules.NPC.Encounters.Common")
local ConstructComponents = require("Modules.Constructs.Components")
local CoreComponents = require("Modules.Core.Components")
local NpcLifecycle = require("Modules.NPC.NpcLifecycle")
local PlayerFleet = require("Modules.Constructs.Managers.PlayerFleet")
local SlotJam = require("Modules.Constructs.Managers.SlotJam")

--- The tricks a bounty target pulls with the ship itself (BountyTricks has the
--- others, and calls these):
---
--- - last: nearly dead, its core goes critical and it comes at the player. It
---   goes off beside them, when the time is up, or when it is shot down.
--- - mirror: for a few seconds its shield throws energy fire back.
--- - jam: a slot of the player's action bar goes dead for a few seconds.
---
--- Last and mirror are one at a time (`BountyHunt.move`).

---@class (exact) BountyMove
---@field kind "last"|"mirror"
---@field phase "warn"|"go"
---@field began number
---@field ends number
---@field glow Entity|nil

---@class (exact) BountyMoves
---@field busy fun(hunt: BountyHunt): boolean
---@field last fun(game: Meridian, contract: BountyContract, hunt: BountyHunt, hull: number, away: number)
---@field mirror fun(game: Meridian, contract: BountyContract, hunt: BountyHunt, away: number)
---@field jam fun(game: Meridian, contract: BountyContract, hunt: BountyHunt, away: number)
---@field close fun(game: Meridian|nil, hunt: BountyHunt)
local BountyMoves = {}

local WARN, GOOD = Common.WARN, { 0.45, 0.95, 0.6 }
local CORE, MIRROR = { 1.0, 0.18, 0.10 }, { 0.80, 0.92, 1.0 }

---@return BountyTricksConfig
local function tricks() return Config.game.bounties.tricks end

---@return BountyTricks
local function base() return require("Modules.NPC.BountyTricks") end

--- Whether it is in the middle of something.
---@param hunt BountyHunt
---@return boolean
function BountyMoves.busy(hunt)
    return hunt.move ~= nil or hunt.surge ~= nil or hunt.hiddenUntil ~= nil or hunt.offerEnds ~= nil
        or hunt.record.fleeing == true
end

--- When it can next do something: `first` seconds into the fight, to begin with.
---@param hunt BountyHunt
---@param what "mirror"|"jam"
---@param now number
---@param first number
---@return boolean
local function due(hunt, what, now, first)
    local when = hunt.due or {}
    hunt.due = when
    when[what] = when[what] or now + first
    return now >= when[what]
end

---@param hunt BountyHunt
---@param what "mirror"|"jam"
---@param at number
local function again(hunt, what, at)
    if hunt.due then hunt.due[what] = at end
end

---@param record NpcRecord
---@param on boolean
local function guns(record, on)
    if record.battery then record.battery:setAIActive(on) end
end

---@param game Meridian
---@return Entity|nil ship, Position|nil at
local function prey(game)
    if game.docked or game.playerDead then return nil, nil end
    return game.playerShip, game:shipPosition()
end

---@param hunt BountyHunt
---@param kind "last"|"mirror"
---@param phase "warn"|"go"
---@param now number
---@param lasts number
---@param color number[]
---@return BountyMove
local function begin(hunt, kind, phase, now, lasts, color)
    local p = hunt.record.body:getPos()
    ---@type BountyMove
    local move = { kind = kind, phase = phase, began = now, ends = now + lasts,
        glow = base().createGlow({ x = p.x, y = p.y, z = p.z }, color) }
    hunt.move = move
    return move
end

---@param hunt BountyHunt
local function finish(hunt)
    local move, record = hunt.move, hunt.record
    if not move then return end
    hunt.move = nil
    if move.glow then base().destroyEntity(move.glow) end
    local flight = record.entity:isValid() and record.entity:get(ConstructComponents.ShipFlightControl)
    if flight then flight.mirror = nil end
end

------------------------------------------------------------------------------
-- Last stand

--- Its core goes: worst close by, nothing at the edge.
---@param game Meridian
---@param hunt BountyHunt
local function detonate(game, hunt)
    local c, at = tricks().last, hunt.at
    finish(hunt)
    if not at then return end
    base().blast(game, at, c.size)
    local ship, here = prey(game)
    if not ship or not here or game.debugGod then return end
    local share = math.min(1, 2 * (1 - Common.distance(at, here) / c.blast))
    if share > 0 then base().hit(hunt.record, ship, c.damage * share, "Last stand") end
end

---@param game Meridian
---@param contract BountyContract
---@param hunt BountyHunt
---@param hull number
---@param away number
function BountyMoves.last(game, contract, hunt, hull, away)
    local c, t, record = tricks().last, Common.now(game), hunt.record
    local move = hunt.move
    if not move then
        local ship = prey(game)
        if not hunt.fought or not ship or hull > c.hull or away > tricks().fight or BountyMoves.busy(hunt) then return end
        begin(hunt, "last", "go", t, c.takes, CORE)
        record.fleeAt = nil
        guns(record, false)
        record.pilot:clearActions(record)
        record.pilot:pushAction(Actions.MoveTo(ship, 0.02, "Core critical", c.speed / math.max(0.01, record.pilot.stats.maxSpeed)))
        Comms.emitBountyLine(game, record, contract, "last")
        require("Shared.Audio.Sfx").play("salvo_warning", 1, 0.25)
        game:alert("CORE CRITICAL", string.format("'%s' is going to blow itself up beside you: %d seconds. Keep away, or finish it from range.",
            contract.callsign, c.takes), WARN)
        return
    end
    if move.kind ~= "last" then return end
    -- (faster and faster)
    local gone = (t - move.began) / c.takes
    base().shine(game, move.glow, record, away, c.glow * (0.55 + 0.45 * math.sin((t - move.began) * (6 + 14 * gone))))
    if t < move.ends and away > c.touch then return end
    local health = record.entity:get(CoreComponents.Health)
    detonate(game, hunt)
    -- The player drove it to this: the kill is theirs
    if health and not health:isDestroyed() then
        local left = health:getCurrentHealth()
        health:setCurrentHealth(0)
        require("Modules.Constructs.Systems.CombatLog"):report(game.playerShip, require("Modules.NPC.Factions").Player,
            record.entity, left, left, true, nil, "Last stand")
    end
end

------------------------------------------------------------------------------
-- Mirror shield

---@param game Meridian
---@param contract BountyContract
---@param hunt BountyHunt
---@param away number
function BountyMoves.mirror(game, contract, hunt, away)
    local c, t, record = tricks().mirror, Common.now(game), hunt.record
    local move = hunt.move
    if not move then
        if not hunt.fought or away > tricks().fight or not due(hunt, "mirror", t, c.first) or BountyMoves.busy(hunt) then return end
        begin(hunt, "mirror", "warn", t, c.warns, MIRROR)
        Comms.emitBountyLine(game, record, contract, "mirror")
        game:alert("MIRROR SHIELD", string.format("For %d seconds '%s' throws energy fire back at you. Hold your fire, or use rails, flak and missiles.",
            c.lasts, contract.callsign), WARN)
        return
    end
    if move.kind ~= "mirror" then return end
    if move.phase == "warn" then
        base().shine(game, move.glow, record, away, c.glow * 0.5 * (t - move.began) / c.warns)
        if t < move.ends then return end
        move.phase, move.ends = "go", t + c.lasts
    end
    local flight = record.entity:get(ConstructComponents.ShipFlightControl)
    if flight then flight.mirror = c.share end
    base().shine(game, move.glow, record, away, c.glow * (0.85 + 0.15 * math.sin(t * 9)))
    if t < move.ends then return end
    finish(hunt)
    again(hunt, "mirror", t + c.every)
    game:notify(string.format("The mirror shield of '%s' is down.", contract.callsign), GOOD)
end

------------------------------------------------------------------------------
-- Weapon jam

---@param game Meridian
---@param contract BountyContract
---@param hunt BountyHunt
---@param away number
function BountyMoves.jam(game, contract, hunt, away)
    local c, t, record = tricks().jam, Common.now(game), hunt.record
    if not hunt.fought or not prey(game) or away > tricks().fight or not due(hunt, "jam", t, c.first)
        or BountyMoves.busy(hunt) then return end
    again(hunt, "jam", t + c.every)
    local ship = PlayerFleet:active()
    if not ship then return end
    -- (a gun or a module: nobody misses a mining laser in a fight)
    local slots = {} ---@type integer[]
    for slot = 1, ActionBar.slots() do
        local ref = ActionBar.of(ship)[slot]
        if ref and ActionBar.parse(ref) ~= "mount" then slots[#slots + 1] = slot end
    end
    if #slots == 0 then return end
    local slot = slots[math.random(1, #slots)]
    local ref = assert(ActionBar.of(ship)[slot])
    SlotJam.start(ref, t + c.lasts)
    Comms.emitBountyLine(game, record, contract, "jam")
    require("Shared.Audio.Sfx").play("ui_error", 0.8)
    game:alert("SYSTEMS JAMMED", string.format("'%s' has jammed slot %d of your action bar for %d seconds.",
        contract.callsign, slot, c.lasts), WARN)
end

--- The hunt is over: shot down with its core critical, it goes off all the same.
---@param game Meridian|nil nil: the scene is going
---@param hunt BountyHunt
function BountyMoves.close(game, hunt)
    local move = hunt.move
    if game and move and move.kind == "last" and not NpcLifecycle:isAlive(hunt.record) then
        detonate(game, hunt)
    end
    finish(hunt)
end

return BountyMoves
