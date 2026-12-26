--[[----------------------------------------------------------------------------
  test-death-blasts.lua: which way each ship and station goes (DeathBlasts),
  and that the beats of each way are in an order that can be played.

  Usage:
      luajit tools/tests/test-death-blasts.lua
------------------------------------------------------------------------------]]

---@type string
local repoRoot = (function()
    local thisFile = debug.getinfo(1, "S").source:gsub("^@", "")
    local dir = thisFile:match("^(.*)[/\\]tools[/\\]tests[/\\]test%-death%-blasts%.lua$")
    return dir or "."
end)()

package.path = table.concat({
    repoRoot .. "/script/?.lua",
    repoRoot .. "/script/?/__init__.lua",
    repoRoot .. "/tools/?.lua",
    package.path,
}, ";")

--- Just what kindOf looks at.
---@class (exact) TestShipRecord
---@field role string
---@field stacks ItemStack[]

local HeadlessEnv = require("lib.headless_env")
HeadlessEnv.setup({ repoRoot = repoRoot, loadGameConfig = true, quietWarn = true })
for _, name in ipairs({
    "Core.ECS.Entity", "Modules.Physics.Components", "Modules.Rendering.Components",
    "Modules.Constructs.Entities.ExplosionEffectEntity", "Modules.Constructs.Components.ExplosionEffectComponent",
    "Modules.Cameras.Managers.CameraImpulse", "Shared.Gen.Models.HullWreck", "Shared.Audio.Sfx",
}) do
    HeadlessEnv.setPreload(name, function() return {} end)
end
HeadlessEnv.setPreload("Core.ECS.Registry", function()
    return { createEntity = function() return {} end }
end)
HeadlessEnv.setPreload("Shared.Registries.Items", function()
    return {
        ---@param id integer
        ---@return { displayName: string }
        getDefinition = function(_, id) return { displayName = id == 1 and "Remnant Shard" or "Iron" } end,
    }
end)
HeadlessEnv.setPreload("Modules.Economy.Managers.Manifests", function()
    return {
        ---@param record TestShipRecord
        ---@return ItemStack[]
        carried = function(record) return record.stacks end,
    }
end)

rawset(Config, "weapons", Config.weapons or {})
require("Config.Weapons.WeaponConfig")
local Registry = require("Core.ECS.Registry")
local DeathBlasts = require("Modules.Constructs.Systems.DeathBlasts")

local passed, failed = 0, 0
---@param cond boolean
---@param msg string
local function check(cond, msg)
    if cond then
        passed = passed + 1
    else
        failed = failed + 1
        print("  FAIL  " .. msg)
    end
end

---@param archetype string|nil
---@return Entity
local function newEntity(archetype)
    local entity = Registry:createEntity()
    entity.stationArchetype = archetype
    return entity
end

---@type table<Entity, TestShipRecord>
local records = {}
HeadlessEnv.setGlobal("Meridian", { npcs = {
    ---@param entity Entity
    ---@return TestShipRecord|nil
    recordOf = function(_, entity) return records[entity] end,
} })

---@param want string
---@param sizeClass string
---@param record TestShipRecord
---@param what string
local function ship(want, sizeClass, record, what)
    local entity = newEntity()
    records[entity] = record
    local got = DeathBlasts.kindOf(entity, sizeClass)
    check(got == want, string.format("%s: %s, not %s", what, want, tostring(got)))
end

ship("pop", "small", { role = "security", stacks = {} }, "a small ship")
ship("breach", "medium", { role = "security", stacks = {} }, "a medium ship")
ship("breach", "large", { role = "security", stacks = {} }, "a large ship")
ship("warp", "capital", { role = "security", stacks = {} }, "a capital")
ship("annihilation", "small", { role = "miner", stacks = {} }, "an empty miner")
ship("annihilation", "large", { role = "trader", stacks = {} }, "a hauler")
ship("annihilation", "small", { role = "security", stacks = { { id = 1, units = 1 } } }, "remnant aboard")
ship("pop", "small", { role = "security", stacks = { { id = 2, units = 9 } } }, "iron aboard")

for archetype, want in pairs({
    tradeHub = "hub", outpost = "hub", hideout = "hub", refinery = "critical", shipyard = "critical",
}) do
    check(DeathBlasts.kindOf(newEntity(archetype), "capital") == want, archetype .. ": " .. want)
end

for kind, spec in pairs(Config.weapons.deathBlast) do
    check(spec.opens <= spec.throws, kind .. ": opens before its pieces fly")
    check(spec.throws < spec.length, kind .. ": pieces fly before it is over")
    check(spec.main + spec.lasts >= spec.throws, kind .. ": the main blast is there as they fly")
    local last = -1
    for _, boom in ipairs(spec.booms) do
        check(boom[1] >= last and boom[1] < spec.length, kind .. ": its booms are in order")
        check(Config.weapons.deathExplosion[boom[2]] ~= nil, kind .. ": a boom of a known size")
        last = boom[1]
    end
    if spec.hits then check(spec.hits.to < spec.throws, kind .. ": the hits come first") end
end

-- Every role and hull named is one there is
---@param file string
---@return string
local function read(file)
    local f = assert(io.open(repoRoot .. "/res/data/" .. file, "r"))
    local text = f:read("*a")
    f:close()
    return text
end
local npcs, hulls = read("npcs.toml"), read("hulls.toml")
for role in pairs(Config.weapons.deathBlastOf.role) do
    check(npcs:find("[npc.roles." .. role .. "]", 1, true) ~= nil, "role " .. role .. " is in npcs.toml")
end
for hull in pairs(Config.weapons.deathBlastOf.hull) do
    check(hulls:find('name = "' .. hull .. '"', 1, true) ~= nil, "hull " .. hull .. " is in hulls.toml")
end

print(string.format("test-death-blasts: %d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
