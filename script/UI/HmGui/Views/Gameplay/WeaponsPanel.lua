-- A group of guns in its slot of the action bar (ActionBarPanel, which has the
-- clicks and drags): the gun's class as a picture. Its brackets close in on the
-- picture as the gun takes aim, jump out at a shot and close into a square as it
-- reloads. Under it the slot's key, how many guns there are when it is more than
-- one, and what they are doing, in a word.
--
-- Fitting and the drawer's Ship tab have all the guns as a table
-- (WeaponGroupTable).

local Cache = require("Render.Cache")

local WeaponsPanel = {}

local E = require("UI.HmGui.Styles.EdgeStyle")
local HudSlot = require("UI.HmGui.Components.Hud.HudSlot")
local ControlsHelp = require("Input.ControlsHelp")
local GeneralActions = require("Input.ActionBindings.GeneralActions")
local C = E.color

-- What each state looks like: the colour of the brackets and the icon, whether
-- they blink, and the word for it (`quiet`: only in the tooltip)
local STATE = {
    ["firing"]       = { word = "Firing", targetJoin = " at ", color = C.hostile },
    ["reloading"]    = { word = "Reloading", color = C.info, dim = 0.55 },
    ["ready"]        = { word = "Ready", color = C.teal },
    ["aiming"]       = { word = "Aiming", targetJoin = " at ", color = C.gold },
    ["no sight"]     = { word = "Blocked", color = C.hostile, blink = true },
    ["out of range"] = { word = "Too far", color = C.hostile, blink = true },
    ["no ammo"]      = { word = "Empty", color = C.hostile, dim = 0.7 },
    ["off"]          = { word = "Off", quiet = true, color = C.dim, dim = 0.6 },
    ["waiting"]      = { word = "Waiting", color = C.sub, dim = 0.7 },
    ["disabled"]     = { word = "Disabled", color = C.dim, dim = 0.28 },
}

-- The clock the slots animate by
local clock = TimeStamp.Now()

-- Where a group's brackets stand off their resting place, in design pixels
local TIGHT, WIDE, KICK = -2, 4, 4
local AIM_FULL = math.rad(60) -- a gun this far off its target has them all the way out
local SETTLE = 0.07           -- seconds to close most of the way to where they belong
local QUICK = 1.5             -- a gun that reloads faster than this keeps its brackets on the target

--- Where the brackets of a gun this far off its target belong.
---@param aimError number|nil radians (nil: not known)
---@return number
function WeaponsPanel.aimSpread(aimError)
    local off = math.max(0, math.min(1, (aimError or math.huge) / AIM_FULL))
    -- (the last few degrees show as well as the first forty)
    return TIGHT + (WIDE - TIGHT) * off ^ 0.6
end

---@class (exact) WeaponGroupMotion
---@field spread number
---@field at number when it was last drawn
---@field aiming boolean
---@field lock number the flash as the gun comes on target, fading from 1

---@type table<integer, WeaponGroupMotion>
local motion = {}

--- A group's brackets on their way to `goal`, and the flash as its gun comes
--- on target.
---@param group integer
---@param goal number
---@param state string the lead gun's
---@param now number
---@return number spread, number lock
function WeaponsPanel.settle(group, goal, state, now)
    local m = motion[group]
    if not m or now < m.at or now - m.at > 0.5 then
        m = { spread = goal, at = now, aiming = false, lock = 0 }
        motion[group] = m
    end
    local dt = now - m.at
    m.at = now
    m.spread = goal + (m.spread - goal) * math.exp(-dt / SETTLE)
    m.lock = m.lock * math.exp(-dt * 5)
    if m.aiming and (state == "ready" or state == "firing") then m.lock = 1 end
    m.aiming = state == "aiming"
    return m.spread, m.lock
end

--- The icon of a weapon's class (res/tex2d/ui/weapon_<class>.png), white,
--- for tinting; `gun` for one with no class.
---@param classKey string|nil
---@return Tex2D
function WeaponsPanel.icon(classKey)
    return Cache.Texture("ui/weapon_" .. (classKey or "gun"), true)
end

--- The key of a slot of the action bar.
---@param slot integer
---@return string
function WeaponsPanel.slotKey(slot)
    return ControlsHelp.keyOf(GeneralActions["Module" .. slot]) or tostring(slot)
end

--- A group's key: its slot's. Off the bar it has none.
---@param group integer
---@return string|nil
function WeaponsPanel.keyOf(group)
    local slot = Meridian:groupSlot(group)
    return slot and WeaponsPanel.slotKey(slot) or nil
end

--- What is in a group, by name: "2 x Pulse Laser, Flak Gun".
---@param guns WeaponMountStatus[]
---@return string
function WeaponsPanel.contents(guns)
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

--- One group's slot. Returns whether the cursor is over it.
---@param status WeaponGroupStatus
---@param slot integer the action bar slot it is in
---@param size number slot width
---@param width number its column's
---@param scale number
---@param lit boolean something is being dragged onto it
---@param quiet boolean no tooltip (a drag is on)
---@return boolean over
function WeaponsPanel.drawGroup(status, slot, size, width, scale, lit, quiet)
    local side = size - HudSlot.FRAME_INSET
    local lead, order = status.lead, status.order
    local st = STATE[lead.state] or STATE["off"]
    local glow = lead.glow or 0
    local off = lead.state == "off" or lead.state == "disabled"

    -- The brackets' colour says how good the shot is while there is a target
    local shotCol = st.color
    if not off and not lead.firing and lead.state ~= "no ammo" then
        if lead.lockTag then
            shotCol = lead.lockTag == "LOCK" and C.teal
                or ((lead.lockTag == "FALLOFF" or lead.lockTag == "TRACKING") and C.gold or C.hostile)
        elseif lead.rangeBand then
            shotCol = lead.rangeBand == "OPTIMAL" and C.teal or (lead.rangeBand == "FALLOFF" and C.gold or C.hostile)
        end
    end

    local t = clock:getElapsed()
    local a = st.dim or 1
    if st.blink then a = 0.45 + 0.55 * (0.5 + 0.5 * math.cos(t * 7)) end
    local iconD = math.floor(side * 0.64 + 0.5)
    if lead.firing or glow > 0.1 then iconD = iconD + math.floor(3 * glow + 0.5) end

    -- The brackets: a gauge while it reloads, else how well it is aimed
    local progress = math.max(0, math.min(1, lead.progress))
    local gauge = lead.state == "reloading" and lead.remaining > QUICK * (1 - progress)
    local goal = 0
    if lead.state == "aiming" then
        goal = WeaponsPanel.aimSpread(lead.aimError)
    elseif st.blink then
        goal = WIDE
    elseif lead.firing or lead.state == "ready" or (lead.state == "reloading" and not gauge) then
        goal = TIGHT
    end
    local spread, lock = WeaponsPanel.settle(status.group, goal, lead.state, t)

    -- The chance to hit, also before firing: at the selected target
    ---@type string|nil
    local readout = nil
    if status.hitPct then
        readout = lead.lockTag == "OUT" and "OUT" or string.format("%d%%", status.hitPct)
    end
    if status.ammo and (status.ammo == 0 or not readout) then readout = tostring(status.ammo) end

    return HudSlot.draw({
        size = size,
        scale = scale,
        width = width,
        forceHover = lit,
        hoverColor = lit and C.teal or nil,
        glow = math.max(glow, lock),
        glowColor = glow >= lock and C.hostile or shotCol,
        frameColor = off and E.alpha(C.dim, a) or E.alpha(shotCol, st.blink and a or 1),
        frameFill = gauge and progress or 0,
        frameSpread = spread + KICK * glow,
        frameThickness = (lead.firing or glow > 0.1 or lock > 0.1) and 2.8 or 2.2,
        frameTrough = gauge,
        icon = WeaponsPanel.icon(lead.classKey),
        iconColor = E.alpha(lead.firing and C.hostile or (off and C.text or shotCol), a),
        iconSize = iconD,
        key = WeaponsPanel.slotKey(slot),
        keyTextColor = off and C.sub or C.text,
        keyBorderColor = off and C.dim or shotCol,
        word = #status.guns > 1 and "x" .. #status.guns or nil,
        wordColor = off and C.sub or C.text,
        line = not st.quiet and st.word or nil,
        lineColor = st.color,
        readout = readout,
        readoutColor = lead.firing and C.text or (off and C.sub or shotCol),
        tooltip = not quiet and {
            key = "weapon:" .. tostring(status.group),
            title = WeaponsPanel.contents(status.guns),
            meta = st.word .. (order and ((st.targetJoin or " · ") .. order.name) or "")
                .. (status.ammo and string.format(" · %d left", status.ammo) or ""),
            metaColor = off and C.dim or shotCol,
            hints = {
                string.format("Click or %s: %s", WeaponsPanel.slotKey(slot),
                    order and "stop" or "fire at the selected target"),
                "Drag: move  ·  Shift-drag onto guns: fire together",
                "Right click: more",
            },
        } or nil,
    })
end

return WeaponsPanel
