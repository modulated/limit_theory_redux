---Projectile movement, guidance, collision, damage, lifetime.
---
---Runs after WeaponSystem:update in the tick order owned by the host
---state's Sim handler (see AIWeaponSystem.lua header).
local Registry = require("Core.ECS.Registry")
local CoreComponents = require("Modules.Core.Components")
local PhysicsComponents = require("Modules.Physics.Components")
local RenderingComponents = require("Modules.Rendering.Components")
local TurretHitModel = require("Modules.Constructs.Systems.TurretHitModel")
local WeaponClassData = require("Shared.Data.WeaponClassData")
local ConstructComponents
local function getConstructComponents()
    if not ConstructComponents then
        ConstructComponents = require("Modules.Constructs.Components")
    end
    return ConstructComponents
end

-- Reusable flat scratch buffers for per-step Targetable contact snapshots
-- (eliminates O(projectiles * targets) ECS/FFI lookups and per-frame table churn).
local snapId, snapEntity, snapPos, snapRadius, snapHealth = {}, {}, {}, {}, {}

---@class ProjectileSystem
---@overload fun(): ProjectileSystem
local ProjectileSystem = Class("ProjectileSystem", function() end)

local EPSILON = 0.000001

---@param startPosition Position|Vec3f
---@param endPosition Position|Vec3f
---@param center Position|Vec3f
---@param radius number
---@return table|nil
function ProjectileSystem:segmentSphereHit(startPosition, endPosition, center, radius)
    assert(startPosition and endPosition and center and radius >= 0)

    local dx = endPosition.x - startPosition.x
    local dy = endPosition.y - startPosition.y
    local dz = endPosition.z - startPosition.z
    local fx = startPosition.x - center.x
    local fy = startPosition.y - center.y
    local fz = startPosition.z - center.z

    local a = dx * dx + dy * dy + dz * dz
    local c = fx * fx + fy * fy + fz * fz - radius * radius

    if c <= 0 then
        return { t = 0, position = Position(startPosition.x, startPosition.y, startPosition.z) }
    end
    if a < EPSILON then
        return nil
    end

    local b = 2 * (fx * dx + fy * dy + fz * dz)
    local discriminant = b * b - 4 * a * c
    if discriminant < 0 then
        return nil
    end

    local root = math.sqrt(math.max(0, discriminant))
    local first = (-b - root) / (2 * a)
    local second = (-b + root) / (2 * a)
    local t = nil

    if first >= 0 and first <= 1 then
        t = first
    end
    if second >= 0 and second <= 1 and (not t or second < t) then
        t = second
    end
    if not t then
        return nil
    end

    -- Double precision, like the world positions
    return {
        t = t,
        position = Position(
            startPosition.x + dx * t,
            startPosition.y + dy * t,
            startPosition.z + dz * t
        )
    }
end

local function length(vector)
    return math.sqrt(vector.x * vector.x + vector.y * vector.y + vector.z * vector.z)
end

local function normalize(vector)
    local magnitude = length(vector)
    if magnitude < EPSILON then
        return Vec3f(0, 0, -1)
    end
    return Vec3f(vector.x / magnitude, vector.y / magnitude, vector.z / magnitude)
end

local function scale(vector, amount)
    return Vec3f(vector.x * amount, vector.y * amount, vector.z * amount)
end

local function dot(a, b)
    return a.x * b.x + a.y * b.y + a.z * b.z
end

local function cross(a, b)
    return Vec3f(
        a.y * b.z - a.z * b.y,
        a.z * b.x - a.x * b.z,
        a.x * b.y - a.y * b.x)
end

local function clamp(value, minimum, maximum)
    return math.max(minimum, math.min(maximum, value))
end

local function rotateDirection(current, desired, maximumAngle)
    maximumAngle = math.max(0, maximumAngle or 0)
    local cosine = clamp(dot(current, desired), -1, 1)
    local angle = math.acos(cosine)
    if angle <= maximumAngle or angle < EPSILON then
        return desired
    end

    local axis = cross(current, desired)
    local axisLength = length(axis)
    if axisLength < EPSILON then
        local basis = math.abs(current.x) < 0.8 and Vec3f(1, 0, 0) or Vec3f(0, 1, 0)
        axis = normalize(cross(current, basis))
    else
        axis = scale(axis, 1 / axisLength)
    end
    local cosineStep = math.cos(maximumAngle)
    local sineStep = math.sin(maximumAngle)
    return normalize(Vec3f(
        current.x * cosineStep + cross(axis, current).x * sineStep,
        current.y * cosineStep + cross(axis, current).y * sineStep,
        current.z * cosineStep + cross(axis, current).z * sineStep))
end

---@param component ProjectileComponent
---@param position Position|Vec3f
---@param dt number
function ProjectileSystem:updateGuidance(component, position, dt)
    local guidance = component.guidance
    local targetBody = component.targetBody
    local targetEntity = component.targetEntity
    component.guidanceState = component.guidanceState or {}
    if not guidance or not targetBody or not targetBody.getPos then
        return
    end
    if targetEntity and targetEntity.isValid and not targetEntity:isValid() then
        component.guidanceState.targetLost = true
        component.targetBody = nil
        component.targetEntity = nil
        return
    end
    if component.guidanceFuel and component.guidanceFuel <= 0 then
        component.guidanceState.fuelExpired = true
        return
    end

    local targetPosition = targetBody:getPos()
    local targetVelocity = targetBody.getVelocity and targetBody:getVelocity() or Vec3f()
    local seekerLead = guidance.seekerLeadTime or 0.35
    local desiredPosition = Position(
        targetPosition.x + targetVelocity.x * seekerLead,
        targetPosition.y + targetVelocity.y * seekerLead,
        targetPosition.z + targetVelocity.z * seekerLead)
    local desiredDirection = normalize(Vec3f(
        desiredPosition.x - position.x,
        desiredPosition.y - position.y,
        desiredPosition.z - position.z))
    local velocity = component:getVelocity()
    local speed = length(velocity)
    local currentDirection = normalize(velocity)
    local maximumTurnRate = guidance.maximumTurnRate or math.rad(45)
    local direction = rotateDirection(currentDirection, desiredDirection, maximumTurnRate * dt)
    local acceleration = guidance.maximumAcceleration or guidance.thrust or 0
    local maximumSpeed = guidance.maximumSpeed or (speed + acceleration * math.max(dt, 0.1))
    local newSpeed = math.min(maximumSpeed, speed + acceleration * dt)
    component:setVelocity(Vec3f(direction.x * newSpeed, direction.y * newSpeed, direction.z * newSpeed))
    if component.guidanceFuel then
        component.guidanceFuel = math.max(0, component.guidanceFuel - dt)
        if component.guidanceFuel <= 0 then
            component.guidanceState.fuelExpired = true
        end
    end
    component.guidanceState.targetPosition = desiredPosition
    component.guidanceState.direction = direction
    component.guidanceState.turnRate = math.min(maximumTurnRate,
        math.acos(clamp(dot(currentDirection, direction), -1, 1)) / math.max(dt, EPSILON))
end

---@param projectile table
---@return boolean
function ProjectileSystem:beginDissipation(projectile)
    if projectile.dissipating then
        return true
    end

    local component = projectile.component
    local duration = component and component.dissipationDuration or 0
    if duration <= 0 then
        return false
    end

    projectile.dissipating = true
    projectile.dissipationDuration = duration
    projectile.dissipationRemaining = duration
    projectile.lightBaseIntensity = projectile.lightBaseIntensity
        or (projectile.entity
            and projectile.entity:get(require("Modules.Rendering.Components").PointLight)
            and projectile.entity:get(require("Modules.Rendering.Components").PointLight):getIntensity())
        or projectile.lightIntensity

    if projectile.effect then
        projectile.effect.lifeMax = duration
        projectile.effect.life = duration
        projectile.effect.vel = Vec3f()
    end
    return true
end

---@param state table
---@param dt number
---@return boolean|nil false when there are no projectiles
function ProjectileSystem:update(state, dt)
    local projectileCount = #state.projectiles
    if projectileCount == 0 then return false end

    local constructComps = getConstructComponents()
    local snapCount = 0
    for entity, targetable in Registry:view(constructComps.Targetable) do
        if targetable:isEnabled() then
            local health = entity:get(CoreComponents.Health)
            if not health or not health:isDestroyed() then
                local rbComponent = entity:get(PhysicsComponents.RigidBody)
                local contactBody = rbComponent and rbComponent:getRigidBody()
                if rbComponent and contactBody then
                    snapCount = snapCount + 1
                    snapId[snapCount] = entity.id
                    snapEntity[snapCount] = entity
                    snapPos[snapCount] = contactBody:getPos()
                    snapRadius[snapCount] = rbComponent:getRadius() or 0
                    snapHealth[snapCount] = health
                end
            end
        end
    end

    local targetDestroyed = false
    for index = projectileCount, 1, -1 do
        local projectile = state.projectiles[index]
        local component = projectile.component

        if projectile.dissipating then
            projectile.dissipationRemaining = projectile.dissipationRemaining - dt
            local fraction = math.max(0,
                projectile.dissipationRemaining / projectile.dissipationDuration)
            if projectile.effect then
                projectile.effect.life = math.max(0, projectile.dissipationRemaining)
                projectile.effect.vel = Vec3f()
            end
            if projectile.entity then
                local pointLight = projectile.entity:get(RenderingComponents.PointLight)
                if pointLight then
                    pointLight:setIntensity((projectile.lightBaseIntensity or 0) * fraction)
                end
            end
            if projectile.dissipationRemaining <= 0 then
                state:removeProjectile(index)
            end
            goto continue
        end

        local body = projectile.body
        local startPosition = component.previousPosition or body:getPos()

        -- EVE-style RPG hit roll once per locked-target projectile: rolled hits
        -- track cleanly onto the target hull with quality-scaled damage; rolled
        -- misses streak visibly past.
        if component.targetEntity and component._rpgResolved == nil then
            local profile = WeaponClassData.forWeaponId(projectile.weaponId)
            local hit, mult = TurretHitModel.roll(component.sourceShip, component.targetEntity, component.range, 0.90, profile)
            component._rpgResolved = true
            component._rpgHit = hit
            component._rpgMult = mult
            require("HitProbe").roll(component, hit, TurretHitModel.hitChance(component.sourceShip, component.targetEntity, component.range, 0.90, profile))
        end
        if component._rpgHit and not component.guidance and component.targetBody and component.targetBody.getPos then
            local tPos = component.targetBody:getPos()
            local curVel = component:getVelocity()
            local spd = length(curVel)
            if spd > EPSILON then
                local toDir = normalize(Vec3f(
                    tPos.x - startPosition.x,
                    tPos.y - startPosition.y,
                    tPos.z - startPosition.z))
                local nextDir = rotateDirection(normalize(curVel), toDir, math.min(math.pi, 5.5 * dt))
                component:setVelocity(scale(nextDir, spd))
            end
        end

        self:updateGuidance(component, startPosition, dt)
        local velocity = component:getVelocity()
        local endPosition = Position(
            startPosition.x + velocity.x * dt,
            startPosition.y + velocity.y * dt,
            startPosition.z + velocity.z * dt)

        body:setPos(endPosition)
        component.previousPosition = endPosition

        local stepDx = endPosition.x - startPosition.x
        local stepDy = endPosition.y - startPosition.y
        local stepDz = endPosition.z - startPosition.z
        local stepDistance = math.sqrt(stepDx * stepDx + stepDy * stepDy + stepDz * stepDz)
        local effect = projectile.effect
        if effect then
            effect.pos = endPosition
            effect.vel = velocity
            if stepDistance > EPSILON then
                effect.dir = Vec3f(
                    stepDx / stepDistance,
                    stepDy / stepDistance,
                    stepDz / stepDistance)
            end
            projectile.pulseDistance = (projectile.pulseDistance or 0) + stepDistance
            effect.dist = projectile.pulseDistance
            effect.life = math.max(0, component.remainingLifetime)
        end

        -- Hit detection sweeps the per-step Targetable snapshot with AABB
        -- early-reject before exact segment-sphere intersection.
        local srcId = component.source and component.source.id
        local srcShipId = component.sourceShip and component.sourceShip.id
        local ownTargetId = component.targetEntity and component.targetEntity.id
        local guidance = component.guidance
        local proxRadius = guidance and guidance.proximityRadius
        local minX = startPosition.x < endPosition.x and startPosition.x or endPosition.x
        local maxX = startPosition.x > endPosition.x and startPosition.x or endPosition.x
        local minY = startPosition.y < endPosition.y and startPosition.y or endPosition.y
        local maxY = startPosition.y > endPosition.y and startPosition.y or endPosition.y
        local minZ = startPosition.z < endPosition.z and startPosition.z or endPosition.z
        local maxZ = startPosition.z > endPosition.z and startPosition.z or endPosition.z

        local bestHit, bestHitEntity, bestHitT = nil, nil, math.huge
        for ci = 1, snapCount do
            local cid = snapId[ci]
            if cid ~= srcId and cid ~= srcShipId then
                local health = snapHealth[ci]
                if not health or not health:isDestroyed() then
                    local contactRadius = snapRadius[ci]
                    local isOwnTarget = ownTargetId ~= nil and cid == ownTargetId
                    if isOwnTarget and component._rpgResolved and not component._rpgHit then
                        contactRadius = 0
                    elseif isOwnTarget and component._rpgHit then
                        if contactRadius < 0.24 then contactRadius = 0.24 end
                    end
                    if proxRadius and isOwnTarget and contactRadius < proxRadius then
                        contactRadius = proxRadius
                    end
                    if contactRadius > 0 then
                        local cp = snapPos[ci]
                        if cp.x + contactRadius >= minX and cp.x - contactRadius <= maxX
                            and cp.y + contactRadius >= minY and cp.y - contactRadius <= maxY
                            and cp.z + contactRadius >= minZ and cp.z - contactRadius <= maxZ
                        then
                            local hit = self:segmentSphereHit(
                                startPosition,
                                endPosition,
                                cp,
                                contactRadius)
                            if hit and (hit.t or 1) < bestHitT then
                                bestHit = hit
                                bestHitEntity = snapEntity[ci]
                                bestHitT = hit.t or 1
                            end
                        end
                    end
                end
            end
        end
        if bestHit then
            local hitPosition = bestHit.position
            body:setPos(Position(hitPosition.x, hitPosition.y, hitPosition.z))
            component.previousPosition = Position(
                hitPosition.x,
                hitPosition.y,
                hitPosition.z)
            if effect then
                local hitDistance = stepDistance * bestHitT
                projectile.pulseDistance = math.max(0,
                    (projectile.pulseDistance or 0) - stepDistance + hitDistance)
                effect.pos = Position(hitPosition.x, hitPosition.y, hitPosition.z)
                effect.dist = projectile.pulseDistance
            end
            -- Damage the contact actually struck; shields absorb first, armor mitigates hull.
            local impactHealth = bestHitEntity
                and bestHitEntity:get(CoreComponents.Health)
            if bestHitEntity and impactHealth then
                ---@cast impactHealth HealthComponent
                local profile = WeaponClassData.forWeaponId(projectile.weaponId)
                local defense = bestHitEntity:get(constructComps.Defense)
                local totalDamage = component:getDamage() * (component._rpgMult or 1.0)
                local hullDamage = totalDamage
                local absorbed = 0
                local wasAlive = not impactHealth:isDestroyed()
                if defense then
                    hullDamage, absorbed = defense:applyDamage(totalDamage, profile)
                end
                if hullDamage > 0 then
                    self:applyDamage(component, impactHealth, hullDamage)
                end
                require("HitProbe").damage(component, totalDamage, hullDamage, absorbed,
                    defense and defense:getCurrentShield(), defense and defense:getShieldRegen(),
                    impactHealth:getCurrentHealth())
                -- Who hit what, and whether this was the killing blow (CombatLog)
                if wasAlive and state.reportDamage then
                    state:reportDamage(bestHitEntity, totalDamage, hullDamage, impactHealth:isDestroyed(),
                        projectile.mountId)
                end
                -- Impact effect: shield shimmer vs hull strike,
                -- data-driven from the projectile visual.impact def.
                self:spawnImpactEffect(state, component.visual, hitPosition,
                    defense and absorbed > 0)
                state.lastImpact = {
                    shotSerial = projectile.shotSerial,
                    mountId = projectile.mountId,
                    position = hitPosition,
                }
                if impactHealth:isDestroyed() then
                    Log.Info("WeaponSystem projectile destroyed target entity "
                        .. tostring(bestHitEntity and bestHitEntity.id or "?"))
                end
                targetDestroyed = impactHealth:isDestroyed() or targetDestroyed
            end
            require("HitProbe").done(component, "HIT", bestHitEntity)
            if not self:beginDissipation(projectile) then
                state:removeProjectile(index)
            end
            goto continue
        end

        component.remainingLifetime = component.remainingLifetime - dt
        if component.remainingLifetime <= 0 then
            require("HitProbe").done(component, "EXPIRED", nil)
            if not self:beginDissipation(projectile) then
                state:removeProjectile(index)
            end
        end

        ::continue::
    end
    if targetDestroyed and state.onTargetDestroyed then
        state:onTargetDestroyed()
    end
end

---@param state table
---@param projectile table
---@param hit table
---@param deferTargetDestroyed boolean|nil
---@return boolean
function ProjectileSystem:applyImpact(state, projectile, hit, deferTargetDestroyed)
    assert(state and projectile and projectile.component and hit and hit.position)
    local component = projectile.component
    local target = component.targetEntity
    local health = target
        and target.isValid
        and target:isValid()
        and target:get(CoreComponents.Health)
    if not health or health:isDestroyed() then
        return false
    end
    local totalDamage = component:getDamage()
    local hullDamage = totalDamage
    local defense = target:get(getConstructComponents().Defense)
    if defense then
        hullDamage = defense:applyDamage(totalDamage)
    end
    if hullDamage > 0 and not self:applyDamage(component, health, hullDamage) then
        return false
    end
    if state.reportDamage then
        state:reportDamage(target, totalDamage, hullDamage, health:isDestroyed(),
            projectile.mountId)
    end

    state.lastImpact = {
        shotSerial = projectile.shotSerial,
        mountId = projectile.mountId,
        position = hit.position,
    }

    if health:isDestroyed() and not deferTargetDestroyed and state.onTargetDestroyed then
        state:onTargetDestroyed()
    end
    return true
end
---Spawn a transient impact light at the hit position. Effect data comes
---from the weapon's effect.visual.impact (hull vs shield variants).
---@param state table
---@param visual table Projectile/beam effect definition (visual.impact)
---@param position Position|Vec3f Hit position
---@param shieldUp boolean|nil True when the target's shield absorbed the hit
function ProjectileSystem:spawnImpactEffect(state, visual, position, shieldUp)
    local impact = visual and visual.impact
    self.impactDiagCount = (self.impactDiagCount or 0) + 1
    if self.impactDiagCount <= 5 then
        Log.Info(string.format(
            "impact diag %d: visual=%s impact=%s shieldUp=%s",
            self.impactDiagCount,
            tostring(visual ~= nil),
            tostring(impact ~= nil),
            tostring(shieldUp)))
    end
    if not impact then
        return
    end
    local preset = (shieldUp and impact.shield) or impact.hull
    if not preset then
        return
    end
    local ImpactEffectEntity =
        require("Modules.Constructs.Entities.ImpactEffectEntity")
    self.impactSerial = (self.impactSerial or 0) + 1
    local entity = ImpactEffectEntity(self.impactSerial, {
        position = Position(position.x, position.y, position.z),
        color = preset.color,
        intensity = preset.intensity,
        radius = preset.radius,
        duration = preset.duration,
    })
    state.lightEffects = state.lightEffects or {}
    table.insert(state.lightEffects, entity)
end


---@param projectile ProjectileComponent
---@param health HealthComponent
---@return boolean
---Apply damage to health. `amount` overrides the projectile's own damage
---(used when a shield absorbed part of the hit).
---@param amount number
function ProjectileSystem:applyDamage(projectile, health, amount)
    if not projectile or not health or health:isDestroyed() then
        return false
    end
    local damage = amount or projectile:getDamage()
    if damage <= 0 then
        return true
    end
    health:setCurrentHealth(health:getCurrentHealth() - damage)
    return true
end

return ProjectileSystem()
