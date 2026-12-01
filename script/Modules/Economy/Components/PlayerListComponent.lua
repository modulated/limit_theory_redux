local Component = require("Core.ECS.Component")

---@class PlayerListComponent: Component
---@overload fun(self: PlayerListComponent): PlayerListComponent subclass internal
---@overload fun(): PlayerListComponent subclass external
local PlayerListComponent = Subclass("PlayerListComponent", Component, function(self)
    self:setComponentName("EconomyPlayerList")

    self:addPlayerList()
end)

function PlayerListComponent:addPlayerList()
    self.players = {}
end

---@return Entity[]
function PlayerListComponent:getPlayerList()
    return self.players
end

---@return integer
function PlayerListComponent:getPlayerCount()
    return #self.players
end

return PlayerListComponent
