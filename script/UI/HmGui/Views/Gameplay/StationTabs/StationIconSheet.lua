-- Written by tools/art/station_icons.py: do not edit.
--- Where the station menu's icons are in their sheet (`StationIcon`).
---@class (exact) StationIconSheet
---@field texture string
---@field frames integer
---@field count integer
---@field room number the tile's width over the icon's
---@field rows table<string, integer> by the station's tab
local StationIconSheet = {
    texture = "ui/station_icons",
    frames = 40,
    count = 19,
    room = 1.1667,
    rows = {
        market = 0,
        nearby = 1,
        storage = 2,
        fence = 3,
        equity = 4,
        contracts = 5,
        bounties = 6,
        cartographics = 7,
        hangar = 8,
        refit = 9,
        crew = 10,
        factory = 11,
        logistics = 12,
        factions = 13,
        relief = 14,
        research = 15,
        academy = 16,
        conclave = 17,
        undock = 18,
    },
}

return StationIconSheet
