local Items = require("Shared.Registries.Items")

--- Stolen goods and contraband (Config.game.smuggling).
---
--- What the player takes from a lawful ship -- a cargo demand, the wreck of
--- one they destroyed -- is hot for a while. Hot is kept per unit, with the
--- store the goods are in (StockComponent's hot lots): moving stolen goods
--- from the hold to a hangar takes their heat along, and goods the player
--- came by honestly are never held back with them. No market buys hot
--- units (only clean ones are sold); the pirates' fence does, at a cut.
--- Contraband is always unlawful. A security scan confiscates both from the
--- hold, except what a smuggler's hold hides (the `hiddenCargo` fit stat).
---@class StolenGoods
local StolenGoods = {}

local function cfg() return Config.game.smuggling end

--- Whether an item is contraband.
---@param itemId integer
---@return boolean
function StolenGoods.isContraband(itemId)
    local def = Items:getDefinition(itemId)
    return def ~= nil and def.group == cfg().contrabandGroup
end

--- Goods just stolen, now in `stock`: hot from now.
---@param stock StockComponent
---@param itemId integer
---@param units integer
---@param now number the game clock
function StolenGoods.mark(stock, itemId, units, now)
    stock:addHot(itemId, units, now + cfg().hotTime)
end

--- How many units of an item in `stock` are hot now.
function StolenGoods.hot(stock, itemId, now)
    return stock and stock:hotCount(itemId, now) or 0
end

--- When the last hot units of an item in `stock` cool (nil: none hot).
function StolenGoods.coolsAt(stock, itemId, now)
    return stock and stock:hotUntil(itemId, now) or nil
end

--- How many units of an item in `stock` a market will take now: the clean
--- ones (none of contraband).
---@return integer
---@param stock StockComponent|nil
---@param itemId integer
---@param now number the game clock
function StolenGoods.sellable(stock, itemId, now)
    if not stock or StolenGoods.isContraband(itemId) then return 0 end
    return math.max(0, stock:count(itemId) - stock:hotCount(itemId, now))
end

--- What a scan of a hold finds: { itemId, units, contraband } each -- after
--- the smuggler's hold has hidden what it can (`hidden` tonnes, the goods
--- worth most a tonne first). Second result: how much it hid ({ id, units }).
---@param hold StockComponent
---@param now number
---@param hidden number|nil tonnes a scan cannot see
---@return table[] found, table[] concealed
function StolenGoods.scan(hold, now, hidden)
    local illegal = {}
    for _, entry in ipairs(hold:list()) do
        local id = entry.item.id
        local contraband = StolenGoods.isContraband(id)
        local units = contraband and entry.units or math.min(entry.units, hold:hotCount(id, now))
        if units > 0 then
            local mass = math.max(1e-6, entry.item.mass or 1)
            illegal[#illegal + 1] = { itemId = id, units = units, contraband = contraband, mass = mass,
                worth = (entry.item.startEquilibriumPrice or 1) / mass }
        end
    end
    table.sort(illegal, function(a, b) return a.worth > b.worth end)
    local room = hidden or 0
    local found, concealed = {}, {}
    for _, f in ipairs(illegal) do
        local hide = math.min(f.units, math.floor(room / f.mass + 1e-9))
        if hide > 0 then
            room = room - hide * f.mass
            concealed[#concealed + 1] = { id = f.itemId, units = hide }
        end
        if f.units - hide > 0 then
            found[#found + 1] = { itemId = f.itemId, units = f.units - hide, contraband = f.contraband }
        end
    end
    return found, concealed
end

------------------------------------------------------------------------------
-- Saving: hot lots go with their stores (SaveGame's stockOut). An older
-- save kept them in one list, for the hold: they are put back there.

function StolenGoods:reset() end

function StolenGoods:snapshot() return nil end

function StolenGoods:restore(state)
    if not state or not state.lots then return end
    local hold = require("Modules.Economy.Managers.PlayerCargo"):get()
    for _, lot in ipairs(state.lots) do
        local id, units, cools = tonumber(lot.item), tonumber(lot.units), tonumber(lot.cools)
        if id and units and cools then hold:addHot(math.floor(id), math.floor(units), cools) end
    end
end

return StolenGoods
