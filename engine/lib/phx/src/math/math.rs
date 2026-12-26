// Re-export glam types.
pub use glam::{
    DVec2, DVec3, DVec4, IVec2, IVec3, IVec4, Vec2, Vec3, Vec4, dvec2, dvec3, dvec4, ivec2, ivec3,
    ivec4, vec2, vec3, vec4,
};

use super::lerp;

pub struct Math;

#[luajit_ffi_gen::luajit_ffi]
impl Math {
    pub fn clamp(x: f64, a: f64, b: f64) -> f64 {
        x.clamp(a, b)
    }

    pub fn clamp01(x: f64) -> f64 {
        x.clamp(0.0, 1.0)
    }

    pub fn round(x: f64) -> f64 {
        f64::round(x)
    }

    pub fn lerp(a: f64, b: f64, t: f64) -> f64 {
        lerp(a, b, t)
    }

    pub fn sign(x: f64) -> f64 {
        if x > 0.0 {
            1.0
        } else if x < 0.0 {
            -1.0
        } else {
            0.0
        }
    }
}
