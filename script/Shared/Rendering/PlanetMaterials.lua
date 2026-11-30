--- Parameters of the celestial body materials (`PlanetSurface`, `PlanetAtmosphere`,
--- `PlanetRing`, `MoonSurface`), written once into their `MaterialParams`.
--- The values used to come from the entity's gen component and rigid body
--- through per-instance shader variables every frame.
local PlanetMaterials = {}

--- A planet and its atmosphere.
---@param matPlanet Material a `PlanetSurface` instance
---@param matAtmo Material|nil a `PlanetAtmosphere` instance
---@param gen table `color1..4`, `oceanLevel`, `atmoScale` (the planet's gen options)
--- The radii come from the draw's scale (`drawScale`), so they follow the body
--- when it is rescaled after creation (Benchmark scales its planet to Earth size).
---   and, from its type (SolarSystemVisualizer), any of `cloudCover`,
---   `oceanColor`, `seaLevel`, `glowColor`, `style`, `cloudTint`, `highlands`,
---   `glow`, `iceCaps` -- left out, the material's default (the look from
---   before planet types)
function PlanetMaterials.planet(matPlanet, matAtmo, gen)
    local p = matPlanet:params()
    p.color1, p.color2, p.color3, p.color4 = gen.color1, gen.color2, gen.color3, gen.color4
    p.oceanLevel = gen.oceanLevel
    p.atmoScale = gen.atmoScale
    for _, key in ipairs({ "cloudCover", "oceanColor", "seaLevel", "glowColor", "style",
                           "cloudTint", "highlands", "glow", "iceCaps" }) do
        if gen[key] ~= nil then p[key] = gen[key] end
    end
    matPlanet:commit()

    if matAtmo then
        matAtmo:params().atmoScale = gen.atmoScale
        matAtmo:commit()
    end
end

--- A moon.
---@param matMoon Material a `MoonSurface` instance
---@param gen table `highlandColor`, `mariaColor` (the moon's gen options)
function PlanetMaterials.moon(matMoon, gen)
    local p = matMoon:params()
    p.highlandColor = gen.highlandColor
    p.mariaColor = gen.mariaColor
    matMoon:commit()
end

--- The procedural band of a planetary ring.
---@param matRing Material a `PlanetRing` instance
---@param innerRadius number
---@param outerRadius number
---@param seed integer the ring entity's seed
---@param layers integer|nil the mesh's stacked annuli (default 1: a flat band)
---@param sigma number|nil with layers: how its matter spreads about the plane
function PlanetMaterials.ring(matRing, innerRadius, outerRadius, seed, layers, sigma)
    local p = matRing:params()
    p.rMin = innerRadius
    p.rMax = outerRadius
    p.seed = seed
    if layers and layers > 1 then
        p.layers = layers
        p.ringHeight = sigma
    end
    matRing:commit()
end

return PlanetMaterials
