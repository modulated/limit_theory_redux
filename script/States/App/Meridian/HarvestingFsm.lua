-- Meridian domain controller: HarvestingFsm
-- Attached onto the Meridian state table by script/States/App/Meridian.lua.

---@param MeridianClass Meridian
---@param D MeridianDeps
return function(MeridianClass, D)
    -- Declared here so the methods below extend the class
    ---@class (exact) Meridian
    local Meridian = MeridianClass
    local HarvestState = D.HarvestState
    local MiningBeam = D.MiningBeam
    local PhysicsComponents = D.PhysicsComponents
    local StateMachine = require("Shared.Helpers.StateMachine")
    local MiningClaims = require("Modules.Economy.Managers.MiningClaims")
    local Rifts = require("Modules.Exploration.Managers.Rifts")
    local Hulls = require("Shared.Registries.Hulls")

---@class (exact) MineableRockInfo
---@field entity? Entity
---@field pos? Position
---@field scale? number
---@field radius? number
---@field field? Entity
---@field asteroid? BeltAsteroidRecord
---@field moon? boolean
---@field planet? boolean
---@field lance? "moon"|"planet"
---@field rock MiningRock

local HARVEST_TRANSITIONS = {
    [HarvestState.Idle] = {
        [HarvestState.Mining]          = true,
        [HarvestState.Carving]         = true,
        [HarvestState.LanceDeploy]     = true,
        [HarvestState.SalvageWreck]    = true,
        [HarvestState.SalvageCanister] = true,
        [HarvestState.Scoop]           = true,
        [HarvestState.Collector]       = true,
        [HarvestState.Harrow]          = true,
    },
    [HarvestState.Mining]          = { [HarvestState.Idle] = true },
    [HarvestState.Carving]         = { [HarvestState.Idle] = true },
    [HarvestState.LanceDeploy]     = { [HarvestState.LanceFiring] = true, [HarvestState.LanceRelease] = true, [HarvestState.Idle] = true },
    [HarvestState.LanceFiring]     = { [HarvestState.LanceRelease] = true, [HarvestState.Idle] = true },
    [HarvestState.LanceRelease]    = { [HarvestState.Idle] = true, [HarvestState.LanceDeploy] = true },
    [HarvestState.SalvageWreck]    = { [HarvestState.Idle] = true },
    [HarvestState.SalvageCanister] = { [HarvestState.Idle] = true },
    [HarvestState.Scoop]           = { [HarvestState.Idle] = true },
    [HarvestState.Collector]       = { [HarvestState.Idle] = true },
    [HarvestState.Harrow]          = { [HarvestState.Idle] = true },
}

---@class (exact) HarvestJob
---@field mountId? string
---@field progress? number
---@field gained? number
---@field permitted? boolean the rock was not poached when the laser started (MiningClaims)
---@field hadPermit? boolean the player held an active mining permit when the laser started (MiningClaims)
---@field rock? MineableRockInfo
---@field deploy? number
---@field releaseLeft? number
---@field carveStage? integer
---@field kitItemId? integer
---@field carvePos? Position|NpcPoint
---@field hulk? SalvageHulk
---@field canister? LootCanister
---@field zone? ResourceZone
---@field reverse? boolean a harrow run in reverse, closing the rift
---@field label? string
---@field cycle? number

---@class (exact) StopHarvestingOpts
---@field force? boolean
---@field why? string|nil
---@field color? ColorLike|nil

---@param self Meridian
---@return StateMachine
local function harvestFsm(self)
    if not self._harvestFsm then
        self._harvestFsm = StateMachine.new("Harvesting", HarvestState.Idle, HARVEST_TRANSITIONS)
    end
    return self._harvestFsm
end

--- Current harvesting state machine state.
---@return HarvestState
function Meridian:harvestState()
    return harvestFsm(self):get()
end

--- Active harvesting job payload, or nil when idle.
---@return HarvestJob|nil
function Meridian:activeHarvestJob()
    return self._harvestJob
end

--- Whether a mining laser, cavern bore, or lunar/planetary lance is currently active.
---@return boolean
function Meridian:isMining()
    local state = self:harvestState()
    return state == HarvestState.Mining
        or state == HarvestState.Carving
        or state == HarvestState.LanceDeploy
        or state == HarvestState.LanceFiring
end

--- Whether a salvage tractor beam (wreck or canister) is currently active.
---@return boolean
function Meridian:isSalvaging()
    local state = self:harvestState()
    return state == HarvestState.SalvageWreck
        or state == HarvestState.SalvageCanister
end

--- Whether a Nebula Siphon is currently active.
---@return boolean
function Meridian:isScooping()
    return self:harvestState() == HarvestState.Scoop
end

--- Whether a Sunwell Collector is currently active.
---@return boolean
function Meridian:isCollecting()
    return self:harvestState() == HarvestState.Collector
end

--- Active Rift Harrow job payload, or nil when none runs.
---@return HarvestJob|nil
function Meridian:harrowJobInfo()
    return self:harvestState() == HarvestState.Harrow and self._harvestJob or nil
end

--- Active mining/carving/lance job payload, or nil when not mining.
---@return HarvestJob|nil
function Meridian:miningJobInfo()
    return self:isMining() and self._harvestJob or nil
end

--- Active salvage/tractor job payload, or nil when not salvaging.
---@return HarvestJob|nil
function Meridian:salvageJobInfo()
    return self:isSalvaging() and self._harvestJob or nil
end

--- Active Nebula Siphon job payload, or nil when not scooping.
---@return HarvestJob|nil
function Meridian:scoopJobInfo()
    return self:isScooping() and self._harvestJob or nil
end

--- Active Sunwell Collector job payload, or nil when not collecting.
---@return HarvestJob|nil
function Meridian:collectorJobInfo()
    return self:isCollecting() and self._harvestJob or nil
end

--- Whether harvesting must abort right now (docked, map open, jumping,
--- departing into a jump, or dead).
---@return boolean
function Meridian:shouldAbortHarvesting()
    return self.docked ~= nil
        or self:isMapOpen()
        or self.jump ~= nil
        or self.jumpDepart ~= nil
        or self.playerDead ~= nil
end

--- Stop any active harvesting tool and transition into `state` with `job`.
--- Returns false if the ship is still waiting for a lance anchor to release.
---@param state HarvestState
---@param job HarvestJob
---@param why string
---@return boolean
function Meridian:beginHarvestState(state, job, why)
    local fsm = harvestFsm(self)
    local current = fsm:get()
    if current ~= HarvestState.Idle
        and not (current == HarvestState.LanceRelease and state == HarvestState.LanceDeploy) then
        self:stopAllHarvesting()
        current = fsm:get()
    end
    if current == HarvestState.LanceRelease and state ~= HarvestState.LanceDeploy then
        self:blocked("Wait for the lance anchor to release.")
        return false
    end
    if not fsm:to(state, why) then
        return false
    end
    self._harvestJob = job
    return true
end

--- Advance the harvesting state machine directly (e.g. LanceDeploy -> LanceFiring
--- or LanceRelease -> Idle) without running stopAllHarvesting.
---@param state HarvestState
---@param why string
---@return boolean
function Meridian:transitionHarvestState(state, why)
    return harvestFsm(self):to(state, why)
end

--- Unified teardown entry point for all harvesting tools.
--- Voluntary stops during an active lance enter `lance_release` for
--- `Config.game.moons.releaseSeconds`; forced stops (`force = true`) skip
--- `lance_release`, clear `player:setFacing(nil)` immediately, transition
--- straight to `idle`, and suppress stop notifications.
---@param opts StopHarvestingOpts|nil
function Meridian:stopAllHarvesting(opts)
    local force = opts ~= nil and opts.force == true
    local why = not force and opts and opts.why or nil
    local color = opts and opts.color or nil
    local fsm = harvestFsm(self)
    local state = fsm:get()

    MiningBeam:stop()

    if force then
        if self.player then self.player:setFacing(nil) end
        self._harvestJob = nil
        if state ~= HarvestState.Idle then
            fsm:to(HarvestState.Idle, "forced stop")
        end
        return
    end

    if state == HarvestState.LanceDeploy or state == HarvestState.LanceFiring then
        -- The anchor takes a moment to let go (updateLanceRelease)
        local secs = Config.game.moons.releaseSeconds
        self._harvestJob = { releaseLeft = secs }
        fsm:to(HarvestState.LanceRelease, why or "lance stopped")
        if why then
            why = string.format("%s Releasing the anchor (%ds).", why, math.floor(secs + 0.5))
            self:notify(why, color or { 0.75, 0.8, 0.85 })
        end
        return
    end

    if state == HarvestState.LanceRelease then
        return
    end

    self._harvestJob = nil
    if state ~= HarvestState.Idle then
        fsm:to(HarvestState.Idle, why or "stopped")
    end
    if why then self:notify(why, color or { 0.75, 0.8, 0.85 }) end
end

--- How fast a kind of tool works on this ship: the harvest speed of the fit
--- and the hull, and what both do for that kind alone (Hulls.TOOL_RATE).
---@param kind string|nil
---@return number
function Meridian:toolRate(kind)
    local own = kind and Hulls.TOOL_RATE[kind]
    return math.max(0.1, self:fitStat("miningRate", 1) * (own and self:fitStat(own, 1) or 1))
end

--- Where a mount on the player's ship is in the world now, or nil.
---@param mountId string|nil
---@return Position|nil
function Meridian:mountPosition(mountId)
    local mount = mountId and self.playerMounts and self.playerMounts[mountId]
    local rbCmp = self.playerShip and self.playerShip:isValid()
        and self.playerShip:get(PhysicsComponents.RigidBody)
    if not mount or not rbCmp or not rbCmp:getRigidBody() then return nil end
    local localPos = mount.bodyLocalPosition or mount.localPosition
    if not localPos then return nil end
    return rbCmp:toWorldScaled(localPos)
end

------------------------------------------------------------------------------
-- The harvest readout (UI/HmGui/Views/Gameplay/HarvestReadout.lua)
------------------------------------------------------------------------------

---@class (exact) HarvestStatus
---@field kind string what is being worked: "ROCK", "MOON", "WRECK", "CLOUD" or "ZONE"
---@field source string the rock's ore, the wreck's or the cloud's name
---@field item string what comes out of it
---@field left number units (or charges) left in the source
---@field sourceFrac number 0..1 of the source left
---@field cycle number 0..1 through the current cycle
---@field remaining number seconds to the end of the cycle
---@field gained integer units taken since the tool started
---@field charging number|nil 0..1 through a Lunar Lance's anchoring, while it anchors
---@field color number[] { r, g, b } the tool's colour

--- What the running harvesting tool is doing, for the HUD readout; nil when
--- no tool runs. Dispatches on the single harvesting StateMachine state.
---@return HarvestStatus|nil
function Meridian:harvestStatus()
    local state = self:harvestState()
    local job = self._harvestJob
    if not job or state == HarvestState.Idle or state == HarvestState.LanceRelease then
        return nil
    end

    if state == HarvestState.Mining
        or state == HarvestState.Carving
        or state == HarvestState.LanceDeploy
        or state == HarvestState.LanceFiring then
        local info = job.rock
        local rock = info and info.rock
        if info and rock then
            local def = self:miningMount(job.mountId)
            local cyc = def and self:miningCycle(def) or 1
            local progress = job.progress or 0
            local known = self:knowsRock(info)
            local deploy = job.deploy or 0
            return {
                kind = info.planet and "Planet" or info.moon and "Moon" or "Asteroid",
                source = (known and rock.item or "Unsurveyed")
                    .. (MiningClaims.alarm > 0.01 and state == HarvestState.Mining
                        and string.format("  ·  alarm %d%%", math.floor(MiningClaims.alarm * 100)) or ""),
                item = known and rock.item or "Ore",
                left = math.floor(rock.yield),
                sourceFrac = rock.yield / math.max(1, rock.yieldMax or rock.yield),
                cycle = math.min(1, progress / cyc),
                remaining = math.max(0, cyc - progress),
                gained = math.floor(job.gained or 0),
                charging = (state == HarvestState.LanceDeploy and deploy > 0)
                    and math.min(1, 1 - deploy / Config.game.moons.deploySeconds) or nil,
                color = info.lance and { 0.78, 1.0, 0.86 } or { 1.0, 0.62, 0.30 },
            }
        end
        return nil
    elseif state == HarvestState.SalvageCanister then
        local c = job.canister
        if c then
            local desc = require("Modules.Economy.Systems.LootSystem").describe(c.contents or {})
            return {
                kind = "CARGO",
                source = desc ~= "" and desc or "Jettisoned Cargo",
                item = "Pulling",
                left = 1,
                sourceFrac = 1,
                cycle = job.progress or 0,
                remaining = 0,
                gained = 0,
                color = { 0.30, 0.94, 0.86 },
            }
        end
        return nil
    elseif state == HarvestState.SalvageWreck then
        local hulk = job.hulk
        if hulk then
            local def = self:salvageMount(job.mountId)
            local cyc = def and self:salvageCycle(def) or 1
            local progress = job.progress or 0
            return {
                kind = "WRECK",
                source = hulk.site and hulk.site.archetypeLabel or "Wreck",
                item = "Salvage",
                left = hulk.charges,
                sourceFrac = hulk.charges / math.max(1, hulk.maxCharges or hulk.charges),
                cycle = math.min(1, progress / cyc),
                remaining = math.max(0, cyc - progress),
                gained = math.floor(job.gained or 0),
                color = { 0.30, 0.94, 0.86 },
            }
        end
        return nil
    elseif state == HarvestState.Harrow then
        local zone = job.zone
        if zone then
            local cyc = job.cycle or 1
            local progress = job.progress or 0
            return {
                kind = "RIFT",
                source = job.reverse and "Closing" or Rifts.state(self, zone),
                item = zone.primaryItem or "Raw Remnant",
                left = math.floor(zone.remaining),
                sourceFrac = zone.remaining / math.max(1, zone.capacity),
                cycle = math.min(1, progress / cyc),
                remaining = math.max(0, cyc - progress),
                gained = math.floor(job.gained or 0),
                color = { 0.80, 0.66, 1.0 },
            }
        end
        return nil
    elseif state == HarvestState.Scoop or state == HarvestState.Collector then
        local zone = job.zone
        if zone then
            local cyc = job.cycle or 1
            local progress = job.progress or 0
            local isScoop = state == HarvestState.Scoop
            return {
                kind = isScoop and "CLOUD" or "ZONE",
                source = zone.name or "Cloud",
                item = zone.primaryItem or "Gas",
                left = math.floor(zone.remaining or 0),
                sourceFrac = (zone.remaining or 0) / math.max(1, zone.capacity or 1),
                cycle = math.min(1, progress / cyc),
                remaining = math.max(0, cyc - progress),
                gained = math.floor(job.gained or 0),
                color = isScoop and { 0.35, 0.85, 1.0 } or { 0.78, 0.38, 1.0 },
            }
        end
        return nil
    end
    return nil
end

end
