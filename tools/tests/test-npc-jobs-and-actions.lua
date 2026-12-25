--[[----------------------------------------------------------------------------
  test-npc-jobs-and-actions: headless domain tests for NPC Actions and Jobs:
    Actions:
      - Modules.NPC.Actions.MoveTo
      - Modules.NPC.Actions.Orbit
      - Modules.NPC.Actions.Flee
      - Modules.NPC.Actions.DockAt
      - Modules.NPC.Actions.Undock
    Jobs:
      - Modules.NPC.Jobs.Mining
      - Modules.NPC.Jobs.Transport
      - Modules.NPC.Jobs.Patrolling
      - Modules.NPC.Jobs.Escort
      - Modules.NPC.Jobs.Marauding

  Usage:
      luajit tools/tests/test-npc-jobs-and-actions.lua
------------------------------------------------------------------------------]]

---@type string
local repoRoot = (function()
    local thisFile = debug.getinfo(1, "S").source:gsub("^@", "")
    local dir = thisFile:match("^(.*)[/\\]tools[/\\]tests[/\\]test%-npc%-jobs%-and%-actions%.lua$")
    return dir or "."
end)()

package.path = repoRoot .. "/tools/?.lua;" .. package.path

local HeadlessCombat = require("lib.headless-combat")
local combat = HeadlessCombat.setup({ repoRoot = repoRoot, quietWarn = true })
local HeadlessEnv = combat.HeadlessEnv

local MoveTo = require("Modules.NPC.Actions.MoveTo")
local Orbit = require("Modules.NPC.Actions.Orbit")
local Flee = require("Modules.NPC.Actions.Flee")
local DockAt = require("Modules.NPC.Actions.DockAt")
local Undock = require("Modules.NPC.Actions.Undock")
local MiningJob = require("Modules.NPC.Jobs.Mining")
local TransportJob = require("Modules.NPC.Jobs.Transport")
local PatrollingJob = require("Modules.NPC.Jobs.Patrolling")
local EscortJob = require("Modules.NPC.Jobs.Escort")
local MaraudingJob = require("Modules.NPC.Jobs.Marauding")
local Factions = require("Modules.NPC.Factions")
local Items = combat.Items

local passed, failed = 0, 0

---@param cond boolean
---@param msg string
local function check(cond, msg)
    if cond then
        passed = passed + 1
        print("  PASS  " .. msg)
    else
        failed = failed + 1
        print("  FAIL  " .. msg)
    end
end

---@class (exact) NpcTestPilot
---@field stack (NpcAction|NpcRepeat)[]
---@field goal { x: number, y: number, z: number }|nil
---@field goalRange number|nil
---@field goalSpeed number|nil
---@field docked StationDock|nil
---@field stats { detectRange: number, leash: number }
---@field velocity { x: number, y: number, z: number }
---@field setGoal fun(self: NpcTestPilot, pos: { x: number, y: number, z: number }, range?: number, speed?: number)
---@field clearGoal fun(self: NpcTestPilot)
---@field pushAction fun(self: NpcTestPilot, action: NpcAction|NpcRepeat)
---@field popAction fun(self: NpcTestPilot, npc: NpcRecord)
---@field currentAction fun(self: NpcTestPilot): NpcAction|NpcRepeat|nil
---@field getActivity fun(self: NpcTestPilot): string

---@return NpcTestPilot
local function makePilot()
    ---@type NpcTestPilot
    local pilot = {
        stack = {},
        goal = nil,
        goalRange = nil,
        goalSpeed = nil,
        docked = nil,
        stats = { detectRange = 12.0, leash = 15.0 },
        velocity = { x = 0, y = 0, z = 0 },
        setGoal = function(self, pos, range, speed)
            self.goal = pos
            self.goalRange = range
            self.goalSpeed = speed
        end,
        clearGoal = function(self)
            self.goal = nil
            self.goalRange = nil
            self.goalSpeed = nil
        end,
        pushAction = function(self, action)
            self.stack[#self.stack + 1] = action
        end,
        popAction = function(self, npc)
            local top = self.stack[#self.stack]
            self.stack[#self.stack] = nil
            if top and top.onStop then top:onStop(npc) end
        end,
        currentAction = function(self)
            return self.stack[#self.stack]
        end,
        getActivity = function(self)
            local top = self.stack[#self.stack]
            return top and top:getName() or "Idle"
        end,
    }
    return pilot
end

---@param act NpcAction|NpcRepeat|nil
---@param flag "isFlee"|"isAttack"
---@return boolean
local function hasActionFlag(act, flag)
    if not act then return false end
    local v = rawget(act, flag)
    if v ~= nil then return v == true end
    local mt = getmetatable(act)
    if type(mt) ~= "table" then return false end
    if rawget(mt, flag) == true then return true end
    local idx = rawget(mt, "__index")
    return type(idx) == "table" and rawget(idx, flag) == true
end

---@class (exact) NpcJobsMockRecord : NpcRecord
---@field __index? NpcJobsMockRecord
local NpcJobsMockRecordMT = {}
NpcJobsMockRecordMT.__index = NpcJobsMockRecordMT

---@class (exact) NpcJobsMockSystem : NpcSystem
---@field __index? NpcJobsMockSystem
local NpcJobsMockSystemMT = {}
NpcJobsMockSystemMT.__index = NpcJobsMockSystemMT

---@class (exact) NpcJobsMockDock : StationDock
---@field __index? NpcJobsMockDock
local NpcJobsMockDockMT = {}
NpcJobsMockDockMT.__index = NpcJobsMockDockMT

---@param name string
---@param pos { x: number, y: number, z: number }
---@param faction? string
---@return NpcRecord, NpcTestPilot, RigidBody
local function makeNpc(name, pos, faction)
    local entity = combat.makeMockShip({ name = name, pos = pos })
    local rb = assert(entity:get(combat.PhysicsComponents.RigidBody)):getRigidBody()
    local pilot = makePilot()
    local record = setmetatable({
        label = name,
        entity = entity,
        body = rb,
        pilot = pilot,
        faction = faction or Factions.Trader,
        dead = false,
        cargo = { count = 0, capacity = 20, item = nil, itemId = nil },
        rock = nil,
        manifest = {},
    }, NpcJobsMockRecordMT)
    return record, pilot, rb
end

---@class (exact) NpcTestCtxOverrides
---@field findHostile? fun(): Entity|nil
---@field findShip? fun(): Entity|nil
---@field oreWanted? fun(): table<integer, boolean>
---@field riftWork? fun(): MiningRock|nil, StationDock|nil
---@field oreDemand? fun(): table<integer, number>
---@field sellDock? fun(): { entity: Entity, position: { x: number, y: number, z: number }, radius: number, name: string }|nil
---@field mining? { findRock: fun(): { entity: Entity, position: { x: number, y: number, z: number }, itemId: integer, claimed: NpcRecord|nil }|nil }

---@param overrides? NpcTestCtxOverrides
---@return NpcSystem
local function makeCtx(overrides)
    local rng = HeadlessEnv.createRNG(2026)
    local raw = {
        rng = rng,
        ---@param target Entity|NpcPoint|nil
        ---@return NpcPoint|nil
        positionOf = function(_, target)
            if not target then return nil end
            if type(target) == "table" and target.x ~= nil then
                ---@cast target -Entity
                return target
            end
            ---@cast target -NpcPoint
            if target.isValid and not target:isValid() then return nil end
            if target.get then
                ---@type RigidBodyComponent|nil
                local rbCmp = target:get(combat.PhysicsComponents.RigidBody)
                local rb = rbCmp and rbCmp:getRigidBody()
                if rb then return rb:getPos() end
            end
            return nil
        end,
        ---@param self NpcSystem
        ---@param npc NpcRecord
        ---@param pos NpcPoint|nil
        ---@return number
        distance = function(self, npc, pos)
            local p = self:positionOf(npc.entity)
            if not p or not pos then return math.huge end
            local dx, dy, dz = p.x - pos.x, p.y - pos.y, p.z - pos.z
            return math.sqrt(dx * dx + dy * dy + dz * dz)
        end,
        ---@param ent Entity|nil
        ---@return boolean
        isAlive = function(_, ent)
            return ent ~= nil and (not ent.isValid or ent:isValid())
        end,
        ---@param npc NpcRecord
        ---@return boolean
        isFighting = function(_, npc)
            local top = npc.pilot:currentAction()
            return top ~= nil and top.isAttack == true
        end,
        ---@param npc NpcRecord
        ---@return boolean
        isFleeing = function(_, npc)
            local top = npc.pilot:currentAction()
            local field = "isFlee"
            return top ~= nil and top[field] == true
        end,
        ---@param charge NpcRecord|nil
        ---@return boolean
        isGuarding = function(_, charge)
            return charge ~= nil and charge.entity ~= nil and charge.entity:isValid()
        end,
        ---@param _npc NpcRecord
        ---@param dock StationDock|nil
        ---@return boolean
        canDock = function(_, _npc, dock)
            return dock ~= nil and dock.entity ~= nil and dock.entity:isValid()
        end,
        ---@param dock StationDock
        ---@return { x: number, y: number, z: number }
        dockingPoint = function(_, dock)
            return { x = dock.position.x, y = dock.position.y + dock.radius, z = dock.position.z }
        end,
        ---@param npc NpcRecord
        ---@param dock StationDock
        dock = function(_, npc, dock)
            npc.pilot.docked = dock
        end,
        ---@param npc NpcRecord
        undock = function(_, npc)
            npc.pilot.docked = nil
        end,
        findHostile = (overrides and overrides.findHostile) or function() return nil end,
        findShip = (overrides and overrides.findShip) or function() return nil end,
        oreWanted = (overrides and overrides.oreWanted) or function() return {} end,
        riftWork = (overrides and overrides.riftWork) or function() return nil end,
        oreDemand = (overrides and overrides.oreDemand) or function() return {} end,
        sellDock = (overrides and overrides.sellDock) or function() return nil end,
        mining = (overrides and overrides.mining) or { findRock = function() return nil end },
    }
    return setmetatable(raw, NpcJobsMockSystemMT)
end

-- ============================================================================
print("Test 1: Core NPC Actions (MoveTo, Orbit, Flee, DockAt, Undock)")
-- ============================================================================
do
    local npc, pilot, rb = makeNpc("Courier", { x = 0, y = 0, z = 0 })
    local ctx = makeCtx()

    -- MoveTo
    local dest = { x = 10, y = 0, z = 0 }
    ---@type NpcMoveTo
    local move = MoveTo(dest, 1.0, "Approaching", 0.8)
    pilot:pushAction(move)
    move:onUpdate(npc, ctx, 0.5)
    check(pilot.goal ~= nil and pilot.goal.x == 10 and pilot:currentAction() == move,
        "MoveTo sets pilot goal and stays active while outside range")
    rb:setPos(Position(9.5, 0, 0))
    move:onUpdate(npc, ctx, 0.5)
    check(pilot:currentAction() == nil and pilot.goal == nil,
        "MoveTo clears goal and finishes once within range")

    -- Orbit
    ---@type NpcOrbit
    local orbit = Orbit({ x = 0, y = 0, z = 0 }, 4.0, 20.0, 2.0, "Circling")
    pilot:pushAction(orbit)
    orbit:onStart(npc, ctx)
    orbit:onUpdate(npc, ctx, 0.5)
    check(pilot.goal ~= nil and pilot:currentAction() == orbit,
        "Orbit sets tangential goal on circle")
    local distFromCenter = math.sqrt(pilot.goal.x ^ 2 + pilot.goal.y ^ 2 + pilot.goal.z ^ 2)
    check(math.abs(distFromCenter - 4.0) < 1e-4,
        string.format("Orbit goal lies at exact orbit radius (%.3f == 4.0)", distFromCenter))
    orbit:onUpdate(npc, ctx, 2.0)
    check(pilot:currentAction() == nil, "Orbit finishes when duration expires")

    -- Flee
    local threat = combat.makeMockShip({ name = "Pirate", pos = { x = 0, y = 0, z = 0 } })
    rb:setPos(Position(2, 0, 0))
    ---@type NpcFlee
    local flee = Flee(threat, 10.0, 5.0)
    pilot:pushAction(flee)
    flee:onStart(npc, ctx)
    flee:onUpdate(npc, ctx, 0.5)
    check(pilot.goal ~= nil and pilot.goal.x > 2,
        "Flee sets escape goal directly away from threat")
    rb:setPos(Position(12, 0, 0))
    flee:onUpdate(npc, ctx, 0.5)
    check(pilot:currentAction() == nil, "Flee finishes once past safeDistance")

    -- DockAt & Undock
    local stationEnt = combat.makeMockShip({ name = "Port", pos = { x = 20, y = 0, z = 0 } })
    local dock = setmetatable({
        key = "sys1:port",
        label = "Port",
        entity = stationEnt,
        position = Position(20, 0, 0),
        radius = 1.0,
        faction = Factions.Security,
    }, NpcJobsMockDockMT)
    rb:setPos(Position(15, 0, 0))
    ---@type NpcDockAt
    local dockAct = DockAt(dock)
    pilot:pushAction(dockAct)
    dockAct:onUpdate(npc, ctx, 0.5)
    check(pilot.docked == nil and pilot:currentAction() == dockAct,
        "DockAt approaches docking point before docking")
    rb:setPos(Position(20, 1.0, 0))
    dockAct:onUpdate(npc, ctx, 0.5)
    check(pilot.docked == dock and pilot:currentAction() == nil,
        "DockAt docks ship and finishes when at docking point")

    ---@type NpcUndock
    local undockAct = Undock()
    pilot:pushAction(undockAct)
    undockAct:onUpdate(npc, ctx, 0.5)
    check(pilot.docked == nil and pilot:currentAction() == nil,
        "Undock clears docked state and finishes")

    combat.Registry:destroyEntity(npc.entity, Enums.Registry.EntityDestroyMode.DestroyChildren)
    combat.Registry:destroyEntity(threat, Enums.Registry.EntityDestroyMode.DestroyChildren)
    combat.Registry:destroyEntity(stationEnt, Enums.Registry.EntityDestroyMode.DestroyChildren)
end

-- ============================================================================
print("Test 2: Mining and Transport NPC Jobs")
-- ============================================================================
do
    -- Mining job
    local ore = assert(Items:getByName("Siderite"), "missing Siderite ore")
    local stationEnt = combat.makeMockShip({ name = "Refinery", pos = { x = 30, y = 0, z = 0 } })
    local dock = {
        key = "sys1:refinery",
        label = "Refinery",
        entity = stationEnt,
        position = Position(30, 0, 0),
        radius = 1.0,
        faction = Factions.Trader,
    }
    local rock = {
        position = Position(5, 0, 0),
        radius = 0.5,
        itemId = ore.id,
        claimed = nil,
    }
    local miner, minerPilot = makeNpc("Miner-1", { x = 0, y = 0, z = 0 })
    local miningCtx = makeCtx({
        oreWanted = function() return { [ore.id] = true } end,
        riftWork = function() return nil end,
        oreDemand = function() return { [ore.id] = 100 } end,
        sellDock = function() return dock end,
        mining = { findRock = function() return rock end },
    })

    local miningAction = assert(MiningJob(miner, miningCtx))
    check(miningAction:getName() == "Mining",
        "Mining job returns Repeat action named 'Mining'")
    minerPilot:pushAction(miningAction)
    miningAction:onUpdate(miner, miningCtx, 0.5)
    check(rock.claimed == miner, "Mining job claims target rock")
    check(#minerPilot.stack >= 3, string.format("Mining job queues MoveTo/MineAt/DockAt/Sell/Undock (%d on stack)", #minerPilot.stack))

    -- Transport job
    local trader, traderPilot = makeNpc("Hauler-1", { x = 0, y = 0, z = 0 }, Factions.Trader)
    local hostile = combat.makeMockShip({ name = "Raider", pos = { x = 2, y = 0, z = 0 } })
    local transportCtx = makeCtx({
        findShip = function() return hostile end,
    })
    ---@type NpcTransport
    local transport = TransportJob({ { x = 10, y = 0, z = 0 }, { dock = dock } }, nil, "Hauling")
    traderPilot:pushAction(transport)
    transport:onStart(trader, transportCtx)
    transport:onUpdate(trader, transportCtx, 0.5)
    check(#traderPilot.stack >= 2, "Transport job pushes MoveTo for first stop")
    -- Passive scan detects threat and pushes Flee
    transport:onUpdatePassive(trader, transportCtx, 1.0)
    local traderAct = traderPilot:currentAction()
    check(hasActionFlag(traderAct, "isFlee"),
        "Transport job passive scan pushes Flee when hostile is detected")

    combat.Registry:destroyEntity(miner.entity, Enums.Registry.EntityDestroyMode.DestroyChildren)
    combat.Registry:destroyEntity(trader.entity, Enums.Registry.EntityDestroyMode.DestroyChildren)
    combat.Registry:destroyEntity(hostile, Enums.Registry.EntityDestroyMode.DestroyChildren)
    combat.Registry:destroyEntity(stationEnt, Enums.Registry.EntityDestroyMode.DestroyChildren)
end

-- ============================================================================
print("Test 3: Patrolling, Escort, and Marauding NPC Jobs")
-- ============================================================================
do
    local hostile = combat.makeMockShip({ name = "Intruder", pos = { x = 3, y = 0, z = 0 } })

    -- Patrolling job
    local patrolShip, patrolPilot = makeNpc("Sec-1", { x = 0, y = 0, z = 0 }, Factions.Security)
    local patrolCtx = makeCtx({ findHostile = function() return hostile end })
    ---@type NpcPatrolling
    local patrol = PatrollingJob({ { x = 5, y = 0, z = 0 }, { x = 10, y = 0, z = 0 } })
    patrolPilot:pushAction(patrol)
    patrol:onStart(patrolShip, patrolCtx)
    patrol:onUpdate(patrolShip, patrolCtx, 0.5)
    check(patrolPilot:currentAction():getName() == "Patrolling",
        "Patrolling job pushes MoveTo toward first waypoint")
    patrolPilot:popAction(patrolShip)
    patrol:onUpdatePassive(patrolShip, patrolCtx, 1.0)
    local patrolAct = patrolPilot:currentAction()
    check(hasActionFlag(patrolAct, "isAttack"),
        "Patrolling job engages detected hostile with Attack")

    -- Escort job
    local charge, _, _ = makeNpc("Freighter", { x = 10, y = 0, z = 0 }, Factions.Trader)
    local guard, guardPilot = makeNpc("Guard-1", { x = 9, y = 0, z = 0 }, Factions.Security)
    local escortCtx = makeCtx({ findHostile = function() return hostile end })
    ---@type NpcEscort
    local escort = EscortJob(charge, { x = -1, y = 0, z = 0 })
    guardPilot:pushAction(escort)
    escort:onUpdate(guard, escortCtx, 0.5)
    check(guardPilot.goal ~= nil and math.abs(guardPilot.goal.x - 9.0) < 1e-4,
        "Escort job holds formation slot relative to charge")
    escort:onUpdatePassive(guard, escortCtx, 1.0)
    local guardAct = guardPilot:currentAction()
    check(hasActionFlag(guardAct, "isAttack"),
        "Escort job pushes leashed Attack when hostile threatens charge")

    -- Marauding job
    local pirate, piratePilot = makeNpc("Corsair-1", { x = 0, y = 0, z = 0 }, Factions.Pirate)
    local maraudCtx = makeCtx({ findHostile = function() return charge.entity end })
    ---@type NpcMarauding
    local maraud = MaraudingJob({ x = 20, y = 0, z = 0 }, 5.0)
    piratePilot:pushAction(maraud)
    maraud:onStart(pirate, maraudCtx)
    maraud:onUpdate(pirate, maraudCtx, 0.5)
    check(#piratePilot.stack == 3, "Marauding job pushes Wait + MoveTo search pair")
    maraud:onUpdatePassive(pirate, maraudCtx, 1.0)
    local pirateAct = piratePilot:currentAction()
    check(hasActionFlag(pirateAct, "isAttack"),
        "Marauding job pushes Attack when prey is spotted")

    combat.Registry:destroyEntity(patrolShip.entity, Enums.Registry.EntityDestroyMode.DestroyChildren)
    combat.Registry:destroyEntity(charge.entity, Enums.Registry.EntityDestroyMode.DestroyChildren)
    combat.Registry:destroyEntity(guard.entity, Enums.Registry.EntityDestroyMode.DestroyChildren)
    combat.Registry:destroyEntity(pirate.entity, Enums.Registry.EntityDestroyMode.DestroyChildren)
    combat.Registry:destroyEntity(hostile, Enums.Registry.EntityDestroyMode.DestroyChildren)
end

print(string.format("\ntest-npc-jobs-and-actions: %d passed, %d failed", passed, failed))
if failed > 0 then os.exit(1) end
