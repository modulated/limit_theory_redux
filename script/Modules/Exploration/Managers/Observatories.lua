--- The Astral Conclave's observatories: an extra station in a few of the
--- systems at the edge of the galaxy, more of them the larger it is. They
--- are the only shops with the Conclave's instruments (modules marked
--- `conclave` in res/data/modules.toml).
---
--- Which systems have one follows from the galaxy itself, so it is the same
--- for every visit.
---@class (exact) Observatories
---@field count fun(systems: integer): integer
---@field systems fun(galaxy: Galaxy): table<integer, boolean>
---@field at fun(galaxy: Galaxy|nil, systemId: integer): boolean
---@field name string whose they are
local Observatories = { name = "The Astral Conclave" }

local PER_SYSTEMS = 5   -- one for so many systems,
local FEWEST = 2        -- but never fewer
local EDGE = 0.55       -- they are among this share of the systems, the outermost

-- (a galaxy's list, kept: its systems do not move)
---@type table<Galaxy, table<integer, boolean>>
local kept = setmetatable({}, { __mode = "k" })

---@param a Position
---@param b Position|{ x: number, y: number, z: number }
---@return number
local function distance(a, b)
    local dx, dy, dz = a.x - b.x, a.y - b.y, a.z - b.z
    return math.sqrt(dx * dx + dy * dy + dz * dz)
end

--- How many a galaxy of so many systems has.
---@param systems integer
---@return integer
function Observatories.count(systems)
    if systems < 3 then return 0 end
    return math.max(FEWEST, math.floor(systems / PER_SYSTEMS + 0.5))
end

--- The systems that have one: the outermost first, then whichever of the
--- edge lies furthest from those already picked. Never the home system.
---@param galaxy Galaxy
---@return table<integer, boolean>
function Observatories.systems(galaxy)
    local known = kept[galaxy]
    if known then return known end

    local n = #galaxy.systems
    local middle = { x = 0, y = 0, z = 0 }
    for _, system in ipairs(galaxy.systems) do
        middle.x = middle.x + system.position.x / n
        middle.y = middle.y + system.position.y / n
        middle.z = middle.z + system.position.z / n
    end
    ---@type { id: integer, position: Position, out: number }[]
    local edge = {}
    for _, system in ipairs(galaxy.systems) do
        if system.id ~= 1 then
            edge[#edge + 1] = { id = system.id, position = system.position, out = distance(system.position, middle) }
        end
    end
    table.sort(edge, function(a, b)
        if a.out ~= b.out then return a.out > b.out end
        return a.id < b.id
    end)
    local want = Observatories.count(n)
    for i = #edge, math.max(want, math.ceil(n * EDGE)) + 1, -1 do edge[i] = nil end

    ---@type table<integer, boolean>
    local picked = {}
    ---@type Position[]
    local places = {}
    for _ = 1, math.min(want, #edge) do
        local best, bestGap = 0, -1
        for i, system in ipairs(edge) do
            if not picked[system.id] then
                local gap = system.out
                for j, place in ipairs(places) do
                    local d = distance(system.position, place)
                    if j == 1 or d < gap then gap = d end
                end
                if gap > bestGap then best, bestGap = i, gap end
            end
        end
        picked[edge[best].id] = true
        places[#places + 1] = edge[best].position
    end
    kept[galaxy] = picked
    return picked
end

---@param galaxy Galaxy|nil
---@param systemId integer
---@return boolean
function Observatories.at(galaxy, systemId)
    return galaxy ~= nil and Observatories.systems(galaxy)[systemId] == true
end

return Observatories
