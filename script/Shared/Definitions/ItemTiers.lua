--- Item tier classification, color-blind-safe 5-tier palette, and structured
--- tooltip metadata builder for Meridian's WoW/EVE-style `[Item]` links.
---
--- Palette uses high luminance + hue separation (Okabe-Ito inspired) so T3
--- Advanced (bright sky cyan) and T4 Mk II / Capital (vivid magenta-rose)
--- remain unmistakably distinct for deuteranopia/protanopia, reinforced by
--- non-color shape glyphs (`◆`, `★`, `▲`) and tier pills (`T1`..`T5`).

local Items = require("Shared.Registries.Items")

---@class ItemTierStyle
---@field tier integer
---@field label string
---@field short string
---@field glyph string
---@field color Color
---@field bg Color
---@field border Color
---@field headerTint Color

---@class ItemTooltipStat
---@field label string
---@field value string
---@field tone "good"|"warn"|"normal"

---@class ItemTooltipData
---@field item table
---@field tier integer
---@field style ItemTierStyle
---@field name string
---@field group string
---@field badge string
---@field stats ItemTooltipStat[]
---@field ability string|nil
---@field description string|nil
---@field origin string
---@field massText string
---@field priceText string

---@class ItemTiers
local ItemTiers = {}

---@type table<integer, ItemTierStyle>
ItemTiers.STYLES = {
    [1] = {
        tier = 1,
        label = "T1 STANDARD",
        short = "T1",
        glyph = "",
        color = Color(0.86, 0.90, 0.94, 1.00),      -- Crisp cool white/silver
        bg = Color(0.58, 0.64, 0.72, 0.14),
        border = Color(0.58, 0.64, 0.72, 0.45),
        headerTint = Color(0.58, 0.64, 0.72, 0.16),
    },
    [2] = {
        tier = 2,
        label = "T2 REFINED",
        short = "T2",
        glyph = "·",
        color = Color(0.18, 0.91, 0.62, 1.00),      -- Bright mint-green
        bg = Color(0.18, 0.91, 0.62, 0.14),
        border = Color(0.18, 0.91, 0.62, 0.50),
        headerTint = Color(0.18, 0.91, 0.62, 0.16),
    },
    [3] = {
        tier = 3,
        label = "T3 ADVANCED ◆",
        short = "T3 ◆",
        glyph = "◆",
        color = Color(0.22, 0.84, 1.00, 1.00),      -- Bright sky cyan (high lum, distinct from T4)
        bg = Color(0.22, 0.84, 1.00, 0.14),
        border = Color(0.22, 0.84, 1.00, 0.55),
        headerTint = Color(0.22, 0.84, 1.00, 0.18),
    },
    [4] = {
        tier = 4,
        label = "T4 MK II ★",
        short = "T4 ★",
        glyph = "★",
        color = Color(1.00, 0.31, 0.64, 1.00),      -- Vivid magenta-rose (color-blind-safe vs cyan)
        bg = Color(1.00, 0.31, 0.64, 0.15),
        border = Color(1.00, 0.31, 0.64, 0.60),
        headerTint = Color(1.00, 0.31, 0.64, 0.20),
    },
    [5] = {
        tier = 5,
        label = "T5 BLACK MARKET ▲",
        short = "T5 ▲",
        glyph = "▲",
        color = Color(1.00, 0.72, 0.19, 1.00),      -- Warm bright amber-gold
        bg = Color(1.00, 0.72, 0.19, 0.15),
        border = Color(1.00, 0.72, 0.19, 0.65),
        headerTint = Color(1.00, 0.72, 0.19, 0.20),
    },
}

local Fittings = require("Shared.Registries.Fittings")

---@type table<string, table>|nil
local nameIndex = nil

local function ensureNameIndex()
    if nameIndex then return nameIndex end
    nameIndex = {}
    for _, def in pairs(Items.byName or {}) do
        if def and def.displayName then
            nameIndex[string.lower(def.displayName)] = def
        end
    end
    return nameIndex
end

--- Resolve an ItemDefinition, item id, fitting definition, or display name
--- string to an ItemDefinition (or nil if unknown).
---@param itemOrId any
---@return table|nil
function ItemTiers.resolveItem(itemOrId)
    if not itemOrId then return nil end
    local t = type(itemOrId)
    if t == "number" then
        return Items:getDefinition(itemOrId)
    elseif t == "string" then
        return Items:getByName(itemOrId) or ensureNameIndex()[string.lower(itemOrId)]
    elseif t == "table" then
        if itemOrId.id and itemOrId.displayName and itemOrId.group then
            return itemOrId
        end
        if itemOrId.itemId then
            return Items:getDefinition(itemOrId.itemId)
        end
        if type(itemOrId.item) == "table" then
            return ItemTiers.resolveItem(itemOrId.item)
        elseif type(itemOrId.item) == "string" then
            return Items:getByName(itemOrId.item) or ensureNameIndex()[string.lower(itemOrId.item)]
        end
    end
    return nil
end

--- Look up the FittingDefinition associated with an ItemDefinition, if any.
---@param item table|nil
---@return table|nil
function ItemTiers.fittingOf(item)
    if not item or not item.id then return nil end
    return Fittings:forItem(item.id)
end

--- Compute the tier (1..5) for an item or fitting.
---@param itemOrId any
---@return integer
function ItemTiers.tierOf(itemOrId)
    local item = ItemTiers.resolveItem(itemOrId)
    if not item then return 1 end

    local fit = ItemTiers.fittingOf(item)
    if fit then
        if fit.blackMarket then return 5 end
        if fit.prize or fit.class == "C" or fit.size == "XL" then return 4 end
        if fit.class == "L" or fit.size == "L" then return 3 end
        local fn = string.lower(tostring(fit.displayName or fit.name or ""))
        if fn:find("mk ii") or fn:find("mk 2") then return 4 end
        if fn:find("railgun") or fn:find("torpedo") or fn:find("deep%-space") or fn:find("triangulator") then
            return 3
        end
        return 2
    end

    local g = string.lower(tostring(item.group or ""))
    local n = string.lower(tostring(item.displayName or ""))
    if g:find("contraband") or n:find("contraband") or n:find("narcotic") or n:find("relic") then
        return 5
    end
    if n:find("mk ii") or n:find("capital") or n:find("outpost kit") or n:find("space station") then
        return 4
    end
    if g:find("construct") or g:find("equipment") then
        local p = item.startEquilibriumPrice or 0
        if p >= 25000 then return 4 end
        if p >= 4000 then return 3 end
        return 2
    end
    if g:find("data") or n:find("quantum") or n:find("iridium") or n:find("isotope") then
        return 3
    end
    if g:find("refined") or g:find("component") or g:find("alloy") or g:find("chemical") then
        return 2
    end
    local price = item.startEquilibriumPrice or 0
    if price >= 1800 then return 3 end
    if price >= 110 then return 2 end
    return 1
end

---@param itemOrId any
---@return ItemTierStyle
function ItemTiers.styleOf(itemOrId)
    return ItemTiers.STYLES[ItemTiers.tierOf(itemOrId)] or ItemTiers.STYLES[1]
end

---@param itemOrId any
---@return Color
function ItemTiers.colorOf(itemOrId)
    return ItemTiers.styleOf(itemOrId).color
end

local STAT_LABELS = {
    maxShield         = "Max Shield",
    shieldRegen       = "Shield Regen",
    armor             = "Armor",
    maxHealth         = "Hull Integrity",
    cargoMass         = "Cargo Capacity",
    thrust            = "Thrust",
    turn              = "Turn Rate",
    scanRange         = "Scan Range",
    miningRate        = "Mining Yield",
    marketReach       = "Market Reach",
    signatureRange    = "Signature Range",
    signatureAccuracy = "Track Accuracy",
    jumpRange         = "Jump Range",
    hiddenCargo       = "Hidden Hold",
}

local ABILITY_NAMES = {
    shieldBoost = "Shield Boost",
    afterburner = "Afterburner",
    repairPulse = "Hull Repair Pulse",
    surveyScan  = "Survey Scan",
    cloak       = "Phase Cloak",
}

local function formatCredits(n)
    if not n or n <= 0 then return "—" end
    local s = tostring(math.floor(n + 0.5))
    local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
    return out .. " cr"
end

--- Build complete Meridian Hybrid tooltip data for an item, id, or fitting.
---@param itemOrId any
---@return ItemTooltipData|nil
function ItemTiers.describe(itemOrId)
    local item = ItemTiers.resolveItem(itemOrId)
    if not item then return nil end

    local tier = ItemTiers.tierOf(item)
    local style = ItemTiers.STYLES[tier] or ItemTiers.STYLES[1]
    local fit = ItemTiers.fittingOf(item)

    ---@type ItemTooltipStat[]
    local stats = {}
    local badge = string.upper(tostring(item.group or "ITEM")):sub(1, 12)
    local abilityText = nil
    local desc = nil
    local origin = "Station Market"

    if fit then
        desc = fit.description
        if fit.slot == "weapon" then
            badge = string.format("%s · WEAPON", tostring(fit.size or "M"))
            if fit.weapon then
                stats[#stats + 1] = { label = "Weapon Class", value = tostring(fit.weapon), tone = "normal" }
            end
            if fit.tool and fit.tool.kind then
                badge = string.format("%s · TOOL", tostring(fit.size or "S"))
                stats[#stats + 1] = {
                    label = "Cycle",
                    value = string.format("%.1fs · %d units", fit.tool.cycle or 1, fit.tool.units or 1),
                    tone = "good",
                }
            end
        else
            badge = string.format("%s · MODULE", tostring(fit.class or "S"))
        end

        if fit.effects and fit.effects.add then
            for k, v in pairs(fit.effects.add) do
                if type(v) == "number" and v ~= 0 then
                    stats[#stats + 1] = {
                        label = STAT_LABELS[k] or tostring(k),
                        value = string.format("%+g", v),
                        tone = v > 0 and "good" or "warn",
                    }
                end
            end
        end
        if fit.effects and fit.effects.scale then
            for k, v in pairs(fit.effects.scale) do
                if type(v) == "number" and math.abs(v - 1) > 1e-4 then
                    local pct = math.floor((v - 1) * 100 + 0.5)
                    stats[#stats + 1] = {
                        label = STAT_LABELS[k] or tostring(k),
                        value = string.format("%+d%%", pct),
                        tone = pct > 0 and "good" or "warn",
                    }
                end
            end
        end
        table.sort(stats, function(a, b) return a.label < b.label end)

        if fit.ability then
            local a = fit.ability
            local aName = ABILITY_NAMES[a.key] or tostring(a.key or "Active")
            abilityText = string.format("Active: %s (%gs dur · %gs CD)",
                aName, a.duration or 0, a.cooldown or 0)
        end

        if fit.blackMarket then
            stats[#stats + 1] = { label = "Legality", value = "Illicit / Black Market", tone = "warn" }
            origin = "Pirate Fence Only"
        elseif fit.prize then
            origin = "Bounty Prize · Commendations"
        else
            origin = "Manufactured · Station Market"
        end
    else
        local g = tostring(item.group or "Goods")
        if item.energyDensity and item.energyDensity > 0 then
            stats[#stats + 1] = {
                label = "Energy Density",
                value = string.format("%.2f GJ/t", item.energyDensity),
                tone = "normal",
            }
        end
        if string.lower(g):find("contraband") then
            stats[#stats + 1] = { label = "Legality", value = "Contraband (Scanned)", tone = "warn" }
            origin = "Pirate Fence · Illicit"
        elseif string.lower(g):find("raw") then
            origin = "Mined / Harvested"
        elseif string.lower(g):find("refined") then
            origin = "Refinery Production"
        elseif string.lower(g):find("salvage") then
            origin = "Wrecks & Salvage Sites"
        end
    end

    local mass = item.mass or 0
    local massText = mass > 0 and string.format("%.1f t", mass) or "0 t"
    local priceText = formatCredits(item.startEquilibriumPrice)

    return {
        item = item,
        tier = tier,
        style = style,
        name = tostring(item.displayName or "Unknown Item"),
        group = tostring(item.group or "Item"),
        badge = badge,
        stats = stats,
        ability = abilityText,
        description = desc,
        origin = origin,
        massText = massText,
        priceText = priceText,
    }
end

return ItemTiers
