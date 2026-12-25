-- Circular radial weapon HUD dials (ActionBarPanel draws them after its
-- slots): each fitted weapon mount is a crisp SDF circle with a clockwise
-- growing & filling cycle arc (`Gui:arc`), inner dark backdrop and the
-- weapon class's icon; status is colour and motion, not words.

local Cache = require("Render.Cache")

local WeaponsPanel = {}

local E = require("UI.HmGui.Styles.EdgeStyle")
local HudDial = require("UI.HmGui.Components.Hud.HudDial")
local ControlsHelp = require("Input.ControlsHelp")
local GeneralActions = require("Input.ActionBindings.GeneralActions")
local C = E.color

WeaponsPanel.SIZE = HudDial.SIZE -- slot width in 1080p HUD pixels (arc inset inside to prevent edge clipping)

-- What each state looks like: the colour of the arc and the icon, and how
-- the icon moves (no words: the dial says it by colour and motion)
local STATE = {
    ["firing"]       = { color = C.hostile },
    ["reloading"]    = { color = C.info, dim = 0.55 },
    ["ready"]        = { color = C.teal },
    ["aiming"]       = { color = C.gold, sweep = true },
    ["no sight"]     = { color = C.hostile, blink = true },
    ["out of range"] = { color = C.hostile, blink = true },
    ["no ammo"]      = { color = C.hostile, dim = 0.7 },
    ["no target"]    = { color = C.dim, dim = 0.7 },
    ["holding"]      = { color = C.sub, dim = 0.7 },
    ["disabled"]     = { color = C.dim, dim = 0.28 },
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

--- The guns to show now, or nil (none, or no flight HUD).
---@return WeaponMountStatus[]|nil
function WeaponsPanel.mounts()
    local game = Meridian
    if not (game and game.playerShip and game.weaponMounts) then return nil end
    local mounts = game:weaponMounts()
    return #mounts > 0 and mounts or nil
end

--- Build the tooltip spec for a hovered weapon dial.
---@param info WeaponMountStatus
---@param gIdx integer
---@param disabled boolean
---@param arcCol Color
---@return HudDialTooltipSpec
local function buildTooltipSpec(info, gIdx, disabled, arcCol)
    local weaponName = tostring(info.name or info.mountId or "Weapon")
    local rawState = disabled and "Disabled" or tostring(info.state or "Ready")
    local stateLabel = rawState:sub(1, 1):upper() .. rawState:sub(2)
    local nextGroup = (gIdx % 3) + 1
    return {
        title = weaponName,
        meta = string.format("Group %d  ·  %s%s", gIdx, stateLabel,
            info.ammo and string.format("  ·  %d left", info.ammo) or ""),
        metaColor = disabled and C.dim or arcCol,
        hints = {
            string.format("LMB: %s Group %d", disabled and "Enable" or "Disable", gIdx),
            string.format("RMB: Move to Group %d", nextGroup),
        },
    }
end

--- One circular weapon dial (`size` HUD pixels wide) with a clockwise filling
--- radial cycle arc (`0 -> 360 deg`) and external readout / keycap badge strips.
--- Left-click toggles the dial's weapon group on/off; right-click cycles its
--- group assignment (1 -> 2 -> 3).
---@param info WeaponMountStatus a Meridian:weaponMounts entry
---@param size number|nil outer slot width (defaults to EdgeStyle.fitWidth(WeaponsPanel.SIZE))
---@return boolean over
function WeaponsPanel.drawSlot(info, size)
    local d = size or E.fitWidth(WeaponsPanel.SIZE)
    local arcD = d - HudDial.ARC_INSET
    local st = STATE[info.state] or STATE["no target"]
    local glow = info.glow or 0
    local progress = math.max(0, math.min(1, info.progress or 1))
    local disabled = info.enabled == false

    -- Arc color: dimmed when group disabled, lockTag/range-band tinted when targeting
    local arcCol = st.color
    if disabled then
        arcCol = C.dim
    elseif info.firing then
        arcCol = C.hostile
    elseif info.lockTag then
        if info.lockTag == "LOCK" then
            arcCol = C.teal
        elseif info.lockTag == "FALLOFF" or info.lockTag == "TRACKING" then
            arcCol = C.gold
        else
            arcCol = C.hostile
        end
    elseif info.rangeBand then
        if info.rangeBand == "OPTIMAL" then
            arcCol = C.teal
        elseif info.rangeBand == "FALLOFF" then
            arcCol = C.gold
        else
            arcCol = C.hostile
        end
    end

    local t = clock:getElapsed()
    local a = st.dim or 1
    if not disabled and st.blink then a = 0.45 + 0.55 * (0.5 + 0.5 * math.cos(t * 7)) end
    local iconD = math.floor(arcD * 0.64 + 0.5)
    if not disabled and (info.firing or glow > 0.1) then iconD = iconD + math.floor(3 * glow + 0.5) end
    local ic = (not disabled and info.firing) and C.hostile or arcCol

    if info.state == "no ammo" and not disabled then arcCol = C.hostile end

    local showLivePct = not disabled and info.hitPct ~= nil
    ---@type string|nil
    local readout = nil
    if showLivePct then
        readout = info.lockTag == "OUT" and "OUT" or string.format("%d%%", info.hitPct)
    end

    -- What is left to fire, while nothing else is said
    if not disabled and info.ammo and (info.ammo == 0 or not readout) then readout = tostring(info.ammo) end

    local gIdx = info.group or 1
    local key = ControlsHelp.keyOf(GeneralActions["ToggleWeaponGroup" .. gIdx]) or tostring(gIdx)

    local over = HudDial.draw({
        size = d,
        glow = disabled and 0 or glow,
        glowColor = C.hostile,
        progressSweep = disabled and 0 or (progress * 360),
        progressColor = arcCol,
        progressThickness = (info.firing or glow > 0.1) and 3.4 or 2.8,
        sweepAngle = (not disabled and st.sweep and not info.firing) and ((t * 300) % 360) or nil,
        sweepSpan = 60,
        sweepColor = E.alpha(arcCol, 0.8),
        sweepThickness = 2.2,
        icon = icon(info.classKey),
        iconColor = E.alpha(ic, a),
        iconSize = iconD,
        key = key,
        keyTextColor = disabled and C.dim or C.text,
        keyBorderColor = disabled and C.dim or arcCol,
        readout = readout,
        readoutColor = info.firing and C.text or arcCol,
        tooltip = buildTooltipSpec(info, gIdx, disabled, arcCol),
    })

    if over and Meridian then
        local mouse = Input:mouse()
        if mouse:isPressed(MouseControl.Left) and Meridian.toggleWeaponGroup then
            Meridian:toggleWeaponGroup(gIdx)
        elseif mouse:isPressed(MouseControl.Right) and Meridian.cycleMountGroup and info.mountId then
            Meridian:cycleMountGroup(info.mountId)
        end
    end

    return over
end

return WeaponsPanel
