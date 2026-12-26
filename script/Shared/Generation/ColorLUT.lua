---@param rng RNG
---@param iterations integer
---@param variation number
---@param rough number
---@return Tex1D
local function GenerateColorLUT(rng, iterations, variation, rough)
    local self = Tex1D.Create(256, TexFormat.RGBA8)

    -- Use midpoint displacement to generate an interesting curve
    ---@type List<Vec3f>
    local cPoints = List()
        :add(Vec3f(0, 0, 0))
        :add(Vec3f(1, 1, 1))
    local v = variation
    for _ = 1, iterations do
        ---@type List<Vec3f>
        local newPoints = List()
        for j = 1, #cPoints - 1 do
            local p0 = cPoints[j + 0]
            local p1 = cPoints[j + 1]
            local pn = p0:lerp(p1, 0.5)
            pn.x = pn.x + v * rng:getGaussian()
            pn.y = pn.y + v * rng:getGaussian()
            pn.z = pn.z + v * rng:getGaussian()
            newPoints:add(p0)
            newPoints:add(pn)
        end

        newPoints:add(cPoints[#cPoints])
        cPoints = newPoints
        v = v * rough
    end

    -- Evaluate the generated bezier at each of the 256 texel locations. A
    -- channel at a time, in one list of numbers folded in place: with a new
    -- vector for each step, a table made over 100,000 of them, and a sky makes
    -- up to a dozen tables.
    local count = #cPoints
    ---@type number[][]
    local channels = { {}, {}, {} }
    for i = 1, count do
        local p = cPoints[i]
        channels[1][i], channels[2][i], channels[3][i] = p.x, p.y, p.z
    end
    ---@type number[]
    local texels = {}
    ---@type number[]
    local fold = {}
    for i = 0, 255 do
        local t = i / 255
        for channel = 1, 3 do
            local values = channels[channel]
            for j = 1, count do fold[j] = values[j] end
            for last = count - 1, 1, -1 do
                for j = 1, last do fold[j] = fold[j] + t * (fold[j + 1] - fold[j]) end
            end
            texels[i * 3 + channel] = fold[1]
        end
    end

    do                                          -- Write the output into a byte buffer and transfer to texture
        local bytes = Bytes.Create(256 * 3 * 4) -- Transfer in RGB32F format
        for i = 1, #texels do bytes:writeF32(texels[i]) end

        self:setDataBytes(bytes, PixelFormat.RGB, DataFormat.Float)
    end

    return self
end

return GenerateColorLUT
