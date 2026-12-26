--- The rarest things out there (Config.game.encounters), one module each in
--- Modules/NPC/Encounters:
---
---   IronWatch     old guns that hold a dead system. They warn once.
---   DrownedFleet  a dead realm's warships, out of a rift, still in formation.
---   Drifter       it barely notices you, and nothing hurts it until it is held.
---   Unmaker       it empties every ship near it. Beaten once a game.
---   Attendant     it closes the largest rifts, and whoever is by them is gone.
---                 Beaten once a game.
---
--- This holds what the game remembers of them: what is over for good
--- (`done`), and the time left to the next of each that comes by itself
--- (`timers`, which run only while the player flies where it can come).
---@class (exact) EncountersSave
---@field done table<string, boolean>
---@field timers table<string, number>

---@class (exact) Encounter
---@field update fun(game: Meridian, dt: number)
---@field leave fun() the scene is gone, and all of it with it

---@class (exact) Encounters
---@field done table<string, boolean>
---@field timers table<string, number>
---@field systemId integer|nil the system the scene is of
---@field reset fun()
---@field due fun(key: string, every: number[], dt: number): boolean
---@field retry fun(key: string, seconds: number)
---@field update fun(game: Meridian, dt: number)
---@field snapshot fun(): EncountersSave
---@field restore fun(state: EncountersSave|nil)
local Encounters = { done = {}, timers = {}, systemId = nil }

---@return Encounter[]
local function kinds()
    return {
        require("Modules.NPC.Encounters.IronWatch"),
        require("Modules.NPC.Encounters.DrownedFleet"),
        require("Modules.NPC.Encounters.Drifter"),
        require("Modules.NPC.Encounters.Unmaker"),
        require("Modules.NPC.Encounters.Attendant"),
    }
end

local function leave()
    for _, kind in ipairs(kinds()) do kind.leave() end
    Encounters.systemId = nil
end

function Encounters.reset()
    Encounters.done, Encounters.timers = {}, {}
    leave()
end

--- Count down to one that comes by itself; true once it is time.
---@param key string
---@param every number[]
---@param dt number
---@return boolean
function Encounters.due(key, every, dt)
    local left = (Encounters.timers[key] or every[1] + (every[2] - every[1]) * math.random()) - dt
    Encounters.timers[key] = left > 0 and left or nil
    return left <= 0
end

--- It couldn't come after all: try again soon.
---@param key string
---@param seconds number
function Encounters.retry(key, seconds) Encounters.timers[key] = seconds end

--- Each step.
---@param game Meridian
---@param dt number
function Encounters.update(game, dt)
    if not game.npcs or not game:isTravelGame() or not game.galaxy then return end
    if Encounters.systemId ~= game.currentSystemId then
        leave()
        Encounters.systemId = game.currentSystemId
    end
    for _, kind in ipairs(kinds()) do kind.update(game, dt) end
end

---@return EncountersSave
function Encounters.snapshot()
    ---@type EncountersSave
    local out = { done = {}, timers = {} }
    for key in pairs(Encounters.done) do out.done[key] = true end
    for key, left in pairs(Encounters.timers) do out.timers[key] = left end
    return out
end

---@param state EncountersSave|nil
function Encounters.restore(state)
    Encounters.reset()
    if not state then return end
    for key in pairs(state.done or {}) do Encounters.done[key] = true end
    for key, left in pairs(state.timers or {}) do Encounters.timers[key] = tonumber(left) end
end

return Encounters
