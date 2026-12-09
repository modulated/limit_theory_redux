-- The weapon bar, bottom centre above the action bar: one slot per gun in
-- the ship's mounts (Meridian:weaponMounts), each showing
--   * the weapon, and its mount size
--   * what it is doing: firing (the slot flashes with each shot), reloading,
--     ready, aiming, no sight, out of range, no target, holding fire
--   * the reload, as a bar filling along the bottom, and the seconds left
--   * what it is shooting at
-- Looked at, not clicked: the mouse passes through it.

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
    ["no target"]    = { label = "No target",    color = C.dim },
    ["holding"]      = { label = "Holding",      color = C.dim },
}

local WIDTH = 104 -- a slot, HUD pixels at 1080p
local HEIGHT = 52
local GAP = 2
local ABOVE = 22 + 44 + 10 -- clear of the action bar (its padding and slots)

---@param s string
---@param n integer
---@return string
local function clip(s, n)
    if #s <= n then return s end
    return s:sub(1, n - 1) .. "."
end

local function drawSlot(info)
    local st = STATE[info.state] or STATE["no target"]
    Gui:beginStackContainer()
    Gui:setFixedSize(WIDTH, HEIGHT)
    -- A shot lights the slot, fading out after it
    local glow = info.glow or 0
    Gui:setBackgroundColor(glow > 0 and Color(0.94, 0.54, 0.29, 0.14 * glow) or C.none)

    Gui:beginVerticalContainer()
    Gui:setAlignment(AlignHorizontal.Stretch, AlignVertical.Stretch)
    Gui:setPadding(6, 4)
    Gui:setSpacing(2)
    -- The weapon, with its size
    Gui:beginHorizontalContainer()
    Gui:setChildrenAlignment(AlignHorizontal.Left, AlignVertical.Center)
    Gui:setSpacing(4)
    Gui:text(clip(info.name or "weapon", 14), E.font(12, "medium"), C.text)
    if info.size then Gui:text(tostring(info.size):upper(), E.mono(9), C.dim) end
    Gui:endContainer()
    -- What it is doing
    E.label(st.label, st.color, 9)
    -- Range band and hit chance (with a target), else the weapon's class
    if info.rangeBand and info.hitPct then
        local bandCol = info.rangeBand == "OPTIMAL" and C.teal
            or (info.rangeBand == "FALLOFF" and C.gold or C.hostile)
        local tag = info.rangeBand == "OPTIMAL" and "OPT" or (info.rangeBand == "FALLOFF" and "FALL" or "OUT")
        Gui:text(string.format("%s %d%%", tag, info.hitPct), E.mono(10), bandCol)
    else
        Gui:text(info.classLabel or (info.target and clip(info.target, 16)) or "-", E.font(10), C.dim)
    end
    Gui:endContainer()

    -- The reload, a line along the foot, and the seconds left
    Gui:beginStackContainer()
    Gui:setFixedSize(WIDTH - 8, 2)
    Gui:setAlignment(AlignHorizontal.Center, AlignVertical.Bottom)
    Gui:setBackgroundColor(C.track)
    Gui:beginStackContainer()
    Gui:setFixedSize(math.max(1, math.floor((WIDTH - 8) * (info.progress or 1))), 2)
    Gui:setAlignment(AlignHorizontal.Left, AlignVertical.Center)
    Gui:setBackgroundColor(st.color)
    Gui:endContainer()
    Gui:endContainer()
    if info.state == "reloading" and (info.remaining or 0) > 0.1 then
        Gui:text(string.format("%.1fs", info.remaining), E.mono(10), C.sub)
        Gui:setAlignment(AlignHorizontal.Right, AlignVertical.Top)
        Gui:setMargin(6, 4)
    end
    Gui:endContainer()
end

function WeaponsPanel.render()
    local game = Meridian
    if not (game and game.playerShip and game.weaponMounts and game.isTravelGame and game:isTravelGame())
        or game.docked or game.hudHidden or (game.mapMode or 0) ~= 0 or game.pauseMenuOpen then
        return
    end
    local mounts = game:weaponMounts()
    if #mounts == 0 then return end

    Gui:beginStackContainer()
    Gui:setScale(E.hudScale())
    Gui:setAlignment(AlignHorizontal.Stretch, AlignVertical.Stretch)
    Gui:setChildrenAlignment(AlignHorizontal.Center, AlignVertical.Bottom)
    Gui:setPadding(0, ABOVE)
    Gui:beginHorizontalContainer()
    Gui:setSpacing(GAP)
    for _, info in ipairs(mounts) do drawSlot(info) end
    Gui:endContainer()
    Gui:endContainer()
end

return WeaponsPanel
