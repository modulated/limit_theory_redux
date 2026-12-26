-- Meridian domain controller: SalvageAndZones
-- Attached onto the Meridian state table by script/States/App/Meridian.lua.

---@param MeridianClass Meridian
---@param D MeridianDeps
return function(MeridianClass, D)
    -- Declared here so the methods below extend the class
    ---@class (exact) Meridian
    local Meridian = MeridianClass
    local HarvestState = D.HarvestState
    local FeedbackCue = D.FeedbackCue
    local PhysicsComponents = D.PhysicsComponents
    local ConstructComponents = D.ConstructComponents
    local MiningBeam = D.MiningBeam
    local SalvageSites = D.SalvageSites
    local ResourceZones = D.ResourceZones
    local Rifts = require("Modules.Exploration.Managers.Rifts")
    local MiningClaims = require("Modules.Economy.Managers.MiningClaims")
    local Copy = require("Shared.Copy")

------------------------------------------------------------------------------
-- Salvaging (Modules/Exploration/Managers/SalvageSites.lua)
------------------------------------------------------------------------------

--- The Tractor Beam on a mount (the given one, or the first), or nil.
---@param mountId string|nil
---@return FittingDefinition|nil def, string|nil mountId
function Meridian:salvageMount(mountId)
    local loadout = self.playerShip and self.playerShip:isValid()
        and self.playerShip:get(ConstructComponents.Loadout)
    if not loadout then return nil end
    ---@type string[]
    local ids = {}
    for id in pairs(loadout.weapons or {}) do ids[#ids + 1] = id end
    table.sort(ids)
    for _, id in ipairs(ids) do
        if not mountId or id == mountId then
            local def = loadout:getWeapon(id)
            if def and def.tool and def.tool.kind == "salvage" then return def, id end
        end
    end
    return nil
end

--- How long one salvage cycle takes with this Tractor Beam and fit.
---@param def FittingDefinition
---@return number seconds
function Meridian:salvageCycle(def)
    return def.tool.cycle / self:toolRate("salvage")
end

--- Target a salvageable wreck/hulk (from Overview or world).
---@param entity Entity
---@param name string|nil
function Meridian:targetSalvage(entity, name)
    local hulk = SalvageSites:hulkInfoFor(entity)
    if not hulk then return end
    if not self:addTarget({ entity = entity, kind = "salvage", hulk = hulk,
        name = name or (hulk.site and hulk.site.archetypeLabel .. " Wreck" or "Salvage Hulk") }) then return end
    self.salvageTarget = hulk
    local inReach = SalvageSites:hulkInReach(self:shipPosition(), hulk, self:fitStat("scanRange", 1))
    self:notify(string.format("Wreck targeted: %s (%s)%s",
        name or "Salvage Hulk", Copy.plural(hulk.charges, "charge"),
        inReach and "" or "  ·  out of salvager reach"),
        { 0.30, 0.92, 0.85 })
end

--- Find a tractorable loot/jettisoned cargo canister within reach (prefers the
--- currently selected Overview entry if it is a canister).
---@param shipPos Position|nil
---@param scan number
---@return LootCanister|nil canister
local function findTractorCanister(shipPos, scan)
    local LootSystem = require("Modules.Economy.Systems.LootSystem")
    local canisters = LootSystem.canisters or {}
    if #canisters == 0 or not shipPos then return nil end
    local reach = (require("Shared.Data.ExplorationData").salvage().salvageRange or 0.6) * math.max(1, scan or 1) * 2.5
    local reachSq = reach * reach
    local sel = require("Modules.Navigation.Systems.SystemOverview").selected
    local best, bestD2 = nil, reachSq
    for _, c in ipairs(canisters) do
        if not c.empty and c.entity and c.entity:isValid() and c.body then
            local p = c.body:getPos()
            local dx, dy, dz = p.x - shipPos.x, p.y - shipPos.y, p.z - shipPos.z
            local d2 = dx * dx + dy * dy + dz * dz
            if d2 <= reachSq then
                if sel and c.entity == sel then return c end
                if d2 < bestD2 then best, bestD2 = c, d2 end
            end
        end
    end
    return best
end

--- Start or stop the Tractor Beam on the given mount (action bar slot).
---@param mountId string|nil
function Meridian:toggleSalvage(mountId)
    if self:isSalvaging() then
        local isCanister = self:harvestState() == HarvestState.SalvageCanister
        self:stopSalvage(isCanister and "Tractor beam disengaged." or "Salvaging stopped.")
        return
    end
    if self.docked then
        self:blocked("Undock first.")
        return
    end
    local def, beamMount = self:salvageMount(mountId)
    if not def then
        self:blocked("No salvager fitted: a Tractor Beam goes on a mount.")
        return
    end
    mountId = beamMount
    local shipPos = self:shipPosition()
    local scan = self:fitStat("scanRange", 1)

    -- If a jettisoned cargo / loot canister is explicitly selected in Overview, tractor it first
    local sel = require("Modules.Navigation.Systems.SystemOverview").selected
    local selCanister = nil
    if sel and sel:isValid() then
        local c = findTractorCanister(shipPos, scan)
        if c and c.entity == sel then selCanister = c end
    end

    if selCanister then
        if not self:beginHarvestState(HarvestState.SalvageCanister, {
            mountId = mountId,
            canister = selCanister,
            progress = 0,
        }, "tractor canister started") then
            return
        end
        selCanister.pickupDelay = 0
        MiningBeam:start(self.playerShip, selCanister.entity, function()
            return self:mountPosition(mountId)
        end, "salvage")
        return
    end

    ---@type SalvageHulk|nil
    local hulk = self.salvageTarget
    if hulk and (not hulk.entity or not hulk.entity:isValid() or hulk.charges < 1) then
        if hulk.entity then self:releaseTarget(hulk.entity, true) end
        self.salvageTarget = nil
        hulk = nil
    end
    if hulk and not SalvageSites:hulkInReach(shipPos, hulk, scan) then
        self:blocked("Targeted wreck is out of salvager reach: approach closer.")
        return
    end
    hulk = hulk or SalvageSites:nearestHulk(shipPos, scan)
    if hulk then
        if not self:beginHarvestState(HarvestState.SalvageWreck, {
            mountId = mountId,
            hulk = hulk,
            progress = 0,
        }, "salvage wreck started") then
            return
        end
        MiningBeam:start(self.playerShip, hulk.entity, function()
            return self:mountPosition(mountId)
        end, "salvage")
        FeedbackCue.emit("salvage_engage")
        return
    end

    -- Fallback: tractor-pull the nearest jettisoned cargo / loot canister in reach
    local canister = findTractorCanister(shipPos, scan)
    if canister then
        if not self:beginHarvestState(HarvestState.SalvageCanister, {
            mountId = mountId,
            canister = canister,
            progress = 0,
        }, "tractor canister started") then
            return
        end
        canister.pickupDelay = 0
        MiningBeam:start(self.playerShip, canister.entity, function()
            return self:mountPosition(mountId)
        end, "salvage")
        FeedbackCue.emit("salvage_engage")
        return
    end

    self:blocked("No salvageable wreck or cargo canister in reach.")
end

--- Stop the Tractor Beam.
---@param why string|nil
---@param color number[]|nil
function Meridian:stopSalvage(why, color)
    if not self:isSalvaging() then return end
    self:stopAllHarvesting({ why = why, color = color })
end

--- Each frame: advance active Tractor Beam cycle and update SalvageSites.
---@param dt number
function Meridian:updateSalvage(dt)
    if not self:isTravelGame() then return end
    SalvageSites:update(self, dt)
    if self:shouldAbortHarvesting() then
        if self:isSalvaging() then self:stopAllHarvesting() end
        return
    end
    local state = self:harvestState()
    if state ~= HarvestState.SalvageWreck and state ~= HarvestState.SalvageCanister then return end
    local job = self._harvestJob
    if not job then return end
    MiningBeam:update(dt)
    local def = self:salvageMount(job.mountId)
    if not def then
        self:stopSalvage("The tractor beam is gone.")
        return
    end

    -- Cargo canister tractor-pull mode: reel the canister smoothly toward the ship
    if state == HarvestState.SalvageCanister then
        local c = job.canister
        if not c or c.empty or not c.entity or not c.entity:isValid() or not c.body then
            self:stopSalvage(nil)
            return
        end
        local shipPos = self:shipPosition()
        if not shipPos then self:stopSalvage() return end
        local p = c.body:getPos()
        local dx, dy, dz = shipPos.x - p.x, shipPos.y - p.y, shipPos.z - p.z
        local dist = math.sqrt(dx * dx + dy * dy + dz * dz)
        local maxReach = (require("Shared.Data.ExplorationData").salvage().salvageRange or 0.6)
            * math.max(1, self:fitStat("scanRange", 1)) * 2.75
        if dist > maxReach then
            self:stopSalvage("Tractor beam lost lock: canister out of reach.")
            return
        end
        if dist > 0.005 then
            local pullSpeed = 0.24
            local step = math.min(dist * 0.9, pullSpeed * dt)
            local f = step / dist
            local np = Position(p.x + dx * f, p.y + dy * f, p.z + dz * f)
            c.body:setPos(np)
            local tr = c.entity:get(PhysicsComponents.Transform)
            if tr then tr:setPos(np) end
        end
        job.progress = ((job.progress or 0) + dt) % 1.0
        return
    end

    local hulk = job.hulk
    if not hulk or not hulk.entity or not hulk.entity:isValid() or hulk.charges < 1 then
        self:stopSalvage("Salvaging complete: wreck stripped clean.")
        return
    end
    if not SalvageSites:hulkInReach(self:shipPosition(), hulk, self:fitStat("scanRange", 1)) then
        self:stopSalvage("Salvaging stopped: wreck out of reach.")
        return
    end
    local cycle = self:salvageCycle(def)
    local progress = (job.progress or 0) + dt
    job.progress = progress
    if progress < cycle then return end
    job.progress = 0
    local before = hulk.charges
    SalvageSites:salvageCycle(self, hulk, def.tool.units or 1)
    local extracted = math.max(0, before - hulk.charges)
    job.gained = (job.gained or 0) + extracted
    if extracted > 0 then
        FeedbackCue.emit("salvage_cycle")
        require("Modules.Constructs.Systems.ModuleTraits").onSalvage(self.playerShip, extracted)
    end
    if hulk.charges < 1 then
        self:stopSalvage("Wreck stripped clean.", { 0.45, 0.95, 0.65 })
    end
end

------------------------------------------------------------------------------
-- Gas scooping, radiation collection (ResourceZones.lua) & rifts (Rifts.lua)
------------------------------------------------------------------------------

---@param kind string
---@param mountId string?
---@return FittingDefinition|nil, string|nil
function Meridian:toolMountOfKind(kind, mountId)
    local loadout = self.playerShip and self.playerShip:isValid()
        and self.playerShip:get(ConstructComponents.Loadout)
    if not loadout then return nil end
    ---@type string[]
    local ids = {}
    for id in pairs(loadout.weapons or {}) do ids[#ids + 1] = id end
    table.sort(ids)
    for _, id in ipairs(ids) do
        if not mountId or id == mountId then
            local def = loadout:getWeapon(id)
            if def and def.tool and def.tool.kind == kind then return def, id end
        end
    end
    return nil
end

---@param mountId string?
function Meridian:toggleScoop(mountId)
    local def, id = self:toolMountOfKind("scoop", mountId)
    local label = (def and def.displayName) or "Nebula Siphon"
    if self:isScooping() then
        self:stopScoop(label .. " disengaged.")
        return
    end
    if self.docked then
        self:blocked("Undock first.")
        return
    end
    if not def then
        self:blocked("No Nebula Siphon fitted.")
        return
    end
    local zone = ResourceZones:activeGasZone(self:shipPosition())
    if not zone then
        self:blocked("Fly into a gas cloud to run the " .. label .. ".")
        return
    end
    if not self:beginHarvestState(HarvestState.Scoop, {
        mountId = id,
        zone = zone,
        progress = 0,
        label = label,
    }, "scoop started") then
        return
    end
    FeedbackCue.emit("scoop_engage")
    self:notify(string.format("%s active in %s (%s): drift/orbit for faster intake.",
        label, zone.name, zone.primaryItem), zone.color)
end

---@param why string?
---@param color ColorLike|nil
function Meridian:stopScoop(why, color)
    if not self:isScooping() then return end
    self:stopAllHarvesting({ why = why, color = color })
end

---@param mountId string?
function Meridian:toggleCollector(mountId)
    local def, id = self:toolMountOfKind("collector", mountId)
    local label = (def and def.displayName) or "Sunwell Collector"
    if self:isCollecting() then
        self:stopCollector(label .. " disengaged.")
        return
    end
    if self.docked then
        self:blocked("Undock first.")
        return
    end
    if not def then
        self:blocked("No Sunwell Collector fitted.")
        return
    end
    local zone = ResourceZones:activeRadiationZone(self:shipPosition())
    if not zone then
        self:blocked("Fly into a pulsar or radiation zone to run the " .. label .. ".")
        return
    end
    if not self:beginHarvestState(HarvestState.Collector, {
        mountId = id,
        zone = zone,
        progress = 0,
        label = label,
    }, "collector started") then
        return
    end
    FeedbackCue.emit("collector_engage")
    self:notify(string.format("%s running in %s: it wears down your shields.", label, zone.name), zone.color)
end

---@param why string?
---@param color ColorLike|nil
function Meridian:stopCollector(why, color)
    if not self:isCollecting() then return end
    self:stopAllHarvesting({ why = why, color = color })
end

--- Start or stop raking the rift the ship is at, or with `reverse` closing
--- it.
---@param mountId string?
---@param reverse boolean|nil
function Meridian:toggleHarrow(mountId, reverse)
    local def, id = self:toolMountOfKind("harrow", mountId)
    local label = (def and def.displayName) or "Rift Harrow"
    local job = self:harrowJobInfo()
    if job and (job.reverse == true) == (reverse == true) then
        self:stopAllHarvesting({ why = label .. " lifted clear." })
        return
    end
    if self.docked then
        self:blocked("Undock first.")
        return
    end
    if not def then
        self:blocked("No Rift Harrow fitted.")
        return
    end
    local zone = Rifts.at(self:shipPosition())
    if not zone then
        self:blocked("Fly up to a rift to use the " .. label .. ".")
        return
    end
    if not self:beginHarvestState(HarvestState.Harrow, {
        mountId = id,
        zone = zone,
        progress = 0,
        label = label,
        reverse = reverse == true,
    }, reverse and "harrow reversed" or "harrow started") then
        return
    end
    FeedbackCue.emit("harrow_engage")
    self:notify(reverse and string.format("%s in reverse: closing %s.", label, zone.name)
        or string.format("%s raking %s. The closer to the tear, the more it brings in, and the more it stirs.",
            label, zone.name), zone.color)
end

--- A step of the running harrow.
---@param job HarvestJob
---@param dt number
function Meridian:updateHarrow(job, dt)
    local def = self:toolMountOfKind("harrow", job.mountId)
    local label = (def and def.displayName) or job.label or "Rift Harrow"
    local zone, depth = Rifts.at(self:shipPosition())
    if not def then
        self:stopAllHarvesting({ why = label .. " removed." })
        return
    elseif not zone then
        self:stopAllHarvesting({ why = label .. " stopped: too far from the rift." })
        return
    end
    job.zone = zone
    ---@type number
    local cycle = job.reverse and Rifts.closeTime(zone)
        or (def.tool.cycle or 1) / self:toolRate("harrow")
    job.cycle = cycle
    job.progress = (job.progress or 0) + dt
    if job.progress < cycle then return end
    job.progress = 0
    if job.reverse then
        Rifts.close(self, zone)
        self:stopAllHarvesting()
        return
    end
    local ok, took = Rifts.rake(self, zone, def.tool, depth)
    job.gained = (job.gained or 0) + took
    if took > 0 then FeedbackCue.emit("harrow_cycle") end
    if not ok then self:stopAllHarvesting() end
end

---@param dt number
function Meridian:updateResourceHarvesting(dt)
    if not self:isTravelGame() then return end
    ResourceZones:update(self, dt)
    Rifts.update(self, dt)
    require("Modules.Exploration.Managers.OreTurning"):update(self, dt)
    MiningClaims:update(self, dt)
    require("Modules.Exploration.Managers.UnstableAnomalies"):update(self, dt)
    require("Modules.Exploration.Managers.Landmarks"):update(self, dt)
    -- Too close to the star burns
    require("Modules.Exploration.Managers.StarHazard"):update(self, dt)
    if self:shouldAbortHarvesting() then
        if self:isScooping() or self:isCollecting() or self:harrowJobInfo() then
            self:stopAllHarvesting()
        end
        return
    end
    local state = self:harvestState()
    local job = self._harvestJob
    if not job then return end
    local shipPos = self:shipPosition()
    local rate = self:toolRate(state == HarvestState.Scoop and "scoop" or "collector")

    if state == HarvestState.Harrow then
        self:updateHarrow(job, dt)
    -- Nebula Siphon job
    elseif state == HarvestState.Scoop then
        local def = self:toolMountOfKind("scoop", job.mountId)
        local label = (def and def.displayName) or job.label or "Nebula Siphon"
        local zone = ResourceZones:activeGasZone(shipPos)
        if not def then
            self:stopScoop(label .. " removed.")
        elseif not zone then
            self:stopScoop(label .. " stopped: left gas cloud.")
        else
            job.zone = zone
            zone.harvestPulse = math.max(zone.harvestPulse or 0, 0.50)
            -- Flying/orbiting inside the cloud boosts ram-scoop intake speed
            local rbCmp = self.playerShip and self.playerShip:get(PhysicsComponents.RigidBody)
            local body = rbCmp and rbCmp:getRigidBody()
            local vel = body and body:getVelocity()
            local speed = vel and math.sqrt(vel.x * vel.x + vel.y * vel.y + vel.z * vel.z) or 0
            local moveBonus = require("Shared.Data.ExplorationData").zones().gas.moveSpeedBonus or 0.45
            local moveMult = 1 + math.min(1, speed / 0.12) * moveBonus
            ---@type number
            local cycle = (def.tool.cycle or 1) / (rate * moveMult)
            job.cycle = cycle
            local progress = (job.progress or 0) + dt
            job.progress = progress
            if progress >= cycle then
                job.progress = 0
                local ok, took = ResourceZones:scoopCycle(self, zone, def.tool.units or 2)
                job.gained = (job.gained or 0) + (took or 0)
                if (took or 0) > 0 then FeedbackCue.emit("scoop_cycle") end
                if not ok or zone.remaining < 1 then
                    self:stopScoop(nil)
                end
            end
        end
    elseif state == HarvestState.Collector then
        -- Sunwell Collector job
        local def = self:toolMountOfKind("collector", job.mountId)
        local label = (def and def.displayName) or job.label or "Sunwell Collector"
        local zone, intensity = ResourceZones:activeRadiationZone(shipPos)
        if not def then
            self:stopCollector(label .. " removed.")
        elseif not zone then
            self:stopCollector(label .. " stopped: left radiation zone.")
        else
            job.zone = zone
            ---@type number
            local cycle = (def.tool.cycle or 1) / (rate * (0.75 + 0.25 * intensity))
            job.cycle = cycle
            local progress = (job.progress or 0) + dt
            job.progress = progress
            if progress >= cycle then
                job.progress = 0
                local ok, took = ResourceZones:collectCycle(self, zone, def.tool.units or 2, intensity)
                job.gained = (job.gained or 0) + (took or 0)
                if (took or 0) > 0 then FeedbackCue.emit("collector_cycle") end
                if not ok or zone.remaining < 1 then
                    self:stopCollector(nil)
                end
            end
        end
    end
end

end
