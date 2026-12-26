local Common = require("Modules.Constructs.Managers.DroneKinds.Common")
local Harvest = require("Modules.Constructs.Managers.DroneKinds.Harvest")
local SalvageSites = require("Modules.Exploration.Managers.SalvageSites")

--- Gravediggers: they strip the wrecks near the ship, and bring back what was
--- in them. The wreck that is targeted comes first.
---@return ConfigGameDroneHarvest
local function cfg() return Config.game.drones.harvest end

return Harvest.spec({
    key = "gravediggers",
    rate = "salvageRate",
    build = {
        label = "Gravedigger", maxHealth = 340, maxShield = 0, shieldRegen = 0, scale = 0.008, gunship = false,
        sizeClass = "small", archetype = "gravedigger", maxSpeed = 1.0, accel = 0.6, turnRate = 2.4,
    },
    verb = "Digging",
    idle = "Looking for a wreck",
    find = function(game)
        local here = game:shipPosition()
        ---@type { hulk: SalvageHulk, d: number }[]
        local graves = {}
        if not here then return {} end
        ---@param hulks SalvageHulk[]
        local function consider(hulks)
            for _, hulk in ipairs(hulks) do
                if hulk.charges > 0 and hulk.entity and hulk.entity:isValid() then
                    local d = Common.apart(here, hulk.pos)
                    if d <= cfg().range then graves[#graves + 1] = { hulk = hulk, d = hulk.entity == game.target and -1 or d } end
                end
            end
        end
        for _, site in ipairs(SalvageSites.sites) do
            if site.streamed then consider(site.hulks) end
        end
        consider(SalvageSites.shipWrecks or {})
        table.sort(graves, function(a, b) return a.d < b.d end)
        ---@type DroneDig[]
        local digs = {}
        for i = 1, math.min(#graves, graves[1] and graves[1].d < 0 and 1 or cfg().spread) do
            local hulk = graves[i].hulk
            digs[i] = {
                key = tostring(assert(hulk.entity).id), at = hulk.pos, stand = hulk.scale * 2 + 0.05, entity = hulk.entity, style = "salvage",
                seconds = cfg().wreck.time,
                land = function()
                    local before = hulk.charges
                    SalvageSites:salvageCycle(game, hulk, cfg().wreck.load)
                    return before - hulk.charges
                end,
            }
        end
        return digs
    end,
})
