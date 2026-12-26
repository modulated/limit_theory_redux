use super::*;
use crate::error::Error;

#[derive(Copy, Clone)]
#[repr(C)]
pub struct Triangle {
    pub vertices: [Vec3; 3],
}

impl Triangle {
    pub fn validate(&self) -> Error {
        let v = &self.vertices;
        for vertex in v {
            let e = validate_vec3(*vertex);
            if e != 0 {
                return 0x400000 | e;
            }
        }
        let eq01 = v[0] == v[1];
        let eq12 = v[1] == v[2];
        let eq20 = v[2] == v[0];
        if eq01 || eq12 || eq20 {
            return (0x400000 | 0x40) as Error;
        }
        let e01 = v[0].distance(v[1]);
        let e12 = v[1].distance(v[2]);
        let e20 = v[2].distance(v[0]);
        let shortest: f32 = f32::min(f32::min(e01, e12), e20);
        if shortest < 0.75 * 1e-4 {
            return (0x400000 | 0x8) as Error;
        }
        0 as Error
    }
}
