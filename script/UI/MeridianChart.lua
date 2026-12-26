local DrawEx = require("UI.DrawEx")
local EdgeStyle = require("UI.HmGui.Styles.EdgeStyle")
local LandmarkData = require("Shared.Data.LandmarkData")
local Landmarks = require("Modules.Exploration.Managers.Landmarks")
local MapFrame = require("UI.MapFrame")
local Sfx = require("Shared.Audio.Sfx")
local UIMouse = require("Input.UIMouse")

--- The Meridian Log's chart, the third of the maps (MapFrame): a planisphere
--- on which every hidden place the player has found is a star, lying as its
--- system does in the galaxy. The meridian arm points at the one picked and
--- names it and its neighbours: the wheel swings it from star to star, a
--- click picks one, so the chart stays readable however many there are. The
--- picked one's constellation is drawn round its star. It starts blank and
--- never says that there are more, or how many. What was found there is
--- beside it (MeridianLogView).
---@class (exact) MeridianChart
---@field picked string|nil the place the arm points at
---@field PANEL_W number the page beside it, design pixels
---@field layout fun(points: MeridianChartPoint[]): table<string, MeridianChartSpot>
---@field place fun(w: number, h: number): MeridianChartFrame
---@field open fun()
---@field reset fun()
---@field step fun(game: Meridian, by: integer)
---@field updateInput fun(game: Meridian)
---@field draw fun(game: Meridian, w: number, h: number, dt: number)
local MeridianChart = { picked = nil, PANEL_W = 460 }

---@class (exact) MeridianChartPoint
---@field id string
---@field x number
---@field z number

---@class (exact) MeridianChartSpot
---@field x number -1..1 across the chart
---@field y number

---@class (exact) MeridianChartFrame
---@field x number the chart's middle, pixels
---@field y number
---@field r number its radius
---@field panelX number where the page beside it starts
---@field s number the interface's scale

---@class (exact) MeridianChartStar
---@field id string
---@field x number pixels
---@field y number
---@field angle number clockwise from the top, radians

-- How far from the arm a star may be and still be named, radians
local SWEEP = math.rad(20)
-- The stars keep inside this share of the chart's radius
local FIELD = 0.80
-- How close to a star the cursor picks it, design pixels
local PICK = 16
-- Seconds the arm takes to come round, about; and the constellation to draw
local SWING, SKETCH = 0.16, 0.5

local TEAL = { 0.25, 0.82, 0.75 }
local BRASS = { 0.50, 0.65, 0.71 }
local INK = { 0.89, 0.91, 0.93 }

-- The arm's angle, and when the picked one was picked (Engine seconds)
---@type number|nil
local arm = nil
local sketched = 0
---@type table<string, MeridianChartSpot>|nil
local spots = nil
---@type Galaxy|nil
local spotsOf = nil
---@type { x: number, y: number, size: number, a: number }[]
local dust = {}

---@param rgb number[]
---@param a number
---@return Color
local function ink(rgb, a)
    return Color(rgb[1], rgb[2], rgb[3], a)
end

---@param a number
---@return number the same angle, -pi..pi
local function wrapped(a)
    return (a + math.pi) % (2 * math.pi) - math.pi
end

--- Where each place goes: as its system lies in the galaxy, moved apart
--- where two would be on top of each other. (All of them, found or not, so
--- that a star never moves when another is found.)
---@param points MeridianChartPoint[]
---@return table<string, MeridianChartSpot>
function MeridianChart.layout(points)
    ---@type table<string, MeridianChartSpot>
    local out = {}
    local n = #points
    if n == 0 then return out end
    local mx, mz = 0, 0
    for _, p in ipairs(points) do mx, mz = mx + p.x / n, mz + p.z / n end
    local far = 1e-9
    for _, p in ipairs(points) do far = math.max(far, math.sqrt((p.x - mx) ^ 2 + (p.z - mz) ^ 2)) end
    ---@type MeridianChartSpot[]
    local at = {}
    for i, p in ipairs(points) do
        -- (a little turn each, so that two of one system part)
        at[i] = { x = (p.x - mx) / far + 0.02 * math.cos(i * 2.4), y = (p.z - mz) / far + 0.02 * math.sin(i * 2.4) }
        out[p.id] = at[i]
    end
    local gap = math.min(0.24, 1.25 / math.sqrt(n))
    for _ = 1, 200 do
        for i = 1, n do
            local a = assert(at[i])
            for j = i + 1, n do
                local b = assert(at[j])
                local dx, dy = b.x - a.x, b.y - a.y
                local d = math.sqrt(dx * dx + dy * dy)
                if d < gap then
                    local push = (gap - d) * 0.5 / math.max(d, 1e-6)
                    a.x, a.y, b.x, b.y = a.x - dx * push, a.y - dy * push, b.x + dx * push, b.y + dy * push
                end
            end
        end
        for i = 1, n do
            local a = assert(at[i])
            local d = math.sqrt(a.x * a.x + a.y * a.y)
            -- (off the very middle, where the arm turns)
            if d > 1 then a.x, a.y = a.x / d, a.y / d end
            if d < 0.12 then a.x, a.y = a.x + 0.02 * math.cos(i), a.y + 0.02 * math.sin(i) end
        end
    end
    return out
end

---@param game Meridian
---@return table<string, MeridianChartSpot>
local function spotsFor(game)
    local galaxy = game.galaxy
    if spots and spotsOf == galaxy then return spots end
    ---@type MeridianChartPoint[]
    local points = {}
    if galaxy then
        local systemOf = Landmarks.systems(game)
        for _, def in ipairs(LandmarkData.places()) do
            local system = galaxy.systems[systemOf[def.id] or 0]
            if system then points[#points + 1] = { id = def.id, x = system.position.x, z = system.position.z } end
        end
    end
    spots, spotsOf = MeridianChart.layout(points), galaxy
    return spots
end

--- Where the chart and the page beside it go in a window.
---@param w number
---@param h number
---@return MeridianChartFrame
function MeridianChart.place(w, h)
    local s = EdgeStyle.hudScale()
    local top, bottom = MapFrame.topBarHeight(s) + 26 * s, h - MapFrame.bottomBarHeight(s) - 14 * s
    local panel, between = MeridianChart.PANEL_W * s, 64 * s
    local r = math.max(120, math.min((bottom - top) / 2, (w - panel - between - 96 * s) / 2, 520 * s))
    local left = (w - 2 * r - between - panel) / 2
    return { x = left + r, y = (top + bottom) / 2, r = r, panelX = left + 2 * r + between, s = s }
end

--- The stars found so far, in the order they were found.
---@param game Meridian
---@param frame MeridianChartFrame
---@return MeridianChartStar[]
local function starsOf(game, frame)
    local at = spotsFor(game)
    ---@type MeridianChartStar[]
    local out = {}
    for _, find in ipairs(Landmarks.found) do
        local spot = at[find.id]
        if spot then
            out[#out + 1] = { id = find.id, x = frame.x + spot.x * frame.r * FIELD, y = frame.y + spot.y * frame.r * FIELD,
                angle = math.atan2(spot.x, -spot.y) }
        end
    end
    return out
end

---@param id string
local function pick(id)
    if MeridianChart.picked == id then return end
    MeridianChart.picked = id
    sketched = 0
    Sfx.play("ui_click", 0.5)
end

--- Opened: at the last place found.
function MeridianChart.open()
    local last = Landmarks.found[#Landmarks.found]
    MeridianChart.picked, sketched, arm = last and last.id, 0, nil
end

function MeridianChart.reset()
    MeridianChart.picked, spots, spotsOf, arm = nil, nil, nil, nil
end

--- Swing the arm to the next star round the chart, or the one before.
---@param game Meridian
---@param by integer 1 clockwise, -1 back
function MeridianChart.step(game, by)
    local stars = starsOf(game, { x = 0, y = 0, r = 1, panelX = 0, s = 1 })
    if #stars == 0 then return end
    table.sort(stars,
        ---@param a MeridianChartStar
        ---@param b MeridianChartStar
        ---@return boolean before
        function(a, b)
            if a.angle ~= b.angle then return a.angle < b.angle end
            return a.id < b.id
        end)
    local now = 1
    for i, star in ipairs(stars) do
        if star.id == MeridianChart.picked then now = i end
    end
    pick(assert(stars[(now - 1 + by) % #stars + 1]).id)
end

--- The star under the cursor.
---@param stars MeridianChartStar[]
---@param frame MeridianChartFrame
---@return MeridianChartStar|nil
local function hovered(stars, frame)
    if UIMouse.overPanel then return nil end
    local m = Input:mouse():position()
    ---@type MeridianChartStar|nil
    local best = nil
    local reach = PICK * frame.s
    for _, star in ipairs(stars) do
        local d = math.sqrt((star.x - m.x) ^ 2 + (star.y - m.y) ^ 2)
        if d < reach then best, reach = star, d end
    end
    return best
end

---@param game Meridian
function MeridianChart.updateInput(game)
    local wheel = Input:mouse():scroll().y
    if math.abs(wheel) > 0.01 and not UIMouse.overPanel then MeridianChart.step(game, wheel < 0 and 1 or -1) end
    if Input:mouse():isPressed(MouseControl.Left) then
        local frame = MeridianChart.place(Window:width(), Window:height())
        local star = hovered(starsOf(game, frame), frame)
        if star then pick(star.id) end
    end
end

------------------------------------------------------------------------------

---@param x number
---@param y number
---@param r number
---@param color Color
---@param width number
---@param dashed? boolean
local function circle(x, y, r, color, width, dashed)
    local n = math.max(48, math.floor(r * 0.5))
    ---@type number, number
    local px, py = x, y - r
    for i = 1, n do
        local a = i / n * 2 * math.pi
        local qx, qy = x + math.sin(a) * r, y - math.cos(a) * r
        if not dashed or i % 2 == 0 then DrawEx.SimpleLine(px, py, qx, qy, color, width) end
        px, py = qx, qy
    end
end

--- The instrument itself: its rings, its scale of degrees and its lines.
---@param f MeridianChartFrame
local function drawDisc(f)
    local x, y, r, s = f.x, f.y, f.r, f.s
    local rim = r - 37 * s
    -- (a dark plate under it: a fan of thin triangles)
    for i = 0, 63 do
        local a, b = i / 64 * 2 * math.pi, (i + 1) / 64 * 2 * math.pi
        DrawEx.SimpleTri(x, y, x + math.sin(a) * r, y - math.cos(a) * r, x + math.sin(b) * r, y - math.cos(b) * r,
            Color(0.035, 0.065, 0.09, 0.85))
    end
    circle(x, y, r, ink(BRASS, 0.95), 1.5 * s)
    circle(x, y, r - 8 * s, ink(BRASS, 0.35), 1)
    circle(x, y, rim, ink(BRASS, 0.75), 1.2 * s)
    for _, k in ipairs({ 0.22, 0.45, 0.68 }) do circle(x, y, r * k, ink(BRASS, 0.24), 1) end
    circle(x + r * 0.11, y - r * 0.12, r * 0.6, ink(BRASS, 0.38), 1, true)
    for deg = 0, 358, 2 do
        local a = math.rad(deg)
        local long = deg % 30 == 0 and 37 or deg % 10 == 0 and 15 or 8
        local c, d = math.sin(a), -math.cos(a)
        DrawEx.SimpleLine(x + c * r, y + d * r, x + c * (r - long * s), y + d * (r - long * s),
            ink(BRASS, deg % 10 == 0 and 0.8 or 0.4), 1)
    end
    local size = EdgeStyle.screenFontSize(EdgeStyle.type.mono, s)
    for deg = 0, 330, 30 do
        local a = math.rad(deg)
        local c, d = math.sin(a), -math.cos(a)
        DrawEx.SimpleLine(x + c * r * 0.1, y + d * r * 0.1, x + c * rim, y + d * rim, ink(BRASS, 0.18), 1)
        local ta = a + 18 * s / r
        local tx, ty = x + math.sin(ta) * (r - 22.5 * s), y - math.cos(ta) * (r - 22.5 * s)
        DrawEx.TextAlpha('FiraMono', string.format("%03d", deg), size, tx - 30, ty - 10, 60, 20, 0.62, 0.68, 0.73, 1, 0.5, 0.5)
    end
end

---@param f MeridianChartFrame
---@param a number its angle
local function drawArm(f, a)
    local rim = f.r - 37 * f.s
    local x, y = f.x, f.y
    -- What it names lies in its light
    for i = -8, 7 do
        local p, q = a + SWEEP * i / 8, a + SWEEP * (i + 1) / 8
        DrawEx.SimpleTri(x, y, x + math.sin(p) * rim, y - math.cos(p) * rim, x + math.sin(q) * rim, y - math.cos(q) * rim,
            ink(TEAL, 0.085))
    end
    local c, d = math.sin(a), -math.cos(a)
    local tip = f.r + 9 * f.s
    DrawEx.SimpleLine(x - c * f.r * 0.2, y - d * f.r * 0.2, x + c * tip, y + d * tip, ink(TEAL, 1), 1.6 * f.s)
    local nx, ny, long, wide = -d, c, 13 * f.s, 6 * f.s
    DrawEx.SimpleTri(x + c * tip + nx * wide, y + d * tip + ny * wide, x + c * tip - nx * wide, y + d * tip - ny * wide,
        x + c * (tip + long), y + d * (tip + long), ink(TEAL, 1))
    DrawEx.Circle(x, y, 5 * f.s, ink(TEAL, 1))
end

--- A bright dot in its own glow.
---@param x number
---@param y number
---@param s number
---@param a number
local function drawStar(x, y, s, a)
    DrawEx.PointGlow(x, y, 9 * s, ink(INK, 0.55 * a))
    DrawEx.Circle(x, y, 2.6 * s, ink(INK, a))
end

--- The picked place's constellation round its star, drawn in as it is
--- picked. Gives back the box it fills.
---@param figure number[][]
---@param x number
---@param y number
---@param s number
---@param done number 0..1
---@return number left, number top, number right, number bottom
local function drawFigure(figure, x, y, s, done)
    local k = s
    local l, t, r, b = x, y, x, y
    for _, line in ipairs(figure) do
        for i = 1, #line - 3, 2 do
            local x1, y1 = x + (line[i] or 0) * k, y + (line[i + 1] or 0) * k
            local x2, y2 = x + (line[i + 2] or 0) * k, y + (line[i + 3] or 0) * k
            DrawEx.SimpleLine(x1, y1, x1 + (x2 - x1) * done, y1 + (y2 - y1) * done, ink(INK, 0.9), 1.4 * s)
        end
        for i = 1, #line - 1, 2 do
            local px, py = x + (line[i] or 0) * k, y + (line[i + 1] or 0) * k
            DrawEx.Circle(px, py, (1.1 + 0.3 * (i % 3)) * s, ink(INK, math.min(1, done * 2)))
            l, t, r, b = math.min(l, px), math.min(t, py), math.max(r, px), math.max(b, py)
        end
    end
    return l, t, r, b
end

---@param game Meridian
---@param w number
---@param h number
---@param dt number
function MeridianChart.draw(game, w, h, dt)
    local f = MeridianChart.place(w, h)
    local s = f.s
    DrawEx.SimpleRect(0, 0, w, h, Color(0.024, 0.031, 0.047, 1))
    if #dust == 0 then
        local rng = RNG.Create(90417)
        for i = 1, 260 do
            dust[i] = { x = rng:getUniform(), y = rng:getUniform(), size = rng:getUniformRange(1, 2.2), a = rng:getUniformRange(0.12, 0.5) }
        end
    end
    for _, d in ipairs(dust) do DrawEx.SimpleRect(d.x * w, d.y * h, d.size, d.size, Color(0.81, 0.88, 0.92, d.a)) end
    drawDisc(f)

    local stars = starsOf(game, f)
    ---@type integer|nil
    local at = nil
    for i, star in ipairs(stars) do
        if star.id == MeridianChart.picked then at = i end
    end
    if not at and #stars > 0 then
        at = #stars
        MeridianChart.picked = assert(stars[at]).id
    end
    local chosen = at and stars[at]
    if not at or not chosen then return end

    -- The arm comes round the short way
    local now = arm or chosen.angle
    now = now + wrapped(chosen.angle - now) * (1 - math.exp(-math.min(0.1, dt) / SWING))
    arm = now
    drawArm(f, now)

    -- The way the player came: a few steps either side of the picked one
    for i = math.max(2, at - 2), math.min(#stars, at + 3) do
        local a, b = assert(stars[i - 1]), assert(stars[i])
        local off = math.min(math.abs(i - at), math.abs(i - 1 - at))
        local shown = off == 0 and 0.55 or off == 1 and 0.24 or 0.1
        DrawEx.SimpleLine(a.x, a.y, b.x, b.y, ink(INK, shown), 1)
    end

    sketched = math.min(1, sketched + math.min(0.1, dt) / SKETCH)
    local def = LandmarkData.byId(chosen.id)
    ---@type { l: number, t: number, r: number, b: number }[]
    local taken = {}
    local pad = 6 * s
    local l, t, r, b = drawFigure(def and def.figure or {}, chosen.x, chosen.y, s, sketched)
    taken[1] = { l = l - pad, t = t - pad, r = r + pad, b = b + pad }

    ---@param x1 number
    ---@param y1 number
    ---@param x2 number
    ---@param y2 number
    ---@return boolean
    local function free(x1, y1, x2, y2)
        for _, box in ipairs(taken) do
            if x1 < box.r and x2 > box.l and y1 < box.b and y2 > box.t then return false end
        end
        return true
    end
    for i, star in ipairs(stars) do
        -- (a star behind the constellation is dimmer)
        local clear = i == at or free(star.x, star.y, star.x, star.y)
        drawStar(star.x, star.y, s, clear and 1 or 0.3)
        if i ~= at then taken[#taken + 1] = { l = star.x - 7 * s, t = star.y - 7 * s, r = star.x + 7 * s, b = star.y + 7 * s } end
    end

    -- The names: the picked one's under its constellation, then the one under
    -- the cursor, then the others in the arm's light, nearest it first
    local size = EdgeStyle.screenFontSize(EdgeStyle.type.body, s)
    local font = Cache.Font('Roboto', size)
    local high = size + 6
    ---@param name string
    ---@param x number
    ---@param y number the text's middle
    ---@param wide number
    ---@param bright number
    local function write(name, x, y, wide, bright)
        DrawEx.SimpleRect(x - 3, y - high / 2, wide + 6, high, Color(0.03, 0.055, 0.08, 0.72))
        DrawEx.TextAlpha('Roboto', name, size, x, y - high / 2, wide + 4, high, bright, bright * 1.01, bright * 1.02, 1, 0, 0.5)
        taken[#taken + 1] = { l = x - 4, t = y - high / 2, r = x + wide + 4, b = y + high / 2 }
    end
    if def then
        local wide = font:getSize(def.name).z
        write(def.name, (l + r) / 2 - wide / 2, b + high * 0.5 + 8 * s, wide, 0.97)
    end
    local over = hovered(stars, f)
    ---@type MeridianChartStar[]
    local named = {}
    for i, star in ipairs(stars) do
        if i ~= at and (star == over or math.abs(wrapped(star.angle - now)) < SWEEP) then named[#named + 1] = star end
    end
    table.sort(named,
        ---@param p MeridianChartStar
        ---@param q MeridianChartStar
        ---@return boolean before
        function(p, q)
            if (p == over) ~= (q == over) then return p == over end
            local dp, dq = math.abs(wrapped(p.angle - chosen.angle)), math.abs(wrapped(q.angle - chosen.angle))
            if dp ~= dq then return dp < dq end
            return p.id < q.id
        end)
    for _, star in ipairs(named) do
        local other = LandmarkData.byId(star.id)
        if other then
            local wide = font:getSize(other.name).z
            local side = 13 * s
            for _, try in ipairs({ { star.x + side, star.y }, { star.x - side - wide, star.y },
                                   { star.x - wide / 2, star.y + high }, { star.x - wide / 2, star.y - high } }) do
                local x, y = try[1] or 0, try[2] or 0
                if star == over or free(x - 3, y - high / 2, x + wide + 3, y + high / 2) then
                    write(other.name, x, y, wide, star == over and 0.97 or 0.76)
                    break
                end
            end
        end
    end
end

return MeridianChart
