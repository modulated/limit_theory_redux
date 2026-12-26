local GateModels = require("Shared.Gen.Models.GateModels")

--- Which people built a system's gates. Every galaxy has three lands, side by
--- side round its middle and about as many systems in each. They are older
--- than any realm: a gate keeps its shape whoever holds the system.
---@class (exact) GateLands
---@field designs fun(galaxy: Galaxy): table<integer, GateDesign>
---@field design fun(galaxy: Galaxy, systemId: integer): GateDesign
local GateLands = {}

--- Each system's design, by its id.
---@param galaxy Galaxy
---@return table<integer, GateDesign>
function GateLands.designs(galaxy)
    local count = #galaxy.systems
    ---@type number, number
    local mx, mz = 0, 0
    for _, system in ipairs(galaxy.systems) do
        mx, mz = mx + system.position.x / count, mz + system.position.z / count
    end
    ---@type { id: integer, angle: number }[]
    local round = {}
    for i, system in ipairs(galaxy.systems) do
        round[i] = { id = system.id, angle = math.atan2(system.position.z - mz, system.position.x - mx) }
    end
    table.sort(round, function(a, b)
        if a.angle ~= b.angle then return a.angle < b.angle end
        return a.id < b.id
    end)
    -- Where the first land begins, and which way round the three come, is
    -- different in every galaxy
    local rng = assert(RNG.Create(galaxy.systems[1].seed + 5))
    local start, turn, back = rng:getInt(0, count - 1), rng:getInt(0, 2), rng:getInt(0, 1) == 1
    ---@type table<integer, GateDesign>
    local designs = {}
    for i = 0, count - 1 do
        local land = math.floor(i * 3 / count)
        if back then land = 2 - land end
        designs[round[(i + start) % count + 1].id] = GateModels.DESIGNS[(land + turn) % 3 + 1]
    end
    return designs
end

---@param galaxy Galaxy
---@param systemId integer
---@return GateDesign
function GateLands.design(galaxy, systemId) return GateLands.designs(galaxy)[systemId] end

return GateLands
