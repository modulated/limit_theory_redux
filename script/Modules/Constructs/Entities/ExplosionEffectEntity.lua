local Entity        = require("Core.ECS.Entity")
local Core          = require("Modules.Core.Components")
local Physics       = require("Modules.Physics.Components")
local Rendering     = require("Modules.Rendering.Components")
local ExplosionDraw = require("Modules.Constructs.Effects.ExplosionDraw")

local ExplosionEffectComponent =
    require("Modules.Constructs.Components.ExplosionEffectComponent")

---@class (exact) ExplosionEffectConfig
---@field position? Position
---@field kind? ExplosionKind
---@field bow? Vec3f
---@field top? Vec3f
---@field hull? number
---@field extra? number
---@field tint? Vec3f
---@field size? number
---@field duration? number
---@field loop? boolean
---@field flare? boolean
---@field lightColor? ColorLike
---@field lightIntensity? number
---@field lightRadius? number

---Transient death/impact explosion: raymarched volumetric fireball plus an
---illuminating point light. Aging, looping and teardown are owned by
---ExplosionEffectSystem (call update(dt) once per frame); spawn-and-forget.
---@param seed GameSeed
---@param config ExplosionEffectConfig|nil
---@return Entity
return function(seed, config)
    config = config or {}
    local lightColor = config.lightColor and Color.from(config.lightColor) or Color(1.0, 0.55, 0.25, 1.0)

    local entity = Entity.Create(
        "ExplosionEffectEntity",
        Core.Seed(seed or 0),
        Physics.Transform(),
        Rendering.PointLight(
            lightColor,
            config.lightRadius or 1.0,
            config.lightIntensity or 3.0),
        ExplosionEffectComponent({
            seed = seed or 0,
            kind = config.kind,
            bow = config.bow,
            top = config.top,
            hull = config.hull,
            extra = config.extra,
            tint = config.tint,
            size = config.size,
            duration = config.duration,
            loop = config.loop,
            flare = config.flare,
            lightColor = lightColor,
            lightIntensity = config.lightIntensity,
            lightRadius = config.lightRadius,
        }),
        Rendering.Render(ExplosionDraw.render))

    local transform = entity:get(Physics.Transform)
    if transform then transform:setPos(config.position or Position()) end
    return entity
end
