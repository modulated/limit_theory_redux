--[[----------------------------------------------------------------------------
  test-flight-audio-and-voice-cues: headless regression tests for:
    1. All 14 AbilitySystem handlers emitting registered FeedbackCue events
       (plus camera impulse on kinetic abilities like afterburner, gravField,
       and interdictPulse).
    2. ShipVoice.play emitting paired non-verbal FeedbackCue SFX even when
       voiceVolume = 0 or the voice queue is busy, while honoring skipCue = true
       to avoid double-triggering direct FeedbackCue call sites.
    3. SpeedFeelSystem driving continuous procedural flight audio via
       effectsVolume * masterVolume (even with musicVolume = 0) and silencing
       when paused, unfocused, or muted.
    4. MusicDirector no longer routing boost into procedural music warp state.

  Usage:
      luajit tools/tests/test-flight-audio-and-voice-cues.lua

  Exit status 1 on any assertion failure.
------------------------------------------------------------------------------]]

---@type string
local repoRoot = (function()
    local thisFile = debug.getinfo(1, "S").source:gsub("^@", "")
    local dir = thisFile:match("^(.*)[/\\]tools[/\\]tests[/\\]test%-flight%-audio%-and%-voice%-cues%.lua$")
    return dir or "."
end)()

package.path = table.concat({
    repoRoot .. "/script/?.lua",
    repoRoot .. "/script/?/__init__.lua",
    package.path,
}, ";")

---@type HeadlessEnv
local HeadlessEnv = dofile(repoRoot .. "/tools/lib/headless_env.lua")
HeadlessEnv.setup({ repoRoot = repoRoot })

---@type string[]
local warnMessages = {}
HeadlessEnv.setGlobal("Log", {
    ---@param fmt string
    ---@param ... string|number|boolean|nil
    Warn = function(fmt, ...) warnMessages[#warnMessages + 1] = string.format(fmt, ...) end,
    ---@param fmt string
    ---@param ... string|number|boolean|nil
    Error = function(fmt, ...) io.stderr:write("ERROR " .. string.format(fmt, ...) .. "\n") end,
    Info = function() end,
    Debug = function() end,
})

HeadlessEnv.setGlobal("Enums", {
    Weapon = {
        MountSizeClass = { S = 1, M = 2, L = 3, C = 4 },
        LauncherFamily = { Missile = 1 },
        CombatRole = { Missile = 1 },
        Effect = { Beam = 1 },
        Projectile = { LaserBolt = 1, Flak = 2, RailSlug = 3, Plasma = 4 },
    },
    CameraMode = { FirstPerson = 1, Chase = 2, Orbit = 3 },
})

local simClock = 100.0
HeadlessEnv.setGlobal("Engine", {
    getTime = function() return simClock end,
})

HeadlessEnv.setGlobal("Config", {
    render = {},
    game = {
        cloak = { maxCharge = 30 },
        shipFlight = { maxSpeedGame = 0.2 },
        travelDrive = { maxSpeedByZone = { openSpace = 100 } },
    },
    audio = {
        general = { soundEnabled = true, masterVolume = 1, musicVolume = 0, effectsVolume = 1, voiceVolume = 0 },
    },
})
dofile(repoRoot .. "/script/Config/Render/SpeedFeelConfig.lua")

local CameraShake = require("Modules.Cameras.Managers.CameraShake")
---@type CameraShake
local mockShake = CameraShake()
HeadlessEnv.setPreload("Modules.Cameras.Managers.CameraManager", function()
    return {
        getShake = function() return mockShake end,
        getEye = function() return { x = 0, y = 0, z = 0 } end,
        getRight = function() return { x = 1, y = 0, z = 0 } end,
        getActiveCameraName = function() return "main" end,
        setFovOffset = function() end,
    }
end)

---@type { kind: string, vol: number }[]
local playedSfx = {}
local flightAudioCalls = {
    started = 0,
    stopped = 0,
    lastVol = nil,
    lastTimbre = nil,
    lastState = nil,
}
local musicState = nil
---@type { place: string|nil, vol: number }
local stationAudio = { place = nil, vol = 0 }

local mockAudio = {
    ---@param kind string
    ---@param vol number
    playSfx = function(_, kind, vol)
        playedSfx[#playedSfx + 1] = { kind = kind, vol = vol }
    end,
    ---@param vol number
    ---@return boolean
    startFlightAudio = function(_, vol)
        flightAudioCalls.started = flightAudioCalls.started + 1
        flightAudioCalls.lastVol = vol
        return true
    end,
    stopFlightAudio = function()
        flightAudioCalls.stopped = flightAudioCalls.stopped + 1
    end,
    ---@param vol number
    setFlightAudioVolume = function(_, vol)
        flightAudioCalls.lastVol = vol
    end,
    ---@param timbre number
    setFlightAudioTimbre = function(_, timbre)
        flightAudioCalls.lastTimbre = timbre
    end,
    ---@param flight number
    ---@param boost number
    ---@param charge number
    ---@param travel number
    ---@param well number
    ---@param docked boolean
    setFlightAudioState = function(_, flight, boost, charge, travel, well, docked)
        flightAudioCalls.lastState = {
            flight = flight,
            boost = boost,
            charge = charge,
            travel = travel,
            well = well,
            docked = docked,
        }
    end,
    ---@param place string
    ---@param vol number
    ---@return boolean
    playStationAudio = function(_, place, vol)
        stationAudio.place, stationAudio.vol = place, vol
        return true
    end,
    stopStationAudio = function() stationAudio.place = nil end,
    startProceduralMusic = function() return true end,
    stopProceduralMusic = function() end,
    setProceduralMusicVolume = function() end,
    ---@param intensity number
    ---@param warp number
    ---@param docked boolean
    ---@param hostility number
    ---@param seed integer
    setProceduralMusicState = function(_, intensity, warp, docked, hostility, seed)
        musicState = {
            intensity = intensity,
            warp = warp,
            docked = docked,
            hostility = hostility,
            seed = seed,
        }
    end,
}

---@class (exact) FlightAudioMockGame : Meridian
---@field __index? FlightAudioMockGame
local FlightAudioMockGameMT = {}
FlightAudioMockGameMT.__index = FlightAudioMockGameMT

---@class (exact) FlightAudioMockEntity : Entity
---@field __index? FlightAudioMockEntity
local FlightAudioMockEntityMT = {}
FlightAudioMockEntityMT.__index = FlightAudioMockEntityMT

---@class (exact) FlightAudioMockDock : StationDock
---@field __index? FlightAudioMockDock
local FlightAudioMockDockMT = {}
FlightAudioMockDockMT.__index = FlightAudioMockDockMT

local mockMeridian = setmetatable({
    docked = nil,
    windowFocused = true,
    playerDead = nil,
    audio = mockAudio,
}, FlightAudioMockGameMT)
HeadlessEnv.setGlobal("Meridian", mockMeridian)

local mockGameState = {
    paused = false,
    audio = {
        soundEnabled = true,
        masterVolume = 1.0,
        musicVolume = 0.0,
        effectsVolume = 1.0,
        voiceVolume = 0.0,
        manager = nil,
    },
    render = {
        speedShake = true,
        shakeIntensity = 1.0,
        speedIntensity = 1.0,
    },
}
HeadlessEnv.setGlobal("GameState", mockGameState)

-- Lightweight preloads for AbilitySystem dependencies
local mockComponents = {
    Defense = "Defense",
    ShipFlightControl = "ShipFlightControl",
    Loadout = "Loadout",
    TravelDrive = "TravelDrive",
}
local mockCoreComponents = { Health = "Health" }
local mockPhysicsComponents = { Transform = "Transform", RigidBody = "RigidBody" }

HeadlessEnv.setPreload("Modules.Constructs.Components", function() return mockComponents end)
HeadlessEnv.setPreload("Modules.Core.Components", function() return mockCoreComponents end)
HeadlessEnv.setPreload("Modules.Physics.Components", function() return mockPhysicsComponents end)
HeadlessEnv.setPreload("Shared.Helpers.AsteroidOre", function()
    return {
        describeEntity = function() return "Iron Ore" end,
        ofEntity = function() return { id = 1 } end,
    }
end)
HeadlessEnv.setPreload("Shared.Registries.Items", function()
    return {
        getByName = function() return nil end,
        isWaste = function() return false end,
    }
end)
local oreItem = { id = 1, name = "Iron Ore", displayName = "Iron Ore" }
local metalItem = { id = 2, name = "Iron", displayName = "Iron" }
---@class (exact) MockHold
---@field counts table<integer, number>
---@field count fun(self: MockHold, id: integer): number
---@field remove fun(self: MockHold, id: integer, n: number): number
---@field add fun(self: MockHold, id: integer, n: number)
local mockHold = {
    counts = { [1] = 20, [2] = 0 },
    ---@param self MockHold
    ---@param id integer
    ---@return number
    count = function(self, id) return self.counts[id] or 0 end,
    ---@param self MockHold
    ---@param id integer
    ---@param n number
    ---@return number
    remove = function(self, id, n)
        local take = math.min(self.counts[id] or 0, n)
        self.counts[id] = (self.counts[id] or 0) - take
        return take
    end,
    ---@param self MockHold
    ---@param id integer
    ---@param n number
    add = function(self, id, n)
        self.counts[id] = (self.counts[id] or 0) + n
    end,
}
HeadlessEnv.setPreload("Modules.Economy.Managers.PlayerCargo", function()
    return { get = function() return mockHold end }
end)
HeadlessEnv.setPreload("Shared.Registries.Productions", function()
    return {
        getAll = function()
            return {
                {
                    class = "Refinery",
                    inputs = { { item = oreItem, count = 2 } },
                    outputs = { { item = metalItem, count = 1 } },
                },
            }
        end,
    }
end)

local FeedbackCue = require("Shared.Audio.FeedbackCue")
local CameraImpulse = require("Modules.Cameras.Managers.CameraImpulse")
local AbilitySystem = require("Modules.Constructs.Systems.AbilitySystem")
local ShipVoice = require("Shared.Audio.ShipVoice")

local passed = 0
local failed = 0

---@param name string
---@param cond boolean
---@param detail? string
local function check(name, cond, detail)
    if cond then
        passed = passed + 1
    else
        failed = failed + 1
        io.stderr:write(string.format("FAIL: %s%s\n", name, detail and (" (" .. detail .. ")") or ""))
    end
end

---@param t? number
local function resetSinks(t)
    simClock = t or (simClock + 30.0)
    playedSfx = {}
    warnMessages = {}
    mockShake:reset()
    CameraImpulse.reset(true)
    FeedbackCue.reset()
    AbilitySystem:reset()
    ShipVoice.reset(true)
    mockMeridian.docked = nil
    mockGameState.paused = false
    mockGameState.audio.soundEnabled = true
    mockGameState.audio.masterVolume = 1.0
    mockGameState.audio.effectsVolume = 1.0
    mockGameState.audio.musicVolume = 0.0
    mockGameState.audio.voiceVolume = 0.0
    mockGameState.audio.manager = nil
    mockGameState.render.speedShake = true
    mockGameState.render.shakeIntensity = 1.0
end

--------------------------------------------------------------------------------
-- 1. All 14 AbilitySystem handlers emit registered FeedbackCue events
--------------------------------------------------------------------------------
---@class (exact) MockPos
---@field x number
---@field y number
---@field z number
---@field distance fun(self: MockPos, other: MockPos): number

---@param x number
---@param y number
---@param z number
---@return MockPos
local function makePos(x, y, z)
    return {
        x = x, y = y, z = z,
        ---@param self MockPos
        ---@param other MockPos
        ---@return number
        distance = function(self, other)
            local dx, dy, dz = self.x - other.x, self.y - other.y, self.z - other.z
            return math.sqrt(dx * dx + dy * dy + dz * dz)
        end,
    }
end

---@param pos MockPos
---@return FlightAudioMockEntity
local function makeMockShip(pos)
    local shield, maxShield = 40, 100
    local hull, maxHull = 50, 100
    ---@type table<string, nil>
    local flight = {}
    local defense = {
        getMaxShield = function() return maxShield end,
        getCurrentShield = function() return shield end,
        ---@param v number
        setCurrentShield = function(_, v) shield = v end,
    }
    local health = {
        getMaxHealth = function() return maxHull end,
        getCurrentHealth = function() return hull end,
        ---@param v number
        setCurrentHealth = function(_, v) hull = v end,
    }
    local transform = { getPos = function() return pos end }
    local loadout = {
        ---@param key string
        ---@return { displayName: string, ability: { key: string, cooldown: number, duration: number, magnitude: number } }
        findAbility = function(_, key)
            return {
                displayName = key,
                ability = { key = key, cooldown = 1, duration = 4, magnitude = 0.5 },
            }
        end,
    }
    local comps = {
        Defense = defense,
        Health = health,
        ShipFlightControl = flight,
        Transform = transform,
        Loadout = loadout,
    }
    return setmetatable({
        isValid = function() return true end,
        get = function(_, k) return comps[k] end,
    }, FlightAudioMockEntityMT)
end

local allAbilities = {
    "shieldBoost",
    "afterburner",
    "repairPulse",
    "surveyScan",
    "chaff",
    "gravTether",
    "fireControl",
    "weaponOverclock",
    "damageBarrier",
    "gravField",
    "repairDrone",
    "interdictPulse",
    "cloakField",
    "onboardRefine",
}
local kineticAbilities = {
    afterburner = true,
    gravField = true,
    interdictPulse = true,
}

-- Drones are ships of their own (test-drones.lua flies them). Here only the sound counts.
package.loaded["Modules.Constructs.Managers.Drones"] = { toggle = function() return "Drones away" end }

for _, abilityKey in ipairs(allAbilities) do
    resetSinks()
    mockHold.counts[1] = 20
    local playerShip = makeMockShip(makePos(0, 0, 0))
    local targetShip = makeMockShip(makePos(1.0, 0, 0))
    local game = setmetatable({
        target = targetShip,
        cloak = { charge = 10, active = false },
        setCloak = function(self, active) self.cloak.active = active end,
        npcs = { records = { { entity = targetShip } } },
        mineableRock = function() return { entity = {} } end,
        logMessage = function() end,
        notify = function() end,
    }, FlightAudioMockGameMT)

    local cueKey = AbilitySystem.CUES[abilityKey]
    check("AbilitySystem.CUES maps " .. abilityKey, cueKey ~= nil and FeedbackCue.EVENTS[cueKey] ~= nil)

    local fired, reason = AbilitySystem:trigger(playerShip, abilityKey, game)
    check("AbilitySystem:trigger fires " .. abilityKey, fired == true, tostring(reason))
    check("AbilitySystem:trigger emits audio for " .. abilityKey, #playedSfx == 1, "count=" .. #playedSfx)
    if kineticAbilities[abilityKey] then
        check("kinetic ability " .. abilityKey .. " adds camera impulse", mockShake.trauma > 0)
    end
end

--------------------------------------------------------------------------------
-- 2. ShipVoice.play emits paired FeedbackCue when voiceVolume = 0 or busy
--------------------------------------------------------------------------------
local criticalAlerts = {
    "hull_failure",
    "jump_aborted",
    "docking_denied",
    "nemesis_inbound",
    "contraband_detected",
    "radiation_critical",
}
for _, clipKey in ipairs(criticalAlerts) do
    resetSinks()
    mockGameState.audio.voiceVolume = 0.0
    local accepted = ShipVoice.play(clipKey)
    check(clipKey .. " returns false when voiceVolume=0", accepted == false)
    check(clipKey .. " still emits non-verbal SFX when voiceVolume=0", #playedSfx == 1, "count=" .. #playedSfx)
end

-- Every one of the 58 ShipVoice.CLIPS entries has a valid FeedbackCue and its clip
local clipCount = 0
for key, spec in pairs(ShipVoice.CLIPS) do
    clipCount = clipCount + 1
    check("ShipVoice.CLIPS." .. key .. " has registered cue", spec.cue ~= nil and FeedbackCue.EVENTS[spec.cue] ~= nil)
    local clip = io.open(repoRoot .. "/res/sound/system/audio/voice/" .. key .. ".ogg", "rb")
    check("ShipVoice.CLIPS." .. key .. " has its .ogg clip", clip ~= nil)
    if clip then clip:close() end
end
check("ShipVoice.CLIPS defines all 58 voice entries", clipCount == 58, "count=" .. clipCount)

-- skipCue = true prevents double-triggering at direct FeedbackCue call sites
resetSinks()
FeedbackCue.emit("shield_break")
ShipVoice.play("shield_depleted", { skipCue = true })
check("skipCue=true prevents double-triggering SFX", #playedSfx == 1, "count=" .. #playedSfx)

-- Busy voice queue still fires paired non-verbal SFX immediately
resetSinks()
mockGameState.audio.voiceVolume = 1.0
local activeInstance = {
    isPlaying = function() return true end,
    stop = function() end,
    setVolume = function() end,
}
HeadlessEnv.setGlobal("Sound", {
    Load = function() return {} end,
})
mockGameState.audio.manager = {
    play = function() return activeInstance end,
}
ShipVoice.play("enter_secure")
playedSfx = {}
simClock = simClock + 2.0
local queued = ShipVoice.play("docking_denied")
check("voice line queued while another clip plays", queued == true)
check("queued voice line still emits paired non-verbal SFX immediately", #playedSfx == 1, "count=" .. #playedSfx)

--------------------------------------------------------------------------------
-- 3. SpeedFeelSystem drives flight audio with musicVolume = 0 and respects guards
--------------------------------------------------------------------------------
HeadlessEnv.setGlobal("Event", { PreRender = "PreRender" })
HeadlessEnv.setGlobal("EventBus", { subscribe = function() return 1 end })
HeadlessEnv.setPreload("Core.ECS.Registry", function() return { destroyEntity = function() end } end)
HeadlessEnv.setPreload("Modules.Constructs.Systems.ShipFlightSystem", function()
    return { getSpeed = function() return 0.2 end }
end)
HeadlessEnv.setPreload("Modules.Rendering.Systems.RenderCoreSystem", function()
    return { motionFx = {} }
end)
HeadlessEnv.setPreload("Modules.Rendering.Entities.SpaceDustEntity", function()
    return function() return nil, nil end
end)
HeadlessEnv.setPreload("Input.ActionBindings.ShipActions", function()
    return { Boost = { get = function() return 1.0 end } }
end)

local SpeedFeelSystem = require("Modules.Rendering.Systems.SpeedFeelSystem")
resetSinks()
mockGameState.audio.musicVolume = 0.0
mockGameState.audio.effectsVolume = 0.75
mockGameState.audio.masterVolume = 0.80
local meridianGame = mockMeridian
SpeedFeelSystem:enable(meridianGame)
check("SpeedFeelSystem:enable starts flight audio", flightAudioCalls.started == 1)
check("flight audio uses effectsVolume*masterVolume with musicVolume=0",
    math.abs((flightAudioCalls.lastVol or 0) - 0.60) < 1e-6)

SpeedFeelSystem:updateFlightAudio(meridianGame, {
    flight = 0.8, boost = 0.5, charge = 0.0, travel = 0.0, well = 0.2,
}, 0.9, false)
check("flight audio receives max(boost, boosting) and flight signals",
    flightAudioCalls.lastState ~= nil
    and math.abs(flightAudioCalls.lastState.flight - 0.8) < 1e-6
    and math.abs(flightAudioCalls.lastState.boost - 0.9) < 1e-6
    and math.abs(flightAudioCalls.lastState.well - 0.2) < 1e-6
    and flightAudioCalls.lastState.docked == 0.0)

-- Hull-class timbre maps S < M < L < C on flight audio
---@type table<string, number|nil>
local classTimbres = {}
for _, hc in ipairs({ "S", "M", "L", "C" }) do
    mockMeridian.playerShip = setmetatable({
        isValid = function() return true end,
        get = function(_, k)
            if k == "Loadout" then return { hullClass = hc } end
            return nil
        end,
    }, FlightAudioMockEntityMT)
    SpeedFeelSystem:updateFlightAudio(meridianGame, {
        flight = 0.5, boost = 0.0, charge = 0.0, travel = 0.0, well = 0.0,
    }, 0.0, false)
    classTimbres[hc] = flightAudioCalls.lastTimbre
end
mockMeridian.playerShip = nil
check("hull-class timbre increases monotonically S < M < L < C",
    classTimbres.S ~= nil and classTimbres.M ~= nil and classTimbres.L ~= nil and classTimbres.C ~= nil
    and classTimbres.S < classTimbres.M
    and classTimbres.M < classTimbres.L
    and classTimbres.L < classTimbres.C,
    string.format("S=%s M=%s L=%s C=%s",
        tostring(classTimbres.S), tostring(classTimbres.M), tostring(classTimbres.L), tostring(classTimbres.C)))

-- Docked mode zeroes flight signals, and has the station's hum and its own sound
mockMeridian.docked = setmetatable({ label = "Station" }, FlightAudioMockDockMT)
SpeedFeelSystem:updateFlightAudio(meridianGame, {
    flight = 0.8, boost = 0.5, charge = 0.0, travel = 0.0, well = 0.2,
}, 0.9, false)
check("docked state sets the hum and zeroes flight signals",
    flightAudioCalls.lastState.docked > 0 and flightAudioCalls.lastState.flight == 0.0)
check("a station of no known kind sounds as an outpost", stationAudio.place == "outpost" and stationAudio.vol > 0)

---@param archetype string
---@param hideout boolean|nil
---@return string|nil place what is heard docked at such a station
local function heardAt(archetype, hideout)
    local entity = setmetatable({ stationArchetype = archetype }, FlightAudioMockEntityMT)
    ---@return boolean
    function entity:isValid() return true end
    mockMeridian.docked = setmetatable({ label = "Station", entity = entity, hideout = hideout }, FlightAudioMockDockMT)
    SpeedFeelSystem:updateFlightAudio(meridianGame, nil, 0, false)
    return stationAudio.place
end
check("a refinery sounds as one", heardAt("refinery") == "refinery")
check("a shipyard sounds as one", heardAt("shipyard") == "shipyard")
check("a hideout sounds as one, whatever it was built as", heardAt("outpost", true) == "hideout")
SpeedFeelSystem:updateFlightAudio(meridianGame, nil, 0, true)
check("paused silences the station", stationAudio.vol == 0)

-- Paused, unfocused, and muted silence flight audio
mockMeridian.docked = nil
SpeedFeelSystem:updateFlightAudio(meridianGame, { flight = 0.5, boost = 0, charge = 0, travel = 0, well = 0 }, 0, true)
check("paused silences flight audio", flightAudioCalls.lastVol == 0)
check("undocked, the station is not heard", stationAudio.place == nil)

mockMeridian.windowFocused = false
SpeedFeelSystem:updateFlightAudio(meridianGame, { flight = 0.5, boost = 0, charge = 0, travel = 0, well = 0 }, 0, false)
check("unfocused window silences flight audio", flightAudioCalls.lastVol == 0)

mockMeridian.windowFocused = true
mockGameState.audio.soundEnabled = false
SpeedFeelSystem:updateFlightAudio(meridianGame, { flight = 0.5, boost = 0, charge = 0, travel = 0, well = 0 }, 0, false)
check("soundEnabled=false silences flight audio", flightAudioCalls.lastVol == 0)

SpeedFeelSystem:disable()
check("SpeedFeelSystem:disable stops flight audio", flightAudioCalls.stopped == 1)

--------------------------------------------------------------------------------
-- 4. MusicDirector does not route boost into procedural music warp state
--------------------------------------------------------------------------------
HeadlessEnv.setPreload("Shared.Audio.MusicPlayer", function()
    return {
        clearQueue = function() end,
        getEffectiveVolume = function() return 0.5 end,
    }
end)
local MusicDirector = require("Shared.Audio.MusicDirector")
resetSinks()
local boostShip = {
    isValid = function() return true end,
    ---@param k string
    ---@return { getState: fun(): string, getChargeProgress: fun(): number }|nil
    get = function(_, k)
        if k == "TravelDrive" then
            return { getState = function() return "idle" end, getChargeProgress = function() return 0 end }
        end
        return nil
    end,
}
local mockMusicGame = setmetatable({
    audio = mockAudio,
    playerShip = boostShip,
    windowFocused = true,
    seed = 42,
}, FlightAudioMockGameMT)
MusicDirector:start(mockMusicGame)
MusicDirector:update(mockMusicGame, 0.016)
check("MusicDirector keeps warp=0 while boosting in sublight",
    musicState ~= nil and musicState.warp == 0.0,
    "warp=" .. tostring(musicState and musicState.warp))

--------------------------------------------------------------------------------
-- 5. Newly wired ShipVoice clips (bounty_on_vessel, scanner_activity, garrison_broken)
--------------------------------------------------------------------------------
for _, clipKey in ipairs({ "bounty_on_vessel", "scanner_activity", "garrison_broken" }) do
    resetSinks()
    local spec = ShipVoice.CLIPS[clipKey]
    check("ShipVoice.CLIPS defines " .. clipKey, spec ~= nil and spec.cue ~= nil)
    ShipVoice.play(clipKey)
    check("ShipVoice.play('" .. clipKey .. "') emits paired FeedbackCue", #playedSfx == 1, "count=" .. #playedSfx)
end

--------------------------------------------------------------------------------
-- Summary
--------------------------------------------------------------------------------
if failed > 0 then
    io.stderr:write(string.format("test-flight-audio-and-voice-cues: %d FAILED, %d passed.\n", failed, passed))
    os.exit(1)
end
print(string.format("test-flight-audio-and-voice-cues: ALL %d CHECKS PASSED.", passed))
