local Loaded = require("Shared.Helpers.Loaded")

--- Collision shapes made while a system is built behind a loading screen.
--- Cutting a hull or a station into convex pieces takes a tenth to a third of
--- a second the first time its mesh is seen: a worker thread does it, and the
--- loading screen keeps moving until it is done.
---@class (exact) BuildShapes
---@field body async fun(mesh: Mesh): RigidBody
---@field breathe async fun()
local BuildShapes = {}

--- A body whose shape is the mesh cut into convex pieces.
---@param mesh Mesh
---@return RigidBody
---@async
function BuildShapes.body(mesh)
    local screen = Loaded.get("UI.LoadingScreen")
    if not (screen and screen.inTask and coroutine.running()) then
        return RigidBody.CreateConvexDecompositionFromMesh(mesh)
    end
    local body = RigidBody.CreateConvexDecompositionDeferred(mesh)
    while not body:updateDeferredShape() do screen.yieldFrame() end
    return body
end

--- Between two pieces of a long build: hands the frame back if it has gone on
--- long enough. Nothing outside a loading screen's build.
---@async
function BuildShapes.breathe()
    local screen = Loaded.get("UI.LoadingScreen")
    if screen then screen.tick() end
end

return BuildShapes
