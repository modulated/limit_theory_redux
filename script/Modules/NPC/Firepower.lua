local LoadoutRangePolicy = require("Shared.Helpers.LoadoutRangePolicy")

--- How heavily armed the ships in the scene are: the damage their guns do
--- each second, all of them firing and hitting.
---@class (exact) Firepower
---@field of fun(battery: WeaponBattery|nil): number
---@field byShip fun(game: Meridian): table<EntityId, number>
local Firepower = {}

--- Of one ship.
---@param battery WeaponBattery|nil
---@return number
function Firepower.of(battery)
    local total = 0
    for _, weapon in ipairs(LoadoutRangePolicy.collectBatteryWeapons(battery)) do
        total = total + LoadoutRangePolicy.weaponRawDps(weapon)
    end
    return total
end

--- Of every armed ship here, by its entity's id.
---@param game Meridian
---@return table<EntityId, number>
function Firepower.byShip(game)
    ---@type table<EntityId, number>
    local all = {}
    for _, battery in ipairs(game.weaponCombat and game.weaponCombat:getBatteries() or {}) do
        if battery.ship and not battery.ship.stationArchetype then all[battery.ship.id] = Firepower.of(battery) end
    end
    return all
end

return Firepower
