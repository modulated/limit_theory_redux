local S = require("UI.HmGui.Views.Gameplay.StationTabs.Shared")
local Items, PlayerWallet, PlayerCargo = S.Items, S.PlayerWallet, S.PlayerCargo
local MarketSystem, StationTradeSystem = S.MarketSystem, S.StationTradeSystem
local PlayerStations, PlayerFactories, PlayerBlueprints = S.PlayerStations, S.PlayerFactories, S.PlayerBlueprints
local ProductionDefinition, BountyBoard, ContractBoard = S.ProductionDefinition, S.BountyBoard, S.ContractBoard
local MarketEvents, MarketIntel, PriceHistory, StolenGoods = S.MarketEvents, S.MarketIntel, S.PriceHistory, S.StolenGoods
local ShipFittingSystem, PlayerFleet, Hulls = S.ShipFittingSystem, S.PlayerFleet, S.Hulls
local StationFrame, Sfx, state = S.StationFrame, S.Sfx, S.state
local C, F = StationFrame.C, StationFrame.F
local px, txt, cell = StationFrame.px, StationFrame.txt, StationFrame.cell
local grouped, clip = StationFrame.grouped, StationFrame.clip
local button, rule = StationFrame.button, StationFrame.rule
local RIGHT = AlignHorizontal.Right
local game, stationKey, notify = S.game, S.stationKey, S.notify
local lawfulLimit, numberField = S.lawfulLimit, S.numberField
local buyNow, sellNow, placeOrder, move = S.buyNow, S.sellNow, S.placeOrder, S.move
local marketFill, ownerName = S.marketFill, S.ownerName

local StationTabs = {}
------------------------------------------------------------------------------
-- Contracts: what this station asks for (couriers, procurement, mining,
-- escorts) above, your contracts below with the way to hand them in; the
-- one picked on the right.

local function kindColor(kind)
    local c = ContractBoard.kindColor(kind)
    return Color(c[1], c[2], c[3], 1)
end

local function clock(seconds)
    seconds = math.max(0, seconds)
    return string.format("%d:%02d", math.floor(seconds / 60), math.floor(seconds % 60))
end

--- Where a contract is handed in, for the lists.
local function contractWhere(g, k)
    if k.kind == "escort" then
        local r = k.record
        local c = r and r.convoy
        if c and c.ambushed then return "Under attack!", C.AMBER end
        if c and c.hold then return "Waiting for you to escort it", C.SUB end
        return "Under way to " .. ((k.escortTo and k.escortTo.label) or "?"), C.SUB
    end
    if ContractBoard.isMark(k.kind) then
        local r = k.record
        return (r and not r.dead and not r.removed) and "The mark is on your HUD" or "The mark is gone", C.SUB
    end
    local key, label, system = ContractBoard.handInAt(k)
    if key == stationKey() then return "Hand in here", C.GREEN end
    if system ~= g.currentSystemId then
        local j = BountyBoard.jumpsBetween(g.galaxy, g.currentSystemId, system)
        local s = g.galaxy and g.galaxy.systems[system]
        return string.format("At %s in %s, %s", label or "?", s and s.name or "?",
            j and (j .. (j == 1 and " jump" or " jumps")) or "?"), C.SUB
    end
    return "At " .. (label or "?") .. " (on your HUD)", C.SUB
end

function StationTabs.contracts(station, W, H)
    local st = state.contracts
    local g = game()
    local dock = g.docked
    local offers = ContractBoard:board(g, dock)
    local contracts = ContractBoard.contracts
    local maxC = Config.game.contracts.maxActive
    local detailW = 460
    local leftW = W - detailW - 24
    st.index = math.max(1, math.min(st.index or 1, math.max(1, #offers)))

    local bottomH = math.max(250, math.floor(H * 0.42))
    local tableH = H - bottomH - 16

    Gui:beginVerticalContainer()
    Gui:setFixedSize(px(leftW), px(H))
    Gui:setSpacing(px(16))

    -- What the station asks for
    local drawnAt = ContractBoard.boards[dock and dock.key or ""] and ContractBoard.boards[dock.key].drawnAt or 0
    StationFrame.panel(leftW, tableH)
    StationFrame.titleBar("STATION REQUESTS", string.format("%d posted  Â·  new ones in %s", #offers,
        clock(Config.game.contracts.refresh - ((g.simTime or 0) - drawnAt))), function()
        txt(string.format("DONE %d", ContractBoard.completed), F.MONO, 13, C.SUB)
    end)
    local titleW = leftW - 40 - 150 - 110 - 140 - 48
    StationFrame.columns({ { 150, "KIND" }, { titleW, "REQUEST" }, { 110, "TIME", RIGHT }, { 140, "REWARD", RIGHT } })
    local visible = math.max(1, math.floor((tableH - 62 - 36 - 20) / 58))
    local first, last = StationFrame.list("contracts", #offers, visible, 58)
    if #offers == 0 then
        Gui:beginStackContainer()
        Gui:setPadding(px(20), px(14))
        txt("Nothing asked for just now.", F.BODY, 14, C.DIM)
        Gui:endContainer()
    end
    for i = first, last do
        local o = offers[i]
        local kc = kindColor(o.kind)
        local _, click = StationFrame.row(58, st.index == i)
        Gui:beginHorizontalContainer()
        Gui:setFixedWidth(px(150))
        Gui:setChildrenAlignment(AlignHorizontal.Left, AlignVertical.Center)
        Gui:setSpacing(px(8))
        Gui:beginStackContainer()
        Gui:setFixedSize(px(8), px(8))
        Gui:setBackgroundColor(kc)
        Gui:endContainer()
        txt(ContractBoard.KIND_NAMES[o.kind]:upper(), F.HEAD, 15, kc)
        Gui:endContainer()
        local sub = ContractBoard.carries(o.kind) and string.format("deposit %s CR", grouped(o.collateral))
            or (ContractBoard.isMark(o.kind) and (o.kind == "hit" and "a security captain: a serious crime" or "a trader: a crime"))
            or (o.kind == "escort" and string.format("%d ambush%s expected", o.ambushes, o.ambushes == 1 and "" or "es"))
            or (o.rare and "rare here: premium pay" or "for this station")
        StationFrame.twoLine(titleW, clip(o.title, 52), sub, C.TEXT, F.HEAD_SEMI)
        cell(110, clock(o.duration), F.MONO, 14, C.SUB, RIGHT)
        cell(140, grouped(o.reward), F.MONO, 15, C.AMBER, RIGHT)
        StationFrame.endRow()
        if click then st.index = i end
    end
    StationFrame.endList()
    StationFrame.more(#offers, last)
    StationFrame.endPanel()

    -- Your contracts
    StationFrame.panel(leftW, bottomH)
    StationFrame.titleBar("MY CONTRACTS", string.format("%d of %d", #contracts, maxC), nil, 17)
    local rowH = 56
    local myVisible = math.max(1, math.floor((bottomH - 62 - 10) / (rowH + 8)))
    local mf, ml = StationFrame.list("mycontracts", #contracts, myVisible, rowH + 8)
    if #contracts == 0 then
        Gui:beginStackContainer()
        Gui:setPadding(px(16), px(12))
        StationFrame.para(leftW - 32, "None. Take one from the requests above. Where to hand it in shows on the HUD "
            .. "and in this list; goods count from your hold and your hangar at that station.", 13, C.DIM)
        Gui:endContainer()
    end
    for i = mf, ml do
        local k = contracts[i]
        if k then
            local kc = kindColor(k.kind)
            local can, why = false, nil
            if k.kind ~= "escort" then can, why = ContractBoard:canDeliver(g, dock, k) end
            Gui:beginHorizontalContainer()
            Gui:setFixedSize(px(leftW - 32), px(rowH))
            Gui:setBackgroundColor(C.BG)
            Gui:setBorderWidth(1)
            Gui:setBorderColor(C.RULE)
            Gui:setPadding(px(12), 0)
            Gui:setChildrenAlignment(AlignHorizontal.Left, AlignVertical.Center)
            Gui:setSpacing(px(12))
            Gui:beginVerticalContainer()
            Gui:setFixedWidth(px(leftW - 32 - 24 - 150 - 140 - 24))
            txt(clip(k.title or "?", 64), F.HEAD_SEMI, 14, kc)
            local where, wc = contractWhere(g, k)
            if why and why:find("on hand") then where = where .. "  Â·  " .. why end
            if k.expiresAt then where = where .. "  Â·  " .. clock(k.expiresAt - (g.simTime or 0)) .. " left" end
            txt(where, F.BODY, 12, wc)
            Gui:endContainer()
            cell(150, grouped(k.reward) .. " CR", F.MONO, 14, C.AMBER, RIGHT)
            Gui:beginStackContainer()
            Gui:setFixedWidth(px(140))
            Gui:setAlignment(AlignHorizontal.Right, AlignVertical.Center)
            if k.kind ~= "escort" then
                if button(can and "HAND IN" or "ABANDON", { height = 30, size = 11, pad = 8,
                        kind = can and "primary" or nil }) then
                    if can then
                        local ok, err = ContractBoard:deliver(g, dock, k)
                        g:notify(ok and string.format("Contract done: +%s%s.", PlayerWallet.format(k.reward),
                            (k.collateral or 0) > 0 and string.format(" (deposit of %s back)", PlayerWallet.format(k.collateral)) or "")
                            or ("Cannot hand it in: " .. (err or "no")), ok and { 0.45, 0.95, 0.6 } or { 1.0, 0.4, 0.3 })
                    else
                        k.expiresAt = g.simTime or 0 -- lapses (a courier's deposit with it) on the next step
                        g:notify("Contract abandoned" .. ((k.collateral or 0) > 0 and ": the deposit is forfeit." or "."),
                            { 1.0, 0.6, 0.35 })
                    end
                end
            end
            Gui:endContainer()
            Gui:endContainer()
        end
    end
    StationFrame.endList()
    StationFrame.more(#contracts, ml, 16)
    StationFrame.endPanel()
    Gui:endContainer()

    -- The one picked
    local o = offers[st.index]
    StationFrame.panel(detailW, H, { pad = 24, padY = 22, spacing = 14 })
    if not o then
        txt("Nothing selected.", F.BODY, 15, C.DIM)
        StationFrame.endPanel()
        return
    end
    local kc = kindColor(o.kind)
    txt(ContractBoard.KIND_NAMES[o.kind]:upper() .. " CONTRACT", F.HEAD, 16, kc)
    StationFrame.para(detailW - 48, o.title, 22, C.TEXT)
    rule()
    local function pair(label, value, color)
        Gui:beginStackContainer()
        Gui:setFixedWidth(px(detailW - 48))
        txt(label, F.BODY_SEMI, 12, C.DIM)
        Gui:setAlignment(AlignHorizontal.Left, AlignVertical.Center)
        txt(value, F.BODY_SEMI, 14, color or C.TEXT)
        Gui:setAlignment(AlignHorizontal.Right, AlignVertical.Center)
        Gui:endContainer()
    end
    local item = o.itemId and Items:getDefinition(o.itemId)
    pair("FROM", o.issuerLabel or "-")
    pair("TIME", clock(o.duration))
    local note
    if ContractBoard.isMark(o.kind) then
        pair("MARK", o.markName or "?")
        pair("ESCORTS", tostring(o.escorts or 0), C.AMBER)
        note = "The mark is out there in this system when you accept: on your HUD. Destroy it before the time runs "
            .. "out; paid on the kill. It is a crime, and the law will know. Leave the system and the job is off."
    elseif ContractBoard.carries(o.kind) then
        local tonnes = o.units * (item and item.mass or 5)
        pair("TO", string.format("%s%s", o.destLabel or "?", o.jumps > 0 and string.format(", %d jump%s", o.jumps,
            o.jumps == 1 and "" or "s") or ", this system"))
        pair("CARGO", o.kind == "smuggle" and string.format("%d %s, %d t", o.units, item and item.displayName or "?", tonnes)
            or string.format("%d packages, %d t", o.units, tonnes))
        pair("DEPOSIT", grouped(o.collateral) .. " CR", C.AMBER)
        local free = PlayerCargo:get():getFreeMass()
        pair("ROOM IN YOUR HOLD", string.format("%d t", math.floor(free)), free >= tonnes and C.GREEN or C.RED)
        note = o.kind == "smuggle"
            and ("Contraband, in your hold now. A contact at the station named takes it. Keep clear of security: a "
                .. "scan confiscates it, and the deposit with it. Cloaking stops a scan.")
            or ("The cargo goes in your hold now. Hand it in at the station named, before the time is up, for the "
                .. "reward and your deposit back. Late, or with the ship lost, the deposit is forfeit.")
    elseif o.kind == "procure" or o.kind == "mining" then
        local have = PlayerCargo:get():count(o.itemId)
        local hangar = dock and dock.key and PlayerFactories:hangar(dock.key)
        have = have + (hangar and hangar:count(o.itemId) or 0)
        pair("WANTED", string.format("%d %s", o.units, item and item.displayName or "?"))
        pair("YOU HAVE HERE", tostring(have), have >= o.units and C.GREEN or C.SUB)
        if item and item.startEquilibriumPrice then
            pair("MARKET VALUE", grouped(o.units * item.startEquilibriumPrice) .. " CR")
        end
        note = o.kind == "mining" and (o.rare and "No belt in this system holds it: look in the systems around, or buy it there."
            or "Mined in this system's belts. Bring it here, in your hold or your hangar.")
            or "Bought anywhere or made: bring it here, in your hold or your hangar, before the time is up."
    elseif o.kind == "escort" then
        pair("TO", o.escortTo and o.escortTo.label or "?")
        pair("TRADER", "'" .. o.convoy .. "'")
        pair("AMBUSHES", string.format("%d expected", o.ambushes), C.AMBER)
        note = "The trader launches when you accept and keeps pace with you -- at warp speed too -- but waits while you "
            .. "are away. Pirates hold it up until they are beaten off. Paid when it arrives; lost if it is, or if you "
            .. "leave the system."
    end
    rule()
    pair("REWARD", grouped(o.reward) .. " CR", C.AMBER)
    pair("STANDING", string.format("+%.2f with the station's owners", Config.game.contracts.standing), C.GREEN)
    rule()
    StationFrame.para(detailW - 48, note or "", 13, C.DIM)
    local blockReason = nil
    if #contracts >= maxC then
        blockReason = string.format("Contract limit reached (%d / %d active).", #contracts, maxC)
    elseif ContractBoard.carries(o.kind) then
        local tonnes = o.units * (item and item.mass or 5)
        local free = PlayerCargo:get():getFreeMass()
        if not PlayerWallet:has(o.collateral or 0) then
            blockReason = string.format("Need %s CR for the deposit.", grouped(o.collateral or 0))
        elseif free < tonnes then
            blockReason = string.format("Not enough hold space (%d t needed, %d t free).", tonnes, math.floor(free))
        end
    end
    if blockReason then
        Gui:beginHorizontalContainer()
        Gui:setPadding(px(12), px(10))
        Gui:setBackgroundColor(Color(C.RED.r, C.RED.g, C.RED.b, 0.12))
        Gui:setBorderWidth(1)
        Gui:setBorderColor(C.RED)
        StationFrame.para(detailW - 76, blockReason, 13, C.RED)
        Gui:endContainer()
    end
    if button("ACCEPT CONTRACT", { kind = "primary", width = detailW - 48, height = 52, size = 17,
            enabled = blockReason == nil }) then
        local ok, why = ContractBoard:accept(g, dock, o)
        g:notify(ok and ("Contract taken: " .. o.title) or ("Cannot take it: " .. (why or "no")),
            ok and { 0.45, 0.95, 0.6 } or { 1.0, 0.4, 0.3 })
    end
    StationFrame.endPanel()
end


return StationTabs.contracts
