-- AUTO GENERATED. DO NOT MODIFY!
---@meta

-- Sampler presets. The discriminant is the `SamplerId`, so
-- `Samplers.LinearClamp` can be passed wherever a sampler is expected.
---@enum Samplers
Samplers = {
    Point = 0,
    PointRepeat = 1,
    LinearClamp = 2,
    LinearRepeat = 3,
    LinearMipClamp = 4,
    LinearMipRepeat = 5,
    -- `LinearMipRepeat` with 16x anisotropic filtering: the state the old
    -- `Texture` class gave every material texture.
    LinearMipRepeatAniso = 6,
}
