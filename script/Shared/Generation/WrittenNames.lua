--- The names somebody wrote: for systems, realms, clans, guilds and ships.
--- About one name in three is one of these; the rest are made up in the same
--- style by whoever asked (SystemNames, FactionNames, ShipNames). A new one
--- only has to be added to its list.
---@class (exact) WrittenNames
---@field SHARE number how many of the names are written ones
---@field systems string[]
---@field realms WrittenPower[]
---@field clans WrittenPower[]
---@field guilds WrittenPower[]
---@field warships string[]
---@field haulers string[]
---@field pirateShips string[]
---@field name fun(rng: RNG, list: string[], used: table<string, boolean>): string|nil
---@field power fun(rng: RNG, list: WrittenPower[], used: table<string, boolean>): WrittenPower|nil
local WrittenNames = { SHARE = 1 / 3 }

---@class (exact) WrittenPower
---@field name string "The Dunhallow Regency"
---@field short string what its ships go by: "Dunhallow Warden"

WrittenNames.systems = {
    -- Old gate worlds
    "Vaelmoor", "Orrisane", "Thessarn", "Caldrith", "Ysmeren", "Karrowen", "Ilvaine", "Morghast", "Seraveth",
    "Dunhallow", "Aldermere", "Vorrane",
    -- Settled by hard people
    "Coldharbour", "Last Lantern", "Widow's Claim", "Long Winter", "Hollow Mercy", "Bitterwell", "Gallows Reach",
    "Ashfall", "Three Graves", "Emptyhand", "Saltmourn", "No Shepherd",
    -- Settled by pilgrims
    "Candlefast", "Ninth Mercy", "Saint Orrin's Rest", "Vesperfall", "The Kneeling Stars", "Lampless",
    "Quiet Harbour", "Veilwatch",
}

WrittenNames.realms = {
    { name = "The Dunhallow Regency", short = "Dunhallow" },
    { name = "Palatinate of Caldrith", short = "Caldrith" },
    { name = "The Ashen Mandate", short = "Mandate" },
    { name = "Crown of Morghast", short = "Morghast" },
    { name = "The Seven Oaths", short = "Seven Oaths" },
    { name = "The Orrisane Remainder", short = "Orrisane" },
    { name = "Marches of Vorrane", short = "Vorrane" },
    { name = "The Sable Throne", short = "Sable Throne" },
    { name = "Protectorate of Ysmeren", short = "Ysmeren" },
    { name = "The Broken Tetrarchy", short = "Tetrarchy" },
}

WrittenNames.clans = {
    { name = "The Unwept", short = "Unwept" },
    { name = "Gallowborn", short = "Gallowborn" },
    { name = "The Black Tide", short = "Black Tide" },
    { name = "Hounds of Saltmourn", short = "Saltmourn Hounds" },
    { name = "The Severed Hand", short = "Severed Hand" },
    { name = "Carrion Kings", short = "Carrion Kings" },
    { name = "Daughters of the Drowned", short = "Drowned Daughters" },
    { name = "The Nameless Oar", short = "Nameless Oar" },
    { name = "Crowmarked", short = "Crowmarked" },
    { name = "The Last Mutiny", short = "Last Mutiny" },
}

WrittenNames.guilds = {
    { name = "The Caldrith Assurance", short = "Assurance" },
    { name = "House of Nine Keys", short = "Nine Keys" },
    { name = "The Ferrymen's Bourse", short = "Ferrymen's" },
    { name = "Aldermere Tontine", short = "Tontine" },
    { name = "The Iron Scale", short = "Iron Scale" },
    { name = "Thessarn Counting House", short = "Counting House" },
    { name = "The Lantern Company", short = "Lantern Company" },
    { name = "Saltmourn Escrow", short = "Escrow" },
}

WrittenNames.warships = {
    "Oath Unbroken", "Grief of Kings", "Iron Benediction", "Thy Will Undone", "Cold Coronation", "Wolf in Winter",
    "The Final Argument", "Mercy Withheld", "Ashes of Dunmarrow", "Heir to Nothing",
}

WrittenNames.haulers = {
    "Patient Margaret", "Second Mortgage", "Honest Burden", "Far From Home", "Dust and Daughters", "Slow Fortune",
    "Before the Frost", "Bread and Iron", "One More Season", "Nobody's Widow",
}

WrittenNames.pirateShips = {
    "Laughing Corpse", "Red Inheritance", "Knife in the Dark", "Unpaid Debt", "Gallows Humour", "Crow's Portion",
    "Sweet Ruin", "Your Last Friend", "The Hungry Mile", "Drowned Man's Luck",
}

--- Which of a list to take, about one time in three: the first free one from
--- a random place on. Nil when the name is to be made up instead.
---@param rng RNG
---@param count integer
---@param free fun(index: integer): boolean
---@return integer|nil
local function draw(rng, count, free)
    -- (both drawn every time, so what follows doesn't hang on the answer)
    local written, from = rng:getUniform() < WrittenNames.SHARE, rng:getInt(1, count)
    if not written then return nil end
    for step = 0, count - 1 do
        local index = (from + step - 1) % count + 1
        if free(index) then return index end
    end
    return nil
end

--- One of the written names, not in `used`, which it is then added to; nil
--- when it is to be made up.
---@param rng RNG
---@param list string[]
---@param used table<string, boolean>
---@return string|nil
function WrittenNames.name(rng, list, used)
    local index = draw(rng, #list, function(i) return not used[list[i]] end)
    local name = index and list[index]
    if name then used[name] = true end
    return name or nil
end

--- The same for a realm, clan or guild. What its ships go by isn't in `used`
--- either: a realm is never taken for the system of its name.
---@param rng RNG
---@param list WrittenPower[]
---@param used table<string, boolean>
---@return WrittenPower|nil
function WrittenNames.power(rng, list, used)
    local index = draw(rng, #list, function(i) return not used[list[i].name] and not used[list[i].short] end)
    local power = index and list[index]
    if not power then return nil end
    used[power.name], used[power.short] = true, true
    return power
end

return WrittenNames
