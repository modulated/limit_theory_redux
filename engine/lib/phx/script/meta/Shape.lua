-- AUTO GENERATED. DO NOT MODIFY!
---@meta

-- The 2D primitives, each with its own pipeline (fragment shader, blend mode
-- baked in). Parameters (`a..d` of `Imm.Shape`):
--
-- | shape | a | b | c | d |
-- |---|---|---|---|---|
-- | Circle, CircleAlpha, Hex, Ring, RingGlow, RingDim | radius | | | |
-- | Panel | inner alpha | bevel | | |
-- | Wedge | r1 | r2 | to | tw |
-- | Annulus | inner radius | outer radius | | |
-- | Box, Grid, PanelGlow, Point, PointGlow | none | | | |
--
-- Twins share a fragment shader and differ in blend mode: additive glow
-- brightens what is behind it, alpha blending can also darken it (a dark
-- halo under a glowing shape). `Ring`/`RingGlow`, `Point`/`PointGlow`,
-- `Circle`/`CircleAlpha` and `Triangle`/`TriangleAlpha`.
--
-- `Triangle`, `TriangleAlpha` and `LineGlow` have their own entry points
-- (`Imm.TriGlow`, `Imm.LineGlow`; `Renderer::imm_tri_shape`), and so has
-- `Stroke` (`Renderer::imm_stroke`), the bendable stroke whose look comes
-- from the shape parameter block: one pipeline, premultiplied, for additive
-- and alpha blended strokes alike.
--
-- `Text` and `TextOutlined` are the glyph quads of `Font::draw` and
-- `Font::draw_outlined` (`TextOutlined`: `p` = outline colour, `q` = halo
-- colour).
---@enum Shape
Shape = {
    Solid = 0,
    Image = 1,
    Text = 2,
    Box = 3,
    Circle = 4,
    Grid = 5,
    Hex = 6,
    Icon = 7,
    Panel = 8,
    PanelGlow = 9,
    Point = 10,
    PointGlow = 11,
    Ring = 12,
    RingGlow = 13,
    RingDim = 14,
    Triangle = 15,
    Wedge = 16,
    Annulus = 17,
    LineGlow = 18,
    CircleAlpha = 19,
    TriangleAlpha = 20,
    Stroke = 21,
    TextOutlined = 22,
    -- A UI background over the blurred scene (frosted glass): see
    -- `Renderer::imm_backdrop`.
    Backdrop = 23,
    -- A flat UI background fading out from one edge: `Backdrop` with no
    -- blurred scene behind it.
    Fade = 24,
}
