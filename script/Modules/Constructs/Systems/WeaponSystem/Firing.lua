-- WeaponSystem submodule: Firing
-- Attached onto WeaponSystem by Modules/Constructs/Systems/WeaponSystem.lua.

---@param WeaponSystemClass WeaponSystem
---@param D WeaponSystemDeps
return function(WeaponSystemClass, D)
    -- Declared here so the methods below extend the class
    ---@class WeaponSystem
    local WeaponSystem = WeaponSystemClass
    local WeaponRegistry = D.WeaponRegistry
    local PointLightEffectEntity = D.PointLightEffectEntity
    local PhysicsComponents = D.PhysicsComponents
    local BeamAimHelper = D.BeamAimHelper
    local ROOT_EPSILON = D.ROOT_EPSILON

function WeaponSystem:updateFromTracking(state)
    local control = state.control
    local targetBody = state.weaponTargetBody or state.targetBody
    local trackingByMount = state.trackingByMount or {}
    local readyByMount = {}
    local weaponByMount = {}
    local sightCount = 0
    local sightReasons = { none = 0, source = 0, target = 0, other = 0, hull = 0 }
    local sightByMount = {}
    local sightReasonByMount = {}
    local readyCount = 0
    state.sightHitPosition = nil

    if not targetBody then
        self:releaseStateCapacitorReservation(state)
        state.readyByMount = {}
        state.sightCount = 0
        state.sightReasons = sightReasons
        state.sightByMount = {}
        state.sightReasonByMount = {}
        state.readyCount = 0
        state.sightHitPosition = nil
        state.targetPointByMount = {}
        state.lastTargetPoint = nil
        control.interShotGap = 0
        for _, mount in ipairs(state.turrets or {}) do
            mount.component.burstRemaining = 0
            mount.component.burstGap = 0
            mount.component.fireSolution = nil
            mount.component.aimPosition = nil
            mount.component.inRange = false
            mount.component.hasLineOfSight = false
            mount.component.ready = false
        end
        return
    end

    for _, mount in ipairs(state.turrets or {}) do
        local turret = mount.component
        local tracking = trackingByMount[mount.mountId] or {}
        local weapon = tracking.weapon or self:resolveWeapon(turret)
        assert(weapon, "unregistered weapon: " .. tostring(turret.weaponId))
        weaponByMount[mount.mountId] = weapon
        turret.burstGap = math.max(0, (turret.burstGap or 0) - (state.deltaTime or 0))
        turret.cooldown = math.max(0, (turret.cooldown or 0) - (state.deltaTime or 0))
        turret.shotGlow = math.max(0, (turret.shotGlow or 0) - (state.deltaTime or 0) * 4)

        local solution = tracking.solution
        local aimPosition = tracking.aimPosition or targetBody:getPos()
        local targetPoint = tracking.targetPoint or targetBody:getPos()
        local sourcePosition = tracking.sourcePosition or mount.body:getPos()
        local aim = tracking.aim
        local distance = math.sqrt(
            (sourcePosition.x - targetPoint.x) ^ 2
            + (sourcePosition.y - targetPoint.y) ^ 2
            + (sourcePosition.z - targetPoint.z) ^ 2)
        local inRange = distance <= weapon.range
        local hasSight = false
        local sightReason = solution and "none" or "no_solution" ---@type string
        local sightHitPosition
        if solution then
            -- LOS validates against THIS mount's engaged contact; role
            -- groups engaging different contacts don't block each other.
            local mountTargetBody = tracking.targetBody or targetBody
            hasSight, sightReason, sightHitPosition = self:hasLineOfSight(
                state.world,
                mount.body,
                mountTargetBody,
                sourcePosition,
                targetPoint,
                state.losObstacles)
        end
        if sightHitPosition and not state.sightHitPosition then
            state.sightHitPosition = sightHitPosition
        end
        if hasSight then
            sightCount = sightCount + 1
        end
        sightByMount[mount.mountId] = hasSight
        sightReasonByMount[mount.mountId] = sightReason
        if sightReasons[sightReason] ~= nil then
            sightReasons[sightReason] = sightReasons[sightReason] + 1
        end

        turret.fireSolution = solution
        turret.aimPosition = aimPosition
        turret.inRange = inRange
        turret.hasLineOfSight = hasSight
        turret.ready = aim ~= nil and aim.ready == true
        local burstReady = (turret.burstRemaining or 0) > 0
            and (turret.burstGap or 0) <= 0
        readyByMount[mount.mountId] = solution ~= nil
            and inRange
            and hasSight
            and turret.ready
            and (turret.cooldown <= 0 or burstReady)
            and ((turret.burstRemaining or 0) == 0 or (turret.burstGap or 0) <= 0)
        if readyByMount[mount.mountId] then
            readyCount = readyCount + 1
        end
    end

    state.readyByMount = readyByMount
    state.sightCount = sightCount
    state.sightReasons = sightReasons
    state.sightByMount = sightByMount
    state.sightReasonByMount = sightReasonByMount
    state.readyCount = readyCount

    local hasBurstPending = false
    for _, mount in ipairs(state.turrets or {}) do
        if (mount.component.burstRemaining or 0) > 0 then
            hasBurstPending = true
            break
        end
    end
    if not control.triggerHeld and not hasBurstPending then
        self:releaseStateCapacitorReservation(state)
        return
    end

    -- Trigger released with bursts still going: those bursts finish, nothing
    -- new starts (otherwise every new burst shot keeps the battery firing).
    local fireable = readyByMount
    if not control.triggerHeld then
        fireable = {}
        for mountId, ready in pairs(readyByMount) do
            local mount = state.turretsById[mountId]
            fireable[mountId] = ready and mount ~= nil and (mount.component.burstRemaining or 0) > 0
        end
    end

    -- Point-defense mounts bypass the shared battery cadence: each fires on
    -- its own cooldown as long as it holds a solution, so PD coverage is a
    -- continuous stream instead of one round-robin slot among all mounts.
    local pdShots = {}
    for _, mount in ipairs(state.turrets or {}) do
        local weapon = weaponByMount[mount.mountId]
        if weapon and weapon.combatRole == Enums.Weapon.CombatRole.PointDefense
            and fireable[mount.mountId]
            and (mount.component.cooldown or 0) <= 0
            and mount.component.fireSolution
        then
            table.insert(pdShots, mount.mountId)
        end
    end
    if #pdShots > 0 then
        local pdPlan = { shots = pdShots, nextIndex = control.sequenceIndex }
        if self:fundStateFirePlan(state, Enums.Weapon.FireMode.Volley, pdPlan, weaponByMount) then
            for _, mountId in ipairs(pdPlan.shots) do
                local mount = state.turretsById[mountId]
                local weapon = weaponByMount[mountId]
                if mount and mount.component.fireSolution then
                    control.shotSerial = control.shotSerial + 1
                    self:spawnFiringLight(state, mount, weapon, control.shotSerial)
                    mount.component.cooldown = weapon.cooldown
                    mount.component.shotGlow = 1
                    state:spawnProjectile(mount, mount.component.fireSolution, weapon, control.shotSerial)
                    -- Exclude this mount from the shared battery plan so it cannot
                    -- be fired twice in one update.
                    fireable[mountId] = nil
                end
            end
        end
    end

    if control.interShotGap > 0 then
        return
    end

    local order = control.mode == Enums.Weapon.FireMode.Sequence and control.sequence or state.mountIds
    local plan = self:planFire(control.mode, order, fireable, control.sequenceIndex)
    if not self:fundStateFirePlan(state, control.mode, plan, weaponByMount) then
        return
    end
    if #plan.shots == 0 then
        return
    end

    for _, mountId in ipairs(plan.shots) do
        local mount = state.turretsById[mountId]
        local weapon = weaponByMount[mountId]
        if mount and mount.component.fireSolution then
            control.shotSerial = control.shotSerial + 1
            self:spawnFiringLight(state, mount, weapon, control.shotSerial)
            mount.component.cooldown = weapon.cooldown
            mount.component.shotGlow = 1
            if weapon.effect.kind == Enums.Weapon.Effect.Beam then
                state:spawnBeam(mount, mount.component.fireSolution, weapon, control.shotSerial)
            elseif weapon.effect.kind == Enums.Weapon.Effect.Projectile then
                state:spawnProjectile(mount, mount.component.fireSolution, weapon, control.shotSerial)
            else
                error("unsupported weapon effect kind: " .. tostring(weapon.effect.kind))
            end
            self:advanceBurst(mount.component, weapon)
        end
    end

    control.sequenceIndex = plan.nextIndex
    control.interShotGap = weaponByMount[plan.shots[1]].interShotGap
    state.lastShotOrder = plan.shots
end

---@param state table
---@param mount table
---@param weapon WeaponDefinition
---@param shotSerial integer
---@return Entity|nil
function WeaponSystem:spawnFiringLight(state, mount, weapon, shotSerial)
    local presentation = WeaponRegistry:getPresentation(weapon)
    local firingLight = presentation and presentation.firingLight
    if not presentation or not firingLight or not mount or not mount.body then
        return nil
    end

    local origin = mount.body:getPos()
    local direction
    local aimPosition = mount.component and mount.component.aimPosition
    if aimPosition then
        local dx = aimPosition.x - origin.x
        local dy = aimPosition.y - origin.y
        local dz = aimPosition.z - origin.z
        local length = math.sqrt(dx * dx + dy * dy + dz * dz)
        if length > ROOT_EPSILON then
            direction = Vec3f(dx / length, dy / length, dz / length)
        end
    end
    if not direction and mount.entity then
        local rigidBodyComponent = mount.entity:get(PhysicsComponents.RigidBody)
        if rigidBodyComponent then
            direction = rigidBodyComponent:getForward()
        end
    end

    local muzzleOffset = math.max(0, firingLight.muzzleOffset or 0)
    local position = Position(origin.x, origin.y, origin.z)
    if direction then
        position = Position(
            origin.x + direction.x * muzzleOffset,
            origin.y + direction.y * muzzleOffset,
            origin.z + direction.z * muzzleOffset)
    end

    local entity = PointLightEffectEntity(shotSerial, {
        kind = "weapon_firing",
        position = position,
        pointLight = {
            color = firingLight.color or presentation.lightColor,
            radius = firingLight.radius,
            intensity = firingLight.intensity,
        },
        duration = firingLight.duration,
        fadeOutDuration = firingLight.fadeOutDuration,
    })
    state.lightEffects = state.lightEffects or {}
    table.insert(state.lightEffects, entity)
    return entity
end

---@param state table
---@param dt number
function WeaponSystem:update(state, dt)
    local control = state.control
    local targetBody = state.weaponTargetBody or state.targetBody
    if not control then
        return
    end

    control.interShotGap = math.max(0, (control.interShotGap or 0) - dt)
    if state.weaponCapacitor then
        self:rechargeCapacitors(state.weaponCapacitor, dt)
    end

    state.deltaTime = dt
    if state.weaponTrackingComponent then
        self:updateFromTracking(state)
        return
    end

    if not targetBody then
        self:releaseStateCapacitorReservation(state)
        state.readyByMount = {}
        state.sightCount = 0
        state.sightReasons = { none = 0, source = 0, target = 0, other = 0, hull = 0 }
        state.sightByMount = {}
        state.sightReasonByMount = {}
        state.readyCount = 0
        state.sightHitPosition = nil
        state.targetPointByMount = {}
        state.lastTargetPoint = nil
        control.interShotGap = 0
        for _, mount in ipairs(state.turrets or {}) do
            mount.component.burstRemaining = 0
            mount.component.burstGap = 0
            mount.component.fireSolution = nil
            mount.component.aimPosition = nil
            mount.component.inRange = false
            mount.component.hasLineOfSight = false
            mount.component.ready = false
        end
        return
    end

    local targetPosition = targetBody:getPos()
    local targetVelocity = state.targetVelocity or targetBody:getVelocity()
    state.targetPointTime = (state.targetPointTime or 0) + dt
    local targetPointByMount = {}
    local readyByMount = {}
    local weaponByMount = {}
    local sightCount = 0
    local sightReasons = { none = 0, source = 0, target = 0, other = 0, hull = 0 }
    local sightByMount = {}
    local sightReasonByMount = {}
    local readyCount = 0
    state.sightHitPosition = nil
    state.aimStep = (state.aimStep or 0) + 1
    state.beamSwayBasisByMount = state.beamSwayBasisByMount or {}
    local targetPointRng = RNG.Create(state.targetPointSeed or 0)
    local beamSwayRng = RNG.Create(state.beamSwaySeed or 0)
    assert(targetPointRng and beamSwayRng,
        "weapon system could not create deterministic target and sway RNG streams")

    for mountIndex, mount in ipairs(state.turrets) do
        local turret = mount.component
        local body = mount.body
        local weapon = self:resolveWeapon(turret)
        weaponByMount[mount.mountId] = weapon
        turret.cooldown = math.max(0, turret.cooldown - dt)
        -- How recently it fired (1 at the shot, fading out): the HUD's flash
        turret.shotGlow = math.max(0, (turret.shotGlow or 0) - dt * 4)

        local sourcePosition = body:getPos()
        local sourceVelocity = state.sourceVelocity and state:sourceVelocity(mount)
            or body:getVelocity()
        local effect = weapon.effect
        assert(effect, "ship weapon has no effect definition: " .. tostring(turret.weaponId))
        local targetPoint = targetPosition
        local targetPointLocal = nil
        if state.targetSurface then
            local toSourceX = sourcePosition.x - targetPosition.x
            local toSourceY = sourcePosition.y - targetPosition.y
            local toSourceZ = sourcePosition.z - targetPosition.z
            local toSourceLength = math.sqrt(
                toSourceX * toSourceX + toSourceY * toSourceY + toSourceZ * toSourceZ)
            local pointOptions = state.targetPointOptions or {}
            local sampledOptions = {
                motionAmplitude = pointOptions.motionAmplitude,
                motionFrequency = pointOptions.motionFrequency,
                minFacingDot = pointOptions.minFacingDot or 0.15,
            }
            if toSourceLength > ROOT_EPSILON then
                sampledOptions.viewDirection = Vec3f(
                    toSourceX / toSourceLength,
                    toSourceY / toSourceLength,
                    toSourceZ / toSourceLength)
            end
            local targetPointSample = self:sampleTargetPoint(
                state.targetSurface,
                targetPointRng:get64(),
                state.targetPointTime,
                sampledOptions)
            targetPoint = self:targetPointToWorld(targetPointSample, targetBody)
            targetPointLocal = Vec3f(
                targetPointSample.position.x,
                targetPointSample.position.y,
                targetPointSample.position.z)
            targetPointByMount[mount.mountId] = {
                position = targetPoint,
                triangleIndex = targetPointSample.triangleIndex,
                normal = targetPointSample.normal,
            }
        end
        local parentRotation = mount.parentBody and mount.parentBody:getRot() or Quat.Identity()
        local mountRotation = parentRotation * turret:getLocalRotation()
        local beamSwayPhase = beamSwayRng:getUniform() * math.pi * 2
        local beamSwayBasis
        if effect.kind == Enums.Weapon.Effect.Beam then
            beamSwayBasis = BeamAimHelper.getBasis(
                sourcePosition,
                targetPoint,
                state.beamSwayBasisByMount[mount.mountId])
            state.beamSwayBasisByMount[mount.mountId] = beamSwayBasis
        end
        local solution
        if effect.kind == Enums.Weapon.Effect.Beam then
            solution = {
                time = 0,
                position = targetPoint,
                targetPoint = targetPoint,
                targetPointLocal = targetPointLocal,
                swayPhase = beamSwayPhase,
                swayTime = state.targetPointTime,
            }
        else
            solution = self:solveIntercept(
                sourcePosition,
                sourceVelocity,
                targetPoint,
                targetVelocity,
                effect.speed,
                weapon.intercept and weapon.intercept.maxPredictionTime)
        end

        local aimPosition = solution and solution.position or targetPosition
        if solution then
            local accuracySeed = effect.kind == Enums.Weapon.Effect.Beam
                and mountIndex
                or state.aimStep * 17 + mountIndex
            local accurateAim = self:applyAccuracy(
                sourcePosition,
                solution.position,
                weapon,
                accuracySeed)
            if effect.kind == Enums.Weapon.Effect.Beam then
                accurateAim.position = BeamAimHelper.computeEndpoint(
                    sourcePosition,
                    targetPoint,
                    effect,
                    state.targetPointTime,
                    beamSwayPhase,
                    accurateAim.angles,
                    beamSwayBasis)
            end
            solution = {
                time = solution.time,
                position = accurateAim.position,
                aimOffset = accurateAim.offset,
                aimAngles = accurateAim.angles,
                targetPoint = targetPoint,
                targetPointLocal = targetPointLocal,
                swayPhase = beamSwayPhase,
                swayTime = state.targetPointTime,
                swayBasis = beamSwayBasis,
            }
            aimPosition = solution.position
        end
        local aim = self:aimTurret(
            turret,
            sourcePosition,
            aimPosition,
            dt,
            weapon,
            mountRotation)
        local turretRotation = Quat.FromEuler(aim.yaw, aim.pitch, 0)
        body:setRot(mountRotation * turretRotation)

        local distance = math.sqrt(
            (sourcePosition.x - aimPosition.x) ^ 2
            + (sourcePosition.y - aimPosition.y) ^ 2
            + (sourcePosition.z - aimPosition.z) ^ 2)
        local inRange = distance <= weapon.range
        local hasSight = false
        local sightReason = solution and "none" or "no_solution" ---@type string
        local sightHitPosition = nil
        if solution ~= nil then
            hasSight, sightReason, sightHitPosition = self:hasLineOfSight(
                state.world,
                body,
                targetBody,
                sourcePosition,
                targetPoint,
                state.losObstacles)
        end
        if not sightReason then
            sightReason = solution and "none" or "no_solution"
        end
        if sightHitPosition and not state.sightHitPosition then
            state.sightHitPosition = sightHitPosition
        end

        if hasSight then
            sightCount = sightCount + 1
        end
        sightByMount[mount.mountId] = hasSight
        sightReasonByMount[mount.mountId] = sightReason
        if sightReasons[sightReason] ~= nil then
            sightReasons[sightReason] = sightReasons[sightReason] + 1
        end

        turret.fireSolution = solution
        turret.aimPosition = aimPosition
        turret.inRange = inRange
        turret.hasLineOfSight = hasSight
        readyByMount[mount.mountId] = solution ~= nil
            and inRange
            and hasSight
            and aim.ready
            and turret.cooldown <= 0
        if readyByMount[mount.mountId] then
            readyCount = readyCount + 1
        end
    end

    state.readyByMount = readyByMount
    state.sightCount = sightCount
    state.sightReasons = sightReasons
    state.sightByMount = sightByMount
    state.sightReasonByMount = sightReasonByMount
    state.targetPointByMount = targetPointByMount
    local firstMountId = state.mountIds and state.mountIds[1]
    state.lastTargetPoint = firstMountId and targetPointByMount[firstMountId] or nil
    state.readyCount = readyCount

    if not control.triggerHeld then
        self:releaseStateCapacitorReservation(state)
        return
    end
    if control.interShotGap > 0 then
        return
    end

    local order = control.mode == Enums.Weapon.FireMode.Sequence and control.sequence or state.mountIds
    local plan = self:planFire(control.mode, order, readyByMount, control.sequenceIndex)
    if not self:fundStateFirePlan(state, control.mode, plan, weaponByMount) then
        return
    end
    if #plan.shots == 0 then
        return
    end

    for _, mountId in ipairs(plan.shots) do
        local mount = state.turretsById[mountId]
        local weapon = weaponByMount[mountId]
        if mount and mount.component.fireSolution then
            control.shotSerial = control.shotSerial + 1
            self:spawnFiringLight(state, mount, weapon, control.shotSerial)
            mount.component.cooldown = weapon.cooldown
            mount.component.shotGlow = 1
            if weapon.effect.kind == Enums.Weapon.Effect.Beam then
                state:spawnBeam(mount, mount.component.fireSolution, weapon, control.shotSerial)
            elseif weapon.effect.kind == Enums.Weapon.Effect.Projectile then
                state:spawnProjectile(mount, mount.component.fireSolution, weapon, control.shotSerial)
            else
                error("unsupported weapon effect kind: " .. tostring(weapon.effect.kind))
            end
        end
    end

    control.sequenceIndex = plan.nextIndex
    control.interShotGap = weaponByMount[plan.shots[1]].interShotGap
    state.lastShotOrder = plan.shots
end
end
