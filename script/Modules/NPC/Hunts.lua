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
--- A war fleet (`scouts`) looks through a scout ship instead, which is out
--- there to be seen, chased and shot down: the closer it is, the better it
--- sees. With no scout they are blind until the next one comes, and with
--- enough of them lost the fleet doesn't come at all.
---
--- The player hears each sweep that touches them, and the HUD says how close
--- the hunters are to a fix and which way they are.
local ConstructComponents = require("Modules.Constructs.Components")
local Deception = require("Modules.Constructs.Systems.Deception")
local NpcLifecycle = require("Modules.NPC.NpcLifecycle")
local PhysicsComponents = require("Modules.Physics.Components")
local Sfx = require("Shared.Audio.Sfx")
local ShipVoice = require("Shared.Audio.ShipVoice")

--- The scouts a war fleet looks through.
---@class (exact) HuntScouts
---@field send fun(): NpcRecord|nil send one out
---@field gone fun() too many are lost: the fleet isn't coming
---@field loud number how much louder the player's side is than the ship alone
---@field record NpcRecord|nil the one out there
---@field lost integer
---@field nextIn number seconds until the next is sent, while there is none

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
---@field scouts HuntScouts|nil the ships they look through

---@class (exact) Hunts
---@field active Hunt[]
---@field stillFor number seconds the ship has held still and quiet
---@field reset fun()
---@field running fun(kind: string): Hunt|nil
---@field start fun(game: Meridian, kind: string, who: string, rng: RNG, found: fun(from: NpcPoint)): Hunt|nil
---@field startWar fun(game: Meridian, who: string, rng: RNG, loud: number, send: (fun(): NpcRecord|nil), found: fun(from: NpcPoint), gone: fun()): Hunt|nil
---@field job fun(npc: NpcRecord, ctx: NpcSystem): NpcAction|nil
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

--- Set a war fleet's scouts looking for the player's ship. `send` puts one
--- in space, `found` brings the fleet in, and `gone` is called instead when
--- the player has shot down too many of them.
---@param game Meridian
---@param who string "Concord war scouts"
---@param rng RNG
---@param loud number
---@param send fun(): NpcRecord|nil
---@param found fun(from: NpcPoint)
---@param gone fun()
---@return Hunt|nil
function Hunts.startWar(game, who, rng, loud, send, found, gone)
    local hunt = Hunts.start(game, "war", who, rng, found)
    if hunt then hunt.scouts = { send = send, gone = gone, loud = loud, lost = 0, nextIn = 0 } end
    return hunt
end

--- The way from the player's ship to a scout, and how far.
---@param game Meridian
---@param scout NpcRecord
---@return NpcPoint|nil dir, number distance
local function toScout(game, scout)
    local here = game:shipPosition()
    if not here then return nil, 0 end
    local p = scout.body:getPos()
    local x, y, z = p.x - here.x, p.y - here.y, p.z - here.z
    local d = math.sqrt(x * x + y * y + z * z)
    if d < 1e-6 then return nil, 0 end
    return { x = x / d, y = y / d, z = z / d }, d
end

--- What a war scout flies next: round the player's ship, closer in the
--- better its fix. nil for any other ship.
---@param npc NpcRecord
---@param ctx NpcSystem
---@return NpcAction|nil
function Hunts.job(npc, ctx)
    local hunt = Hunts.running("war")
    if not hunt or not hunt.scouts or hunt.scouts.record ~= npc then return nil end
    local cfg = Config.game.hunts.scouts
    local here = ctx.game:shipPosition()
    if not here then return nil end
    local away = cfg.far + (cfg.near - cfg.far) * hunt.fix
    local dir = ctx.rng:getDir3()
    return require("Modules.NPC.Actions").MoveTo(
        { x = here.x + dir.x * away, y = here.y + dir.y * 0.3 * away, z = here.z + dir.z * away }, 0.6, "Scouting")
end

--- The state of a war fleet's scouts, each step. True while one is looking.
---@param game Meridian
---@param hunt Hunt
---@param scouts HuntScouts
---@param dt number
---@return boolean
local function runScouts(game, hunt, scouts, dt)
    local cfg = Config.game.hunts.scouts
    local record = scouts.record
    if record then
        if NpcLifecycle:isActive(record) and record.entity:isValid() then
            hunt.from = toScout(game, record) or hunt.from
            return true
        end
        scouts.record, scouts.nextIn = nil, cfg.again
        scouts.lost = scouts.lost + 1
        hunt.fix, hunt.heard = 0, false
        if scouts.lost < cfg.patience then
            game:alert("SCOUT DOWN", string.format("%s have lost their eyes here. The next is about %d minutes away.",
                hunt.who, math.floor(cfg.again / 60 + 0.5)), { 0.45, 0.95, 0.6 })
        end
        return false
    end
    scouts.nextIn = scouts.nextIn - dt
    if scouts.nextIn <= 0 then
        scouts.record = scouts.send()
        scouts.nextIn = cfg.again
        hunt.sweepIn = Config.game.hunts.firstSweep
    end
    return false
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
    local loud = Hunts.loudness(game)
    local scouts = hunt.scouts
    if scouts and scouts.record then
        local _, d = toScout(game, scouts.record)
        loud = loud * scouts.loud * math.max(cfg.scouts.sees[1], math.min(cfg.scouts.sees[2], cfg.scouts.near / math.max(d, 1e-3)))
    end
    local gain = Hunts.gain(loud, Hunts.stillFor >= cfg.stillTime, game:unseen()) * seconds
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
        game:alert("SCANNED", string.format("%s have picked you up on a sweep. %s before they get a fix.",
            hunt.who, scouts and "Shoot the scout down, or go quiet," or "Go quiet or leave"), WARN)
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
        local scouts, looking = hunt.scouts, true
        if hunt.systemId ~= game.currentSystemId then
            -- Gone to another system: they don't know which
            table.remove(Hunts.active, i)
            looking = false
        elseif scouts then
            looking = runScouts(game, hunt, scouts, dt)
            if scouts.lost >= cfg.scouts.patience then
                table.remove(Hunts.active, i)
                scouts.gone()
            end
        end
        if looking then hunt.sweepIn = hunt.sweepIn - dt end
        if looking and hunt.sweepIn <= 0 then
            hunt.sweepIn = cfg.sweepEvery
            Hunts.sweep(game, hunt, cfg.sweepEvery)
            if hunt.fix >= 1 then
                table.remove(Hunts.active, i)
                hunt.found(hunt.from)
            elseif not scouts and hunt.fix <= 0 and hunt.coldFor >= cfg.giveUp then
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
