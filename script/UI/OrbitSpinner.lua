local Cache = require("Render.Cache")

--- The orbit spinner: the busy cursor at any size. The slim teardrop
--- pointer leans up and left; a moon rises under its round base, the
--- orbit fades in round the base, and the moon goes round it, passing
--- behind the pointer.
---
--- The same shapes and timing as the busy cursor (Input/CursorManager.lua)
--- so the two look like one thing; the layers are drawn by
--- tools/cursors/make_cursors.js (res/tex2d/cursor/meridian_spinner_*).
--- Drawn immediately (Imm): call `draw` each frame inside a UI pass.
local OrbitSpinner = {}

local RISE = 0.12      -- seconds for the moon to rise
local FADE_IN = 0.12   -- then for the orbit to fade in
local TURN = 1.6       -- seconds a full orbit takes

-- The drawing, in the cursors' 32-unit frame: the pointer drawn down from
-- its tip at 0,0, scaled, leaned 30 degrees and moved so the tip is at 4,3
local SCALE = 1.08
local COS, SIN = math.cos(math.rad(30)), math.sin(math.rad(30))
local TIP_X, TIP_Y = 4, 3
local CENTRE = 18      -- the base's centre down the pointer's axis
local ORBIT = 8.5      -- the moon's orbit round it (it rests at the bottom)
local MOON_BOX = 6     -- the moon layer's width
-- The middle of the whole drawing, which `draw` puts at x, y
local MID_X, MID_Y = 13.5, 15.5

local white = Color(1, 1, 1, 1)

---@param name string
---@return Tex2D
local function layer(name)
    return Cache.Texture("cursor/meridian_spinner_" .. name, true)
end

---@param v number
---@return number
local function clamp01(v)
    return math.max(0, math.min(1, v))
end

--- Draw the spinner `t` seconds after it appeared (the moon rises first),
--- centred on x, y, `size` pixels across, at `alpha` (default 1).
---@param x number
---@param y number
---@param size number
---@param t number
---@param alpha number|nil
function OrbitSpinner.draw(x, y, size, t, alpha)
    alpha = alpha or 1
    if alpha <= 0 then return end
    local u = size / 32
    local left, top = x - MID_X * u, y - MID_Y * u

    local rise = clamp01(t / RISE)
    local ringIn = clamp01((t - RISE) / FADE_IN)
    local turn = (math.max(0, t - RISE - FADE_IN) / TURN) % 1

    -- The orbit
    if ringIn > 0 then
        white.a = alpha * ringIn
        Imm.Image(layer("ring"), Samplers.LinearMipClamp, left, top, size, size, 0, 0, 1, 1, white)
    end

    -- The moon, round the base from its resting place (under the pointer's
    -- body where they cross, so it goes behind)
    local a = turn * 2 * math.pi
    local mx, my = -ORBIT * math.sin(a), CENTRE + ORBIT * math.cos(a)
    local px = TIP_X + SCALE * (mx * COS + my * SIN)
    local py = TIP_Y + SCALE * (-mx * SIN + my * COS)
    local moon = MOON_BOX * SCALE * u * rise
    if moon > 0 then
        white.a = alpha
        Imm.Image(layer("moon"), Samplers.LinearMipClamp, left + px * u - moon / 2, top + py * u - moon / 2,
            moon, moon, 0, 0, 1, 1, white)
    end

    -- The pointer, over both
    white.a = alpha
    Imm.Image(layer("arrow"), Samplers.LinearMipClamp, left, top, size, size, 0, 0, 1, 1, white)
end

return OrbitSpinner
