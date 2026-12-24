use glam::Vec2;

use crate::render::{Color, Tex2D};

#[derive(Clone)]
pub struct UIRendererImage {
    pub pos: Vec2,
    pub size: Vec2,
    pub image: Tex2D,
    /// Multiplies every texel (`HmGui::set_image_color` combined with widget opacity).
    pub color: Color,
    /// Sample bilinearly between mip levels instead of taking the nearest texel.
    pub smooth: bool,
    /// Normalized `[u0, v0, u1, v1]` subrect within `image`.
    pub uv: [f32; 4],
}
