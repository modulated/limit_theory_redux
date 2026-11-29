local Items = require("Shared.Registries.Items")

--- Stolen goods and contraband (Config.game.smuggling).
---
--- What the player takes from a lawful ship -- a cargo demand, the wreck of
--- one they destroyed -- is hot for a while: lots of `units` of an item,
--- each cooling at its own time. No lawful market buys hot goods (the
--- player's hot units of an item are held back from what they can sell
--- there); the pirates' fence does, at a cut. Contraband is always
--- unlawful. A security scan confiscates both from the hold.
---@class StolenGoods
local StolenGoods = {
    lots = {}, -- { itemId, units, coolsAt }
}

local function cfg() return Config.game.smuggling end

function StolenGoods:reset()
    self.lots = {}
end

--- Whether an item is contraband.
---@param itemId integer
---@return boolean
function StolenGoods.isContraband(itemId)
    local def = Items:getDefinition(itemId)
    return def ~= nil and def.group == cfg().contrabandGroup
end

--- Some goods just stolen.
function StolenGoods:add(itemId, units, now)
    if units <= 0 then return end
    self.lots[#self.lots + 1] = { itemId = itemId, units = units, coolsAt = now + cfg().hotTime }
end

--- How many units of an item are hot now.
---@return integer
function StolenGoods:hot(itemId, now)
    local n = 0
    for _, lot in ipairs(self.lots) do
        if lot.itemId == itemId and (not now or lot.coolsAt > now) then n = n + lot.units end
    end
    return n
end

--- When the hottest lot of an item cools (nil: none hot).
function StolenGoods:coolsAt(itemId)
    local t
    for _, lot in ipairs(self.lots) do
        if lot.itemId == itemId then t = math.max(t or 0, lot.coolsAt) end
    end
    return t
end

--- How many of `have` units of an item a lawful market would take now.
---@return integer
function StolenGoods:sellable(itemId, have, now)
    if StolenGoods.isContraband(itemId) then return 0 end
    return math.max(0, have - self:hot(itemId, now))
end

--- Hot units gone (sold to the fence, confiscated): the oldest lots first.
function StolenGoods:consume(itemId, units)
    for i = 1, #self.lots do
        if units <= 0 then break end
        local lot = self.lots[i]
        if lot.itemId == itemId then
            local k = math.min(lot.units, units)
            lot.units = lot.units - k
            units = units - k
        end
    end
    for i = #self.lots, 1, -1 do
        if self.lots[i].units <= 0 then table.remove(self.lots, i) end
    end
end

--- What a scan of a hold finds: { itemId, units, contraband } each.
---@param hold StockComponent
---@return table[]
function StolenGoods:findIn(hold, now)
    local found = {}
    for _, entry in ipairs(hold:list()) do
        local id = entry.item.id
        if StolenGoods.isContraband(id) then
            found[#found + 1] = { itemId = id, units = entry.units, contraband = true }
        else
            local hot = math.min(entry.units, self:hot(id, now))
            if hot > 0 then found[#found + 1] = { itemId = id, units = hot } end
        end
    end
    return found
end

--- Each step: lots that have cooled go.
function StolenGoods:update(now)
    for i = #self.lots, 1, -1 do
        if self.lots[i].coolsAt <= now then table.remove(self.lots, i) end
    end
end

function StolenGoods:snapshot()
    local out = {}
    for _, lot in ipairs(self.lots) do out[#out + 1] = { item = lot.itemId, units = lot.units, cools = lot.coolsAt } end
    return { lots = out }
end

function StolenGoods:restore(state)
    self:reset()
    for _, lot in ipairs(state and state.lots or {}) do
        local id, units, cools = tonumber(lot.item), tonumber(lot.units), tonumber(lot.cools)
        if id and units and cools then self.lots[#self.lots + 1] = { itemId = id, units = units, coolsAt = cools } end
    end
end

return StolenGoods
