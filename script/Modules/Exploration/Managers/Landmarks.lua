local GravityWellSystem = require("Modules.Physics.Systems.GravityWellSystem")
local LandmarkData = require("Shared.Data.LandmarkData")
local LoreData = require("Shared.Data.LoreData")
local PhysicalEntity = require("Modules.PhysicalEntity")
local PhysicsComponents = require("Modules.Physics.Components")
local Registry = require("Core.ECS.Registry")
local SignalTracker = require("Modules.Sensors.SignalTracker")
local StarHazard = require("Modules.Exploration.Managers.StarHazard")
local StrayHelm = require("Modules.Exploration.StrayHelm")

--- The places a galaxy hides (res/data/landmarks.toml). Every galaxy holds
--- all of them, dealt out over its systems from its seed. Each lies near a
--- gate, a planet or a belt's field: close enough for the weakest hull's
--- sensors to hear it from there, and clear of the star and every planet and
--- moon, so all of them can be found.
---
--- Nothing points to one: until the player flies close it is a faint signal
--- with no name. Found, it is on the map and in the overview by its name, is
--- a star on the Meridian Log's chart (UI/MeridianChart), and changes one lore word's card for good.
--- What stands there is built as the player nears it (LandmarkScenes).
---@class (exact) Landmarks
---@field here Landmark[] the current system's
---@field found LandmarkFind[] in the order they were found
---@field foundIds table<string, LandmarkFind>
---@field hearing number seconds left of The Listening Ring's hearing
---@field HEARS number how long it lasts
---@field EARS number how many times as far the ship hears meanwhile
---@field keepClear fun(game: Meridian): LandmarkSolid[], fun(p: LandmarkPoint): boolean
---@field reset fun(self: Landmarks)
---@field findRange fun(def: LandmarkDef): number
---@field trackKey fun(place: Landmark): string
---@field deal fun(seed: GameSeed, systems: integer): table<string, integer>
---@field systems fun(game: Meridian): table<string, integer>
---@field spot fun(rng: RNG, anchors: LandmarkPoint[], solids: LandmarkSolid[], clear: (fun(p: LandmarkPoint): boolean)|nil): LandmarkPoint, boolean
local Landmarks = { here = {}, found = {}, foundIds = {}, hearing = 0, HEARS = 10, EARS = 1000 }

---@class (exact) LandmarkPoint
---@field x number
---@field y number
---@field z number

---@class (exact) LandmarkSolid
---@field pos LandmarkPoint
---@field clear number nothing is put within this of it

--- One of the current system's places.
---@class (exact) Landmark
---@field def LandmarkDef
---@field seed integer
---@field position LandmarkPoint
---@field entity Entity what the map, the overview and the autopilot go by
---@field scene LandmarkScene|nil what stands there, while the player is near
---@field label WorldLabel|nil its name in the view, once found
---@field quiet boolean|nil it has stopped sending (The Empty Chair)

--- One the player has found.
---@class (exact) LandmarkFind
---@field id string
---@field system integer
---@field at number game time

---@class (exact) MeridianLogSave
---@field found LandmarkFind[]

---@class (exact) LandmarkMapEntry
---@field entity Entity
---@field position LandmarkPoint
---@field landmark Landmark
---@field label string
---@field color number[]
---@field signature boolean|nil
---@field loudness number|nil
---@field offset NpcPoint|nil
---@field uncertainty number|nil
---@field trackKey string|nil

-- How it is drawn on the map and in lists, once found: gatefire's white
local COLOR = { 0.96, 0.93, 0.84 }
local SIGNAL_COLOR = { 0.72, 0.74, 0.78 }
local SIGNAL_LABEL = "Faint signal"

-- Flying within this many radii of its middle, and a little more, finds it.
-- (The autopilot stops at 1.5 radii, or 5 km: Config.game.autoPilot.)
local FIND_RADII, FIND_MARGIN = 2.2, 0.7

-- A thrown ship comes out this far from a belt's rocks, game units
local ROCKS = 60000

-- Places of one system keep this far apart, game units
local APART = 250000

---@param a LandmarkPoint|Position|{x: number, y: number, z: number}
---@param b LandmarkPoint|Position|{x: number, y: number, z: number}
---@return number
local function distance(a, b)
    local dx, dy, dz = a.x - b.x, a.y - b.y, a.z - b.z
    return math.sqrt(dx * dx + dy * dy + dz * dz)
end

---@generic T
---@param list T[]
---@param rng RNG
local function shuffle(list, rng)
    for i = #list, 2, -1 do
        local j = rng:getInt(1, i)
        list[i], list[j] = list[j], list[i]
    end
end

--- Which system each place is in: all of them, in different systems each
--- galaxy, as evenly as they go.
---@param seed GameSeed the galaxy's
---@param systems integer how many it has
---@return table<string, integer> systemOf place id -> system id
function Landmarks.deal(seed, systems)
    local rng = RNG.Create(seed + 5210077)
    ---@type integer[]
    local order = {}
    for i = 1, systems do order[i] = i end
    shuffle(order, rng)
    ---@type string[]
    local ids = {}
    for i, def in ipairs(LandmarkData.places()) do ids[i] = def.id end
    shuffle(ids, rng)
    ---@type table<string, integer>
    local systemOf = {}
    for i, id in ipairs(ids) do systemOf[id] = order[(i - 1) % systems + 1] end
    return systemOf
end

--- Somewhere to put a place: near one of `anchors`, within hearing of it,
--- and clear of everything in `solids`.
---@param rng RNG
---@param anchors LandmarkPoint[]
---@param solids LandmarkSolid[]
---@param clear (fun(p: LandmarkPoint): boolean)|nil whether a spot is safe besides
---@return LandmarkPoint pos, boolean ok false: nowhere tried was clear (this was the clearest)
function Landmarks.spot(rng, anchors, solids, clear)
    local set = LandmarkData.settings()
    ---@type LandmarkPoint|nil
    local best = nil
    local bestRoom = -math.huge
    for _ = 1, 200 do
        local a = anchors[rng:getInt(1, #anchors)]
        local r = set.detectRange * (set.near + rng:getUniform() * (set.far - set.near))
        local angle, rise = rng:getUniform() * 2 * math.pi, (rng:getUniform() * 2 - 1) * 0.25
        local flat = math.sqrt(1 - rise * rise)
        ---@type LandmarkPoint
        local pos = { x = a.x + math.cos(angle) * flat * r, y = a.y + rise * r, z = a.z + math.sin(angle) * flat * r }
        if not clear or clear(pos) then
            ---@type number
            local room = math.huge
            for _, s in ipairs(solids) do
                local gap = distance(pos, s.pos) - s.clear
                if gap < room then room = gap end
            end
            if room >= 0 then return pos, true end
            if room > bestRoom then best, bestRoom = pos, room end
        end
    end
    local a = anchors[1]
    return best or { x = a.x, y = a.y + set.detectRange * set.near, z = a.z }, false
end

--- What the current system's places may lie by, and what they keep clear of.
---@param game Meridian
---@return LandmarkPoint[] anchors, LandmarkPoint[] fields, LandmarkSolid[] solids
local function surroundings(game)
    ---@type LandmarkPoint[]
    local anchors = {}
    ---@type LandmarkSolid[]
    local solids = {}
    for _, gate in ipairs(game.jumpGates or {}) do
        local p = gate.position
        anchors[#anchors + 1] = { x = p.x, y = p.y, z = p.z }
        solids[#solids + 1] = { pos = anchors[#anchors], clear = 10000 }
    end
    for _, planet in ipairs(game.planets or {}) do
        local t = planet:isValid() and planet:get(PhysicsComponents.Transform)
        if t then
            local p = t:getPos()
            anchors[#anchors + 1] = { x = p.x, y = p.y, z = p.z }
        end
    end
    -- (planets and moons alike have a well)
    for _, zone in ipairs(GravityWellSystem.zones) do
        local t = zone.parentEntity:isValid() and zone.parentEntity:get(PhysicsComponents.Transform)
        if t then
            local p = t:getPos()
            solids[#solids + 1] = { pos = { x = p.x, y = p.y, z = p.z }, clear = 4 * t:getScale() + 10000 }
        end
    end
    ---@type LandmarkPoint[]
    local fields = {}
    for _, place in ipairs(require("Modules.Exploration.Managers.AsteroidFields").places) do
        local p = place.position
        fields[#fields + 1] = { x = p.x, y = p.y, z = p.z }
    end
    return anchors, fields, solids
end

--- What a thrown ship is kept clear of (StrayHelm), and whether it may come
--- out somewhere: not in the star's heat, and not among rocks.
---@param game Meridian
---@return LandmarkSolid[] solids, fun(p: LandmarkPoint): boolean safe
function Landmarks.keepClear(game)
    local _, fields, solids = surroundings(game)
    local star = game.starEntity
    local t = star and star:isValid() and star:get(PhysicsComponents.Transform)
    if t then
        local p = t:getPos()
        solids[#solids + 1] = { pos = { x = p.x, y = p.y, z = p.z }, clear = t:getScale() * Config.game.starHazard.outer * 1.3 }
    end
    return solids, function(p)
        for _, field in ipairs(fields) do
            if distance(p, field) < ROCKS then return false end
        end
        return distance(StarHazard.keepOut(game, p), p) < 1
    end
end

---@param game Meridian
---@return GameSeed
local function galaxySeed(game)
    return game.seed or 1
end

--- Which system of the game's galaxy each place is in (see `deal`).
---@param game Meridian
---@return table<string, integer> systemOf place id -> system id
function Landmarks.systems(game)
    return game.galaxy and Landmarks.deal(galaxySeed(game), #game.galaxy.systems) or {}
end

--- The point the map, the overview and the autopilot go by.
---@param def LandmarkDef
---@param seed integer
---@param pos LandmarkPoint
---@return Entity
local function anchorAt(def, seed, pos)
    local at = Position(pos.x, pos.y, pos.z)
    local entity = PhysicalEntity("LandmarkAnchor", seed, PhysicsComponents.RigidBody())
    local rb = RigidBody.CreateSphere()
    rb:setKinematic(true)
    rb:setCollidable(false)
    rb:setPos(at)
    rb:setScale(def.radius)
    assert(entity:get(PhysicsComponents.RigidBody)):setRigidBody(rb)
    local t = assert(entity:get(PhysicsComponents.Transform))
    t:setPos(at)
    t:setScale(def.radius)
    return entity
end

--- Put out the places the galaxy keeps in the system just entered. (After
--- its gates, its planets and its belts' fields are there.)
---@param game Meridian
function Landmarks:enterSystem(game)
    self:clear()
    if not game:isTravelGame() or not game.galaxy then return end
    local systemOf = Landmarks.systems(game)
    ---@type LandmarkPoint[]|nil, LandmarkPoint[], LandmarkSolid[]
    local anchors, fields, solids = nil, {}, {}
    for i, def in ipairs(LandmarkData.places()) do
        if systemOf[def.id] == game.currentSystemId then
            if not anchors then anchors, fields, solids = surroundings(game) end
            if #anchors == 0 then anchors = { { x = 0, y = 0, z = 0 } } end
            local system = game.galaxy.systems[game.currentSystemId]
            local rng = RNG.Create((system and system.seed or galaxySeed(game)) + 31337 * i)
            local pos, ok = Landmarks.spot(rng, def.belt and #fields > 0 and fields or anchors, solids,
                function(p) return distance(StarHazard.keepOut(game, p), p) < 1 end)
            if not ok then Log.Warn("Landmarks: no clear spot for %s in system %d", def.id, game.currentSystemId) end
            local seed = rng:getInt(1, 2 ^ 30)
            self.here[#self.here + 1] = { def = def, seed = seed, position = pos, entity = anchorAt(def, seed, pos) }
            solids[#solids + 1] = { pos = pos, clear = APART }
            if self.foundIds[def.id] then self:mark(game, self.here[#self.here]) end
        end
    end
end

--- Its name in the view, from now on.
---@param game Meridian
---@param place Landmark
function Landmarks:mark(game, place)
    if place.label then return end
    ---@type WorldLabel
    local label = { entity = place.entity, label = place.def.name, category = "landmark", color = COLOR }
    place.label = label
    if game.labeledEntities then table.insert(game.labeledEntities, label) end
end

--- Whether one has been found.
---@param id string
---@return boolean
function Landmarks:isFound(id)
    return self.foundIds[id] ~= nil
end

--- The player has flown up to one.
---@param game Meridian
---@param place Landmark
function Landmarks:find(game, place)
    local def = place.def
    if self.foundIds[def.id] then return end
    ---@type LandmarkFind
    local find = { id = def.id, system = game.currentSystemId or 1, at = game.simTime or 0 }
    self.found[#self.found + 1] = find
    self.foundIds[def.id] = find
    if def.word and def.text then LoreData.learn(def.word, def.text) end
    self:mark(game, place)
    require("Shared.Audio.FeedbackCue").emit("discovery_landmark")
    game:notify(string.format("%s. Charted in your Meridian Log.", def.name), COLOR)
    require("Modules.Navigation.Systems.SystemOverview"):invalidate()
end

--- How far off its middle the player finds one.
---@param def LandmarkDef
---@return number
function Landmarks.findRange(def)
    return def.radius * FIND_RADII + FIND_MARGIN
end

--- Each frame in flight.
---@param game Meridian
---@param dt number
function Landmarks:update(game, dt)
    if self.hearing > 0 then self.hearing = math.max(0, self.hearing - dt) end
    StrayHelm.update(game, dt)
    if #self.here == 0 or game.docked then return end
    local ship = game:shipPosition()
    if not ship then return end
    local set = LandmarkData.settings()
    for _, place in ipairs(self.here) do
        local d = distance(ship, place.position)
        if not place.scene and d < set.streamRange then
            place.scene = require("Modules.Exploration.LandmarkScenes").new(place, game)
        elseif place.scene and d > set.streamRange * 1.4 then
            place.scene:clear()
            place.scene = nil
        end
        if place.scene then place.scene:update(game, dt, d) end
        if not self.foundIds[place.def.id] then
            -- Near enough, the sensors have its very place, and the autopilot can go there
            if d < set.identifyRange * game:fitStat("scanRange", 1) then
                local track = SignalTracker:get(Landmarks.trackKey(place))
                if track and not track.identified then SignalTracker:identify(game, track) end
            end
            if d < Landmarks.findRange(place.def) and not game.playerDead then self:find(game, place) end
        end
    end
end

--- A sensor pulse the player sent: whatever stands beside the ship answers.
---@param game Meridian
function Landmarks:pulsed(game)
    local ship = game:shipPosition()
    if not ship then return end
    for _, place in ipairs(self.here) do
        local pulse = place.scene and place.scene.pulse
        if pulse and distance(ship, place.position) < Landmarks.findRange(place.def) then pulse() end
    end
end

---@param place Landmark
---@return string
function Landmarks.trackKey(place)
    return "landmark:" .. place.def.id
end

--- What the sensors make of them, for the map, the overview and the view: a
--- found one by name, the rest a faint signal with no name, from fairly near.
---@param game Meridian
---@return LandmarkMapEntry[]
function Landmarks:mapEntries(game)
    ---@type LandmarkMapEntry[]
    local out = {}
    local here = #self.here > 0 and game:shipPosition()
    if not here then return out end
    local set, sensors = LandmarkData.settings(), Config.game.sensors
    local scan = game:fitStat("scanRange", 1)
    local reach = scan * game:fitStat("signatureRange", 1)
    -- (a Deep Astrolabe hears them from further off)
    local far = game:fitStat("placeRange", 1)
    local accuracy = math.max(0.1, game:fitStat("signatureAccuracy", 1))
    for _, place in ipairs(self.here) do
        local d = distance(here, place.position)
        if self.foundIds[place.def.id] then
            out[#out + 1] = { entity = place.entity, position = place.position, landmark = place,
                label = place.def.name, color = COLOR }
        elseif d <= set.detectRange * reach * far and not place.quiet then
            local key = Landmarks.trackKey(place)
            local offset, track = SignalTracker:observe({
                key = key, kind = "landmark", entity = place.entity, pos = place.position,
                here = here, noise = math.min(d * sensors.noiseShare, sensors.maxNoise) / accuracy,
                identifyAt = set.identifyRange * scan, seed = place.seed, label = SIGNAL_LABEL, loudness = 0.3,
                now = game.simTime or 0,
            })
            -- (its exact place known, the marker sits on it)
            local fixed = track.identified
            out[#out + 1] = { entity = place.entity, position = place.position, landmark = place, signature = true,
                label = SIGNAL_LABEL, color = SIGNAL_COLOR, loudness = 0.3,
                offset = fixed and { x = 0, y = 0, z = 0 } or offset,
                uncertainty = fixed and 0 or track.shownSigma or track.sigma, trackKey = key }
        end
    end
    return out
end

--- The found ones, for the overview.
---@param shipPos Position
---@return OverviewEntry[]
function Landmarks:overviewEntries(shipPos)
    ---@type OverviewEntry[]
    local out = {}
    for _, place in ipairs(self.here) do
        if self.foundIds[place.def.id] and place.entity:isValid() then
            local r = place.def.radius
            out[#out + 1] = { entity = place.entity, name = place.def.name, kind = "Landmark",
                category = "celestial", distance = math.max(0, distance(shipPos, place.position) - r), radius = r,
                color = COLOR, landmark = place }
        end
    end
    return out
end

--- Leave the system: what stands in it goes with it. (Their labels go with
--- the scene's.)
function Landmarks:clear()
    self.hearing = 0
    StrayHelm.active = nil
    for _, place in ipairs(self.here) do
        if place.scene then place.scene:clear() end
        if place.label then place.label.hidden = true end
        if place.entity:isValid() then
            Registry:destroyEntity(place.entity, Enums.Registry.EntityDestroyMode.DestroyChildren)
        end
    end
    self.here = {}
end

--- A new game: a blank log, and every lore card as a new pilot knows it.
function Landmarks:reset()
    self:clear()
    self.found, self.foundIds = {}, {}
    LoreData.forget()
end

---@return MeridianLogSave
function Landmarks:save()
    ---@type LandmarkFind[]
    local found = {}
    for i, f in ipairs(self.found) do found[i] = { id = f.id, system = f.system, at = f.at } end
    return { found = found }
end

---@param data MeridianLogSave
function Landmarks:restore(data)
    self.found, self.foundIds = {}, {}
    LoreData.forget()
    for _, f in ipairs(data.found) do
        local def = LandmarkData.byId(f.id)
        if def and not self.foundIds[f.id] then
            ---@type LandmarkFind
            local find = { id = f.id, system = f.system, at = f.at }
            self.found[#self.found + 1] = find
            self.foundIds[f.id] = find
            if def.word and def.text then LoreData.learn(def.word, def.text) end
        end
    end
end

return Landmarks
