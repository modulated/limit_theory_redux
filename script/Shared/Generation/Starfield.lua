---@param rng RNG
---@param count number
---@return Mesh
local function generateStarfield(rng, count)
    local self = Mesh.Create()
    local brightness = 0.015
    local distance = 1e6
    local radius = 1.0 / 30.0
    local sqrt2 = math.sqrt(2.0)
    local minQuadScale = 0.10
    local maxQuadScale = 1.0
    -- Peak halo gain: brightnessScale (3.0) * max twinkle (1.35) * halo coeff^2 (0.25).
    local haloGain = 3.0 * 1.35 * 0.25
    local visibilityEps = 1e-4

    ---@type Vec3f[]
    local stars = {}
    insert(stars, rng:getDir3():scale(rng:getExp()))
    local sum = stars[1]
    for _ = 1, count do
        local p = rng:choose(stars)
        p = p + rng:getDir3():scale(rng:getExp())
        -- p.y = p.y * 0.5 * rng:getExp()
        insert(stars, p)
        sum = sum + p
    end

    local source = sum:scale(1.0 / #stars)

    for i = 1, #stars do
        local K = rng:getUniform()
        local c = Color.FromTemperature(Math.Lerp(1600, 15000, K), 2.0):toVec3()
        c = c:scale(brightness * rng:getExp() ^ 2.5)

        local cMax = math.max(c.x, c.y, c.z)
        local ratio = (haloGain * cMax) / visibilityEps
        local quadScale = minQuadScale
        if ratio > 1.0 then
            local logRatio = math.log(ratio) / 18.0
            quadScale = Math.Clamp(sqrt2 * logRatio * logRatio, minQuadScale, maxQuadScale)
        end

        local N = (stars[i] - source):normalize()
        local T, B = Math.OrthoBasis(N)

        local extent = radius * distance * quadScale
        N = N:scale(distance)
        T = T:scale(extent)
        B = B:scale(extent)

        local index = self:getVertexCount()
        local p1, p2, p3, p4 = N - T, N + B, N + T, N - B
        self:addVertex(p1.x, p1.y, p1.z, c.x, c.y, c.z, -quadScale, 0)
        self:addVertex(p2.x, p2.y, p2.z, c.x, c.y, c.z, 0, quadScale)
        self:addVertex(p3.x, p3.y, p3.z, c.x, c.y, c.z, quadScale, 0)
        self:addVertex(p4.x, p4.y, p4.z, c.x, c.y, c.z, 0, -quadScale)
        self:addQuad(index, index + 1, index + 2, index + 3)
    end

    return self
end

return generateStarfield
