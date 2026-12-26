local OreData = require("Shared.Data.OreData")
local Items = require("Shared.Registries.Items")

--- A rift beside an asteroid field turns its rock (Config.game.turning).
---
--- Some of the field's rocks -- the same ones every time, from their own seeds
--- -- turn to another ore while the rift stands: those nearest it first, each
--- over a while of its own, in which it gives some of both. Once the rift is
--- closed or gone the rock settles back, slower than it turned.
---
--- How far a field has turned follows from three times (when it began, when
--- its rift closes, now), so nothing has to be kept up while the player is
--- away and nothing jumps when they come back.
---@class (exact) FieldTurning
---@field systemId integer
---@field field integer which of the system's fields (AsteroidFields.places)
---@field zone string the rift's key (ResourceZones)
---@field gen integer which of that zone's rifts
---@field itemId integer the ore its rocks turn to
---@field start number the game time it began
---@field ends number the game time its rift closes, or closed
---@field x number the rift, from the field's middle
---@field y number
---@field z number

---@class (exact) LiveTurning
---@field state FieldTurning
---@field field AsteroidField
---@field ore ItemDefinition

---@class (exact) OreTurning
---@field list FieldTurning[] every field turning or settling, in any system
---@field live table<Entity, table<integer, LiveTurning>> belt -> field index -> its turning, in the system being played
---@field timer number
---@field version integer monotonic version bumped whenever live turning fields change
---@field progress fun(state: FieldTurning, now: number): number
---@field shareOf fun(state: FieldTurning, field: AsteroidField, asteroid: BeltAsteroidRecord, progress: number): number
---@field pick fun(seed: GameSeed): integer|nil
---@field site fun(rng: RNG): { x: number, y: number, z: number }|nil
local OreTurning = { list = {}, live = setmetatable({}, { __mode = "k" }), timer = 0, version = 0 }

local VIOLET = { 0.80, 0.66, 1.00 }

---@return ConfigGameTurning
local function cfg() return Config.game.turning end

---@return number
local function now() return Meridian and Meridian.simTime or 0 end

function OreTurning:reset()
    self.list = {}
    self.live = setmetatable({}, { __mode = "k" })
    self.timer = 0
    self.version = self.version + 1
end

--- How far a field has turned, 0..1: up while its rift stands, down after.
---@param state FieldTurning
---@param at number the game clock
---@return number
function OreTurning.progress(state, at)
    local up = math.max(0, math.min(1, (math.min(at, state.ends) - state.start) / cfg().turnSeconds))
    return math.max(0, up - math.max(0, at - state.ends) / cfg().settleSeconds)
end

--- How far one rock of a field that has turned `progress` is itself: 0 (what
--- it always was, as most stay) to 1 (all turned).
---@param state FieldTurning
---@param field AsteroidField
---@param asteroid BeltAsteroidRecord
---@param progress number
---@return number
function OreTurning.shareOf(state, field, asteroid, progress)
    if progress <= 0 or ((asteroid.rotSeed or 0) * 0.6180339887498949) % 1 >= cfg().rocks then return 0 end
    local x = asteroid.px - field.px - state.x
    local y = asteroid.py - field.py - state.y
    local z = asteroid.pz - field.pz - state.z
    local far = math.min(1, math.sqrt(x * x + y * y + z * z) / (field.radius * 2))
    local span = cfg().rockSpan
    return math.max(0, math.min(1, (progress - far * (1 - span)) / span))
end

--- The ore a rift turns rock to (ores.toml [turning]).
---@param seed GameSeed
---@return integer|nil itemId
function OreTurning.pick(seed)
    local ores = OreData.turning()
    ---@type number
    local total = 0
    for _, ore in ipairs(ores) do total = total + ore.weight end
    local roll = RNG.Create(seed + 31):getUniform() * total
    for _, ore in ipairs(ores) do
        roll = roll - ore.weight
        if roll <= 0 then return ore.id end
    end
    return ores[#ores] and ores[#ores].id or nil
end

--- A place beside one of the system's fields for a rift to open at, or nil.
---@param rng RNG
---@return { x: number, y: number, z: number }|nil
function OreTurning.site(rng)
    local places = require("Modules.Exploration.Managers.AsteroidFields").places
    if #places == 0 then return nil end
    local place = places[rng:getInt(1, #places)]
    local angle = rng:getUniform() * math.pi * 2
    local off = place.field.radius + cfg().standoff
    return { x = place.position.x + math.cos(angle) * off, y = place.position.y + off * 0.08,
        z = place.position.z + math.sin(angle) * off }
end

--- Put what is turning in the system being played where its rocks can be
--- asked (AsteroidOre), forgetting the fields that have settled.
---@param systemId integer
function OreTurning:refresh(systemId)
    local places = require("Modules.Exploration.Managers.AsteroidFields").places
    self.live = setmetatable({}, { __mode = "k" })
    for i = #self.list, 1, -1 do
        local state = self.list[i]
        if now() > state.ends and OreTurning.progress(state, now()) <= 0 then
            table.remove(self.list, i)
        elseif state.systemId == systemId then
            local place = places[state.field]
            local ore = Items:getDefinition(state.itemId)
            if place and ore then
                local byField = self.live[place.belt]
                if not byField then
                    byField = {}
                    self.live[place.belt] = byField
                end
                byField[place.field.index] = { state = state, field = place.field, ore = ore }
            end
        end
    end
    self.version = self.version + 1
end

--- A rift stands here: any field right beside it begins to turn (unless
--- another rift has it already).
---@param zone ResourceZone
function OreTurning:opened(zone)
    local c = cfg()
    if zone.remaining < 1 or not zone.fadesAt then return end
    for i, place in ipairs(require("Modules.Exploration.Managers.AsteroidFields").places) do
        local x, y, z = zone.position.x - place.position.x, zone.position.y - place.position.y,
            zone.position.z - place.position.z
        if x * x + y * y + z * z <= (place.field.radius + c.reach) ^ 2 then
            local taken = false
            for _, state in ipairs(self.list) do
                taken = taken or (state.systemId == zone.systemId and state.field == i)
            end
            local itemId = not taken and OreTurning.pick(zone.seed) or nil
            if itemId then
                -- One that was here before the player came has been at it a while
                local before = zone.torn and 0 or RNG.Create(zone.seed + 37):getUniform() * c.turnSeconds * c.headStart
                self.list[#self.list + 1] = {
                    systemId = zone.systemId, field = i, zone = zone.key, gen = zone.gen or 0, itemId = itemId,
                    start = now() - before, ends = zone.fadesAt, x = x, y = y, z = z,
                }
            end
        end
    end
    self:refresh(zone.systemId)
end

--- What a rock is turning to, and how far: nil, 0 for one that is not.
---@param belt Entity
---@param asteroid BeltAsteroidRecord
---@return ItemDefinition|nil ore, number share
function OreTurning:of(belt, asteroid)
    local byField = self.live[belt]
    local turning = byField and asteroid.field and byField[asteroid.field]
    if not turning then return nil, 0 end
    local share = OreTurning.shareOf(turning.state, turning.field, asteroid, OreTurning.progress(turning.state, now()))
    if share <= 0 then return nil, 0 end
    return turning.ore, share
end

--- A field's turning, for the readouts: the ore, how far, and whether its rift
--- still stands.
---@param belt Entity
---@param field AsteroidField
---@return ItemDefinition|nil ore, number progress, boolean rising
function OreTurning:reading(belt, field)
    local turning = self.live[belt] and self.live[belt][field.index]
    if not turning then return nil, 0, false end
    return turning.ore, OreTurning.progress(turning.state, now()), now() < turning.state.ends
end

--- Entering a system: what the player is told of its fields.
---@param game Meridian
function OreTurning:enterSystem(game)
    self.timer = 0
    self:refresh(game.currentSystemId or 1)
    for _, place in ipairs(require("Modules.Exploration.Managers.AsteroidFields").places) do
        local ore, progress, rising = self:reading(place.belt, place.field)
        if ore and rising then
            game:logMessage(string.format("Miners report the rock of %s turning to %s (%d%%). There is a rift beside it.",
                place.name, ore.displayName, math.floor(progress * 100 + 0.5)), VIOLET)
        end
    end
end

--- Each step: a rift that has gone stops turning its field, and now and then
--- the rocks are brought up to date.
---@param game Meridian
---@param dt number
function OreTurning:update(game, dt)
    self.timer = self.timer - dt
    if self.timer > 0 then return end
    self.timer = cfg().every
    if not next(self.live) then return end
    local ResourceZones = require("Modules.Exploration.Managers.ResourceZones")
    for _, byField in pairs(self.live) do
        for _, turning in pairs(byField) do
            local state = turning.state
            for _, zone in ipairs(ResourceZones.zones) do
                if zone.key == state.zone and state.ends > now()
                    and (zone.remaining < 1 or (zone.gen or 0) ~= state.gen) then
                    state.ends = now()
                    game:notify("The rift is gone. The rock it was turning will settle back in time.", VIOLET)
                end
            end
        end
    end
    self:refresh(game.currentSystemId or 1)
    if game.npcs and game.npcs.mining then game.npcs.mining:refreshOres() end
    require("Modules.CelestialObjects.Systems.AsteroidFieldSystem"):refreshOres()
end

---@return FieldTurning[]
function OreTurning:snapshot()
    ---@type FieldTurning[]
    local out = {}
    for i, s in ipairs(self.list) do
        out[i] = { systemId = s.systemId, field = s.field, zone = s.zone, gen = s.gen, itemId = s.itemId,
            start = s.start, ends = s.ends, x = s.x, y = s.y, z = s.z }
    end
    return out
end

---@param data FieldTurning[]
function OreTurning:restore(data)
    self:reset()
    for i, s in ipairs(data) do self.list[i] = s end
end

require("Shared.Helpers.AsteroidOre").setTurning(function(belt, asteroid) return OreTurning:of(belt, asteroid) end)

return OreTurning
