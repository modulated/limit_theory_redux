-- Meridian domain controller: SensorsAndHud
-- Attached onto the Meridian state table by script/States/App/Meridian.lua.

return function(Meridian, D)
    local Sfx = D.Sfx
    local UIPageGameplay = D.UIPageGameplay
    local DrawEx = D.DrawEx
    local LoadingScreen = D.LoadingScreen
    local Phase = D.Phase
    local MapFrame = D.MapFrame
    local CoreComponents = D.CoreComponents
    local PhysicsComponents = D.PhysicsComponents
    local ConstructComponents = D.ConstructComponents
    local CameraManager = D.CameraManager
    local AutoPilotSystem = D.AutoPilotSystem
    local ShipFlightSystem = D.ShipFlightSystem
    local GravityWellSystem = D.GravityWellSystem
    local WorldLabelRenderSystem = D.WorldLabelRenderSystem
    local CursorManager = D.CursorManager
    local SystemOverview = D.SystemOverview
    local SystemMap = D.SystemMap
    local SystemMap3D = D.SystemMap3D
    local ActionBar = D.ActionBar
    local BountyBoard = D.BountyBoard
    local ContractBoard = D.ContractBoard
    local SalvageSites = D.SalvageSites
    local ResourceZones = D.ResourceZones
    local Items = D.Items
    local GalaxyMap = D.GalaxyMap
    local NpcSystem = D.NpcSystem
    local PlayerWallet = D.PlayerWallet
    local PlayerCargo = D.PlayerCargo
    local PlayerFactories = D.PlayerFactories
    local MarketIntel = D.MarketIntel
    local ProductionSystem = D.ProductionSystem
    local Factions = D.Factions
    local PlayerFleet = D.PlayerFleet
    local AbilitySystem = D.AbilitySystem
    local UniverseScaleConfig = D.UniverseScaleConfig

------------------------------------------------------------------------------
-- The system map, from elsewhere
------------------------------------------------------------------------------

--- Open the 2D system map, its list of things rebuilt. (The M key's first
--- step, and Show on map.)
function Meridian:openSystemMap()
    SystemMap3D:deactivate(self.map3DState)
    self.mapMode = 1
    self.mapState.enabled = true
    self.map3DState.enabled = false
    self.galaxyMapState.enabled = false
    self.mapState._entityListBuilt = false
    self.mapState._dotCache = nil
    SystemMap:collectEntities(self.mapState, self.universe, self.playerShip, self:mapNpcs())
    CursorManager:free()
end

--- Open the system map with something selected: the map follows the
--- selection, so it is centred and its details are up, and the autopilot
--- key there flies to it as usual.
---@param entity Entity
---@param name string|nil
function Meridian:showOnMap(entity, name)
    if not entity or not entity:isValid() or not self.mapState then return end
    self:openSystemMap()
    -- The map's own entry for it when it has one (planets, stations, gates,
    -- ships); an asteroid streamed in around the ship is not in the map's
    -- list, so it gets an entry of its own to follow
    for _, entry in ipairs(self.mapState.entities or {}) do
        if SystemOverview.same(entry.entity, entity) then
            self.mapState.selected = entry
            return
        end
    end
    local rbCmp = entity:get(PhysicsComponents.RigidBody)
    local body = rbCmp and rbCmp:getRigidBody()
    local transform = entity:get(PhysicsComponents.Transform)
    local pos = body and body:getPos() or (transform and transform:getPos())
    if not pos then return end
    self.mapState.selected = {
        entity = entity,
        label = name or "Selected",
        pos = pos,
        scale = body and body:getBoundingRadius() or 0,
        color = { 0.8, 0.7, 0.5 },
        size = 3,
    }
end

--- Fire the active module in a slot (the number keys). A slot with nothing
--- in it, or a passive module, says so rather than doing nothing silently.
---@param slot integer
function Meridian:fireModule(slot)
    if not self.playerShip or not self.playerShip:isValid() then return end
    local loadout = self.playerShip:get(ConstructComponents.Loadout)
    local fitting = loadout and loadout:getModule(slot)
    if not fitting then
        self:notify(string.format("Slot %d is empty.", slot), { 0.7, 0.7, 0.7 })
        return
    end
    if not fitting:isActive() then
        self:notify(string.format("%s works on its own.", fitting.displayName), { 0.7, 0.7, 0.7 })
        return
    end
    local fired, reason = AbilitySystem:trigger(self.playerShip, fitting.ability.key, self)
    if not fired and reason then
        self:notify(reason, { 1.0, 0.7, 0.3 })
    end
end

--- What the fit changes beyond the ship's own components: the hold's
--- capacity, which lives with the player, not the hull.
function Meridian:applyFitToShip()
    if not self.playerShip or not self.playerShip:isValid() then return end
    local loadout = self.playerShip:get(ConstructComponents.Loadout)
    if not loadout then return end
    local added = loadout:getStat("cargoMass", 0)
    PlayerCargo:setCapacity(Config.game.cargo.holdCapacity + added)
    -- How far out the order books can be read is a fitted thing too: a
    -- datalink in a module slot buys a wider view of the market
    MarketIntel:setRange(math.floor(loadout:getStat("marketReach",
        Config.game.market.remoteJumps)))
end

--- What the fit says about a stat, or the default when nothing is fitted.
---@param stat string
---@param fallback number
---@return number
function Meridian:fitStat(stat, fallback)
    local loadout = self.playerShip and self.playerShip:isValid()
        and self.playerShip:get(ConstructComponents.Loadout)
    local val = loadout and loadout:getStat(stat, fallback) or fallback
    if stat == "scanRange" and val then
        val = val * require("Modules.Progression.ProfessionTracks"):multiplier("explorer")
    elseif stat == "miningRate" and val then
        val = val * require("Modules.Progression.ProfessionTracks"):multiplier("prospector")
    end
    return val
end

--- Whether the player knows what a rock holds. A rock is just a rock until
--- a Survey Scanner reads it, or until the laser has cut a unit out of it
--- and the hold says what came up.
---@param info table|nil the rock, from `mineableRock`
---@return boolean
function Meridian:knowsRock(info)
    if not info or not info.rock then return false end
    return (self.surveyedRocks or {})[info.rock] == true
end

--- Note that a rock's contents are known (a survey, or a unit mined out).
---@param info table|nil
function Meridian:markSurveyed(info)
    if not info or not info.rock then return end
    self.surveyedRocks = self.surveyedRocks or {}
    self.surveyedRocks[info.rock] = true
end

--- The module the player has fitted for an ability, or nil.
---@param abilityKey string
---@return FittingDefinition|nil fitting, integer|nil slot the key it is on
function Meridian:fittedAbility(abilityKey)
    local loadout = self.playerShip and self.playerShip:isValid()
        and self.playerShip:get(ConstructComponents.Loadout)
    if not loadout then return nil end
    return loadout:findAbility(abilityKey)
end

--- The player's rented lines at this system's stations, after the stations'
--- own lines have claimed the crew (ProductionSystem:update).
---@param dt number
function Meridian:updatePlayerFactories(dt)
    local places = self.npcs and self.npcs.places
    for _, dock in ipairs(places and places.docks or {}) do
        if dock.key and dock.entity:isValid() then
            for _, event in ipairs(PlayerFactories:update(dock.entity, dock.key, dt)) do
                self:notify(event.text, { 1.0, 0.7, 0.3 })
            end
            PlayerFactories:mark(dock.key, self.simTime or 0)
        end
    end
end

--- Open the docked station's screen (the market). The cursor is freed: the
--- screen is clicked, not flown.
function Meridian:openStationScreen()
    if not self.docked then return end
    self:closeMap()
    CursorManager:free()
    UIPageGameplay:setView("Station")
end

--- Whether the station screen is the view that should be up.
---@return boolean
function Meridian:stationScreenOpen()
    return self.docked ~= nil and not self.pauseMenuOpen
end

--- Undock (Legacy Undock): the ship (a new one of the same kind, at rest)
--- comes out above the station, and the chase camera takes over again.
function Meridian:undockPlayer()
    local dock = self.docked
    if not dock then return end
    local p = dock.position
    local position = Position(p.x, p.y + dock.radius * 1.5 + 0.05, p.z + dock.radius * 0.5)
    self.flow:to(Phase.InSystem, "undocked")
    self.docked = nil
    self.dockTransition = { kind = "undock", label = dock.label or "Station", timer = 1.8, duration = 1.8 }
    if Sfx and Sfx.play then Sfx.play("ui_confirm", 0.65) end
    UIPageGameplay:setView("In_Game")
    self:respawnPlayerShip(position, Vec3f(0, 0, -1))
    self.player:setShip(self.playerShip)
    self.player:setOrbitTarget(nil)
    self.player:setMode(Enums.CameraMode.Chase)
    self.npcs:setPlayer(self.playerShip)
    self:updatePlayerVisibility()
    self.mapState._entityListBuilt = false
end

--- Switch the cloak on or off (Legacy Elements/Components/Cloak): while on,
--- weapons can't lock on to the ship, NPCs notice it only close by, and its
--- turrets hold fire.
---@param active boolean
function Meridian:setCloak(active)
    if active and (self.docked or self.cloak.charge < Config.game.cloak.minCharge) then return end
    self.cloak.active = active
    local targetable = self.playerShip and self.playerShip:get(ConstructComponents.Targetable)
    if targetable then targetable:setEnabled(not active) end
    if self.playerBattery then self.playerBattery:setAIActive(not active) end
    self:updatePlayerVisibility()
end

--- The cloak's charge drains while it is on and refills while it is off.
---@param dt number
function Meridian:updateCloak(dt)
    local cloak, cfg = self.cloak, Config.game.cloak
    if not cloak then return end
    if cloak.active then
        cloak.charge = cloak.charge - dt
        if cloak.charge <= 0 then
            cloak.charge = 0
            self:setCloak(false)
            self:notify("Cloak drained.", { 0.7, 0.7, 1.0 })
        end
    else
        cloak.charge = math.min(cfg.maxCharge, cloak.charge + cfg.rechargeRate * dt)
    end
end

--- The NPC ships for the system maps ({entity, label, color} each).
---@return table[]
function Meridian:mapNpcs()
    local entries = self.npcs and self.npcs:mapEntries() or {}
    local here = self:shipPosition()
    if not here then return entries end
    local cfg = Config.game.sensors
    local scan = self:fitStat("scanRange", 1)
    local reach = self:fitStat("signatureRange", 1)
    local accuracy = math.max(0.1, self:fitStat("signatureAccuracy", 1))
    local bucket = math.floor((self.simTime or 0) / cfg.refresh)
    local out = {}
    for _, npc in ipairs(entries) do
        local record = npc.record
        local rbCmp = npc.entity:get(PhysicsComponents.RigidBody)
        local body = rbCmp and rbCmp:getRigidBody()
        local p = body and body:getPos()
        local d = p and math.sqrt((p.x - here.x) ^ 2 + (p.y - here.y) ^ 2 + (p.z - here.z) ^ 2) or 0
        local loud = record and self.npcs:loudness(record) or 0.5
        local contract = BountyBoard:contractOn(record)
        local identifyAt = cfg.range * scan * (0.6 + 0.8 * loud)
        local detectAt = cfg.detectRange * scan * reach * (0.25 + loud)
        local reveal = Config.game.debug and Config.game.debug.revealShips
        if reveal or npc.faction == Factions.Player or d <= identifyAt then
            if contract then
                -- Identified: named for the contract, in gold
                npc = {
                    entity = npc.entity, faction = npc.faction, role = npc.role, record = record,
                    sizeClass = npc.sizeClass, color = { 1.0, 0.82, 0.3 },
                    label = string.format("BOUNTY: %s '%s'", npc.label or "Pirate", contract.callsign),
                    bounty = true,
                }
            end
            out[#out + 1] = npc
        elseif contract or d <= detectAt then
            -- A signature: a rough place (the same for `refresh` seconds, then
            -- drawn afresh), a strength by how loud it is, nothing else. A
            -- contracted ship is tracked wherever it is.
            local noise = math.min(d * cfg.noiseShare * (1.5 - loud), cfg.maxNoise) / accuracy
            -- Entity ids are 64-bit integers (FFI cdata): reduced and made a
            -- plain number before any maths
            local idNum = tonumber(npc.entity.id % 1000003) or 0
            local function jitter(channel)
                local v = math.sin(idNum * 12.9898 + bucket * 78.233 + channel * 37.719) * 43758.5453
                return (v - math.floor(v)) * 2 - 1
            end
            local strength = "Moderate"
            for _, step in ipairs(cfg.strength) do
                if loud < step[1] then strength = step[2] break end
            end
            out[#out + 1] = {
                entity = npc.entity, signature = true, sizeClass = npc.sizeClass, loudness = loud,
                label = contract and string.format("Bounty '%s' (%s signature)", contract.callsign, strength:lower())
                    or (strength .. " signature"),
                color = contract and { 1.0, 0.82, 0.3 } or { 0.85, 0.75, 0.45 },
                offset = { x = jitter(1) * noise, y = jitter(2) * noise * 0.3, z = jitter(3) * noise },
                bounty = contract ~= nil,
            }
        end
    end
    for _, s in ipairs(SalvageSites:mapEntries(self)) do
        out[#out + 1] = s
    end
    for _, z in ipairs(ResourceZones:mapEntries(self)) do
        out[#out + 1] = z
    end
    for _, a in ipairs(require("Modules.Exploration.Managers.UnstableAnomalies"):mapEntries(self)) do
        out[#out + 1] = a
    end
    return out
end
--- every bounty target), as a small diamond where the sensors put it when it
--- is on screen, and as an arrow at the screen's edge pointing the way to it
--- when it is not, with the distance. Bounty targets in gold.
---@param w number
---@param h number
---@param font string
function Meridian:drawSignatureMarkers(w, h, font)
    local contacts = self.sensorContacts
    local here = self:shipPosition()
    if not contacts or #contacts == 0 or not here then return end
    local camEntity = CameraManager:getActiveCameraEntity()
    local camTransform = camEntity and camEntity:get(PhysicsComponents.Transform)
    if not camTransform then return end
    local cam = camTransform:getPos()
    local rot = CameraManager:getViewRot()
    local fwd, rt, up = rot:getForward(), rot:getRight(), rot:getUp()
    local tanHalf = math.tan(math.rad(CameraManager:getFov()) / 2)
    local aspect = w / h

    -- Nearest first, bounty targets always
    local list = {}
    for _, c in ipairs(contacts) do
        local rbCmp = c.entity:isValid() and c.entity:get(PhysicsComponents.RigidBody)
        local body = rbCmp and rbCmp:getRigidBody()
        if body then
            local p = body:getPos()
            local x, y, z = p.x + c.offset.x, p.y + c.offset.y, p.z + c.offset.z
            local d = math.sqrt((x - here.x) ^ 2 + (y - here.y) ^ 2 + (z - here.z) ^ 2)
            list[#list + 1] = { c = c, x = x, y = y, z = z, d = d }
        end
    end
    table.sort(list, function(a, b)
        local ap, bp = a.c.bounty or a.c.hostile, b.c.bounty or b.c.hostile
        if ap ~= bp then return ap == true end
        return a.d < b.d
    end)

    local margin = 46
    local cx, cy = w / 2, h / 2
    for i, m in ipairs(list) do
        if i > Config.game.sensors.markers and not (m.c.bounty or m.c.hostile) then break end
        local color = (m.c.hostile and { r = 1.0, g = 0.25, b = 0.2, a = 1.0 })
            or (m.c.bounty and { r = 1.0, g = 0.82, b = 0.3, a = 0.95 })
            or (m.c.salvage and { r = 0.25, g = 0.92, b = 0.86, a = 0.92 })
            or (m.c.resourceZone and { r = (m.c.color and m.c.color[1]) or 0.72, g = (m.c.color and m.c.color[2]) or 0.50, b = (m.c.color and m.c.color[3]) or 1.0, a = 0.92 })
            or { r = 0.9, g = 0.78, b = 0.45, a = 0.8 }
        local rx, ry, rz = m.x - cam.x, m.y - cam.y, m.z - cam.z
        local depth = rx * fwd.x + ry * fwd.y + rz * fwd.z
        local sx = (rx * rt.x + ry * rt.y + rz * rt.z)
        local sy = (rx * up.x + ry * up.y + rz * up.z)
        local px, py
        local onScreen = false
        if depth > 0 then
            px = cx + sx / (depth * tanHalf * aspect) * cx
            py = cy - sy / (depth * tanHalf) * cy
            onScreen = px > margin and px < w - margin and py > margin and py < h - margin
        end
        local dist = UniverseScaleConfig:formatDistance(m.d)
        if onScreen then
            -- Only draw on-screen marker/text for unidentified sensor signatures;
            -- identified ships already have a single clean WorldLabelRenderSystem label.
            if m.c.signature then
                DrawEx.Ring(px, py, 9, color, m.c.bounty)
                DrawEx.Point(px, py, 3, color)
                DrawEx.TextAlpha(font, m.c.label .. "  " .. dist, 11, px - 140, py + 10, 280, 14,
                    color.r, color.g, color.b, color.a, 0.5, 0.5)
            end
        else
            -- Off screen (or behind): an arrow at the edge, pointing the way
            local dx, dy = sx, -sy
            if depth <= 0 then dx, dy = -dx, -dy end
            local len = math.sqrt(dx * dx + dy * dy)
            if len < 1e-6 then dx, dy, len = 0, 1, 1 end
            dx, dy = dx / len, dy / len
            -- The edge of the screen, less the margin, along that direction
            local tx = dx ~= 0 and (cx - margin) / math.abs(dx) or math.huge
            local ty = dy ~= 0 and (cy - margin) / math.abs(dy) or math.huge
            local t = math.min(tx, ty)
            local ex, ey = cx + dx * t, cy + dy * t
            local nx, ny = -dy, dx
            DrawEx.Tri(ex + dx * 12, ey + dy * 12, ex + nx * 7, ey + ny * 7, ex - nx * 7, ey - ny * 7, color)
            DrawEx.TextAlpha(font, dist, 10, ex - dx * 26 - 60, ey - dy * 22 - 7, 120, 14,
                color.r, color.g, color.b, color.a, 0.5, 0.5)
        end
    end
end

--- The radial guides: round the reticle, a chevron for each thing being
--- hunted -- the locked targets (the selected one larger and brighter), the
--- bounty contracts (in their difficulty's colour), a revenge hunter --
--- pointing the way to turn to it, with its name and distance beside. A
--- faint ring carries them while there is any. A guide fades as its target
--- comes near the crosshair (you are on it).
---@param w number
---@param h number
---@param font string
function Meridian:drawRadialGuides(w, h, font)
    local here = self:shipPosition()
    if not here then return end
    -- What to point at: { entity, label, color, size }
    local items, seen = {}, {}
    local function add(entity, label, color, size)
        if not entity or not entity:isValid() then return end
        local key = tostring(entity.id)
        if seen[key] then return end
        seen[key] = true
        items[#items + 1] = { entity = entity, label = label, color = color, size = size }
    end
    if self.target and self.target:isValid() then
        add(self.target, self.targetName or "Target", { r = 0.45, g = 0.95, b = 1.0, a = 1.0 }, 1.35)
    end
    for _, c in ipairs(BountyBoard.contracts) do
        local r = c.record
        if r and not r.dead and not r.removed then
            local tc = BountyBoard.tierColor(c.tier)
            add(r.entity, string.format("%s '%s'", c.tierName or "Bounty", c.callsign),
                { r = tc[1], g = tc[2], b = tc[3], a = 1.0 }, 1.15)
        end
    end
    -- Station contracts: the trader under escort, the station to deliver to
    local docksByKey
    for _, k in ipairs(ContractBoard.contracts) do
        local kc = ContractBoard.kindColor(k.kind)
        local color = { r = kc[1], g = kc[2], b = kc[3], a = 1.0 }
        local r = k.record
        if r and not r.dead and not r.removed and not (r.pilot and r.pilot.docked) then
            add(r.entity, k.markName and ("Mark: " .. k.markName) or string.format("Convoy '%s'", k.convoy or "?"), color, 1.1)
        elseif k.kind ~= "escort" then
            local key, _, system = ContractBoard.handInAt(k)
            if system == self.currentSystemId then
                if not docksByKey then
                    docksByKey = {}
                    for _, d in ipairs(self.npcs and self.npcs.places and self.npcs.places.docks or {}) do
                        if d.key then docksByKey[d.key] = d end
                    end
                end
                local d = docksByKey[key]
                if d then
                    add(d.entity, string.format("%s: %s", ContractBoard.KIND_NAMES[k.kind], d.label or "?"), color, 0.95)
                end
            end
        end
    end
    for _, entry in ipairs(self.targets or {}) do
        add(entry.entity, entry.name or "Target", { r = 1.0, g = 0.35, b = 0.3, a = 0.9 }, 1.0)
    end
    if #items == 0 then return end

    local camEntity = CameraManager:getActiveCameraEntity()
    local camTransform = camEntity and camEntity:get(PhysicsComponents.Transform)
    if not camTransform then return end
    local cam = camTransform:getPos()
    local rot = CameraManager:getViewRot()
    local fwd, rt, up = rot:getForward(), rot:getRight(), rot:getUp()
    local tanHalf = math.tan(math.rad(CameraManager:getFov()) / 2)
    local aspect = w / h
    local cx, cy = w / 2, h / 2
    local R = h * 0.15

    DrawEx.Ring(cx, cy, R, { r = 0.7, g = 0.85, b = 1.0, a = 0.10 }, false)
    for _, it in ipairs(items) do
        local rbCmp = it.entity:get(PhysicsComponents.RigidBody)
        local body = rbCmp and rbCmp:getRigidBody()
        if body then
            local p = body:getPos()
            local rx, ry, rz = p.x - cam.x, p.y - cam.y, p.z - cam.z
            local depth = rx * fwd.x + ry * fwd.y + rz * fwd.z
            local sx = rx * rt.x + ry * rt.y + rz * rt.z
            local sy = rx * up.x + ry * up.y + rz * up.z
            local dx, dy, onAxis
            if depth > 0 then
                -- Where it is on screen, from the centre
                dx = sx / (depth * tanHalf * aspect) * cx
                dy = -sy / (depth * tanHalf) * cy
                onAxis = math.sqrt(dx * dx + dy * dy)
            else
                -- Behind: the way round
                dx, dy = sx, -sy
                onAxis = math.huge
            end
            local len = math.sqrt(dx * dx + dy * dy)
            if len < 1e-6 then dx, dy, len = 0, -1, 1 end
            dx, dy = dx / len, dy / len
            -- On it (near the crosshair): the guide fades away
            local fade = math.min(1, math.max(0, (onAxis - R * 0.5) / (R * 0.6)))
            if fade > 0.02 then
                local c = it.color
                local col = { r = c.r, g = c.g, b = c.b, a = c.a * fade }
                local s = 9 * it.size
                local ex, ey = cx + dx * R, cy + dy * R
                local nx, ny = -dy, dx
                -- A chevron pointing out, a short tick inside it
                DrawEx.Tri(ex + dx * s * 1.6, ey + dy * s * 1.6, ex + nx * s, ey + ny * s, ex - nx * s, ey - ny * s, col)
                DrawEx.Line(cx + dx * (R - 10), cy + dy * (R - 10), ex, ey, { r = c.r, g = c.g, b = c.b, a = 0.5 * fade }, false)
                local d = math.sqrt((p.x - here.x) ^ 2 + (p.y - here.y) ^ 2 + (p.z - here.z) ^ 2)
                local text = string.format("%s  %s", it.label, UniverseScaleConfig:formatDistance(d))
                -- Beside the chevron, on its outer side
                local tx, ty = ex + dx * (s * 1.6 + 16), ey + dy * (s * 1.6 + 12)
                DrawEx.TextAlpha(font, text, 11, tx - 130, ty - 7, 260, 14, c.r, c.g, c.b, 0.9 * fade, 0.5, 0.5)
            end
        end
    end
end

--- Testing (debug.traceNpcLoss): anything other than NpcSystem that
--- destroys an NPC ship's entity is logged with its call stack.

function Meridian:drawMapFrame()
    if self.mapMode == 0 or self.pauseMenuOpen then return end
    MapFrame.draw(self.mapMode, self.galaxy and 3 or 2, 0, 0, Window:width(), Window:height())
end

--- Close whichever map is open; the ship's controls come back next frame.
--- Open a map by number (1 the 2D system map, 2 the 3D one, 3 the galaxy;
--- 0 closes): M cycles through them, the map's tabs pick one.
---@param mode integer
function Meridian:setMapMode(mode)
    self.mapMode = mode
    self.mapState.enabled = (self.mapMode == 1)
    self.map3DState.enabled = (self.mapMode == 2)
    self.galaxyMapState.enabled = (self.mapMode == 3)

    if self.mapMode == 1 then
        self:openSystemMap()
    elseif self.mapMode == 2 then
        SystemMap3D:collectEntities(self.map3DState, self.universe, self.playerShip, self:mapNpcs())
        SystemMap3D:activate(self.map3DState)
    else
        SystemMap3D:deactivate(self.map3DState)
        if self.mapMode == 3 then
            GalaxyMap:open(self.galaxyMapState, self.galaxy, self.currentSystemId, self.course)
            CursorManager:free()
        else
            self.mapClosedFrame = true
        end
    end
end

function Meridian:closeMap()
    if self.mapMode == 0 then return end
    SystemMap3D:deactivate(self.map3DState)
    self.mapState.enabled = false
    self.map3DState.enabled = false
    self.galaxyMapState.enabled = false
    self.mapMode = 0
    self.mapClosedFrame = true
end

--- The navigation overlay: the jump's fade, the banner of the system just
--- entered (its name and how dangerous it is), and the lines under the HUD
--- (the system and its hostility, a gate in range, the course).
function Meridian:drawNavigation()
    local w, h = Window:width(), Window:height()
    local levels = Config.game.hostility.levels
    local font = 'Unageo-Medium'

    -- The loading screen covers the jump itself
    if self.jump and LoadingScreen.active() then return end
    if self.jump or (self.jumpFade and self.jumpFade > 0) then
        local alpha = self.jump and 1.0 or math.min(1.0, self.jumpFade / Config.game.jumpGates.fadeTime)
        DrawEx.SimpleRect(0, 0, w, h, Color(0, 0, 0, alpha))
        if self.jump then
            local destination = self.galaxy.systems[self.jump.to]
            local level = levels[destination.hostility] or levels[1]
            DrawEx.TextAlpha(font, "Jumping to " .. self.jump.name, 24,
                0, h * 0.42, w, 40, 0.6, 0.9, 1.0, alpha, 0.5, 0.5)
            DrawEx.TextAlpha(font, level.name:upper() .. " SPACE", 18,
                0, h * 0.42 + 44, w, 30, level.color[1], level.color[2], level.color[3], alpha, 0.5, 0.5)
            return
        end
    end

    if not self.galaxy then return end
    local level = self:currentHostility() or levels[1]
    local c = level.color
    local name = self.galaxy.systems[self.currentSystemId].name

    -- The banner after arriving: fades out over its last second
    if self.systemBanner and self.systemBanner > 0 and self.mapMode == 0 and not self.pauseMenuOpen then
        local alpha = math.min(1.0, self.systemBanner)
        local y = h * 0.16
        DrawEx.SimpleRect(0, y - 12, w, 104, Color(0, 0, 0, 0.45 * alpha))
        DrawEx.SimpleRect(0, y - 12, w, 2, Color(c[1], c[2], c[3], 0.8 * alpha))
        DrawEx.SimpleRect(0, y + 90, w, 2, Color(c[1], c[2], c[3], 0.8 * alpha))
        DrawEx.TextAlpha(font, name, 30, 0, y, w, 40, 1.0, 1.0, 1.0, alpha, 0.5, 0.5)
        DrawEx.TextAlpha(font, level.name:upper() .. " SPACE", 20, 0, y + 40, w, 26,
            c[1], c[2], c[3], alpha, 0.5, 0.5)
        DrawEx.TextAlpha(font, level.description or "", 13, 0, y + 66, w, 20,
            0.85, 0.85, 0.85, alpha, 0.5, 0.5)
    end

    -- Dock / Undock visual transition polish (smooth bay fade + clearance banner)
    if self.dockTransition and self.dockTransition.timer > 0 then
        local dtNow = self.lastDt or (1 / 60)
        self.dockTransition.timer = math.max(0, self.dockTransition.timer - dtNow)
        local t = self.dockTransition.timer / math.max(0.01, self.dockTransition.duration)
        local alpha = math.min(1.0, t * 2.2)
        local fade = math.max(0, (t - 0.55) / 0.45)
        if fade > 0 then
            DrawEx.SimpleRect(0, 0, w, h, Color(0.01, 0.03, 0.06, 0.55 * fade))
        end
        local by = h * 0.24
        local accent = self.dockTransition.kind == "dock" and { 0.30, 0.85, 1.0 } or { 0.40, 0.96, 0.72 }
        DrawEx.SimpleRect(0, by - 10, w, 70, Color(0.01, 0.03, 0.06, 0.55 * alpha))
        DrawEx.SimpleRect(0, by - 10, w, 2, Color(accent[1], accent[2], accent[3], 0.85 * alpha))
        DrawEx.SimpleRect(0, by + 58, w, 2, Color(accent[1], accent[2], accent[3], 0.85 * alpha))
        local heading = self.dockTransition.kind == "dock" and "DOCKING CLAMPS ENGAGED" or "UNDOCKING  ·  LAUNCH CLEARANCE"
        DrawEx.TextAlpha(font, heading, 16, 0, by, w, 24, accent[1], accent[2], accent[3], alpha, 0.5, 0.5)
        DrawEx.TextAlpha(font, self.dockTransition.label or "", 24, 0, by + 24, w, 30, 1.0, 1.0, 1.0, alpha, 0.5, 0.5)
        if self.dockTransition.timer <= 0 then self.dockTransition = nil end
    end

    -- Warp entry crisp flash when TravelDrive transitions charging -> active
    if self.playerShip and self.playerShip:isValid() then
        local drive = self.playerShip:get(ConstructComponents.TravelDrive)
        local dState = drive and drive:getState() or "idle"
        if dState == "active" and self._prevDriveState == "charging" then
            self.warpFlash = 0.55
            if Sfx and Sfx.play then Sfx.play("ui_confirm", 0.55) end
        end
        self._prevDriveState = dState
        if self.warpFlash and self.warpFlash > 0 then
            self.warpFlash = math.max(0, self.warpFlash - (self.lastDt or (1 / 60)))
            local a = (self.warpFlash / 0.55) ^ 2
            DrawEx.SimpleRect(0, 0, w, h, Color(0.35, 0.85, 1.0, 0.22 * a))
        end
    end

    if self.mapMode ~= 0 or self.hudHidden or self.pauseMenuOpen then return end
    -- (The system and its hostility are top left: StatusPanel)
    local lines = {}
    -- The locked target, under the system line: who, how far, how hurt
    -- The target and the notifications go nearer the middle of the screen
    -- (below the reticle), the standing lines above the action bar
    local centre = {}
    if self.docked then
        local missing, cost = self:hullRepairQuote()
        local repair = missing > 0 and string.format("hull repair %s on the station screen", PlayerWallet.format(cost))
            or "Hull intact"
        table.insert(lines, { text = "Docked  Â·  " .. repair .. "  Â·  F: undock", color = { 0.6, 0.9, 1.0 } })
    elseif self:isTravelGame() then
        local dock = self:dockInRange()
        if dock then
            table.insert(lines, { text = "F: dock", color = { 0.6, 0.9, 1.0 } })
        end
        if self.driveJump and self.galaxy then
            table.insert(lines, { text = string.format("JUMP DRIVE  Â·  %s in %ds  Â·  J on the galaxy map cancels",
                self.galaxy.systems[self.driveJump.to].name, math.ceil(self.driveJump.time)), color = { 0.6, 0.9, 1.0 } })
        end
        -- Mining: the laser's cycle, or what is in reach of it
        local job = self.miningJob
        local laser, laserMount = self:miningMount()
        local barSlot = laserMount and PlayerFleet:active()
            and ActionBar.slotOf(PlayerFleet:active(), ActionBar.mountRef(laserMount))
        if job then
            local def = self:miningMount(job.mountId)
            local info = job.rock
            local pct = def and math.floor(100 * job.progress / self:miningCycle(def)) or 0
            table.insert(lines, {
                text = string.format("Mining %s  %d%%  Â·  %d left in the rock  Â·  hold %s%s",
                    self:knowsRock(info) and info.rock.item or "an unsurveyed rock", pct,
                    math.floor(info.rock.yield), PlayerCargo:describeLoad(),
                    barSlot and string.format("  Â·  %d: stop", barSlot) or ""),
                color = { 0.5, 1.0, 0.7 },
            })
        else
            local rock = self.miningTarget
            if not rock and not laser and self.miningNoLaserHint then
                table.insert(lines, { text = "A rock, and nothing fitted to cut it: a Mining Laser goes on a weapon mount",
                    color = { 1.0, 0.7, 0.3 } })
            end
            if rock and laser then
                local what = self:knowsRock(rock)
                    and string.format("%s (%d left)", rock.rock.item, math.floor(rock.rock.yield))
                    or "an unsurveyed rock"
                local scanner, scannerSlot = self:fittedAbility("surveyScan")
                local scan = (not self:knowsRock(rock) and scanner)
                    and string.format("  Â·  survey it from the action bar") or ""
                table.insert(lines, {
                    text = string.format("In reach: %s  Â·  %s%s", what,
                        barSlot and string.format("%d: mine", barSlot) or "put the mining laser on the action bar",
                        scan),
                    color = { 0.6, 0.9, 1.0 },
                })
            end
        end
    end
    if self.cloak and self:isTravelGame() then
        local cfg = Config.game.cloak
        if self.cloak.active then
            table.insert(lines, { text = string.format("CLOAKED  %.0fs  Â·  X: decloak", self.cloak.charge),
                color = { 0.7, 0.7, 1.0 } })
        elseif self.cloak.charge < cfg.maxCharge then
            table.insert(lines, { text = string.format("Cloak charging %d%%", math.floor(100 * self.cloak.charge / cfg.maxCharge)),
                color = { 0.55, 0.55, 0.8 } })
        end
    end
    -- Bounty targets in other systems: where, how far, how long is left
    for _, k in ipairs(BountyBoard.contracts) do
        if not k.revenge and k.systemId and k.systemId ~= self.currentSystemId and k.expiresAt then
            local jumps = BountyBoard.jumpsBetween(self.galaxy, self.currentSystemId, k.systemId)
            local left = math.max(0, k.expiresAt - (self.simTime or 0))
            local tc = BountyBoard.tierColor(k.tier)
            table.insert(lines, {
                text = string.format("%s '%s'  Â·  in %s, %s  Â·  %d:%02d left", k.tierName or "Bounty", k.callsign,
                    k.systemName or "?", jumps and string.format("%d jump%s", jumps, jumps == 1 and "" or "s") or "?",
                    math.floor(left / 60), math.floor(left % 60)),
                color = { tc[1], tc[2], tc[3] },
            })
        end
    end
    -- Station contracts to finish in other systems, and their time
    for _, k in ipairs(ContractBoard.contracts) do
        local _, handLabel, system = ContractBoard.handInAt(k)
        if system and system ~= self.currentSystemId and k.expiresAt then
            local jumps = BountyBoard.jumpsBetween(self.galaxy, self.currentSystemId, system)
            local left = math.max(0, k.expiresAt - (self.simTime or 0))
            local kc = ContractBoard.kindColor(k.kind)
            local s = self.galaxy and self.galaxy.systems[system]
            table.insert(lines, {
                text = string.format("%s  Â·  %s in %s, %s  Â·  %d:%02d left", ContractBoard.KIND_NAMES[k.kind],
                    handLabel or "?", s and s.name or "?",
                    jumps and string.format("%d jump%s", jumps, jumps == 1 and "" or "s") or "?",
                    math.floor(left / 60), math.floor(left % 60)),
                color = { kc[1], kc[2], kc[3] },
            })
        end
    end
    if self.gateSpool then
        local sp = self.gateSpool
        table.insert(lines, {
            text = string.format("ENTERING GATE  Â·  %s in %.1fs", sp.gate.destination.name, math.max(0, sp.left)),
            color = { 0.75, 0.92, 1.0 },
        })
    end
    local gate = not self.gateSpool and self:gateInRange()
    if gate and not self.docked then
        local gl = levels[gate.destination.hostility] or levels[1]
        table.insert(lines, {
            text = string.format("J: jump to %s (%s)", gate.destination.name, gl.name),
            color = { 0.6, 0.9, 1.0 },
        })
    elseif not self.docked and not self.gateSpool then
        local anom = require("Modules.Exploration.Managers.UnstableAnomalies"):inRange(self:shipPosition())
        if anom then
            table.insert(lines, {
                text = string.format("J: enter Unstable Anomaly -> %s (%s space)", anom.destName, anom.destHostilityName),
                color = { 0.68, 0.50, 1.00 },
            })
        end
    end
    if self.course and #self.course > 0 then
        local names = {}
        for _, id in ipairs(self.course) do table.insert(names, self.galaxy.systems[id].name) end
        table.insert(lines, { text = "Course: " .. table.concat(names, " > "), color = { 0.6, 0.9, 1.0 } })
    end
    for _, message in ipairs(self.messages or {}) do
        table.insert(centre, { text = message.text, color = message.color, alpha = math.min(1, message.time) })
    end
    -- Fixed non-overlapping vertical zones in the centre column:
    --   1. Center navigation circle radial HUD (Shield left, Hull right, Speed bottom)
    --   2. Notifications / target box: strictly below the radial speed readout
    --   3. Bottom status lines: anchored just above the weapon/action bars
    local hudScale = math.max(0.7, math.min(1.3, h / 1080)) * GameState.ui.hudScale
    local weaponBar = self.playerBattery and self.playerBattery.mountIds and #self.playerBattery.mountIds > 0
    local lineStep = math.floor(20 * hudScale)
    local notifStep = math.floor(21 * hudScale)
    local barTop = h - (26 + 64 + 14 + (weaponBar and 72 or 0)) * hudScale

    -- Draw the radial flight HUD around the centre navigation circle
    local radialBottom = h * 0.5 + 70 * hudScale
    if self.playerShip and self.playerShip:isValid() and not self.docked and not self.playerDead then
        radialBottom = self:drawRadialFlightHud(w, h, font, hudScale)
    end

    local notifMinTop = radialBottom + 10 * hudScale
    local bottom = barTop

    -- Cap bottom status lines so they never push up into the notification zone
    local maxStatusLines = math.min(#lines, math.max(0, math.floor((bottom - notifMinTop - 44 * hudScale) / math.max(1, lineStep))))
    local statusStart = #lines - maxStatusLines + 1
    local top = bottom - maxStatusLines * lineStep
    for i = 1, maxStatusLines do
        local line = lines[statusStart + i - 1]
        DrawEx.TextAlpha(font, line.text, 14, 0, top + (i - 1) * lineStep, w, lineStep - 2,
            line.color[1], line.color[2], line.color[3], 0.9 * (line.alpha or 1), 0.5, 0.5)
    end

    -- Notifications & target info: strictly inside [notifMinTop, top - 10*s]
    local notifMaxBottom = top - 10 * hudScale
    local availNotifH = notifMaxBottom - notifMinTop
    if #centre > 0 and availNotifH >= notifStep then
        local maxNotifs = math.max(1, math.min(#centre, math.floor(availNotifH / math.max(1, notifStep))))
        local notifStart = #centre - maxNotifs + 1
        local boxH = maxNotifs * notifStep + math.floor(10 * hudScale)
        local boxW = math.min(w * 0.46, 560 * hudScale)
        local boxX = (w - boxW) * 0.5
        local boxY = notifMinTop
        DrawEx.SimpleRect(boxX, boxY, boxW, boxH, Color(0.02, 0.04, 0.07, 0.56))
        DrawEx.SimpleBorder(1, boxX, boxY, boxW, boxH, Color(0.20, 0.30, 0.42, 0.35))
        for i = 1, maxNotifs do
            local line = centre[notifStart + i - 1]
            DrawEx.TextAlpha(font, line.text, 15, boxX, boxY + 5 * hudScale + (i - 1) * notifStep,
                boxW, notifStep - 2, line.color[1], line.color[2], line.color[3],
                0.95 * (line.alpha or 1), 0.5, 0.5)
        end
    end

    -- Signatures: the nearest few marked on screen, or at its edge
    if self:isTravelGame() and not self.docked then self:drawSignatureMarkers(w, h, font) end
    -- What is being hunted: guides round the reticle pointing the way
    if self:isTravelGame() and not self.docked and not self.playerDead then self:drawRadialGuides(w, h, font) end

    -- The virtual stick (shipFlight.chaseSteering = "virtual"): where the
    -- mouse has the stick, about the centre, and the dead zone round it
    if self.player and self.player:isPiloting() and not self.player.mouseSteeringOff
        and (Config.game.shipFlight.chaseSteering or "virtual") == "virtual"
        and not require("Modules.Cameras.FreeLook").held
        and not AutoPilotSystem:isActive(self.playerShip) then
        local sx, sy, dead = ShipFlightSystem:stick(self.playerShip)
        local radius = h * (Config.game.shipFlight.stickRadius or 0.22)
        local cx, cy = w / 2, h / 2
        DrawEx.Ring(cx, cy, math.max(4, dead * radius), { r = 0.6, g = 0.85, b = 1.0, a = 0.35 }, false)
        DrawEx.Ring(cx, cy, radius, { r = 0.6, g = 0.85, b = 1.0, a = 0.10 }, false)
        local live = math.sqrt(sx * sx + sy * sy) >= dead
        local px, py = cx + sx * radius, cy - sy * radius
        if live then
            DrawEx.Line(cx, cy, px, py, { r = 0.6, g = 0.85, b = 1.0, a = 0.30 }, false)
        end
        DrawEx.Point(px, py, 5, live and { r = 0.5, g = 1.0, b = 0.75, a = 0.9 }
            or { r = 0.6, g = 0.85, b = 1.0, a = 0.6 })
    end

    -- Credits, the hold and the standings are in their windows (I, U, Y);
    -- the modules are on the action bar
end

--- Draw a smooth segmented radial arc from `a0` to `a1` (radians, screen Y down).
local function drawArc(cx, cy, r, a0, a1, width, color, segs)
    segs = segs or 20
    local prevX = cx + math.cos(a0) * r
    local prevY = cy + math.sin(a0) * r
    for i = 1, segs do
        local a = a0 + (a1 - a0) * (i / segs)
        local nx = cx + math.cos(a) * r
        local ny = cy + math.sin(a) * r
        DrawEx.SimpleLine(prevX, prevY, nx, ny, color, width)
        prevX, prevY = nx, ny
    end
end

--- Radial flight HUD wrapped around the centre navigation circle:
---   * Left arc:   SHIELD (fills bottom -> top, cyan)
---   * Right arc:  HULL   (fills bottom -> top, green -> amber -> red)
---   * Bottom arc: SPEED  (fills left -> right, blue -> cyan boost -> white warp)
--- Returns the bottom Y coordinate below the speed readout so notifications
--- below never overlap.
function Meridian:drawRadialFlightHud(w, h, font, s)
    local ship = self.playerShip
    local R = h * (Config.game.shipFlight.stickRadius or 0.22)
    local cx = w * 0.5
    local cy = h * 0.5
    local stroke = math.max(3, 5 * s)
    local trough = Color(0.08, 0.13, 0.20, 0.45)
    local rad = math.rad

    -- Shield (left arc: 150 deg -> 210 deg, fills upward)
    local defense = ship:get(ConstructComponents.Defense)
    local maxSh = defense and defense:getMaxShield() or 0
    local curSh = defense and defense:getCurrentShield() or 0
    local shFrac = maxSh > 0 and math.max(0, math.min(1, curSh / maxSh)) or 0
    drawArc(cx, cy, R, rad(150), rad(210), stroke + 2, trough, 24)
    if shFrac > 0.005 then
        drawArc(cx, cy, R, rad(150), rad(150 + 60 * shFrac), stroke, Color(0.31, 0.82, 0.91, 0.90), 24)
    end
    local shPct = maxSh > 0 and string.format("%d%%", math.floor(shFrac * 100 + 0.5)) or "â€”"
    DrawEx.TextAlpha(font, "SHD " .. shPct, math.floor(12 * s), cx - R - 88 * s, cy - 8 * s, 74 * s, 16 * s,
        0.38, 0.86, 0.95, 0.88, 1.0, 0.5)

    -- Hull (right arc: 30 deg -> -30 deg, fills upward)
    local health = ship:get(CoreComponents.Health)
    local maxHu = health and health:getMaxHealth() or 1
    local curHu = health and math.max(0, health:getCurrentHealth()) or 0
    local huFrac = maxHu > 0 and math.max(0, math.min(1, curHu / maxHu)) or 0
    local huCol = huFrac < 0.25 and Color(1.00, 0.36, 0.30, 0.92)
        or (huFrac < 0.50 and Color(0.95, 0.66, 0.23, 0.92) or Color(0.36, 0.84, 0.54, 0.90))
    drawArc(cx, cy, R, rad(30), rad(-30), stroke + 2, trough, 24)
    if huFrac > 0.005 then
        drawArc(cx, cy, R, rad(30), rad(30 - 60 * huFrac), stroke, huCol, 24)
    end
    local huPct = string.format("%d%%", math.floor(huFrac * 100 + 0.5))
    DrawEx.TextAlpha(font, "HULL " .. huPct, math.floor(12 * s), cx + R + 14 * s, cy - 8 * s, 78 * s, 16 * s,
        huCol.r, huCol.g, huCol.b, 0.88, 0.0, 0.5)

    -- Speed (bottom arc: 118 deg -> 62 deg, fills left -> right)
    local speed = ShipFlightSystem:getSpeed(ship) or 0
    local drive = ship:get(ConstructComponents.TravelDrive)
    local dState = drive and drive:getState() or "idle"
    local travel = dState == "active" or dState == "decelerating"
    local maxV = Config.game.shipFlight.maxSpeedGame or 1
    local boostV = maxV * 3
    local topV = math.max(maxV * GravityWellSystem:getMaxDriveSpeed(), boostV * 1.001)
    local spFrac
    if speed <= maxV then
        spFrac = 0.6 * (speed / math.max(1e-6, maxV))
    elseif speed <= boostV then
        spFrac = 0.6 + 0.2 * ((speed - maxV) / math.max(1e-6, boostV - maxV))
    else
        spFrac = 0.8 + 0.2 * math.max(0, math.min(1, math.log(speed / boostV) / math.log(topV / boostV)))
    end
    spFrac = math.max(0, math.min(1, spFrac))
    local boosting = not travel and speed > maxV * 1.05
    local spCol = travel and Color(0.94, 0.97, 1.00, 0.95)
        or (boosting and Color(0.35, 0.92, 1.00, 0.95) or Color(0.45, 0.72, 1.00, 0.90))
    drawArc(cx, cy, R, rad(118), rad(62), stroke + 2, trough, 22)
    if spFrac > 0.005 then
        drawArc(cx, cy, R, rad(118), rad(118 - 56 * spFrac), stroke, spCol, 22)
    end

    -- Speed readout neatly below the bottom arc
    local speedY = cy + R + 8 * s
    local speedTxt = UniverseScaleConfig:formatSpeed(speed)
    if travel or boosting then
        speedTxt = speedTxt .. (travel and "  WARP" or "  BOOST")
    end
    DrawEx.TextAlpha(font, speedTxt, math.floor(13 * s), cx - 80 * s, speedY, 160 * s, 16 * s,
        spCol.r, spCol.g, spCol.b, 0.92, 0.5, 0.5)

    return speedY + 20 * s
end

---@param data EventData
end
