--- Shared, UI-independent player-facing copy helpers: canonical Station tab
--- labels, NPC role and faction labels, fleet order labels, anomaly display
--- labels, sentence formatting, and singular/plural noun formatting.
---
--- Keep this module free of HmGui or UI view dependencies so simulation,
--- config, and headless scripts can require it safely.
local Copy = {}

--- Canonical top-level Station tab labels keyed by tab id (matching
--- `UI.HmGui.Views.Gameplay.Station`).
---@type table<string, string>
Copy.STATION_TABS = {
    market        = "Market",
    fence         = "Fence",
    conclave      = "The Conclave",
    nearby        = "Sector",
    hangar        = "Hangar",
    refit         = "Fitting",
    crew          = "Crew",
    contracts     = "Contracts",
    front         = "Station",
    bounties      = "Bounties",
    cartographics = "Cartographics",
    storage       = "Storage",
    factory       = "Industry",
    logistics     = "Logistics",
    equity        = "Equity",
    factions      = "Factions",
    relief        = "Relief",
    research      = "Research",
    academy       = "Academy",
}

--- Return the visible Station tab label for `tabId`, accounting for pirate
--- hideouts where the `"contracts"` tab is labeled `"Jobs"`.
---@param tabId string
---@param isHideout? boolean
---@return string
function Copy.stationTabLabel(tabId, isHideout)
    if tabId == "contracts" and isHideout then
        return "Jobs"
    end
    return Copy.STATION_TABS[tabId] or tabId
end

--- Format a count with its singular or plural noun ("1 stack", "0 stacks", "3 rounds").
---@param n number
---@param singular string
---@param plural? string
---@return string
function Copy.plural(n, singular, plural)
    local count = tonumber(n) or 0
    return string.format("%d %s", count, count == 1 and singular or (plural or (singular .. "s")))
end

--- Format a duration in seconds as a rounded-up minute count with
--- singular/plural agreement ("0 minutes", "1 minute", "3 minutes").
---@param seconds number
---@return string
function Copy.minutes(seconds)
    local secs = math.max(0, tonumber(seconds) or 0)
    return Copy.plural(math.ceil(secs / 60), "minute")
end

--- Format a duration in seconds as a rounded whole-second count with
--- singular/plural agreement ("0 seconds", "1 second", "45 seconds").
---@param seconds number
---@return string
function Copy.durationSeconds(seconds)
    local secs = math.max(0, tonumber(seconds) or 0)
    return Copy.plural(math.floor(secs + 0.5), "second")
end

--- Human-readable label for an NPC role key (from res/data/npcs.toml, with a
--- camelCase fallback if a role key is missing from config).
---@param role string
---@return string
function Copy.roleLabel(role)
    if not role or role == "" then
        return "Unknown"
    end
    local key = tostring(role)
    ---@type table<string, { label?: string }>|nil
    local roles = Config and Config.game and Config.game.npc and Config.game.npc.roles or nil
    local entry = roles and (roles[key] or roles[key:sub(1, 1):lower() .. key:sub(2)]) or nil
    if entry and entry.label and entry.label ~= "" then
        return entry.label
    end
    local spaced = key:gsub("(%l)(%u)", "%1 %2"):gsub("(%u)(%u%l)", "%1 %2")
    return spaced:sub(1, 1):upper() .. spaced:sub(2)
end

--- Human-readable faction name for `factionId`, falling back to `"Unknown"` when
--- the faction cannot be resolved rather than exposing a raw internal faction id.
---@param factionId string|nil
---@return string
function Copy.factionLabel(factionId)
    if not factionId or factionId == "" then
        return "Unknown"
    end
    local Factions = require("Modules.NPC.Factions")
    local resolved = Factions and Factions.name and Factions.name(factionId) or nil
    if not resolved or resolved == "" or resolved == factionId then
        return "Unknown"
    end
    return resolved
end

--- Canonical fleet order labels keyed by internal order key.
---@type table<string, string>
Copy.FLEET_ORDERS = {
    garrison = "Garrison",
    patrol   = "Patrol",
    raid     = "Raid",
    invade   = "Invade",
    idle     = "Idle",
}

--- Return the canonical Title Case label for a fleet order key
--- (`"garrison"`, `"patrol"`, `"raid"`, `"invade"`, `"idle"`).
---@param orderKey string|nil
---@return string
function Copy.fleetOrderLabel(orderKey)
    if not orderKey or orderKey == "" then
        return Copy.FLEET_ORDERS.idle
    end
    local raw = tostring(orderKey)
    local canonical = Copy.FLEET_ORDERS[raw:lower()]
    if canonical then
        return canonical
    end
    local spaced = raw:gsub("(%l)(%u)", "%1 %2"):gsub("_+", " ")
    return spaced:sub(1, 1):upper() .. spaced:sub(2)
end

--- Format a short alert or reason string as a capitalized sentence ending with
--- terminal punctuation (`.`, `!`, or `?`).
---@param text string|nil
---@return string
function Copy.sentence(text)
    if not text then
        return ""
    end
    ---@type string|nil
    local trimmed = tostring(text):match("^%s*(.-)%s*$")
    if not trimmed or trimmed == "" then
        return ""
    end
    ---@type string
    local out = trimmed:sub(1, 1):upper() .. trimmed:sub(2)
    if not out:match("[%.%!%?]$") then
        out = out .. "."
    end
    return out
end

--- Return the English indefinite article (`"a"` or `"an"`) for `phrase`.
---@param phrase string|nil
---@return string
function Copy.indefiniteArticle(phrase)
    ---@type string|nil
    local word = tostring(phrase or ""):match("^%s*([%a]+)")
    if type(word) ~= "string" then return "a" end
    ---@type string
    local lower = word:lower()
    if lower:match("^honour") or lower:match("^honor")
        or lower:match("^hour") or lower:match("^heir") or lower:match("^honest") then
        return "an"
    end
    if lower:match("^uni") or lower:match("^eu") or lower == "one" then
        return "a"
    end
    if lower:match("^[aeiou]") then
        return "an"
    end
    return "a"
end

--- Prefix `phrase` with its English indefinite article (`"a "` or `"an "`),
--- e.g. `"Asteroid Hideout"` -> `"an Asteroid Hideout"`, `"ship"` -> `"a ship"`.
---@param phrase string|nil
---@return string
function Copy.withIndefiniteArticle(phrase)
    local text = tostring(phrase or ""):match("^%s*(.-)%s*$")
    if type(text) ~= "string" or text == "" then return "" end
    return Copy.indefiniteArticle(text) .. " " .. text
end

--- Format an English possessive for `name`, appending `"'"` when it ends in
--- `s` or `S`, preserving names that already end in `'` or `'s`/`'S`, and
--- appending `"'s"` otherwise.
---@param name string|nil
---@return string
function Copy.possessive(name)
    if not name or name == "" then
        return ""
    end
    local text = tostring(name)
    if text:match("'[sS]?$") then
        return text
    end
    if text:match("[sS]$") then
        return text .. "'"
    end
    return text .. "'s"
end

--- Lowercase a leading `"The "` to `"the "` for mid-sentence interpolation,
--- leaving other names (such as `"Thessarn Counting House"`) unchanged.
---@param name string|nil
---@return string
function Copy.inlineName(name)
    if not name or name == "" then
        return ""
    end
    local text = tostring(name)
    local rest = text:match("^The(%s+.+)$")
    if type(rest) == "string" then
        return "the" .. rest
    end
    return text
end

--- Substitute `{token}` placeholders in `template` using `tokens`, normalizing
--- standalone English articles (`"a"`, `"A"`, `"an"`, `"An"`, `"the"`, `"The"`)
--- immediately preceding a placeholder, lowercasing leading `"The "` mid-sentence,
--- and collapsing trailing `"'s"` possessives when the substituted value ends in
--- `s`, `S`, `'`, or `'s` while leaving static prose untouched.
---@param template string|nil
---@param tokens table<string, string|number|boolean>|nil
---@param fallback? string
---@return string
function Copy.formatTokens(template, tokens, fallback)
    local text = tostring(template or "")
    local map = tokens or {}
    local defaultVal = fallback or ""
    local parts = {} ---@type string[]
    local pos = 1
    while true do
        local s, e, key = text:find("{([%w_]+)}", pos)
        if not s or not e or type(key) ~= "string" then
            parts[#parts + 1] = text:sub(pos)
            break
        end
        local prefix = text:sub(pos, s - 1)
        local raw = map[key]
        local val = (raw ~= nil and raw ~= "") and tostring(raw) or defaultVal
        local nextPos = e + 1
        if val ~= "" then
            local handledArticle = false
            ---@type string|nil, string|nil, string|nil
            local before, article, space = prefix:match("^(.-)([%a]+)(%s+)$")
            if type(before) == "string" and type(article) == "string" and type(space) == "string"
                and not (before == "" and pos > 1)
                and not before:match("[%w_']$") then
                if article == "the" or article == "The" then
                    local stripped = val:match("^[Tt]he%s+(.+)$")
                    if type(stripped) == "string" then
                        val = stripped
                    end
                    prefix = before .. article .. space
                    handledArticle = true
                elseif article == "a" or article == "A" or article == "an" or article == "An" then
                    local stripped = val:match("^[Tt]he%s+(.+)$")
                    if type(stripped) == "string" then
                        val = stripped
                    end
                    local chosen = Copy.indefiniteArticle(val)
                    if article:sub(1, 1):match("%u") then
                        chosen = chosen:sub(1, 1):upper() .. chosen:sub(2)
                    end
                    prefix = before .. chosen .. space
                    handledArticle = true
                end
            end
            if not handledArticle then
                local prior = table.concat(parts) .. prefix
                local atSentenceStart = prior:match("^%s*[\"'%(%[]*$") ~= nil
                    or prior:match("[%.%!%?%:]%s*[\"'%(%[]*$") ~= nil
                if not atSentenceStart then
                    val = Copy.inlineName(val)
                end
            end
            if text:sub(e + 1, e + 2) == "'s" and not text:sub(e + 3, e + 3):match("[%w_]") then
                if val:match("'[sS]?$") then
                    nextPos = e + 3
                elseif val:match("[sS]$") then
                    val = val .. "'"
                    nextPos = e + 3
                end
            end
        end
        parts[#parts + 1] = prefix
        parts[#parts + 1] = val
        pos = nextPos
    end
    return table.concat(parts)
end

--- Canonical display name for an Unstable Anomaly.
---@type string
Copy.ANOMALY_NAME = "Unstable Anomaly"

--- Canonical overview kind label for an Unstable Anomaly.
---@type string
Copy.ANOMALY_KIND = "Anomaly"

--- Canonical unidentified signal label for an Unstable Anomaly.
---@type string
Copy.ANOMALY_SIGNAL_NAME = "Unstable Anomaly Signal"

--- Return the canonical destination label for an Unstable Anomaly
--- (`"Unstable Anomaly to <destName>"`), falling back to `Copy.ANOMALY_NAME`
--- when `destName` is missing or empty.
---@param destName string|nil
---@return string
function Copy.anomalyDestinationLabel(destName)
    if not destName or destName == "" then
        return Copy.ANOMALY_NAME
    end
    return Copy.ANOMALY_NAME .. " to " .. tostring(destName)
end

--- Return the canonical unidentified signal label for an Unstable Anomaly,
--- optionally suffixed with signal strength (`(Swelling)` or `(Faint)`).
---@param loudness? number
---@return string
function Copy.anomalySignalLabel(loudness)
    if loudness == nil then
        return Copy.ANOMALY_SIGNAL_NAME
    end
    return loudness >= 0.5
        and (Copy.ANOMALY_SIGNAL_NAME .. " (Swelling)")
        or (Copy.ANOMALY_SIGNAL_NAME .. " (Faint)")
end

--- Return the canonical sensor signature content line for an Unstable Anomaly.
---@return string
function Copy.anomalySignatureContent()
    return "anomaly: " .. Copy.ANOMALY_NAME
end

return Copy
