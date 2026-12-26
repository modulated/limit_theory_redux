--- Capital ship and supercarrier procedural hull builders.
local Frame = require("Shared.Gen.Models.ShipModels.Frame")

-- Tiamat: seven cradles along the back, and at the bow the arch that opens
-- the way for the fleet behind it.
---@param f ShipModelFrame
local function flagship(f)
    local trunk = {
        { -0.66, 0.16, 0.18, -0.22 }, { -0.44, 0.34, 0.32, -0.18 }, { 0.04, 0.46, 0.46, -0.12 },
        { 0.48, 0.52, 0.50, -0.08 }, { 0.80, 0.42, 0.40, -0.06 }, { 0.92, 0.28, 0.28, -0.04 },
    }
    f:profile(f.hull, trunk)
    f:profile(f.trim, { { -0.60, 0.13, 0.08, 0.02 }, { -0.36, 0.27, 0.12, 0.18 }, { 0.10, 0.36, 0.14, 0.32 }, { 0.60, 0.38, 0.14, 0.36 } })
    f:ports(trunk, -0.19, -0.58, -0.22, 8, 0.020)
    for k = 1, 4 do
        f:inhabit(f:cheek(trunk, k), k)
        f:inhabit(f:cheek(trunk, k, true), k + 10, 0.44)
    end
    -- The arch: two horns, scaled, that nearly meet
    local c = f:point(0, 0.04, -0.72)
    local r = f.b * 0.80
    ---@param a number
    ---@return number
    local function thick(a) -- from the root at the bottom to the tip, 0 to 1
        return r * (0.030 + 0.085 * math.sin(math.min(1, a * 1.25 + 0.22) * math.pi) ^ 0.8 * (1 - a * 0.35))
    end
    ---@param t number
    ---@param size number
    ---@param out number
    ---@param deep number
    ---@return number[][]
    local function across(t, size, out, deep)
        local a = -math.pi * 0.5 + 0.03 + t * math.pi * 0.905
        local cs, sn = math.cos(a), math.sin(a)
        return { { c[1] + cs * (r + out), c[2] + sn * (r + out), c[3] }, { cs * size, sn * size, 0 }, { 0, 0, -deep } }
    end
    local scales = 11
    ---@type number[][][], number[][][], number[][][]
    local horn, lining, ridge = {}, {}, {}
    for i = 0, scales - 1 do
        local t0, t1 = i / scales, (i + 1) / scales
        local s0, s1 = thick(t0), thick(t1)
        horn[#horn + 1] = across(t0 + 0.002, s0 * 0.86, 0, f.l * 0.046 * (1 - t0 * 0.55))
        horn[#horn + 1] = across(t0 + 0.012, s0 * 1.04, 0, f.l * 0.054 * (1 - t0 * 0.55))
        horn[#horn + 1] = across(t1 - 0.006, s1 * 0.94, 0, f.l * 0.047 * (1 - t1 * 0.55))
    end
    horn[#horn + 1] = across(1.012, r * 0.004, 0, f.l * 0.002)
    for i = 0, 36 do
        local t = i / 36 * 0.985
        lining[i + 1] = across(t, r * 0.012, -thick(t) * 0.99, f.l * 0.0065)
        ridge[i + 1] = across(t, r * 0.014, thick(t) * 1.02, f.l * 0.011 * (1 - t * 0.5))
    end
    f.hull:addSkin(horn, 10, { mirror = true })
    f.glow:addSkin(lining, 4, { mirror = true })
    f.trim:addSkin(ridge, 6, { mirror = true, ao = 0.7 })
    f.trim:addPrism(f:point(0, -1.355, -0.72), f.b * 0.13, { axis = "x", radius = f.h * 0.17, sides = 12 }) -- where the roots join
    -- The arms that carry it, each in a socket at both ends
    local arm = { { 0, 0.150 }, { 0.10, 0.150 }, { 0.12, 0.105 }, { 0.50, 0.078 }, { 0.84, 0.074 }, { 0.86, 0.110 }, { 1, 0.110 } }
    for _, ends in ipairs({
        { { 0.14, -0.24, -0.52 }, { 0.30, -1.26, -0.72 } },
        { { 0.24, -0.14, -0.40 }, { 0.74, -0.30, -0.72 } },
        { { 0.24, 0.02, -0.34 }, { 0.62, 0.72, -0.72 } },
    }) do
        f:turned(f.hull, ends[1], ends[2], arm, 10)
    end
    f:conduit(f.trim, { { 0.28, -0.24, -0.34 }, { 0.44, -0.34, -0.50 }, { 0.60, -0.42, -0.62 }, { 0.70, -0.46, -0.71 } }, 0.034, 0.024)
    -- The eye at the bow that the way is opened from
    f:lathe(f.trim, 0, -0.22, {
        { -0.70, 0.02 }, { -0.70, 0.10 }, { -0.735, 0.115 }, { -0.738, 0.145 }, { -0.775, 0.165 },
    }, 20)
    f:lathe(f.hull, 0, -0.22, {
        { -0.775, 0.165 }, { -0.785, 0.185 }, { -0.777, 0.210 }, { -0.758, 0.212 }, { -0.753, 0.185 }, { -0.735, 0.185 }, { -0.690, 0.220 }, { -0.560, 0.310 },
    }, 20)
    f.glow:addPrism(f:point(0, -0.22, -0.703), f.l * 0.008, { radius = f.h * 0.090, sides = 16 })
    -- Seven cradles, the middle one tallest: a cup, a lit gap, and a cap
    -- held over it on six prongs
    for i = 1, 7 do
        local z = -0.34 + (i - 1) * 0.145
        local lift = 0.30 + 0.12 * math.min(1, (z + 0.40) * 2.2)
        local s = 0.165 + (i == 4 and 0.055 or 0)
        local foot, top = { 0, lift, z }, { 0, lift + (i == 4 and 0.60 or 0.48), z }
        f:turned(f.hull, foot, top, {
            { 0, s * 1.32 }, { 0.15, s * 1.32 }, { 0.19, s * 1.20 }, { 0.42, s * 1.02 }, { 0.44, s * 1.16 }, { 0.52, s * 1.16 }, { 0.53, s * 0.86 },
        }, 16, true)
        f:turned(f.glow, foot, top, { { 0.52, s * 0.80 }, { 0.68, s * 0.80 } }, 16, true)
        f:turned(f.trim, foot, top, {
            { 0.66, s * 0.84 }, { 0.665, s * 1.10 }, { 0.71, s * 1.13 }, { 0.82, s * 0.98 }, { 0.91, s * 0.66 }, { 0.96, s * 0.30 }, { 1, s * 0.05 },
        }, 16, true)
        for k = 0, 5 do
            local a = (k + 0.5) * math.pi / 3
            local cs, sn = math.cos(a) * s * f.h, math.sin(a) * s * f.h
            local y, tall = lift * f.h, (top[2] - lift) * f.h
            f.hull:addStrut({ cs * 1.20, y + tall * 0.30, z * f.l + sn * 1.20 }, { cs * 1.08, y + tall * 0.74, z * f.l + sn * 1.08 },
                s * f.h * 0.085, { sides = 5 })
        end
    end
    -- Service lines either side of them
    f:conduit(f.trim, { { 0.17, 0.10, -0.50 }, { 0.215, 0.29, -0.30 }, { 0.245, 0.425, 0.00 }, { 0.255, 0.485, 0.34 }, { 0.255, 0.44, 0.62 } }, 0.030, 0.034)
    -- Mantle: broad, layered, swept like a robe, with a rolled leading edge
    -- and pleats down it
    f:wing(f.hull, { { 0.34, 0.50, 0.24, -0.10, 0.34 }, { 0.66, 0.36, 0.18, -0.14, 0.50 }, { 0.98, 0.17, 0.10, -0.10, 0.76 }, { 1.08, 0.06, 0.05, 0.02, 0.98 } })
    f:wing(f.hull, { { 0.36, 0.24, 0.12, 0.18, 0.50 }, { 0.62, 0.16, 0.09, 0.16, 0.62 }, { 0.80, 0.06, 0.05, 0.22, 0.78 } })
    f:conduit(f.hull, { { 0.36, -0.10, -0.14 }, { 0.66, -0.14, 0.15 }, { 0.98, -0.10, 0.60 }, { 1.075, 0.02, 0.92 } }, 0.070, 0.022)
    for i, pleat in ipairs({ { 0.50, 0.060, 0.26, 0.90 }, { 0.62, 0.030, 0.30, 0.90 }, { 0.74, 0.005, 0.42, 0.90 }, { 0.86, -0.025, 0.56, 0.91 }, { 0.96, -0.025, 0.68, 0.93 } }) do
        local x, y, fore, aft = pleat[1], pleat[2], pleat[3], pleat[4]
        f.trim:addBeveledBox(f:point(x, y, (fore + aft) * 0.5), f:point(0.036, 0.030 - i * 0.002, (aft - fore) * 0.5), f.h * 0.014,
            { mirror = true, roll = -0.10, aftScale = 0.70, ao = 0.75 })
    end
    for i = 0, 6 do f:box(f.glow, 0.42 + i * 0.07, 0.09 - i * 0.012, 0.18 + i * 0.075, 0.006, 0.006, 0.020, true) end
    f:manifold(0.90, 0.22, 0.02, 0.86)
    f:cowl(0.57, -0.10, 1.03, 0.255)
    f:drive(0.57, -0.10, 1.03, 0.255)
    f:cowl(0.23, -0.06, 1.08, 0.235)
    f:drive(0.23, -0.06, 1.08, 0.235)
end

-- Cetus: a whale of a hull with two siege guns in its flanks and four
-- anchor legs folded beneath.
---@param f ShipModelFrame
local function siegePlatform(f)
    local trunk = {
        { -0.98, 0.20, 0.22, -0.18 }, { -0.76, 0.44, 0.46, -0.08 }, { -0.36, 0.56, 0.64, 0.02 },
        { 0.10, 0.54, 0.66, 0.06 }, { 0.50, 0.40, 0.48, 0.08 }, { 0.82, 0.24, 0.28, 0.08 }, { 0.92, 0.18, 0.20, 0.08 },
    }
    f:profile(f.hull, trunk)
    -- Brow and mouth line
    f:profile(f.hull, { { -1.02, 0.17, 0.07, 0.04 }, { -0.80, 0.36, 0.12, 0.30 }, { -0.48, 0.40, 0.13, 0.54 }, { -0.10, 0.28, 0.10, 0.68 } })
    f:profile(f.glow, { { -0.965, 0.19, 0.016, -0.14 }, { -0.85, 0.345, 0.016, -0.10 }, { -0.70, 0.47, 0.014, -0.06 } })
    f:ports(trunk, 0.10, -0.66, -0.40, 6, 0.022)
    for k = 2, 5 do
        f:inhabit(f:cheek(trunk, k), k)
        f:inhabit(f:cheek(trunk, k, true), k + 10)
    end
    -- The pleats of its throat
    for _, x in ipairs({ 0.045, 0.125, 0.205, 0.285 }) do
        f:conduit(f.trim, {
            { x * 0.40, -0.395, -0.970 }, { x * 0.82, -0.540, -0.76 }, { x, -0.622, -0.36 }, { x, -0.605, 0.10 }, { x * 0.76, -0.405, 0.48 },
        }, 0.026, 0.020)
    end
    f:bridge(0.86, 0.20, 0.17)
    -- Blowhole: a flash vent behind the bridge
    f:turned(f.trim, { 0, 0.50, 0.54 }, { 0, 0.66, 0.55 }, { { 0, 0.19 }, { 0.62, 0.17 }, { 0.72, 0.19 }, { 1, 0.17 }, { 1, 0.115 }, { 0.80, 0.105 } }, 16, true)
    f:turned(f.glow, { 0, 0.50, 0.54 }, { 0, 0.66, 0.55 }, { { 0.78, 0.100 }, { 0.84, 0.100 } }, 12, true)
    -- Siege guns: a rifled bore with a chamber alight at the bottom
    local gx, gy, r = 0.76, 0.14, 0.19
    f:lathe(f.trim, gx, gy, {
        { -0.90, r * 0.06 }, { -0.90, r * 0.50 }, { -0.935, r * 0.53 }, { -0.938, r * 0.64 }, { -0.975, r * 0.68 }, { -0.978, r * 0.79 }, { -1.035, r * 0.88 },
    }, 20)
    f:lathe(f.hull, gx, gy, {
        { -1.035, r * 0.88 }, { -1.050, r * 0.98 }, { -1.050, r * 1.14 }, { -1.035, r * 1.26 }, { -0.985, r * 1.28 }, { -0.980, r * 1.08 },
        { -0.965, r * 1.08 }, { -0.960, r * 1.26 }, { -0.930, r * 1.22 }, { -0.905, r * 0.90 }, { -0.895, r * 0.80 },
    }, 20)
    f:lathe(f.trim, gx, gy, { { -0.92, r * 0.80 }, { -0.20, r * 0.97 } }, 18)
    f.glow:addPrism(f:point(gx, gy, -0.903), f.l * 0.008, { radius = f.h * r * 0.44, sides = 16, mirror = true })
    for i, z in ipairs({ -0.70, -0.54, -0.38 }) do
        local o = r * (1.20 + i * 0.05)
        f:lathe(f.hull, gx, gy, {
            { z - 0.050, r * 0.84 }, { z - 0.050, o - 0.022 }, { z - 0.040, o }, { z + 0.036, o + 0.006 }, { z + 0.046, o - 0.018 }, { z + 0.046, r * 0.84 },
        }, 20)
        f:turned(f.glow, { gx, gy, z + 0.058 }, { gx, gy, z + 0.072 }, { { 0, r * 1.05 }, { 1, r * 1.05 } }, 20)
    end
    for i = 0, 3 do -- tension rods from the muzzle back to the housing
        local a = (i + 0.5) * math.pi / 2
        local cx, cy = gx * f.b + math.cos(a) * r * 1.13 * f.h, gy * f.h + math.sin(a) * r * 1.13 * f.h
        f.trim:addStrut({ cx, cy, -0.94 * f.l }, { cx, cy, -0.20 * f.l }, f.h * 0.017, { mirror = true, sides = 6 })
    end
    local housing = {
        { -0.26, 0.15, 0.25, 0.12, 0.76 }, { -0.18, 0.20, 0.33, 0.12, 0.755 }, { 0, 0.25, 0.42, 0.10, 0.74 }, { 0.40, 0.23, 0.38, 0.08, 0.70 },
        { 0.62, 0.14, 0.24, 0.06, 0.62 }, { 0.72, 0.06, 0.12, 0.06, 0.56 },
    }
    f:profile(f.hull, housing, true)
    f:ports(housing, 0.10, 0.44, 0.60, 4, 0.020)
    for k = 2, 4 do
        f:inhabit(f:cheek(housing, k), k + 20, 0.30)
        f:inhabit(f:cheek(housing, k, true), k + 30, 0.44)
    end
    -- Recoil cylinders over each gun, and the feed from the hull
    f:turned(f.hull, { gx, 0.50, -0.30 }, { gx, 0.53, 0.18 }, { { 0, 0.050 }, { 0.02, 0.075 }, { 0.90, 0.075 }, { 1, 0.045 } }, 12)
    f:turned(f.trim, { gx, 0.44, -0.56 }, { gx, 0.50, -0.29 }, { { 0, 0.038 }, { 1, 0.038 } }, 8, false, 2.7)
    f:box(f.trim, gx, 0.42, -0.56, 0.045, 0.085, 0.018, true)
    f:conduit(f.trim, { { 0.36, 0.52, 0.16 }, { 0.46, 0.62, 0.14 }, { 0.58, 0.60, 0.18 }, { 0.65, 0.44, 0.22 } }, 0.050, 0.044)
    f:conduit(f.trim, { { 0.34, 0.48, 0.28 }, { 0.44, 0.58, 0.27 }, { 0.55, 0.56, 0.30 }, { 0.62, 0.40, 0.33 } }, 0.050, 0.044)
    for i = 0, 2 do -- armour on the housing, stood off on bolts
        local z = 0.02 + i * 0.155
        local x = Frame.flank(housing, z) + 0.012
        f.trim:addBeveledBox(f:point(x, 0.09, z), f:point(0.022, 0.17, 0.064), f.h * 0.022, { mirror = true, ao = 0.72 })
        for _, s in ipairs({ -1, 1 }) do
            f.hull:addPrism(f:point(x + 0.022, 0.09 + s * 0.11, z), f.b * 0.022, { axis = "x", radius = f.h * 0.024, sides = 8, mirror = true })
        end
    end
    -- Anchor legs: thigh, knee drum, a ram down the shin, and a clawed foot
    for _, leg in ipairs({ { 0.46, -0.50, 0.92, -0.70 }, { 0.42, 0.28, 0.90, 0.50 } }) do
        local mid = (leg[2] + leg[4]) * 0.5
        local hip, knee = { leg[1], -0.36, leg[2] }, { leg[3], -0.62, mid }
        local ankle = { leg[3] + 0.075, -1.16, leg[4] - (leg[4] - mid) * 0.12 }
        f:turned(f.hull, hip, knee, { { 0, 0.18 }, { 0.14, 0.18 }, { 0.18, 0.135 }, { 0.72, 0.105 }, { 0.80, 0.135 }, { 1, 0.13 } }, 10)
        f:turned(f.hull, knee, ankle, { { 0, 0.12 }, { 0.10, 0.125 }, { 0.50, 0.100 }, { 0.54, 0.118 }, { 0.62, 0.118 }, { 0.63, 0.07 } }, 10)
        f:turned(f.trim, knee, ankle, { { 0.60, 0.064 }, { 1, 0.064 } }, 10, false, 2.75)
        f:turned(f.trim, { leg[1] + 0.16, -0.56, leg[2] + (mid - leg[2]) * 0.4 }, { leg[3] + 0.02, -0.92, mid + (leg[4] - mid) * 0.45 },
            { { 0, 0.050 }, { 0.55, 0.050 }, { 0.56, 0.028 }, { 1, 0.028 } }, 8)
        f.trim:addPrism(f:point(unpack(knee)), f.b * 0.095, { axis = "z", radius = f.h * 0.155, sides = 16, mirror = true })
        f.hull:addPrism(f:point(unpack(knee)), f.b * 0.125, { axis = "z", radius = f.h * 0.080, sides = 12, mirror = true })
        local foot = { leg[3] + 0.08, -1.10, leg[4] }
        local sole = { foot[1], -1.325, foot[3] }
        f:turned(f.hull, foot, sole, { { 0, 0.09 }, { 0.12, 0.13 }, { 0.40, 0.15 }, { 0.72, 0.25 }, { 0.90, 0.27 }, { 1, 0.25 }, { 1, 0.19 }, { 0.93, 0.18 } }, 16)
        f:turned(f.glow, foot, sole, { { 0.91, 0.165 }, { 0.955, 0.165 } }, 16)
        for k = 0, 3 do
            local a = (k + 0.5) * math.pi / 2
            local cs, sn = math.cos(a) * f.h, math.sin(a) * f.h
            f:turned(f.trim, { foot[1] + cs * 0.17 / f.b, -1.19, foot[3] + sn * 0.17 / f.l }, { foot[1] + cs * 0.37 / f.b, -1.40, foot[3] + sn * 0.37 / f.l },
                { { 0, 0.050 }, { 0.45, 0.046 }, { 1, 0.006 } }, 6)
        end
    end
    -- Flukes, two plates each
    f:wing(f.hull, { { 0.14, 0.17, 0.11, 0.10, 0.74 }, { 0.52, 0.13, 0.09, 0.18, 0.88 }, { 0.86, 0.04, 0.04, 0.30, 1.08 } })
    f:wing(f.trim, { { 0.20, 0.10, 0.05, 0.215, 0.80 }, { 0.50, 0.075, 0.04, 0.265, 0.92 }, { 0.72, 0.02, 0.02, 0.310, 1.04 } })
    f:conduit(f.hull, { { 0.16, 0.10, 0.575 }, { 0.52, 0.18, 0.750 }, { 0.86, 0.30, 1.040 }, { 0.90, 0.32, 1.120 } }, 0.050, 0.014)
    f:cowl(0.325, -0.06, 1.02, 0.225)
    f:drive(0.325, -0.06, 1.02, 0.225)
    f:cowl(0, 0.36, 1.05, 0.185)
    f:drive(0, 0.36, 1.05, 0.185)
end

-- Ouroboros: the hull is the ring, scaled like a snake, its head closing on
-- its own tail at the bow. The crew live in the middle.
---@param f ShipModelFrame
local function jumpBreaker(f)
    local rx, rz = f.b * 0.80, f.l * 0.80
    ---@param a number angle from the bow
    ---@param out number in half-beams
    ---@param y number
    ---@return number[]
    local function on(a, out, y)
        return { math.sin(a) * (rx + out * f.b) / f.b, y, -math.cos(a) * (rz + out * f.b) / f.l }
    end
    ---@param a number
    ---@param w number half-width, in half-beams
    ---@param h number half-height
    ---@param y number|nil
    ---@return number[][]
    local function across(a, w, h, y)
        return { f:point(unpack(on(a, 0, y or 0))), { math.sin(a) * w * f.b, 0, -math.cos(a) * w * f.b }, { 0, h * f.h, 0 } }
    end
    -- The body, thick behind the head and thin at the tail, each scale
    -- standing proud over the front of the one behind it
    local first, last = 0.27, 2 * math.pi - 0.24
    ---@param t number
    ---@return number, number
    local function girth(t) return 0.170 - 0.108 * t ^ 1.7, 0.40 - 0.24 * t ^ 1.7 end
    local n = 30
    local step = (last - first) / n
    ---@type number[][][]
    local skin = {}
    for i = 0, n - 1 do
        local t = i / (n - 1)
        local a = first + i * step
        local w, h = girth(t)
        skin[#skin + 1] = across(a + step * 0.02, w * 0.90, h * 0.88)
        skin[#skin + 1] = across(a + step * 0.40, w * 0.99, h * 0.98)
        skin[#skin + 1] = across(a + step * 0.88, w * 1.03, h * 1.04)
        skin[#skin + 1] = across(a + step * 0.96, w * 0.96, h * 0.96)
        -- A thorn raked back over the next, and the light along the inside
        f:turned(f.trim, on(a + step * 0.25, 0, h * 0.88), on(a + step * 1.18, 0, h * 1.02 + 0.15 * (1 - t * 0.65)),
            { { 0, 0.085 * (1 - t * 0.5) }, { 0.45, 0.062 * (1 - t * 0.5) }, { 1, 0.005 } }, 6, true)
        f:turned(f.glow, on(a + step * 0.22, -w * 1.0, 0), on(a + step * 0.80, -w * 1.03, 0),
            { { 0, 0.012 }, { 0.12, 0.034 }, { 0.88, 0.034 }, { 1, 0.012 } }, 6, true)
        -- Decks along the outside of each scale
        local a1, a2, o1, o2, y1, y2 = a + step * 0.42, a + step * 0.86, w * 0.958, w * 0.990, h * 0.24, h * 0.26
        f:inhabit(f:face(on(a2, o2, -y2), on(a1, o1, -y1), on(a1, o1, y1), on(a2, o2, y2)), i + 1, i % 5 == 2 and 0 or 0.44, true)
        if i % 5 == 2 then -- a clamp round it, where the coil inside is fed
            f.trim:addSkin({ across(a + step * 0.42, w * 1.01, h * 1.00), across(a + step * 0.44, w * 1.09, h * 1.10),
                across(a + step * 0.60, w * 1.09, h * 1.10), across(a + step * 0.62, w * 1.01, h * 1.00) }, 12, { ao = 0.7 })
        end
    end
    -- The tail runs into the mouth
    skin[#skin + 1] = across(last + 0.10, 0.050, 0.120)
    skin[#skin + 1] = across(last + 0.36, 0.022, 0.050)
    f.hull:addSkin(skin, 12)
    -- The head: skull and jaw, open round it
    f.hull:addSkin({
        across(-0.125, 0.045, 0.040, 0.165), across(-0.105, 0.085, 0.085, 0.185), across(-0.02, 0.135, 0.130, 0.245),
        across(0.07, 0.190, 0.185, 0.275), across(0.16, 0.215, 0.250, 0.220), across(0.26, 0.195, 0.330, 0.110), across(0.36, 0.165, 0.360, 0.030),
    }, 12)
    f.hull:addSkin({
        across(-0.100, 0.040, 0.035, -0.255), across(-0.080, 0.075, 0.060, -0.270), across(0.02, 0.120, 0.085, -0.285),
        across(0.12, 0.165, 0.120, -0.265), across(0.24, 0.180, 0.200, -0.180), across(0.34, 0.160, 0.260, -0.090),
    }, 12)
    for _, s in ipairs({ -1, 1 }) do
        -- Brow, eye, horn, fang and the hinge of the jaw, on either side
        f:turned(f.trim, on(0.00, s * 0.115, 0.345), on(0.19, s * 0.200, 0.385), { { 0, 0.020 }, { 0.4, 0.055 }, { 1, 0.030 } }, 6, true)
        f:turned(f.glow, on(0.030, s * 0.142, 0.290), on(0.105, s * 0.186, 0.300), { { 0, 0.006 }, { 0.45, 0.050 }, { 1, 0.006 } }, 8, true)
        f:turned(f.hull, on(0.17, s * 0.130, 0.34), on(0.44, s * 0.215, 0.72), { { 0, 0.085 }, { 0.12, 0.095 }, { 0.16, 0.070 }, { 0.6, 0.044 }, { 1, 0.005 } }, 8, true)
        f:turned(f.trim, on(-0.055, s * 0.085, 0.14), on(-0.020, s * 0.078, -0.155), { { 0, 0.038 }, { 0.4, 0.028 }, { 1, 0.003 } }, 6, true)
        f:turned(f.trim, on(-0.050, s * 0.062, -0.24), on(-0.030, s * 0.066, -0.06), { { 0, 0.026 }, { 1, 0.003 } }, 6, true)
        f:turned(f.trim, on(0.225, s * 0.145, -0.05), on(0.225, s * 0.212, -0.05), { { 0, 0.11 }, { 0.8, 0.11 }, { 1, 0.075 } }, 12, true)
    end
    -- Decks for the guns, the same height on the thin side as on the thick
    -- (each just wider than its pad, at the sockets in hulls.toml)
    for _, deck in ipairs({ { 0.697, -0.395, 0.52 }, { 0.80, 0.026, 0.42 }, { 0.736, 0.316, 0.34 } }) do
        f:turned(f.hull, { deck[1], -0.30, deck[2] }, { deck[1], 0.44, deck[2] }, {
            { 0, deck[3] * 0.45 }, { 0.55, deck[3] * 0.94 }, { 0.72, deck[3] * 1.04 }, { 0.92, deck[3] * 1.04 }, { 1, deck[3] },
        }, 16)
    end
    -- Spurs, as wide on the thin side as on the thick: the guns are placed by
    -- the hull's middle, and it has to lie on the keel
    f:turned(f.hull, { 0.80, 0, 0 }, { 1.05, 0, 0 }, { { 0, 0.11 }, { 0.66, 0.095 }, { 0.70, 0.060 }, { 1, 0.050 } }, 10)
    f:turned(f.hull, { 1.05, 0, -0.085 }, { 1.05, 0, 0.085 }, { { 0, 0.03 }, { 0.12, 0.085 }, { 0.42, 0.095 }, { 0.43, 0.070 }, { 0.57, 0.070 }, { 0.58, 0.095 }, { 0.88, 0.085 }, { 1, 0.03 } }, 12)
    f:turned(f.glow, { 1.05, 0, -0.085 }, { 1.05, 0, 0.085 }, { { 0.44, 0.080 }, { 0.56, 0.080 } }, 12)
    -- The hub
    local hub = {
        { -0.40, 0.07, 0.16 }, { -0.26, 0.19, 0.40 }, { 0.04, 0.25, 0.56 }, { 0.30, 0.20, 0.44 }, { 0.72, 0.13, 0.28 },
    }
    f:profile(f.hull, hub)
    f:ports(hub, 0.10, -0.20, 0.02, 5, 0.030)
    for k = 1, 4 do
        f:inhabit(f:cheek(hub, k), k + 40, 0.44)
        f:inhabit(f:cheek(hub, k, true), k + 50, 0.44)
    end
    f:ports(hub, 0.06, 0.34, 0.56, 5, 0.026)
    f:bridge(0.62, 0.06, 0.12)
    f:vent(0, 0.445, 0.44, 0.085, 0.050, 4)
    -- The coil round the hub, on eight blocks
    f.trim:addTorus({ 0, 0, 0 }, f.b * 0.38, f.b * 0.022, { axis = "y", ringSegs = 48, tubeSegs = 8 })
    f.glow:addTorus({ 0, 0, 0 }, f.b * 0.355, f.b * 0.007, { axis = "y", ringSegs = 48, tubeSegs = 4 })
    for i = 0, 7 do
        local a = (i + 0.5) * math.pi / 4
        f.hull:addBeveledBox({ math.sin(a) * f.b * 0.385, 0, math.cos(a) * f.b * 0.385 }, { f.b * 0.040, f.h * 0.115, f.b * 0.034 }, f.b * 0.012, { yaw = a })
    end
    -- Spokes, with a feed line along each
    local spoke = { { 0, 0.17 }, { 0.16, 0.17 }, { 0.19, 0.115 }, { 0.50, 0.090 }, { 0.82, 0.105 }, { 0.85, 0.16 }, { 1, 0.16 } }
    for _, ends in ipairs({ { { 0.16, 0, -0.12 }, { 0.68, 0, -0.30 } }, { { 0.18, 0, 0.14 }, { 0.70, 0, 0.29 } } }) do
        local p, q = ends[1], ends[2]
        f:turned(f.hull, p, q, spoke, 10)
        f:conduit(f.trim, { { p[1] + 0.05, 0.16, p[3] }, { (p[1] + q[1]) * 0.5, 0.135, (p[3] + q[3]) * 0.5 }, { q[1] - 0.02, 0.19, q[3] } }, 0.034, 0.030)
    end
    -- Drives stand on the ring's after quarter
    f:profile(f.hull, { { 0.56, 0.05, 0.14, 0, 0.44 }, { 0.68, 0.105, 0.36, 0, 0.42 }, { 0.80, 0.110, 0.38, 0, 0.42 }, { 0.88, 0.085, 0.27, 0, 0.42 } }, true)
    f:profile(f.hull, { { 0.60, 0.08, 0.22 }, { 0.72, 0.120, 0.40 }, { 0.82, 0.120, 0.40 }, { 0.90, 0.090, 0.28 } })
    f:vent(0.42, 0.365, 0.74, 0.055, 0.045, 4)
    f:conduit(f.trim, { { 0.06, 0.26, 0.84 }, { 0.17, 0.33, 0.86 }, { 0.27, 0.33, 0.84 }, { 0.36, 0.24, 0.82 } }, 0.040, 0.040)
    f:cowl(0.42, 0, 1.04, 0.28)
    f:drive(0.42, 0, 1.04, 0.28)
    f:cowl(0, 0, 1.06, 0.30)
    f:drive(0, 0, 1.06, 0.30)
end

-- Apophis: a condenser on a long thin spine, and four sails that open round
-- it when the ship stands close to a star.
---@param f ShipModelFrame
local function sunHarvester(f)
    local spine = {
        { -0.56, 0.06, 0.20 }, { -0.44, 0.11, 0.36 }, { -0.10, 0.09, 0.28 }, { 0.40, 0.09, 0.28 },
        { 0.72, 0.13, 0.42 }, { 0.90, 0.09, 0.30 },
    }
    f:profile(f.hull, spine)
    -- Platforms beside it for the guns, at the sockets in hulls.toml
    for _, deck in ipairs({ { 0.12, -0.0778, 0.285 }, { 0.14, 0.1556, 0.225 } }) do
        f:turned(f.hull, { deck[1] * 0.55, 0.02, deck[2] }, { deck[1], 0.40, deck[2] }, { { 0, 0.13 }, { 1, 0.15 } }, 10)
        f:turned(f.hull, { deck[1], 0.34, deck[2] }, { deck[1], 0.62, deck[2] }, {
            { 0, deck[3] * 0.50 }, { 0.50, deck[3] * 0.92 }, { 0.62, deck[3] * 1.04 }, { 0.90, deck[3] * 1.04 }, { 1, deck[3] },
        }, 16)
    end
    f:ports(spine, 0, -0.28, 0.30, 14, 0.024)
    for k = 1, 5 do
        f:inhabit(f:cheek(spine, k), k, 0.44)
        f:inhabit(f:cheek(spine, k, true), k + 10, 0.44)
    end
    -- The condenser: nested rings closing on one bright point
    for i, ring in ipairs({ { -0.98, 0.78 }, { -0.86, 0.66 }, { -0.74, 0.52 } }) do
        local z, r = ring[1], ring[2]
        f:lathe(f.hull, 0, 0, { -- a channel, open towards the point it feeds
            { z + 0.012, r - 0.075 }, { z - 0.016, r - 0.060 }, { z - 0.022, r - 0.02 }, { z - 0.018, r + 0.045 }, { z - 0.006, r + 0.075 },
            { z + 0.010, r + 0.075 }, { z + 0.020, r + 0.045 }, { z + 0.020, r - 0.045 }, { z + 0.012, r - 0.075 },
        }, 36)
        f.glow:addTorus(f:point(0, 0, z), f.h * (r - 0.078), f.h * 0.011, { axis = "z", ringSegs = 40, tubeSegs = 4 })
        for k = 0, 7 do -- mirrors on the ring
            local a = (k + (i % 2) * 0.5) * math.pi / 4
            local cs, sn = math.cos(a) * f.h / f.b, math.sin(a)
            f:turned(f.trim, { cs * (r + 0.05), sn * (r + 0.05), z }, { cs * (r + 0.135), sn * (r + 0.135), z - 0.012 },
                { { 0, 0.055 }, { 0.5, 0.062 }, { 1, 0.035 } }, 8, true)
        end
        for k = 0, 3 do
            local a = (k + 0.5) * math.pi / 2 + i * 0.12
            local cs, sn = math.cos(a) * f.h / f.b, math.sin(a)
            f:turned(f.trim, { cs * r, sn * r, z + 0.01 }, { cs * 0.23, sn * 0.23, -0.53 }, { { 0, 0.026 }, { 0.5, 0.032 }, { 1, 0.045 } }, 8, true)
        end
    end
    -- The point itself, held in a dish
    f:lathe(f.trim, 0, 0, { { -0.575, 0.03 }, { -0.580, 0.12 }, { -0.600, 0.22 }, { -0.640, 0.30 } }, 24)
    f:lathe(f.hull, 0, 0, { { -0.640, 0.30 }, { -0.646, 0.32 }, { -0.636, 0.335 }, { -0.580, 0.27 }, { -0.520, 0.22 } }, 24)
    ---@type number[][]
    local sun = {}
    for i = 0, 8 do
        local a = i * math.pi / 8
        sun[i + 1] = { 0.5 - math.cos(a) * 0.5, 0.002 + math.sin(a) * 0.125 }
    end
    local far = 0.125 * f.h / f.l
    f:turned(f.glow, { 0, 0, -0.71 - far }, { 0, 0, -0.71 + far }, sun, 16, true)
    for k = 0, 3 do
        local a = k * math.pi / 2
        local cs, sn = math.cos(a) * f.h / f.b, math.sin(a)
        f:conduit(f.trim, { { cs * 0.27, sn * 0.27, -0.62 }, { cs * 0.265, sn * 0.265, -0.70 }, { cs * 0.18, sn * 0.18, -0.755 }, { cs * 0.09, sn * 0.09, -0.775 } }, 0.026, 0.008, true)
    end
    -- Four sails: ribs, and foil stretched between them
    for _, s in ipairs({ -1, 1 }) do
        ---@type number[][]
        local tips = {}
        for i = 0, 4 do
            local t = i / 4
            local root = { 0.06, s * 0.24, -0.34 + t * 0.92 }
            local span = 0.99 - 0.16 * math.abs(t - 0.45)
            local tip = { span, s * (0.92 + 0.30 * math.sin(t * math.pi)), -0.60 + t * 1.32 }
            tips[#tips + 1] = f:point(unpack(root))
            tips[#tips + 1] = f:point(unpack(tip))
            f:turned(f.hull, root, tip, {
                { 0, 0.085 }, { 0.055, 0.085 }, { 0.065, 0.058 }, { 0.385, 0.044 }, { 0.390, 0.058 }, { 0.415, 0.058 }, { 0.420, 0.042 },
                { 0.685, 0.034 }, { 0.690, 0.048 }, { 0.712, 0.048 }, { 0.717, 0.032 }, { 1, 0.024 },
            }, 8)
            -- The hinge it folds on, and a lamp at the tip
            f:turned(f.trim, { root[1] + 0.012, root[2], root[3] - 0.022 }, { root[1] + 0.012, root[2], root[3] + 0.022 },
                { { 0, 0.080 }, { 0.08, 0.105 }, { 0.92, 0.105 }, { 1, 0.080 } }, 12)
            f:turned(f.trim, { tip[1], tip[2], tip[3] - 0.020 }, { tip[1], tip[2], tip[3] + 0.024 },
                { { 0, 0.012 }, { 0.3, 0.050 }, { 0.7, 0.050 }, { 1, 0.012 } }, 8)
        end
        for i = 0, 3 do
            local r1, t1, r2, t2 = tips[i * 2 + 1], tips[i * 2 + 2], tips[i * 2 + 3], tips[i * 2 + 4]
            ---@param u number
            ---@param v number
            ---@param lift number
            ---@return number[]
            local function at(u, v, lift)
                ---@type number[]
                local p = {}
                for q = 1, 3 do
                    local a, b = r1[q] + (t1[q] - r1[q]) * u, r2[q] + (t2[q] - r2[q]) * u
                    p[q] = a + (b - a) * v
                end
                p[2] = p[2] + lift * f.h * 0.010
                return p
            end
            -- Three panels a bay. Each is foil in a frame, and bellies
            -- towards the light
            for k = 0, 2 do
                local u0, u1 = 0.10 + k * 0.30, 0.10 + k * 0.30 + 0.275
                for m = 0, 2 do
                    local v0, v1 = 0.06 + m * 0.88 / 3, 0.06 + (m + 1) * 0.88 / 3
                    local l0, l1 = s * (m == 0 and 0 or 5), s * (m == 2 and 0 or 5)
                    local tone = 2.02 + 0.05 * ((i + k + m) % 3)
                    local foil = { tone, tone, tone + 0.07, tone + 0.07 }
                    f.trim:addQuadSym(at(u0, v1, l1 + 1), at(u1, v1, l1 + 1), at(u1, v0, l0 + 1), at(u0, v0, l0 + 1), 0.95, true, foil)
                    f.trim:addQuadSym(at(u0, v0, l0 - 1), at(u1, v0, l0 - 1), at(u1, v1, l1 - 1), at(u0, v1, l1 - 1), 0.75, true, foil)
                end
                for _, edge in ipairs({ { u0, 0.06, u1, 0.06 }, { u1, 0.06, u1, 0.94 }, { u1, 0.94, u0, 0.94 }, { u0, 0.94, u0, 0.06 } }) do
                    f.trim:addStrut(at(edge[1], edge[2], 0), at(edge[3], edge[4], 0), f.h * 0.016, { mirror = true, sides = 4, caps = false })
                end
            end
            -- What the foil gathers runs in along the gaps between panels
            for k = 1, 2 do
                local u = 0.0875 + k * 0.30
                f.glow:addStrut(at(u, 0.10, 0), at(u, 0.90, 0), f.h * 0.007, { mirror = true, sides = 4 })
            end
            f.glow:addStrut(t1, t2, f.h * 0.012, { mirror = true, sides = 4 })
        end
        f:conduit(f.trim, { { 0.050, s * 0.27, -0.40 }, { 0.056, s * 0.30, -0.10 }, { 0.056, s * 0.30, 0.30 }, { 0.060, s * 0.36, 0.60 } }, 0.034, 0.034)
    end
    f:bridge(0.44, 0.60, 0.09)
    -- Pressed lumps, racked along the keel, each in its cage
    for i = 0, 5 do
        local z = -0.24 + i * 0.13
        f:lathe(f.trim, 0, -0.44, { { z - 0.050, 0.05 }, { z - 0.046, 0.11 }, { z - 0.032, 0.16 }, { z - 0.012, 0.17 }, { z - 0.010, 0.12 } }, 14)
        f:lathe(f.trim, 0, -0.44, { { z + 0.010, 0.12 }, { z + 0.012, 0.17 }, { z + 0.032, 0.16 }, { z + 0.046, 0.11 }, { z + 0.050, 0.05 } }, 14)
        f:turned(f.glow, { 0, -0.44, z - 0.012 }, { 0, -0.44, z + 0.012 }, { { 0, 0.145 }, { 1, 0.145 } }, 14, true)
        f:brace({ 0.040, -0.24, z }, { 0.054, -0.46, z }, 0.024)
    end
    f:brace({ 0.054, -0.46, -0.31 }, { 0.054, -0.46, 0.48 }, 0.022)
    f:brace({ 0.022, -0.625, -0.31 }, { 0.022, -0.625, 0.48 }, 0.016)
    f:profile(f.hull, { { 0.58, 0.04, 0.14, 0, 0.20 }, { 0.70, 0.085, 0.33, 0, 0.20 }, { 0.82, 0.085, 0.33, 0, 0.20 }, { 0.90, 0.070, 0.24, 0, 0.20 } }, true)
    f:vent(0.20, 0.32, 0.76, 0.040, 0.045, 4)
    f:cowl(0.20, 0, 1.03, 0.26)
    f:drive(0.20, 0, 1.03, 0.26)
end

-- Leviathan: a dagger two decks thick at the edge and a city amidships. The
-- blade is cloven at the point, with the spinal beam's emitter in the cleft.
---@param f ShipModelFrame
local function dreadnought(f)
    -- Half-width of the blade, which steps out once at the shoulder
    ---@param z number
    ---@return number
    local function edge(z)
        if z < 0.06 then return 0.085 + (z + 1.0) * 0.515 end
        return math.min(1, 0.72 + (z - 0.09) * 0.40)
    end
    ---@param z number
    ---@param inner number
    ---@return number[]
    local function station(z, inner)
        local t = (z + 1) / 1.82
        local x, rim = edge(z), 0.060 + 0.050 * t
        local deck, keel = 0.095 + 0.255 * t, -0.105 - 0.310 * t
        return {
            z, inner, deck, inner + (x - inner) * 0.30, deck - 0.010, x - 0.012, rim, x, rim - 0.030,
            x, rim * 0.52, x - 0.034, rim * 0.42, x - 0.034, -rim * 0.42, x, -rim * 0.52,
            x, -rim + 0.030, x - 0.012, -rim, inner + (x - inner) * 0.34, keel + 0.010, inner, keel,
        }
    end
    -- The two points of the blade, then the blade
    local tines = { station(-1.0, 0.050), station(-0.86, 0.056), station(-0.655, 0.060) }
    f:shell(f.hull, tines)
    local blade = { station(-0.66, 0) }
    for _, z in ipairs({ -0.42, -0.18, 0.06, 0.09, 0.36, 0.60, 0.79 }) do blade[#blade + 1] = station(z, 0) end
    local stern = station(0.86, 0)
    for i = 4, 24, 2 do stern[i] = stern[i] * 0.93 end
    blade[#blade + 1] = stern
    f:shell(f.hull, blade)
    -- The emitter in the cleft: a barrel ringed with coils
    f:turned(f.trim, { 0, 0, -0.60 }, { 0, 0, -0.93 }, {
        { 0, 0.110 }, { 0.52, 0.098 }, { 0.54, 0.080 }, { 0.92, 0.072 }, { 0.94, 0.088 }, { 1, 0.082 }, { 1, 0.052 }, { 0.86, 0.046 },
    }, 16, true)
    f:turned(f.glow, { 0, 0, -0.60 }, { 0, 0, -0.93 }, { { 0.87, 0.045 }, { 0.90, 0.045 } }, 12, true)
    for i = 0, 3 do
        local z = -0.68 - i * 0.052
        f:turned(f.hull, { 0, 0, z }, { 0, 0, z - 0.022 }, { { 0, 0.100 }, { 0.15, 0.122 }, { 0.85, 0.122 }, { 1, 0.100 } }, 16, true)
        f:box(f.glow, 0.0495, 0, z - 0.036, 0.0015, 0.030, 0.006, true)
    end
    -- The trench round the edge: machinery in shadow, and a line of windows
    for k = 1, #blade - 2 do
        local wall = f:plate(blade, k, 6)
        if k ~= 4 then
            f:clutter(wall, 16, k, { 0.045, 0.34, 0.024 })
            f:windows(wall, 44, 1, k + 0.5, { 0.0040, 0.10 }, 0.34)
            -- Armour below the lip in long strakes, and the sheer line above
            local slope = f:plate(blade, k, 2)
            for i = 0, 2 do
                f:block(f.hull, slope, { (i + 0.5) / 3, 0.80, 0.150, 0.150, 0.012 }, 0.985)
            end
            f:clutter(slope, 9, k + 20, { 0.030, 0.035, 0.020 })
            f:windows(slope, 40, 2, k + 40, { 0.0035, 0.0045 }, 0.30)
            local under = f:plate(blade, k, 10)
            for i = 0, 1 do f:block(f.hull, under, { (i + 0.5) / 2, 0.24, 0.235, 0.160, 0.012 }, 0.985) end
            f:clutter(under, 9, k + 60, { 0.036, 0.05, 0.020 })
            f:windows(under, 40, 2, k + 80, { 0.0035, 0.0045 }, 0.26)
        end
    end
    -- The city: terraces stepping up and back, blunt end forward
    ---@param z1 number
    ---@param z2 number
    ---@param x1 number
    ---@param x2 number
    ---@param foot number
    ---@param top number
    ---@param lean number
    ---@param decks integer
    ---@param seed number
    local function terrace(z1, z2, x1, x2, foot, top, lean, decks, seed)
        local rake = 0.045
        local rows = {
            { z1, 0, foot, x1 * 0.90, foot, x1, foot - 0.02, 0, foot - 0.02 },
            { z1 + rake, 0, top, x1 * 0.94 - lean, top, x1 + 0.006, foot, 0, foot },
            { z2 - 0.10, 0, top, x2 - lean, top, x2, foot, 0, foot },
            { z2, 0, top, x2 * 0.86 - lean, top, x2 * 0.86, foot, 0, foot },
        }
        f:shell(f.hull, rows)
        local side = f:plate(rows, 2, 2)
        f:windows(side, math.floor(150 * (z2 - z1)), decks, seed, { 0.0017 / (z2 - z1), 0.095 / decks }, 0.40)
        f:clutter(side, math.floor(26 * (z2 - z1)) + 4, seed, { 0.030 / (z2 - z1), 0.20, 0.022 })
        f:windows(f:plate(rows, 1, 1), 12, decks, seed + 3, { 0.013, 0.09 / decks }, 0.42)
        f:clutter(f:plate(rows, 2, 1), math.floor(40 * (z2 - z1)) + 4, seed + 5, { 0.022 / (z2 - z1), 0.09, 0.026 })
        local back = f:face({ 0, foot, z2 }, { x2 * 0.86, foot, z2 }, { x2 * 0.86 - lean, top, z2 }, { 0, top, z2 })
        f:windows(back, math.floor(60 * x2) + 4, decks, seed + 7, { 0.0035 / x2, 0.09 / decks }, 0.40)
        f:clutter(back, math.floor(16 * x2) + 2, seed + 9, { 0.035 / x2, 0.20, 0.020 })
        -- A parapet along the edge of the roof
        local roof = f:plate(rows, 2, 1)
        f:block(f.hull, roof, { 0.5, 0.965, 0.495, 0.022, 0.022 }, 0.99)
    end
    terrace(-0.46, 0.80, 0.115, 0.500, 0.16, 0.415, 0.024, 4, 1)
    terrace(-0.18, 0.77, 0.110, 0.355, 0.38, 0.565, 0.020, 3, 2)
    terrace(0.08, 0.74, 0.110, 0.250, 0.52, 0.700, 0.018, 3, 3)
    terrace(0.27, 0.71, 0.100, 0.165, 0.68, 0.830, 0.014, 2, 4)
    -- A flying bridge: a neck with a wing across it, not two towers
    local neck = {
        { 0.415, 0, 0.80, 0.060, 0.80, 0.075, 0.78, 0, 0.78 },
        { 0.470, 0, 1.17, 0.052, 1.17, 0.080, 0.80, 0, 0.80 },
        { 0.610, 0, 1.17, 0.060, 1.17, 0.095, 0.80, 0, 0.80 },
        { 0.670, 0, 1.10, 0.034, 1.10, 0.050, 0.80, 0, 0.80 },
    }
    f:shell(f.hull, neck)
    f:windows(f:plate(neck, 2, 2), 16, 8, 9, { 0.013, 0.014 }, 0.42)
    f:clutter(f:plate(neck, 2, 2), 8, 10, { 0.14, 0.05, 0.016 })
    local wing = {
        { 0.425, 0, 1.235, 0.135, 1.225, 0.215, 1.205, 0.215, 1.185, 0.130, 1.165, 0, 1.155 },
        { 0.450, 0, 1.300, 0.140, 1.285, 0.262, 1.235, 0.262, 1.175, 0.135, 1.135, 0, 1.125 },
        { 0.560, 0, 1.310, 0.130, 1.295, 0.282, 1.245, 0.282, 1.175, 0.130, 1.125, 0, 1.115 },
        { 0.625, 0, 1.255, 0.095, 1.245, 0.250, 1.220, 0.250, 1.180, 0.095, 1.140, 0, 1.130 },
    }
    f:shell(f.hull, wing)
    f:windows(f:plate(wing, 1, 5), 3, 14, 11, { 0.10, 0.016 }, 0.75)
    f:windows(f:plate(wing, 1, 4), 2, 10, 12, { 0.10, 0.020 }, 0.85)
    f:windows(f:plate(wing, 2, 3), 16, 2, 13, { 0.016, 0.10 }, 0.70)
    -- The bridge itself, one long pane under a brow
    f:box(f.glow, 0, 1.205, 0.4235, 0.118, 0.010, 0.002)
    f:box(f.hull, 0, 1.250, 0.432, 0.150, 0.014, 0.020)
    f:clutter(f:plate(wing, 2, 1), 7, 14, { 0.10, 0.14, 0.024 })
    -- Its mast, fins and aerials
    f:shell(f.hull, {
        { 0.505, 0, 1.30, 0.010, 1.30, 0.014, 1.28, 0, 1.28 }, { 0.560, 0, 1.52, 0.008, 1.52, 0.020, 1.28, 0, 1.28 },
        { 0.612, 0, 1.56, 0.006, 1.56, 0.014, 1.25, 0, 1.25 },
    })
    f.trim:addSensorMast(f:point(0.175, 1.265, 0.53), f.h * 0.23, f.h * 0.012)
    f.trim:addSensorMast(f:point(-0.175, 1.265, 0.53), f.h * 0.23, f.h * 0.012)
    for i = 0, 2 do
        f.trim:addStrut(f:point(0.060 + i * 0.030, 1.29, 0.585), f:point(0.066 + i * 0.034, 1.42 - i * 0.03, 0.600), f.h * 0.006, { mirror = true, sides = 5 })
    end
    -- Armoured blisters down the shoulders, and trunking between the decks
    for i = 0, 4 do
        local z = 0.10 + i * 0.135
        local x = 0.60 + i * 0.045
        local row = station(z, 0)
        local y = row[3] + (row[7] - row[3]) * (x - row[4]) / (row[6] - row[4]) + 0.030
        f.hull:addPrism(f:point(x, y, z), f.h * 0.110, { axis = "y", radiusA = f.h * 0.105, radiusB = f.h * 0.070, sides = 10, mirror = true })
        f.trim:addPrism(f:point(x, y + 0.058, z), f.h * 0.024, { axis = "y", radiusA = f.h * 0.052, radiusB = f.h * 0.030, sides = 10, mirror = true })
    end
    for _, z in ipairs({ 0.02, 0.24, 0.46 }) do
        f:conduit(f.trim, { { 0.300, 0.47, z }, { 0.395, 0.455, z + 0.012 }, { 0.440, 0.36, z + 0.020 }, { 0.470, 0.24, z + 0.020 } }, 0.020, 0.020)
    end
    -- The keel: a lower city hung upside down, a dock, and the reactor
    local belly = {
        { -0.34, 0, -0.20, 0.070, -0.20, 0.060, -0.21, 0, -0.21 }, { -0.27, 0, -0.20, 0.110, -0.20, 0.075, -0.370, 0, -0.370 },
        { 0.02, 0, -0.20, 0.250, -0.20, 0.205, -0.455, 0, -0.455 },
    }
    f:shell(f.hull, belly)
    f:windows(f:plate(belly, 2, 2), 50, 3, 21, { 0.004, 0.030 }, 0.40)
    f:clutter(f:plate(belly, 2, 3), 14, 22, { 0.06, 0.16, 0.030 })
    -- (the dock is the gap between the two halves, lit from its sides)
    local cheeks = {
        { 0.015, 0.135, -0.22, 0.262, -0.22, 0.215, -0.460, 0.135, -0.460 }, { 0.260, 0.135, -0.22, 0.315, -0.22, 0.262, -0.500, 0.135, -0.500 },
    }
    f:shell(f.hull, cheeks)
    f:windows(f:plate(cheeks, 1, 2), 44, 3, 23, { 0.004, 0.030 }, 0.40)
    f:box(f.glow, 0.1335, -0.455, 0.138, 0.0015, 0.010, 0.112, true)
    f:box(f.trim, 0, -0.335, 0.138, 0.135, 0.020, 0.122)
    for i = 0, 4 do f:box(f.glow, 0.060, -0.357, 0.042 + i * 0.048, 0.014, 0.004, 0.004, true) end
    for i = 0, 3 do f:box(f.hull, 0, -0.440, 0.045 + i * 0.062, 0.140, 0.012, 0.006) end
    local rear = {
        { 0.255, 0, -0.22, 0.320, -0.22, 0.262, -0.500, 0, -0.500 }, { 0.660, 0, -0.22, 0.400, -0.22, 0.300, -0.530, 0, -0.530 },
        { 0.800, 0, -0.22, 0.330, -0.22, 0.250, -0.400, 0, -0.400 },
    }
    f:shell(f.hull, rear)
    f:windows(f:plate(rear, 1, 2), 64, 3, 24, { 0.003, 0.030 }, 0.40)
    f:clutter(f:plate(rear, 1, 3), 18, 25, { 0.05, 0.12, 0.030 })
    f:turned(f.trim, { 0, -0.50, 0.46 }, { 0, -0.70, 0.46 }, { { 0, 0.285 }, { 0.20, 0.285 }, { 0.24, 0.245 }, { 0.56, 0.215 }, { 0.82, 0.140 }, { 1, 0.040 } }, 24, true)
    f:turned(f.glow, { 0, -0.50, 0.46 }, { 0, -0.70, 0.46 }, { { 0.225, 0.262 }, { 0.255, 0.262 } }, 24, true)
    -- The stern: a wall of drives
    for i = 0, 5 do
        f:block(f.hull, f:face({ 0.02, -0.16, 0.86 }, { 0.90, -0.12, 0.86 }, { 0.90, 0.12, 0.86 }, { 0.02, 0.20, 0.86 }),
            { (i + 0.5) / 6, 0.5, 0.070, 0.46, 0.035 }, 0.94)
    end
    f:cowl(0, -0.02, 1.02, 0.285)
    f:drive(0, -0.02, 1.02, 0.285)
    f:cowl(0.330, -0.02, 1.00, 0.235)
    f:drive(0.330, -0.02, 1.00, 0.235)
    f:drive(0.600, 0, 0.965, 0.125, "vector")
    f:drive(0.160, 0.300, 0.940, 0.090, "vector")
end

-- The Titan's hangars, two down the back of each launch hull: where each
-- starts and ends, how far down it goes, and the doors' inner and outer edge.
local TITAN_HANGARS = { { -0.560, -0.130 }, { -0.070, 0.360 } }
local HANGAR_DEPTH, HANGAR_IN, HANGAR_OUT = 0.23, 0.410, 0.830

--- The deck of a Titan's launch hulls, `z` along the keel.
---@param z number
---@return number
local function titanDeck(z) return 0.39 + 0.02 * math.max(0, math.min(1, (z + 0.59) / 0.98)) end

--- The Titan's hangar doors: over each hangar two leaves, hinged along its
--- edges, that stand up on end when they open.
---@param f ShipModelFrame
---@param mesh MeshBuilder
---@param open number 0 shut, 1 open
local function titanDoors(f, mesh, open)
    local angle = math.rad(102) * open
    local c, s = math.cos(angle), math.sin(angle)
    local middle = (HANGAR_IN + HANGAR_OUT) * 0.5
    --- A slab along the keel, turned with its leaf.
    ---@param side integer 1 for the leaf hinged on the inner edge, -1 on the outer
    ---@param z1 number
    ---@param z2 number
    ---@param from number how far from the hinge it starts
    ---@param to number and ends
    ---@param low number its underside, over the deck
    ---@param high number
    local function slab(side, z1, z2, from, to, low, high)
        local hinge = side == 1 and HANGAR_IN or HANGAR_OUT
        local x1, x2 = from, to
        if side == -1 then x1, x2 = -to, -from end
        ---@param z number
        ---@return number[]
        local function row(z)
            local out = { z }
            for _, p in ipairs({ { x1, high }, { x2, high }, { x2, low }, { x1, low } }) do
                -- (in the hull's own units, or the leaf would shear as it turns)
                local x, y = p[1] * f.b, p[2] * f.h
                out[#out + 1] = hinge + (x * c - side * y * s) / f.b
                out[#out + 1] = titanDeck(z) + (side * x * s + y * c) / f.h
            end
            return out
        end
        f:shell(mesh, { row(z1), row(z2) })
    end
    for _, hangar in ipairs(TITAN_HANGARS) do
        local fore, aft = hangar[1], hangar[2]
        for _, side in ipairs({ 1, -1 }) do
            local width = middle - HANGAR_IN - 0.002
            slab(side, fore, aft, 0, width, 0.004, 0.040)
            -- Armour plates over the leaf, with a rib between each
            local count = 5
            local long = (aft - fore) / count
            for i = 0, count - 1 do
                local z = fore + i * long
                slab(side, z + 0.010, z + long - 0.010, 0.030, width - 0.016, 0.040, 0.062)
                slab(side, z + 0.026, z + long - 0.026, 0.070, width - 0.060, 0.062, 0.074)
            end
        end
    end
end

-- Titan: two launch hulls the height of a city, yoked to a keel that hangs
-- as far below them as the citadel stands above.
---@param f ShipModelFrame
local function supercarrier(f)
    -- Launch hulls. The flank is cut away amidships for the broadside bays.
    ---@param z number
    ---@param inner number
    ---@param outer number
    ---@param top number
    ---@param bottom number
    ---@param cut number
    ---@return number[]
    local function station(z, inner, outer, top, bottom, cut)
        local y1, y2 = top - 0.24, top - 0.52
        return {
            z, inner, top, outer - 0.050, top, outer, top - 0.050, outer, y1, outer - cut, y1 - 0.004,
            outer - cut, y2 + 0.004, outer, y2, outer - 0.012, bottom + 0.16, outer - 0.110, bottom, inner + 0.05, bottom,
            inner, bottom + 0.10,
        }
    end
    local flank1 = {
        station(-0.98, 0.440, 0.840, 0.30, -0.12, 0.004), station(-0.90, 0.400, 0.905, 0.36, -0.26, 0.004),
        station(-0.60, 0.380, 0.950, 0.39, -0.40, 0.004), station(-0.590, 0.380, 0.950, 0.39, -0.40, 0.200),
        station(0.390, 0.380, 1.000, 0.41, -0.50, 0.200), station(0.400, 0.380, 1.000, 0.41, -0.50, 0.004),
        station(0.720, 0.380, 1.000, 0.41, -0.46, 0.004), station(0.840, 0.420, 0.930, 0.36, -0.34, 0.004),
    }
    -- The hull itself, with the hangars cut down into its back
    ---@param row number[]
    ---@param depth number
    ---@return number[]
    local function pitted(row, depth)
        local x1, x2 = math.max(HANGAR_IN, row[2] + 0.010), math.min(HANGAR_OUT, row[4] - 0.010)
        local out = { row[1], row[2], row[3], x1, row[3], x1 + 0.001, row[3] - depth, x2 - 0.001, row[3] - depth, x2, row[3] }
        for i = 4, #row do out[#out + 1] = row[i] end
        return out
    end
    ---@param z number
    ---@param depth number
    ---@return number[]
    local function amidships(z, depth)
        local t = (z + 0.590) / 0.980
        return pitted(station(z, 0.380, 0.950 + 0.050 * t, titanDeck(z), -0.40 - 0.10 * t, 0.200), depth)
    end
    ---@type number[][]
    local hullRows = {}
    for i = 1, 4 do hullRows[i] = pitted(flank1[i], 0.002) end
    for _, hangar in ipairs(TITAN_HANGARS) do
        hullRows[#hullRows + 1] = amidships(hangar[1] - 0.001, 0.002)
        hullRows[#hullRows + 1] = amidships(hangar[1], HANGAR_DEPTH)
        hullRows[#hullRows + 1] = amidships(hangar[2], HANGAR_DEPTH)
        hullRows[#hullRows + 1] = amidships(hangar[2] + 0.001, 0.002)
    end
    for i = 5, 8 do hullRows[#hullRows + 1] = pitted(flank1[i], 0.002) end
    f:shell(f.hull, hullRows)
    -- Broadside bays: a bulkhead every so often, light down the ceiling
    for i = 0, 5 do
        local z = -0.590 + i * 0.196
        local x = 0.950 + 0.050 * i / 5
        f:box(f.hull, x - 0.098, 0.020, z, 0.104, 0.170, 0.016, true)
        f:box(f.trim, x + 0.004, 0.020, z, 0.012, 0.185, 0.024, true)
        if i < 5 then
            local m = z + 0.098
            f:box(f.glow, x - 0.130, 0.128, m, 0.030, 0.005, 0.070, true)
            f:box(f.glow, x - 0.010, -0.104, m, 0.005, 0.005, 0.064, true)
            f:box(f.trim, x - 0.120, -0.088, m, 0.078, 0.014, 0.082, true)
            -- (fighters racked on the bay floor)
            for _, s in ipairs({ -1, 1 }) do
                f:profile(f.hull, {
                    { m + s * 0.036 - 0.022, 0.006, 0.010, -0.048, x - 0.080 }, { m + s * 0.036, 0.020, 0.026, -0.048, x - 0.080 },
                    { m + s * 0.036 + 0.020, 0.026, 0.018, -0.048, x - 0.080 },
                }, true)
            end
        end
    end
    for _, k in ipairs({ 2, 4, 6 }) do
        local across = k == 4 and 110 or 34
        local width = k == 4 and 0.0014 or 0.0045
        f:windows(f:plate(flank1, k, 3), across, 4, k, { width, 0.034 }, 0.46)
        f:windows(f:plate(flank1, k, 7), across, 5, k + 10, { width, 0.024 }, 0.40)
        f:clutter(f:plate(flank1, k, 7), k == 4 and 30 or 10, k + 20, { k == 4 and 0.018 or 0.05, 0.12, 0.016 })
        f:clutter(f:plate(flank1, k, 8), k == 4 and 22 or 8, k + 30, { k == 4 and 0.022 or 0.06, 0.16, 0.018 })
        f:clutter(f:plate(flank1, k, 9), k == 4 and 26 or 9, k + 40, { k == 4 and 0.026 or 0.06, 0.12, 0.022 })
    end
    for _, k in ipairs({ 2, 6 }) do f:clutter(f:plate(flank1, k, 4), 14, k + 50, { 0.07, 0.10, 0.012 }) end
    -- Armour hung on the shoulders in slabs
    for i = 0, 7 do
        local z = -0.80 + i * 0.205
        local x = 0.925 + 0.075 * math.min(1, i / 6)
        f.hull:addBeveledBox(f:point(x, 0.262, z), f:point(0.016, 0.075, 0.094), f.h * 0.012, { mirror = true })
        f.hull:addBeveledBox(f:point(x - 0.014, -0.225, z), f:point(0.018, 0.070, 0.094), f.h * 0.012, { mirror = true })
    end
    -- Hangars: a lit deck at the foot of each, a coaming round it, and the
    -- doors over it
    local lane = (HANGAR_IN + HANGAR_OUT) * 0.5
    local half = (HANGAR_OUT - HANGAR_IN) * 0.5
    ---@type number[][]
    local bays = {}
    for _, hangar in ipairs(TITAN_HANGARS) do
        local z, long = (hangar[1] + hangar[2]) * 0.5, (hangar[2] - hangar[1]) * 0.5
        local top = titanDeck(z)
        local floor = top - HANGAR_DEPTH
        f:box(f.trim, lane, floor + 0.006, z, half - 0.012, 0.010, long - 0.012, true)
        for _, s in ipairs({ -1, 1 }) do
            f:box(f.glow, lane + s * (half - 0.008), floor + 0.120, z, 0.004, 0.022, long - 0.030, true)
            f:box(f.glow, lane + s * 0.070, floor + 0.018, z, 0.005, 0.003, long - 0.040, true)
            f:box(f.trim, lane + s * (half + 0.012), top + 0.008, z, 0.010, 0.040, long + 0.022, true)
            f:box(f.trim, lane, top + 0.008, z + s * (long + 0.014), half + 0.022, 0.040, 0.008, true)
            for i = -3, 3 do -- marker lights along the coaming
                f:box(f.glow, lane + s * (half + 0.012), top + 0.050, z + i * long / 3.3, 0.004, 0.004, 0.007, true)
            end
        end
        for i = -4, 4 do f:box(f.hull, lane, floor + 0.020, z + i * long / 4.6, half - 0.030, 0.006, 0.004, true) end
        for _, s in ipairs({ -1, 1 }) do bays[#bays + 1] = f:point(s * lane, floor + 0.05, z) end
    end
    ---@param mesh MeshBuilder
    ---@param open number
    local function emit(mesh, open) titanDoors(f, mesh, open) end
    f.doors = { emit = emit, bays = bays }
    -- Plated decks fore and aft of them
    for _, k in ipairs({ 2, 6 }) do f:clutter(f:plate(flank1, k, 1), 16, k + 55, { 0.09, 0.12, 0.022 }) end
    -- Launch tubes, three to a bow
    f:box(f.trim, 0.640, 0.090, -0.981, 0.165, 0.110, 0.010, true)
    for i = -1, 1 do
        f:box(f.glow, 0.640 + i * 0.105, 0.090, -0.9905, 0.036, 0.062, 0.002, true)
        f:box(f.hull, 0.640 + i * 0.105, 0.090, -0.9925, 0.026, 0.050, 0.003, true)
        f:box(f.hull, 0.640 + i * 0.105 + 0.0525, 0.090, -1.000, 0.010, 0.120, 0.022, true)
    end
    f:box(f.hull, 0.640, 0.215, -1.000, 0.180, 0.022, 0.030, true)
    f:box(f.hull, 0.640, -0.030, -0.995, 0.180, 0.020, 0.024, true)
    -- The yoke and the prow between the hulls, stepped back twice
    local core = {
        { -0.62, 0, 0.10, 0.100, 0.09, 0.130, 0.03, 0.130, -0.30, 0.080, -0.42, 0, -0.44 },
        { -0.52, 0, 0.26, 0.170, 0.25, 0.240, 0.14, 0.240, -0.44, 0.130, -0.64, 0, -0.66 },
        { -0.16, 0, 0.34, 0.230, 0.33, 0.400, 0.20, 0.400, -0.42, 0.190, -0.70, 0, -0.72 },
        { 0.62, 0, 0.42, 0.260, 0.41, 0.420, 0.26, 0.420, -0.44, 0.210, -0.70, 0, -0.72 },
        { 0.86, 0, 0.36, 0.230, 0.35, 0.400, 0.20, 0.400, -0.36, 0.170, -0.56, 0, -0.58 },
    }
    f:shell(f.hull, core)
    for k = 1, 4 do
        f:windows(f:plate(core, k, 3), k == 3 and 70 or 24, 9, k + 60, { k == 3 and 0.0024 or 0.007, 0.012 }, 0.40)
        f:clutter(f:plate(core, k, 1), 12, k + 70, { 0.06, 0.10, 0.030 })
        f:clutter(f:plate(core, k, 4), 14, k + 80, { 0.06, 0.12, 0.024 })
    end
    -- The great door in the prow, ringed with guide lights
    f:turned(f.trim, { 0, -0.14, -0.58 }, { 0, -0.14, -0.70 }, {
        { 0, 0.250 }, { 0.50, 0.250 }, { 0.55, 0.225 }, { 0.90, 0.225 }, { 0.95, 0.245 }, { 1, 0.235 }, { 1, 0.180 }, { 0.72, 0.160 }, { 0.40, 0.150 },
    }, 24, true)
    f:turned(f.glow, { 0, -0.14, -0.58 }, { 0, -0.14, -0.70 }, { { 0.52, 0.168 }, { 0.58, 0.168 } }, 24, true)
    f:turned(f.glow, { 0, -0.14, -0.58 }, { 0, -0.14, -0.70 }, { { 0.42, 0.110 }, { 0.46, 0.110 } }, 16, true)
    for _, z in ipairs({ -0.40, 0.00, 0.40 }) do -- yokes over to the hulls
        f:brace({ 0.20, 0.27, z }, { 0.44, 0.33, z + 0.03 }, 0.045)
        f:brace({ 0.20, 0.27, z + 0.06 }, { 0.44, 0.33, z + 0.09 }, 0.045)
    end
    -- The citadel: buttressed cliffs, two towers of unequal height
    ---@param x number
    ---@param z number
    ---@param w number
    ---@param long number
    ---@param foot number
    ---@param top number
    ---@param seed number
    local function tower(x, z, w, long, foot, top, seed)
        local shape = {
            { foot, w, long, 0 }, { foot + (top - foot) * 0.55, w * 0.86, long * 0.84, 0.030 }, { foot + (top - foot) * 0.58, w * 0.98, long * 0.94, 0.030 },
            { foot + (top - foot) * 0.74, w * 0.96, long * 0.92, 0.034 }, { foot + (top - foot) * 0.77, w * 0.70, long * 0.66, 0.040 }, { top, w * 0.54, long * 0.50, 0.054 },
        }
        ---@param row number[]
        ---@return number[][]
        local function ring(row)
            local hw, hl, c = row[2], row[3], z + row[4]
            return { { x - hw, row[1], c - hl * 0.6 }, { x - hw * 0.6, row[1], c - hl }, { x + hw * 0.6, row[1], c - hl }, { x + hw, row[1], c - hl * 0.6 },
                { x + hw, row[1], c + hl }, { x - hw, row[1], c + hl } }
        end
        for k = 1, #shape do
            local a = ring(shape[k])
            local b = shape[k + 1] and ring(shape[k + 1])
            for i = 1, 6 do
                local j = i % 6 + 1
                if b then
                    f.hull:addQuad(f:point(unpack(a[j])), f:point(unpack(a[i])), f:point(unpack(b[i])), f:point(unpack(b[j])), 0.92)
                    if k % 2 == 1 then
                        local face = f:face(a[j], a[i], b[i], b[j])
                        local wide = (i == 4 or i == 6) and 1 or 0.6
                        local decks = math.floor((shape[k + 1][1] - shape[k][1]) * 34) + 1
                        f:windows(face, math.floor(20 * wide), decks, seed + k * 6 + i, { 0.010 / wide, 0.17 / decks }, 0.36, true)
                        f:clutter(face, 3, seed + k * 6 + i + 0.5, { 0.12, 0.10, 0.016 }, true)
                    end
                else
                    f.hull:addTri({ f.b * x, f.h * shape[k][1], f.l * (z + shape[k][4]) }, f:point(unpack(a[j])), f:point(unpack(a[i])), 0.95)
                end
            end
        end
    end
    tower(0, 0.42, 0.230, 0.270, 0.36, 0.74, 90)
    tower(-0.085, 0.40, 0.110, 0.130, 0.66, 1.36, 100)
    tower(0.120, 0.50, 0.080, 0.105, 0.66, 1.06, 110)
    -- Command decks: one long pane on each tower, under a brow
    f:box(f.glow, -0.085, 1.120, 0.312, 0.060, 0.012, 0.002)
    f:box(f.hull, -0.085, 1.150, 0.312, 0.080, 0.012, 0.016)
    f:box(f.glow, 0.120, 0.920, 0.434, 0.042, 0.010, 0.002)
    f.trim:addSensorMast(f:point(-0.085, 1.34, 0.45), f.h * 0.30, f.h * 0.016)
    f.trim:addSensorMast(f:point(0.120, 1.05, 0.55), f.h * 0.20, f.h * 0.012)
    f:shell(f.hull, { -- a fin up the back of the citadel
        { 0.56, 0, 0.72, 0.012, 0.72, 0.016, 0.40, 0, 0.40 }, { 0.70, 0, 0.98, 0.010, 0.98, 0.026, 0.38, 0, 0.38 },
        { 0.80, 0, 1.04, 0.008, 1.04, 0.022, 0.36, 0, 0.36 },
    })
    -- The keel blade, and the aerials that hang from it
    local keel = {
        { -0.30, 0, -0.64, 0.050, -0.64, 0.030, -0.72, 0, -0.73 }, { -0.12, 0, -0.64, 0.130, -0.64, 0.085, -0.96, 0, -0.98 },
        { 0.30, 0, -0.64, 0.160, -0.64, 0.100, -1.10, 0, -1.12 }, { 0.58, 0, -0.62, 0.140, -0.62, 0.080, -0.98, 0, -1.00 },
        { 0.76, 0, -0.56, 0.090, -0.56, 0.050, -0.70, 0, -0.71 },
    }
    f:shell(f.hull, keel)
    for k = 1, 4 do
        f:windows(f:plate(keel, k, 2), k == 2 and 36 or 20, 7, k + 120, { k == 2 and 0.005 or 0.008, 0.015 }, 0.40)
        f:clutter(f:plate(keel, k, 2), 7, k + 130, { 0.08, 0.10, 0.020 })
    end
    for i, z in ipairs({ -0.02, 0.10, 0.24, 0.40 }) do
        local long = ({ 0.14, 0.30, 0.20, 0.12 })[i]
        f:turned(f.trim, { 0, -0.95, z }, { 0, -1.10 - long, z + 0.02 }, { { 0, 0.030 }, { 0.50, 0.024 }, { 0.52, 0.014 }, { 1, 0.003 } }, 8, true)
    end
    -- The stern: ribbed bulkheads, four great drives and a pair between
    f:cowl(0.690, -0.030, 1.02, 0.255)
    f:drive(0.690, -0.030, 1.02, 0.255)
    f:cowl(0.225, -0.120, 1.05, 0.275)
    f:drive(0.225, -0.120, 1.05, 0.275)
    f:drive(0.110, 0.235, 0.96, 0.090, "vector")
    f:drive(0.110, -0.450, 0.96, 0.090, "vector")
end

return {
    flagship = flagship,
    siegePlatform = siegePlatform,
    jumpBreaker = jumpBreaker,
    sunHarvester = sunHarvester,
    dreadnought = dreadnought,
    supercarrier = supercarrier,
}
