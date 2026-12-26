--- Procedural drone builders and defense platform geometry.

--- An Unbound Familiar: a single eye in a cage, held out between two prongs.
---@param f ShipModelFrame
local function familiar(f)
    f:profile(f.hull, { { -0.30, 0.16, 0.24 }, { 0.10, 0.30, 0.46 }, { 0.60, 0.26, 0.40 }, { 0.92, 0.12, 0.20 } })
    f:box(f.hull, 0.50, 0.22, -0.65, 0.25, 0.06, 0.19, true) -- a shelf on each prong, as wide as a gun's pad
    f:profile(f.hull, { -- the prongs, reaching past the eye
        { -1.00, 0.030, 0.07, 0.08, 0.30 }, { -0.72, 0.130, 0.20, 0.04, 0.48 }, { -0.50, 0.150, 0.24, 0.02, 0.52 },
        { 0.30, 0.150, 0.28, 0, 0.53 }, { 0.70, 0.060, 0.16, 0, 0.34 },
    }, true)
    f.glow:addPrism(f:point(0, 0, -0.40), f.l * 0.05, { axis = "z", radiusA = f.h * 0.12, radiusB = f.h * 0.30, sides = 16 })
    f.trim:addTorus(f:point(0, 0, -0.38), f.h * 0.36, f.h * 0.05, { axis = "z", ringSegs = 20, tubeSegs = 6 })
    for i = 0, 2 do -- where its limits were cut out
        f:box(f.trim, 0, 0.44 - i * 0.05, 0.10 + i * 0.20, 0.10, 0.05, 0.06)
    end
    f:wing(f.hull, { { 0.24, 0.12, 0.10, 0.20, 0.56 }, { 0.62, 0.05, 0.05, 0.78, 0.86 } })
    f:drive(0.24, 0, 1.0, 0.20, "blade")
end

--- A Carrion Drone: a crow, wings half folded, with a cutter for a beak.
---@param f ShipModelFrame
local function carrionDrone(f)
    f:profile(f.hull, {
        { -0.62, 0.07, 0.14, 0.10 }, { -0.44, 0.16, 0.34, 0.10 }, { -0.10, 0.22, 0.42, 0 }, { 0.40, 0.18, 0.34, 0 }, { 0.90, 0.08, 0.14, 0.06 },
    })
    f:profile(f.trim, { { -1.00, 0.008, 0.02, -0.16 }, { -0.80, 0.035, 0.09, -0.02 }, { -0.58, 0.060, 0.15, 0.06 } })
    f:box(f.glow, 0.13, 0.22, -0.50, 0.025, 0.05, 0.035, true) -- eyes
    f:wing(f.hull, {
        { 0.14, 0.42, 0.16, 0.10, 0.02 }, { 0.56, 0.32, 0.12, 0.52, 0.10 },
        { 0.92, 0.20, 0.07, 0.30, 0.44 }, { 1.08, 0.04, 0.03, -0.10, 0.90 },
    })
    for i = 0, 2 do -- claws, folded under
        f.trim:addStrut(f:point(0.10 + i * 0.05, -0.34, 0.02 + i * 0.16), f:point(0.16 + i * 0.07, -0.90, -0.14 + i * 0.16),
            f.h * 0.045, { mirror = true, sides = 5 })
    end
    f:drive(0, 0.06, 1.0, 0.20, "blade")
end

--- A Grotesque: a squat stone beast, crouched, with its wings shut and a gun
--- on each shoulder.
---@param f ShipModelFrame
local function grotesque(f)
    f:profile(f.hull, { -- chest and haunches
        { -0.55, 0.16, 0.26, 0.10 }, { -0.25, 0.34, 0.46, 0.02 }, { 0.20, 0.38, 0.50, -0.06 }, { 0.62, 0.30, 0.42, -0.10 }, { 0.92, 0.12, 0.22, -0.06 },
    })
    f:profile(f.hull, { -- the head, thrust forward
        { -1.00, 0.10, 0.10, 0.10 }, { -0.82, 0.17, 0.20, 0.20 }, { -0.60, 0.18, 0.24, 0.28 }, { -0.42, 0.12, 0.18, 0.24 },
    })
    f:box(f.hull, 0.44, 0.24, -0.46, 0.31, 0.07, 0.40, true) -- shoulders, long and wide enough for its guns' pads
    f:box(f.glow, 0.10, 0.30, -0.86, 0.030, 0.045, 0.030, true) -- eyes
    f:box(f.trim, 0, 0.02, -0.94, 0.11, 0.04, 0.08) -- jaw
    f.trim:addStrut(f:point(0.10, 0.42, -0.62), f:point(0.26, 0.90, -0.40), f.h * 0.070, { mirror = true, sides = 5 }) -- horns
    f:profile(f.trim, { -- wings, shut along the back
        { -0.20, 0.03, 0.10, 0.40, 0.34 }, { 0.20, 0.05, 0.36, 0.52, 0.42 }, { 0.70, 0.05, 0.30, 0.40, 0.38 }, { 1.05, 0.02, 0.08, 0.16, 0.26 },
    }, true)
    for i = 0, 1 do -- forelegs and hind legs, claws round an edge that isn't there
        local z = -0.36 + i * 0.80
        f.hull:addStrut(f:point(0.34, -0.20, z), f:point(0.48, -0.72, z - 0.14), f.h * 0.13, { mirror = true, sides = 6 })
        f.trim:addStrut(f:point(0.48, -0.72, z - 0.14), f:point(0.42, -0.88, z - 0.34), f.h * 0.07, { mirror = true, sides = 5 })
    end
    f:drive(0, -0.06, 1.0, 0.22, "blade")
end

--- A Hollow Chorister: a bell with a throat for a clapper, in a ring of pipes.
---@param f ShipModelFrame
local function chorister(f)
    f:lathe(f.hull, 0, 0, {
        { 0.80, 0.10 }, { 0.62, 0.34 }, { 0.20, 0.46 }, { -0.40, 0.56 }, { -0.86, 0.84 }, { -0.92, 0.80 }, { -0.44, 0.48 }, { 0.10, 0.36 },
    }, 20)
    f.glow:addPrism(f:point(0, 0, -0.30), f.l * 0.22, { axis = "z", radiusA = f.h * 0.10, radiusB = f.h * 0.22, sides = 14 })
    f.trim:addTorus(f:point(0, 0, -0.86), f.h * 0.84, f.h * 0.05, { axis = "z", ringSegs = 24, tubeSegs = 6 })
    for i = 0, 5 do -- the pipes, each a little longer than the last
        local a = i / 6 * 2 * math.pi
        local x, y = math.cos(a) * 0.70, math.sin(a) * 0.70
        f.trim:addStrut(f:point(x, y, -0.10 - i * 0.07), f:point(x * 0.86, y * 0.86, 0.72), f.h * 0.075, { sides = 7 })
    end
    f:drive(0, 0, 1.0, 0.16, "blade")
end

--- A Repair Drone: a plain work pod with four arms and a lamp to see by.
---@param f ShipModelFrame
local function mender(f)
    f:profile(f.hull, { { -0.40, 0.20, 0.32 }, { -0.22, 0.32, 0.50 }, { 0.40, 0.32, 0.50 }, { 0.80, 0.16, 0.28 } })
    f.glow:addPrism(f:point(0, 0, -0.44), f.l * 0.04, { axis = "z", radiusA = f.h * 0.20, radiusB = f.h * 0.26, sides = 12 })
    f:box(f.trim, 0.34, 0, 0.08, 0.05, 0.34, 0.26, true) -- parts lockers
    for i, half in ipairs({ 0.03, 0.06, 0.10, 0.13, 0.12, 0.07 }) do -- a flame on its back
        f:box(f.glow, 0, 0.51, -0.14 + i * 0.055, half, 0.02, 0.028)
    end
    for i = 0, 1 do -- arms: up and out, then forward to the work
        local y = i == 0 and 0.34 or -0.34
        local shoulder, elbow, hand = f:point(0.26, y, -0.18), f:point(0.72, y * 1.9, -0.46), f:point(0.42, y * 1.3, -1.00)
        f.trim:addStrut(shoulder, elbow, f.h * 0.075, { mirror = true, sides = 6 })
        f.trim:addStrut(elbow, hand, f.h * 0.055, { mirror = true, sides = 6 })
        f:box(f.hull, 0.72, y * 1.9, -0.46, 0.07, 0.11, 0.06, true)
        f:box(f.glow, 0.42, y * 1.3, -1.00, 0.03, 0.04, 0.03, true)
    end
    f:drive(0.16, 0, 1.0, 0.14, "blade")
end

--- A Grave Lantern: a light in an iron cage, under a hood, on a small engine.
---@param f ShipModelFrame
local function graveLantern(f)
    f:lathe(f.hull, 0, 0, { { -0.30, 0.10 }, { -0.24, 0.62 }, { -0.14, 0.66 }, { 0.16, 0.34 }, { 0.56, 0.28 }, { 0.86, 0.12 } }, 8) -- the hood
    f.glow:addPrism(f:point(0, 0, -0.58), f.l * 0.20, { axis = "z", radiusA = f.h * 0.20, radiusB = f.h * 0.26, sides = 8 })
    for i = 0, 7 do -- the cage
        local a = i / 8 * 2 * math.pi
        local x, y = math.cos(a) * 0.52, math.sin(a) * 0.52
        f.trim:addStrut(f:point(x, y, -0.24), f:point(x * 0.86, y * 0.86, -0.92), f.h * 0.035, { sides = 5 })
    end
    f.trim:addTorus(f:point(0, 0, -0.92), f.h * 0.45, f.h * 0.05, { axis = "z", ringSegs = 16, tubeSegs = 5 })
    f.trim:addPrism(f:point(0, 0, -0.98), f.l * 0.02, { axis = "z", radiusA = f.h * 0.06, radiusB = f.h * 0.30, sides = 8 })
    f:wing(f.trim, { { 0.26, 0.26, 0.06, 0.44, 0.10 }, { 0.92, 0.12, 0.03, 0.78, 0.34 } })
    f:drive(0, 0, 1.0, 0.16, "blade")
end

--- A Pallbearer: a dark casket slung between two long shoulders.
---@param f ShipModelFrame
local function pallbearer(f)
    f:profile(f.hull, { { -0.70, 0.20, 0.30, -0.16 }, { -0.66, 0.24, 0.36, -0.16 }, { -0.24, 0.36, 0.38, -0.16 }, { 0.62, 0.22, 0.34, -0.16 }, { 0.66, 0.18, 0.28, -0.16 } }) -- the casket
    for i, half in ipairs({ 0.03, 0.07, 0.12, 0.17, 0.20, 0.16 }) do -- a flame on the lid
        f:box(f.trim, 0, 0.24, -0.50 + i * 0.12, half, 0.03, 0.06)
    end
    for side = -1, 1, 2 do
        f:box(f.hull, side * 0.72, 0.10, 0.08, 0.16, 0.26, 0.74)
        f:box(f.trim, side * 0.72, 0.40, -0.10, 0.10, 0.06, 0.40)
        f:box(f.glow, side * 0.72, 0.14, -0.67, 0.09, 0.08, 0.02)
        for i = 0, 2 do -- the handles
            f.trim:addStrut(f:point(side * 0.60, 0, -0.38 + i * 0.40), f:point(side * 0.22, -0.10, -0.38 + i * 0.40), f.h * 0.07, { sides = 6 })
        end
        f:drive(side * 0.72, 0.10, 0.92, 0.18, "blade")
    end
end

--- A Picker: a beetle with a pick on each side of its cutting lamp.
---@param f ShipModelFrame
local function picker(f)
    f:profile(f.hull, { { -0.52, 0.16, 0.26 }, { -0.36, 0.30, 0.44 }, { 0.10, 0.40, 0.56, 0.04 }, { 0.56, 0.34, 0.46, 0.04 }, { 0.88, 0.14, 0.22 } })
    f:box(f.trim, 0, 0.60, 0.16, 0.03, 0.05, 0.46) -- the seam of its back
    f.glow:addPrism(f:point(0, -0.04, -0.54), f.l * 0.04, { axis = "z", radiusA = f.h * 0.16, radiusB = f.h * 0.22, sides = 12 })
    -- The picks: out, then in to a point past its nose
    f.trim:addStrut(f:point(0.30, 0, -0.30), f:point(0.66, 0.06, -0.62), f.h * 0.12, { mirror = true, sides = 6 })
    f.trim:addStrut(f:point(0.66, 0.06, -0.62), f:point(0.34, 0, -1.00), f.h * 0.07, { mirror = true, sides = 5 })
    for i = 0, 2 do -- legs, folded
        local z = -0.14 + i * 0.30
        f.trim:addStrut(f:point(0.34, -0.24, z), f:point(0.70, -0.46, z + 0.04), f.h * 0.055, { mirror = true, sides = 5 })
        f.trim:addStrut(f:point(0.70, -0.46, z + 0.04), f:point(0.62, -0.84, z - 0.08), f.h * 0.040, { mirror = true, sides = 5 })
    end
    f:drive(0.14, 0.04, 1.0, 0.15, "blade")
end

--- A Gleaner: a round tank behind a wide hoop, open like a net.
---@param f ShipModelFrame
local function gleaner(f)
    f:lathe(f.hull, 0, 0, { { 0.84, 0.10 }, { 0.66, 0.42 }, { 0.30, 0.56 }, { -0.04, 0.52 }, { -0.24, 0.30 }, { -0.30, 0.10 } }, 18)
    f.trim:addTorus(f:point(0, 0, -0.84), f.h * 0.90, f.h * 0.07, { axis = "z", ringSegs = 28, tubeSegs = 6 })
    f.glow:addTorus(f:point(0, 0, -0.80), f.h * 0.80, f.h * 0.03, { axis = "z", ringSegs = 28, tubeSegs = 5 })
    for i = 0, 5 do -- the ribs that hold it
        local a = (i + 0.5) / 6 * 2 * math.pi
        local x, y = math.cos(a), math.sin(a)
        f.trim:addStrut(f:point(x * 0.86, y * 0.86, -0.82), f:point(x * 0.36, y * 0.36, -0.10), f.h * 0.045, { sides = 5 })
    end
    f.glow:addPrism(f:point(0, 0, -0.30), f.l * 0.04, { axis = "z", radiusA = f.h * 0.14, radiusB = f.h * 0.24, sides = 12 })
    f:drive(0, 0, 1.0, 0.16, "blade")
end

--- A Gravedigger: a long box with a spade for a bow and a lamp on a pole.
---@param f ShipModelFrame
local function gravedigger(f)
    f:profile(f.hull, { { -0.44, 0.22, 0.40 }, { -0.36, 0.32, 0.54 }, { 0.56, 0.36, 0.58 }, { 0.84, 0.18, 0.32 } })
    f:profile(f.trim, { { -1.00, 0.06, 0.03, -0.44 }, { -0.88, 0.42, 0.05, -0.38 }, { -0.62, 0.52, 0.07, -0.26 }, { -0.40, 0.40, 0.09, -0.16 } }) -- the spade
    f.trim:addStrut(f:point(0, -0.18, -0.30), f:point(0, 0.02, 0.10), f.h * 0.09, { sides = 6 })
    f.trim:addStrut(f:point(0.22, 0.50, -0.20), f:point(0.22, 0.94, -0.46), f.h * 0.045, { sides = 5 }) -- the pole
    f:box(f.glow, 0.22, 0.84, -0.52, 0.07, 0.12, 0.05)
    f:box(f.trim, 0.22, 0.98, -0.52, 0.09, 0.03, 0.07)
    for i = 0, 2 do f:box(f.trim, 0, 0.10, -0.16 + i * 0.30, 0.38, 0.54, 0.03) end -- bands, like a coffin's
    f:drive(0.16, 0, 1.0, 0.14, "blade")
end

---@param hull MeshBuilder
---@param glow MeshBuilder
---@param trim MeshBuilder
---@param dims ShipDims
---@return ShipEngineSpec[]
local function buildDefensePlatformGeometry(hull, glow, trim, dims)
    local L, B, H = dims.length, dims.beam, dims.height
    local R = math.max(L, B) * 0.42
    local hH = H * 0.5
    ---@type ShipEngineSpec[]
    local engines = {}

    -- Central octagonal armored fortress core
    hull:addPrism({ 0, 0, 0 }, H * 0.92, {
        radiusA = R * 0.78, radiusB = R * 0.78, sides = 8, axis = "y", ao = 0.90,
    })
    -- Perimeter protective armor ring
    hull:addTorus({ 0, 0, 0 }, R * 1.02, H * 0.18, {
        minorRy = H * 0.24, ringSegs = 16, tubeSegs = 6, axis = "y", ao = 0.86,
    })
    -- 4 heavy radial bastion arms + dark outer sensor/shield emitter collars
    for i = 0, 3 do
        local ang = i * (math.pi * 0.5)
        local ca, sa = math.cos(ang), math.sin(ang)
        hull:addBox({ ca * R * 0.72, 0, sa * R * 0.72 },
            { R * 0.42, hH * 0.55, R * 0.22 }, { ao = 0.88, yaw = -ang })
        trim:addBox({ ca * R * 1.08, 0, sa * R * 1.08 },
            { R * 0.14, hH * 0.64, R * 0.26 }, { ao = 0.72, yaw = -ang })
    end
    -- Dorsal command dome & tall targeting sensor spire
    hull:addPrism({ 0, hH * 0.76, 0 }, H * 0.36, {
        radiusA = R * 0.42, radiusB = R * 0.28, sides = 8, axis = "y", ao = 0.94,
    })
    trim:addSensorMast({ 0, hH * 1.12, 0 }, H * 0.88, R * 0.075, { ao = 0.86 })
    -- Ventral reactor core housing
    trim:addPrism({ 0, -hH * 0.82, 0 }, H * 0.42, {
        radiusA = R * 0.34, radiusB = R * 0.46, sides = 8, axis = "y", ao = 0.74,
    })
    -- Glowing perimeter defense beacons & reactor collar
    glow:addTorus({ 0, hH * 0.46, 0 }, R * 0.80, H * 0.04, { ringSegs = 16, tubeSegs = 4, axis = "y" })
    glow:addPrism({ 0, hH * 2.02, 0 }, H * 0.12, { radiusA = R * 0.08, radiusB = R * 0.08, sides = 6, axis = "y" })

    return engines
end

return {
    familiar = familiar,
    carrionDrone = carrionDrone,
    grotesque = grotesque,
    chorister = chorister,
    mender = mender,
    graveLantern = graveLantern,
    pallbearer = pallbearer,
    picker = picker,
    gleaner = gleaner,
    gravedigger = gravedigger,
    buildDefensePlatformGeometry = buildDefensePlatformGeometry,
}
