local Fields = require("Shared.Data.Fields")
local LoreData = require("Shared.Data.LoreData")
local Toml = require("Shared.Data.Toml")

--- Loads `res/data/landmarks.toml`: the places every galaxy hides
--- (Modules/Exploration/Managers/Landmarks).
---@class (exact) LandmarkData
---@field places fun(): LandmarkDef[]
---@field settings fun(): LandmarkSettings
---@field byId fun(id: string): LandmarkDef|nil
local LandmarkData = {}

---@class (exact) LandmarkDef
---@field id string
---@field name string
---@field line string its line in the Meridian Log
---@field radius number game units
---@field belt boolean it lies in an asteroid belt, where its system has one
---@field figure number[][] its constellation on the log's chart: lines of x, y, x, y...
---@field word string|nil the lore word finding it changes
---@field text string|nil what that word's card says from then on

---@class (exact) LandmarkSettings
---@field detectRange number how far off a plain hull hears a place's signal, game units
---@field identifyRange number inside this, the sensors have its exact place
---@field streamRange number
---@field near number how far a place lies from what it lies by: shares of detectRange
---@field far number

local FILE = "landmarks.toml"
---@type LandmarkDef[]|nil
local places = nil
---@type LandmarkSettings|nil
local settings = nil
---@type table<string, LandmarkDef>
local byId = {}

---@return LandmarkDef[], LandmarkSettings
local function load()
    if places and settings then return places, settings end
    local file = Fields.of(Toml.load(FILE), FILE, { "settings", "place" })
    local s = file:sub("settings", { "detect_range", "identify_range", "stream_range", "near", "far" })
    ---@type LandmarkSettings
    local set = {
        detectRange = s:num("detect_range", 0), identifyRange = s:num("identify_range", 0),
        streamRange = s:num("stream_range", 0), near = s:num("near", 0), far = s:num("far", 0),
    }
    if set.near >= set.far or set.far >= 1 then s:fail("near must be under far, and far under 1") end
    ---@type LandmarkDef[]
    local out = {}
    ---@type table<string, string>
    local words = {}
    for _, f in ipairs(file:subList("place", "place", { "id", "name", "line", "radius", "belt", "figure", "word", "text" })) do
        ---@type LandmarkDef
        local def = {
            id = f:str("id"), name = f:str("name"), line = f:str("line"), radius = f:num("radius", 0),
            belt = f:optBool("belt") == true, figure = f:numLists("figure"),
            word = f:optStr("word"), text = f:optStr("text"),
        }
        if byId[def.id] then f:fail("there are two places '%s'", def.id) end
        if (def.word == nil) ~= (def.text == nil) then f:fail("has a word without a text, or a text without a word") end
        local word = def.word
        if word then
            if not LoreData.byName(word) then f:fail("changes '%s', which is not a word in lore.toml", word) end
            if words[word] then f:fail("changes '%s', which '%s' already does", word, words[word]) end
            words[word] = def.name
        end
        byId[def.id] = def
        out[#out + 1] = def
    end
    places, settings = out, set
    return out, set
end

---@return LandmarkDef[]
function LandmarkData.places()
    return (load())
end

---@return LandmarkSettings
function LandmarkData.settings()
    local _, set = load()
    return set
end

---@param id string
---@return LandmarkDef|nil
function LandmarkData.byId(id)
    load()
    return byId[id]
end

return LandmarkData
