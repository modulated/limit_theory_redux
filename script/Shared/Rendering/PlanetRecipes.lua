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
    Arid = 1,        -- dust plains, basalt, canyons
    Cratered = 2,    -- airless rock and metal
    Lava = 3,        -- a dark crust split by molten channels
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
---@field frozen number 1: the sea is ice (no glint, cracked)
---@field craters number crater density (0 none .. 1 saturated)
---@field melt number how much of a lava world's crust is molten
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
---@field eyeball number 1: tidally locked, its climate set by where its star stands
---@field eyeHot Vec3f an eyeball world's scorched face (albedo)

---@class (exact) PlanetRecipe
---@field bake PlanetBakeParams
---@field look PlanetBakedLook
---@field clouds boolean whether it has a cloud map

--- The star's light on a surface: the albedos are real ones (dark), so the
--- light is brighter than the older look's. A broad area with an
--- albedo much over 0.3 washes out to white on screen: keep a palette's
--- main colours under that.
PlanetRecipes.sunLight = 3.2

---@param rng RNG
---@param c Vec3f
---@param amount number how far each channel may move (a fraction)
---@return Vec3f
local function vary(rng, c, amount)
    return Vec3f(c.x * (1 + rng:getUniformRange(-amount, amount)),
                 c.y * (1 + rng:getUniformRange(-amount, amount)),
                 c.z * (1 + rng:getUniformRange(-amount, amount)))
end

---@param rng RNG
---@param lo number
---@param hi number
---@return number
local function range(rng, lo, hi)
    return rng:getUniformRange(lo, hi)
end

--- Every field of a recipe, at temperate land-and-sea values: a type's
--- recipe starts here and sets what makes it that type.
---@return PlanetRecipe
local function base()
    return {
        bake = {
            archetype  = PlanetRecipes.Archetype.Terrestrial,
            seaLevel   = 0, landScale = 1, mountains = 1, moisture = 0,
            iceCap     = 1, cities = 0, cloudCover = 0, relief = 0.035,
            frozen     = 0, craters = 0, melt = 0,
            colDeep    = Vec3f(0.006, 0.018, 0.040),
            colShallow = Vec3f(0.018, 0.055, 0.075),
            colSand    = Vec3f(0.27, 0.21, 0.13),
            colGrass   = Vec3f(0.075, 0.085, 0.040),
            colForest  = Vec3f(0.028, 0.050, 0.020),
            colRock    = Vec3f(0.13, 0.115, 0.10),
            colTundra  = Vec3f(0.16, 0.15, 0.12),
            colSnow    = Vec3f(0.75, 0.78, 0.80),
        },
        look = {
            glowColor    = Vec3f(1.0, 0.66, 0.32),
            glow         = 0.6,
            nightOnly    = 1,
            cloudTint    = Vec3f(0.85, 0.86, 0.88),
            cloudOpacity = 1,
            cloudSpeed   = 1.8e-4,
            atmoTint     = Vec3f(1, 1, 1),
            sunLight     = PlanetRecipes.sunLight,
            roughness    = 0.85,
            airDensity   = 1,
            haze         = 1,
            eyeball      = 0,
            eyeHot       = Vec3f(0.30, 0.17, 0.08),
        },
        clouds = false,
    }
end

--- Clouds drifting over it: `cover` 0 none .. 1 Earth-like (more: a deck)
---@param r PlanetRecipe
---@param rng RNG
---@param cover number
local function withClouds(r, rng, cover)
    r.clouds = true
    r.bake.cloudCover = cover
    r.look.cloudSpeed = range(rng, 1.2e-4, 2.4e-4)
end

---@type table<string, fun(rng: RNG): PlanetRecipe>
local byType = {}
local PT = Enums.Gen.PlanetTypes

--- Temperate land and sea: continents, mountain ranges, forest and desert
--- by moisture and latitude, polar ice, sometimes the lights of cities.
---@param rng RNG
---@return PlanetRecipe
byType[PT.Rocky] = function(rng)
    local r = base()
    local b, l = r.bake, r.look
    b.seaLevel  = range(rng, -0.08, 0.10)
    b.landScale = range(rng, 0.8, 1.6)
    b.mountains = range(rng, 0.6, 1.3)
    b.moisture  = range(rng, -0.2, 0.2)
    b.iceCap    = range(rng, 0.80, 0.92)
    b.cities    = rng:getUniform() < 0.5 and range(rng, 0.5, 1.0) or 0
    b.colDeep    = vary(rng, b.colDeep, 0.15)
    b.colShallow = vary(rng, b.colShallow, 0.15)
    b.colSand    = vary(rng, b.colSand, 0.12)
    b.colGrass   = vary(rng, b.colGrass, 0.15)
    b.colForest  = vary(rng, b.colForest, 0.15)
    b.colRock    = vary(rng, b.colRock, 0.10)
    b.colTundra  = vary(rng, b.colTundra, 0.10)
    withClouds(r, rng, range(rng, 0.45, 0.8))
    l.airDensity = range(rng, 0.8, 1.2)
    l.haze       = range(rng, 0.6, 1.2)
    return r
end

--- Nearly all sea: scattered islands and archipelagos under heavy cloud.
---@param rng RNG
---@return PlanetRecipe
byType[PT.Ocean] = function(rng)
    local r = base()
    local b, l = r.bake, r.look
    b.seaLevel  = range(rng, 0.22, 0.34)
    b.landScale = range(rng, 1.8, 2.8)
    b.mountains = range(rng, 0.8, 1.4)
    b.moisture  = range(rng, 0.2, 0.4)
    b.iceCap    = range(rng, 0.86, 0.95)
    b.cities    = rng:getUniform() < 0.3 and range(rng, 0.4, 0.8) or 0
    b.colDeep    = vary(rng, Vec3f(0.004, 0.016, 0.045), 0.15)
    b.colShallow = vary(rng, Vec3f(0.012, 0.060, 0.090), 0.15)
    b.colGrass   = vary(rng, b.colGrass, 0.15)
    b.colForest  = vary(rng, b.colForest, 0.15)
    withClouds(r, rng, range(rng, 0.6, 0.85))
    l.airDensity = range(rng, 1.0, 1.3)
    l.haze       = range(rng, 0.8, 1.3)
    return r
end

--- Dry and dusty (Mars): ochre plains, dark basalt, canyons, old craters,
--- polar frost, thin air full of dust, a few wisps of cloud.
---@param rng RNG
---@return PlanetRecipe
byType[PT.Desert] = function(rng)
    local r = base()
    local b, l = r.bake, r.look
    b.archetype = PlanetRecipes.Archetype.Arid
    b.landScale = range(rng, 0.8, 1.5)
    b.mountains = range(rng, 0.7, 1.3)
    b.iceCap    = range(rng, 0.90, 0.97)
    b.craters   = range(rng, 0.10, 0.35)
    b.relief    = 0.045
    b.colSand    = vary(rng, Vec3f(0.36, 0.20, 0.10), 0.12)
    b.colRock    = vary(rng, Vec3f(0.24, 0.15, 0.09), 0.12)
    b.colForest  = vary(rng, Vec3f(0.05, 0.042, 0.036), 0.10)
    b.colShallow = vary(rng, Vec3f(0.11, 0.06, 0.035), 0.12)
    b.colTundra  = vary(rng, Vec3f(0.42, 0.30, 0.20), 0.10)
    b.colSnow    = Vec3f(0.70, 0.68, 0.66)
    withClouds(r, rng, range(rng, 0.05, 0.2))
    l.cloudTint  = Vec3f(0.80, 0.74, 0.68)
    l.atmoTint   = Vec3f(1.6, 1.0, 0.6)
    l.airDensity = range(rng, 0.25, 0.4)
    l.haze       = range(rng, 0.5, 0.9)
    return r
end

--- Airless grey rock (the Moon, Mercury): highlands and dark basins,
--- cratered at every scale, the young craters rayed bright.
---@param rng RNG
---@return PlanetRecipe
byType[PT.Barren] = function(rng)
    local r = base()
    local b, l = r.bake, r.look
    b.archetype = PlanetRecipes.Archetype.Cratered
    b.seaLevel  = range(rng, 0.0, 0.2)
    b.landScale = range(rng, 0.8, 1.4)
    b.mountains = range(rng, 0.6, 1.2)
    b.craters   = range(rng, 0.6, 0.9)
    b.relief    = 0.05
    local g = range(rng, 0.85, 1.15)
    b.colSand   = vary(rng, Vec3f(0.105 * g, 0.098 * g, 0.09 * g), 0.06)
    b.colRock   = vary(rng, Vec3f(0.045 * g, 0.044 * g, 0.042 * g), 0.06)
    b.colForest = vary(rng, Vec3f(0.085, 0.072, 0.06), 0.10)
    b.colTundra = Vec3f(0.22, 0.22, 0.21)
    l.airDensity, l.haze = 0, 0
    l.roughness = 0.95
    return r
end

--- A stripped metal core: bright bare metal with rusty flats, cratered,
--- glinting in the light.
---@param rng RNG
---@return PlanetRecipe
byType[PT.Iron] = function(rng)
    local r = base()
    local b, l = r.bake, r.look
    b.archetype = PlanetRecipes.Archetype.Cratered
    b.seaLevel  = range(rng, 0.1, 0.3)
    b.landScale = range(rng, 1.0, 1.8)
    b.mountains = range(rng, 0.8, 1.4)
    b.craters   = range(rng, 0.3, 0.6)
    b.relief    = 0.05
    b.colSand   = vary(rng, Vec3f(0.095, 0.092, 0.088), 0.05)
    b.colRock   = vary(rng, Vec3f(0.040, 0.038, 0.037), 0.05)
    b.colForest = vary(rng, Vec3f(0.10, 0.040, 0.016), 0.10)
    b.colTundra = Vec3f(0.22, 0.22, 0.23)
    l.airDensity, l.haze = 0, 0
    l.roughness = 0.5
    return r
end

--- Frozen through: a sea of cracked pack ice, grey rock, wide caps, thin
--- cold air.
---@param rng RNG
---@return PlanetRecipe
byType[PT.Icy] = function(rng)
    local r = base()
    local b, l = r.bake, r.look
    b.seaLevel  = range(rng, 0.05, 0.25)
    b.landScale = range(rng, 0.9, 1.8)
    b.mountains = range(rng, 0.7, 1.3)
    b.moisture  = -0.6
    b.iceCap    = range(rng, 0.65, 0.80)
    b.frozen    = 1
    b.craters   = range(rng, 0.0, 0.2)
    -- Ice under the same star as the rest: kept a little darker than real
    -- snow so the whole face does not clip to white
    b.colDeep    = vary(rng, Vec3f(0.17, 0.23, 0.29), 0.08)
    b.colShallow = vary(rng, Vec3f(0.28, 0.33, 0.37), 0.08)
    b.colSand    = vary(rng, Vec3f(0.12, 0.12, 0.13), 0.10)
    b.colRock    = vary(rng, Vec3f(0.08, 0.08, 0.085), 0.10)
    b.colTundra  = vary(rng, Vec3f(0.22, 0.24, 0.26), 0.08)
    b.colSnow    = Vec3f(0.46, 0.49, 0.52)
    withClouds(r, rng, range(rng, 0.2, 0.4))
    l.atmoTint   = Vec3f(0.9, 1.0, 1.1)
    l.airDensity = range(rng, 0.4, 0.7)
    l.haze       = range(rng, 0.4, 0.8)
    l.roughness  = 0.6
    return r
end

--- Close to its star: a black crust split by channels of molten rock that
--- glow by day and night, under a smoky sky.
---@param rng RNG
---@return PlanetRecipe
byType[PT.Lava] = function(rng)
    local r = base()
    local b, l = r.bake, r.look
    b.archetype = PlanetRecipes.Archetype.Lava
    b.landScale = range(rng, 0.8, 1.4)
    b.melt      = range(rng, 0.4, 0.9)
    b.relief    = 0.04
    b.colForest  = vary(rng, Vec3f(0.018, 0.015, 0.014), 0.10)
    b.colRock    = vary(rng, Vec3f(0.045, 0.038, 0.034), 0.10)
    b.colShallow = vary(rng, Vec3f(0.12, 0.06, 0.04), 0.10)
    withClouds(r, rng, range(rng, 0.15, 0.35))
    l.glowColor    = Vec3f(1.0, 0.32, 0.06)
    l.glow         = 6
    l.nightOnly    = 0
    l.cloudTint    = Vec3f(0.07, 0.065, 0.06)
    l.cloudOpacity = 0.5
    l.atmoTint     = Vec3f(1.5, 0.8, 0.5)
    l.airDensity   = range(rng, 0.25, 0.45)
    l.haze         = range(rng, 0.4, 0.8)
    return r
end

--- Smothered (Venus): a sulphur cloud deck hides the ground altogether.
---@param rng RNG
---@return PlanetRecipe
byType[PT.Toxic] = function(rng)
    local r = base()
    local b, l = r.bake, r.look
    b.archetype = PlanetRecipes.Archetype.Arid
    -- What shows through the thin parts of the deck is a lower, darker
    -- layer of cloud, not ground: smooth, and of the deck's own colour
    b.relief     = 0
    b.colSand    = Vec3f(0.13, 0.090, 0.034)
    b.colRock    = Vec3f(0.10, 0.068, 0.026)
    b.colForest  = Vec3f(0.08, 0.052, 0.020)
    b.colShallow = Vec3f(0.09, 0.060, 0.022)
    withClouds(r, rng, range(rng, 1.5, 1.9))
    l.cloudTint    = vary(rng, Vec3f(0.24, 0.180, 0.075), 0.08)
    l.cloudOpacity = 0.85
    l.cloudSpeed   = range(rng, 3.0e-4, 5.0e-4)
    l.atmoTint     = Vec3f(1.3, 1.0, 0.5)
    l.airDensity   = range(rng, 0.7, 1.0)
    l.haze         = range(rng, 0.7, 1.1)
    return r
end

--- Titan: dark methane lakes in orange-brown dunes under a thick orange haze.
---@param rng RNG
---@return PlanetRecipe
byType[PT.Methane] = function(rng)
    local r = base()
    local b, l = r.bake, r.look
    b.seaLevel  = range(rng, -0.12, 0.04)
    b.landScale = range(rng, 1.2, 2.0)
    b.mountains = range(rng, 0.4, 0.9)
    b.moisture  = range(rng, -0.3, 0.1)
    b.iceCap    = range(rng, 0.88, 0.96)
    b.colDeep    = Vec3f(0.018, 0.015, 0.012)
    b.colShallow = Vec3f(0.035, 0.028, 0.020)
    b.colSand    = vary(rng, Vec3f(0.20, 0.12, 0.06), 0.10)
    b.colGrass   = vary(rng, Vec3f(0.13, 0.08, 0.04), 0.10)
    b.colForest  = vary(rng, Vec3f(0.09, 0.06, 0.03), 0.10)
    b.colRock    = vary(rng, Vec3f(0.16, 0.11, 0.07), 0.10)
    b.colTundra  = vary(rng, Vec3f(0.22, 0.16, 0.10), 0.10)
    b.colSnow    = Vec3f(0.45, 0.40, 0.34)
    withClouds(r, rng, range(rng, 0.9, 1.3))
    l.cloudTint    = Vec3f(0.21, 0.110, 0.036)
    l.cloudOpacity = range(rng, 0.55, 0.75)
    l.atmoTint     = Vec3f(2.0, 1.0, 0.35)
    l.airDensity   = range(rng, 0.8, 1.1)
    l.haze         = range(rng, 0.8, 1.2)
    return r
end

--- Tidally locked: a scorched desert face to its star, ice on the far
--- side, a temperate ring of land and sea between (drawn by the material
--- from where the star stands).
---@param rng RNG
---@return PlanetRecipe
byType[PT.Eyeball] = function(rng)
    local r = base()
    local b, l = r.bake, r.look
    b.seaLevel  = range(rng, -0.05, 0.10)
    b.landScale = range(rng, 0.9, 1.6)
    b.mountains = range(rng, 0.6, 1.2)
    b.moisture  = range(rng, 0.0, 0.3)
    b.colGrass  = vary(rng, b.colGrass, 0.15)
    b.colForest = vary(rng, b.colForest, 0.15)
    withClouds(r, rng, range(rng, 0.35, 0.6))
    l.eyeball    = 1
    l.eyeHot     = vary(rng, Vec3f(0.19, 0.105, 0.048), 0.10)
    l.atmoTint   = Vec3f(1.1, 1.0, 0.9)
    l.airDensity = range(rng, 0.9, 1.3)
    return r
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
