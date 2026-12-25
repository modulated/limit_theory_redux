--- Which guns fire together (Managers/WeaponGroups), and what each group is
--- told to fire at (Meridian's WeaponGroups controller).
---
--- Usage (from the repo root): luajit tools/tests/test-weapon-groups.lua
package.path = "tools/?.lua;script/?.lua;script/?/__init__.lua;" .. package.path

require("lib.headless-combat").setup()
local HeadlessEnv = require("lib.headless_env")
local WeaponGroups = require("Modules.Constructs.Managers.WeaponGroups")

local passed, failed = 0, 0
---@param ok boolean
---@param what string
local function check(ok, what)
    if ok then passed = passed + 1 else
        failed = failed + 1
        print("FAIL: " .. what)
    end
end

-- The groups --------------------------------------------------------------

---@param ... string kinds, in mount order
---@return GroupedGun[]
local function gunsOf(...)
    ---@type GroupedGun[]
    local guns = {}
    for i, kind in ipairs({ ... }) do guns[i] = { mountId = "m" .. i, kind = kind } end
    return guns
end

---@type table<string, integer>
local groups = {}
local guns = gunsOf("laser", "flak", "laser", "missile")
check(WeaponGroups.arrange(groups, guns), "new guns are put in groups")
check(groups.m1 == 1 and groups.m3 == 1, "two of a kind start together")
check(groups.m2 == 2 and groups.m4 == 3, "each other kind gets the next group")
check(not WeaponGroups.arrange(groups, guns), "arranging again changes nothing")
check(WeaponGroups.stack(groups, 3, 2) and groups.m4 == 2, "a group dropped on another joins it")
check(not WeaponGroups.stack(groups, 2, 2), "a group dropped on itself does nothing")
check(WeaponGroups.firstFree(groups, guns) == 3, "the group left empty is free")
check(WeaponGroups.put(groups, "m3", 5) and groups.m3 == 5, "one gun can be moved out")
check(not WeaponGroups.put(groups, "m3", 9), "there is no ninth group")
check(not WeaponGroups.put(groups, "gone", 1), "a mount with no gun is in no group")
WeaponGroups.stack(groups, 5, 1)
WeaponGroups.stack(groups, 2, 1)
check(WeaponGroups.split(groups, guns, 1), "a group can be split")
check(groups.m1 == 1 and groups.m2 == 2 and groups.m3 == 3 and groups.m4 == 4, "each gun gets its own")
check(WeaponGroups.arrange(groups, gunsOf("laser")) and groups.m2 == nil, "a mount emptied is forgotten")
---@type table<string, integer>
local many = {}
WeaponGroups.arrange(many, gunsOf("a", "b", "c", "d", "e", "f", "g", "h", "i"))
check(many.m8 == 8 and many.m9 == 8, "with every group taken, the last is shared")

-- The orders --------------------------------------------------------------

---@class (exact) ShipMock : Entity
---@field __index? ShipMock
---@field alive boolean
local ShipMock = {}
ShipMock.__index = ShipMock
---@return boolean
function ShipMock:isValid() return self.alive end
---@return nil
function ShipMock:get() return nil end

---@param id integer
---@return ShipMock
local function ship(id)
    ---@type ShipMock
    local mock = setmetatable({ id = id, alive = true }, ShipMock)
    return mock
end

HeadlessEnv.setPreload("Modules.NPC.StationSieges", function() return {} end)
local hostile = { pirate = true }
---@class (exact) GameMock : Meridian
---@field said string[]
---@field risky boolean
---@field asked string|nil
---@field __index? GameMock
local GameMock = {}
GameMock.__index = GameMock
local game = setmetatable({ said = {}, risky = false }, GameMock)
local noop = function() end
---@param faction string|nil
---@return string
local function nameOf(faction) return faction or "nobody" end
---@class (exact) DepsMock : MeridianDeps
---@field __index? DepsMock
local DepsMock = {}
DepsMock.__index = DepsMock
require("States.App.Meridian.WeaponGroups")(game, setmetatable({
    Sfx = { play = noop },
    Factions = { Player = "player", name = nameOf },
    PlayerFleet = { active = noop },
    PhysicsComponents = {},
    ConstructComponents = {},
    SystemOverview = {
        ---@param a Entity|nil
        ---@param b Entity|nil
        ---@return boolean
        same = function(a, b) return a ~= nil and b ~= nil and a.id == b.id end,
    },
}, DepsMock))
game.weaponGroups = { m1 = 1, m2 = 1, m3 = 2 }
---@return ShipGun[]
function game:shipGuns()
    return { { mountId = "m1", kind = "a", name = "A" }, { mountId = "m2", kind = "a", name = "A" },
        { mountId = "m3", kind = "b", name = "B" } }
end
---@param text string
function game:notify(text) self.said[#self.said + 1] = text end
---@param entity Entity|nil
---@return TargetListEntry|nil
function game:findTarget(entity)
    for _, t in ipairs(self.targets or {}) do if entity and t.entity.id == entity.id then return t end end
    return nil
end
---@param faction string|nil
---@return boolean
function game:isHostileFaction(faction) return hostile[faction or ""] == true end
---@return boolean
function game:attackRisksHostility() return self.risky end
---@param faction string
function game:askHostilityConfirmation(faction)
    self.asked = faction
    self.confirmation = { kind = "hostility", faction = faction, title = "", lines = {}, confirm = "", cancel = "",
        onConfirm = noop }
end
---@param entity Entity
---@param name string
---@param faction string
local function select(entity, name, faction)
    game.targets = game.targets or {}
    if not game:findTarget(entity) then game.targets[#game.targets + 1] = { entity = entity, kind = "ship", name = name } end
    game.target, game.targetName, game.targetFaction = entity, name, faction
end
---@class (exact) BatteryMock : WeaponBattery
---@field __index? BatteryMock
local BatteryMock = {}
BatteryMock.__index = BatteryMock
local battery = setmetatable({ mountIds = { "m1", "m2", "m3" }, mountFocus = {}, attackEntities = {}, engagementRange = 10 },
    BatteryMock)
game.playerBattery = battery

game:toggleWeaponGroup(1)
check(game:groupOrder(1) == nil and game.said[1] == "Select a target first.", "a key with nothing selected says so")
local a, b, c = ship(1), ship(2), ship(3)
select(a, "Raider", "pirate")
game:toggleWeaponGroup(3)
check(game:groupOrder(3) == nil, "an empty group does not turn on")
game:toggleWeaponGroup(1)
select(b, "Skiff", "pirate")
game:toggleWeaponGroup(2)
game:updateWeaponGroups()
check(battery.mountFocusOnly, "the battery fires at nothing else")
check(battery.mountFocus.m1 == a and battery.mountFocus.m2 == a, "a group keeps its target when another is selected")
check(battery.mountFocus.m3 == b, "each group has its own")
check(#game:groupsOn(a) == 1 and game:isAttacking(b), "the groups on a target are known")
a.alive = false
game:updateWeaponGroups()
local moved = game:groupOrder(1)
check(moved ~= nil and moved.entity == b, "with its target destroyed, a group moves to the selected one")
game:toggleWeaponGroup(2)
game:updateWeaponGroups()
check(game:groupOrder(2) == nil and battery.mountFocus.m3 == nil, "the key again stops it")
b.alive = false
game.target, game.targetName, game.targetFaction = nil, nil, nil
game:updateWeaponGroups()
check(game:groupOrder(1) == nil, "with nothing selected, it stops")
select(c, "Trader", "guild")
game.risky = true
game:toggleWeaponGroup(1)
game:updateWeaponGroups()
check(game.asked == "guild" and next(battery.mountFocus) == nil, "the guns wait while the player is asked")
game.hostilityAccepted.guild = true
game:updateWeaponGroups()
check(battery.mountFocus.m1 == c and game.confirmation == nil, "and fire once it is accepted")
game:stackGroups(1, 2)
game:updateWeaponGroups()
check(game:groupOrder(1) == nil and next(battery.mountFocus) == nil, "a group stacked on one that is off goes off")

print(string.format("weapon groups: %d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
