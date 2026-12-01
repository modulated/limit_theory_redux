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
-- Industry: Direct Ore Reprocessing, Blueprint Library (with Mastery & BPCs),
-- live material checklist with one-click "Buy Missing", and Active Jobs.

local function recipeCategory(recipe)
    if recipe.class == ProductionDefinition.Class.Drydock then return "ships" end
    local out = recipe.outputs and recipe.outputs[1] and recipe.outputs[1].item
    if out and out.group == "Equipment" then return "gear" end
    if out and out.group == "Constructs" then return "ships" end
    return "parts"
end

local function recipeValue(entries, station)
    local total = 0
    for _, e in ipairs(entries or {}) do
        local p = station and StationTradeSystem:basePrice(station, e.item.id)
            or e.item.startEquilibriumPrice or Config.game.trade.defaultPrice
        total = total + p * e.count
    end
    return math.floor(total + 0.5)
end

function StationTabs.industry(station, W, H)
    local g = game()
    local key = stationKey()
    if not key then
        StationTabs.panelled("INDUSTRY", "not docked", nil, W, H)
        return
    end
    local st = state.industry
    local outpost = PlayerStations.isOwnedKey(key)
    local hangar = PlayerFactories:hangar(key)
    local allRecipes = PlayerFactories:offered(station, key)
    local ores = PlayerFactories:reprocessableOres(station, key)
    local yield, taxRate = PlayerFactories:reprocessRates(station, key)

    local gap = 24
    local leftW = math.floor(W * 0.44)
    local rightW = W - leftW - gap

    -- LEFT PANEL: Manufacturing Blueprints OR Ore Reprocessing
    StationFrame.panel(leftW, H)
    StationFrame.titleBar("INDUSTRY",
        outpost and "your outpost Â· 0% tax"
            or string.format("reprocess %d%% Â· fee %d%%", math.floor(yield * 100 + 0.5), math.floor(taxRate * 100 + 0.5)),
        function()
            if button("BLUEPRINTS", { height = 28, size = 12, pad = 10,
                    kind = st.mode == "manufacture" and "primary" or nil }) then
                st.mode = "manufacture"
            end
            local oreLabel = #ores > 0 and string.format("REPROCESS (%d)", #ores) or "REPROCESS"
            if button(oreLabel, { height = 28, size = 12, pad = 10,
                    kind = st.mode == "reprocess" and "primary" or nil }) then
                st.mode = "reprocess"
            end
            if button("REVERSE ENG.", { height = 28, size = 12, pad = 10,
                    kind = st.mode == "research" and "primary" or nil }) then
                st.mode = "research"
            end
        end)

    if st.mode == "research" then
        local DataResearch = require("Modules.Economy.Managers.DataResearch")
        Gui:beginHorizontalContainer()
        Gui:setAlignment(AlignHorizontal.Stretch, AlignVertical.Top)
        Gui:setPadding(px(20), px(10))
        Gui:setSpacing(px(12))
        Gui:setChildrenAlignment(AlignHorizontal.Left, AlignVertical.Center)
        txt("Decode salvaged data & relics into Blueprint Copies (BPCs), Mk II modules, and Anomaly leads.", F.BODY, 13, C.SUB)
        Gui:endContainer()
        rule()

        local qtyW, actW = 92, 128
        local nameW = leftW - 40 - 32 - qtyW - actW
        StationFrame.columns({
            { nameW, "DATA ITEM & REWARDS" },
            { qtyW, "ON HAND", RIGHT },
            { actW, "ACTION", RIGHT },
        })
        local programs = DataResearch.list(key)
        local listH = H - 180
        StationFrame.beginList("ind_research", listH)
        for _, row in ipairs(programs) do
            local canRun = row.have >= row.program.cost
            StationFrame.beginRow(48, false, nil)
            Gui:beginVerticalContainer()
            Gui:setFixedWidth(px(nameW))
            txt(string.format("%s  (uses %d)", row.def.displayName, row.program.cost), F.BOLD, 14, canRun and C.TEXT or C.DIM)
            txt(row.program.summary, F.UI, 11, C.SUB)
            Gui:endContainer()
            cell(qtyW, tostring(row.have), F.MONO, 14, canRun and C.GREEN or C.DIM, RIGHT)
            Gui:beginHorizontalContainer()
            Gui:setFixedWidth(px(actW))
            Gui:setChildrenAlignment(AlignHorizontal.Right, AlignVertical.Center)
            if button("DECODE", { height = 28, size = 12, pad = 12, kind = canRun and "primary" or nil, enabled = canRun }) then
                local ok, msg = DataResearch.decode(g, key, row.program)
                notify(msg, ok)
            end
            Gui:endContainer()
            StationFrame.endRow()
        end
        StationFrame.endList()
    elseif st.mode == "reprocess" then
        -- Direct Ore Reprocessing view
        Gui:beginHorizontalContainer()
        Gui:setAlignment(AlignHorizontal.Stretch, AlignVertical.Top)
        Gui:setPadding(px(20), px(10))
        Gui:setSpacing(px(12))
        Gui:setChildrenAlignment(AlignHorizontal.Left, AlignVertical.Center)
        txt(string.format("Yield: %d%%   Â·   Tax: %d%%   Â·   Draws from hangar + ship hold",
            math.floor(yield * 100 + 0.5), math.floor(taxRate * 100 + 0.5)), F.BODY, 13, C.SUB)
        Gui:endContainer()
        rule()

        local qtyW, actW = 86, 132
        local oreW = leftW - 40 - 32 - qtyW - actW
        StationFrame.columns({
            { oreW, "ORE & YIELD PREVIEW" },
            { qtyW, "ON HAND", RIGHT },
            { actW, "ACTION", RIGHT },
        })
        local rowH = 56
        local vis = math.max(3, math.floor((H - 180) / (rowH + 1)))
        local first, last = StationFrame.list("indReprocess", #ores, vis, rowH + 1)
        if #ores == 0 then
            Gui:beginHorizontalContainer()
            Gui:setPadding(px(20), px(18))
            txt("No raw ore in hangar or ship hold. Mine asteroid belts to gather ore.", F.BODY, 14, C.DIM)
            Gui:endContainer()
        else
            for i = first, last do
                local row = ores[i]
                local prev = row.preview
                local outParts = {}
                for _, o in ipairs(prev and prev.outputs or {}) do
                    outParts[#outParts + 1] = string.format("%s Ã—%d", o.item.displayName, o.count)
                end
                local sub = #outParts > 0
                    and ("â†’ " .. table.concat(outParts, ", ") .. (prev.tax > 0 and string.format("  (fee %s CR)", grouped(prev.tax)) or ""))
                    or string.format("need %d for 1 batch", row.orePerBatch)
                StationFrame.row(rowH)
                StationFrame.twoLine(oreW, row.item.displayName, clip(sub, 44), C.TEXT, F.BODY_SEMI)
                cell(qtyW, tostring(row.total), F.MONO, 14, C.AMBER, RIGHT)
                Gui:beginStackContainer()
                Gui:setFixedWidth(px(actW))
                Gui:setAlignment(AlignHorizontal.Right, AlignVertical.Center)
                local canRep = prev and prev.batches > 0 and (prev.tax == 0 or PlayerWallet:has(prev.tax))
                if button("REPROCESS", { height = 30, size = 11, pad = 10, kind = canRep and "primary" or nil, enabled = canRep }) then
                    local ok, msg = PlayerFactories:reprocess(station, key, row.item.id, row.total)
                    notify(msg, ok)
                end
                Gui:endContainer()
                StationFrame.endRow()
            end
        end
        StationFrame.endList()
        StationFrame.more(#ores, last, 20)
    else
        -- Blueprint filter bar
        Gui:beginHorizontalContainer()
        Gui:setAlignment(AlignHorizontal.Stretch, AlignVertical.Top)
        Gui:setPadding(px(20), px(9))
        Gui:setSpacing(px(8))
        for _, f in ipairs({
            { id = "all", label = "ALL" },
            { id = "owned", label = "OWNED" },
            { id = "parts", label = "PARTS" },
            { id = "gear", label = "GEAR" },
            { id = "ships", label = "SHIPS" },
        }) do
            if button(f.label, { height = 26, size = 11, pad = 10,
                    kind = st.filter == f.id and "primary" or nil }) then
                st.filter = f.id
            end
        end
        Gui:endContainer()
        rule()

        local filtered = {}
        for _, r in ipairs(allRecipes) do
            local owned = outpost or PlayerBlueprints:canBuild(r.id)
            local cat = recipeCategory(r)
            if st.filter == "all"
                or (st.filter == "owned" and owned)
                or st.filter == cat then
                filtered[#filtered + 1] = r
            end
        end

        local statusW, readyW = 112, 74
        local nameW = leftW - 40 - 32 - statusW - readyW
        StationFrame.columns({
            { nameW, "BLUEPRINT" },
            { statusW, "LICENSE", RIGHT },
            { readyW, "RUNS", RIGHT },
        })
        local rowH = 48
        local vis = math.max(3, math.floor((H - 180) / (rowH + 1)))
        local first, last = StationFrame.list("indBlueprints", #filtered, vis, rowH + 1)
        if #filtered == 0 then
            Gui:beginHorizontalContainer()
            Gui:setPadding(px(20), px(18))
            txt("No blueprints match this filter.", F.BODY, 14, C.DIM)
            Gui:endContainer()
        else
            for i = first, last do
                local r = filtered[i]
                local owned = outpost or PlayerBlueprints:owns(r.id)
                local bpcRuns = PlayerBlueprints:copyRuns(r.id)
                local canRuns = PlayerFactories:runsPossible(key, r, true)
                local selected = st.recipeId == r.id
                local licLabel, licColor
                if outpost then
                    licLabel, licColor = "OUTPOST", C.CYAN
                elseif bpcRuns > 0 and not owned then
                    licLabel, licColor = string.format("BPC Ã—%d", bpcRuns), C.AMBER
                elseif owned then
                    local m = PlayerBlueprints:mastery(r.id)
                    licLabel = m.tier:upper()
                    licColor = m.tier == "Master" and C.CYAN or (m.tier == "Skilled" and C.GREEN or C.SUB)
                else
                    licLabel, licColor = grouped(PlayerBlueprints.licenseCost(r)) .. " CR", C.DIM
                end
                local _, clicked = StationFrame.row(rowH, selected)
                local outItem = r.outputs and r.outputs[1]
                local sub = outItem and string.format("Makes %s Ã—%d", outItem.item.displayName, outItem.count) or r.class
                StationFrame.twoLine(nameW, clip(r.displayName, 28), clip(sub, 32),
                    (owned or bpcRuns > 0) and C.TEXT or C.SUB, F.BODY_SEMI)
                cell(statusW, licLabel, F.MONO, 12, licColor, RIGHT)
                cell(readyW, canRuns > 0 and ("Ã—" .. tostring(canRuns)) or "â€”", F.MONO, 13,
                    canRuns > 0 and C.GREEN or C.DIM, RIGHT)
                StationFrame.endRow()
                if clicked then
                    st.recipeId = r.id
                    st.runs = math.max(1, math.min(st.runs or 1, math.max(1, canRuns)))
                end
            end
        end
        StationFrame.endList()
        StationFrame.more(#filtered, last, 20)
    end
    StationFrame.endPanel()

    -- Find selected blueprint (default to first owned/buildable recipe)
    local chosen = nil
    for _, r in ipairs(allRecipes) do
        if r.id == st.recipeId then chosen = r break end
    end
    if not chosen then
        for _, r in ipairs(allRecipes) do
            if PlayerBlueprints:canBuild(r.id) and PlayerFactories:runsPossible(key, r, true) > 0 then
                chosen = r break
            end
        end
        chosen = chosen or allRecipes[1]
        st.recipeId = chosen and chosen.id or nil
        st.runs = 1
    end

    -- RIGHT COLUMN: Blueprint Detail (top) + Active Jobs (bottom)
    Gui:beginVerticalContainer()
    Gui:setFixedSize(px(rightW), px(H))
    Gui:setSpacing(px(16))

    local detailH = math.floor((H - 16) * 0.62)
    local jobsH = H - detailH - 16

    -- TOP: Selected Blueprint Detail
    StationFrame.panel(rightW, detailH, { pad = 22, padY = 18, spacing = 10 })
    if not chosen then
        txt("Select a blueprint on the left.", F.BODY, 15, C.DIM)
    else
        local owned = outpost or PlayerBlueprints:owns(chosen.id)
        local bpcRuns = PlayerBlueprints:copyRuns(chosen.id)
        local mastery = PlayerBlueprints:mastery(chosen.id)
        local useCopy = (not owned and bpcRuns > 0)
        local speedMult = useCopy and PlayerBlueprints.copyBonus().speedMult or (mastery.speedMult or 1.0)
        local runSecs = math.max(1, math.ceil(chosen.duration / (Config.game.production.timeScale * speedMult)))
        local fee = PlayerFactories:feeFor(chosen, key, useCopy)
        local inCost = recipeValue(chosen.inputs, station)
        local outVal = recipeValue(chosen.outputs, station)
        local profit = outVal - inCost - fee

        -- Header
        Gui:beginStackContainer()
        Gui:setFixedWidth(px(rightW - 44))
        txt(chosen.displayName:upper(), F.HEAD, 20, C.TEXT)
        Gui:setAlignment(AlignHorizontal.Left, AlignVertical.Center)
        local badgeText, badgeColor
        if outpost then
            badgeText, badgeColor = "OUTPOST LINE", C.CYAN
        elseif useCopy then
            badgeText, badgeColor = string.format("OVERCLOCKED BPC Â· %d RUNS", bpcRuns), C.AMBER
        elseif owned then
            badgeText = string.format("%s (%d runs)", mastery.tier:upper(), mastery.runs)
            badgeColor = mastery.tier == "Master" and C.CYAN or (mastery.tier == "Skilled" and C.GREEN or C.SUB)
        else
            badgeText, badgeColor = "SCHEMATIC LOCKED", C.AMBER
        end
        txt(badgeText, F.MONO, 12, badgeColor)
        Gui:setAlignment(AlignHorizontal.Right, AlignVertical.Center)
        Gui:endContainer()

        -- Economics summary strip
        Gui:beginHorizontalContainer()
        Gui:setSpacing(px(22))
        StationFrame.stat("INPUT COST", grouped(inCost) .. " CR", C.SUB, nil, 15)
        StationFrame.stat("OUTPUT VALUE", grouped(outVal) .. " CR", C.TEXT, nil, 15)
        StationFrame.stat("EST. PROFIT", (profit >= 0 and "+" or "") .. grouped(profit) .. " CR",
            profit >= 0 and C.GREEN or C.RED, nil, 15)
        StationFrame.stat("RUN TIME", runSecs .. "s", C.CYAN, nil, 15)
        StationFrame.stat("STATION FEE", fee > 0 and (grouped(fee) .. " CR") or "FREE",
            fee == 0 and C.GREEN or C.SUB, nil, 15)
        Gui:endContainer()
        rule()

        -- Material checklist (hangar + docked ship hold)
        local hold = PlayerCargo:get()
        local runs = math.max(1, st.runs or 1)
        local missingItems = {}
        local totalMissingCost = 0
        txt(string.format("MATERIALS FOR %d RUN%s (hangar + ship hold)", runs, runs == 1 and "" or "S"), F.BODY_SEMI, 12, C.DIM)
        for _, inp in ipairs(chosen.inputs) do
            local need = inp.count * runs
            local have = hangar:count(inp.item.id) + (hold and hold:count(inp.item.id) or 0)
            local short = math.max(0, need - have)
            if short > 0 then
                missingItems[#missingItems + 1] = { item = inp.item, short = short }
                local ask = MarketSystem:quote(station, inp.item.id)
                local unitP = (ask and ask.ask) or StationTradeSystem:basePrice(station, inp.item.id)
                totalMissingCost = totalMissingCost + math.ceil(unitP * short)
            end
            local label = inp.item.displayName
            if short > 0 and label == "Energy Cell" then
                label = "Energy Cell  (sold at every station · or recycle Waste)"
            end
            Gui:beginStackContainer()
            Gui:setFixedWidth(px(rightW - 44))
            txt(label, F.BODY, 14, short > 0 and C.TEXT or C.SUB)
            Gui:setAlignment(AlignHorizontal.Left, AlignVertical.Center)
            txt(string.format("%d / %d", have, need), F.MONO, 13, short > 0 and C.RED or C.GREEN)
            Gui:setAlignment(AlignHorizontal.Right, AlignVertical.Center)
            Gui:endContainer()
        end

        rule()

        -- Action bar: Unlock Schematic OR Run selector + Buy Missing + Start Job
        if not owned and bpcRuns <= 0 then
            local licCost = PlayerBlueprints.licenseCost(chosen)
            local canBuy = PlayerWallet:has(licCost)
            Gui:beginHorizontalContainer()
            Gui:setSpacing(px(14))
            Gui:setChildrenAlignment(AlignHorizontal.Left, AlignVertical.Center)
            if button(string.format("UNLOCK SCHEMATIC  Â·  %s CR", grouped(licCost)), {
                    kind = "primary", height = 40, size = 14, pad = 18, enabled = canBuy }) then
                local ok, why = PlayerBlueprints:buyLicense(chosen)
                notify(ok and ("Unlocked schematic: " .. chosen.displayName) or ("Cannot unlock: " .. (why or "no")), ok)
            end
            txt("Permanent license Â· builds Mastery as you craft", F.BODY, 13, C.DIM)
            Gui:endContainer()
        else
            local free = PlayerFactories:freeLines(key, station)
            local canRuns = PlayerFactories:runsPossible(key, chosen, true)
            Gui:beginHorizontalContainer()
            Gui:setSpacing(px(10))
            Gui:setChildrenAlignment(AlignHorizontal.Left, AlignVertical.Center)
            txt("RUNS", F.BODY_SEMI, 12, C.DIM)
            if button("-", { height = 34, width = 32, size = 14 }) then
                st.runs = math.max(1, runs - 1)
            end
            cell(36, tostring(runs), F.MONO_MED, 15, C.TEXT, AlignHorizontal.Center)
            if button("+", { height = 34, width = 32, size = 14 }) then
                st.runs = math.min(useCopy and bpcRuns or 99, runs + 1)
            end
            if canRuns > 1 and button("MAX (" .. canRuns .. ")", { height = 34, size = 12, pad = 10 }) then
                st.runs = useCopy and math.min(canRuns, bpcRuns) or canRuns
            end

            if #missingItems > 0 then
                local buyLabel = string.format("BUY MISSING (~%s CR)", grouped(totalMissingCost))
                if button(buyLabel, { height = 34, size = 12, pad = 12, enabled = PlayerWallet:has(totalMissingCost) }) then
                    local boughtAll = true
                    for _, m in ipairs(missingItems) do
                        local res = MarketSystem:buyAtMarket(station, key, m.item.id, m.short)
                        if not res or (res.filled or 0) < m.short then boughtAll = false end
                    end
                    notify(boughtAll and "Bought missing materials into hangar."
                        or "Some materials were unavailable on this station's market.", boughtAll)
                end
            end

            local canStart = free > 0 and canRuns >= 1
            local startLabel = free <= 0 and "NO FREE LINES"
                or (useCopy and "START BPC JOB" or "START JOB")
            if button(startLabel, { kind = "primary", height = 36, size = 13, pad = 16, enabled = canStart }) then
                local ok, why = PlayerFactories:lease(key, chosen.id, runs, useCopy, true)
                notify(ok and string.format("Started %s (%d run%s).", chosen.displayName, runs, runs == 1 and "" or "s")
                    or ("Cannot start job: " .. (why or "no")), ok)
            end
            Gui:endContainer()
        end
    end
    StationFrame.endPanel()

    -- BOTTOM: Active Jobs
    local leases = PlayerFactories:status(key)
    local totalLines = PlayerFactories:totalLines(key, station)
    StationFrame.panel(rightW, jobsH)
    StationFrame.titleBar("ACTIVE JOBS", string.format("%d of %d lines in use", #leases, totalLines))
    local jRowH = 48
    local jVis = math.max(1, math.floor((jobsH - 86) / (jRowH + 1)))
    local jFirst, jLast = StationFrame.list("indJobs", #leases, jVis, jRowH + 1)
    if #leases == 0 then
        Gui:beginHorizontalContainer()
        Gui:setPadding(px(20), px(16))
        txt("No jobs running. Reprocess ore or select a blueprint above to start manufacturing.", F.BODY, 14, C.DIM)
        Gui:endContainer()
    else
        local barW, stopW = 160, 82
        local jNameW = rightW - 40 - 32 - barW - stopW
        for i = jFirst, jLast do
            local lease = leases[i]
            local statusStr, statusCol
            if lease.running then
                statusStr = string.format("Building Â· %d%%", math.floor(lease.progress * 100))
                statusCol = C.CYAN
            elseif not lease.crewed then
                statusStr, statusCol = "Waiting: no station crew", C.AMBER
            elseif lease.hangarFull then
                statusStr, statusCol = "Paused: hangar full", C.RED
            else
                statusStr = "Waiting: " .. (PlayerFactories:missingFor(key, lease.recipe) or "inputs")
                statusCol = C.DIM
            end
            local runsTxt = lease.runs and string.format(" (%d left)", lease.runs) or " (repeating)"
            StationFrame.row(jRowH)
            StationFrame.twoLine(jNameW, clip(lease.recipe.displayName .. runsTxt, 34), clip(statusStr, 42), C.TEXT, F.BODY_SEMI)
            Gui:beginVerticalContainer()
            Gui:setFixedWidth(px(barW))
            Gui:setSpacing(px(4))
            StationFrame.bar(barW, 10, lease.progress, lease.running and C.CYAN or C.AMBER)
            Gui:endContainer()
            Gui:beginStackContainer()
            Gui:setFixedWidth(px(stopW))
            Gui:setAlignment(AlignHorizontal.Right, AlignVertical.Center)
            if button("STOP", { height = 28, size = 11, pad = 10 }) then
                PlayerFactories:release(key, lease.index)
                notify("Job stopped.")
            end
            Gui:endContainer()
            StationFrame.endRow()
        end
    end
    StationFrame.endList()
    StationFrame.more(#leases, jLast, 20)
    StationFrame.endPanel()

    Gui:endContainer()
end


return StationTabs.industry
