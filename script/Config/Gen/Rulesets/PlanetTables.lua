--- What kind of planet forms where, shared by the rulesets: `Custom` rules
--- (RuleEvaluator calls `fn(rng, rule, context)`) over complete tables, so a
--- type left out of a zone has no chance there. (A Weighted rule's override
--- weights fall back to the base weight for a type they leave out.)
---
--- The zones are in AU from the star; the generator puts `orbitRadius`,
--- `planetIndex` (1 = innermost) and `planetType` in the context.
local PlanetTables = {}

local T = Enums.Gen.PlanetTypes
local Ring = Enums.Gen.AsteroidRingTypes

--- Planet type by orbit: scorched close in, temperate, then the giants past
--- the frost line, and ice far out.
PlanetTables.typeZones = {
    { max = 0.45, weights = { [T.Lava] = 0.35, [T.Barren] = 0.3, [T.Desert] = 0.2, [T.Toxic] = 0.1, [T.Rocky] = 0.05 } },
    { max = 1.0,  weights = { [T.Toxic] = 0.25, [T.Desert] = 0.2, [T.Rocky] = 0.2, [T.Barren] = 0.2, [T.Lava] = 0.1, [T.Ocean] = 0.05 } },
    { max = 2.2,  weights = { [T.Rocky] = 0.35, [T.Ocean] = 0.2, [T.Desert] = 0.2, [T.Barren] = 0.15, [T.GasGiant] = 0.1 } },
    { max = 6.0,  weights = { [T.GasGiant] = 0.45, [T.Barren] = 0.15, [T.Icy] = 0.15, [T.IceGiant] = 0.15, [T.Rocky] = 0.1 } },
    { max = 1e9,  weights = { [T.IceGiant] = 0.35, [T.Icy] = 0.35, [T.GasGiant] = 0.15, [T.Barren] = 0.15 } },
}

--- The chance a planet of a type keeps an atmosphere.
PlanetTables.atmosphereChance = {
    [T.Rocky] = 0.85, [T.Ocean] = 1.0, [T.Toxic] = 1.0, [T.GasGiant] = 1.0, [T.IceGiant] = 1.0,
    [T.Desert] = 0.5, [T.Icy] = 0.35, [T.Lava] = 0.4, [T.Barren] = 0.0,
}

--- The ring a planet of a type has: mostly none; the giants most often.
PlanetTables.rings = {
    [T.GasGiant] = { [Ring.None] = 0.45, [Ring.Icy] = 0.35, [Ring.Rocky] = 0.2 },
    [T.IceGiant] = { [Ring.None] = 0.55, [Ring.Icy] = 0.45 },
    [T.Icy]      = { [Ring.None] = 0.8,  [Ring.Icy] = 0.2 },
    [T.Rocky]    = { [Ring.None] = 0.8,  [Ring.Rocky] = 0.2 },
    [T.Ocean]    = { [Ring.None] = 0.85, [Ring.Rocky] = 0.1, [Ring.Icy] = 0.05 },
    [T.Desert]   = { [Ring.None] = 0.85, [Ring.Rocky] = 0.15 },
    [T.Barren]   = { [Ring.None] = 0.85, [Ring.Rocky] = 0.15 },
    [T.Toxic]    = { [Ring.None] = 0.95, [Ring.Rocky] = 0.05 },
    [T.Lava]     = { [Ring.None] = 0.95, [Ring.Rocky] = 0.05 },
}

--- Pick a key of `weights` by weight, in a fixed order (repeatable per seed).
---@param rng RNG
---@param weights table<string, number>
---@return string|nil
function PlanetTables.pick(rng, weights)
    local keys, total = {}, 0
    for key, w in pairs(weights) do
        if w > 0 then
            keys[#keys + 1] = key
            total = total + w
        end
    end
    if total <= 0 then return nil end
    table.sort(keys)
    local roll = rng:getUniformRange(0, total)
    for _, key in ipairs(keys) do
        roll = roll - weights[key]
        if roll <= 0 then return key end
    end
    return keys[#keys]
end

--- A Custom rule for `planets.aspects.type`. `overrides[index]`, if given,
--- fixes the type of the planet at that index (1 = innermost).
---@param overrides table<integer, string>|nil
---@return Rule
function PlanetTables.typeRule(overrides)
    return {
        type = Enums.Gen.Rule.Custom,
        default = T.Rocky,
        fn = function(rng, _rule, context)
            local index = context:get("planetIndex")
            if overrides and index and overrides[index] then return overrides[index] end
            local orbit = context:get("orbitRadius") or 1.0
            for _, zone in ipairs(PlanetTables.typeZones) do
                if orbit <= zone.max then return PlanetTables.pick(rng, zone.weights) or T.Rocky end
            end
            return T.Rocky
        end,
    }
end

--- A Custom rule for `planets.aspects.atmosphere`.
---@return Rule
function PlanetTables.atmosphereRule()
    return {
        type = Enums.Gen.Rule.Custom,
        default = false,
        fn = function(rng, _rule, context)
            local chance = PlanetTables.atmosphereChance[context:get("planetType")] or 0.5
            return rng:getUniform() < chance
        end,
    }
end

--- A Custom rule for `asteroidRings.aspects.type`: the ring a planet has
--- (None for most). `overrides[index]` fixes it for the planet at that index.
---@param overrides table<integer, string>|nil
---@return Rule
function PlanetTables.ringRule(overrides)
    return {
        type = Enums.Gen.Rule.Custom,
        default = Ring.None,
        fn = function(rng, _rule, context)
            local index = context:get("planetIndex")
            if overrides and index and overrides[index] then return overrides[index] end
            local weights = PlanetTables.rings[context:get("planetType")]
            return weights and PlanetTables.pick(rng, weights) or Ring.None
        end,
    }
end

return PlanetTables
