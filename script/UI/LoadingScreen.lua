local DrawEx = require("UI.DrawEx")
local EdgeStyle = require("UI.HmGui.Styles.EdgeStyle")
local LoadingBodies = require("UI.LoadingBodies")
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
--- What it shows: a starfield before faint clouds (streaking outward, a jump's
--- warp, when jumping). Launching a pilot (a first launch or a relaunch) puts
--- a pilot card at the left -- the pilot's name, a few facts, the steps and
--- a bar -- beside a star system forming step by step, the pilot's ship
--- marker arriving last. The game starting shows the wordmark beside a star
--- that heats up from an ember to full light as the work goes on. (The star
--- and the planets: UI/LoadingBodies.lua.) A jump shows the title and a
--- subtitle in the destination's colour under the orbit spinner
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
---@field creep { far: number, over: number } how far the bar creeps on within a stage, and how slowly (seconds)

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

---@class (exact) LoadingStar
---@field a number a jump: the way it streaks out from the middle, radians
---@field dx number
---@field dy number
---@field r number a jump: how far out it starts, 0..1
---@field b number brightness
---@field s number speed
---@field x number otherwise: its place on the screen, 0..1
---@field y number
---@field size number its radius in design pixels
---@field warm number 0 blue to 1 yellow

--- A small fixed starfield. A jump streaks the first `WARP_STARS`.
local STARS, WARP_STARS = 1100, 260
---@type LoadingStar[]|nil
local stars = nil
---@return LoadingStar[]
local function starfield()
    if stars then return stars end
    stars = {}
    local seed = 12345
    ---@return number
    local function rnd()
        seed = (seed * 48271) % 2147483647
        return seed / 2147483647
    end
    for i = 1, STARS do
        local a = rnd() * math.pi * 2
        stars[i] = {
            a = a,
            dx = math.cos(a),
            dy = math.sin(a),
            r = rnd(),
            b = 0.25 + 0.75 * rnd() ^ 2,
            s = 0.4 + rnd(),
            x = rnd(),
            y = rnd(),
            size = 0.9 + 1.0 * rnd() ^ 5,
            warm = rnd(),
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
        -- The start has only two stages, and its star heats up with the bar
        creep = args.kind == "start" and { far = 0.32, over = 4 } or { far = 0.06, over = 1.8 },
    }
    if args.kind ~= "jump" then LoadingBodies.prepare() end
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

--- The system a launch forms, in design pixels (a 1080 high screen)
local STAR_R = 105
---@class (exact) FormingPlanet
---@field look LoadingPlanet
---@field orbit number
---@field r number
---@field speed number radians a second
---@field from number where on its orbit it starts, radians
---@type FormingPlanet[]
local PLANETS = {
    { look = { kind = LoadingBodies.ROCK, seed = 3, tilt = 0, ring = false }, orbit = 213, r = 25, speed = 0.16, from = 2.7 },
    { look = { kind = LoadingBodies.OCEAN, seed = 8, tilt = 0.3, ring = false }, orbit = 352, r = 54, speed = 0.09, from = 0.62 },
    { look = { kind = LoadingBodies.GIANT, seed = 5, tilt = -0.35, ring = true }, orbit = 488, r = 75, speed = 0.04, from = 3.95 },
}
--- How flat the orbits are drawn (seen from above the plane, tilted)
local ORBIT_SQUASH = 0.40
--- Where the bodies are in their boiling and turning when a screen comes up
local BODY_TIME = 20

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
---@param name "glow"|"disc"|"ring"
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

--- Where a point of an orbit is on the screen, from the star; nearer (z > 0,
--- in front of the star) it is a little further out and larger.
---@param orbit number
---@param a number
---@return number x
---@return number y
---@return number z -1 (behind) to 1 (in front)
---@return number scale
local function orbitPoint(orbit, a)
    local z = math.sin(a)
    return math.cos(a) * orbit * (1 + 0.05 * z), z * orbit * ORBIT_SQUASH, z, 1 + 0.22 * z
end

--- A planet's orbit, drawn back from where it is, `share` of the way round:
--- brighter just behind it, clear of the planet itself and of the star.
---@param cx number
---@param cy number
---@param unit number pixels to a design pixel
---@param planet FormingPlanet
---@param a number where the planet is on it
---@param share number
---@param alpha number
local function orbitTrail(cx, cy, unit, planet, a, share, alpha)
    local n = 96
    local px, py, _, scale = orbitPoint(planet.orbit, a)
    local clear = planet.r * scale * (planet.look.ring and 2.5 or 1.25)
    local x0, y0 = px, py
    for i = 1, math.floor(n * share + 0.5) do
        local x, y, z = orbitPoint(planet.orbit, a - i / n * 2 * math.pi)
        local dx, dy = x0 - px, (y0 - py) * (planet.look.ring and 1.7 or 1)
        local behindStar = z < 0 and x * x + y * y < (STAR_R * 1.1) ^ 2
        if dx * dx + dy * dy > clear * clear and not behindStar then
            local glow = 0.10 + 0.05 * (z + 1) + 0.3 * (1 - i / n) ^ 3
            DrawEx.SimpleLine(cx + x0 * unit, cy + y0 * unit, cx + x * unit, cy + y * unit,
                Color(0.81, 0.88, 0.92, glow * share * alpha), 1.2)
        end
        x0, y0 = x, y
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
---@field starX number
---@field starY number

--- Shared launch layout: the pilot card at the left, and the middle of the
--- star system forming in the room right of it.
---@param w number
---@param h number
---@return LaunchLayout
local function launchLayout(w, h)
    -- Design pixels: the card is drawn for a 1920 by 1080 screen
    local sc = math.min(w / 1920, h / 1080)
    local cardX = math.floor(w * 0.08 + 0.5)
    local cardW = 768 * sc
    local boxX = cardX + cardW + 48 * sc
    return {
        sc = sc,
        cardX = cardX,
        cardW = cardW,
        starX = boxX + math.max(1, w - boxX - 48 * sc) * 0.42,
        starY = h * 0.486,
    }
end

--- The star system forming: the star lights on the first step, the planets
--- come up one by one over the middle ones, each drawing its orbit behind it,
--- and the pilot's ship marker flies in on the last; done, a bracket closes
--- on it.
---@param c LoadingScreenCurrent
---@param p number how far along, 0..1
---@param t number seconds since shown
---@param alpha number
---@param layout LaunchLayout
local function drawForming(c, p, t, alpha, layout)
    local cx, cy, unit = layout.starX, layout.starY, layout.sc
    local n = #c.steps
    local at = p * n
    local bodyT = BODY_TIME + t

    soft("glow", cx, cy, 900 * unit, Color(0.30, 0.15, 0.08, 0.55 * easeOut(clamp01(at)) * alpha))
    local lit = clamp01(at * 1.1)
    lit = lit * lit * (3 - 2 * lit)
    local starR = STAR_R * (0.85 + 0.15 * easeOut(clamp01(at))) * unit

    -- Far to near: the planets behind the star, the star, those before it
    ---@type { planet: FormingPlanet, x: number, y: number, z: number, r: number, a: number, born: number }[]
    local bodies = {}
    for i, planet in ipairs(PLANETS) do
        local born = clamp01((at - 1 - (i - 1) * (n - 2) / #PLANETS) * 1.6)
        if born > 0 then
            local a = planet.from + t * planet.speed
            local x, y, z, scale = orbitPoint(planet.orbit, a)
            orbitTrail(cx, cy, unit, planet, a, born, alpha)
            bodies[#bodies + 1] = { planet = planet, x = cx + x * unit, y = cy + y * unit, z = z,
                r = planet.r * scale * (0.7 + 0.3 * born) * unit, a = a, born = born * born * (3 - 2 * born) }
        end
    end
    table.sort(bodies, function(m, k) return m.z < k.z end)
    local starDrawn = false
    for _, b in ipairs(bodies) do
        if b.z > 0 and not starDrawn then
            LoadingBodies.star(cx, cy, starR, 4, 1, bodyT, lit * alpha)
            starDrawn = true
        end
        -- Lit by the star, and a little from the viewer's side: the near ones
        -- would be all night
        LoadingBodies.planet(b.planet.look, b.x, b.y, b.r,
            { x = -math.cos(b.a), y = 0.12 + 0.22 * b.z, z = 0.55 - 0.6 * b.z }, bodyT, b.born * alpha)
    end
    if not starDrawn then LoadingBodies.star(cx, cy, starR, 4, 1, bodyT, lit * alpha) end

    -- The pilot's ship flies in on the last step
    local into = clamp01(at - (n - 1))
    if into > 0 then
        local away = 1 - easeOut(into)
        local sx, sy = cx + (165 + 405 * away) * unit, cy + (315 - 375 * away) * unit
        local a2 = math.min(1, into * 3) * alpha
        soft("glow", sx, sy, 38 * unit, Color(TEAL[1], TEAL[2], TEAL[3], 0.40 * a2))
        PoiIcons.draw("ship-small", sx, sy, 19 * unit, { 0.59, 0.94, 0.91 }, a2)
        if c.finished then
            local closing = easeOut(clamp01(since(c.finished) / 0.5))
            bracket(sx, sy, (54 - 19 * closing) * unit, Color(TEAL[1], TEAL[2], TEAL[3], closing * alpha))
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

------------------------------------------------------------------------------
-- The game starting: first light
------------------------------------------------------------------------------

--- The wordmark's height to its width (res/tex2d/ui/meridian_wordmark.png)
local WORDMARK_ASPECT = 230 / 1400

--- The wordmark, the bar and what is being done at the left; at the right a
--- star, a dark ember that heats up as the bar fills, with a small world
--- crossing it.
---@param c LoadingScreenCurrent
---@param share number the bar
---@param step string
---@param t number seconds since shown
---@param alpha number
local function drawFirstLight(c, share, step, t, alpha)
    local w, h = Window:width(), Window:height()
    local sc = math.min(w / 1920, h / 1080)
    local heat = share * share * (3 - 2 * share)
    local cx, cy = w - 360 * sc, h * 0.5 + 30 * sc
    soft("glow", cx, cy, 1300 * sc, Color(0.32, 0.15, 0.08, 0.6 * heat * alpha))
    LoadingBodies.star(cx, cy, 495 * sc, 2.6, 0.12 + 0.88 * heat, BODY_TIME + t, alpha)
    LoadingBodies.planet(PLANETS[1].look, cx - (510 - 450 * share) * sc, cy + (135 - 105 * share) * sc, 25 * sc,
        { x = 0.75, y = -0.05, z = -0.45 }, BODY_TIME + t, alpha)

    local x, markW = math.floor(w * 0.066 + 0.5), 840 * sc
    Imm.Image(Cache.Texture("ui/meridian_wordmark", true), Samplers.LinearMipClamp, x, h * 0.5 - 147 * sc,
        markW, markW * WORDMARK_ASPECT, 0, 0, 1, 1, Color(1, 1, 1, alpha))
    local by, barW = math.floor(h * 0.5 + 33 * sc + 0.5), 630 * sc
    DrawEx.SimpleRect(x, by, barW, 2, Color(1, 1, 1, 0.14 * alpha))
    DrawEx.SimpleRect(x, by, barW * share, 2, Color(TEAL[1], TEAL[2], TEAL[3], 0.95 * alpha))
    local size = scaledPx(24, sc)
    local baseline = by + 28 * sc + size
    textAt(FONT, size, step, x, baseline, EdgeStyle.alpha(EdgeStyle.color.sub, EdgeStyle.color.sub.a * alpha))
    if not c.finished then
        textAt(FONT, size, string.format("%d%%", math.floor(share * 100 + 0.5)), x + advance(FONT, size, step) + 18 * sc,
            baseline, EdgeStyle.alpha(DIM, DIM.a * alpha))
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
            LoadingBodies.release()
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

    -- The dark, the clouds and the stars
    DrawEx.SimpleRect(0, 0, w, h, Color(0.01, 0.015, 0.03, alpha))
    local reach = math.sqrt(cx * cx + cy * cy)
    local warp = c.kind == "jump"
    if not warp then LoadingBodies.sky(alpha) end
    local dot = math.min(w / 1920, h / 1080)
    for i, star in ipairs(starfield()) do
        if warp then
            if i > WARP_STARS then break end
            local dx, dy = star.dx, star.dy
            -- Streaking out from the middle, faster and longer as the jump builds
            local speed = star.s * (0.35 + math.min(1.5, t * 0.8))
            local r = (star.r + t * speed * 0.35) % 1
            local r1 = r * r * reach
            local r0 = math.max(0, r1 - (12 + 160 * r * math.min(1, t * 0.6)) * star.s)
            local b = star.b * math.min(1, r * 2.5) * alpha
            DrawEx.SimpleLine(cx + dx * r0, cy + dy * r0, cx + dx * r1, cy + dy * r1,
                Color(0.7 + 0.3 * col[1], 0.7 + 0.3 * col[2], 0.7 + 0.3 * col[3], b), 1.5)
        else
            -- Still, twinkling
            local tw = 0.75 + 0.25 * math.sin(t * 1.5 * star.s + star.a * 7)
            local b = math.min(1, 0.16 + 0.95 * star.b * star.size ^ 2 * 0.6) * tw * alpha
            soft("disc", star.x * w, star.y * h, math.max(1, star.size * dot),
                Color(0.70 + 0.30 * star.warm, 0.84, 1.0 - 0.35 * star.warm, b))
        end
    end

    -- Progress: toward the stage reached (`stage`/`tick`), creeping smoothly
    -- within long stages, with clamped visual dt so the bar never teleports.
    local dt = math.max(0, math.min(0.05, t - (c.drawnAt or 0)))
    c.drawnAt = t
    ---@type number
    local goal
    if c.built then
        goal = 1
    else
        local inStage = t - (c.stageAt or 0)
        goal = math.min(0.97, (c.target or 0) + c.creep.far * (1 - math.exp(-inStage / c.creep.over)))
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

    local step = c.finished and "Ready" or c.stageLabel
        or c.steps[math.min(#c.steps, math.floor(share / 0.92 * #c.steps) + 1)]
    if c.kind == "start" then
        drawFirstLight(c, share, step, t, alpha)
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
    DrawEx.TextAlpha(FONT_LABEL, string.format("%s · %d%%", step, math.floor(share * 100 + 0.5)):upper(),
        scaledPx(10, sc), 0, by + 12 * sc, w, 16 * sc, DIM.r, DIM.g, DIM.b, alpha, 0.5, 0.5)

    -- A tip (or the destination's note), at the bottom
    local tipSize = math.max(13, scaledPx(15, sc))
    DrawEx.TextWrapped(FONT, c.tip or "", tipSize, w * 0.12, h - 64 * sc - 2 * tipSize, w * 0.76, 2 * tipSize,
        DIM.r, DIM.g, DIM.b, alpha, 0.5, 0.5, 2)
end

return LoadingScreen
