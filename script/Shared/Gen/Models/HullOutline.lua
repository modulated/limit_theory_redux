--- A hull seen from above, as a plan drawing needs it: how far out it
--- reaches in each of a number of slices from bow to stern.
---@class (exact) HullOutline
---@field plan fun(xs: table<integer, number>, zs: table<integer, number>, corners: integer[], slices: integer): HullPlan|nil
---@field ofMesh fun(mesh: Mesh, slices: integer): HullPlan|nil
local HullOutline = {}

---@class (exact) HullPlan
---@field halfWidths number[] bow to stern: how far the hull reaches from its centre line in each slice
---@field bow number the bow's z in the mesh (forward is -z)
---@field length number
---@field halfBeam number the widest slice

--- The plan of a mesh's points and triangles.
---@param xs table<integer, number> the points' x, by index
---@param zs table<integer, number> the points' z, by index
---@param corners integer[] the triangles, three indices each
---@param slices integer
---@return HullPlan|nil
function HullOutline.plan(xs, zs, corners, slices)
    ---@type number, number
    local bow, stern = math.huge, -math.huge
    for _, i in ipairs(corners) do
        local z = zs[i]
        if z < bow then bow = z end
        if z > stern then stern = z end
    end
    local length = stern - bow
    if length <= 0 then return nil end
    ---@type number[]
    local half = {}
    for i = 1, slices do half[i] = 0 end
    -- Along an edge the reach changes evenly, so each slice takes the
    -- further out of the edge's two ends inside it
    ---@param a integer
    ---@param b integer
    local function edge(a, b)
        local az0, bz0 = (zs[a] - bow) / length * slices, (zs[b] - bow) / length * slices
        local ax0, bx0 = math.abs(xs[a]), math.abs(xs[b])
        if xs[a] * xs[b] < 0 then return end -- (across the middle: its ends' other edges are further out)
        local swap = az0 > bz0
        local az, bz = swap and bz0 or az0, swap and az0 or bz0
        local ax, bx = swap and bx0 or ax0, swap and ax0 or bx0
        local first = math.max(1, math.min(slices, math.floor(az) + 1))
        local last = math.max(1, math.min(slices, math.ceil(bz)))
        for i = first, last do
            ---@type number
            local reach = math.max(ax, bx)
            if bz - az > 1e-9 then
                local from, to = math.max(az, i - 1), math.min(bz, i)
                reach = math.max(ax + (bx - ax) * (from - az) / (bz - az), ax + (bx - ax) * (to - az) / (bz - az))
            end
            if reach > half[i] then half[i] = reach end
        end
    end
    for t = 1, #corners - 2, 3 do
        edge(corners[t], corners[t + 1])
        edge(corners[t + 1], corners[t + 2])
        edge(corners[t + 2], corners[t])
    end
    ---@type number
    local halfBeam = 0
    for _, w in ipairs(half) do
        if w > halfBeam then halfBeam = w end
    end
    return { halfWidths = half, bow = bow, length = length, halfBeam = halfBeam }
end

--- The plan of a hull's mesh. Reads every point of it: keep the result.
---@param mesh Mesh
---@param slices integer
---@return HullPlan|nil
function HullOutline.ofMesh(mesh, slices)
    ---@type table<integer, number>
    local xs = {}
    ---@type table<integer, number>
    local zs = {}
    for i = 0, mesh:getVertexCount() - 1 do
        local v = mesh:getVertex(i)
        xs[i], zs[i] = v.px, v.pz
    end
    ---@type integer[]
    local corners = {}
    -- (loaded when it is needed: it binds to the engine)
    require("Shared.Helpers.MeshIndexData").read(mesh, function(idx, count)
        for i = 0, tonumber(count) - 1 do corners[i + 1] = math.floor(tonumber(idx[i]) or 0) end
    end)
    return HullOutline.plan(xs, zs, corners, slices)
end

return HullOutline
