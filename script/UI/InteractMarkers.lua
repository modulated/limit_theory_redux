--- Square markers in the view on what the player can do something with:
--- salvage wrecks and sites, cargo caches, loot canisters, gas clouds and
--- radiation zones, wormholes, and the nearest few rocks while in a field.
---
--- Each gets corner brackets round it, its name over them and, under them,
--- what to do with it now ("3: salvage", "Fly within 8 km to open"...).
--- With the cursor showing (Space held), right-click a marker for the same
--- menu the overview's rows have (OverviewPanel.openMenu).
---
--- What is near comes from the overview's list (SystemOverview.entries,
--- refreshed a few times a second), so the markers and the list agree.
--- Names and hints never overlap: a marker whose text would land on text
--- already placed (nearer things place theirs first) shows its brackets
--- alone.
---
--- Drawn by Meridian's HUD (SensorsAndHud) with DrawEx, in window pixels.
local DrawEx = require("UI.DrawEx")
local PoiIcons = require("UI.PoiIcons")
local UIMouse = require("Input.UIMouse")
local CursorManager = require("Input.CursorManager")
local CameraManager = require("Modules.Cameras.Managers.CameraManager")
local PhysicsComponents = require("Modules.Physics.Components")
local SensorComponents = require("Modules.Sensors.Components")
local SystemOverview = require("Modules.Navigation.Systems.SystemOverview")
local ActionBar = require("Modules.Constructs.Managers.ActionBar")
local PlayerFleet = require("Modules.Constructs.Managers.PlayerFleet")
local ExplorationData = require("Shared.Data.ExplorationData")
local UniverseScaleConfig = require("Config.Gen.UniverseScaleConfig")

---@class InteractMarkers
local InteractMarkers = {}

-- How far away each kind gets a marker (game units: 1 = 10 km)
local NEAR = 12     -- wrecks, caches, canisters
local FAR = 40      -- sites, clouds and zones, wormholes
local MAX_THINGS = 12
local MAX_ROCKS = 6
local ROCK_REACH = 2 -- rocks within this many times the laser's reach

-- 1080p pixels (scaled with the window)
local MIN_HALF, MAX_HALF, ARM = 14, 90, 7
local NAME_SIZE, HINT_SIZE = 14, 13

local TEAL = { 0.30, 0.94, 0.86 }
local ROCK = { 0.85, 0.72, 0.55 }
local VIOLET = { 0.68, 0.50, 1.00 }
local GREY = { 0.55, 0.60, 0.65 }

--- The action bar's key for a mount, or nil when it isn't on the bar.
---@param mountId string|nil
---@return integer|nil
local function slotOf(mountId)
    local ship = PlayerFleet:active()
    if not (mountId and ship) then return nil end
    return ActionBar.slotOf(ship, ActionBar.mountRef(mountId))
end

--- "3: salvage", or how to get the tool onto the bar.
---@param mountId string|nil
---@param verb string
---@param tool string
---@return string
local function keyHint(mountId, verb, tool)
    local slot = slotOf(mountId)
    if slot then return string.format("%d: %s", slot, verb) end
    return string.format("Put the %s on the action bar", tool)
end

---@param d number game units
---@return string
local function far(d)
    return UniverseScaleConfig:formatDistance(d)
end

--- What a marker shows under its brackets, and its colour; nil: no marker.
---@param game Meridian
---@param e OverviewEntry
---@return string|nil hint, table|nil color
local function describe(game, e)
    local d = e.distance
    local cache, zone = e.salvageCache, e.resourceZone
    if e.salvageHulk then
        if d > NEAR then return nil end
        local job = game.salvageJob
        if job and job.hulk == e.salvageHulk then return "Salvaging...", TEAL end
        local def, mount = game:salvageMount()
        if not def then return "Needs a Gleaner Beam", TEAL end
        local SalvageSites = require("Modules.Exploration.Managers.SalvageSites")
        if not SalvageSites:hulkInReach(game:shipPosition(), e.salvageHulk, game:fitStat("scanRange", 1)) then
            return "Fly closer to salvage", TEAL
        end
        return keyHint(mount, "salvage", "Gleaner Beam"), TEAL
    elseif cache then
        if d > NEAR then return nil end
        local c = ExplorationData.salvage()
        if (cache.scanProgress or 0) > 0 and d <= c.cacheScanRange then
            return string.format("Opening %d%%", math.min(100, math.floor(cache.scanProgress / c.cacheScanTime * 100))),
                TEAL
        end
        return "Fly within " .. far(c.cacheScanRange) .. " to open", TEAL
    elseif e.lootCanister then
        if d > NEAR then return nil end
        local reach = Config.game.loot.tractorRange
        if d <= reach then return "Drawing in...", TEAL end
        return "Fly within " .. far(reach) .. " to collect", TEAL
    elseif e.salvageSite then
        -- Close in, its wrecks and caches have markers of their own
        if d > FAR or e.salvageSite.streamed then return nil end
        return "Wrecks to salvage", TEAL
    elseif zone then
        if d > FAR then return nil end
        local gas = zone.kind == "gas"
        local color = zone.color or TEAL
        local kind = gas and "scoop" or "collector"
        local tool = gas and "Nebula Siphon" or "Sunwell Collector"
        local def, mount = game:toolMountOfKind(kind)
        if (gas and game.scoopJob and game.scoopJob.zone == zone)
            or (not gas and game.collectorJob and game.collectorJob.zone == zone) then
            return gas and "Scooping..." or "Collecting...", color
        end
        if not def then return "Needs a " .. tool, color end
        if d > 0 then return gas and "Fly inside to scoop" or "Fly inside to collect", color end
        return keyHint(mount, gas and "scoop" or "collect", tool), color
    elseif e.anomaly then
        if d > FAR then return nil end
        return "Fly in, then J to enter", VIOLET
    end
    return nil
end

--- A rock's hint (rocks are picked apart: the nearest few, in a field).
---@param game Meridian
---@param e OverviewEntry
---@param reach number the laser's reach off a rock's surface
---@return string, table
local function describeRock(game, e, reach)
    local job = game.miningJob
    if job and job.rock and SystemOverview.same(job.rock.entity, e.entity) then return "Mining...", ROCK end
    local def, mount = game:miningMount()
    if not def then return "Needs a Rockrender Beam", ROCK end
    if e.distance > reach then return "Fly closer to mine", ROCK end
    return keyHint(mount, "mine", "Rockrender Beam"), ROCK
end

--- Rough width of a line of text, pixels.
---@param text string
---@param size number
---@return number
local function textWidth(text, size)
    return #text * size * 0.56
end

---@param placed table[] rectangles already holding text { x0, y0, x1, y1 }
---@param x0 number
---@param y0 number
---@param x1 number
---@param y1 number
---@return boolean
local function clear(placed, x0, y0, x1, y1)
    for _, r in ipairs(placed) do
        if x0 < r[3] and x1 > r[1] and y0 < r[4] and y1 > r[2] then return false end
    end
    return true
end

--- Draw the markers, and open the menu on a right click on one.
---@param game Meridian
---@param w number window width, pixels
---@param h number window height
---@param font string the HUD's font
function InteractMarkers.draw(game, w, h, font)
    UIMouse.overMarker = false
    local here = game:shipPosition()
    if not here or game.docked or game.playerDead or game.jump then return end

    -- What gets a marker: the things near enough, nearest first, then the
    -- nearest few rocks with ore while the laser could reach them soon
    local reach = Config.game.mining.playerRange * game:fitStat("scanRange", 1)
    local list = {}
    local things, rocks = 0, 0
    for _, e in ipairs(SystemOverview.entries) do -- (nearest first)
        if e.entity:isValid() and not e.signature then
            if e.category == "asteroid" then
                if not e.asteroidField and not e.spent and rocks < MAX_ROCKS and e.distance <= reach * ROCK_REACH then
                    rocks = rocks + 1
                    local hint, color = describeRock(game, e, reach)
                    list[#list + 1] = { e = e, hint = hint, color = color }
                end
            elseif things < MAX_THINGS then
                local hint, color = describe(game, e)
                if hint then
                    things = things + 1
                    list[#list + 1] = { e = e, hint = hint, color = color or GREY }
                end
            end
        end
    end
    if #list == 0 then return end

    local camEntity = CameraManager:getActiveCameraEntity()
    local camTransform = camEntity and camEntity:get(PhysicsComponents.Transform)
    if not camTransform then return end
    local cam = camTransform:getPos()
    local rot = CameraManager:getViewRot()
    local fwd, rt, up = rot:getForward(), rot:getRight(), rot:getUp()
    local tanHalf = math.tan(math.rad(CameraManager:getFov()) / 2)
    local cx, cy = w / 2, h / 2
    local s = h / 1080

    local mouse = Input:mouse()
    local cursor = CursorManager:isVisible()
    local mx, my
    if cursor then
        local mp = mouse:position()
        mx, my = mp.x, mp.y
    end

    -- Project each, and find the one under the cursor
    local shown, hovered = {}, nil
    for _, item in ipairs(list) do
        local e = item.e
        local rb = e.entity:get(PhysicsComponents.RigidBody)
        local body = rb and rb:getRigidBody()
        local p = body and body:getPos()
        if p then
            local rx, ry, rz = p.x - cam.x, p.y - cam.y, p.z - cam.z
            local depth = rx * fwd.x + ry * fwd.y + rz * fwd.z
            if depth > 0 then
                local k = cy / (depth * tanHalf)
                local px = cx + (rx * rt.x + ry * rt.y + rz * rt.z) * k
                local py = cy - (rx * up.x + ry * up.y + rz * up.z) * k
                if px > 0 and px < w and py > 0 and py < h then
                    -- A cloud is no thing to frame: a fixed bracket at its heart
                    local size = e.resourceZone and 0 or (e.radius or 0) * k
                    item.px, item.py = px, py
                    item.half = math.max(MIN_HALF * s, math.min(MAX_HALF * s, size + 6 * s))
                    shown[#shown + 1] = item
                    if mx and not hovered and math.abs(mx - px) <= item.half + 6 * s
                        and math.abs(my - py) <= item.half + 6 * s then
                        hovered = item
                    end
                end
            end
        end
    end
    if #shown == 0 then return end

    -- The one nearest the crosshair teaches the right click (cursor hidden)
    local teach
    if not cursor then
        local best = (h * 0.18) ^ 2
        for _, item in ipairs(shown) do
            local d2 = (item.px - cx) ^ 2 + (item.py - cy) ^ 2
            if d2 < best then teach, best = item, d2 end
        end
    end

    -- Text goes on in order: the hovered marker's first, then nearest first
    local order = {}
    if hovered then order[1] = hovered end
    for _, item in ipairs(shown) do
        if item ~= hovered then order[#order + 1] = item end
    end

    local placed = {}
    local nameSize = math.floor(NAME_SIZE * s + 0.5)
    local hintSize = math.floor(HINT_SIZE * s + 0.5)
    for _, item in ipairs(order) do
        local e, px, py, half = item.e, item.px, item.py, item.half
        local c = item.color
        local hot = item == hovered
        local alpha = hot and 1 or 0.8
        -- The sensor HUD already brackets a target it carries (a site):
        -- only the text here, below its distance
        local sensed = SystemOverview.same(game.target, e.entity) and e.entity:get(SensorComponents.SensorSignature)
        local color = { r = c[1], g = c[2], b = c[3], a = alpha }
        if not sensed then
            local arm = math.min(ARM * s, half * 0.6)
            for _, sx in ipairs({ -1, 1 }) do
                for _, sy in ipairs({ -1, 1 }) do
                    local x, y = px + sx * half, py + sy * half
                    DrawEx.Line(x, y, x - sx * arm, y, color, false)
                    DrawEx.Line(x, y, x, y - sy * arm, color, false)
                end
            end
        end

        -- Name over it; the distance and what to do under it
        local hint = item.hint
        if hot then
            hint = hint .. "  ·  right-click: options"
        elseif item == teach then
            hint = hint .. "  ·  Space, right-click: options"
        end
        local under = string.format("%s  ·  %s", far(e.distance), hint)
        local top = sensed and (py + math.max(30 * s, half) + 28 * s) or (py + half + 4 * s)
        local nameW, underW = textWidth(e.name, nameSize), textWidth(under, hintSize)
        local nameBox = { px - nameW / 2, py - half - 4 * s - nameSize * 1.3, px + nameW / 2, py - half - 4 * s }
        local underBox = { px - underW / 2, top, px + underW / 2, top + hintSize * 1.3 }
        local nameFree = not sensed and clear(placed, nameBox[1], nameBox[2], nameBox[3], nameBox[4])
        local underFree = clear(placed, underBox[1], underBox[2], underBox[3], underBox[4])
        if hot or (nameFree and underFree) then
            if not sensed then
                -- Its icon (UI/PoiIcons) before the name, as on the system map
                local kind = e.category == "asteroid" and "asteroid" or PoiIcons.kindOfEntry(e)
                if kind then
                    local ir = 7 * s
                    PoiIcons.draw(kind, nameBox[1] - ir - 5 * s, (nameBox[2] + nameBox[4]) / 2, ir, c, 0.95 * alpha)
                end
                placed[#placed + 1] = nameBox
                DrawEx.TextAlpha(font, e.name, nameSize, nameBox[1], nameBox[2], nameW, nameSize * 1.3,
                    c[1], c[2], c[3], 0.95 * alpha, 0.5, 0.5)
            end
            placed[#placed + 1] = underBox
            DrawEx.TextAlpha(font, under, hintSize, underBox[1], underBox[2], underW, hintSize * 1.3,
                0.88, 0.92, 0.96, 0.9 * alpha, 0.5, 0.5)
        end
    end

    -- The cursor over one: its menu on a right click; the mouse is the
    -- marker's (no free look starts)
    if hovered then
        UIMouse.overMarker = true
        CursorManager:want("interact")
        if mouse:isPressed(MouseControl.Right) then
            require("UI.HmGui.Views.Gameplay.OverviewPanel").openMenu(hovered.e, mx, my)
        end
    end
end

return InteractMarkers
