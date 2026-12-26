-- The faintest star drawn, and the brightest there may be (its light, times
-- its colour, before the exposure).
local FAINTEST, BRIGHTEST = 0.018, 9.0
-- How many more faint stars there are than bright ones: a star of twice the
-- light is this many times (2 ^ -SLOPE) as common.
local SLOPE = 1.25
-- Young stars in the heart of a cloud
local CLUSTER = 60
local DISTANCE = 1e6
-- The half-width of a star's quad, in radians: a point and its soft edge; and
-- with all of the brightest one's glow.
local POINT, GLOW = 0.0045, 0.030

--- The system's stars: spread over the whole sky, very many faint ones and a
--- few bright, in the colours stars have. Each is a quad on the far plane, its
--- colour in the normal and its place in the quad (radians) in the uv
--- (vertex/starbg.glsl). In the heart of each of the nebula's clouds is a
--- cluster of young ones, blue and bright.
---@param rng RNG
---@param count number
---@param knots Vec3f[] the way to the middle of each cloud
---@return Mesh
local function generateStarfield(rng, count, knots)
    local self = Mesh.Create()
    local spread = math.floor(count)
    for i = 1, spread + #knots * CLUSTER do
        local knot = i > spread and knots[math.ceil((i - spread) / CLUSTER)] or nil
        local light = math.min(BRIGHTEST, FAINTEST * (1 - rng:getUniform()) ^ (-1 / SLOPE))
        -- Most stars look white; the ones that stand out are blue or amber
        local roll = rng:getUniform()
        local kelvin = roll < 0.22 and Math.Lerp(2700, 4300, rng:getUniform())
            or roll < 0.72 and Math.Lerp(4800, 7500, rng:getUniform())
            or Math.Lerp(8500, 19000, rng:getUniform())
        if knot then light, kelvin = light * 4, Math.Lerp(9000, 20000, rng:getUniform()) end
        local c = Color.FromTemperature(kelvin, 1.6):toVec3()
        c = c:scale(light / math.max(c.x, c.y, c.z))

        local N = rng:getDir3()
        if knot then
            local out = 0.09 * rng:getExp()
            N = Vec3f(knot.x + N.x * out, knot.y + N.y * out, knot.z + N.z * out):normalize()
        end
        local T, B = Math.OrthoBasis(N)
        local half = POINT + (GLOW - POINT) * math.sqrt(math.max(0, light - 0.25) / BRIGHTEST)
        N = N:scale(DISTANCE)
        T = T:scale(half * DISTANCE)
        B = B:scale(half * DISTANCE)

        local index = self:getVertexCount()
        local p1, p2, p3, p4 = N - T, N + B, N + T, N - B
        self:addVertex(p1.x, p1.y, p1.z, c.x, c.y, c.z, -half, 0)
        self:addVertex(p2.x, p2.y, p2.z, c.x, c.y, c.z, 0, half)
        self:addVertex(p3.x, p3.y, p3.z, c.x, c.y, c.z, half, 0)
        self:addVertex(p4.x, p4.y, p4.z, c.x, c.y, c.z, 0, -half)
        self:addQuad(index, index + 1, index + 2, index + 3)
    end
    return self
end

return generateStarfield
