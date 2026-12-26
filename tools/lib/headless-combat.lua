--[[----------------------------------------------------------------------------
  headless-combat: shared headless LuaJIT combat, vector math, and ship/game
  builder library for Meridian domain tests.

  Builds on tools/lib/headless_env.lua and tools/lib/headless-world.lua to
  provide full vector/quat math (`Vec3f`, `Vec3d`, `Position`, `Quat`), `ffi`
  `RigidBody` stubs, `ShotField` and `Intercept` shims, real definitions and
  registries (`ConstructComponents`, `CoreComponents`, `Hulls`, `Fittings`,
  `WeaponRegistry`), plus reusable `makeMockShip` and `makeMockGame` builders.
----------------------------------------------------------------------------]]

local HeadlessCombat = {}

---@class (exact) HeadlessVec3
---@field __index? HeadlessVec3
---@field x number
---@field y number
---@field z number
---@field length fun(self: HeadlessVec3): number
---@field lengthSquared fun(self: HeadlessVec3): number
---@field normalize fun(self: HeadlessVec3): HeadlessVec3
---@field dot fun(self: HeadlessVec3, o: HeadlessVec3): number
---@field cross fun(self: HeadlessVec3, o: HeadlessVec3): HeadlessVec3
---@field scale fun(self: HeadlessVec3, by: number): HeadlessVec3

---@class (exact) HeadlessQuat
---@field __index? HeadlessQuat
---@field x number
---@field y number
---@field z number
---@field w number
---@field mulV fun(self: HeadlessQuat, v: HeadlessVec3): Vec3f
---@field getForward fun(self: HeadlessQuat): Vec3f
---@field getUp fun(self: HeadlessQuat): Vec3f
---@field getRight fun(self: HeadlessQuat): Vec3f
---@field inverse fun(self: HeadlessQuat): HeadlessQuat

---@class (exact) HeadlessCombatOpts
---@field repoRoot? string
---@field quietWarn? boolean
---@field stubPhysics? boolean

---@class (exact) MockShipOpts
---@field name? string
---@field pos? { x: number, y: number, z: number }
---@field radius? number
---@field health? number
---@field shield? number
---@field shieldRegen? number
---@field armor? number
---@field team? string
---@field sizeClass? string
---@field hullName? string
---@field hullClass? string
---@field moduleSlots? integer
---@field baseCargoMass? number
---@field flownByPlayer? boolean
---@field mounts? { mountId: string, sizeClass: string, weaponId?: string|integer }[]

---@class (exact) MockGameOpts
---@field seed? integer
---@field simTime? number
---@field currentSystemId? integer
---@field playerShip? Entity
---@field world? HeadlessPhysicsWorld

---@class (exact) MockGameMessage
---@field kind string
---@field title? string
---@field text string
---@field color? number[]

---@class (exact) HeadlessMockGame : Meridian
---@field __index? HeadlessMockGame
---@field seed integer
---@field simTime number
---@field currentSystemId integer
---@field playerShip Entity|nil
---@field target Entity|nil
---@field world HeadlessPhysicsWorld
---@field rng HeadlessRNG
---@field docked boolean
---@field jump? table<string, number|string|boolean>
---@field playerDead boolean
---@field debugGod boolean
---@field starEntity Entity|nil
---@field messages MockGameMessage[]
---@field logMessage fun(self: HeadlessMockGame, text: string, color?: number[])
---@field notify fun(self: HeadlessMockGame, text: string, color?: number[])
---@field alert fun(self: HeadlessMockGame, title: string, text: string, color?: number[])
---@field shipPosition fun(self: HeadlessMockGame): Position|nil
local HeadlessMockGameMT = {}
HeadlessMockGameMT.__index = HeadlessMockGameMT

---@class (exact) HeadlessEntityFactory
---@field Create fun(name: string, ...: Component): Entity

---@class (exact) HeadlessPhysicsComponents
---@field Density PhysicsDensityComponent
---@field Mass MassComponent
---@field RigidBody RigidBodyComponent
---@field Transform TransformComponent

---@class (exact) HeadlessCoreComponents
---@field __index? HeadlessCoreComponents
---@field Children ChildrenComponent
---@field Parent ParentComponent
---@field Seed SeedComponent
---@field Tag TagComponent
---@field Type TypeComponent
---@field Empty EmptyComponent
---@field Health HealthComponent
---@field Name NameComponent
local HeadlessCoreComponentsMT = {}
HeadlessCoreComponentsMT.__index = HeadlessCoreComponentsMT

---@class (exact) HeadlessConstructComponents
---@field __index? HeadlessConstructComponents
---@field ShipData ShipDataComponent
---@field Engines EnginesComponent
---@field Defense DefenseComponent
---@field TravelDrive TravelDriveComponent
---@field AutoPilot AutoPilotComponent
---@field ShipFlightControl ShipFlightControlComponent
---@field Targetable TargetableComponent
---@field Turret TurretComponent
---@field Targeting TargetingComponent
---@field WeaponControl WeaponControlComponent
---@field WeaponCapacitor WeaponCapacitorComponent
---@field WeaponTracking WeaponTrackingComponent
---@field Beam BeamComponent
---@field Loadout LoadoutComponent
---@field StationPart StationPartComponent
---@field StationDrone StationDroneComponent
local HeadlessConstructComponentsMT = {}
HeadlessConstructComponentsMT.__index = HeadlessConstructComponentsMT

---@class (exact) HeadlessEconomyComponents
---@field __index? HeadlessEconomyComponents
---@field Expiry ExpiryComponent
---@field Item ItemComponent
---@field OrderBook OrderBookComponent
---@field Ownership OwnershipComponent
---@field Production ProductionComponent
---@field Quantity QuantityComponent
---@field Stock StockComponent
---@field Workforce WorkforceComponent
local HeadlessEconomyComponentsMT = {}
HeadlessEconomyComponentsMT.__index = HeadlessEconomyComponentsMT

---@class (exact) HeadlessCombatEnv
---@field repoRoot string
---@field HeadlessEnv HeadlessEnv
---@field World HeadlessWorldEnv
---@field Registry Registry
---@field Entity HeadlessEntityFactory
---@field CoreComponents HeadlessCoreComponents
---@field PhysicsComponents HeadlessPhysicsComponents
---@field ConstructComponents HeadlessConstructComponents
---@field EconomyComponents HeadlessEconomyComponents
---@field Items Items
---@field Hulls Hulls
---@field Fittings Fittings
---@field WeaponRegistry WeaponRegistry
---@field makeRigidBody fun(pos?: { x: number, y: number, z: number }, radius?: number): HeadlessRigidBody
---@field makeMockPhysicsWorld fun(): HeadlessPhysicsWorld
---@field makeMockShip fun(opts?: MockShipOpts): Entity
---@field makeMockGame fun(opts?: MockGameOpts): HeadlessMockGame

---@return string
local function defaultRepoRoot()
    local thisFile = debug.getinfo(1, "S").source:gsub("^@", "")
    return thisFile:match("^(.*)[/\\]tools[/\\]lib[/\\]headless%-combat%.lua$") or "."
end

---@class (exact) HeadlessVec3
local VecMT = {}
VecMT.__index = VecMT

--- Create a vector with full headless math metamethods.
---@param x? number
---@param y? number
---@param z? number
---@return HeadlessVec3
local function newVec(x, y, z)
    return setmetatable({ x = x or 0, y = y or 0, z = z or 0 }, VecMT)
end

---@param by number
---@return HeadlessVec3
function VecMT:scale(by)
    return newVec(self.x * by, self.y * by, self.z * by)
end

---@return number
function VecMT:length()
    return math.sqrt(self.x * self.x + self.y * self.y + self.z * self.z)
end

---@return number
function VecMT:lengthSquared()
    return self.x * self.x + self.y * self.y + self.z * self.z
end

---@return HeadlessVec3
function VecMT:normalize()
    local l = self:length()
    if l < 1e-9 then return newVec(0, 0, 1) end
    return newVec(self.x / l, self.y / l, self.z / l)
end

---@param o HeadlessVec3
---@return number
function VecMT:dot(o)
    return self.x * o.x + self.y * o.y + self.z * o.z
end

---@param o HeadlessVec3
---@return HeadlessVec3
function VecMT:cross(o)
    return newVec(
        self.y * o.z - self.z * o.y,
        self.z * o.x - self.x * o.z,
        self.x * o.y - self.y * o.x
    )
end

---@param o HeadlessVec3
---@return HeadlessVec3
function VecMT:__add(o)
    return newVec(self.x + o.x, self.y + o.y, self.z + o.z)
end

---@param o HeadlessVec3
---@return HeadlessVec3
function VecMT:__sub(o)
    return newVec(self.x - o.x, self.y - o.y, self.z - o.z)
end

---@param s number
---@return HeadlessVec3
function VecMT:__mul(s)
    return newVec(self.x * s, self.y * s, self.z * s)
end

---@return HeadlessVec3
function VecMT:__unm()
    return newVec(-self.x, -self.y, -self.z)
end

---@class (exact) HeadlessQuat
local QuatMT = {}
QuatMT.__index = QuatMT

---@param x number
---@param y number
---@param z number
---@param w number
---@return HeadlessQuat
local function newQuat(x, y, z, w)
    return setmetatable({ x = x, y = y, z = z, w = w }, QuatMT)
end

---@param o HeadlessQuat
---@return HeadlessQuat
function QuatMT:__mul(o)
    return newQuat(
        self.w * o.x + self.x * o.w + self.y * o.z - self.z * o.y,
        self.w * o.y - self.x * o.z + self.y * o.w + self.z * o.x,
        self.w * o.z + self.x * o.y - self.y * o.x + self.z * o.w,
        self.w * o.w - self.x * o.x - self.y * o.y - self.z * o.z
    )
end

---@param v HeadlessVec3
---@return Vec3f
function QuatMT:mulV(v)
    local x, y, z, w = self.x, self.y, self.z, self.w
    local tx, ty, tz = 2 * (y * v.z - z * v.y), 2 * (z * v.x - x * v.z), 2 * (x * v.y - y * v.x)
    return Vec3f(v.x + w * tx + y * tz - z * ty, v.y + w * ty + z * tx - x * tz, v.z + w * tz + x * ty - y * tx)
end
---@param to HeadlessQuat
---@param t number
---@return HeadlessQuat
function QuatMT:slerp(to, t)
    local dot = self.x * to.x + self.y * to.y + self.z * to.z + self.w * to.w
    local sign = dot < 0 and -1 or 1
    local off = math.acos(math.min(1, dot * sign))
    if off < 1e-6 then return newQuat(to.x, to.y, to.z, to.w) end
    local a, b = math.sin((1 - t) * off) / math.sin(off), sign * math.sin(t * off) / math.sin(off)
    return newQuat(self.x * a + to.x * b, self.y * a + to.y * b, self.z * a + to.z * b, self.w * a + to.w * b)
end
--- Looking along `look`, by its heading alone: none is looked up or down from.
---@param look HeadlessVec3
---@return HeadlessQuat
local function headingOf(look)
    local half = math.atan2(-look.x, -look.z) / 2
    return newQuat(0, math.sin(half), 0, math.cos(half))
end
---@return Vec3f
function QuatMT:getForward() return Vec3f(0, 0, 1) end
---@return Vec3f
function QuatMT:getUp() return Vec3f(0, 1, 0) end
---@return Vec3f
function QuatMT:getRight() return Vec3f(1, 0, 0) end
---@return HeadlessQuat
function QuatMT:inverse()
    return newQuat(-self.x, -self.y, -self.z, self.w)
end

local makeVec3 = newVec

---@class (exact) HeadlessMockTurretComponent : TurretComponent
---@field __index? HeadlessMockTurretComponent
---@field mountId string
---@field mountSizeClass string|integer|nil
---@field weaponId string|integer|nil
---@field weaponRef WeaponDefinition|nil
---@field getMountId fun(self: HeadlessMockTurretComponent): string
local MockTurretMT = {}
MockTurretMT.__index = MockTurretMT

---@class (exact) HeadlessMockWeaponMount : WeaponMount
---@field __index? HeadlessMockWeaponMount
local MockWeaponMountMT = {}
MockWeaponMountMT.__index = MockWeaponMountMT

--- Initialize the headless combat environment and return shared handles/builders.
---@param opts? HeadlessCombatOpts
---@return HeadlessCombatEnv
function HeadlessCombat.setup(opts)
    opts = opts or {}
    local repoRoot = opts.repoRoot or defaultRepoRoot()

    local toolsPath = repoRoot .. "/tools/?.lua"
    if not package.path:find(toolsPath, 1, true) then
        package.path = toolsPath .. ";" .. package.path
    end

    local HeadlessEnv = require("lib.headless_env")
    local HeadlessWorld = require("lib.headless-world")

    local worldEnv = HeadlessWorld.setup({
        repoRoot = repoRoot,
        loadGameConfig = true,
        quietWarn = opts.quietWarn ~= false,
        stubPhysics = opts.stubPhysics,
    })

    -- Upgrade vector, Position, Quat, and Color globals to full math-capable shims
    HeadlessEnv.setGlobal("Vec3f", makeVec3)
    HeadlessEnv.setGlobal("Vec3d", makeVec3)
    HeadlessEnv.setGlobal("Position", setmetatable({
        New = makeVec3,
    }, {
        ---@param _ { New: fun(x?: number, y?: number, z?: number): HeadlessVec3 }
        ---@param x? number
        ---@param y? number
        ---@param z? number
        ---@return HeadlessVec3
        __call = function(_, x, y, z) return makeVec3(x, y, z) end,
    }))

    HeadlessEnv.setGlobal("Quat", {
        Identity = function() return setmetatable({ x = 0, y = 0, z = 0, w = 1 }, QuatMT) end,
        FromLookUp = headingOf,
        FromAxisAngle = function() return setmetatable({ x = 0, y = 0, z = 0, w = 1 }, QuatMT) end,
        FromEuler = function() return setmetatable({ x = 0, y = 0, z = 0, w = 1 }, QuatMT) end,
    })

    HeadlessEnv.setGlobal("Color", setmetatable({
        ---@param c table<string|number, number>
        ---@return { r: number, g: number, b: number, a: number }
        from = function(c)
            if type(c) == "table" then
                return { r = c.r or c[1] or 1, g = c.g or c[2] or 1, b = c.b or c[3] or 1, a = c.a or c[4] or 1 }
            end
            return { r = 1, g = 1, b = 1, a = 1 }
        end,
    }, {
        ---@param _ { from: fun(c: table<string|number, number>): { r: number, g: number, b: number, a: number } }
        ---@param r? number
        ---@param g? number
        ---@param b? number
        ---@param a? number
        ---@return { r: number, g: number, b: number, a: number }
        __call = function(_, r, g, b, a)
            return { r = r or 1, g = g or 1, b = b or 1, a = a or 1 }
        end,
    }))

    HeadlessEnv.setGlobal("ShotField", {
        Create = function()
            local nextSlot = 0
            return {
                add = function() nextSlot = nextSlot + 1; return nextSlot end,
                remove = function() end,
                clear = function() end,
                clearContacts = function() end,
                addContact = function() end,
                setGuidance = function() end,
                step = function() return 0 end,
                getPos = function() end,
                getVelocity = function() end,
                getFlown = function() return 0 end,
                setPos = function() end,
            }
        end,
    })

    HeadlessEnv.setGlobal("Intercept", {
        ---@param _px number
        ---@param _py number
        ---@param _pz number
        ---@param _vx number
        ---@param _vy number
        ---@param _vz number
        ---@param _ax number
        ---@param _ay number
        ---@param _az number
        ---@param _confidence number
        ---@param cx number
        ---@param cy number
        ---@param cz number
        ---@param mx number
        ---@param my number
        ---@param mz number
        ---@param _dt number
        ---@param _velocityResponse number
        ---@param _accelerationResponse number
        ---@param _sampleRate number
        ---@param _turnFloor number
        ---@param _turnLimit number
        ---@param _damping number
        ---@param out table<integer, number>
        ---@param _outSize integer
        StepTrack = function(
            _px, _py, _pz, _vx, _vy, _vz, _ax, _ay, _az, _confidence,
            cx, cy, cz, mx, my, mz,
            _dt, _velocityResponse, _accelerationResponse, _sampleRate, _turnFloor, _turnLimit, _damping,
            out, _outSize
        )
            out[0], out[1], out[2] = cx, cy, cz
            out[3], out[4], out[5] = mx, my, mz
            out[6], out[7], out[8] = 0, 0, 0
            out[9] = 1.0
        end,
        ---@param sx number
        ---@param sy number
        ---@param sz number
        ---@param _ovx number
        ---@param _ovy number
        ---@param _ovz number
        ---@param tx number
        ---@param ty number
        ---@param tz number
        ---@param _vx number
        ---@param _vy number
        ---@param _vz number
        ---@param _ax number
        ---@param _ay number
        ---@param _az number
        ---@param speed number
        ---@param _offy number
        ---@param _offz number
        ---@param _wx number
        ---@param _wy number
        ---@param _wz number
        ---@param _shotSpeed number
        ---@param _horizon number
        ---@param _range number
        ---@param _turnFloor number
        ---@param _turnLimit number
        ---@param _damping number
        ---@param _warm number
        ---@param out table<integer, number>
        ---@param _outSize integer
        ---@return boolean
        Solve = function(
            sx, sy, sz, _ovx, _ovy, _ovz, tx, ty, tz,
            _vx, _vy, _vz, _ax, _ay, _az, speed,
            _offy, _offz, _wx, _wy, _wz, _shotSpeed,
            _horizon, _range, _turnFloor, _turnLimit, _damping, _warm,
            out, _outSize
        )
            local dx, dy, dz = tx - sx, ty - sy, tz - sz
            local dist = math.sqrt(dx * dx + dy * dy + dz * dz)
            local t = (speed and speed > 0) and (dist / speed) or 0
            out[0] = t
            out[1], out[2], out[3] = tx, ty, tz
            out[4] = t
            return true
        end,
    })

    -- Additional combat effect/model stubs
    HeadlessEnv.setPreload("Modules.Constructs.Effects.Pulse", function()
        return {
            new = function() return {} end,
            Render = function() end,
        }
    end)
    HeadlessEnv.setPreload("Shared.Gen.Models.WeaponModels", function()
        return { getTurretMeshes = function() return {}, nil end }
    end)
    HeadlessEnv.setPreload("Modules.Constructs.Entities.PointLightEffectEntity", function()
        return function()
            return { isValid = function() return true end }
        end
    end)
    HeadlessEnv.setPreload("Modules.Constructs.Entities.ExplosionEffectEntity", function()
        return function()
            return { isValid = function() return true end }
        end
    end)
    HeadlessEnv.setPreload("Modules.Constructs.Systems.CombatLog", function()
        return {
            report = function() end,
            reportHazard = function() end,
            getLastCause = function() return nil end,
            getLastAttacker = function() return nil end,
        }
    end)

    -- Real ECS, components, definitions, and registries
    local Registry = require("Core.ECS.Registry")
    local rawEntity = require("Core.ECS.Entity")
    ---@type HeadlessEntityFactory
    local Entity = {
        Create = rawEntity.Create,
    }
    local rawCore = require("Modules.Core.Components")
    local CoreComponents = setmetatable({
        Children = rawCore.Children,
        Parent = rawCore.Parent,
        Seed = rawCore.Seed,
        Tag = rawCore.Tag,
        Type = rawCore.Type,
        Empty = rawCore.Empty,
        Health = rawCore.Health,
        Name = rawCore.Name,
    }, HeadlessCoreComponentsMT)
    local PhysicsComponents = worldEnv.PhysicsComponents
    local rawConstruct = require("Modules.Constructs.Components")
    local ConstructComponents = setmetatable({
        ShipData = rawConstruct.ShipData,
        Engines = rawConstruct.Engines,
        Defense = rawConstruct.Defense,
        TravelDrive = rawConstruct.TravelDrive,
        AutoPilot = rawConstruct.AutoPilot,
        ShipFlightControl = rawConstruct.ShipFlightControl,
        Targetable = rawConstruct.Targetable,
        Turret = rawConstruct.Turret,
        Targeting = rawConstruct.Targeting,
        WeaponControl = rawConstruct.WeaponControl,
        WeaponCapacitor = rawConstruct.WeaponCapacitor,
        WeaponTracking = rawConstruct.WeaponTracking,
        Beam = rawConstruct.Beam,
        Loadout = rawConstruct.Loadout,
        StationPart = rawConstruct.StationPart,
        StationDrone = rawConstruct.StationDrone,
    }, HeadlessConstructComponentsMT)
    local rawEconomy = require("Modules.Economy.Components")
    local EconomyComponents = setmetatable({
        Expiry = rawEconomy.Expiry,
        Item = rawEconomy.Item,
        OrderBook = rawEconomy.OrderBook,
        Ownership = rawEconomy.Ownership,
        Production = rawEconomy.Production,
        Quantity = rawEconomy.Quantity,
        Stock = rawEconomy.Stock,
        Workforce = rawEconomy.Workforce,
    }, HeadlessEconomyComponentsMT)

    rawset(Config, "weapons", Config.weapons or {})
    require("Config.Weapons.WeaponConfig")
    require("Shared.Definitions.WeaponDefs")
    require("Shared.Definitions.ItemDefs")
    require("Shared.Definitions.HullDefs")
    require("Shared.Definitions.FittingDefs")

    local Items = require("Shared.Registries.Items")
    local Hulls = require("Shared.Registries.Hulls")
    local Fittings = require("Shared.Registries.Fittings")
    local WeaponRegistry = require("Shared.Registries.WeaponRegistry")

    ---@param shipOpts? MockShipOpts
    ---@return Entity
    local function makeMockShip(shipOpts)
        shipOpts = shipOpts or {}
        local hull = shipOpts.hullName and Hulls:getByName(shipOpts.hullName) or nil
        local hullClass = shipOpts.hullClass or (hull and hull.class) or "S"
        local moduleSlots = shipOpts.moduleSlots or (hull and hull.moduleSlots) or 3
        local auxiliarySlots = (hull and hull.auxiliarySlots) or 1
        local keystoneSlots = (hull and hull.keystoneSlots) or (hullClass == "C" and 1 or 0)
        local baseCargoMass = shipOpts.baseCargoMass or (hull and hull.cargoCapacity) or 100

        local loadout = ConstructComponents.Loadout(moduleSlots, auxiliarySlots, keystoneSlots)
        loadout.hullClass = hullClass
        loadout.baseCargoMass = baseCargoMass
        if shipOpts.flownByPlayer ~= nil then
            loadout.flownByPlayer = shipOpts.flownByPlayer
        end

        local defense = ConstructComponents.Defense(
            shipOpts.health or 300,
            shipOpts.shield or 200,
            shipOpts.armor or 20,
            shipOpts.shieldRegen or 5
        )
        local health = CoreComponents.Health(shipOpts.health or 300)
        local flight = ConstructComponents.ShipFlightControl()
        local targetable = ConstructComponents.Targetable(
            shipOpts.team or "player",
            shipOpts.sizeClass or "small"
        )
        local transform = PhysicsComponents.Transform()
        local pos = shipOpts.pos and Position(shipOpts.pos.x, shipOpts.pos.y, shipOpts.pos.z) or Position(0, 0, 0)
        transform:setPos(pos)

        local rb = HeadlessWorld.makeRigidBody(pos, shipOpts.radius or 0.05)
        local rbComp = PhysicsComponents.RigidBody(rb)

        local ship = Entity.Create(
            shipOpts.name or "MockShip",
            transform,
            rbComp,
            health,
            defense,
            loadout,
            flight,
            targetable
        )

        if shipOpts.mounts then
            ---@type WeaponMount[]
            local handles = {}
            for _, m in ipairs(shipOpts.mounts) do
                local mountId = m.mountId
                local turretComp = setmetatable({
                    mountId = mountId,
                    mountSizeClass = m.sizeClass,
                    weaponId = m.weaponId,
                    weaponRef = nil,
                    ---@param self HeadlessMockTurretComponent
                    ---@return string
                    getMountId = function(self) return self.mountId end,
                }, MockTurretMT)
                handles[#handles + 1] = setmetatable({
                    mountId = mountId,
                    component = turretComp,
                }, MockWeaponMountMT)
            end
            ship.turretHandles = handles
        end

        return ship
    end

    ---@param gameOpts? MockGameOpts
    ---@return HeadlessMockGame
    local function makeMockGame(gameOpts)
        gameOpts = gameOpts or {}
        local world = gameOpts.world or HeadlessWorld.makeMockPhysicsWorld()
        local seed = gameOpts.seed or 42
        local game = setmetatable({
            seed = seed,
            simTime = gameOpts.simTime or 0,
            currentSystemId = gameOpts.currentSystemId or 1,
            playerShip = gameOpts.playerShip,
            target = nil,
            world = world,
            rng = HeadlessEnv.createRNG(seed),
            docked = false,
            playerDead = false,
            debugGod = false,
            starEntity = nil,
            messages = {},
            ---@param self HeadlessMockGame
            ---@param text string
            ---@param color? number[]
            logMessage = function(self, text, color)
                self.messages[#self.messages + 1] = { kind = "log", text = text, color = color }
            end,
            ---@param self HeadlessMockGame
            ---@param text string
            ---@param color? number[]
            notify = function(self, text, color)
                self.messages[#self.messages + 1] = { kind = "notify", text = text, color = color }
            end,
            ---@param self HeadlessMockGame
            ---@param title string
            ---@param text string
            ---@param color? number[]
            alert = function(self, title, text, color)
                self.messages[#self.messages + 1] = { kind = "alert", title = title, text = text, color = color }
            end,
            ---@param self HeadlessMockGame
            ---@return Position|nil
            shipPosition = function(self)
                if not self.playerShip or not self.playerShip:isValid() then return nil end
                local rbComp = self.playerShip:get(PhysicsComponents.RigidBody)
                local rb = rbComp and rbComp:getRigidBody()
                if rb then return rb:getPos() end
                local tr = self.playerShip:get(PhysicsComponents.Transform)
                return tr and tr:getPos() or nil
            end,
        }, HeadlessMockGameMT)
        return game
    end

    ---@type HeadlessCombatEnv
    local env = {
        repoRoot = repoRoot,
        HeadlessEnv = HeadlessEnv,
        World = worldEnv,
        Registry = Registry,
        Entity = Entity,
        CoreComponents = CoreComponents,
        PhysicsComponents = PhysicsComponents,
        ConstructComponents = ConstructComponents,
        EconomyComponents = EconomyComponents,
        Items = Items,
        Hulls = Hulls,
        Fittings = Fittings,
        WeaponRegistry = WeaponRegistry,
        makeRigidBody = HeadlessWorld.makeRigidBody,
        makeMockPhysicsWorld = HeadlessWorld.makeMockPhysicsWorld,
        makeMockShip = makeMockShip,
        makeMockGame = makeMockGame,
    }
    return env
end

return HeadlessCombat
