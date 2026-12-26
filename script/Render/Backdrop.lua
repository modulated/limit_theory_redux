--- The backdrop of the scene passes: the nebula skybox in the opaque pass and the
--- star field in the additive one. Both are drawn through the open pass with
--- their own pipeline; the nebula maps (`envMap`, `irMap`) come from group 0
--- (`Renderer:setEnvironment`).
local Pipelines = require("Render.Pipelines")

---@class (exact) Backdrop
---@field draw fun(backdrop: BackdropState, blendMode: BlendMode|nil)
local Backdrop = {}

---@type ShaderBlockType<ShaderParams>|nil
local starParamsType
---@type ShaderBlockType<ShaderParams>|nil
local skyObjectType
---@type Mesh|nil
local quad

---@return Mesh
local function quadMesh()
    if not quad then
        quad = Mesh.Create()
        quad:addVertex(0, 0, 0, 0, 0, 0, -1, -1)
        quad:addVertex(0, 0, 0, 0, 0, 0, 1, -1)
        quad:addVertex(0, 0, 0, 0, 0, 0, 1, 1)
        quad:addVertex(0, 0, 0, 0, 0, 0, -1, 1)
        quad:addQuad(0, 1, 2, 3)
    end
    return quad
end

--- The rare things in the sky (SkyEvents), over the stars.
---@param backdrop BackdropState
local function drawEvents(backdrop)
    local drawn = require("Modules.CelestialObjects.Managers.SkyEvents"):drawn(backdrop)
    if #drawn == 0 then return end
    local shader = Cache.Shader('skyobject', 'skyobject')
    local pass = Renderer:currentPass()
    pass:setPipeline(Pipelines.get(shader, Pipelines.Additive))
    if not skyObjectType then skyObjectType = shader:blockType('SkyObject') end
    for _, o in ipairs(drawn) do
        local p = pass:alloc(skyObjectType)
        p.skyDir = Vec4f(o.dir.x, o.dir.y, o.dir.z, o.kind)
        p.skyAlong = Vec4f(o.along.x, o.along.y, o.along.z, o.long)
        p.skyColor = Vec4f(o.color.x, o.color.y, o.color.z, o.wide)
        p.skyTime = Vec4f(o.age, o.share, o.bright, o.own)
        pass:drawMesh(quadMesh())
    end
end

--- A generated backdrop (`Shared/Generation/Skybox.lua`).
---@class (exact) BackdropState
---@field seed GameSeed
---@field starDir Vec3f the main light's direction
---@field envMap TexCube the nebula, which materials reflect
---@field irMap TexCube its irradiance
---@field stars Mesh the starfield
---@field knots Vec3f[] the way to the middle of each of the nebula's clouds

--- Draw the part of the backdrop that belongs to `blendMode`.
---@param backdrop BackdropState
---@param blendMode BlendMode|nil
function Backdrop.draw(backdrop, blendMode)
    if blendMode == BlendMode.Disabled then
        local shader = Cache.Shader('farplane', 'skybox')
        local pass = Renderer:currentPass()
        pass:setPipeline(Pipelines.get(shader, Pipelines.OpaqueBackdrop))
        Imm.Box3(Box3f(-1, -1, -1, 1, 1, 1))
    elseif blendMode == BlendMode.Additive then
        local shader = Cache.Shader('starbg', 'starbg')
        local pass = Renderer:currentPass()
        pass:setPipeline(Pipelines.get(shader, Pipelines.Additive))
        if not starParamsType then
            starParamsType = shader:blockType('StarBackgroundParams')
        end
        local paramsType = starParamsType
        local p = pass:alloc(paramsType)
        p.brightnessScale = 3.4
        pass:drawMesh(backdrop.stars)
        drawEvents(backdrop)
    end
end

return Backdrop
