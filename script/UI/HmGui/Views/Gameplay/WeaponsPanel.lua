-- The guns, in the action bar's row (ActionBarPanel draws them after its
-- slots, in their look): one slot per gun in the ship's mounts
-- (Meridian:weaponMounts), each showing
--   * over its name, what it is doing in that state's colour (firing,
--     reloading, ready, aiming, no sight, out of range, no target, holding
--     fire), or with a target in range its band and hit chance
--   * the gun's name
--   * the reload, as a line filling along its foot, and the seconds left
-- A shot lights the slot. Looked at, not clicked: the mouse passes through.

local WeaponsPanel = {}

local E = require("UI.HmGui.Styles.EdgeStyle")
local C = E.color

-- Each state's label and colour (the label, the reload line)
local STATE = {
    ["firing"]       = { label = "Firing",       color = C.hostile },
    ["reloading"]    = { label = "Reloading",    color = C.sub },
    ["ready"]        = { label = "Ready",        color = C.teal },
    ["aiming"]       = { label = "Aiming",       color = C.gold },
    ["no sight"]     = { label = "No sight",     color = C.hostile },
    ["out of range"] = { label = "Out of range", color = C.hostile },
    ["no target"]    = { label = "No target",    color = C.sub },
    ["holding"]      = { label = "Holding",      color = C.sub },
}

---@param s string
---@param n integer
---@return string
local function clip(s, n)
    if #s <= n then return s end
    return s:sub(1, n - 1) .. "."
end

--- The guns to show now, or nil (none, or no flight HUD).
---@return table[]|nil
function WeaponsPanel.mounts()
    local game = Meridian
    if not (game and game.playerShip and game.weaponMounts) then return nil end
    local mounts = game:weaponMounts()
    return #mounts > 0 and mounts or nil
end

--- One gun's slot, `w` x `h` HUD pixels.
---@param info table a Meridian:weaponMounts entry
---@param w number
---@param h number
function WeaponsPanel.drawSlot(info, w, h)
    local st = STATE[info.state] or STATE["no target"]
    Gui:beginStackContainer()
    Gui:setFixedSize(w, h)
    local glow = info.glow or 0
    Gui:setBackgroundColor(glow > 0 and Color(0.94, 0.54, 0.29, 0.16 * glow) or C.none)

    Gui:beginVerticalContainer()
    Gui:setAlignment(AlignHorizontal.Center, AlignVertical.Top)
    Gui:setChildrenAlignment(AlignHorizontal.Center, AlignVertical.Top)
    Gui:setPaddingTop(6)
    Gui:setSpacing(4)
    if info.rangeBand and info.hitPct then
        local bandCol = info.rangeBand == "OPTIMAL" and C.teal
            or (info.rangeBand == "FALLOFF" and C.gold or C.hostile)
        local tag = info.rangeBand == "OPTIMAL" and "OPT" or (info.rangeBand == "FALLOFF" and "FALL" or "OUT")
        Gui:text(string.format("%s %d%%", tag, info.hitPct), E.mono(10, true), bandCol)
    elseif info.state == "reloading" and (info.remaining or 0) > 0.1 then
        Gui:text(string.format("%.1fs", info.remaining), E.mono(10, true), C.sub)
    else
        Gui:text(string.upper(st.label), E.font(10, "medium"), st.color)
    end
    Gui:text(clip(info.name or "Gun", 13), E.font(12, "medium"), C.text)
    Gui:endContainer()

    -- The reload, a line along the foot in the state's colour
    Gui:beginStackContainer()
    Gui:setFixedSize(w - 8, 2)
    Gui:setAlignment(AlignHorizontal.Center, AlignVertical.Bottom)
    Gui:setBackgroundColor(C.edge)
    Gui:beginStackContainer()
    Gui:setFixedSize(math.max(1, math.floor((w - 8) * (info.progress or 1))), 2)
    Gui:setAlignment(AlignHorizontal.Left, AlignVertical.Center)
    Gui:setBackgroundColor(st.color)
    Gui:endContainer()
    Gui:endContainer()
    Gui:endContainer()
end

return WeaponsPanel
