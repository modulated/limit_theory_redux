local PlayerWallet = require("Modules.Economy.Managers.PlayerWallet")
local PlayerCargo = require("Modules.Economy.Managers.PlayerCargo")
local PlayerFactories = require("Modules.Economy.Managers.PlayerFactories")
local Reputation = require("Modules.NPC.Reputation")
local Items = require("Shared.Registries.Items")

--- Station contracts: what a station asks of the player (Config.game.contracts).
---
---   courier   sealed cargo to a station up to `range` jumps away; a deposit
---             held until delivered, lost with the cargo or the deadline
---   procure   N of a good this station's lines use, brought here
---   mining    N of an ore brought here (one this system lacks pays a rare
---             premium)
---   escort    a named trader seen safely to another station or out through
---             a gate, pirates ambushing it on the way
---             (LimitTheoryRedux:updateEscorts flies it)
---
--- A contract is a record (where, what, until when), saved with the game;
--- an escort's ship lives only in its system, and the contract ends with it.
--- Every station keeps its own board, drawn afresh every `refresh` seconds.
---@class ContractBoard
local ContractBoard = {
    boards = {},      -- station key -> { offers = {}, drawnAt }
    contracts = {},
    nextId = 1,
    completed = 0,
}

local SEALED = "Sealed Cargo"
local KIND_NAMES = { courier = "Courier", procure = "Procurement", mining = "Mining", escort = "Escort",
    raid = "Raid", hit = "Hit", smuggle = "Smuggling" }
ContractBoard.KIND_NAMES = KIND_NAMES
local KIND_COLORS = {
    courier = { 0.55, 0.80, 1.00 }, procure = { 0.95, 0.75, 0.35 },
    mining = { 0.85, 0.60, 0.35 }, escort = { 0.45, 0.95, 0.60 },
    raid = { 1.00, 0.45, 0.35 }, hit = { 1.00, 0.30, 0.45 }, smuggle = { 0.80, 0.55, 1.00 },
}
function ContractBoard.kindColor(kind) return KIND_COLORS[kind] or { 0.8, 0.8, 0.8 } end

--- Kinds that carry goods to another station (a courier, a smuggler).
function ContractBoard.carries(kind) return kind == "courier" or kind == "smuggle" end
--- Kinds whose target is a ship to destroy (the hideouts' raids and hits).
function ContractBoard.isMark(kind) return kind == "raid" or kind == "hit" end
--- Kinds that live with their system's ships (not saved; void on leaving).
local function ofTheSystem(kind) return kind == "escort" or ContractBoard.isMark(kind) end

--- Where a contract is handed in: key, label, system.
function ContractBoard.handInAt(k)
    if ContractBoard.carries(k.kind) then return k.destKey, k.destLabel, k.destSystem end
    return k.issuerKey, k.issuerLabel, k.issuerSystem
end

local HIT_NAMES = { "Varga", "Oyelaran", "Kessler", "Mbeki", "Sorensen", "Achebe", "Delacroix", "Halvorsen" }

local CALL_A = { "Steady", "Bright", "Patient", "Honest", "Swift", "Golden", "Quiet", "Far" }
local CALL_B = { "Mule", "Barge", "Heron", "Ox", "Lark", "Tortoise", "Pelican", "Drover" }

local function cfg() return Config.game.contracts end

local rng = nil
local function random()
    rng = rng or RNG.FromTime()
    return rng
end
local function between(r, range) return range[1] + (range[2] - range[1]) * r:getUniform() end
local function roundTo(n, step) return math.floor(n / step + 0.5) * step end

--- A new game.
function ContractBoard:reset()
    self.boards = {}
    self.contracts = {}
    self.nextId = 1
    self.completed = 0
end

--- The sealed-cargo item.
local function sealedItem()
    return Items:getByName(SEALED) or Items.byName and Items.byName[SEALED:gsub("[^%w]", "")]
end

------------------------------------------------------------------------------
-- Drawing a station's board

--- What a station's lines use (its recipes' inputs, not waste or virtual).
local function stationNeeds(station)
    local Economy = require("Modules.Economy.Components")
    local production = station and station:get(Economy.Production)
    local seen, out = {}, {}
    for _, recipe in ipairs(production and production:getRecipes() or {}) do
        for _, input in ipairs(recipe.inputs or {}) do
            local item = input.item
            if item and not seen[item.id] and item.group ~= "Waste" and item.group ~= "Virtual"
                and item.group ~= "Raw Materials" then
                seen[item.id] = true
                out[#out + 1] = item
            end
        end
    end
    return out
end

--- The ores there are (any system), and which this one has.
local function oreChoices(game)
    local here = {}
    for _, id in ipairs(game.systemOreIds and game:systemOreIds() or {}) do here[id] = true end
    local all = {}
    for _, def in pairs(Items.byName or {}) do
        if def.group == "Raw Materials" and def.startEquilibriumPrice then all[#all + 1] = def end
    end
    table.sort(all, function(a, b) return a.id < b.id end)
    return all, here
end

--- The stations a courier can go to: other stations here, and those of
--- systems within reach (their ledgers: GalaxyEconomy).
local function courierDestinations(game, dock)
    local BountyBoard = require("Modules.Economy.Managers.BountyBoard")
    local GalaxyEconomy = require("Modules.Economy.Managers.GalaxyEconomy")
    local out = {}
    for _, d in ipairs(game.npcs and game.npcs.places and game.npcs.places.docks or {}) do
        if d.key and d.key ~= dock.key and not d.outpost and not d.hideout then
            out[#out + 1] = { key = d.key, label = d.label, systemId = game.currentSystemId, jumps = 0 }
        end
    end
    for key, ledger in pairs(GalaxyEconomy.stations or {}) do
        if ledger.systemId ~= game.currentSystemId then
            local j = BountyBoard.jumpsBetween(game.galaxy, game.currentSystemId, ledger.systemId)
            if j and j >= 1 and j <= cfg().range then
                out[#out + 1] = { key = key, label = ledger.label, systemId = ledger.systemId, jumps = j }
            end
        end
    end
    table.sort(out, function(a, b) return a.key < b.key end)
    return out
end

local function systemName(game, id)
    local system = game.galaxy and game.galaxy.systems[id]
    return system and system.name or "?"
end

--- One new offer of a kind for a station, or nil if it has nothing of the kind.
function ContractBoard:draw(game, dock, kind)
    local r = random()
    local c = cfg()
    local now = game.simTime or 0
    local offer = {
        kind = kind, issuerKey = dock.key, issuerLabel = dock.label, issuerSystem = game.currentSystemId,
        issuerFaction = dock.faction,
    }
    if kind == "courier" then
        local dests = courierDestinations(game, dock)
        if #dests == 0 then return nil end
        local d = dests[r:getInt(1, #dests)]
        local cc = c.courier
        local units = r:getInt(cc.packages[1], cc.packages[2])
        local item = sealedItem()
        if not item then return nil end
        local tonnes = units * (item.mass or 5)
        offer.itemId, offer.units = item.id, units
        offer.destKey, offer.destLabel, offer.destSystem = d.key, d.label, d.systemId
        offer.jumps = d.jumps
        offer.reward = roundTo(cc.base + cc.perJump * d.jumps + cc.perTonne * tonnes, 50)
        offer.collateral = roundTo(offer.reward * cc.collateral, 100)
        offer.duration = cc.time.base + cc.time.perJump * d.jumps
        offer.title = string.format("Carry %d t of sealed cargo to %s%s", tonnes, d.label,
            d.jumps > 0 and (" in " .. systemName(game, d.systemId)) or "")
    elseif kind == "procure" then
        local needs = stationNeeds(dock.entity)
        if #needs == 0 then return nil end
        local item = needs[r:getInt(1, #needs)]
        local price = item.startEquilibriumPrice or Config.game.trade.defaultPrice
        local units = math.max(1, math.floor(between(r, c.procure.value) / math.max(1, price)))
        offer.itemId, offer.units = item.id, units
        offer.reward = roundTo(units * price * between(r, c.procure.premium), 50)
        offer.duration = between(r, c.procure.time)
        offer.title = string.format("Bring %d %s here", units, item.displayName)
    elseif kind == "mining" then
        local all, here = oreChoices(game)
        if #all == 0 then return nil end
        local item = all[r:getInt(1, #all)]
        local rare = not here[item.id]
        local units = r:getInt(c.mining.units[1], c.mining.units[2])
        local price = item.startEquilibriumPrice or Config.game.trade.defaultPrice
        offer.itemId, offer.units, offer.rare = item.id, units, rare
        offer.reward = roundTo(units * price * between(r, rare and c.mining.rarePremium or c.mining.localPremium), 50)
        offer.duration = between(r, c.mining.time)
        offer.title = string.format("Bring %d %s here%s", units, item.displayName,
            rare and " (not mined in this system)" or "")
    elseif kind == "escort" then
        -- To another station here, or out through a gate
        local places = game.npcs and game.npcs.places or {}
        local targets = {}
        for _, d in ipairs(places.docks or {}) do
            if d.key ~= dock.key and not d.outpost then
                targets[#targets + 1] = { kind = "station", key = d.key, label = d.label, position = d.position }
            end
        end
        for _, g in ipairs(places.gates or {}) do
            targets[#targets + 1] = { kind = "gate", label = "the gate to " .. (g.destination and g.destination.name or "?"),
                gateTo = g.destination and g.destination.id, position = g.position }
        end
        if #targets == 0 then return nil end
        local t = targets[r:getInt(1, #targets)]
        local _, hostility = game:currentHostility()
        local ec = c.escort
        local ambushes = r:getInt(ec.ambushes[1], ec.ambushes[2]) + ((hostility or 0) >= 3 and 1 or 0)
        offer.escortTo = t
        offer.ambushes = ambushes
        offer.convoy = CALL_A[r:getInt(1, #CALL_A)] .. " " .. CALL_B[r:getInt(1, #CALL_B)]
        offer.reward = roundTo(ec.base + ec.perAmbush * ambushes, 50)
        offer.duration = ec.time
        offer.title = string.format("See the trader '%s' safely to %s", offer.convoy, t.label)
    elseif kind == "raid" or kind == "hit" then
        -- A ship to destroy, here: a trader (raid) or a security captain (hit)
        local hc = Config.game.hideouts[kind]
        offer.escorts = r:getInt(hc.escorts[1], hc.escorts[2])
        offer.reward = roundTo(hc.base + hc.perEscort * offer.escorts, 50)
        offer.duration = hc.time
        if kind == "raid" then
            offer.markName = CALL_A[r:getInt(1, #CALL_A)] .. " " .. CALL_B[r:getInt(1, #CALL_B)]
            offer.title = string.format("Destroy the trader '%s'%s", offer.markName,
                offer.escorts > 0 and string.format(" and its %d escort%s", offer.escorts, offer.escorts == 1 and "" or "s") or "")
        else
            offer.markName = "Captain " .. HIT_NAMES[r:getInt(1, #HIT_NAMES)]
            offer.title = string.format("Kill %s of security (%d escort%s)", offer.markName, offer.escorts,
                offer.escorts == 1 and "" or "s")
        end
    elseif kind == "smuggle" then
        -- Contraband to a lawful station, a deposit for the goods
        local StolenGoods = require("Modules.Economy.Managers.StolenGoods")
        local dests = courierDestinations(game, dock)
        if #dests == 0 then return nil end
        local d = dests[r:getInt(1, #dests)]
        local goods = {}
        for _, def in pairs(Items.byName or {}) do
            if StolenGoods.isContraband(def.id) then goods[#goods + 1] = def end
        end
        if #goods == 0 then return nil end
        table.sort(goods, function(a, b) return a.id < b.id end)
        local item = goods[r:getInt(1, #goods)]
        local sc = Config.game.hideouts.smuggle
        local units = r:getInt(sc.units[1], sc.units[2])
        local value = units * (item.startEquilibriumPrice or 500)
        offer.itemId, offer.units = item.id, units
        offer.destKey, offer.destLabel, offer.destSystem = d.key, d.label, d.systemId
        offer.jumps = d.jumps
        offer.reward = roundTo(sc.base + sc.perJump * d.jumps + value * (sc.rewardShare - 1), 50)
        offer.collateral = roundTo(value * sc.collateral, 100)
        offer.duration = sc.time.base + sc.time.perJump * d.jumps
        offer.title = string.format("Smuggle %d %s to %s%s", units, item.displayName, d.label,
            d.jumps > 0 and (" in " .. systemName(game, d.systemId)) or "")
    end
    offer.postedAt = now
    return offer
end

--- A station's board (drawn afresh when old).
---@param game table
---@param dock table the dock record
---@return table[] offers
function ContractBoard:board(game, dock)
    if not dock or not dock.key then return {} end
    local now = game.simTime or 0
    local b = self.boards[dock.key]
    if not b or now - b.drawnAt > cfg().refresh then
        b = { offers = {}, drawnAt = now }
        self.boards[dock.key] = b
        -- A hideout posts pirate work
        local weights = dock.hideout and Config.game.hideouts.weights or cfg().weights
        local kinds, total = {}, 0
        for kind, w in pairs(weights) do kinds[#kinds + 1] = { kind = kind, w = w }; total = total + w end
        table.sort(kinds, function(a, c) return a.kind < c.kind end)
        local tries = 0
        while #b.offers < cfg().offersPerStation and tries < 20 do
            tries = tries + 1
            local roll, acc, kind = random():getUniform() * total, 0, kinds[1].kind
            for _, k in ipairs(kinds) do
                acc = acc + k.w
                if roll <= acc then kind = k.kind break end
            end
            local offer = self:draw(game, dock, kind)
            if offer then b.offers[#b.offers + 1] = offer end
        end
    end
    return b.offers
end

------------------------------------------------------------------------------
-- Taking one on

---@return boolean, string|nil reason
function ContractBoard:accept(game, dock, offer)
    local c = cfg()
    if #self.contracts >= c.maxActive then return false, "you have as many contracts as you can work" end
    local b = self.boards[dock.key]
    local index
    for i, o in ipairs(b and b.offers or {}) do if o == offer then index = i end end
    if not index then return false, "the offer is gone" end
    if ContractBoard.carries(offer.kind) then
        if not PlayerWallet:has(offer.collateral) then return false, "not enough credits for the deposit" end
        local hold = PlayerCargo:get()
        local item = Items:getDefinition(offer.itemId)
        if hold:getFreeMass() < offer.units * (item.mass or 5) then return false, "no room in the hold for it" end
        PlayerWallet:remove(offer.collateral, KIND_NAMES[offer.kind] .. " deposit")
        hold:add(offer.itemId, offer.units)
    elseif ContractBoard.isMark(offer.kind) then
        local record = game:spawnMark(offer)
        if not record then return false, "the mark could not be found" end
        offer.record = record
    elseif offer.kind == "escort" then
        local record = game:spawnConvoy(offer, dock)
        if not record then return false, "the trader could not launch" end
        offer.record = record
    end
    table.remove(b.offers, index)
    offer.id = self.nextId
    self.nextId = self.nextId + 1
    offer.expiresAt = (game.simTime or 0) + offer.duration
    self.contracts[#self.contracts + 1] = offer
    return true
end

------------------------------------------------------------------------------
-- Handing it in

--- How many of an item the player has here: the hold and this station's
--- hangar.
--- With `clean`, stolen (hot) units do not count: a lawful station's
--- procurement takes no stolen goods (and the clean ones go first).
local function onHand(dock, itemId, clean, now)
    local hangar = dock and dock.key and PlayerFactories:hangar(dock.key)
    local function n(store)
        if not store then return 0 end
        return store:count(itemId) - (clean and store:hotCount(itemId, now) or 0)
    end
    return n(PlayerCargo:get()) + n(hangar), hangar
end

--- Whether a contract can be handed in at this station.
---@return boolean, string|nil why not
function ContractBoard:canDeliver(game, dock, contract)
    if contract.kind == "escort" then return false, "an escort ends when the trader arrives" end
    if ContractBoard.isMark(contract.kind) then return false, "it is done when the mark is destroyed" end
    if not dock then return false, "dock to deliver" end
    if ContractBoard.carries(contract.kind) then
        local here = dock.key == contract.destKey
            -- The station it named is not there (a system's provisional
            -- stations): any station of that system takes it
            or (game.currentSystemId == contract.destSystem and contract.destMissing)
        if not here then return false, "deliver at " .. (contract.destLabel or "?") end
    elseif dock.key ~= contract.issuerKey then
        return false, "deliver at " .. (contract.issuerLabel or "?")
    end
    -- Goods asked for by a lawful station must be clean; what a courier or a
    -- smuggler carries is what was handed over
    local clean = not ContractBoard.carries(contract.kind) and dock.faction ~= "pirate"
    local have = onHand(dock, contract.itemId, clean, game.simTime or 0)
    if have < contract.units then return false, string.format("%d of %d on hand", have, contract.units) end
    return true
end

--- Hand a contract in: the goods go, the reward (and a courier's deposit)
--- comes, and standing with the station's owner.
---@return boolean, string|nil
function ContractBoard:deliver(game, dock, contract)
    local ok, why = self:canDeliver(game, dock, contract)
    if not ok then return false, why end
    -- From the hold, then the hangar here; for a lawful station only the
    -- clean units of each (a store gives its clean ones first)
    local clean = not ContractBoard.carries(contract.kind) and dock.faction ~= "pirate"
    local now = game.simTime or 0
    local need = contract.units
    local _, hangar = onHand(dock, contract.itemId)
    for _, store in ipairs({ PlayerCargo:get(), hangar or false }) do
        if store and need > 0 then
            local can = store:count(contract.itemId) - (clean and store:hotCount(contract.itemId, now) or 0)
            need = need - store:remove(contract.itemId, math.min(need, can))
        end
    end
    PlayerWallet:add(contract.reward + (contract.collateral or 0),
        string.format("%s contract", KIND_NAMES[contract.kind]))
    -- A smuggler works for the pirates who hired them, not the receiving station
    self:finish(contract, true, contract.kind == "smuggle" and contract.issuerFaction or dock.faction)
    return true
end

--- A contract over: off the list; done well, standing with the issuer.
function ContractBoard:finish(contract, success, faction)
    for i, k in ipairs(self.contracts) do
        if k == contract then table.remove(self.contracts, i) break end
    end
    if success then
        self.completed = self.completed + 1
        faction = faction or contract.issuerFaction
        if faction then
            Reputation:modify(faction, faction == "pirate" and Config.game.hideouts.standing or cfg().standing)
        end
    end
end

------------------------------------------------------------------------------
-- Each step: deadlines

--- Returns what to tell the player: { text, color } each.
function ContractBoard:update(game, dt)
    local out = {}
    local now = game.simTime or 0
    for i = #self.contracts, 1, -1 do
        local k = self.contracts[i]
        local left = (k.expiresAt or now) - now
        if left <= 0 then
            table.remove(self.contracts, i)
            if ContractBoard.carries(k.kind) then
                -- The cargo is no longer theirs to deliver
                local hold = PlayerCargo:get()
                hold:remove(k.itemId, k.units)
                out[#out + 1] = { text = string.format("%s contract to %s failed: the deposit of %s is forfeit.",
                    KIND_NAMES[k.kind], k.destLabel or "?", PlayerWallet.format(k.collateral or 0)), color = { 1.0, 0.45, 0.35 } }
            elseif ContractBoard.isMark(k.kind) then
                out[#out + 1] = { text = string.format("%s on '%s' ran out of time.", KIND_NAMES[k.kind], k.markName or "?"),
                    color = { 1.0, 0.45, 0.35 } }
            elseif k.kind == "escort" then
                out[#out + 1] = { text = string.format("Escort of '%s' ran out of time.", k.convoy or "?"),
                    color = { 1.0, 0.45, 0.35 } }
                if k.record and k.record.convoy then k.record.convoy.abandoned = true end
            else
                out[#out + 1] = { text = string.format("%s contract at %s lapsed.", KIND_NAMES[k.kind], k.issuerLabel or "?"),
                    color = { 0.75, 0.75, 0.75 } }
            end
        elseif left <= 90 and not k.warned then
            k.warned = true
            out[#out + 1] = { text = string.format("%s contract: %d seconds left.", KIND_NAMES[k.kind], math.floor(left)),
                color = { 1.0, 0.75, 0.35 } }
        end
    end
    return out
end

--- Arriving in a system: a courier bound for a station that turned out not
--- to exist here (provisional) may be handed in at any station of it.
function ContractBoard:enterSystem(game)
    local keys = {}
    for _, d in ipairs(game.npcs and game.npcs.places and game.npcs.places.docks or {}) do
        if d.key then keys[d.key] = true end
    end
    for _, k in ipairs(self.contracts) do
        if ContractBoard.carries(k.kind) and k.destSystem == game.currentSystemId and not keys[k.destKey] then
            k.destMissing = true
        end
    end
end

--- Leaving a system: an escort under way there fails (its trader goes
--- with the scene).
---@return table[] messages
function ContractBoard:leaveSystem(game)
    local out = {}
    for i = #self.contracts, 1, -1 do
        local k = self.contracts[i]
        if ofTheSystem(k.kind) then
            table.remove(self.contracts, i)
            out[#out + 1] = { text = k.kind == "escort"
                and string.format("You left '%s' behind: the escort contract is void.", k.convoy or "?")
                or string.format("You left the system: the %s on '%s' is off.", KIND_NAMES[k.kind]:lower(), k.markName or "?"),
                color = { 1.0, 0.45, 0.35 } }
        end
    end
    return out
end

------------------------------------------------------------------------------
-- Saving (escorts are the system's, and not kept)

function ContractBoard:snapshot()
    local out = {}
    for _, k in ipairs(self.contracts) do
        if not ofTheSystem(k.kind) then
            out[#out + 1] = {
                id = k.id, kind = k.kind, itemId = k.itemId, units = k.units, reward = k.reward,
                collateral = k.collateral, expiresAt = k.expiresAt, rare = k.rare, title = k.title,
                issuerKey = k.issuerKey, issuerLabel = k.issuerLabel, issuerSystem = k.issuerSystem,
                issuerFaction = k.issuerFaction, destKey = k.destKey, destLabel = k.destLabel,
                destSystem = k.destSystem, jumps = k.jumps,
            }
        end
    end
    return { contracts = out, nextId = self.nextId, completed = self.completed }
end

function ContractBoard:restore(state)
    self:reset()
    if not state then return end
    self.nextId = tonumber(state.nextId) or 1
    self.completed = tonumber(state.completed) or 0
    for _, k in ipairs(state.contracts or {}) do
        self.contracts[#self.contracts + 1] = {
            id = tonumber(k.id), kind = k.kind, itemId = tonumber(k.itemId), units = tonumber(k.units),
            reward = tonumber(k.reward), collateral = tonumber(k.collateral), expiresAt = tonumber(k.expiresAt),
            rare = k.rare, title = k.title, issuerKey = k.issuerKey, issuerLabel = k.issuerLabel,
            issuerSystem = tonumber(k.issuerSystem), issuerFaction = k.issuerFaction, destKey = k.destKey,
            destLabel = k.destLabel, destSystem = tonumber(k.destSystem), jumps = tonumber(k.jumps),
        }
    end
end

return ContractBoard
