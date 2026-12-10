local Factions = require("Modules.NPC.Factions")
local PhysicsComponents   = require("Modules.Physics.Components")
local CameraManager       = require("Modules.Cameras.Managers.CameraManager")
local UniverseScaleConfig = require("Config.Gen.UniverseScaleConfig")
local DrawEx              = require("UI.DrawEx")
local PoiIcons            = require("UI.PoiIcons")

--- WorldLabelRenderSystem — projects 3D entity labels onto the screen with
--- icon clearance, priority-based ordering (enemies > NPCs > stations/gates
--- > celestials > asteroids), vertical nudging, and overlap gating.
---@class WorldLabelRenderSystem
local WorldLabelRenderSystem = {}

local FONT_NAME      = "RobotoMedium"
local FONT_SIZE      = 12
local LABEL_HEIGHT   = 16
local ICON_CLEARANCE = 18  -- horizontal gap from projected entity center (clears ship/marker icons)
local ICON_KEEP_OUT  = 13  -- half-size of anchor keep-out box so nudged labels avoid other icons
local PAD_X          = 5
local PAD_Y          = 3
local NUDGE_OFFSETS  = { 0, -18, 18, -36, 36 }
local ICON_R         = 9   -- a place's icon (UI/PoiIcons), centre to edge, 1080p pixels
local ICON_UNTIL     = 22  -- no icon once the thing itself is this many pixels across (radius)

--- The places that get an icon over the world (ships have the sensor brackets)
local ICON_KINDS = { star = true, planet = true, moon = true, station = true, gate = true }

local PRIORITY = {
    enemy     = 50,
    npc       = 40,
    station   = 30,
    gate      = 30,
    poi       = 30,
    celestial = 20,
    moon      = 18,
    asteroid  = 10,
}

---@type table[]|nil
local frameOccupied = nil

--- Reset shared per-frame label occupancy. Call once per frame before one or
--- more `draw()` calls so lower-priority passes (e.g. asteroids) respect
--- screen rects already claimed by higher-priority labels.
function WorldLabelRenderSystem:beginFrame()
    frameOccupied = {}
end

local function entryPriority(entry)
    if entry.priority then return entry.priority end
    local rec = entry.npcRecord
    if entry.hostile or entry.isBounty then
        return PRIORITY.enemy
    end
    if rec then
        local pilot = rec.pilot
        if (pilot and pilot.hostile) or Factions.isPirate(rec.faction) or rec.bounty then
            return PRIORITY.enemy
        end
        return PRIORITY.npc
    end
    if entry.category and PRIORITY[entry.category] then
        return PRIORITY[entry.category]
    end
    if entry.isMoon then
        return PRIORITY.moon
    end
    return PRIORITY.celestial
end

local function overlapsAny(occupied, x1, y1, x2, y2)
    for i = 1, #occupied do
        local r = occupied[i]
        if x1 < r[3] and x2 > r[1] and y1 < r[4] and y2 > r[2] then
            return true
        end
    end
    return false
end

--- Draw labels for a list of labeled entities
---@param labeledEntities table Array of { entity, label, isMoon, parentPos, category, priority, npcRecord }
---@param moonDistThreshold number|nil Max camera distance to parent for moon labels (default 100000)
---@param skip Entity|nil no label for this one (the locked target: the sensor HUD names it in its brackets)
function WorldLabelRenderSystem:draw(labeledEntities, moonDistThreshold, skip)
    if not labeledEntities then return end
    moonDistThreshold = moonDistThreshold or 100000

    local camEntity = CameraManager:getActiveCameraEntity()
    if not camEntity then return end
    local camTransform = camEntity:get(PhysicsComponents.Transform)
    if not camTransform then return end
    local camPos = camTransform:getPos()

    local resX = Window:width()
    local resY = Window:height()

    -- The camera is the same for every label: its axes and projection once
    -- per frame, not once per label
    local camRot = CameraManager:getViewRot()
    local camFwd = camRot:getForward()
    local camRight = camRot:getRight()
    local camUp = camRot:getUp()
    local fx, fy, fz = camFwd.x, camFwd.y, camFwd.z
    local rx, ry, rz = camRight.x, camRight.y, camRight.z
    local ux, uy, uz = camUp.x, camUp.y, camUp.z
    local tanHalfFov = math.tan(math.rad(CameraManager:getFov()) / 2)
    local aspect = resX / resY
    local cx, cy, cz = camPos.x, camPos.y, camPos.z

    local font = Cache.Font(FONT_NAME, FONT_SIZE)
    local occupied = frameOccupied or {}
    local candidates = {}

    for _, entry in ipairs(labeledEntities) do
        -- A ship beyond sensor range carries no label (Meridian:updateSensors)
        if entry.hidden then goto next_label end
        if skip and entry.entity and entry.entity.id == skip.id then goto next_label end
        -- Hide moon labels unless camera is near the parent planet
        if entry.isMoon and entry.parentPos then
            local dx = cx - entry.parentPos.x
            local dy = cy - entry.parentPos.y
            local dz = cz - entry.parentPos.z
            local distToParent = math.sqrt(dx * dx + dy * dy + dz * dz)
            if distToParent > moonDistThreshold then goto next_label end
        end

        local entity = entry.entity
        local label = entry.label

        local transform = entity:get(PhysicsComponents.Transform)
        if not transform then goto next_label end
        local pos = transform:getPos()

        -- Relative position from the camera
        local relX, relY, relZ = pos.x - cx, pos.y - cy, pos.z - cz

        -- Skip if behind camera
        local dot = relX * fx + relY * fy + relZ * fz
        if dot < 0 then goto next_label end

        -- Project onto screen axes
        local screenX = (relX * rx + relY * ry + relZ * rz) / (dot * tanHalfFov * aspect)
        local screenY = (relX * ux + relY * uy + relZ * uz) / (dot * tanHalfFov)

        -- Convert from [-1,1] to screen pixels
        local px = (screenX + 1) * 0.5 * resX
        local py = (1 - screenY) * 0.5 * resY

        -- Only consider if on screen
        if px >= -100 and px <= resX + 100 and py >= -50 and py <= resY + 50 then
            -- The text and its measured width are remade only when the label or
            -- the distance moved enough to show (half a percent)
            local dist = math.sqrt(relX * relX + relY * relY + relZ * relZ)
            local shown = entry.shownDist
            if entry.shownLabel ~= label or not shown or math.abs(dist - shown) > shown * 0.005 or not entry.shownWidth then
                entry.shownLabel = label
                entry.shownDist = dist
                entry.shownText = label .. " [" .. UniverseScaleConfig:formatDistance(dist) .. "]"
                entry.shownWidth = font:getSize(entry.shownText).z
            end

            -- Its icon, while the thing is too small on screen to read by itself
            local kind = not entry.npcRecord and (entry.poi or PoiIcons.kindOf(entity)) or nil
            if kind and not ICON_KINDS[kind] then kind = nil end
            if kind then
                local scale = transform:getScale()
                local size = (scale or 0) / (dot * tanHalfFov) * resY * 0.5
                if size > ICON_UNTIL * resY / 1080 then kind = nil end
            end

            candidates[#candidates + 1] = {
                entry = entry,
                px = px,
                py = py,
                dist = dist,
                priority = entryPriority(entry),
                width = entry.shownWidth,
                icon = kind,
            }
        end

        ::next_label::
    end

    -- Higher priority first (enemies > NPCs > stations/gates > celestials > asteroids),
    -- then closer distance first within the same tier.
    table.sort(candidates, function(a, b)
        if a.priority ~= b.priority then return a.priority > b.priority end
        return a.dist < b.dist
    end)

    -- Reserve anchor keep-out boxes for ships/NPCs so nudged labels never slide
    -- over another ship's icon.
    for i = 1, #candidates do
        local c = candidates[i]
        if c.priority >= PRIORITY.npc then
            occupied[#occupied + 1] = {
                c.px - ICON_KEEP_OUT,
                c.py - ICON_KEEP_OUT,
                c.px + ICON_KEEP_OUT,
                c.py + ICON_KEEP_OUT,
            }
        end
    end

    -- The icons first, under the text; each keeps text off itself. Far off,
    -- places crowd onto one spot (a planet and its moons): the one first in
    -- the order above (station, then planet or star, then moon; nearer first)
    -- keeps its icon and name, and the ones it covers show neither.
    local iconR = ICON_R * resY / 1080
    local icons = {}
    local gap = iconR * 0.6
    for i = 1, #candidates do
        local c = candidates[i]
        if c.icon and overlapsAny(icons, c.px - iconR - gap, c.py - iconR - gap, c.px + iconR + gap, c.py + iconR + gap) then
            c.covered = true
        elseif c.icon then
            icons[#icons + 1] = { c.px - iconR, c.py - iconR, c.px + iconR, c.py + iconR }
            local col = c.entry.color
            PoiIcons.draw(c.icon, c.px, c.py, iconR, col and { col[1] or col.r, col[2] or col.g, col[3] or col.b } or nil,
                0.9)
            occupied[#occupied + 1] = { c.px - iconR, c.py - iconR, c.px + iconR, c.py + iconR }
        end
    end

    for i = 1, #candidates do
        local item = candidates[i]
        if item.covered then goto next_text end
        local entry = item.entry
        local textW = item.width
        local clearance = item.priority >= PRIORITY.npc and ICON_CLEARANCE or (item.icon and iconR + 6 or 10)

        -- Place text cleanly to the right of the icon/anchor; flip left near right screen edge
        local baseX = item.px + clearance
        if baseX + textW > resX - 8 then
            baseX = item.px - clearance - textW
        end
        local baseY = item.py - LABEL_HEIGHT * 0.5

        local placedX, placedY
        for _, dy in ipairs(NUDGE_OFFSETS) do
            local tryY = baseY + dy
            if tryY >= 4 and tryY + LABEL_HEIGHT <= resY - 4 then
                local x1 = baseX - PAD_X
                local y1 = tryY - PAD_Y
                local x2 = baseX + textW + PAD_X
                local y2 = tryY + LABEL_HEIGHT + PAD_Y
                if not overlapsAny(occupied, x1, y1, x2, y2) then
                    placedX, placedY = baseX, tryY
                    occupied[#occupied + 1] = { x1, y1, x2, y2 }
                    break
                end
            end
        end

        -- Always show critical threats (enemies/bounties) even in dense clusters;
        -- gate lower-priority labels when no clean slot is available nearby.
        if not placedX and item.priority >= PRIORITY.enemy then
            placedX, placedY = baseX, baseY
            occupied[#occupied + 1] = {
                placedX - PAD_X,
                placedY - PAD_Y,
                placedX + textW + PAD_X,
                placedY + LABEL_HEIGHT + PAD_Y,
            }
        end

        if placedX then
            local col = entry.color
            DrawEx.TextAdditive(FONT_NAME, entry.shownText, FONT_SIZE, placedX, placedY, textW + 8, LABEL_HEIGHT,
                col and col[1] or 1.0, col and col[2] or 1.0, col and col[3] or 0.5, 0.9, 0.0, 0.5)
        end
        ::next_text::
    end
end

--- Draw labels for nearby asteroids from belt components
---@param beltEntities table Array of entities with AsteroidBeltComponent
---@param maxDist number|nil Maximum distance to show labels (default 500000)
function WorldLabelRenderSystem:drawAsteroidMarkers(beltEntities, maxDist)
    if not beltEntities then return end
    maxDist = maxDist or 500000

    local camEntity = CameraManager:getActiveCameraEntity()
    if not camEntity then return end
    local camTransform = camEntity:get(PhysicsComponents.Transform)
    if not camTransform then return end
    local camPos = camTransform:getPos()
    local camRot = CameraManager:getViewRot()
    local camFwd = camRot:getForward()
    local camRight = camRot:getRight()
    local camUp = camRot:getUp()

    local resX = Window:width()
    local resY = Window:height()
    local fovRad = math.rad(CameraManager:getFov())
    local tanHalfFov = math.tan(fovRad / 2)
    local aspect = resX / resY

    local CelestialComponents = require("Modules.CelestialObjects.Components")

    for _, beltEntity in ipairs(beltEntities) do
        local beltCmp = beltEntity:get(CelestialComponents.AsteroidBelt)
        if not beltCmp then goto next_belt end

        local asteroids = beltCmp:getAsteroidData()
        for idx, a in ipairs(asteroids) do
            local rx = a.px - camPos.x
            local ry = a.py - camPos.y
            local rz = a.pz - camPos.z
            local dist = math.sqrt(rx * rx + ry * ry + rz * rz)

            if dist > maxDist then goto next_asteroid end

            -- Behind camera check
            local dot = rx * camFwd.x + ry * camFwd.y + rz * camFwd.z
            if dot < 0 then goto next_asteroid end

            -- Project to screen
            local sx = (rx * camRight.x + ry * camRight.y + rz * camRight.z) / (dot * tanHalfFov * aspect)
            local sy = (rx * camUp.x + ry * camUp.y + rz * camUp.z) / (dot * tanHalfFov)
            local px = (sx + 1) * 0.5 * resX
            local py = (1 - sy) * 0.5 * resY

            if px >= -100 and px <= resX + 100 and py >= -50 and py <= resY + 50 then
                local distStr = " [" .. UniverseScaleConfig:formatDistance(dist) .. "]"
                local text = "Asteroid " .. idx .. distStr
                PoiIcons.draw("asteroid", px, py, 6 * resY / 1080, nil, 0.75)
                DrawEx.TextAdditive(FONT_NAME, text, 10, px + 12, py - 6, 200, 14,
                    0.7, 0.5, 0.3, 0.7, 0.0, 0.5)
            end

            ::next_asteroid::
        end
        ::next_belt::
    end
end

return WorldLabelRenderSystem
