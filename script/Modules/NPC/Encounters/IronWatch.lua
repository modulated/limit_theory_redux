local Common = require("Modules.NPC.Encounters.Common")
local Factions = require("Modules.NPC.Factions")
local GravityWellSystem = require("Modules.Physics.Systems.GravityWellSystem")
local ShipVoice = require("Shared.Audio.ShipVoice")

--- The Iron Watch: old station guns and guard ships that never got the
--- order to stop. Some dangerous systems have one, always in the same place
--- (settled by the system's seed), until it is beaten: then it is gone for
--- good.
---
--- It leaves everybody alone but whoever comes near its post. That earns one
--- warning, in a language nobody speaks, and time to turn round. Who stays,
--- comes back, or fires on it is fired on until they are well away.
---@class (exact) IronPost
---@field at NpcPoint
---@field records NpcRecord[]
---@field guns NpcRecord[] those of them that can't move
---@field warned boolean|nil
---@field openAt number|nil when its patience runs out
---@field firing boolean|nil

---@class (exact) IronWatch: Encounter
---@field post IronPost|nil
---@field looked boolean whether this system has been asked for one
---@field holds fun(system: GalaxySystem): boolean
---@field place fun(game: Meridian, system: GalaxySystem): NpcPoint|nil
---@field raise fun(game: Meridian, at: NpcPoint): IronPost|nil
local IronWatch = { post = nil, looked = false }

--- What they say. It means nothing to anyone.
local WORDS = {
    "\"Orrim tesk. Orrim vael tesk. Hadderen isk noor.\"",
    "\"Vael isk hadderen. Tesk oru, tesk oru, tesk oru.\"",
    "\"Hadder vaen isk orrim? Noor tesk. Noor tesk.\"",
}

---@return { from: integer, chance: number, distance: number[], guns: integer, ring: number, ships: integer, round: number, near: number, patience: integer, chase: number }
local function cfg() return Config.game.encounters.ironWatch end

---@param id integer
---@return string
local function keyOf(id) return "ironWatch:" .. id end

---@param system GalaxySystem
---@return RNG
local function rngOf(system)
    local seed = tonumber(tostring(system.seed or system.id):match("%d+")) or 1
    return RNG.Create(math.floor((seed + system.id * 104729) % 2147483646) + 1)
end

--- Whether a system has one, or had.
---@param system GalaxySystem
---@return boolean
function IronWatch.holds(system)
    return system.id ~= 1 and (system.hostility or 0) >= cfg().from and rngOf(system):getUniform() < cfg().chance
end

--- Where it stands: off to one side of the system's first station, clear of
--- any planet.
---@param game Meridian
---@param system GalaxySystem
---@return NpcPoint|nil
function IronWatch.place(game, system)
    local docks = game.npcs.places and game.npcs.places.docks or {}
    local from = docks[1] and game.npcs:positionOf(docks[1].entity)
    if not from then return nil end
    local rng, range = rngOf(system), cfg().distance
    rng:getUniform() -- (that one decided whether it is here)
    for _ = 1, 12 do
        local a = rng:getUniform() * 2 * math.pi
        local far = range[1] + (range[2] - range[1]) * rng:getUniform()
        local at = { x = from.x + math.cos(a) * far, y = from.y + (rng:getUniform() - 0.5) * 0.3 * far,
            z = from.z + math.sin(a) * far }
        if GravityWellSystem:depthAt(Position(at.x, at.y, at.z)) <= 0 then return at end
    end
    return nil
end

--- What one of them does (Think).
---@param record NpcRecord
---@param ctx NpcSystem
---@return NpcAction
local function job(record, ctx)
    -- (required here: the actions reach back to the ships' systems)
    local Actions = require("Modules.NPC.Actions")
    local post = IronWatch.post
    if not post or (record.pilot.stats.maxSpeed or 0) <= 0 then return Actions.Wait(20, "Standing watch") end
    local game = ctx.game
    local ship, here = game.playerShip, game:shipPosition()
    if post.firing and ship and here and Common.playerSeen(game) and Common.distance(here, post.at) <= cfg().chase then
        return Actions.Attack(ship)
    end
    return Actions.Orbit(post.at, cfg().round, 90, 10, "Standing watch")
end

--- It is here: a ring of guns, and the ships that guard it.
---@param game Meridian
---@param at NpcPoint
---@return IronPost|nil
function IronWatch.raise(game, at)
    local c = cfg()
    ---@type IronPost
    local post = { at = at, records = {}, guns = {} }
    ---@param role string
    ---@param spot NpcPoint|Position
    ---@return NpcRecord|nil
    local function add(role, spot)
        local record = game.npcs:spawn(role, spot, math.random(1, 2 ^ 30))
        if not record then return nil end
        record.mind = job
        Common.side(record, Factions.Shape, false)
        post.records[#post.records + 1] = record
        return record
    end
    for i = 1, c.guns do
        local a = i / c.guns * 2 * math.pi
        post.guns[#post.guns + 1] = add("ironGun",
            { x = at.x + math.cos(a) * c.ring, y = at.y + (i % 2 - 0.5) * c.ring * 0.5, z = at.z + math.sin(a) * c.ring })
    end
    for _ = 1, c.ships do add("ironGuard", game.npcs:near(at, c.round)) end
    if #post.records == 0 then return nil end
    IronWatch.post = post
    game:refreshHostilities()
    return post
end

--- Its guns go live, or quiet again.
---@param game Meridian
---@param post IronPost
---@param firing boolean
local function turn(game, post, firing)
    post.firing, post.openAt = firing, nil
    for _, record in ipairs(post.records) do
        Common.side(record, firing and Factions.Outcast or Factions.Shape, firing)
    end
    game:refreshHostilities()
end

function IronWatch.leave() IronWatch.post, IronWatch.looked = nil, false end

---@param game Meridian
---@param _dt number
function IronWatch.update(game, _dt)
    local Encounters = require("Modules.NPC.Encounters")
    local id = game.currentSystemId
    if not IronWatch.looked and id then
        local system = game.galaxy and game.galaxy.systems[id]
        if system and not Encounters.done[keyOf(id)] and IronWatch.holds(system) then
            if not (game.npcs.places and game.npcs.places.docks and game.npcs.places.docks[1]) then return end
            local at = IronWatch.place(game, system)
            if at then IronWatch.raise(game, at) end
        end
        IronWatch.looked = true
    end
    local post = IronWatch.post
    if not post then return end
    Common.prune(post.records)
    if #post.records == 0 then
        IronWatch.post = nil
        if id then Encounters.done[keyOf(id)] = true end
        game:alert("IRON WATCH", "The Iron Watch is relieved. Nothing here is waiting for orders any more.", Common.PALE)
        return
    end
    local c, t, here = cfg(), Common.now(game), game:shipPosition()
    if not post.firing then
        for _, record in ipairs(post.records) do
            if Common.hullLeft(record.entity) < 0.999 then
                turn(game, post, true)
                game:alert("IRON WATCH", "The Iron Watch has opened fire.", Common.WARN)
                return
            end
        end
    end
    local d = here and Common.playerSeen(game) and Common.distance(here, post.at) or math.huge
    if post.firing then
        if d > c.chase then turn(game, post, false) end
    elseif d > c.near then
        post.openAt = nil
    elseif not post.warned then
        post.warned, post.openAt = true, t + c.patience
        game:alert("IRON WATCH", string.format("%s The guns turn towards you. Leave within %d seconds.",
            WORDS[math.random(#WORDS)], c.patience), Common.WARN)
        ShipVoice.play("scanner_activity")
    elseif not post.openAt or t >= post.openAt then
        turn(game, post, true)
        game:alert("IRON WATCH", "The Iron Watch has opened fire. It only warns once.", Common.WARN)
    end
end

return IronWatch
