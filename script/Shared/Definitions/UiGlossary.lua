--- Canonical player-facing terminology for weapon classes, fitting slots, and
--- ship stats shared across Market tooltips, ShowInfo cards, Hangar, and
--- Fitting refit views.
---
--- Kept intentionally dependency-free and keyed on raw string constants so
--- `FittingDefinition.lua`, `ItemTiers.lua`, `FitPreview.lua`, and
--- `Fitting.lua` can require it without circular `require` cycles.

---@class (exact) UiGlossary
---@field WEAPON_CLASSES table<string, string>
---@field SLOT_BADGES table<string, string>
---@field STATS table<string, string>
---@field weaponClass fun(classKey: string|nil): string
---@field slotBadge fun(slot: string|nil): string
---@field stat fun(statKey: string|nil): string
local UiGlossary = {}

--- Clean display names for every tactical weapon class in `res/data/weapons.toml`.
---@type table<string, string>
UiGlossary.WEAPON_CLASSES = {
    laser        = "Laser",
    pulse_rifle  = "Pulse Rifle",
    railgun      = "Railgun",
    laser_bolt   = "Laser Bolt",
    rocket       = "Rocket",
    torpedo      = "Torpedo",
    flak         = "Flak Cannon",
    capital_beam = "Capital Beam",
}

--- Canonical display badges for every `FittingDefinition.Slot` key.
---@type table<string, string>
UiGlossary.SLOT_BADGES = {
    weapon    = "Weapon",
    module    = "Module",
    auxiliary = "Auxiliary (A)",
    keystone  = "Keystone (K)",
    hull      = "Hull",
}

--- Canonical ship and module stat labels keyed by `FittingDefinition.Stat`
--- (plus hull harvest rates and derived preview figures).
---@type table<string, string>
UiGlossary.STATS = {
    maxShield         = "Max Shield",
    shieldRegen       = "Shield Regen",
    shieldResist      = "Shield Resist",
    maxHealth         = "Hull Integrity",
    armor             = "Armor",
    weaponDamage      = "Weapon Damage",
    weaponTracking    = "Turret Tracking",
    weaponRange       = "Weapon Range",
    thrust            = "Thrust",
    turn              = "Turn Rate",
    warpSpool         = "Warp Spool",
    cradle            = "Jump Spool, Navigator Aboard",
    cargoMass         = "Cargo Hold",
    hiddenCargo       = "Hidden Hold",
    miningRate        = "Harvest Speed",
    rockRate          = "Rock Mining Speed",
    gasRate           = "Gas Siphon Speed",
    starRate          = "Starlight Speed",
    salvageRate       = "Salvage Speed",
    moonRate          = "Lunar Lance Speed",
    planetRate        = "Planetary Lance Speed",
    scanRange         = "Scan Range",
    lockRange         = "Target Lock Range",
    signature         = "Noticed From",
    signatureRange    = "Signature Range",
    signatureAccuracy = "Track Accuracy",
    placeRange        = "Hidden Place Range",
    marketReach       = "Market Reach",
    jumpRange         = "Jump Range",
    fleetAura         = "Fleet Aura",
    hullThrust        = "Thrust as Hull Fails",
    wellThrust        = "Thrust Near Planets",
    exposedArmor      = "Armor, Shield Down",
    learnedResist     = "Learned Resistance",
    breakerWard       = "Worldbreaker Ward",
    thorns            = "Damage Returned",
    salvageHull       = "Hull per Salvage",
    killShield        = "Shield per Kill",
    warhorn           = "Allied Tracking on Kill",
    gaze              = "Beam Slow, at Most",
    blindAft          = "Blind Behind",
    starward          = "Star Heat Shed",
    covenant          = "Cargo Saved on Loss",
}

---@param raw string|nil
---@param defaultLabel string
---@return string
local function fallbackLabel(raw, defaultLabel)
    if type(raw) ~= "string" or raw == "" then return defaultLabel end
    local spaced = raw:gsub("_", " "):gsub("(%l)(%u)", "%1 %2")
    local formatted = spaced:gsub("(%a)([%w']*)", function(first, rest)
        return first:upper() .. rest
    end)
    return formatted
end

--- Resolve a `res/data/weapons.toml` class key to its player-facing name.
---@param classKey string|nil
---@return string
function UiGlossary.weaponClass(classKey)
    if classKey ~= nil and UiGlossary.WEAPON_CLASSES[classKey] then
        return UiGlossary.WEAPON_CLASSES[classKey]
    end
    return fallbackLabel(classKey, "Weapon")
end

--- Resolve a `FittingDefinition.Slot` key to its player-facing badge label.
---@param slot string|nil
---@return string
function UiGlossary.slotBadge(slot)
    if slot ~= nil and UiGlossary.SLOT_BADGES[slot] then
        return UiGlossary.SLOT_BADGES[slot]
    end
    return fallbackLabel(slot, "Module")
end

--- Resolve a `FittingDefinition.Stat` key to its canonical display label.
---@param statKey string|nil
---@return string
function UiGlossary.stat(statKey)
    if statKey ~= nil and UiGlossary.STATS[statKey] then
        return UiGlossary.STATS[statKey]
    end
    return fallbackLabel(statKey, "Stat")
end

return UiGlossary
