--- Ships that hunt the player have to find them first (Config.game.hunts).
---
--- A hunt starts out of sight: the hunters sweep the system with their
--- scanners, and each sweep that picks up the player's ship closes in on it.
--- Once they have a fix they warp in. How quickly depends on how loud the
--- ship is (`Hunts.loudness`): its size, its fittings' signature, and what it
--- is doing. Warp, guns and its own scans give it away; holding still helps;
--- a cloak, a false name, a berth or the depth of a gravity well makes them
--- lose what they had. A ship they lose for long enough, or that leaves the
--- system, is not found this time.
---
--- The player hears each sweep that touches them, and the HUD says how close
--- the hunters are to a fix and which way they are.
local ConstructComponents = require("Modules.Constructs.Components")
local Deception = require("Modules.Constructs.Systems.Deception")
local PhysicsComponents = require("Modules.Physics.Components")
local Sfx = require("Shared.Audio.Sfx")
local ShipVoice = require("Shared.Audio.ShipVoice")

---@class (exact) Hunt
---@field kind string whose hunt it is: one of a kind at a time
---@field who string "Security hunters"
---@field fix number 0..1, how close they are to finding the ship
---@field sweepIn number seconds to the next sweep
---@field coldFor number seconds since a sweep last picked the ship up
---@field heard boolean the player has been told of it
---@field from NpcPoint the way they are, a unit vector
---@field systemId integer|nil
---@field found fun(from: NpcPoint) they have it: called once, with the way they come from

---@class (exact) Hunts
---@field active Hunt[]
---@field stillFor number seconds the ship has held still and quiet
---@field reset fun()
---@field running fun(kind: string): Hunt|nil
---@field start fun(game: Meridian, kind: string, who: string, rng: RNG, found: fun(from: NpcPoint)): Hunt|nil
---@field loudness fun(game: Meridian): number
---@field gain fun(loudness: number, still: boolean, hidden: boolean): number
---@field sweep fun(game: Meridian, hunt: Hunt, seconds: number)
---@field update fun(game: Meridian, dt: number)
---@field bearing fun(game: Meridian, from: NpcPoint): string
---@field statusLine fun(game: Meridian): string|nil
local Hunts = { active = {}, stillFor = 0 }

local WARN = { 1.0, 0.75, 0.35 }

function Hunts.reset()
    Hunts.active = {}
    Hunts.stillFor = 0
end

---@param kind string
---@return Hunt|nil
function Hunts.running(kind)
    for _, hunt in ipairs(Hunts.active) do
        if hunt.kind == kind then return hunt end
    end
    return nil
end

--- Set hunters looking for the player's ship. `found` is called once they
--- have it. nil when that kind of hunt is already on.
---@param game Meridian
---@param kind string
---@param who string
---@param rng RNG
---@param found fun(from: NpcPoint)
---@return Hunt|nil
function Hunts.start(game, kind, who, rng, found)
    if Hunts.running(kind) then return nil end
    local dir = rng:getDir3()
    ---@type Hunt
    local hunt = {
        kind = kind, who = who, fix = 0, sweepIn = Config.game.hunts.firstSweep, coldFor = 0, heard = false,
        from = { x = dir.x, y = dir.y * 0.3, z = dir.z }, systemId = game.currentSystemId, found = found,
    }
    Hunts.active[#Hunts.active + 1] = hunt
    Log.Info("Hunt: %s are looking for the player", who)
    return hunt
end

---@param game Meridian
---@return boolean
local function isStill(game)
    local ship = game.playerShip
    return ship ~= nil and require("Modules.Constructs.Systems.ShipFlightSystem"):getSpeed(ship)
        < Config.game.hunts.stillSpeed * Config.game.shipFlight.maxSpeedGame
end

--- How easily the player's ship is picked up by a scan: 1 for a medium hull
--- under way with nothing special fitted. Its size, its fittings, a Censer,
--- the gravity well it is in, and what it is doing.
---@param game Meridian
---@return number
function Hunts.loudness(game)
    local cfg = Config.game.hunts
    local ship = game.playerShip
    if not ship or not ship:isValid() then return 1 end
    local acts = cfg.activity
    local loud = (cfg.size[game:playerHullClass()] or 1) * game:fitStat("signature", 1) * Deception.signature(game)
    loud = loud * (1 - Config.game.gravityWells.masking * require("Modules.Physics.Systems.GravityWellSystem").depth)
    if game.cloak and game.cloak.active then return loud * acts.cloaked end
    local drive = ship:get(ConstructComponents.TravelDrive)
    local state = drive and drive:getState() or "idle"
    if state == "active" or state == "charging" then return loud * acts.warp end
    if game.playerBattery and game.playerBattery:isFiring() then return loud * acts.firing end
    if require("Modules.Sensors.SignalTracker").scanning then return loud * acts.scanning end
    if isStill(game) then return loud * acts.still end
    return loud
end

--- How much closer to a fix a second of sweeping brings the hunters (less
--- than 0: they lose what they had).
---@param loudness number
---@param still boolean holding still and quiet for a while
---@param hidden boolean cloaked, under a false name or docked
---@return number
function Hunts.gain(loudness, still, hidden)
    local cfg = Config.game.hunts
    if hidden then return -cfg.hiddenLoss / cfg.findTime end
    return (loudness - (still and cfg.stillLoss or 0)) / cfg.findTime
end

--- One sweep of the hunters' scanners, after `seconds` since the last.
---@param game Meridian
---@param hunt Hunt
---@param seconds number
function Hunts.sweep(game, hunt, seconds)
    local cfg = Config.game.hunts
    local gain = Hunts.gain(Hunts.loudness(game), Hunts.stillFor >= cfg.stillTime, game:unseen()) * seconds
    local before = hunt.fix
    hunt.fix = math.max(0, math.min(1, hunt.fix + gain))
    if gain <= 0 then
        hunt.coldFor = hunt.coldFor + seconds
        return
    end
    hunt.coldFor = 0
    Sfx.play("sonar_ping", 0.45, 0.4, 0.7) -- (their sweep, lower than the ship's own)
    if not hunt.heard then
        hunt.heard = true
        game:alert("SCANNED", string.format("%s have picked you up on a sweep. Go quiet or leave before they get a fix.",
            hunt.who), WARN)
        ShipVoice.play("scan_detected")
    elseif before < 0.5 and hunt.fix >= 0.5 then
        game:notify(string.format("%s are closing in: they have half a fix on you.", hunt.who), WARN)
        ShipVoice.play("scanner_activity")
    end
end

--- Each simulation step.
---@param game Meridian
---@param dt number
function Hunts.update(game, dt)
    if #Hunts.active == 0 then return end
    local cfg = Config.game.hunts
    if game.playerDead or not game:isTravelGame() then
        Hunts.reset()
        return
    end
    local quiet = isStill(game) and not (game.playerBattery and game.playerBattery:isFiring())
    Hunts.stillFor = quiet and Hunts.stillFor + dt or 0
    for i = #Hunts.active, 1, -1 do
        local hunt = Hunts.active[i]
        hunt.sweepIn = hunt.sweepIn - dt
        if hunt.systemId ~= game.currentSystemId then
            -- Gone to another system: they don't know which
            table.remove(Hunts.active, i)
        elseif hunt.sweepIn <= 0 then
            hunt.sweepIn = cfg.sweepEvery
            Hunts.sweep(game, hunt, cfg.sweepEvery)
            if hunt.fix >= 1 then
                table.remove(Hunts.active, i)
                hunt.found(hunt.from)
            elseif hunt.fix <= 0 and hunt.coldFor >= cfg.giveUp then
                table.remove(Hunts.active, i)
                if hunt.heard then
                    game:notify(string.format("%s have lost your trail.", hunt.who), { 0.6, 0.9, 1.0 })
                end
            end
        end
    end
end

--- Which way something is from the pilot's seat: "2 o'clock high".
---@param game Meridian
---@param from NpcPoint a unit vector, in the world
---@return string
function Hunts.bearing(game, from)
    local cmp = game.playerShip and game.playerShip:get(PhysicsComponents.RigidBody)
    local rb = cmp and cmp:getRigidBody()
    if not rb then return "" end
    local rot = rb:getRot()
    local f, r, u = rot:getForward(), rot:getRight(), rot:getUp()
    local ahead = from.x * f.x + from.y * f.y + from.z * f.z
    local right = from.x * r.x + from.y * r.y + from.z * r.z
    local above = from.x * u.x + from.y * u.y + from.z * u.z
    local hour = math.floor(math.atan2(right, ahead) / (math.pi / 6) + 0.5) % 12
    return string.format("%d o'clock%s", hour == 0 and 12 or hour,
        above > 0.35 and " high" or above < -0.35 and " low" or "")
end

--- What the HUD says of the hunt nearest a fix; nil while none has been heard.
---@param game Meridian
---@return string|nil
function Hunts.statusLine(game)
    ---@type Hunt|nil
    local nearest
    for _, hunt in ipairs(Hunts.active) do
        if hunt.heard and (not nearest or hunt.fix > nearest.fix) then nearest = hunt end
    end
    if not nearest then return nil end
    local how = "closing in"
    if nearest.coldFor > 0 then how = "losing you" end
    return string.format("%s scanning  ·  fix %d%%, %s  ·  %s", nearest.who, math.floor(nearest.fix * 100 + 0.5), how,
        Hunts.bearing(game, nearest.from))
end

return Hunts
