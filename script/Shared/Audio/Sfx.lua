--- Lightweight Lua facade over the Rust Kira procedural SFX synthesizer
--- (`Audio:playSfx`). Respects master/SFX volume and mute, and rate-limits
--- rapid combat impacts so multi-turret salvos stay punchy without clipping.
---@class Sfx
local Sfx = {}

local lastPlayed = {}

local function effectiveVolume(gain)
    if not GameState or not GameState.audio or not GameState.audio.soundEnabled then
        return 0
    end
    local fx = GameState.audio.effectsVolume or GameState.audio.fxVolume or GameState.audio.sfxVolume or 1.0
    local master = GameState.audio.masterVolume or 1.0
    return math.max(0, math.min(1.5, fx * master * (gain or 1.0)))
end

--- Play a named procedural SFX (`ui_click`, `ui_confirm`, `ui_error`,
--- `shield_hit`, `hull_hit`, `player_hit`, `explosion`, `explosion_large`).
---@param kind string
---@param gain number|nil default 1.0
---@param minGap number|nil minimum seconds between plays of this kind
function Sfx.play(kind, gain, minGap)
    local game = Meridian
    local audio = game and game.audio
    if not audio or not audio.playSfx then return end
    local vol = effectiveVolume(gain)
    if vol <= 0.001 then return end
    if minGap and minGap > 0 then
        local now = Engine and Engine.getTime and Engine:getTime() or 0
        if lastPlayed[kind] and now - lastPlayed[kind] < minGap then
            return
        end
        lastPlayed[kind] = now
    end
    audio:playSfx(kind, vol)
end

local SIZE_GAIN = {
    small = 0.90,
    medium = 1.05,
    large = 1.20,
    capital = 1.35,
}

--- Play a distance-attenuated ship death explosion rumble based on world
--- position and size class (`small`, `medium`, `large`, `capital`).
---@param pos table|nil world position with x, y, z fields
---@param sizeClass string|nil
function Sfx.playExplosion(pos, sizeClass)
    local large = sizeClass == "large" or sizeClass == "capital"
    local kind = large and "explosion_large" or "explosion"
    local baseGain = SIZE_GAIN[sizeClass] or 1.0
    local atten = 1.0
    if pos then
        local CameraManager = require("Modules.Cameras.Managers.CameraManager")
        local eye = CameraManager and CameraManager.getEye and CameraManager:getEye()
        if eye then
            local dx, dy, dz = pos.x - eye.x, pos.y - eye.y, pos.z - eye.z
            local dist = math.sqrt(dx * dx + dy * dy + dz * dz)
            local refDist = large and 24.0 or 14.0
            local maxDist = large and 120.0 or 80.0
            if dist > maxDist then return end
            atten = 1.0 / (1.0 + (dist / refDist) ^ 1.35)
        end
    end
    local gain = baseGain * atten
    if gain < 0.06 then return end
    Sfx.play(kind, math.min(1.4, gain), 0.10)
end

local WEAPON_MIN_GAP = {
    weapon_laser   = 0.065,
    weapon_cannon  = 0.055,
    weapon_plasma  = 0.075,
    weapon_railgun = 0.095,
    weapon_missile = 0.120,
}

--- Classify a weapon definition into one of the procedural weapon-fire SFX kinds.
---@param weapon table|nil
---@return string
local function classifyWeapon(weapon)
    if not weapon then return "weapon_cannon" end
    local eff = weapon.effect
    if eff and eff.kind == Enums.Weapon.Effect.Beam then
        return "weapon_laser"
    end
    if eff and eff.archetype == "missile" then
        return "weapon_missile"
    end
    local role = weapon.combatRole
    if role and role == Enums.Weapon.CombatRole.Missile then
        return "weapon_missile"
    end
    local tag = string.lower(tostring(weapon.id or weapon.name or weapon.displayName or ""))
    if tag:find("missile") or tag:find("torpedo") or tag:find("rocket") then
        return "weapon_missile"
    elseif tag:find("rail") or tag:find("gauss") or tag:find("lance") or tag:find("artillery") then
        return "weapon_railgun"
    elseif tag:find("plasma") or tag:find("ion") or tag:find("blaster") or tag:find("pulse") then
        return "weapon_plasma"
    elseif tag:find("laser") or tag:find("beam") then
        return "weapon_laser"
    end
    if role and (role == Enums.Weapon.CombatRole.Heavy or role == Enums.Weapon.CombatRole.CapitalHeavy) then
        return "weapon_railgun"
    end
    return "weapon_cannon"
end

--- Play a distance-attenuated weapon fire sound effect.
---@param pos table|nil world muzzle position with x, y, z fields
---@param weapon table|nil weapon definition
---@param isPlayer boolean|nil true when fired by the player's own ship
function Sfx.playWeaponFire(pos, weapon, isPlayer)
    local kind = classifyWeapon(weapon)
    local baseGain = isPlayer and 0.62 or 0.42
    local atten = 1.0
    if not isPlayer and pos then
        local CameraManager = require("Modules.Cameras.Managers.CameraManager")
        local eye = CameraManager and CameraManager.getEye and CameraManager:getEye()
        if eye then
            local dx, dy, dz = pos.x - eye.x, pos.y - eye.y, pos.z - eye.z
            local dist = math.sqrt(dx * dx + dy * dy + dz * dz)
            if dist > 45.0 then return end
            atten = 1.0 / (1.0 + (dist / 10.0) ^ 1.5)
        end
    end
    local gain = baseGain * atten
    if gain < 0.05 then return end
    Sfx.play(kind, gain, WEAPON_MIN_GAP[kind] or 0.06)
end

return Sfx
