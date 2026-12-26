local ColorLUT = require('Shared.Generation.ColorLUT')
local NebulaStats = require('Shared.Generation.NebulaStats')

local PROBE_RES = 32
-- A sky is judged at this size, by its luminance over SPOTS x SPOTS spots of
-- each face
local LOOK_RES, SPOTS = 128, 32
-- How many seeds are tried for one whose gas has structure all over, and how
-- much is enough: how far the middling spot stands out from its neighbours (in
-- log luminance). Under about 0.03 it is a smooth haze; the best have 0.07.
local TRIES, ENOUGH = 8, 0.036

-- How many skies have great clouds with a form of their own; the rest are gas
-- all over
local SHAPED = 0.5
-- How many of the lesser of those clouds are a dying star's butterfly, how many
-- of the others are lit from inside; how many of the arcs close to a ring
local BUTTERFLIES, CAVERNS, RINGS = 0.35, 0.5, 0.25

--- Colours that go together (linear): where the gas is hottest,
--- most of it, and its thin edge.
---@class (exact) NebulaPalette
---@field core number[]
---@field body number[]
---@field edge number[]
---@field warm number[] what parts of it turn to
---@field cool number[]

---@type NebulaPalette[]
local PALETTES = {
    { core = { 0.55, 0.85, 1.00 }, body = { 0.10, 0.26, 0.95 }, edge = { 0.30, 0.07, 0.50 },
        warm = { 0.85, 0.16, 0.34 }, cool = { 0.05, 0.55, 0.55 } }, -- blue, violet edge
    { core = { 1.00, 0.72, 0.50 }, body = { 0.85, 0.13, 0.12 }, edge = { 0.12, 0.10, 0.42 },
        warm = { 0.95, 0.50, 0.12 }, cool = { 0.12, 0.30, 0.90 } }, -- hydrogen red, indigo edge
    { core = { 0.50, 1.00, 0.92 }, body = { 0.05, 0.42, 0.52 }, edge = { 0.60, 0.14, 0.10 },
        warm = { 0.95, 0.42, 0.22 }, cool = { 0.10, 0.25, 0.90 } }, -- oxygen teal, red edge
    { core = { 1.00, 0.66, 0.36 }, body = { 0.74, 0.26, 0.07 }, edge = { 0.06, 0.24, 0.42 },
        warm = { 0.85, 0.12, 0.10 }, cool = { 0.06, 0.50, 0.50 } }, -- gold, blue edge
    { core = { 1.00, 0.66, 0.86 }, body = { 0.58, 0.10, 0.52 }, edge = { 0.07, 0.17, 0.60 },
        warm = { 0.95, 0.38, 0.14 }, cool = { 0.10, 0.50, 0.80 } }, -- magenta, blue edge
    { core = { 0.52, 0.68, 1.00 }, body = { 0.16, 0.24, 0.62 }, edge = { 0.50, 0.17, 0.07 },
        warm = { 0.90, 0.46, 0.16 }, cool = { 0.42, 0.14, 0.72 } }, -- steel blue, rust edge
    { core = { 0.80, 1.00, 0.62 }, body = { 0.12, 0.46, 0.20 }, edge = { 0.26, 0.10, 0.44 },
        warm = { 0.80, 0.66, 0.14 }, cool = { 0.08, 0.34, 0.80 } }, -- green, violet edge
}

-- The way each face looks and its up, as TexGen.Cube fills them (texcube.rs)
local FACES = {
    { look = Vec3f(1, 0, 0), up = Vec3f(0, 1, 0) }, { look = Vec3f(-1, 0, 0), up = Vec3f(0, 1, 0) },
    { look = Vec3f(0, 1, 0), up = Vec3f(0, 0, -1) }, { look = Vec3f(0, -1, 0), up = Vec3f(0, 0, 1) },
    { look = Vec3f(0, 0, 1), up = Vec3f(0, 1, 0) }, { look = Vec3f(0, 0, -1), up = Vec3f(0, 1, 0) },
}

--- What a nebula grows from (gen/nebula).
---@class (exact) NebulaKind
---@field params ShaderParams
---@field inputs [TexView, integer][]
---@field textures (Tex1D|Tex2D)[] what `inputs` are views of. A view does not keep its texture: one let go
--- while a loading screen waits between slices is blank in the rest of the sky

---@param kind NebulaKind
---@param label string
---@param size integer
---@param format TexFormat
---@param mips boolean
---@return TexCube
local function render(kind, label, size, format, mips)
    return TexGen.Cube {
        label  = label,
        shader = Cache.Shader('fullscreen_ndc', 'gen/nebula'),
        size   = size,
        format = format,
        params = kind.params,
        inputs = kind.inputs,
        mips   = mips,
    }
end

---@param rng RNG
---@return NebulaKind
local function draw(rng)
    ---@type ShaderParams
    local p = Cache.Shader('fullscreen_ndc', 'gen/nebula'):blockType('Params')()

    local palette = PALETTES[rng:getInt(1, #PALETTES)]
    ---@param c number[]
    ---@return Vec3f
    local function tint(c)
        return Vec3f(c[1] * rng:getUniformRange(0.85, 1.15), c[2] * rng:getUniformRange(0.85, 1.15),
            c[3] * rng:getUniformRange(0.85, 1.15))
    end
    p.colorCore, p.colorBody, p.colorEdge = tint(palette.core), tint(palette.body), tint(palette.edge)
    p.colorWarm = Vec3f(palette.warm[1], palette.warm[2], palette.warm[3])
    p.colorCool = Vec3f(palette.cool[1], palette.cool[2], palette.cool[3])
    p.color = tint(palette.core):scale(rng:getUniformRange(0.4, 0.9))
    p.meanBrightness = Config.gen.nebulaMeanBrightness
    p.maxBrightness = Config.gen.nebulaMaxBrightness
    p.roughness = 0.65 + 0.05 * rng:getSign() * rng:getUniform() ^ 2
    p.seed = rng:getUniformRange(1, 1000)

    local lutR = ColorLUT(rng, 5, 0.30, 0.6)
    local lutG = ColorLUT(rng, 5, 0.30, 0.6)
    local lutB = ColorLUT(rng, 5, 0.30, 0.6)
    local statsTex = Tex2D.Create(1, 1, TexFormat.RG32F)
    ---@type NebulaKind
    local kind = {
        params = p,
        textures = { lutR, lutG, lutB, statsTex },
        inputs = {
            { lutR:view(), Samplers.LinearClamp },
            { lutG:view(), Samplers.LinearClamp },
            { lutB:view(), Samplers.LinearClamp },
            { statsTex:view(), Samplers.Point },
        },
    }
    -- The raw gas, small, for the grade to measure (gen/nebula_stats); it
    -- reads no stats itself
    p.graded = 0
    NebulaStats(render(kind, 'Nebula.Probe', PROBE_RES, TexFormat.RGBA16F, false), Samplers.LinearClamp, 0.0, statsTex)
    p.graded, p.uneven, p.shaped = 1, 0, 0
    return kind
end

--- A small copy of the sky: the luminance of each spot, row by row, for each
--- face.
---@param kind NebulaKind
---@return number[][]
local function look(kind)
    local cube = render(kind, 'Nebula.Look', LOOK_RES, TexFormat.RGBA8, false)
    local each = LOOK_RES / SPOTS
    ---@type number[][]
    local faces = {}
    for f = 1, #FACES do
        ---@type number[]
        local spots = {}
        for i = 1, SPOTS * SPOTS do spots[i] = 0 end
        local bytes = Renderer:readSync(cube:faceView(CubeFace.Get(f - 1)), 0, 0, LOOK_RES, LOOK_RES, TexFormat.RGBA8)
        bytes:rewind()
        for y = 0, LOOK_RES - 1 do
            for x = 0, LOOK_RES - 1 do
                local r, g, b = bytes:readU8(), bytes:readU8(), bytes:readU8()
                bytes:readU8()
                local i = math.floor(y / each) * SPOTS + math.floor(x / each) + 1
                spots[i] = spots[i] + (0.21 * r + 0.72 * g + 0.07 * b) / (255 * each * each)
            end
        end
        faces[f] = spots
    end
    return faces
end

--- How much structure a sky has: how far its middling spot stands out from
--- the four about it, in log luminance (black sky counts as smooth).
---@param faces number[][]
---@return number
local function structure(faces)
    ---@type number[]
    local all = {}
    for _, spots in ipairs(faces) do
        ---@param i integer
        ---@return number
        local function at(i) return math.log(spots[i] + 0.02) end
        for y = 1, SPOTS - 2 do
            for x = 1, SPOTS - 2 do
                local i = y * SPOTS + x + 1
                all[#all + 1] = math.abs(at(i) - (at(i - 1) + at(i + 1) + at(i - SPOTS) + at(i + SPOTS)) / 4)
            end
        end
    end
    table.sort(all)
    return all[math.floor(#all / 2)]
end

--- The ways to the brightest places, well apart.
---@param faces number[][]
---@param count integer
---@return Vec3f[]
local function brightest(faces, count)
    ---@type { dir: Vec3f, light: number }[]
    local all = {}
    for f, spots in ipairs(faces) do
        local face = FACES[f]
        local right = face.up:cross(face.look)
        for i, light in ipairs(spots) do
            local u = 2 * ((i - 1) % SPOTS + 0.5) / SPOTS - 1
            local v = 2 * (math.floor((i - 1) / SPOTS) + 0.5) / SPOTS - 1
            all[i + (f - 1) * SPOTS * SPOTS] = {
                dir = (face.look + right:scale(u) - face.up:scale(v)):normalize(), light = light,
            }
        end
    end
    table.sort(all, function(a, b) return a.light > b.light end)
    ---@type Vec3f[]
    local knots = {}
    for _, spot in ipairs(all) do
        local apart = true
        for _, other in ipairs(knots) do apart = apart and spot.dir:dot(other) < 0.3 end
        if apart then knots[#knots + 1] = spot.dir end
        if #knots >= count then break end
    end
    return knots
end

--- Gives a nebula great clouds with a form of their own (nebula_shapes): two
--- to four, well apart, the first the greatest.
---@param rng RNG
---@param p ShaderParams
---@return Vec3f[] knots the way to each cloud's middle
local function shape(rng, p)
    ---@type Vec3f[]
    local knots = {}
    local count = rng:getInt(2, 4)
    for _ = 1, 40 do
        if #knots >= count then break end
        local dir = rng:getDir3()
        -- (nearer the plane the ships fly in, where it is seen)
        dir = Vec3f(dir.x, dir.y * 0.6, dir.z):normalize()
        local apart = true
        for _, other in ipairs(knots) do apart = apart and dir:dot(other) < 0.35 end
        if apart then knots[#knots + 1] = dir end
    end
    --- Where a cloud is and how wide, and what shape it has (gen/nebula).
    ---@param i integer
    ---@return Vec4f, Vec4f
    local function cloud(i)
        local dir = knots[i]
        if not dir then return Vec4f(0, 1, 0, 0), Vec4f(0, 0, 1, 1) end
        local wide = i == 1 and rng:getUniformRange(0.65, 0.90) or rng:getUniformRange(0.28, 0.50)
        local turn = rng:getUniformRange(0, 2 * math.pi)
        -- A butterfly is a small thing, never the great cloud
        if i > 1 and rng:getUniform() < BUTTERFLIES then
            return Vec4f(dir.x, dir.y, dir.z, wide * 0.8), Vec4f(1, turn, 0, 0)
        end
        if rng:getUniform() < CAVERNS then
            return Vec4f(dir.x, dir.y, dir.z, wide), Vec4f(2, turn, 0, 0)
        end
        local radius = rng:getUniform() < RINGS and rng:getUniformRange(0.40, 0.60) or rng:getUniformRange(0.8, 2.5)
        return Vec4f(dir.x, dir.y, dir.z, wide), Vec4f(0, turn, radius, rng:getUniformRange(0.9, 1.3))
    end
    p.knotA, p.shapeA = cloud(1)
    p.knotB, p.shapeB = cloud(2)
    p.knotC, p.shapeC = cloud(3)
    p.knotD, p.shapeD = cloud(4)
    p.shaped, p.dust = 1, rng:getUniformRange(0.5, 1.0)
    return knots
end

--- A system's nebula (gen/nebula). Some seeds make rich filaments and dust,
--- others a smooth haze: a few are looked at, and the first with structure
--- enough is taken, or else the one with the most.
---@param rng RNG
---@param res integer
---@return TexCube map
---@return Vec3f[] knots the ways to its clouds, or its brightest places
local function generateNebula(rng, res)
    Profiler.Begin('Nebula.Generate')
    local kind = draw(rng)
    local faces = look(kind)
    local most = structure(faces)
    for _ = 2, TRIES do
        if most >= ENOUGH then break end
        local other = draw(rng)
        local seen = look(other)
        local much = structure(seen)
        if much > most then kind, faces, most = other, seen, much end
    end
    local knots = rng:getUniform() < SHAPED and shape(rng, kind.params) or brightest(faces, 3)
    -- (judged by its gas alone, drawn with uneven light behind it)
    kind.params.uneven = 1
    local map = render(kind, 'Nebula', res, TexFormat.RGBA16F, true)
    Profiler.End()
    return map, knots
end

return generateNebula
