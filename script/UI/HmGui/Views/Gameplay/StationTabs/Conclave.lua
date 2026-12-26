local S = require("UI.HmGui.Views.Gameplay.StationTabs.Shared")
local Copy = require("Shared.Copy")
local Fittings = require("Shared.Registries.Fittings")
local Observatories = require("Modules.Exploration.Managers.Observatories")
local Items, PlayerWallet, PlayerFactories = S.Items, S.PlayerWallet, S.PlayerFactories
local StationFrame = S.StationFrame
local C, F = StationFrame.C, StationFrame.F
local px, cell = StationFrame.px, StationFrame.cell
local button = StationFrame.button
local RIGHT = AlignHorizontal.Right
local stationKey, notify = S.stationKey, S.notify

local StationTabs = {}
------------------------------------------------------------------------------
-- The Astral Conclave's counter, at its observatories (Observatories): the
-- instruments nobody else sells, into the hangar here.

---@type { fitting: FittingDefinition, item: ItemDefinition }[]|nil
local instruments = nil

---@return { fitting: FittingDefinition, item: ItemDefinition }[]
local function forSale()
    if not instruments then
        instruments = {}
        for _, fitting in ipairs(Fittings:getAll()) do
            local item = fitting.conclave and Items:getDefinition(fitting.itemId)
            if item then instruments[#instruments + 1] = { fitting = fitting, item = item } end
        end
    end
    return instruments
end

---@param item ItemDefinition
---@param price number
---@param hangar StockComponent
local function buy(item, price, hangar)
    if not PlayerWallet:remove(price, item.displayName) then return end
    hangar:add(item.id, 1)
    notify(string.format("%s bought: in your storage here. Fit it on the %s tab.", item.displayName,
        Copy.stationTabLabel("refit")), true, "trade_buy")
end

---@param _station Entity
---@param W number
---@param H number
function StationTabs.conclave(_station, W, H)
    local key = stationKey()
    local hangar = key and PlayerFactories:hangar(key)
    local goods = forSale()
    local priceW, buyW = 130, 130
    local bodyW = W - 2 * StationFrame.BODY_PAD
    local nameW = bodyW - priceW - buyW - 2 * 12

    StationFrame.panel(W, H)
    StationFrame.titleBar(Observatories.name, "instruments  ·  bought goods go to your storage here")
    StationFrame.body(18)
    for _, entry in ipairs(goods) do
        local item, fitting = entry.item, entry.fitting
        local price = item.startEquilibriumPrice or 5000
        Gui:beginHorizontalContainer()
        Gui:setFixedHeight(px(56))
        Gui:setChildrenAlignment(AlignHorizontal.Left, AlignVertical.Center)
        Gui:setSpacing(px(12))
        StationFrame.itemTwoLine(nameW, item, string.format("a module  ·  in your storage %d",
            hangar and hangar:count(item.id) or 0), 40)
        cell(priceW, StationFrame.credits(price), F.MONO, 15, C.VALUE, RIGHT)
        Gui:beginHorizontalContainer()
        Gui:setFixedWidth(px(buyW))
        Gui:setChildrenAlignment(AlignHorizontal.Right, AlignVertical.Center)
        if button("BUY", { width = StationFrame.split(110, 1)[1], height = 34, size = StationFrame.type.caption,
                kind = "primary", enabled = hangar ~= nil and PlayerWallet:has(price) }) and hangar then
            buy(item, price, hangar)
        end
        Gui:endContainer()
        Gui:endContainer()
        for _, attr in ipairs(fitting:attributes()) do
            StationFrame.para(bodyW, string.format("%s  %s", attr.label, attr.value), 14, C.VALUE)
        end
        StationFrame.para(bodyW, fitting.description or "", 14, C.SUB)
        StationFrame.para(bodyW, item.description or "", 13, C.DIM)
    end
    StationFrame.endBody()
    StationFrame.endPanel()
end

return StationTabs.conclave
