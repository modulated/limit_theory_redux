local Cache = require("Render.Cache")
local Pipelines = require("Render.Pipelines")

--- What the loading screens (UI/LoadingScreen.lua) show of space: a star, its
--- planets and the faint clouds behind them, each shaded by its own small
--- shader. They are drawn into the open UI pass, except the clouds: those are
--- drawn once (`prepare`, outside a pass) into a texture `sky` stretches over
--- the window.
---@class (exact) LoadingBodies
---@field ROCK integer
---@field OCEAN integer
---@field GIANT integer
---@field prepare fun()
---@field release fun()
---@field sky fun(alpha: number)
---@field star fun(x: number, y: number, r: number, reach: number, heat: number, t: number, alpha: number)
---@field planet fun(body: LoadingPlanet, x: number, y: number, r: number, light: { x: number, y: number, z: number }, t: number, alpha: number)
local LoadingBodies = {
    ROCK = 0,
    OCEAN = 1,
    GIANT = 2,
}

--- What a planet looks like
---@class (exact) LoadingPlanet
---@field kind integer LoadingBodies.ROCK, OCEAN or GIANT
---@field seed number
---@field tilt number how far its pole leans to the side, radians
---@field ring boolean

---@class (exact) LoadingBodyVec4
---@field x number
---@field y number
---@field z number
---@field w number

---@class (exact) LoadingBodyParams
---@field bodyQuad LoadingBodyVec4
---@field look LoadingBodyVec4
---@field light LoadingBodyVec4
---@field misc LoadingBodyVec4

---@class (exact) LoadingSkyParams
---@field skyAspect number

local SKY_W, SKY_H = 960, 540
local SPIN = 0.06 -- radians a planet turns in a second

---@type Tex2D|nil
local skyTex = nil

-- Built on first use: the engine's enums are not there yet when this loads
---@type { over: PipelineState, sky: PipelineState }|nil
local states = nil
---@return { over: PipelineState, sky: PipelineState }
local function pipelineStates()
    if not states then
        states = {
            over = { blend = BlendMode.PreMultAlpha, depthTest = false, depthWrite = false,
                vertex = VertexLayout.Fullscreen },
            sky = { depthTest = false, depthWrite = false, vertex = VertexLayout.Fullscreen },
        }
    end
    return states
end

---@param v LoadingBodyVec4
---@param x number
---@param y number
---@param z number
---@param w number
local function set(v, x, y, z, w)
    v.x, v.y, v.z, v.w = x, y, z, w
end

--- Draw the clouds for `sky`, if they are not there. Not while a pass is open.
function LoadingBodies.prepare()
    if skyTex then return end
    local tex = Tex2D.Create(SKY_W, SKY_H, TexFormat.RGBA16F)
    local shader = Cache.Shader("fullscreen_ndc", "gen/loading_sky")
    ---@type ShaderBlockType<LoadingSkyParams>
    local block = shader:blockType("Params")
    local desc = RenderPassDesc.Create("Loading.sky")
    desc:color(0, tex:view(), LoadOp.Clear, 0, 0, 0, 1)
    local pass = Renderer:beginPass(desc)
    pass:setPipeline(Pipelines.get(shader, pipelineStates().sky))
    pass:alloc(block).skyAspect = SKY_W / SKY_H
    pass:drawFullscreen()
    pass:finish()
    skyTex = tex
end

--- Let the clouds go, once no loading screen is up.
function LoadingBodies.release()
    skyTex = nil
end

--- The clouds, over the whole window.
---@param alpha number
function LoadingBodies.sky(alpha)
    if not skyTex then return end
    -- As large as covers the window, the rest cut off evenly
    local w, h = Window:width(), Window:height()
    local k = math.max(w / SKY_W, h / SKY_H)
    local du, dv = 0.5 * w / (SKY_W * k), 0.5 * h / (SKY_H * k)
    Imm.Image(skyTex, Samplers.LinearClamp, 0, 0, w, h, 0.5 - du, 0.5 + dv, 0.5 + du, 0.5 - dv,
        Color(1, 1, 1, alpha))
end

--- A star centred on (x, y), `r` pixels in radius, its corona reaching
--- `reach` radii. `heat`: from a dark ember (0) to full light (1).
---@param x number
---@param y number
---@param r number
---@param reach number
---@param heat number
---@param t number seconds, for its boiling
---@param alpha number
function LoadingBodies.star(x, y, r, reach, heat, t, alpha)
    local shader = Cache.Shader("loading_body", "ui/loading_star")
    local pass = Renderer:currentPass()
    pass:setPipeline(Pipelines.get(shader, pipelineStates().over))
    ---@type ShaderBlockType<LoadingBodyParams>
    local block = shader:blockType("Params")
    local p = pass:alloc(block)
    set(p.bodyQuad, x, y, r, reach)
    set(p.look, heat, 0, 0, 0)
    set(p.light, 0, 0, 1, 0)
    set(p.misc, t, alpha, 0, 0)
    pass:drawFullscreen()
end

--- A planet centred on (x, y), `r` pixels in radius (its ring reaches
--- further). `light` points to its star: x right, y up, z to the viewer.
---@param body LoadingPlanet
---@param x number
---@param y number
---@param r number
---@param light { x: number, y: number, z: number }
---@param t number seconds, for its turning
---@param alpha number
function LoadingBodies.planet(body, x, y, r, light, t, alpha)
    local shader = Cache.Shader("loading_body", "ui/loading_planet")
    local pass = Renderer:currentPass()
    pass:setPipeline(Pipelines.get(shader, pipelineStates().over))
    ---@type ShaderBlockType<LoadingBodyParams>
    local block = shader:blockType("Params")
    local p = pass:alloc(block)
    set(p.bodyQuad, x, y, r, body.ring and 2.5 or 1.35)
    set(p.look, body.kind, body.seed, body.tilt, t * SPIN)
    set(p.light, light.x, light.y, light.z, body.ring and 1 or 0)
    set(p.misc, t, alpha, 0, 0)
    pass:drawFullscreen()
end

return LoadingBodies
