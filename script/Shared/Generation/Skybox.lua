-- The game's skybox: a nebula and a starfield generated from a seed, drawn
-- behind everything (Backdrop). It also sets the direction of the main light
-- (`CameraManager:setStarDir`) until there is a star to (CelestialLightingSystem), and the environment and irradiance maps the
-- materials reflect (`Renderer:setEnvironment`).

local Backdrop = require("Render.Backdrop")
local CameraManager = require("Modules.Cameras.Managers.CameraManager")
local SkyboxEntity = require("Modules.CelestialObjects.Entities.SkyboxEntity")
local Nebula = require("Shared.Generation.Nebula")
local Starfield = require("Shared.Generation.Starfield")

local Skybox = {}

---Generates the nebula, the stars and the light direction of a seed, and
---makes them the scene's light and environment.
---@param seed GameSeed
---@return BackdropState
local function generate(seed)
    local nebulaRNG = RNG.Create(seed + 0xC0104FULL)
    local starAngle = nebulaRNG:getDir2()
    local starDir = Vec3f(starAngle.x, 0, starAngle.y)
    local envMap, knots = Nebula(nebulaRNG, Config.gen.nebulaRes)
    ---@type BackdropState
    local state = {
        seed = seed,
        starDir = starDir,
        envMap = envMap,
        irMap = envMap:genIRMap(256),
        knots = knots,
        stars = Starfield(nebulaRNG, Config.gen.nStars(nebulaRNG), knots),
    }
    CameraManager:setStarDir(state.starDir)
    CameraManager:setStarColor(Vec3f(1, 1, 1))
    Renderer:setEnvironment(state.envMap, state.irMap)
    return state
end

---Creates the skybox entity for a seed and generates it right away: the
---generation renders to textures, and no render pass may be open while it
---does, so it can't wait for the first frame.
---@param seed GameSeed
---@return Entity
function Skybox.Create(seed)
    local state = generate(seed)
    require("Modules.CelestialObjects.Managers.SkyEvents").sky = state
    ---@param blendMode BlendMode|nil
    local function render(_, blendMode)
        Backdrop.draw(state, blendMode)
    end
    return SkyboxEntity(seed, render)
end

return Skybox
