-- Shared theme tokens, DPI scaling, font resolution, and per-frame mutable
-- state for the docked StationFrame submodules.

local Cache = require("Render.Cache")
local EdgeStyle = require("UI.HmGui.Styles.EdgeStyle")
local Sfx = require("Shared.Audio.Sfx")
local Motion = require("UI.HmGui.Components.Motion")

local State = {}

local EC = EdgeStyle.color
State.EC = EC
State.type = EdgeStyle.type
State.MIN_EFFECTIVE_PX = EdgeStyle.MIN_EFFECTIVE_PX

--- The palette: the Edge look (UI/HmGui/Styles/EdgeStyle), the same
--- tokens as the HUD. Colour means something or is absent: ACCENT is what
--- you act on, VALUE a figure worth reading, GAIN and WARN profit and
--- trouble, ERROR a failed action. What kind a thing is (a crew, a module)
--- is told by its icon, not a colour.
State.C = {
    BG = EC.bgDeep,             -- the screen
    PANEL = EC.none,            -- a panel: open, on the screen
    TILE = EC.panel,            -- a stat tile, a field
    SELECT = EC.tealWash,       -- a selected row, a pressed button
    HOVER = EC.hover,           -- a row under the cursor
    RULE = EC.hair,             -- a panel's border, a rule
    ROW_RULE = EC.hairSoft,     -- between rows
    EDGE = EC.edge,             -- a button's or a field's border
    DASH = EC.edgeBright,       -- an empty slot's border
    TEXT = EC.text,
    SUB = EC.sub,
    DIM = EC.dim,
    ACCENT = EC.teal,           -- what you act on
    ACCENT_HI = EC.accentHi,
    VALUE = EC.value,           -- a figure worth reading, the ship
    WARN = EC.hostile,          -- hostile, damaged, short
    ERROR = EC.error,           -- a failed action
    GAIN = EC.friendly,         -- profit, done, friendly
    NONE = EC.none,
}

--- The fonts: Roboto for headings and body, FiraMono for tabular figures and keys.
State.F = {
    HEAD = "RobotoMedium",
    HEAD_SEMI = "Roboto",
    BODY = "Roboto",
    BODY_SEMI = "RobotoMedium",
    MONO = "FiraMono",
    MONO_MED = "FiraMonoMedium",
}

-- Row densities: a compact row holds one line, a card row a name over a
-- detail line (with an icon or badge beside them)
State.COMPACT = 32
State.CARD = 64

--- The units a figure can end with: shown smaller and dim after it.
State.UNITS = {
    cr = true, u = true, t = true, kg = true, ["m³"] = true, km = true, m = true,
    s = true, min = true, h = true, d = true, days = true, ["/h"] = true, ["/min"] = true,
    ["u/h"] = true, ["cr/u"] = true, ["cr/h"] = true, x = true, jump = true, jumps = true,
}

-- Sort keys of text columns: A to Z first (numbers start highest first)
State.TEXT_SORT = {
    name = true, kind = true, item = true, target = true, where = true, request = true,
    station = true, role = true,
}

-- Keyboard navigation. One list has the keys: the one the mouse last moved
-- over, else the first drawn (Tab passes them to the next). Up and down move
-- a cursor down its rows (held, they repeat), Page up / down by a page,
-- Home and End to the ends, and Enter does what a click on the row does.
-- Q and E step through the tabs. The cursor shows once a key moves it and
-- hides when the mouse moves.
---@class (exact) StationNav
---@field list string|nil the list with the keys
---@field cursor table<string, integer> each list's cursor row
---@field delta integer rows to move this frame
---@field side integer cards to move this frame, in a row of them (left and right)
---@field page integer pages to move this frame
---@field enter boolean
---@field tab integer tabs to step this frame
---@field cycle integer lists to step this frame (Tab)
---@field shown boolean whether the cursor shows
---@field mouseMoved boolean
---@field mx number|nil
---@field my number|nil
---@field held integer|nil the key repeating
---@field repeatAt number

-- The lists begun and not yet ended (innermost last), for `endList` (and
-- for `row`, which counts its rows)
---@class (exact) StationOpenList
---@field id string
---@field total integer
---@field visible integer
---@field first integer
---@field maxFirst integer
---@field length number
---@field keyed boolean
---@field cursor integer
---@field row integer

---@class (exact) StationSort: UISortState
---@field key string the column sorted on
---@field asc boolean

---@class (exact) StationFrameState
---@field u number the scale of the frame being drawn
---@field frameNo integer
---@field buttonNo integer
---@field nav StationNav
---@field scrolls table<string, integer>
---@field scrollResetKeys table<string, string>
---@field openLists StationOpenList[]
---@field listsNow string[]
---@field listsLast string[]
---@field sorts table<string, StationSort>
---@field lastClick { frame: integer, index: integer, label: string }|nil
---@field failure { index: integer, label: string, text: string, at: TimeStamp }|nil
---@field holding { key: string, at: number, fired: boolean }|nil
---@field holdPopup { text: string, at: number, x?: number, y?: number }|nil
---@field lastActiveTab string|nil
---@field atlasExists boolean|nil
---@field logOpen boolean the log at the foot of the screen (LogBar) is open

---@type StationFrameState
local state = {
    u = 1,
    frameNo = 0,
    buttonNo = 0,
    nav = {
        cursor = {},
        delta = 0,
        side = 0,
        page = 0,
        enter = false,
        tab = 0,
        cycle = 0,
        shown = false,
        mouseMoved = false,
        repeatAt = 0,
    },
    scrolls = {},
    scrollResetKeys = {},
    openLists = {},
    listsNow = {},
    listsLast = {},
    sorts = {},
    lastClick = nil,
    failure = nil,
    holding = nil,
    holdPopup = nil,
    lastActiveTab = nil,
    atlasExists = nil,
    logOpen = false,
}
State.state = state

--- Two lists side by side: the left and right keys go from one to the other,
--- to the same place in it. Call before drawing them.
---@param left string the list's id
---@param right string
function State.linkSides(left, right)
    local nav = state.nav
    if nav.side == 0 then return end
    local to = nav.side < 0 and left or right
    if nav.list == to then return end
    nav.cursor[to] = nav.cursor[nav.list or ""] or 1
    nav.list = to
end

--- The scale: the layout is drawn for 1920 x 1080
---@return number
function State.scale()
    return math.max(0.6, math.min(2.0, Window:width() / 1920, Window:height() / 1080))
end

--- Design pixels to screen pixels
---@param n number
---@return integer
local function px(n) return math.floor(n * state.u + 0.5) end
State.px = px

--- Resolve a scaled `Cache.Font` matching `StationFrame.txt`'s effective size clamping.
---@param name string the font
---@param size number|string design size or semantic role from `StationFrame.type`
---@return Font
local function resolveFont(name, size)
    ---@type number
    local base
    if type(size) == "string" then
        base = State.type[size] or State.type.body
    else
        base = size
    end
    local design = math.max(State.type.caption, base)
    return Cache.Font(name, math.max(State.MIN_EFFECTIVE_PX, px(design)))
end
State.font = resolveFont

--- Read the keys, once a frame, before the tab draws.
function State.readNav()
    state.listsLast, state.listsNow = state.listsNow, {}
    local nav = state.nav
    nav.delta, nav.side, nav.page, nav.enter, nav.tab, nav.cycle = 0, 0, 0, false, 0, 0
    local m = Input:mouse():position()
    nav.mouseMoved = nav.mx ~= nil and (math.abs(m.x - nav.mx) + math.abs(m.y - (nav.my or 0))) > 3
    nav.mx, nav.my = m.x, m.y
    if nav.mouseMoved then nav.shown = false end
    -- A list gone (another tab): the keys go to the first one drawn
    if nav.list then
        local still = false
        for _, id in ipairs(state.listsLast) do if id == nav.list then still = true end end
        if not still then nav.list = nil end
    end
    -- Typing, a menu or a question up: the keys are theirs
    if require("UI.HmGui.Components.Default.TextView").typing() or require("UI.HmGui.Views.Gameplay.ContextMenu").isOpen()
        or (Meridian and Meridian.confirmationShowing and Meridian:confirmationShowing()) then
        nav.held = nil
        return
    end
    local now = Motion.now()
    ---@param key Button
    ---@param by integer
    ---@return integer
    local function step(key, by)
        if Input:isPressed(key) then
            nav.held, nav.repeatAt = key, now + 0.35
            return by
        end
        if nav.held == key and Input:isDown(key) and now >= nav.repeatAt then
            nav.repeatAt = now + 0.055
            return by
        end
        return 0
    end
    nav.delta = step(Button.KeyboardUp, -1) + step(Button.KeyboardDown, 1)
    nav.side = step(Button.KeyboardLeft, -1) + step(Button.KeyboardRight, 1)
    nav.page = step(Button.KeyboardPageUp, -1) + step(Button.KeyboardPageDown, 1)
    if Input:isPressed(Button.KeyboardHome) then nav.delta = -1e6 end
    if Input:isPressed(Button.KeyboardEnd) then nav.delta = 1e6 end
    -- (not Alt + Enter: that is the full screen)
    nav.enter = (Input:isPressed(Button.KeyboardEnter) or Input:isPressed(Button.KeyboardNumpadEnter))
        and not Input:isKeyboardAltDown()
    if Input:isPressed(Button.KeyboardTab) then nav.cycle = Input:isKeyboardShiftDown() and -1 or 1 end
    nav.tab = (Input:isPressed(Button.KeyboardQ) and -1 or 0) + (Input:isPressed(Button.KeyboardE) and 1 or 0)
    if nav.delta ~= 0 or nav.side ~= 0 or nav.page ~= 0 or nav.cycle ~= 0 or (nav.enter and nav.list) then nav.shown = true end
    -- Tab: the next list (of those drawn last frame) has the keys
    if nav.cycle ~= 0 and #state.listsLast > 0 then
        local at = 0
        for i, id in ipairs(state.listsLast) do if id == nav.list then at = i end end
        if at == 0 then at = nav.cycle > 0 and 0 or 1 end
        nav.list = state.listsLast[(at - 1 + nav.cycle) % #state.listsLast + 1]
        Sfx.play("ui_hover", 0.6)
    end
end

return State
