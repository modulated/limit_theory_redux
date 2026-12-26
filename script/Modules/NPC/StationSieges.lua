local Components = require("Modules.Constructs.Components")
local Copy = require("Shared.Copy")
local CoreComponents = require("Modules.Core.Components")
local Factions = require("Modules.NPC.Factions")
local NpcLifecycle = require("Modules.NPC.NpcLifecycle")
local Polities = require("Modules.NPC.Polities")
local Reputation = require("Modules.NPC.Reputation")
local ShipVoice = require("Shared.Audio.ShipVoice")

--- Stations can be destroyed (Config.game.stationSieges), and one destroyed
--- is lost for good. Any gun does it, slowly; siege weapons are many times
--- faster. A station is only ever hurt by two sides:
---
---   the player  once they have said they mean it (`Meridian:attackStation`).
---               Until then a stray shot does nothing but earn a warning.
---   besiegers   a fleet of a realm at war with the owner. Now and then one
---               comes for a station of the system the player is in, with a
---               warning first. Nothing falls while the player is elsewhere.
---
--- The last lawful station of a system can't be destroyed: it is crippled,
--- and closed until it has been repaired.
---
--- When a station falls, the ships kept there go to its insurers, money held
--- in orders comes back, and the goods are lost but for what the wreck keeps.
---@class (exact) StationState
---@field hull number|nil the share of its hull left, when not whole
---@field closedUntil number|nil crippled: when its docks open again
---@field lost boolean|nil destroyed

--- A station in the scene.
---@class (exact) StationWatch
---@field dock StationDock
---@field agreed boolean|nil the player means to attack it
---@field warnedAt number|nil when a stray shot was last answered
---@field hitAt number when it was last hurt
---@field cry number the share of its hull at which it next calls out
---@field by "player"|"siege"|nil who hurt it last

---@class (exact) StationSiege
---@field dock StationDock
---@field by string the besiegers' polity id
---@field arrivesAt number
---@field leavesAt number
---@field records NpcRecord[]|nil nil until they have come

---@class (exact) StationSiegesSave
---@field states table<string, StationState>
---@field timer number|nil

---@class (exact) StationSieges
---@field states table<string, StationState> by station key
---@field watched table<Entity, StationWatch> the stations here
---@field siege StationSiege|nil
---@field timer number|nil seconds to the next siege
---@field game Meridian|nil
---@field reset fun()
---@field enter fun(game: Meridian)
---@field leave fun()
---@field isLost fun(key: string): boolean
---@field closedFor fun(key: string|nil, now: number): number|nil
---@field fit fun(station: Entity, archetype: string|nil, key: string)
---@field incoming fun(target: Entity, source: Entity|nil, weaponId: integer|nil, damage: number): number
---@field isProtected fun(game: Meridian, dock: StationDock): boolean
---@field agreed fun(station: Entity): boolean
---@field agree fun(game: Meridian, dock: StationDock)
---@field dockOf fun(game: Meridian, entity: Entity|nil): StationDock|nil
---@field fall fun(game: Meridian, dock: StationDock, by: "player"|"siege"|nil)
---@field besiege fun(game: Meridian, dock: StationDock, by: string)
---@field enemyOf fun(systemId: integer): string|nil
---@field job fun(npc: NpcRecord): NpcAction|nil
---@field besieges fun(record: NpcRecord): boolean
---@field update fun(game: Meridian, dt: number)
---@field snapshot fun(): StationSiegesSave
---@field restore fun(state: StationSiegesSave|nil)
local StationSieges = { states = {}, watched = {}, siege = nil, timer = nil, game = nil }

local WARN, GOOD, PALE = { 1.0, 0.45, 0.35 }, { 0.45, 0.95, 0.6 }, { 0.75, 0.80, 0.85 }

---@return ConfigGameStationSieges
local function cfg() return Config.game.stationSieges end

--- What a hit with each of the player's siege weapons counts for, by weapon id.
---@return table<integer, number>
local function siegeWeapons()
    ---@type table<integer, number>
    local out, w, types = {}, cfg().weapons, Enums.Weapon.Type
    out[types.Worldscar], out[types.Kingsbane], out[types.Anathema] = w.worldscar, w.kingsbane, w.anathema
    out[types.Riftmaw] = w.riftmaw
    return out
end

---@param range number[]
---@return number
local function between(range) return range[1] + (range[2] - range[1]) * math.random() end

---@param a Position|NpcPoint
---@param b Position|NpcPoint
---@return number
local function apart(a, b)
    local x, y, z = a.x - b.x, a.y - b.y, a.z - b.z
    return math.sqrt(x * x + y * y + z * z)
end

---@param game Meridian
---@return number
local function now(game) return game.simTime or 0 end

---@param key string
---@return StationState
local function stateOf(key)
    local state = StationSieges.states[key]
    if not state then
        state = {}
        StationSieges.states[key] = state
    end
    return state
end

--- One of the lawful stations the system came with.
---@param dock StationDock
---@return boolean
local function isLawful(dock) return not dock.outpost and not dock.hideout end

---@param game Meridian
---@return StationDock[]
local function docksOf(game)
    return game.npcs and game.npcs.places and game.npcs.places.docks or {}
end

function StationSieges.reset()
    StationSieges.states, StationSieges.timer = {}, nil
    StationSieges.leave()
end

--- The player leaves the system: nothing more happens to its stations.
function StationSieges.leave()
    StationSieges.watched, StationSieges.siege, StationSieges.game = {}, nil, nil
end

---@param key string
---@return boolean
function StationSieges.isLost(key)
    local state = StationSieges.states[key]
    return state ~= nil and state.lost == true
end

--- Seconds until a crippled station opens again; nil when it is open.
---@param key string|nil
---@param t number
---@return number|nil
function StationSieges.closedFor(key, t)
    local state = key and StationSieges.states[key]
    local left = state and state.closedUntil and state.closedUntil - t or 0
    return left > 0 and left or nil
end

--- Give a station just built its hull and shields, as it was left.
---@param station Entity
---@param archetype string|nil
---@param key string
function StationSieges.fit(station, archetype, key)
    local c = cfg()
    local hull = c.hull[archetype or "miningOutpost"] or c.hull.miningOutpost
    local state = StationSieges.states[key]
    local health, defense = station:get(CoreComponents.Health), station:get(Components.Defense)
    if health then
        health:setMaxHealth(hull)
        health:setCurrentHealth(hull * math.max(c.floor, state and state.hull or 1))
    end
    if defense then
        local shield = hull * (c.shields[archetype or ""] or c.shield)
        defense:setMaxHealth(hull)
        defense:setMaxShield(shield)
        defense:setCurrentShield(state and state.closedUntil and 0 or shield)
        defense:setShieldRegen(shield / c.recharge)
        defense:setArmor(c.armor)
    end
end

---@param game Meridian
---@param entity Entity|nil
---@return StationDock|nil
function StationSieges.dockOf(game, entity)
    for _, dock in ipairs(docksOf(game)) do
        if dock.entity == entity then return dock end
    end
    return nil
end

--- Watch over the stations of the system the player has come to.
---@param game Meridian
function StationSieges.enter(game)
    StationSieges.leave()
    StationSieges.game = game
    for _, dock in ipairs(docksOf(game)) do
        if not dock.outpost then
            StationSieges.watched[dock.entity] = { dock = dock, hitAt = -math.huge, cry = 0.75 }
        end
    end
end

--- Whether this is the last lawful station of its system.
---@param game Meridian
---@param dock StationDock
---@return boolean
function StationSieges.isProtected(game, dock)
    if not isLawful(dock) then return false end
    for _, other in ipairs(docksOf(game)) do
        if other ~= dock and isLawful(other) then return false end
    end
    return true
end

---@param source Entity|nil
---@return "player"|"siege"|nil
local function sideOf(source)
    local game = StationSieges.game
    if not game or not source then return nil end
    if source == game.playerShip or game:isPlayerUnit(source) then return "player" end
    local siege = StationSieges.siege
    for _, record in ipairs(siege and siege.records or {}) do
        if record.entity == source then return "siege" end
    end
    return nil
end

--- What a hit is worth against a station. Anything but a station is left
--- as it is.
---@param target Entity
---@param source Entity|nil
---@param weaponId integer|nil
---@param damage number
---@return number
function StationSieges.incoming(target, source, weaponId, damage)
    if target.stationArchetype == nil then return damage end
    local game, watch = StationSieges.game, StationSieges.watched[target]
    if not game or not watch then return 0 end
    local dock, c, t = watch.dock, cfg(), now(game)
    local side = sideOf(source)
    if not side or StationSieges.closedFor(dock.key, t) then return 0 end
    if side == "player" and not watch.agreed then
        if source == game.playerShip and t - (watch.warnedAt or -math.huge) > c.warnEvery then
            watch.warnedAt = t
            game:notify(string.format("%s: check your fire. We will let that one go.", dock.label), WARN)
        end
        return 0
    elseif side == "siege" then
        local siege = StationSieges.siege
        if not siege or siege.dock ~= dock then return 0 end
        damage = damage * c.besiegers.damage
    else
        damage = damage * (weaponId and siegeWeapons()[weaponId] or 1)
        local flight = source and source:get(Components.ShipFlightControl)
        if flight and flight.siegeRange then damage = damage * c.anchored end
    end
    watch.hitAt, watch.by = t, side
    local health = target:get(CoreComponents.Health)
    if not health then return 0 end
    -- Nobody dies in a station they are docked at, nor in the last one here
    if health:getCurrentHealth() <= health:getMaxHealth() * c.floor
        and (game.docked == dock or StationSieges.isProtected(game, dock)) then
        return 0
    end
    -- No one blow takes it past the point where it is known to be falling
    return math.min(damage, health:getMaxHealth() * c.floor * 0.4)
end

--- Whether the player has said they mean to attack a station.
---@param station Entity
---@return boolean
function StationSieges.agreed(station)
    local watch = StationSieges.watched[station]
    return watch ~= nil and watch.agreed == true
end

--- The player means to attack a station: its owners are at war with them
--- from now on.
---@param game Meridian
---@param dock StationDock
function StationSieges.agree(game, dock)
    local watch = StationSieges.watched[dock.entity]
    if not watch or watch.agreed then return end
    watch.agreed = true
    game.hostilityAccepted = game.hostilityAccepted or {}
    game.hostilityAccepted[dock.faction] = true
    local line = Config.game.dispoHostileThreshold - cfg().standing.attack
    if Reputation:get(dock.faction) > line then Reputation:set(dock.faction, line) end
    if isLawful(dock) then require("Modules.NPC.Wanted"):crime("killSecurity") end
    game:notify(string.format("%s: all guns, fire at will.", dock.label), WARN)
    game:refreshHostilities()
end

--- The nearest open station to `from` that will have the player's things.
---@param game Meridian
---@param from StationDock
---@return StationDock|nil
local function refuge(game, from)
    ---@type StationDock|nil, number
    local best, least = nil, math.huge
    for _, dock in ipairs(docksOf(game)) do
        if dock ~= from and not dock.hideout and not StationSieges.isLost(dock.key) and dock.entity:isValid() then
            local d = apart(from.position, dock.position) + (dock.outpost and 1e6 or 0)
            if d < least then best, least = dock, d end
        end
    end
    return best
end

--- Whether a station key belongs to a pirate hideout dock in the current system.
---@param game Meridian
---@param key string
---@return boolean
local function isHideoutDock(game, key)
    for _, dock in ipairs(docksOf(game)) do
        if dock.key == key and dock.hideout then return true end
    end
    return false
end

--- Deterministic cross-system fallback station when no surviving friendly
--- station remains in the current system.
---@param game Meridian
---@param from StationDock
---@return string|nil key, string|nil label
local function fallbackRefuge(game, from)
    local GalaxyEconomy = require("Modules.Economy.Managers.GalaxyEconomy")
    local PlayerStations = require("Modules.Economy.Managers.PlayerStations")
    local excludeKey = from.key

    local home = game.homeStation
    if home and home.key and home.key ~= excludeKey
        and not StationSieges.isLost(home.key)
        and not isHideoutDock(game, home.key) then
        local homeOk = true
        if PlayerStations.isOwnedKey(home.key) then
            local ps = PlayerStations:byKey(home.key)
            local kindCfg = ps and PlayerStations.kindOf(ps.kind)
            if not ps or (ps.defense and ps.defense.destroyed) or (kindCfg and kindCfg.isHideout == true) then
                homeOk = false
            end
        else
            local ledger = GalaxyEconomy.stations[home.key]
            if ledger and ledger.isHideout == true then homeOk = false end
        end
        if homeOk then
            return home.key, home.name or home.key
        end
    end

    ---@type number
    local bestOutpostId = math.huge
    ---@type PlayerStation|nil
    local bestOutpost = nil
    for _, station in pairs(PlayerStations.stations) do
        local pKey = PlayerStations.keyOf(station.id)
        local kindCfg = PlayerStations.kindOf(station.kind)
        if pKey ~= excludeKey
            and not StationSieges.isLost(pKey)
            and not (station.defense and station.defense.destroyed)
            and not (kindCfg and kindCfg.isHideout == true)
            and station.id < bestOutpostId then
            bestOutpostId = station.id
            bestOutpost = station
        end
    end
    if bestOutpost then
        local pKey = PlayerStations.keyOf(bestOutpost.id)
        return pKey, bestOutpost.name or pKey
    end

    ---@type number
    local bestSystemId = math.huge
    ---@type string|nil
    local bestKey = nil
    ---@type GalaxyLedger|nil
    local bestLedger = nil
    for sKey, ledger in pairs(GalaxyEconomy.stations) do
        if sKey ~= excludeKey
            and not StationSieges.isLost(sKey)
            and not PlayerStations.isOwnedKey(sKey)
            and not isHideoutDock(game, sKey)
            and ledger.isHideout ~= true then
            local sysId = ledger.systemId or math.huge
            if sysId < bestSystemId or (sysId == bestSystemId and (bestKey == nil or sKey < bestKey)) then
                bestSystemId = sysId
                bestKey = sKey
                bestLedger = ledger
            end
        end
    end
    if bestKey and bestLedger then
        return bestKey, bestLedger.label or bestKey
    end
    return nil, nil
end

--- The nearest open NPC station matching `from`'s pirate/lawful parity,
--- excluding player outposts (which have no Contracts tab).
---@param game Meridian
---@param from StationDock
---@return StationDock|nil
local function contractRefuge(game, from)
    local PlayerStations = require("Modules.Economy.Managers.PlayerStations")
    local wantPirate = (from.hideout == true) or Factions.isPirate(from.faction)
    ---@type StationDock|nil, number
    local best, least = nil, math.huge
    for _, dock in ipairs(docksOf(game)) do
        if dock ~= from
            and not dock.outpost
            and not PlayerStations.isOwnedKey(dock.key)
            and not StationSieges.isLost(dock.key)
            and dock.entity and dock.entity:isValid() then
            local dockPirate = (dock.hideout == true) or Factions.isPirate(dock.faction)
            if dockPirate == wantPirate then
                local d = apart(from.position, dock.position)
                if d < least then best, least = dock, d end
            end
        end
    end
    return best
end

--- Settle what the player had at a station that is gone.
---@param game Meridian
---@param dock StationDock
---@return string[] lines what happened to it, for the log
---@return SalvageDrop[] drops what the wreck keeps of it
local function settle(game, dock)
    local Fittings = require("Shared.Registries.Fittings")
    local Hulls = require("Shared.Registries.Hulls")
    local Items = require("Shared.Registries.Items")
    local Logistics = require("Modules.Economy.Managers.Logistics")
    local MarketSystem = require("Modules.Economy.Systems.MarketSystem")
    local PlayerFactories = require("Modules.Economy.Managers.PlayerFactories")
    local PlayerFleet = require("Modules.Constructs.Managers.PlayerFleet")
    local PlayerForces = require("Modules.Economy.Managers.PlayerForces")
    local ShipInsurance = require("Modules.Economy.Managers.ShipInsurance")
    local StationEquity = require("Modules.Economy.Managers.StationEquity")
    local c, key, to = cfg(), dock.key, refuge(game, dock)
    ---@type string|nil, string|nil
    local shipDestKey, shipDestLabel
    if to then
        shipDestKey, shipDestLabel = to.key, to.label
    else
        shipDestKey, shipDestLabel = fallbackRefuge(game, dock)
    end
    ---@type string[]
    local lines = {}
    ---@type SalvageDrop[]
    local drops = {}
    ---@param itemId integer|nil
    ---@param units integer
    local function keep(itemId, units)
        local def = itemId and Items:getDefinition(itemId)
        if def and units > 0 then drops[#drops + 1] = { id = def.id, units = units, name = def.displayName } end
    end

    -- Its orders: the money of the bids, and the goods of the listings back
    -- on the shelves to share their fate
    local orders = MarketSystem:playerOrders(dock.entity)
    for _, order in ipairs(orders) do MarketSystem:cancel(dock.entity, key, order) end
    if #orders > 0 then
        lines[#lines + 1] = string.format("%s there cancelled, and the money held in %s returned.",
            Copy.plural(#orders, "market order"), #orders == 1 and "it" or "them")
    end

    -- Its ships
    local insured, gone = 0, 0
    for _, ship in ipairs(PlayerFleet:parkedAt(key)) do
        for _, id in ipairs(PlayerFleet.fittingIds(ship)) do
            local fit = Fittings:get(id)
            if math.random() < c.salvage then keep(fit and fit.itemId, 1) end
        end
        local hullId = ShipInsurance:claim(ship)
        local hull = hullId and Hulls:get(hullId)
        PlayerFleet.ships[ship.id] = nil
        if hull and shipDestKey then
            PlayerFleet:commission(hull, shipDestKey)
            insured = insured + 1
        else
            gone = gone + 1
        end
    end
    if insured > 0 and shipDestLabel then
        lines[#lines + 1] = string.format("%s insured: a bare hull for each is waiting at %s.",
            Copy.plural(insured, "ship"), shipDestLabel)
    end
    if gone > 0 then lines[#lines + 1] = string.format("%s lost with it, uninsured.", Copy.plural(gone, "ship")) end

    -- Its goods (a hangar shared between the player's own stations is safe
    -- in the others)
    local record = PlayerFactories.stations[key]
    if record and record.hangar ~= PlayerFactories.pool then
        local units = 0
        for _, entry in ipairs(record.hangar:list()) do
            local n = math.floor(entry.units or 0)
            units = units + n
            keep(entry.item and entry.item.id, math.floor(n * c.salvage + math.random()))
        end
        if units > 0 then
            lines[#lines + 1] = string.format("%s in storage lost. Some of it may be in the wreck.",
                Copy.plural(units, "unit"))
        end
    end
    PlayerFactories.stations[key] = nil
    Logistics.stations[key] = nil
    if StationEquity.stakes[key] then
        StationEquity.stakes[key] = nil
        lines[#lines + 1] = "Your shares in it are worth nothing now."
    end

    -- Its crews
    local CrewedShips = require("Modules.Economy.Managers.CrewedShips")
    local moved, left, shipsParked, shipsLost = 0, 0, 0, 0
    for _, unit in ipairs(PlayerForces:homedAt(key)) do
        if to and PlayerForces:setHome(unit.id, game.currentSystemId or 1, to.key) then
            moved = moved + 1
        else
            -- (a ship of the player's they had waits where the rest went)
            if shipDestKey then
                if CrewedShips.park(unit, shipDestKey) then shipsParked = shipsParked + 1 end
            elseif CrewedShips.shipOf(unit) then
                shipsLost = shipsLost + 1
            end
            PlayerForces:remove(unit.id, shipDestKey)
            left = left + 1
        end
    end
    if moved > 0 and to then lines[#lines + 1] = string.format("%s moved to %s.", Copy.plural(moved, "crew"), to.label) end
    if shipsParked > 0 and shipDestLabel then
        lines[#lines + 1] = string.format("%s relocated to %s.", Copy.plural(shipsParked, "crewed ship"), shipDestLabel)
    end
    if shipsLost > 0 then
        lines[#lines + 1] = string.format("%s lost with it: no surviving station to relocate to.",
            Copy.plural(shipsLost, "crewed ship"))
    end
    if left > 0 then lines[#lines + 1] = string.format("%s left your service: no berths for them.", Copy.plural(left, "crew")) end

    -- Contracts and escorts transfer only to a faction-aligned NPC station;
    -- anything left unhosted voids cleanly with collateral refunds
    local contractTo = contractRefuge(game, dock)
    local summary = require("Modules.Economy.Managers.ContractBoard"):onStationLost(game, dock, contractTo)
    if summary.moved > 0 and contractTo then
        lines[#lines + 1] = string.format("%s transferred to %s.",
            Copy.plural(summary.moved, "contract"), contractTo.label)
    end
    if summary.escortsMoved > 0 and contractTo then
        lines[#lines + 1] = string.format("%s rerouted to %s.",
            Copy.plural(summary.escortsMoved, "escort"), contractTo.label)
    end
    if summary.voided > 0 then
        lines[#lines + 1] = string.format("%s voided.", Copy.plural(summary.voided, "contract"))
    end
    if summary.escortsVoided > 0 then
        lines[#lines + 1] = string.format("%s voided.", Copy.plural(summary.escortsVoided, "escort"))
    end
    if game.homeStation and game.homeStation.key == key then
        game.homeStation = to and { key = to.key, systemId = game.currentSystemId or 1, name = to.label } or nil
        if to then lines[#lines + 1] = "Your home station is now " .. to.label .. "." end
    end
    return lines, drops
end

--- A station is destroyed. What is left of it stays where it is until the
--- player leaves the system.
---@param game Meridian
---@param dock StationDock
---@param by "player"|"siege"|nil
function StationSieges.fall(game, dock, by)
    local MarketNews = require("Modules.Economy.Managers.MarketNews")
    local c, entity, key, name = cfg(), dock.entity, dock.key, dock.label
    if StationSieges.isLost(key) then return end
    StationSieges.states[key] = { lost = true }
    StationSieges.watched[entity] = nil
    local lawful, faction = isLawful(dock), dock.faction
    local lines, drops = settle(game, dock)

    -- Out of every list; the hulk itself stays
    local docks = docksOf(game)
    for i = #docks, 1, -1 do
        if docks[i] == dock then table.remove(docks, i) end
    end
    local spots = game.npcs.places.stations
    for i = #spots, 1, -1 do
        if apart(spots[i], dock.position) < dock.radius then table.remove(spots, i) end
    end
    -- (it may have begun with the shot that did it)
    require("Modules.Constructs.Systems.DeathBlasts").begin(entity, "capital", 1)
    game:retireStation(entity, "Wreck of " .. name)
    require("Modules.NPC.PirateLord").seized[key] = nil
    if game.revealedHideouts then game.revealedHideouts[key] = nil end
    require("Modules.Economy.Managers.GalaxyEconomy").stations[key] = nil
    local reliefClosed, reliefRefunded = require("Modules.Economy.Managers.Relief"):onStationLost(game, key)
    if reliefClosed > 0 then
        if reliefRefunded > 0 then
            lines[#lines + 1] = string.format("%s cancelled (%s refunded for convoys in transit).",
                Copy.plural(reliefClosed, "relief appeal"),
                require("Modules.Economy.Managers.PlayerWallet").format(reliefRefunded))
        else
            lines[#lines + 1] = string.format("%s cancelled.", Copy.plural(reliefClosed, "relief appeal"))
        end
    end
    local MarketIntel = require("Modules.Economy.Managers.MarketIntel")
    MarketIntel.stations[key] = nil
    MarketIntel:markDirty()

    -- Something of its own stores, too
    local stock = entity:get(require("Modules.Economy.Components").Stock)
    local shelves = stock and stock:list() or {}
    table.sort(shelves, function(a, b) return (a.units or 0) > (b.units or 0) end)
    for i = 1, math.min(#shelves, c.wreck.kinds) do
        local units = math.min(c.wreck.most, math.floor((shelves[i].units or 0) * c.wreck.share))
        local item = shelves[i].item
        if item and units > 0 then drops[#drops + 1] = { id = item.id, units = units, name = item.displayName } end
    end
    local p = dock.position
    require("Modules.Exploration.Managers.SalvageSites"):spawnPlayerWreck(game,
        { x = p.x + dock.radius * 1.35, y = p.y, z = p.z }, name, drops, name)

    if by == "player" then
        Reputation:modify(faction, -c.standing.destroy)
        for _, kind in ipairs({ Factions.Security, Factions.Trader }) do
            local other = Factions.here(kind)
            if lawful and other ~= faction and not Factions.isHostile(other, faction) then
                Reputation:modify(other, -c.standing.friends)
            end
        end
        if not lawful then Reputation:modify(Factions.here(Factions.Security), c.standing.hideout) end
    end
    MarketNews:post(game, game.currentSystemId, string.format(by == "player" and "You destroyed %s."
        or "%s has been destroyed.", name), WARN)
    game:alert("STATION LOST", string.format("%s is gone for good.", name), WARN)
    for _, line in ipairs(lines) do game:logMessage(line, PALE) end
    game:autosave()
end

--- The last lawful station here can take no more: it shuts, and is mended.
---@param game Meridian
---@param dock StationDock
local function cripple(game, dock)
    local c, state = cfg(), stateOf(dock.key)
    state.closedUntil = now(game) + c.closed
    if dock.entity.weaponBattery then dock.entity.weaponBattery:setAIActive(false) end
    if game.target == dock.entity then game:clearTarget() end
    game:alert("STATION CRIPPLED", string.format("%s is crippled and has shut its docks for repairs: %s. "
        .. "It is the last station here, and too stubborn to die.", dock.label,
        Copy.plural(math.ceil(c.closed / 60), "minute")), WARN)
end

--- One station's step: shields, repairs, cries for help, its end.
---@param game Meridian
---@param watch StationWatch
---@param dt number
local function tend(game, watch, dt)
    local c, t, dock = cfg(), now(game), watch.dock
    local health = dock.entity:get(CoreComponents.Health)
    local defense = dock.entity:get(Components.Defense)
    if not health or not defense then return end
    local state = StationSieges.states[dock.key]
    if state and state.closedUntil then
        local full = health:getMaxHealth()
        health:setCurrentHealth(math.min(full, health:getCurrentHealth() + full * dt / c.closed))
        if t >= state.closedUntil then
            StationSieges.states[dock.key] = nil
            health:setCurrentHealth(full)
            watch.cry, watch.agreed = 0.75, nil
            if dock.entity.weaponBattery then dock.entity.weaponBattery:setAIActive(true) end
            game:logMessage(dock.label .. " has been repaired, and is open again.", GOOD)
        else
            state.hull = health:getCurrentHealth() / full
        end
        return
    end
    defense:update(dt)
    local left = health:getCurrentHealth() / health:getMaxHealth()
    if left < 1 and t - watch.hitAt > c.mends.after then
        left = math.min(1, left + dt / c.mends.over)
        health:setCurrentHealth(left * health:getMaxHealth())
        if left > watch.cry + 0.3 then watch.cry = 0.75 end
    end
    if left >= 1 then
        if state then StationSieges.states[dock.key] = nil end
        return
    end
    stateOf(dock.key).hull = left
    if left < watch.cry and left > c.floor then
        watch.cry = watch.cry - 0.25
        game:alert("STATION", string.format("%s: we have lost %d%% of our hull.", dock.label,
            math.floor((1 - left) * 100 + 0.5)), WARN)
    end
    if left > c.floor then return end
    if StationSieges.isProtected(game, dock) then
        cripple(game, dock)
    elseif game.docked == dock then
        -- It holds together until its guests are out
        health:setCurrentHealth(health:getMaxHealth() * c.floor)
        if not game.dockFade then
            game:notify(dock.label .. " is breaking up. Launch bays open: get out.", WARN)
            game:undockPlayer()
        end
    elseif health:isDestroyed() then
        StationSieges.fall(game, dock, watch.by)
    end
end

--- A realm at war with a system's owner, if there is one.
---@param systemId integer
---@return string|nil
function StationSieges.enemyOf(systemId)
    local owner = Polities:ownerOf(systemId)
    if not owner or owner.kind == Factions.Pirate then return nil end
    ---@type string[]
    local foes = {}
    for _, polity in ipairs(Polities.list) do
        if polity.kind == Factions.Security and polity.id ~= owner.id and not polity.isPlayer
            and Polities:isAtWar(owner.id, polity.id) then
            foes[#foes + 1] = polity.id
        end
    end
    return #foes > 0 and foes[math.random(#foes)] or nil
end

--- A fleet is on its way to a station.
---@param game Meridian
---@param dock StationDock
---@param by string
function StationSieges.besiege(game, dock, by)
    local c = cfg().besiegers
    StationSieges.siege = { dock = dock, by = by, arrivesAt = now(game) + c.warning,
        leavesAt = now(game) + c.warning + c.stay }
    game:alert("SIEGE", string.format("A fleet of %s is coming for %s: %s. Defend it, or move what you keep there.",
        Copy.inlineName(Polities:holderName(by)), dock.label, Copy.plural(math.ceil(c.warning / 60), "minute")), WARN)
    ShipVoice.play("scanner_activity")
end

---@param game Meridian
---@param siege StationSiege
local function arrive(game, siege)
    local c, p = cfg().besiegers, siege.dock.position
    local _, level = game:currentHostility()
    local a = math.random() * 2 * math.pi
    local from = { x = p.x + math.cos(a) * c.distance, y = p.y, z = p.z + math.sin(a) * c.distance }
    ---@type NpcRecord[]
    local records = {}
    siege.records = records
    -- (a garrison shoots back: what comes for one comes prepared)
    local fort = siege.dock.entity.stationArchetype == "garrison" and c.fortress or nil
    local capitals, heavies = fort and fort.capitals or 0, fort and fort.heavies or c.heavies
    for i = 1, capitals + (fort and fort.ships or c.ships) + math.floor((level or 0) * c.perLevel) do
        local record = game.npcs:spawn(i <= capitals and "besiegerCapital" or i <= capitals + heavies and "besieger" or "besiegerEscort",
            i == 1 and from or game.npcs:near(from, 1.5), math.random(1, 2 ^ 30), { faction = siege.by })
        if record then
            records[#records + 1] = record
            if fort and i == 1 then record.entity.breakerWard = fort.ward end
            if record.battery then record.battery.attackEntity = siege.dock.entity end
        end
    end
    game:alert("SIEGE", string.format("The fleet of %s has reached %s.", Copy.inlineName(Polities:holderName(siege.by)), siege.dock.label), WARN)
end

--- Where a besieger keeps itself (Think); nil for a ship that is not one.
---@param npc NpcRecord
---@return NpcAction|nil
function StationSieges.job(npc)
    local siege = StationSieges.siege
    for _, record in ipairs(siege and siege.records or {}) do
        if siege and record == npc then
            local p = siege.dock.position
            return require("Modules.NPC.Actions").Orbit({ x = p.x, y = p.y, z = p.z },
                siege.dock.radius + cfg().besiegers.standoff, 60, 5, "Besieging " .. siege.dock.label)
        end
    end
    return nil
end

--- Whether a ship is one of the fleet at a station here: shooting it is no
--- crime.
---@param record NpcRecord
---@return boolean
function StationSieges.besieges(record)
    local siege = StationSieges.siege
    for _, r in ipairs(siege and siege.records or {}) do
        if r == record then return true end
    end
    return false
end

---@param game Meridian
---@param siege StationSiege
local function run(game, siege)
    local c, t = cfg().besiegers, now(game)
    if not siege.records then
        if t >= siege.arrivesAt then arrive(game, siege) end
        return
    end
    local mine, alive = 0, 0
    for _, r in ipairs(siege.records) do
        if NpcLifecycle:isAlive(r) and NpcLifecycle:isAlive(r.entity) then alive = alive + 1 end
        if r.killedByPlayer then mine = mine + 1 end
    end
    local fell = StationSieges.isLost(siege.dock.key)
    local over = fell or StationSieges.closedFor(siege.dock.key, t) ~= nil or t >= siege.leavesAt
    if alive > 0 and not over then return end
    StationSieges.siege = nil
    for _, r in ipairs(siege.records) do
        if NpcLifecycle:isAlive(r) then game.npcs:remove(r, "gone") end
    end
    if over then
        if not fell then game:logMessage(string.format("The siege of %s is over. The fleet has gone.", siege.dock.label), PALE) end
        return
    end
    local thanks = ""
    if mine > 0 then
        local PlayerWallet = require("Modules.Economy.Managers.PlayerWallet")
        PlayerWallet:add(c.pay * mine, "Siege broken: " .. siege.dock.label)
        Reputation:modify(siege.dock.faction, cfg().standing.saved)
        thanks = string.format(" Its people thank you, and pay %s.", PlayerWallet.format(c.pay * mine))
    end
    game:alert("SIEGE BROKEN", string.format("%s still stands.%s", siege.dock.label, thanks), GOOD)
end

--- Each step.
---@param game Meridian
---@param dt number
function StationSieges.update(game, dt)
    if StationSieges.game ~= game then return end
    ---@type StationWatch[]
    local all = {}
    for _, watch in pairs(StationSieges.watched) do all[#all + 1] = watch end
    for _, watch in ipairs(all) do
        if watch.dock.entity:isValid() then tend(game, watch, dt) end
    end
    if StationSieges.siege then
        run(game, StationSieges.siege)
        return
    end
    local c = cfg().besiegers
    StationSieges.timer = (StationSieges.timer or between(c.every)) - dt
    if StationSieges.timer > 0 or game.docked then return end
    StationSieges.timer = between(c.every)
    local foe = StationSieges.enemyOf(game.currentSystemId or 1)
    ---@type StationDock[]
    local targets = {}
    for _, dock in ipairs(docksOf(game)) do
        if isLawful(dock) and not StationSieges.closedFor(dock.key, now(game)) then targets[#targets + 1] = dock end
    end
    if foe and #targets > 0 then StationSieges.besiege(game, targets[math.random(#targets)], foe) end
end

---@return StationSiegesSave
function StationSieges.snapshot()
    ---@type table<string, StationState>
    local states = {}
    for key, s in pairs(StationSieges.states) do
        states[key] = { hull = s.hull, closedUntil = s.closedUntil, lost = s.lost }
    end
    return { states = states, timer = StationSieges.timer }
end

---@param state StationSiegesSave|nil
function StationSieges.restore(state)
    StationSieges.reset()
    if not state then return end
    StationSieges.timer = tonumber(state.timer)
    for key, s in pairs(state.states or {}) do
        StationSieges.states[key] = { hull = tonumber(s.hull), closedUntil = tonumber(s.closedUntil), lost = s.lost == true or nil }
    end
end

return StationSieges
