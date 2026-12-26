local Factions = require("Modules.NPC.Factions")
local OreData = require("Shared.Data.OreData")

--- Who may cut what (Config.game.claims).
---
--- A rock's ore never changes hands by itself, only whose it is does. In a
--- system a realm holds firmly, the realm claims the ores that are worth a
--- fight (ores.toml [security]: `min_hostility` is the hostility from which
--- nobody can enforce a claim any more). A permit, bought on the spot, lets
--- the player cut them for a while in every field of that system. Without one
--- it is poaching: what comes up is hot (StolenGoods), and the longer the
--- laser is on, the nearer the claim's alarm is to calling a patrol.
---
--- In contested and lawless systems, in a clan's and in the player's own,
--- everything is anybody's.
---@class (exact) MiningClaims
---@field holder string|nil the realm that claims ore in the system being played
---@field systemId integer|nil
---@field hostility integer
---@field permits table<integer, number> system id -> the game time its permit runs out
---@field alarm number 0..1: how near the claim's alarm is to calling the patrol
---@field cutAt number the game time claimed ore was last poached
---@field patrolAt number|nil the game time of the last patrol
---@field cost integer|nil this system's permit, worked out once
---@field warned { rock: MiningRock, at: number }|nil the rock the player was last warned about
---@field arrived { field: Entity, at: number }|nil the claimed field the ship is in, and since when
---@field polityVersion integer|nil Polities.shareVersion when holder and hostility were last resolved
---@field turningVersion integer|nil OreTurning.version when cost was last computed
---@field arrivedTurningVersion integer|nil OreTurning.version when arrived was last evaluated
local MiningClaims = {
    holder = nil, systemId = nil, hostility = 0, permits = {}, alarm = 0, cutAt = -math.huge,
    polityVersion = nil, turningVersion = nil, arrivedTurningVersion = nil,
}

local AMBER = { 1.0, 0.75, 0.35 }
local GREEN = { 0.55, 0.95, 0.65 }

---@return ConfigGameClaims
local function cfg() return Config.game.claims end

function MiningClaims:reset()
    self.holder, self.systemId, self.hostility = nil, nil, 0
    self.permits, self.alarm, self.cutAt, self.patrolAt = {}, 0, -math.huge, nil
    self.cost, self.warned, self.arrived = nil, nil, nil
    self.polityVersion, self.turningVersion, self.arrivedTurningVersion = nil, nil, nil
end

--- Refresh holder and hostility whenever Polities.shareVersion has advanced.
function MiningClaims:sync()
    if not self.systemId then return end
    local Polities = require("Modules.NPC.Polities")
    local version = Polities.shareVersion
    if self.polityVersion == version then return end
    self.polityVersion = version
    local owner = Polities:ownerOf(self.systemId)
    local lawful = owner and owner.kind == Factions.Security and not owner.isPlayer
    local holder = owner and lawful and owner.id or nil
    local hostility = Polities:hostilityOf(self.systemId)
    if holder ~= self.holder or hostility ~= self.hostility then
        self.holder, self.hostility = holder, hostility
        self.alarm, self.cutAt = 0, -math.huge
        self.cost, self.warned, self.arrived = nil, nil, nil
        self.turningVersion, self.arrivedTurningVersion = nil, nil
    end
end

--- A system is entered (before its miners are let loose on the rocks).
---@param systemId integer
---@param hostility integer
function MiningClaims:enterSystem(systemId, hostility)
    local Polities = require("Modules.NPC.Polities")
    local owner = Polities:ownerOf(systemId)
    local lawful = owner and owner.kind == Factions.Security and not owner.isPlayer
    self.holder = owner and lawful and owner.id or nil
    self.systemId, self.hostility = systemId, hostility
    self.polityVersion = Polities.shareVersion
    self.alarm, self.cutAt, self.patrolAt = 0, -math.huge, nil
    self.cost, self.warned, self.arrived = nil, nil, nil
    self.turningVersion, self.arrivedTurningVersion = nil, nil
end

--- Whether the realm here claims an ore.
---@param itemId integer|nil
---@return boolean
function MiningClaims:claimed(itemId)
    self:sync()
    return self.holder ~= nil and itemId ~= nil and not OreData.allowedAtHostility(itemId, self.hostility)
end

--- Whether the realm here claims any ore a rock currently yields (its base ore,
--- or the rift-turned ore once conversion has begun).
---@param rock MiningRock|nil
---@return boolean
function MiningClaims:rockClaimed(rock)
    if not rock then return false end
    if self:claimed(rock.itemId) then return true end
    return rock.turning ~= nil and (rock.turnShare or 0) > 0 and self:claimed(rock.turning.id)
end

--- Seconds left of the player's permit here (0: none).
---@param now number the game clock
---@return number
function MiningClaims:permitLeft(now)
    local till = self.systemId and self.permits[self.systemId]
    return till and math.max(0, till - now) or 0
end

--- Whether cutting an ore here now is poaching.
---@param itemId integer|nil
---@param now number
---@return boolean
function MiningClaims:poaching(itemId, now)
    return self:claimed(itemId) and self:permitLeft(now) <= 0
end

--- Whether cutting a rock here now is poaching (base ore or active turned ore).
---@param rock MiningRock|nil
---@param now number
---@return boolean
function MiningClaims:rockPoaching(rock, now)
    return self:rockClaimed(rock) and self:permitLeft(now) <= 0
end

--- What a permit costs here: so many units of the ore it is for, a friend of
--- the realm paying less and a stranger with a record more.
---@param fields Entity[] the system's belts and rings
---@return integer credits
function MiningClaims:price(fields)
    self:sync()
    local OreTurning = require("Modules.Exploration.Managers.OreTurning")
    if self.cost and self.turningVersion ~= OreTurning.version then
        self.cost = nil
    end
    if not self.cost then
        local AsteroidOre = require("Shared.Helpers.AsteroidOre")
        ---@type number, number
        local worth, weight = 0, 0
        ---@type table<Entity, boolean>
        local seenBelts = {}
        local rocksShare = Config.game.turning.rocks
        for _, field in ipairs(fields) do
            seenBelts[field] = true
            local baseOres = AsteroidOre.forField(field)
            for _, ore in ipairs(baseOres) do
                if self:claimed(ore.def.id) then
                    worth = worth + ore.weight * (ore.def.startEquilibriumPrice or 0)
                    weight = weight + ore.weight
                end
            end
            local byField = OreTurning.live[field]
            if byField then
                local turnWeight = (baseOres.total > 0 and baseOres.total or 1) * rocksShare
                for _, turning in pairs(byField) do
                    if turning.ore and (not turning.state or turning.state.systemId == self.systemId)
                        and self:claimed(turning.ore.id) then
                        worth = worth + turnWeight * (turning.ore.startEquilibriumPrice or 0)
                        weight = weight + turnWeight
                    end
                end
            end
        end
        for belt, byField in pairs(OreTurning.live) do
            if not seenBelts[belt] then
                for _, turning in pairs(byField) do
                    if turning.ore and (not turning.state or turning.state.systemId == self.systemId)
                        and self:claimed(turning.ore.id) then
                        worth = worth + rocksShare * (turning.ore.startEquilibriumPrice or 0)
                        weight = weight + rocksShare
                    end
                end
            end
        end
        self.cost = math.floor((weight > 0 and worth / weight or 0) * cfg().permitUnits + 0.5)
        self.turningVersion = OreTurning.version
    end
    local standing = self.holder and require("Modules.NPC.Reputation"):get(self.holder) or 0
    local k = 1 - cfg().standingShare * math.max(-1, math.min(1, standing))
    return math.max(cfg().minPrice, math.floor(self.cost * k / 50 + 0.5) * 50)
end

--- Whether the realm sells the player a permit at all.
---@return boolean
function MiningClaims:sells()
    self:sync()
    return self.holder ~= nil and not Factions.isHostile(self.holder, Factions.Player)
end

--- The claimed rock the player has in mind: the one being offered on. The
--- targeted rock when it is near enough, else the one the laser would cut.
---@param game Meridian
---@return MineableRockInfo|nil
function MiningClaims:focus(game)
    self:sync()
    local info = game.rockTarget
    if info and not info.lance and info.entity:isValid() and info.rock.yield >= 1 then
        local here = game:shipPosition()
        if here and here:distance(info.pos) <= cfg().offerRange then
            return self:rockClaimed(info.rock) and info or nil
        end
    end
    info = game.miningTarget
    if info and not info.lance and info.entity:isValid() and self:rockClaimed(info.rock) then return info end
    return nil
end

---@return string
local function interactKey()
    if not rawget(_G, "Button") and not package.loaded["Input.ControlsHelp"] then return "F" end
    return require("Input.ControlsHelp").interactKey()
end

--- The offer the player has now (Meridian:interaction draws it, F takes it):
--- at a claimed rock, or for a little while on flying into a field that has
--- some. nil: none.
---@param game Meridian
---@return MeridianInteraction|nil
function MiningClaims:offer(game)
    self:sync()
    local now = game.simTime or 0
    if not self.holder or self:permitLeft(now) > 0 then return nil end
    local canMine = game:miningMount(nil, "mining") ~= nil
        or require("Modules.Constructs.Managers.DroneKinds.Harvest").racked(game, "pickers") > 0
    if not canMine then return nil end
    local info = self:focus(game)
    if not info and not (self.arrived and now - self.arrived.at < cfg().offerSeconds) then return nil end
    local PlayerWallet = require("Modules.Economy.Managers.PlayerWallet")
    local name = Factions.name(self.holder)
    local price = self:price(game.beltEntities or {})
    local claimedName = info and (
        self:claimed(info.rock.itemId) and info.rock.item
        or (info.rock.turning and (info.rock.turnShare or 0) > 0
            and self:claimed(info.rock.turning.id) and info.rock.turning.displayName)
        or info.rock.item
    )
    local what = info and (game:knowsRock(info) and "this " .. claimedName or "this rock")
        or "the rare ore in this field"
    ---@type MeridianInteraction
    local it = {
        kind = "permit", key = interactKey(), hold = true, position = info and info.pos or nil,
        drop = 44, -- (clear of the rock's own label)
        label = "Hold to buy a mining permit  ·  " .. PlayerWallet.format(price),
        sub = string.format("%s claims %s  ·  %d min, every field here", name, what,
            math.floor(cfg().permitSeconds / 60 + 0.5)),
        subColor = AMBER,
    }
    if not self:sells() then
        it.kind, it.hold, it.enabled = "refused", nil, false
        it.label = name .. " will not sell you a mining permit"
        it.sub = "It claims " .. what .. ", and you are not welcome here"
    elseif not PlayerWallet:has(price) then
        it.kind, it.hold, it.enabled = "refused", nil, false
        it.label = "Mining permit  ·  " .. PlayerWallet.format(price)
        it.sub2, it.sub2Color = "You have " .. PlayerWallet.format(PlayerWallet:get()), { 1.0, 0.45, 0.35 }
    end
    return it
end

--- Buy the permit offered. If the laser was stopped at the claim just now, it
--- goes to work.
---@param game Meridian
---@return boolean bought
function MiningClaims:buy(game)
    local now = game.simTime or 0
    local systemId = self.systemId
    if not systemId or not self:sells() or self:permitLeft(now) > 0 then return false end
    local price = self:price(game.beltEntities or {})
    if not require("Modules.Economy.Managers.PlayerWallet"):remove(price, "Mining permit") then return false end
    ---@type number
    local till = now + cfg().permitSeconds
    self.permits[systemId] = till
    self.alarm = 0
    game:notify(string.format("Mining permit bought: every claimed seam here is yours to cut for %d min.",
        math.floor(cfg().permitSeconds / 60 + 0.5)), GREEN)
    local warned = self.warned
    self.warned = nil
    if warned and now - warned.at < cfg().warnSeconds and not game:isMining() then game:toggleMining() end
    return true
end

--- The laser is turned on a rock: false when it is claimed and the player has
--- to be told first. Asked again soon after, they mean it.
---@param game Meridian
---@param rock MiningRock
---@return boolean goAhead
function MiningClaims:mayStart(game, rock)
    local now = game.simTime or 0
    if not self:rockPoaching(rock, now) then return true end
    local last = self.warned
    self.warned = { rock = rock, at = now }
    if last and last.rock == rock and now - last.at < cfg().warnSeconds then return true end
    game:notify(string.format("%s claims this rock. %s, or start the laser again to poach it.",
        Factions.name(self.holder or ""),
        self:sells() and string.format("Hold %s for a permit", interactKey()) or "They will not sell you a permit"),
        AMBER)
    return false
end

--- Claimed ore came aboard: without a permit it is hot.
---@param game Meridian
---@param itemId integer
---@param units integer
function MiningClaims:taken(game, itemId, units)
    local now = game.simTime or 0
    if not self:poaching(itemId, now) then return end
    require("Modules.Economy.Managers.StolenGoods").mark(
        require("Modules.Economy.Managers.PlayerCargo"):get(), itemId, units, now)
end

--- Whether a lawful ship is near enough to see what the laser is on.
---@param game Meridian
---@return boolean
local function seen(game)
    local here = game:shipPosition()
    if not here or not game.npcs then return false end
    local NpcSystem = require("Modules.NPC.NpcLifecycle")
    for _, record in ipairs(game.npcs.records) do
        if Factions.isLawful(record.faction) and NpcSystem:isActive(record)
            and record.body:getPos():distance(here) <= cfg().seenRange then
            return true
        end
    end
    return false
end

--- Each step: the alarm of a claim being poached, and the ship's coming into
--- a field with claimed ore.
---@param game Meridian
---@param dt number
function MiningClaims:update(game, dt)
    self:sync()
    if not self.holder or game.docked or game.playerDead then return end
    local now = game.simTime or 0
    self:inField(game, now)
    local job = game:miningJobInfo()
    local rock = job and job.rock and not job.rock.lance and job.rock.rock or nil
    if rock and self:rockPoaching(rock, now) then
        self.cutAt = now
        local c = cfg()
        local time = c.alarmSeconds[math.max(1, math.min(#c.alarmSeconds, self.hostility + 1))]
        local hidden = (game.cloak and game.cloak.active)
            or require("Modules.Constructs.Systems.Deception").masked(game)
        local before = self.alarm
        self.alarm = self.alarm + dt / time * (seen(game) and c.seenRate or 1) * (hidden and c.hiddenRate or 1)
        if before < c.warnAt and self.alarm >= c.warnAt and self.alarm < 1 then
            game:notify(string.format("The claim's alarm is at %d%%. Stop cutting, or a patrol comes.",
                math.floor(self.alarm * 100)), { 1.0, 0.45, 0.35 })
        end
        if self.alarm >= 1 then
            self.alarm = 0
            require("Modules.NPC.Wanted"):crime("poaching")
            if not self.patrolAt or now - self.patrolAt > c.patrolEvery then
                self.patrolAt = now
                game:claimPatrol(c.patrolShips)
            end
        end
    elseif self.alarm > 0 and now - self.cutAt > 2 then
        self.alarm = math.max(0, self.alarm - dt / cfg().calmSeconds)
    end
end

--- The dense field the ship is at, if any: the offer shows for a little while
--- from coming to one with claimed ore.
---@param game Meridian
---@param now number
function MiningClaims:inField(game, now)
    self:sync()
    local here = game:shipPosition()
    if not here then return end
    local OreTurning = require("Modules.Exploration.Managers.OreTurning")
    local edge = Config.game.travelDrive.fieldStandoff * 1.2
    for _, place in ipairs(require("Modules.Exploration.Managers.AsteroidFields").places) do
        if here:distance(place.position) <= place.field.radius + edge then
            local turningChanged = self.arrived ~= nil and self.arrived.at == -math.huge
                and self.arrivedTurningVersion ~= OreTurning.version
            if not self.arrived or self.arrived.field ~= place.anchor or turningChanged then
                local any = false
                for _, ore in ipairs(require("Shared.Helpers.AsteroidOre").forField(place.belt)) do
                    any = any or self:claimed(ore.def.id)
                end
                if not any then
                    local byField = OreTurning.live[place.belt]
                    local turning = byField and byField[place.field.index]
                    if turning and turning.ore
                        and (not turning.state or OreTurning.progress(turning.state, now) > 0) then
                        any = self:claimed(turning.ore.id)
                    end
                end
                self.arrived = { field = place.anchor, at = any and now or -math.huge }
                self.arrivedTurningVersion = OreTurning.version
            end
            return
        end
    end
    self.arrived = nil
    self.arrivedTurningVersion = nil
end

---@class (exact) MiningClaimsSave
---@field permits { system: integer, till: number }[]

---@param now number
---@return MiningClaimsSave
function MiningClaims:snapshot(now)
    ---@type { system: integer, till: number }[]
    local permits = {}
    for system, till in pairs(self.permits) do
        if till > now then permits[#permits + 1] = { system = system, till = till } end
    end
    return { permits = permits }
end

---@param data MiningClaimsSave
function MiningClaims:restore(data)
    self:reset()
    for _, p in ipairs(data.permits) do self.permits[p.system] = p.till end
end

return MiningClaims
