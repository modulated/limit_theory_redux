local Comms = require("Modules.NPC.Comms")
local ConstructComponents = require("Modules.Constructs.Components")
local CoreComponents = require("Modules.Core.Components")
local Factions = require("Modules.NPC.Factions")
local FeedbackCue = require("Shared.Audio.FeedbackCue")
local GravityWellSystem = require("Modules.Physics.Systems.GravityWellSystem")
local NpcLifecycle = require("Modules.NPC.NpcLifecycle")
local PhysicsComponents = require("Modules.Physics.Components")
local RiftEntities = require("Modules.NPC.RiftEntities")

--- The two that hunt (Config.game.riftHunters). Both take their time, and
--- fight only once they show themselves; from then on they are RiftEntities'
--- like the rest: weak in gravity, and gone after a while.
---
---   Caller    a ship the player has met, holding still in the dark, asking
---             for help by name, in the same words every time. Whoever comes
---             close is struck. A full scan from further off, or a Vesper
---             Bell, exposes it first, and it is weaker for it.
---   Follower  it comes out unseen when the player pushes a rift too far, and
---             keeps a little behind their ship, whichever way they turn,
---             from system to system, stronger the longer it is left. It
---             fights when it is shot at, or when it has waited long enough.
---@class (exact) MetShip a ship the player came close to
---@field label string
---@field faction string
---@field role string
---@field sizeClass string

---@class (exact) FollowerTrail
---@field age number seconds it has followed

---@class (exact) RiftHuntersSave
---@field timer number|nil
---@field met MetShip[]
---@field trail number|nil the Follower's age

---@class (exact) CallerState
---@field record NpcRecord
---@field line string what it says, each time
---@field callAt number when it calls next
---@field untilTime number when it gives up
---@field closeFor number seconds the player has been close

---@class (exact) RiftHunters
---@field met MetShip[] the latest last
---@field timer number|nil seconds to the next Caller
---@field caller CallerState|nil
---@field trail FollowerTrail|nil
---@field shadow NpcRecord|nil the Follower, in this system
---@field shadowAt number when it catches up
---@field spot NpcPoint where the Follower keeps
---@field lookAt number
---@field fighting boolean the Follower has turned on the player
---@field systemId integer|nil the system all this is in
---@field unmask fun(record: NpcRecord)
---@field reset fun()
---@field owns fun(record: NpcRecord): boolean
---@field job fun(record: NpcRecord): NpcAction
---@field call fun(game: Meridian): NpcRecord|nil
---@field expose fun(game: Meridian, record: NpcRecord): string[]|nil
---@field answer fun(game: Meridian, record: NpcRecord): boolean
---@field rung fun(game: Meridian, near: NpcRecord[])
---@field opened fun(game: Meridian)
---@field update fun(game: Meridian, dt: number)
---@field snapshot fun(): RiftHuntersSave
---@field restore fun(state: RiftHuntersSave|nil)
local RiftHunters = {
    met = {}, timer = nil, caller = nil, trail = nil, shadow = nil, shadowAt = 0, spot = { x = 0, y = 0, z = 0 },
    lookAt = 0, fighting = false, systemId = nil,
}

local WARN, COLD = { 1.0, 0.45, 0.35 }, { 0.66, 0.86, 1.00 }
local MEET_EVERY = 5   -- seconds between looks at who is near
local MET_KEPT = 12

--- Roles whose names are worth copying: people one passes and forgets
local PASSERS_BY = { trader = true, miner = true, mercenary = true }

--- What it says. The words are always the same: that is how one can tell.
local LINES = {
    "It's %s. Drive's dead. We're all still aboard. Please come closer.",
    "It's %s. You know us. The lights are on. Come and see.",
    "It's %s. We can see you from here. Come closer. We're all still aboard.",
}

--- Hull models by the size of the ship it copies
local HULL_LIKE = { small = "compact", medium = "medium", large = "large", capital = "large" }

---@return ConfigGameRiftHunters
local function cfg() return Config.game.riftHunters end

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

--- (What the system held goes with it; whom the player met, and what
--- follows them, does not.)
local function leaveSystem()
    RiftHunters.caller, RiftHunters.shadow, RiftHunters.shadowAt = nil, nil, 0
    RiftHunters.lookAt, RiftHunters.fighting = 0, false
end

function RiftHunters.reset()
    leaveSystem()
    RiftHunters.met, RiftHunters.timer, RiftHunters.trail, RiftHunters.systemId = {}, nil, nil, nil
end

--- A record shot at: its hull or its shield isn't whole.
---@param record NpcRecord
---@return boolean
local function hurt(record)
    local health = record.entity:get(CoreComponents.Health)
    local defense = record.entity:get(ConstructComponents.Defense)
    if health and health:getCurrentHealth() < health:getMaxHealth() - 0.5 then return true end
    return defense ~= nil and defense:getCurrentShield() < defense:getMaxShield() * 0.9
end

--- Whether a ship is one of these, still pretending.
---@param record NpcRecord
---@return boolean
function RiftHunters.owns(record)
    local caller = RiftHunters.caller
    return (caller ~= nil and caller.record == record) or (record == RiftHunters.shadow and not RiftHunters.fighting)
end

--- What one still pretending does (Think).
---@param record NpcRecord
---@return NpcAction
function RiftHunters.job(record)
    local Actions = require("Modules.NPC.Actions")
    if record == RiftHunters.shadow then return Actions.Orbit(RiftHunters.spot, 0.02, 60, nil, "Following") end
    return Actions.Wait(30, "Holding still")
end

--- What it is, whatever it says: no one is blamed for it, and its wreck
--- leaves what such a thing leaves.
---@param record NpcRecord
function RiftHunters.unmask(record)
    if not record.disguise then return end
    record.disguise = nil
    record.role = record.role == "follower" and "follower" or "caller"
    record.faction = Factions.Rift
    record.label = Config.game.npc.roles[record.role].label or record.role
    record.labelEntry.label = record.label
end

--- It shows itself: from here on it is out of the rift for all to see.
---@param game Meridian
---@param record NpcRecord
---@param kind "caller"|"follower"
---@param strength number
local function show(game, record, kind, strength)
    RiftHunters.unmask(record)
    local r, g, b = Factions.color(Factions.Rift)
    record.labelEntry.color = { r, g, b }
    local targetable = record.entity:get(ConstructComponents.Targetable)
    if targetable then targetable:setTeam(Factions.Rift) end
    if record.battery then
        record.battery.team = Factions.Rift
        record.battery:setAIActive(true)
    end
    local health = record.entity:get(CoreComponents.Health)
    if health then
        local share = health:getCurrentHealth() / math.max(1, health:getMaxHealth())
        health:setMaxHealth(health:getMaxHealth() * strength)
        health:setCurrentHealth(health:getMaxHealth() * share)
    end
    record.pilot:clearActions(record)
    RiftEntities.adopt(game, kind, record)
    game:refreshHostilities()
    FeedbackCue.emit("rift_open")
end

--- Whom the player passes: names a Caller can use.
---@param game Meridian
---@param here NpcPoint
local function meet(game, here)
    for _, record in ipairs(game.npcs.records) do
        if PASSERS_BY[record.role] and not record.disguise and not record.unit and not record.armyShip and record.body
            and NpcLifecycle:isActive(record) and distance(record.body:getPos(), here) <= cfg().meets then
            for i, m in ipairs(RiftHunters.met) do
                if m.label == record.label then
                    table.remove(RiftHunters.met, i)
                    break
                end
            end
            RiftHunters.met[#RiftHunters.met + 1] = {
                label = record.label, faction = record.faction, role = record.role,
                sizeClass = record.pilot.stats.sizeClass or "medium",
            }
            if #RiftHunters.met > MET_KEPT then table.remove(RiftHunters.met, 1) end
        end
    end
end

--- Someone met who isn't in the system now.
---@param game Meridian
---@return MetShip|nil
local function someoneMet(game)
    ---@type table<string, boolean>
    local present = {}
    for _, record in ipairs(game.npcs.records) do present[record.label] = true end
    ---@type MetShip[]
    local list = {}
    for _, m in ipairs(RiftHunters.met) do
        if not present[m.label] then list[#list + 1] = m end
    end
    return #list > 0 and list[math.random(#list)] or nil
end

---@param game Meridian
---@param caller CallerState
local function speak(game, caller)
    Comms.emit(game, "distress", string.format("%s: \"%s\"", caller.record.label, caller.line), {
        faction = caller.record.faction, channelCooldown = 0, sfx = "sonar_ping", sfxGain = 0.55, sfxGap = 4.0,
    })
end

--- A Caller takes its place, out in the deep, and calls.
---@param game Meridian
---@return NpcRecord|nil
function RiftHunters.call(game)
    local here, c = game:shipPosition(), cfg().caller
    local who = here and game.npcs and someoneMet(game)
    if not here or not who then return nil end
    local far = c.distance[1] + (c.distance[2] - c.distance[1]) * math.random()
    local a = math.random() * 2 * math.pi
    local at = { x = here.x + math.cos(a) * far, y = here.y + (math.random() - 0.5) * 0.2 * far, z = here.z + math.sin(a) * far }
    if GravityWellSystem:depthAt(Position(at.x, at.y, at.z)) > 0 then return nil end
    local record = game.npcs:spawn("caller", at, math.random(1, 2 ^ 30),
        { faction = who.faction, archetype = HULL_LIKE[who.sizeClass] or "medium", sizeClass = who.sizeClass })
    if not record then return nil end
    -- Its name, its trade and its colours are those of the ship it copies;
    -- the crew it borrowed them from knows nothing of it
    record.disguise, record.role, record.label, record.labelEntry.label = true, who.role, who.label, who.label
    record.namedUntil = math.huge -- (every light on)
    if record.battery then record.battery:setAIActive(false) end
    RiftHunters.caller = {
        record = record, line = string.format(LINES[math.random(#LINES)], (who.label:gsub('"', ""))),
        callAt = now(game) + c.every, untilTime = now(game) + c.patience, closeFor = 0,
    }
    speak(game, RiftHunters.caller)
    return record
end

--- It has seen that it is known, before anyone came close.
---@param game Meridian
---@param record NpcRecord
---@return string[]|nil readings for the scan; nil when it is nothing of the kind
function RiftHunters.expose(game, record)
    local caller = RiftHunters.caller
    if caller and caller.record == record then
        local name = record.label
        RiftHunters.caller = nil
        show(game, record, "caller", cfg().caller.exposed)
        game:alert("CALLER", "That isn't " .. name .. ". There is no one aboard.", WARN)
        return { "crew: none", "transmitter: none", "voice: " .. name, "a Caller, caught before it could strike" }
    end
    if record == RiftHunters.shadow and not RiftHunters.fighting then
        return { "crew: none", "mass: changes", "heading: yours", "a Follower. It leaves when it is destroyed" }
    end
    return nil
end

--- Hailed, it says what it said.
---@param game Meridian
---@param record NpcRecord
---@return boolean answered here, instead of as a ship would
function RiftHunters.answer(game, record)
    if not RiftHunters.owns(record) then return false end
    if RiftHunters.caller and RiftHunters.caller.record == record then
        speak(game, RiftHunters.caller)
    else
        game:notify("Your own hail comes back, a little late.", COLD)
    end
    return true
end

--- A Vesper Bell was rung: they ring back.
---@param game Meridian
---@param near NpcRecord[] the ships in its reach
function RiftHunters.rung(game, near)
    for _, record in ipairs(near) do
        if RiftHunters.owns(record) then
            game:notify("Something rang back.", WARN)
            RiftHunters.expose(game, record)
            return
        end
    end
end

--- The player pushed a rift too far: something may have come out that
--- nobody saw.
---@param game Meridian
function RiftHunters.opened(game)
    if RiftHunters.trail or game.playerDead or math.random() >= cfg().follower.chance then return end
    RiftHunters.trail = { age = 0 }
    RiftHunters.shadowAt = now(game) + cfg().follower.catchUp
end

--- The Caller, waiting.
---@param game Meridian
---@param here NpcPoint
---@param dt number
local function wait(game, here, dt)
    local caller, c, t = RiftHunters.caller, cfg().caller, now(game)
    if not caller then return end
    local record = caller.record
    if not NpcLifecycle:isAlive(record) or not record.entity:isValid() then
        RiftHunters.caller = nil
        return
    end
    local d = distance(record.body:getPos(), here)
    caller.closeFor = (d <= c.strike and not game.docked) and caller.closeFor + dt or 0
    if caller.closeFor >= c.hesitates or hurt(record) then
        RiftHunters.caller = nil
        local name = record.label
        show(game, record, "caller", 1)
        if d <= c.strike then
            local ship = game.playerShip
            local capacitor = ship and ship:get(ConstructComponents.WeaponCapacitor)
            for _, bank in ipairs(capacitor and capacitor:getBanks() or {}) do bank.charge = 0 end
            local defense = ship and ship:get(ConstructComponents.Defense)
            if defense and not game.debugGod then defense:setCurrentShield(defense:getCurrentShield() * c.shieldLeft) end
            game:alert("CALLER", string.format("The lights on %s go out, and so do yours.", name), WARN)
        else
            game:alert("CALLER", string.format("%s stops calling, and turns.", name), WARN)
        end
        return
    end
    if t >= caller.untilTime then
        RiftHunters.caller = nil
        game:logMessage(record.label .. " has stopped calling. There is nothing there.", COLD)
        game.npcs:remove(record, "stopped calling")
    elseif t >= caller.callAt then
        caller.callAt = t + c.every
        speak(game, caller)
    end
end

--- Where it keeps: a little behind the ship, further off in gravity.
---@param game Meridian
---@param here NpcPoint
---@return NpcPoint
local function behind(game, here)
    local c = cfg().follower
    local cmp = game.playerShip and game.playerShip:get(PhysicsComponents.RigidBody)
    local ahead = cmp and cmp:getRigidBody():getRot():getForward() or { x = 0, y = 0, z = 1 }
    local far = c.behind * (1 + 3 * GravityWellSystem:depthAt(Position(here.x, here.y, here.z)))
    return { x = here.x - ahead.x * far, y = here.y - ahead.y * far, z = here.z - ahead.z * far }
end

--- How strong it has become.
---@param trail FollowerTrail
---@return number
local function strengthOf(trail)
    local c = cfg().follower
    return 1 + (c.strongest - 1) * math.min(1, trail.age / c.patience)
end

--- The Follower, behind the ship.
---@param game Meridian
---@param here NpcPoint
---@param dt number
local function follow(game, here, dt)
    local trail, c, t = RiftHunters.trail, cfg().follower, now(game)
    if not trail then return end
    local shadow = RiftHunters.shadow
    if RiftHunters.fighting and shadow then
        if NpcLifecycle:isAlive(shadow) and shadow.entity:isValid() then return end
        RiftHunters.shadow, RiftHunters.fighting = nil, false
        if NpcLifecycle:isDead(shadow) then
            RiftHunters.trail = nil
            game:notify("There is nothing behind you.", COLD)
        else -- (it went back to waiting)
            RiftHunters.shadowAt = t + c.catchUp
        end
        return
    end
    trail.age = trail.age + dt
    local at = behind(game, here)
    RiftHunters.spot.x, RiftHunters.spot.y, RiftHunters.spot.z = at.x, at.y, at.z
    if not shadow then
        if t < RiftHunters.shadowAt then return end
        local record = game.npcs:spawn("follower", at, math.random(1, 2 ^ 30), { maxHealth = math.floor(
            (Config.game.npc.roles.follower.maxHealth or 0) * strengthOf(trail)) })
        if not record then
            RiftHunters.shadowAt = t + c.catchUp
            return
        end
        record.disguise = true
        record.label = "A shape"
        record.labelEntry.label = record.label
        if record.battery then record.battery:setAIActive(false) end
        RiftHunters.shadow = record
        game:logMessage(trail.age < c.catchUp * 3 and "There is a shape a little behind you, whichever way you turn."
            or "The shape is still behind you.", COLD)
        return
    end
    if not NpcLifecycle:isAlive(shadow) or not shadow.entity:isValid() then
        RiftHunters.shadow, RiftHunters.shadowAt = nil, t + c.catchUp
        if NpcLifecycle:isDead(shadow) then RiftHunters.trail = nil end
        return
    end
    -- Outrun by a drive, it is there all the same
    if distance(shadow.body:getPos(), at) > c.behind * 4 then shadow.body:setPos(Position(at.x, at.y, at.z)) end
    if hurt(shadow) or trail.age >= c.patience then
        RiftHunters.fighting = true
        -- (its age is in its hull already: what it grew since it came)
        show(game, shadow, "follower", 1)
        game:alert("FOLLOWER", "It has stopped following.", WARN)
    end
end

--- Each step.
---@param game Meridian
---@param dt number
function RiftHunters.update(game, dt)
    if not game.npcs or not game:isTravelGame() or not game.galaxy then return end
    if game.playerDead then
        -- It has what it came for
        if RiftHunters.shadow and not RiftHunters.fighting then game.npcs:remove(RiftHunters.shadow, "done following") end
        RiftHunters.trail, RiftHunters.shadow, RiftHunters.fighting = nil, nil, false
        return
    end
    local here = game:shipPosition()
    if not here then return end
    local t = now(game)
    if RiftHunters.systemId ~= game.currentSystemId then
        if RiftHunters.systemId then leaveSystem() end
        RiftHunters.systemId, RiftHunters.shadowAt = game.currentSystemId, t + cfg().follower.catchUp
    end
    if t >= RiftHunters.lookAt or RiftHunters.lookAt > t + MEET_EVERY then
        RiftHunters.lookAt = t + MEET_EVERY
        if not game.docked then meet(game, here) end
    end
    wait(game, here, dt)
    if game.docked then
        -- It doesn't come in with the ship
        if RiftHunters.shadow and not RiftHunters.fighting then
            game.npcs:remove(RiftHunters.shadow, "waits outside")
            RiftHunters.shadow = nil
        end
        RiftHunters.shadowAt = t + cfg().follower.catchUp
        return
    end
    follow(game, here, dt)
    local c = cfg().caller
    if not RiftHunters.timer then RiftHunters.timer = c.next[1] + (c.next[2] - c.next[1]) * math.random() end
    if RiftHunters.caller then return end
    RiftHunters.timer = RiftHunters.timer - dt
    if RiftHunters.timer > 0 then return end
    local _, hostility = game:currentHostility()
    local came = (hostility or 0) >= c.from and RiftHunters.call(game) ~= nil
    RiftHunters.timer = not came and c.retry or nil
end

---@return RiftHuntersSave
function RiftHunters.snapshot()
    ---@type MetShip[]
    local met = {}
    for _, m in ipairs(RiftHunters.met) do
        met[#met + 1] = { label = m.label, faction = m.faction, role = m.role, sizeClass = m.sizeClass }
    end
    return { timer = RiftHunters.timer, met = met, trail = RiftHunters.trail and RiftHunters.trail.age or nil }
end

---@param state RiftHuntersSave|nil
function RiftHunters.restore(state)
    RiftHunters.reset()
    if not state then return end
    RiftHunters.timer = tonumber(state.timer)
    for _, m in ipairs(state.met or {}) do
        RiftHunters.met[#RiftHunters.met + 1] = { label = m.label, faction = m.faction, role = m.role, sizeClass = m.sizeClass }
    end
    if state.trail then RiftHunters.trail = { age = tonumber(state.trail) or 0 } end
end

return RiftHunters
