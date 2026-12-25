local DrawEx = require("UI.DrawEx")
local EdgeStyle = require("UI.HmGui.Styles.EdgeStyle")
local OrbitSpinner = require("UI.OrbitSpinner")
local PoiIcons = require("UI.PoiIcons")
local ControlsHelp = require("Input.ControlsHelp")
local Cache = require("Render.Cache")

--- The loading screens: starting a new game, loading a save, jumping between
--- systems.
---
--- A screen is shown first (`show`) and held for a moment (`ready` says when
--- the work may start: it never just flashes); the game then builds behind
--- it, and `finish` fades it out over the new scene. It is drawn over
--- everything, menu or game (`draw`), and timed in real time, not the game's.
---
--- The build runs a stage a frame (Meridian:runBuild, a coroutine):
--- each stage says what it is and how far along the whole that is
--- (`stage`), which hands the frame back, so the screen keeps moving and the
--- bar follows the real work. It eases toward the stage reached and creeps
--- on within a long one, never standing still; done, it fills and fades.
---
--- What it shows: a starfield (streaking outward, a jump's warp, when
--- jumping) and a tip. Launching a pilot (a first launch or a relaunch) puts
--- a pilot card at the left -- the pilot's name, a few facts, the steps and
--- a bar -- beside a star system forming step by step, the pilot's ship
--- marker arriving last. The rest (the game starting, a jump) show the title
--- and a subtitle in the destination's colour under the orbit spinner
--- (UI/OrbitSpinner.lua, the busy cursor's moon and orbit), over a progress
--- bar with what is being done.
---@class (exact) LoadingScreenCurrent
---@field kind string "new", "load", "start" or "jump"
---@field title string
---@field kicker string|nil
---@field subtitle string|nil
---@field facts string[]|nil
---@field from string|nil
---@field color number[]
---@field minTime number
---@field fadeIn number
---@field steps string[]
---@field tip string
---@field shown TimeStamp
---@field built TimeStamp|nil the work is done: it fades once the view runs smoothly
---@field steady integer smooth frames in a row since then
---@field finished TimeStamp|nil it is fading out since
---@field target number how far the work is (0..1), from `stage` / `tick`
---@field stageAt number when that stage began (seconds since shown)
---@field stageLabel string|nil
---@field share number the bar as drawn, easing toward the target
---@field drawnAt number

---@class (exact) LoadingScreen
---@field current LoadingScreenCurrent|nil
---@field inTask boolean
---@field resetSlice fun()
---@field show fun(args: { kind: string, title: string, kicker?: string, subtitle?: string, note?: string, from?: string, color?: number[], minTime?: number, steps?: string[], fadeIn?: number, facts?: string[] })
---@field yieldFrame fun()
---@field stage fun(label: string, progress: number)
---@field tick fun(progress?: number, label?: string)
---@field ready fun(): boolean
---@field finish fun()
---@field active fun(): boolean
---@field draw fun()
local LoadingScreen = {
    ---@type LoadingScreenCurrent|nil
    current = nil,
}

local FONT = "Roboto"
local FONT_LIGHT = "RobotoLight"
local FONT_LABEL = "RobotoMedium"
local TEAL = { 0.25, 0.82, 0.75 }
local TEXT = EdgeStyle.color.text
local DIM = EdgeStyle.color.dim
local DISABLED = EdgeStyle.color.disabled
local MIN_PX = EdgeStyle.MIN_EFFECTIVE_PX
local FADE = 0.7
local STEADY_FRAME, STEADY_FRAMES, SETTLE_MOST = 0.04, 4, 0.8

---@param designPx number
---@param sc number
---@return integer
local function scaledPx(designPx, sc)
    return math.max(MIN_PX, math.floor(designPx * sc + 0.5))
end

local TIPS = {
    "Ships too far off to identify show as signatures: louder ships are heard from further away.",
    "A jump drive (a capital's C-class module) reaches systems with no gate between them. It burns a Void Ember each jump.",
    "Modules come in S, M, L and C classes: a hull takes its own class and smaller.",
    "Press {key:General.Overview|R} for the overview; right-click a row for what you can do with it.",
    "The factory's recipes list what your storage can make first.",
    "Stations in other systems keep trading while you are away: their prices move.",
    "Pirates lie in wait among the rocks of asteroid fields, where they are hard to hear.",
    "Bounty boards at stations post named pirates: their signatures show wherever they are.",
    "Hold the right mouse button to look around without turning the ship.",
    "Warp speed drops out on its own before a planet, moon or star; the autopilot flies around them.",
    "Drag one action bar slot onto another to swap them.",
    "Outposts can be guarded by drones or hired mercenaries.",
    "{key:App.Escape|Escape} closes what is open first; pressed again, it opens the menu.",
    "A bigger ship holds more targets, and its guns spread over them.",
    "Bounty vouchers are lost with your ship. Cash them in at any lawful station.",
    "A wounded bounty target may flee through a gate. Follow it and you get more time.",
    "Cloaking hides contraband from security scans.",
    "Contracts and bounties earn rank with a realm or clan. Each rank brings a piece of its own gear.",
}

--- A small fixed starfield: { x, y (-1..1 about the centre), b (brightness), s (speed) }.
---@type { a: number, dx: number, dy: number, r: number, b: number, s: number }[]|nil
local stars = nil
---@return { a: number, dx: number, dy: number, r: number, b: number, s: number }[]
local function starfield()
    if stars then return stars end
    stars = {}
    local seed = 12345
    ---@return number
    local function rnd()
        seed = (seed * 48271) % 2147483647
        return seed / 2147483647
    end
    for i = 1, 260 do
        local a = rnd() * math.pi * 2
        stars[i] = {
            a = a,
            dx = math.cos(a),
            dy = math.sin(a),
            r = rnd(),
            b = 0.25 + 0.75 * rnd() ^ 2,
            s = 0.4 + rnd(),
        }
    end
    return stars
end

---@return number seconds since a timestamp
---@param stamp TimeStamp|nil
local function since(stamp)
    return stamp and stamp:getElapsed() or 0
end

-- Max synchronous build work per frame (seconds) before handing control back
-- to the main loop so the loading screen keeps animating at ~60 FPS.
local SLICE_BUDGET = 0.008
local sliceStart = nil

--- Reset the per-frame cooperative build time slice (called by Meridian:stepBuild).
function LoadingScreen.resetSlice()
    sliceStart = TimeStamp.Now()
end

--- Show a loading screen.
--- `kicker` is the small line over the title ("Jumping to"); `from` the
--- system left behind (a jump); `note` a line at the foot in place of a tip.
--- `fadeIn`: seconds it takes to come up over the view (0: at once).
--- `facts`: short lines under the pilot's name, on a launch ("new", "load").
---@param args { kind: string, title: string, kicker: string|nil, subtitle: string|nil, note: string|nil, from: string|nil, color: number[]|nil, minTime: number|nil, steps: string[]|nil, fadeIn: number|nil, facts: string[]|nil }
function LoadingScreen.show(args)
    local tipIndex = math.floor((os.time() + #(args.title or "")) % #TIPS) + 1
    LoadingScreen.current = {
        kind = args.kind or "load",
        title = args.title or "Loading",
        kicker = args.kicker,
        subtitle = args.subtitle,
        facts = args.facts,
        from = args.from,
        color = args.color or { 0.6, 0.9, 1.0 },
        minTime = args.minTime or 1.2,
        fadeIn = args.fadeIn or 0,
        steps = args.steps or { "Preparing" },
        tip = ControlsHelp.formatText(args.note or TIPS[tipIndex]),
        shown = TimeStamp.Now(),
        built = nil,
        steady = 0,
        finished = nil,
        target = 0.08,      -- how far the work is (0..1), from `stage` / `tick`
        stageAt = 0,        -- when that stage began (seconds since shown)
        stageLabel = nil,
        share = 0,          -- the bar as drawn, easing toward the target
        drawnAt = 0,
    }
    sliceStart = TimeStamp.Now()
end

--- True while a build is running a stage at a time (set by the runner).
LoadingScreen.inTask = false

--- Hand the frame back now, inside a running build (a no-op elsewhere): a
--- cube map being made calls this between its slices (`TexGen.pause`, set
--- by the runner), so the screen keeps moving while planets are made.
---@async
function LoadingScreen.yieldFrame()
    if LoadingScreen.inTask and coroutine.running() then
        sliceStart = TimeStamp.Now()
        coroutine.yield()
    end
end

--- A stage of the work behind the screen: what it is, and how far along the
--- whole it starts (0..1). Inside a running build it hands the frame back,
--- so the screen is drawn before the stage runs; elsewhere it only notes it.
---@param label string
---@param progress number
---@async
function LoadingScreen.stage(label, progress)
    -- A crash mid-build says how far it got
    Core.FFI.Engine.SetCrashFact("building", label)
    local c = LoadingScreen.current
    if c and not c.finished then
        c.stageLabel = label
        c.target = math.max(c.target or 0, math.min(0.97, progress or 0))
        c.stageAt = since(c.shown)
    end
    if LoadingScreen.inTask and coroutine.running() then
        sliceStart = TimeStamp.Now()
        coroutine.yield()
    end
end

--- Cooperative time-sliced checkpoint inside heavy build loops (planets,
--- stations, asteroid pool, NPCs). Updates progress and yields back to the
--- renderer whenever the current frame's build slice exceeds `SLICE_BUDGET`.
--- Safe no-op outside a loading coroutine.
---@param progress number|nil optional updated progress (0..0.97)
---@param label string|nil optional updated stage label
---@async
function LoadingScreen.tick(progress, label)
    local c = LoadingScreen.current
    if c and not c.finished then
        if label then c.stageLabel = label end
        if progress then
            c.target = math.max(c.target or 0, math.min(0.97, progress))
        end
    end
    if LoadingScreen.inTask and coroutine.running() then
        if not sliceStart or since(sliceStart) >= SLICE_BUDGET then
            sliceStart = TimeStamp.Now()
            coroutine.yield()
        end
    end
end

--- Whether the work behind the screen may start: it has been up long enough.
---@return boolean
function LoadingScreen.ready()
    local c = LoadingScreen.current
    return c == nil or since(c.shown) >= math.max(c.minTime, c.fadeIn)
end

--- The work is done: fade out, as soon as the new scene runs smoothly (its
--- first frames are slow ones; `settle`).
function LoadingScreen.finish()
    Core.FFI.Engine.SetCrashFact("building", "")
    local c = LoadingScreen.current
    if c and not c.built then c.built = TimeStamp.Now() end
end

--- Once the work is done, each frame: start the fade when `STEADY_FRAMES` in
--- a row were quick, or `SETTLE_MOST` seconds on.
---@param c LoadingScreenCurrent
---@param frame number seconds since the last one drawn
local function settle(c, frame)
    if not c.built or c.finished then return end
    c.steady = frame <= STEADY_FRAME and c.steady + 1 or 0
    if c.steady >= STEADY_FRAMES or since(c.built) >= SETTLE_MOST then c.finished = TimeStamp.Now() end
end

--- Whether a screen is up (or fading).
---@return boolean
function LoadingScreen.active()
    return LoadingScreen.current ~= nil
end

------------------------------------------------------------------------------
-- A launch: the pilot card and the forming system
------------------------------------------------------------------------------

--- Each planet's lit colour and its dark side's, { r, g, b, dr, dg, db }
local PLANET_COLORS = {
    { 0.50, 0.69, 0.78, 0.05, 0.11, 0.16 },
    { 0.66, 0.77, 0.54, 0.09, 0.13, 0.05 },
    { 0.60, 0.55, 0.81, 0.10, 0.08, 0.19 },
    { 0.82, 0.84, 0.86, 0.11, 0.13, 0.16 },
    { 0.79, 0.64, 0.48, 0.17, 0.11, 0.07 },
}
--- How flat the orbits are drawn (seen from above the plane, tilted)
local ORBIT_SQUASH = 0.42

---@param x number
---@return number
local function easeOut(x)
    return 1 - (1 - x) ^ 3
end

---@param x number
---@return number
local function clamp01(x)
    return math.max(0, math.min(1, x))
end

--- A soft shape (res/tex2d/ui/loading/, tools/art/loading_shapes.py) centred
--- on (x, y) and reaching `rx` by `ry` pixels from it, blended over what is
--- behind (Imm.Icon would add to it). DrawEx.Circle is no glow: it is a hard
--- disc, drawn at twice its colour.
---@param name "glow"|"disc"|"ring"|"planet-lit"|"star-corona"|"star-core"
---@param x number
---@param y number
---@param rx number
---@param c Color
---@param ry number|nil default: rx
local function soft(name, x, y, rx, c, ry)
    ry = ry or rx
    Imm.Image(Cache.Texture("ui/loading/" .. name, true), Samplers.LinearMipClamp, x - rx, y - ry, 2 * rx, 2 * ry,
        0, 0, 1, 1, c)
end

--- Part of an orbit, from the top, `share` of the way round.
---@param cx number
---@param cy number
---@param r number
---@param share number
---@param c Color
local function orbitArc(cx, cy, r, share, c)
    local n = math.max(1, math.floor(96 * share + 0.5))
    local a0 = -math.pi / 2
    local px, py = cx + math.cos(a0) * r, cy + math.sin(a0) * r * ORBIT_SQUASH
    for i = 1, n do
        local a = a0 + i / n * share * math.pi * 2
        local nx, ny = cx + math.cos(a) * r, cy + math.sin(a) * r * ORBIT_SQUASH
        DrawEx.SimpleLine(px, py, nx, ny, c, 1)
        px, py = nx, ny
    end
end

--- Corner brackets closing on (x, y), `r` from its centre.
---@param x number
---@param y number
---@param r number
---@param c Color
local function bracket(x, y, r, c)
    local l = r * 0.45
    for _, s in ipairs({ { -1, -1 }, { 1, -1 }, { 1, 1 }, { -1, 1 } }) do
        local sx, sy = s[1], s[2]
        DrawEx.SimpleLine(x + sx * r, y + sy * (r - l), x + sx * r, y + sy * r, c, 1.2)
        DrawEx.SimpleLine(x + sx * r, y + sy * r, x + sx * (r - l), y + sy * r, c, 1.2)
    end
end

---@class (exact) LaunchLayout
---@field sc number
---@field cardX number
---@field cardW number
---@field boxX number
---@field boxY number
---@field boxW number
---@field boxH number
---@field boxCx number
---@field boxCy number

--- Shared launch layout: pilot card on the left and the remaining right-hand
--- safe box (with inner gutter and viewport edge padding) for the forming
--- star system.
---@param w number
---@param h number
---@return LaunchLayout
local function launchLayout(w, h)
    -- Design pixels: the card is drawn for a 1920 by 1080 screen
    local sc = math.min(w / 1920, h / 1080)
    local cardX = math.floor(w * 0.08 + 0.5)
    local cardW = 768 * sc
    local gutter = 48 * sc
    local edgePad = 48 * sc
    local boxX = cardX + cardW + gutter
    local boxY = edgePad
    local boxW = math.max(1, w - boxX - edgePad)
    local boxH = math.max(1, h - 2 * edgePad)
    return {
        sc = sc,
        cardX = cardX,
        cardW = cardW,
        boxX = boxX,
        boxY = boxY,
        boxW = boxW,
        boxH = boxH,
        boxCx = boxX + boxW * 0.5,
        boxCy = boxY + boxH * 0.5,
    }
end

--- The star system forming: the star lights on the first step, each later
--- step draws an orbit and sets its planet going, and the pilot's ship
--- marker flies in on the last; done, a bracket closes on it.
---@param c LoadingScreenCurrent
---@param p number how far along, 0..1
---@param t number seconds since shown
---@param alpha number
---@param layout LaunchLayout
local function drawForming(c, p, t, alpha, layout)
    local h = Window:height()
    local cx, cy = layout.boxCx, layout.boxCy
    local n = #c.steps
    local at = p * n

    -- Proportionally clamp the star system so the outermost orbit + planet
    -- sprite radius (and ship approach) stay inside the right-hand safe box.
    local starMaxR = h * 0.085 * 1.085
    local shipOrbitR = h * (0.08 + math.min(2, math.max(0, n - 1)) * 0.075) * 1.12
    local shipPad = h * 0.045 * 1.6
    local needX = math.max(starMaxR, shipOrbitR + shipPad)
    local needY = math.max(starMaxR, shipOrbitR * ORBIT_SQUASH + h * 0.035 + shipPad)
    if n > 1 then
        local outerOrbit = h * (0.08 + (n - 1) * 0.075)
        local maxPr = h * 0.023
        needX = math.max(needX, outerOrbit + maxPr)
        needY = math.max(needY, outerOrbit * ORBIT_SQUASH + maxPr)
    end
    local sysScale = math.min(1, (layout.boxW * 0.5) / math.max(1, needX), (layout.boxH * 0.5) / math.max(1, needY))
    local unit = h * sysScale

    -- The star, breathing
    local lit = easeOut(clamp01(at * 1.3))
    if lit > 0 then
        local pulse = 1 + 0.07 * math.sin(t * 1.6) + 0.015 * math.sin(t * 7.3)
        local r = unit * 0.085 * lit * pulse
        soft("star-corona", cx, cy, r, Color(1.0, 0.62, 0.35, lit * alpha))
        soft("star-core", cx, cy, r, Color(1.0, 0.96, 0.87, lit * alpha))
    end

    -- An orbit and its planet for each later step
    ---@param i number
    ---@return number
    local function radius(i) return unit * (0.08 + i * 0.075) end
    for i = 1, n - 1 do
        local born = clamp01((at - i) * 1.2)
        if born > 0 then
            local r = radius(i)
            orbitArc(cx, cy, r, born, Color(1, 1, 1, 0.14 * born * alpha))
            if born >= 1 then
                local a = t * (0.5 / i) + i * 1.9
                local col = PLANET_COLORS[(i - 1) % #PLANET_COLORS + 1]
                local pr = unit * (0.011 + 0.006 * ((i * 7) % 3))
                local px, py = cx + math.cos(a) * r, cy + math.sin(a) * r * ORBIT_SQUASH
                soft("disc", px, py, pr, Color(col[4], col[5], col[6], alpha))
                soft("planet-lit", px, py, pr, Color(col[1], col[2], col[3], alpha))
            end
        end
    end

    -- The pilot's ship flies in on the last step
    local into = clamp01(at - (n - 1))
    if into > 0 then
        local r = radius(math.min(2, math.max(0, n - 1))) * 1.12
        local a = t * 0.22 + 3.9
        local tx, ty = cx + math.cos(a) * r, cy + math.sin(a) * r * ORBIT_SQUASH - unit * 0.035
        local k = easeOut(into)
        local startX = layout.boxX + layout.boxW
        local startY = layout.boxY + layout.boxH * 0.12
        local sx, sy = tx + (startX - tx) * (1 - k), ty + (startY - ty) * (1 - k)
        local a2 = math.min(1, into * 3) * alpha
        local size = unit * 0.045
        soft("glow", sx, sy, size * 1.6, Color(TEAL[1], TEAL[2], TEAL[3], 0.45 * a2))
        PoiIcons.draw("ship-small", sx, sy, size * 0.5, { 0.59, 0.94, 0.91 }, a2)
        if c.finished then
            local closing = easeOut(clamp01(since(c.finished) / 0.5))
            bracket(sx, sy, unit * (0.05 - 0.018 * closing), Color(TEAL[1], TEAL[2], TEAL[3], 0.85 * closing * alpha))
        end
    end
end

--- Text on a baseline, its pen starting at x.
---@param font string
---@param size integer
---@param text string
---@param x number
---@param baseline number
---@param c Color
local function textAt(font, size, text, x, baseline, c)
    Cache.Font(font, size):draw(text, x, baseline, c)
end

--- How far a text moves the pen (getSize is only its ink, without the space
--- round it).
---@param font string
---@param size integer
---@param text string
---@return number
local function advance(font, size, text)
    local f = Cache.Font(font, size)
    return f:getSize("H" .. text .. "H").z - f:getSize("HH").z
end

--- `textAt` with `gap` pixels more between the letters.
---@param font string
---@param size integer
---@param text string
---@param x number
---@param baseline number
---@param gap number
---@param c Color
local function textSpaced(font, size, text, x, baseline, gap, c)
    for ch in text:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
        textAt(font, size, ch, x, baseline, c)
        x = x + advance(font, size, ch) + gap
    end
end

--- The facts laid out in rows no wider than `room`, `gap` pixels each side of
--- the dot between two.
---@param facts string[]
---@param size integer
---@param gap number
---@param room number
---@return { text: string, x: number }[][]
local function factRows(facts, size, gap, room)
    ---@type { text: string, x: number }[][]
    local rows = {}
    local x = 0
    for _, fact in ipairs(facts) do
        local w = advance(FONT, size, fact)
        local row = rows[#rows]
        if not row or x + w > room then
            row, x = {}, 0
            rows[#rows + 1] = row
        end
        row[#row + 1] = { text = fact, x = x }
        x = x + w + 2 * gap
    end
    return rows
end

--- The pilot card: the kicker, the pilot's name, the facts, the steps (done,
--- under way, to come) and the bar.
---@param c LoadingScreenCurrent
---@param p number how far along, 0..1
---@param share number the bar
---@param alpha number
---@param layout LaunchLayout
local function drawCard(c, p, share, alpha, layout)
    local h = Window:height()
    local sc = layout.sc
    ---@param px number
    ---@return integer
    local function sized(px) return scaledPx(px, sc) end
    -- The baseline that centres a line of `size` text on `mid`
    ---@param mid number
    ---@param size number
    ---@return number
    local function centred(mid, size) return math.floor(mid + 0.342 * size + 0.5) end

    local x = layout.cardX
    local cw = layout.cardW
    local n = #c.steps
    local dim = EdgeStyle.alpha(DIM, DIM.a * alpha)
    local factSize, factH, factGap = sized(27), 42 * sc, 23 * sc
    local rows = factRows(c.facts or {}, factSize, factGap, cw)
    local rowH = 53 * sc
    local stepSize = sized(28)
    local stepMaxW = math.max(1, cw - 35 * sc)
    local stepLineH = math.max(36 * sc, stepSize * 1.25)
    ---@type string[][]
    local wrappedSteps = {}
    local stepsH = 0
    for i, step in ipairs(c.steps) do
        local lines = DrawEx.WrapText(FONT, step, stepSize, stepMaxW, 2)
        wrappedSteps[i] = lines
        stepsH = stepsH + rowH + (math.max(1, #lines) - 1) * stepLineH
    end
    local cardH = 157 * sc + #rows * factH + 50 * sc + stepsH + 86 * sc
    local y = h * 0.5 - cardH / 2

    if c.kicker then
        local size = sized(25)
        textSpaced(FONT_LABEL, size, c.kicker:upper(), x, centred(y + 19 * sc, size), 0.16 * size,
            Color(TEAL[1], TEAL[2], TEAL[3], alpha))
    end
    -- The name, smaller where it is too long for the card
    local nameSize = sized(88)
    local nameW = advance(FONT_LIGHT, nameSize, c.title)
    if nameW > cw then nameSize = math.max(sized(40), math.floor(nameSize * cw / nameW)) end
    local name = DrawEx.WrapText(FONT_LIGHT, c.title, nameSize, cw, 1)[1] or ""
    textAt(FONT_LIGHT, nameSize, name, x, centred(y + 97 * sc, nameSize), Color(0.89, 0.91, 0.93, alpha))

    local fy = y + 157 * sc
    for i, row in ipairs(rows) do
        local mid = fy + (i - 0.5) * factH
        for j, fact in ipairs(row) do
            textAt(FONT, factSize, fact.text, x + fact.x, centred(mid, factSize), dim)
            if j > 1 then
                soft("disc", x + fact.x - factGap, mid, math.max(1, 2 * sc), Color(1, 1, 1, 0.25 * alpha))
            end
        end
    end

    local cur = c.finished and n + 1 or math.min(n, math.floor(p * n) + 1)
    local sy = fy + #rows * factH + 50 * sc
    local stepY = sy
    for i = 1, n do
        local lines = wrappedSteps[i]
        local mid = math.floor(stepY + 0.5 * rowH + 0.5)
        local dx, dr = x + 7 * sc, 7 * sc
        ---@type Color
        local ink
        if i < cur then
            ink = EdgeStyle.alpha(DIM, DIM.a * alpha)
            soft("disc", dx, mid, dr, ink)
        elseif i == cur then
            soft("glow", dx, mid, dr * 3, Color(TEAL[1], TEAL[2], TEAL[3], 0.8 * alpha))
            soft("disc", dx, mid, dr, Color(TEAL[1], TEAL[2], TEAL[3], alpha))
            ink = EdgeStyle.alpha(TEXT, TEXT.a * alpha)
        else
            ink = EdgeStyle.alpha(DISABLED, DISABLED.a * alpha)
            soft("ring", dx, mid, dr, ink)
        end
        for k, line in ipairs(lines) do
            local lineMid = math.floor(mid + (k - 1) * stepLineH + 0.5)
            textAt(FONT, stepSize, line, x + 35 * sc, centred(lineMid, stepSize), ink)
        end
        stepY = stepY + rowH + (math.max(1, #lines) - 1) * stepLineH
    end

    local by = math.floor(sy + stepsH + 35 * sc + 0.5)
    local barW = 576 * sc
    DrawEx.SimpleRect(x, by, barW, 2, Color(1, 1, 1, 0.10 * alpha))
    DrawEx.SimpleRect(x, by, barW * share, 2, Color(TEAL[1], TEAL[2], TEAL[3], 0.95 * alpha))
    local label = c.finished and "READY" or string.format("%d%%", math.floor(share * 100 + 0.5))
    local labelSize = sized(22)
    textSpaced(FONT, labelSize, label, x, centred(by + 34 * sc, labelSize), 0.14 * labelSize, dim)

    -- The tip, at the foot under the card
    local tipSize = sized(27)
    local tip = DrawEx.WrapText(FONT, c.tip or "", tipSize, cw, 2)
    local lineH = 38 * sc
    for i, line in ipairs(tip) do
        textAt(FONT, tipSize, line, x, centred(h - 105 * sc - (#tip - i) * lineH, tipSize), dim)
    end
end

--- Draw it, over everything.
function LoadingScreen.draw()
    local c = LoadingScreen.current
    if not c then return end
    settle(c, since(c.shown) - c.drawnAt)
    local alpha = 1
    if c.fadeIn > 0 then alpha = math.min(1, since(c.shown) / c.fadeIn) ^ 1.5 end
    if c.finished then
        local x = 1 - since(c.finished) / FADE
        if x <= 0 then
            LoadingScreen.current = nil
            return
        end
        alpha = x * x * (3 - 2 * x)
    end
    local w, h = Window:width(), Window:height()
    local cx, cy = w * 0.5, h * 0.5
    local t = since(c.shown)
    local col = c.color
    local isLaunch = c.kind == "new" or c.kind == "load"
    local layout = isLaunch and launchLayout(w, h) or nil

    -- The dark, and the stars
    DrawEx.SimpleRect(0, 0, w, h, Color(0.01, 0.015, 0.03, alpha))
    if layout then
        -- A launch: a faint blue light behind the system forming
        soft("glow", layout.boxCx, layout.boxCy, w * 1.2, Color(0.043, 0.082, 0.141, alpha), h)
    end
    local reach = math.sqrt(cx * cx + cy * cy)
    local warp = c.kind == "jump"
    for _, star in ipairs(starfield()) do
        local dx, dy = star.dx, star.dy
        if warp then
            -- Streaking out from the middle, faster and longer as the jump builds
            local speed = star.s * (0.35 + math.min(1.5, t * 0.8))
            local r = (star.r + t * speed * 0.35) % 1
            local r1 = r * r * reach
            local r0 = math.max(0, r1 - (12 + 160 * r * math.min(1, t * 0.6)) * star.s)
            local b = star.b * math.min(1, r * 2.5) * alpha
            DrawEx.SimpleLine(cx + dx * r0, cy + dy * r0, cx + dx * r1, cy + dy * r1,
                Color(0.7 + 0.3 * col[1], 0.7 + 0.3 * col[2], 0.7 + 0.3 * col[3], b), 1.5)
        else
            -- Drifting slowly, twinkling
            local r = (star.r * reach + t * 6 * star.s) % reach
            local x, y = cx + dx * r, cy + dy * r * 0.62
            local tw = 0.6 + 0.4 * math.sin(t * 2.3 * star.s + star.a * 7)
            DrawEx.SimpleRect(x, y, 2, 2, Color(0.85, 0.9, 1.0, star.b * tw * alpha * 0.8))
        end
    end

    -- Progress: toward the stage reached (`stage`/`tick`), creeping smoothly
    -- within long stages, with clamped visual dt so the bar never teleports.
    local dt = math.max(0, math.min(0.05, t - (c.drawnAt or 0)))
    c.drawnAt = t
    ---@type number
    local goal
    if c.finished then
        goal = 1
    else
        local inStage = t - (c.stageAt or 0)
        goal = math.min(0.97, (c.target or 0) + 0.06 * (1 - math.exp(-inStage / 1.8)))
    end
    local rate = c.finished and 12 or 6
    local eased = (c.share or 0) + (goal - (c.share or 0)) * (1 - math.exp(-dt * rate))
    c.share = math.max(c.share or 0, eased)
    local share = c.share

    -- A launch: the pilot card beside the system forming
    if layout then
        local p = c.finished and 1 or math.min(1, share / 0.92)
        drawForming(c, p, t, alpha, layout)
        drawCard(c, p, share, alpha, layout)
        return
    end

    -- The spinner, then the kicker, the title and the subtitle (Edge look:
    -- no band, light type, the accent only on the kicker and the bar)
    local sc = h / 1080
    OrbitSpinner.draw(cx, cy - 150 * sc, 56 * sc, t, alpha)
    if c.kicker then
        DrawEx.TextAlpha(FONT_LABEL, c.kicker:upper(), scaledPx(11, sc), 0, cy - 62 * sc, w, 16 * sc,
            TEAL[1], TEAL[2], TEAL[3], alpha, 0.5, 0.5)
    end
    DrawEx.TextWrapped(FONT_LIGHT, c.title:upper(), scaledPx(52, sc), w * 0.06, cy - 40 * sc, w * 0.88, 64 * sc,
        0.89, 0.91, 0.93, alpha, 0.5, 0.5, 1)
    if c.subtitle then
        DrawEx.TextAlpha(FONT_LABEL, c.subtitle:upper(), scaledPx(11, sc), 0, cy + 30 * sc, w, 16 * sc,
            col[1] * 0.6 + 0.35, col[2] * 0.6 + 0.35, col[3] * 0.6 + 0.35, alpha, 0.5, 0.5)
    end

    local barW = math.min(640 * sc, w * 0.6)
    local bx, by = cx - barW / 2, cy + 196 * sc
    DrawEx.SimpleRect(bx, by, barW, 2, Color(1, 1, 1, 0.10 * alpha))
    DrawEx.SimpleRect(bx, by, barW * share, 2, Color(TEAL[1], TEAL[2], TEAL[3], 0.95 * alpha))
    DrawEx.SimpleRect(bx + barW * share - 3, by - 2, 6, 6, Color(0.89, 0.91, 0.93, alpha))
    -- Where from and where to, over the bar (a jump)
    local small = scaledPx(13, sc)
    if c.from then
        DrawEx.TextAlpha(FONT, c.from, small, bx, by - 26 * sc, barW, 18 * sc, 0.76, 0.79, 0.82, alpha, 0, 0.5)
        DrawEx.TextAlpha(FONT, c.title, small, bx, by - 26 * sc, barW, 18 * sc, 0.89, 0.91, 0.93, alpha, 1, 0.5)
    end
    local step = c.finished and "Done" or c.stageLabel
        or c.steps[math.min(#c.steps, math.floor(share / 0.92 * #c.steps) + 1)]
    DrawEx.TextAlpha(FONT_LABEL, string.format("%s · %d%%", step, math.floor(share * 100 + 0.5)):upper(),
        scaledPx(10, sc), 0, by + 12 * sc, w, 16 * sc, DIM.r, DIM.g, DIM.b, alpha, 0.5, 0.5)

    -- A tip (or the destination's note), at the bottom
    local tipSize = math.max(13, scaledPx(15, sc))
    DrawEx.TextWrapped(FONT, c.tip or "", tipSize, w * 0.12, h - 64 * sc - 2 * tipSize, w * 0.76, 2 * tipSize,
        DIM.r, DIM.g, DIM.b, alpha, 0.5, 0.5, 2)
end

return LoadingScreen
