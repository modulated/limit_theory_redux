local Cache = require("Render.Cache")
local CameraManager = require("Modules.Cameras.Managers.CameraManager")
local PhysicsComponents = require("Modules.Physics.Components")
local Primitive = require("Shared.Gen.Primitive")

--- What burns at the hidden places (LandmarkScenes) and is no mesh: drawn as
--- volumes in the additive pass.
---@class (exact) LandmarkGlow
---@field flame fun(at: LandmarkPoint, size: number, seed: number): LandmarkFlame
local LandmarkGlow = {}

--- Gatefire burning in an open ring.
---@class (exact) LandmarkFlame
---@field level number 0 out, 1 as high as it burns
---@field clock number
---@field leanX number which way it leans, as long as it leans far
---@field leanZ number
---@field render RenderComponentFn

---@type Shader|nil
local flameShader = nil
---@type ShaderBlockType<DrawBlockData>
local FlameBlock
---@type Mesh
local quadMesh
---@type PipelineState
local PIPELINE

---@param at LandmarkPoint
---@param size number the ring's radius
---@param seed number
---@return LandmarkFlame
function LandmarkGlow.flame(at, size, seed)
    ---@type LandmarkFlame
    local flame = { level = 0, clock = 0, leanX = 0, leanZ = 0, render = function() end }
    ---@param blendMode BlendMode
    flame.render = function(_, blendMode)
        if blendMode ~= BlendMode.Additive or flame.level < 0.01 then return end
        if not flameShader then
            flameShader = Cache.Shader("billboard/explosion_draw", "effect/gateflame")
            FlameBlock = flameShader:blockType("DrawBlock")
            quadMesh = Primitive.Billboard(-1, -1, 1, 1)
            PIPELINE = { blend = BlendMode.Additive, cull = CullFace.None, depthTest = false, depthWrite = false }
        end
        local eye, up = CameraManager:getEye(), Vec3f(0, 1, 0)
        local cam = CameraManager:getActiveCameraEntity()
        local ct = cam and cam:get(PhysicsComponents.Transform)
        if ct then up = ct:getRot():getUp() end
        local pass = Renderer:currentPass()
        pass:setPipeline(require("Render.Pipelines").get(flameShader, PIPELINE))
        require("Render.SceneDepth").bind(pass, 0)
        local d = pass:alloc(FlameBlock)
        local m, u = d.mWorld, d.drawUser
        m[0], m[5], m[10], m[15] = 1, 1, 1, 1
        u[0], u[1], u[2] = flame.clock % 1000, seed, flame.level
        u[4], u[5], u[6], u[7] = at.x - eye.x, at.y - eye.y, at.z - eye.z, size
        u[8], u[9], u[10] = up.x, up.y, up.z
        u[12], u[13], u[14] = flame.leanX, 0, flame.leanZ
        pass:drawMesh(quadMesh)
    end
    return flame
end

return LandmarkGlow
