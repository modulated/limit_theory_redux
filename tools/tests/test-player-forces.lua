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

print(string.format("\ntest-player-forces: %d passed, %d failed", passed, failed))
if failed > 0 then os.exit(1) end
