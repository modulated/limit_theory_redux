-- AUTO GENERATED. DO NOT MODIFY!
---@meta

---@class Audio
Audio = {}

---@return Audio
function Audio.Create() end

---@param sound Sound
---@param initVolume number
---@param fadeMillis integer
---@return SoundInstance
function Audio:play(sound, initVolume, fadeMillis) end

---@param sound Sound
---@param initVolume number
---@param fadeMillis integer
---@param initPos Position
---@param minDistance number
---@param maxDistance number
---@return SoundInstance
function Audio:play3D(sound, initVolume, fadeMillis, initPos, minDistance, maxDistance) end

---@param pos Position
function Audio:setListenerPos(pos) end

---@return Position
function Audio:listenerPos() end

---@param rot Quat
function Audio:setListenerRot(rot) end

---@return Quat
function Audio:listenerRot() end

-- Updates the origin in Kira's coordinate system.
--
-- As Kira maintains a 32-bit coordinate system, if the listener strays too far away from the origin, we will start to have difficulty with 32-bit precision.
-- If this function is called, the listener and all new sounds will have their position calculated from the new origin in Kira's coordinate system.
---@param origin Position
function Audio:setOriginPos(origin) end

---@return Position
function Audio:originPos() end

---@return integer
function Audio:getLoadedCount() end

---@return integer
function Audio:getTotalCount() end

-- Start the real-time procedural space soundtrack (idempotent).
---@param volume number
---@return boolean
function Audio:startProceduralMusic(volume) end

-- Fade out and stop the procedural soundtrack.
function Audio:stopProceduralMusic() end

-- Set the procedural soundtrack volume (0..1).
---@param volume number
function Audio:setProceduralMusicVolume(volume) end

-- Update the procedural soundtrack's live game-state parameters.
---@param intensity number
---@param warp number
---@param docked number
---@param hostility number
---@param seed integer
function Audio:setProceduralMusicState(intensity, warp, docked, hostility, seed) end

-- Play a procedural one-shot UI or combat SFX (`ui_click`, `ui_confirm`,
-- `ui_error`, `shield_hit`, `hull_hit`, `explosion`).
---@param kind string
---@param volume number
function Audio:playSfx(kind, volume) end
