local SystemNames = require("Shared.Generation.SystemNames")
local WrittenNames = require("Shared.Generation.WrittenNames")

--- Procedural names for the galaxy's powers (Modules/NPC/Polities.lua):
--- realms that hold constellations of systems, pirate clans on the fringes,
--- and the merchants' guild. Each game's names come from its galaxy seed,
--- so a saved game keeps them. About one in three is a written one
--- (WrittenNames).
---@class (exact) FactionNames
---@field root fun(rng: RNG, used: table<string, boolean>): string
---@field realm fun(rng: RNG, used: table<string, boolean>, index: integer): string, string, string, number[]
---@field clan fun(rng: RNG, used: table<string, boolean>, index: integer): string, string, number[]
---@field guild fun(rng: RNG, used: table<string, boolean>): string, string
local FactionNames = {}

-- {R} is the realm's root name
local REALMS = {
    "The {R} Regency", "Palatinate of {R}", "The {R} Mandate", "Crown of {R}", "The {R} Remainder", "Marches of {R}",
    "Protectorate of {R}", "The {R} Tetrarchy", "Throne of {R}", "The {R} Synod", "Covenant of {R}", "Dominion of {R}",
}
local TROOPERS = { "Warden", "Lancer", "Sentinel", "Marshal", "Templar", "Vigil", "Cohort", "Paladin" }

local CLAN_ADJECTIVES = {
    "Crimson", "Ashen", "Hollow", "Black", "Gilded", "Rusted", "Sable", "Howling", "Bleeding",
    "Pale", "Starving", "Cinder", "Shattered", "Grinning", "Drowned", "Iron",
}
local CLAN_NOUNS = {
    "Maw", "Fang", "Corsairs", "Reavers", "Choir", "Lanterns", "Brood", "Tide", "Wake", "Hand",
    "Crows", "Jackals", "Knives", "Saints", "Hounds", "Veil",
}
local GUILDS = {
    "The {R} Assurance", "The {R} Bourse", "{R} Tontine", "{R} Counting House", "The {R} Company", "{R} Escrow",
}

local LAWFUL_COLORS = {
    { 0.35, 0.65, 1.0 }, { 0.45, 0.9, 0.6 }, { 0.95, 0.85, 0.4 }, { 0.75, 0.6, 1.0 },
    { 0.4, 0.9, 0.95 },
}
local CLAN_COLORS = {
    { 1.0, 0.3, 0.25 }, { 1.0, 0.55, 0.2 }, { 0.95, 0.3, 0.65 }, { 0.8, 0.45, 0.3 },
}

---@generic T
---@param rng RNG
---@param list T[]
---@return T
local function pick(rng, list)
    return list[rng:getInt(1, #list)]
end

--- A root name, e.g. "Morghast": an old gate world's, not one already used.
---@param rng RNG
---@param used table<string, boolean>
---@return string
function FactionNames.root(rng, used)
    local name, onset = "", ""
    for _ = 1, 30 do
        name, onset = SystemNames.gateWorld(rng)
        -- No two roots start alike
        if not used[name] and not used["onset:" .. onset] and #name <= 10 then break end
    end
    used[name] = true
    used["onset:" .. onset] = true
    return name
end

---@param rng RNG
---@param used table<string, boolean>
---@param index integer which realm (its colour)
---@return string name, string short, string trooper, number[] color
function FactionNames.realm(rng, used, index)
    local written = WrittenNames.power(rng, WrittenNames.realms, used)
    local root = written and written.short or FactionNames.root(rng, used)
    local name = written and written.name or pick(rng, REALMS):gsub("{R}", root)
    local trooper = pick(rng, TROOPERS)
    for _ = 1, 10 do
        if not used["trooper:" .. trooper] then break end
        trooper = pick(rng, TROOPERS)
    end
    used["trooper:" .. trooper] = true
    return name, root, trooper, LAWFUL_COLORS[(index - 1) % #LAWFUL_COLORS + 1]
end

---@param rng RNG
---@param used table<string, boolean>
---@param index integer which clan (its colour)
---@return string name, string short, number[] color
function FactionNames.clan(rng, used, index)
    local color = CLAN_COLORS[(index - 1) % #CLAN_COLORS + 1]
    local written = WrittenNames.power(rng, WrittenNames.clans, used)
    if written then return written.name, written.short, color end
    ---@type string
    local short
    for _ = 1, 20 do
        if rng:getUniform() < 0.25 then
            short = FactionNames.root(rng, used) .. "'s " .. pick(rng, CLAN_NOUNS)
        else
            short = pick(rng, CLAN_ADJECTIVES) .. " " .. pick(rng, CLAN_NOUNS)
        end
        if not used[short] then break end
    end
    used[short] = true
    local name = short:find("'s ") and short or ("The " .. short)
    return name, short, color
end

---@param rng RNG
---@param used table<string, boolean>
---@return string name, string short
function FactionNames.guild(rng, used)
    local written = WrittenNames.power(rng, WrittenNames.guilds, used)
    if written then return written.name, written.short end
    local root = FactionNames.root(rng, used)
    return (pick(rng, GUILDS):gsub("{R}", root)), root
end

return FactionNames
