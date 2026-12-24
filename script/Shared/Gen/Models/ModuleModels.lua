--- What little of a ship's modules shows on the outside of its hull.
---
--- Most modules are inside, and nothing of them is drawn. Only what has to be
--- out there to work is: a burner's nozzle, a survey dish, a field projector,
--- a repair arm, a drone rack (ABILITY_LOOKS).
---
--- Because `RenderCoreSystem` draws every entry in a ship's `RenderComponent`
--- mesh list using the ship's single rigid-body transform, module geometry is
--- built directly in the hull's local coordinate space (-Z = forward, +Z = aft,
--- +Y = up, +X = starboard).
local MeshBuilder = require("Shared.Gen.Models.MeshBuilder")

local ModuleModels = {}

local LOOKS = {
    thruster  = { 1.00, 0.52, 0.18 },
    sensor    = { 0.25, 0.96, 0.84 },
    projector = { 0.55, 0.35, 1.00 },
    repair    = { 0.32, 0.96, 0.45 },
    rack      = { 0.95, 0.72, 0.25 },
}
--- The abilities that need something outside the hull, and what.
local ABILITY_LOOKS = {
    afterburner = "thruster",
    surveyScan = "sensor",
    gravTether = "projector", gravField = "projector", interdictPulse = "projector",
    repairPulse = "repair",
    repairDrone = "rack", familiar = "rack", carrionDrones = "rack", grotesques = "rack", choir = "rack",
    pickers = "rack", gleaners = "rack", gravediggers = "rack",
}

--- What of a module shows on the hull, or nil when it is all inside.
---@param def FittingDefinition|nil
---@return string|nil kind, boolean anointed
function ModuleModels.classify(def)
    local kind = def and def.ability and ABILITY_LOOKS[def.ability.key]
    if not def or not kind then return nil, false end
    return kind, def.prize == true or (def.displayName or ""):find(", Anointed", 1, true) ~= nil
end

--- Add one module pod's geometry into `hull`, `glow`, and `trim` builders at
--- `(px, py, pz)` scaled by `s` (hull-relative scale) and mirrored if `mirror`.
---@param hull MeshBuilder
---@param glow MeshBuilder
---@param trim MeshBuilder
---@param kind string
---@param px number
---@param py number
---@param pz number
---@param s number
---@param mirror boolean
local function emitModule(hull, glow, trim, kind, px, py, pz, s, mirror)
    if kind == "rack" then
        -- A strapped rack the drones fly from
        hull:addBeveledBox({ px, py, pz }, { 0.24 * s, 0.22 * s, 0.56 * s }, 0.06 * s, { ao = 0.86, mirror = mirror })
        -- Retaining strap bands & end-cap bumper frames on dark trim
        for _, oz in ipairs({ -0.34 * s, 0, 0.34 * s }) do
            trim:addBox({ px, py, pz + oz }, { 0.27 * s, 0.24 * s, 0.045 * s }, { ao = 0.68, mirror = mirror })
        end
        trim:addBox({ px, py - 0.22 * s, pz }, { 0.16 * s, 0.04 * s, 0.48 * s }, { ao = 0.64, mirror = mirror })
        glow:addBox({ px, py + 0.18 * s, pz }, { 0.05 * s, 0.03 * s, 0.36 * s }, { mirror = mirror })

    elseif kind == "thruster" then
        -- Bolt-on auxiliary thruster nacelle / vernier engine pod
        hull:addBeveledBox({ px, py, pz }, { 0.18 * s, 0.18 * s, 0.46 * s }, 0.05 * s, {
            ao = 0.88, foreScale = 0.72, mirror = mirror,
        })
        trim:addHullRibs({ px, py, pz }, { 0.20 * s, 0.20 * s, 0.34 * s }, 2, { ao = 0.68, mirror = mirror })
        trim:addEngineBell({ px, py, pz + 0.50 * s }, 0.15 * s, 0.19 * s, 0.22 * s, {
            sides = 8, ao = 0.74, mirror = mirror,
        })
        -- Glowing exhaust ring
        glow:addPrism({ px, py, pz + 0.58 * s }, 0.05 * s, {
            radiusA = 0.12 * s, radiusB = 0.12 * s, sides = 8, axis = "z", mirror = mirror,
        })

    elseif kind == "sensor" then
        -- Extending dorsal/flank parabolic sensor dish & antenna mast
        hull:addBox({ px, py, pz }, { 0.14 * s, 0.10 * s, 0.24 * s }, { ao = 0.86, mirror = mirror })
        trim:addPrism({ px, py + 0.20 * s, pz }, 0.26 * s, {
            radiusA = 0.045 * s, radiusB = 0.06 * s, sides = 6, axis = "y", ao = 0.74, mirror = mirror,
        })
        hull:addDish({ px, py + 0.34 * s, pz - 0.04 * s }, 0.26 * s, 0.16 * s, {
            sides = 8, axis = "z", ao = 0.92, mirror = mirror,
        })
        trim:addTorus({ px, py + 0.34 * s, pz - 0.14 * s }, 0.25 * s, 0.022 * s, {
            ringSegs = 8, tubeSegs = 4, axis = "z", ao = 0.74, mirror = mirror,
        })
        glow:addPrism({ px, py + 0.34 * s, pz - 0.22 * s }, 0.08 * s, {
            radiusA = 0.04 * s, radiusB = 0.02 * s, sides = 6, axis = "z", mirror = mirror,
        })

    elseif kind == "projector" then
        -- A dorsal field ring round its core
        hull:addBeveledBox({ px, py, pz }, { 0.34 * s, 0.20 * s, 0.62 * s }, 0.06 * s, { ao = 0.88 })
        trim:addTorus({ px, py + 0.26 * s, pz }, 0.36 * s, 0.07 * s, {
            ringSegs = 12, tubeSegs = 6, axis = "z", ao = 0.76,
        })
        trim:addHullRibs({ px, py, pz }, { 0.37 * s, 0.18 * s, 0.44 * s }, 2, { ao = 0.68 })
        glow:addTorus({ px, py + 0.26 * s, pz }, 0.28 * s, 0.04 * s, {
            ringSegs = 12, tubeSegs = 6, axis = "z",
        })
        glow:addPrism({ px, py + 0.26 * s, pz }, 0.76 * s, {
            radiusA = 0.09 * s, radiusB = 0.09 * s, sides = 8, axis = "z",
        })

    elseif kind == "repair" then
        -- Armored hull-repair welder bay with twin emitter arms & cooling vent
        hull:addBeveledBox({ px, py, pz }, { 0.20 * s, 0.16 * s, 0.38 * s }, 0.05 * s, { ao = 0.88, mirror = mirror })
        trim:addBox({ px, py + 0.18 * s, pz }, { 0.06 * s, 0.10 * s, 0.22 * s }, { ao = 0.74, mirror = mirror })
        trim:addVentGrille({ px, py + 0.16 * s, pz + 0.16 * s }, { 0.12 * s, 0.035 * s, 0.14 * s }, 3, {
            ao = 0.66, mirror = mirror,
        })
        glow:addBox({ px, py + 0.20 * s, pz - 0.08 * s }, { 0.14 * s, 0.04 * s, 0.10 * s }, { mirror = mirror })
    end
end

--- Hardpoint bay offsets (in fractions of hull beam, height, length) for up to
--- 8 fitted module slots. Mirror-able flank modules sit bilaterally so the ship
--- stays sleek and symmetrical; spine/keel modules sit on the centerline.
local SLOT_BAYS = {
    { x =  0.48, y = -0.18, z =  0.08, mirror = true  }, -- Slot 1: lower mid flanks
    { x =  0.46, y =  0.14, z =  0.18, mirror = true  }, -- Slot 2: upper aft-mid flanks
    { x =  0.00, y = -0.44, z =  0.05, mirror = false }, -- Slot 3: ventral keel bay
    { x =  0.00, y =  0.54, z =  0.22, mirror = false }, -- Slot 4: dorsal aft spine
    { x =  0.44, y = -0.14, z = -0.18, mirror = true  }, -- Slot 5: fore-mid flanks
    { x =  0.00, y = -0.44, z = -0.18, mirror = false }, -- Slot 6: fore ventral bay
    { x =  0.48, y =  0.10, z =  0.34, mirror = true  }, -- Slot 7: aft shoulder pods
    { x =  0.00, y =  0.58, z = -0.02, mirror = false }, -- Slot 8: dorsal citadel spine
}

--- Build `MeshWithMaterial[]` for the modules of `loadout` that show outside,
--- sized and positioned against `dimensions` (`{ length, beam, height }`).
---@param loadout LoadoutComponent|nil
---@param dimensions { length?: number, beam?: number, height?: number }|nil { length, beam, height }
---@return MeshWithMaterial[]
function ModuleModels.buildForLoadout(loadout, dimensions)
    if not loadout or not loadout.getModuleSlots then return {} end
    local dims = dimensions or { length = 6.0, beam = 2.2, height = 1.4 }
    local L, B, H = dims.length or 6.0, dims.beam or 2.2, dims.height or 1.4
    local podScale = math.min(B, H) * 0.52

    local hull = MeshBuilder.new()
    local trim = MeshBuilder.new()
    ---@type table<string, { builder: MeshBuilder, rgb: number[] }>
    local glowByKey = {}
    local anyModule = false
    local hasAnointed = false

    local slots = loadout:getModuleSlots() or 0
    for slot = 1, slots do
        local def = loadout:getModule(slot)
        local kind, anointed = ModuleModels.classify(def)
        if kind then
            anyModule = true
            local rgb = LOOKS[kind]
            hasAnointed = hasAnointed or anointed
            local bay = SLOT_BAYS[((slot - 1) % #SLOT_BAYS) + 1]
            -- Projectors and sensors go along the spine, drone racks under the keel
            ---@type number, number, number, boolean
            local px, py, pz, mirror
            local size = podScale
            if kind == "projector" then
                px, py, pz, mirror = 0, H * 0.42, L * (0.08 + 0.12 * (slot % 3)), false
                size = podScale * 0.7
            elseif kind == "rack" then
                px, py, pz, mirror = 0, H * -0.44, L * (-0.2 + 0.2 * (slot % 3)), false
            elseif kind == "sensor" and bay.mirror then
                px, py, pz, mirror = 0, H * (0.50 + 0.04 * (slot % 3)), L * (-0.12 + 0.14 * (slot % 3)), false
            elseif kind == "thruster" then
                px, py, pz, mirror = B * 0.44, H * (slot % 2 == 0 and 0.14 or -0.14), L * 0.34, true
            else
                px, py, pz, mirror = B * bay.x, H * bay.y, L * bay.z, bay.mirror
            end

            local colorKey = string.format("%.2f_%.2f_%.2f", rgb[1], rgb[2], rgb[3])
            local glowEntry = glowByKey[colorKey]
            if not glowEntry then
                glowEntry = { builder = MeshBuilder.new(), rgb = rgb }
                glowByKey[colorKey] = glowEntry
            end
            emitModule(hull, glowEntry.builder, trim, kind, px, py, pz, size, mirror)
        end
    end

    if not anyModule then return {} end

    local paint = hasAnointed
        and { 0.88, 0.74, 0.30, 0.48 }
        or { 0.45, 0.62, 0.78, 0.32 }
    local entries = {
        { mesh = hull, material = MeshBuilder.metalMaterial(paint, { 0.20, 2.0, 0.4, 0.0 }, "02_gray", 0.86) },
        { mesh = trim, material = MeshBuilder.shipTrim() },
    }
    -- Deterministic order over accent color buckets
    ---@type string[]
    local keys = {}
    for k in pairs(glowByKey) do keys[#keys + 1] = k end
    table.sort(keys)
    for _, k in ipairs(keys) do
        local g = glowByKey[k]
        entries[#entries + 1] = {
            mesh = g.builder,
            material = MeshBuilder.emissiveMaterial(g.rgb[1], g.rgb[2], g.rgb[3]),
        }
    end
    return MeshBuilder.assemble(entries)
end

return ModuleModels
