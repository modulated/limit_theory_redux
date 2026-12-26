--[[----------------------------------------------------------------------------
  test-player-forces.lua

  The player's warships (Assault Drones and mercenaries): launching them,
  their berths, and what becomes of one left behind in another system than
  its home's.

  Run:
      luajit tools/tests/test-player-forces.lua
----------------------------------------------------------------------------]]

---@return string
local function resolveRepoRoot()
    local thisFile = debug.getinfo(1, "S").source:gsub("^@", "")
    return thisFile:match("^(.*)[/\\]tools[/\\]tests[/\\][^/\\]+$") or "."
end

local repoRoot = resolveRepoRoot()

package.path = table.concat({
    repoRoot .. "/tools/?.lua",
    repoRoot .. "/script/?.lua",
    repoRoot .. "/script/?/__init__.lua",
    package.path,
}, ";")

require("lib.headless-economy").setup({ repoRoot = repoRoot })

local Logistics = require("Modules.Economy.Managers.Logistics")
local PlayerForces = require("Modules.Economy.Managers.PlayerForces")
local PlayerStations = require("Modules.Economy.Managers.PlayerStations")
local PlayerWallet = require("Modules.Economy.Managers.PlayerWallet")
local PlayerFleet = require("Modules.Constructs.Managers.PlayerFleet")
local CrewedShips = require("Modules.Economy.Managers.CrewedShips")
local ShipInsurance = require("Modules.Economy.Managers.ShipInsurance")
require("Shared.Definitions.HullDefs")
require("Shared.Definitions.FittingDefs")
local Hulls = require("Shared.Registries.Hulls")
local Fittings = require("Shared.Registries.Fittings")

local passed, failed = 0, 0
---@param cond boolean
---@param msg string
local function check(cond, msg)
    if cond then
        passed = passed + 1
        print("  PASS  " .. msg)
    else
        failed = failed + 1
        print("  FAIL  " .. msg)
    end
end

local O = PlayerForces.Order

PlayerForces:reset()
PlayerStations:reset()
---@type OutpostAnchor
local anchor = { id = "o:1:1", kind = "orbit", parentIndex = 1, position = { x = 10, y = 0, z = 0 }, free = true }
local outpost = assert(PlayerStations:deploy("refinery", 4, anchor, "Coldharbour"))
local key = PlayerStations.keyOf(outpost.id)

print("Launching")
local drone = assert(PlayerForces:launchDrone(4, key))
check(drone.order == O.Guard, "a launched drone guards its outpost")
check(PlayerForces.unitWage(drone) == 0, "a drone is paid no wage")
check(PlayerForces.homeSystem(drone) == 4, "an outpost's drone is at home in the outpost's system")
for _ = 2, PlayerForces.maxPerBase() do assert(PlayerForces:launchDrone(4, key)) end
check(PlayerForces:launchDrone(4, key) == nil, "an outpost launches no more drones than it has berths")

print("Left behind")
PlayerWallet:add(100000, "test")
local merc = assert(PlayerForces:hire(PlayerForces.Kind.Mercenary, 2, "2:1", 0))
check(PlayerForces.homeSystem(merc) == 2, "a station's mercenary is at home in the station's system")
check(not PlayerForces.isLeftBehind(drone) and not PlayerForces.isLeftBehind(merc), "at home, nobody is left behind")

for _, unit in ipairs({ drone, merc }) do
    PlayerForces:setOrder(unit.id, O.Escort)
    unit.systemId = 7
    check(not PlayerForces.isLeftBehind(unit), unit.name .. " isn't left behind while it escorts the player")
    PlayerForces:setOrder(unit.id, O.Guard)
    unit.at = { x = 1, y = 2, z = 3 }
    check(PlayerForces.isLeftBehind(unit), unit.name .. " is left behind by an order to guard in another system")
end
---@param unit PlayerUnit
---@return boolean
local function counted(unit)
    for _, other in ipairs(Logistics.warshipsAt(unit.homeKey)) do
        if other.id == unit.id then return true end
    end
    return false
end
check(not counted(drone), "a Security chief doesn't count on a drone left in another system")

PlayerForces:goHome()
check(merc.systemId == 2 and merc.at == nil, "a mercenary left behind flies home")
check(drone.systemId == 7 and drone.at ~= nil, "a drone left behind waits where it is")
check(counted(merc), "the mercenary counts as its station's again")

local saved = PlayerForces:snapshot()
PlayerForces:reset()
PlayerForces:restore(saved)
local again = assert(PlayerForces:get(drone.id))
check(again.systemId == 7 and again.at ~= nil and again.at.z == 3, "a save keeps where a drone waits")

PlayerForces:setHome(again.id, 7, "7:1")
check(again.at == nil and not PlayerForces.isLeftBehind(again), "a new home where it waits, and it isn't left behind")

print("In a ship of the player's")
local K = PlayerForces.Kind
PlayerForces:reset()
PlayerFleet:reset("Harpy")
ShipInsurance:reset()
PlayerWallet:add(1000000, "test")

--- A ship of the player's, parked, with these fitted.
---@param hullName string
---@param weapons string[]
---@return PlayerShip ship
local function parked(hullName, weapons)
    local ship = assert(PlayerFleet:commission(assert(Hulls:getByName(hullName)), "2:1"))
    for i, name in ipairs(weapons) do ship.weapons["m" .. i] = assert(Fittings:getByName(name)).id end
    return ship
end
local barge = parked("Scarab", { "Mining Laser" })
local harpy = parked("Harpy", { "Starbolt Turret" })
local freighter = parked("Behemoth", {})

check(CrewedShips.refusal(K.Miner, harpy) ~= nil, "a ship with no mining laser can't be given to a miner")
check(CrewedShips.refusal(K.Mercenary, barge) ~= nil, "nor one with no gun to an escort (a mining laser isn't one)")
check(CrewedShips.refusal(K.Harvester, barge) ~= nil, "nor one with no harvesting gear to a harvester")
check(CrewedShips.refusal(K.Trader, freighter) == nil, "any ship can trade")
check(CrewedShips.refusal(K.Trader, assert(PlayerFleet:active())) ~= nil, "but not the one the player is flying")
check(CrewedShips.output(K.Miner, barge) > 1.2, "a barge out-mines a hired pilot's ship")
local before = CrewedShips.output(K.Miner, barge)
barge.weapons.m2 = barge.weapons.m1
check(CrewedShips.output(K.Miner, barge) > before, "and more with a second laser")
check(CrewedShips.output(K.Trader, freighter) == Config.game.forces.ownShip.maxOutput, "a freighter trades at the most a ship can")
check(CrewedShips.output(K.Trader, harpy) < 1, "a small hold trades less than a hired one")

local minerConfig = assert(PlayerForces.configOf(K.Miner))
local held = PlayerWallet:get()
local pilot = assert(PlayerForces:hire(K.Miner, 2, "2:1", 0, barge))
local fee = held - PlayerWallet:get()
check(fee > 0 and fee < minerConfig.hireCost / 2, "a pilot for a ship of the player's costs far less to hire")
check(PlayerForces.unitWage(pilot) < minerConfig.wagePerHour / 2, "and far less an hour")
check(#PlayerFleet:parkedAt("2:1") == 2, "the ship leaves its berth")
check(not PlayerFleet:setActive(barge, "2:1") and not PlayerFleet:decommission(barge, nil),
    "and can't be flown or broken up meanwhile")
check(PlayerForces:hire(K.Trader, 2, "2:1", 0, barge) == nil, "nor given to a second pilot")

saved = PlayerForces:snapshot()
PlayerForces:reset()
PlayerForces:restore(saved)
pilot = assert(PlayerForces:get(pilot.id))
check(CrewedShips.shipOf(pilot) == barge, "a save keeps who flies it")

CrewedShips.park(pilot, pilot.homeKey)
PlayerForces:remove(pilot.id)
check(PlayerFleet:get(barge.id) == barge and #PlayerFleet:parkedAt("2:1") == 3, "a dismissed pilot parks it again")

pilot = assert(PlayerForces:hire(K.Miner, 2, "2:1", 0, barge))
PlayerForces:remove(pilot.id)
check(PlayerFleet:get(barge.id) == nil, "a ship destroyed with its pilot is gone")

assert(ShipInsurance:buy(harpy, "hull"))
pilot = assert(PlayerForces:hire(K.Mercenary, 2, "2:1", 0, harpy))
PlayerForces:remove(pilot.id)
local replaced = PlayerFleet:parkedAt("2:1")[2]
check(PlayerFleet:get(harpy.id) == nil and replaced ~= nil and replaced.hullId == harpy.hullId
    and PlayerFleet.fittingCount(replaced) == 0, "one with hull cover is replaced by a bare hull at its base")

local backupHarpy = parked("Harpy", { "Starbolt Turret" })
assert(ShipInsurance:buy(backupHarpy, "hull"))
pilot = assert(PlayerForces:hire(K.Mercenary, 2, "2:1", 0, backupHarpy))
PlayerForces:remove(pilot.id, "3:1")
local redirected = PlayerFleet:parkedAt("3:1")[1]
check(PlayerFleet:get(backupHarpy.id) == nil and redirected ~= nil and redirected.hullId == backupHarpy.hullId,
    "one with hull cover can be replaced at an explicit fallback station")

pilot = assert(PlayerForces:hire(K.Trader, 2, "2:1", 0, freighter))
PlayerWallet:remove(PlayerWallet:get(), "test")
PlayerForces:payWages(360000)
check(PlayerForces:get(pilot.id) == nil and freighter.stationKey == "2:1", "an unpaid pilot leaves the ship at its base")

print(string.format("\ntest-player-forces: %d passed, %d failed", passed, failed))
if failed > 0 then os.exit(1) end
