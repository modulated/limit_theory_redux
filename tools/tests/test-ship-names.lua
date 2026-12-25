--[[----------------------------------------------------------------------------
  test-ship-names.lua: the words ships and pilots are named from
  (Shared/Generation/ShipNames.lua), and the written names mixed in with those
  of ships, systems and powers (WrittenNames.lua, SystemNames.lua).

  Usage (from the repository root): luajit tools/tests/test-ship-names.lua
------------------------------------------------------------------------------]]

package.path = "./script/?.lua;./script/?/__init__.lua;./tools/?.lua;" .. package.path

local FactionNames = require("Modules.NPC.FactionNames")
local ShipNames = require("Shared.Generation.ShipNames")
local SystemNames = require("Shared.Generation.SystemNames")
local WrittenNames = require("Shared.Generation.WrittenNames")

local passed, failed = 0, 0
---@param name string
---@param ok boolean
local function check(name, ok)
    if ok then
        passed = passed + 1
    else
        failed = failed + 1
        print("FAIL: " .. name)
    end
end

--- The words of some lists that are there more than once.
---@param lists string[][]
---@return string
local function repeats(lists)
    ---@type table<string, boolean>
    local seen = {}
    ---@type string[]
    local out = {}
    for _, list in ipairs(lists) do
        for _, word in ipairs(list) do
            if seen[word] then out[#out + 1] = word end
            seen[word] = true
        end
    end
    return table.concat(out, ", ")
end

--- Counts up, so every word is drawn in turn.
---@class (exact) ShipNamesCounterRNG : RNG
---@field __index? ShipNamesCounterRNG
---@field n integer
local ShipNamesCounterRNGMT = {}
ShipNamesCounterRNGMT.__index = ShipNamesCounterRNGMT

local counter = setmetatable({ n = 0 }, ShipNamesCounterRNGMT)
---@param lo integer
---@param hi integer
---@return integer
function counter:getInt(lo, hi)
    self.n = self.n + 1
    return lo + self.n % (hi - lo + 1)
end
--- Never a written name.
---@return number
function counter:getUniform() return 0.99 end
local rng = counter

local twice = repeats({ ShipNames.outlawFirst, ShipNames.outlawLast, ShipNames.hulls })
check("no word is on two callsign lists or twice on one: " .. twice, twice == "")
twice = repeats({ ShipNames.givenNames })
check("no given name twice: " .. twice, twice == "")
twice = repeats({ ShipNames.familyNames })
check("no family name twice: " .. twice, twice == "")

---@type table<string, boolean>
local used = {}
local count = 0
for _ = 1, #ShipNames.hulls do
    ShipNames.hull(rng, used)
end
for _ in pairs(used) do count = count + 1 end
check("hull names do not repeat until all are used", count == #ShipNames.hulls)
check("then there is still a name", ShipNames.hull(rng, used) ~= "")

check("a pilot has two names", ShipNames.pilot(rng):match("^%S+ %S+$") ~= nil)
check("a role with no list keeps its label", ShipNames.trade("Station Crew", "12") == "Station Crew")
check("the same ship is always called the same",
    ShipNames.trade("Trader", "48151623") == ShipNames.trade("Trader", "48151623"))
for label, names in pairs(ShipNames.trades) do
    ---@type table<string, boolean>
    local seen = {}
    local kinds = 0
    for seed = 1, 400 do
        local name = ShipNames.trade(label, tostring(seed * 7919))
        if not seen[name] then
            seen[name] = true
            kinds = kinds + 1
        end
    end
    check(label .. ": every word comes up", kinds == #names)
end

-- The written names
math.randomseed(11)
---@class (exact) ShipNamesDiceRNG : RNG
---@field __index? ShipNamesDiceRNG
local ShipNamesDiceRNGMT = {}
ShipNamesDiceRNGMT.__index = ShipNamesDiceRNGMT

local dice = setmetatable({}, ShipNamesDiceRNGMT)
---@param lo integer
---@param hi integer
---@return integer
function dice:getInt(lo, hi) return math.random(lo, hi) end
---@return number
function dice:getUniform() return math.random() end
local chance = dice

---@type table<string, boolean>
local written = {}
for _, list in ipairs({ WrittenNames.systems, WrittenNames.warships, WrittenNames.haulers, WrittenNames.pirateShips }) do
    for _, name in ipairs(list) do
        check("written once: " .. name, not written[name])
        written[name] = true
    end
end
---@type integer, integer, integer
local drawn, ofThose, doubled = 0, 0, 0
for _ = 1, 200 do -- galaxies
    ---@type table<string, boolean>, table<string, boolean>
    local taken, seen = {}, {}
    local sysDoubled = 0
    for _ = 1, 16 do
        local name = SystemNames.draw(chance, taken)
        drawn = drawn + 1
        ofThose = ofThose + (written[name] and 1 or 0)
        sysDoubled = sysDoubled + (seen[name] and 1 or 0)
        seen[name] = true
    end
    local facDoubled = 0
    for i = 1, 4 do
        local realm, short = FactionNames.realm(chance, taken, i)
        local clan = FactionNames.clan(chance, taken, i)
        for _, name in ipairs({ realm, short, clan }) do
            -- (a realm whose ships go by its own whole name has one, not two)
            if name ~= realm or short ~= realm then
                facDoubled = facDoubled + (seen[name] and 1 or 0)
            end
            seen[name] = true
        end
    end
    doubled = doubled + sysDoubled + facDoubled
end
check(string.format("about one system in three has a written name (%.2f)", ofThose / drawn), math.abs(ofThose / drawn - 1 / 3) < 0.05)
check(string.format("no two systems, realms or clans of a galaxy share a name (%d)", doubled), doubled == 0)
local ships = 0
for _ = 1, 900 do ships = ships + (written[ShipNames.outlaw(chance, {})] and 1 or 0) end
check(string.format("nor do outlaws always make theirs up (%d of 900)", ships), ships > 230 and ships < 370)
local warships = 0
for _ = 1, 900 do
    local name = ShipNames.hull(chance, {}, true)
    for _, w in ipairs(WrittenNames.warships) do warships = warships + (w == name and 1 or 0) end
    for _, h in ipairs(WrittenNames.haulers) do check("no warship is called " .. h, h ~= name) end
end
check(string.format("a lost warship can have a warship's name (%d of 900)", warships), warships > 230 and warships < 370)

print(string.format("test-ship-names: %d passed, %d failed", passed, failed))
if failed > 0 then os.exit(1) end
