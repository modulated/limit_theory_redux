local ConstructComponents = require("Modules.Constructs.Components")
local Items = require("Shared.Registries.Items")
local MarketSystem = require("Modules.Economy.Systems.MarketSystem")
local PlayerCargo = require("Modules.Economy.Managers.PlayerCargo")
local WeaponClassData = require("Shared.Data.WeaponClassData")

--- What the player's launchers fire: rockets and torpedoes out of the hold,
--- one a launch (res/data/weapons.toml: a class's `ammo`, and how many a
--- launcher is stocked with, `ammo_load`). Guns and beams need none, and
--- other ships are taken to have theirs.
---@class (exact) Magazine
---@field itemFor fun(weaponId: integer|nil): ItemDefinition|nil
---@field left fun(weaponId: integer|nil): integer|nil
local Magazine = {}

---@class (exact) MagazineNeed
---@field item ItemDefinition
---@field short integer units short of a full load

--- What a gun fires, or nil: it needs nothing.
---@param weaponId integer|nil
---@return ItemDefinition|nil
function Magazine.itemFor(weaponId)
    local profile = WeaponClassData.forWeaponId(weaponId)
    return profile and profile.ammo and Items:getByName(profile.ammo) or nil
end

--- How many shots are aboard for a gun (nil: it needs nothing).
---@param weaponId integer|nil
---@return integer|nil
function Magazine.left(weaponId)
    local item = Magazine.itemFor(weaponId)
    return item and PlayerCargo:count(item.id) or nil
end

--- Whether a gun has something to fire.
---@param weapon WeaponDefinition
---@return boolean
function Magazine:has(weapon)
    local left = Magazine.left(weapon.id)
    return left == nil or left > 0
end

--- One launched.
---@param weapon WeaponDefinition
function Magazine:take(weapon)
    local item = Magazine.itemFor(weapon.id)
    if not item then return end
    PlayerCargo:remove(item.id, 1)
    if PlayerCargo:count(item.id) == 0 and Meridian and Meridian.notify then
        Meridian:notify(string.format("Out of %ss. Stations sell more.", item.displayName), { 1.0, 0.7, 0.3 })
    end
end

--- What a ship's launchers are short of.
---@param ship Entity|nil
---@return MagazineNeed[]
function Magazine:needs(ship)
    local loadout = ship and ship:isValid() and ship:get(ConstructComponents.Loadout) or nil
    ---@type MagazineNeed[]
    local needs = {}
    if not loadout then return needs end
    for _, fitted in ipairs(loadout:listAll()) do
        local profile = WeaponClassData.forWeaponId(fitted.weaponId)
        local item = Magazine.itemFor(fitted.weaponId)
        if profile and item then
            ---@type MagazineNeed|nil
            local need = nil
            for _, other in ipairs(needs) do
                if other.item == item then need = other end
            end
            if not need then
                need = { item = item, short = -PlayerCargo:count(item.id) }
                needs[#needs + 1] = need
            end
            need.short = need.short + profile.ammoLoad
        end
    end
    for i = #needs, 1, -1 do
        if needs[i].short <= 0 then table.remove(needs, i) end
    end
    return needs
end

--- What filling up costs here at the best price, less what is in storage.
---@param station Entity
---@param key string
---@param needs MagazineNeed[]
---@return integer
function Magazine:quote(station, key, needs)
    local store = MarketSystem:playerStore(key)
    local cost = 0
    for _, need in ipairs(needs) do
        local buy = math.max(0, need.short - (store and store:count(need.item.id) or 0))
        local ask = MarketSystem:quote(station, need.item.id).ask
        cost = cost + buy * (ask or need.item.startEquilibriumPrice or 0)
    end
    return math.ceil(cost)
end

--- Fill up: out of storage first, then off the market, into the hold.
---@param station Entity
---@param key string
---@param ship Entity
---@param now number the game clock
---@return integer loaded, number spent, string|nil problem
function Magazine:load(station, key, ship, now)
    local store = MarketSystem:playerStore(key)
    local hold = PlayerCargo:get()
    if not store then return 0, 0, "no storage here" end
    local loaded, spent = 0, 0
    ---@type string|nil
    local problem = nil
    for _, need in ipairs(self:needs(ship)) do
        local id = need.item.id
        local short = need.short - store:count(id)
        if short > 0 then
            local result = MarketSystem:buyAtMarket(station, key, id, short)
            spent = spent + result.credits
            if result.filled < short then problem = result.reason or "none on offer" end
        end
        local moved = store:moveTo(hold, id, math.min(need.short, store:count(id)), now)
        if moved < need.short and store:count(id) > 0 then problem = "the hold is full" end
        loaded = loaded + moved
    end
    return loaded, spent, problem
end

return Magazine
