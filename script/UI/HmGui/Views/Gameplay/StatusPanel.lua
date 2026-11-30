-- Top left of the flight HUD: where you are and how the ship is.
--
--   WATAHUSATTE
--   SECURE SPACE
--   Patrolled; pirates keep to the belts.
--   SHIELD  [==========]  100 / 100
--   HULL    [=======   ]  280 / 400
--
-- The hull bar goes amber under half and red under a quarter. Hidden with
-- the HUD, on the maps, docked and in the pause menu.

local CoreComponents = require("Modules.Core.Components")
local ConstructComponents = require("Modules.Constructs.Components")
local ContractBoard = require("Modules.Economy.Managers.ContractBoard")
local PlayerCargo = require("Modules.Economy.Managers.PlayerCargo")
local UniverseScaleConfig = require("Config.Gen.UniverseScaleConfig")

local StatusPanel = {}

local WHITE = Color(0.92, 0.96, 1.00, 1.0)
local DIM = Color(0.62, 0.70, 0.78, 1.0)
local BG = Color(0.02, 0.04, 0.08, 0.68)
local BORDER = Color(0.10, 0.60, 1.00, 0.30)
local TROUGH = Color(0.04, 0.06, 0.09, 0.85)
local EDGE = Color(0.20, 0.28, 0.36, 0.9)
local SHIELD = Color(0.31, 0.82, 0.91, 1.0)
local HULL_OK = Color(0.36, 0.84, 0.54, 1.0)
local HULL_LOW = Color(0.95, 0.66, 0.23, 1.0)
local HULL_BAD = Color(1.00, 0.36, 0.30, 1.0)

local WIDTH = 306

local function hudScale()
    return math.max(0.7, math.min(1.3, Window:height() / 1080)) * GameState.ui.hudScale
end

local function font(name, size)
    return Cache.Font(name, size)
end

--- Wrap a line of text by hand at about `chars` characters
local function wrap(text, chars)
    local lines, line = {}, ""
    for word in tostring(text or ""):gmatch("%S+") do
        if #line + #word + 1 > chars and #line > 0 then
            lines[#lines + 1] = line
            line = word
        else
            line = #line > 0 and (line .. " " .. word) or word
        end
    end
    if #line > 0 then lines[#lines + 1] = line end
    return lines
end

local function bar(label, cur, max, color)
    Gui:beginHorizontalContainer()
    Gui:setChildrenAlignment(AlignHorizontal.Left, AlignVertical.Center)
    Gui:setSpacing(8)
    Gui:beginStackContainer()
    Gui:setFixedWidth(56)
    Gui:text(label, font("TitilliumWebSemiBold", 12), DIM)
    Gui:setAlignment(AlignHorizontal.Left, AlignVertical.Center)
    Gui:endContainer()
    local frac = max > 0 and math.max(0, math.min(1, cur / max)) or 0
    Gui:beginStackContainer()
    Gui:setFixedSize(170, 12)
    Gui:setBackgroundColor(TROUGH)
    Gui:setBorderWidth(1)
    Gui:setBorderColor(EDGE)
    if frac > 0 then
        Gui:beginStackContainer()
        Gui:setAlignment(AlignHorizontal.Left, AlignVertical.Stretch)
        Gui:setPercentWidth(math.max(1, frac * 100))
        Gui:setBackgroundColor(color)
        Gui:endContainer()
    end
    Gui:endContainer()
    Gui:text(string.format("%d / %d", math.floor(cur + 0.5), math.floor(max + 0.5)),
        font("FiraMono", 12), frac < 0.25 and color or WHITE)
    Gui:endContainer()
end

local function clip(str, max)
    str = tostring(str or "")
    if #str <= max then return str end
    return str:sub(1, max - 1) .. "…"
end

local function formatClock(seconds)
    seconds = math.max(0, math.floor(seconds or 0))
    return string.format("%d:%02d", math.floor(seconds / 60), seconds % 60)
end

--- Live status line and color for an active station contract in flight.
local function contractStatus(game, k)
    if k.kind == "escort" then
        local c = k.record and k.record.convoy
        local dest = k.escortTo and k.escortTo.label or "destination"
        if not c or (k.record and (k.record.dead or k.record.removed)) then
            return "Convoy lost", HULL_BAD
        elseif c.ambushed then
            return "Under attack — defend convoy!", HULL_BAD
        elseif c.hold then
            local distStr = (c.escortDist and c.escortDist < math.huge)
                and (" (" .. UniverseScaleConfig:formatDistance(c.escortDist) .. ")") or ""
            return "Waiting for escort" .. distStr, HULL_LOW
        else
            local remStr = (c.remaining and c.remaining > 0)
                and (" · " .. UniverseScaleConfig:formatDistance(c.remaining)) or ""
            return "Escorting → " .. clip(dest, 22) .. remStr, HULL_OK
        end
    elseif ContractBoard.isMark(k.kind) then
        if k.record and not k.record.dead and not k.record.removed then
            return "Target active in system", HULL_BAD
        end
        return "Locate target in system", HULL_LOW
    elseif ContractBoard.carries(k.kind) then
        local hold = PlayerCargo:get()
        local have = k.itemId and hold:count(k.itemId) or 0
        local dest = k.destLabel or "?"
        if k.destSystem and k.destSystem ~= game.currentSystemId and k.destSystemName then
            dest = dest .. ", " .. k.destSystemName
        end
        if have < (k.units or 0) then
            return string.format("Missing cargo (%d/%d) · %s", have, k.units or 0, clip(dest, 18)), HULL_BAD
        end
        return "Deliver → " .. clip(dest, 30), SHIELD
    else
        local hold = PlayerCargo:get()
        local have = k.itemId and hold:count(k.itemId) or 0
        local need = k.units or 0
        local issuer = k.issuerLabel or "?"
        if have >= need then
            return "Ready — return to " .. clip(issuer, 22), HULL_OK
        end
        return string.format("%d / %d in hold · %s", have, need, clip(issuer, 20)), DIM
    end
end

local function renderContracts(game)
    local contracts = ContractBoard.contracts
    if not contracts or #contracts == 0 then return end
    if game.windowsShowing and game:windowsShowing() then return end

    local now = game.simTime or 0
    Gui:beginVerticalContainer()
    Gui:setFixedWidth(WIDTH)
    Gui:setPadding(12, 9)
    Gui:setSpacing(5)
    Gui:setBackgroundColor(BG)
    Gui:setBorderWidth(1)
    Gui:setBorderColor(BORDER)

    Gui:beginStackContainer()
    Gui:setFixedWidth(WIDTH - 24)
    Gui:text("ACTIVE CONTRACTS", font("RajdhaniBold", 14), WHITE)
    Gui:setAlignment(AlignHorizontal.Left, AlignVertical.Center)
    Gui:text(tostring(#contracts), font("FiraMono", 12), DIM)
    Gui:setAlignment(AlignHorizontal.Right, AlignVertical.Center)
    Gui:endContainer()

    for _, k in ipairs(contracts) do
        local kc = ContractBoard.KIND_COLORS and ContractBoard.KIND_COLORS[k.kind]
        local titleColor = kc and Color(kc[1], kc[2], kc[3], 1) or WHITE
        local statusText, statusColor = contractStatus(game, k)
        local left = k.expiresAt and (k.expiresAt - now) or nil

        Gui:beginVerticalContainer()
        Gui:setFixedWidth(WIDTH - 24)
        Gui:setSpacing(1)

        Gui:beginStackContainer()
        Gui:setFixedWidth(WIDTH - 24)
        Gui:text(clip(k.title or "Contract", 30), font("TitilliumWebSemiBold", 13), titleColor)
        Gui:setAlignment(AlignHorizontal.Left, AlignVertical.Center)
        if left then
            local tc = left < 120 and HULL_BAD or (left < 300 and HULL_LOW or DIM)
            Gui:text(formatClock(left), font("FiraMono", 11), tc)
            Gui:setAlignment(AlignHorizontal.Right, AlignVertical.Center)
        end
        Gui:endContainer()

        Gui:text(statusText, font("TitilliumWeb", 12), statusColor)
        Gui:endContainer()
    end

    Gui:endContainer()
end

function StatusPanel.render()
    local game = Meridian
    if not (game and game.playerShip and game.playerShip:isValid() and game.isTravelGame and game:isTravelGame())
        or game.docked or game.hudHidden or (game.mapMode or 0) ~= 0 or game.pauseMenuOpen then
        return
    end

    Gui:beginStackContainer()
    Gui:setScale(hudScale())
    Gui:setAlignment(AlignHorizontal.Stretch, AlignVertical.Stretch)
    Gui:setChildrenAlignment(AlignHorizontal.Left, AlignVertical.Top)
    Gui:setPadding(24, 22)

    Gui:beginVerticalContainer()
    Gui:setSpacing(8)

    Gui:beginVerticalContainer()
    Gui:setFixedWidth(WIDTH)
    Gui:setPadding(12, 10)
    Gui:setSpacing(2)
    Gui:setBackgroundColor(BG)
    Gui:setBorderWidth(1)
    Gui:setBorderColor(BORDER)

    -- Where
    local system = game.galaxy and game.galaxy.systems and game.galaxy.systems[game.currentSystemId]
    local level = game.currentHostility and game:currentHostility()
    if system then
        Gui:text(system.name:upper(), font("RajdhaniBold", 22), WHITE)
    end
    if level then
        local c = level.color or { 1, 1, 1 }
        Gui:text(level.name:upper() .. " SPACE", font("RajdhaniBold", 14), Color(c[1], c[2], c[3], 1))
        for _, l in ipairs(wrap(level.description, 40)) do
            Gui:text(l, font("TitilliumWeb", 12), DIM)
        end
    end

    -- The law: stars here, and the fine that clears them
    local Wanted = require("Modules.NPC.Wanted")
    local stars = Wanted:stars()
    if stars > 0 then
        Gui:beginStackContainer()
        Gui:setFixedHeight(6)
        Gui:endContainer()
        Gui:text(string.format("WANTED  %s%s", string.rep("* ", stars), string.rep("- ", 5 - stars)),
            font("RajdhaniBold", 17), Color(1.0, 0.35, 0.3, 1))
        Gui:text(string.format("Fine %s  ·  %s", require("Modules.Economy.Managers.PlayerWallet").format(Wanted:fine()),
            stars >= Config.game.wanted.refuseAt and "lawful stations closed" or "paid on docking"),
            font("TitilliumWeb", 13), DIM)
    end

    -- Shield and Hull bars are now displayed on the central radial flight HUD
    Gui:endContainer()
    renderContracts(game)
    Gui:endContainer()
    Gui:endContainer()
end

return StatusPanel
