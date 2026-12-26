--- The station menu's icons (tools/art/station_icons.py): flat, one colour,
--- each with a short movement that plays once when it is pointed at and
--- always runs out, so it ends at rest.
local Cache = require("Render.Cache")
local Motion = require("UI.HmGui.Components.Motion")
local Sheet = require("UI.HmGui.Views.Gameplay.StationTabs.StationIconSheet")

---@class (exact) StationIcon
---@field SECONDS number
---@field has fun(tab: string): boolean
---@field frame fun(key: string, on: boolean): integer
---@field draw fun(tab: string, size: number, color: Color, on: boolean, key: string)
local StationIcon = {}

--- How long an icon's movement takes.
StationIcon.SECONDS = 0.95

---@class (exact) StationIconPlay
---@field on boolean pointed at, the last time it was drawn
---@field since number|nil when it began to move (Motion's clock)

---@type table<string, StationIconPlay>
local plays = {}

---@param tab string
---@return boolean
function StationIcon.has(tab)
    return Sheet.rows[tab] ~= nil
end

--- The frame an icon is at (0 at rest). It starts when `on` comes on.
---@param key string which icon on the screen
---@param on boolean it is pointed at
---@return integer
function StationIcon.frame(key, on)
    local play = plays[key]
    if not play then
        play = { on = false }
        plays[key] = play
    end
    if on and not play.on and not play.since then play.since = Motion.now() end
    play.on = on
    if not play.since then return 0 end
    local frame = math.floor((Motion.now() - play.since) / StationIcon.SECONDS * Sheet.frames)
    if frame < 0 or frame >= Sheet.frames then
        play.since = nil
        return 0
    end
    return frame
end

--- Draw a tab's icon, `size` pixels square (its movement may reach a little
--- past that).
---@param tab string
---@param size number pixels
---@param color Color
---@param on boolean it is pointed at
---@param key string
function StationIcon.draw(tab, size, color, on, key)
    local frame = StationIcon.frame(key, on)
    Gui:beginStackContainer()
    Gui:setFixedSize(size, size)
    local row = Sheet.rows[tab]
    if row then
        local full = math.floor(size * Sheet.room + 0.5)
        local out = (size - full) / 2
        Gui:image(Cache.Texture(Sheet.texture, true))
        Gui:setImageSmooth(true)
        Gui:setImageUv(frame / Sheet.frames, row / Sheet.count, (frame + 1) / Sheet.frames, (row + 1) / Sheet.count)
        Gui:setImageColor(color)
        Gui:setFixedSize(full, full)
        Gui:setPosition(out, out)
    end
    Gui:endContainer()
end

return StationIcon
