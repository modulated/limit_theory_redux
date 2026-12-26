--[[----------------------------------------------------------------------------
  test-residents: the ships in the player's system go into the save and come
  back as they were (Modules.NPC.Residents).
----------------------------------------------------------------------------]]

---@type string
local repoRoot = (function()
    local thisFile = debug.getinfo(1, "S").source:gsub("^@", "")
    return thisFile:match("^(.*)[/\\]tools[/\\]tests[/\\]test%-residents%.lua$") or "."
end)()

package.path = table.concat({
    repoRoot .. "/tools/?.lua",
    repoRoot .. "/script/?.lua",
    repoRoot .. "/script/?/__init__.lua",
    package.path,
}, ";")

local HeadlessCombat = require("lib.headless-combat")
local env = HeadlessCombat.setup({ repoRoot = repoRoot, quietWarn = true })

local ConstructComponents = require("Modules.Constructs.Components")
local NpcComponents = require("Modules.NPC.Components")
local Residents = require("Modules.NPC.Residents")

local passed, failed = 0, 0
---@param cond boolean
---@param msg string
local function check(cond, msg)
    if cond then
        passed = passed + 1
        print("  PASS  " .. msg)
    else
        failed = failed + 1
        io.stderr:write("  FAIL  " .. msg .. "\n")
    end
end

---@class (exact) ResidentsMockBody : RigidBody
---@field at Position
---@field __index? ResidentsMockBody
local MockBody = {}
MockBody.__index = MockBody
---@return Position
function MockBody:getPos() return self.at end
---@param p Position
function MockBody:setPos(p) self.at = p end
---@return Quat
function MockBody:getRot() return Quat.Identity() end
function MockBody:setRot() end

---@class (exact) ResidentsMockHandle : ConstructHandle
---@field __index? ResidentsMockHandle
local MockHandle = {}
MockHandle.__index = MockHandle

---@class (exact) ResidentsMockLabel : WorldLabel
---@field __index? ResidentsMockLabel
local MockLabel = {}
MockLabel.__index = MockLabel

---@param role string
---@param x number
---@param seed integer
---@return NpcRecord
local function ship(role, x, seed)
    local mock = env.makeMockShip({ name = role, health = 400, shield = 100, armor = 0, sizeClass = "medium" })
    ---@type NpcRecord
    local record = {
        role = role, seed = seed, faction = "realm:1", label = role .. " " .. seed, toughness = 1,
        handle = setmetatable({ entity = mock }, MockHandle), entity = mock,
        body = setmetatable({ at = Position(x, 0, 5) }, MockBody),
        labelEntry = setmetatable({ entity = mock, label = "" }, MockLabel),
        pilot = NpcComponents.Pilot(role, Config.game.npc.roles[role]),
        cargo = { count = 0, capacity = 1 }, resident = true,
    }
    return record
end

---@param record NpcRecord
---@return DefenseComponent
local function defenseOf(record) return assert(record.entity:get(ConstructComponents.Defense)) end

print("[1] What is saved")
local portShip = env.makeMockShip({ name = "Port", health = 400, sizeClass = "medium" })
---@type StationDock
local port = { entity = portShip, label = "Port", key = "port", position = Position(0, 0, 0), radius = 5, faction = "realm:1" }
local hauler, guard, target, dead = ship("trader", 100, 7), ship("mercenary", 104, 8), ship("pirateScout", 900, 9),
    ship("miner", 300, 10)
---@type ItemStack[]
local freight = { { id = 3, units = 12 } }
hauler.manifest = freight
hauler.importRun = { dock = port, orders = { [3] = 12 } }
guard.charge = hauler
target.bounty = 500
defenseOf(guard):setCurrentHealth(100)
dead.dead = true
local game = env.makeMockGame({ seed = 1, currentSystemId = 4 })
rawset(game, "npcs", { records = { target, guard, dead, hauler } })
local saved = Residents.snapshot(game)
check(saved.systemId == 4 and #saved.ships == 2, "the ships going about their business, not a bounty's target or a wreck")
check(saved.ships[1].role == "mercenary" and math.abs(assert(saved.ships[1].hull) - 0.25) < 1e-6, "with their damage")
check(saved.ships[1].charge == 2, "and who they escort")
check(assert(saved.ships[2].import).dock == "port" and assert(saved.ships[2].manifest)[1].units == 12,
    "and the freight and where it is bound")

print("[2] What comes back")
---@type NpcRecord[]
local spawned = {}
---@type table<NpcRecord, NpcRecord>
local guards = {}
---@class (exact) ResidentsMockNpcs : NpcSystem
---@field __index? ResidentsMockNpcs
local MockNpcs = {}
MockNpcs.__index = MockNpcs
---@param role string
---@param at NpcPoint
---@return NpcRecord
function MockNpcs:spawn(role, at)
    local record = ship(role, at.x + 50, 99)
    record.resident = nil
    spawned[#spawned + 1] = record
    return record
end
---@param record NpcRecord
---@param charge NpcRecord
function MockNpcs:assignGuard(record, charge) guards[record] = charge end
local npcs = setmetatable({ places = { docks = { port } } }, MockNpcs)

Residents.restore(saved)
saved.ships[1].hull = 1 -- (the save's own table can change after)
check(not Residents.settle(npcs, 2) and #spawned == 0, "another system fills as usual")
check(Residents.settle(npcs, 4) and #spawned == 2, "the saved system gets its own ships")
check(spawned[1].body:getPos().x == 104 and spawned[2].body:getPos().x == 100, "where they were")
check(math.abs(defenseOf(spawned[1]):getCurrentHealth() / defenseOf(spawned[1]):getMaxHealth() - 0.25) < 1e-6,
    "as damaged as they were")
check(guards[spawned[1]] == spawned[2], "guarding the same ship")
check(assert(spawned[2].importRun).dock == port and assert(spawned[2].importRun).orders[3] == 12, "still bound for the same station")
check(spawned[2].label == "trader 7" and spawned[2].resident == true, "by the same name, and saved again next time")
check(not Residents.settle(npcs, 4), "once")

print("[3] What each was in the middle of")
local Patrolling = require("Modules.NPC.Jobs.Patrolling")
local Marauding = require("Modules.NPC.Jobs.Marauding")
local Transport = require("Modules.NPC.Jobs.Transport")
local Actions = require("Modules.NPC.Actions")
---@type StationDock
local yard = { entity = portShip, label = "Yard", key = "yard", position = Position(9, 0, 0), radius = 5, faction = "realm:1" }
---@class (exact) ResidentsMockGate : JumpGatePlacement
local gate = setmetatable({ destination = { id = 6, name = "Far" }, position = Position(50, 0, 0), radius = 1 }, {})
rawset(npcs, "places", { docks = { port, yard }, gates = { gate } })
rawset(npcs, "rng", RNG.Create(5))
rawset(npcs, "canDock", function() return true end)
---@param job NpcAction
---@param role string
---@param steps integer how often the job is on top before the save
---@return NpcRecord before, NpcRecord after
local function roundTrip(job, role, steps)
    local before = ship(role, 10, 20)
    before.pilot:pushAction(job)
    job:onStart(before, npcs)
    for n = 1, steps do
        if n > 1 then
            while before.pilot:currentAction() ~= job do before.pilot:popAction(before) end
        end
        job:onUpdate(before, npcs, 0.1)
    end
    rawset(game, "npcs", { records = { before } })
    Residents.restore(Residents.snapshot(game))
    spawned = {}
    Residents.settle(npcs, 4)
    return before, spawned[1]
end
---@param record NpcRecord
---@return SavedErrand
local function errandOf(record) return assert(require("Modules.NPC.Errands").save(record)) end
---@return TransportStop[]
local function stopsOf()
    return { { dock = port, load = { { id = 3, units = 5 } } }, { dock = yard, deliver = { { id = 3, units = 5 } } } }
end
local _, back = roundTrip(Transport(stopsOf(), gate, "Hauling steel"), "trader", 1)
local run = errandOf(back)
check(run.kind == "haul" and #assert(run.stops) == 2 and run.name == "Hauling steel" and run.gate == 6,
    "a hauler still bound for both of its stations and then the gate")
_, back = roundTrip(Transport(stopsOf(), gate, "Hauling steel"), "trader", 2)
run = errandOf(back)
check(#assert(run.stops) == 1 and assert(run.stops)[1].dock == "yard" and assert(assert(run.stops)[1].deliver)[1].units == 5,
    "with the first behind it, for the second alone")
local loaded = stopsOf()
assert(loaded[1].load)[1].done = true
_, back = roundTrip(Transport(loaded, nil, "Hauling steel"), "trader", 1)
check(#assert(errandOf(back).stops) == 1, "a load already taken on is not taken twice")
_, back = roundTrip(Patrolling({ { x = 1, y = 0, z = 0 }, { x = 2, y = 0, z = 0 }, { x = 3, y = 0, z = 0 } }), "security", 2)
run = errandOf(back)
check(run.kind == "patrol" and #assert(run.nodes) == 2 and assert(run.nodes)[1].x == 2, "a patrol on the rest of its round")
_, back = roundTrip(Marauding({ x = 7, y = 0, z = 0 }, 1.2), "pirate", 1)
run = errandOf(back)
check(run.kind == "maraud" and assert(run.at).x == 7 and run.radius == 1.2, "a pirate at its hunting ground")
_, back = roundTrip(Actions.LeaveSystem(gate), "miner", 0)
check(errandOf(back).kind == "leave", "a ship on its way out")
local worker = ship("worker", 10, 21)
worker.pilot.docked = yard
worker.shiftLeft = { dock = yard, seconds = 40 }
local job = assert(require("Modules.NPC.Jobs.Work")(worker, npcs))
worker.pilot:pushAction(job)
job:onUpdate(worker, npcs, 0.1)
check(errandOf(worker).kind == "shift" and errandOf(worker).dock == "yard" and errandOf(worker).seconds == 40
    and worker.shiftLeft == nil, "a worker finishes the shift it was on")

print(string.format("\n%d passed, %d failed", passed, failed))
if failed > 0 then os.exit(1) end
