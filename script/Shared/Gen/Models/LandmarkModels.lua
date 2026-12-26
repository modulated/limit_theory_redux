--- The models only the hidden places have (Modules/Exploration/LandmarkScenes):
--- the rest of what stands there is made of the ships', stations' and
--- wrecks' own.
local MeshBuilder = require("Shared.Gen.Models.MeshBuilder")

---@class (exact) LandmarkModels
---@field coldHull fun(archetype: string, way: integer): MeshWithMaterial[]
---@field lit fun(parts: MeshWithMaterial[]): MeshWithMaterial[]
---@field firstHouse fun(rng: RNG): MeshWithMaterial[]
---@field hatchCover fun(): MeshWithMaterial[]
---@field sheets fun(rng: RNG, count: integer): MeshWithMaterial[]
---@field pod fun(): MeshWithMaterial[]
---@field lamp fun(): MeshWithMaterial[]
---@field cable fun(length: number): MeshWithMaterial[]
---@field plate fun(rng: RNG): MeshWithMaterial[]
---@field gravel fun(rng: RNG, count: integer): MeshWithMaterial[]
---@field cold fun(parts: MeshWithMaterial[], tint: number[]|nil): MeshWithMaterial[]
---@field dish fun(): MeshWithMaterial[]
---@field ringSpan fun(radius: number, from: number, to: number): MeshWithMaterial[]
---@field gunFoot fun(): MeshWithMaterial[]
---@field slingstone fun(rng: RNG): MeshWithMaterial[]
---@field lab fun(rng: RNG): MeshWithMaterial[]
local LandmarkModels = {}

local cos, sin, pi, sqrt = math.cos, math.sin, math.pi, math.sqrt

--- A lamp's warm light: the same yellow wherever a lamp is lit.
local LAMP = { 1.0, 0.72, 0.36 }

---@type table<string, MeshWithMaterial[]>
local coldHulls = {}

--- A whole ship with nothing lit: its hull and fittings, without its lamps
--- or the fire in its engines. Made once each.
---@param archetype string
---@param way integer which of the archetype's shapes
---@return MeshWithMaterial[]
function LandmarkModels.coldHull(archetype, way)
    local key = archetype .. way
    local parts = coldHulls[key]
    if not parts then
        local ShipModels = require("Shared.Gen.Models.ShipModels")
        local hull, trim, unlit = MeshBuilder.new(), MeshBuilder.new(), MeshBuilder.new()
        ShipModels.emitArchetype(archetype, hull, unlit, ShipModels.defaultDimensions(archetype), RNG.Create(way), trim)
        parts = MeshBuilder.assemble({
            { mesh = hull, material = MeshBuilder.metalMaterial({ 0.50, 0.47, 0.42, 0.85 }, { 0.22, 2.8, 0.5, 0.3 }, "01") },
            { mesh = trim, material = MeshBuilder.trimMaterial("03", { 0.26, 0.24, 0.22, 0.6 }) },
            { mesh = unlit, material = MeshBuilder.trimMaterial("03", { 0.05, 0.05, 0.05, 0.9 }) },
        })
        coldHulls[key] = parts
    end
    return parts
end

--- A station's parts, every one of its windows lit the same warm yellow.
---@param parts MeshWithMaterial[]
---@return MeshWithMaterial[]
function LandmarkModels.lit(parts)
    local Materials = require("Shared.Registries.Materials")
    local warm = { LAMP[1] * 4.5, LAMP[2] * 4.5, LAMP[3] * 4.5 }
    ---@type MeshWithMaterial[]
    local out = {}
    for i, part in ipairs(parts) do
        out[i] = part
        if part.material.type == Materials.StationWindow then
            out[i] = { mesh = part.mesh, lodMesh = part.lodMesh, material = MeshBuilder.stationWindowMaterial(warm, warm, warm, warm) }
        elseif part.material.type == Materials.LampHalo then
            local spread = part.material:params().spread
            local wide = type(spread) == "number" and spread * 2.6 or 2.6
            -- (wider than a working station's: it is seen from a long way off)
            out[i] = { mesh = part.mesh, lodMesh = part.lodMesh,
                material = MeshBuilder.lampHaloMaterial(LAMP, LAMP, LAMP, LAMP, wide) }
        end
    end
    return out
end

--- The First House: a squat round drum of old plate, a third of its roof
--- fallen in, eight hatches round it with their bars on the outside.
--- Two units across.
---@param rng RNG
---@return MeshWithMaterial[]
function LandmarkModels.firstHouse(rng)
    local wall, frame, dark = MeshBuilder.new(), MeshBuilder.new(), MeshBuilder.new()
    local SIDES = 32
    -- The wall in courses, each plate a little out of true
    for course = 0, 3 do
        local y = -0.42 + course * 0.28
        for i = 0, SIDES - 1 do
            local gone = course == 3 and i >= 9 and i <= 17 and rng:chance(0.7)
            if not gone then
                local a = (i + 0.5) / SIDES * 2 * pi
                local r = 0.94 - course * 0.02 + rng:getUniformRange(-0.012, 0.012)
                wall:addBeveledBox({ cos(a) * r, y, sin(a) * r }, { 0.05, 0.135, 0.096 }, 0.012,
                    { yaw = -a, ao = 0.8 + rng:getUniformRange(-0.12, 0.08) })
            end
        end
    end
    dark:addPrism({ 0, -0.02, 0 }, 1.02, { radiusA = 0.88, radiusB = 0.86, sides = SIDES, axis = "y", ao = 0.4, capB = false })
    -- The floor's rim and the rim of the roof
    frame:addTorus({ 0, -0.60, 0 }, 0.93, 0.075, { minorRy = 0.05, ringSegs = SIDES, tubeSegs = 6, axis = "y", ao = 0.6 })
    frame:addTorus({ 0, 0.55, 0 }, 0.86, 0.05, { minorRy = 0.05, ringSegs = 24, tubeSegs = 6, axis = "y",
        arcStart = 18 / SIDES * 2 * pi, arcEnd = (SIDES + 9) / SIDES * 2 * pi, ao = 0.65 })
    -- The roof's ribs up to a round boss, some of them down, and its plates
    for i = 0, 11 do
        local a = i / 12 * 2 * pi
        local fallen = i >= 4 and i <= 6
        local x, z = cos(a), sin(a)
        if fallen then
            frame:addStrut({ x * 0.86, 0.5, z * 0.86 }, { x * 0.5, -0.1 - i * 0.05, z * 0.5 }, 0.022, { sides = 5, ao = 0.5 })
        else
            frame:addStrut({ x * 0.86, 0.56, z * 0.86 }, { x * 0.2, 0.80, z * 0.2 }, 0.026, { sides = 5, ao = 0.6 })
            local b = a + pi / 6
            if i ~= 3 then
                wall:addQuad({ x * 0.84, 0.575, z * 0.84 }, { x * 0.2, 0.80, z * 0.2 },
                    { cos(b) * 0.2, 0.80, sin(b) * 0.2 }, { cos(b) * 0.84, 0.575, sin(b) * 0.84 }, 0.7)
                wall:addQuad({ x * 0.84, 0.56, z * 0.84 }, { cos(b) * 0.84, 0.56, sin(b) * 0.84 },
                    { cos(b) * 0.2, 0.785, sin(b) * 0.2 }, { x * 0.2, 0.785, z * 0.2 }, 0.3)
            end
        end
    end
    frame:addPrism({ 0, 0.82, 0 }, 0.09, { radiusA = 0.24, radiusB = 0.18, sides = 12, axis = "y", ao = 0.7 })
    -- The hatches: a round door sunk in a collar, and the bar across it, outside
    for i = 0, 7 do
        local a = (i + 0.5) / 8 * 2 * pi
        local x, z = cos(a), sin(a)
        ---@param r number
        ---@param side number
        ---@param y number
        ---@return number[]
        local function out(r, side, y)
            return { x * r - z * side, y, z * r + x * side }
        end
        frame:addStrut(out(0.93, 0, -0.16), out(1.06, 0, -0.16), 0.20, { sides = 16, ao = 0.55 })
        dark:addStrut(out(1.05, 0, -0.16), out(1.075, 0, -0.16), 0.155, { sides = 16, ao = 0.45 })
        frame:addStrut(out(1.10, -0.25, -0.16), out(1.10, 0.25, -0.16), 0.026, { sides = 6, ao = 0.8 })
        for _, side in ipairs({ -0.215, 0.215 }) do
            frame:addStrut(out(0.95, side, -0.16), out(1.135, side, -0.16), 0.036, { sides = 6, ao = 0.7 })
        end
    end
    return MeshBuilder.assemble({
        { mesh = wall, material = MeshBuilder.metalMaterial({ 0.50, 0.42, 0.33, 0.85 }, { 0.2, 3.2, 0.5, 0.2 }, "01") },
        { mesh = frame, material = MeshBuilder.trimMaterial("03", { 0.24, 0.20, 0.16, 0.6 }) },
        { mesh = dark, material = MeshBuilder.trimMaterial("03", { 0.05, 0.045, 0.04, 0.9 }) },
    })
end

--- One of its roof's plates, drifting near it.
---@return MeshWithMaterial[]
function LandmarkModels.hatchCover()
    local plate, bar = MeshBuilder.new(), MeshBuilder.new()
    plate:addPrism({ 0, 0, 0 }, 0.05, { radiusA = 0.155, radiusB = 0.15, sides = 16, axis = "y", ao = 0.7 })
    bar:addStrut({ -0.25, 0.05, 0 }, { 0.25, 0.05, 0 }, 0.026, { sides = 6, ao = 0.8 })
    return MeshBuilder.assemble({
        { mesh = plate, material = MeshBuilder.metalMaterial({ 0.50, 0.42, 0.33, 0.85 }, { 0.2, 3.2, 0.5, 0.2 }, "01") },
        { mesh = bar, material = MeshBuilder.trimMaterial("03", { 0.24, 0.20, 0.16, 0.6 }) },
    })
end

--- Loose sheets of paper in a long cloud, thickest at one end (+z: the
--- hold they came from) and spreading out from it. About two units long.
---@param rng RNG
---@param count integer
---@return MeshWithMaterial[]
function LandmarkModels.sheets(rng, count)
    local b = MeshBuilder.new()
    for _ = 1, count do
        local far = rng:getUniform() ^ 1.7
        local spread = 0.10 + 0.62 * far
        local x, y = rng:getGaussian() * spread * 0.5, rng:getGaussian() * spread * 0.36
        local z = 0.25 - 1.7 * far + rng:getGaussian() * 0.06
        -- Any way up
        local yaw, tilt, turn = rng:getUniform() * 2 * pi, math.acos(rng:getUniform() * 2 - 1), rng:getUniform() * 2 * pi
        local nx, ny, nz = sin(tilt) * cos(yaw), cos(tilt), sin(tilt) * sin(yaw)
        local ax, ay, az = -sin(yaw), 0, cos(yaw)
        local bx, by, bz = ny * az - nz * ay, nz * ax - nx * az, nx * ay - ny * ax
        local ct, st = cos(turn), sin(turn)
        local ux, uy, uz = ax * ct + bx * st, ay * ct + by * st, az * ct + bz * st
        local vx, vy, vz = -ax * st + bx * ct, -ay * st + by * ct, -az * st + bz * ct
        local w = 0.0085 * rng:getUniformRange(0.8, 1.2)
        local h = w * 1.42
        ---@param s number
        ---@param t number
        ---@return number[]
        local function at(s, t)
            return { x + ux * w * s + vx * h * t, y + uy * w * s + vy * h * t, z + uz * w * s + vz * h * t }
        end
        local p, q, r, o = at(-1, -1), at(1, -1), at(1, 1), at(-1, 1)
        b:addQuad(p, q, r, o, 1)
        b:addQuad(o, r, q, p, 1)
    end
    return MeshBuilder.assemble({
        { mesh = b, material = MeshBuilder.metalMaterial({ 1.0, 0.95, 0.82, 1.0 }, { 0.12, 1.0, 0.5, 0 }, "02_gray", 2.2) },
    }, { lod = false })
end

--- A navigator's pod: a round shell just big enough for one chair, its
--- front open, the chair inside with nobody in it. About a unit across.
---@return MeshWithMaterial[]
function LandmarkModels.pod()
    local shell, inner, chair = MeshBuilder.new(), MeshBuilder.new(), MeshBuilder.new()
    local LATS, LONS, OPEN = 12, 20, 0.62
    ---@param r number
    ---@param lat number
    ---@param lon number
    ---@return number[]
    local function at(r, lat, lon)
        return { sin(lat) * cos(lon) * r, sin(lat) * sin(lon) * r * 1.12, cos(lat) * r }
    end
    -- Round +z, from the open front's edge to the back
    for i = 0, LATS - 1 do
        local a, b = OPEN + (pi - OPEN) * i / LATS, OPEN + (pi - OPEN) * (i + 1) / LATS
        for j = 0, LONS - 1 do
            local c, d = j / LONS * 2 * pi, (j + 1) / LONS * 2 * pi
            shell:addQuad(at(0.5, a, c), at(0.5, b, c), at(0.5, b, d), at(0.5, a, d), 0.85 - 0.25 * (i % 2))
            inner:addQuad(at(0.46, a, d), at(0.46, b, d), at(0.46, b, c), at(0.46, a, c), 0.45)
        end
    end
    for j = 0, LONS - 1 do
        local c, d = j / LONS * 2 * pi, (j + 1) / LONS * 2 * pi
        shell:addQuad(at(0.46, OPEN, c), at(0.5, OPEN, c), at(0.5, OPEN, d), at(0.46, OPEN, d), 0.8)
    end
    -- Fins the pod is held by, torn off short, and its aerial
    for k = 0, 2 do
        local a = pi / 2 + k * 2 * pi / 3
        shell:addStrut({ cos(a) * 0.46, sin(a) * 0.5, -0.12 }, { cos(a) * 0.72, sin(a) * 0.76, -0.22 }, 0.035, { sides = 5, ao = 0.6 })
    end
    shell:addStrut({ 0.08, 0.52, -0.12 }, { 0.15, 0.74, -0.22 }, 0.014, { sides = 5, ao = 0.7 })
    shell:addStrut({ 0.15, 0.74, -0.22 }, { 0.34, 0.92, -0.34 }, 0.009, { sides = 5, ao = 0.7 })
    -- The chair
    chair:addBeveledBox({ 0, -0.17, -0.06 }, { 0.13, 0.03, 0.14 }, 0.012, { ao = 0.85 })
    chair:addBeveledBox({ 0, 0.05, -0.21 }, { 0.12, 0.21, 0.03 }, 0.012, { pitch = -0.18, ao = 0.85 })
    chair:addBeveledBox({ 0, 0.28, -0.27 }, { 0.07, 0.05, 0.03 }, 0.012, { pitch = -0.18, ao = 0.85 })
    for _, side in ipairs({ -1, 1 }) do
        chair:addBeveledBox({ side * 0.155, -0.06, -0.05 }, { 0.022, 0.02, 0.13 }, 0.008, { ao = 0.8 })
    end
    chair:addPrism({ 0, -0.29, -0.06 }, 0.2, { radius = 0.045, sides = 8, axis = "y", ao = 0.5 })
    return MeshBuilder.assemble({
        { mesh = shell, material = MeshBuilder.metalMaterial({ 0.80, 0.78, 0.72, 0.75 }, { 0.42, 2.4, 0.5, 0.2 }, "02_gray") },
        { mesh = inner, material = MeshBuilder.trimMaterial("03", { 0.10, 0.10, 0.11, 0.7 }) },
        { mesh = chair, material = MeshBuilder.trimMaterial("03", { 0.46, 0.13, 0.09, 0.9 }) },
    })
end

--- A lamp in a cage, half a unit high: the light in it is one material, so
--- it can be put out by itself.
---@return MeshWithMaterial[]
function LandmarkModels.lamp()
    local cage, flame = MeshBuilder.new(), MeshBuilder.new()
    local halo = Mesh.Create()
    MeshBuilder.addHalo(halo, { 0, 0.04, 0 }, 1.5, 0)
    cage:addPrism({ 0, -0.22, 0 }, 0.06, { radius = 0.17, sides = 10, axis = "y", ao = 0.7 })
    cage:addPrism({ 0, 0.22, 0 }, 0.06, { radiusA = 0.17, radiusB = 0.10, sides = 10, axis = "y", ao = 0.7 })
    for k = 0, 4 do
        local a = k / 5 * 2 * pi
        cage:addStrut({ cos(a) * 0.15, -0.2, sin(a) * 0.15 }, { cos(a) * 0.15, 0.2, sin(a) * 0.15 }, 0.014, { sides = 4, ao = 0.6 })
    end
    flame:addPrism({ 0, -0.04, 0 }, 0.24, { radiusA = 0.10, radiusB = 0.03, sides = 8, axis = "y" })
    return MeshBuilder.assemble({
        { mesh = cage, material = MeshBuilder.trimMaterial("03", { 0.22, 0.18, 0.12, 0.6 }) },
        { mesh = flame, material = MeshBuilder.emissiveMaterial(LAMP[1], LAMP[2], LAMP[3], 2.4) },
        { mesh = halo, material = MeshBuilder.lampHaloMaterial(LAMP, LAMP, LAMP, LAMP, 1) },
    })
end

--- A slack mooring line along +z from the origin.
---@param length number
---@return MeshWithMaterial[]
function LandmarkModels.cable(length)
    local b = MeshBuilder.new()
    local STEPS = 14
    ---@param i integer
    ---@return number[]
    local function at(i)
        local t = i / STEPS
        return { 0, -length * 0.16 * 4 * t * (1 - t), length * t }
    end
    for i = 0, STEPS - 1 do b:addStrut(at(i), at(i + 1), length * 0.006, { sides = 5, ao = 0.7 }) end
    return MeshBuilder.assemble({ { mesh = b, material = MeshBuilder.trimMaterial("03", { 0.4, 0.38, 0.34, 0.5 }) } })
end

--- One loose hull plate, bent, about a unit across.
---@param rng RNG
---@return MeshWithMaterial[]
function LandmarkModels.plate(rng)
    local b = MeshBuilder.new()
    local w, h, bend = rng:getUniformRange(0.3, 0.5), rng:getUniformRange(0.22, 0.42), rng:getUniformRange(0.05, 0.3)
    b:addBeveledBox({ -w * 0.5, 0, 0 }, { w * 0.5, 0.022, h }, 0.008, { roll = -bend, ao = 0.85 })
    b:addBeveledBox({ w * 0.5, 0, 0 }, { w * 0.52, 0.022, h * rng:getUniformRange(0.6, 1) }, 0.008, { roll = bend, ao = 0.75 })
    return MeshBuilder.assemble({
        { mesh = b, material = MeshBuilder.metalMaterial({ 0.34, 0.36, 0.38, 0.6 }, { 0.4, 2.4, 0.5, 0.3 }, "01") },
    })
end

--- Small stones round an empty ball of radius 1, thickest along its edge.
---@param rng RNG
---@param count integer
---@return MeshWithMaterial[]
function LandmarkModels.gravel(rng, count)
    local b = MeshBuilder.new()
    for _ = 1, count do
        -- (more of them where the belt is: near its plane)
        local rise = rng:getGaussian() * 0.62
        rise = math.max(-0.96, math.min(0.96, rise))
        local a, r = rng:getUniform() * 2 * pi, 1.0 + 0.5 * rng:getUniform() ^ 3
        local flat = sqrt(1 - rise * rise)
        local x, y, z = cos(a) * flat * r, rise * r, sin(a) * flat * r
        local size = 0.004 + 0.012 * rng:getUniform() ^ 3
        local yaw = rng:getUniform() * pi
        ---@param dx number
        ---@param dy number
        ---@param dz number
        ---@return number[]
        local function at(dx, dy, dz)
            return { x + (dx * cos(yaw) - dz * sin(yaw)) * size, y + dy * size, z + (dx * sin(yaw) + dz * cos(yaw)) * size }
        end
        local top, low = at(0.1, 0.8, 0), at(-0.1, -0.7, 0.1)
        local e, n, w, s = at(1, 0.1, 0), at(0, -0.1, 0.8), at(-0.9, 0, 0.1), at(0, 0.1, -0.9)
        b:addTri(top, n, e, 0.9); b:addTri(top, w, n, 0.9); b:addTri(top, s, w, 0.9); b:addTri(top, e, s, 0.9)
        b:addTri(low, e, n, 0.7); b:addTri(low, n, w, 0.7); b:addTri(low, w, s, 0.7); b:addTri(low, s, e, 0.7)
    end
    return MeshBuilder.assemble({
        { mesh = b, material = MeshBuilder.metalMaterial({ 0.34, 0.31, 0.28, 0.95 }, { 0.1, 1.4, 0.5, 0 }, "02_gray") },
    }, { lod = false })
end

--- Any model with its power off: what shone is black glass, and the rest has
--- lost its paint.
---@param parts MeshWithMaterial[]
---@param tint number[]|nil what is left of the paint
---@return MeshWithMaterial[]
function LandmarkModels.cold(parts, tint)
    local Materials = require("Shared.Registries.Materials")
    local bare = MeshBuilder.metalMaterial(tint or { 0.40, 0.39, 0.37, 0.80 }, { 0.30, 2.6, 0.5, 0.3 }, "01")
    local dark = MeshBuilder.trimMaterial("03", { 0.04, 0.04, 0.05, 0.9 })
    ---@type MeshWithMaterial[]
    local out = {}
    for _, part in ipairs(parts) do
        local kind = part.material.type
        if kind == Materials.Metal then
            out[#out + 1] = { mesh = part.mesh, lodMesh = part.lodMesh, material = bare }
        elseif kind ~= Materials.GunHeat and kind ~= Materials.LampHalo then
            out[#out + 1] = { mesh = part.mesh, lodMesh = part.lodMesh, material = dark }
        end
    end
    return out
end

--- A listening dish a unit across, looking along +z, on the post that turns
--- it. Its horn stands on three legs over the bowl.
---@return MeshWithMaterial[]
function LandmarkModels.dish()
    local bowl, frame = MeshBuilder.new(), MeshBuilder.new()
    local ROUND, OUT = 28, 6
    ---@param i integer
    ---@param j integer
    ---@param back number
    ---@return number[]
    local function at(i, j, back)
        local r, a = 0.5 * i / OUT, j / ROUND * 2 * pi
        return { cos(a) * r, sin(a) * r, r * r * 0.62 - back }
    end
    for i = 0, OUT - 1 do
        for j = 0, ROUND - 1 do
            -- (each ring of panels a little darker or lighter than the last)
            local ao = 0.95 - 0.13 * ((i + math.floor(j / 4)) % 2)
            bowl:addQuad(at(i, j, 0), at(i + 1, j, 0), at(i + 1, j + 1, 0), at(i, j + 1, 0), ao)
            frame:addQuad(at(i, j + 1, 0.022), at(i + 1, j + 1, 0.022), at(i + 1, j, 0.022), at(i, j, 0.022), 0.55)
        end
    end
    frame:addTorus({ 0, 0, 0.155 }, 0.5, 0.014, { ringSegs = 28, tubeSegs = 5, axis = "z", ao = 0.8 })
    frame:addTorus({ 0, 0, 0.02 }, 0.29, 0.016, { ringSegs = 24, tubeSegs = 5, axis = "z", ao = 0.6 })
    for k = 0, 2 do
        local a = pi / 2 + k * 2 * pi / 3
        frame:addStrut({ cos(a) * 0.36, sin(a) * 0.36, 0.08 }, { cos(a) * 0.03, sin(a) * 0.03, 0.44 }, 0.009, { sides = 5, ao = 0.85 })
    end
    frame:addPrism({ 0, 0, 0.45 }, 0.09, { radiusA = 0.045, radiusB = 0.028, sides = 10, axis = "z", ao = 0.8 })
    for k = 0, 7 do
        local a = k * pi / 4
        frame:addStrut({ cos(a) * 0.08, sin(a) * 0.08, -0.07 }, { cos(a) * 0.46, sin(a) * 0.46, 0.10 }, 0.010, { sides = 4, ao = 0.6 })
    end
    frame:addPrism({ 0, 0, -0.09 }, 0.10, { radius = 0.10, sides = 12, axis = "z", ao = 0.7 })
    -- The fork it turns in
    for _, side in ipairs({ -1, 1 }) do
        frame:addStrut({ side * 0.13, 0, -0.09 }, { side * 0.10, 0, -0.34 }, 0.026, { sides = 6, ao = 0.7 })
    end
    frame:addBeveledBox({ 0, 0, -0.36 }, { 0.16, 0.07, 0.05 }, 0.02, { ao = 0.75 })
    return MeshBuilder.assemble({
        { mesh = bowl, material = MeshBuilder.metalMaterial({ 0, 0, 0, 0 }, nil, "02_gray") },
        { mesh = frame, material = MeshBuilder.trimMaterial("03", { 0.22, 0.21, 0.20, 0.7 }) },
    })
end

--- A stretch of the girder that joined the dishes in a ring round +y, from
--- one angle to another, its torn ends hanging.
---@param radius number
---@param from number
---@param to number
---@return MeshWithMaterial[]
function LandmarkModels.ringSpan(radius, from, to)
    local b = MeshBuilder.new()
    local BAYS, w = 6, radius * 0.022
    ---@param i number
    ---@param out number
    ---@param up number
    ---@return number[]
    local function at(i, out, up)
        local a = from + (to - from) * i / BAYS
        return { cos(a) * (radius + out), up, sin(a) * (radius + out) }
    end
    for i = 0, BAYS - 1 do
        local x = i % 2 == 0 and w or -w
        b:addStrut(at(i, -w, -w), at(i + 1, -w, -w), w * 0.22, { sides = 4, ao = 0.8 })
        b:addStrut(at(i, w, -w), at(i + 1, w, -w), w * 0.22, { sides = 4, ao = 0.8 })
        b:addStrut(at(i, 0, w), at(i + 1, 0, w), w * 0.22, { sides = 4, ao = 0.8 })
        b:addStrut(at(i, -x, -w), at(i + 1, x, -w), w * 0.12, { sides = 4, ao = 0.6 })
        b:addStrut(at(i, x, -w), at(i + 1, 0, w), w * 0.12, { sides = 4, ao = 0.6 })
        b:addStrut(at(i, -x, -w), at(i + 1, 0, w), w * 0.12, { sides = 4, ao = 0.6 })
    end
    return MeshBuilder.assemble({ { mesh = b, material = MeshBuilder.trimMaterial("03", { 0.30, 0.28, 0.26, 0.7 }) } })
end

--- What a station's gun stood on, torn off with some of the station's deck:
--- its top is at y = 0, two units across.
---@return MeshWithMaterial[]
function LandmarkModels.gunFoot()
    local b, t = MeshBuilder.new(), MeshBuilder.new()
    b:addPrism({ 0, -0.45, 0 }, 0.9, { radiusA = 1.25, radiusB = 1.0, sides = 8, axis = "y", ao = 0.85 })
    b:addBeveledBox({ 0.3, -1.05, -0.2 }, { 1.7, 0.16, 1.35 }, 0.06, { yaw = 0.3, ao = 0.7 })
    b:addBeveledBox({ -0.9, -1.2, 0.8 }, { 0.8, 0.10, 0.9 }, 0.04, { yaw = 0.8, roll = 0.35, ao = 0.6 })
    for k = 0, 5 do
        local a = k * pi / 3 + 0.4
        t:addStrut({ cos(a) * 0.8, -1.1, sin(a) * 0.8 }, { cos(a) * 1.1 + 0.2, -1.7 - 0.5 * (k % 3), sin(a) * 1.3 }, 0.07, { sides = 5, ao = 0.6 })
    end
    return MeshBuilder.assemble({
        { mesh = b, material = MeshBuilder.metalMaterial({ 0.40, 0.39, 0.37, 0.80 }, { 0.30, 2.6, 0.5, 0.3 }, "01") },
        { mesh = t, material = MeshBuilder.trimMaterial("03", { 0.20, 0.19, 0.18, 0.7 }) },
    })
end

--- A lump of raw remnant, two units across: dark blades grown out of one
--- another every way, and a violet light deep between them.
---@param rng RNG
---@return MeshWithMaterial[]
function LandmarkModels.slingstone(rng)
    local dark, pale, deep = MeshBuilder.new(), MeshBuilder.new(), MeshBuilder.new()
    ---@param b MeshBuilder
    ---@param way number[] unit
    ---@param from number
    ---@param to number
    ---@param wide number
    local function blade(b, way, from, to, wide)
        -- Six sides, and a point off its middle
        local x, y, z = way[1], way[2], way[3]
        local ax, ay, az = -z, 0, x
        if math.abs(y) > 0.9 then ax, ay, az = 1, 0, 0 end
        local n = sqrt(ax * ax + ay * ay + az * az)
        ax, ay, az = ax / n, ay / n, az / n
        local bx, by, bz = y * az - z * ay, z * ax - x * az, x * ay - y * ax
        local twist, neck = rng:getUniform() * pi, from + (to - from) * rng:getUniformRange(0.62, 0.82)
        ---@param along number
        ---@param r number
        ---@param k number
        ---@return number[]
        local function at(along, r, k)
            local a = twist + k * pi / 3
            local c, s = cos(a) * r, sin(a) * r * 0.62
            return { x * along + ax * c + bx * s, y * along + ay * c + by * s, z * along + az * c + bz * s }
        end
        local tip = at(to, wide * 0.25, rng:getUniform() * 6)
        for k = 0, 5 do
            local ao = 0.65 + 0.30 * (k % 2)
            b:addQuad(at(from, wide * 0.8, k), at(from, wide * 0.8, k + 1), at(neck, wide, k + 1), at(neck, wide, k), ao)
            b:addTri(at(neck, wide, k), at(neck, wide, k + 1), tip, ao)
        end
    end
    local COUNT = 58
    for i = 1, COUNT do
        -- Evenly every way, longer along one line, so that its spin shows
        local y = 1 - 2 * (i - 0.5) / COUNT
        local a, flat = i * 2.39996, sqrt(1 - y * y)
        local way = { cos(a) * flat, y, sin(a) * flat }
        local long = 0.50 + 0.36 * math.abs(way[1]) ^ 1.5 + 0.18 * rng:getUniform()
        blade(i % 7 == 0 and pale or dark, way, 0.08, long, 0.10 + 0.09 * rng:getUniform())
    end
    -- (stone, not plating: it has none of a hull's seams)
    local Materials = require("Shared.Registries.Materials")
    deep:addPrism({ 0, 0, 0 }, 0.62, { radius = 0.30, sides = 9, axis = "y", ao = 1 })
    return MeshBuilder.assemble({
        { mesh = dark, material = Materials.Asteroid:instance() },
        { mesh = pale, material = Materials.Asteroid:instance() },
        { mesh = deep, material = MeshBuilder.emissiveMaterial(0.55, 0.36, 1.0, 1.4) },
    })
end

--- A derelict laboratory, about two units long: a drum with a gallery round
--- it, one wing of panels left of two, and one small window lit.
---@param rng RNG
---@return MeshWithMaterial[]
function LandmarkModels.lab(rng)
    local hull, trim, cell, glass = MeshBuilder.new(), MeshBuilder.new(), MeshBuilder.new(), MeshBuilder.new()
    hull:addPrism({ 0, 0, 0 }, 1.10, { radius = 0.26, sides = 16, axis = "z", ao = 0.88 })
    hull:addPrism({ 0, 0, 0.66 }, 0.22, { radiusA = 0.26, radiusB = 0.15, sides = 16, axis = "z", ao = 0.8 })
    hull:addPrism({ 0, 0, -0.63 }, 0.16, { radiusA = 0.17, radiusB = 0.26, sides = 16, axis = "z", ao = 0.8 })
    hull:addPrism({ 0, 0, -0.86 }, 0.32, { radius = 0.12, sides = 12, axis = "z", ao = 0.75 })
    trim:addHullRibs({ 0, 0, 0 }, { 0.268, 0.268, 0.50 }, 5, { axis = "z", ao = 0.6 })
    -- The gallery, one stretch of it gone
    hull:addTorus({ 0, 0, 0.12 }, 0.56, 0.075, { ringSegs = 28, tubeSegs = 8, axis = "z", arcStart = 0.5, arcEnd = 5.6, ao = 0.85 })
    for k = 0, 3 do
        local a = 0.9 + k * 1.45
        trim:addStrut({ cos(a) * 0.24, sin(a) * 0.24, 0.12 }, { cos(a) * 0.52, sin(a) * 0.52, 0.12 }, 0.032, { sides = 8, ao = 0.7 })
    end
    -- Its wings: one whole but for a few cells, one a stump
    for _, side in ipairs({ -1, 1 }) do
        local cells = side > 0 and 5 or 1
        trim:addStrut({ side * 0.2, 0, -0.30 }, { side * (0.62 + 0.26 * cells), 0, -0.30 }, 0.016, { sides = 6, ao = 0.7 })
        for i = 1, cells do
            for _, row in ipairs({ -1, 1 }) do
                if side < 0 or rng:getUniform() > 0.2 then
                    cell:addBeveledBox({ side * (0.66 + 0.26 * (i - 1) + 0.1), 0.0, -0.30 + row * 0.19 }, { 0.118, 0.008, 0.165 }, 0.004,
                        { roll = side < 0 and 0.5 or 0, ao = 0.8 })
                end
            end
        end
    end
    -- Aerials
    trim:addStrut({ 0, 0.25, 0.30 }, { 0.05, 0.74, 0.36 }, 0.010, { sides = 5, ao = 0.8 })
    trim:addStrut({ 0.08, 0.24, 0.24 }, { 0.20, 0.48, 0.20 }, 0.008, { sides = 5, ao = 0.8 })
    trim:addDish({ 0, 0.36, -0.86 }, 0.17, 0.12, { sides = 18, axis = "y", ao = 0.85 })
    trim:addStrut({ 0, 0.1, -0.86 }, { 0, 0.36, -0.86 }, 0.018, { sides = 6, ao = 0.7 })
    glass:addBox({ 0.262, 0.02, 0.34 }, { 0.006, 0.030, 0.055 })
    glass:addBox({ -0.262, 0.02, 0.34 }, { 0.006, 0.030, 0.055 })
    return MeshBuilder.assemble({
        { mesh = hull, material = MeshBuilder.metalMaterial({ 0.66, 0.66, 0.62, 0.80 }, { 0.34, 2.6, 0.5, 0.3 }, "02_gray") },
        { mesh = trim, material = MeshBuilder.trimMaterial("03", { 0.24, 0.23, 0.22, 0.7 }) },
        { mesh = cell, material = MeshBuilder.trimMaterial("03", { 0.07, 0.09, 0.17, 0.95 }) },
        { mesh = glass, material = MeshBuilder.emissiveMaterial(0.45, 0.80, 1.0, 2.2), lod = false },
    })
end

return LandmarkModels
