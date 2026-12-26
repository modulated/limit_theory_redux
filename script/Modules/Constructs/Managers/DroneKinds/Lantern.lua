local Actions = require("Modules.NPC.Actions")
local Common = require("Modules.Constructs.Managers.DroneKinds.Common")
local Factions = require("Modules.NPC.Factions")
local SignalTracker = require("Modules.Sensors.SignalTracker")
local SystemOverview = require("Modules.Navigation.Systems.SystemOverview")

--- Grave Lanterns: scouts. Each flies to a signal the ship has heard and
--- can't name, the selected one first, and charts it from close by. With no
--- signal left each hangs by a jump gate, the one selected in the overview
--- or else the nearest, and tells the ship who comes through.
---@return { count: integer, reach: number, watch: number }
local function cfg() return Config.game.drones.lantern end

--- Where one has been sent.
---@class (exact) LanternPost
---@field signal SignalTrack|nil
---@field gate JumpGatePlacement|nil

---@type table<Drone, LanternPost>
local posts = setmetatable({}, { __mode = "k" })
--- Every ship that was in the system at the last look: any other has just come.
---@type table<NpcRecord, boolean>|nil
local known
local lookAt = 0

---@param drone Drone
---@return LanternPost
local function postOf(drone)
    local post = posts[drone]
    if not post then
        post = {}
        posts[drone] = post
    end
    return post
end

--- A signal still worth flying to. Ships move on, so those are left alone.
---@param t SignalTrack|nil
---@return boolean
local function open(t) return t ~= nil and t.kind ~= "ship" and not t.identified and t.truth ~= nil and t.entity:isValid() end

--- Whether another drone has been sent there.
---@param drone Drone
---@param test fun(post: LanternPost): boolean
---@return boolean
local function taken(drone, test)
    for other, post in pairs(posts) do
        if other ~= drone and test(post) then return true end
    end
    return false
end

---@param game Meridian
---@param drone Drone
---@return SignalTrack|nil
local function nextSignal(game, drone)
    ---@param t SignalTrack
    ---@return boolean
    local function free(t) return open(t) and not taken(drone, function(post) return post.signal == t end) end
    local chosen = SignalTracker.selected and SignalTracker:get(SignalTracker.selected)
    if chosen and free(chosen) then return chosen end
    for _, t in ipairs(SignalTracker:heard(Common.now(game))) do
        if free(t) then return t end
    end
    return nil
end

---@param game Meridian
---@param drone Drone
---@return JumpGatePlacement|nil
local function nextGate(game, drone)
    local here = game:shipPosition()
    if not here then return nil end
    ---@type JumpGatePlacement|nil, number
    local best, nearest = nil, math.huge
    for _, gate in ipairs(game.npcs.places.gates) do
        if not taken(drone, function(post) return post.gate == gate end) then
            local d = gate.entity == SystemOverview.selected and -1 or Common.apart(here, gate.position)
            if d < nearest then best, nearest = gate, d end
        end
    end
    return best
end

--- Who has come through the gates being watched since the last look.
---@param game Meridian
---@param drones Drone[]
local function watch(game, drones)
    ---@type table<NpcRecord, boolean>
    local now = {}
    for _, record in ipairs(game.npcs.records) do now[record] = true end
    local before = known
    known = now
    if not before then return end
    for _, drone in ipairs(drones) do
        local gate = postOf(drone).gate
        local reach = gate and gate.radius * cfg().watch or 0
        if gate and Common.apart(drone.record.body:getPos(), gate.position) <= reach then
            ---@type NpcRecord|nil
            local first
            local count, hostile = 0, false
            for _, record in ipairs(game.npcs.records) do
                if not before[record] and record.faction ~= Factions.Player and record.body
                    and Common.apart(record.body:getPos(), gate.position) <= reach then
                    first = first or record
                    count = count + 1
                    hostile = hostile or Factions.isHostile(Factions.Player, record.faction)
                end
            end
            if first then
                game:logMessage(string.format("Grave Lantern: %s%s came through from %s%s.", first.label,
                    count > 1 and string.format(" and %d more", count - 1) or "", gate.destination.name,
                    hostile and ", hostile" or ""), hostile and { 1.0, 0.4, 0.3 } or { 0.80, 0.86, 0.95 })
            end
        end
    end
end

---@type DroneSpec
return {
    build = {
        label = "Grave Lantern", maxHealth = 180, maxShield = 0, shieldRegen = 0, scale = 0.007, gunship = false,
        sizeClass = "small", archetype = "graveLantern", maxSpeed = 1.5, accel = 0.8, turnRate = 2.6,
    },
    count = function() return cfg().count end,
    roams = true,
    job = function(drone, game)
        local post = postOf(drone)
        local at = post.signal and post.signal.truth
        if at then return Actions.MoveTo(at, cfg().reach * 0.5, "Following a signal") end
        local gate = post.gate
        if gate then
            local stand = gate.radius * 2
            if Common.apart(drone.record.body:getPos(), gate.position) <= stand * 1.5 then
                return Actions.Wait(2, "Watching the gate to " .. gate.destination.name)
            end
            return Actions.MoveTo(gate.position, stand, "Going to a gate")
        end
        return Actions.Orbit(assert(game.playerShip), 0.30 + 0.05 * drone.slot, 7 + drone.slot, 2, "Listening")
    end,
    step = function(game)
        if Common.now(game) < lookAt then return end
        lookAt = Common.now(game) + 1
        ---@type Drone[]
        local mine = {}
        for drone in pairs(posts) do
            if game.npcs:isAlive(drone.record) then mine[#mine + 1] = drone else posts[drone] = nil end
        end
        watch(game, mine)
    end,
    update = function(game, drone)
        local post = postOf(drone)
        local signal = post.signal
        local at = signal and signal.truth
        if signal and open(signal) and at and Common.apart(drone.record.body:getPos(), at) <= cfg().reach then
            SignalTracker:identify(game, signal)
            game:logMessage(string.format("Grave Lantern: that signal is %s.", signal.label), { 0.80, 0.86, 0.95 })
        end
        if Common.now(game) < drone.thinkAt and (not signal or open(signal)) then return nil end
        drone.thinkAt = Common.now(game) + 1
        local gate = post.gate
        -- (a chosen signal calls it away from the one it was on, and a chosen gate from any)
        local called = gate ~= nil and gate.entity == SystemOverview.selected
        if not called then
            local chosen = SignalTracker.selected and SignalTracker:get(SignalTracker.selected)
            if not signal or not open(signal) or (chosen and chosen ~= signal and open(chosen)) then
                post.signal = nextSignal(game, drone)
            end
        end
        if post.signal then
            post.gate = nil
        elseif not gate or (SystemOverview.selected and not called) then
            post.gate = nextGate(game, drone) or gate
        end
        if post.signal ~= signal or post.gate ~= gate then drone.record.pilot:clearActions(drone.record) end
        return nil
    end,
    launched = function(drone) posts[drone] = {} end,
    stop = function()
        for drone in pairs(posts) do posts[drone] = nil end
        known, lookAt = nil, 0
    end,
}
