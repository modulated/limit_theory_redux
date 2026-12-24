local WrittenNames = require("Shared.Generation.WrittenNames")

--- What the star systems are called: a written name, or one like it, by who
--- settled there. The old gate worlds have names older than anyone's
--- language; hard people named places for what they found; pilgrims for what
--- they hoped.
---@class (exact) SystemNames
---@field gateWorld fun(rng: RNG): string, string
---@field draw fun(rng: RNG, used: table<string, boolean>): string
local SystemNames = {}

local OLD_FIRST = {
    "Vael", "Orr", "Thess", "Cald", "Ysm", "Karr", "Ilv", "Morg", "Ser", "Dun", "Ald", "Vorr", "Bryn", "Corr", "Hald",
    "Esk", "Tarn", "Lorr", "Osm", "Ravel", "Gwend", "Hesk", "Nev", "Umbr",
}
local OLD_LAST = {
    "moor", "isane", "arn", "rith", "eren", "owen", "aine", "hast", "aveth", "hallow", "ermere", "ane", "oth", "isk",
    "holt", "adain", "oric", "une", "amar", "essen",
}

local HARD_FIRST = { "Cold", "Bitter", "Ash", "Salt", "Grey", "Thin", "Stone", "Dust", "Frost", "Rust", "Hard", "Bleak" }
local HARD_LAST = { "harbour", "well", "fall", "mourn", "water", "reach", "hearth", "stead", "hollow", "field", "ford", "march" }
local HARD_WORDS = { "Last", "Long", "Hollow", "Second", "Broken", "Lean", "Poor", "Far", "Gallows", "Widow's", "Hangman's", "Beggar's" }
local HARD_THINGS = { "Winter", "Claim", "Reach", "Harvest", "Crossing", "Supper", "Watch", "Wager", "Ember", "Shovel", "Mile", "Portion" }

local PILGRIM_FIRST = { "Candle", "Vesper", "Veil", "Lamp", "Prayer", "Vigil", "Psalm", "Pilgrim" }
local PILGRIM_LAST = { "fast", "fall", "watch", "light", "mark", "gate", "stow", "wake" }
local SAINTS = { "Orrin", "Maren", "Ansgar", "Ilse", "Corvane", "Hesper", "Aldous", "Perpetua", "Osric", "Edda" }
local SAINTS_OWN = { "Rest", "Door", "Lamp", "Vigil", "Patience", "Silence" }
local COUNTED = { "First", "Third", "Fifth", "Seventh", "Eighth", "Twelfth", "Quiet", "Unspoken" }
local COUNTED_THINGS = { "Mercy", "Vigil", "Candle", "Bell", "Harbour", "Lesson" }

---@param rng RNG
---@param list string[]
---@return string
local function pick(rng, list) return list[rng:getInt(1, #list)] end

--- An old gate world: "Vaelmoor". The realms take their names from the same
--- language (FactionNames.root).
---@param rng RNG
---@return string name, string first the part it starts with
function SystemNames.gateWorld(rng)
    local first = pick(rng, OLD_FIRST)
    return first .. pick(rng, OLD_LAST), first
end

---@param rng RNG
---@return string
local function madeUp(rng)
    local who = rng:getUniform()
    if who < 0.5 then return (SystemNames.gateWorld(rng)) end
    if who < 0.65 then return pick(rng, HARD_FIRST) .. pick(rng, HARD_LAST) end
    if who < 0.8 then return pick(rng, HARD_WORDS) .. " " .. pick(rng, HARD_THINGS) end
    if who < 0.88 then return pick(rng, PILGRIM_FIRST) .. pick(rng, PILGRIM_LAST) end
    if who < 0.95 then return "Saint " .. pick(rng, SAINTS) .. "'s " .. pick(rng, SAINTS_OWN) end
    return pick(rng, COUNTED) .. " " .. pick(rng, COUNTED_THINGS)
end

--- A system's name, not one in `used`, which it is then added to.
---@param rng RNG
---@param used table<string, boolean>
---@return string
function SystemNames.draw(rng, used)
    local name = WrittenNames.name(rng, WrittenNames.systems, used)
    if name then return name end
    name = madeUp(rng)
    for _ = 1, 30 do
        if not used[name] then break end
        name = madeUp(rng)
    end
    used[name] = true
    return name
end

return SystemNames
