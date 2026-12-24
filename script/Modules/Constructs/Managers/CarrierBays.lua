local PlayerFleet = require("Modules.Constructs.Managers.PlayerFleet")
local NpcSystem = require("Modules.NPC.Systems.NpcSystem")
local HangarDoors = require("Modules.Constructs.Managers.HangarDoors")
local PhysicsComponents = require("Modules.Physics.Components")

--- The fighters a Roc or a Titan carries (its trait's `launchBays` ability).
---
--- One command sends them out and the same command calls them back. Out, they
--- fly as escorts of the player's ship. They come back whole however hurt
--- they were, and one that is destroyed leaves its bay empty until the ship
--- docks. The ship keeps count of its empty bays (`PlayerShip.baysEmpty`);
--- the fighters themselves are not saved, so a loaded game has them aboard.
---
--- A Titan's fighters are under doors: those open first, the fighters rise
--- out of them, and the doors shut behind them.
---@class (exact) CarrierBays
---@field waiting integer how many fighters go once the doors are open
---@field open number how far the doors stand open, 0..1
---@field hold number seconds the doors stay open yet
---@field ship Entity|nil the ship whose doors those are
---@field out NpcRecord[] the fighters now flying
---@field toggle fun(game: Meridian, bays: integer): string|nil, string|nil
---@field recall fun(game: Meridian): integer
---@field refill fun(game: Meridian)
---@field update fun(game: Meridian, dt?: number)
---@field reset fun()
local CarrierBays = { out = {}, waiting = 0, open = 0, hold = 0 }

--- Seconds the doors take to open, and stay open behind the last fighter.
local DOOR_TIME, DOOR_HOLD = 1.8, 1.5
--- Seconds a fighter takes to rise clear of its hangar, and how far over the
--- deck it goes, in game units.
local RISE_TIME, RISE = 1.6, 0.10

--- A fighter: small and quick, and no match alone for a warship.
local FIGHTER = {
    label = "Fledgling", maxHealth = 620, maxShield = 260, shieldRegen = 10, scale = 0.014,
    sizeClass = "small", archetype = "wraith", offenseTier = 3, maxSpeed = 0.95, accel = 0.42, turnRate = 1.7,
}
local GOLD = { 1.0, 0.82, 0.45 }
local RED = { 1.0, 0.4, 0.3 }

--- Put the fighters out: beside the ship, or in the hangars they rise from.
---@param game Meridian
---@param ship PlayerShip
---@param here Position
---@param ready integer
---@param doors ShipDoors|nil
---@return integer count
local function launch(game, ship, here, ready, doors)
    for i = 1, ready do
        local side = i % 2 == 1 and -1 or 1
        -- Each pair flies outside the one before it, and a little behind
        local pair = math.floor((i - 1) / 2)
        local record = game.npcs:spawn("hiredMercenary", { x = here.x + side * (0.6 + 0.35 * pair), y = here.y - 0.1, z = here.z },
            730000 + ship.id * 97 + i, FIGHTER)
        if record then
            record.carried = true
            record.label = string.format("%s %d", FIGHTER.label, i)
            if record.labelEntry then record.labelEntry.label = record.label end
            record.assignment = {
                escort = function() return game.npcs and game.npcs.player or nil end,
                nodes = function() return {} end,
                slot = { x = side * (0.5 + 0.35 * pair), y = -0.05, z = 0.25 - 0.3 * pair },
            }
            if doors then
                record.rising = { bay = doors.bays[(i - 1) % #doors.bays + 1], age = 0 }
                -- (it starts inside the ship it leaves)
                record.body:setCollidable(false)
            end
            table.insert(CarrierBays.out, record)
        end
    end
    return #CarrierBays.out
end

--- Hold a fighter over its hangar while it rises, whichever way its ship
--- flies and turns meanwhile.
---@param game Meridian
---@param record NpcRecord
---@param dt number
local function rise(game, record, dt)
    local rising = record.rising
    if not rising then return end
    rising.age = rising.age + dt
    if rising.age >= RISE_TIME then
        record.rising = nil
        record.body:setCollidable(true)
        return
    end
    local ship = game.playerShip and game.playerShip:get(PhysicsComponents.RigidBody)
    local body = ship and ship:getRigidBody()
    if not body then return end
    local rot, pos, scale = body:getRot(), body:getPos(), body:getScale()
    local t = rising.age / RISE_TIME
    local at = rot:mulV(Vec3f(rising.bay[1] * scale, rising.bay[2] * scale + RISE * t * t, rising.bay[3] * scale))
    record.body:setPos(Position(pos.x + at.x, pos.y + at.y, pos.z + at.z))
    record.body:setRot(rot)
end

--- Open the doors for whoever is waiting under them, and shut them after.
---@param game Meridian
---@param dt number
local function moveDoors(game, dt)
    local ship = CarrierBays.ship
    if not ship then return end
    if ship ~= game.playerShip or not ship:isValid() or game.playerDead then
        CarrierBays.ship, CarrierBays.waiting, CarrierBays.open, CarrierBays.hold = nil, 0, 0, 0
        return
    end
    local wanted = CarrierBays.waiting > 0 or CarrierBays.hold > 0
    CarrierBays.open = math.max(0, math.min(1, CarrierBays.open + (wanted and dt or -dt) / DOOR_TIME))
    local open = CarrierBays.open
    HangarDoors.set(ship, open * open * (3 - 2 * open))
    if open >= 1 then
        CarrierBays.hold = math.max(0, CarrierBays.hold - dt)
        local record, here = PlayerFleet:active(), game:shipPosition()
        if CarrierBays.waiting > 0 and record and here and game.npcs then
            local out = launch(game, record, here, CarrierBays.waiting, HangarDoors.of(ship))
            game:logMessage(string.format("%d fighter%s away", out, out == 1 and "" or "s"), GOLD)
            CarrierBays.waiting, CarrierBays.hold = 0, RISE_TIME + DOOR_HOLD
        end
    elseif open <= 0 and not wanted then
        CarrierBays.ship = nil
    end
end

--- Send the fighters out, or call back the ones that are.
---@param game Meridian
---@param bays integer how many the ship carries
---@return string|nil said, string|nil problem
function CarrierBays.toggle(game, bays)
    if CarrierBays.waiting > 0 then return nil, "the hangar doors are still opening" end
    local doors = HangarDoors.of(game.playerShip)
    if #CarrierBays.out > 0 then
        local back = CarrierBays.recall(game)
        if doors then CarrierBays.ship, CarrierBays.hold = game.playerShip, DOOR_HOLD end
        return string.format("%d fighter%s back aboard", back, back == 1 and "" or "s")
    end
    local ship, here = PlayerFleet:active(), game:shipPosition()
    if not ship or not here or not game.npcs then return nil, "not here" end
    local ready = bays - (ship.baysEmpty or 0)
    if ready < 1 then return nil, "the bays are empty until you dock" end
    if doors then
        CarrierBays.ship, CarrierBays.waiting = game.playerShip, ready
        return "hangar doors opening"
    end
    local out = launch(game, ship, here, ready)
    if out == 0 then return nil, "no room to launch" end
    return string.format("%d fighter%s away", out, out == 1 and "" or "s")
end

--- Bring every fighter still flying back aboard.
---@param game Meridian
---@return integer count how many came back
function CarrierBays.recall(game)
    local back = 0
    for _, record in ipairs(CarrierBays.out) do
        if game.npcs and NpcSystem:isAlive(record) then
            game.npcs:remove(record, "back in its bay")
            back = back + 1
        end
    end
    CarrierBays.out = {}
    return back
end

--- Docked: the fighters land, and lost ones are replaced.
---@param game Meridian
function CarrierBays.refill(game)
    CarrierBays.recall(game)
    CarrierBays.waiting = 0
    local ship = PlayerFleet:active()
    if not ship or not ship.baysEmpty then return end
    ship.baysEmpty = nil
    game:logMessage("New fighters fill your empty bays.", GOLD)
end

--- Each frame: a fighter shot down leaves its bay empty, and with the ship
--- gone there is nothing to come back to.
---@param game Meridian
---@param dt? number
function CarrierBays.update(game, dt)
    moveDoors(game, dt or 0)
    if #CarrierBays.out == 0 then return end
    if game.playerDead or not game.playerShip or not game.playerShip:isValid() then
        CarrierBays.recall(game)
        return
    end
    for i = #CarrierBays.out, 1, -1 do
        local record = CarrierBays.out[i]
        if record.rising and NpcSystem:isAlive(record) then rise(game, record, dt or 0) end
        if NpcSystem:isDead(record) then
            table.remove(CarrierBays.out, i)
            local ship = PlayerFleet:active()
            if ship then ship.baysEmpty = (ship.baysEmpty or 0) + 1 end
            game:logMessage(record.label .. " was destroyed.", RED)
        elseif NpcSystem:isRemoved(record) then
            table.remove(CarrierBays.out, i)
        end
    end
end

--- Another system, or another game: the ships of the last one are gone, and
--- any fighters among them were aboard for the jump.
function CarrierBays.reset()
    CarrierBays.out = {}
    CarrierBays.ship, CarrierBays.waiting, CarrierBays.open, CarrierBays.hold = nil, 0, 0, 0
end

return CarrierBays
