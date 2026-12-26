--- Standard and specialized procedural ship hull builders.
local Frame = require("Shared.Gen.Models.ShipModels.Frame")

-- Distance to the extraction beam's origin, in half-lengths from the centre.
local BOW_MUZZLE = { bakunawa = 1.09, jormungandr = 1.11 }

-- Imp, Wraith and raiders. A narrow keel between two intake trunks.
-- The raised scythes of the raiders reverse the interceptor's sweep.
---@param f ShipModelFrame
---@param kind string
local function interceptor(f, kind)
    local raider = kind == "pirate" or kind == "pirateScout"
    local stealth = kind == "wraith"
    local tip = 1.28 + 0.18 * f.variant
    local sweep = 0.48 + 0.16 * f.variant
    f:profile(f.hull, {
        { raider and -0.76 or -1.06, 0.052, 0.075, -0.14 },
        { -0.57, 0.24, 0.23, -0.055 }, { -0.20, 0.37, 0.39 },
        { 0.14, 0.35, 0.43 }, { 0.59, 0.27, 0.28, -0.04 }, { 0.82, 0.11, 0.14 },
    })
    f:canopy(0.37, -0.10)
    f:profile(f.hull, {
        { raider and -0.94 or -0.52, 0.045, 0.09, -0.16, 0.40 },
        { -0.22, 0.18, 0.22, -0.025, 0.44 }, { 0.18, 0.23, 0.36, 0, 0.49 },
        { 0.55, 0.215, 0.39, 0, 0.53 }, { 0.79, 0.17, 0.30, 0, 0.53 },
    }, true)
    -- Intake liners and running lights under the shoulder plates.
    f:profile(f.trim, {
        { -0.43, 0.062, 0.057, -0.11, 0.44 }, { -0.17, 0.107, 0.11, -0.04, 0.554 },
        { 0.26, 0.065, 0.10, 0, 0.67 }, { 0.55, 0.031, 0.055, 0, 0.70 },
    }, true)
    f:box(f.glow, 0.682, 0, -0.027, 0.027, 0.025, 0.042, true)
    f:vent(0.53, 0.38, 0.44, 0.106, 0.103, 5)
    f:drive(0.53, 0, 1.01, 0.285)
    if raider then
        local reach = kind == "pirate" and -0.92 or -0.64
        f:wing(f.hull, {
            { 0.49, 0.31, 0.19, 0, 0.26 }, { 0.91, 0.29, 0.15, 0.31, 0.17 },
            { tip, 0.15, 0.09, 0.47, -0.27 }, { tip + 0.08, 0.028, 0.04, 0.17, reach },
        })
        f:wing(f.trim, {
            { 0.53, 0.22, 0.14, -0.06, 0.34 }, { 0.81, 0.15, 0.095, -0.51, 0.16 },
            { 1.14, 0.025, 0.036, -0.81, -0.31 },
        })
        f:box(f.glow, tip + 0.08, 0.17, reach, 0.017, 0.041, 0.03, true)
    elseif stealth then
        f:wing(f.hull, {
            { 0.10, 0.84, 0.23, -0.02, -0.02 }, { 0.63, 0.46, 0.18, -0.08, 0.24 },
            { 1.12, 0.12, 0.054, -0.18, 0.70 }, { 1.26, 0.016, 0.022, -0.23, 0.96 },
        })
        f:wing(f.trim, { { 0.25, 0.23, 0.16, -0.11, 0.55 }, { 0.97, 0.06, 0.04, -0.19, 0.90 } })
        f:drive(0, 0, 0.96, 0.19)
    else
        f:wing(f.hull, {
            { 0.30, 0.34, 0.17, -0.08, 0.06 }, { 0.81, 0.28, 0.12, -0.15, 0.22 },
            { tip, 0.11, 0.05, -0.31, sweep }, { tip + 0.10, 0.04, 0.023, -0.26, sweep + 0.16 },
        })
        f:wing(f.trim, { { 0.45, 0.15, 0.11, 0, 0.45 }, { tip * 0.88, 0.04, 0.05, -0.27, sweep + 0.21 } })
        f:profile(f.trim, {
            { -0.07, 0.026, 0.054, -0.25, 1.10 }, { 0.37, 0.055, 0.11, -0.25, 1.10 },
            { 0.55, 0.04, 0.08, -0.25, 1.10 },
        }, true)
        f:box(f.glow, 1.10, -0.25, -0.07, 0.022, 0.029, 0.01, true)
        f:wing(f.hull, { { 0.54, 0.18, 0.16, 0.15, 0.55 }, { 0.81, 0.07, 0.09, 0.80, 0.80 },
            { 0.86, 0.027, 0.03, 0.90, 0.89 } })
    end
end

-- Harpy and patrol craft. A deep ventral gun carriage below widely
-- separated outrigger drives, with a second blade above each drive.
---@param f ShipModelFrame
---@param kind string
local function escort(f, kind)
    local patrol = kind == "security"
    local span = patrol and 0.82 or 1.02 + 0.12 * f.variant
    f:profile(f.hull, {
        { -1.01, 0.15, 0.15, -0.26 }, { -0.78, 0.29, 0.29, -0.19 },
        { -0.34, 0.54, 0.44, -0.09 }, { 0.05, 0.60, 0.52 },
        { 0.51, 0.49, 0.45, 0.04 }, { 0.82, 0.29, 0.32 },
    })
    -- Split cheek plates guard a recessed targeting rail.
    f:profile(f.trim, {
        { -0.94, 0.023, 0.036, -0.059, 0.092 },
        { -0.70, 0.05, 0.045, 0.131, 0.16 },
        { -0.41, 0.056, 0.039, 0.301, 0.23 },
    }, true)
    f:profile(f.trim, {
        { -1.04, 0.048, 0.08, -0.31 }, { -0.43, 0.21, 0.16, -0.49 },
        { 0.17, 0.18, 0.14, -0.51 }, { 0.58, 0.09, 0.07, -0.36 },
    })
    f:canopy(0.49, 0.03)
    f:wing(f.trim, { { 0.28, 0.46, 0.21, 0, 0.10 }, { span, 0.21, 0.19, -0.13, 0.32 } })
    f:wing(f.hull, { { 0.31, 0.30, 0.16, 0.10, -0.12 }, { span, 0.11, 0.14, -0.03, 0.15 } })
    f:profile(f.hull, {
        { patrol and -0.58 or -0.20, 0.081, 0.12, -0.08, span - 0.09 },
        { 0.12, 0.20, 0.29, -0.11, span }, { 0.53, 0.22, 0.38, -0.13, span },
        { 0.73, 0.17, 0.29, -0.13, span },
    }, true)
    f:wing(f.hull, {
        { span, 0.24, 0.18, 0.05, 0.39 }, { span + 0.19, 0.12, 0.10, 0.41, 0.50 },
        { span + 0.32, 0.046, 0.034, patrol and 1.02 or 0.64, 0.75 },
    })
    f:profile(f.trim, {
        { 0.11, 0.034, 0.052, -0.13, span + 0.187 },
        { 0.30, 0.055, 0.125, -0.13, span + 0.204 },
        { 0.64, 0.025, 0.086, -0.13, span + 0.19 },
    }, true)
    for i = 0, 4 do
        f:box(f.glow, span + 0.25 - 0.005 * i, -0.119, 0.30 + i * 0.04, 0.009, 0.048, 0.009, true)
    end
    f:brace({ 0.37, -0.25, 0.50 }, { span, -0.24, 0.57 }, 0.10)
    f:box(f.glow, span - 0.09, -0.075, patrol and -0.58 or -0.20, 0.069, 0.035, 0.008, true)
    f:vent(0, 0.49, 0.48, 0.15, 0.13, 6)
    f:drive(span, -0.13, 0.95, 0.255, "vector")
    f:drive(0, 0, 1.07, 0.33)
end

-- Line ships: a continuous dark waist between a keel and a broken
-- weather deck. The shoulders widen and move aft with displacement.
local tiers = { compact = 1, medium = 2, large = 3, ironGuard = 3 }
---@param f ShipModelFrame
---@param kind string
local function naval(f, kind)
    local tier = tiers[kind]
    local bow = 0.09 + 0.055 * tier
    local shoulder = 0.25 + tier * 0.07
    local beam = 0.65 + 0.09 * tier
    local spread = beam - 0.11
    f:profile(f.hull, {
        { -1.04, bow, 0.11, -0.17 }, { -0.61, 0.48, 0.25, -0.23 },
        { 0.09, 0.69, 0.38, -0.27 }, { shoulder, beam, 0.32, -0.26 },
        { 0.82, beam * 0.91, 0.23, -0.22 },
    })
    f:profile(f.trim, {
        { -1.01, bow, 0.08 }, { -0.61, 0.48, 0.13 }, { 0.09, 0.69, 0.17 },
        { shoulder, beam, 0.17 }, { 0.84, beam * 0.90, 0.14 },
    })
    f:profile(f.hull, {
        { -1.02, bow * 0.88, 0.065, 0.08 }, { -0.61, 0.51, 0.17, 0.19 },
        { 0.09, 0.73, 0.24, 0.26 }, { shoulder, beam * 1.04, 0.26, 0.26 },
        { 0.81, beam * 0.93, 0.16, 0.18 },
    })
    -- Keel battery, stepped prow plates and a raised command spine.
    f:profile(f.hull, {
        { -0.86, 0.086, 0.049, 0.21 }, { -0.29, 0.17, 0.11, 0.38 },
        { 0.36, 0.26, 0.13, 0.56 }, { 0.74, 0.19, 0.14, 0.45 },
    })
    f:bridge(0.70, 0.38, 0.25)
    f:vent(0, 0.59, 0.655, 0.11, 0.072, 5)
    -- The battery's hydraulic lines rise with the spine. Their housings
    -- close over the pipe ends ahead of the guns and at the bridge.
    f:brace({ 0.072, 0.383, -0.56 }, { 0.112, 0.512, -0.25 }, 0.026)
    f:brace({ 0.112, 0.512, -0.25 }, { 0.131, 0.638, 0.17 }, 0.026)
    f:profile(f.trim, {
        { -0.78, 0.023, 0.029, 0.282 }, { -0.43, 0.065, 0.049, 0.428 },
        { 0.05, 0.073, 0.075, 0.573 }, { 0.23, 0.042, 0.041, 0.645 },
    })
    for _, z in ipairs({ -0.55, -0.26, 0.16 }) do
        local y = z < -0.29 and 0.49 + (z + 0.29) * 0.405 or 0.49 + (z + 0.29) * 0.308
        f.hull:addBeveledBox(f:point(0, y + 0.022, z), f:point(0.15 + z * 0.11, 0.068, 0.023),
            f.h * 0.026)
    end
    f:profile(f.hull, {
        { 0.01 - tier * 0.09, 0.036, 0.095, -0.02, 0.56 },
        { 0.29, 0.18, 0.39, -0.06, spread }, { 0.58, 0.24, 0.45, -0.06, spread },
        { 0.85, 0.20, 0.32, -0.06, spread },
    }, true)
    for i = 0, 3 + tier do
        local z = 0.39 + 0.42 * i / (3 + tier)
        local x = spread + 0.19 - math.abs(z - 0.58) * 0.19
        f:box(f.trim, x, -0.04, z, 0.071, 0.17, 0.023, true)
        if i ~= 1 and i ~= 4 then
            f:box(f.glow, x + 0.072, -0.01, z, 0.005, 0.043, 0.007, true)
        end
    end
    for i = 0, 12 do
        local z = -0.59 + i * 0.049
        local x = 0.49 + 0.30 * (z + 0.61)
        if i ~= 3 and i ~= 8 and i ~= 9 then
            f:box(f.glow, x, 0.017, z, 0.012, 0.011, i % 3 == 0 and 0.006 or 0.012, true)
        end
    end
    if tier == 1 then
        f:wing(f.hull, { { 0.55, 0.28, 0.12, 0.04, 0.40 }, { 1.20, 0.06, 0.05, -0.56, 0.71 } })
    elseif tier == 2 then
        f:wing(f.hull, { { 0.38, 0.33, 0.21, 0.08, 0.31 }, { 0.75, 0.16, 0.14, 0.62, 0.48 },
            { 0.86, 0.04, 0.07, 1.04, 0.59 } })
    else
        -- Split forecastle and two additional engines on the upper tier.
        f:profile(f.hull, {
            { -1.10, 0.054, 0.107, 0.01, bow }, { -0.72, 0.125, 0.20, 0.015, 0.42 },
            { -0.32, 0.105, 0.26, 0.03, 0.51 }, { -0.11, 0.064, 0.12, 0.01, 0.56 },
        }, true)
        f:profile(f.hull, {
            { 0.20, 0.095, 0.15, 0.36, 0.45 }, { 0.55, 0.17, 0.25, 0.39, 0.46 },
            { 0.84, 0.15, 0.24, 0.32, 0.46 },
        }, true)
        f:drive(0.46, 0.32, 1.00, 0.211, "blade")
        f:vent(0.46, 0.612, 0.604, 0.088, 0.079, 5)
    end
    f:drive(spread, -0.06, 1.04, 0.286)
    f:drive(0, 0, 1.10, 0.38)
end

-- Freight train with armored saddle tanks and exposed locking bands.
---@param f ShipModelFrame
---@param kind string
local function freighter(f, kind)
    local bulk = kind == "behemoth"
    local fast = kind == "pirateMerchant" or kind == "blockadeRunner"
    local count = bulk and 5 or fast and 2 or 3
    f:profile(f.hull, {
        { -1.01, 0.22, 0.20, 0.04 }, { -0.84, 0.52, 0.47, 0.01 },
        { -0.60, 0.32, 0.33 }, { 0.42, 0.32, 0.36 },
        { 0.63, 0.84, 0.53 }, { 0.86, 0.73, 0.39 },
    })
    f:bridge(0.56, -0.75, 0.25)
    f:profile(f.trim, {
        { -0.72, 0.16, 0.14, 0.30 }, { 0.57, 0.16, 0.15, 0.38 },
    })
    local step = 1.12 / count
    local height = bulk and 0.77 or fast and 0.38 or 0.57
    for i = 1, count do
        local z = -0.64 + step * (i - 0.5)
        f.hull:addBeveledBox(f:point(0.60, -0.035, z), f:point(0.38, height, step * 0.46),
            0.15 * f.b, { mirror = true, ao = i % 2 == 0 and 0.80 or 0.97 })
        for _, sign in ipairs({ -1, 1 }) do
            f.trim:addBeveledBox(f:point(0.60, -0.035, z + sign * step * 0.30),
                f:point(0.397, height + 0.032, step * 0.042), 0.14 * f.b, { mirror = true, ao = 0.55 })
        end
        f:box(f.trim, 0.98, 0.02, z, 0.012, 0.145, step * 0.16, true)
        f:box(f.glow, 0.995, 0.09, z, 0.005, 0.016, step * 0.09, true)
    end
    if fast then
        f:wing(f.hull, { { 0.45, 0.35, 0.16, 0, 0.46 }, { 1.39, 0.054, 0.064, -0.34, 0.89 } })
    end
    f:drive(0.54, 0, 1.07, 0.33)
    f:drive(0, -0.10, 1.03, 0.24)
end

-- Salvage tugs and ore cutters have an open maw between hydraulic arms.
---@param f ShipModelFrame
---@param kind string
local function industrial(f, kind)
    local barge = kind == "scarab"
    local tug = kind == "worker" or kind == "hiredWorker"
    local reach = tug and -0.84 or -1.04
    local jaw = barge and 0.74 or 0.61
    f:profile(f.hull, {
        { -0.59, 0.23, 0.15, 0.08 }, { -0.36, 0.43, 0.39, 0.07 },
        { 0.08, 0.78, 0.57 }, { 0.49, 0.86, 0.56 }, { 0.80, 0.71, 0.43 },
    })
    f:bridge(0.62, -0.06, 0.30)
    f:profile(f.hull, {
        { reach + 0.12, 0.11, 0.17, -0.11, jaw }, { -0.42, 0.19, 0.30, -0.11, jaw },
        { -0.06, 0.27, 0.44, -0.035, 0.64 }, { 0.52, 0.23, 0.40, 0, 0.68 },
        { 0.82, 0.18, 0.32, 0, 0.58 },
    }, true)
    f:brace({ jaw - 0.12, -0.20, reach + 0.10 }, { 0.38, -0.22, -0.07 }, 0.087)
    f:brace({ jaw, 0.045, reach + 0.10 }, { 0.68, 0.36, -0.06 }, 0.064)
    f.trim:addPrism(f:point(jaw, -0.11, reach + 0.107), f.l * 0.23,
        { radiusA = f.h * 0.40, radiusB = f.h * 0.29, mirror = true, sides = 10 })
    f.glow:addPrism(f:point(jaw, -0.11, reach), f.l * 0.024, { radius = f.h * 0.235, mirror = true })
    for i = -1, 1 do
        f:box(f.trim, jaw + i * 0.11, -0.11, reach - 0.02, 0.024, 0.23, 0.017, true)
    end
    if tug then
        f:wing(f.hull, { { 0.49, 0.20, 0.22, 0, 0.26 }, { 1.05, 0.13, 0.46, 0, 0.27 } })
        f:drive(0, 0, 1.03, 0.26)
    else
        for i = 0, barge and 2 or 1 do
            local z = 0.16 + 0.21 * i
            f.hull:addPrism(f:point(0.50, 0.03, z), f.h * 1.19, {
                axis = "y", radius = f.l * 0.10, sides = 8, mirror = true,
            })
            f.trim:addPrism(f:point(0.50, 0.63, z), f.h * 0.09, {
                axis = "y", radius = f.l * 0.085, mirror = true,
            })
        end
    end
    if barge then
        f:manifold(0.824, 0.49, 0.247, 0.885)
        f:drive(0.49, 0.247, 1.01, 0.198)
        f:drive(0.49, -0.247, 1.01, 0.198)
    else
        if not tug then f:manifold(0.818, 0.55, 0.14, 0.875) end
        f:drive(0.55, 0, 1.06, 0.31)
    end
end

-- Phoenix: forward scoops flare into two staggered, ribbed collector sails.
---@param f ShipModelFrame
local function harvester(f)
    f:profile(f.hull, {
        { -0.87, 0.12, 0.19, -0.18 }, { -0.32, 0.36, 0.40 },
        { 0.18, 0.43, 0.52 }, { 0.53, 0.32, 0.45 }, { 0.85, 0.18, 0.29 },
    })
    f:bridge(0.56, 0.14, 0.21)
    for _, sign in ipairs({ -1, 1 }) do
        local tip = sign > 0 and 1.14 or 0.89
        f:wing(f.hull, {
            { 0.21, 0.48, 0.16, 0.10 * sign, 0.01 }, { 0.61, 0.39, 0.12, 0.40 * sign, -0.24 },
            { tip, 0.10, 0.051, sign * 0.92, -0.91 },
        })
        for i = -1, 1 do
            f:brace({ 0.61, sign * 0.51, -0.24 + i * 0.24 }, { tip, sign * 0.93, -0.91 + i * 0.057 }, 0.038)
        end
        f:box(f.glow, tip, sign * 0.92, -0.95, 0.012, 0.042, 0.048, true)
    end
    f:wing(f.trim, { { 0.24, 0.31, 0.20, -0.02, 0.24 }, { 0.59, 0.19, 0.24, 0, 0.35 } })
    f:drive(0.51, 0, 0.69, 0.21)
    f:drive(0, 0, 1.05, 0.28)
end

-- Segmented field coils. Dark continuous conduit behind spaced ceramic
-- shoes, with a thin luminous inner winding.
---@param f ShipModelFrame
---@param z number
---@param radius number
---@param count integer
local function coil(f, z, radius, count)
    local r = radius * f.b
    local c = f:point(0, 0, z)
    f.trim:addTorus(c, r, r * 0.09, { axis = "z", ringSegs = count * 4, tubeSegs = 4, minorRy = r * 0.13 })
    f.glow:addTorus(c, r * 0.93, r * 0.027, { axis = "z", ringSegs = count * 4, tubeSegs = 4 })
    for i = 0, count - 1 do
        local angle = i * 2 * math.pi / count
        f.hull:addTorus(c, r * 1.03, r * 0.131, {
            axis = "z", ringSegs = 6, tubeSegs = 4, minorRy = r * 0.19,
            arcStart = angle + 0.34 / count, arcEnd = angle + 5.94 / count,
        })
    end
    for _, sign in ipairs({ -1, 1 }) do
        f:brace({ 0.16, 0.05 * sign, z + 0.067 },
            { radius * 0.78, radius * f.b / f.h * 0.62 * sign, z }, 0.082)
    end
end

---@param f ShipModelFrame
---@param kind string
local function extractor(f, kind)
    local planet = kind == "jormungandr"
    local reach = BOW_MUZZLE[kind]
    local body = {
        { -0.45, 0.23, 0.24 }, { -0.22, 0.56, 0.41 }, { 0.18, 0.69, 0.56 },
        { 0.58, 0.77, 0.64 }, { 0.79, 0.61, 0.44 },
    }
    f:profile(f.hull, body)
    f:bridge(0.75, 0.49, 0.28)
    f.trim:addPrism(f:point(0, 0, -reach * 0.5 + 0.01), f.l * (reach - 0.02),
        { radiusA = f.b * 0.12, radiusB = f.b * 0.225, sides = 12 })
    f.glow:addPrism(f:point(0, 0, -reach + 0.015), f.l * 0.03, { radius = f.b * 0.088 })
    local count = planet and 5 or 3
    for i = 1, count do
        local z = -1.025 + 0.59 * (i - 1) / (count - 1)
        local r = f.b * (0.18 + i * 0.029)
        f.hull:addPrism(f:point(0, 0, z), f.l * 0.067, { radiusA = r * 0.79, radiusB = r })
        f.glow:addPrism(f:point(0, 0, z + 0.036), f.l * 0.012, { radius = r * 0.88 })
    end
    -- Wide, level shelves clear the forward capital barbettes and the coils.
    local shelf = {
        { -0.42, 0.12, 0.09, 0.14, 0.34 }, { -0.34, 0.25, 0.19, 0.29, 0.34 },
        { -0.12, 0.26, 0.21, 0.31, 0.34 }, { -0.06, 0.15, 0.13, 0.19, 0.34 },
    }
    f:profile(f.hull, shelf, true)
    coil(f, planet and 0.215 or 0.30, 0.99, 8)
    if planet then coil(f, 0.42, 1.05, 8) end
    local pod = {
        { 0.27, 0.087, 0.25, 0, 0.68 }, { 0.48, 0.18, 0.47, 0, 0.68 },
        { 0.76, 0.17, 0.39, 0, 0.65 },
    }
    f:profile(f.hull, pod, true)
    if planet then
        for k = 1, 4 do
            f:inhabit(f:cheek(body, k), k, 0.44)
            f:inhabit(f:cheek(body, k, true), k + 10, 0.44)
        end
        for k = 1, 2 do
            f:inhabit(f:cheek(shelf, k), k + 20)
            f:inhabit(f:cheek(pod, k), k + 30, 0.44)
            f:inhabit(f:cheek(pod, k, true), k + 40, 0.44)
        end
        f:cowl(0.45, 0, 1.00, 0.27)
        f:cowl(0, -0.19, 1.03, 0.24)
    end
    f:drive(0.45, 0, planet and 1.00 or 0.95, planet and 0.27 or 0.30)
    f:drive(0, -0.19, planet and 1.03 or 0.92, 0.24)
end

-- Sphinx and the autonomous scout use a faceted sensor head, with an
-- array of small lenses and articulated feelers around the main optic.
---@param f ShipModelFrame
---@param kind string
local function survey(f, kind)
    local drone = kind == "drone"
    f:profile(f.hull, {
        { -0.83, 0.21, 0.39 }, { -0.53, 0.48, 0.67 }, { -0.24, 0.52, 0.57 },
        { 0.11, 0.24, 0.36 }, { 0.68, 0.21, 0.27 }, { 0.83, 0.14, 0.20 },
    })
    f.trim:addPrism(f:point(0, 0, -0.82), f.l * 0.14, { radius = f.h * 0.40, sides = 12 })
    f.glow:addPrism(f:point(0, 0, -0.89), f.l * 0.04, { radius = f.h * 0.27, sides = 12 })
    for i = -1, 1 do
        f.glow:addPrism(f:point(0.225, i * 0.19, -0.77), f.l * 0.10,
            { radius = f.h * 0.076, mirror = true })
    end
    for _, sign in ipairs({ -1, 1 }) do
        f:wing(f.hull, {
            { 0.28, 0.23, 0.17, 0.12 * sign, -0.43 }, { 0.67, 0.13, 0.11, 0.52 * sign, -0.28 },
            { 0.82, 0.058, 0.06, 0.43 * sign, drone and 0.25 or -0.05 },
        })
        local joint = { 0.54, 0.82 * sign, 0.57 }
        f:brace({ 0.29, 0.35 * sign, -0.30 }, joint, 0.068)
        f:brace(joint, { 0.36, 0.54 * sign, 0.96 }, 0.041)
        f:box(f.glow, 0.36, 0.54 * sign, 0.96, 0.018, 0.039, 0.021, true)
    end
    if drone then
        f:wing(f.hull, { { 0.14, 0.19, 0.14, 0, 0.22 }, { 0.64, 0.11, 0.084, 0.06, 0.26 } })
    else
        f:wing(f.hull, {
            { 0.10, 0.20, 0.17, 0.14, 0.12 }, { 0.55, 0.17, 0.125, 0.13, 0.16 },
            { 0.74, 0.10, 0.08, 0.10, 0.19 },
        })
        coil(f, 0.37, 0.86, 6)
        f:bridge(0.67, -0.37, 0.20)
    end
    f:drive(0, 0, 0.99, 0.25)
end

-- Two twin-hull ships, each built around a different payload.
---@param f ShipModelFrame
---@param kind string
local function twin(f, kind)
    local rail = kind == "basilisk"
    local x = rail and 0.40 or 0.58
    local width = rail and 0.22 or 0.39
    f:profile(f.hull, {
        { rail and -0.42 or -0.66, 0.21, 0.14, -0.13 }, { -0.23, 0.59, 0.26, -0.04 },
        { 0.34, 0.76, 0.45 }, { 0.76, 0.48, 0.38 }, { 0.86, 0.29, 0.26 },
    })
    f:profile(f.hull, {
        { -1.02, width * (rail and 0.32 or 0.71), rail and 0.14 or 0.31, -0.08, x },
        { -0.58, width, 0.40, -0.02, x }, { -0.01, width, 0.49, 0, x },
        { 0.54, width, 0.52, 0, x }, { 0.83, width * 0.84, 0.36, -0.04, x },
    }, true)
    if rail then
        f:profile(f.trim, {
            { -1.12, 0.065, 0.11, 0, 0.29 }, { -0.39, 0.098, 0.22, 0, 0.23 },
            { 0.06, 0.11, 0.22, 0, 0.18 },
        }, true)
        -- Accelerator coils nest inside the booms, with a coolant return
        -- on top and a pair of heat exchangers downstream of the gun beds.
        f:brace({ 0.29, 0.096, -1.10 }, { 0.23, 0.221, -0.39 }, 0.036)
        for i, z in ipairs({ -1.044, -0.89, -0.685, -0.553, -0.421 }) do
            local t = (z + 1.12) / 0.73
            local cx = 0.29 - t * 0.06
            f.hull:addBeveledBox(f:point(cx, 0, z), f:point(0.081 + t * 0.032, 0.157 + t * 0.11,
                i == 2 and 0.048 or 0.028), f.h * 0.054, { mirror = true })
            f:box(f.glow, cx - 0.082 - t * 0.032, 0, z, 0.006, 0.087, 0.012, true)
        end
        f:vent(x, 0.51, 0.412, 0.091, 0.097, 5)
        f:brace({ 0.401, 0.505, 0.50 }, { 0.401, 0.384, 0.735 }, 0.043)
        f:wing(f.hull, { { 0.40, 0.34, 0.19, 0, 0.39 }, { 0.96, 0.13, 0.10, -0.30, 0.68 } })
        f:bridge(0.56, 0.34, 0.22)
        f:drive(x, 0, 1.04, 0.32)
    else
        f:bridge(0.55, 0.27, 0.24)
        for i = 0, 3 do
            local z = -0.71 + i * 0.39
            f.hull:addBeveledBox(f:point(0.86, 0, z), f:point(0.19, 0.41, 0.175),
                f.h * 0.19, { mirror = true, aftScale = 0.79 })
            f:box(f.trim, 1.022, 0, z, 0.029, 0.128, 0.113, true)
            f:box(f.glow, 1.055, 0, z, 0.006, 0.024, 0.085, true)
        end
        f:vent(x, 0.51, 0.42, 0.14, 0.15, 6)
        f:manifold(0.865, x, 0.225, 0.89)
        f:drive(x, 0.225, 1.01, 0.181)
        f:drive(x, -0.225, 1.01, 0.181)
    end
end

-- Wisp: a needle on two long drive trunks. One crate rides in a belly
-- cradle, and everything else was left behind to save weight.
---@param f ShipModelFrame
local function courier(f)
    f:profile(f.hull, {
        { -1.10, 0.03, 0.05, -0.08 }, { -0.74, 0.15, 0.20, -0.04 }, { -0.30, 0.27, 0.38, 0.03 },
        { 0.20, 0.25, 0.42, 0.08 }, { 0.70, 0.17, 0.30, 0.10 }, { 0.92, 0.08, 0.14, 0.10 },
    })
    f:profile(f.trim, { { -1.05, 0.012, 0.02, -0.01 }, { -0.60, 0.05, 0.03, 0.19 }, { -0.36, 0.05, 0.03, 0.30 } })
    f:canopy(0.40, -0.18)
    -- A spine fairs the canopy into the tail, between two coolant lines
    f:profile(f.hull, {
        { 0.10, 0.05, 0.05, 0.50 }, { 0.30, 0.085, 0.09, 0.51 }, { 0.62, 0.07, 0.10, 0.42 }, { 0.88, 0.03, 0.05, 0.27 },
    })
    f:brace({ 0.13, 0.47, 0.16 }, { 0.11, 0.40, 0.56 }, 0.035)
    f:brace({ 0.11, 0.40, 0.56 }, { 0.06, 0.24, 0.84 }, 0.035)
    -- Drive trunks, half the ship's length, each breathing through a scoop
    local trunk = {
        { -0.36, 0.105, 0.19, -0.02, 0.56 }, { -0.12, 0.18, 0.32, 0, 0.58 }, { 0.30, 0.22, 0.42, 0.02, 0.60 },
        { 0.74, 0.21, 0.40, 0.02, 0.60 }, { 0.90, 0.17, 0.33, 0.02, 0.60 },
    }
    f:profile(f.hull, trunk, true)
    f:lathe(f.trim, 0.56, -0.02, {
        { -0.352, 0.03 }, { -0.352, 0.15 }, { -0.41, 0.17 }, { -0.43, 0.20 }, { -0.42, 0.235 }, { -0.33, 0.25 },
    }, 16)
    f.trim:addPrism(f:point(0.56, -0.02, -0.40), f.l * 0.10, { radiusA = f.h * 0.012, radiusB = f.h * 0.085,
        sides = 12, mirror = true })
    f:ports(trunk, 0.05, 0.02, 0.50, 7, 0.045)
    f:box(f.trim, 0.815, -0.13, 0.30, 0.012, 0.030, 0.30, true)
    f:vent(0.60, 0.44, 0.46, 0.10, 0.16, 6)
    -- Pylons: a broad one ahead, and pumps between the drives
    f:wing(f.hull, { { 0.16, 0.24, 0.17, 0.08, 0.06 }, { 0.50, 0.19, 0.13, 0.02, 0.10 } })
    f:wing(f.trim, { { 0.16, 0.05, 0.22, 0.08, -0.04 }, { 0.48, 0.04, 0.17, 0.02, 0.02 } })
    f:wing(f.hull, { { 0.10, 0.10, 0.12, 0.10, 0.64 }, { 0.50, 0.11, 0.14, 0.04, 0.66 } })
    f:manifold(0.83, 0.60, 0.10, 0.86)
    -- Canards forward, blades aft
    f:wing(f.hull, { { 0.14, 0.12, 0.08, -0.02, -0.62 }, { 0.62, 0.035, 0.03, -0.12, -0.44 } })
    f:wing(f.hull, { { 0.72, 0.24, 0.12, 0.12, 0.52 }, { 1.05, 0.12, 0.08, 0.72, 0.76 }, { 1.18, 0.03, 0.03, 1.10, 0.96 } })
    f:wing(f.hull, { { 0.72, 0.16, 0.10, -0.12, 0.58 }, { 0.96, 0.05, 0.05, -0.62, 0.78 } })
    f:box(f.glow, 1.18, 1.10, 0.95, 0.012, 0.035, 0.028, true)
    -- The crate, strapped into its cradle
    f.hull:addBeveledBox(f:point(0, -0.72, 0.10), f:point(0.26, 0.30, 0.22), 0.06 * f.h, { ao = 0.95 })
    for _, z in ipairs({ -0.03, 0.10, 0.23 }) do
        f.trim:addBeveledBox(f:point(0, -0.72, z), f:point(0.275, 0.325, 0.013), 0.07 * f.h, { ao = 0.7 })
        f:box(f.trim, 0.279, -0.62, z, 0.016, 0.06, 0.020, true)
    end
    f:box(f.trim, 0, -0.39, 0.10, 0.13, 0.05, 0.27)
    f:brace({ 0.16, -0.10, -0.12 }, { 0.22, -0.52, -0.06 }, 0.05)
    f:brace({ 0.16, -0.10, 0.34 }, { 0.22, -0.52, 0.27 }, 0.05)
    f:drive(0.60, 0.02, 1.10, 0.36, "vector")
end

-- Banshee: a throat between two fans of tuned aerials, spread from the wrist
-- of each boom like the fingers of a bat's wing.
---@param f ShipModelFrame
local function jammer(f)
    local body = {
        { -0.46, 0.10, 0.20 }, { -0.28, 0.24, 0.46 }, { 0.12, 0.31, 0.60, 0.04 },
        { 0.56, 0.25, 0.48, 0.02 }, { 0.84, 0.15, 0.28 },
    }
    f:profile(f.hull, body)
    f:canopy(0.58, 0.12)
    -- The horn: a corrugated bell, open to a lit throat
    f:lathe(f.trim, 0, -0.06, {
        { -0.50, 0.04 }, { -0.50, 0.17 }, { -0.57, 0.20 }, { -0.575, 0.26 }, { -0.635, 0.29 }, { -0.64, 0.35 },
        { -0.70, 0.39 }, { -0.705, 0.45 }, { -0.775, 0.52 }, { -0.79, 0.57 },
    }, 24)
    f:lathe(f.hull, 0, -0.06, {
        { -0.79, 0.57 }, { -0.80, 0.61 }, { -0.785, 0.65 }, { -0.745, 0.65 }, { -0.735, 0.58 }, { -0.62, 0.43 },
        { -0.52, 0.34 }, { -0.36, 0.31 },
    }, 24)
    f.glow:addPrism(f:point(0, -0.06, -0.505), f.l * 0.016, { radius = f.h * 0.115, sides = 16 })
    for i = 0, 5 do -- stays, from the lip to the collar
        local a = (i + 0.5) * math.pi / 3
        local c, d = math.cos(a) * f.h, math.sin(a) * f.h
        f.trim:addStrut({ c * 0.62, d * 0.62 - 0.06 * f.h, -0.755 * f.l }, { c * 0.40, d * 0.40 - 0.06 * f.h, -0.40 * f.l },
            f.h * 0.032, { sides = 6 })
    end
    f:lathe(f.trim, 0, -0.06, { { -0.45, 0.30 }, { -0.44, 0.44 }, { -0.39, 0.44 }, { -0.38, 0.30 } }, 16)
    -- Arm that carries the aerials. Its leading edge runs out flush with the
    -- housing of the first one.
    f:wing(f.hull, {
        { 0.12, 0.34, 0.24, 0, 0.14 }, { 0.42, 0.265, 0.20, 0.04, 0.065 },
        { 0.64, 0.186, 0.16, 0.08, -0.086 }, { 0.76, 0.084, 0.13, 0.10, -0.193 },
    })
    -- Each aerial: a housing in the arm's edge, a stiff lower mast, insulators,
    -- and a thin whip with a lamp at its end. Rows are the root, the bearing
    -- (degrees from dead ahead, outboard) and the length in half-beams. The
    -- leading one stands square to the hull; each one inboard of it points
    -- further astern, and its whip bends further aft.
    for _, tine in ipairs({
        { 0.765, -0.245, 90, 0.67 }, { 0.755, -0.155, 107, 0.66 }, { 0.725, -0.06, 124, 0.64 },
        { 0.670, 0.03, 141, 0.64 }, { 0.600, 0.11, 158, 0.70 },
    }) do
        local root = f:point(tine[1], 0.02 + 0.09 * tine[1], tine[2])
        local mast, whip = math.rad(tine[3]), math.rad(tine[3] + (tine[3] - 90) * 0.12)
        local reach = tine[4] * f.b
        ---@param from number[]
        ---@param bearing number
        ---@param distance number
        ---@return number[]
        local function along(from, bearing, distance)
            return { from[1] + math.sin(bearing) * distance, from[2], from[3] - math.cos(bearing) * distance }
        end
        local joint = along(root, mast, reach * 0.46)
        local tip = along(joint, whip, reach * 0.54)
        f.hull:addBeveledBox(along(root, mast, f.l * 0.02), { f.b * 0.043, f.h * 0.155, f.l * 0.09 }, f.h * 0.04,
            { mirror = true, foreScale = 0.72, yaw = -mast })
        f.hull:addStrut(root, joint, f.h * 0.058, { mirror = true, sides = 8 })
        f.trim:addStrut(joint, tip, f.h * 0.031, { mirror = true, sides = 6, ao = 0.95 })
        for i = 0, 2 do
            f.trim:addPrism(along(joint, whip, f.l * 0.022 * i), f.l * 0.011, { radius = f.h * (0.092 - i * 0.012),
                sides = 10, mirror = true, ao = 0.9, yaw = -whip })
        end
        f.trim:addPrism(along(tip, whip, f.l * -0.03), f.l * 0.018, { radius = f.h * 0.055, sides = 8, mirror = true,
            yaw = -whip })
        f.glow:addPrism(along(tip, whip, f.l * 0.012), f.l * 0.026, { radiusA = f.h * 0.014, radiusB = f.h * 0.040,
            sides = 8, mirror = true, yaw = -whip })
    end
    -- The bus that feeds them, along the arm
    f:conduit(f.trim, { { 0.27, 0.22, 0.10 }, { 0.44, 0.28, 0.05 }, { 0.62, 0.28, -0.06 }, { 0.73, 0.25, -0.19 } }, 0.040, 0.030)
    f:ports(body, 0.04, -0.12, 0.40, 6, 0.030)
    -- Dorsal and ventral stabilisers
    f:profile(f.hull, { { 0.18, 0.02, 0.10, 0.66 }, { 0.54, 0.035, 0.36, 0.86 }, { 0.90, 0.025, 0.24, 1.12 } })
    f:profile(f.hull, { { 0.24, 0.02, 0.08, -0.55 }, { 0.58, 0.03, 0.22, -0.70 }, { 0.84, 0.02, 0.12, -0.82 } })
    f:box(f.glow, 0, 1.36, 0.895, 0.010, 0.022, 0.018)
    f:profile(f.hull, { { 0.10, 0.07, 0.20, 0, 0.42 }, { 0.40, 0.13, 0.33, 0, 0.42 }, { 0.80, 0.085, 0.21, 0, 0.42 } }, true)
    f:vent(0.42, 0.33, 0.46, 0.065, 0.11, 6)
    f:manifold(0.80, 0.42, 0.10, 0.76)
    f:drive(0.42, 0, 0.95, 0.17, "impeller")
end

-- Gargoyle: a hunched shell with four arms, each ending in a gun platform.
-- It perches: lift nozzles under every platform hold it still, and the two
-- after ones carry drives of their own.
---@param f ShipModelFrame
local function sentinel(f)
    local body = {
        { -0.80, 0.18, 0.18, -0.26 }, { -0.52, 0.38, 0.40, -0.10 }, { -0.08, 0.52, 0.60, 0.08 },
        { 0.40, 0.46, 0.54, 0.16 }, { 0.76, 0.28, 0.32, 0.10 },
    }
    f:profile(f.hull, body)
    -- Overlapping back plates, each with its after edge lifted over the next
    for i, plate in ipairs({ { -0.50, 0.33, 0.27 }, { -0.24, 0.42, 0.52 }, { 0.03, 0.45, 0.64 }, { 0.30, 0.41, 0.64 } }) do
        local z, w, y = plate[1], plate[2], plate[3]
        f:profile(f.hull, {
            { z, w * 0.80, 0.05, y - 0.02 }, { z + 0.045, w * 0.97, 0.13, y + 0.03 },
            { z + 0.235, w * 1.04, 0.14, y + 0.09 }, { z + 0.275, w * 0.98, 0.09, y + 0.10 },
        })
        f:box(f.trim, 0, y + 0.06, z + 0.285, w * 0.80, 0.055, 0.020)
        f:box(f.trim, w * 0.72, y + 0.19, z + 0.13, 0.030, 0.045, 0.060, true)
        if i == 2 then f:box(f.glow, 0, y + 0.225, z + 0.10, 0.10, 0.012, 0.010) end
    end
    -- Brow and two eyes
    f:profile(f.hull, { { -0.90, 0.20, 0.05, 0.02 }, { -0.66, 0.36, 0.09, 0.22 }, { -0.44, 0.30, 0.08, 0.40 } })
    f:box(f.trim, 0, -0.08, -0.775, 0.19, 0.09, 0.03)
    f:box(f.glow, 0.105, -0.055, -0.805, 0.058, 0.022, 0.006, true)
    f:profile(f.hull, { { -0.86, 0.10, 0.05, -0.33 }, { -0.70, 0.20, 0.10, -0.40 }, { -0.36, 0.22, 0.10, -0.56 } })
    -- Ventral keel, with its own row of cooling slots
    f:profile(f.trim, { { -0.30, 0.10, 0.10, -0.50 }, { 0.10, 0.20, 0.16, -0.56 }, { 0.52, 0.14, 0.12, -0.42 } })
    f:ports(body, 0.06, 0.02, 0.24, 3, 0.035)
    for _, s in ipairs({ -1, 1 }) do
        local fore = s < 0
        local z, y = fore and -0.46 or 0.56, fore and -0.28 or 0.02
        local root = fore and -0.16 or 0.30
        f:wing(f.hull, {
            { 0.30, 0.17, 0.26, 0.02, root }, { 0.62, 0.12, 0.20, y * 0.4 + 0.18, (root + z) * 0.5 },
            { 0.88, 0.13, 0.18, y, z },
        })
        -- An elbow joint, and the ram that works it
        local bend = { 0.62, y * 0.4 + 0.18, (root + z) * 0.5 }
        f.trim:addPrism(f:point(unpack(bend)), f.l * 0.19, { radius = f.h * 0.235, sides = 12, mirror = true })
        f:brace({ 0.36, -0.22, root }, { 0.84, y - 0.10, z }, 0.055)
        f:brace({ 0.36, -0.22, root }, { 0.60, (y - 0.32) * 0.5, (root + z) * 0.5 }, 0.085)
        -- Gun platform at the wrist, with a lift nozzle under it
        f.trim:addPrism(f:point(0.92, y, z), f.h * 0.42, { axis = "y", radius = f.b * 0.20, sides = 16, mirror = true })
        f.hull:addPrism(f:point(0.92, y + 0.20, z), f.h * 0.16, { axis = "y", radiusA = f.b * 0.23, radiusB = f.b * 0.17,
            sides = 16, mirror = true })
        f.hull:addPrism(f:point(0.92, y - 0.15, z), f.h * 0.11, { axis = "y", radius = f.b * 0.215, sides = 16, mirror = true })
        f.trim:addPrism(f:point(0.92, y - 0.30, z), f.h * 0.20, { axis = "y", radiusA = f.b * 0.135, radiusB = f.b * 0.10,
            sides = 16, mirror = true, capA = false })
        for _, side in ipairs({ -1, 1 }) do
            f.glow:addTorus(f:point(side * 0.92, y - 0.02, z), f.b * 0.201, f.b * 0.005,
                { axis = "y", ringSegs = 24, tubeSegs = 4 })
            f.trim:addTorus(f:point(side * 0.92, y - 0.40, z), f.b * 0.128, f.b * 0.016,
                { axis = "y", ringSegs = 16, tubeSegs = 6 })
            f.glow:addPrism(f:point(side * 0.92, y - 0.24, z), f.h * 0.02, { axis = "y", radius = f.b * 0.075, sides = 16 })
        end
        for i = 0, 5 do -- shoes round the platform
            local a = (i + 0.5) * math.pi / 3
            f.trim:addBox({ f.b * (0.92 + 0.207 * math.cos(a)), f.h * (y + 0.07), f.l * z + f.b * 0.207 * math.sin(a) },
                { f.b * 0.020, f.h * 0.06, f.b * 0.038 }, { yaw = -a, mirror = true, ao = 0.75 })
        end
    end
    f:vent(0, 0.53, 0.66, 0.16, 0.08, 5)
    f:manifold(0.76, 0.30, 0.08, 0.72)
    f:drive(0.92, 0.02, 0.98, 0.18, "bell")
    f:drive(0.30, 0.08, 0.96, 0.20, "bell")
    f:drive(0, -0.22, 0.95, 0.15, "bell")
end

-- Gorgon: one great lens at the bow, and the feed lines that power it
-- coiling back over the hull.
---@param f ShipModelFrame
local function gazer(f)
    local body = {
        { -0.62, 0.30, 0.30 }, { -0.40, 0.50, 0.46 }, { 0.02, 0.56, 0.50 }, { 0.44, 0.64, 0.46 },
        { 0.74, 0.60, 0.40 }, { 0.90, 0.40, 0.28 },
    }
    f:profile(f.hull, body)
    -- A stepped spine from the lens to the bridge
    f:profile(f.hull, {
        { -0.44, 0.10, 0.07, 0.42 }, { -0.28, 0.20, 0.12, 0.47 }, { 0.10, 0.23, 0.13, 0.52 }, { 0.40, 0.17, 0.10, 0.50 },
    })
    f:vent(0, 0.62, -0.08, 0.10, 0.14, 7)
    f:profile(f.trim, { { -0.50, 0.12, 0.08, -0.44 }, { 0.00, 0.24, 0.14, -0.52 }, { 0.50, 0.20, 0.12, -0.46 } })
    f:bridge(0.62, 0.48, 0.24)
    f:ports(body, 0.03, -0.34, 0.06, 9, 0.024)
    -- The eye: a lens at the bottom of a stepped barrel, behind a segmented iris
    local r = 0.66
    f:lathe(f.trim, 0, 0, {
        { -0.80, 0.05 * r }, { -0.80, 0.52 * r }, { -0.86, 0.56 * r }, { -0.865, 0.66 * r }, { -0.92, 0.70 * r },
        { -0.925, 0.80 * r }, { -0.975, 0.86 * r }, { -0.98, 0.94 * r }, { -0.96, 1.0 * r }, { -0.63, 0.66 * r },
    }, 24)
    f.glow:addPrism(f:point(0, 0, -0.81), f.l * 0.03, { radiusA = r * f.h * 0.34, radiusB = r * f.h * 0.50, sides = 24 })
    f.glow:addTorus(f:point(0, 0, -0.893), r * f.h * 0.685, r * f.h * 0.014, { axis = "z", ringSegs = 32, tubeSegs = 4 })
    for i = 0, 7 do
        local a = i * math.pi / 4
        f.hull:addTorus(f:point(0, 0, -0.97), r * f.h * 1.02, r * f.h * 0.15, {
            axis = "z", ringSegs = 6, tubeSegs = 6, minorRy = f.l * 0.050, arcStart = a + 0.06, arcEnd = a + math.pi / 4 - 0.06,
        })
        -- The iris's rams, down the outside of the barrel
        local c, d = math.cos(a) * f.h * r, math.sin(a) * f.h * r
        f.trim:addStrut({ c * 0.98, d * 0.98, -0.93 * f.l }, { c * 0.76, d * 0.76, -0.64 * f.l }, f.h * 0.030, { sides = 6 })
    end
    f:lathe(f.trim, 0, 0, { { -0.665, 0.40 }, { -0.655, 0.54 }, { -0.61, 0.54 }, { -0.60, 0.40 } }, 20)
    -- Feed lines: each leaves the iris, bows outward and dives into a socket
    -- in the hull, with a lit band round it at its widest
    for _, path in ipairs({
        { { 0.20, 0.54, -0.92 }, { 0.46, 0.98, -0.60 }, { 0.52, 1.02, -0.30 }, { 0.40, 0.78, -0.04 }, { 0.34, 0.42, 0.14 } },
        { { 0.38, 0.30, -0.92 }, { 0.84, 0.56, -0.62 }, { 0.98, 0.62, -0.26 }, { 0.88, 0.44, 0.08 }, { 0.56, 0.24, 0.28 } },
        { { 0.39, -0.24, -0.92 }, { 0.88, -0.48, -0.66 }, { 1.06, -0.54, -0.28 }, { 0.94, -0.38, 0.10 }, { 0.56, -0.20, 0.32 } },
        { { 0.20, -0.54, -0.92 }, { 0.42, -0.96, -0.64 }, { 0.50, -1.00, -0.34 }, { 0.42, -0.74, -0.04 }, { 0.34, -0.40, 0.14 } },
    }) do
        f:conduit(f.hull, path, 0.098, 0.074)
        local mid, socket = path[3], path[5]
        f.glow:addPrism(f:point(mid[1], mid[2], mid[3] - 0.004), f.l * 0.007, { radius = f.h * 0.121, sides = 12, mirror = true })
        f.trim:addPrism(f:point(unpack(socket)), f.l * 0.07, { radius = f.h * 0.16, sides = 10, mirror = true })
    end
    -- Drive blocks on the quarters, intakes ahead and heat sinks above
    local block = {
        { 0.12, 0.08, 0.14, 0, 0.70 }, { 0.42, 0.20, 0.38, 0, 0.74 }, { 0.86, 0.17, 0.33, 0, 0.72 },
    }
    f:profile(f.hull, block, true)
    f:profile(f.trim, { { 0.10, 0.045, 0.09, 0, 0.72 }, { 0.30, 0.10, 0.16, 0, 0.83 }, { 0.50, 0.04, 0.10, 0, 0.92 } }, true)
    f:ports(block, 0.04, 0.50, 0.72, 5, 0.040)
    f:vent(0.73, 0.39, 0.56, 0.10, 0.14, 6)
    f:manifold(0.885, 0.72, 0.12, 0.84)
    f:drive(0.72, 0, 1.03, 0.29)
    f:drive(0, -0.02, 1.08, 0.25)
end

-- Selkie: a smooth false skin in four shells, standing a hand's breadth off
-- the dark ship inside it.
---@param f ShipModelFrame
local function selkie(f)
    -- The ship inside
    local inner = {
        { -0.98, 0.10, 0.10 }, { -0.60, 0.40, 0.32 }, { 0, 0.60, 0.46 }, { 0.50, 0.62, 0.46 }, { 0.92, 0.40, 0.32 },
    }
    f:profile(f.trim, inner)
    -- Its skin: upper and lower shells either side of a lit seam
    f:profile(f.hull, {
        { -1.08, 0.05, 0.05, 0.06, 0.07 }, { -0.74, 0.20, 0.18, 0.20, 0.24 }, { -0.30, 0.31, 0.26, 0.32, 0.38 },
        { 0.02, 0.35, 0.28, 0.36, 0.44 },
    }, true)
    f:profile(f.hull, {
        { 0.07, 0.36, 0.29, 0.37, 0.45 }, { 0.46, 0.34, 0.27, 0.36, 0.45 }, { 0.80, 0.24, 0.19, 0.28, 0.38 },
        { 0.94, 0.14, 0.10, 0.22, 0.32 },
    }, true)
    f:profile(f.hull, {
        { -1.04, 0.05, 0.05, -0.10, 0.07 }, { -0.70, 0.21, 0.16, -0.22, 0.24 }, { -0.20, 0.34, 0.24, -0.34, 0.40 },
        { 0.40, 0.36, 0.25, -0.36, 0.44 }, { 0.80, 0.24, 0.17, -0.27, 0.38 }, { 0.94, 0.14, 0.09, -0.20, 0.32 },
    }, true)
    -- The seam: standoffs that hold the skin away, and light between them
    for i = 0, 10 do
        local z = -0.70 + i * 0.145
        f:box(f.glow, Frame.flank(inner, z) + 0.055, -0.01, z, 0.012, 0.018, 0.046, true)
        f:box(f.trim, Frame.flank(inner, z + 0.072) + 0.06, -0.01, z + 0.072, 0.045, 0.11, 0.013, true)
    end
    f:canopy(0.50, -0.44)
    -- The spine shows where the shells part: a coolant run and its vents
    f:profile(f.trim, { { -0.06, 0.05, 0.05, 0.52 }, { 0.14, 0.085, 0.10, 0.53 }, { 0.62, 0.075, 0.09, 0.47 }, { 0.86, 0.04, 0.05, 0.36 } })
    f:vent(0, 0.60, 0.34, 0.060, 0.17, 8)
    f:brace({ 0.105, 0.50, -0.04 }, { 0.115, 0.52, 0.42 }, 0.032)
    f:brace({ 0.115, 0.52, 0.42 }, { 0.085, 0.36, 0.84 }, 0.032)
    -- Flippers, each with a dark root the skin closes round
    f:wing(f.trim, { { 0.56, 0.20, 0.15, -0.12, 0.02 }, { 0.84, 0.13, 0.115, -0.25, 0.14 } })
    f:wing(f.hull, { { 0.66, 0.26, 0.11, -0.16, 0.02 }, { 1.02, 0.18, 0.08, -0.34, 0.24 }, { 1.26, 0.05, 0.03, -0.46, 0.50 } })
    f:wing(f.hull, { { 0.44, 0.18, 0.10, 0.20, 0.78 }, { 0.80, 0.10, 0.06, 0.38, 0.98 }, { 0.98, 0.03, 0.03, 0.46, 1.14 } })
    f:box(f.glow, 1.262, -0.46, 0.50, 0.008, 0.022, 0.034, true)
    f:box(f.glow, 0.982, 0.46, 1.14, 0.008, 0.022, 0.024, true)
    -- The guns it hides, behind shutters on the shoulders
    f:vent(0.42, 0.615, -0.10, 0.12, 0.10, 6)
    -- Drives, in a stern the skin does not reach
    f:profile(f.hull, { { 0.80, 0.16, 0.26, 0, 0.30 }, { 0.97, 0.13, 0.25, 0, 0.30 } }, true)
    f:manifold(0.90, 0.30, 0.10, 0.92)
    f:drive(0.30, 0, 1.08, 0.29, "vector")
end

-- Chimera: a keel with three open bays, and in each a part of a different
-- ship. Nothing matches, side to side or end to end.
---@param f ShipModelFrame
local function chimera(f)
    -- The keel, and a warship's prow on it
    f:profile(f.trim, { { -0.60, 0.20, 0.24 }, { -0.20, 0.24, 0.30 }, { 0.50, 0.26, 0.32 }, { 0.80, 0.24, 0.26 } })
    local prow = {
        { -1.08, 0.10, 0.16, -0.10 }, { -0.80, 0.36, 0.38, -0.04 }, { -0.50, 0.44, 0.46 }, { -0.34, 0.34, 0.36 },
    }
    f:profile(f.hull, prow)
    f:profile(f.hull, { { -1.00, 0.08, 0.06, -0.30 }, { -0.76, 0.22, 0.11, -0.42 }, { -0.44, 0.20, 0.09, -0.46 } })
    f:ports(prow, 0.02, -0.72, -0.48, 5, 0.028)
    f:canopy(0.42, -0.60)
    -- Bay frames, tied fore and aft by the lines that feed the bays
    for _, z in ipairs({ -0.30, 0.10, 0.50 }) do
        f.hull:addTorus(f:point(0, 0, z), f.h * 0.52, f.h * 0.075, { axis = "z", ringSegs = 16, tubeSegs = 6, minorRy = f.l * 0.026 })
        f:brace({ 0.20, 0.10, z }, { 0.62, 0.10, z }, 0.075)
        f:brace({ 0.20, -0.24, z }, { 0.56, -0.10, z }, 0.045)
        f:box(f.trim, 0.29, 0.30, z - 0.028, 0.034, 0.045, 0.012, true)
        f:box(f.glow, 0.29, 0.30, z - 0.042, 0.017, 0.018, 0.004, true)
    end
    f:conduit(f.trim, { { 0.18, -0.38, -0.40 }, { 0.25, -0.44, -0.10 }, { 0.25, -0.44, 0.30 }, { 0.22, -0.32, 0.62 } }, 0.055, 0.055)
    -- Port: a freighter's tank. Starboard: a gun deck. One each side.
    for i, z in ipairs({ -0.10, 0.30 }) do
        f.hull:addBeveledBox(f:point(-0.74, 0, z), f:point(0.28, 0.44, 0.16), 0.12 * f.b, { ao = i == 1 and 0.95 or 0.88 })
        for _, band in ipairs({ -0.09, 0.09 }) do
            f.trim:addBeveledBox(f:point(-0.74, 0, z + band), f:point(0.292, 0.462, 0.016), 0.122 * f.b, { ao = 0.7 })
            f:box(f.trim, -1.036, 0, z + band, 0.012, 0.07, 0.026)
        end
        f.trim:addPrism(f:point(-0.74, 0.46, z), f.h * 0.07, { axis = "y", radius = f.b * 0.085, sides = 12 })
        f:box(f.glow, -1.022, 0.18, z, 0.006, 0.030, 0.035)
    end
    f.trim:addStrut(f:point(-0.74, 0.55, -0.10), f:point(-0.74, 0.55, 0.30), f.h * 0.045, { sides = 8 })
    f:profile(f.hull, {
        { -0.56, 0.07, 0.10, -0.02, 0.72 }, { -0.28, 0.23, 0.28, 0, 0.74 }, { 0.20, 0.25, 0.32, 0, 0.74 },
        { 0.52, 0.17, 0.22, 0, 0.72 },
    })
    f:box(f.trim, 0.74, 0.29, -0.02, 0.15, 0.05, 0.16)
    for i = -2, 2 do f:box(f.trim, 0.74, 0.345, -0.02 + i * 0.058, 0.135, 0.018, 0.014) end
    f:box(f.trim, 0.975, 0.02, 0.05, 0.016, 0.075, 0.19)
    for i = -2, 2 do f:box(f.glow, 0.993, 0.02, 0.05 + i * 0.070, 0.004, 0.030, i % 2 == 0 and 0.026 or 0.016) end
    -- Dorsal: a harvester's folded arm over a repair bay
    f:profile(f.hull, { { -0.24, 0.10, 0.10, 0.50 }, { 0.04, 0.21, 0.18, 0.62 }, { 0.40, 0.18, 0.18, 0.62 }, { 0.58, 0.08, 0.10, 0.52 } })
    local shoulder, elbow, wrist = f:point(0.05, 0.76, 0.30), f:point(0.16, 1.18, 0.34), f:point(0.05, 1.02, -0.22)
    f.trim:addPrism(shoulder, f.h * 0.16, { axis = "y", radiusA = f.b * 0.13, radiusB = f.b * 0.09, sides = 12 })
    f.trim:addStrut(shoulder, elbow, f.h * 0.075, { sides = 8 })
    f.hull:addStrut(elbow, wrist, f.h * 0.060, { sides = 8 })
    f.trim:addPrism(elbow, f.b * 0.13, { axis = "x", radius = f.h * 0.120, sides = 16 })
    -- Its ram, its wrist, and three folded fingers round a work lamp
    f.trim:addStrut(f:point(0.13, 1.03, 0.30), f:point(0.10, 1.04, 0.02), f.h * 0.030, { sides = 6 })
    f.trim:addPrism(wrist, f.l * 0.045, { radius = f.h * 0.095, sides = 12 })
    for i = 0, 2 do
        local a = math.pi * (0.5 + i * 2 / 3)
        local c, d = math.cos(a) * f.h, math.sin(a) * f.h
        local knuckle = { wrist[1] + c * 0.125, wrist[2] + d * 0.125, wrist[3] - f.l * 0.060 }
        f.trim:addStrut({ wrist[1] + c * 0.06, wrist[2] + d * 0.06, wrist[3] - f.l * 0.015 }, knuckle, f.h * 0.028, { sides = 6 })
        f.trim:addStrut(knuckle, { wrist[1] + c * 0.045, wrist[2] + d * 0.045, wrist[3] - f.l * 0.125 }, f.h * 0.022, { sides = 6 })
    end
    f.glow:addPrism({ wrist[1], wrist[2], wrist[3] - f.l * 0.028 }, f.l * 0.014, { radius = f.h * 0.045, sides = 12 })
    -- Aft: two drives off one ship and a third off another
    f:profile(f.hull, { { 0.50, 0.34, 0.34 }, { 0.70, 0.66, 0.46 }, { 0.90, 0.56, 0.36 } })
    f:vent(0.40, 0.42, 0.77, 0.13, 0.08, 5)
    f:profile(f.trim, { { 0.60, 0.08, 0.08, 0.44 }, { 0.72, 0.13, 0.13, 0.46 }, { 0.92, 0.11, 0.11, 0.36 } })
    f:wing(f.hull, { { 0.50, 0.17, 0.14, 0, 0.72 }, { 1.02, 0.08, 0.07, -0.30, 0.90 } })
    f:box(f.glow, 1.022, -0.30, 0.90, 0.008, 0.030, 0.036, true)
    f:manifold(0.89, 0.46, 0.10, 0.86)
    f:drive(0.46, 0, 1.04, 0.27, "turbine")
    f:drive(0, 0.10, 1.12, 0.21, "blade")
end

-- Roc: a hangar under a pair of folded wings, and in each open bay a small
-- ship slung nose out.
---@param f ShipModelFrame
local function carrier(f)
    local body = {
        { -1.04, 0.05, 0.12, 0.02 }, { -0.74, 0.17, 0.38, 0.05 }, { -0.20, 0.24, 0.54, 0.05 },
        { 0.40, 0.27, 0.58, 0.05 }, { 0.80, 0.22, 0.42, 0.04 }, { 0.92, 0.14, 0.28, 0.04 },
    }
    f:profile(f.hull, body)
    f:bridge(0.80, 0.44, 0.13)
    -- A hooked beak, and the keel it runs back into
    f:profile(f.hull, { { -1.10, 0.02, 0.05, 0.06 }, { -0.90, 0.07, 0.10, 0.24 }, { -0.62, 0.10, 0.11, 0.42 }, { -0.34, 0.07, 0.07, 0.56 } })
    f:profile(f.trim, { { -0.78, 0.05, 0.06, -0.30 }, { -0.20, 0.13, 0.13, -0.47 }, { 0.50, 0.14, 0.13, -0.51 }, { 0.84, 0.07, 0.08, -0.36 } })
    f:ports(body, 0.06, -0.80, -0.44, 8, 0.022)
    -- Roof wings, three plates each, stepping down and back
    f:wing(f.hull, { { 0.14, 0.62, 0.16, 0.46, 0.10 }, { 0.58, 0.52, 0.15, 0.40, 0.18 }, { 0.80, 0.42, 0.11, 0.26, 0.28 } })
    f:wing(f.hull, { { 0.80, 0.36, 0.13, 0.24, 0.32 }, { 0.98, 0.27, 0.11, -0.02, 0.44 }, { 1.06, 0.18, 0.07, -0.28, 0.54 } })
    f:box(f.glow, 1.062, -0.28, 0.54, 0.006, 0.026, 0.060, true)
    -- Folded primaries: broad plates lying down the slope of the wing, the
    -- inmost longest, with a shorter covert over the root of each
    for i, plume in ipairs({ { 0.245, 0.615, 0.92 }, { 0.385, 0.580, 0.87 }, { 0.525, 0.540, 0.81 }, { 0.665, 0.475, 0.74 } }) do
        local x, y, tail = plume[1], plume[2], plume[3]
        local fore = 0.06 + i * 0.05
        f.hull:addBeveledBox(f:point(x, y, (fore + tail) * 0.5), f:point(0.066, 0.042, (tail - fore) * 0.5), f.h * 0.022,
            { mirror = true, roll = -0.20, aftScale = 0.80 })
        f.hull:addBeveledBox(f:point(x, y + 0.040, fore + 0.13), f:point(0.062, 0.036, 0.15), f.h * 0.022,
            { mirror = true, roll = -0.20, foreScale = 0.84 })
        f.trim:addBox(f:point(x, y + 0.042, (fore + tail) * 0.5 + 0.13), f:point(0.006, 0.012, (tail - fore) * 0.26),
            { mirror = true, ao = 0.6 })
    end
    f:vent(0.34, 0.605, -0.16, 0.11, 0.10, 7)
    -- The keel's back shows between them, with a coolant run down each side
    f:profile(f.trim, { { -0.34, 0.05, 0.05, 0.57 }, { -0.10, 0.09, 0.09, 0.61 }, { 0.24, 0.09, 0.09, 0.64 } })
    f:brace({ 0.115, 0.625, -0.22 }, { 0.115, 0.655, 0.60 }, 0.030)
    -- Bay: floor rail, back wall and cradle arms
    f:wing(f.hull, { { 0.16, 0.42, 0.10, -0.44, 0.22 }, { 0.70, 0.34, 0.08, -0.42, 0.28 } })
    local pod = { { 0.40, 0.22, 0.42, 0, 0.55 }, { 0.62, 0.24, 0.46, 0, 0.55 }, { 0.86, 0.18, 0.34, 0, 0.54 } }
    f:profile(f.hull, pod, true)
    f:ports(pod, -0.04, 0.50, 0.74, 5, 0.034)
    f:box(f.trim, 0.55, 0, 0.392, 0.19, 0.34, 0.018, true)
    for _, side in ipairs({ -1, 1 }) do -- floodlights either side of the bay door
        f:box(f.glow, 0.55 + side * 0.165, 0.10, 0.370, 0.010, 0.16, 0.005, true)
    end
    for i = 0, 5 do f:box(f.glow, 0.30 + i * 0.08, -0.33, -0.20, 0.014, 0.012, 0.012, true) end
    for _, x in ipairs({ 0.47, 0.63 }) do f:box(f.trim, x, -0.335, 0.10, 0.010, 0.022, 0.27, true) end
    for _, z in ipairs({ 0.06, 0.28 }) do -- a clamp: ram, yoke and two pads
        f:brace({ 0.55, 0.40, z }, { 0.55, 0.20, z }, 0.055)
        f:box(f.trim, 0.55, 0.205, z, 0.085, 0.028, 0.020, true)
        for _, side in ipairs({ -1, 1 }) do
            f:brace({ 0.55 + side * 0.080, 0.21, z }, { 0.55 + side * 0.068, 0.06, z }, 0.030)
        end
    end
    f:conduit(f.trim, { { 0.40, 0.26, 0.40 }, { 0.36, 0.30, 0.20 }, { 0.42, 0.24, 0.02 }, { 0.50, 0.12, -0.02 } }, 0.028, 0.022)
    -- The chicks
    f:profile(f.hull, {
        { -0.62, 0.012, 0.03, -0.06, 0.55 }, { -0.36, 0.055, 0.12, -0.03, 0.55 }, { 0.02, 0.075, 0.17, 0, 0.55 },
        { 0.34, 0.055, 0.11, 0, 0.55 },
    }, true)
    f:profile(f.glow, { { -0.27, 0.018, 0.02, 0.10, 0.55 }, { -0.16, 0.036, 0.035, 0.13, 0.55 }, { -0.04, 0.02, 0.02, 0.15, 0.55 } }, true)
    for _, s in ipairs({ -1, 1 }) do
        f:profile(f.trim, {
            { -0.02, 0.05, 0.035, -0.04, 0.55 + s * 0.08 }, { 0.14, 0.07, 0.03, -0.09, 0.55 + s * 0.13 },
            { 0.28, 0.02, 0.02, -0.12, 0.55 + s * 0.19 },
        }, true)
        f:brace({ 0.55 + s * 0.058, -0.05, -0.02 }, { 0.55 + s * 0.050, -0.06, -0.40 }, 0.018)
    end
    f:manifold(0.90, 0.54, 0.10, 0.84)
    f:drive(0.54, 0, 1.03, 0.27)
    f:drive(0, 0.02, 1.10, 0.24)
end

-- Cyclops: one enormous gun with an engine room bolted behind it. The
-- stern is a blank wall.
---@param f ShipModelFrame
local function siege(f)
    local axis = 0.16
    -- The bore: rifled steps down to a lit chamber, and a heavy muzzle ring
    f:lathe(f.trim, 0, axis, {
        { -0.82, 0.03 }, { -0.82, 0.18 }, { -0.88, 0.20 }, { -0.885, 0.25 }, { -0.95, 0.27 }, { -0.955, 0.32 },
        { -1.02, 0.34 }, { -1.025, 0.38 }, { -1.10, 0.41 },
    }, 24)
    f:lathe(f.hull, 0, axis, {
        { -1.10, 0.41 }, { -1.125, 0.44 }, { -1.125, 0.51 }, { -1.10, 0.55 }, { -1.02, 0.55 }, { -1.00, 0.50 },
        { -0.90, 0.48 }, { -0.88, 0.43 }, { -0.80, 0.40 },
    }, 24)
    f.glow:addPrism(f:point(0, axis, -0.825), f.l * 0.012, { radius = f.h * 0.145, sides = 20 })
    f.glow:addTorus(f:point(0, axis, -0.957), f.h * 0.318, f.h * 0.009, { axis = "z", ringSegs = 32, tubeSegs = 4 })
    -- The barrel: a dark sleeve in four jackets, each with a lit seam behind
    f:lathe(f.trim, 0, axis, { { -0.82, 0.40 }, { 0.10, 0.44 } }, 20)
    for i, z in ipairs({ -0.72, -0.51, -0.30, -0.09 }) do
        local r = 0.485 + i * 0.015
        f:lathe(f.hull, 0, axis, {
            { z - 0.070, 0.39 }, { z - 0.070, r - 0.03 }, { z - 0.058, r }, { z + 0.050, r + 0.01 },
            { z + 0.062, r - 0.02 }, { z + 0.062, 0.39 },
        }, 24)
        f.glow:addTorus(f:point(0, axis, z + 0.084), f.h * 0.432, f.h * 0.016, { axis = "z", ringSegs = 32, tubeSegs = 4 })
    end
    for i = 0, 7 do -- tension rods, jacket to jacket, and the lugs that pull them
        local a = (i + 0.5) * math.pi / 4
        local c, s = math.cos(a) * f.h, math.sin(a) * f.h
        f.trim:addStrut({ c * 0.465, axis * f.h + s * 0.465, -0.90 * f.l }, { c * 0.490, axis * f.h + s * 0.490, -0.04 * f.l },
            f.h * 0.026, { sides = 6, ao = 0.85 })
        f.trim:addStrut({ c * 0.545, axis * f.h + s * 0.545, -1.085 * f.l }, { c * 0.545, axis * f.h + s * 0.545, -1.035 * f.l },
            f.h * 0.040, { sides = 6, ao = 0.8 })
    end
    -- Recoil rails and the cheeks that carry them
    local cheek = {
        { -0.74, 0.07, 0.10, -0.28, 0.44 }, { -0.46, 0.17, 0.26, -0.22, 0.52 }, { 0.10, 0.30, 0.46, -0.10, 0.62 },
        { 0.56, 0.34, 0.60, 0, 0.62 }, { 0.84, 0.32, 0.56, 0, 0.60 },
    }
    f:profile(f.hull, cheek, true)
    f:ports(cheek, -0.17, -0.40, 0.04, 8, 0.020)
    f:brace({ 0.34, 0.54, -0.66 }, { 0.34, 0.66, 0.16 }, 0.042)
    f:brace({ 0.46, -0.12, -0.70 }, { 0.50, -0.10, 0.04 }, 0.045)
    -- Recoil cylinders, over the rails they ride on
    f.hull:addStrut(f:point(0.34, 0.587, -0.34), f:point(0.34, 0.655, 0.12), f.h * 0.085, { mirror = true, sides = 12 })
    f.trim:addPrism(f:point(0.34, 0.587, -0.345), f.l * 0.020, { radius = f.h * 0.10, sides = 12, mirror = true })
    f:box(f.trim, 0.31, 0.545, -0.655, 0.10, 0.060, 0.020, true)
    -- Breech and engine room
    f:profile(f.hull, {
        { -0.10, 0.44, 0.60, 0.12 }, { 0.12, 0.58, 0.82, 0.08 }, { 0.56, 0.62, 0.86, 0.04 }, { 0.86, 0.56, 0.74, 0 },
    })
    for i = 0, 2 do
        local z = 0.10 + i * 0.22
        f.hull:addBeveledBox(f:point(0, 0.92, z), f:point(0.30, 0.10, 0.08), f.h * 0.05)
        f:box(f.trim, 0, 1.025, z, 0.17, 0.012, 0.045)
        f:box(f.trim, 0.325, 0.93, z, 0.028, 0.055, 0.030, true)
        if i < 2 then f:vent(0, 0.915, z + 0.11, 0.22, 0.024, 2) end
        -- Side armour, standing off the cheeks on its bolts
        local plate = 0.24 + i * 0.20
        f.trim:addBeveledBox(f:point(0.985, -0.02, plate), f:point(0.034, 0.32, 0.078), f.h * 0.025, { mirror = true, ao = 0.72 })
        for _, s in ipairs({ -1, 1 }) do
            f.hull:addPrism(f:point(1.025, -0.02 + s * 0.22, plate), f.b * 0.030, { axis = "x", radius = f.h * 0.040, sides = 8, mirror = true })
        end
    end
    -- Power for the gun, from the engine room into the last jacket
    f:conduit(f.trim, { { 0.40, 0.80, 0.40 }, { 0.47, 0.84, 0.16 }, { 0.44, 0.70, -0.02 }, { 0.26, 0.40, -0.09 } }, 0.060, 0.050)
    -- The wheelhouse, tucked under the barrel
    f:profile(f.hull, { { -0.44, 0.10, 0.10, -0.56 }, { -0.26, 0.22, 0.20, -0.62 }, { 0.20, 0.26, 0.24, -0.62 }, { 0.62, 0.20, 0.16, -0.66 } })
    f:profile(f.glow, { { -0.425, 0.13, 0.018, -0.55 }, { -0.36, 0.19, 0.022, -0.56 } })
    f:brace({ 0.18, -0.46, -0.24 }, { 0.30, -0.22, -0.30 }, 0.050)
    -- The blank stern, framed and bolted on
    f.hull:addBeveledBox(f:point(0, 0.02, 0.90), f:point(0.94, 0.70, 0.05), f.h * 0.14)
    f.trim:addBeveledBox(f:point(0, 0.02, 0.862), f:point(0.965, 0.725, 0.014), f.h * 0.14, { ao = 0.68 })
    for _, y in ipairs({ -0.44, 0.48 }) do
        f.trim:addPrism(f:point(0.78, y, 0.952), f.l * 0.012, { radius = f.h * 0.060, sides = 8, mirror = true })
    end
    f:box(f.glow, 0.60, 0.56, 0.951, 0.060, 0.016, 0.003, true)
    f:drive(0.70, -0.24, 1.05, 0.22, "bell")
    f:drive(0.30, -0.36, 1.05, 0.19, "bell")
end

-- Nidhogg: jaws at the bow to hold on beside a rift, and behind them the
-- retorts where remnant is boiled down.
---@param f ShipModelFrame
local function refinery(f)
    f:profile(f.hull, {
        { -0.52, 0.26, 0.40 }, { -0.36, 0.38, 0.52 }, { 0.20, 0.30, 0.40 }, { 0.62, 0.42, 0.50 }, { 0.90, 0.32, 0.36 },
    })
    f:profile(f.trim, { { -0.40, 0.10, 0.10, -0.46 }, { 0.10, 0.17, 0.14, -0.40 }, { 0.66, 0.18, 0.14, -0.48 } })
    -- The throat: ribbed, and lit from the bottom
    f:lathe(f.trim, 0, 0, {
        { -0.55, 0.04 }, { -0.55, 0.24 }, { -0.60, 0.27 }, { -0.605, 0.33 }, { -0.655, 0.36 }, { -0.66, 0.41 }, { -0.72, 0.45 },
    }, 24)
    f:lathe(f.hull, 0, 0, {
        { -0.72, 0.45 }, { -0.735, 0.49 }, { -0.72, 0.54 }, { -0.67, 0.55 }, { -0.655, 0.50 }, { -0.56, 0.46 }, { -0.44, 0.46 },
    }, 24)
    f.glow:addPrism(f:point(0, 0, -0.556), f.l * 0.012, { radius = f.h * 0.20, sides = 20 })
    f.glow:addTorus(f:point(0, 0, -0.658), f.h * 0.408, f.h * 0.010, { axis = "z", ringSegs = 32, tubeSegs = 4 })
    -- Six hooked jaws round it, each worked by a ram
    for i = 0, 5 do
        local a = (i + 0.5) * math.pi / 3
        local c, s = math.cos(a) * f.h / f.b, math.sin(a)
        ---@param r number
        ---@param z number
        ---@return number[]
        local function at(r, z) return { c * r, s * r, z } end
        f:conduit(f.hull, { at(0.46, -0.40), at(0.92, -0.56), at(1.05, -0.78), at(0.90, -0.99), at(0.52, -1.12) }, 0.150, 0.050, true)
        f.trim:addStrut(f:point(unpack(at(0.56, -0.52))), f:point(unpack(at(0.72, -0.63))), f.h * 0.070, { sides = 10, ao = 0.8 })
        f.trim:addStrut(f:point(unpack(at(0.72, -0.63))), f:point(unpack(at(0.96, -0.80))), f.h * 0.036, { sides = 8 })
        -- A dark claw at the tip
        f.trim:addStrut(f:point(unpack(at(0.53, -1.117))), f:point(unpack(at(0.38, -1.165))), f.h * 0.034, { sides = 6 })
    end
    -- Retorts: three pairs of banded pressure vessels, piped to the spine
    for i, z in ipairs({ -0.16, 0.16, 0.48 }) do
        local r = f.h * (0.50 - 0.03 * i)
        f.hull:addPrism(f:point(0.70, 0.02, z), f.h * 1.02, { axis = "y", radius = r, sides = 16, mirror = true, capA = false, capB = false })
        for _, s in ipairs({ -1, 1 }) do
            -- Domed ends, in three courses, under a bolted hatch
            local y = 0.53
            for _, course in ipairs({ { 0.10, 1.0, 0.90 }, { 0.08, 0.90, 0.70 }, { 0.05, 0.70, 0.42 } }) do
                local near, far = course[2] * r, course[3] * r
                f.hull:addPrism(f:point(0.70, 0.02 + s * (y + course[1] * 0.5), z), f.h * course[1], {
                    axis = "y", radiusA = s > 0 and near or far, radiusB = s > 0 and far or near, sides = 16, mirror = true,
                    capA = false, capB = false })
                y = y + course[1]
            end
            f.trim:addPrism(f:point(0.70, 0.02 + s * (y + 0.02), z), f.h * 0.06, { axis = "y", radius = r * 0.34, sides = 12, mirror = true })
            f.trim:addPrism(f:point(0.70, 0.02 + s * 0.42, z), f.h * 0.07, { axis = "y", radius = r * 1.06, sides = 16, mirror = true })
            -- The pipe over: out of the hatch, across, and down into the spine
            f:conduit(f.trim, {
                { 0.70, s * 0.78, z }, { 0.65, s * 0.96, z + 0.015 }, { 0.44, s * 0.94, z + 0.05 },
                { 0.27, s * 0.68, z + 0.08 }, { 0.22, s * 0.34, z + 0.09 },
            }, 0.070, 0.060)
        end
        for k = 0, 7 do -- staves down the outside
            local a = (k + 0.5) * math.pi / 4
            local x, dz = 0.70 * f.b + math.cos(a) * r, z * f.l + math.sin(a) * r
            f.trim:addStrut({ x, -0.36 * f.h, dz }, { x, 0.40 * f.h, dz }, f.h * 0.022, { mirror = true, sides = 4, caps = false })
        end
        f.glow:addPrism(f:point(0.70, 0.02, z), f.h * 0.030, { axis = "y", radius = r * 1.015, sides = 16, mirror = true })
        -- The cradle that holds it to the keel
        f:brace({ 0.24, 0.16, z }, { 0.48, 0.16, z }, 0.085)
        f:brace({ 0.24, -0.14, z }, { 0.48, -0.14, z }, 0.085)
    end
    -- Stack and spine pipes
    f:brace({ 0.10, 0.52, -0.30 }, { 0.10, 0.54, 0.56 }, 0.060)
    f.trim:addPrism(f:point(0, 0.90, 0.34), f.h * 0.86, { axis = "y", radiusA = f.h * 0.17, radiusB = f.h * 0.12, sides = 16 })
    for _, ring in ipairs({ { 0.60, 0.20 }, { 0.94, 0.175 }, { 1.30, 0.155 } }) do
        f.hull:addPrism(f:point(0, ring[1], 0.34), f.h * 0.06, { axis = "y", radius = f.h * ring[2], sides = 16 })
    end
    f.glow:addPrism(f:point(0, 1.335, 0.34), f.h * 0.03, { axis = "y", radius = f.h * 0.085, sides = 16 })
    f:brace({ 0.06, 0.94, 0.34 }, { 0.20, 0.42, 0.16 }, 0.022)
    f:bridge(0.62, 0.70, 0.18)
    local nacelle = { { 0.58, 0.14, 0.28, 0, 0.44 }, { 0.90, 0.16, 0.32, 0, 0.46 } }
    f:profile(f.hull, nacelle, true)
    f:ports(nacelle, -0.02, 0.68, 0.84, 4, 0.024)
    f:vent(0.455, 0.32, 0.79, 0.085, 0.07, 5)
    f:manifold(0.90, 0.46, 0.10, 0.85)
    f:drive(0.46, 0, 1.04, 0.26, "bell")
end

--- Motes: a drift of cold sparks round nothing at all, each a splinter with
--- a light in it. Some still wear the husk they broke out of.
---@param f ShipModelFrame
local function motes(f)
    local golden = math.pi * (3 - math.sqrt(5))
    local count = 34
    for i = 0, count - 1 do
        local y = 1 - 2 * (i + 0.5) / count
        local ring, a = math.sqrt(1 - y * y), i * golden + f.variant * 6.28
        local out = 0.30 + 0.70 * ((i * 0.61803 + f.variant) % 1)
        local x, z = math.cos(a) * ring * out, math.sin(a) * ring * out
        local size = 0.016 + 0.020 * ((i * 0.7548) % 1)
        -- (each points its own way)
        local yaw, pitch = i * golden * 1.7, i * 1.13
        local long = size * 11
        local dx, dy = math.cos(yaw) * math.cos(pitch) * long * f.h / f.b, math.sin(pitch) * long
        local dz = math.sin(yaw) * math.cos(pitch) * long * f.h / f.l
        local from, to = { x - dx, y * out - dy, z - dz }, { x + dx, y * out + dy, z + dz }
        f:turned(f.glow, from, to, { { 0, 0.001 }, { 0.30, size * 0.62 }, { 0.42, size * 0.52 }, { 1, 0.001 } }, 5, true)
        if i % 2 == 0 then -- the husk, broken open at the light's thick end
            f:turned(f.hull, from, to, {
                { 0.13, size * 0.35 }, { 0.20, size * 1.05 }, { 0.31, size * 1.45 }, { 0.40, size * 1.20 }, { 0.41, size * 0.55 },
            }, 6, true)
            f:turned(f.trim, from, to, { { 0.45, size * 0.55 }, { 0.50, size * 1.0 }, { 0.66, size * 0.50 } }, 5, true)
        end
    end
end

--- A Gaunt: a long spine, and four pairs of limbs folded up and back over
--- it, each longer than the body.
---@param f ShipModelFrame
local function gaunt(f)
    f:profile(f.hull, {
        { -0.98, 0.015, 0.03, -0.17 }, { -0.88, 0.055, 0.075, -0.11 }, { -0.76, 0.088, 0.13, -0.06 }, { -0.64, 0.060, 0.10, 0.00 },
        { -0.54, 0.042, 0.08, 0.04 }, { -0.36, 0.085, 0.15, 0.10 }, { 0.00, 0.060, 0.11, 0.06 }, { 0.34, 0.066, 0.12, 0.00 },
        { 0.66, 0.030, 0.06, -0.06 }, { 1.00, 0.008, 0.015, -0.22 },
    })
    -- Jaws hung open under the skull
    f:conduit(f.hull, { { 0.075, -0.09, -0.74 }, { 0.088, -0.23, -0.84 }, { 0.050, -0.29, -0.96 }, { 0.012, -0.24, -1.05 } }, 0.034, 0.008)
    f:conduit(f.trim, { { 0.060, -0.11, -0.70 }, { 0.050, -0.27, -0.80 }, { 0.026, -0.31, -0.90 } }, 0.022, 0.006)
    -- A crest over the back of the skull
    f:turned(f.hull, { 0.040, 0.03, -0.74 }, { 0.085, 0.27, -0.50 }, { { 0, 0.034 }, { 0.35, 0.040 }, { 1, 0.004 } }, 6)
    for i = 0, 10 do -- the spine: a knuckle and a thorn to each joint
        local t = i / 10
        local z = -0.46 + t * 1.16
        local y = 0.235 - 0.225 * t
        local long = 0.17 * (1 - t * 0.7)
        f:turned(f.trim, { 0, y - 0.03, z }, { 0, y + long, z + 0.075 }, { { 0, 0.050 - 0.022 * t }, { 0.32, 0.034 - 0.015 * t }, { 1, 0.003 } }, 6, true)
    end
    for i = 0, 7 do -- ribs, open underneath
        local z = -0.42 + i * 0.115
        local w, top = 0.165 - 0.010 * i, 0.20 - i * 0.020
        f:conduit(f.trim, {
            { 0.018, top, z }, { w * 0.85, top - 0.08, z + 0.015 }, { w, top - 0.24, z + 0.01 }, { w * 0.42, top - 0.42 + i * 0.012, z - 0.03 },
        }, 0.024, 0.008)
    end
    for i = 0, 3 do
        local z = -0.40 + i * 0.24
        local lean = 0.30 + 0.06 * i
        local hip, knee = { 0.06, 0.08, z }, { 0.52 + 0.08 * (i % 2), 0.98 - 0.12 * i, z + lean * 0.5 }
        local wrist, tip = { 0.86 - 0.07 * i, -0.30, z - 0.10 + lean }, { 0.40, -0.98 + 0.06 * i, z - 0.36 }
        -- Long bones, thick at the joints and thin between them
        f:turned(f.hull, hip, knee, { { 0, 0.080 }, { 0.07, 0.085 }, { 0.20, 0.046 }, { 0.62, 0.036 }, { 0.90, 0.044 }, { 0.97, 0.066 }, { 1, 0.040 } }, 8)
        f:turned(f.hull, knee, wrist, { { 0, 0.040 }, { 0.03, 0.062 }, { 0.12, 0.036 }, { 0.70, 0.027 }, { 0.93, 0.032 }, { 0.98, 0.046 }, { 1, 0.028 } }, 8)
        f:turned(f.hull, wrist, tip, { { 0, 0.028 }, { 0.03, 0.042 }, { 0.10, 0.026 }, { 0.75, 0.018 }, { 1, 0.010 } }, 6)
        -- A spur past the elbow, a sinew under the thigh
        local dy, dz = knee[2] - hip[2], knee[3] - hip[3]
        f:turned(f.trim, knee, { knee[1] + 0.035, knee[2] + dy * 0.16, knee[3] + dz * 0.30 + 0.03 }, { { 0, 0.052 }, { 0.3, 0.040 }, { 1, 0.003 } }, 6)
        f:conduit(f.trim, { { 0.09, 0.00, z + 0.03 }, { 0.30, 0.38 - 0.04 * i, z + lean * 0.30 + 0.02 }, { knee[1] - 0.02, knee[2] - 0.10, knee[3] + 0.015 } }, 0.016, 0.009)
        -- Fingers, and the cold light between them
        local fx, fy, fz = (tip[1] - wrist[1]) * 0.16, (tip[2] - wrist[2]) * 0.16, (tip[3] - wrist[3]) * 0.16
        for k = -1, 1 do
            f:turned(f.trim, tip, { tip[1] + fx + k * 0.030, tip[2] + fy - 0.02 * (1 - math.abs(k)), tip[3] + fz + math.abs(k) * 0.014 },
                { { 0, 0.013 }, { 0.4, 0.012 }, { 1, 0.002 } }, 5)
        end
        f:turned(f.glow, { tip[1] - fx * 0.2, tip[2] - fy * 0.2, tip[3] - fz * 0.2 }, { tip[1] + fx * 0.5, tip[2] + fy * 0.5, tip[3] + fz * 0.5 },
            { { 0, 0.004 }, { 0.5, 0.018 }, { 1, 0.003 } }, 6)
    end
    for i = 0, 2 do -- eyes, if they are eyes: slits, each under a brow
        local x, y, z = 0.050 + i * 0.013, 0.005 + i * 0.024, -0.900 + i * 0.058
        f:turned(f.glow, { x, y, z - 0.022 }, { x + 0.016, y + 0.012, z + 0.026 }, { { 0, 0.002 }, { 0.4, 0.016 }, { 1, 0.002 } }, 6)
        f:turned(f.trim, { x - 0.006, y + 0.024, z - 0.026 }, { x + 0.014, y + 0.042, z + 0.034 }, { { 0, 0.004 }, { 0.5, 0.015 }, { 1, 0.004 } }, 5)
    end
end

--- A round body: rings along the keel, each `{ z, half width, half height, y }`
--- in shares of the frame, with nothing between them but smooth skin.
---@param f ShipModelFrame
---@param rings number[][]
local function body(f, rings)
    for i = 1, #rings - 1 do
        local a, b = rings[i], rings[i + 1]
        f.hull:addPrism(f:point(0, (a[4] + b[4]) / 2, (a[1] + b[1]) / 2), (b[1] - a[1]) * f.l, {
            axis = "z", rxA = a[2] * f.b, ryA = a[3] * f.h, rxB = b[2] * f.b, ryB = b[3] * f.h, sides = 32,
            ao = 0.95, capA = i == 1, capB = i == #rings - 1 })
    end
end

--- A Drifter: one soft mass, lights moving under its skin, and what trails
--- behind it.
---@param f ShipModelFrame
local function drifter(f)
    -- Lamps under the skin, in long slow swirls from its nose to its tail
    ---@param z number
    ---@return number, number
    local function girth(z)
        local t = math.max(0, math.min(1, (z + 1) / 1.8))
        local swell = math.sin(math.pi * t ^ 0.72) ^ 0.75
        return 0.84 * swell, 0.92 * swell
    end
    local rings = {} ---@type number[][]
    for i = 0, 26 do
        local z = -0.998 + 1.79 * i / 26
        local gx, gy = girth(z)
        rings[#rings + 1] = { z, math.max(0.01, gx), math.max(0.01, gy), 0.05 }
    end
    body(f, rings)
    for arm = 0, 10 do
        for i = 0, 27 do
            local z = -0.90 + 1.55 * (i + (arm % 2) * 0.5) / 28
            local a = arm / 11 * 2 * math.pi + z * 1.9
            local gx, gy = girth(z)
            local size = 0.010 + 0.022 * ((i * 0.618 + arm * 0.37) % 1) ^ 2
            f.glow:addPrism(f:point(math.cos(a) * gx, 0.05 + math.sin(a) * gy, z), f.b * size * 3.2, {
                axis = "z", radiusA = f.b * size, radiusB = f.b * size * 0.3, sides = 6 })
        end
    end
    -- Tendrils, each bending its own way
    for i = 0, 8 do
        local a = i / 9 * 2 * math.pi + 0.3
        local root = f:point(math.cos(a) * 0.22, math.sin(a) * 0.24, 0.52)
        local knee = f:point(math.cos(a + 0.4) * 0.40, math.sin(a + 0.4) * 0.44, 0.92 + 0.10 * (i % 3))
        local tip = f:point(math.cos(a + 1.1) * 0.30, math.sin(a + 1.1) * 0.34, 1.35 + 0.22 * (i % 4))
        f.hull:addStrut(root, knee, f.b * 0.050, { sides = 7 })
        f.trim:addStrut(knee, tip, f.b * 0.026, { sides = 6 })
        f.glow:addPrism(tip, f.b * 0.10, { axis = "z", radiusA = f.b * 0.030, radiusB = f.b * 0.006, sides = 6 })
    end
end

--- The Unmaker: a hole with no edge to it. Nothing on it shines but a few
--- stars that are nearly gone.
---@param f ShipModelFrame
local function unmaker(f)
    local rows = {} ---@type number[][]
    for i = 0, 20 do
        local z = -math.cos(math.pi * i / 20)
        local r = math.max(0.01, math.sqrt(math.max(0, 1 - z * z)))
        rows[#rows + 1] = { z, r, r, 0 }
    end
    body(f, rows)
    -- Ragged: thin pieces of the same dark, standing out all round
    local golden = math.pi * (3 - math.sqrt(5))
    for i = 0, 89 do
        local y = 1 - 2 * (i + 0.5) / 90
        local ring, a = math.sqrt(1 - y * y), i * golden + f.variant * 6.28
        local out = 1.05 + 0.55 * ((i * 0.61803) % 1) ^ 2
        local from = { math.cos(a) * ring * f.b * 0.85, y * f.h * 0.85, math.sin(a) * ring * f.l * 0.85 }
        local to = { math.cos(a + 0.18) * ring * f.b * out, y * f.h * out, math.sin(a + 0.18) * ring * f.l * out }
        f.hull:addStrut(from, to, f.b * (0.035 + 0.05 * ((i * 0.7548) % 1)), { sides = 5 })
        if i % 9 == 0 then f.glow:addPrism(to, f.b * 0.016, { radiusA = f.b * 0.006, radiusB = f.b * 0.001, sides = 5 }) end
    end
end

--- The Attendant: a robe, narrow shoulders, no face, and hands that hold
--- something shut. It stands along the ship's up.
---@param f ShipModelFrame
local function attendant(f)
    -- (bottom to top: height, and how wide)
    local robe = { { -1.00, 0.62 }, { -0.80, 0.50 }, { -0.40, 0.36 }, { 0.05, 0.27 }, { 0.40, 0.25 }, { 0.60, 0.34 }, { 0.68, 0.16 },
        { 0.74, 0.10 } }
    for i = 1, #robe - 1 do
        local a, b = robe[i], robe[i + 1]
        f.hull:addPrism(f:point(0, (a[1] + b[1]) / 2, 0), (b[1] - a[1]) * f.h, { axis = "y",
            radiusA = a[2] * f.b, radiusB = b[2] * f.b, sides = 32 })
    end
    for i = 0, 11 do -- folds
        local a = i / 12 * 2 * math.pi
        f.trim:addStrut({ math.cos(a) * 0.66 * f.b, -1.02 * f.h, math.sin(a) * 0.66 * f.b },
            { math.cos(a) * 0.26 * f.b, 0.38 * f.h, math.sin(a) * 0.26 * f.b }, f.b * 0.030, { sides = 5 })
    end
    f.hull:addPrism(f:point(0, 0.84, 0), f.h * 0.22, { axis = "y", radiusA = f.b * 0.13, radiusB = f.b * 0.08, sides = 14 })
    -- A ring behind the head, broken at the top
    f.glow:addTorus({ 0, 0.84 * f.h, 0.14 * f.b }, f.b * 0.34, f.b * 0.012, { axis = "z", ringSegs = 48, tubeSegs = 4,
        arcStart = math.pi * 0.58, arcEnd = math.pi * 2.42 })
    -- Arms, too long, and what is between the hands
    f.hull:addStrut({ 0.32 * f.b, 0.58 * f.h, 0 }, { 0.62 * f.b, 0.14 * f.h, -0.30 * f.b }, f.b * 0.060, { mirror = true, sides = 8 })
    f.hull:addStrut({ 0.62 * f.b, 0.14 * f.h, -0.30 * f.b }, { 0.12 * f.b, 0.02 * f.h, -0.86 * f.b }, f.b * 0.044, { mirror = true, sides = 8 })
    f.glow:addPrism({ 0, 0.02 * f.h, -0.86 * f.b }, f.h * 0.34, { axis = "y", radiusA = f.b * 0.010, radiusB = f.b * 0.030, sides = 6 })
end

return {
    BOW_MUZZLE = BOW_MUZZLE,
    interceptor = interceptor,
    escort = escort,
    naval = naval,
    freighter = freighter,
    industrial = industrial,
    harvester = harvester,
    extractor = extractor,
    survey = survey,
    twin = twin,
    courier = courier,
    jammer = jammer,
    sentinel = sentinel,
    gazer = gazer,
    selkie = selkie,
    chimera = chimera,
    carrier = carrier,
    siege = siege,
    refinery = refinery,
    motes = motes,
    gaunt = gaunt,
    drifter = drifter,
    unmaker = unmaker,
    attendant = attendant,
}
