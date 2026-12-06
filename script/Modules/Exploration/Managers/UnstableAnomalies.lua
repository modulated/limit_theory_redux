local ffi = require("ffi")
local Registry = require("Core.ECS.Registry")
local PhysicalEntity = require("Modules.PhysicalEntity")
local PhysicsComponents = require("Modules.Physics.Components")
local RenderingComponents = require("Modules.Rendering.Components")
local CameraManager = require("Modules.Cameras.Managers.CameraManager")
local Pipelines = require("Render.Pipelines")
local Sfx = require("Shared.Audio.Sfx")
local ShipVoice = require("Shared.Audio.ShipVoice")

--- Unstable Anomalies (Wormholes): temporary deep-space shortcuts linking
--- distant star systems (often bridging Secure/Guarded <-> Contested/Lawless).
---
--- Discovered passively via ship sensors (or reverse-engineered data leads),
--- rendered as a swirling violet-cyan vortex, and traversable by approaching
--- within `transitRange` and pressing Jump (or "Enter Anomaly" in Overview).
--- A wormhole to another system that collapses after a while.
---@class UnstableAnomaly
---@field id integer its index in the system
---@field key string "sysId:id", the persisted state's key
---@field seed integer
---@field position { x: number, y: number, z: number }
---@field destId integer the system it leads to
---@field destName string
---@field destHostilityName string
---@field remaining number seconds until it collapses
---@field discovered boolean
---@field collapsed boolean
---@field anchorEntity Entity
---@field anchorBody RigidBody
---@field visualEntity Entity|nil

---@class UnstableAnomalies
local UnstableAnomalies = {
    ---@type UnstableAnomaly[] anomalies in the current star system
    anomalies = {},
    ---@type table<string, table> persisted discovery/stability state keyed by "sysId:id"
    persisted = {},
    ---@type integer|nil
    currentSystemId = nil,
    ---@type number
    clock = 0,
    ---@type number
    scanTimer = 0,
}

local DETECT_RANGE   = 1.2e7   -- ~0.8 AU passive signature range
local IDENTIFY_RANGE = 2.8e5   -- ~2.8M km auto-discovery range
local STREAM_RANGE   = 2.0e5   -- visual vortex stream distance
local TRANSIT_RANGE  = 1.2     -- 12 km approach range to enter wormhole
local BASE_LIFETIME  = 1800    -- 30 min game time before collapse

local quadMesh, quadShader, QuadDrawBlock
local beamMesh

local function anomKey(sysId, id)
    return string.format("%d:%d", sysId or 1, id or 1)
end

local function distance3(a, b)
    local dx = a.x - b.x
    local dy = a.y - b.y
    local dz = a.z - b.z
    return math.sqrt(dx * dx + dy * dy + dz * dz)
end

local function ensureShaders()
    if not quadMesh then
        quadMesh = Gen.Primitive.Billboard(-1, -1, 1, 1)
        quadShader = Cache.Shader("billboard/quad_draw", "effect/pulsehead_draw")
        QuadDrawBlock = quadShader:blockType("DrawBlock")
    end
    if not beamMesh then
        beamMesh = Gen.Primitive.Billboard(-1, 0, 1, 1)
    end
end

local function drawBillboard(pass, eye, wx, wy, wz, r, g, b, alpha, size)
    local m = Matrix.Translation(wx - eye.x, wy - eye.y, wz - eye.z)
    local d = pass:alloc(QuadDrawBlock)
    ffi.copy(d.mWorld, m, 64)
    local u = d.drawUser
    u[0], u[1], u[2], u[3] = r, g, b, alpha
    u[4] = size
    pass:drawMesh(quadMesh)
end

local function makeVortexRenderer(anom)
    return function(_entity, blendMode)
        if blendMode ~= BlendMode.Additive then return end
        if anom.collapsed then return end
        ensureShaders()
        local eye = CameraManager:getEye()
        local pass = Renderer:currentPass()
        local t = UnstableAnomalies.clock
        local stab = math.max(0.25, anom.remaining / BASE_LIFETIME)
        local pulse = 0.80 + 0.20 * math.sin(t * 3.4 + anom.seed)

        pass:setPipeline(Pipelines.get(quadShader, Pipelines.Additive))
        -- Outer violet-cyan lensing halo
        drawBillboard(pass, eye, anom.position.x, anom.position.y, anom.position.z,
            0.42, 0.22, 0.98, 0.42 * stab * pulse, 1.35)
        -- Bright cyan event horizon ring
        drawBillboard(pass, eye, anom.position.x, anom.position.y, anom.position.z,
            0.25, 0.90, 1.00, 0.72 * stab * pulse, 0.62)
        -- White-violet singularity pinch
        drawBillboard(pass, eye, anom.position.x, anom.position.y, anom.position.z,
            0.92, 0.85, 1.00, 0.95 * pulse, 0.24)

        -- Swirling accretion wisps
        for i = 1, 10 do
            local ang = t * (0.9 + (i % 3) * 0.25) + i * (math.pi * 2 / 10)
            local rad = 0.35 + (i % 3) * 0.22
            local wx = anom.position.x + math.cos(ang) * rad
            local wy = anom.position.y + math.sin(ang * 0.7 + i) * 0.18
            local wz = anom.position.z + math.sin(ang) * rad
            drawBillboard(pass, eye, wx, wy, wz,
                0.35 + (i % 2) * 0.35, 0.75, 1.00, 0.30 * stab, 0.32)
        end
    end
end

local function stabilityWord(remaining)
    local frac = remaining / BASE_LIFETIME
    if frac > 0.55 then return "Stable"
    elseif frac > 0.22 then return "Destabilizing"
    else return "Critical" end
end

local function addLabel(game, entity, text, color)
    if not game or not game.labeledEntities or not entity then return end
    game.labeledEntities[entity.id] = {
        entity = entity,
        name = text,
        color = color or { 0.62, 0.45, 1.00 },
        kind = "anomaly",
    }
end

local function removeLabel(game, entity)
    if not game or not game.labeledEntities or not entity then return end
    game.labeledEntities[entity.id] = nil
end

function UnstableAnomalies:reset()
    self:clear()
    self.persisted = {}
    self.currentSystemId = nil
end

function UnstableAnomalies:clear(game)
    for _, a in ipairs(self.anomalies) do
        if a.visualEntity and a.visualEntity:isValid() then
            Registry:destroyEntity(a.visualEntity, Enums.Registry.EntityDestroyMode.DestroyChildren)
        end
        if a.anchorEntity then
            removeLabel(game, a.anchorEntity)
            if a.anchorEntity:isValid() then
                Registry:destroyEntity(a.anchorEntity, Enums.Registry.EntityDestroyMode.DestroyChildren)
            end
        end
        a.visualEntity, a.anchorEntity = nil, nil
    end
    self.anomalies = {}
end

function UnstableAnomalies:syncPersisted(anom)
    self.persisted[anom.key] = {
        discovered = anom.discovered,
        remaining = anom.remaining,
        collapsed = anom.collapsed,
    }
end

function UnstableAnomalies:updateLabel(anom, game)
    if not anom.discovered or not anom.anchorEntity or anom.collapsed then return end
    local text = string.format("Unstable Anomaly -> %s (%s · %s)",
        anom.destName, anom.destHostilityName, stabilityWord(anom.remaining))
    addLabel(game, anom.anchorEntity, text, { 0.65, 0.48, 1.00 })
end

function UnstableAnomalies:discover(anom, game, silent)
    if not anom or anom.discovered or anom.collapsed then return end
    anom.discovered = true
    self:updateLabel(anom, game)
    self:syncPersisted(anom)
    if not silent and game then
        if Sfx and Sfx.play then Sfx.play("ui_confirm", 0.65) end
        ShipVoice.play("anomaly_detected")
        require("Modules.Progression.ProfessionTracks"):addXp("explorer", 25, game)
        game:notify(string.format("Unstable Anomaly discovered -> %s (%s space)",
            anom.destName, anom.destHostilityName), { 0.68, 0.50, 1.00 })
    end
end

--- Reveal the first undiscovered anomaly in this system (e.g. from Reverse Engineering data).
function UnstableAnomalies:revealOne(game)
    for _, a in ipairs(self.anomalies) do
        if not a.discovered and not a.collapsed then
            self:discover(a, game, true)
            return a
        end
    end
    return nil
end

--- Populate 1 (or 2 in Contested/Lawless) Unstable Anomaly in the current system,
--- preferring a shortcut linking opposite security tiers across the galaxy.
---@param game table
function UnstableAnomalies:enterSystem(game)
    self:clear(game)
    if not game or not game:isTravelGame() or not game.galaxy then return end
    local systems = game.galaxy.systems or {}
    if #systems < 2 then return end

    self.currentSystemId = game.currentSystemId or 1
    local curSys = systems[self.currentSystemId]
    local curH = curSys and curSys.hostility or 1
    local baseSeed = (curSys and curSys.seed or game.seed or 42) + 773191 + self.currentSystemId * 4993
    local rng = RNG.Create(baseSeed)

    -- Prefer linking Secure/Guarded (0..2) <-> Contested/Lawless (3..4)
    local preferred, fallback = {}, {}
    for id, sys in ipairs(systems) do
        if id ~= self.currentSystemId then
            local h = sys.hostility or 1
            local opposite = (curH <= 2 and h >= 3) or (curH >= 3 and h <= 2)
            if opposite then preferred[#preferred + 1] = id else fallback[#fallback + 1] = id end
        end
    end
    local pool = #preferred > 0 and preferred or fallback
    if #pool == 0 then return end

    local levels = Config.game.hostility.levels
    local count = curH >= 3 and 2 or 1
    local AU = 1.5e7

    for i = 1, math.min(count, #pool) do
        local destId = pool[rng:getInt(1, #pool)]
        local destSys = systems[destId]
        local destLevel = levels[destSys.hostility or 1] or levels[1]
        local r = AU * (1.4 + rng:getUniform() * 3.8)
        local ang = rng:getUniform() * math.pi * 2
        local y = (rng:getUniform() * 2 - 1) * AU * 0.14
        local pos = { x = math.cos(ang) * r, y = y, z = math.sin(ang) * r }
        local key = anomKey(self.currentSystemId, i)
        local saved = self.persisted[key]

        local entity = PhysicalEntity("UnstableAnomaly", baseSeed + i * 31, PhysicsComponents.RigidBody())
        local rb = RigidBody.CreateSphere()
        rb:setKinematic(true)
        rb:setCollidable(false)
        rb:setPos(Position(pos.x, pos.y, pos.z))
        rb:setScale(0.35)
        entity:get(PhysicsComponents.RigidBody):setRigidBody(rb)
        local tr = entity:get(PhysicsComponents.Transform)
        if tr then
            tr:setPos(Position(pos.x, pos.y, pos.z))
            tr:setScale(0.35)
        end

        ---@type UnstableAnomaly
        local anom = {
            id = i,
            key = key,
            seed = baseSeed + i * 31,
            position = pos,
            destId = destId,
            destName = destSys.name or ("System " .. destId),
            destHostilityName = destLevel.name or "Unknown",
            remaining = saved and saved.remaining or BASE_LIFETIME,
            discovered = saved and saved.discovered == true or false,
            collapsed = saved and saved.collapsed == true or false,
            anchorEntity = entity,
            anchorBody = rb,
            visualEntity = nil,
        }
        if anom.discovered and not anom.collapsed then
            self:updateLabel(anom, game)
        end
        self.anomalies[#self.anomalies + 1] = anom
    end
end

--- Return the discovered Unstable Anomaly within transitRange, or nil.
function UnstableAnomalies:inRange(shipPos)
    if not shipPos then return nil end
    for _, a in ipairs(self.anomalies) do
        if a.discovered and not a.collapsed and distance3(shipPos, a.position) <= TRANSIT_RANGE then
            return a
        end
    end
    return nil
end

--- Enter an Unstable Anomaly: jumps directly to its linked destination system!
function UnstableAnomalies:enter(game, anom)
    if not game or not anom or anom.collapsed then return false end
    local dest = game.galaxy and game.galaxy.systems and game.galaxy.systems[anom.destId]
    if not dest then return false end
    require("Modules.Progression.ProfessionTracks"):addXp("explorer", 30, game)
    if Sfx and Sfx.play then Sfx.play("ui_confirm", 0.75) end
    local syntheticGate = {
        destination = { id = anom.destId, name = dest.name },
        position = anom.position,
        entity = anom.anchorEntity,
    }
    game:startJump(syntheticGate, true)
    return true
end

function UnstableAnomalies:update(game, dt)
    if not game or not game:isTravelGame() or #self.anomalies == 0 then return end
    self.clock = self.clock + (dt or 0)
    local shipPos = game:shipPosition()
    if not shipPos then return end

    for _, a in ipairs(self.anomalies) do
        if not a.collapsed then
            a.remaining = a.remaining - dt
            if a.remaining <= 0 then
                a.collapsed = true
                removeLabel(game, a.anchorEntity)
                if a.visualEntity and a.visualEntity:isValid() then
                    Registry:destroyEntity(a.visualEntity, Enums.Registry.EntityDestroyMode.DestroyChildren)
                    a.visualEntity = nil
                end
                self:syncPersisted(a)
                if a.discovered then
                    game:notify("Unstable Anomaly to " .. a.destName .. " has collapsed.", { 0.75, 0.55, 0.95 })
                    ShipVoice.play("anomaly_collapsed")
                end
            end
        end
    end

    self.scanTimer = self.scanTimer - dt
    if self.scanTimer > 0 then return end
    self.scanTimer = 0.35

    local identifyAt = IDENTIFY_RANGE * game:fitStat("scanRange", 1)
    for _, a in ipairs(self.anomalies) do
        if not a.collapsed then
            local d = distance3(shipPos, a.position)
            if not a.discovered and d <= identifyAt then
                self:discover(a, game, false)
            end
            if d <= STREAM_RANGE and not (a.visualEntity and a.visualEntity:isValid()) then
                local ve = PhysicalEntity("UnstableAnomalyVisual", a.seed + 9000,
                    RenderingComponents.PointLight(Color(0.55, 0.40, 1.0, 1.0), 3.0, 4.0),
                    RenderingComponents.Render(makeVortexRenderer(a)))
                local tr = ve:get(PhysicsComponents.Transform)
                if tr then tr:setPos(Position(a.position.x, a.position.y, a.position.z)) end
                a.visualEntity = ve
            elseif d > STREAM_RANGE * 1.4 and a.visualEntity and a.visualEntity:isValid() then
                Registry:destroyEntity(a.visualEntity, Enums.Registry.EntityDestroyMode.DestroyChildren)
                a.visualEntity = nil
            end
        end
    end
end

function UnstableAnomalies:mapEntries(game)
    local out = {}
    if not game or #self.anomalies == 0 then return out end
    local here = game:shipPosition()
    if not here then return out end
    local scan = game:fitStat("scanRange", 1)
    local reach = game:fitStat("signatureRange", 1)
    local accuracy = math.max(0.1, game:fitStat("signatureAccuracy", 1))
    local sCfg = Config.game.sensors
    local bucket = math.floor((game.simTime or 0) / sCfg.refresh)

    for _, a in ipairs(self.anomalies) do
        if not a.collapsed and a.anchorEntity and a.anchorEntity:isValid() then
            local d = distance3(here, a.position)
            if a.discovered then
                out[#out + 1] = {
                    entity = a.anchorEntity,
                    position = a.position,
                    label = "Anomaly -> " .. a.destName,
                    color = { 0.65, 0.48, 1.00 },
                    anomaly = true,
                    discovered = true,
                }
            elseif d <= DETECT_RANGE * scan * reach then
                local noise = math.min(d * sCfg.noiseShare * 0.7, sCfg.maxNoise) / accuracy
                local function jitter(ch)
                    local v = math.sin(a.seed * 12.9898 + bucket * 78.233 + ch * 37.719) * 43758.5453
                    return (v - math.floor(v)) * 2 - 1
                end
                out[#out + 1] = {
                    entity = a.anchorEntity,
                    position = a.position,
                    signature = true,
                    anomaly = true,
                    resourceZone = true,
                    label = "Unstable Anomaly Signal",
                    color = { 0.65, 0.48, 1.00 },
                    offset = { x = jitter(1) * noise, y = jitter(2) * noise * 0.3, z = jitter(3) * noise },
                }
            end
        end
    end
    return out
end

function UnstableAnomalies:overviewEntries(shipPos)
    local out = {}
    if not shipPos then return out end
    for _, a in ipairs(self.anomalies) do
        if a.discovered and not a.collapsed and a.anchorEntity and a.anchorEntity:isValid() then
            local d = distance3(shipPos, a.position)
            out[#out + 1] = {
                entity = a.anchorEntity,
                name = string.format("Unstable Anomaly -> %s", a.destName),
                kind = "Wormhole",
                category = "gate",
                distance = math.max(0, d - 0.35),
                radius = 0.35,
                color = { 0.65, 0.48, 1.00 },
                anomaly = a,
            }
        end
    end
    return out
end

function UnstableAnomalies:save()
    local out = {}
    for k, v in pairs(self.persisted) do
        out[k] = { discovered = v.discovered == true, remaining = v.remaining, collapsed = v.collapsed == true }
    end
    return out
end

function UnstableAnomalies:restore(data)
    self.persisted = {}
    if type(data) ~= "table" then return end
    for k, v in pairs(data) do
        if type(v) == "table" then
            self.persisted[k] = { discovered = v.discovered == true, remaining = v.remaining, collapsed = v.collapsed == true }
        end
    end
end

return UnstableAnomalies
