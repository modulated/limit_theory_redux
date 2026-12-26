--- Where the text beside each marker in the view goes, kept steady from frame
--- to frame. Text looks for a free place beside its icon: level with it, or a
--- line or two up or down. Once it has one it keeps it, and:
---
---   it moves only when something has been in the way for a moment (`DWELL`),
---     so what flies past in front does not push it about;
---   it goes back to a better place only once that has been free for a while
---     (`RETURN`);
---   it slides to its new place, and fades in and out, never jumping.
---
--- Always relative to its icon, so it keeps up with a thing however fast
--- that crosses the view.
---
---     slots:begin(dt)                         -- once a frame
---     local x, y, alpha = slots:place(key, spot, occupied, true)
---@class (exact) LabelSlots
---@field private states table<WorldLabel|string, LabelSlotState>
---@field private frame integer
---@field private dt number
---@field __index LabelSlots
---@field new fun(offsets: number[]): LabelSlots
---@field offsets number[] the places to try, in order: how far down from the icon, 1080p pixels
local LabelSlots = {}
LabelSlots.__index = LabelSlots

--- One label's place.
---@class (exact) LabelSlotState
---@field frame integer the last frame it was asked for
---@field side integer 1 right of its icon, -1 left of it
---@field slot integer|nil its place among the offsets; nil: no room, or not wanted
---@field ox number where it is drawn now, from the icon
---@field oy number
---@field alpha number
---@field wait number seconds its place has been taken, or (without one) free
---@field better number seconds a better place has been free

--- What a label needs, window pixels.
---@class (exact) LabelSpot
---@field px number the icon
---@field py number
---@field width number the text's
---@field height number the text's, up from and down to its edges
---@field lift number how far of that is above the line's middle
---@field clearance number from the icon's middle to the text
---@field scale number
---@field screenW number
---@field screenH number
---@field force boolean shown even with no room

local DWELL = 0.25      -- seconds something must be in the way before it moves
local RETURN = 0.8      -- seconds a better place must be free before it goes back
local FADE = 0.18       -- seconds to fade in or out
local SLIDE = 12        -- how fast it slides (per second, eased)
local PAD_X = 5
local EDGE = 8          -- kept off the screen's sides
local SIDE_SPARE = 40   -- room beyond that before it goes back to the right

---@param occupied number[][]
---@param x1 number
---@param y1 number
---@param x2 number
---@param y2 number
---@return boolean
local function free(occupied, x1, y1, x2, y2)
    for i = 1, #occupied do
        local r = occupied[i]
        if x1 < r[3] and x2 > r[1] and y1 < r[4] and y2 > r[2] then return false end
    end
    return true
end

--- The room a text takes, moved by `oy` from its icon's line.
---@param spot LabelSpot
---@param ox number
---@param oy number
---@return number x1, number y1, number x2, number y2
local function boxOf(spot, ox, oy)
    local x, y = spot.px + ox, spot.py + oy * spot.scale - spot.lift
    return x - PAD_X, y, x + spot.width + PAD_X, y + spot.height
end

---@param occupied number[][]
---@param spot LabelSpot
---@param ox number
---@param oy number
---@return boolean
local function fits(occupied, spot, ox, oy)
    local x1, y1, x2, y2 = boxOf(spot, ox, oy)
    return y1 >= 4 and y2 <= spot.screenH - 4 and free(occupied, x1, y1, x2, y2)
end

---@param offsets number[]
---@return LabelSlots
function LabelSlots.new(offsets)
    return setmetatable({ states = {}, frame = 0, dt = 0, offsets = offsets }, LabelSlots)
end

--- A new frame. What was not asked for in the last one is forgotten: it
--- fades in afresh.
---@param dt number seconds since the last
function LabelSlots:begin(dt)
    for key, st in pairs(self.states) do
        if st.frame < self.frame then self.states[key] = nil end
    end
    self.frame = self.frame + 1
    self.dt = math.max(0, math.min(0.1, dt))
end

--- Place one label's text, and take its room in `occupied`.
---@param key WorldLabel|string whose it is
---@param spot LabelSpot
---@param occupied number[][] what is taken: { x0, y0, x1, y1 } each
---@param wanted boolean whether its text is to show
---@return number|nil x its left edge, nil when there is nothing to draw
---@return number y the line's middle
---@return number alpha
---@return number[]|nil box the room it took
function LabelSlots:place(key, spot, occupied, wanted)
    local st = self.states[key]
    if not st and not wanted then return nil, 0, 0, nil end
    local dt, s = self.dt, spot.scale
    local fresh = st == nil
    if not st then
        ---@type LabelSlotState
        st = { frame = self.frame, side = 1, ox = 0, oy = 0, alpha = 0, wait = 0, better = 0 }
        self.states[key] = st
    end
    st.frame = self.frame

    -- Right of the icon; left of it near the right edge
    local right = spot.px + spot.clearance + spot.width
    if right > spot.screenW - EDGE then
        st.side = -1
    elseif fresh or right <= spot.screenW - EDGE - SIDE_SPARE * s then
        st.side = 1
    end
    local ox = st.side == 1 and spot.clearance or -spot.clearance - spot.width

    if not wanted then
        st.slot, st.wait, st.better = nil, 0, 0
    else
        ---@type integer|nil
        local best = nil
        for i = 1, #self.offsets do
            if fits(occupied, spot, ox, self.offsets[i]) then
                best = i
                break
            end
        end
        if not best and spot.force then best = 1 end
        local slot = st.slot
        if not slot then
            -- No place yet: at once when it is new, else once there is room to stay
            st.wait = best and st.wait + dt or 0
            if best and (fresh or st.wait >= DWELL or spot.force) then
                st.slot, st.wait, st.better = best, 0, 0
                if st.alpha <= 0 then st.ox, st.oy = ox, self.offsets[best] * s end
            end
        elseif best == slot or fits(occupied, spot, ox, self.offsets[slot]) then
            st.wait = 0
            st.better = (best and best < slot) and st.better + dt or 0
            if best and st.better >= RETURN then st.slot, st.better = best, 0 end
        else
            st.better = 0
            st.wait = st.wait + dt
            if st.wait >= DWELL then st.slot, st.wait = best, 0 end
        end
    end

    local slot = st.slot
    local step = dt / FADE
    st.alpha = slot and math.min(1, st.alpha + step) or math.max(0, st.alpha - step)
    local ease = 1 - math.exp(-SLIDE * dt)
    st.ox = st.ox + (ox - st.ox) * ease
    if slot then st.oy = st.oy + (self.offsets[slot] * s - st.oy) * ease end

    ---@type number[]|nil
    local box = nil
    if slot then
        local x1, y1, x2, y2 = boxOf(spot, ox, self.offsets[slot])
        box = { x1, y1, x2, y2 }
        occupied[#occupied + 1] = box
    end
    if st.alpha <= 0 and not slot then return nil, 0, 0, box end
    return spot.px + st.ox, spot.py + st.oy, st.alpha, box
end

return LabelSlots
