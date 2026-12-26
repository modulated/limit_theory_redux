-- Explosion Showcase: the ways ships and stations go (DeathBlasts), one after
-- another, next to the player's ship. The camera orbits a hull or a station;
-- the period key destroys it, as the game does. Its own keys are on the
-- numpad, so the ship's keys still work: 5 picks the next kind, Enter loops
-- it, . freezes it, 6 (held) runs a frozen one on, 0 puts it back whole.

local Registry = require("Core.ECS.Registry")
local PhysicsComponents = require("Modules.Physics.Components")
local RenderingComponents = require("Modules.Rendering.Components")
local DeathBlasts = require("Modules.Constructs.Systems.DeathBlasts")
local ShipGenerator = require("Modules.Constructs.Managers.Generators.ShipGenerator")
local StationGenerator = require("Modules.Constructs.Managers.Generators.StationGenerator")
local HullWreck = require("Shared.Gen.Models.HullWreck")
local Helpers = require("Config.Scenarios.Helpers")

--- What goes each way: a hull of a size of ship that does (npcs.toml), or a station.
---@class (exact) ShowcaseSubject
---@field kind BlastKind
---@field label string
---@field sizeClass string
---@field archetype string
---@field scale number
---@field station boolean|nil

---@type ShowcaseSubject[]
local SUBJECTS = {
    { kind = "pop", label = "Pop: small ships", sizeClass = "small", archetype = "small", scale = 0.014 },
    { kind = "breach", label = "Rolling breach: medium and large ships", sizeClass = "large", archetype = "large",
        scale = 0.042 },
    { kind = "annihilation", label = "Annihilation: remnant aboard, haulers, miners and rakers", sizeClass = "medium",
        archetype = "trader", scale = 0.026 },
    { kind = "warp", label = "Warp breach: capitals", sizeClass = "capital", archetype = "capital", scale = 0.056 },
    { kind = "hub", label = "Hub blast: stations", sizeClass = "capital", archetype = "tradeHub", scale = 0.55,
        station = true },
    { kind = "critical", label = "Core critical: refineries and shipyards", sizeClass = "capital",
        archetype = "refinery", scale = 0.55, station = true },
}

local DISTANCE = 30.0 -- from the player's ship (game units, 1 = 10 km)
local REST = 1.5      -- seconds between a looped one's end and the next

---@type Entity|nil what the camera orbits: where they go
local anchorEntity

---@param data { blast?: DeathBlast|nil, subject?: Entity|nil } the scenario's data
local function clear(data)
    DeathBlasts.clear()
    data.blast = nil
    if data.subject and data.subject:isValid() then
        Registry:destroyEntity(data.subject, Registry.DESTROY_MODE.DESTROY_CHILDREN)
    end
    data.subject = nil
end

--- The kind's hull, whole, with the camera round it. `turn` moves the camera
--- to its lit side, at a distance to suit it.
---@param game Meridian
---@param turn boolean
local function stage(game, turn)
    local data = game.scenarioData
    clear(data)
    local spec, anchor = assert(SUBJECTS[data.preset]), assert(anchorEntity)
    local pos = anchor:get(PhysicsComponents.Transform):getPos()
    ---@type Entity
    local subject
    if spec.station then
        subject = StationGenerator:createStation(data.seed, {
            archetype = spec.archetype, position = pos, scale = spec.scale, isKinematic = true,
        })
    else
        subject = ShipGenerator:create(data.seed, Enums.ShipType.Basic, {
            archetype = spec.archetype, position = pos, scale = spec.scale, isKinematic = true,
        })
        HullWreck.prepare(subject._baseRenderMeshes or {}, DeathBlasts.styleOf(subject, spec.sizeClass))
    end
    data.subject = subject
    local render = subject:get(RenderingComponents.Render)
    if render then render:appearAtOnce() end
    if turn then
        local radius = Helpers.radius(subject)
        game:setOrbitFocus(anchor, {
            distance = radius * (spec.station and 4 or 14), minDistance = radius * 1.5, maxDistance = radius * 25, zoomRatio = 0.15,
        })
    end
end

---@param game Meridian
local function destroy(game)
    local data = game.scenarioData
    if data.blast or not data.subject then stage(game, false) end
    local subject, spec = assert(data.subject), assert(SUBJECTS[data.preset])
    data.serial = data.serial + 1
    data.rest = REST
    data.blast = DeathBlasts.begin(subject, spec.sizeClass, data.serial * 7919, nil, spec.kind)
    local render = subject:get(RenderingComponents.Render)
    if render and not spec.station then render:setVisible(false) end
end

return {
    name = "Explosion Showcase",
    description = "The ways ships and stations go, up close: the period key sets one off, numpad 5 picks the next.",
    stations = false,

    ---@param game Meridian
    setup = function(game)
        local data = game.scenarioData
        data.seed = game.rng:get31()
        data.serial, data.preset, data.rest = 0, 1, REST
        data.loop, data.frozen = false, false

        local anchor = Registry:createEntity()
        Registry:add(anchor, PhysicsComponents.Transform())
        anchor:get(PhysicsComponents.Transform):setPos(Helpers.outward(game, DISTANCE))
        game:addSceneEntity(anchor)
        data.anchor, anchorEntity = anchor, anchor
        stage(game, true)
    end,

    ---@param game Meridian
    ---@param dt number
    onInput = function(game, dt)
        local data = game.scenarioData
        if Input:isPressed(Button.KeyboardPeriod) then
            destroy(game)
        elseif Input:isPressed(Button.KeyboardNumpadEnter) then
            data.loop = not data.loop
            if data.loop and not data.blast then destroy(game) end
        elseif Input:isPressed(Button.KeyboardNumpad5) then
            data.preset = data.preset % #SUBJECTS + 1
            stage(game, true)
            if data.loop then destroy(game) end
        elseif Input:isPressed(Button.KeyboardNumpad0) then
            data.loop = false
            stage(game, false)
        end
        if Input:isPressed(Button.KeyboardNumpadDecimal) then data.frozen = not data.frozen end

        local blast = data.blast
        if not blast then return end
        DeathBlasts.freeze(blast, data.frozen == true and not Input:isDown(Button.KeyboardNumpad6))
        if data.loop and blast.age >= blast.spec.length then
            data.rest = data.rest - dt
            if data.rest <= 0 then destroy(game) end
        end
    end,

    controls = {
        { keys = ".", action = "Destroy it" },
        { keys = "Numpad 5", action = "Next kind" },
        { keys = "Numpad Enter", action = "Loop on / off" },
        { keys = "Numpad .", action = "Freeze / unfreeze" },
        { keys = "Numpad 6 (held)", action = "Run on while frozen" },
        { keys = "Numpad 0", action = "Whole again" },
    },

    ---@param game Meridian
    ---@return string[]
    overlayLines = function(game)
        local data = game.scenarioData
        local spec, blast = SUBJECTS[data.preset or 1], data.blast
        local status = blast and string.format("%.2f of %.2f s", math.min(blast.age, blast.spec.length), blast.spec.length)
            or "whole"
        return {
            "Explosion Showcase",
            (spec and spec.label or "") .. "   " .. status
                .. (data.loop and "   LOOP" or "") .. (data.frozen and "   FROZEN" or ""),
            ". destroy it    Numpad: 5 next kind    Enter loop    0 whole again",
            "Numpad: . freeze    6 run on (hold)    F5: reload shaders",
        }
    end,

    ---@param game Meridian
    teardown = function(game)
        clear(game.scenarioData)
        anchorEntity = nil
    end,
}
