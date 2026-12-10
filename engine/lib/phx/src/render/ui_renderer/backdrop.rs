use glam::Vec2;

use crate::render::Color;

/// The edge a widget's background fades away from (`HmGui::set_background_fade`).
#[derive(Debug, Clone, Copy, PartialEq, Eq, Default)]
pub enum UIFadeSide {
    #[default]
    None,
    Left,
    Right,
    Top,
    Bottom,
}

impl UIFadeSide {
    /// The number the `ui_fade` shader include reads.
    pub fn code(self) -> f32 {
        match self {
            UIFadeSide::None => 0.0,
            UIFadeSide::Left => 1.0,
            UIFadeSide::Right => 2.0,
            UIFadeSide::Top => 3.0,
            UIFadeSide::Bottom => 4.0,
        }
    }
}

/// A widget background over the blurred scene (frosted glass) and/or fading
/// out from one edge.
#[derive(Clone)]
pub struct UIRendererBackdrop {
    pub pos: Vec2,
    pub size: Vec2,
    pub color: Color,
    /// How much of the blurred scene shows through (0: a plain translucent
    /// background).
    pub frost: f32,
    pub fade_side: UIFadeSide,
    /// Pixels from the fade side drawn whole, then pixels over which it fades.
    pub fade_solid: f32,
    pub fade_len: f32,
}
