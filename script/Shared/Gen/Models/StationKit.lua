local Materials   = require("Shared.Registries.Materials")
local MeshBuilder = require("Shared.Gen.Models.MeshBuilder")
local BuildShapes = require("Modules.Physics.BuildShapes")

--- What stations are built from: plated solids, lattice girders, hangar
--- mouths, windows and machinery, all at one scale whatever they stand on,
--- in the ships' own metal. The windows are small on purpose: they are what
--- gives away how big a station is.
---
--- Geometry is given in the kit's current frame (`within` moves it). Solids
--- are polygons in the frame's x and z, swept along its y.
---
--- `core` is what ships and shots run into (`body`): a few plain solids,
--- never drawn.
local sin, cos, pi = math.sin, math.cos, math.pi
local abs, floor, max, min, sqrt = math.abs, math.floor, math.max, math.min, math.sqrt

---@alias StationPoint number[] x, y, z
--- y, half-width along x, half-width along z (that along x if left out), then
--- how far the section is off the axis along x and z
---@alias StationSection number[]

---@class (exact) StationFace A flat face to put things on
---@field w number its width (along u)
---@field h number its height (along v)
---@field at fun(u: number, v: number, out: number): number[] u and v run 0 to 1 over it, `out` stands off it

---@class (exact) StationLook
---@field finish integer the plating's finish family (metal.glsl)
---@field hullTex string
---@field trimTex string|nil
---@field paint number[]
---@field warm number[]|nil most windows
---@field cool number[]|nil the odd window
---@field accent number[] the lamps round the hangars, a window here and there
---@field beacon number[]

---@class (exact) StationKitOptions
---@field window number[]|nil width and height of one
---@field pitch number[]|nil from window to window, and from deck to deck
---@field accent number|nil the share of windows in the accent colour
---@field cool number|nil the share in the cool colour

---@class (exact) StationKitPart
---@field kit StationKit
---@field pivot number[]
---@field axis number[]
---@field sign number
---@field rate number

--- A place on a station's model where ships dock. A bay is a hall they fly
--- into, a cradle an arm that holds them side on, and a door one of the many
--- hangar mouths: only a dark pane, for ships nobody is flying.
---@class (exact) StationKitPort
---@field kind "bay"|"cradle"|"door"
---@field place number[] the middle of a ship that rests in it
---@field out number[] the way out of it (a unit vector)
---@field along number[] square to that, level: how a ship lies in a cradle
---@field half number half the width it has for a ship, or in a cradle half the length
---@field depth number from where a ship rests to what hides it, further in

---@class (exact) StationUVRect
---@field uMin number
---@field uMax number
---@field vMin number
---@field vMax number

---@class (exact) StationKitGun
---@field place number[]
---@field normal number[]
---@field role string|nil an Enums.Weapon.MountRole (point defence if left out)
---@field forward number[]|nil where it looks at rest
---@field house number|nil a battery: the size of its gun house (GarrisonModels.gunHouse)
---@field barrels integer|nil how many barrels that has

--- Where a ship of the garrison lies when it is not out.
---@class (exact) StationKitBerth
---@field place number[] the middle of the ship
---@field out number[] where its bow points, which is the way it leaves
---@field up number[]
---@field class "capital"|"warship"|"escort"
---@field exit number[] which way it is clear of the station, where that isn't straight ahead
---@field turnIn number how far ahead it turns that way

--- The muzzle of a great gun, and the way it points.
---@class (exact) StationKitMuzzle
---@field place number[]
---@field out number[]
---@field bore number half the width of its bore

---@class (exact) StationKit
---@field __index StationKit
---@field DOWN number[][]
---@field ALONG_Z number[][]
---@field new fun(options?: StationKitOptions): StationKit
---@field chance fun(n: number): number
---@field between fun(a: number[], b: number[], t: number): number[]
---@field ring fun(sides: integer): number[][]
---@field slab fun(cut: number): number[][]
---@field hangarBounds fun(face: StationFace, u: number, v: number, w: number, h: number): StationUVRect
---@field hull MeshBuilder
---@field trim MeshBuilder
---@field paint MeshBuilder
---@field glow MeshBuilder
---@field halo Mesh the glow round the lamps
---@field warm MeshBuilder
---@field dim MeshBuilder
---@field cool MeshBuilder
---@field accent MeshBuilder
---@field beacon MeshBuilder
---@field core MeshBuilder
---@field parts StationKitPart[]
---@field guns StationKitGun[] where the guns stand
---@field ports StationKitPort[] where ships dock
---@field berths StationKitBerth[] where the ships of a garrison lie
---@field muzzle StationKitMuzzle|nil of its great gun (Worldbreaker)
---@field window number[]
---@field pitch number[]
---@field accentShare number
---@field coolShare number
---@field origin number[]
---@field X number[]
---@field Y number[]
---@field Z number[]
local StationKit = {}
-- What a light is, for its shader (MeshBuilder.lampKind)
local WINDOW, LAMP, BAY_LIGHT = 0, 1, 2
StationKit.__index = StationKit

--- Frames for `within`: which way the new x, y and z point
StationKit.DOWN = { { 1, 0, 0 }, { 0, -1, 0 }, { 0, 0, -1 } }
StationKit.ALONG_Z = { { 1, 0, 0 }, { 0, 0, 1 }, { 0, -1, 0 } }

---@param options StationKitOptions|nil
---@return StationKit
function StationKit.new(options)
    options = options or {}
    local glow = MeshBuilder.new()
    local glowMesh = glow:getMesh()
    local kit = setmetatable({
        halo = Mesh.Create(),
        hull = MeshBuilder.new(), trim = MeshBuilder.new(), paint = MeshBuilder.new(),
        glow = glow,
        warm = MeshBuilder.new(glowMesh, 0), dim = MeshBuilder.new(glowMesh, 1),
        cool = MeshBuilder.new(glowMesh, 2), accent = MeshBuilder.new(glowMesh, 3),
        beacon = MeshBuilder.newBeacon(), core = MeshBuilder.new(),
        parts = {}, guns = {}, ports = {}, berths = {},
        window = options.window or { 0.040, 0.022 },
        pitch = options.pitch or { 0.115, 0.15 },
        accentShare = options.accent or 0.04,
        coolShare = options.cool or 0.14,
        origin = { 0, 0, 0 }, X = { 1, 0, 0 }, Y = { 0, 1, 0 }, Z = { 0, 0, 1 },
    }, StationKit)
    for _, light in ipairs({ kit.warm, kit.dim, kit.cool, kit.accent }) do light.lampKind = LAMP end
    return kit
end

--- A number from 0 to 1 that is always the same for the same `n`.
---@param n number
---@return number
local function chance(n)
    local s = sin(n * 127.1 + 311.7) * 43758.5453
    return s - floor(s)
end
StationKit.chance = chance

---@param a number[]
---@param b number[]
---@return number[]
local function sub(a, b) return { a[1] - b[1], a[2] - b[2], a[3] - b[3] } end

---@param a number[]
---@param b number[]
---@return number
local function dot(a, b) return a[1] * b[1] + a[2] * b[2] + a[3] * b[3] end

---@param a number[]
---@param b number[]
---@return number[]
local function cross(a, b)
    return { a[2] * b[3] - a[3] * b[2], a[3] * b[1] - a[1] * b[3], a[1] * b[2] - a[2] * b[1] }
end

---@param a number[]
---@return number
local function length(a) return sqrt(dot(a, a)) end

---@param a number[]
---@return number[]
local function unit(a)
    local l = max(1e-9, length(a))
    return { a[1] / l, a[2] / l, a[3] / l }
end

---@param a number[]
---@param b number[]
---@param t number
---@return number[]
local function between(a, b, t)
    return { a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t }
end
StationKit.between = between

--- A regular polygon of half-width 1, a flat side toward +x.
---@param sides integer
---@return number[][]
function StationKit.ring(sides)
    ---@type number[][]
    local out = {}
    for i = 0, sides - 1 do
        local a = pi / sides + i / sides * 2 * pi
        out[i + 1] = { cos(a), sin(a) }
    end
    return out
end

--- A square of half-width 1 with its corners cut off. Its even sides are
--- the flats, the odd ones the cuts.
---@param cut number
---@return number[][]
function StationKit.slab(cut)
    local c = 1 - cut
    return { { c, -1 }, { 1, -c }, { 1, c }, { c, 1 }, { -c, 1 }, { -1, c }, { -1, -c }, { -c, -1 } }
end

---@param x number
---@param y number
---@param z number
---@return number[]
function StationKit:point(x, y, z)
    local o, X, Y, Z = self.origin, self.X, self.Y, self.Z
    return {
        o[1] + X[1] * x + Y[1] * y + Z[1] * z,
        o[2] + X[2] * x + Y[2] * y + Z[2] * z,
        o[3] + X[3] * x + Y[3] * y + Z[3] * z,
    }
end

---@param d number[]
---@return number[]
function StationKit:direction(d) return sub(self:point(d[1], d[2], d[3]), self.origin) end

--- Run `build` in a frame of its own: at `origin`, turned by `turn` about y,
--- or with the axes given.
---@param origin StationPoint
---@param turn number|number[][]
---@param build fun()
function StationKit:within(origin, turn, build)
    local o, X, Y, Z = self.origin, self.X, self.Y, self.Z
    ---@type number[][]
    local axes
    if type(turn) == "number" then
        local c, s = cos(turn), sin(turn)
        axes = { { c, 0, -s }, { 0, 1, 0 }, { s, 0, c } }
    else
        axes = turn
    end
    local at = self:point(origin[1], origin[2], origin[3])
    local nx, ny, nz = unit(self:direction(axes[1])), unit(self:direction(axes[2])), unit(self:direction(axes[3]))
    self.origin, self.X, self.Y, self.Z = at, nx, ny, nz
    build()
    self.origin, self.X, self.Y, self.Z = o, X, Y, Z
    BuildShapes.breathe()
end

--- A part that turns about `axis` through `pivot`, built in a kit of its own
--- round its pivot.
---@param pivot StationPoint
---@param axis number[]
---@param rate number radians a second, backwards if negative
---@param build fun(kit: StationKit)
function StationKit:turning(pivot, axis, rate, build)
    local kit = StationKit.new({ window = self.window, pitch = self.pitch, accent = self.accentShare, cool = self.coolShare })
    build(kit)
    self.parts[#self.parts + 1] = { kit = kit, pivot = pivot, axis = axis, sign = rate < 0 and -1 or 1, rate = abs(rate) }
end

-------------------------------------------------------------------------------
-- Faces and solids

---@param a number[]
---@param b number[]
---@param c number[]
---@param d number[]
---@return StationFace
local function faceOf(a, b, c, d)
    local n = unit(cross(sub(b, a), sub(d, a)))
    return {
        w = length(sub(between(b, c, 0.5), between(a, d, 0.5))),
        h = length(sub(between(d, c, 0.5), between(a, b, 0.5))),
        ---@param u number
        ---@param v number
        ---@param out number
        ---@return number[]
        at = function(u, v, out)
            local p = between(between(a, b, u), between(d, c, u), v)
            return { p[1] + n[1] * out, p[2] + n[2] * out, p[3] + n[3] * out }
        end,
    }
end

--- A quad between four points of the mesh, turned to face along `toward`.
---@param mesh MeshBuilder
---@param a number[]
---@param b number[]
---@param c number[]
---@param d number[]
---@param toward number[]
---@return StationFace
function StationKit:quad(mesh, a, b, c, d, toward)
    local n = cross(sub(b, a), sub(d, a))
    if length(n) < 1e-9 then n = cross(sub(c, b), sub(d, b)) end
    if dot(n, toward) < 0 then
        mesh:addQuad(b, a, d, c, 0.92)
        return faceOf(b, a, d, c)
    end
    mesh:addQuad(a, b, c, d, 0.92)
    return faceOf(a, b, c, d)
end

--- Sweep a polygon through sections, and return its faces: `[k][i]` is side
--- `i` between sections `k` and `k + 1`. `closed` joins the last section to
--- the first, for a ring.
---@param mesh MeshBuilder
---@param polygon number[][]
---@param sections StationSection[]
---@param ends "closed"|"open"|nil capped at both ends if nil
---@return StationFace[][]
function StationKit:solid(mesh, polygon, sections, ends)
    local n, m = #polygon, #sections
    ---@type number[][][]
    local rows = {}
    for k, s in ipairs(sections) do
        ---@type number[][]
        local row = {}
        for i, p in ipairs(polygon) do
            row[i] = self:point(p[1] * s[2] + (s[4] or 0), s[1], p[2] * (s[3] or s[2]) + (s[5] or 0))
        end
        rows[k] = row
    end
    ---@type StationFace[][]
    local faces = {}
    for k = 1, ends == "closed" and m or m - 1 do
        local s, t = sections[k], sections[k % m + 1]
        local a, b = rows[k], rows[k % m + 1]
        local rise = t[1] - s[1]
        ---@type StationFace[]
        local row = {}
        for i = 1, n do
            local j = i % n + 1
            local p, q = polygon[i], polygon[j]
            local mx, mz = (p[1] + q[1]) / 2, (p[2] + q[2]) / 2
            local ml = max(1e-9, sqrt(mx * mx + mz * mz))
            mx, mz = mx / ml, mz / ml
            local spread = p[1] * mx * (t[2] - s[2]) + p[2] * mz * ((t[3] or t[2]) - (s[3] or s[2]))
                + mx * ((t[4] or 0) - (s[4] or 0)) + mz * ((t[5] or 0) - (s[5] or 0))
            row[i] = self:quad(mesh, a[i], a[j], b[j], b[i], self:direction({ mx * rise, -spread, mz * rise }))
        end
        faces[k] = row
    end
    if not ends then
        for _, k in ipairs({ 1, m }) do
            local s, row = sections[k], rows[k]
            local middle = self:point(s[4] or 0, s[1], s[5] or 0)
            local out = self:direction({ 0, k == 1 and -1 or 1, 0 })
            for i = 1, n do
                local a, b = row[i], row[i % n + 1]
                if dot(cross(sub(a, middle), sub(b, middle)), out) < 0 then
                    mesh:addTri(middle, b, a, 0.85)
                else
                    mesh:addTri(middle, a, b, 0.85)
                end
            end
        end
    end
    return faces
end

--- A plain solid for ships and shots to run into.
---@param polygon number[][]
---@param sections StationSection[]
function StationKit:body(polygon, sections) self:solid(self.core, polygon, sections) end

-------------------------------------------------------------------------------
-- What stands on a face

--- A block on a face, a little narrower at its top. `u` and `v` are where on
--- the face, the rest are sizes.
---@param mesh MeshBuilder
---@param face StationFace
---@param u number
---@param v number
---@param w number
---@param h number
---@param out number
---@param taper number|nil
function StationKit:block(mesh, face, u, v, w, h, out, taper)
    local du, dv, t, at = w / 2 / face.w, h / 2 / face.h, taper or 0.86, face.at
    local a, b = at(u - du, v - dv, -0.02), at(u + du, v - dv, -0.02)
    local c, d = at(u + du, v + dv, -0.02), at(u - du, v + dv, -0.02)
    local e, f = at(u - du * t, v - dv * t, out), at(u + du * t, v - dv * t, out)
    local g, i = at(u + du * t, v + dv * t, out), at(u - du * t, v + dv * t, out)
    mesh:addQuad(e, f, g, i, 0.95)
    mesh:addQuad(a, b, f, e, 0.62)
    mesh:addQuad(b, c, g, f, 0.62)
    mesh:addQuad(c, d, i, g, 0.62)
    mesh:addQuad(d, a, e, i, 0.62)
end

--- A lamp: a lit box, and the glow round it.
---@param mesh MeshBuilder one of `warm`, `dim`, `cool` and `accent`
---@param at number[] the middle of it (`point`)
---@param half number[]
function StationKit:light(mesh, at, half)
    mesh:addBox(at, half)
    -- as wide as the lamp's middling side asks: neither its length nor its thickness
    local middling = half[1] + half[2] + half[3] - max(half[1], half[2], half[3]) - min(half[1], half[2], half[3])
    MeshBuilder.addHalo(self.halo, at, middling * 6.5, floor(mesh._curUvY or 0))
end

--- A lit pane on a face.
---@param mesh MeshBuilder
---@param face StationFace
---@param u number
---@param v number
---@param w number
---@param h number
---@param out number|nil
function StationKit:pane(mesh, face, u, v, w, h, out)
    local du, dv, at, o = w / 2 / face.w, h / 2 / face.h, face.at, out or 0.008
    mesh:addQuad(at(u - du, v - dv, o), at(u + du, v - dv, o), at(u + du, v + dv, o), at(u - du, v + dv, o), 1)
end

local HANGAR_SURROUND = 0.12

---@param u number
---@param v number
---@param du number
---@param dv number
---@param exclude StationUVRect[]|nil
---@return boolean
local function overlapsExcluded(u, v, du, dv, exclude)
    if not exclude then return false end
    local u0, u1 = u - du, u + du
    local v0, v1 = v - dv, v + dv
    for i = 1, #exclude do
        local r = exclude[i]
        if u1 > r.uMin and u0 < r.uMax and v1 > r.vMin and v0 < r.vMax then
            return true
        end
    end
    return false
end

--- The UV rectangle occupied by a hangar mouth and its armoured surround.
---@param face StationFace
---@param u number
---@param v number
---@param w number
---@param h number
---@return StationUVRect
function StationKit.hangarBounds(face, u, v, w, h)
    local du = (w / 2 + HANGAR_SURROUND) / face.w
    local dv = (h / 2 + HANGAR_SURROUND) / face.h
    return { uMin = u - du, uMax = u + du, vMin = v - dv, vMax = v + dv }
end

--- Decks of windows over a face, about `lit` of them awake, no two alike.
---@param face StationFace
---@param seed number
---@param lit number
---@param exclude StationUVRect[]|nil
function StationKit:windows(face, seed, lit, exclude)
    local across, decks = floor(face.w / self.pitch[1]), floor(face.h / self.pitch[2])
    for deck = 1, decks do
        for i = 1, across do
            local n = seed * 31.7 + deck * 57 + i
            -- (whole stretches of a deck are awake or asleep together)
            local watch = chance(seed + deck * 7.1 + floor(i / 6) * 1.9)
            if chance(n) < lit * (watch > 0.5 and 1.5 or 0.3) then
                local u = (i - 0.5) / across
                local v = (deck - 0.5) / decks
                local w = self.window[1] * (chance(n + 0.6) > 0.86 and 2.1 or 1)
                local h = self.window[2]
                if not overlapsExcluded(u, v, w / 2 / face.w, h / 2 / face.h, exclude) then
                    local kind = chance(n + 0.3)
                    local mesh = kind < 0.60 and self.dim or self.warm
                    if kind < self.accentShare then
                        mesh = self.accent
                    elseif kind < self.accentShare + self.coolShare then
                        mesh = self.cool
                    end
                    mesh.lampKind = WINDOW
                    self:pane(mesh, face, u, v, w, h)
                    mesh.lampKind = LAMP
                end
            end
        end
    end
end

--- Machinery over a face: housings, ducts and hatches, `density` to a square
--- unit and at most about `size` long.
---@param face StationFace
---@param seed number
---@param density number
---@param size number
---@param out number|nil the most any stands proud
---@param exclude StationUVRect[]|nil
function StationKit:clutter(face, seed, density, size, out, exclude)
    for i = 1, floor(face.w * face.h * density) do
        local n = seed * 17.3 + i * 3.7
        local grow = 0.25 + 0.75 * chance(n + 0.3) ^ 2
        local long = chance(n + 0.5) > 0.7
        local w0, h0 = size * grow * (long and 2.4 or 0.9), size * grow * (long and 0.3 or 0.8)
        local swap = chance(n + 0.9) > 0.5
        local w = min(face.w * 0.8, swap and h0 or w0)
        local h = min(face.h * 0.8, swap and w0 or h0)
        local u = w / 2 / face.w + chance(n) * (1 - w / face.w)
        local v = h / 2 / face.h + chance(n + 0.1) * (1 - h / face.h)
        if not overlapsExcluded(u, v, w / 2 / face.w, h / 2 / face.h, exclude) then
            self:block(chance(n + 0.8) > 0.62 and self.hull or self.trim, face, u, v, w, h,
                (out or 0.10) * (0.3 + 0.7 * chance(n + 0.7)), 0.9)
        end
    end
end

--- Windows and machinery over every face of the rows given.
---@param rows StationFace[][]
---@param seed number
---@param lit number
---@param density number
---@param size number
function StationKit:dress(rows, seed, lit, density, size)
    for k, row in ipairs(rows) do
        for i, face in ipairs(row) do
            if face.w * face.h > 0.03 then
                local n = seed + k * 3.1 + i * 1.7
                if lit > 0 then self:windows(face, n, lit) end
                self:clutter(face, n + 0.5, density, size)
            end
        end
        BuildShapes.breathe()
    end
end

--- A hangar mouth: an armoured surround, a dark throat, lamps along its head
--- and the light of the deck inside.
---@param face StationFace
---@param u number
---@param v number
---@param w number
---@param h number
function StationKit:hangar(face, u, v, w, h)
    local t = HANGAR_SURROUND
    local backOut, rimOut = 0.04, 0.24
    local du, dv, at = w / 2 / face.w, h / 2 / face.h, face.at
    local u0, u1 = u - du, u + du
    local v0, v1 = v - dv, v + dv
    local b00, b10, b11, b01 = at(u0, v0, backOut), at(u1, v0, backOut), at(u1, v1, backOut), at(u0, v1, backOut)
    local f00, f10, f11, f01 = at(u0, v0, rimOut), at(u1, v0, rimOut), at(u1, v1, rimOut), at(u0, v1, rimOut)
    self.trim:addQuad(b00, b10, b11, b01, 0.72)
    self.trim:addQuad(f00, f10, b10, b00, 0.50)
    self.trim:addQuad(b01, b11, f11, f01, 0.50)
    self.trim:addQuad(f00, b00, b01, f01, 0.50)
    self.trim:addQuad(b10, f10, f11, b11, 0.50)
    self:block(self.hull, face, u, v + (h + t) / 2 / face.h, w + 2 * t, t, 0.26, 0.95)
    self:block(self.hull, face, u, v - (h + t) / 2 / face.h, w + 2 * t, t, 0.34, 0.95)
    for _, side in ipairs({ -1, 1 }) do
        local sideU = u + side * (w + t) / 2 / face.w
        self:block(self.hull, face, sideU, v, t, h, 0.26, 0.95)
        self:pane(self.accent, face, sideU, v, 0.03, h * 0.8, 0.29)
    end
    local lamps = max(2, floor(w / 0.16))
    for i = 1, lamps do
        local lampU, lampV = u + ((i - 0.5) / lamps - 0.5) * w / face.w, v + h * 0.40 / face.h
        self:pane(self.warm, face, lampU, lampV, 0.07, 0.025, 0.16)
        MeshBuilder.addHalo(self.halo, at(lampU, lampV, 0.18), 0.16, 0)
    end
    self.dim.lampKind = BAY_LIGHT
    for i = 1, 3 do
        self:pane(self.dim, face, u + ((i - 0.5) / 3 - 0.5) * w / face.w, v - h * 0.12 / face.h, w * 0.20, h * 0.34, 0.09)
    end
    self.dim.lampKind = LAMP
end

-------------------------------------------------------------------------------
-- Open structure

---@param mesh MeshBuilder
---@param a StationPoint
---@param b StationPoint
---@param radius number
---@param sides integer|nil
function StationKit:strut(mesh, a, b, radius, sides)
    mesh:addStrut(self:point(a[1], a[2], a[3]), self:point(b[1], b[2], b[3]), radius, { sides = sides or 6, ao = 0.8 })
end

--- A square lattice girder.
---@param a StationPoint
---@param b StationPoint
---@param width number
---@param bays integer
---@param radius number
function StationKit:girder(a, b, width, bays, radius)
    local along = unit(sub(b, a))
    local side = unit(cross(along, abs(along[2]) > 0.9 and { 1, 0, 0 } or { 0, 1, 0 }))
    local up = cross(side, along)
    ---@param t number
    ---@param corner number[]
    ---@return number[]
    local function at(t, corner)
        local p = between(a, b, t)
        local i, j = corner[1] * width / 2, corner[2] * width / 2
        return { p[1] + side[1] * i + up[1] * j, p[2] + side[2] * i + up[2] * j, p[3] + side[3] * i + up[3] * j }
    end
    local corners = { { -1, -1 }, { 1, -1 }, { 1, 1 }, { -1, 1 } }
    for i, p in ipairs(corners) do
        local q = corners[i % 4 + 1]
        self:strut(self.trim, at(0, p), at(1, p), radius * 1.5, 5)
        for k = 0, bays - 1 do
            local t, u = k / bays, (k + 1) / bays
            self:strut(self.trim, at(t, p), at(t, q), radius, 3)
            if k % 2 == 0 then
                self:strut(self.trim, at(t, p), at(u, q), radius * 0.8, 3)
            else
                self:strut(self.trim, at(t, q), at(u, p), radius * 0.8, 3)
            end
        end
    end
end

--- A line that bows upward by `lift` in its middle.
---@param a StationPoint
---@param b StationPoint
---@param lift number
---@param radius number
function StationKit:arch(a, b, lift, radius)
    local last = a
    for i = 1, 8 do
        local p = between(a, b, i / 8)
        p[2] = p[2] + lift * sin(i / 8 * pi)
        self:strut(self.trim, last, p, radius, 5)
        last = p
    end
end

---@param x number
---@param y number
---@param z number
---@param size number
function StationKit:lamp(x, y, z, size) self.beacon:addBox(self:point(x, y, z), { size, size, size }) end

---@param x number
---@param y number
---@param z number
---@param height number
---@param radius number
function StationKit:mast(x, y, z, height, radius)
    self:strut(self.trim, { x, y, z }, { x, y + height, z }, radius, 6)
    for i = 1, 4 do
        local t = 0.35 + 0.15 * i
        local w, at = height * 0.10 * (1.3 - t), y + height * t
        self:strut(self.trim, { x - w, at, z }, { x + w, at, z }, radius * 0.4, 4)
        self:strut(self.trim, { x, at, z - w }, { x, at, z + w }, radius * 0.4, 4)
    end
    self:lamp(x, y + height, z, radius * 1.3)
end

--- A framed panel, seen from both sides: from the edge a to b, reaching `out`.
---@param a StationPoint
---@param b StationPoint
---@param out number[]
function StationKit:panel(a, b, out)
    local p, q = self:point(a[1], a[2], a[3]), self:point(b[1], b[2], b[3])
    local r = self:point(b[1] + out[1], b[2] + out[2], b[3] + out[3])
    local s = self:point(a[1] + out[1], a[2] + out[2], a[3] + out[3])
    local n = cross(sub(q, p), sub(s, p))
    for _, toward in ipairs({ n, { -n[1], -n[2], -n[3] } }) do
        local face = self:quad(self.trim, p, q, r, s, toward)
        for i = 0, 8 do
            self:block(self.hull, face, min(0.985, max(0.015, i / 8)), 0.5, 0.05, face.h, 0.04, 0.9)
        end
        for i = 0, 3 do
            self:block(self.hull, face, 0.5, min(0.98, max(0.02, i / 3)), face.w, 0.05, 0.05, 0.9)
        end
    end
end

--- A dish at a point, open along the y of `axes`.
---@param origin StationPoint
---@param radius number
---@param axes number[][]
function StationKit:dish(origin, radius, axes)
    self:within(origin, axes, function()
        ---@type StationSection[]
        local bowl = {}
        for i = 0, 6 do bowl[i + 1] = { -radius * 0.42 * (1 - (i / 6) ^ 2), max(0.03, radius * i / 6) } end
        for i = 6, 0, -1 do
            bowl[#bowl + 1] = { -radius * 0.42 * (1 - (i / 6) ^ 2) + 0.04, max(0.03, radius * i / 6 * 0.96) }
        end
        self:solid(self.hull, StationKit.ring(24), bowl)
        self:strut(self.trim, { 0, -radius * 0.4, 0 }, { 0, radius * 0.35, 0 }, radius * 0.03)
    end)
end

--- A banded pressure tank standing on y, `half` tall to where its domes start.
---@param origin StationPoint
---@param radius number
---@param half number
---@param seed number
function StationKit:tank(origin, radius, half, seed)
    self:within(origin, 0, function()
        local ring = StationKit.ring(24)
        ---@type StationSection[]
        local wall = {}
        for i = 0, 9 do
            local top = i > 4
            local a = (top and i - 5 or i - 4) / 4 * pi / 2
            wall[i + 1] = { (top and half or -half) + radius * sin(a) * 0.8, max(0.03, radius * cos(a)) }
        end
        local faces = self:solid(self.hull, ring, wall)
        for i, face in ipairs(faces[5]) do self:clutter(face, seed + i, 0.8, 0.22, 0.05) end
        for _, t in ipairs({ -0.75, -0.25, 0.25, 0.75 }) do
            local y = half * t
            self:solid(self.trim, ring, { { y - 0.06, radius * 1.045 }, { y + 0.06, radius * 1.045 },
                { y + 0.06, radius * 0.98 }, { y - 0.06, radius * 0.98 } }, "closed")
        end
        self:solid(self.paint, ring, { { half * 0.42, radius * 1.012 }, { half * 0.58, radius * 1.012 } }, "open")
        self:strut(self.trim, { radius * 1.12, -half, 0 }, { radius * 1.12, half, 0 }, 0.05)
        self:body(StationKit.ring(8), { { -half - radius * 0.7, radius * 0.6 }, { -half, radius }, { half, radius },
            { half + radius * 0.7, radius * 0.6 } })
    end)
end

--- Stacked containers, `count` long, wide and high, some of them gone.
---@param origin StationPoint the middle of the first
---@param count integer[]
---@param seed number
function StationKit:cargo(origin, count, seed)
    for a = 0, count[1] - 1 do
        for b = 0, count[2] - 1 do
            for c = 0, count[3] - 1 do
                local n = seed + a * 1.3 + b * 5.1 + c * 11
                if chance(n) > 0.24 then
                    local kind = chance(n + 1)
                    local mesh = kind > 0.62 and self.paint or (kind > 0.3 and self.hull or self.trim)
                    self:within({ origin[1] + b * 0.62, origin[2] + c * 0.40, origin[3] + a * 0.74 }, 0, function()
                        local faces = self:solid(mesh, StationKit.slab(0.04), { { -0.17, 0.28, 0.34 }, { 0.17, 0.28, 0.34 } })
                        for i = 2, 8, 2 do
                            for e = 1, 4 do self:block(self.trim, faces[1][i], e / 5, 0.5, 0.03, 0.30, 0.012) end
                        end
                    end)
                end
            end
        end
    end
end

-------------------------------------------------------------------------------
-- Works

--- A block of rooms or plant, bolted to whatever is next to it.
---@param at StationPoint
---@param half number[]
---@param seed number
---@param lit number
function StationKit:module(at, half, seed, lit)
    local w, h, d = half[1], half[2], half[3]
    self:within(at, 0, function()
        local faces = self:solid(self.hull, StationKit.slab(0.14), { { -h, w * 0.94, d * 0.94 }, { -h + 0.12, w, d }, { h - 0.12, w, d }, { h, w * 0.94, d * 0.94 } })
        self:dress({ faces[2] }, seed, lit, 2.6, 0.42)
        for i = 2, 8, 2 do self:block(self.trim, faces[2][i], 0.5, 0.94, faces[2][i].w, 0.1, 0.09) end
        self:body(StationKit.slab(0.14), { { -h, w, d }, { h, w, d } })
    end)
end

--- The head of a pier along x: an armoured drum with hangars round it.
---@param x number
---@param side number which way it points
---@param size number
---@param seed number
function StationKit:dockHead(x, side, size, seed)
    self:within({ x, 0, 0 }, { { 0, 0, side }, { side, 0, 0 }, { 0, 1, 0 } }, function()
        local r = 1.35 * size
        local faces = self:solid(self.hull, StationKit.slab(0.3), { { -0.5 * size, r * 0.8 }, { 0.3 * size, r }, { 1.5 * size, r }, { 1.8 * size, r * 0.8 } })
        self:dress({ faces[1], faces[3] }, seed, 0.3, 3, 0.3)
        for i, face in ipairs(faces[2]) do
            if i % 2 == 0 then
                self:hangar(face, 0.5, 0.5, 0.95 * size, 0.6 * size)
                local place, out = face.at(0.5, 0.5, 0.2), sub(face.at(0.5, 0.5, 1), face.at(0.5, 0.5, 0))
                self.ports[#self.ports + 1] = { kind = "door", place = place, out = out,
                    along = sub(face.at(1, 0.5, 0), face.at(0, 0.5, 0)), half = 0.45 * size, depth = 0.2 }
            else self:clutter(face, seed + i, 3, 0.3) end
        end
        self:body(StationKit.slab(0.3), { { -0.5 * size, r * 0.9 }, { 1.8 * size, r * 0.9 } })
    end)
end

--- Lamp posts along a girder that runs along x.
---@param from number
---@param to number
---@param count integer
---@param half number half the girder's width
function StationKit:floodlights(from, to, count, half)
    for i = 0, count - 1 do
        local x = from + (to - from) * i / max(1, count - 1)
        self:strut(self.trim, { x, half, half }, { x, half + 0.16, half + 0.08 }, 0.03, 4)
        self:light(self.warm, self:point(x, half + 0.17, half + 0.09), { 0.045, 0.012, 0.045 })
        self:lamp(x, -half - 0.03, half, 0.03)
    end
end

--- A flare stack: the refinery burning off what it can't use.
---@param x number
---@param y number
---@param z number
---@param h number
function StationKit:flareStack(x, y, z, h)
    self:strut(self.trim, { x, y, z }, { x, y + h, z }, 0.16, 10)
    self:strut(self.trim, { x + 0.4, y, z }, { x + 0.4, y + h * 0.86, z }, 0.09, 8)
    for i = 0, 5 do
        local t = y + h * (0.12 + 0.15 * i)
        self:within({ x, t, z }, 0, function() self:solid(self.trim, StationKit.ring(14), { { -0.04, 0.24 }, { 0.04, 0.24 } }) end)
    end
    self:within({ x, y + h, z }, 0, function()
        self:solid(self.warm, StationKit.ring(12), { { 0, 0.10 }, { 0.16, 0.17 }, { 0.5, 0.09 }, { 0.95, 0.01 } })
    end)
end

--- A platform for a gun, on an outrigger from `base` on the structure. The
--- first ones are the first armed (Meridian:attachStationWeaponBattery).
---@param at StationPoint
---@param base StationPoint
---@param normal number[]|nil outward mount normal in the kit's current frame (defaults to up)
function StationKit:gun(at, base, normal)
    local up = normal and unit(normal) or { 0, 1, 0 }
    local inverted = up[2] < 0
    local sign = inverted and -1 or 1
    self:within(at, inverted and StationKit.DOWN or 0, function()
        local top = self:solid(self.hull, StationKit.slab(0.3), { { -0.42, 0.22 }, { -0.30, 0.46 }, { -0.16, 0.46 } })
        self:clutter(top[1][2], at[1] + at[3], 6, 0.2)
        self:solid(self.trim, StationKit.ring(12), { { -0.18, 0.30 }, { 0, 0.26 } })
        self:lamp(0.40, -0.12, 0.40, 0.025)
    end)
    self:strut(self.trim, base, { at[1], at[2] - 0.36 * sign, at[3] }, 0.13, 6)
    self.guns[#self.guns + 1] = {
        place = self:point(at[1], at[2], at[3]),
        normal = unit(self:direction(up)),
    }
end

--- The footing of a battery: the drum its gun house turns in. The house is a
--- turret of its own (GarrisonModels.gunHouse), put there by the game.
---@param at StationPoint the deck it stands on
---@param up number[]
---@param forward number[] where it looks at rest
---@param size number half the width of the drum
---@param barrels integer
---@param role string an Enums.Weapon.MountRole
function StationKit:battery(at, up, forward, size, barrels, role)
    local y = unit(up)
    local x = unit(cross(y, forward))
    self:within(at, { x, y, cross(x, y) }, function()
        self:solid(self.hull, StationKit.ring(16), { { -0.5 * size, 1.05 * size }, { 0.02 * size, 1.05 * size }, { 0.10 * size, 0.96 * size } })
        self:solid(self.trim, StationKit.ring(16), { { 0.08 * size, 0.90 * size }, { 0.24 * size, 0.90 * size }, { 0.24 * size, 0.78 * size } })
        for i = 0, 7 do
            local a = i / 8 * 2 * pi
            self:lamp(cos(a) * 0.99 * size, 0.09 * size, sin(a) * 0.99 * size, 0.018 * size)
        end
        self:body(StationKit.ring(8), { { -0.5 * size, size }, { 0.24 * size, size } })
        self.guns[#self.guns + 1] = {
            place = self:point(0, 0.52 * size, 0), normal = unit(self:direction({ 0, 1, 0 })),
            forward = unit(self:direction({ 0, 0, 1 })), role = role, house = size, barrels = barrels,
        }
    end)
end

--- The footing of a small quick gun.
---@param at StationPoint
---@param up number[]
---@param forward number[]
---@param size number
function StationKit:quickGun(at, up, forward, size)
    local y = unit(up)
    local x = unit(cross(y, forward))
    self:within(at, { x, y, cross(x, y) }, function()
        self:solid(self.hull, StationKit.slab(0.3), { { -0.3 * size, 0.5 * size }, { 0.05 * size, 0.5 * size }, { 0.12 * size, 0.4 * size } })
        self:solid(self.trim, StationKit.ring(10), { { 0.1 * size, 0.3 * size }, { 0.2 * size, 0.27 * size } })
        self:lamp(0.36 * size, 0.14 * size, 0.36 * size, 0.03 * size)
        self.guns[#self.guns + 1] = {
            place = self:point(0, 0.34 * size, 0), normal = unit(self:direction({ 0, 1, 0 })),
            forward = unit(self:direction({ 0, 0, 1 })),
        }
    end)
end

--- Where a ship of the garrison lies.
---@param at StationPoint the middle of the ship
---@param out number[] where its bow points
---@param up number[]
---@param class "capital"|"warship"|"escort"
---@param exit number[]|nil which way it is clear of the station, in the station's own frame, if not straight ahead
---@param turnIn number|nil how far ahead it turns that way
function StationKit:berth(at, out, up, class, exit, turnIn)
    local ahead = unit(self:direction(out))
    self.berths[#self.berths + 1] = {
        place = self:point(at[1], at[2], at[3]), out = ahead, up = unit(self:direction(up)), class = class,
        exit = exit and unit(exit) or ahead, turnIn = turnIn or 1,
    }
end

-------------------------------------------------------------------------------
--- Ports

--- A port's own frame, at `at` on the structure: x along it, y the way out,
--- z up.
---@param out number[] level
---@return number[][]
local function portFrame(out) return { cross(out, { 0, 1, 0 }), out, { 0, 1, 0 } } end

---@param kind "bay"|"cradle"
---@param y number how far out a ship rests
---@param half number
---@param depth number
function StationKit:port(kind, y, half, depth)
    self.ports[#self.ports + 1] = { kind = kind, place = self:point(0, y, 0), out = self:direction({ 0, 1, 0 }),
        along = self:direction({ 1, 0, 0 }), half = half, depth = depth }
end

--- A box in a port's frame: its middle, its half sizes and its cut corners.
---@param mesh MeshBuilder
---@param at number[]
---@param half number[]
---@param cut number|nil
---@return StationFace[] sides
function StationKit:portBox(mesh, at, half, cut)
    ---@type StationFace[]
    local sides = {}
    self:within(at, 0, function()
        sides = self:solid(mesh, StationKit.slab(cut or 0.06), { { -half[2], half[1], half[3] }, { half[2], half[1], half[3] } })[1]
    end)
    return sides
end

--- The plate a port stands on.
---@param w number
---@param h number
---@param t number how thick it is
---@param seed number
function StationKit:portFoot(w, h, t, seed)
    local faces = self:solid(self.hull, StationKit.slab(0.3), { { -t, w, h }, { t * 0.33, w, h }, { t * 0.6, w * 0.86, h * 0.84 } })
    self:dress({ faces[1], faces[2] }, seed, 0.4, 5, 0.12)
end

---@param mesh MeshBuilder
---@param a number[]
---@param b number[]
---@param count integer
---@param size number
function StationKit:lampRow(mesh, a, b, count, size)
    for i = 0, count - 1 do
        local p = between(a, b, i / (count - 1))
        self:light(mesh, self:point(p[1], p[2], p[3]), { size, size, size })
    end
end

--- A hangar bay: a lit hall that ships fly into, on a tongue of deck.
---@param at StationPoint where its foot stands
---@param out number[] the way out of it, level (a unit vector)
---@param size number
---@param seed number
function StationKit:bay(at, out, size, seed)
    self:within(at, portFrame(out), function()
        local w, h, d, t = 0.40 * size, 0.22 * size, 0.95 * size, 0.045 * size
        self:portFoot(0.62 * size, 0.44 * size, 0.3 * size, seed)
        local back = 0.19 * size
        for _, u in ipairs({ -1, 1 }) do
            local deck = self:portBox(self.hull, { 0, d / 2 + 0.05, u * (h + t) }, { w + 2 * t, d / 2, t }, 0.25)
            self:dress({ deck }, seed + u, 0.35, 6, 0.1)
            self:portBox(self.hull, { u * (w + t), d / 2 + 0.05, 0 }, { t, d / 2, h }, 0.1)
            self:portBox(self.trim, { 0, d + 0.06, u * (h + t) }, { w + 2.6 * t, 0.03, t * 1.25 }, 0.2)
            self:portBox(self.trim, { u * (w + t), d + 0.06, 0 }, { t * 1.25, 0.03, h + t }, 0.2)
            self:lampRow(self.accent, { -w, d + 0.095, u * (h + t * 0.7) }, { w, d + 0.095, u * (h + t * 0.7) }, 22, 0.008 * size)
            self:lampRow(self.accent, { u * (w + t * 0.7), d + 0.095, -h }, { u * (w + t * 0.7), d + 0.095, h }, 12, 0.008 * size)
            self:lampRow(self.warm, { u * 0.14 * size, 0.25 * size, 0.012 - h }, { u * 0.14 * size, d + 0.5 * size, -h - 0.02 }, 18, 0.009 * size)
            self:strut(self.trim, { u * 0.18 * size, d + 0.5 * size, -h - t - 0.03 }, { u * 0.2 * size, d - 0.2 * size, -h - 0.3 * size }, 0.014 * size, 6)
            self:lamp(u * 0.21 * size, d + 0.59 * size, -h - t, 0.012 * size)
        end
        -- The air curtain at the back: ships that belong here go on through it
        self.dim.lampKind = BAY_LIGHT
        self:portBox(self.dim, { 0, back, 0 }, { w * 0.98, 0.006, h * 0.98 }, 0.02)
        self.dim.lampKind = LAMP
        for i = -1, 1 do self:portBox(self.trim, { i * w * 0.5, back + 0.008, 0 }, { 0.012 * size, 0.006, h * 0.98 }) end
        for i = 1, 4 do
            local y = (0.2 + i * 0.17) * size
            self:portBox(self.warm, { 0, y, h - 0.012 }, { w * 0.8, 0.012, 0.006 }, 0.02)
            self:portBox(self.trim, { 0, y, 0.012 - h }, { w, 0.02, 0.010 }, 0.02)
        end
        self:portBox(self.hull, { 0, d + 0.32 * size, -h - t - 0.01 }, { 0.22 * size, 0.28 * size, 0.022 }, 0.3)
        self:port("bay", 0.66 * size, w * 0.92, 0.66 * size - back)
    end)
end

--- A cradle: a boom with a gangway along it, and two pairs of arms that hold
--- a ship side on.
---@param at StationPoint where its foot stands
---@param out number[] the way out of it, level (a unit vector)
---@param size number
---@param seed number
function StationKit:cradle(at, out, size, seed)
    self:within(at, portFrame(out), function()
        ---@param x number
        ---@param y number
        ---@param z number
        ---@return number[]
        local function p(x, y, z) return { x * size, y * size, z * size } end
        self:portFoot(0.5 * size, 0.42 * size, 0.3 * size, seed)
        self:girder(p(0, 0.15, -0.02), p(0, 0.95, -0.02), 0.2 * size, 6, 0.012 * size)
        self:girder(p(-0.32, 0.95, -0.02), p(0.32, 0.95, -0.02), 0.13 * size, 5, 0.010 * size)
        self:portBox(self.hull, p(0, 0.95, -0.02), p(0.13, 0.13, 0.11), 0.3)
        self:strut(self.paint, p(0.13, 0.15, 0.13), p(0.13, 1.06, 0.13), 0.035 * size, 10)
        self:strut(self.hull, p(0.13, 1.00, 0.13), p(0.13, 1.10, 0.13), 0.052 * size, 12)
        for _, s in ipairs({ -0.22, 0.22 }) do
            for _, u in ipairs({ -1, 1 }) do
                -- (they splay at the tips, to take a ship that comes in between them)
                local a, b = p(s, 0.98, 0.04 * u), p(s, 1.10, 0.13 * u)
                local c, d = p(s, 1.36, 0.13 * u), p(s, 1.46, 0.20 * u)
                self:strut(self.hull, a, b, 0.030 * size, 8)
                self:strut(self.hull, b, c, 0.026 * size, 8)
                self:strut(self.hull, c, d, 0.020 * size, 8)
                self:portBox(self.paint, p(s, 1.25, 0.107 * u), p(0.055, 0.05, 0.018), 0.2)
                self:light(self.accent, self:point(s * size, 1.25 * size, 0.086 * u * size), { 0.045 * size, 0.035 * size, 0.004 * size })
                self:lamp(d[1], d[2], d[3], 0.012 * size)
            end
        end
        self:lampRow(self.warm, p(-0.3, 1.02, -0.09), p(0.3, 1.02, -0.09), 9, 0.007 * size)
        self:port("cradle", 1.25 * size, 0.32 * size, 0)
    end)
end

-------------------------------------------------------------------------------
-- Finished meshes

---@param look StationLook
---@param material MaterialInstance|nil the plating's own, in place of the look's
---@param scale number
---@return fun(kit: StationKit): MeshWithMaterial[]
local function assembler(look, material, scale)
    -- (the paint is a coat all over: it is laid on parts, not in patterns)
    ---@param color number[]
    ---@param halfBeam number
    ---@param finish integer
    ---@return MaterialInstance
    local function plating(color, halfBeam, finish)
        return MeshBuilder.metalMaterial(color, { halfBeam, 1000, finish, 1.12 }, look.hullTex, 1.0)
    end
    ---@param c number[]
    ---@param intensity number
    ---@return number[]
    local function scaled(c, intensity)
        return { c[1] * intensity, c[2] * intensity, c[3] * intensity }
    end
    local warm = look.warm or { 1.00, 0.78, 0.48 }
    local cool = look.cool or { 0.72, 0.88, 1.00 }
    local hull = material or plating({ 0, 0, 0, 0 }, 1000, look.finish)
    local trim = MeshBuilder.shipTrim(look.trimTex or "03", Materials.DriveMetal)
    local paint = plating(look.paint, 0.01, 5)
    local windows = MeshBuilder.stationWindowMaterial(
        warm, scaled(warm, 0.55), scaled(cool, 0.9), look.accent)
    local halo = MeshBuilder.lampHaloMaterial(warm, scaled(warm, 0.55), scaled(cool, 0.9), look.accent, scale)
    local beacon = MeshBuilder.beaconMaterial(look.beacon[1], look.beacon[2], look.beacon[3])
    ---@param kit StationKit
    ---@return MeshWithMaterial[]
    return function(kit)
        return MeshBuilder.assemble({
            { mesh = kit.hull, material = hull },
            { mesh = kit.trim, material = trim },
            { mesh = kit.paint, material = paint },
            { mesh = kit.glow, material = windows, lod = false },
            { mesh = kit.beacon, material = beacon },
            { mesh = kit.halo, material = halo, lod = false },
        })
    end
end

---@class (exact) StationModelPart
---@field meshes MeshWithMaterial[]
---@field pivot Vec3f
---@field axis Vec3f
---@field sign number
---@field phase number
---@field rate number

--- Where ships dock (StationKitPort), as the station's model has it.
---@class (exact) StationModelPort
---@field kind "bay"|"cradle"|"door"
---@field place Vec3f
---@field out Vec3f
---@field along Vec3f
---@field half number
---@field depth number

--- Where a ship of the garrison lies (StationKitBerth), as the model has it.
---@class (exact) StationModelBerth
---@field place Vec3f
---@field out Vec3f
---@field up Vec3f
---@field class "capital"|"warship"|"escort"
---@field exit Vec3f
---@field turnIn number

--- The muzzle of a great gun (StationKitMuzzle), as the model has it.
---@class (exact) StationModelMuzzle
---@field place Vec3f
---@field out Vec3f
---@field bore number

--- The station's meshes, its turning parts, the mesh of its `core`, where its
--- guns stand and where ships dock, all `scale` times the size they were built at.
---@param look StationLook
---@param scale number
---@param material MaterialInstance|nil
---@return MeshWithMaterial[] meshes
---@return StationModelPart[] parts
---@return Mesh core
---@return StationTurretHardpoint[] hardpoints
---@return StationModelPort[] ports
---@return StationModelBerth[] berths
---@return StationModelMuzzle|nil muzzle
function StationKit:finish(look, scale, material)
    ---@param kit StationKit
    local function resize(kit)
        for _, builder in ipairs({ kit.hull, kit.trim, kit.paint, kit.glow, kit.beacon, kit.core }) do
            builder:getMesh():scaleUniform(scale)
            BuildShapes.breathe()
        end
        kit.halo:scaleUniform(scale)
    end
    local assemble = assembler(look, material, scale)
    resize(self)
    ---@type StationModelPart[]
    local parts = {}
    for i, part in ipairs(self.parts) do
        resize(part.kit)
        local p, a = part.pivot, part.axis
        parts[i] = {
            meshes = assemble(part.kit),
            pivot = Vec3f(p[1] * scale, p[2] * scale, p[3] * scale), axis = Vec3f(a[1], a[2], a[3]),
            sign = part.sign, phase = 0, rate = part.rate,
        }
    end
    ---@type StationTurretHardpoint[]
    local hardpoints = {}
    for i, gun in ipairs(self.guns) do
        local p, n = gun.place, gun.normal
        hardpoints[i] = {
            mountId = "station_gun_" .. i,
            -- (a mount's place is given right, up and forward, which is -z: WeaponBattery.placeTurrets)
            localPosition = Position(p[1] * scale, p[2] * scale, -p[3] * scale),
            surfaceNormal = Vec3f(n[1], n[2], n[3]), mountSizeClass = gun.house and "C" or "M",
            mountRole = gun.role or "point_defense", seated = true,
            forward = gun.forward and Vec3f(gun.forward[1], gun.forward[2], gun.forward[3]) or nil,
            house = gun.house and gun.house * scale or nil, barrels = gun.barrels,
        }
    end
    ---@type StationModelPort[]
    local ports = {}
    for i, port in ipairs(self.ports) do
        local p, o, a = port.place, port.out, unit(port.along)
        ports[i] = {
            kind = port.kind, place = Vec3f(p[1] * scale, p[2] * scale, p[3] * scale),
            out = Vec3f(o[1], o[2], o[3]), along = Vec3f(a[1], a[2], a[3]),
            half = port.half * scale, depth = port.depth * scale,
        }
    end
    ---@type StationModelBerth[]
    local berths = {}
    for i, berth in ipairs(self.berths) do
        local p, o, u, e = berth.place, berth.out, berth.up, berth.exit
        berths[i] = {
            place = Vec3f(p[1] * scale, p[2] * scale, p[3] * scale), out = Vec3f(o[1], o[2], o[3]), up = Vec3f(u[1], u[2], u[3]),
            class = berth.class, exit = Vec3f(e[1], e[2], e[3]), turnIn = berth.turnIn * scale,
        }
    end
    ---@type StationModelMuzzle|nil
    local muzzle
    if self.muzzle then
        local p, o = self.muzzle.place, self.muzzle.out
        muzzle = { place = Vec3f(p[1] * scale, p[2] * scale, p[3] * scale), out = Vec3f(o[1], o[2], o[3]), bore = self.muzzle.bore * scale }
    end
    return assemble(self), parts, self.core:getMesh(), hardpoints, ports, berths, muzzle
end

return StationKit
