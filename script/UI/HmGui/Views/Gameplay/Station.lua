---@class StationView: UIView
---@field tab string
local Station = UICore.View {
    name = "Station"
}

local PlayerWallet = require("Modules.Economy.Managers.PlayerWallet")
local PlayerStations = require("Modules.Economy.Managers.PlayerStations")

-- The screen the player sees while docked: what the station has and what it
-- pays, what the hold is carrying, what its factory floor is making, and the
-- way out. Docking opens it (Meridian:dockPlayer) and undocking
-- closes it; F undocks as well, wherever the cursor is.
--
-- Four tabs: the Market (the station's order book: trade at the market or
-- place an order of your own), the Factory (the station's own lines and the
-- lines the player rents), the Hangar (what the player keeps here, and moving
-- it to and from the ship), Nearby (what was last seen of the markets within
-- reach, which is where the spreads worth flying for show up) and Refit (the
-- ship's mounts and module slots, fitted out of this station's hangar).
--
-- NOTE: the prices and the stock are the station's own
-- (Modules/Economy/Systems/MarketSystem.lua: a station posts orders, and a
-- price is whatever someone will pay), the leases and the hangar are
-- PlayerFactories'; this view only shows them and asks them to act.

--- Which tab is up. Kept on the view, so it survives a redraw.
---
--- The market trades out of the hangar, as it must: an order has to be backed
--- by goods that are at the station. The Hangar tab moves goods between the
--- hangar and the ship.
Station.tab = "market"

-- The look is StationFrame's: slate panels, amber for what you act on,
-- cyan for values
local StationFrame = require("UI.HmGui.Views.Gameplay.StationFrame")
local StationTabs = require("UI.HmGui.Views.Gameplay.StationTabs")
-- A tab sending the player to another (the fitting screen's BUY PARTS)
StationTabs.goTo = function(id) Station.tab = id end
local C = StationFrame.C

---@return Entity|nil station the station the player is docked at
local function dockedStation()
    local dock = Meridian.docked
    local station = dock and dock.entity
    if station and station:isValid() then return station end
    return nil
end

---@return string|nil key the station key the player's hangar is filed under
local function stationKey()
    local dock = Meridian.docked
    return dock and dock.key or nil
end

---@return string
local function stationName()
    local dock = Meridian.docked
    return dock and dock.label or "Station"
end

--- The tabs, in the strip's order
local function tabList()
    local list = {
        { id = "hangar", label = "HANGAR" },
        { id = "market", label = "MARKET" },
        { id = "factory", label = "FACTORY" },
        { id = "refit", label = "SHIP FITTING" },
        { id = "crew", label = "CREW" },
        { id = "nearby", label = "NEARBY" },
    }
    -- The bounty/contract boards at NPC stations; hideouts offer jobs + fence
    local dock = Meridian.docked
    if not PlayerStations.isOwnedKey(stationKey()) then
        if dock and dock.hideout then
            -- A pirate hideout: its jobs and its fence, no bounties
            list[#list + 1] = { id = "contracts", label = "JOBS" }
            list[#list + 1] = { id = "fence", label = "FENCE" }
        else
            list[#list + 1] = { id = "contracts", label = "CONTRACTS" }
            list[#list + 1] = { id = "bounties", label = "BOUNTY BOARD" }
        end
        -- A realm's or clan's own gear, for rank with it
        if dock and not dock.outpost then
            list[#list + 1] = { id = "armoury", label = "ARMOURY" }
        end
    end
    return list
end

--- Draw the current tab into the main area (W x H design pixels).
local function drawTab(station, W, H)
    if not station then
        StationTabs.panelled("NOT DOCKED", nil, nil, W, H)
        return
    end
    local owned = PlayerStations.isOwnedKey(stationKey())
    if Station.tab == "hangar" then
        StationTabs.hangar(station, W, H)
    elseif Station.tab == "refit" then
        StationTabs.fitting(station, W, H)
    elseif Station.tab == "crew" or Station.tab == "forces" then
        Station.tab = "crew"
        StationTabs.crew(station, W, H)
    elseif Station.tab == "contracts" and not owned then
        StationTabs.contracts(station, W, H)
    elseif Station.tab == "fence" and Meridian.docked and Meridian.docked.hideout then
        StationTabs.fence(station, W, H)
    elseif Station.tab == "bounties" and not owned and not (Meridian.docked and Meridian.docked.hideout) then
        StationTabs.bounties(station, W, H)
    elseif Station.tab == "armoury" and not owned then
        StationTabs.armoury(station, W, H)
    elseif Station.tab == "factory" then
        StationTabs.industry(station, W, H)
    elseif Station.tab == "nearby" then
        StationTabs.nearby(station, W, H)
    else
        Station.tab = "market"
        StationTabs.market(station, W, H)
    end
end

local function screen()
    local game = Meridian
    local station = dockedStation()
    local dock = game.docked
    local missing, repairCost = game:hullRepairQuote()

    -- Where: the system, the owner, what kind of place
    local chips = {}
    local system = game.galaxy and game.galaxy.systems and game.galaxy.systems[game.currentSystemId]
    if system and system.name then chips[#chips + 1] = { text = system.name:upper() } end
    if dock and dock.faction then
        local Factions = require("Modules.NPC.Factions")
        local r, g, b = Factions.color(dock.faction)
        chips[#chips + 1] = { text = Factions.name(dock.faction):upper(), color = Color(r, g, b, 1) }
    end
    chips[#chips + 1] = { text = dock and dock.outpost and "YOUR OUTPOST" or "STATION", color = C.CYAN }

    StationFrame.draw({
        title = stationName(),
        chips = chips,
        tabs = tabList(),
        active = Station.tab,
        onTab = function(id) Station.tab = id end,
        actions = {
            {
                label = missing > 0 and string.format("REPAIR HULL  %s", PlayerWallet.format(repairCost))
                    or "HULL INTACT",
                enabled = missing > 0,
                callback = function() game:repairHull() end,
            },
        },
        onUndock = function() game:undockPlayer() end,
        body = function(W, H) drawTab(station, W, H) end,
    })
end

function Station:onViewOpen(_isPageOpen) end

-- Rebuilt every frame: the stock, the prices and the hold all move while the
-- screen is open (the station's factory floor is running), and the buttons
-- have to be enabled or disabled with them. One station's worth of rows is
-- about twenty, so this is cheap enough and always right.
Station:addContent({
    render = function()
        screen()
    end
})

-- Floating WoW/EVE-style [Item] tooltip overlay over the station screen
local ItemTooltip = require("UI.HmGui.Components.Hud.ItemTooltip")
Station:addContent({ render = function() ItemTooltip.renderOverlay() end })

-- The debug menu (~) over the station screen too
local DebugMenu = require("UI.HmGui.Views.Gameplay.DebugMenu")
Station:addContent({ render = function() DebugMenu.render() end })

return Station
