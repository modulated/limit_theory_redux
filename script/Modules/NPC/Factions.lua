--- Factions: who is hostile to whom. A faction is also the ship's Targetable
--- team, so the weapon batteries use the same names (a battery engages the
--- teams its faction is hostile to; see WeaponBattery's `hostileTeams`).
---
--- The teams are roles: security is the navy of the realm that holds (or
--- patrols) the system, pirates the clan that holds (or raids) it, traders
--- the merchants' guild. Their names, colours and the player's standing are
--- the realm's, clan's or guild's (Modules/NPC/Polities.lua); a standing is
--- kept under the realm's or clan's id ("p1", ...), which `name`, `color`
--- and Reputation also take.
---
--- The relations and fallback colours are in Config.game.factions.
---@class Factions
local Factions = {
    Player = "player",
    Security = "security",
    Trader = "trader",
    Pirate = "pirate",
}

---@param faction string
---@return table config Config.game.factions[faction] (empty when unknown)
local function config(faction)
    return Config.game.factions[faction] or {}
end

--- Whether ships of faction `a` attack ships of faction `b`. Between the
--- player and a faction it is the player's standing with that faction
--- (Reputation); between NPC factions, Config.game.factions.
---@param a string
---@param b string
---@return boolean
function Factions.isHostile(a, b)
    if a == b then return false end
    -- With the player: the standing, or the law (wanted here: security
    -- attacks on sight, and the player's guns answer)
    if a == Factions.Player then
        return Factions.reputation():isHostile(b) or require("Modules.NPC.Wanted"):hostileToPlayer(b)
    end
    if b == Factions.Player then
        return Factions.reputation():isHostile(a) or require("Modules.NPC.Wanted"):hostileToPlayer(a)
    end
    local hostile = config(a).hostileTo
    return hostile ~= nil and hostile[b] == true
end

--- The teams a faction's weapons engage, as a list.
---@param faction string
---@return string[]
function Factions.hostileTeams(faction)
    local teams = {}
    for team in pairs(Config.game.factions) do
        if Factions.isHostile(faction, team) then teams[#teams + 1] = team end
    end
    table.sort(teams)
    return teams
end

--- Reputation, required late (it requires Factions).
function Factions.reputation()
    return require("Modules.NPC.Reputation")
end

--- Polities, required late (it is generated with the galaxy).
---@return Polities
function Factions.polities()
    return require("Modules.NPC.Polities")
end

--- The realm or clan a team or standing key stands for in the system
--- being played (nil for the player, the guild, or before a galaxy).
---@param faction string a team or a polity id
---@return Polity|nil
function Factions.polity(faction)
    local P = Factions.polities()
    return P.byId[faction] or P:forTeam(faction)
end

--- The key the player's standing with `faction` is kept under: the realm's
--- or clan's id for security and pirates, the faction itself otherwise.
---@param faction string
---@return string
function Factions.standingKey(faction)
    local polity = Factions.polity(faction)
    return polity and polity.id or faction
end

--- The team a standing key's realm or clan fields (the key itself if it is a team).
---@param key string
---@return string
function Factions.teamOf(key)
    local polity = Factions.polities().byId[key]
    return polity and polity.kind or key
end

---@param faction string a team or a polity id
---@return string
function Factions.name(faction)
    local polity = Factions.polity(faction)
    if polity then return polity.name end
    local guild = Factions.polities().guild
    if faction == Factions.Trader and guild then return guild.name end
    return config(faction).name or faction
end

---@param faction string a team or a polity id
---@return number r, number g, number b
function Factions.color(faction)
    local polity = Factions.polity(faction)
    local c = polity and polity.color or config(faction).color or { 0.8, 0.8, 0.8 }
    return c[1], c[2], c[3]
end

--- A ship's label: its role's (`roleLabel`), under its realm or clan, e.g.
--- "Thalvane Warden", "Sable Fang scout".
---@param faction string
---@param roleLabel string
---@return string
function Factions.shipLabel(faction, roleLabel)
    local polity = Factions.polity(faction)
    if not polity then return roleLabel end
    if polity.kind == Factions.Security then
        return polity.short .. " " .. (polity.trooper or roleLabel)
    end
    local rest = roleLabel:lower():gsub("^pirate%s*", "")
    return polity.short .. " " .. (rest ~= "" and rest or "raider")
end

return Factions
