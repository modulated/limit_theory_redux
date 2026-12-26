local Fields = require("Shared.Data.Fields")
local Toml = require("Shared.Data.Toml")

--- Loads `res/data/lore.toml`: the words of the lore that text can be asked
--- about (RichText picks them out, EntityTooltip shows what they mean).
---@class (exact) LoreData
---@field words fun(): LoreWord[]
---@field byName fun(name: string): LoreWord|nil
---@field textOf fun(word: LoreWord): string, boolean
---@field learn fun(name: string, text: string)
---@field forget fun()
local LoreData = {}

---@class (exact) LoreWord
---@field name string what its card is titled
---@field spellings string[] every way text can write it, case and all
---@field kind string what sort of thing it is ("House", "Faith")
---@field faction string|nil the faction it belongs to: its card shows your standing
---@field text string what it means

local FILE = "lore.toml"
local WORD_FIELDS = { "name", "also", "only", "kind", "faction", "text" }
---@type LoreWord[]|nil
local words = nil
---@type table<string, LoreWord>
local byName = {}
--- What the player has learnt better, by word (a place found:
--- Modules/Exploration/Managers/Landmarks)
---@type table<string, string>
local learnt = {}

---@return LoreWord[]
function LoreData.words()
    if words then return words end
    ---@type LoreWord[]
    local out = {}
    ---@type table<string, string>
    local taken = {}
    for _, f in ipairs(Fields.of(Toml.load(FILE), FILE, { "word" }):subList("word", "word", WORD_FIELDS)) do
        local name = f:str("name")
        -- `only` in place of the name: the name itself reads as something else
        ---@type string[]
        local spellings = f:optStrList("only") or { name }
        for _, s in ipairs(f:optStrList("also") or {}) do spellings[#spellings + 1] = s end
        for _, s in ipairs(spellings) do
            if taken[s] then f:fail("'%s' is already a spelling of '%s'", s, taken[s]) end
            taken[s] = name
        end
        local word = { name = name, spellings = spellings, kind = f:str("kind"),
            faction = f:optStr("faction"), text = f:str("text") }
        out[#out + 1] = word
        byName[name] = word
    end
    words = out
    return out
end

---@param name string
---@return LoreWord|nil
function LoreData.byName(name)
    LoreData.words()
    return byName[name]
end

--- What a word's card says, and whether something found has changed it.
---@param word LoreWord
---@return string text, boolean changed
function LoreData.textOf(word)
    local text = learnt[word.name]
    return text or word.text, text ~= nil
end

--- From now on a word's card says this instead.
---@param name string
---@param text string
function LoreData.learn(name, text)
    learnt[name] = text
end

--- Every card back to what a new pilot knows.
function LoreData.forget()
    learnt = {}
end

return LoreData
