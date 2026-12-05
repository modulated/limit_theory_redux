--- WoW/EVE-style hoverable `[Item]` links and floating Meridian Hybrid tooltip
--- card (Design 3: dark glass + 3 px color-blind-safe tier left accent stripe,
--- tinted header wash, tier pill with shape glyph, scannable stat rows, active
--- ability callout, and origin + mass/value footer).

local ItemTiers = require("Shared.Definitions.ItemTiers")

---@class ItemTooltip
local ItemTooltip = {}

local CARD_BG     = Color(0.025, 0.045, 0.080, 0.96)
local CARD_BORDER = Color(0.38, 0.56, 0.74, 0.36)
local RULE_COL    = Color(0.45, 0.62, 0.80, 0.20)
local LABEL_COL   = Color(0.56, 0.66, 0.76, 1.00)
local VALUE_COL   = Color(0.90, 0.94, 0.98, 1.00)
local GOOD_COL    = Color(0.28, 0.90, 0.55, 1.00)
local WARN_COL    = Color(1.00, 0.42, 0.48, 1.00)
local DESC_COL    = Color(0.68, 0.75, 0.83, 1.00)
local FOOTER_COL  = Color(0.48, 0.56, 0.66, 1.00)
local ABIL_BG     = Color(0.14, 0.52, 0.78, 0.16)
local ABIL_BORDER = Color(0.26, 0.74, 0.96, 0.36)
local ABIL_TEXT   = Color(0.76, 0.92, 1.00, 1.00)

local CARD_W = 296
local INNER_W = CARD_W - 26

---@type any
local hoveredItem = nil

--- Register an item (ItemDefinition, id, fitting, or name) as hovered for this
--- frame so `ItemTooltip.renderOverlay()` draws its tooltip near the cursor.
---@param itemOrId any
function ItemTooltip.hover(itemOrId)
    if itemOrId then
        hoveredItem = itemOrId
    end
end

local function clipText(str, maxChars)
    if not maxChars or #str <= maxChars then return str end
    return str:sub(1, math.max(1, maxChars - 1)) .. "…"
end

--- Render a tier-colored hoverable `[Item Name]` link inline in HmGui.
--- Automatically detects mouse hover and registers the item for the overlay.
---@param itemOrId any
---@param opts { font?: string, size?: integer, maxChars?: integer, width?: number, brackets?: boolean }|nil
function ItemTooltip.link(itemOrId, opts)
    opts = opts or {}
    local item = ItemTiers.resolveItem(itemOrId)
    local style = ItemTiers.styleOf(item)
    local rawName = item and item.displayName or tostring(itemOrId or "?")
    local display = clipText(rawName, opts.maxChars)
    local fontName = opts.font or "TitilliumWebSemiBold"
    local fontSize = math.max(9, math.floor((opts.size or 13) + 0.5))
    local showGlyph = style.tier >= 3 and style.glyph ~= ""

    Gui:beginHorizontalContainer()
    if opts.width then Gui:setFixedWidth(opts.width) end
    Gui:setPadding(4, 1)
    Gui:setSpacing(0)
    Gui:setChildrenAlignment(AlignHorizontal.Left, AlignVertical.Center)
    Gui:setBackgroundColor(style.bg)
    if opts.brackets ~= false then
        Gui:text("[", Cache.Font(fontName, fontSize), style.color)
    end
    if showGlyph then
        Gui:text(style.glyph .. " ", Cache.Font("DejaVuSansMonoBold", math.max(9, fontSize - 2)), style.color)
    end
    Gui:text(display .. (opts.brackets ~= false and "]" or ""), Cache.Font(fontName, fontSize), style.color)
    local isOver = Gui:isMouseOver(FocusType.Mouse)
    Gui:endContainer()

    if isOver and item then
        hoveredItem = item
    end
end

--- Render a line of text that may contain `[Item Name]` tokens; any token that
--- matches a known Meridian item renders as a tier-colored hoverable link.
---@param text string
---@param fontName string|nil
---@param size integer|nil
---@param baseColor Color|nil
function ItemTooltip.renderTextWithLinks(text, fontName, size, baseColor)
    local str = tostring(text or "")
    fontName = fontName or "TitilliumWeb"
    size = size or 13
    baseColor = baseColor or VALUE_COL

    if not str:find("%[.-%]") then
        Gui:text(str, Cache.Font(fontName, size), baseColor)
        return
    end

    Gui:beginHorizontalContainer()
    Gui:setChildrenAlignment(AlignHorizontal.Left, AlignVertical.Center)
    Gui:setSpacing(2)

    local pos = 1
    local len = #str
    while pos <= len do
        local s, e, token = str:find("%[([^%]]+)%]", pos)
        if not s then
            local tail = str:sub(pos)
            if #tail > 0 then
                Gui:text(tail, Cache.Font(fontName, size), baseColor)
            end
            break
        end
        if s > pos then
            Gui:text(str:sub(pos, s - 1), Cache.Font(fontName, size), baseColor)
        end
        local item = ItemTiers.resolveItem(token)
        if item then
            ItemTooltip.link(item, { font = "TitilliumWebSemiBold", size = size })
        else
            Gui:text("[" .. token .. "]", Cache.Font(fontName, size), baseColor)
        end
        pos = e + 1
    end

    Gui:endContainer()
end

local function estimateHeight(data)
    local h = 92 -- header + dividers + padding + footer + safety margin
    h = h + #data.stats * 21
    if data.ability then h = h + 42 end
    if data.description and #data.description > 0 then h = h + 48 end
    return math.max(120, h)
end

--- Render the floating Meridian Hybrid item tooltip right beside the mouse cursor
--- if any `[Item]` link or item row was hovered this frame. Uses `beginLayerAtPos`
--- so positioning is in exact window pixels (never drifted by parent layout or scale)
--- and clamps strictly inside all four window edges.
function ItemTooltip.renderOverlay()
    local target = hoveredItem
    hoveredItem = nil
    if not target then return end

    local data = ItemTiers.describe(target)
    if not data then return end

    local style = data.style
    local win = Window:size()
    local winW, winH = win.x, win.y
    local s = math.max(0.75, math.min(1.25, winH / 1080)) * (GameState and GameState.ui and GameState.ui.hudScale or 1)
    local mp = Input:mouse():position()
    local mx, my = mp.x, mp.y

    local cardW = CARD_W * s
    local cardH = estimateHeight(data) * s
    local margin = 8
    local gapX = 12

    -- Place closely to the right of the cursor and vertically aligned with it;
    -- flip to the left if it would overflow the right edge, and clamp strictly
    -- inside all four window bounds so it can never go off-screen.
    local x = mx + gapX
    if x + cardW > winW - margin then
        x = mx - cardW - gapX
    end
    local y = my - 6
    if y + cardH > winH - margin then
        y = winH - cardH - margin
    end
    x = math.max(margin, math.min(winW - cardW - margin, x))
    y = math.max(margin, math.min(winH - cardH - margin, y))

    Gui:beginLayerAtPos(Vec2f(x, y))

    -- Tooltip card with 3 px tier left accent stripe
    Gui:beginHorizontalContainer()
    Gui:setScale(s)
    Gui:setAlignment(AlignHorizontal.Left, AlignVertical.Top)
    Gui:setBackgroundColor(CARD_BG)
    Gui:setBorderWidth(1)
    Gui:setBorderColor(CARD_BORDER)

    -- 3 px tier-colored left accent stripe
    Gui:beginStackContainer()
    Gui:setFixedWidth(3)
    Gui:setAlignment(AlignHorizontal.Left, AlignVertical.Stretch)
    Gui:setBackgroundColor(style.color)
    Gui:endContainer()

    -- Main content column
    Gui:beginVerticalContainer()
    Gui:setFixedWidth(CARD_W - 3)

    -- Header band with tier-tinted wash
    Gui:beginVerticalContainer()
    Gui:setFixedWidth(CARD_W - 3)
    Gui:setPadding(11, 8)
    Gui:setSpacing(3)
    Gui:setBackgroundColor(style.headerTint)

    -- Row 1: Item Name + Tier Pill (with color-blind-safe glyph)
    Gui:beginStackContainer()
    Gui:setFixedWidth(INNER_W)
    Gui:text(clipText(data.name, 22), Cache.Font("RajdhaniBold", 15), style.color)
    Gui:setAlignment(AlignHorizontal.Left, AlignVertical.Center)

    Gui:beginStackContainer()
    Gui:setAlignment(AlignHorizontal.Right, AlignVertical.Center)
    Gui:setPadding(5, 1)
    Gui:setBackgroundColor(style.bg)
    Gui:setBorderWidth(1)
    Gui:setBorderColor(style.border)
    Gui:text(style.label, Cache.Font("DejaVuSansMonoBold", 9), style.color)
    Gui:endContainer()
    Gui:endContainer()

    -- Row 2: Group + Slot/Class Badge
    Gui:beginStackContainer()
    Gui:setFixedWidth(INNER_W)
    Gui:text(data.group, Cache.Font("TitilliumWeb", 11), LABEL_COL)
    Gui:setAlignment(AlignHorizontal.Left, AlignVertical.Center)
    Gui:text(data.badge, Cache.Font("FiraMono", 10), LABEL_COL)
    Gui:setAlignment(AlignHorizontal.Right, AlignVertical.Center)
    Gui:endContainer()

    Gui:endContainer() -- header

    -- Divider
    Gui:beginStackContainer()
    Gui:setFixedSize(CARD_W - 3, 1)
    Gui:setBackgroundColor(RULE_COL)
    Gui:endContainer()

    -- Body
    Gui:beginVerticalContainer()
    Gui:setFixedWidth(CARD_W - 3)
    Gui:setPadding(11, 8)
    Gui:setSpacing(5)

    -- Stats
    for _, st in ipairs(data.stats) do
        local vCol = st.tone == "good" and GOOD_COL or (st.tone == "warn" and WARN_COL or VALUE_COL)
        Gui:beginStackContainer()
        Gui:setFixedWidth(INNER_W)
        Gui:text(st.label, Cache.Font("TitilliumWeb", 11), LABEL_COL)
        Gui:setAlignment(AlignHorizontal.Left, AlignVertical.Center)
        Gui:text(st.value, Cache.Font("FiraMono", 11), vCol)
        Gui:setAlignment(AlignHorizontal.Right, AlignVertical.Center)
        Gui:endContainer()
    end

    -- Active ability callout
    if data.ability then
        Gui:beginStackContainer()
        Gui:setFixedWidth(INNER_W)
        Gui:setPadding(7, 5)
        Gui:setBackgroundColor(ABIL_BG)
        Gui:setBorderWidth(1)
        Gui:setBorderColor(ABIL_BORDER)
        Gui:text(data.ability, Cache.Font("TitilliumWebSemiBold", 11), ABIL_TEXT)
        Gui:endContainer()
    end

    -- Description
    if data.description and #data.description > 0 then
        Gui:beginStackContainer()
        Gui:setFixedSize(INNER_W, 1)
        Gui:setBackgroundColor(RULE_COL)
        Gui:endContainer()
        Gui:text(clipText(data.description, 110), Cache.Font("TitilliumWeb", 11), DESC_COL)
    end

    -- Footer: Origin + Mass / Base Value
    Gui:beginStackContainer()
    Gui:setFixedSize(INNER_W, 1)
    Gui:setBackgroundColor(RULE_COL)
    Gui:endContainer()

    Gui:beginStackContainer()
    Gui:setFixedWidth(INNER_W)
    Gui:text(data.origin, Cache.Font("FiraMono", 10), FOOTER_COL)
    Gui:setAlignment(AlignHorizontal.Left, AlignVertical.Center)
    Gui:text(data.massText .. " · " .. data.priceText, Cache.Font("FiraMono", 10), VALUE_COL)
    Gui:setAlignment(AlignHorizontal.Right, AlignVertical.Center)
    Gui:endContainer()

    Gui:endContainer() -- body
    Gui:endContainer() -- content col
    Gui:endContainer() -- card
    Gui:endLayer()     -- screen overlay
end

return ItemTooltip
