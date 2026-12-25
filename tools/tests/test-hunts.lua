--[[----------------------------------------------------------------------------
  test-hunts: hunters scan the player down before they come (Modules.NPC.Hunts):
  how long each ship takes to find, what hides it, and what the player is told.
----------------------------------------------------------------------------]]

---@type string
local repoRoot = (function()
    local thisFile = debug.getinfo(1, "S").source:gsub("^@", "")
    return thisFile:match("^(.*)[/\\]tools[/\\]tests[/\\]test%-hunts%.lua$") or "."
end)()

package.path = table.concat({
    repoRoot .. "/tools/?.lua",
    repoRoot .. "/script/?.lua",
    repoRoot .. "/script/?/__init__.lua",
    package.path,
}, ";")

local HeadlessCombat = require("lib.headless-combat")
local env = HeadlessCombat.setup({ repoRoot = repoRoot, quietWarn = true })
local HeadlessEnv = require("lib.headless_env")

HeadlessEnv.setPreload("Shared.Audio.ShipVoice", function()
    return { play = function() end }
end)
local speed = 0
HeadlessEnv.setPreload("Modules.Constructs.Systems.ShipFlightSystem", function()
    return { getSpeed = function() return speed end }
end)
HeadlessEnv.setPreload("Modules.Sensors.SignalTracker", function()
    return { scanning = false }
end)

local Hunts = require("Modules.NPC.Hunts")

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

---@type table<string, number>
local stats = {}
local hull, hidden, firing = "M", false, false
---@type string[]
local said = {}
local ship = env.makeMockShip({ name = "Raker", health = 400, shield = 100, armor = 0, sizeClass = "medium" })
local mock = env.makeMockGame({ playerShip = ship, seed = 733, currentSystemId = 1 })
rawset(mock, "isTravelGame", function() return true end)
rawset(mock, "playerHullClass", function() return hull end)
rawset(mock, "unseen", function() return hidden end)
rawset(mock, "playerBattery", { isFiring = function() return firing end })
---@param _ HeadlessMockGame
---@param key string
---@param default? number
---@return number
rawset(mock, "fitStat", function(_, key, default) return stats[key] or default or 0 end)
---@param _ HeadlessMockGame
---@param kicker string
rawset(mock, "alert", function(_, kicker) said[#said + 1] = kicker end)
---@param _ HeadlessMockGame
---@param text string
rawset(mock, "notify", function(_, text) said[#said + 1] = text end)
HeadlessEnv.setGlobal("Meridian", mock)

local top = Config.game.shipFlight.maxSpeedGame

--- Seconds until the hunters find a ship, or nil when they don't in `most`.
---@param most number
---@return number|nil
local function timeToFind(most)
    Hunts.reset()
    said = {}
    local found = false
    Hunts.start(mock, "law", "Security hunters", RNG.Create(7), function() found = true end)
    for t = 1, most do
        Hunts.update(mock, 1)
        if found then return t end
    end
    return nil
end

speed = top
local medium = timeToFind(1000) or 0
check(medium >= 100 and medium <= 140, "a medium ship under way is found in about 2 minutes: " .. medium)
check(said[1] == "SCANNED", "the first sweep that touches it is announced")
check(#said == 2, "and once more at half a fix: " .. #said)
hull = "C"
local capital = timeToFind(1000) or 0
check(capital < 60, "a capital is found in under a minute: " .. capital)
hull, speed = "S", 0
local small = timeToFind(2000)
check(small == nil or small >= 240, "a small ship holding still takes 4 minutes or more: " .. tostring(small))
hull, speed = "M", 0
local still = timeToFind(2000) or 0
check(still > medium * 1.5, "holding still buys a medium ship time: " .. still)
speed, firing = top, true
check((timeToFind(1000) or 0) < medium * 0.7, "guns give it away")
firing = false
stats.signature = 0.5
check((timeToFind(1000) or 0) > medium * 1.7, "a quiet fit halves how fast it is found")
stats.signature = nil

-- Found out halfway, then hidden: they lose it and give up
Hunts.reset()
said = {}
local found = false
local hunt = assert(Hunts.start(mock, "law", "Security hunters", RNG.Create(7), function() found = true end))
check(Hunts.start(mock, "law", "Security hunters", RNG.Create(7), function() end) == nil, "one hunt of a kind at a time")
check(Hunts.statusLine(mock) == nil, "nothing on the HUD before a sweep has touched the ship")
for _ = 1, 70 do Hunts.update(mock, 1) end
check(hunt.fix > 0.4 and (Hunts.statusLine(mock) or ""):find("closing in", 1, true) ~= nil,
    "the HUD says how close they are: " .. tostring(Hunts.statusLine(mock)))
check((Hunts.statusLine(mock) or ""):find("o'clock", 1, true) ~= nil, "and which way")
hidden = true
for _ = 1, 20 do Hunts.update(mock, 1) end
check((Hunts.statusLine(mock) or ""):find("losing you", 1, true) ~= nil, "hidden, they lose the ship")
for _ = 1, 120 do Hunts.update(mock, 1) end
check(not found and Hunts.running("law") == nil, "and give up")
check(said[#said]:find("lost your trail", 1, true) ~= nil, "which the player hears")
hidden = false

Hunts.start(mock, "bounty", "Bounty hunters", RNG.Create(9), function() found = true end)
rawset(mock, "currentSystemId", 2)
Hunts.update(mock, 1)
check(Hunts.running("bounty") == nil and not found, "leaving the system ends the hunt")

print(string.format("Hunts: %d passed, %d failed", passed, failed))
if failed > 0 then os.exit(1) end
