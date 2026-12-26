-- The docked screen's frame, its look, and the pieces its tabs are built of
-- (StationTabs draws the tabs with them).
--
-- Implementation lives in submodules under UI/HmGui/Views/Gameplay/StationFrame/;
-- this file is the public facade keeping the StationFrame.* API unchanged.

local State = require("UI.HmGui.Views.Gameplay.StationFrame.State")
local Format = require("UI.HmGui.Views.Gameplay.StationFrame.Format")
local Controls = require("UI.HmGui.Views.Gameplay.StationFrame.Controls")
local Widgets = require("UI.HmGui.Views.Gameplay.StationFrame.Widgets")
local Lists = require("UI.HmGui.Views.Gameplay.StationFrame.Lists")
local Chrome = require("UI.HmGui.Views.Gameplay.StationFrame.Chrome")
local LogBar = require("UI.HmGui.Views.Gameplay.StationFrame.LogBar")

local StationFrame = {
    -- State: theme tokens, scaling, font resolution
    type = State.type,
    MIN_EFFECTIVE_PX = State.MIN_EFFECTIVE_PX,
    C = State.C,
    F = State.F,
    COMPACT = State.COMPACT,
    CARD = State.CARD,
    scale = State.scale,
    px = State.px,
    font = State.font,
    -- Format: pure numeric, credit, volume, rate, duration, truncation, and text helpers
    grouped = Format.grouped,
    credits = Format.credits,
    compact = Format.compact,
    creditsSigned = Format.creditsSigned,
    creditsExact = Format.creditsExact,
    volume = Format.volume,
    volumeSigned = Format.volumeSigned,
    perHour = Format.perHour,
    creditsPerHour = Format.creditsPerHour,
    creditsPerHourSigned = Format.creditsPerHourSigned,
    clock = Format.clock,
    truncate = Format.truncate,
    truncateAffix = Format.truncateAffix,
    failureText = Format.failureText,
    plural = Format.plural,
    itemColor = Format.itemColor,
    itemCode = Format.itemCode,
    sentence = Format.sentence,
    -- Controls: drawing primitives and interactive controls
    txt = Controls.txt,
    label = Controls.label,
    figureTxt = Controls.figureTxt,
    cell = Controls.cell,
    rule = Controls.rule,
    gap = Controls.gap,
    keycap = Controls.keycap,
    failed = Controls.failed,
    button = Controls.button,
    segmented = Controls.segmented,
    filters = Controls.filters,
    chip = Controls.chip,
    STEP_W = Controls.STEP_W,
    STEP_VALUE_W = Controls.STEP_VALUE_W,
    STEP_H = Controls.STEP_H,
    stepper = Controls.stepper,
    -- Widgets: icons, badges, tiles, panels, headers, and composite layout helpers
    itemTexture = Widgets.itemTexture,
    iconKind = Widgets.iconKind,
    itemIcon = Widgets.itemIcon,
    itemBadge = Widgets.itemBadge,
    badge = Widgets.badge,
    letter = Widgets.letter,
    iconBadge = Widgets.iconBadge,
    twoLine = Widgets.twoLine,
    iconLine = Widgets.iconLine,
    stat = Widgets.stat,
    tile = Widgets.tile,
    bar = Widgets.bar,
    panel = Widgets.panel,
    endPanel = Widgets.endPanel,
    titleBar = Widgets.titleBar,
    columns = Widgets.columns,
    para = Widgets.para,
    pill = Widgets.pill,
    callout = Widgets.callout,
    pair = Widgets.pair,
    tiles = Widgets.tiles,
    BODY_PAD = Widgets.BODY_PAD,
    body = Widgets.body,
    endBody = Widgets.endBody,
    figure = Widgets.figure,
    heading = Widgets.heading,
    split = Widgets.split,
    empty = Widgets.empty,
    -- Lists: sorting, search, keyboard-navigable rows, scrollable lists and strips
    sorter = Lists.sorter,
    sortRows = Lists.sortRows,
    textField = Lists.textField,
    search = Lists.search,
    query = Lists.query,
    clearSearch = Lists.clearSearch,
    matches = Lists.matches,
    navSlot = Lists.navSlot,
    row = Lists.row,
    endRow = Lists.endRow,
    itemTwoLine = Lists.itemTwoLine,
    list = Lists.list,
    endList = Lists.endList,
    strip = Lists.strip,
    endStrip = Lists.endStrip,
    more = Lists.more,
    footer = Lists.footer,
    -- Chrome: active ship panel, header, tab strip, area, and top-level draw
    activeShip = Chrome.activeShip,
    area = Chrome.area,
    headerRight = Chrome.headerRight,
    logHeight = LogBar.height,
    linkSides = State.linkSides,
    draw = Chrome.draw,
}

return StationFrame
