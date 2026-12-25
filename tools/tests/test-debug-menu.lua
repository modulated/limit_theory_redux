--[[----------------------------------------------------------------------------
  test-debug-menu: headless checks of what the debug menu's search finds, in
  what order, and how the list is cut into sections.

  Usage:
      luajit tools/tests/test-debug-menu.lua

  Exit status 1 on any assertion failure.
------------------------------------------------------------------------------]]

---@type string
local repoRoot = (function()
    local thisFile = debug.getinfo(1, "S").source:gsub("^@", "")
    local dir = thisFile:match("^(.*)[/\\]tools[/\\]tests[/\\]test%-debug%-menu%.lua$")
    return dir or "."
end)()

package.path = table.concat({
    repoRoot .. "/script/?.lua",
    repoRoot .. "/script/?/__init__.lua",
    repoRoot .. "/tools/?.lua",
    package.path,
}, ";")

local HeadlessEnv = require("lib.headless_env")
local env = require("lib.headless-combat").setup({ repoRoot = repoRoot, quietWarn = true })

-- Nothing is drawn here: the pieces it is drawn with are empty
for _, name in ipairs({ "Hud.ItemTooltip", "TextEntry", "ScrollBar", "LineIcon", "Motion" }) do
    HeadlessEnv.setPreload("UI.HmGui.Components." .. name, function() return {} end)
end
HeadlessEnv.setPreload("UI.HmGui.Views.Gameplay.StationFrame", function() return {} end)
HeadlessEnv.setPreload("UI.HmGui.Styles.EdgeStyle", function()
    return { color = {}, SCROLLBAR_GUTTER = 16 }
end)
HeadlessEnv.setPreload("Input.CursorManager", function() return {} end)
HeadlessEnv.setPreload("Shared.Audio.Sfx", function() return {} end)

require("Shared.Definitions.ItemDefs")
require("Shared.Definitions.HullDefs")
require("Shared.Definitions.FittingDefs")
local DebugMenu = require("UI.HmGui.Views.Gameplay.DebugMenu")

local passed, failed = 0, 0
---@param ok boolean
---@param what string
local function check(ok, what)
    if ok then
        passed = passed + 1
    else
        failed = failed + 1
        print("FAIL: " .. what)
    end
end

---@type { sums: integer[] }
local given = { sums = {} }
local game = env.makeMockGame({ seed = 1, simTime = 0 })
rawset(game, "galaxy", { systems = { { id = 1, name = "Kell" }, { id = 2, name = "Shieldmoor" } } })
rawset(game, "debugGiveCredits",
    ---@param _ HeadlessMockGame
    ---@param n integer
    function(_, n) table.insert(given.sums, n) end
)

local all = DebugMenu.entries(game)
check(DebugMenu.entries(game) == all, "the list is made once")

---@param query string
---@return DebugEntry[]
local function search(query) return DebugMenu.matching(all, query) end

---@param list DebugEntry[]
---@param text string
---@return DebugEntry|nil
local function named(list, text)
    for _, e in ipairs(list) do
        if e.text == text then return e end
    end
    return nil
end

print("1. What is in it")
local sections = DebugMenu.sections(all)
check(table.concat(sections, ",", 1, 4) == "Ship,Hulls,Spawn,Systems", "the ship, hulls, spawns and systems come first")
---@type table<string, boolean>
local seen = {}
for _, name in ipairs(sections) do
    check(not seen[name], name .. " is one section")
    seen[name] = true
end
check(seen["Module"] and seen["Weapon"] and seen["Ore"] and not seen["Currency"], "then the items by their group")

print("2. What a search finds")
check(#search("") == #all, "an empty search is everything")
check(#search("no such thing") == 0, "nothing matches nonsense")
local cell = named(search("aegis cell"), "Aegis Cell")
check(cell ~= nil and cell.item ~= nil, "an item by its name")
check(named(search("cell aegis"), "Aegis Cell") ~= nil, "in any order of the words")
check(named(search("shield module"), "Aegis Cell") ~= nil, "by what it does and its group")
check(named(search("shield"), "Shieldmoor") ~= nil, "a system in the same search")
check(named(search("god"), "God mode") ~= nil and named(search("cash"), "Credits") ~= nil, "and what the ship tab does")
for _, e in ipairs(search("t4 weapon")) do
    if e.item then check(e.find:find("t4", 1, true) ~= nil, e.text .. " is of the tier searched for") end
end

print("3. In what order")
local rank, section = 0, ""
for _, e in ipairs(search("shield")) do
    if e.section ~= section then rank, section = 0, e.section end
    local at = e.text:lower():find("shield", 1, true)
    local now = at == 1 and 1 or (at and 2 or 3)
    check(now >= rank, e.text .. " comes after the closer matches")
    rank = now
end

print("4. The rows")
local ores = DebugMenu.rows(all, "Ore")
check(#ores > 0 and ores[1].entry ~= nil, "one section has no heads")
local results = DebugMenu.rows(search("shield"), nil)
local heads, counted, entries = 0, 0, 0
for _, row in ipairs(results) do
    if row.head then heads, counted = heads + 1, counted + row.count else entries = entries + 1 end
end
check(heads > 1 and counted == entries and entries == #search("shield"), "every section has a head with its count")
for _, row in ipairs(DebugMenu.rows(all, "All items")) do
    if row.entry then check(row.entry.item ~= nil, row.entry.text .. " is an item") end
end

print("5. The credit buttons")
for _, button in ipairs(assert(named(all, "Credits")).buttons) do button.run(game) end
check(table.concat(given.sums, ",") == "10000,100000,1000000,10000000", "give what they say")

print(string.format("\ntest-debug-menu: %d passed, %d failed", passed, failed))
if failed > 0 then os.exit(1) end
