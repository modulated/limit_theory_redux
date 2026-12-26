local AsteroidFieldSystem = require("Modules.CelestialObjects.Systems.AsteroidFieldSystem")
local Common = require("Modules.Constructs.Managers.DroneKinds.Common")
local Harvest = require("Modules.Constructs.Managers.DroneKinds.Harvest")
local MiningClaims = require("Modules.Economy.Managers.MiningClaims")

--- Pickers: they cut ore from the rocks near the ship. The rock that is
--- targeted comes first.
---@return ConfigGameDroneHarvest
local function cfg() return Config.game.drones.harvest end

return Harvest.spec({
    key = "pickers",
    rate = "rockRate",
    build = {
        label = "Picker", maxHealth = 300, maxShield = 0, shieldRegen = 0, scale = 0.008, gunship = false,
        sizeClass = "small", archetype = "picker", maxSpeed = 1.1, accel = 0.6, turnRate = 2.4,
    },
    verb = "Picking",
    idle = "Looking for ore",
    find = function(game)
        local here, mining = game:shipPosition(), game.npcs and game.npcs.mining
        ---@type { info: SpawnedAsteroidEntry, d: number }[]
        local rocks = {}
        if not here or not mining then return {} end
        local chosen = game.rockTarget and game.rockTarget.entity
        for _, info in ipairs(AsteroidFieldSystem:getSpawnedEntities()) do
            if info.field and info.asteroid and info.entity:isValid() then
                local d = Common.apart(here, info.pos) - game:rockRadius(info)
                if d <= cfg().range then rocks[#rocks + 1] = { info = info, d = info.entity == chosen and -1 or d } end
            end
        end
        table.sort(rocks, function(a, b) return a.d < b.d end)
        ---@type DroneDig[]
        local digs = {}
        for _, near in ipairs(rocks) do
            local info = near.info
            local rock = mining:trackAsteroid(info.field, info.asteroid, { x = info.pos.x, y = info.pos.y, z = info.pos.z })
            -- (they leave a claimed rock alone without a permit)
            if rock.yield >= 1 and not MiningClaims:poaching(rock.itemId, game.simTime or 0) then
                ---@type MineableRockInfo
                local source = { entity = info.entity, field = info.field, asteroid = info.asteroid, pos = info.pos, scale = info.scale, rock = rock }
                digs[#digs + 1] = {
                    key = tostring(info.entity.id), at = info.pos, stand = game:rockRadius(info) + 0.06, entity = info.entity, itemId = rock.itemId,
                    seconds = cfg().rock.time * require("Shared.Data.OreData").cutTime(rock.itemId),
                    land = function() return source.entity:isValid() and game:takeOre(source, cfg().rock.load) or 0 end,
                }
                if near.d < 0 or #digs >= cfg().spread then break end
            end
        end
        return digs
    end,
})
