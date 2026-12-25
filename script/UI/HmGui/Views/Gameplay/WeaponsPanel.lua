-- The weapon groups on the HUD (ActionBarPanel draws them after its slots):
-- one dial for each group of guns, with a count when it is more than one, a
-- clockwise filling cycle arc and the gun's class as a picture. Under it the
-- group's key and what it is doing, in a word, and its target's name.
--
--   click, or its key   fire at the selected target, or stop
--   drag onto another   the two become one group
--   Shift-drag          one gun comes out: onto another group, or on its own
--   right click         the menu: the same, by name
--
-- With the cursor free, as the action bar. Fitting and the drawer's Ship tab
-- have all the guns as a table (WeaponGroupTable).

local Cache = require("Render.Cache")
local ContextMenu = require("UI.HmGui.Views.Gameplay.ContextMenu")

local WeaponsPanel = {}

local E = require("UI.HmGui.Styles.EdgeStyle")
local HudDial = require("UI.HmGui.Components.Hud.HudDial")
local ControlsHelp = require("Input.ControlsHelp")
local GeneralActions = require("Input.ActionBindings.GeneralActions")
local C = E.color

WeaponsPanel.SIZE = HudDial.SIZE -- slot width in 1080p HUD pixels (arc inset inside to prevent edge clipping)

WeaponsPanel.WIDTH = 84          -- a group's column: room for the word and the target's name
WeaponsPanel.GAP = 6

-- What each state looks like: the colour of the arc and the icon, how the
-- icon moves, and the word for it
local STATE = {
    ["firing"]       = { word = "Firing", color = C.hostile },
    ["reloading"]    = { word = "Reloading", color = C.info, dim = 0.55 },
    ["ready"]        = { word = "Ready", color = C.teal },
    ["aiming"]       = { word = "Aiming", color = C.gold, sweep = true },
    ["no sight"]     = { word = "Blocked", color = C.hostile, blink = true },
    ["out of range"] = { word = "Too far", color = C.hostile, blink = true },
    ["no ammo"]      = { word = "Empty", color = C.hostile, dim = 0.7 },
    ["off"]          = { word = "Off", color = C.dim, dim = 0.6 },
    ["waiting"]      = { word = "Waiting", color = C.sub, dim = 0.7 },
    ["disabled"]     = { word = "Disabled", color = C.dim, dim = 0.28 },
}

-- The clock the dials animate by
local clock = TimeStamp.Now()

--- The icon of a weapon's class (res/tex2d/ui/weapon_<class>.png), white,
--- for tinting; `gun` for one with no class.
---@param classKey string|nil
---@return Tex2D
local function icon(classKey)
    return Cache.Texture("ui/weapon_" .. (classKey or "gun"), true)
end

--- A group's key.
---@param group integer
---@return string
function WeaponsPanel.keyOf(group)
    return ControlsHelp.keyOf(GeneralActions["ToggleWeaponGroup" .. group]) or tostring(group)
end

--- The groups to show now, or nil (no guns, or no flight HUD).
---@return WeaponGroupStatus[]|nil
function WeaponsPanel.groups()
    local game = Meridian
    if not (game and game.playerShip and game.weaponGroupStatus) then return nil end
    local groups = game:weaponGroupStatus()
    return #groups > 0 and groups or nil
end

--- What is in a group, by name: "2 x Pulse Laser, Flak Gun".
---@param guns WeaponMountStatus[]
---@return string
local function contents(guns)
    ---@type string[]
    local names = {}
    ---@type table<string, integer>
    local count = {}
    for _, gun in ipairs(guns) do
        if not count[gun.name] then names[#names + 1] = gun.name end
        count[gun.name] = (count[gun.name] or 0) + 1
    end
    for i, name in ipairs(names) do
        if count[name] > 1 then names[i] = string.format("%d x %s", count[name], name) end
    end
    return table.concat(names, ", ")
end

--- One group's dial. Returns whether the cursor is over it.
---@param status WeaponGroupStatus
---@param size number dial width
---@param scale number
---@param lit boolean something is being dragged onto it
---@param quiet boolean no tooltip (a drag is on)
---@return boolean over
function WeaponsPanel.drawGroup(status, size, scale, lit, quiet)
    local arcD = size - HudDial.ARC_INSET
    local lead, order = status.lead, status.order
    local st = STATE[lead.state] or STATE["off"]
    local glow = lead.glow or 0
    local off = lead.state == "off" or lead.state == "disabled"

    -- The arc says how good the shot is while there is a target
    local arcCol = st.color
    if not off and not lead.firing and lead.state ~= "no ammo" then
        if lead.lockTag then
            arcCol = lead.lockTag == "LOCK" and C.teal
                or ((lead.lockTag == "FALLOFF" or lead.lockTag == "TRACKING") and C.gold or C.hostile)
        elseif lead.rangeBand then
            arcCol = lead.rangeBand == "OPTIMAL" and C.teal or (lead.rangeBand == "FALLOFF" and C.gold or C.hostile)
        end
    end

    local t = clock:getElapsed()
    local a = st.dim or 1
    if st.blink then a = 0.45 + 0.55 * (0.5 + 0.5 * math.cos(t * 7)) end
    local iconD = math.floor(arcD * 0.64 + 0.5)
    if lead.firing or glow > 0.1 then iconD = iconD + math.floor(3 * glow + 0.5) end

    -- The chance to hit, also before firing: at the selected target
    ---@type string|nil
    local readout = nil
    if status.hitPct then
        readout = lead.lockTag == "OUT" and "OUT" or string.format("%d%%", status.hitPct)
    end
    if status.ammo and (status.ammo == 0 or not readout) then readout = tostring(status.ammo) end

    return HudDial.draw({
        size = size,
        scale = scale,
        width = E.fitWidth(WeaponsPanel.WIDTH, scale),
        forceHoverRing = lit,
        hoverRingColor = lit and C.teal or nil,
        glow = glow,
        glowColor = C.hostile,
        progressSweep = off and 0 or (math.max(0, math.min(1, lead.progress or 1)) * 360),
        progressColor = arcCol,
        progressThickness = (lead.firing or glow > 0.1) and 3.4 or 2.8,
        sweepAngle = (st.sweep and not lead.firing) and ((t * 300) % 360) or nil,
        sweepSpan = 60,
        sweepColor = E.alpha(arcCol, 0.8),
        sweepThickness = 2.2,
        icon = icon(lead.classKey),
        iconColor = E.alpha(lead.firing and C.hostile or (off and C.text or arcCol), a),
        iconSize = iconD,
        badge = #status.guns > 1 and "x" .. #status.guns or nil,
        key = WeaponsPanel.keyOf(status.group),
        keyTextColor = off and C.sub or C.text,
        keyBorderColor = off and C.dim or arcCol,
        word = st.word,
        wordColor = off and C.dim or st.color,
        line = order and order.name or "no target",
        lineColor = order and C.text or C.dim,
        readout = readout,
        readoutColor = lead.firing and C.text or (off and C.sub or arcCol),
        tooltip = not quiet and {
            key = "weapon:" .. tostring(status.group),
            title = contents(status.guns),
            meta = string.format("Group %d  ·  %s%s", status.group, st.word,
                status.ammo and string.format("  ·  %d left", status.ammo) or ""),
            metaColor = off and C.dim or arcCol,
            hints = {
                order and "Click: stop" or "Click: fire at the selected target",
                "Drag onto a group: join it",
                #status.guns > 1 and "Shift-drag: take one gun out" or nil,
            },
        } or nil,
    })
end

--- The menu on a group's dial.
---@param group integer
function WeaponsPanel.openMenu(group)
    local game = Meridian
    ---@return ContextMenuAction[]
    local function build()
        ---@type ContextMenuAction[]
        local items = {}
        ---@type WeaponGroupStatus|nil
        local status
        for _, g in ipairs(game:weaponGroupStatus()) do if g.group == group then status = g end end
        if not status then return items end
        items[1] = { label = status.order and "Stop firing" or "Fire at the selected target",
            run = function() game:toggleWeaponGroup(group) end, binding = GeneralActions["ToggleWeaponGroup" .. group] }
        if #status.guns > 1 then
            ---@type table<string, boolean>
            local listed = {}
            for _, gun in ipairs(status.guns) do
                if not listed[gun.name] then
                    listed[gun.name] = true
                    items[#items + 1] = { label = "Take out one " .. gun.name,
                        run = function() game:moveGun(gun.mountId, nil) end }
                end
            end
            items[#items + 1] = { label = "A group for each gun", run = function() game:splitGroup(group) end }
        end
        items[#items + 1] = { label = "All guns and groups", run = function() game:toggleWindow("ship") end,
            binding = GeneralActions.Ship }
        return items
    end
    ContextMenu.open(string.format("Group %d", group), build, {
        alive = function()
            for _, g in ipairs(game:weaponGroupStatus()) do if g.group == group then return true end end
            return false
        end,
    })
end

return WeaponsPanel
