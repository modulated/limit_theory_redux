-- Meridian domain controller: ActionBarAndWeapons
-- Attached onto the Meridian state table by script/States/App/Meridian.lua.

---@param MeridianClass Meridian
---@param D MeridianDeps
return function(MeridianClass, D)
    -- Declared here so the methods below extend the class
    ---@class (exact) Meridian
    local Meridian = MeridianClass
    local HarvestState = D.HarvestState
    local PhysicsComponents = D.PhysicsComponents
    local ConstructComponents = D.ConstructComponents
    local ActionBar = D.ActionBar
    local WeaponSystem = D.WeaponSystem
    local PlayerFleet = D.PlayerFleet
    local AbilitySystem = D.AbilitySystem
    local WeaponClassData = require("Shared.Data.WeaponClassData")
    local Magazine = require("Modules.Constructs.Systems.Magazine")
    local QuietField = require("Modules.Exploration.QuietField")
    local TurretHitModel = require("Modules.Constructs.Systems.TurretHitModel")
    local Copy = require("Shared.Copy")

------------------------------------------------------------------------------
-- The action bar (Modules/Constructs/Managers/ActionBar.lua)
------------------------------------------------------------------------------

--- Keep the flown ship's bar in step with its fit (revision-driven: zero work
--- on steady-state ticks when ship, entity, and loadout revision are unchanged).
function Meridian:syncActionBar()
    local ship = PlayerFleet:active()
    if not ship then return end
    local playerShip = self.playerShip
    local loadout = playerShip and playerShip:isValid()
        and playerShip:get(ConstructComponents.Loadout) or nil
    local revision = loadout and loadout.revision or 0
    if self._actionBarSyncShip == ship
        and self._actionBarSyncEntity == playerShip
        and self._actionBarSyncRevision == revision then
        return
    end
    self._actionBarSyncShip = ship
    self._actionBarSyncEntity = playerShip
    self._actionBarSyncRevision = revision
    ActionBar.sync(ship, self:barRefs())
    local off = #self:offBar()
    if off > (self._actionBarOff or 0) then
        self:notify("The action bar is full. Right-click a slot to change what is in it.", { 1.0, 0.7, 0.3 })
    end
    self._actionBarOff = off
end

--- Everything the ship can have on its action bar: its guns, a group each,
--- then its tools and active modules.
---@private
---@return string[]
function Meridian:barRefs()
    ---@type string[]
    local refs = {}
    local loadout = self.playerShip and self.playerShip:isValid()
        and self.playerShip:get(ConstructComponents.Loadout)
    if not loadout then return refs end
    ---@type table<integer, boolean>
    local seen = {}
    for _, gun in ipairs(self:shipGuns()) do
        local group = self:groupOf(gun.mountId)
        if not seen[group] then
            seen[group] = true
            refs[#refs + 1] = ActionBar.groupRef(group)
        end
    end
    for _, ref in ipairs(ActionBar.refs(loadout)) do refs[#refs + 1] = ref end
    return refs
end

---@class (exact) OffBarEntry
---@field ref string
---@field name string

--- What the ship could have on its action bar and there was no slot for.
---@return OffBarEntry[]
function Meridian:offBar()
    ---@type OffBarEntry[]
    local off = {}
    local ship = PlayerFleet:active()
    local loadout = self.playerShip and self.playerShip:isValid()
        and self.playerShip:get(ConstructComponents.Loadout)
    if not ship or not loadout then return off end
    for _, ref in ipairs(self:barRefs()) do
        if not ActionBar.slotOf(ship, ref) then
            local kind, where = ActionBar.parse(ref)
            local def = ActionBar.fitting(loadout, ref)
            ---@type string
            local name = def and def.displayName or "guns"
            if kind == "group" then
                for _, gun in ipairs(self:shipGuns()) do
                    if self:groupOf(gun.mountId) == where then name = gun.name break end
                end
            end
            off[#off + 1] = { ref = ref, name = name }
        end
    end
    return off
end

--- Put something the ship can do in a slot of the action bar.
---@param slot integer
---@param ref string
function Meridian:placeAction(slot, ref)
    local ship = PlayerFleet:active()
    if ship then ActionBar.put(ship, slot, ref) end
end

---@class (exact) ActionSlotState
---@field ref string
---@field name string
---@field kind "module"|"tool"
---@field icon string what it does, as a picture (HotbarMark)
---@field ready boolean
---@field active boolean
---@field progress number 0 to 1: a running module's time left, else its recharge or a tool's cycle
---@field remaining number

---@param self Meridian
---@param index integer
---@param ref string
---@param name string
---@param kind "module"|"tool"
---@param icon string
---@param ready boolean
---@param active boolean
---@param progress number
---@param remaining number
---@return ActionSlotState
local function fillActionSlot(self, index, ref, name, kind, icon, ready, active, progress, remaining)
    local pool = self._actionSlotPool
    if not pool then
        pool = {}
        self._actionSlotPool = pool
    end
    local slot = pool[index]
    if not slot then
        slot = {
            ref = ref,
            name = name,
            kind = kind,
            icon = icon,
            ready = ready,
            active = active,
            progress = progress,
            remaining = remaining,
        }
        pool[index] = slot
        return slot
    end
    slot.ref = ref
    slot.name = name
    slot.kind = kind
    slot.icon = icon
    slot.ready = ready
    slot.active = active
    slot.progress = progress
    slot.remaining = remaining
    return slot
end

--- What is in a bar slot and what it is doing, for the HUD (guns are not
--- here: `groupInSlot`, `weaponGroupStatus`):
--- { ref, name, kind ("module"|"tool"), icon, ready, active, progress (0..1),
---   remaining (s) } or nil for an empty slot.
---@param index integer
---@return ActionSlotState|nil
function Meridian:actionSlot(index)
    local ship = PlayerFleet:active()
    local ref = ship and ActionBar.of(ship)[index]
    if not ref then return nil end
    local loadout = self.playerShip and self.playerShip:isValid()
        and self.playerShip:get(ConstructComponents.Loadout)
    if not loadout then return nil end
    local kind, where = ActionBar.parse(ref)
    if kind == "mount" and type(where) == "string" then
        local def = loadout:getWeapon(where)
        if not def then return nil end
        local icon = "tool_" .. (def.tool and def.tool.kind or "")
        local state = self:harvestState()
        local job = self._harvestJob
        if def.tool and def.tool.kind == "salvage" then
            local running = (state == HarvestState.SalvageWreck or state == HarvestState.SalvageCanister)
                and job ~= nil and job.mountId == where
            local cyc = self:salvageCycle(def)
            local progress = (running and job) and (job.progress or 0) or 0
            return fillActionSlot(
                self, index, ref, def.displayName, "tool", icon, true, running,
                running and math.min(1, progress / cyc) or 0,
                running and math.max(0, cyc - progress) or 0
            )
        elseif def.tool and def.tool.kind == "scoop" then
            local running = state == HarvestState.Scoop and job ~= nil and job.mountId == where
            ---@type number
            local cyc = (def.tool.cycle or 1) / self:toolRate(def.tool.kind)
            local progress = (running and job) and (job.progress or 0) or 0
            return fillActionSlot(
                self, index, ref, def.displayName, "tool", icon, true, running,
                running and math.min(1, progress / cyc) or 0,
                running and math.max(0, cyc - progress) or 0
            )
        elseif def.tool and def.tool.kind == "harrow" then
            local running = state == HarvestState.Harrow and job ~= nil and job.mountId == where
            local cyc = running and job and job.cycle or def.tool.cycle
            local progress = (running and job) and (job.progress or 0) or 0
            return fillActionSlot(
                self, index, ref, def.displayName, "tool", icon, true, running,
                running and math.min(1, progress / cyc) or 0,
                running and math.max(0, cyc - progress) or 0
            )
        elseif def.tool and def.tool.kind == "collector" then
            local running = state == HarvestState.Collector and job ~= nil and job.mountId == where
            ---@type number
            local cyc = (def.tool.cycle or 1) / self:toolRate(def.tool.kind)
            local progress = (running and job) and (job.progress or 0) or 0
            return fillActionSlot(
                self, index, ref, def.displayName, "tool", icon, true, running,
                running and math.min(1, progress / cyc) or 0,
                running and math.max(0, cyc - progress) or 0
            )
        end
        local running = self:isMining() and job ~= nil and job.mountId == where
        -- A lance anchoring: the charge fills the slot
        if running and job and state == HarvestState.LanceDeploy and (job.deploy or 0) > 0 then
            local total = Config.game.moons.deploySeconds
            local deploy = job.deploy or 0
            return fillActionSlot(
                self, index, ref, def.displayName, "tool", icon, true, true,
                math.min(1, 1 - deploy / total),
                math.max(0, deploy)
            )
        end
        local miningCyc = running and self:miningCycle(def) or 1
        local progress = (running and job) and (job.progress or 0) or 0
        return fillActionSlot(
            self, index, ref, def.displayName, "tool", icon, true, running,
            running and math.min(1, progress / miningCyc) or 0,
            running and math.max(0, miningCyc - progress) or 0
        )
    else
        local def = ActionBar.fitting(loadout, ref)
        if not def then return nil end
        local icon = "ability_" .. (def.ability and def.ability.key or "")
        local ready, cooldown, remaining, active, span = AbilitySystem:fittingStatus(self.playerShip, def)
        local cooling = not ready and cooldown > 0
        return fillActionSlot(
            self, index, ref, def.displayName, "module", icon, ready, active > 0,
            active > 0 and active / math.max(active, span) or cooling and (1 - remaining / cooldown) or 0,
            active > 0 and active or remaining
        )
    end
end

--- What to call a ship or station in the HUD: an NPC's label, a station's,
--- "you" for the player's ship.
---@param entity Entity|nil
---@return string
function Meridian:contactName(entity)
    if not entity then return "?" end
    if self.playerShip and entity.id == self.playerShip.id then return "you" end
    local record = self.npcs and self.npcs:recordOf(entity)
    if record and record.label then return record.label end
    local places = self.npcs and self.npcs.places
    for _, dock in ipairs(places and places.docks or {}) do
        if dock.entity and dock.entity.id == entity.id then return dock.label or "station" end
    end
    for _, entry in ipairs(self.targets or {}) do
        if entry.entity and entry.entity.id == entity.id and entry.name then return entry.name end
    end
    return "target"
end

--- The weapons in the ship's mounts and what each is doing, for the HUD's
--- weapon bar: { mountId, name, size, state, firing, progress (reload,
--- 0..1), remaining (s), target (name) }, in mount order.
---
--- state is one of "firing", "reloading", "ready", "aiming", "no sight",
--- "out of range", "off", "waiting" (until the player answers a question
--- about the attack), "disabled" (something keeps it from firing).

---@class (exact) WeaponMountStatus
---@field mountId string
---@field name string
---@field size? string
---@field group integer
---@field on boolean its group is firing (at `target`)
---@field classLabel? string
---@field classKey? string
---@field rangeBand? string
---@field lockTag? string
---@field hitPct? integer
---@field distance? number
---@field optimal? number
---@field falloff number
---@field maxRange? number
---@field state string
---@field ammo? integer what is left to fire (nil: it needs nothing)
---@field firing boolean
---@field glow number
---@field aimError? number how far it still has to turn, in radians (nil: it has no solution)
---@field progress number
---@field remaining number
---@field target? string
---@field hostile boolean

---@return WeaponMountStatus[]
function Meridian:weaponMounts()
    local battery = self.playerBattery
    local playerShip = self.playerShip
    local renderFrame = self._renderFrame
    local list = self._weaponMountsList
    if not list then
        list = {}
        self._weaponMountsList = list
    end
    if renderFrame ~= nil
        and self._weaponMountsCachedFrame == renderFrame
        and self._weaponMountsCachedBattery == battery
        and self._weaponMountsCachedShip == playerShip
        and self._weaponMountsCachedTarget == self.target then
        return list
    end
    if not battery or not battery.mountIds then
        for i = #list, 1, -1 do
            list[i] = nil
        end
        if renderFrame ~= nil then
            self._weaponMountsCachedFrame = renderFrame
            self._weaponMountsCachedBattery = battery
            self._weaponMountsCachedShip = playerShip
            self._weaponMountsCachedTarget = self.target
        end
        return list
    end
    self:shipGuns() -- (each gun in a group)
    local playerValid = playerShip ~= nil and playerShip:isValid()
    local loadout = playerShip and playerValid and playerShip:get(ConstructComponents.Loadout) or nil
    local beaming = self._weaponMountsBeaming
    local beamingKeys = self._weaponMountsBeamingKeys
    if not beaming or not beamingKeys then
        beaming = {}
        beamingKeys = {}
        self._weaponMountsBeaming = beaming
        self._weaponMountsBeamingKeys = beamingKeys
    else
        for i = #beamingKeys, 1, -1 do
            beaming[beamingKeys[i]] = nil
            beamingKeys[i] = nil
        end
    end
    local beams = battery.beams
    if beams then
        for i = 1, #beams do
            local beamMountId = beams[i].mountId
            if beamMountId and not beaming[beamMountId] then
                beaming[beamMountId] = true
                beamingKeys[#beamingKeys + 1] = beamMountId
            end
        end
    end
    local aiOn = battery.control and battery.control:isActive()
    local triggerHeld = battery.control and battery.control.triggerHeld
    local pool = self._weaponMountsPool
    if not pool then
        pool = {}
        self._weaponMountsPool = pool
    end
    local quiet = QuietField.holds(battery.shipBody)
    ---@type Position|nil
    local shipPos
    local shipPosResolved = false
    local mountIds = battery.mountIds
    local count = 0
    for i = 1, #mountIds do
        local mountId = mountIds[i]
        local mount = battery.turretsById[mountId]
        local turret = mount and mount.component
        if turret then
            local def = loadout and loadout:getWeapon(mountId)
            local weapon = WeaponSystem:tryResolveWeapon(turret)
            local cooldownMax = weapon and weapon.cooldown or 0
            local cooldown = turret.cooldown or 0
            local gIdx = self:groupOf(mountId)
            local order = self:groupOrder(gIdx)
            local targetEntity = order and order.entity or nil
            local firing = (turret.shotGlow or 0) > 0 or beaming[mountId] == true
            local assigned = battery.mountTargetRecords[battery.mountIndexById[mountId]] ~= nil
            local ammo = weapon and Magazine.left(weapon.id)
            ---@type string
            local state
            if turret.silenced or quiet then
                state = "disabled"
            elseif firing then
                state = "firing"
            elseif ammo == 0 then
                state = "no ammo"
            elseif cooldown > 0.05 then
                state = "reloading"
            elseif not order then
                state = "off"
            elseif order.waiting or (not aiOn and not triggerHeld) then
                state = "waiting"
            elseif not assigned or turret.inRange == false then
                state = "out of range"
            elseif turret.hasLineOfSight == false then
                state = "no sight"
            elseif turret.ready == false then
                state = "aiming"
            else
                state = "ready"
            end
            local profile = weapon and WeaponClassData.forWeapon(weapon) or nil
            local evalTarget = targetEntity or self.target
            ---@type string|nil
            local rangeBand
            ---@type integer|nil
            local hitPct
            ---@type string|nil
            local lockTag
            ---@type number|nil
            local targetDist
            if evalTarget and evalTarget:isValid()
                and (targetEntity ~= nil or evalTarget:get(ConstructComponents.Defense) ~= nil)
                and playerValid then
                if not shipPosResolved then
                    shipPos = self:shipPosition()
                    shipPosResolved = true
                end
                local tRb = evalTarget:get(PhysicsComponents.RigidBody)
                local tBody = tRb and tRb:getRigidBody()
                local tPos = tBody and tBody:getPos()
                if shipPos and tPos then
                    local dx, dy, dz = tPos.x - shipPos.x, tPos.y - shipPos.y, tPos.z - shipPos.z
                    local d = math.sqrt(dx * dx + dy * dy + dz * dz)
                    targetDist = d
                    local ch, _, tag, band = TurretHitModel.hitChance(
                        playerShip, evalTarget, weapon and weapon.range, nil, profile)
                    rangeBand = band or TurretHitModel.rangeBand(d, profile, weapon and weapon.range)
                    lockTag = tag
                    hitPct = math.floor(ch * 100 + 0.5)
                end
            end
            count = count + 1
            local entry = pool[count]
            local name = def and def.name or (weapon and weapon.name) or mountId
            local size = weapon and weapon.mountSizeClass or nil
            local classLabel = profile and profile.label or nil
            local classKey = profile and profile.key or nil
            local optimal = profile and profile.optimal or (weapon and weapon.range) or nil
            local falloff = profile and profile.falloff or 0
            local maxRange = weapon and weapon.range or nil
            local glow = turret.shotGlow or 0
            local progress = cooldownMax > 0 and math.max(0, math.min(1, 1 - cooldown / cooldownMax)) or 1
            local targetName = order and order.name or nil
            local hostile = order ~= nil and self:isHostileFaction(order.faction)
            if not entry then
                entry = {
                    mountId = mountId,
                    name = name,
                    size = size,
                    group = gIdx,
                    on = order ~= nil,
                    classLabel = classLabel,
                    classKey = classKey,
                    rangeBand = rangeBand,
                    lockTag = lockTag,
                    hitPct = hitPct,
                    distance = targetDist,
                    optimal = optimal,
                    falloff = falloff,
                    maxRange = maxRange,
                    state = state,
                    ammo = ammo,
                    firing = firing,
                    glow = glow,
                    aimError = turret.aimError,
                    progress = progress,
                    remaining = cooldown,
                    target = targetName,
                    hostile = hostile,
                }
                pool[count] = entry
            else
                entry.mountId = mountId
                entry.name = name
                entry.size = size
                entry.group = gIdx
                entry.on = order ~= nil
                entry.classLabel = classLabel
                entry.classKey = classKey
                entry.rangeBand = rangeBand
                entry.lockTag = lockTag
                entry.hitPct = hitPct
                entry.distance = targetDist
                entry.optimal = optimal
                entry.falloff = falloff
                entry.maxRange = maxRange
                entry.state = state
                entry.ammo = ammo
                entry.firing = firing
                entry.glow = glow
                entry.aimError = turret.aimError
                entry.progress = progress
                entry.remaining = cooldown
                entry.target = targetName
                entry.hostile = hostile
            end
            list[count] = entry
        end
    end
    for i = #list, count + 1, -1 do
        list[i] = nil
    end
    if renderFrame ~= nil then
        self._weaponMountsCachedFrame = renderFrame
        self._weaponMountsCachedBattery = battery
        self._weaponMountsCachedShip = playerShip
        self._weaponMountsCachedTarget = self.target
    end
    return list
end

--- A hit for the battle text: the player's weapons' hits on others, others'
--- on the player, and kills either way. Hits from one weapon on one target
--- in quick succession (a beam's ticks, a burst) are added up into one line.
---@param event CombatLogEvent CombatLog's
function Meridian:battleText(event)
    if event.hazard then return end
    local ship = self.playerShip
    if not ship or not event.target then return end
    local outgoing = event.attacker and event.attacker.id == ship.id
    local incoming = event.target.id == ship.id
    if not outgoing and not incoming then return end
    self.battleLog = self.battleLog or {}
    local now = self.simTime or 0
    local weaponName = event.weapon
    if outgoing and event.mountId then
        local loadout = ship:get(ConstructComponents.Loadout)
        local def = loadout and loadout:getWeapon(event.mountId)
        weaponName = def and def.name or weaponName
    end
    local who = outgoing and self:contactName(event.target) or self:contactName(event.attacker)
    local key = string.format("%s|%s|%s", outgoing and "out" or "in",
        tostring(event.mountId or weaponName), who)
    ---@type BattleLogEntry|nil
    local entry
    for i = #self.battleLog, 1, -1 do
        local e = self.battleLog[i]
        if e.key == key and now - e.updated < 0.6 and not e.killed then entry = e break end
    end
    if not entry then
        entry = { key = key, born = now, updated = now, damage = 0, hull = 0, hits = 0,
                  outgoing = outgoing, weapon = weaponName or "weapon", who = who }
        table.insert(self.battleLog, entry)
        if #self.battleLog > 24 then table.remove(self.battleLog, 1) end
    end
    entry.updated = now
    entry.damage = entry.damage + (event.damage or 0)
    entry.hull = entry.hull + (event.hullDamage or 0)
    entry.hits = entry.hits + 1
    if event.killed then
        entry.killed = true
        table.insert(self.battleLog, {
            key = key .. "|kill", born = now, updated = now, kill = true, outgoing = outgoing,
            weapon = weaponName or "weapon", who = who, damage = 0, hull = 0, hits = 0,
        })
    end
end

--- The seconds a bar slot is still jammed for (SlotJam), or nil.
---@param index integer
---@return number|nil
function Meridian:slotJam(index)
    local ship = PlayerFleet:active()
    return ship and require("Modules.Constructs.Managers.SlotJam").left(ActionBar.of(ship)[index], self.simTime or 0)
end

--- Start what is in a bar slot, or stop it when it is running (its number key,
--- or a click on it).
---@param index integer
function Meridian:useAction(index)
    local ship = PlayerFleet:active()
    local ref = ship and ActionBar.of(ship)[index]
    local binding = D.GeneralActions and D.GeneralActions["Module" .. index]
    local keyLabel = (binding and require("Input.ControlsHelp").keyOf(binding)) or tostring(index)
    if not ref then
        self:notify(string.format("Slot %s of the action bar is empty.", keyLabel), { 0.7, 0.7, 0.7 })
        return
    end
    local jam = self:slotJam(index)
    if jam then
        self:notify(string.format("Slot %s is jammed for %s.", keyLabel, Copy.durationSeconds(math.ceil(jam))),
            { 1.0, 0.45, 0.35 })
        require("Shared.Audio.Sfx").play("ui_error", 0.6)
        return
    end
    local group = self:groupInSlot(index)
    if group then
        -- (not from the map: the target to fire at isn't in view)
        if not self:isMapOpen() then self:toggleWeaponGroup(group) end
        return
    end
    local kind, where = ActionBar.parse(ref)
    if kind == "mount" and type(where) == "string" then
        local loadout = self.playerShip and self.playerShip:isValid()
            and self.playerShip:get(ConstructComponents.Loadout)
        local def = loadout and loadout:getWeapon(where)
        if def and def.tool and def.tool.kind == "salvage" then
            self:toggleSalvage(where)
        elseif def and def.tool and def.tool.kind == "scoop" then
            self:toggleScoop(where)
        elseif def and def.tool and def.tool.kind == "collector" then
            self:toggleCollector(where)
        elseif def and def.tool and def.tool.kind == "harrow" then
            -- (closing it, the same button stops)
            local job = self:harrowJobInfo()
            self:toggleHarrow(where, job and job.reverse)
        else
            self:toggleMining(where)
        end
    else
        self:fireFitting(index, ref)
    end
end

--- Drag one bar slot onto another (the HUD's action bar).
---@param from integer
---@param to integer
function Meridian:moveAction(from, to)
    local ship = PlayerFleet:active()
    if ship then ActionBar.move(ship, from, to) end
end

end
