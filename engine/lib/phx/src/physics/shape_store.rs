//! Convex decompositions kept on disk between runs.
//!
//! Cutting a hull into convex pieces takes seconds of CPU time, and the game builds the same
//! hulls every time. The pieces are stored under a fingerprint of the mesh they were cut from, so
//! a changed mesh is simply another entry: nothing here goes stale. A file that can't be read,
//! or was damaged, is worked out again.

use std::path::{Path, PathBuf};
use std::sync::{LazyLock, Once};
use std::time::SystemTime;
use std::{fs, io, process};

use rapier3d_f64::parry::transformation::vhacd::{VHACD, VHACDParameters};
use rapier3d_f64::prelude as rp;
use rapier3d_f64::prelude::nalgebra as na;

/// Change it with the format below, or with the way the pieces are cut.
const VERSION: u64 = 1;
const EXTENSION: &str = "shape";
/// Past this much, the entries least recently made go, until half of it is left.
const MAX_BYTES: u64 = 128 << 20;

type Points = Vec<rp::Point<rp::Real>>;
/// A convex piece: its points, and the triangles between them.
type Piece = (Points, Vec<[u32; 3]>);

/// 128-bit FNV-1a: the same on every machine and in every version of the game.
struct Fingerprint(u128);

impl Fingerprint {
    fn new() -> Self {
        Self(0x6c62_272e_07bb_0142_62b8_2175_6295_c58d)
    }

    fn add(&mut self, bytes: &[u8]) {
        for &byte in bytes {
            self.0 =
                (self.0 ^ u128::from(byte)).wrapping_mul(0x0000_0000_0100_0000_0000_0000_0000_013b);
        }
    }

    fn of_mesh(vertices: &[rp::Point<rp::Real>], indices: &[[u32; 3]]) -> u128 {
        let mut print = Self::new();
        print.add(&VERSION.to_le_bytes());
        print.add(&(vertices.len() as u64).to_le_bytes());
        for p in vertices {
            for c in p.coords.iter() {
                print.add(&c.to_le_bytes());
            }
        }
        for i in indices.iter().flatten() {
            print.add(&i.to_le_bytes());
        }
        print.0
    }

    fn of_bytes(bytes: &[u8]) -> u128 {
        let mut print = Self::new();
        print.add(bytes);
        print.0
    }
}

/// Where the entries are. None (tests, or a system without such a folder): nothing is kept.
static FOLDER: LazyLock<Option<PathBuf>> = LazyLock::new(|| {
    if cfg!(test) {
        return None;
    }
    let dirs = directories::ProjectDirs::from("", "Meridian", "Meridian")?;
    Some(dirs.cache_dir().join("shapes"))
});

/// The mesh as convex pieces: those stored for it, or else cut now and stored.
///
/// Can panic on degenerate geometry, as `SharedShape::convex_decomposition` does.
pub(super) fn convex_decomposition(
    vertices: &[rp::Point<rp::Real>],
    indices: &[[u32; 3]],
) -> rp::SharedShape {
    decomposition_in(FOLDER.as_deref(), vertices, indices)
}

fn decomposition_in(
    folder: Option<&Path>,
    vertices: &[rp::Point<rp::Real>],
    indices: &[[u32; 3]],
) -> rp::SharedShape {
    let Some(folder) = folder else {
        return compound(&cut(vertices, indices));
    };
    let name = format!(
        "{:032x}.{EXTENSION}",
        Fingerprint::of_mesh(vertices, indices)
    );
    let path = folder.join(name);
    if let Some(pieces) = fs::read(&path).ok().and_then(|bytes| decode(&bytes)) {
        return compound(&pieces);
    }
    let pieces = cut(vertices, indices);
    let shape = compound(&pieces);
    // Only what made a shape is worth keeping. Not being able to costs time, no more.
    if let Err(err) = save(folder, &path, &encode(&pieces)) {
        tracing::debug!("Could not store a collision shape in {path:?}: {err}");
    }
    shape
}

/// As `SharedShape::convex_decomposition` cuts it.
fn cut(vertices: &[rp::Point<rp::Real>], indices: &[[u32; 3]]) -> Vec<Piece> {
    VHACD::decompose(&VHACDParameters::default(), vertices, indices, true)
        .compute_exact_convex_hulls(vertices, indices)
}

fn compound(pieces: &[Piece]) -> rp::SharedShape {
    let parts = pieces
        .iter()
        .filter_map(|(points, triangles)| {
            let piece = rp::SharedShape::convex_mesh(points.clone(), triangles)?;
            Some((na::Isometry3::identity(), piece))
        })
        .collect();
    rp::SharedShape::compound(parts)
}

fn encode(pieces: &[Piece]) -> Vec<u8> {
    let mut out = Vec::new();
    out.extend((pieces.len() as u32).to_le_bytes());
    for (points, triangles) in pieces {
        out.extend((points.len() as u32).to_le_bytes());
        out.extend((triangles.len() as u32).to_le_bytes());
        for p in points {
            for c in p.coords.iter() {
                out.extend(c.to_le_bytes());
            }
        }
        for i in triangles.iter().flatten() {
            out.extend(i.to_le_bytes());
        }
    }
    out.extend(Fingerprint::of_bytes(&out).to_le_bytes());
    out
}

/// None: not a whole entry.
fn decode(bytes: &[u8]) -> Option<Vec<Piece>> {
    let (mut rest, sum) = bytes.split_last_chunk::<16>()?;
    if Fingerprint::of_bytes(rest) != u128::from_le_bytes(*sum) {
        return None;
    }
    let mut pieces = Vec::new();
    for _ in 0..take_u32(&mut rest)? {
        let point_count = take_u32(&mut rest)?;
        let triangle_count = take_u32(&mut rest)?;
        let mut points = Vec::new();
        for _ in 0..point_count {
            let mut c = [0.0; 3];
            for c in &mut c {
                *c = f64::from_le_bytes(take(&mut rest)?);
            }
            points.push(rp::Point::new(c[0], c[1], c[2]));
        }
        let mut triangles = Vec::new();
        for _ in 0..triangle_count {
            let mut t = [0; 3];
            for i in &mut t {
                *i = take_u32(&mut rest).filter(|&i| i < point_count)?;
            }
            triangles.push(t);
        }
        pieces.push((points, triangles));
    }
    rest.is_empty().then_some(pieces)
}

fn take<const N: usize>(rest: &mut &[u8]) -> Option<[u8; N]> {
    let (first, after) = rest.split_first_chunk::<N>()?;
    *rest = after;
    Some(*first)
}

fn take_u32(rest: &mut &[u8]) -> Option<u32> {
    take(rest).map(u32::from_le_bytes)
}

/// Written beside its place and moved there, so no half-written entry is ever read.
fn save(folder: &Path, path: &Path, bytes: &[u8]) -> io::Result<()> {
    static TRIM: Once = Once::new();
    fs::create_dir_all(folder)?;
    TRIM.call_once(|| trim(folder, MAX_BYTES));
    let partial = path.with_extension(format!("{}.partial", process::id()));
    fs::write(&partial, bytes)?;
    fs::rename(&partial, path)
}

/// Once the entries take more than `max_bytes`, remove the oldest until half of it is left.
fn trim(folder: &Path, max_bytes: u64) {
    let Ok(listing) = fs::read_dir(folder) else {
        return;
    };
    let mut entries: Vec<(SystemTime, u64, PathBuf)> = listing
        .flatten()
        .filter(|e| e.path().extension().is_some_and(|x| x == EXTENSION))
        .filter_map(|e| {
            let meta = e.metadata().ok()?;
            Some((meta.modified().ok()?, meta.len(), e.path()))
        })
        .collect();
    let mut total: u64 = entries.iter().map(|e| e.1).sum();
    if total <= max_bytes {
        return;
    }
    entries.sort();
    for (_, size, path) in entries {
        if total <= max_bytes / 2 {
            break;
        }
        if fs::remove_file(path).is_ok() {
            total -= size;
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    /// An L: two boxes' worth of convex pieces.
    fn l_mesh() -> (Points, Vec<[u32; 3]>) {
        let outline = [
            (0.0, 0.0),
            (3.0, 0.0),
            (3.0, 1.0),
            (1.0, 1.0),
            (1.0, 3.0),
            (0.0, 3.0),
        ];
        let mut points = Vec::new();
        for z in [0.0, 1.0] {
            points.extend(outline.iter().map(|&(x, y)| rp::Point::new(x, y, z)));
        }
        let mut triangles = Vec::new();
        for [a, b, c] in [[0, 1, 2], [0, 2, 3], [0, 3, 4], [0, 4, 5]] {
            triangles.push([a, c, b]);
            triangles.push([a + 6, b + 6, c + 6]);
        }
        for a in 0..6 {
            let b = (a + 1) % 6;
            triangles.push([a, b, b + 6]);
            triangles.push([a, b + 6, a + 6]);
        }
        (points, triangles)
    }

    fn pieces_of(shape: &rp::SharedShape) -> Vec<Points> {
        let compound = shape.as_compound().expect("a compound");
        compound
            .shapes()
            .iter()
            .map(|(_, s)| s.as_convex_polyhedron().expect("a hull").points().to_vec())
            .collect()
    }

    struct TempFolder(PathBuf);

    impl TempFolder {
        fn new(name: &str) -> Self {
            let path = std::env::temp_dir().join(format!("phx-{name}-{}", process::id()));
            Self(path)
        }
    }

    impl Drop for TempFolder {
        fn drop(&mut self) {
            let _ = fs::remove_dir_all(&self.0);
        }
    }

    #[test]
    fn a_stored_shape_is_the_one_that_was_cut() {
        let folder = TempFolder::new("stored-shape");
        let (points, triangles) = l_mesh();
        let plain = rp::SharedShape::convex_decomposition(&points, &triangles);
        let first = decomposition_in(Some(&folder.0), &points, &triangles);
        assert_eq!(fs::read_dir(&folder.0).expect("folder").count(), 1);
        let second = decomposition_in(Some(&folder.0), &points, &triangles);
        assert!(!pieces_of(&plain).is_empty());
        assert_eq!(pieces_of(&plain), pieces_of(&first));
        assert_eq!(pieces_of(&plain), pieces_of(&second));

        // Another mesh is another entry.
        let mut moved = points;
        moved[0].x -= 0.5;
        decomposition_in(Some(&folder.0), &moved, &triangles);
        assert_eq!(fs::read_dir(&folder.0).expect("folder").count(), 2);
    }

    #[test]
    fn a_damaged_entry_is_not_read_and_is_made_again() {
        let folder = TempFolder::new("damaged-shape");
        let (points, triangles) = l_mesh();
        let whole = pieces_of(&decomposition_in(Some(&folder.0), &points, &triangles));
        let entry = fs::read_dir(&folder.0)
            .expect("folder")
            .flatten()
            .next()
            .expect("an entry")
            .path();
        let good = fs::read(&entry).expect("read");
        assert!(decode(&good).is_some());
        let mut flipped = good.clone();
        flipped[20] ^= 1;
        for bad in [&good[..good.len() / 2], &flipped, &[]] {
            assert!(decode(bad).is_none());
            fs::write(&entry, bad).expect("write");
            let again = decomposition_in(Some(&folder.0), &points, &triangles);
            assert_eq!(pieces_of(&again), whole);
            assert_eq!(fs::read(&entry).expect("read"), good);
        }
    }

    #[test]
    fn trimming_leaves_other_files_and_a_small_store_alone() {
        let folder = TempFolder::new("trim-shapes");
        fs::create_dir_all(&folder.0).expect("folder");
        for i in 0..4 {
            fs::write(folder.0.join(format!("{i}.{EXTENSION}")), [0; 100]).expect("write");
        }
        fs::write(folder.0.join("notes.txt"), [0; 1000]).expect("write");
        trim(&folder.0, 400);
        assert_eq!(fs::read_dir(&folder.0).expect("folder").count(), 5);
        trim(&folder.0, 399);
        assert_eq!(fs::read_dir(&folder.0).expect("folder").count(), 2);
        assert!(folder.0.join("notes.txt").exists());
    }
}
