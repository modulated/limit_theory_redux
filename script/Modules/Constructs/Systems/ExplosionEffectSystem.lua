local Registry = require("Core.ECS.Registry")
local Physics = require("Modules.Physics.Components")
local Rendering = require("Modules.Rendering.Components")
local LensFlareSystem = require("Modules.Rendering.Systems.LensFlareSystem")
local ExplosionEffectComponent =
    require("Modules.Constructs.Components.ExplosionEffectComponent")

---@class (exact) ExplosionEffectSystem
---Advances explosion effect lifetime. Non-looping effects are destroyed when
---their duration elapses; looping effects restart their age each cycle so a
---single persistent entity serves repeating visuals without spawn/destroy
---churn. Also drives the deferred point-light intensity envelope (flash ->
---ember decay) so nearby hulls are lit in sync with the fireball. Frozen
---effects keep their age. drawFlares draws the ignition flash's lens flare
---for the effects that want one.
local ExplosionEffectSystem = Class("ExplosionEffectSystem", function() end)

--- When a kind's flash comes (seconds into it), and how fast it and the light
--- it throws die away. `glow` is the light it gives before that.
---@class (exact) ExplosionFlash
---@field at number
---@field fade number
---@field glow number

---@type table<ExplosionKind, ExplosionFlash>
local FLASH = {
    fireball     = { at = 0, fade = 1.1, glow = 0 },
    burst        = { at = 0, fade = 5.0, glow = 0 },
    flame        = { at = 0, fade = 0.8, glow = 0 },
    pop          = { at = 0.22, fade = 3.2, glow = 0.25 },
    breach       = { at = 0, fade = 1.7, glow = 0 },
    annihilation = { at = 2.62, fade = 1.7, glow = 0.12 },
    warp         = { at = 2.15, fade = 1.2, glow = 0.18 },
    hub          = { at = 0, fade = 1.1, glow = 0 },
    critical     = { at = 2.1, fade = 1.2, glow = 0.22 },
}

--- How strong the light of an effect is now, 0..1.
---@param effect ExplosionEffectComponent
---@param fade number|nil how fast it dies away, if not as its light does
---@return number
local function flashOf(effect, fade)
    local flash = FLASH[effect.kind]
    local since = effect.age - flash.at
    if since < 0 then return flash.glow * math.min(1, math.max(0, effect.age) / flash.at) end
    return math.exp(-(fade or flash.fade) * since)
end

---@param dt number
function ExplosionEffectSystem:update(dt)
    if not dt or dt <= 0 then
        return
    end

    -- Two-phase like PointLightSystem: destroying inside Registry:view
    -- would swap-remove from the dense storage being iterated.
    ---@type Entity[]
    local expired = {}

    for entity, effect in Registry:view(ExplosionEffectComponent) do
        if entity:isValid() then
            if not effect.frozen then
                effect.age = effect.age + dt
            end

            local light = entity:get(Rendering.PointLight)
            if light then
                -- Same life envelope the shader applies visually.
                light:setIntensity(effect.lightIntensity * flashOf(effect))
            end

            if not effect.frozen and effect.age >= effect.duration then
                if effect.loop then
                    effect.age = effect.age % effect.duration
                else
                    expired[#expired + 1] = entity
                end
            end
        end
    end

    for i = 1, #expired do
        if expired[i]:isValid() then
            Registry:destroyEntity(expired[i], Registry.DESTROY_MODE.DESTROY_CHILDREN)
        end
    end
end

-- The ignition flash's flare (Jack's explosion testbed settings)
local FLARE_FLASH_DECAY = 2.6 -- 1/s
local FLARE_MIN_FLASH = 0.03
local flareOptions = { color = Color(1.0, 0.72, 0.42, 1.0), intensity = 1, ghosts = 0.8, halo = 0.7 }

---Lens flares for the effects with `flare` set: the ignition flash, fading
---out within the first second. Call it while drawing the frame, with the
---sun's flare.
function ExplosionEffectSystem:drawFlares()
    for entity, effect in Registry:view(ExplosionEffectComponent) do
        if effect.flare and entity:isValid() then
            local flash = effect.age >= FLASH[effect.kind].at and flashOf(effect, FLARE_FLASH_DECAY) or 0
            local transform = entity:get(Physics.Transform)
            if flash > FLARE_MIN_FLASH and transform then
                flareOptions.intensity = 1.4 * flash
                LensFlareSystem:drawAt(transform:getPos(), flareOptions)
            end
        end
    end
end

return ExplosionEffectSystem
