use super::*;

#[derive(Debug, Copy, Clone, Default, PartialEq)]
#[repr(C)]
pub struct Box3 {
    pub lower: Vec3,
    pub upper: Vec3,
}

impl Box3 {
    pub const fn new(lower: Vec3, upper: Vec3) -> Box3 {
        Box3 { lower, upper }
    }

    pub fn union(a: Box3, b: Box3) -> Box3 {
        Box3 {
            lower: Vec3 {
                x: f32::min(a.lower.x, b.lower.x),
                y: f32::min(a.lower.y, b.lower.y),
                z: f32::min(a.lower.z, b.lower.z),
            },
            upper: Vec3 {
                x: f32::max(a.upper.x, b.upper.x),
                y: f32::max(a.upper.y, b.upper.y),
                z: f32::max(a.upper.z, b.upper.z),
            },
        }
    }

    pub fn intersection(a: Box3, b: Box3) -> Box3 {
        Box3 {
            lower: Vec3 {
                x: f32::max(a.lower.x, b.lower.x),
                y: f32::max(a.lower.y, b.lower.y),
                z: f32::max(a.lower.z, b.lower.z),
            },
            upper: Vec3 {
                x: f32::min(a.upper.x, b.upper.x),
                y: f32::min(a.upper.y, b.upper.y),
                z: f32::min(a.upper.z, b.upper.z),
            },
        }
    }

    pub fn center(&self) -> Vec3 {
        Vec3::new(
            (self.lower.x + self.upper.x) / 2.0f32,
            (self.lower.y + self.upper.y) / 2.0f32,
            (self.lower.z + self.upper.z) / 2.0f32,
        )
    }

    pub fn add(&mut self, point: Vec3) {
        self.lower = Vec3::min(self.lower, point);
        self.upper = Vec3::max(self.upper, point);
    }

    pub fn volume(&self) -> f32 {
        (self.upper.x - self.lower.x)
            * (self.upper.y - self.lower.y)
            * (self.upper.z - self.lower.z)
    }

    pub fn half_extents(&self) -> Vec3 {
        Vec3::new(
            self.upper.x - self.lower.x,
            self.upper.y - self.lower.y,
            self.upper.z - self.lower.z,
        ) * 0.5
    }

    pub fn contains(a: Box3, b: Box3) -> bool {
        a.lower.x <= b.lower.x
            && a.upper.x >= b.upper.x
            && a.lower.y <= b.lower.y
            && a.upper.y >= b.upper.y
            && a.lower.z <= b.lower.z
            && a.upper.z >= b.upper.z
    }

    /// Whether a ray from `ro` meets the box. `rdi` is one over its direction,
    /// infinite along an axis it does not move on.
    pub fn intersects_ray(&self, ro: Vec3, rdi: Vec3) -> bool {
        let mut t_min = f64::NEG_INFINITY;
        let mut t_max = f64::INFINITY;
        for axis in 0..3 {
            let t1 = (rdi[axis] * (self.lower[axis] - ro[axis])) as f64;
            let t2 = (rdi[axis] * (self.upper[axis] - ro[axis])) as f64;
            // A ray along a face, starting on it: infinity times zero is NaN.
            // It is within the box on that axis all the way.
            if t1.is_nan() || t2.is_nan() {
                continue;
            }
            t_min = t_min.max(t1.min(t2));
            t_max = t_max.min(t1.max(t2));
        }
        t_max >= t_min && t_max > 0.0
    }

    pub fn intersects_box(a: Box3, b: Box3) -> bool {
        if a.lower.x > b.upper.x || a.upper.x < b.lower.x {
            return false;
        }
        if a.lower.y > b.upper.y || a.upper.y < b.lower.y {
            return false;
        }
        if a.lower.z > b.upper.z || a.upper.z < b.lower.z {
            return false;
        }
        true
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_ray_along_a_face_meets_the_box() {
        let unit = Box3::new(Vec3::ZERO, Vec3::ONE);
        let towards = |x: f32, y: f32, z: f32| Vec3::new(1.0 / x, 1.0 / y, 1.0 / z);
        // Starting on the plane of a face, moving along it: infinity times zero
        assert!(unit.intersects_ray(Vec3::new(-1.0, 0.0, 0.5), towards(1.0, 0.0, 0.0)));
        assert!(unit.intersects_ray(Vec3::new(-1.0, 0.5, 0.5), towards(1.0, 0.0, 0.0)));
        assert!(!unit.intersects_ray(Vec3::new(-1.0, 2.0, 0.5), towards(1.0, 0.0, 0.0)));
        assert!(!unit.intersects_ray(Vec3::new(2.0, 0.5, 0.5), towards(1.0, 0.0, 0.0)));
    }
}
