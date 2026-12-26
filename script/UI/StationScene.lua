local Cache = require("Render.Cache")
local Pipelines = require("Render.Pipelines")

--- The view of the station's inside behind the docked screen: a small moving
--- scene (`res/shader/fragment/station`), three for each kind of station, and
--- a station always the same one. The front page shows it whole; behind a tab
--- it is only a breath of its colours and the strip along the top
--- (`ui/station_backdrop`).
---
--- Nothing of the world is drawn while docked, so the scene has the graphics
--- card nearly to itself. Even so it is drawn smaller than the window, at
--- most `RATE` times a second, and smaller again where the frame rate drops
--- (`settle`); at the smallest, and still slow, it holds as a still picture.
---@class (exact) StationScene
---@field KINDS table<string, string[]>
---@field front boolean the front page is up (the Station view says)
---@field pick fun(kind: string|nil, key: string): string
---@field settle fun(level: integer, seconds: number, top: integer): integer
---@field update fun(kind: string|nil, key: string, dt: number)
---@field draw fun()
---@field release fun()
local StationScene = { front = true }

---@class (exact) StationSceneVec4
---@field x number
---@field y number
---@field z number
---@field w number

---@class (exact) StationSceneParams
---@field view StationSceneVec4

---@class (exact) StationBackdropParams
---@field look StationSceneVec4
---@field base StationSceneVec4

---@class (exact) StationSceneState
---@field scene string|nil the scene up
---@field clock number seconds it has run
---@field page number 0 the front page, 1 a tab, between as one gives way
---@field level integer into HEIGHTS (0: a still picture; -1: none yet)
---@field wait number seconds till it is drawn again
---@field frames integer frames counted toward `settle`
---@field spent number the seconds they took
---@field tex Tex2D|nil
---@field height integer the picture's
---@field width integer
---@field colors Tex2D|nil

--- The scenes for each kind of station (its archetype).
---@type table<string, string[]>
StationScene.KINDS = {
    tradeHub = { "concourse", "exchange", "harbour" },
    shipyard = { "slip", "drydock", "ringdock" },
    garrison = { "drydock", "slip", "ringdock" },
    refinery = { "pour", "tankfarm", "furnace" },
    outpost = { "window", "rockbay", "mast" },
    observatory = { "window", "mast" },
    hideout = { "hollow", "deadhull", "nightmarket" },
}

-- (each named in full: the resource check reads the names here)
---@type table<string, fun(): Shader>
local SHADERS = {
    concourse = function() return Cache.Shader("fullscreen_ndc", "station/concourse") end,
    exchange = function() return Cache.Shader("fullscreen_ndc", "station/exchange") end,
    harbour = function() return Cache.Shader("fullscreen_ndc", "station/harbour") end,
    slip = function() return Cache.Shader("fullscreen_ndc", "station/slip") end,
    drydock = function() return Cache.Shader("fullscreen_ndc", "station/drydock") end,
    ringdock = function() return Cache.Shader("fullscreen_ndc", "station/ringdock") end,
    pour = function() return Cache.Shader("fullscreen_ndc", "station/pour") end,
    tankfarm = function() return Cache.Shader("fullscreen_ndc", "station/tankfarm") end,
    furnace = function() return Cache.Shader("fullscreen_ndc", "station/furnace") end,
    window = function() return Cache.Shader("fullscreen_ndc", "station/window") end,
    rockbay = function() return Cache.Shader("fullscreen_ndc", "station/rockbay") end,
    mast = function() return Cache.Shader("fullscreen_ndc", "station/mast") end,
    hollow = function() return Cache.Shader("fullscreen_ndc", "station/hollow") end,
    deadhull = function() return Cache.Shader("fullscreen_ndc", "station/deadhull") end,
    nightmarket = function() return Cache.Shader("fullscreen_ndc", "station/nightmarket") end,
}

--- How high the picture is drawn, from the least up (its width follows the
--- window's shape). `Config.game.stationSceneSize`, of the Texture Quality
--- setting, is the largest allowed.
local HEIGHTS = { 216, 324, 450, 600, 800 }
local TAB_HEIGHT = 324  -- behind a tab: only a dim strip of it shows
local RATE = 40         -- pictures a second, at most
local COLORS_W, COLORS_H = 32, 18
local TURN = 0.35       -- seconds the front page and a tab take to change places
local WATCH = 45        -- frames weighed before the size is changed,
local WATCH_TIME = 2    -- or as many as go by in this many seconds
local SLOW = 1 / 28     -- seconds a frame: slower than this, a smaller picture

---@type StationSceneState
local state = { scene = nil, clock = 0, page = 0, level = -1, wait = 0, frames = 0, spent = 0, tex = nil,
    height = 0, width = 0, colors = nil }

-- Built on first use: the engine's enums are not there yet when this loads
---@type PipelineState|nil
local plain = nil
---@return PipelineState
local function plainState()
    if not plain then
        plain = { depthTest = false, depthWrite = false, vertex = VertexLayout.Fullscreen }
    end
    return plain
end

---@param v StationSceneVec4
---@param x number
---@param y number
---@param z number
---@param w number
local function set(v, x, y, z, w)
    v.x, v.y, v.z, v.w = x, y, z, w
end

---@param key string
---@return integer seed 0..65520, always the same for the same station
local function seedOf(key)
    ---@type integer
    local h = 7
    for i = 1, #key do h = (h * 31 + key:byte(i)) % 65521 end
    return h
end

--- The scene of a station: one of its kind's, by the station.
---@param kind string|nil its archetype
---@param key string
---@return string
function StationScene.pick(kind, key)
    local scenes = StationScene.KINDS[kind or ""] or StationScene.KINDS.outpost
    return scenes[seedOf(key) % #scenes + 1]
end

--- The size to go on with, after frames of `seconds` on average: a step
--- smaller where they are slow (0: hold still), else as it was.
---@param level integer
---@param seconds number
---@param top integer the largest allowed
---@return integer
function StationScene.settle(level, seconds, top)
    if level > top then return top end
    if level > 0 and seconds > SLOW then return level - 1 end
    return level
end

--- Draw the scene as it is at the clock, and its colours.
---@param scene string
---@param height integer
local function paint(scene, height)
    local aspect = Window:width() / math.max(1, Window:height())
    local width = math.floor(height * aspect + 0.5)
    if not state.tex or state.height ~= height or state.width ~= width then
        state.tex = Tex2D.Create(width, height, TexFormat.RGBA8)
        state.height, state.width = height, width
    end
    if not state.colors then state.colors = Tex2D.Create(COLORS_W, COLORS_H, TexFormat.RGBA16F) end
    local tex, colors = state.tex, state.colors
    ---@cast tex -nil
    ---@cast colors -nil

    local shader = SHADERS[scene]()
    ---@type ShaderBlockType<StationSceneParams>
    local block = shader:blockType("Params")
    local desc = RenderPassDesc.Create("Station.scene")
    desc:color(0, tex:view(), LoadOp.Clear, 0, 0, 0, 1)
    local pass = Renderer:beginPass(desc)
    pass:setPipeline(Pipelines.get(shader, plainState()))
    set(pass:alloc(block).view, width, height, state.clock, 0)
    pass:drawFullscreen()
    pass:finish()

    desc = RenderPassDesc.Create("Station.colors")
    desc:color(0, colors:view(), LoadOp.Clear, 0, 0, 0, 1)
    pass = Renderer:beginPass(desc)
    pass:setPipeline(Pipelines.get(Cache.Shader("fullscreen_ndc", "station/soften"), plainState()))
    pass:setInputs(tex:view(), Samplers.LinearClamp)
    pass:drawFullscreen()
    pass:finish()
end

--- Move the view on, for the station docked at. Not while a pass is open.
---@param kind string|nil the station's archetype
---@param key string
---@param dt number
function StationScene.update(kind, key, dt)
    local top = Config.game.stationSceneSize
    local scene = StationScene.pick(kind, key)
    if state.scene ~= scene then
        state.scene = scene
        -- (not every station of a kind caught at the same moment)
        state.clock = seedOf(key) % 300
        state.page = StationScene.front and 0 or 1
        state.wait, state.frames, state.spent = 0, -6, 0
        -- Where the last one settled was for want of speed: try a step up
        state.level = state.level < 0 and top or math.min(top, state.level + 1)
    end
    local goal = StationScene.front and 0 or 1
    local step = dt / TURN
    if state.page < goal then state.page = math.min(goal, state.page + step)
    elseif state.page > goal then state.page = math.max(goal, state.page - step) end

    -- Only the front page's frames are weighed: a tab has work of its own
    if state.page == 0 then
        state.frames = state.frames + 1
        if state.frames > 0 then state.spent = state.spent + dt end
        if state.frames >= WATCH or state.spent > WATCH_TIME then
            state.level = StationScene.settle(state.level, state.spent / state.frames, top)
            state.frames, state.spent = -6, 0
        end
    end

    local still = state.level == 0
    if still and state.tex then return end
    state.clock = state.clock + math.min(dt, 0.1)
    state.wait = state.wait - dt
    if state.tex and state.wait > 0 then return end
    state.wait = math.max(0, state.wait + 1 / RATE)
    local height = HEIGHTS[math.max(1, state.level)]
    if state.page == 1 then height = math.min(height, TAB_HEIGHT) end
    paint(scene, height)
end

--- Fill the window with what lies behind the docked screen (the UI pass open).
function StationScene.draw()
    local tex, colors = state.tex, state.colors
    if not tex or not colors then return end
    local StationFrame = require("UI.HmGui.Views.Gameplay.StationFrame")
    local shader = Cache.Shader("fullscreen_ndc", "ui/station_backdrop")
    local pass = Renderer:currentPass()
    pass:setPipeline(Pipelines.get(shader, plainState()))
    pass:setInputs(tex:view(), Samplers.LinearClamp, colors:view(), Samplers.LinearClamp)
    ---@type ShaderBlockType<StationBackdropParams>
    local block = shader:blockType("Params")
    local p = pass:alloc(block)
    local scale = StationFrame.scale()
    local t = state.page
    set(p.look, Window:width() / scale, Window:height() / scale, t * t * (3 - 2 * t), 0.26)
    local bg = StationFrame.C.BG
    set(p.base, bg.r, bg.g, bg.b, 0.5)
    pass:drawFullscreen()
end

--- Let the pictures go: undocked.
function StationScene.release()
    if not state.scene then return end
    state.scene, state.tex, state.colors = nil, nil, nil
end

return StationScene
