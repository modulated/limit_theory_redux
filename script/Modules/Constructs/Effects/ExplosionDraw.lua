local Physics       = require("Modules.Physics.Components")
local CameraManager = require("Modules.Cameras.Managers.CameraManager")
local Pipelines     = require("Render.Pipelines")
local Preload       = require("Render.Preload")
local SceneDepth    = require("Render.SceneDepth")

local ExplosionEffectComponent =
    require("Modules.Constructs.Components.ExplosionEffectComponent")
local Primitive = require("Shared.Gen.Primitive")

---Volumetric explosions: procedural raymarches on a view-aligned billboard
---(vertex/billboard/explosion_draw.glsl x fragment/effect/explosion_volume_draw.glsl
---or one of effect/blast_*.glsl). No assets: density is noise inside a sphere.

---@class (exact) ExplosionDraw
---@field render RenderComponentFn
---@field warm fun(pause: fun())
local ExplosionDraw = {}

--- How a kind of explosion is drawn.
---@class (exact) ExplosionLook
---@field reach number the radius of the sphere it is all inside, in its sizes
---@field steps integer the most march steps
---@field covers boolean its soot hides what is behind it (premultiplied), or it only adds light

---@type table<ExplosionKind, ExplosionLook>
local LOOKS = {
    fireball     = { reach = 2.25, steps = 42, covers = false },
    burst        = { reach = 3.4, steps = 40, covers = true },
    flame        = { reach = 2.4, steps = 32, covers = true },
    pop          = { reach = 3.6, steps = 56, covers = true },
    breach       = { reach = 3.4, steps = 60, covers = true },
    annihilation = { reach = 3.6, steps = 56, covers = true },
    warp         = { reach = 4.6, steps = 64, covers = true },
    hub          = { reach = 5.2, steps = 56, covers = true },
    critical     = { reach = 4.4, steps = 60, covers = true },
}
local MIN_STEPS = 14

---@type Mesh|nil
local explosionMesh
---@type table<ExplosionKind, Shader>
local shaders = {}
---@type ShaderBlockType<DrawBlockData>|nil
local DrawBlock
---@type PipelineState|nil
local ADDING
---@type PipelineState|nil
local COVERING
---@type Tex3D|nil
local noiseVolume

-- The noise the blasts are made of, looked up instead of worked out: they take
-- a dozen samples a step
local NOISE = 32

---@return Tex3D
local function makeNoise()
    local rng = RNG.Create(20261226)
    local bytes = NOISE * NOISE * NOISE * 4
    ---@type table<integer, integer>
    local data = ffi.new("uint8_t[?]", bytes)
    for i = 0, bytes - 1, 4 do
        local v = rng:getInt(0, 255)
        data[i], data[i + 1], data[i + 2], data[i + 3] = v, v, v, 255
    end
    local tex = Tex3D.Create(NOISE, NOISE, NOISE, TexFormat.RGBA8)
    tex:setDataBytes(Bytes.FromData(data, bytes), PixelFormat.RGBA, DataFormat.U8)
    return tex
end

local function ensureAssets()
    if explosionMesh then return end
    explosionMesh = Primitive.Billboard(-1, -1, 1, 1)
    shaders.fireball = Cache.Shader("billboard/explosion_draw", "effect/explosion_volume_draw")
    shaders.burst = Cache.Shader("billboard/explosion_draw", "effect/blast_burst")
    shaders.flame = Cache.Shader("billboard/explosion_draw", "effect/blast_flame")
    shaders.pop = Cache.Shader("billboard/explosion_draw", "effect/blast_pop")
    shaders.breach = Cache.Shader("billboard/explosion_draw", "effect/blast_breach")
    shaders.annihilation = Cache.Shader("billboard/explosion_draw", "effect/blast_annihilation")
    shaders.warp = Cache.Shader("billboard/explosion_draw", "effect/blast_warp")
    shaders.hub = Cache.Shader("billboard/explosion_draw", "effect/blast_hub")
    shaders.critical = Cache.Shader("billboard/explosion_draw", "effect/blast_critical")
    DrawBlock = shaders.fireball:blockType("DrawBlock")
    ADDING = { blend = BlendMode.Additive, cull = CullFace.None, depthTest = false, depthWrite = false }
    COVERING = { blend = BlendMode.PreMultAlpha, cull = CullFace.None, depthTest = false, depthWrite = false }
    noiseVolume = makeNoise()
end

Preload.Add(ensureAssets)

---@param pass RenderPass
---@param kind ExplosionKind
local function ready(pass, kind)
    local look = LOOKS[kind]
    ---@cast ADDING -nil
    ---@cast COVERING -nil
    ---@cast noiseVolume -nil
    pass:setPipeline(Pipelines.get(shaders[kind], look.covers and COVERING or ADDING))
    SceneDepth.bind(pass, 0)
    if look.covers then pass:setInput(1, noiseVolume:view(), Samplers.LinearRepeat) end
end

local warmed = false

--- Draw each kind once with nothing in it, behind the loading screen: the GPU's
--- pipelines are made at their first draw, some 60 ms each, which would stop
--- the game when the first ship goes. Once a session.
---@param pause fun() called between them
function ExplosionDraw.warm(pause)
    local RenderCoreSystem = require("Modules.Rendering.Systems.RenderCoreSystem")
    if warmed or not RenderCoreSystem:hasBuffers() then return end
    warmed = true
    ensureAssets()
    ---@cast DrawBlock -nil
    ---@cast explosionMesh -nil
    for kind in pairs(LOOKS) do
        local pass = RenderCoreSystem:beginScenePass(Enums.RenderingPasses.Additive)
        ready(pass, kind)
        -- (no size, no pixels)
        pass:alloc(DrawBlock)
        pass:drawMesh(explosionMesh)
        pass:finish()
        pause()
    end
end

---Render callback invoked by RenderCoreSystem during the additive pass.
---Positions are camera-relative at the draw boundary; the shader marches a
---ray per fragment through the explosion's bounding sphere.
---@param entity Entity
---@param blendMode BlendMode
function ExplosionDraw.render(entity, blendMode)
    if blendMode ~= BlendMode.Additive then
        return
    end

    local config = entity:get(ExplosionEffectComponent)
    if not config or config.age >= config.duration then
        return
    end
    if not config.renderProven then
        config.renderProven = true
        Log.Debug("[ExplosionEffect] render fn executed (first call)")
    end

    local transform = entity:get(Physics.Transform)
    local pos = transform and transform:getPos()
    if not pos then
        return
    end

    -- Billboard orientation from the active modern camera.
    local camUp = Vec3f(0, 1, 0)
    local camEntity = CameraManager:getActiveCameraEntity()
    if camEntity then
        local camTransform = camEntity:get(Physics.Transform)
        if camTransform then
            local rot = camTransform:getRot()
            if rot and rot.getUp then
                camUp = rot:getUp()
            end
        end
    end

    local eye = CameraManager:getEye()
    ensureAssets()

    -- One draw in the additive pass: the pipeline sets the state, the draw
    -- block (group 2) carries the shader's parameters (slots in the shaders).
    local pass = Renderer:currentPass()
    local look = LOOKS[config.kind]
    ---@cast DrawBlock -nil
    ---@cast explosionMesh -nil
    ready(pass, config.kind)
    local d = pass:alloc(DrawBlock)
    local m = d.mWorld
    m[0], m[5], m[10], m[15] = 1, 1, 1, 1
    local user = d.drawUser
    user[0], user[1], user[2], user[3] = config.age, config.seed % 1024, config.duration, look.reach
    user[4], user[5], user[6] = pos.x - eye.x, pos.y - eye.y, pos.z - eye.z -- origin (camera-relative)
    user[7] = config.size
    user[8], user[9], user[10] = camUp.x, camUp.y, camUp.z -- up
    -- March steps by how much of the screen it covers: a far one is a few
    -- pixels and needs few; one filling the view (or around the eye) all
    local dx, dy, dz = pos.x - eye.x, pos.y - eye.y, pos.z - eye.z
    local dist = math.sqrt(dx * dx + dy * dy + dz * dz)
    local tanHalf = math.tan(math.rad(CameraManager:getFov()) / 2)
    local cover = config.size * 2.25 / math.max(dist * tanHalf, 1e-9)
    user[11] = Math.Clamp(math.ceil(MIN_STEPS + cover * (look.steps - MIN_STEPS)), MIN_STEPS, look.steps)
    local bow, top, tint = config.bow, config.top, config.tint
    user[12], user[13], user[14], user[15] = bow.x, bow.y, bow.z, config.hull
    user[16], user[17], user[18], user[19] = top.x, top.y, top.z, config.extra
    user[20], user[21], user[22] = tint.x, tint.y, tint.z
    pass:drawMesh(explosionMesh)
end

return ExplosionDraw
