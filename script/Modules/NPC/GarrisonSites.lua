local Factions = require("Modules.NPC.Factions")

--- Which systems have a garrison (Config.game.garrisons), and which of the
--- GarrisonModels it is. Every realm has one in its home system, and one in
--- each of the few border systems with the most foes next door.
---
--- They are chosen from the galaxy as it was generated, before any system
--- changed hands: the same ones every time a game is loaded, with nothing to
--- save. One that is in a system taken since is its new owner's.
---@class (exact) GarrisonSites
---@field choose fun(polities: Polities, seeds: table<integer, { owner: string, control: number }>, seed: GameSeed): table<integer, string>
local GarrisonSites = {}

--- How much the realm would want guns in one of its systems: a rival realm
--- next door counts for two of a clan's systems.
---@param polities Polities
---@param seeds table<integer, { owner: string, control: number }>
---@param systemId integer
---@return integer
local function menace(polities, seeds, systemId)
    local owner = seeds[systemId].owner
    ---@type integer
    local sum = 0
    for _, nb in ipairs(polities.adjacent[systemId] or {}) do
        local other = seeds[nb] and polities.byId[seeds[nb].owner]
        if other and other.id ~= owner then
            if other.kind == Factions.Pirate then
                sum = sum + 1
            elseif not polities:isFriendlyStance(owner, other.id) then
                sum = sum + 2
            end
        end
    end
    return sum
end

---@param polities Polities its realms, neighbours and first stances made
---@param seeds table<integer, { owner: string, control: number }> who holds what
---@param seed GameSeed
---@return table<integer, string> families by system id
function GarrisonSites.choose(polities, seeds, seed)
    local c = Config.game.garrisons
    local rng = RNG.Create(seed + 48611)
    ---@param usual string
    ---@return string
    local function family(usual) return rng:getUniform() < c.culverins and "culverin" or usual end
    ---@type table<integer, string>
    local sites = {}
    ---@param realm Polity
    ---@return { id: integer, menace: integer }[]
    local function bordersOf(realm)
        ---@type { id: integer, menace: integer }[]
        local borders = {}
        for id, held in pairs(seeds) do
            if held.owner == realm.id and id ~= realm.capital then
                local foes = menace(polities, seeds, id)
                if foes > 0 then borders[#borders + 1] = { id = id, menace = foes } end
            end
        end
        table.sort(borders, function(a, b) return a.menace > b.menace or (a.menace == b.menace and a.id < b.id) end)
        return borders
    end
    for _, realm in ipairs(polities.list) do
        local capital = realm.capital
        if realm.kind == Factions.Security and capital and not realm.isPlayer then
            sites[capital] = family("columbarium")
            local borders = bordersOf(realm)
            for i = 1, math.min(c.borders, #borders) do sites[borders[i].id] = family("ravelin") end
        end
    end
    return sites
end

return GarrisonSites
