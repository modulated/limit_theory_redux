--[[----------------------------------------------------------------------------
  test-magazine: the player's launchers fire rockets and torpedoes out of the
  hold, and stations fill it up (Modules.Constructs.Systems.Magazine).
----------------------------------------------------------------------------]]

---@type string
local repoRoot = (function()
    local thisFile = debug.getinfo(1, "S").source:gsub("^@", "")
    return thisFile:match("^(.*)[/\\]tools[/\\]tests[/\\]test%-magazine%.lua$") or "."
end)()

package.path = table.concat({
    repoRoot .. "/tools/?.lua",
    repoRoot .. "/script/?.lua",
    repoRoot .. "/script/?/__init__.lua",
    package.path,
}, ";")

local HeadlessCombat = require("lib.headless-combat")
HeadlessCombat.setup({ repoRoot = repoRoot, quietWarn = true })

local Items = require("Shared.Registries.Items")
local Magazine = require("Modules.Constructs.Systems.Magazine")
local PlayerCargo = require("Modules.Economy.Managers.PlayerCargo")
local WeaponClassData = require("Shared.Data.WeaponClassData")

local WeaponRegistry = require("Shared.Registries.WeaponRegistry")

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

local Type = Enums.Weapon.Type
local rocket = assert(Items:getByName("Thorn Rocket"))
local torpedo = assert(Items:getByName("Knell Torpedo"))

check(Magazine.itemFor(Type.MissileRocket) == rocket, "a rocket pod fires rockets")
check(Magazine.itemFor(Type.MissileTorpedo) == torpedo, "a torpedo bay fires torpedoes")
check(Magazine.itemFor(Type.Ravenflight) == rocket, "so does a gun made from either")
check(Magazine.itemFor(Type.Riftmaw) == nil, "but not the rift projector")
check(Magazine.left(Type.Railgun) == nil and Magazine.left(Type.FlakCannon) == nil, "guns need nothing")
for name in pairs(WeaponClassData.ammo()) do
    check(Items:getByName(name) ~= nil, name .. " is an item")
end

PlayerCargo:reset()
local pod = assert(WeaponRegistry:get(Type.MissileRocket))
local rail = assert(WeaponRegistry:get(Type.Railgun))
check(not Magazine:has(pod) and Magazine:has(rail), "an empty hold stops the pod, not the railgun")
PlayerCargo:add(rocket.id, 2)
Magazine:take(rail)
check(Magazine:has(pod) and Magazine.left(Type.MissileRocket) == 2, "a railgun takes none of them")
Magazine:take(pod)
check(Magazine.left(Type.MissileRocket) == 1, "a launch takes one")
Magazine:take(pod)
check(not Magazine:has(pod), "and with the last gone it stops")

print(string.format("\n%d passed, %d failed", passed, failed))
if failed > 0 then os.exit(1) end
