---Dispatches ship mesh/entity creation by Enums.ShipType.
---Fighter and Basic use the legacy generators; Capital uses
---CapitalHullGenerator when config.generation.id is LayeredCapital and the
---legacy capital generator otherwise. Every path returns a ShipEntity with
---ShipData (generated mesh + mount sockets) and, when placement config is
---given, a rigid body positioned/scaled accordingly.
local Registry = require("Core.ECS.Registry")
local ShipEntity = require('Modules.Constructs.Entities.SpaceshipEntity')
local ShipComponents = require("Modules.Constructs.Components")
local Physics = require("Modules.Physics.Components")

-- Generator Imports
local CapitalHullGenerator = require("Modules.Constructs.Managers.Generators.CapitalHullGenerator")
local ShipModels = require("Shared.Gen.Models.ShipModels")

local Materials = require("Shared.Registries.Materials")

---@class ShipGenerator
---@overload fun(): ShipGenerator
local ShipGenerator = Class("ShipGenerator", function()
    -- hello world
end)

---Generate mesh/model bundle based on ship type
---@param seed integer
---@param shipType ShipType
---@param hull any
---@param res any
---@param config table|nil
---@return table
local function generateShipMesh(seed, shipType, hull, res, config)
    config = config or {}

    if shipType == Enums.ShipType.Fighter then
        Log.Debug("@@@ ShipGenerator.Fighter:(create) - hull = %s, res = %s", hull, res)
        Profiler.Begin('Gen.ShipFighter.Placeholder')
        local result = ShipModels.build(seed, config.archetype or "fighter", {
            faction = config.faction,
            material = config.material,
        })
        Profiler.End()
        return result
    elseif shipType == Enums.ShipType.Capital then
        Log.Debug("@@@ ShipGenerator.Capital:(create) - hull = %s, res = %s", hull, res)
        if config.generation and config.generation.id == Enums.ShipGeneration.LayeredCapital then
            Profiler.Begin('Gen.ShipCapital.Layered')
            local genRecipe = config.generation
            if config.material and not genRecipe.material then
                local copy = {}
                for k, v in pairs(genRecipe) do copy[k] = v end
                copy.material = config.material
                genRecipe = copy
            end
            local result = CapitalHullGenerator:generate(seed, genRecipe)
            Profiler.End()
            return result
        end
        Profiler.Begin('Gen.ShipCapital.Placeholder')
        local result = ShipModels.build(seed, config.archetype or "capital", {
            faction = config.faction,
            material = config.material,
        })
        Profiler.End()
        return result
    elseif shipType == Enums.ShipType.Basic then
        Log.Debug("@@@ ShipGenerator.Basic:(create) - hull = %s, res = %s", hull, res)
        Profiler.Begin('Gen.ShipBasic.Placeholder')
        local archetype = config.archetype or config.role or "trader"
        local result = ShipModels.build(seed, archetype, {
            faction = config.faction,
            material = config.material,
        })
        Profiler.End()
        return result
    end

    Log.Warn("Unknown ship type: %s, defaulting to Fighter", shipType)
    return generateShipMesh(seed, Enums.ShipType.Fighter, hull, res, config)
end

local function unpackGeneratedGeometry(generated, fallbackMaterial)
    if type(generated) == "table" and generated.mesh then
        local meshes = generated.meshes
        if not meshes or #meshes == 0 then
            local mat = fallbackMaterial or (Materials.Metal and Materials.Metal:instance())
            meshes = { { mesh = generated.mesh, material = mat } }
        end
        return generated.mesh, meshes, generated
    end
    local mat = fallbackMaterial or (Materials.Metal and Materials.Metal:instance())
    return generated, { { mesh = generated, material = mat } }, nil
end

local function applyGeneratedShipData(entity, shipType, config, generated, mesh, meshes)
    entity._baseRenderMeshes = meshes
    local shipData = entity:get(ShipComponents.ShipData)
    if not shipData then
        return
    end
    shipData:setGeneratedMesh(mesh)
    shipData:setShipType(shipType)
    shipData:setHull(config and config.hull)
    shipData:setRes(config and config.res)
    if type(generated) == "table" then
        shipData:setGeneratedMountSockets(generated.sockets)
        shipData:setGeneratedEngines(generated.engines)
        shipData:setGenerationMetadata(generated.generator or (generated.dimensions and {
            dimensions = generated.dimensions,
        }) or nil)
    end
end

local function setupShipPhysics(entity, mesh, config)
    if config.position or config.scale or config.rotation or config.isKinematic ~= nil then
        local rbCmp = entity:get(Physics.RigidBody)
        if rbCmp then
            local rb = RigidBody.CreateConvexDecompositionFromMesh(mesh)

            if config.isKinematic then
                rb:setKinematic(true)
            end

            if config.position then
                rb:setPos(config.position)
            end

            if config.scale then
                rb:setScale(config.scale)
            end

            if config.rotation then
                rb:setRot(config.rotation)
            end

            rbCmp:setRigidBody(rb)
        end
    end
end

---@class FighterGenConfig
---@field material Material|nil
---@field hull any
---@field res any
---@field position Position|nil
---@field scale number|nil
---@field rotation Quat|nil
---@field isKinematic boolean|nil

---Create a Fighter ship with automatic mesh generation
---@param seed integer
---@param config FighterGenConfig|nil Configuration {material, hull, res, position, scale, rotation, isKinematic}
---@param stats ShipStats|nil
---@return Entity
function ShipGenerator:createFighter(seed, config, stats)
    config = config or {}
    local shipType = Enums.ShipType.Fighter

    local generated = generateShipMesh(seed, shipType, config.hull, config.res, config)
    local mesh, meshes, record = unpackGeneratedGeometry(generated, config.material)

    local entity = ShipEntity(seed, meshes, shipType, stats)
    setupShipPhysics(entity, mesh, config)
    applyGeneratedShipData(entity, shipType, config, record, mesh, meshes)

    return entity
end

---Create a Capital ship with automatic mesh generation
---@param seed integer
---@param config table|nil Configuration {material, hull, res, position, scale, rotation, isKinematic}
---@param stats ShipStats|nil
---@return Entity
function ShipGenerator:createCapital(seed, config, stats)
    config = config or {}
    local shipType = Enums.ShipType.Capital

    local generated = generateShipMesh(seed, shipType, config.hull, config.res, config)
    local mesh, meshes, record = unpackGeneratedGeometry(generated, config.material)

    local entity = ShipEntity(seed, meshes, shipType, stats)
    setupShipPhysics(entity, mesh, config)
    applyGeneratedShipData(entity, shipType, config, record, mesh, meshes)

    return entity
end

---Create a Basic ship with automatic mesh generation
---@param seed integer
---@param config table|nil Configuration {material, hull, res, position, scale, rotation, isKinematic}
---@param stats ShipStats|nil
---@return Entity
function ShipGenerator:createBasic(seed, config, stats)
    config = config or {}
    local shipType = Enums.ShipType.Basic

    local generated = generateShipMesh(seed, shipType, config.hull, config.res, config)
    local mesh, meshes, record = unpackGeneratedGeometry(generated, config.material)

    local entity = ShipEntity(seed, meshes, shipType, stats)
    setupShipPhysics(entity, mesh, config)
    applyGeneratedShipData(entity, shipType, config, record, mesh, meshes)

    return entity
end

---Create a ship using the reusable ship-type registry.
---@param seed integer
---@param shipType ShipType
---@param config table|nil
---@param stats ShipStats|nil
---@return Entity
function ShipGenerator:create(seed, shipType, config, stats)
    assert(shipType == Enums.ShipType.Fighter
        or shipType == Enums.ShipType.Capital
        or shipType == Enums.ShipType.Basic,
        "ship generator requires a known Enums.ShipType value")
    if shipType == Enums.ShipType.Fighter then
        return self:createFighter(seed, config, stats)
    elseif shipType == Enums.ShipType.Capital then
        return self:createCapital(seed, config, stats)
    end
    return self:createBasic(seed, config, stats)
end

---Create a ship of random type
---@param seed integer
---@param config table|nil Configuration
---@param stats ShipStats|nil
---@return Entity
function ShipGenerator:createRandom(seed, config, stats)
    local rng = RNG.Create(seed)
    local shipType = rng:choose({
        Enums.ShipType.Fighter,
        Enums.ShipType.Capital,
        Enums.ShipType.Basic
    })

    if shipType == Enums.ShipType.Fighter then
        return ShipGenerator:createFighter(seed, config, stats)
    elseif shipType == Enums.ShipType.Capital then
        return ShipGenerator:createCapital(seed, config, stats)
    else
        return ShipGenerator:createBasic(seed, config, stats)
    end
end

return ShipGenerator()
