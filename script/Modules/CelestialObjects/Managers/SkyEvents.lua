--- What happens in the sky, now and then (Config.game.sky).
---
--- Everything follows from the seeds and the game clock, so it is the same
--- after a load or a jump back, and nothing of it is saved. Time is cut into
--- slots, a kind's own length each; a slot has one or none. The supernovae
--- are the galaxy's: every system sees the same one. The rest is a system's
--- own: a pulsar or two, comets, meteors, new stars and flashes in the clouds.
---
--- To look at only, but one that is seen can be recorded: a sensor pulse with
--- it in front of the ship puts it in the system's survey data, which stations
--- buy (SystemSurveyLog).

local CameraManager = require("Modules.Cameras.Managers.CameraManager")

---@alias SkyKind "pulsar"|"supernova"|"comet"|"meteor"|"birth"|"flash"

--- Something in the sky, for as long as it lasts.
---@class (exact) SkyEvent
---@field kind SkyKind
---@field key string|nil what it is recorded under (nil: nothing to record)
---@field dir Vec3f the way to it at `start`
---@field axis Vec3f what it moves round (comets), or lies along
---@field start number the game time it began
---@field ends number
---@field long number half its length and width across the sky, in radians
---@field wide number
---@field color Vec3f
---@field own number a number of its own: a pulsar's seconds a turn, else what its shape grows from

--- As it is drawn this frame (fragment/skyobject.glsl).
---@class (exact) SkyDrawn
---@field kind integer
---@field dir Vec3f
---@field along Vec3f
---@field long number
---@field wide number
---@field color Vec3f
---@field age number
---@field share number
---@field bright number
---@field own number

---@class (exact) SkyEvents
---@field KIND table<SkyKind, integer>
---@field NAMES table<SkyKind, string>
---@field sky BackdropState|nil the sky being drawn (Skybox.Create)
---@field timer number
---@field told table<string, boolean> what the log has spoken of
---@field forced SkyEvent[] put there by the debug menu
---@field plan fun(systemSeed: GameSeed, galaxySeed: GameSeed, knots: Vec3f[], now: number): SkyEvent[]
---@field where fun(event: SkyEvent, now: number): Vec3f
---@field brightness fun(event: SkyEvent, now: number): number
local SkyEvents = {
    KIND = { pulsar = 1, supernova = 2, comet = 3, meteor = 4, birth = 5, flash = 6 },
    NAMES = {
        pulsar = "pulsar", supernova = "supernova", comet = "comet", meteor = "meteor",
        birth = "newborn star", flash = "flash",
    },
    timer = 0, told = {}, forced = {},
}

local PALE = { 0.72, 0.84, 1.00 }

---@return ConfigGameSky
local function cfg() return Config.game.sky end

function SkyEvents:reset()
    self.timer, self.told, self.forced = 0, {}, {}
end

---@param v Vec3f
---@param axis Vec3f of length 1
---@param angle number
---@return Vec3f
local function turned(v, axis, angle)
    local c, s = math.cos(angle), math.sin(angle)
    local x = axis:cross(v)
    local d = axis:dot(v) * (1 - c)
    return Vec3f(v.x * c + x.x * s + axis.x * d, v.y * c + x.y * s + axis.y * d, v.z * c + x.z * s + axis.z * d)
end

--- A direction square to `dir`.
---@param rng RNG
---@param dir Vec3f
---@return Vec3f
local function beside(rng, dir)
    local other = rng:getDir3()
    local axis = dir:cross(other)
    if axis:length() < 0.05 then axis = dir:cross(Vec3f(other.y, -other.x, other.z + 1)) end
    return axis:normalize()
end

--- A direction where ships look: not straight up or down.
---@param rng RNG
---@return Vec3f
local function low(rng)
    local d = rng:getDir3()
    return Vec3f(d.x, d.y * 0.5, d.z):normalize()
end

---@param rng RNG
---@param kind SkyKind
---@param start number
---@param dir Vec3f
---@param key string|nil
---@return SkyEvent
local function make(rng, kind, start, dir, key)
    local c = cfg()
    ---@type SkyEvent
    local e = {
        kind = kind, key = key, dir = dir, axis = beside(rng, dir), start = start, ends = math.huge,
        long = 0.03, wide = 0.03, color = Vec3f(0.80, 0.88, 1.00), own = rng:getUniformRange(1, 100),
    }
    if kind == "pulsar" then
        e.own = rng:getUniformRange(c.pulsar.turn[1], c.pulsar.turn[2])
        e.color = Vec3f(0.70, 0.84, 1.00)
    elseif kind == "supernova" then
        e.long, e.wide = 0.026, 0.026
        e.color = Vec3f(0.86, 0.92, 1.00)
    elseif kind == "comet" then
        e.ends = start + c.comet.lasts
        e.long, e.wide = rng:getUniformRange(0.09, 0.16), 0.032
        e.color = Vec3f(1.00, 0.86, 0.66)
    elseif kind == "meteor" then
        e.ends = start + rng:getUniformRange(0.6, 1.3)
        e.long, e.wide = rng:getUniformRange(0.06, 0.16), 0.006
        e.color = rng:getUniform() < 0.5 and Vec3f(0.65, 1.00, 0.85) or Vec3f(1.00, 0.84, 0.62)
    elseif kind == "birth" then
        e.long, e.wide = 0.10, 0.10
        e.color = Vec3f(0.66, 0.80, 1.00)
    elseif kind == "flash" then
        e.ends = start + rng:getUniformRange(0.7, 1.8)
        e.long = rng:getUniformRange(0.10, 0.22)
        e.wide = e.long
        e.color = Vec3f(0.80, 0.86, 1.00)
    end
    return e
end

--- Near the middle of one of the nebula's clouds.
---@param rng RNG
---@param knots Vec3f[]
---@param out number how far off it, in radians
---@return Vec3f|nil
local function inCloud(rng, knots, out)
    if #knots == 0 then return nil end
    local knot = knots[rng:getInt(1, #knots)]
    return turned(knot, beside(rng, knot), rng:getUniform() * out)
end

--- Everything in a system's sky that has begun and is not over, meteors and
--- flashes included.
---@param systemSeed GameSeed
---@param galaxySeed GameSeed
---@param knots Vec3f[] the way to each of the nebula's clouds
---@param now number the game clock
---@return SkyEvent[]
function SkyEvents.plan(systemSeed, galaxySeed, knots, now)
    local c = cfg()
    ---@type SkyEvent[]
    local list = {}
    local rng = RNG.Create(systemSeed + 7001)
    for i = 1, rng:getInt(c.pulsar.count[1], c.pulsar.count[2]) do
        list[#list + 1] = make(rng, "pulsar", 0, low(rng), "pulsar:" .. i)
    end
    --- The events of one kind: of this slot and the `back` before it.
    ---@param kind SkyKind
    ---@param salt integer
    ---@param seed GameSeed
    ---@param slot SkySlots
    ---@param back integer
    ---@param place fun(rng: RNG): Vec3f|nil
    ---@param keyed boolean
    local function slots(kind, salt, seed, slot, back, place, keyed)
        local index = math.floor(now / slot.every)
        for i = index - back, index do
            local r = RNG.Create(seed + salt + i * 7919)
            if r:getUniform() < slot.chance then
                local start = (i + r:getUniform() * 0.9) * slot.every
                local dir = place(r)
                if dir and start <= now then
                    local e = make(r, kind, start, dir, keyed and kind .. ":" .. i or nil)
                    if now < e.ends then list[#list + 1] = e end
                end
            end
        end
    end
    slots("supernova", 7100, galaxySeed, c.supernova, 2, low, true)
    slots("comet", 7200, systemSeed, c.comet, 1, low, true)
    slots("birth", 7300, systemSeed, c.birth, 3, function(r) return inCloud(r, knots, 0.22) end, true)
    slots("meteor", 7400, systemSeed, c.meteor, 0, low, false)
    slots("flash", 7500, systemSeed, c.flash, 0, function(r) return inCloud(r, knots, 0.35) end, false)
    return list
end

--- Which way it is now: a comet crosses the sky.
---@param event SkyEvent
---@param now number
---@return Vec3f
function SkyEvents.where(event, now)
    if event.kind ~= "comet" then return event.dir end
    return turned(event.dir, event.axis, cfg().comet.crosses * (now - event.start) / cfg().comet.lasts)
end

--- How bright it is now, as a share of the most.
---@param event SkyEvent
---@param now number
---@return number
function SkyEvents.brightness(event, now)
    local age = now - event.start
    if event.kind == "comet" then
        return math.max(0, math.min(1, age / 240, (event.ends - now) / 240))
    elseif event.kind == "flash" then
        -- Two or three strokes, each dying quickly
        local s = age / (event.ends - event.start)
        local stroke = (s * (2 + event.own % 2)) % 1
        return (1 - s) * math.exp(-4 * stroke) * math.min(1, stroke * 12)
    end
    return 1
end

---@return number
local function clock() return Meridian and Meridian.simTime or 0 end

---@type SkyEvent[]|nil, BackdropState|nil, integer
local planned, plannedFor, plannedAt = nil, nil, -1

--- What is in the sky being drawn (looked up again every quarter second).
---@param sky BackdropState
---@param now number
---@return SkyEvent[]
local function current(sky, now)
    local tick = math.floor(now * 4)
    if not planned or plannedFor ~= sky or plannedAt ~= tick then
        planned = SkyEvents.plan(sky.seed, Meridian and Meridian.seed or sky.seed, sky.knots, now)
        plannedFor, plannedAt = sky, tick
        for _, e in ipairs(SkyEvents.forced) do
            if now >= e.start and now < e.ends then planned[#planned + 1] = e end
        end
    end
    return planned
end

--- What to draw now.
---@param sky BackdropState
---@return SkyDrawn[]
function SkyEvents:drawn(sky)
    local now = clock()
    ---@type SkyDrawn[]
    local out = {}
    for _, e in ipairs(current(sky, now)) do
        local age = now - e.start
        if age >= 0 and now < e.ends then
            local dir = SkyEvents.where(e, now)
            ---@type Vec3f
            local along = e.axis
            if e.kind == "comet" then
                -- Its tails point away from the system's star
                local away = CameraManager:getStarDir()
                local d = dir:dot(away)
                local off = Vec3f(dir.x * d - away.x, dir.y * d - away.y, dir.z * d - away.z)
                -- (nothing to go by right in front of the star: square to its path)
                along = off:length() > 0.02 and off:normalize() or e.axis:cross(dir):normalize()
            end
            out[#out + 1] = {
                kind = self.KIND[e.kind], dir = dir, along = along, long = e.long, wide = e.wide, color = e.color,
                age = age, bright = SkyEvents.brightness(e, now), own = e.own,
                share = e.kind == "pulsar" and (age / e.own) % 1 or age / (e.ends - e.start),
            }
        end
    end
    return out
end

--- How squarely the view is on it: the cosine of the angle off its middle.
---@param e SkyEvent
---@param now number
---@return number
local function facing(e, now)
    return SkyEvents.where(e, now):dot(CameraManager:getForward())
end

--- Each step: the log speaks once of what has come into view.
---@param game Meridian
---@param dt number
function SkyEvents:update(game, dt)
    self.timer = self.timer - dt
    if self.timer > 0 or game.docked or game.playerDead or game:isMapOpen() then return end
    self.timer = 1
    local sky, now = self.sky, game.simTime or 0
    if not sky then return end
    for _, e in ipairs(current(sky, now)) do
        local fresh = cfg().news[e.kind]
        local id = e.key and (e.kind == "supernova" and e.key or tostring(sky.seed) .. e.key)
        if id and fresh and now - e.start < fresh and now - e.start > 20 and not self.told[id]
            and facing(e, now) > 0.93 and not self:isRecorded(game, e) then
            self.told[id] = true
            game:logMessage(string.format("There is a %s in the sky ahead. Face it and pulse your sensors to record it.",
                self.NAMES[e.kind]), PALE)
        end
    end
end

--- Whether the survey data has it: a supernova in any system's.
---@param game Meridian
---@param e SkyEvent
---@return boolean
function SkyEvents:isRecorded(game, e)
    local Log = require("Modules.Exploration.Managers.SystemSurveyLog")
    if not e.key then return true end
    if e.kind ~= "supernova" then return Log:hasSight(game.currentSystemId or 1, e.key) end
    for id in pairs(Log.systems) do
        if Log:hasSight(id, e.key) then return true end
    end
    return false
end

--- A sensor pulse: whatever is in front of the view goes in the survey data.
---@param game Meridian
---@return boolean recorded
function SkyEvents:record(game)
    local sky, now = self.sky, game.simTime or 0
    if not sky then return false end
    ---@type SkyEvent|nil, number
    local best, close = nil, math.cos(math.rad(cfg().recordAngle))
    for _, e in ipairs(current(sky, now)) do
        local f = facing(e, now)
        if e.key and f > close and not self:isRecorded(game, e) then best, close = e, f end
    end
    if not best or not best.key then return false end
    local worth = cfg().worth[best.kind] or 0
    -- (an old one is only what is left of it)
    if best.kind == "supernova" and now - best.start > cfg().news.supernova then worth = math.floor(worth / 4) end
    require("Modules.Exploration.Managers.SystemSurveyLog"):recordSight(game.currentSystemId or 1, best.key, worth, game)
    require("Modules.Progression.ProfessionTracks"):addXp("explorer", cfg().xp, game)
    game:notify(string.format("%s recorded: worth about %s as survey data at a station.",
        (self.NAMES[best.kind]:gsub("^%l", string.upper)),
        require("Modules.Economy.Managers.PlayerWallet").format(worth)), PALE)
    return true
end

--- Put one in front of the view now (the debug menu).
---@param kind SkyKind
---@param age number|nil how long ago it began
function SkyEvents:force(kind, age)
    local now = clock()
    local rng = RNG.Create(math.floor(now * 60) + 17)
    local forward = CameraManager:getForward()
    local dir = turned(forward, beside(rng, forward), 0.16)
    local e = make(rng, kind, now - (age or 0), dir, cfg().worth[kind] and kind .. ":forced" .. #self.forced or nil)
    -- (a comet has come from somewhere: it is to be in view now)
    if kind == "comet" then e.dir = turned(dir, e.axis, -cfg().comet.crosses * (age or 0) / cfg().comet.lasts) end
    self.forced[#self.forced + 1] = e
    planned = nil
end

return SkyEvents
