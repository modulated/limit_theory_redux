--- What each planet type looks like, as a recipe for the planet bake
--- (`gen/planetbake.glsl`, PlanetBake.lua) and the planet's material
--- (`material/planetbaked.glsl`). A recipe draws its values from the
--- planet's own RNG, so a seed always makes the same planet. A type with no
--- recipe yet keeps the older look (SolarSystemVisualizer's `LOOKS`) until
--- it moves over (TODO.md, "Planet generator overhaul").
local PlanetRecipes = {}

--- The bake's archetypes (`archetype` in gen/planetbake).
PlanetRecipes.Archetype = {
    Terrestrial = 0, -- land and sea
}

--- The `Params` of gen/planetbake a recipe sets (the seed's offset and the
--- pass are PlanetBake's). Colours are linear albedo.
---@class (exact) PlanetBakeParams
---@field archetype number
---@field seaLevel number raises the sea (0 about half land)
---@field landScale number continent size (1 Earth-like, more: smaller, more of them)
---@field mountains number range height (1 Earth-like)
---@field moisture number wetter (+) or drier (-)
---@field iceCap number sine of the latitude the polar ice starts at (1 none)
---@field cities number how much of the habitable land is lit at night (0 none)
---@field cloudCover number cloud cover (0 none, 1 Earth-like)
---@field relief number bump strength of the terrain in the normal
---@field colDeep Vec3f
---@field colShallow Vec3f
---@field colSand Vec3f
---@field colGrass Vec3f
---@field colForest Vec3f
---@field colRock Vec3f
---@field colTundra Vec3f
---@field colSnow Vec3f

--- The `MaterialParams` of material/planetbaked a recipe sets.
---@class (exact) PlanetBakedLook
---@field glowColor Vec3f the colour of what glows (cities, lava)
---@field glow number how bright it is
---@field nightOnly number 1: it shows only in the dark (lights), 0 always (lava)
---@field cloudTint Vec3f the clouds' albedo
---@field cloudOpacity number 0 no clouds
---@field cloudSpeed number drift of the clouds, radians a second
---@field atmoTint Vec3f the air's colour ((1, 1, 1) a blue sky)
---@field sunLight number the star's light on the surface
---@field roughness number of the land (the sea is smooth)
---@field airDensity number the air's thickness (1 Earth-like)
---@field haze number Mie haze (dust, smog) in the air (1 Earth-like)

---@class (exact) PlanetRecipe
---@field bake PlanetBakeParams
---@field look PlanetBakedLook
---@field clouds boolean whether it has a cloud map

--- The star's light on a surface: the albedos are real ones (dark), so the
--- light is brighter than the older look's.
PlanetRecipes.sunLight = 5.0

---@param rng RNG
---@param c Vec3f
---@param amount number how far each channel may move (a fraction)
---@return Vec3f
local function vary(rng, c, amount)
    return Vec3f(c.x * (1 + rng:getUniformRange(-amount, amount)),
                 c.y * (1 + rng:getUniformRange(-amount, amount)),
                 c.z * (1 + rng:getUniformRange(-amount, amount)))
end

---@type table<string, fun(rng: RNG): PlanetRecipe>
local byType = {}

--- Temperate land and sea: continents, mountain ranges, forest and desert
--- by moisture and latitude, polar ice, sometimes the lights of cities.
---@param rng RNG
---@return PlanetRecipe
byType[Enums.Gen.PlanetTypes.Rocky] = function(rng)
    local lit = rng:getUniform() < 0.5
    return {
        bake = {
            archetype  = PlanetRecipes.Archetype.Terrestrial,
            seaLevel   = rng:getUniformRange(-0.08, 0.10),
            landScale  = rng:getUniformRange(0.8, 1.6),
            mountains  = rng:getUniformRange(0.6, 1.3),
            moisture   = rng:getUniformRange(-0.2, 0.2),
            iceCap     = rng:getUniformRange(0.80, 0.92),
            cities     = lit and rng:getUniformRange(0.5, 1.0) or 0,
            cloudCover = rng:getUniformRange(0.45, 0.8),
            relief     = 0.035,
            colDeep    = vary(rng, Vec3f(0.006, 0.018, 0.040), 0.15),
            colShallow = vary(rng, Vec3f(0.018, 0.055, 0.075), 0.15),
            colSand    = vary(rng, Vec3f(0.27, 0.21, 0.13), 0.12),
            colGrass   = vary(rng, Vec3f(0.075, 0.085, 0.040), 0.15),
            colForest  = vary(rng, Vec3f(0.028, 0.050, 0.020), 0.15),
            colRock    = vary(rng, Vec3f(0.13, 0.115, 0.10), 0.10),
            colTundra  = vary(rng, Vec3f(0.16, 0.15, 0.12), 0.10),
            colSnow    = Vec3f(0.75, 0.78, 0.80),
        },
        look = {
            glowColor    = Vec3f(1.0, 0.66, 0.32),
            glow         = 0.6,
            nightOnly    = 1,
            cloudTint    = Vec3f(0.85, 0.86, 0.88),
            cloudOpacity = 1,
            cloudSpeed   = rng:getUniformRange(1.2e-4, 2.4e-4),
            atmoTint     = Vec3f(1, 1, 1),
            sunLight     = PlanetRecipes.sunLight,
            roughness    = 0.85,
            airDensity   = rng:getUniformRange(0.8, 1.2),
            haze         = rng:getUniformRange(0.6, 1.2),
        },
        clouds = true,
    }
end

--- The recipe of a planet type, drawn from `rng`, or nil if the type has
--- none yet.
---@param planetType string|nil an Enums.Gen.PlanetTypes value
---@param rng RNG
---@return PlanetRecipe|nil
function PlanetRecipes.make(planetType, rng)
    local fn = planetType and byType[planetType]
    return fn and fn(rng) or nil
end

--- Whether a planet type has a recipe.
---@param planetType string|nil
---@return boolean
function PlanetRecipes.has(planetType)
    return planetType ~= nil and byType[planetType] ~= nil
end

--- The types with a recipe.
---@return string[]
function PlanetRecipes.types()
    local list = {}
    for t in pairs(byType) do list[#list + 1] = t end
    table.sort(list)
    return list
end

return PlanetRecipes
