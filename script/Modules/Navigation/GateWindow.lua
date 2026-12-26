local Cache = require("Render.Cache")
local CameraManager = require("Modules.Cameras.Managers.CameraManager")
local Gatefire = require("Modules.Navigation.Managers.Gatefire")
local GateModels = require("Shared.Gen.Models.GateModels")
local PhysicalEntity = require("Modules.PhysicalEntity")
local PhysicsComponents = require("Modules.Physics.Components")
local Primitive = require("Shared.Gen.Primitive")
local Registry = require("Core.ECS.Registry")
local RenderingComponents = require("Modules.Rendering.Components")

--- The gatefire burning in each gate: the far side seen through a hole with a
--- burning edge. How much fuel is left shows in the hole: it shrinks as the
--- tank empties, tears and shakes when the gate gutters, shuts to a rim of
--- coals when the tank is dry, and goes out in a dark gate.
---@class (exact) GateWindow
---@field target fun(state: GatefireState, fuel: number): GateWindowLook
---@field attach fun(gate: JumpGatePlacement, systemId: integer, starSystem: Entity)
---@field update fun(gates: JumpGatePlacement[], dt: number)
local GateWindow = {}

--- How a gate's fire looks: each from 0 to 1.
---@class (exact) GateWindowLook
---@field fuel number
---@field opened number whether the hole is open
---@field torn number whether the gate gutters
---@field spent number whether there are coals

---@class (exact) GateFire
---@field systemId integer
---@field look GateWindowLook
---@field clock number
---@field body RigidBody
---@field transform TransformComponent
---@field light PointLightComponent

local SETTLES = 0.7     -- how fast it follows its gate's fuel, a second
local TOO_SMALL = 0.0015 -- a gate this small in the view is not drawn: its size over how far off it is
local WHITE, COAL = { 1.0, 0.93, 0.80 }, { 1.0, 0.42, 0.14 }
local GLOW, COALS_GLOW = 5.5, 1.6

---@type Shader|nil
local shader = nil
---@type ShaderBlockType<DrawBlockData>
local Block
---@type Mesh
local quad
---@type PipelineState
local PIPELINE

--- What a gate's fire comes to, given its state and how full its tank is.
---@param state GatefireState
---@param fuel number 0 to 1
---@return GateWindowLook
function GateWindow.target(state, fuel)
    local open = state == "bright" or state == "guttering"
    return {
        fuel = fuel, opened = open and 1 or 0, torn = state == "guttering" and 1 or 0,
        spent = state == "ember" and 1 or 0,
    }
end

---@param systemId integer
---@param gate JumpGatePlacement
---@return GateWindowLook
local function lookOf(systemId, gate)
    local to = gate.destination.id
    return GateWindow.target(Gatefire.state(systemId, to), Gatefire.fuel(systemId, to) / Config.game.gatefire.tank)
end

---@param gate JumpGatePlacement
---@param systemId integer
---@param starSystem Entity
function GateWindow.attach(gate, systemId, starSystem)
    local opening = GateModels.openings[gate.design]
    local size, seed = opening.radius * gate.radius, (gate.destination.id * 7.31 + systemId * 3.7) % 97
    local reach = opening.sides == 6 and 1.2 or 1.08
    local light = RenderingComponents.PointLight(Color(WHITE[1], WHITE[2], WHITE[3], 1), gate.radius * 6, 0)
    light.flood = 30
    local body = RigidBody.CreateSphere()
    body:setKinematic(true)
    body:setCollidable(false)
    body:setPos(gate.position)
    ---@type GateFire
    local fire

    ---@param _ Entity
    ---@param blendMode BlendMode
    local function render(_, blendMode)
        local look = fire.look
        if blendMode ~= BlendMode.Additive or (look.opened < 0.01 and look.spent < 0.01) then return end
        local eye, at = CameraManager:getEye(), body:getPos()
        local x, y, z = at.x - eye.x, at.y - eye.y, at.z - eye.z
        local away = math.sqrt(x * x + y * y + z * z)
        if size < away * TOO_SMALL then return end
        if not shader then
            shader = Cache.Shader("billboard/explosion_draw", "effect/gatewindow")
            Block = shader:blockType("DrawBlock")
            quad = Primitive.Billboard(-1, -1, 1, 1)
            PIPELINE = { blend = BlendMode.Additive, cull = CullFace.None, depthTest = false, depthWrite = false }
        end
        local up = Vec3f(0, 1, 0)
        local cam = CameraManager:getActiveCameraEntity()
        local view = cam and cam:get(PhysicsComponents.Transform)
        if view then up = view:getRot():getUp() end
        local rot = body:getRot()
        local across, upward = rot:getRight(), rot:getUp()
        local pass = Renderer:currentPass()
        pass:setPipeline(require("Render.Pipelines").get(shader, PIPELINE))
        require("Render.SceneDepth").bind(pass, 0)
        local d = pass:alloc(Block)
        local m, u = d.mWorld, d.drawUser
        m[0], m[5], m[10], m[15] = 1, 1, 1, 1
        u[0], u[1], u[2], u[3] = fire.clock % 1000, seed, look.fuel, reach
        u[4], u[5], u[6], u[7] = x, y, z, size
        u[8], u[9], u[10] = up.x, up.y, up.z
        u[12], u[13], u[14] = across.x, across.y, across.z
        u[16], u[17], u[18], u[19] = upward.x, upward.y, upward.z, opening.sides == 6 and 1 or 0
        u[20], u[21], u[22] = look.opened, look.torn, look.spent
        pass:drawMesh(quad)
    end

    local entity = PhysicalEntity("GatefireEntity", math.floor(seed), PhysicsComponents.RigidBody(),
        RenderingComponents.Render(render), light)
    assert(entity:get(PhysicsComponents.RigidBody)):setRigidBody(body)
    local transform = assert(entity:get(PhysicsComponents.Transform))
    transform:setPos(gate.position)
    transform:setScale(size)
    fire = { systemId = systemId, look = lookOf(systemId, gate), clock = seed, body = body, transform = transform, light = light }
    gate.fire = fire
    Registry:attachEntity(starSystem, entity)
end

---@param from number
---@param to number
---@param k number
---@return number
local function toward(from, to, k) return from + (to - from) * k end

--- Each step: the fires go where their gates are, and follow their fuel.
---@param gates JumpGatePlacement[]
---@param dt number
function GateWindow.update(gates, dt)
    local k = 1 - math.exp(-SETTLES * dt)
    for _, gate in ipairs(gates) do
        local fire = gate.fire
        local at = gate.entity:get(PhysicsComponents.RigidBody)
        local ring = at and at:getRigidBody()
        if fire and ring then
            local pos = ring:getPos()
            fire.body:setPos(pos)
            fire.body:setRot(ring:getRot())
            fire.transform:setPos(pos)
            fire.clock = fire.clock + dt
            local look, want = fire.look, lookOf(fire.systemId, gate)
            look.fuel = toward(look.fuel, want.fuel, k)
            look.opened = toward(look.opened, want.opened, k)
            look.torn = toward(look.torn, want.torn, k)
            look.spent = toward(look.spent, want.spent, k)
            -- It lights the gate it burns in
            local t, coal = fire.clock, look.spent
            local shake = 0.94 + 0.06 * math.sin(t * 2.1) - look.torn * 0.22 * (0.5 + 0.5 * math.sin(t * 9.0) * math.sin(t * 3.7))
            fire.light:setIntensity((look.opened * (0.45 + 0.55 * look.fuel) * GLOW + coal * COALS_GLOW) * shake)
            fire.light:setColor({ toward(WHITE[1], COAL[1], coal), toward(WHITE[2], COAL[2], coal), toward(WHITE[3], COAL[3], coal), 1 })
        end
    end
end

return GateWindow
