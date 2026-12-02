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

return Sfx
