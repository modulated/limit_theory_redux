local ClosedRing = require("Modules.Constructs.Managers.ClosedRing")
local CombatStatusHelper = require("Modules.Constructs.Systems.CombatStatusHelper")
local CoreComponents = require("Modules.Core.Components")
local Factions = require("Modules.NPC.Factions")
local GravityWellSystem = require("Modules.Physics.Systems.GravityWellSystem")
local NpcLifecycle = require("Modules.NPC.NpcLifecycle")
local PlayerCargo = require("Modules.Economy.Managers.PlayerCargo")
local RemnantOps = require("Modules.Economy.Managers.RemnantOps")
local ResourceZones = require("Modules.Exploration.Managers.ResourceZones")
local RiftEntities = require("Modules.NPC.RiftEntities")
local ShipVoice = require("Shared.Audio.ShipVoice")
local UniverseScaleConfig = require("Config.Gen.UniverseScaleConfig")

--- People nobody will have (Config.game.outcasts). They belong to no realm
--- and no clan, and everyone's guns are against them. Each comes for a
--- reason, and goes when the reason does:
---
---   Remnant Eaters  whoever carries Raw Remnant. Slow, tough, and many.
---   Barrowmen       the most badly damaged ship near a fight that has just
---                   ended.
---   Veilbreakers    a rift, forced open to study. They fire on whoever
---                   comes near it, with torpedoes that tear more.
---   Oathless        a lone flagship with a navigator who broke their vows.
---                   It crosses in beside its prey, and crosses out once it
---                   is losing, unless something holds it: interdiction,
---                   gravity, or an Ouroboros.
---@alias OutcastKind "eaters"|"barrowmen"|"veilbreakers"|"oathless"

---@class (exact) OutcastBand
---@field kind OutcastKind
---@field records NpcRecord[] the one that matters first
---@field home NpcPoint where they came in, or the Veilbreakers' rift
---@field leavesAt number
---@field wantedAt number when there was last something here for them
---@field prey Entity|nil
---@field lookAt number when they look for prey again
---@field spooling boolean|nil an Oathless on its way out
---@field held boolean|nil the player was told that it can't cross

---@class (exact) OutcastFight a ship lost
---@field at NpcPoint
---@field time number

---@class (exact) Outcasts
---@field bands OutcastBand[]
---@field timers table<OutcastKind, number|nil> seconds until each comes
---@field lost OutcastFight[] ships lost lately, the latest last
---@field quietUntil number no Barrowmen before this
---@field systemId integer|nil the system all this is in
---@field reset fun()
---@field fell fun(game: Meridian, record: NpcRecord)
---@field come fun(game: Meridian, kind: OutcastKind, at: NpcPoint): OutcastBand|nil
---@field job fun(npc: NpcRecord, ctx: NpcSystem): NpcAction
---@field update fun(game: Meridian, dt: number)
local Outcasts = { bands = {}, timers = {}, lost = {}, quietUntil = 0, systemId = nil }

local WARN, PALE = { 1.0, 0.45, 0.35 }, { 0.75, 0.80, 0.85 }
local LOOK_EVERY = 3 -- seconds between looks for prey

--- What the log says when a band gives up
---@type table<OutcastKind, string>
local GONE = {
    eaters = "The Remnant Eaters turn away. There is nothing here they can smell.",
    barrowmen = "The Barrowmen drift off. Nobody here is weak enough.",
    veilbreakers = "The Veilbreakers have what they came for, and are gone.",
    oathless = "The Oathless has crossed out.",
}

local function cfg() return Config.game.outcasts end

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

---@param at NpcPoint
---@param far number
---@return NpcPoint
local function away(at, far)
    local a, lift = math.random() * 2 * math.pi, (math.random() - 0.5) * 0.4
    return { x = at.x + math.cos(a) * far, y = at.y + lift * far, z = at.z + math.sin(a) * far }
end

---@param range number[]
---@return number
local function between(range) return range[1] + (range[2] - range[1]) * math.random() end

---@param game Meridian
---@return integer
local function levelOf(game)
    local _, hostility = game:currentHostility()
    return math.floor(hostility or 0)
end

function Outcasts.reset()
    Outcasts.bands, Outcasts.timers, Outcasts.lost = {}, {}, {}
    Outcasts.quietUntil, Outcasts.systemId = 0, nil
end

---@param kind OutcastKind
---@return OutcastBand|nil
local function bandOf(kind)
    for _, band in ipairs(Outcasts.bands) do
        if band.kind == kind then return band end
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

--- The share of its hull a ship has left.
---@param entity Entity
---@return number
local function hullLeft(entity)
    local health = entity:get(CoreComponents.Health)
    return health and health:getMaxHealth() > 0 and health:getCurrentHealth() / health:getMaxHealth() or 1
end

---@return integer
local function remnantAboard()
    local id = RemnantOps.rawId()
    return id and PlayerCargo:count(id) or 0
end

--- Whom a band wants, of the ships within `reach` of `from`. The lowest
--- score wins; nil is of no interest.
---@param game Meridian
---@param from NpcPoint
---@param reach number
---@param score fun(entity: Entity, record: NpcRecord|nil, d: number): number|nil
---@return Entity|nil
local function pick(game, from, reach, score)
    ---@type Entity|nil, number
    local best, least = nil, math.huge
    ---@param entity Entity
    ---@param record NpcRecord|nil
    ---@param at NpcPoint|nil
    local function weigh(entity, record, at)
        local d = at and distance(from, at) or math.huge
        if d > reach then return end
        local s = score(entity, record, d)
        if s and s < least then best, least = entity, s end
    end
    for _, record in ipairs(game.npcs.records) do
        if record.faction ~= Factions.Outcast and record.faction ~= Factions.Rift and not record.disguise
            and NpcLifecycle:isActive(record) and record.body then
            weigh(record.entity, record, record.body:getPos())
        end
    end
    local ship = game.playerShip
    if ship and playerSeen(game) then weigh(ship, nil, game:shipPosition()) end
    return best
end

--- What each comes for.
---@type table<OutcastKind, fun(game: Meridian, from: NpcPoint): Entity|nil>
local WANTS = {
    eaters = function(game, from)
        local id = RemnantOps.rawId()
        return pick(game, from, cfg().reach, function(_, record, d)
            if not record then return remnantAboard() > 0 and d or nil end
            local cargo = record.cargo
            return cargo ~= nil and cargo.itemId == id and (cargo.count or 0) > 0 and d or nil
        end)
    end,
    barrowmen = function(game, from)
        local c = cfg().barrowmen
        return pick(game, from, c.reach, function(entity)
            local left = hullLeft(entity)
            return left < c.hurt and left or nil
        end)
    end,
    veilbreakers = function(game, from)
        return pick(game, from, cfg().veilbreakers.guard, function(_, _, d) return d end)
    end,
    -- (the player before anyone)
    oathless = function(game, from)
        return pick(game, from, cfg().reach, function(_, record, d) return record and d + 1e6 or d end)
    end,
}

--- A ship was lost here: Barrowmen listen for it.
---@param game Meridian
---@param record NpcRecord
function Outcasts.fell(game, record)
    if record.faction == Factions.Outcast or record.faction == Factions.Rift or not record.body then return end
    local p = record.body:getPos()
    Outcasts.lost[#Outcasts.lost + 1] = { at = { x = p.x, y = p.y, z = p.z }, time = now(game) }
end

--- A band comes in: `at` is where the reason for it is.
---@param game Meridian
---@param kind OutcastKind
---@param at NpcPoint
---@return OutcastBand|nil
function Outcasts.come(game, kind, at)
    if not game.npcs or bandOf(kind) then return nil end
    local c, level, t = cfg(), levelOf(game), now(game)
    ---@type string[]
    local roles = {}
    ---@param role string
    ---@param count integer[]
    local function add(role, count)
        for _ = 1, math.random(count[1], count[2]) do roles[#roles + 1] = role end
    end
    ---@type number, number
    local stay, from
    if kind == "eaters" then
        add("remnantEater", c.eaters.count)
        for _ = 1, math.floor(c.eaters.perLevel * level) do roles[#roles + 1] = "remnantEater" end
        stay, from = c.eaters.stay, c.eaters.distance
    elseif kind == "barrowmen" then
        add("barrowman", c.barrowmen.count)
        stay, from = c.barrowmen.stay, c.barrowmen.distance
    elseif kind == "veilbreakers" then
        roles[1] = "veilbreaker"
        add("veilbreakerGuard", c.veilbreakers.guards)
        stay, from = c.veilbreakers.stay, 0
    else
        roles[1] = "oathless"
        stay, from = c.oathless.stay, c.oathless.distance
    end
    local home = from > 0 and away(at, from) or { x = at.x, y = at.y, z = at.z }
    ---@type NpcRecord[]
    local records = {}
    for i, role in ipairs(roles) do
        local spot = i == 1 and home or game.npcs:near(home, 1.2)
        local record = game.npcs:spawn(role, spot, math.random(1, 2 ^ 30))
        if record then records[#records + 1] = record end
    end
    if #records == 0 then return nil end
    ---@type OutcastBand
    local band = { kind = kind, records = records, home = home, leavesAt = t + stay, wantedAt = t, lookAt = 0 }
    Outcasts.bands[#Outcasts.bands + 1] = band
    if kind == "veilbreakers" then
        ResourceZones:tear(game, home, stay)
        RiftEntities.stir(game, home)
    elseif kind == "oathless" then
        ResourceZones:tear(game, home, Config.game.jumpDrive.tearLasts)
    end
    return band
end

--- What one of them does next (Think).
---@param npc NpcRecord
---@param ctx NpcSystem
---@return NpcAction
function Outcasts.job(npc, ctx)
    -- (required here: the actions reach back to the ships' systems)
    local Actions = require("Modules.NPC.Actions")
    for _, band in ipairs(Outcasts.bands) do
        for _, record in ipairs(band.records) do
            if record == npc then
                if band.prey and ctx:isAlive(band.prey) then return Actions.Attack(band.prey) end
                return Actions.Orbit(band.home, 1.5, 60, LOOK_EVERY,
                    band.kind == "veilbreakers" and "Studying a rift" or "Searching")
            end
        end
    end
    return Actions.Wait(5, "Drifting")
end

--- An Oathless spools up, and crosses out when nothing holds it.
---@param game Meridian
---@param band OutcastBand
---@param flagship NpcRecord
---@return boolean gone
local function crossOut(game, band, flagship)
    local c, t = cfg().oathless, now(game)
    if not band.spooling and (hullLeft(flagship.entity) < c.fleeAt or t >= band.leavesAt) then
        band.spooling, band.leavesAt = true, t + c.spool
        game:notify(string.format("%s is spooling up to cross out: %ds.", flagship.label, c.spool), WARN)
    end
    if not band.spooling or t < band.leavesAt then return false end
    if CombatStatusHelper.isInterdicted(flagship) or GravityWellSystem:depthAt(flagship.body:getPos()) > 0 then
        band.leavesAt = t + 1
        if not band.held then
            band.held = true
            game:notify(flagship.label .. " can't cross out. Something is holding it.", PALE)
        end
        return false
    end
    band.held = nil
    if ClosedRing.catch(game, flagship) then
        band.leavesAt = t + c.spool
        return false
    end
    return true
end

--- One band's step.
---@param game Meridian
---@param band OutcastBand
---@return boolean stays
local function live(game, band)
    local c, t = cfg(), now(game)
    local flagship = band.records[1]
    for i = #band.records, 1, -1 do
        local r = band.records[i]
        if not NpcLifecycle:isAlive(r) or not NpcLifecycle:isAlive(r.entity) then table.remove(band.records, i) end
    end
    local first = band.records[1]
    if not first then
        if band.kind == "oathless" and flagship and flagship.killedByPlayer then
            require("Modules.NPC.Reputation"):modify(Factions.Vesperate, c.oathless.standing)
            game:logMessage("The Vesperate has struck a name from its list. It thinks better of you.", PALE)
        end
        return false
    end
    if t >= band.lookAt then
        band.lookAt = t + LOOK_EVERY
        -- (Veilbreakers keep to their rift)
        local prey = WANTS[band.kind](game, band.kind == "veilbreakers" and band.home or first.body:getPos())
        if prey ~= band.prey then
            band.prey = prey
            for _, r in ipairs(band.records) do r.pilot:clearActions(r) end
        end
        if prey or band.kind == "veilbreakers" then band.wantedAt = t end
    end
    ---@type boolean
    local gone
    if band.kind == "oathless" then
        gone = crossOut(game, band, first)
    else
        gone = t >= band.leavesAt or t - band.wantedAt > c.idle
    end
    if not gone then return true end
    local here = game:shipPosition()
    if here and distance(here, first.body:getPos()) <= c.reach then game:logMessage(GONE[band.kind], PALE) end
    for _, r in ipairs(band.records) do game.npcs:remove(r, "gone") end
    return false
end

--- Count down to a band that comes by itself.
---@param kind OutcastKind
---@param every number[]
---@param dt number
---@return boolean due
local function due(kind, every, dt)
    local left = (Outcasts.timers[kind] or between(every)) - dt
    Outcasts.timers[kind] = left > 0 and left or nil
    return left <= 0
end

--- A place for a rift nobody asked for: open space, off to one side.
---@param here NpcPoint
---@return NpcPoint|nil
local function openSpace(here)
    for _ = 1, 8 do
        local at = away(here, between(cfg().veilbreakers.distance))
        if GravityWellSystem:depthAt(Position(at.x, at.y, at.z)) <= 0 then return at end
    end
    return nil
end

--- Barrowmen after a fight: the guns have been quiet a while, and somebody
--- near is hurt.
---@param game Meridian
local function pickOver(game)
    local c, t, lost = cfg().barrowmen, now(game), Outcasts.lost
    while lost[1] and t - lost[1].time > c.within do table.remove(lost, 1) end
    if #lost < c.dead or t < Outcasts.quietUntil or t - lost[#lost].time < c.after then return end
    local at = lost[#lost].at
    Outcasts.lost, Outcasts.quietUntil = {}, t + c.again
    if math.random() >= c.chance or not WANTS.barrowmen(game, at) then return end
    if Outcasts.come(game, "barrowmen", at) then
        game:alert("BARROWMEN", "Barrowmen. They followed the fight here, and want the weakest ship.", WARN)
        ShipVoice.play("scanner_activity")
    end
end

--- Each step.
---@param game Meridian
---@param dt number
function Outcasts.update(game, dt)
    if not game.npcs or not game:isTravelGame() or not game.galaxy then return end
    if Outcasts.systemId ~= game.currentSystemId then
        if Outcasts.systemId then Outcasts.bands, Outcasts.lost = {}, {} end -- (left behind)
        Outcasts.systemId = game.currentSystemId
    end
    for i = #Outcasts.bands, 1, -1 do
        if not live(game, Outcasts.bands[i]) then table.remove(Outcasts.bands, i) end
    end
    local here = game:shipPosition()
    if not here or not playerSeen(game) then return end
    local c, level = cfg(), levelOf(game)
    if level >= c.barrowmen.from then pickOver(game) end
    -- (they smell it: the count is only of the time spent carrying it)
    if level >= c.eaters.from and remnantAboard() >= c.eaters.units and not bandOf("eaters")
        and due("eaters", c.eaters.every, dt) and Outcasts.come(game, "eaters", here) then
        game:alert("EATERS", "Remnant Eaters. They want the Raw Remnant in your hold.", WARN)
        ShipVoice.play("scanner_activity")
    end
    if level >= c.veilbreakers.from and not bandOf("veilbreakers") and due("veilbreakers", c.veilbreakers.every, dt) then
        local at = openSpace(here)
        if at and Outcasts.come(game, "veilbreakers", at) then
            game:alert("RIFT", string.format("Veilbreakers have forced a rift open, %s away.",
                UniverseScaleConfig:formatDistance(distance(here, at))), WARN)
        end
    end
    if level >= c.oathless.from and not bandOf("oathless") and due("oathless", c.oathless.every, dt)
        and Outcasts.come(game, "oathless", here) then
        game:alert("OATHLESS", "An Oathless flagship has crossed in beside you. Hold it, or it will leave when it is losing.", WARN)
        ShipVoice.play("scanner_activity")
    end
end

return Outcasts
