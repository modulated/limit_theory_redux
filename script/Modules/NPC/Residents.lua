local ConstructComponents = require("Modules.Constructs.Components")
local Errands = require("Modules.NPC.Errands")
local Factions = require("Modules.NPC.Factions")
local Items = require("Shared.Registries.Items")
local NpcLifecycle = require("Modules.NPC.NpcLifecycle")

--- The ships going about their business in the system the player saves in, so
--- that a loaded game finds the same ones where they were: each with its
--- hull, damage, freight, load and escorts. (Bounty targets, sieges, the
--- player's own ships and the rest that belong to something else are put back
--- by what they belong to.) Each carries on with what it was doing (Errands).
---@class (exact) SavedResident
---@field role string
---@field seed PackedSeed what its hull and callsign come from
---@field faction string
---@field label string
---@field at NpcPoint
---@field bow NpcPoint
---@field dock string|nil the key of the station it is docked at
---@field hull number|nil shares of what it can have
---@field shield number|nil
---@field cargo { count: integer, itemId: integer|nil }
---@field manifest ItemStack[]|nil
---@field plunder ItemStack[]|nil
---@field import { dock: string, orders: ItemStack[] }|nil the freight it is bringing in, and where to
---@field charge integer|nil the ship it escorts, by its place in the list
---@field errand SavedErrand|nil what it was in the middle of

---@class (exact) SavedResidents
---@field systemId integer
---@field ships SavedResident[]

---@class (exact) Residents
---@field waiting SavedResidents|nil a loaded game's, until its system is filled
---@field reset fun()
---@field snapshot fun(game: Meridian): SavedResidents
---@field restore fun(state: SavedResidents)
---@field settle fun(npcs: NpcSystem, systemId: integer): boolean
local Residents = { waiting = nil }

---@param stacks ItemStack[]|nil
---@return ItemStack[]|nil
local function stacksOut(stacks)
    if not stacks then return nil end
    ---@type ItemStack[]
    local out = {}
    for i, stack in ipairs(stacks) do out[i] = { id = stack.id, units = stack.units } end
    return out
end

--- Whether a ship is one of the system's own: put there by the system being
--- filled, alive, and in nothing else's hands since.
---@param record NpcRecord
---@return boolean
local function isResident(record)
    return record.resident == true and record.entity:isValid() and NpcLifecycle:isAlive(record)
        and not record.markContract and not record.bounty and not record.playerUnit and not record.unit
        and not record.siegeSystemId and not record.campaignSystemId and not record.stormKey and not record.mind
end

function Residents.reset() Residents.waiting = nil end

---@param game Meridian
---@return SavedResidents
function Residents.snapshot(game)
    local packSeed = require("Shared.Save.SaveGame").packSeed
    ---@type SavedResidents
    local state = { systemId = game.currentSystemId or 1, ships = {} }
    ---@type table<NpcRecord, integer>
    local placeOf = {}
    for _, record in ipairs(game.npcs and game.npcs.records or {}) do
        if isResident(record) and record.seed then
            local p, bow = record.body:getPos(), record.body:getRot():getForward()
            local defense = record.entity:get(ConstructComponents.Defense)
            local import = record.importRun
            ---@type ItemStack[]
            local orders = {}
            for id, units in pairs(import and import.orders or {}) do orders[#orders + 1] = { id = id, units = units } end
            local n = #state.ships + 1
            placeOf[record] = n
            state.ships[n] = {
                role = record.role, seed = packSeed(record.seed), faction = record.faction,
                label = record.plainLabel or record.label,
                at = { x = p.x, y = p.y, z = p.z }, bow = { x = bow.x, y = bow.y, z = bow.z },
                dock = record.pilot.docked and record.pilot.docked.key or nil,
                hull = defense and defense:getCurrentHealth() / math.max(1, defense:getMaxHealth()) or nil,
                shield = defense and defense:getCurrentShield() / math.max(1, defense:getMaxShield()) or nil,
                cargo = { count = record.cargo.count, itemId = record.cargo.itemId },
                manifest = stacksOut(record.manifest), plunder = stacksOut(record.plunder),
                errand = Errands.save(record),
                import = import and import.dock and { dock = import.dock.key, orders = orders } or nil,
            }
        end
    end
    for record, n in pairs(placeOf) do
        state.ships[n].charge = record.charge and placeOf[record.charge] or nil
    end
    return state
end

---@param state SavedResidents
function Residents.restore(state)
    Residents.waiting = require("Shared.Save.SaveGame").copy(state)
end

--- Put one back.
---@param npcs NpcSystem
---@param ship SavedResident
---@return NpcRecord|nil
local function putBack(npcs, ship)
    local stats = Config.game.npc.roles[ship.role]
    if not stats then return nil end
    local elsewhere = ship.faction ~= Factions.here(Factions.kind(stats.faction))
    local record = npcs:spawn(ship.role, ship.at, require("Shared.Save.SaveGame").unpackSeed(ship.seed),
        elsewhere and { faction = ship.faction } or nil)
    if not record then return nil end
    record.resident = true
    record.label, record.labelEntry.label = ship.label, ship.label
    record.body:setPos(Position(ship.at.x, ship.at.y, ship.at.z))
    if math.abs(ship.bow.y) < 0.99 then
        record.body:setRot(Quat.FromLookUp(Vec3f(ship.bow.x, ship.bow.y, ship.bow.z), Vec3f(0, 1, 0)))
    end
    local defense = record.entity:get(ConstructComponents.Defense)
    if defense then
        if ship.hull then defense:setCurrentHealth(defense:getMaxHealth() * ship.hull) end
        if ship.shield then defense:setCurrentShield(defense:getMaxShield() * ship.shield) end
    end
    local item = ship.cargo.itemId and Items:getDefinition(ship.cargo.itemId)
    if item then
        record.cargo.count, record.cargo.itemId, record.cargo.item = ship.cargo.count, ship.cargo.itemId, item.name
    end
    record.manifest, record.plunder = ship.manifest, ship.plunder
    for _, dock in ipairs(npcs.places.docks or {}) do
        if ship.import and dock.key == ship.import.dock then
            ---@type table<integer, integer>
            local orders = {}
            for _, order in ipairs(ship.import.orders) do orders[order.id] = order.units end
            record.importRun = { dock = dock, orders = orders }
        end
    end
    return record
end

--- Fill the system with the saved ships instead of new ones. False: there are
--- none for it.
---@param npcs NpcSystem
---@param systemId integer
---@return boolean
---@async
function Residents.settle(npcs, systemId)
    local state = Residents.waiting
    if not state or state.systemId ~= systemId then return false end
    Residents.waiting = nil
    local breathe = require("Modules.Physics.BuildShapes").breathe
    ---@type table<integer, NpcRecord>
    local put = {}
    for i, ship in ipairs(state.ships) do
        put[i] = putBack(npcs, ship)
        breathe()
    end
    for i, ship in ipairs(state.ships) do
        local record, charge = put[i], ship.charge and put[ship.charge]
        if record and charge then npcs:assignGuard(record, charge) end
        for _, dock in ipairs(npcs.places.docks or {}) do
            if record and ship.dock and dock.key == ship.dock then
                -- (just outside the station it was docked at: it goes back in
                -- if it isn't done there)
                local p = npcs:dockingPoint(dock)
                record.body:setPos(Position(p.x, p.y, p.z))
            end
        end
        if record and ship.errand and not charge then Errands.resume(record, ship.errand, npcs.places) end
    end
    Log.Info("NPC: %d ships back where the save had them", #state.ships)
    return true
end

return Residents
