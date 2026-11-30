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
-- SHIP FITTING

local FIT_FILTERS = {
    { id = "all", label = "ALL" },
    { id = "weapon", label = "GUNS" },
    { id = "tool", label = "TOOLS" },
    { id = "module", label = "MODULES" },
}
local function fitKind(def)
    if def.slot ~= "weapon" then return "module" end
    return def.tool and "tool" or "weapon"
end
local KIND_COLOR = { weapon = C.AMBER, tool = C.ORE, module = C.CYAN }
local KIND_LETTER = { weapon = "W", tool = "T", module = "M" }
local SIZE_ORDER = { sm = 1, m = 2, l = 3, xl = 4 }

function StationTabs.fitting(station, W, H)
    local st = state.fitting
    local g = game()
    local key = stationKey()
    local ship = g.playerShip
    local ConstructComponents = require("Modules.Constructs.Components")
    local loadout = ship and ship:isValid() and ship:get(ConstructComponents.Loadout)
    if not loadout then
        StationFrame.panel(W, H, { pad = 24 })
        txt("This ship cannot be refitted.", F.BODY, 16, C.DIM)
        StationFrame.endPanel()
        return
    end
    local hangar = key and PlayerFactories:hangar(key)
    local flying = PlayerFleet:active()
    local hull = PlayerFleet.hullOf(flying)

    local function refresh()
        PlayerFleet:record(ship)
        g:applyFitToShip()
    end

    -- The slots: mounts by size, then the module slots
    local slots = {}
    for _, mount in ipairs(ShipFittingSystem:mounts(ship)) do
        slots[#slots + 1] = { kind = "mount", id = "mount:" .. mount.mountId, mountId = mount.mountId,
            size = mount.sizeClass, fitted = loadout:getWeapon(mount.mountId) }
    end
    for slot = 1, loadout:getModuleSlots() do
        slots[#slots + 1] = { kind = "module", id = "module:" .. slot, slot = slot, fitted = loadout:getModule(slot) }
    end
    local selected = nil
    for _, s in ipairs(slots) do if s.id == st.slot then selected = s end end
    if not selected then selected = slots[1]; st.slot = selected and selected.id end

    local function fits(def, s)
        if s.kind == "mount" then return def.slot == "weapon" and ShipFittingSystem:weaponFits(def, s.size) end
        return def.slot == "module" and ShipFittingSystem:moduleFits(def, loadout.hullClass)
    end
    local function fitInto(def, s)
        local ok, reason
        if s.kind == "mount" then
            ok, reason = ShipFittingSystem:fitWeapon(ship, hangar, s.mountId, def)
        else
            ok, reason = ShipFittingSystem:fitModule(ship, hangar, s.slot, def)
        end
        notify(ok and string.format("%s fitted", def.displayName) or ("Cannot fit: " .. (reason or "no")), ok)
        if ok then refresh() end
    end
    local function unfit(s)
        local ok
        if s.kind == "mount" then ok = ShipFittingSystem:unfitWeapon(ship, hangar, s.mountId)
        else ok = ShipFittingSystem:unfitModule(ship, hangar, s.slot) end
        if ok then
            refresh()
            notify(string.format("%s back in the hangar", s.fitted and s.fitted.displayName or "It"))
        end
    end

    local leftW, rightW = 380, 400
    local midW = W - leftW - rightW - 48

    -- Modules in the hangar
    local avail = {}
    for _, row in ipairs(ShipFittingSystem:fittableFrom(ship, hangar)) do
        if st.filter == "all" or fitKind(row.fitting) == st.filter then avail[#avail + 1] = row end
    end
    StationFrame.panel(leftW, H)
    Gui:beginVerticalContainer()
    Gui:setAlignment(AlignHorizontal.Stretch, AlignVertical.Top)
    Gui:setPadding(px(16), px(16))
    Gui:setSpacing(px(12))
    txt("IN THE HANGAR", F.HEAD, 19, C.TEXT)
    local pick = StationFrame.filters(FIT_FILTERS, st.filter, 80)
    if pick then st.filter = pick end
    Gui:endContainer()
    rule()
    local visible = math.max(1, math.floor((H - 120 - 70) / 58))
    local first, last = StationFrame.list("fitAvail", #avail, visible, 58)
    if #avail == 0 then
        Gui:beginStackContainer()
        Gui:setPadding(px(16), px(14))
        txt("Nothing here to fit. Buy parts on the market.", F.BODY, 14, C.DIM)
        Gui:endContainer()
    end
    for i = first, last do
        local row = avail[i]
        local kind = fitKind(row.fitting)
        local good = selected and fits(row.fitting, selected)
        local _, click = StationFrame.row(58, false, 16, 12)
        StationFrame.letter(KIND_LETTER[kind], KIND_COLOR[kind], 32)
        StationFrame.twoLine(leftW - 32 - 32 - 60 - 24,
            clip(row.fitting.displayName, 26),
            kind == "module" and string.format("class %s  Â·  %s", row.fitting.moduleClass or "S",
                clip(row.fitting:describeEffects(), 26))
                or string.format("%s mount", tostring(row.fitting.sizeClass or "any"):upper()),
            good and C.TEXT or C.SUB)
        cell(60, "x" .. grouped(row.units), F.MONO, 14, C.SUB, RIGHT)
        StationFrame.endRow()
        if click then
            -- Into the selected slot if it takes it, else the first free one that does
            local target = good and selected or nil
            if not target then
                for _, s in ipairs(slots) do
                    if not s.fitted and fits(row.fitting, s) then target = s break end
                end
            end
            if target then fitInto(row.fitting, target)
            else notify(string.format("No %s slot here takes %s", kind == "module" and "module" or "mount",
                row.fitting.displayName), false) end
        end
    end
    StationFrame.endList()
    StationFrame.more(#avail, last, 16)
    rule()
    Gui:beginStackContainer()
    Gui:setAlignment(AlignHorizontal.Stretch, AlignVertical.Bottom)
    Gui:setPadding(px(16), px(12))
    StationFrame.para(leftW - 32, "Click a part to fit it into the selected slot, or the first free slot that takes it.",
        13, C.DIM)
    Gui:endContainer()
    StationFrame.endPanel()

    -- The ship and its slots
    Gui:beginVerticalContainer()
    Gui:setFixedSize(px(midW), px(H))
    Gui:setSpacing(px(16))
    StationFrame.panel(midW, 96)
    Gui:beginStackContainer()
    Gui:setAlignment(AlignHorizontal.Stretch, AlignVertical.Stretch)
    Gui:setPadding(px(24), px(18))
    Gui:beginVerticalContainer()
    Gui:setAlignment(AlignHorizontal.Left, AlignVertical.Center)
    txt(flying and flying.name or "Your ship", F.HEAD, 28, C.TEXT)
    txt(hull and Hulls.describe(hull) or "", F.BODY, 14, C.DIM)
    Gui:endContainer()
    Gui:beginHorizontalContainer()
    Gui:setAlignment(AlignHorizontal.Right, AlignVertical.Center)
    Gui:setSpacing(px(16))
    txt(string.format("FIT: %s", PlayerFleet.describe(flying)), F.MONO, 13, C.CYAN)
    if button("STRIP ALL", { height = 38, size = 13, enabled = PlayerFleet.fittingCount(flying) > 0 }) then
        g:stripShip(flying)
    end
    Gui:endContainer()
    Gui:endContainer()
    StationFrame.endPanel()

    -- Groups: mounts by size, then modules
    local groups, byKey = {}, {}
    for _, s in ipairs(slots) do
        local gk = s.kind == "mount" and ("mount:" .. tostring(s.size)) or "module"
        if not byKey[gk] then
            byKey[gk] = {
                key = gk,
                label = s.kind == "mount" and string.format("%s MOUNTS  Â·  GUNS & TOOLS", tostring(s.size or "any"):upper())
                    or string.format("MODULE SLOTS  Â·  CLASS %s HULL", loadout.hullClass or "?"),
                color = s.kind == "mount" and C.AMBER or C.CYAN,
                order = s.kind == "mount" and (SIZE_ORDER[s.size] or 5) or 9,
                slots = {},
            }
            groups[#groups + 1] = byKey[gk]
        end
        table.insert(byKey[gk].slots, s)
    end
    table.sort(groups, function(a, b) return a.order < b.order end)
    local colW = math.floor((midW - 16) / 2)
    local columns = { {}, {} }
    local heights = { 0, 0 }
    for _, grp in ipairs(groups) do
        local hgt = 50 + #grp.slots * 60
        local c = heights[1] <= heights[2] and 1 or 2
        table.insert(columns[c], grp)
        heights[c] = heights[c] + hgt + 16
    end
    Gui:beginHorizontalContainer()
    Gui:setSpacing(px(16))
    Gui:setChildrenAlignment(AlignHorizontal.Left, AlignVertical.Top)
    for c = 1, 2 do
        Gui:beginVerticalContainer()
        Gui:setFixedWidth(px(colW))
        Gui:setSpacing(px(16))
        for _, grp in ipairs(columns[c]) do
            local used = 0
            for _, s in ipairs(grp.slots) do if s.fitted then used = used + 1 end end
            StationFrame.panel(colW, nil, { pad = 16, padY = 14, spacing = 8 })
            Gui:beginStackContainer()
            Gui:setFixedWidth(px(colW - 32))
            txt(grp.label, F.HEAD, 15, grp.color)
            Gui:setAlignment(AlignHorizontal.Left, AlignVertical.Center)
            txt(string.format("%d / %d", used, #grp.slots), F.MONO, 12, C.DIM)
            Gui:setAlignment(AlignHorizontal.Right, AlignVertical.Center)
            Gui:endContainer()
            for _, s in ipairs(grp.slots) do
                local on = s.id == st.slot
                Gui:beginStackContainer()
                Gui:setFixedSize(px(colW - 32), px(52))
                local hover = Gui:isMouseOver(FocusType.Mouse)
                Gui:setBackgroundColor(on and C.SELECT or (hover and C.HOVER or C.BG))
                Gui:setBorderWidth(1)
                Gui:setBorderColor(on and grp.color or (s.fitted and C.EDGE or C.DASH))
                if s.fitted then
                    Gui:beginStackContainer()
                    Gui:setAlignment(AlignHorizontal.Left, AlignVertical.Stretch)
                    Gui:setFixedWidth(px(3))
                    Gui:setBackgroundColor(grp.color)
                    Gui:endContainer()
                end
                Gui:beginVerticalContainer()
                Gui:setAlignment(AlignHorizontal.Left, AlignVertical.Center)
                Gui:setPadding(px(12), 0)
                txt(s.fitted and clip(s.fitted.displayName, 34) or (s.kind == "mount" and "Empty mount" or "Empty module slot"),
                    F.BODY_SEMI, 14, s.fitted and C.TEXT or C.DIM)
                txt(s.kind == "mount" and string.format("%s  Â·  %s", ShipFittingSystem.formatMountName(s.mountId),
                        tostring(s.size or "any"):upper())
                    or (s.fitted and clip(s.fitted:describeEffects(), 44) or string.format("Slot %d", s.slot)),
                    F.MONO, 12, C.DIM)
                Gui:endContainer()
                Gui:endContainer()
                if hover and Input:mouse():isPressed(MouseControl.Left) then st.slot = s.id end
            end
            StationFrame.endPanel()
        end
        Gui:endContainer()
    end
    Gui:endContainer()
    Gui:endContainer()

    -- What the fit comes to, and the selected slot
    Gui:beginVerticalContainer()
    Gui:setFixedSize(px(rightW), px(H))
    Gui:setSpacing(px(16))
    local mountsUsed, mountsAll, modsUsed, modsAll = 0, 0, 0, 0
    for _, s in ipairs(slots) do
        if s.kind == "mount" then
            mountsAll = mountsAll + 1
            if s.fitted then mountsUsed = mountsUsed + 1 end
        else
            modsAll = modsAll + 1
            if s.fitted then modsUsed = modsUsed + 1 end
        end
    end
    local used, capacity = PlayerCargo:getLoad()
    StationFrame.panel(rightW, nil, { pad = 20, padY = 18, spacing = 12 })
    txt("RESOURCES", F.HEAD, 16, C.TEXT)
    for _, r in ipairs({
        { "MOUNTS", mountsUsed, mountsAll, "" },
        { "MODULE SLOTS", modsUsed, modsAll, "" },
        { "CARGO HOLD", used, capacity, " t" },
    }) do
        Gui:beginVerticalContainer()
        Gui:setSpacing(px(6))
        Gui:beginStackContainer()
        Gui:setFixedWidth(px(rightW - 40))
        txt(r[1], F.BODY_SEMI, 13, C.DIM)
        Gui:setAlignment(AlignHorizontal.Left, AlignVertical.Center)
        txt(string.format("%s / %s%s", grouped(r[2]), grouped(r[3]), r[4]), F.MONO, 13, C.TEXT)
        Gui:setAlignment(AlignHorizontal.Right, AlignVertical.Center)
        Gui:endContainer()
        local frac = r[3] > 0 and r[2] / r[3] or 0
        StationFrame.bar(rightW - 40, 8, frac, frac > 0.85 and C.AMBER or C.CYAN)
        Gui:endContainer()
    end
    StationFrame.endPanel()

    local stats = loadout.stats or {}
    StationFrame.panel(rightW, nil)
    for _, grp in ipairs({
        { "DEFENCE", { { grouped(stats.maxShield or 0), "Shield" }, { grouped(stats.armor or 0), "Armour" },
            { grouped(stats.maxHealth or 0), "Hull" } } },
        { "FLIGHT", { { string.format("x%.2f", stats.thrust or 1), "Thrust" }, { string.format("x%.2f", stats.turn or 1), "Turn" },
            { string.format("+%s t", grouped(stats.cargoMass or 0)), "Hold" } } },
    }) do
        Gui:beginVerticalContainer()
        Gui:setAlignment(AlignHorizontal.Stretch, AlignVertical.Top)
        Gui:setPadding(px(20), px(14))
        Gui:setSpacing(px(8))
        txt(grp[1], F.BODY_SEMI, 12, C.DIM)
        Gui:beginHorizontalContainer()
        for _, v in ipairs(grp[2]) do
            Gui:beginVerticalContainer()
            Gui:setFixedWidth(px(math.floor((rightW - 40) / 3)))
            txt(v[1], F.MONO_MED, 16, C.TEXT)
            txt(v[2], F.BODY, 12, C.DIM)
            Gui:endContainer()
        end
        Gui:endContainer()
        Gui:endContainer()
        rule()
    end
    StationFrame.endPanel()

    -- The selected slot
    StationFrame.panel(rightW, nil, { pad = 20, padY = 18, spacing = 10, accent = true })
    if selected then
        local f = selected.fitted
        txt(string.format("SELECTED SLOT  Â·  %s", selected.kind == "mount"
            and (ShipFittingSystem.formatMountName(selected.mountId):upper()) or "MODULE"), F.BODY_SEMI, 12, C.AMBER)
        txt(f and clip(f.displayName, 28) or "Empty slot", F.HEAD, 22, C.TEXT)
        txt(f and (f.slot == "weapon" and string.format("%s mount%s", tostring(f.sizeClass or "any"):upper(),
                f.tool and "  Â·  tool" or "") or string.format("class %s  Â·  %s", f.moduleClass or "S", f:describeEffects()))
            or (selected.kind == "mount" and string.format("Takes a %s gun or tool",
                tostring(selected.size or "any"):upper()) or "Takes a module"), F.MONO, 13, C.SUB)
        StationFrame.para(rightW - 40, f and (f.description or "") or
            "Pick a part from the hangar on the left to fit it here.", 14, C.SUB)
        Gui:beginHorizontalContainer()
        Gui:setSpacing(px(8))
        if f then
            if button("UNFIT", { width = (rightW - 48) / 2, height = 44, size = 14 }) then unfit(selected) end
        end
        if button("BUY PARTS", { kind = "primary", width = (rightW - 48) / 2, height = 44, size = 14 }) then
            if StationTabs.goTo then StationTabs.goTo("market") end
        end
        Gui:endContainer()
    else
        txt("This hull has no slots.", F.BODY, 14, C.DIM)
    end
    StationFrame.endPanel()
    Gui:endContainer()
end


return StationTabs.fitting
