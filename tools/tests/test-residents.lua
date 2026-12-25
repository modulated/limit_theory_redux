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
function MockBody:getPos() return self.at end
---@param p Position
function MockBody:setPos(p) self.at = p end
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

print(string.format("\n%d passed, %d failed", passed, failed))
if failed > 0 then os.exit(1) end
