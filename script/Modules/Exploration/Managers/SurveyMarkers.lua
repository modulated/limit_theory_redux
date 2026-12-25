local PhysicalEntity = require("Modules.PhysicalEntity")
local PhysicsComponents = require("Modules.Physics.Components")
local Registry = require("Core.ECS.Registry")

--- The belt rocks whose ore the player knows (a Lodestar Scanner read them,
--- or a tool cut a unit out), marked in the view by that ore. A marker hangs
--- on a point of its own, as a dense field's does (AsteroidFields): the
--- rock itself is only there while the ship is near.
---@class (exact) SurveyMarkers
---@field marks { anchor: Entity, label: WorldLabel, rock: MiningRock }[]
local SurveyMarkers = { marks = {} }

---@param game Meridian
---@param rock MiningRock
function SurveyMarkers:add(game, rock)
    -- (a moon or a planet has its own marker)
    if not rock.key then return end
    for _, mark in ipairs(self.marks) do
        if mark.rock == rock then return end
    end
    local p = rock.position
    local pos = Position(p.x, p.y, p.z)
    local anchor = PhysicalEntity("AsteroidSurveyAnchor", 0x4F1E2D00 + #self.marks, PhysicsComponents.RigidBody())
    local rb = RigidBody.CreateSphere()
    rb:setKinematic(true)
    rb:setCollidable(false)
    rb:setPos(pos)
    assert(anchor:get(PhysicsComponents.RigidBody)):setRigidBody(rb)
    assert(anchor:get(PhysicsComponents.Transform)):setPos(pos)
    ---@type WorldLabel
    local label = { entity = anchor, label = rock.item, category = "asteroid", rock = rock }
    self.marks[#self.marks + 1] = { anchor = anchor, label = label, rock = rock }
    table.insert(game.labeledEntities, label)
end

--- Mark what is known of the system just entered.
---@param game Meridian
function SurveyMarkers:enterSystem(game)
    self:clear()
    for _, rock in ipairs(game.npcs and game.npcs.mining and game.npcs.mining.rocks or {}) do
        if rock.known then self:add(game, rock) end
    end
end

--- (Their labels go with the scene's.)
function SurveyMarkers:clear()
    for _, mark in ipairs(self.marks) do
        mark.label.hidden = true
        if mark.anchor:isValid() then
            Registry:destroyEntity(mark.anchor, Enums.Registry.EntityDestroyMode.DestroyChildren)
        end
    end
    self.marks = {}
end

return SurveyMarkers
