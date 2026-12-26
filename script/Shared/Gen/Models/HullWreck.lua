--- A ship's hull broken up: its own meshes cut across into pieces that have
--- drifted apart, with holes blown in them, the plating round every break
--- scorched, dark decks and bent frames showing inside, and shards between.
--- Made from whatever the hull is, so every hull there is has its wreck. The
--- pieces are kept apart too, as they lay in the hull, for the blast that
--- throws them (DeathBlasts): `want`.
local MeshBuilder = require("Shared.Gen.Models.MeshBuilder")

---@class (exact) HullWreck
---@field build fun(parts: MeshWithMaterial[], seed: GameSeed, size: number|nil, bitten: boolean|nil): MeshWithMaterial[]
---@field cutSectors fun(parts: MeshWithMaterial[], seed: GameSeed, axis: "y"|"z"): WreckSection[]
---@field of fun(parts: MeshWithMaterial[], seed: GameSeed): MeshWithMaterial[]
---@field prepare fun(parts: MeshWithMaterial[], style: WreckStyle|nil)
---@field want fun(parts: MeshWithMaterial[], style: WreckStyle): WreckSection[]|nil, MeshWithMaterial[]|nil
---@field work fun(ms: number)
local HullWreck = {}

-- All in hull lengths
local FACET = 1 / 16     -- the longest edge left whole, so breaks look torn
local RAGGED = 0.045     -- how far a break wanders
local SCORCH = 0.16      -- how far from a break the plating is burnt
local INSIDE = 0.24      -- how far from a break the inside is drawn
local THICK = 0.006      -- the plating's thickness
local GAP = 0.13         -- the pieces' drift apart
local BITE = 0.33        -- how much of a hull the ball of an annihilation takes (its radius)
local MAX_TRIANGLES = 24000 -- of one part, past which its facets are left as they are

local sin, cos, sqrt, abs, max, min = math.sin, math.cos, math.sqrt, math.abs, math.max, math.min

--- A corner: position, normal, and the texture coordinates (u is its AO).
---@class (exact) WreckCorner
---@field x number
---@field y number
---@field z number
---@field nx number
---@field ny number
---@field nz number
---@field u number
---@field v number

---@class (exact) WreckTriangle
---@field a WreckCorner
---@field b WreckCorner
---@field c WreckCorner

---@class (exact) WreckHole
---@field x number
---@field y number
---@field z number
---@field r number

--- How a hull breaks up: across, across with its middle gone, or (a station)
--- into sectors round an axis.
---@alias WreckStyle "broken"|"bitten"|"sectorsY"|"sectorsZ"

--- A piece by itself, its meshes where they were in the hull.
---@class (exact) WreckSection
---@field meshes MeshWithMaterial[]
---@field x number its middle
---@field y number
---@field z number
---@field dx number how far it goes to where it comes to rest
---@field dy number
---@field dz number
---@field yaw number its turn there, about its middle
---@field pitch number
---@field roll number
---@field radius number
---@field plate boolean torn off, and not part of the wreck

---@class (exact) WreckCut
---@field z number
---@field tiltX number
---@field tiltY number
---@field phase number

--- Where a piece has gone: turned about its middle, then moved.
---@class (exact) WreckPiece
---@field m number[] its turn, row by row
---@field yaw number the same turn as angles
---@field pitch number
---@field roll number
---@field cx number
---@field cy number
---@field cz number
---@field dx number
---@field dy number
---@field dz number

-- A wreck takes some 40 ms to make, so one likely to be wanted is made a
-- little each frame beforehand (`prepare`, `work`): the making stops where
-- it calls `breathe` once the frame's share of time is up.
---@type TimeStamp|nil
local started = nil
---@type number
local allowed = 0
local STRIDE = 24 -- triangles between looks at the clock
local strides = 0
-- (what calls it also runs at once, outside any thread, and then never gets here)
---@type fun()
local pause = coroutine.yield

--- Stop till the next frame (only while made ahead).
local function rest()
    if started then pause() end
end

--- Stop till the next frame once this one's share is up.
local function breathe()
    if not started then return end
    strides = strides + 1
    if strides >= STRIDE then
        strides = 0
        if started:getElapsedMs() >= allowed then pause() end
    end
end

---@param mesh Mesh
---@return WreckTriangle[]
local function trianglesOf(mesh)
    ---@type table<integer, WreckCorner>
    local corners = {}
    for i = 0, mesh:getVertexCount() - 1 do
        local v = mesh:getVertex(i)
        corners[i] = { x = v.px, y = v.py, z = v.pz, nx = v.nx, ny = v.ny, nz = v.nz, u = v.uvx, v = v.uvy }
        breathe()
    end
    ---@type WreckTriangle[]
    local out = {}
    require("Shared.Helpers.MeshIndexData").read(mesh, function(idx, count)
        for i = 0, (tonumber(count) or 0) - 3, 3 do
            out[#out + 1] = {
                a = corners[tonumber(idx[i]) or 0],
                b = corners[tonumber(idx[i + 1]) or 0],
                c = corners[tonumber(idx[i + 2]) or 0],
            }
        end
    end)
    return out
end

---@param a WreckCorner
---@param b WreckCorner
---@return number
local function apart(a, b)
    local x, y, z = a.x - b.x, a.y - b.y, a.z - b.z
    return x * x + y * y + z * z
end

---@param a WreckCorner
---@param b WreckCorner
---@return WreckCorner
local function between(a, b)
    return {
        x = (a.x + b.x) / 2, y = (a.y + b.y) / 2, z = (a.z + b.z) / 2,
        nx = (a.nx + b.nx) / 2, ny = (a.ny + b.ny) / 2, nz = (a.nz + b.nz) / 2,
        u = (a.u + b.u) / 2, v = (a.v + b.v) / 2,
    }
end

--- The triangles with their long edges halved until none that a break might
--- reach is over `edge`.
---@param tris WreckTriangle[]
---@param edge number
---@param breakAt fun(x: number, y: number, z: number): integer, number
---@param burnt number how far from a break its plating is burnt
---@return WreckTriangle[]
local function facet(tris, edge, breakAt, burnt)
    local limit = edge * edge
    ---@type WreckTriangle[]
    local out = {}
    ---@type WreckTriangle[]
    local stack = tris
    while #stack > 0 do
        breathe()
        ---@type WreckTriangle|nil
        local t = table.remove(stack)
        if not t then break end
        local a, b, c = t.a, t.b, t.c
        local ab, bc, ca = apart(a, b), apart(b, c), apart(c, a)
        local longest = max(ab, bc, ca)
        local whole = longest <= limit
        if not whole then
            local _, near = breakAt((a.x + b.x + c.x) / 3, (a.y + b.y + c.y) / 3, (a.z + b.z + c.z) / 3)
            whole = near > sqrt(longest) * 0.7 + burnt
        end
        if whole or #out + #stack > MAX_TRIANGLES then
            out[#out + 1] = t
        elseif longest == ab then
            local m = between(a, b)
            stack[#stack + 1] = { a = a, b = m, c = c }
            stack[#stack + 1] = { a = m, b = b, c = c }
        elseif longest == bc then
            local m = between(b, c)
            stack[#stack + 1] = { a = a, b = b, c = m }
            stack[#stack + 1] = { a = a, b = m, c = c }
        else
            local m = between(c, a)
            stack[#stack + 1] = { a = a, b = b, c = m }
            stack[#stack + 1] = { a = m, b = b, c = c }
        end
    end
    return out
end

--- How far a point is behind a cut (its z over the cut's), which wanders.
---@param cut WreckCut
---@param x number
---@param y number
---@param z number
---@param len number
---@return number
local function past(cut, x, y, z, len)
    local k = 1 / (len * 0.05)
    local wander = sin(x * k + cut.phase) + sin(y * k * 1.7 + cut.phase * 2.3) + 0.7 * sin((x - y) * k * 2.9 + cut.phase)
    return z - cut.z - cut.tiltX * x - cut.tiltY * y - wander * len * RAGGED / 2.7
end

---@param rng RNG
---@param turn number the most it turns, radians
---@return number[] rows, number yaw, number pitch, number roll
local function randomTurn(rng, turn)
    local yaw, pitch, roll = rng:getUniformRange(-turn, turn), rng:getUniformRange(-turn, turn),
        rng:getUniformRange(-turn, turn) * 1.6
    local cy, sy, cp, sp, cr, sr = cos(yaw), sin(yaw), cos(pitch), sin(pitch), cos(roll), sin(roll)
    return {
        cy * cr + sy * sp * sr, -cy * sr + sy * sp * cr, sy * cp,
        cp * sr, cp * cr, -sp,
        -sy * cr + cy * sp * sr, sy * sr + cy * sp * cr, cy * cp,
    }, yaw, pitch, roll
end

---@param p WreckPiece
---@param x number
---@param y number
---@param z number
---@return number, number, number
local function place(p, x, y, z)
    local m = p.m
    x, y, z = x - p.cx, y - p.cy, z - p.cz
    return m[1] * x + m[2] * y + m[3] * z + p.cx + p.dx,
        m[4] * x + m[5] * y + m[6] * z + p.cy + p.dy,
        m[7] * x + m[8] * y + m[9] * z + p.cz + p.dz
end

--- A wreck's pieces, by the wreck.
---@type table<MeshWithMaterial[], WreckSection[]>
local sectionsOf = setmetatable({}, { __mode = "k" })

--- The meshes of a piece being made: one for each part it has some of.
---@class (exact) WreckShare
---@field meshes table<integer, Mesh> by the part
---@field inside MeshBuilder
---@field ember MeshBuilder

---@return WreckShare
local function newShare()
    return { meshes = {}, inside = MeshBuilder.new(), ember = MeshBuilder.new() }
end

---@param share WreckShare
---@param i integer the part
---@return Mesh
local function meshOf(share, i)
    local mesh = share.meshes[i]
    if not mesh then
        mesh = Mesh.Create()
        share.meshes[i] = mesh
    end
    return mesh
end

---@return MaterialInstance
local function insideMaterial() return MeshBuilder.trimMaterial("01", { 0.16, 0.15, 0.15, 0.5 }) end
---@return MaterialInstance
local function emberMaterial() return MeshBuilder.emissiveMaterial(0.95, 0.36, 0.10) end

--- A piece's meshes, to draw it by itself.
---@param share WreckShare
---@param parts MeshWithMaterial[]
---@return MeshWithMaterial[]
local function drawnShare(share, parts)
    ---@type { mesh: Mesh|MeshBuilder, material: MaterialInstance }[]
    local list = {}
    for i, part in ipairs(parts) do
        local mesh = share.meshes[i]
        if mesh then list[#list + 1] = { mesh = mesh, material = part.material } end
    end
    list[#list + 1] = { mesh = share.inside, material = insideMaterial() }
    list[#list + 1] = { mesh = share.ember, material = emberMaterial() }
    ---@type MeshWithMaterial[]
    local out = {}
    for _, entry in ipairs(list) do
        rest()
        for _, built in ipairs(MeshBuilder.assemble({ entry })) do out[#out + 1] = built end
    end
    return out
end

--- Whether a part is one of a hull's lights, which go out with it.
---@param part MeshWithMaterial
---@return boolean
local function isLight(part)
    local Materials = require("Shared.Registries.Materials")
    local kind = part.material.type
    return kind == Materials.DriveGlow or kind == Materials.StationWindow or kind == Materials.DebugColor
        or kind == Materials.Beacon or kind == Materials.LampHalo
end

--- Break a hull up. (Made at its own size, its pieces are kept for `want`.)
---@param parts MeshWithMaterial[] the hull's render parts (they are only read), the hull itself first
---@param seed GameSeed
---@param size number|nil how much bigger to make it (1)
---@param bitten boolean|nil its middle is gone, eaten by a ball of nothing
---@return MeshWithMaterial[]
function HullWreck.build(parts, seed, size, bitten)
    local apiece = size == nil
    size = size or 1
    local rng = RNG.Create(seed)
    local hullPart = parts[1]
    if not hullPart then return {} end

    ---@type WreckTriangle[][]
    local tris = {}
    ---@type number, number, number
    local bow, stern, beam = math.huge, -math.huge, 0
    for i, part in ipairs(parts) do
        tris[i] = trianglesOf(part.mesh)
        for _, t in ipairs(tris[i]) do
            local z = t.a.z
            if z < bow then bow = z end
            if z > stern then stern = z end
            local ax = abs(t.a.x)
            if ax > beam then beam = ax end
        end
    end
    local len = stern - bow
    if len <= 0 then return {} end

    -- Where it broke: across, in two places, or three for a long hull
    local cutCount = len > beam * 6 and 3 or 2
    ---@type WreckCut[]
    local cuts = {}
    for i = 1, cutCount do
        cuts[i] = {
            z = bow + len * (i / (cutCount + 1) + rng:getUniformRange(-0.06, 0.06)),
            tiltX = rng:getUniformRange(-0.35, 0.35), tiltY = rng:getUniformRange(-0.5, 0.5),
            phase = rng:getUniformRange(0, 6.28),
        }
    end
    -- and what was blown out of it
    ---@type WreckHole[]
    local holes = {}
    local skin = tris[1] or {}
    for i = 1, 4 do
        local t = skin[rng:getInt(1, max(1, #skin))]
        if t then holes[i] = { x = t.a.x, y = t.a.y, z = t.a.z, r = len * rng:getUniformRange(0.045, 0.10) } end
    end
    local middle = bitten and (bow + stern) / 2 or nil

    ---@type WreckPiece[]
    local pieces = {}
    for i = 1, cutCount + 1 do
        local fore = cuts[i - 1] and cuts[i - 1].z or bow
        local aft = cuts[i] and cuts[i].z or stern
        local along = i - (cutCount + 2) / 2
        local m, yaw, pitch, roll = randomTurn(rng, 0.10 + 0.14 * abs(along))
        pieces[i] = {
            m = m, yaw = yaw, pitch = pitch, roll = roll,
            cx = 0, cy = 0, cz = (fore + aft) / 2,
            dx = rng:getUniformRange(-0.07, 0.07) * len, dy = rng:getUniformRange(-0.07, 0.07) * len,
            dz = along * GAP * len,
        }
    end

    --- The piece a point is of, and how far it is from the nearest break
    --- (below 0: it is gone).
    ---@param x number
    ---@param y number
    ---@param z number
    ---@return integer piece, number distance, integer|nil hole the one it was blown out of
    local function breakAt(x, y, z)
        ---@type integer, number, integer|nil
        local piece, near, gone = 1, math.huge, nil
        for _, cut in ipairs(cuts) do
            local d = past(cut, x, y, z, len)
            if d > 0 then piece = piece + 1 end
            near = min(near, abs(d) - len * 0.008)
        end
        for i, h in ipairs(holes) do
            local dx, dy, dz = x - h.x, y - h.y, z - h.z
            local r = h.r * (1 + 0.28 * sin(dx * 40 / len + dy * 63 / len) + 0.2 * sin(dz * 71 / len))
            local d = sqrt(dx * dx + dy * dy + dz * dz) - r
            if d < 0 and near > 0 then gone = i end
            if d < near then near = d end
        end
        if middle then
            -- (a clean cut: nothing tore here)
            local dz = z - middle
            local d = sqrt(x * x + y * y + dz * dz) - len * BITE
            if d < 0 then gone = nil end
            if d < near then near = d end
        end
        return piece, near, gone
    end

    --- A corner put where its piece has gone; `inward` moves it in off the
    --- plating and turns it to face inside.
    ---@param mesh Mesh
    ---@param c WreckCorner
    ---@param piece WreckPiece
    ---@param ao number
    ---@param inward number
    local function addCorner(mesh, c, piece, ao, inward)
        local x, y, z = place(piece, c.x - c.nx * inward, c.y - c.ny * inward, c.z - c.nz * inward)
        local m, s = piece.m, inward > 0 and -1 or 1
        mesh:addVertex(x * size, y * size, z * size,
            (m[1] * c.nx + m[2] * c.ny + m[3] * c.nz) * s,
            (m[4] * c.nx + m[5] * c.ny + m[6] * c.nz) * s,
            (m[7] * c.nx + m[8] * c.ny + m[9] * c.nz) * s, ao, c.v)
    end

    --- The same corner where it was in the hull, for the piece by itself.
    ---@param mesh Mesh
    ---@param c WreckCorner
    ---@param ao number
    ---@param inward number
    local function addWhereItWas(mesh, c, ao, inward)
        local s = inward > 0 and -1 or 1
        mesh:addVertex(c.x - c.nx * inward, c.y - c.ny * inward, c.z - c.nz * inward,
            c.nx * s, c.ny * s, c.nz * s, ao, c.v)
    end
    --- The pieces by themselves, then the plates blown out of the holes.
    ---@type WreckShare[], WreckShare[]
    local shares, plates = {}, {}
    if apiece then
        for i = 1, #pieces do shares[i] = newShare() end
        for i = 1, #holes do plates[i] = newShare() end
    end

    local inside, ember = MeshBuilder.new(), MeshBuilder.new()
    local innerMesh = inside:getMesh()
    ---@type { mesh: Mesh|MeshBuilder, material: MaterialInstance }[]
    local out = {}
    -- The plating's points round each break, for what shows inside: [cut][side]
    ---@type WreckCorner[][][]
    local rims = {}
    for i = 1, cutCount do rims[i] = { {}, {} } end

    for i, part in ipairs(parts) do
        if not isLight(part) then
            local mesh = Mesh.Create()
            for _, t in ipairs(facet(tris[i], len * FACET, breakAt, len * SCORCH)) do
                breathe()
                local a, b, c = t.a, t.b, t.c
                local at, near, hole = breakAt((a.x + b.x + c.x) / 3, (a.y + b.y + c.y) / 3, (a.z + b.z + c.z) / 3)
                -- Beside a break some of the plating has gone too
                if near > 0 and (near > len * 0.02 or rng:getUniform() < 0.6) then
                    local piece, share = pieces[at] or pieces[1], shares[at] or shares[1]
                    local own = share and meshOf(share, i)
                    local base, ownBase = mesh:getVertexCount(), own and own:getVertexCount() or 0
                    for _, corner in ipairs({ a, b, c }) do
                        local burnt = 1
                        if near < len * SCORCH * 1.5 then
                            local _, d = breakAt(corner.x, corner.y, corner.z)
                            burnt = min(1, max(0, d / (len * SCORCH)))
                        end
                        local ao = corner.u * (0.16 + 0.70 * burnt * burnt)
                        addCorner(mesh, corner, piece, ao, 0)
                        if own then addWhereItWas(own, corner, ao, 0) end
                    end
                    mesh:addTri(base, base + 1, base + 2)
                    if own then own:addTri(ownBase, ownBase + 1, ownBase + 2) end
                    if i == 1 and near < len * INSIDE then
                        base = innerMesh:getVertexCount()
                        for _, corner in ipairs({ a, c, b }) do addCorner(innerMesh, corner, piece, 0.22, len * THICK) end
                        innerMesh:addTri(base, base + 1, base + 2)
                        if share then
                            local inner = share.inside:getMesh()
                            base = inner:getVertexCount()
                            for _, corner in ipairs({ a, c, b }) do addWhereItWas(inner, corner, 0.22, len * THICK) end
                            inner:addTri(base, base + 1, base + 2)
                        end
                    end
                    if i == 1 and near < len * 0.05 then
                        for k, cut in ipairs(cuts) do
                            local d = past(cut, a.x, a.y, a.z, len)
                            if abs(d) < len * 0.06 then
                                local rim = rims[k][d > 0 and 2 or 1]
                                rim[#rim + 1] = a
                            end
                        end
                    end
                elseif hole and plates[hole] then
                    -- Blown out in one: a plate, seen from both sides
                    local own = meshOf(plates[hole], i)
                    local base = own:getVertexCount()
                    for _, corner in ipairs({ a, b, c }) do addWhereItWas(own, corner, corner.u * 0.30, 0) end
                    own:addTri(base, base + 1, base + 2)
                    local inner = plates[hole].inside:getMesh()
                    base = inner:getVertexCount()
                    for _, corner in ipairs({ a, c, b }) do addWhereItWas(inner, corner, 0.22, len * THICK) end
                    inner:addTri(base, base + 1, base + 2)
                end
            end
            out[#out + 1] = { mesh = mesh, material = part.material }
        end
    end

    -- Behind each break: a torn bulkhead across the hull, its frames bent out
    -- of the wound, and here and there something still burning
    for k = 1, cutCount do
        for side = 1, 2 do
            local rim, piece, share = rims[k][side], pieces[k + side - 1], shares[k + side - 1]
            ---@type number
            local back = (side == 1 and -1 or 1) * len
            -- (none where the hull's middle was eaten)
            local eaten = middle ~= nil and cuts[k] ~= nil and abs(cuts[k].z - middle) < len * BITE
            if #rim >= 6 and piece and not eaten then
                ---@type number, number, number
                local cx, cy, cz = 0, 0, 0
                for _, p in ipairs(rim) do
                    cx = cx + p.x / #rim
                    cy = cy + p.y / #rim
                    cz = cz + p.z / #rim
                end
                -- its outline: the furthest of the rim in each direction
                local SPOKES = 14
                ---@type number[]
                local reach = {}
                for s = 1, SPOKES do reach[s] = 0 end
                for _, p in ipairs(rim) do
                    local s = math.floor((math.atan2(p.y - cy, p.x - cx) / (2 * math.pi) + 0.5) * SPOKES) % SPOKES + 1
                    reach[s] = max(reach[s], sqrt((p.x - cx) ^ 2 + (p.y - cy) ^ 2))
                end
                ---@param s integer
                ---@param part number how far out along it
                ---@param z number
                ---@return number[] gone where it has gone
                ---@return number[] was where it was
                local function spoke(s, part, z)
                    s = (s - 1) % SPOKES + 1
                    local r = reach[s]
                    if r == 0 then r = min(reach[s % SPOKES + 1], reach[(s - 2) % SPOKES + 1]) end
                    local ang = ((s - 0.5) / SPOKES - 0.5) * 2 * math.pi
                    ---@type number, number
                    local ux, uy = cx + cos(ang) * r * part, cy + sin(ang) * r * part
                    local x, y, zz = place(piece, ux, uy, z)
                    return { x * size, y * size, zz * size }, { ux, uy, z }
                end
                for deck = 1, 2 do
                    ---@type number
                    local z = cz + back * (0.02 + 0.055 * deck)
                    local mx, my, mz = place(piece, cx, cy, z)
                    local mid, midWas = { mx * size, my * size, mz * size }, { cx, cy, z }
                    for s = 1, SPOKES do
                        if deck == 2 or rng:getUniform() < 0.62 then
                            local p, pWas = spoke(s, 0.90, z)
                            local q, qWas = spoke(s + 1, 0.90, z)
                            inside:addTri(mid, p, q, 0.34)
                            inside:addTri(mid, q, p, 0.34)
                            if share then
                                share.inside:addTri(midWas, pWas, qWas, 0.34)
                                share.inside:addTri(midWas, qWas, pWas, 0.34)
                            end
                        end
                    end
                end
                for _ = 1, 9 do
                    local s = rng:getInt(1, SPOKES)
                    local out1 = rng:getUniformRange(0.35, 0.9)
                    local from, fromWas = spoke(s, out1, cz + back * 0.08)
                    local to, toWas = spoke(s, out1 * rng:getUniformRange(0.75, 1.15),
                        cz - back * rng:getUniformRange(-0.01, 0.06))
                    local thick = len * rng:getUniformRange(0.0025, 0.006)
                    inside:addStrut(from, to, thick * size, { sides = 4, ao = 0.5 })
                    if share then share.inside:addStrut(fromWas, toWas, thick, { sides = 4, ao = 0.5 }) end
                end
                for _ = 1, 3 do
                    local s = rng:getInt(1, SPOKES)
                    ---@type number, number
                    local out1, z = rng:getUniformRange(0.2, 0.8), cz + back * 0.068
                    local from, fromWas = spoke(s, out1, z)
                    local to, toWas = spoke(s + 1, out1 * 0.9, z)
                    ember:addStrut(from, to, len * size * 0.0022, { sides = 3 })
                    if share then share.ember:addStrut(fromWas, toWas, len * 0.0022, { sides = 3 }) end
                end
            end
        end
    end

    -- Shards, thickest where it came apart
    local shards = MeshBuilder.new()
    for i = 1, 22 do
        local cut = cuts[(i - 1) % cutCount + 1]
        local side = rng:getUniformRange(0, 6.28)
        local out2 = beam * 0.3 + len * 0.22 * rng:getUniform()
        local r = len * 0.004 + len * 0.022 * rng:getUniform() ^ 3
        shards:addBox({
            cos(side) * out2 * size, sin(side) * out2 * 0.7 * size,
            (cut.z + len * rng:getUniformRange(-0.16, 0.16)) * size,
        }, { r * size, r * rng:getUniformRange(0.12, 0.3) * size, r * rng:getUniformRange(0.5, 1.6) * size }, {
            ao = 0.42, yaw = side, pitch = rng:getUniformRange(-1.5, 1.5), roll = rng:getUniformRange(-1.5, 1.5),
        })
    end

    out[#out + 1] = { mesh = shards, material = hullPart.material }
    out[#out + 1] = { mesh = inside, material = insideMaterial() }
    out[#out + 1] = { mesh = ember, material = emberMaterial() }
    -- One at a time: the form each has far off is a step of its own
    ---@type MeshWithMaterial[]
    local wreck = {}
    for _, part in ipairs(out) do
        rest()
        for _, built in ipairs(MeshBuilder.assemble({ part })) do wreck[#wreck + 1] = built end
    end
    if not apiece then return wreck end

    ---@type WreckSection[]
    local sections = {}
    for i, piece in ipairs(pieces) do
        local meshes = drawnShare(shares[i], parts)
        if #meshes > 0 then
            sections[#sections + 1] = {
                meshes = meshes, x = piece.cx, y = piece.cy, z = piece.cz, dx = piece.dx, dy = piece.dy, dz = piece.dz,
                yaw = piece.yaw, pitch = piece.pitch, roll = piece.roll, radius = len / (2 * #pieces), plate = false,
            }
        end
    end
    for i, hole in ipairs(holes) do
        local meshes = drawnShare(plates[i], parts)
        if #meshes > 0 then
            sections[#sections + 1] = {
                meshes = meshes, x = hole.x, y = hole.y, z = hole.z, dx = 0, dy = 0, dz = 0,
                yaw = 0, pitch = 0, roll = 0, radius = hole.r, plate = true,
            }
        end
    end
    sectionsOf[wreck] = sections
    return wreck
end

-- A station's break-up: how much of it is its middle, and how many sectors the
-- rest falls into
local HUB, SECTORS = 0.30, 6

--- Cut a station (or a ring of one) into sectors round an axis through its
--- middle, and its middle in two.
---@param parts MeshWithMaterial[]
---@param seed GameSeed
---@param axis "y"|"z"
---@return WreckSection[]
function HullWreck.cutSectors(parts, seed, axis)
    local rng = RNG.Create(seed)
    ---@type WreckTriangle[][]
    local tris = {}
    ---@type number
    local reach = 0
    for i, part in ipairs(parts) do
        tris[i] = isLight(part) and {} or trianglesOf(part.mesh)
        for _, t in ipairs(tris[i]) do
            local a = t.a
            local far = sqrt(a.x * a.x + (axis == "y" and a.z * a.z or a.y * a.y))
            if far > reach then reach = far end
        end
    end
    if reach <= 0 then return {} end
    ---@type number, number
    local hub, turn = reach * HUB, 2 * math.pi / SECTORS
    -- The breaks between the sectors, not evenly spaced
    ---@type number[]
    local breaks = {}
    for i = 1, SECTORS do breaks[i] = (i - 1 + rng:getUniformRange(-0.24, 0.24)) * turn end
    local phase = rng:getUniformRange(0, 6.28)

    --- The piece a point is of (the sectors, then the middle's two halves),
    --- and how far it is from a break.
    ---@param x number
    ---@param y number
    ---@param z number
    ---@return integer piece, number distance
    local function breakAt(x, y, z)
        local v, up = z, y
        if axis == "z" then v, up = y, z end
        local r = sqrt(x * x + v * v)
        local wander = (sin(up * 9 / reach + phase) + sin(x * 14 / reach + phase * 2.1) + sin(v * 17 / reach + phase)) / 3
        ---@type number
        local out = r - hub * (1 + 0.25 * wander)
        if out < 0 then
            ---@type number
            local over = up - reach * 0.08 * (1 + 2 * wander)
            return over > 0 and SECTORS + 1 or SECTORS + 2, min(abs(over), -out)
        end
        local angle = (math.atan2(v, x) + 0.10 * wander) % (2 * math.pi)
        ---@type integer, number
        local piece, near = SECTORS, out
        for i = 1, SECTORS do
            local d = (angle - breaks[i]) % (2 * math.pi)
            local following = ((breaks[i % SECTORS + 1] or 0) - breaks[i]) % (2 * math.pi)
            if d < following then piece = i end
            near = min(near, r * sin(min(d, 2 * math.pi - d, math.pi / 2)))
        end
        return piece, near
    end

    ---@type WreckShare[]
    local shares = {}
    ---@type { x: number, y: number, z: number, n: integer, lo: number, hi: number }[]
    local spans = {}
    for i = 1, SECTORS + 2 do
        shares[i] = newShare()
        spans[i] = { x = 0, y = 0, z = 0, n = 0, lo = math.huge, hi = -math.huge }
    end
    ---@type number
    local burnt = reach * 0.16
    for i in ipairs(parts) do
        for _, t in ipairs(facet(tris[i], reach / 7, breakAt, burnt * 0.4)) do
            breathe()
            local a, b, c = t.a, t.b, t.c
            local at, near = breakAt((a.x + b.x + c.x) / 3, (a.y + b.y + c.y) / 3, (a.z + b.z + c.z) / 3)
            if near > reach * 0.012 or rng:getUniform() < 0.6 then
                local span = spans[at]
                span.x, span.y, span.z, span.n = span.x + a.x, span.y + a.y, span.z + a.z, span.n + 1
                local mesh = meshOf(shares[at], i)
                local base = mesh:getVertexCount()
                for _, corner in ipairs({ a, b, c }) do
                    local ao = corner.u
                    if near < burnt * 1.5 then
                        local _, d = breakAt(corner.x, corner.y, corner.z)
                        local k = min(1, max(0, d / burnt))
                        ao = ao * (0.16 + 0.74 * k * k)
                    end
                    mesh:addVertex(corner.x, corner.y, corner.z, corner.nx, corner.ny, corner.nz, ao, corner.v)
                end
                mesh:addTri(base, base + 1, base + 2)
                -- Beside a break its back is seen as well
                if near < burnt then
                    local inner = shares[at].inside:getMesh()
                    base = inner:getVertexCount()
                    for _, corner in ipairs({ a, c, b }) do
                        inner:addVertex(corner.x, corner.y, corner.z, -corner.nx, -corner.ny, -corner.nz, 0.24, corner.v)
                    end
                    inner:addTri(base, base + 1, base + 2)
                end
            end
        end
    end

    ---@type WreckSection[]
    local sections = {}
    for i, span in ipairs(spans) do
        if span.n > 0 then
            local meshes = drawnShare(shares[i], parts)
            local x, y, z = span.x / span.n, span.y / span.n, span.z / span.n
            local v = axis == "y" and z or y
            local r = max(sqrt(x * x + v * v), 1e-6)
            ---@type number, number
            local go, lift = reach * rng:getUniformRange(0.42, 0.70), reach * rng:getUniformRange(-0.16, 0.16)
            if i > SECTORS then
                -- The middle's halves part along the axis
                ---@type number, number
                go, lift = reach * 0.05, reach * (i == SECTORS + 1 and 0.40 or -0.34)
            end
            local dv = go * v / r
            sections[#sections + 1] = {
                meshes = meshes, x = x, y = y, z = z,
                dx = go * x / r, dy = axis == "y" and lift or dv, dz = axis == "y" and dv or lift,
                yaw = rng:getUniformRange(-0.5, 0.5), pitch = rng:getUniformRange(-0.45, 0.45),
                roll = rng:getUniformRange(-0.45, 0.45), radius = reach * 0.4, plate = false,
            }
        end
    end
    return sections
end

-- How many ways each hull breaks up, and the numbers of the ways that are
-- asked for by name
local WAYS = 3
---@type table<WreckStyle, integer>
local WAY_OF = { broken = 1, bitten = 4, sectorsY = 5, sectorsZ = 6 }

--- Wrecks made, by the hull they are of (the first of a ship's parts, which
--- the ships of a model share, and which stays when its doors move): they go
--- when the last ship and the cache let go of it.
---@type table<MeshWithMaterial, table<integer, MeshWithMaterial[]>>
local made = setmetatable({}, { __mode = "k" })

---@class (exact) WreckJob
---@field hull MeshWithMaterial
---@field way integer
---@field thread thread

--- The wrecks being made ahead, the first of them now.
---@type WreckJob[]
local jobs = {}

---@param hull MeshWithMaterial
---@return table<integer, MeshWithMaterial[]>
local function waysOf(hull)
    local ways = made[hull]
    if not ways then
        ways = {}
        made[hull] = ways
    end
    return ways
end

---@param hull MeshWithMaterial
---@return integer|nil spot its job's, in `jobs`
local function jobOf(hull)
    for i, job in ipairs(jobs) do
        if job.hull == hull then return i end
    end
    return nil
end

---@param parts MeshWithMaterial[]
---@param way integer
---@return MeshWithMaterial[]
local function make(parts, way)
    if way == WAY_OF.sectorsY or way == WAY_OF.sectorsZ then
        -- (a station leaves no other wreck than its pieces)
        ---@type MeshWithMaterial[]
        local none = {}
        sectionsOf[none] = HullWreck.cutSectors(parts, way * 7919, way == WAY_OF.sectorsY and "y" or "z")
        return none
    end
    return HullWreck.build(parts, way * 7919, nil, way == WAY_OF.bitten)
end

---@param parts MeshWithMaterial[]
---@param hull MeshWithMaterial
---@param way integer
---@param first boolean|nil before the others
local function queue(parts, hull, way, first)
    table.insert(jobs, first and 1 or #jobs + 1, {
        hull = hull,
        way = way,
        ---@async
        thread = coroutine.create(function() waysOf(hull)[way] = make(parts, way) end),
    })
end

--- Carry the job at a place on, until its time is up or, given none, its end.
---@param spot integer
---@param ms number|nil
local function carryOn(spot, ms)
    local job = jobs[spot]
    if not job then return end
    started, allowed = ms and TimeStamp.Now() or nil, ms or 0
    local ok, err = coroutine.resume(job.thread)
    started = nil
    if not ok or coroutine.status(job.thread) == "dead" then table.remove(jobs, spot) end
    if not ok then
        waysOf(job.hull) -- not tried again until the wreck is wanted
        error(debug.traceback(job.thread, tostring(err)), 0)
    end
end

--- Have a wreck of this hull ready, or on its way (`work`).
---@param parts MeshWithMaterial[]
---@param style WreckStyle|nil
function HullWreck.prepare(parts, style)
    local hull, way = parts[1], WAY_OF[style or "broken"]
    if not hull or jobOf(hull) then return end
    local ways = made[hull]
    if not ways or (way > WAYS and not ways[way]) then queue(parts, hull, way) end
end

--- The pieces of a hull that breaks up this way, and the wreck they come to
--- rest as, if they are ready; if not, they are made next (`work`).
---@param parts MeshWithMaterial[]
---@param style WreckStyle
---@return WreckSection[]|nil sections
---@return MeshWithMaterial[]|nil wreck
function HullWreck.want(parts, style)
    local hull, way = parts[1], WAY_OF[style]
    if not hull then return nil, nil end
    local ways = waysOf(hull)
    for i = way, way <= WAYS and WAYS or way do
        local wreck = ways[i]
        if wreck and sectionsOf[wreck] then return sectionsOf[wreck], wreck end
    end
    for i, job in ipairs(jobs) do
        if job.hull == hull and (job.way == way or (way <= WAYS and job.way <= WAYS)) then
            table.insert(jobs, 1, table.remove(jobs, i))
            return nil, nil
        end
    end
    queue(parts, hull, way, true)
    return nil, nil
end

--- Spend up to this long on the wrecks being made ahead: once a frame.
---@param ms number
function HullWreck.work(ms)
    if #jobs > 0 then carryOn(1, ms) end
end

--- A ship's wreck, one of the few ways its hull breaks up, made once each.
--- One that is ready is given before the seed's own, which is then made for
--- the next ship lost.
---@param parts MeshWithMaterial[]
---@param seed GameSeed
---@return MeshWithMaterial[]
function HullWreck.of(parts, seed)
    local hull = parts[1]
    if not hull then return {} end
    -- (one begun is finished: quicker than another)
    local spot = jobOf(hull)
    if spot and not made[hull] then carryOn(spot) end
    local ways = waysOf(hull)
    local way = math.floor(tonumber(seed) or 0) % WAYS + 1
    local wreck = ways[way]
    if wreck then return wreck end
    local _, ready = next(ways)
    if ready then
        if not jobOf(hull) then queue(parts, hull, way) end
        return ready
    end
    wreck = HullWreck.build(parts, way * 7919)
    ways[way] = wreck
    return wreck
end

return HullWreck
