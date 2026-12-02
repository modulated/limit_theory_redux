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
--- `shield_hit`, `hull_hit`, `explosion`).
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

return Sfx
