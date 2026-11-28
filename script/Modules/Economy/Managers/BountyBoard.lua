local PlayerWallet = require("Modules.Economy.Managers.PlayerWallet")
local Reputation = require("Modules.NPC.Reputation")

--- Bounty contracts (Config.game.bounties).
---
--- The board: a station posts named pirates, each of a difficulty (a tier,
--- Petty to Kingpin, by the system's hostility), with where it lurks. Taking
--- one on builds the target there (LimitTheoryRedux:spawnBountyTarget): a
--- ship of its tier, tougher and bigger up the list, with escorts. It is
--- tracked in gold on the maps, at the screen edge and on the HUD's guides.
---
--- The kill (the player's, or their own ships'): a voucher, worth the
--- tier's bundle -- credits, standing with security, commendations -- cashed
--- on docking at any station that is not a pirate's, lost if the ship is.
--- The wreck drops prizes (Mk II fittings) as well as its loot.
---
--- Nemeses: a target that gets away (it runs for a gate when badly hurt) or
--- kills the player comes back a tier up, posted again on some board or
--- hunting the player. Notoriety -- the tiers of the targets killed, added up
--- -- makes the pirates come for the player once it is high enough
--- (LimitTheoryRedux:updateRevenge).
---
--- Offers and contracts are the system's (a jump ends them); vouchers,
--- commendations, notoriety and nemeses are the player's, and saved.
---@class BountyBoard
local BountyBoard = {
    offers = {},
    contracts = {},
    -- The player's (saved)
    vouchers = {},       -- { callsign, tier, credits, standing, commendations }
    commendations = 0,
    notoriety = 0,
    kills = 0,
    nemeses = {},        -- callsign -> { callsign, tier, escapes, wins }
}

local ADJECTIVES = { "Grim", "Rusty", "Silent", "Crooked", "Black", "Hollow", "Red", "Lucky",
    "Ragged", "Cold", "Sly", "Mad", "Iron", "Pale", "Wicked", "Lame" }
local NOUNS = { "Kestrel", "Jackal", "Magpie", "Viper", "Hound", "Crow", "Moth", "Lamprey",
    "Shrike", "Weasel", "Gull", "Stoat", "Pike", "Wasp", "Rook", "Eel" }

--- The tiers' colours, Petty (dim) to Kingpin (hot)
local TIER_COLORS = {
    { 0.70, 0.74, 0.80 }, { 0.55, 0.85, 0.55 }, { 0.40, 0.75, 1.00 },
    { 1.00, 0.80, 0.30 }, { 1.00, 0.50, 0.25 }, { 1.00, 0.30, 0.45 },
}

---@return table
local function cfg()
    return Config.game.bounties
end

--- A tier's settings by index (1 Petty .. 6 Kingpin)
---@param index integer
---@return table
function BountyBoard.tier(index)
    local tiers = cfg().tiers
    return tiers[math.max(1, math.min(#tiers, index or 1))]
end

--- A tier's colour {r, g, b}
function BountyBoard.tierColor(index)
    return TIER_COLORS[math.max(1, math.min(#TIER_COLORS, index or 1))]
end

local rng = nil
local function random()
    rng = rng or RNG.FromTime()
    return rng
end

--- A new callsign (not one in use)
local function newCallsign(self)
    for _ = 1, 20 do
        local name = ADJECTIVES[random():getInt(1, #ADJECTIVES)] .. " " .. NOUNS[random():getInt(1, #NOUNS)]
        local used = self.nemeses[name] ~= nil
        for _, o in ipairs(self.offers) do if o.callsign == name then used = true end end
        for _, c in ipairs(self.contracts) do if c.callsign == name then used = true end end
        if not used then return name end
    end
    return ADJECTIVES[random():getInt(1, #ADJECTIVES)] .. " " .. NOUNS[random():getInt(1, #NOUNS)]
end

--- A callsign for a new named pirate (a revenge hunter's).
---@return string
function BountyBoard:newCallsign()
    return newCallsign(self)
end

--- A new game: nothing posted, nothing owed, no one remembering.
function BountyBoard:reset()
    self:resetSystem()
    self.vouchers = {}
    self.commendations = 0
    self.notoriety = 0
    self.kills = 0
    self.nemeses = {}
end

--- A jump: the board is the system's.
function BountyBoard:resetSystem()
    self.offers = {}
    self.contracts = {}
end

------------------------------------------------------------------------------
-- The board

--- Bring the board up to `maxOffers`: a nemesis now and then, the rest new
--- targets of the tiers this system posts.
---@param game table LimitTheoryRedux
function BountyBoard:refresh(game)
    if not game.npcs or not game.npcs.places then return end
    local c = cfg()
    local _, hostility = game:currentHostility()
    local range = c.tiersByHostility[hostility or 1] or { 1, 2 }

    -- A nemesis, if one is not already posted or hunted here
    if #self.offers < c.maxOffers and random():getUniform() < (c.nemesisPostChance or 0.5) then
        for name, n in pairs(self.nemeses) do
            local busy = false
            for _, o in ipairs(self.offers) do if o.callsign == name then busy = true end end
            for _, k in ipairs(self.contracts) do if k.callsign == name then busy = true end end
            if not busy and not n.posted then
                n.posted = true -- once per system visit
                self:post(game, n.tier, name, n)
                break
            end
        end
    end
    while #self.offers < c.maxOffers do
        if not self:post(game, random():getInt(range[1], range[2]), newCallsign(self)) then break end
    end
end

--- Put an offer up: where the target lurks, its tier, its worth.
---@return table|nil offer
function BountyBoard:post(game, tierIndex, callsign, nemesis)
    local spot = game.npcs:startingSpot("pirate")
    if not spot then return nil end
    local t = BountyBoard.tier(tierIndex)
    local offer = {
        tier = tierIndex,
        tierName = t.name,
        callsign = callsign,
        kind = nemesis and "Nemesis" or (t.role == "pirateScout" and "Pirate scout" or "Pirate"),
        reward = t.credits,
        spot = spot,
        area = game:areaOf(spot),
        nemesis = nemesis,
    }
    self.offers[#self.offers + 1] = offer
    return offer
end

--- Take an offer on: the target is built where it lurks.
---@param offer table
---@param game table LimitTheoryRedux
---@return boolean, string|nil reason
function BountyBoard:accept(offer, game)
    if #self.contracts >= cfg().maxContracts then return false, "you have as many contracts as you can work" end
    for i, o in ipairs(self.offers) do
        if o == offer then
            local record = game and game:spawnBountyTarget(offer)
            if not record then return false, "the target could not be found" end
            table.remove(self.offers, i)
            offer.record = record
            self.contracts[#self.contracts + 1] = offer
            return true
        end
    end
    return false, "the offer is gone"
end

--- Give a contract up (its target flies on, and goes with the system).
---@param contract table
function BountyBoard:abandon(contract)
    for i, c in ipairs(self.contracts) do
        if c == contract then
            table.remove(self.contracts, i)
            return
        end
    end
end

--- The contract on a ship, or nil.
---@param record table|nil
---@return table|nil
function BountyBoard:contractOn(record)
    if not record then return nil end
    for _, c in ipairs(self.contracts) do
        if c.record == record then return c end
    end
    return nil
end

--- Track a ship as a contract without the board (a revenge leader): its
--- kill earns a voucher like any.
---@param record table
---@param tierIndex integer
---@param callsign string
---@param nemesis table|nil
function BountyBoard:track(record, tierIndex, callsign, nemesis)
    local t = BountyBoard.tier(tierIndex)
    local contract = {
        tier = tierIndex, tierName = t.name, callsign = callsign, kind = nemesis and "Nemesis" or "Hunter",
        reward = t.credits, record = record, nemesis = nemesis, revenge = true,
    }
    self.contracts[#self.contracts + 1] = contract
    return contract
end

------------------------------------------------------------------------------
-- The kill, the voucher, the cash-in

--- A contracted ship was killed by the player or their ships: a voucher.
---@param record table
---@return table|nil contract, table|nil voucher
function BountyBoard:claim(record)
    local contract = self:contractOn(record)
    if not contract then return nil end
    self:abandon(contract)
    local t = BountyBoard.tier(contract.tier)
    local voucher = {
        callsign = contract.callsign,
        tier = contract.tier,
        credits = t.credits,
        standing = t.standing,
        commendations = t.commendations,
    }
    self.vouchers[#self.vouchers + 1] = voucher
    self.notoriety = self.notoriety + contract.tier
    self.kills = self.kills + 1
    -- A nemesis killed is done with
    self.nemeses[contract.callsign] = nil
    return contract, voucher
end

--- The vouchers in hand: how many, and what they come to.
---@return integer count, integer credits, integer commendations
function BountyBoard:voucherTotal()
    local credits, comm = 0, 0
    for _, v in ipairs(self.vouchers) do
        credits = credits + v.credits
        comm = comm + v.commendations
    end
    return #self.vouchers, credits, comm
end

--- Docked at a station that pays: every voucher cashed. Returns what was
--- paid, or nil with none to cash.
---@return table|nil { count, credits, standing, commendations }
function BountyBoard:cash()
    if #self.vouchers == 0 then return nil end
    local paid = { count = #self.vouchers, credits = 0, standing = 0, commendations = 0 }
    for _, v in ipairs(self.vouchers) do
        paid.credits = paid.credits + v.credits
        paid.standing = paid.standing + v.standing
        paid.commendations = paid.commendations + v.commendations
        PlayerWallet:add(v.credits, string.format("Bounty voucher: '%s'", v.callsign))
    end
    Reputation:modify(Config.game.economy.bountyIssuer or "security", paid.standing)
    self.commendations = self.commendations + paid.commendations
    self.vouchers = {}
    return paid
end

--- The ship is lost: the vouchers aboard with it. Returns how many.
---@return integer
function BountyBoard:loseVouchers()
    local n = #self.vouchers
    self.vouchers = {}
    return n
end

------------------------------------------------------------------------------
-- Prizes

--- The Mk II fittings, by kind, for prizes and requisitions.
---@return table[] fittings
function BountyBoard.prizePool()
    local Fittings = require("Shared.Registries.Fittings")
    local pool = {}
    for _, f in ipairs(Fittings:getAll()) do
        if f.prize then pool[#pool + 1] = f end
    end
    table.sort(pool, function(a, b) return a.id < b.id end)
    return pool
end

--- What a target of a tier leaves in its wreck: Mk II fittings.
---@param tierIndex integer
---@param roll table|nil an RNG
---@return table[] { id, units } items
function BountyBoard.rollPrizes(tierIndex, roll)
    roll = roll or random()
    local t = BountyBoard.tier(tierIndex)
    local weapons, modules = {}, {}
    for _, f in ipairs(BountyBoard.prizePool()) do
        if f.slot == "weapon" and not f.tool then weapons[#weapons + 1] = f else modules[#modules + 1] = f end
    end
    local out = {}
    local chance = t.prize or 0
    while chance > 0 do
        if roll:getUniform() < math.min(1, chance) then
            local fromWeapons = #weapons > 0 and (roll:getUniform() < (t.weaponShare or 0.3) or #modules == 0)
            local list = fromWeapons and weapons or modules
            if #list > 0 then
                local f = list[roll:getInt(1, #list)]
                out[#out + 1] = { id = f.itemId, units = 1 }
            end
        end
        chance = chance - 1
    end
    return out
end

--- What a Mk II costs in commendations at the requisitions.
---@param f table FittingDefinition
---@return integer
function BountyBoard.requisitionPrice(f)
    local p = cfg().requisitionPrice
    if f.tool then return p.tool end
    if f.slot ~= "weapon" then return p.module end
    local size = tostring(f.sizeClass or "m"):lower()
    if size == "xl" then return p.weaponXL end
    if size == "l" then return p.weaponL end
    return p.weaponM
end

--- Buy a Mk II with commendations, into a hangar.
---@param f table FittingDefinition
---@param hangar table a StockComponent
---@return boolean, string|nil reason
function BountyBoard:requisition(f, hangar)
    local price = BountyBoard.requisitionPrice(f)
    if self.commendations < price then return false, "not enough commendations" end
    if not hangar then return false, "no hangar here" end
    if hangar:add(f.itemId, 1) < 1 then return false, "no room in the hangar" end
    self.commendations = self.commendations - price
    return true
end

------------------------------------------------------------------------------
-- Escapes and nemeses

--- A target that got away (or killed the player): it remembers, and comes
--- back a tier up.
---@param contract table
---@param how string "escaped" or "won"
---@return table nemesis
function BountyBoard:promote(contract, how)
    local n = self.nemeses[contract.callsign] or { callsign = contract.callsign, tier = contract.tier,
        escapes = 0, wins = 0 }
    n.tier = math.min(#cfg().tiers, math.max(n.tier, contract.tier) + 1)
    if how == "won" then n.wins = n.wins + 1 else n.escapes = n.escapes + 1 end
    n.posted = nil
    self.nemeses[contract.callsign] = n
    return n
end

--- The highest-tier nemesis, or nil.
---@return table|nil
function BountyBoard:topNemesis()
    local best
    for _, n in pairs(self.nemeses) do
        if not best or n.tier > best.tier then best = n end
    end
    return best
end

--- Contracts whose ship is gone: an escape (it reached a gate) promotes it
--- to a nemesis; any other end (someone else's kill) makes it void.
--- Returns the callsigns of each.
---@return string[] void, table[] escaped (nemeses)
function BountyBoard:voidGone()
    local void, escaped = {}, {}
    for i = #self.contracts, 1, -1 do
        local c = self.contracts[i]
        if c.record.removed or c.record.dead then
            table.remove(self.contracts, i)
            if c.record.escaped then
                escaped[#escaped + 1] = self:promote(c, "escaped")
            else
                void[#void + 1] = c.callsign
            end
        end
    end
    return void, escaped
end

------------------------------------------------------------------------------
-- Saving

---@return table
function BountyBoard:snapshot()
    local nemeses = {}
    for name, n in pairs(self.nemeses) do
        nemeses[#nemeses + 1] = { callsign = name, tier = n.tier, escapes = n.escapes, wins = n.wins }
    end
    local vouchers = {}
    for _, v in ipairs(self.vouchers) do
        vouchers[#vouchers + 1] = { callsign = v.callsign, tier = v.tier, credits = v.credits,
            standing = v.standing, commendations = v.commendations }
    end
    return {
        vouchers = vouchers,
        commendations = self.commendations,
        notoriety = self.notoriety,
        kills = self.kills,
        nemeses = nemeses,
    }
end

---@param state table|nil
function BountyBoard:restore(state)
    self:reset()
    if not state then return end
    self.commendations = tonumber(state.commendations) or 0
    self.notoriety = tonumber(state.notoriety) or 0
    self.kills = tonumber(state.kills) or 0
    for _, v in ipairs(state.vouchers or {}) do
        self.vouchers[#self.vouchers + 1] = {
            callsign = v.callsign, tier = tonumber(v.tier) or 1, credits = tonumber(v.credits) or 0,
            standing = tonumber(v.standing) or 0, commendations = tonumber(v.commendations) or 0,
        }
    end
    for _, n in ipairs(state.nemeses or {}) do
        if n.callsign then
            self.nemeses[n.callsign] = { callsign = n.callsign, tier = tonumber(n.tier) or 1,
                escapes = tonumber(n.escapes) or 0, wins = tonumber(n.wins) or 0 }
        end
    end
end

return BountyBoard
