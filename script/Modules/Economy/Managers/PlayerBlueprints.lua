local Productions = require("Shared.Registries.Productions")
local ProductionDefinition = require("Shared.Types.ProductionDefinition")
local PlayerWallet = require("Modules.Economy.Managers.PlayerWallet")

--- The player's Blueprint Library:
---   * Permanent Schematics (BPOs): unlocked once, usable at any station with
---     manufacturing capacity. Completing runs builds automatic Mastery
---     (Novice -> Skilled -> Master) for faster builds and lower fees — no
---     tedious ME/TE research queues.
---   * Overclocked Copies (BPCs): limited-run schematics (e.g. looted from
---     bounties or wrecks) that build 25% faster with 0% station fee.
---@class PlayerBlueprints
local PlayerBlueprints = {
    owned = {},  -- recipeId -> { runs = integer }
    copies = {}, -- recipeId -> integer (remaining BPC runs)
}

local function recipeOutputValue(recipe)
    local value = 0
    for _, entry in ipairs(recipe.outputs or {}) do
        local price = entry.item.startEquilibriumPrice or Config.game.trade.defaultPrice
        value = value + price * entry.count
    end
    return value
end

--- Starter schematics unlocked on a new career (basic alloys & materials so
--- a miner can immediately transition into manufacturing).
function PlayerBlueprints:reset()
    self.owned = {}
    self.copies = {}
    for _, recipe in ipairs(Productions:getAll()) do
        if recipe.class == ProductionDefinition.Class.Factory then
            local val = recipeOutputValue(recipe)
            if val > 0 and val <= 350 then
                self.owned[recipe.id] = { runs = 0 }
            end
        end
    end
end

function PlayerBlueprints:ensureInit()
    if next(self.owned) == nil and next(self.copies) == nil then
        self:reset()
    end
end

---@param recipeId integer
---@return boolean
function PlayerBlueprints:owns(recipeId)
    self:ensureInit()
    return self.owned[recipeId] ~= nil
end

---@param recipeId integer
---@return integer
function PlayerBlueprints:copyRuns(recipeId)
    self:ensureInit()
    return self.copies[recipeId] or 0
end

---@param recipeId integer
---@return boolean
function PlayerBlueprints:canBuild(recipeId)
    return self:owns(recipeId) or self:copyRuns(recipeId) > 0
end

local function recipeInputValue(recipe)
    local value = 0
    for _, entry in ipairs(recipe.inputs or {}) do
        local price = entry.item.startEquilibriumPrice or Config.game.trade.defaultPrice
        value = value + price * entry.count
    end
    return value
end

--- What one run of a recipe earns a renter at equilibrium prices: the
--- outputs less the inputs and the station's cut (no Mastery).
---@param recipe ProductionDefinition
---@return number
function PlayerBlueprints.runMargin(recipe)
    local out = recipeOutputValue(recipe)
    local cfg = Config.game.factory
    local fee = math.max(cfg.rentMinFee, math.ceil(out * cfg.rentShare))
    return out - recipeInputValue(recipe) - fee
end

--- Purchase price of a permanent schematic (BPO): what `paybackRuns` runs
--- of it earn at equilibrium prices (Config.game.factory.licence), so every
--- licence pays for itself after the same number of runs of its class. A
--- recipe with a thin margin (or none) is priced off `minMarginShare` of its
--- output instead, so it is never close to free.
---@param recipe ProductionDefinition
---@return integer
function PlayerBlueprints.licenseCost(recipe)
    local cfg = Config.game.factory.licence
    local perRun = math.max(PlayerBlueprints.runMargin(recipe), recipeOutputValue(recipe) * cfg.minMarginShare)
    local runs = cfg.paybackRuns[recipe.class] or cfg.paybackRuns.Factory
    return math.max(cfg.minimum, math.floor(perRun * runs / 50 + 0.5) * 50)
end

--- Buy a permanent schematic (BPO) into the library.
---@param recipe ProductionDefinition
---@return boolean ok, string|nil reason
function PlayerBlueprints:buyLicense(recipe)
    self:ensureInit()
    if not recipe then return false, "invalid blueprint" end
    if self.owned[recipe.id] then return false, "already owned" end
    local cost = PlayerBlueprints.licenseCost(recipe)
    if not PlayerWallet:has(cost) then
        return false, string.format("need %s", PlayerWallet.format(cost))
    end
    PlayerWallet:remove(cost, "Blueprint: " .. recipe.displayName)
    self.owned[recipe.id] = { runs = 0 }
    return true
end

--- Award limited-run Overclocked BPCs (e.g. from bounty targets / loot).
---@param recipeId integer
---@param runs integer
function PlayerBlueprints:grantCopy(recipeId, runs)
    self:ensureInit()
    runs = math.max(1, math.floor(runs or 1))
    self.copies[recipeId] = (self.copies[recipeId] or 0) + runs
end

--- Consume 1 BPC run if using a copy (returns true if a copy run was used).
---@param recipeId integer
---@return boolean
function PlayerBlueprints:consumeCopy(recipeId)
    local rem = self.copies[recipeId] or 0
    if rem <= 0 then return false end
    if rem <= 1 then
        self.copies[recipeId] = nil
    else
        self.copies[recipeId] = rem - 1
    end
    return true
end

--- Record a completed run for Mastery progression.
---@param recipeId integer
function PlayerBlueprints:recordCompletion(recipeId)
    self:ensureInit()
    local entry = self.owned[recipeId]
    if entry then
        entry.runs = (entry.runs or 0) + 1
    end
end

--- Mastery tier & bonuses for an owned schematic:
---   Novice  (0-2 runs): 1.00x speed, 1.00x fee
---   Skilled (3-9 runs): 1.10x speed, 0.80x fee
---   Master  (10+ runs): 1.20x speed, 0.60x fee, 10% bonus unit chance
---@param recipeId integer
---@return table { tier = string, runs = integer, speedMult = number, feeMult = number, bonusChance = number }
function PlayerBlueprints:mastery(recipeId)
    self:ensureInit()
    local entry = self.owned[recipeId]
    local runs = entry and (entry.runs or 0) or 0
    if runs >= 10 then
        return { tier = "Master", runs = runs, speedMult = 1.20, feeMult = 0.60, bonusChance = 0.10 }
    elseif runs >= 3 then
        return { tier = "Skilled", runs = runs, speedMult = 1.10, feeMult = 0.80, bonusChance = 0.0 }
    end
    return { tier = "Novice", runs = runs, speedMult = 1.00, feeMult = 1.00, bonusChance = 0.0 }
end

--- Pick a random mid/high-tier Factory or Drydock blueprint for a BPC drop.
---@param rng RNG|nil
---@return ProductionDefinition|nil
function PlayerBlueprints:randomDrop(rng)
    local pool = {}
    for _, recipe in ipairs(Productions:getAll()) do
        if recipe.class == ProductionDefinition.Class.Factory
            or recipe.class == ProductionDefinition.Class.Drydock then
            if recipeOutputValue(recipe) >= 400 then
                pool[#pool + 1] = recipe
            end
        end
    end
    if #pool == 0 then return nil end
    local idx = rng and rng:getInt(1, #pool) or math.random(1, #pool)
    return pool[idx]
end

function PlayerBlueprints:save()
    self:ensureInit()
    local ownedOut, copiesOut = {}, {}
    for id, data in pairs(self.owned) do
        ownedOut[tostring(id)] = { runs = data.runs or 0 }
    end
    for id, runs in pairs(self.copies) do
        if runs > 0 then copiesOut[tostring(id)] = runs end
    end
    return { owned = ownedOut, copies = copiesOut }
end

function PlayerBlueprints:restore(data)
    self:reset()
    if not data then return end
    if data.owned then
        self.owned = {}
        for id, entry in pairs(data.owned) do
            self.owned[tonumber(id) or id] = { runs = entry.runs or 0 }
        end
    end
    if data.copies then
        self.copies = {}
        for id, runs in pairs(data.copies) do
            if (runs or 0) > 0 then
                self.copies[tonumber(id) or id] = runs
            end
        end
    end
end

return PlayerBlueprints
