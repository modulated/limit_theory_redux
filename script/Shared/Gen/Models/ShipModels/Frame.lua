--- Procedural hull geometry DSL (`Frame`) and shared ship model types.

---@class (exact) ShipDims
---@field length number
---@field beam number
---@field height number

---@class (exact) ShipEngineSpec
---@field x number
---@field y number
---@field z number
---@field radius number
---@field plume? string
---@field jetLength? number
---@field skirt? number

-- All profiles are in fractions of the hull's half-extents. Only armor and
-- load-bearing members go in hull (the collision and weapon seating mesh).
--- What opens on a ship: how to draw it, and where the ships under it stand.
---@class (exact) ShipDoorPlan
---@field emit fun(mesh: MeshBuilder, open: number) 0 shut, 1 open
---@field bays number[][] the foot of each hangar, in the model's own units

---@class (exact) ShipDoors
---@field steps integer how many steps they take to open
---@field bays number[][]
---@field at fun(self: ShipDoors, step: integer): MeshWithMaterial the doors at a step, 0 (shut) to `steps`

---@class (exact) ShipModelFrame
---@field __index ShipModelFrame
---@field driveStyle string
---@field hull MeshBuilder
---@field glow MeshBuilder
---@field trim MeshBuilder
---@field engines ShipEngineSpec[]
---@field b number
---@field h number
---@field l number
---@field variant number
---@field doors ShipDoorPlan|nil
---@field flank fun(rows: number[][], z: number): number
local Frame = {}
Frame.__index = Frame

---@param x number
---@param y number
---@param z number
---@return number[]
function Frame:point(x, y, z)
    return { self.b * x, self.h * y, self.l * z }
end

-- Stations: distance along the keel, half-width, half-height, elevation,
-- lateral offset. For wings the station runs outboard, width becomes half
-- chord and the final offset is the sweep (+ aft).
---@param mesh MeshBuilder
---@param rows number[][]
---@param paired boolean|nil
---@param wing boolean|nil
function Frame:profile(mesh, rows, paired, wing)
    ---@type { z: number, x: number, y: number, yOff: number, xOff: number, topW: number, botW: number }[]
    local stations = {}
    for i, row in ipairs(rows) do
        stations[i] = {
            z = row[1] * (wing and self.b or self.l),
            x = row[2] * (wing and self.l or self.b),
            y = row[3] * self.h,
            yOff = (row[4] or 0) * self.h,
            xOff = (row[5] or 0) * (wing and -self.l or self.b),
            topW = wing and 0.73 or 0.63,
            botW = wing and 0.70 or 0.56,
        }
    end
    mesh:addChinedLoft(stations, {
        axis = wing and "x" or "z", panelUV = true, mirror = paired, ao = mesh == self.trim and 0.62 or 0.94,
    })
end

---@param mesh MeshBuilder
---@param rows number[][]
function Frame:wing(mesh, rows)
    self:profile(mesh, rows, true, true)
end

---@param mesh MeshBuilder
---@param x number
---@param y number
---@param z number
---@param w number
---@param h number
---@param l number
---@param paired boolean|nil
function Frame:box(mesh, x, y, z, w, h, l, paired)
    mesh:addBox(self:point(x, y, z), self:point(w, h, l), {
        mirror = paired, ao = mesh == self.trim and 0.60 or 0.90,
    })
end

---@param a number[]
---@param b number[]
---@param radius number
function Frame:brace(a, b, radius)
    self.trim:addStrut(self:point(unpack(a)), self:point(unpack(b)), radius * self.h,
        { mirror = true, sides = 6, ao = 0.73 })
end

-- Heat exchangers set into a dark bed with crosswise vanes.
---@param x number
---@param y number
---@param z number
---@param width number
---@param length number
---@param count integer
function Frame:vent(x, y, z, width, length, count)
    self:box(self.trim, x, y, z, width, 0.035, length, x > 0)
    for i = 1, count do
        self.trim:addBox(self:point(x, y + 0.046, z + length * ((2 * i - 1) / count - 1)),
            self:point(width * 0.92, 0.027, length * 0.45 / count),
            { mirror = x > 0, pitch = -0.38, ao = 0.98 })
    end
end

-- Drive sections run from the mounting flange around the lip and back
-- down the inside wall. Each pair is { axial position, radius } in nozzle
-- radii. The luminous throat sits behind the rim rather than on its face.
-- Every nozzle is round, like the jet it shapes (`width` and `height` would
-- stretch one, in nozzle radii).
local drives = {
    vector = {
        shape = { { -1.65, 1.06 }, { -1.25, 1.14 }, { -0.31, 0.89 }, { 0, 0.94 },
            { 0, 0.83 }, { -0.31, 0.69 }, { -0.48, 0.67 } },
        petals = 8, vanes = 4, hub = 0.30, plume = "fusion", length = 0.78,
    },
    blade = {
        shape = { { -1.60, 0.85 }, { -0.54, 1.13 }, { 0, 1 }, { 0, 0.88 }, { -0.35, 0.78 } },
        plume = "ion", length = 0.91,
    },
    turbine = {
        shape = { { -1.96, 1.02 }, { -1.71, 1.17 }, { -0.62, 1.17 }, { -0.49, 1.04 },
            { -0.19, 1.04 }, { -0.13, 1.12 }, { 0, 1.09 }, { 0, 0.92 }, { -0.41, 0.79 } },
        petals = 8, vanes = 8, hub = 0.37, plume = "fusion", length = 0.86,
    },
    bell = {
        shape = { { -1.64, 1.06 }, { -1.32, 0.96 }, { -1.18, 0.68 }, { -0.87, 0.66 },
            { -0.51, 0.77 }, { -0.10, 1.04 }, { 0, 1.05 }, { 0, 0.92 },
            { -0.46, 0.67 }, { -0.85, 0.55 } },
        petals = 8, plume = "chemical", length = 0.52,
    },
    impeller = {
        shape = { { -1.52, 0.83 }, { -1.10, 1.07 }, { -0.29, 1.06 },
            { 0, 0.90 }, { 0, 0.76 }, { -0.28, 0.69 } },
        vanes = 6, hub = 0.28, plume = "pulse", length = 0.57,
    },
    torch = {
        shape = { { -1.65, 1.16 }, { -1.21, 1.05 }, { -0.92, 0.81 },
            { 0, 1.04 }, { 0, 0.91 }, { -0.44, 0.72 } },
        petals = 6, vanes = 3, hub = 0.23, plume = "afterburner", length = 0.64,
    },
    -- The capitals' drives: stepped shrouds, and an iris of short leaves
    -- opening inside the long ones
    crown = {
        shape = { { -1.90, 1.00 }, { -1.62, 1.16 }, { -1.02, 1.16 }, { -0.94, 1.06 },
            { -0.40, 1.02 }, { -0.32, 1.10 }, { 0, 1.05 }, { 0, 0.88 }, { -0.40, 0.76 } },
        petals = 8, vanes = 6, hub = 0.31, plume = "ion", length = 0.98, leaves = 12, reach = 0.66, iris = true,
    },
    siege = {
        shape = { { -1.96, 1.02 }, { -1.71, 1.17 }, { -0.62, 1.17 }, { -0.49, 1.04 },
            { -0.19, 1.04 }, { -0.13, 1.12 }, { 0, 1.09 }, { 0, 0.90 }, { -0.41, 0.77 } },
        petals = 8, vanes = 8, hub = 0.37, plume = "fusion", length = 0.90, leaves = 12, reach = 0.56, iris = true,
    },
    coilring = {
        shape = { { -1.70, 0.86 }, { -1.36, 1.08 }, { -1.02, 1.08 }, { -0.94, 0.96 }, { -0.74, 0.96 }, { -0.66, 1.08 },
            { -0.29, 1.08 }, { 0, 0.94 }, { 0, 0.78 }, { -0.30, 0.70 } },
        vanes = 6, hub = 0.28, plume = "pulse", length = 0.66, leaves = 10, reach = 0.60, iris = true,
    },
}

-- Moving leaves overlap the fixed rim. Encode an outward direction and
-- hinge distance per vertex for wvp_drive; no per-frame mesh rebuilds.
---@param mesh MeshBuilder
---@param cx number
---@param cy number
---@param cz number
---@param rx number
---@param ry number
---@param r number
---@param outer number
---@param count integer
---@param reach number
---@param turn? number how far round the row is set, in leaves
local function nozzlePetals(mesh, cx, cy, cz, rx, ry, r, outer, count, reach, turn)
    local step = 2 * math.pi / count
    local arm = math.min(0.95, reach * r)
    for i = 0, count - 1 do
        local angle = (i + 0.5 + (turn or 0)) * step
        local direction = math.atan2(rx * math.sin(angle), ry * math.cos(angle))
        local slot = math.floor(direction * 96 / (2 * math.pi) + 0.5) % 96
        local phi = slot * 2 * math.pi / 96
        local base, tip = 8 + slot, 8 + slot + arm
        ---@param side number
        ---@param inner? boolean
        ---@param endPoint? boolean
        ---@return number[]
        local function corner(side, inner, endPoint)
            local a = angle + side * step * (endPoint and 0.391 or 0.478)
            local distance = endPoint and arm or 0
            local size = outer + (inner and -0.044 or 0.048)
            return {
                cx + rx * size * math.cos(a) - distance * math.sin(0.28) * math.cos(phi),
                cy + ry * size * math.sin(a) - distance * math.sin(0.28) * math.sin(phi),
                cz - 0.055 * r + distance * math.cos(0.28),
            }
        end
        local a, b = corner(-1), corner(1)
        local c, d = corner(1, false, true), corner(-1, false, true)
        local e, f = corner(-1, true), corner(1, true)
        local g, h = corner(1, true, true), corner(-1, true, true)
        mesh:addQuad(a, b, c, d, 0.78, { base, base, tip, tip })
        mesh:addQuad(f, e, h, g, 0.40, { base, base, tip, tip })
        mesh:addQuad(d, c, g, h, 1.00, { tip, tip, tip, tip })
        mesh:addQuad(a, d, h, e, 0.59, { base, tip, tip, base })
        mesh:addQuad(c, b, f, g, 0.59, { tip, base, base, tip })
    end
end

---@param x number
---@param y number
---@param lip number
---@param radius number
---@param style string|nil
function Frame:drive(x, y, lip, radius, style)
    local cx, cy, cz = unpack(self:point(x, y, lip))
    local r = radius * self.h
    local paired = x > 0
    style = style or self.driveStyle
    local design = drives[style]
    local rx, ry = (design.width or 1) * r, (design.height or 1) * r
    local sides = 24
    ---@param i number
    ---@param z number
    ---@param size number
    ---@return number[]
    local function point(i, z, size)
        local angle = i * math.pi * 2 / sides
        return { cx + math.cos(angle) * rx * size, cy + math.sin(angle) * ry * size, cz + z * r }
    end

    -- The second texture coordinate carries the metal finish on these
    -- surfaces (metal.glsl). Keep the assembly in the existing trim batch.
    ---@param mesh MeshBuilder
    ---@param z1 number
    ---@param a number
    ---@param z2 number
    ---@param b number
    ---@param ao number
    ---@param startFinish number
    ---@param endFinish number
    ---@param segments integer|nil
    local function strip(mesh, z1, a, z2, b, ao, startFinish, endFinish, segments)
        local first, second = point(0, z1, a), point(0, z2, b)
        local finish = { startFinish, startFinish, endFinish, endFinish }
        local period = segments and sides / segments
        for i = 1, sides do
            local nextA, nextB = point(i, z1, a), point(i, z2, b)
            if not period or i % period ~= 0 then
                mesh:addQuadSym(first, nextA, nextB, second, ao, paired, finish)
            end
            first, second = nextA, nextB
        end
    end

    local shape = design.shape
    local root = -math.max(2.7, 0.34 * self.l / r)
    strip(self.trim, root, 0.91, shape[1][1], shape[1][2], 0.62, 2, 2.32)
    ---@type number, number
    local mouth, rim
    for i = 2, #shape do
        local a, b = shape[i - 1], shape[i]
        if b[1] < a[1] then
            -- A flared liner with a silver leading edge and a dark throat.
            strip(self.trim, a[1], a[2], b[1], b[2], 0.87, 4 - a[1], 4 - b[1])
        elseif b[1] == a[1] then
            mouth = b[2]
            rim = a[2]
            strip(self.trim, a[1], a[2], b[1], b[2], 0.98, 2.47, 3)
        else
            strip(self.trim, a[1], a[2], b[1], b[2], 0.74, 2.46, 2.12)
        end
    end

    local leaves = design.leaves or style == "turbine" and 12 or design.petals or 8
    local reach = design.reach or style == "blade" and 0.30 or style == "bell" and 0.41 or 0.56
    nozzlePetals(self.trim, cx, cy, cz, rx, ry, r, rim, leaves, reach)
    if paired then nozzlePetals(self.trim, -cx, cy, cz, rx, ry, r, rim, leaves, reach) end
    if design.iris then -- set half a leaf round, so each covers a gap in the outer row
        nozzlePetals(self.trim, cx, cy, cz, rx, ry, r, mouth + 0.07, leaves, reach * 0.62, 0.5)
        if paired then nozzlePetals(self.trim, -cx, cy, cz, rx, ry, r, mouth + 0.07, leaves, reach * 0.62, 0.5) end
    end

    -- Clamp the actuator pack to the feed duct with a raised retaining
    -- collar. The stepped shoulder is visible even on unshrouded engines.
    local flange, outer = shape[1][1], shape[1][2]
    strip(self.trim, flange - 0.30, 0.95, flange - 0.23, outer + 0.105, 0.93, 2.09, 2.76)
    strip(self.trim, flange - 0.23, outer + 0.105, flange - 0.08, outer + 0.105, 0.98, 2.58, 2.39)
    strip(self.trim, flange - 0.08, outer + 0.105, flange, outer, 1, 2.93, 2.22)

    -- Overlapping shrouds leave gaps for the actuator rods. Keep the
    -- actuators on the outside of the nozzle, clear of the exhaust.
    if design.petals then
        local a, b = shape[2], shape[3]
        if style == "bell" then a, b = shape[4], shape[6] end
        strip(self.trim, a[1] - 0.065, a[2] * 0.96, a[1], a[2] + 0.085, 0.89, 2.21, 2.82, design.petals)
        strip(self.trim, a[1], a[2] + 0.085, b[1], b[2] + 0.05, 0.98, 2.45, 2.84, design.petals)
        strip(self.trim, b[1], b[2] + 0.05, b[1], b[2], 1, 3, 2.34, design.petals)
        local step = sides / design.petals
        for i = step, sides, step * 2 do
            local u = i - 0.5
            self.trim:addStrut(point(u, a[1] - 0.16, a[2] - 0.08), point(u, a[1], a[2] + 0.08),
                0.093 * r, { sides = 6, mirror = paired })
            self.trim:addStrut(point(u, a[1], a[2] + 0.08), point(u, b[1], b[2]),
                0.054 * r, { sides = 5, ao = 1, mirror = paired, caps = false })
        end
    end

    -- A shadowed combustion chamber behind a narrow, interrupted arc of
    -- light. Never cover the mouth with an emissive cap, even on the small
    -- auxiliary drives. The plume has its own throttle-dependent glow.
    local throat = shape[#shape]
    local depth, bore = -0.88, throat[2] * 0.86
    strip(self.trim, throat[1], throat[2], depth, bore, 0.65, 4.71, 5)
    local hub = design.hub or 0.13
    strip(self.trim, depth, bore, depth - 0.17, hub, 0.38, 2.52, 2)
    -- Leave depth clearance for the heat ripple, including on tiny hulls.
    -- The slots carry the nozzle radius for wvp_drive at a quarter scale,
    -- so that a tall capital hull (r of 2 or more) stays below the petals'
    -- range, which starts at 8.
    local slot = 6 + math.min(r * 0.25, 1.9)
    strip(self.glow, depth + 0.074, bore - 0.021, depth + 0.044, bore - 0.105,
        1, slot, slot, design.vanes or 6)

    if design.vanes then
        -- Swept stator blades connect the liner to a projecting, stepped
        -- centerbody. The exposed edge and the pitched face catch different
        -- light as the camera moves around the engine.
        local tip = style == "impeller" and 0.14 or style == "vector" and -0.22 or -0.04
        local sweep = style == "vector" and 0 or style == "impeller" and -1.7 or 1.25
        for i = 0, sides - 1, sides / design.vanes do
            local u = i + sweep
            local a, b = point(i, -0.49, hub * 0.93), point(u, -0.18, mouth)
            local c, d = point(u + 0.46, -0.18, mouth), point(i + 0.55, -0.49, hub * 0.93)
            local e, g = point(i + 1, depth, hub * 0.95), point(u + 1.1, depth, bore)
            self.trim:addQuadSym(a, b, c, d, 0.98, paired, { 2.48, 3, 3, 2.48 })
            self.trim:addQuadSym(d, c, g, e, 0.86, paired, { 2.68, 2.75, 2, 2 })
            self.trim:addQuadSym(a, e, g, b, 0.59, paired)
        end
        strip(self.trim, depth - 0.17, hub, -0.44, hub, 0.76, 2.16, 2.77)
        strip(self.trim, -0.44, hub, tip, hub * 0.52, 0.98, 2.36, 2.92)
        strip(self.trim, tip, hub * 0.52, tip - 0.12, hub * 0.31, 0.62, 2.74, 2)
        hub = hub * 0.31
        depth = tip - 0.12
    else
        if style == "blade" then
            -- Parallel guide fins divide the ion aperture. They stop short
            -- of the round liner.
            for _, sign in ipairs({ -1, 1 }) do
                self.trim:addBox({ cx + sign * rx * 0.29, cy, cz - r * 0.46 },
                    { rx * 0.028, ry * 0.70, r * 0.41 }, { mirror = paired, ao = 0.94 })
            end
        else
            -- Regenerative cooling grooves along the bell interior.
            strip(self.trim, -0.095, mouth - 0.084, -0.42, 0.65, 0.91, 2.75, 2.24, 8)
        end
        depth = depth - 0.17
    end
    self.trim:addPrism({ cx, cy, cz + r * (depth - 0.03) }, r * 0.06,
        { rxA = rx * hub, ryA = ry * hub, sides = 12, capA = false, mirror = paired, ao = 0.22 })

    -- The plume system uses the opposite Z convention.
    ---@param px number
    ---@return ShipEngineSpec
    local function engine(px)
        return { x = px, y = cy, z = -cz, radius = r * 0.92, plume = design.plume,
            jetLength = design.length, skirt = reach * 0.70 }
    end
    self.engines[#self.engines + 1] = engine(cx)
    if paired then self.engines[#self.engines + 1] = engine(-cx) end
end

-- Aft pump housing and return lines between paired thrusters. Each pipe
-- terminates inside a feed duct, well ahead of the converging section.
---@param z number
---@param x number
---@param y number
---@param ductZ number
function Frame:manifold(z, x, y, ductZ)
    self.hull:addBeveledBox(self:point(0, 0, z), self:point(0.175, 0.29, 0.052),
        self.h * 0.061, { aftScale = 0.86 })
    self:box(self.trim, 0, 0, z + 0.051, 0.106, 0.204, 0.017)
    for i = -2, 2 do
        self.hull:addBox(self:point(0, i * 0.073, z + 0.072), self:point(0.099, 0.015, 0.017),
            { pitch = -0.42, ao = 0.76 })
    end
    for _, sign in ipairs({ -1, 1 }) do
        local bend = { x * 0.60, sign * 0.141, z + 0.045 }
        ---@param a number[]
        ---@param b number[]
        ---@param thickness number
        local function pipe(a, b, thickness)
            self.hull:addStrut(self:point(unpack(a)), self:point(unpack(b)), thickness * self.h,
                { mirror = true, sides = 7, ao = 0.82 })
        end
        pipe({ 0.123, sign * 0.141, z + 0.027 }, bend, 0.042)
        pipe(bend, { x, y * sign, ductZ }, 0.042)
        self.trim:addPrism(self:point(unpack(bend)), self.h * 0.112,
            { axis = "x", radius = self.h * 0.065, sides = 8, mirror = true })
    end
end


-- Stepped bridge with a narrow ribbon of windows under the brow.
---@param y number
---@param z number
---@param width number
---@param offset number|nil
function Frame:bridge(y, z, width, offset)
    local x = offset or 0
    self:profile(self.hull, {
        { z - 0.22, width * 0.48, 0.09, y - 0.14, x },
        { z - 0.06, width, 0.16, y - 0.03, x },
        { z + 0.10, width * 0.82, 0.19, y, x },
        { z + 0.23, width * 0.45, 0.10, y - 0.12, x },
    })
    self:box(self.trim, x, y + 0.14, z, width * 0.86, 0.062, 0.088)
    for i = -3, 3 do
        local pane = i == 0 and 0.103 or 0.071
        self:box(self.glow, x + i * width * 0.22, y + 0.156, z - 0.09, width * pane, 0.014, 0.005)
    end
    -- Sloped armored visor with a clear sight line below the overhang.
    self:profile(self.hull, {
        { z - 0.109, width * 0.79, 0.016, y + 0.204, x },
        { z - 0.055, width * 0.92, 0.047, y + 0.219, x },
        { z + 0.058, width * 0.61, 0.054, y + 0.196, x },
        { z + 0.135, width * 0.32, 0.066, y + 0.074, x },
    })
    self.trim:addSensorMast(self:point(x, y + 0.22, z + 0.032), self.h * (0.30 + self.variant * 0.15),
        self.h * 0.033)
end

-- A framed, low-slung canopy. Only the wraparound sight line is luminous.
---@param y number
---@param z number
function Frame:canopy(y, z)
    self:profile(self.trim, {
        { z - 0.29, 0.063, 0.04, y - 0.10 }, { z - 0.09, 0.165, 0.14, y + 0.07 },
        { z + 0.09, 0.17, 0.17, y + 0.08 }, { z + 0.28, 0.10, 0.08, y - 0.06 },
    })
    self:profile(self.glow, {
        { z - 0.235, 0.082, 0.018, y + 0.022 }, { z - 0.09, 0.168, 0.042, y + 0.103 },
        { z + 0.045, 0.173, 0.024, y + 0.11 },
    })
    self:profile(self.hull, {
        { z - 0.07, 0.092, 0.035, y + 0.19 }, { z + 0.09, 0.115, 0.063, y + 0.22 },
        { z + 0.36, 0.064, 0.071, y - 0.05 },
    })
end

-- A part turned on a lathe round the line of flight: rows of distance along
-- the keel and radius (in half-heights). Rows running aft face outward, rows
-- running forward face inward, so one list can go up the inside of an open
-- bell, over its lip and back down the outside.
---@param mesh MeshBuilder
---@param x number
---@param y number
---@param rows number[][]
---@param sides integer
function Frame:lathe(mesh, x, y, rows, sides)
    ---@param row number[]
    ---@param i integer
    ---@return number[]
    local function at(row, i)
        local a = i * 2 * math.pi / sides
        local r = row[2] * self.h
        return { self.b * x + math.cos(a) * r, self.h * y + math.sin(a) * r, self.l * row[1] }
    end
    for k = 2, #rows do
        local a, b = rows[k - 1], rows[k]
        for i = 0, sides - 1 do
            mesh:addQuadSym(at(a, i), at(a, i + 1), at(b, i + 1), at(b, i), b[1] < a[1] and 0.62 or 0.9, x > 0)
        end
    end
end

-- A pipe bent smoothly through `points`, both sides of the ship unless
-- `single`, with a clamp where it passes each one between its ends. The
-- radius runs from `radius` to `last` (in half-heights).
---@param mesh MeshBuilder
---@param points number[][]
---@param radius number
---@param last number
---@param single boolean|nil
function Frame:conduit(mesh, points, radius, last, single)
    local steps = 5
    local n = #points - 1
    ---@type number[]
    local from = points[1]
    for k = 1, n do
        local p0, p1, p2, p3 = points[math.max(1, k - 1)], points[k], points[k + 1], points[math.min(n + 1, k + 2)]
        for i = 1, steps do
            local t = i / steps
            ---@type number[]
            local to = {}
            for axis = 1, 3 do -- Catmull-Rom
                local a, b, c, d = p0[axis], p1[axis], p2[axis], p3[axis]
                to[axis] = 0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t
                    + (3 * b - a - 3 * c + d) * t * t * t)
            end
            local size = radius + (last - radius) * (k - 1 + t) / n
            mesh:addStrut(self:point(unpack(from)), self:point(unpack(to)), size * self.h,
                { mirror = not single, sides = 8, ao = 0.86,
                    caps = (k == 1 and i == 1) or (k == n and i == steps) })
            if i == 1 and k > 1 then
                self.trim:addStrut(self:point(unpack(from)), self:point(unpack(to)), size * 1.3 * self.h,
                    { mirror = not single, sides = 8, ao = 0.7 })
            end
            from = to
        end
    end
end

-- A part turned on a lathe round the line from `a` to `b`: rows of distance
-- along it (0 to 1) and radius (in half-heights). Never let a row run
-- straight back over the one before it by more than the wall it makes.
---@param mesh MeshBuilder
---@param a number[]
---@param b number[]
---@param rows number[][]
---@param sides integer
---@param single boolean|nil
---@param finish number|nil
function Frame:turned(mesh, a, b, rows, sides, single, finish)
    local p, q = self:point(unpack(a)), self:point(unpack(b))
    local dx, dy, dz = q[1] - p[1], q[2] - p[2], q[3] - p[3]
    local long = math.sqrt(dx * dx + dy * dy + dz * dz)
    local wx, wy, wz = dx / long, dy / long, dz / long
    -- u is square to the line, and v to both
    ---@type number, number, number
    local ux, uy, uz = wz, 0, -wx
    if math.abs(wy) > 0.92 then ux, uy, uz = 0, -wz, wy end
    local size = math.sqrt(ux * ux + uy * uy + uz * uz)
    ux, uy, uz = ux / size, uy / size, uz / size
    local vx, vy, vz = wy * uz - wz * uy, wz * ux - wx * uz, wx * uy - wy * ux
    ---@type number[][][]
    local sections = {}
    for i, row in ipairs(rows) do
        local t, r = row[1], row[2] * self.h
        sections[i] = { { p[1] + dx * t, p[2] + dy * t, p[3] + dz * t },
            { ux * r, uy * r, uz * r }, { vx * r, vy * r, vz * r } }
    end
    mesh:addSkin(sections, sides, { mirror = not single, finish = finish })
end

-- A shroud over the duct that feeds a drive: a stepped collar, and cooling
-- fins standing on it. Takes the drive's own place and radius.
---@param x number
---@param y number
---@param lip number
---@param radius number
function Frame:cowl(x, y, lip, radius)
    local k = radius * self.h / self.l
    self:lathe(self.hull, x, y, {
        { lip - 5.0 * k, radius * 0.90 }, { lip - 4.7 * k, radius * 1.10 }, { lip - 3.7 * k, radius * 1.15 },
        { lip - 3.64 * k, radius * 1.05 }, { lip - 3.46 * k, radius * 1.05 }, { lip - 3.40 * k, radius * 1.15 },
        { lip - 2.60 * k, radius * 1.10 }, { lip - 2.50 * k, radius * 0.90 },
    }, 24)
    local cx, cy = self.b * x, self.h * y
    for i = 0, 7 do
        local a = (i + 0.5) * math.pi / 4
        local c, s = math.cos(a) * radius * self.h * 1.13, math.sin(a) * radius * self.h * 1.13
        self.trim:addStrut({ cx + c, cy + s, (lip - 4.6 * k) * self.l }, { cx + c, cy + s, (lip - 2.7 * k) * self.l },
            radius * self.h * 0.055, { mirror = x > 0, sides = 5, ao = 0.8 })
    end
end

-- A number from 0 to 1 that is always the same for the same `n`.
---@param n number
---@return number
local function chance(n)
    local s = math.sin(n * 127.1 + 311.7) * 43758.5453
    return s - math.floor(s)
end

---@alias ShipFace fun(u: number, v: number, out: number): number[]

-- A flat face to put things on: `u` runs from `a` to `b`, `v` from `a` to
-- `d`, and `out` stands off it (in half-heights). Corners run
-- counter-clockwise as seen from outside.
---@param a number[]
---@param b number[]
---@param c number[]
---@param d number[]
---@return ShipFace
function Frame:face(a, b, c, d)
    local p, q, r, s = self:point(unpack(a)), self:point(unpack(b)), self:point(unpack(c)), self:point(unpack(d))
    local ux, uy, uz = q[1] - p[1], q[2] - p[2], q[3] - p[3]
    local vx, vy, vz = s[1] - p[1], s[2] - p[2], s[3] - p[3]
    local nx, ny, nz = uy * vz - uz * vy, uz * vx - ux * vz, ux * vy - uy * vx
    local size = self.h / math.max(1e-9, math.sqrt(nx * nx + ny * ny + nz * nz))
    nx, ny, nz = nx * size, ny * size, nz * size
    ---@param u number
    ---@param v number
    ---@param out number
    ---@return number[]
    return function(u, v, out)
        local w1, w2, w3, w4 = (1 - u) * (1 - v), u * (1 - v), u * v, (1 - u) * v
        return {
            p[1] * w1 + q[1] * w2 + r[1] * w3 + s[1] * w4 + nx * out,
            p[2] * w1 + q[2] * w2 + r[2] * w3 + s[2] * w4 + ny * out,
            p[3] * w1 + q[3] * w2 + r[3] * w3 + s[3] * w4 + nz * out,
        }
    end
end

-- Armour drawn over stations along the keel, both sides at once. Each row
-- is a distance along the keel, then the points of the starboard half from
-- the top round to the bottom, as x, y pairs. Where the first point is off
-- the centreline the halves stand apart, each with its own inner wall.
---@param mesh MeshBuilder
---@param rows number[][]
---@param ao number|nil
function Frame:shell(mesh, rows, ao)
    ao = ao or 0.92
    local count = math.floor((#rows[1] - 1) / 2)
    ---@param row number[]
    ---@param i integer
    ---@return number[]
    local function at(row, i) return self:point(row[2 * i], row[2 * i + 1], row[1]) end
    for k = 2, #rows do
        local a, b = rows[k - 1], rows[k]
        for i = 1, count do
            local j = i % count + 1
            if j > 1 or a[2] > 1e-6 or b[2] > 1e-6 then
                mesh:addQuadSym(at(a, i), at(b, i), at(b, j), at(a, j), ao, true)
            end
        end
    end
    for _, side in ipairs({ 1, #rows }) do
        local row = rows[side]
        local x, y = 0, 0
        for i = 1, count do x, y = x + row[2 * i] / count, y + row[2 * i + 1] / count end
        local middle = self:point(x, y, row[1])
        for i = 1, count do
            local a, b = at(row, i), at(row, i % count + 1)
            if side == 1 then
                mesh:addTriSym(middle, a, b, ao * 0.9, true)
            else
                mesh:addTriSym(middle, b, a, ao * 0.9, true)
            end
        end
    end
end

-- The face of a shell between two of its rows and two of its points.
---@param rows number[][]
---@param k integer
---@param i integer
---@return ShipFace
function Frame:plate(rows, k, i)
    local a, b = rows[k], rows[k + 1]
    ---@param row number[]
    ---@param n integer
    ---@return number[]
    local function at(row, n) return { row[2 * n], row[2 * n + 1], row[1] } end
    return self:face(at(a, i), at(b, i), at(b, i + 1), at(a, i + 1))
end

-- A block standing on a face, narrower at its top.
---@param mesh MeshBuilder
---@param face ShipFace
---@param box number[] u, v, half its length, half its width, height
---@param taper number|nil
---@param single boolean|nil
function Frame:block(mesh, face, box, taper, single)
    local u, v, du, dv, out = unpack(box)
    local t = taper or 0.86
    ---@param su number
    ---@param sv number
    ---@return number[], number[]
    local function corner(su, sv)
        return face(u + su * du, v + sv * dv, -0.01), face(u + su * du * t, v + sv * dv * t, out)
    end
    local a, e = corner(-1, -1)
    local b, g = corner(1, -1)
    local c, h = corner(1, 1)
    local d, i = corner(-1, 1)
    mesh:addQuadSym(e, g, h, i, 0.92, not single)
    mesh:addQuadSym(a, b, g, e, 0.62, not single)
    mesh:addQuadSym(b, c, h, g, 0.62, not single)
    mesh:addQuadSym(c, d, i, h, 0.62, not single)
    mesh:addQuadSym(d, a, e, i, 0.62, not single)
end

-- Machinery scattered over a face: housings, ducts and hatches of all
-- sizes, always in the same places.
---@param face ShipFace
---@param count integer
---@param seed number
---@param size number[] half the most length and width, and the most height
---@param single boolean|nil
function Frame:clutter(face, count, seed, size, single)
    for i = 1, count do
        local n = seed * 17.3 + i * 3.7
        local grow = 0.30 + 0.70 * chance(n + 0.3) ^ 2
        local long = chance(n + 0.5) > 0.72
        local du = size[1] * grow * (long and 1.8 or 0.8)
        local dv = size[2] * grow * (long and 0.35 or 0.9)
        local u, v = du + chance(n) * (1 - 2 * du), dv + chance(n + 0.1) * (1 - 2 * dv)
        self:block(self.trim, face, { u, v, du, dv, size[3] * (0.35 + 0.65 * chance(n + 0.7)) }, 0.88, single)
    end
end

-- Lit windows in rows over a face, some decks dark, no two alike. Each is
-- far smaller than anything else on the ship: they are what gives away how
-- big it is.
---@param face ShipFace
---@param across integer
---@param decks integer
---@param seed number
---@param size number[] half the width and height of one, as shares of the face
---@param lit number|nil
---@param single boolean|nil
function Frame:windows(face, across, decks, seed, size, lit, single)
    lit = lit or 0.55
    for deck = 1, decks do
        local v = (deck - 0.5) / decks
        for i = 1, across do
            local n = seed * 31.7 + deck * 57.0 + i
            -- (whole stretches of a deck are awake or asleep together)
            local watch = chance(seed + deck * 7.1 + math.floor(i / 5) * 1.9)
            if chance(n) < lit * (watch > 0.45 and 1.35 or 0.35) then
                local u = (i - 0.5) / across
                local w = size[1] * (chance(n + 0.4) > 0.8 and 2.2 or 1)
                self.glow:addQuadSym(face(u - w, v - size[2], 0.006), face(u + w, v - size[2], 0.006),
                    face(u + w, v + size[2], 0.006), face(u - w, v + size[2], 0.006), 1, not single)
            end
        end
    end
end

-- A side of a profile between two of its rows, from the top edge to the
-- chine, or from the chine down to the bottom edge if `lower`.
---@param rows number[][]
---@param k integer
---@param lower boolean|nil
---@return ShipFace
function Frame:cheek(rows, k, lower)
    ---@param row number[]
    ---@param bottom boolean
    ---@return number[]
    local function at(row, bottom)
        local x, w, h, y = row[5] or 0, row[2], row[3], row[4] or 0
        if lower then
            if bottom then return { x + w * 0.56, y - h, row[1] } end
            return { x + w * 0.96, y - h * 0.25, row[1] }
        end
        if bottom then return { x + w, y + h * 0.15, row[1] } end
        return { x + w * 0.63, y + h, row[1] }
    end
    local a, b = rows[k], rows[k + 1]
    return self:face(at(a, false), at(b, false), at(b, true), at(a, true))
end

-- Decks of windows and scattered machinery over a face, each the same size
-- whatever the face's, so that it is the ship that looks big.
---@param face ShipFace
---@param seed number
---@param lit number|nil
---@param single boolean|nil
function Frame:inhabit(face, seed, lit, single)
    ---@param a number[]
    ---@param b number[]
    ---@return number
    local function apart(a, b) return math.sqrt((a[1] - b[1]) ^ 2 + (a[2] - b[2]) ^ 2 + (a[3] - b[3]) ^ 2) end
    local wide = apart(face(0, 0.5, 0), face(1, 0.5, 0))
    local tall = apart(face(0.5, 0, 0), face(0.5, 1, 0))
    self:windows(face, math.floor(wide / 0.045) + 1, math.floor(tall / 0.085 + 0.5) + 1, seed,
        { 0.0085 / wide, 0.0055 / tall }, lit or 0.38, single)
    self:clutter(face, math.floor(wide * tall * 7) + 2, seed + 0.5, { math.min(0.3, 0.10 / wide), math.min(0.3, 0.075 / tall), 0.016 }, single)
end

-- How far out the side of a profile is at `z` along the keel.
---@param rows number[][]
---@param z number
---@return number
function Frame.flank(rows, z)
    for i = 2, #rows do
        local a, b = rows[i - 1], rows[i]
        if z <= b[1] or i == #rows then
            local t = math.max(0, math.min(1, (z - a[1]) / (b[1] - a[1])))
            return a[2] + (a[5] or 0) + (b[2] + (b[5] or 0) - a[2] - (a[5] or 0)) * t
        end
    end
    return rows[1][2]
end

-- Lit ports along both flanks of a profile, each standing just proud of it.
---@param rows number[][]
---@param y number
---@param first number
---@param last number
---@param count integer
---@param height number
function Frame:ports(rows, y, first, last, count, height)
    local pitch = (last - first) / math.max(1, count - 1)
    for i = 0, count - 1 do
        local z = first + i * pitch
        self:box(self.glow, Frame.flank(rows, z) - 0.004, y, z, 0.012, height, pitch * (i % 3 == 1 and 0.20 or 0.31), true)
    end
end

return Frame
