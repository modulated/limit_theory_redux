-- Meridian domain controller: WeaponGroups
-- Attached onto the Meridian state table by script/States/App/Meridian.lua.

---@param MeridianClass Meridian
---@param D MeridianDeps
return function(MeridianClass, D)
    -- Declared here so the methods below extend the class
    ---@class (exact) Meridian
    local Meridian = MeridianClass
    local Sfx = D.Sfx
    local Factions = D.Factions
    local PlayerFleet = D.PlayerFleet
    local PhysicsComponents = D.PhysicsComponents
    local ConstructComponents = D.ConstructComponents
    local SystemOverview = D.SystemOverview
    local ActionBar = D.ActionBar
    local WeaponGroups = require("Modules.Constructs.Managers.WeaponGroups")
    local SlotJam = require("Modules.Constructs.Managers.SlotJam")

------------------------------------------------------------------------------
-- The player's guns fire when told to, a group at a time. Select a target and
-- press the key of a group's slot on the action bar: the group turns on and keeps that target, whatever is
-- selected after. Press it again and it stops. One group, one target.
--
-- When its target is destroyed or gets away, a group moves on to the target
-- selected then if that is a hostile one, and stops if there is none.
--
-- Which gun is in which group is the ship's (Managers/WeaponGroups); what each
-- group is firing at is `self.groupOrders`, gone on docking and jumping.
------------------------------------------------------------------------------

-- A target this many times further than the guns are watched over has got
-- away, once it has been nearer
local GOT_AWAY = 2

--- What a weapon group was told to fire at.
---@class (exact) WeaponGroupOrder
---@field entity Entity
---@field name string
---@field faction string|nil
---@field waiting boolean it holds fire until the player answers (hostilityAccepted)
---@field seen boolean its target has been near enough to shoot at

--- The ship's groups, mount id -> group.
---@return table<string, integer>
function Meridian:gunGroups()
    local ship = PlayerFleet:active()
    if ship then
        ship.weaponGroups = ship.weaponGroups or {}
        return ship.weaponGroups
    end
    self.weaponGroups = self.weaponGroups or {}
    return self.weaponGroups
end

---@class (exact) ShipGun : GroupedGun
---@field name string
---@field size string|nil

--- The guns in the ship's mounts (not its tools), in mount order, each in a
--- group.
---@return ShipGun[]
function Meridian:shipGuns()
    ---@type ShipGun[]
    local guns = {}
    local ship = self.playerShip
    local loadout = ship and ship:isValid() and ship:get(ConstructComponents.Loadout)
    if not loadout then return guns end
    ---@type string[]
    local mounts = {}
    for mountId in pairs(loadout.weapons or {}) do mounts[#mounts + 1] = mountId end
    table.sort(mounts)
    for _, mountId in ipairs(mounts) do
        local def = loadout:getWeapon(mountId)
        if def and def.weaponId then
            guns[#guns + 1] = { mountId = mountId, kind = tostring(def.id), name = def.displayName, size = def.sizeClass }
        end
    end
    WeaponGroups.arrange(self:gunGroups(), guns)
    return guns
end

--- The group a mount's gun is in.
---@param mountId string
---@return integer
function Meridian:groupOf(mountId)
    return self:gunGroups()[mountId] or 1
end

--- The weapon group in a slot of the action bar, or nil.
---@param slot integer
---@return integer|nil
function Meridian:groupInSlot(slot)
    local ship = PlayerFleet:active()
    local ref = ship and ActionBar.of(ship)[slot]
    if not ref then return nil end
    local kind, group = ActionBar.parse(ref)
    if kind ~= "group" or type(group) ~= "number" then return nil end
    return math.floor(group)
end

--- The action bar slot a weapon group is in, or nil when it is off the bar.
---@param group integer
---@return integer|nil
function Meridian:groupSlot(group)
    local ship = PlayerFleet:active()
    return ship and ActionBar.slotOf(ship, ActionBar.groupRef(group)) or nil
end

--- What a group is firing at, or nil when it is off.
---@param group integer
---@return WeaponGroupOrder|nil
function Meridian:groupOrder(group)
    return self.groupOrders and self.groupOrders[group] or nil
end

--- The groups firing at a target, lowest first.
---@param entity Entity|nil
---@return integer[]
function Meridian:groupsOn(entity)
    ---@type integer[]
    local on = {}
    if not entity then return on end
    for group = 1, WeaponGroups.MAX do
        local order = self:groupOrder(group)
        if order and SystemOverview.same(order.entity, entity) then on[#on + 1] = group end
    end
    return on
end

--- Whether any group is firing at a target.
---@param entity Entity|nil
---@return boolean
function Meridian:isAttacking(entity)
    return #self:groupsOn(entity) > 0
end

--- A group's key: turn it on, at the selected target, or off.
---@param group integer
function Meridian:toggleWeaponGroup(group)
    if self:groupOrder(group) then
        self:stopGroup(group)
        if Sfx and Sfx.play then Sfx.play("ui_click", 0.55) end
        return
    end
    local armed = false
    local groups = self:gunGroups()
    for _, gun in ipairs(self:shipGuns()) do armed = armed or groups[gun.mountId] == group end
    if not armed then
        self:notify("No guns there.", { 0.75, 0.8, 0.85 })
        return
    end
    if not self.target or not self.target:isValid() then
        self:notify("Select a target first.", { 1.0, 0.7, 0.3 })
        return
    end
    self:fireGroups(self.target, self.targetName, self.targetFaction, group)
end

--- Turn groups on, at a target (it is targeted if it was not). A station is
--- asked about first. Shooting a ship whose faction is not hostile costs
--- standing with that faction, hit by hit (Reputation), and before enough of
--- it turns the whole faction against the player the guns wait for an answer
--- (updateWeaponGroups).
---@param entity Entity
---@param name string|nil
---@param faction string|nil
---@param only integer|nil the one group to turn on (default: every group)
function Meridian:fireGroups(entity, name, faction, only)
    if not entity:isValid() then return end
    if faction == Factions.Player or faction == require("Modules.NPC.Polities").PLAYER then
        self:notify("That is one of your own.", { 1.0, 0.7, 0.3 })
        return
    end
    if entity.stationArchetype then
        local StationSieges = require("Modules.NPC.StationSieges")
        local dock = StationSieges.dockOf(self, entity)
        if not dock then return end
        if not StationSieges.agreed(entity) then
            self:attackStation(dock, only)
            return
        end
    end
    if not self:findTarget(entity) then
        self:lockTarget(entity, name, faction)
        if not self:findTarget(entity) then return end
    end
    local guns = self:shipGuns()
    if #guns == 0 then
        self:notify("No guns fitted.", { 1.0, 0.7, 0.3 })
        return
    end
    local groups = self:gunGroups()
    self.groupOrders = self.groupOrders or {}
    local wasOn = self:isAttacking(entity)
    for _, gun in ipairs(guns) do
        local group = groups[gun.mountId]
        if not only or group == only then
            self.groupOrders[group] = { entity = entity, name = name or "target", faction = faction,
                waiting = false, seen = false }
        end
    end
    self._weaponMountsCachedFrame = nil
    if Sfx and Sfx.play then Sfx.play("ui_click", 0.55) end
    if not wasOn and not self:isHostileFaction(faction) then
        self:notify(string.format("Attacking %s: every hit costs standing with %s", name or "the target",
            faction and Factions.name(faction) or "its faction"), { 1.0, 0.45, 0.35 })
    end
end

--- Turn a group off.
---@param group integer
function Meridian:stopGroup(group)
    if self.groupOrders then self.groupOrders[group] = nil end
    self._weaponMountsCachedFrame = nil
end

--- Turn off every group firing at a target (it stays a target).
---@param entity Entity
function Meridian:ceaseFireOn(entity)
    for _, group in ipairs(self:groupsOn(entity)) do self:stopGroup(group) end
end

--- After guns change groups: one left empty has nothing to fire and leaves the
--- action bar, and a new one takes a slot.
---@private
function Meridian:groupsChanged()
    ---@type table<integer, boolean>
    local filled = {}
    for _, group in pairs(self:gunGroups()) do filled[group] = true end
    for group = 1, WeaponGroups.MAX do
        if not filled[group] then self:stopGroup(group) end
    end
    self._weaponMountsCachedFrame = nil
    self._actionBarSyncRevision = nil
    self:syncActionBar()
    if Sfx and Sfx.play then Sfx.play("ui_click", 0.50) end
end

--- Join one group's guns to another's: they become one group, in its slot.
---@param from integer
---@param to integer
function Meridian:stackGroups(from, to)
    if WeaponGroups.stack(self:gunGroups(), from, to) then self:groupsChanged() end
end

--- Put one gun in a group; with none given, in one of its own, in the first
--- free slot of the action bar.
---@param mountId string
---@param group integer|nil
function Meridian:moveGun(mountId, group)
    if group then
        if WeaponGroups.put(self:gunGroups(), mountId, group) then self:groupsChanged() end
        return
    end
    local ship = PlayerFleet:active()
    local slot = ship and ActionBar.firstEmpty(ship)
    if not slot then
        self:notify("The action bar is full.", { 1.0, 0.7, 0.3 })
        return
    end
    self:moveGunToSlot(mountId, slot)
end

--- Put one gun in a slot of the action bar: with the guns there, or on its own
--- in a new one (after the last). A slot with something else in it is left alone.
---@param mountId string
---@param slot integer
function Meridian:moveGunToSlot(mountId, slot)
    local ship = PlayerFleet:active()
    if not ship then return end
    if ActionBar.of(ship)[slot] then
        local there = self:groupInSlot(slot)
        if there then self:moveGun(mountId, there) end
        return
    end
    local groups, guns = self:gunGroups(), self:shipGuns()
    local group = groups[mountId]
    if not group then return end
    local alone = true
    for _, gun in ipairs(guns) do
        if gun.mountId ~= mountId and groups[gun.mountId] == group then alone = false end
    end
    if not alone then
        local free = WeaponGroups.firstFree(groups, guns)
        if not free or not WeaponGroups.put(groups, mountId, free) then return end
        group = free
    end
    ActionBar.put(ship, slot, ActionBar.groupRef(group))
    self:groupsChanged()
end

--- Give every gun in a group a slot of its own, as far as there are free ones.
---@param group integer
function Meridian:splitGroup(group)
    local ship = PlayerFleet:active()
    if not ship then return end
    local room = ActionBar.slots() - ActionBar.count(ship)
    if room <= 0 then
        self:notify("The action bar is full.", { 1.0, 0.7, 0.3 })
        return
    end
    if WeaponGroups.split(self:gunGroups(), self:shipGuns(), group, room) then self:groupsChanged() end
end

---@class (exact) WeaponGroupStatus
---@field group integer
---@field guns WeaponMountStatus[] in mount order
---@field lead WeaponMountStatus the gun its slot shows: the one doing the most
---@field order WeaponGroupOrder|nil what it is firing at
---@field hitPct integer|nil the guns' average chance to hit
---@field ammo integer|nil the least any of its guns has left

-- Which of a group's guns its slot shows, first to last
local RANK = {
    ["firing"] = 1, ["reloading"] = 2, ["ready"] = 3, ["aiming"] = 4, ["no sight"] = 5, ["out of range"] = 6,
    ["waiting"] = 7, ["no ammo"] = 8, ["off"] = 9, ["disabled"] = 10,
}

--- The groups with guns in them, lowest first, for the weapon bar.
---@return WeaponGroupStatus[]
function Meridian:weaponGroupStatus()
    ---@type table<integer, WeaponGroupStatus>
    local byGroup = {}
    for _, gun in ipairs(self:weaponMounts()) do
        local status = byGroup[gun.group]
        if not status then
            status = { group = gun.group, guns = {}, lead = gun, order = self:groupOrder(gun.group) }
            byGroup[gun.group] = status
        end
        status.guns[#status.guns + 1] = gun
        local rank, best = RANK[gun.state] or 9, RANK[status.lead.state] or 9
        -- (of the guns reloading, the one that fires next)
        if rank < best or (rank == best and gun.progress > status.lead.progress) then status.lead = gun end
        local ammo = gun.ammo
        if ammo and (not status.ammo or ammo < status.ammo) then status.ammo = ammo end
    end
    ---@type WeaponGroupStatus[]
    local list = {}
    for group = 1, WeaponGroups.MAX do
        local status = byGroup[group]
        if status then
            local sum, count = 0, 0
            for _, gun in ipairs(status.guns) do
                if gun.hitPct then sum, count = sum + gun.hitPct, count + 1 end
            end
            if count > 0 then status.hitPct = math.floor(sum / count + 0.5) end
            list[#list + 1] = status
        end
    end
    return list
end

--- How far a target's near side is from the ship, or nil.
---@private
---@param entity Entity
---@return number|nil
function Meridian:gunRangeTo(entity)
    local ship = self.playerShip
    local mine = ship and ship:isValid() and ship:get(PhysicsComponents.RigidBody)
    local theirs = entity:get(PhysicsComponents.RigidBody)
    local a, b = mine and mine:getRigidBody(), theirs and theirs:getRigidBody()
    if not a or not b then return nil end
    local p, q = a:getPos(), b:getPos()
    local dx, dy, dz = p.x - q.x, p.y - q.y, p.z - q.z
    return math.max(0, math.sqrt(dx * dx + dy * dy + dz * dz) - b:getBoundingRadius())
end

--- Whether a group's target has gone: destroyed, no longer targeted, or got
--- away.
---@private
---@param order WeaponGroupOrder
---@return boolean
function Meridian:gotAway(order)
    if not order.entity:isValid() or not self:findTarget(order.entity) then return true end
    local battery = self.playerBattery
    local range = battery and self:gunRangeTo(order.entity)
    if not battery or not range then return false end
    if range <= battery.engagementRange then order.seen = true end
    return order.seen and range > GOT_AWAY * battery.engagementRange
end

--- What a group whose target has gone fires at next: the selected target, if
--- that is another and hostile, else nothing.
---@private
---@param order WeaponGroupOrder
---@return WeaponGroupOrder|nil
function Meridian:nextOrder(order)
    local target = self.target
    if not target or not target:isValid() or SystemOverview.same(target, order.entity)
        or not self:isHostileFaction(self.targetFaction) then
        return nil
    end
    return { entity = target, name = self.targetName or "target", faction = self.targetFaction,
        waiting = false, seen = false }
end

--- Each frame: groups whose target has gone move on or stop, a question is
--- asked before an attack turns a faction hostile, and the battery is told
--- which gun fires at what. The battery is rebuilt with the ship (an undock,
--- a jump, a change of ship), so it is told every frame rather than once.
function Meridian:updateWeaponGroups()
    local battery = self.playerBattery
    self.groupOrders = self.groupOrders or {}
    self.hostilityAccepted = self.hostilityAccepted or {}
    ---@type table<integer, WeaponGroupOrder|nil>
    local orders = self.groupOrders
    ---@type string|nil, string|nil
    local askFaction, askName
    for group = 1, WeaponGroups.MAX do
        ---@type WeaponGroupOrder|nil
        local order = orders[group]
        if order and self:gotAway(order) then
            order = self:nextOrder(order)
            orders[group] = order
            self._weaponMountsCachedFrame = nil
        end
        if order then
            local faction = order.faction
            order.waiting = faction ~= nil and not self.hostilityAccepted[faction]
                and not self:isHostileFaction(faction) and self:attackRisksHostility(faction)
            if order.waiting and not askFaction then askFaction, askName = faction, order.name end
        end
    end

    -- Before an attack can turn a faction hostile, hold fire and ask; a
    -- question about an attack that is no longer going on is withdrawn
    local question = self.confirmation
    if question and question.kind == "hostility" and question.faction ~= askFaction then self.confirmation = nil end
    if askFaction and not self.confirmation then self:askHostilityConfirmation(askFaction, askName or "the target") end

    if not battery then return end
    battery.mountFocusOnly = true
    battery.attackEntity = nil
    local extra, focus = battery.attackEntities, battery.mountFocus
    for i = #extra, 1, -1 do extra[i] = nil end
    for k in pairs(focus) do focus[k] = nil end
    local groups = self:gunGroups()
    ---@param group integer
    ---@return boolean
    local function jammed(group) return SlotJam.left(ActionBar.groupRef(group), self.simTime or 0) ~= nil end
    for _, mountId in ipairs(battery.mountIds or {}) do
        local group = groups[mountId] or 1
        local order = orders[group]
        if order and not order.waiting and not jammed(group) then focus[mountId] = order.entity end
    end
    for group = 1, WeaponGroups.MAX do
        local order = orders[group]
        if order and not order.waiting and not jammed(group) then
            extra[#extra + 1] = order.entity
            -- (a station is only reached this way: WeaponCombatSystem)
            if order.entity.stationArchetype then battery.attackEntity = order.entity end
        end
    end
end

end
