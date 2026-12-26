use std::sync::{LazyLock, mpsc};

use super::Mesh;
use super::mesh_simplify::{MeshData, simplify_levels};
use crate::rf::Rf;

/// Maximum distance sentinel for the coarsest LOD tier (matches `AsteroidMeshPool`).
const LOD_MAX_DIST: f32 = 1e16;
/// Minimum triangle count before automatic decimation is worthwhile.
const MIN_DECIMATE_TRIS: i32 = 16;

/// A capture's frames must not depend on how fast the workers are: it waits for the levels.
static CAPTURING: LazyLock<bool> = LazyLock::new(|| std::env::var_os("MERIDIAN_CAPTURE").is_some());

/* TODO : Merge meshes into single IBO/VBO so that we can skip all the rebinds
 *        (profiling shows that they are a huge perf drain in the rendering
 *         pipeline) */

/// A basic container for abstracting LOD rendering behavior. LodMesh consists of any number of (Mesh,
/// distMin, distMax) tuples. Drawing a requires passing a *distance squared* argument that is used to
/// determine which component(s) of the LodMesh to draw.
///
/// This object is cheap to clone, as the underlying data structure is reference counted.
#[derive(Clone)]
pub struct LodMesh {
    shared: Rf<LodMeshShared>,
}

struct LodMeshShared {
    levels: Vec<LodMeshEntry>,
    /// The simplified levels being made on the thread pool (`from_mesh`).
    pending: Option<PendingLevels>,
}

struct PendingLevels {
    receiver: mpsc::Receiver<Vec<Option<MeshData>>>,
    lod1_dist: f32,
    lod2_dist: f32,
}

struct LodMeshEntry {
    mesh: Mesh,
    distance_squared_min: f32,
    distance_squared_max: f32,
}

impl LodMeshShared {
    fn add(&mut self, mesh: Mesh, distance_min: f32, distance_max: f32) {
        self.levels.push(LodMeshEntry {
            mesh,
            distance_squared_min: distance_min * distance_min,
            distance_squared_max: distance_max * distance_max,
        });
    }

    /// Take in the simplified levels if the workers are done with them, or, with
    /// `wait`, once they are. Until then the full mesh stands in at every distance.
    fn settle(&mut self, wait: bool) {
        let Some(pending) = &self.pending else {
            return;
        };
        let made = if wait {
            pending.receiver.recv().unwrap_or_default()
        } else {
            match pending.receiver.try_recv() {
                Ok(made) => made,
                Err(mpsc::TryRecvError::Empty) => return,
                // The worker died: the full mesh stays.
                Err(mpsc::TryRecvError::Disconnected) => Vec::new(),
            }
        };
        let (lod1_dist, lod2_dist) = (pending.lod1_dist, pending.lod2_dist);
        self.pending = None;

        let Some(full) = self.levels.first().map(|level| level.mesh.clone()) else {
            return;
        };
        let mut made = made.into_iter().flatten();
        let mut tris = (full.get_index_count() / 3) as usize;
        // A level that is hardly smaller than the one before it is left out, with those after it.
        let mut smaller = || {
            let level = made.next()?;
            let fewer = level.tri_count() < tris && level.tri_count() >= 4;
            tris = level.tri_count();
            fewer.then(|| level.into_mesh())
        };
        let Some(lod1) = smaller() else {
            return;
        };
        let lod2 = smaller();
        self.levels.clear();
        self.add(full, 0.0, lod1_dist);
        if let Some(lod2) = lod2 {
            self.add(lod1, lod1_dist, lod2_dist);
            self.add(lod2, lod2_dist, LOD_MAX_DIST);
        } else {
            self.add(lod1, lod1_dist, LOD_MAX_DIST);
        }
    }
}

impl LodMesh {
    /// Wait for the levels that are still being made.
    #[cfg(test)]
    pub(crate) fn finish(&self) {
        self.shared.as_mut().settle(true);
    }
}

#[luajit_ffi_gen::luajit_ffi]
impl LodMesh {
    #[bind(name = "Create")]
    pub fn new() -> LodMesh {
        LodMesh {
            shared: Rf::new(LodMeshShared {
                levels: Vec::new(),
                pending: None,
            }),
        }
    }

    /// Build a 1-, 2-, or 3-tier `LodMesh` automatically from `mesh` using
    /// quadric-error decimation. `mesh` is cloned (shared `Rf` handle) for LOD 0
    /// and never mutated, keeping full-detail geometry intact for physics.
    ///
    /// The simplified levels are made on worker threads: a large hull takes tens of
    /// milliseconds. The full mesh is drawn at every distance until they are ready.
    ///
    /// Pass `lod2_dist <= lod1_dist` or `lod2_ratio <= 0.0` for a 2-tier chain.
    #[bind(name = "FromMesh")]
    pub fn from_mesh(
        mesh: &Mesh,
        lod1_dist: f32,
        lod1_ratio: f32,
        lod2_dist: f32,
        lod2_ratio: f32,
    ) -> LodMesh {
        let mut lod = LodMesh::new();
        let src_tris = mesh.get_index_count() / 3;

        let want_lod1 = src_tris >= MIN_DECIMATE_TRIS
            && lod1_dist > 0.0
            && lod1_ratio > 0.0
            && lod1_ratio < 0.99;
        lod.add(mesh.clone(), 0.0, LOD_MAX_DIST);
        if !want_lod1 {
            return lod;
        }

        let mut ratios = vec![lod1_ratio];
        if lod2_dist > lod1_dist && lod2_ratio > 0.0 && lod2_ratio < lod1_ratio {
            ratios.push(lod2_ratio);
        }
        let vertices = mesh.get_vertex_data().to_vec();
        let indices = mesh.get_index_data().to_vec();
        let (sender, receiver) = mpsc::channel();
        rayon::spawn(move || {
            let made = crate::engine::catch_panic_quietly(|| {
                simplify_levels(&vertices, &indices, &ratios)
            });
            // The receiver may be gone (the mesh was dropped): nothing to do.
            let _ = sender.send(made.unwrap_or_default());
        });
        lod.shared.as_mut().pending = Some(PendingLevels {
            receiver,
            lod1_dist,
            lod2_dist,
        });
        lod
    }

    // This simply forwards calls from Lua to the Clone trait.
    #[bind(name = "Clone")]
    fn clone_impl(&self) -> LodMesh {
        self.clone()
    }

    pub fn add(&mut self, mesh: Mesh, distance_min: f32, distance_max: f32) {
        self.shared.as_mut().add(mesh, distance_min, distance_max);
    }

    pub fn get(&mut self, distance_squared: f32) -> Option<Mesh> {
        let shared = &mut *self.shared.as_mut();
        shared.settle(*CAPTURING);
        for level in &shared.levels {
            if level.distance_squared_min <= distance_squared
                && distance_squared <= level.distance_squared_max
            {
                return Some(level.mesh.clone());
            }
        }

        None
    }

    /// How many levels there are, once all are made.
    pub fn level_count(&self) -> u32 {
        let shared = &mut *self.shared.as_mut();
        shared.settle(true);
        shared.levels.len() as u32
    }
}
