-- Meridian domain controller: LunarOperations
-- Attached onto the Meridian state table by script/States/App/Meridian.lua.

---@param MeridianClass Meridian
---@param D MeridianDeps
return function(MeridianClass, D)
    -- Declared here so the methods below extend the class
    ---@class (exact) Meridian
    local Meridian = MeridianClass
    local PhysicsComponents = D.PhysicsComponents
    local MiningBeam = D.MiningBeam
    local Moons = require("Modules.CelestialObjects.Managers.Moons")
    local LunarOps = D.LunarOps
    local NpcSystem = D.NpcSystem or require("Modules.NPC.NpcLifecycle")
    local EconomyComponents = D.EconomyComponents
    local StationTradeSystem = D.StationTradeSystem

------------------------------------------------------------------------------
-- Standing moon mining: the realms' operations and the player's crews
------------------------------------------------------------------------------

--- Where a standing moon mining ship anchors: off a moon of this system
--- (one holding `itemId`, if any does; else the `salt`-th), on its far side
--- from the planet, `Config.game.moons.ops` standoff off the surface.
---@param itemId integer|nil
---@param salt integer
---@return {x: number, y: number, z: number}|nil spot, Entity|nil moon
function Meridian:lunarPost(itemId, salt)
    ---@type Entity[]
    local moons = {}
    ---@type Entity[]
    local holding = {}
    for _, b in ipairs(self.travelBodies or {}) do
        if b.kind == "moon" and b.entity and b.entity:isValid() then
            moons[#moons + 1] = b.entity
            if itemId and Moons.deposit(b.entity).itemId == itemId then holding[#holding + 1] = b.entity end
        end
    end
    local pool = #holding > 0 and holding or moons
    if #pool == 0 then return nil end
    local moon = pool[(math.abs(salt) % #pool) + 1]
    local rb = moon:get(PhysicsComponents.RigidBody)
    local body = rb and rb:getRigidBody()
    if not body then return nil end
    local m = body:getPos()
    local planet = Moons.parentOf(moon)
    local prb = planet and planet:isValid() and planet:get(PhysicsComponents.RigidBody)
    local pbody = prb and prb:getRigidBody()
    local p = pbody and pbody:getPos()
    ---@type number
    local dx = 1
    ---@type number
    local dy = 0
    ---@type number
    local dz = 0
    if p then
        dx, dy, dz = m.x - p.x, m.y - p.y, m.z - p.z
        local len = math.sqrt(dx * dx + dy * dy + dz * dz)
        if len > 1e-6 then dx, dy, dz = dx / len, dy / len, dz / len else dx, dy, dz = 1, 0, 0 end
    end
    -- Spread several ships around the far side
    local a = salt * 0.9
    local c, sn = math.cos(a) * 0.35, math.sin(a) * 0.35
    dx, dz = dx + c, dz + sn
    local len = math.sqrt(dx * dx + dy * dy + dz * dz)
    local r = body:getBoundingRadius() + Config.game.moons.ops.standoff
    return { x = m.x + dx / len * r, y = m.y + dy / len * r, z = m.z + dz / len * r }, moon
end

--- Write down what this system's moons hold (LunarOps.record): the minerals
--- the lunar operations and crews choose from.
function Meridian:recordMoons()
    ---@type integer[]
    local ids = {}
    ---@type table<integer, boolean>
    local seen = {}
    for _, b in ipairs(self.travelBodies or {}) do
        if b.kind == "moon" and b.entity and b.entity:isValid() then
            local id = Moons.deposit(b.entity).itemId
            if not seen[id] then seen[id] = true; ids[#ids + 1] = id end
        end
    end
    table.sort(ids)
    LunarOps.record(self.currentSystemId or 1, ids)
end

--- The realm's moon mining operation in this system (LunarOps.at), if it
--- runs one: its Bakunawa anchored off a moon, the realm's own ship.
function Meridian:spawnLunarOperation()
    self:stopLunarBeams()
    self.lunarOp = nil
    if not self.npcs then return end
    local op = LunarOps.at(self.currentSystemId or 1)
    if not op then return end
    local spot, moon = self:lunarPost(op.itemId, 0)
    if not spot then return end
    local record = self.npcs:spawn(Config.game.moons.ops.role, spot, 7577 + (self.currentSystemId or 1),
        { faction = op.polity.id })
    if record then
        record.lunarMoon = moon
        record.label = string.format("%s Lunar Extraction", op.polity.short)
        record.labelEntry.label = record.label
    end
    self.lunarOp = { op = op, record = record, acc = 0 }
end

--- The operation stocks the capital's trade hub while the player is here.
---@param dt number
function Meridian:updateLunarOperation(dt)
    local lunar = self.lunarOp
    local hub = self.stations and self.stations[1]
    if not lunar or not hub or not hub:isValid() then return end
    local stock = hub:get(EconomyComponents.Stock)
    if not stock then return end
    local id = lunar.op.itemId
    -- (whole units onto the shelf: the part of one carries)
    lunar.acc = (lunar.acc or 0) + LunarOps.supply(stock:count(id), StationTradeSystem:targetStock(hub, id), dt)
    if lunar.acc >= 1 then lunar.acc = lunar.acc - stock:add(id, math.floor(lunar.acc)) end
    lunar.acc = math.min(lunar.acc, 1)
end

--- The lances of the anchored Bakunawas (the realm's operation, the
--- player's crews), drawn while the player is within `moons.ops.beamRange`
--- of the ship: each its own beam (MiningBeam.new), from its bow to the
--- moon's face.
---@param dt number
function Meridian:updateLunarBeams(dt)
    local beams = self.lunarBeams
    if not beams then
        beams = {}
        self.lunarBeams = beams
    end
    local here = self:shipPosition()
    local range = Config.game.moons.ops.beamRange
    ---@type table<NpcRecord, boolean>
    local live = {}
    ---@param record NpcRecord|nil
    local function consider(record)
        local moon = record and record.lunarMoon
        if not record or not NpcSystem:isTargetable(record) or not moon or not moon:isValid() then return end
        local near = here ~= nil and here:distance(record.body:getPos()) <= range
        if not near then return end
        live[record] = true
        local beam = beams[record]
        if not beam then
            beam = MiningBeam.new()
            beams[record] = beam
        end
        beam:start(record.entity, moon, function()
            -- (from the bow toward the moon: the ship need not face it)
            local from = record.body:getPos()
            local rb = moon:get(PhysicsComponents.RigidBody)
            local mbody = rb and rb:getRigidBody()
            if not mbody then return from end
            local to = mbody:getPos()
            local dx, dy, dz = to.x - from.x, to.y - from.y, to.z - from.z
            local len = math.sqrt(dx * dx + dy * dy + dz * dz)
            if len < 1e-6 then return from end
            local k = record.body:getBoundingRadius() * 0.6 / len
            return Position(from.x + dx * k, from.y + dy * k, from.z + dz * k)
        end, "lance", true)
        beam:update(dt)
    end
    consider(self.lunarOp and self.lunarOp.record)
    for _, record in pairs(self.forceRecords or {}) do consider(record) end
    for record, beam in pairs(beams) do
        if not live[record] then
            beam:stop()
            beams[record] = nil
        end
    end
end

--- Put out every Bakunawa's lance (the system is left).
function Meridian:stopLunarBeams()
    for _, beam in pairs(self.lunarBeams or {}) do beam:stop() end
    self.lunarBeams = {}
end

end
