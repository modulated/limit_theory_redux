-- AUTO GENERATED. DO NOT MODIFY!
---@meta

-- Usage bits for `TexUsages` and for the Lua `desc.usage` field
-- (`bit.bor(TexUsage.Sampled, TexUsage.CopySrc)`).
---@enum TexUsage
TexUsage = {
    -- Sampled by shaders.
    Sampled = 1,
    -- Rendered to (a pass attachment). Not valid for 1D textures.
    Attachment = 2,
    -- Read back or copied from.
    CopySrc = 4,
    -- Uploaded to or copied into.
    CopyDst = 8,
    -- Data read only with `texelFetch` (never filtered or blended): `R32F`
    -- and `RGBA32F` keep full precision on every adapter, also on those that
    -- cannot filter 32-bit floats. Implies `Sampled`.
    Data = 16,
}
