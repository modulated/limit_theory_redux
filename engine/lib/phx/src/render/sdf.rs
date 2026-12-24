use glam::{IVec3, Vec3};

use super::{DataFormat, Mesh, PixelFormat, Renderer, Tex3D};
use crate::math::saturate;

#[derive(Clone)]
pub struct Sdf {
    size: IVec3,
    data: Vec<Cell>,
}

#[derive(Clone, Default)]
struct Cell {
    pub value: f32,
    pub normal: Vec3,
}

/// Minimum squared length for a gradient or interpolated normal to be considered valid.
const NORMAL_EPSILON_SQ: f32 = 1e-12;

fn repair_degenerate_normals(mesh: &mut Mesh) {
    let vertex_count = mesh.get_vertex_count() as usize;
    if vertex_count == 0 {
        return;
    }

    let mut fallback = vec![Vec3::ZERO; vertex_count];
    {
        let verts = mesh.get_vertex_data();
        let indices = mesh.get_index_data();
        // Each `add_quad(a, b, c, d)` emits two triangles `[a, b, c, a, c, d]`.
        for quad in indices.as_chunks::<6>().0 {
            let q0 = quad[0] as usize;
            let q1 = quad[1] as usize;
            let q2 = quad[2] as usize;
            let q3 = quad[5] as usize;
            let quad_n = (verts[q2].p - verts[q0].p).cross(verts[q3].p - verts[q1].p);
            if quad_n.is_finite() {
                fallback[q0] += quad_n;
                fallback[q1] += quad_n;
                fallback[q2] += quad_n;
                fallback[q3] += quad_n;
            }
        }
    }

    let mut repaired = false;
    {
        let mut verts = mesh.get_vertex_data_mut();
        for (v, acc) in verts.iter_mut().zip(fallback.iter()) {
            if !v.n.is_finite() || v.n.length_squared() <= NORMAL_EPSILON_SQ {
                let acc_len_sq = acc.length_squared();
                v.n = if acc.is_finite() && acc_len_sq > NORMAL_EPSILON_SQ {
                    *acc / acc_len_sq.sqrt()
                } else {
                    Vec3::Y
                };
                repaired = true;
            }
        }
    }

    if repaired {
        mesh.inc_version();
    }
}

#[luajit_ffi_gen::luajit_ffi(name = "SDF")]
impl Sdf {
    #[bind(name = "Create")]
    pub fn new(sx: i32, sy: i32, sz: i32) -> Self {
        Self {
            size: IVec3::new(sx, sy, sz),
            data: vec![
                Cell {
                    value: 0.0,
                    normal: Vec3::ZERO,
                };
                (sx * sy * sz) as usize
            ],
        }
    }

    #[bind(name = "FromTex3D", meta = false)]
    pub fn from_tex3d(r: &mut Renderer, tex: &mut Tex3D) -> Self {
        Self {
            size: tex.get_size(),
            data: tex.get_data(r, PixelFormat::RGBA, DataFormat::Float),
        }
    }

    pub fn to_mesh(&self) -> Mesh {
        let mut mesh = Mesh::new();
        let cells = self.size - 1;
        if cells.x <= 0 || cells.y <= 0 || cells.z <= 0 {
            return mesh;
        }
        let cells_f = Vec3::new(cells.x as f32, cells.y as f32, cells.z as f32);
        let stride = IVec3 {
            x: 1,
            y: self.size.x,
            z: self.size.x * self.size.y,
        };
        let cell_stride = IVec3 {
            x: 1,
            y: cells.x,
            z: cells.x * cells.y,
        };
        let mut indices = vec![0; (cells.x * cells.y * cells.z) as usize];
        let mut needs_normal_repair = false;

        const VP: [Vec3; 8] = [
            Vec3::new(0.0, 0.0, 0.0),
            Vec3::new(1.0, 0.0, 0.0),
            Vec3::new(0.0, 1.0, 0.0),
            Vec3::new(1.0, 1.0, 0.0),
            Vec3::new(0.0, 0.0, 1.0),
            Vec3::new(1.0, 0.0, 1.0),
            Vec3::new(0.0, 1.0, 1.0),
            Vec3::new(1.0, 1.0, 1.0),
        ];
        const EDGE_TABLE: [[usize; 2]; 12] = [
            [0, 1],
            [2, 3],
            [4, 5],
            [6, 7],
            [0, 2],
            [1, 3],
            [4, 6],
            [5, 7],
            [0, 4],
            [1, 5],
            [2, 6],
            [3, 7],
        ];

        for z in 0..cells.z {
            let z0 = z as f32 / cells_f.z;
            for y in 0..cells.y {
                let y0 = y as f32 / cells_f.y;
                for x in 0..cells.x {
                    let x0 = x as f32 / cells_f.x;
                    let cell = IVec3 { x, y, z };
                    let cell_index = IVec3::dot(cell_stride, IVec3::new(x, y, z)) as usize;

                    let base_idx = IVec3::dot(stride, IVec3::new(x, y, z)) as usize;
                    let v = [
                        &self.data[base_idx],
                        &self.data[base_idx + stride.x as usize],
                        &self.data[base_idx + stride.y as usize],
                        &self.data[base_idx + (stride.x + stride.y) as usize],
                        &self.data[base_idx + stride.z as usize],
                        &self.data[base_idx + (stride.z + stride.x) as usize],
                        &self.data[base_idx + (stride.z + stride.y) as usize],
                        &self.data[base_idx + (stride.z + stride.y + stride.x) as usize],
                    ];

                    let mut mask = 0;
                    mask |= if v[0].value > 0.0 { 0x1 } else { 0 };
                    mask |= if v[1].value > 0.0 { 0x2 } else { 0 };
                    mask |= if v[2].value > 0.0 { 0x4 } else { 0 };
                    mask |= if v[3].value > 0.0 { 0x8 } else { 0 };
                    mask |= if v[4].value > 0.0 { 0x10 } else { 0 };
                    mask |= if v[5].value > 0.0 { 0x20 } else { 0 };
                    mask |= if v[6].value > 0.0 { 0x40 } else { 0 };
                    mask |= if v[7].value > 0.0 { 0x80 } else { 0 };

                    if mask == 0 || mask == 0xff {
                        indices[cell_index] = -1;
                    } else {
                        let mut tw = 0.0;
                        let mut offset = Vec3::ZERO;
                        let mut n = Vec3::ZERO;
                        for edge in EDGE_TABLE {
                            let i0 = edge[0];
                            let i1 = edge[1];
                            let v0 = &v[i0];
                            let v1 = &v[i1];
                            if (v0.value > 0.0) != (v1.value > 0.0) {
                                let t = saturate((v0.value / (v0.value - v1.value)) as f64) as f32;
                                offset += VP[i0].lerp(VP[i1], t);
                                n += v0.normal.lerp(v1.normal, t);
                                tw += 1.0;
                            }
                        }
                        offset /= tw;
                        let n_len_sq = n.length_squared();
                        if n.is_finite() && n_len_sq > NORMAL_EPSILON_SQ {
                            n /= n_len_sq.sqrt();
                        } else {
                            n = Vec3::ZERO;
                            needs_normal_repair = true;
                        }

                        let mut p = Vec3::new(x0, y0, z0) + (offset / cells_f);
                        p = p * 2.0 - 1.0;
                        indices[cell_index] = mesh.get_vertex_count();
                        mesh.add_vertex(p.x, p.y, p.z, n.x, n.y, n.z, 1.0, 0.0);

                        let i0_0 = indices[cell_index];
                        for i_0 in 0..3 {
                            let j = (i_0 + 1) % 3;
                            let k = (i_0 + 2) % 3;
                            if !(cell[j] == 0 || cell[k] == 0) {
                                let du = cell_stride[j] as usize;
                                let dv = cell_stride[k] as usize;
                                let i1_0 = indices[cell_index - du];
                                let i2 = indices[cell_index - du - dv];
                                let i3 = indices[cell_index - dv];
                                if !(i1_0 < 0 || i2 < 0 || i3 < 0) {
                                    if v[0].value > 0.0 {
                                        mesh.add_quad(i0_0, i3, i2, i1_0);
                                    } else {
                                        mesh.add_quad(i0_0, i1_0, i2, i3);
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        if needs_normal_repair {
            repair_degenerate_normals(&mut mesh);
        }

        mesh
    }

    pub fn clear(&mut self, value: f32) {
        for cell in &mut self.data {
            cell.value = value;
        }
    }

    pub fn compute_normals(&mut self) {
        if self.size.x <= 0 || self.size.y <= 0 || self.size.z <= 0 {
            return;
        }
        let stride = IVec3 {
            x: 1,
            y: self.size.x,
            z: self.size.x * self.size.y,
        };
        let max_x = self.size.x - 1;
        let max_y = self.size.y - 1;
        let max_z = self.size.z - 1;

        for z in 0..self.size.z {
            let zm = (z - 1).max(0);
            let zp = (z + 1).min(max_z);
            let dz_span = (zp - zm) as f32;
            for y in 0..self.size.y {
                let ym = (y - 1).max(0);
                let yp = (y + 1).min(max_y);
                let dy_span = (yp - ym) as f32;
                for x in 0..self.size.x {
                    let xm = (x - 1).max(0);
                    let xp = (x + 1).min(max_x);
                    let dx_span = (xp - xm) as f32;

                    let cell_idx = (x * stride.x + y * stride.y + z * stride.z) as usize;
                    let dx = if dx_span > 0.0 {
                        (self.data[(xp * stride.x + y * stride.y + z * stride.z) as usize].value
                            - self.data[(xm * stride.x + y * stride.y + z * stride.z) as usize]
                                .value)
                            / dx_span
                    } else {
                        0.0
                    };
                    let dy = if dy_span > 0.0 {
                        (self.data[(x * stride.x + yp * stride.y + z * stride.z) as usize].value
                            - self.data[(x * stride.x + ym * stride.y + z * stride.z) as usize]
                                .value)
                            / dy_span
                    } else {
                        0.0
                    };
                    let dz = if dz_span > 0.0 {
                        (self.data[(x * stride.x + y * stride.y + zp * stride.z) as usize].value
                            - self.data[(x * stride.x + y * stride.y + zm * stride.z) as usize]
                                .value)
                            / dz_span
                    } else {
                        0.0
                    };

                    let grad = Vec3::new(dx, dy, dz);
                    let len_sq = grad.length_squared();
                    self.data[cell_idx].normal = if grad.is_finite() && len_sq > NORMAL_EPSILON_SQ {
                        grad / len_sq.sqrt()
                    } else {
                        Vec3::ZERO
                    };
                }
            }
        }
    }

    pub fn set(&mut self, x: i32, y: i32, z: i32, value: f32) {
        self.data[(x + self.size.x * (y + self.size.y * z)) as usize].value = value;
    }

    pub fn set_normal(&mut self, x: i32, y: i32, z: i32, normal: &Vec3) {
        self.data[(x + self.size.x * (y + self.size.y * z)) as usize].normal = *normal;
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn boundary_crossing_and_saddle_sdf_produce_finite_unit_normals() {
        // Sphere carved by a tunnel piercing the -Z boundary and a shaft piercing +Y,
        // mirroring AsteroidBaseModels.lua boundary-crossing geometry.
        let n = 16;
        let mut sdf = Sdf::new(n, n, n);
        for z in 0..n {
            let fz = (z as f32 / (n - 1) as f32) * 2.0 - 1.0;
            for y in 0..n {
                let fy = (y as f32 / (n - 1) as f32) * 2.0 - 1.0;
                for x in 0..n {
                    let fx = (x as f32 / (n - 1) as f32) * 2.0 - 1.0;
                    let p = Vec3::new(fx, fy, fz);
                    let rock = p.length() - 0.85;
                    let tunnel = Vec3::new(fx, fy, (fz + 0.6).max(0.0)).length() - 0.25;
                    let shaft = Vec3::new(fx, (fy - 0.4).min(0.0), fz).length() - 0.2;
                    let carved = rock.max(-tunnel).max(-shaft);
                    sdf.set(x, y, z, carved);
                }
            }
        }

        sdf.compute_normals();
        for cell in &sdf.data {
            assert!(cell.normal.is_finite());
        }

        let mesh = sdf.to_mesh();
        assert!(mesh.get_vertex_count() > 0);
        assert_eq!(mesh.validate(), 0);
        for v in mesh.get_vertex_data().iter() {
            assert!(v.n.is_finite());
            assert!((v.n.length() - 1.0).abs() < 1e-4);
        }
    }

    #[test]
    fn to_mesh_repairs_zero_normals_from_incident_quad_geometry() {
        // Sphere without calling compute_normals(): every voxel normal is Vec3::ZERO,
        // forcing repair_degenerate_normals to reconstruct outward normals from quads.
        let n = 12;
        let mut sdf = Sdf::new(n, n, n);
        for z in 0..n {
            let fz = (z as f32 / (n - 1) as f32) * 2.0 - 1.0;
            for y in 0..n {
                let fy = (y as f32 / (n - 1) as f32) * 2.0 - 1.0;
                for x in 0..n {
                    let fx = (x as f32 / (n - 1) as f32) * 2.0 - 1.0;
                    sdf.set(x, y, z, Vec3::new(fx, fy, fz).length() - 0.6);
                }
            }
        }

        let mesh = sdf.to_mesh();
        assert!(mesh.get_vertex_count() > 0);
        assert_eq!(mesh.validate(), 0);
        for v in mesh.get_vertex_data().iter() {
            assert!(v.n.is_finite());
            assert!((v.n.length() - 1.0).abs() < 1e-4);
            // Repaired quad normals should point outward radially.
            assert!(v.n.dot(v.p.normalize()) > 0.7);
        }
    }
}
