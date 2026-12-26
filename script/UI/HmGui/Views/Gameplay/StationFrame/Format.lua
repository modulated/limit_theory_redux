-- Pure numeric, credit, volume, rate, duration, truncation, and text
-- formatting helpers for StationFrame.

local EdgeStyle = require("UI.HmGui.Styles.EdgeStyle")
local PlayerWallet = require("Modules.Economy.Managers.PlayerWallet")
local Copy = require("Shared.Copy")
local ItemTiers = require("Shared.Definitions.ItemTiers")
local State = require("UI.HmGui.Views.Gameplay.StationFrame.State")

local F = State.F
local UNITS = State.UNITS
local px = State.px
local resolveFont = State.font

local Format = {}

---@param n number
---@return string 1,234,567
local function grouped(n)
    n = tonumber(n) or 0
    local neg = n < 0
    local s = tostring(math.floor(math.abs(n) + 0.5))
    s = s:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
    return (neg and "-" or "") .. s
end
Format.grouped = grouped

--- Compact credit formatting ("9,500 cr", "102k cr", "1.25M cr")
---@param n number
---@return string
function Format.credits(n)
    return PlayerWallet.format(n or 0)
end

--- A count, compact: "950", "9,500", "102k", "1.25M"
---@param n number
---@return string
function Format.compact(n)
    return PlayerWallet.formatNumber(n or 0)
end

--- Signed compact credit formatting ("+102k cr", "-12.5k cr")
---@param n number
---@return string
function Format.creditsSigned(n)
    n = tonumber(n) or 0
    return (n >= 0 and "+" or "") .. PlayerWallet.format(n)
end

--- Full-precision grouped credit formatting ("9,500 cr", "125,400 cr")
---@param n number
---@return string
function Format.creditsExact(n)
    return grouped(n or 0) .. " cr"
end

--- Cargo hold / item volume formatting ("400 m³", "1,200 m³")
---@param n number
---@return string
function Format.volume(n)
    return grouped(n or 0) .. " m³"
end

--- Signed cargo hold volume delta formatting ("+400 m³", "-150 m³")
---@param n number
---@return string
function Format.volumeSigned(n)
    n = tonumber(n) or 0
    return (n >= 0 and "+" or "") .. grouped(n) .. " m³"
end

--- Hourly rate formatting for a value ("40 /h", "+2.5% /h")
---@param value string|number
---@return string
function Format.perHour(value)
    local s = type(value) == "number" and grouped(value) or tostring(value or 0)
    return s .. " /h"
end

--- Compact hourly credit rate ("9,500 cr/h", "102k cr/h", "0 cr/h")
---@param n number
---@return string
function Format.creditsPerHour(n)
    return PlayerWallet.formatNumber(n or 0) .. " cr/h"
end

--- Signed compact hourly credit rate ("+102k cr/h", "-12.5k cr/h")
---@param n number
---@return string
function Format.creditsPerHourSigned(n)
    n = tonumber(n) or 0
    return (n >= 0 and "+" or "") .. PlayerWallet.formatNumber(n) .. " cr/h"
end

--- Countdown or duration formatting ("5:04", or "1h 05m" at 3600s+).
--- Guards nil inputs and clamps negative values to zero.
---@param seconds number|nil
---@return string
function Format.clock(seconds)
    local s = math.max(0, seconds or 0)
    if s >= 3600 then
        return string.format("%dh %02dm", math.floor(s / 3600), math.floor((s % 3600) / 60))
    end
    return string.format("%d:%02d", math.floor(s / 60), math.floor(s % 60))
end

--- Truncate `s` to fit within `width` design pixels in `fontName` at `size`
--- (or semantic role from `StationFrame.type`), appending "…" when truncated.
---@param s string|nil
---@param width number design pixels
---@param fontName? string font name from `StationFrame.F` (default `F.BODY`)
---@param size? number|string design size or semantic role (default `StationFrame.type.body`)
---@return string
function Format.truncate(s, width, fontName, size)
    local text = tostring(s or "")
    if text == "" or not width or width <= 0 then return "" end
    local font = resolveFont(fontName or F.BODY, size or State.type.body)
    return EdgeStyle.truncate(text, font, px(width))
end

--- Truncate `s` with `EdgeStyle.truncate` while preserving `prefix` and `suffix`
--- within `width` design pixels.
---@param prefix string
---@param s string|nil
---@param suffix string
---@param width number design pixels
---@param fontName? string font name from `StationFrame.F` (default `F.BODY`)
---@param size? number|string design size or semantic role (default `StationFrame.type.body`)
---@return string
function Format.truncateAffix(prefix, s, suffix, width, fontName, size)
    if not width or width <= 0 then return "" end
    local text = tostring(s or "")
    local font = resolveFont(fontName or F.BODY, size or State.type.body)
    local fixedW = math.ceil(font:getSize(prefix .. suffix).z)
    local availW = math.max(0, px(width) - fixedW)
    return prefix .. EdgeStyle.truncate(text, font, availW) .. suffix
end

--- Format a station action failure message with an optional reason.
--- When `reason` is missing or blank, returns a plain fallback sentence.
---@param prefix string
---@param reason string|nil
---@return string
function Format.failureText(prefix, reason)
    local detail = type(reason) == "string" and reason:match("^%s*(.-)%s*$") or ""
    if detail ~= "" then
        return prefix .. ": " .. detail
    end
    return prefix .. ". Action unavailable."
end

--- Format a count with its singular or plural noun ("1 stack", "0 stacks", "3 rounds").
---@param n number
---@param singular string
---@param plural? string
---@return string
function Format.plural(n, singular, plural)
    return Copy.plural(n, singular, plural)
end

--- An item's colour by its tier (color-blind-safe 5-tier palette)
---@param item ItemRef|nil ItemDefinition, FittingDefinition, or item id
---@return Color
function Format.itemColor(item)
    return ItemTiers.colorOf(item)
end

--- Two letters for an item's badge: its words' initials, or its first two
---@param name string
---@return string
function Format.itemCode(name)
    ---@type string[]
    local words = {}
    for w in tostring(name):gmatch("[%a%d]+") do words[#words + 1] = w end
    if #words >= 2 then return (words[1]:sub(1, 1) .. words[2]:sub(1, 1)):upper() end
    return tostring(name):sub(1, 2):upper()
end

-- Words kept in capitals when a label is put in sentence case
local ACRONYMS = {
    ai = "AI", hq = "HQ", xl = "XL", id = "ID", ok = "OK", eta = "ETA",
    ii = "II", iii = "III", iv = "IV",
}

---@param sp string
---@param unit string
---@return string
local function stripNumericUnit(sp, unit)
    local clean = unit:match("^([^%)%,%;%!%?]+)")
    if clean and UNITS[clean] then return "" end
    return sp .. unit
end

---@param tok string
---@return string
local function lowerSentenceToken(tok)
    if tok:find("^%d") then return tok end
    local low = tok:lower()
    return ACRONYMS[low] or low
end

---@param pre string
---@param c string
---@return string
local function capitalizeLeading(pre, c)
    return pre .. c:upper()
end

--- A label written in capitals, in sentence case ("THIS BASE (3)" ->
--- "This base (3)", "WAR" -> "War", "PACT 5k cr" -> "Pact 5k cr"):
--- capitals are for the small section labels only (`label`, `columns`,
--- `pair`). Genuine mixed-case text is left as is.
---@param s string
---@return string
function Format.sentence(s)
    s = tostring(s or "")
    if not s:find("%u") then return s end
    local probe = s:gsub("[%+%-%(]?%d[%d,%.]*[kMB]?(%s*)(%S*)", stripNumericUnit)
    if probe:find("%l") then return s end
    local out = s:gsub("[%d%a]+", lowerSentenceToken)
    return (out:gsub("^(%W*)(%l)", capitalizeLeading))
end

return Format
