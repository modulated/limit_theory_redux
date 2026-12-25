--- Which guns fire together. Every gun on a ship is in one of the groups
--- 1..MAX, each with a slot on the action bar (ActionBar) and, in flight, one target of its own
--- (States/App/Meridian/WeaponGroups.lua). The groups are the ship's: mount
--- id -> group, on its fleet record (`ship.weaponGroups`), so they are saved
--- with it and come back when it is flown again.
---
--- A gun new to the ship joins the guns of its own kind, or else takes the
--- first free group: four of the same gun make one group without being asked.

---@class (exact) GroupedGun
---@field mountId string
---@field kind string what makes two guns the same (the fitting's id, as text)

---@class (exact) WeaponGroups
---@field MAX integer
---@field arrange fun(groups: table<string, integer>, guns: GroupedGun[]): boolean
---@field firstFree fun(groups: table<string, integer>, guns: GroupedGun[]): integer|nil
---@field stack fun(groups: table<string, integer>, from: integer, to: integer): boolean
---@field put fun(groups: table<string, integer>, mountId: string, group: integer): boolean
---@field split fun(groups: table<string, integer>, guns: GroupedGun[], group: integer, room: integer): boolean
local WeaponGroups = { MAX = 8 }

--- The lowest group none of the guns is in, or nil.
---@param groups table<string, integer>
---@param guns GroupedGun[]
---@return integer|nil
function WeaponGroups.firstFree(groups, guns)
    ---@type table<integer, boolean>
    local taken = {}
    for _, gun in ipairs(guns) do
        local group = groups[gun.mountId]
        if group then taken[group] = true end
    end
    for group = 1, WeaponGroups.MAX do
        if not taken[group] then return group end
    end
    return nil
end

--- Bring the groups in line with the guns the ship has: mounts without one
--- are forgotten, and guns in no group yet are given one.
---@param groups table<string, integer>
---@param guns GroupedGun[] in mount order
---@return boolean changed
function WeaponGroups.arrange(groups, guns)
    ---@type table<string, boolean>
    local present = {}
    ---@type table<string, integer>
    local ofKind = {}
    for _, gun in ipairs(guns) do
        present[gun.mountId] = true
        local group = groups[gun.mountId]
        if group and not ofKind[gun.kind] then ofKind[gun.kind] = group end
    end
    local changed = false
    for mountId in pairs(groups) do
        if not present[mountId] then
            groups[mountId] = nil
            changed = true
        end
    end
    for _, gun in ipairs(guns) do
        if not groups[gun.mountId] then
            local group = ofKind[gun.kind] or WeaponGroups.firstFree(groups, guns) or WeaponGroups.MAX
            groups[gun.mountId] = group
            ofKind[gun.kind] = group
            changed = true
        end
    end
    return changed
end

--- Drop one group onto another: its guns join it.
---@param groups table<string, integer>
---@param from integer
---@param to integer
---@return boolean changed
function WeaponGroups.stack(groups, from, to)
    if from == to or to < 1 or to > WeaponGroups.MAX then return false end
    local changed = false
    for mountId, group in pairs(groups) do
        if group == from then
            groups[mountId] = to
            changed = true
        end
    end
    return changed
end

--- Put one gun in a group.
---@param groups table<string, integer>
---@param mountId string
---@param group integer
---@return boolean changed
function WeaponGroups.put(groups, mountId, group)
    if group < 1 or group > WeaponGroups.MAX or not groups[mountId] or groups[mountId] == group then return false end
    groups[mountId] = group
    return true
end

--- Break a group up: its first gun stays, each other takes a free group, as
--- many as there is `room` for.
---@param groups table<string, integer>
---@param guns GroupedGun[]
---@param group integer
---@param room integer
---@return boolean changed
function WeaponGroups.split(groups, guns, group, room)
    local kept, changed = false, false
    for _, gun in ipairs(guns) do
        if groups[gun.mountId] == group then
            if kept then
                local free = WeaponGroups.firstFree(groups, guns)
                if not free or room <= 0 then return changed end
                room = room - 1
                groups[gun.mountId] = free
                changed = true
            end
            kept = true
        end
    end
    return changed
end

return WeaponGroups
