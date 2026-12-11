use glam::Vec2;

use super::backdrop::UIRendererBackdrop;
use super::image::UIRendererImage;
use super::panel::UIRendererPanel;
use super::rect::UIRendererRect;
use super::shape::{UIRendererShape, UIShapeGeometry};
use super::text::UIRendererText;
use super::{
    UIRendererBackdropId, UIRendererImageId, UIRendererLayerId, UIRendererPanelId,
    UIRendererRectId, UIRendererShapeId, UIRendererTextId,
};
use crate::render::{ClipRect, Renderer, Samplers, Shape, Tex2D};

/// One thing a layer draws, in the order it was added: what is added later is
/// drawn over what came before (painter's order, as in the widget tree).
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum UIRendererItem {
    Backdrop(UIRendererBackdropId),
    Image(UIRendererImageId),
    Panel(UIRendererPanelId),
    Rect(UIRendererRectId),
    Shape(UIRendererShapeId),
    Text(UIRendererTextId),
    /// A nested layer (a container's children), drawn at this point.
    Layer(UIRendererLayerId),
}

/// The items of all layers, which the layers refer to by id.
pub struct UIRendererItems<'a> {
    /// The blurred scene behind the UI this frame, if there is one.
    pub backdrop: Option<&'a Tex2D>,
    pub backdrops: &'a [UIRendererBackdrop],
    pub layers: &'a [UIRendererLayer],
    pub images: &'a [UIRendererImage],
    pub panels: &'a [UIRendererPanel],
    pub rects: &'a [UIRendererRect],
    pub shapes: &'a [UIRendererShape],
    pub texts: &'a [UIRendererText],
}

#[derive(Default)]
pub struct UIRendererLayer {
    pub parent: Option<UIRendererLayerId>,
    /// What this layer draws, in drawing order.
    pub items: Vec<UIRendererItem>,

    pub pos: Vec2,
    pub size: Vec2,
    pub clip: bool,
}

impl UIRendererLayer {
    pub fn draw(&self, r: &mut Renderer, all: &UIRendererItems<'_>) {
        if self.clip {
            // extend clip area by 1 pixel to avoid border overlapping
            ClipRect::push_combined(
                r,
                self.pos.x - 1.0,
                self.pos.y - 1.0,
                self.size.x + 2.0,
                self.size.y + 2.0,
            );
        }

        for item in &self.items {
            match *item {
                UIRendererItem::Backdrop(id) => {
                    Self::draw_backdrop(r, &all.backdrops[*id], all.backdrop)
                }
                UIRendererItem::Image(id) => Self::draw_image(r, &all.images[*id]),
                UIRendererItem::Panel(id) => Self::draw_panel(r, &all.panels[*id]),
                UIRendererItem::Rect(id) => Self::draw_rect(r, &all.rects[*id]),
                UIRendererItem::Shape(id) => Self::draw_shape(r, &all.shapes[*id]),
                UIRendererItem::Text(id) => Self::draw_text(r, &all.texts[*id]),
                UIRendererItem::Layer(id) => all.layers[*id].draw(r, all),
            }
        }

        if self.clip {
            ClipRect::pop(r);
        }
    }

    fn draw_panel(r: &mut Renderer, panel: &UIRendererPanel) {
        let pad: f32 = 64.0;
        let x = panel.pos.x - pad;
        let y = panel.pos.y - pad;
        let sx = panel.size.x + 2.0 * pad;
        let sy = panel.size.y + 2.0 * pad;

        r.imm_shape(
            Shape::Panel,
            x,
            y,
            sx,
            sy,
            &panel.color,
            [panel.inner_alpha, panel.bevel, 0.0, 0.0],
        );
    }

    fn draw_backdrop(r: &mut Renderer, item: &UIRendererBackdrop, backdrop: Option<&Tex2D>) {
        let vp = r.target_size();
        // No blurred scene (no scene drawn this frame): the flat colour.
        let backdrop = backdrop
            .filter(|_| item.frost > 0.0)
            .map(|tex| (tex.view(), Samplers::LinearClamp.id()));
        r.imm_backdrop(
            backdrop,
            [item.pos.x, item.pos.y, item.size.x, item.size.y],
            [vp.x as f32, vp.y as f32],
            &item.color,
            item.frost,
            [item.fade_side.code(), item.fade_solid, item.fade_len],
        );
    }

    fn draw_image(r: &mut Renderer, image: &UIRendererImage) {
        // Sample smoothly when explicitly requested (`Gui:setImageSmooth(true)`)
        // or when the texture carries a mip chain (e.g. logos loaded via
        // `Cache.Texture(name, true)`). Otherwise keep pixel-exact point sampling.
        let sampler = if image.smooth || image.image.has_mips() {
            Samplers::LinearMipClamp
        } else {
            Samplers::Point
        };
        r.imm_textured(
            Shape::Image,
            image.image.view(),
            sampler.id(),
            [image.pos.x, image.pos.y, image.size.x, image.size.y],
            [0.0, 0.0, 1.0, 1.0],
            &image.color,
        );
    }

    fn draw_rect(r: &mut Renderer, rect: &UIRendererRect) {
        if let Some(s) = rect.outline {
            let (x, y, w, h) = (rect.pos.x, rect.pos.y, rect.size.x, rect.size.y);
            r.imm_rect(x, y, w, s, &rect.color);
            r.imm_rect(x, y + h - s, w, s, &rect.color);
            r.imm_rect(x, y + s, s, h - 2.0 * s, &rect.color);
            r.imm_rect(x + w - s, y + s, s, h - 2.0 * s, &rect.color);
        } else {
            r.imm_rect(
                rect.pos.x,
                rect.pos.y,
                rect.size.x,
                rect.size.y,
                &rect.color,
            );
        }
    }

    fn draw_shape(r: &mut Renderer, shape: &UIRendererShape) {
        match shape.geometry {
            UIShapeGeometry::Quad {
                pos,
                size,
                params,
                fade,
            } => r.imm_shape_faded(
                shape.shape,
                pos.x,
                pos.y,
                size.x,
                size.y,
                &shape.color,
                params,
                fade,
            ),
            UIShapeGeometry::Triangle { points, pad } => {
                r.imm_tri_shape(shape.shape, points.map(|p| p.to_array()), &shape.color, pad)
            }
            UIShapeGeometry::Stroke { stroke, look } => r.imm_stroke(&stroke, &shape.color, &look),
        }
    }

    fn draw_text(r: &mut Renderer, text: &UIRendererText) {
        let font = &text.font;
        let (x, y) = (text.pos.x, text.pos.y);
        match &text.outline {
            Some(o) => font.draw_with_outline(r, &text.text, x, y, &text.color, o),
            None => font.draw(r, &text.text, x, y, &text.color),
        }
    }
}
