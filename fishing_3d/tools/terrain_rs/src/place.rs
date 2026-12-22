//! Stage 7: placement. Poisson-disk points (Bridson 2007) per layer, kept
//! where the masks allow that layer: trees on dry, gentle bank; boulders on
//! the waterline and on crags; deadwood on the lower bank; reeds in the wet
//! margin; grass, tussock and fern up the slope by wetness. The angler's
//! pad and the lane cast across the water stay clear.

use crate::grid::Grid;
use crate::masks::Masks;
use crate::noise::{fbm, Rng};

pub struct Item {
    pub kind: &'static str,
    pub x: f64,
    pub z: f64,
    pub yaw: f64,
    /// Metres tall (trees, rocks) or a scale factor (deadwood, cover).
    pub size: f64,
}

pub struct World<'a> {
    pub height: &'a Grid,
    pub shore: &'a Grid,
    pub masks: &'a Masks,
    pub seed: u64,
    /// The angler's pad (x, z) and the lake middle the cast points at.
    pub spot: (f64, f64),
    pub lake: (f64, f64),
    /// Half extent of the area that gets anything.
    pub half: f64,
}

impl World<'_> {
    fn mask(&self, v: &[f64], x: f64, z: f64) -> f64 {
        let g = self.height;
        let i = (((x - g.origin) / g.cell + 0.5).floor() as usize).min(g.n - 1);
        let j = (((z - g.origin) / g.cell + 0.5).floor() as usize).min(g.n - 1);
        v[j * g.n + i]
    }
    pub fn wet(&self, x: f64, z: f64) -> f64 {
        self.mask(&self.masks.wet, x, z)
    }
    /// Upslope area, compressed to 0..1 as masks.bin stores it.
    pub fn flow(&self, x: f64, z: f64) -> f64 {
        let f = self.mask(&self.masks.flow, x, z).sqrt();
        f / (f + 6.0)
    }
    pub fn shore(&self, x: f64, z: f64) -> f64 {
        self.shore.sample(x, z)
    }
    pub fn slope(&self, x: f64, z: f64) -> f64 {
        self.height.slope_at(x, z)
    }
    /// Distance from the angler's pad.
    pub fn from_spot(&self, x: f64, z: f64) -> f64 {
        let (dx, dz) = (x - self.spot.0, z - self.spot.1);
        (dx * dx + dz * dz).sqrt()
    }
    /// Inside the lane the angler casts along: from the pad toward the lake
    /// middle, `half_width` either side.
    pub fn in_lane(&self, x: f64, z: f64, half_width: f64) -> bool {
        let (ax, az) = (self.lake.0 - self.spot.0, self.lake.1 - self.spot.1);
        let len = (ax * ax + az * az).sqrt();
        let (ux, uz) = (ax / len, az / len);
        let (px, pz) = (x - self.spot.0, z - self.spot.1);
        let along = px * ux + pz * uz;
        let side = (px * uz - pz * ux).abs();
        along > -2.0 && along < 32.0 && side < half_width + along * 0.12
    }
    /// Patchy colonies, so cover clumps rather than spreading evenly.
    pub fn colony(&self, salt: u64, x: f64, z: f64) -> f64 {
        fbm(self.seed ^ salt, x / 11.0, z / 11.0, 3)
    }
}

/// Poisson-disk points at least r apart in the square |x|, |z| <= half.
/// Candidates come by rejection inside the annulus r..2r, so no trigonometry.
pub fn poisson(rng: &mut Rng, half: f64, r: f64, tries: usize) -> Vec<(f64, f64)> {
    let cell = r / std::f64::consts::SQRT_2;
    let cols = ((2.0 * half) / cell).ceil() as usize + 1;
    let mut grid: Vec<i64> = vec![-1; cols * cols];
    let mut pts: Vec<(f64, f64)> = Vec::new();
    let mut active: Vec<usize> = Vec::new();
    let key = |p: (f64, f64)| {
        let a = (((p.0 + half) / cell).floor() as usize).min(cols - 1);
        let b = (((p.1 + half) / cell).floor() as usize).min(cols - 1);
        (a, b)
    };
    let first = (rng.range(-half, half), rng.range(-half, half));
    let k = key(first);
    grid[k.1 * cols + k.0] = 0;
    pts.push(first);
    active.push(0);
    while !active.is_empty() {
        let pick = rng.below(active.len());
        let base = pts[active[pick]];
        let mut found = false;
        for _ in 0..tries {
            let (mut dx, mut dz);
            loop {
                dx = rng.range(-2.0 * r, 2.0 * r);
                dz = rng.range(-2.0 * r, 2.0 * r);
                let d2 = dx * dx + dz * dz;
                if d2 >= r * r && d2 <= 4.0 * r * r {
                    break;
                }
            }
            let c = (base.0 + dx, base.1 + dz);
            if c.0 < -half || c.0 > half || c.1 < -half || c.1 > half {
                continue;
            }
            let (ci, cj) = key(c);
            let mut ok = true;
            'near: for b in cj.saturating_sub(2)..=(cj + 2).min(cols - 1) {
                for a in ci.saturating_sub(2)..=(ci + 2).min(cols - 1) {
                    let o = grid[b * cols + a];
                    if o >= 0 {
                        let q = pts[o as usize];
                        if (q.0 - c.0) * (q.0 - c.0) + (q.1 - c.1) * (q.1 - c.1) < r * r {
                            ok = false;
                            break 'near;
                        }
                    }
                }
            }
            if ok {
                grid[cj * cols + ci] = pts.len() as i64;
                active.push(pts.len());
                pts.push(c);
                found = true;
                break;
            }
        }
        if !found {
            active.swap_remove(pick);
        }
    }
    pts
}

fn clear_of(items: &[Item], x: f64, z: f64, gap: f64) -> bool {
    items.iter().all(|o| (o.x - x) * (o.x - x) + (o.z - z) * (o.z - z) >= gap * gap)
}

/// The rules each layer keeps; Godot's trial test checks the same bands.
pub const TREE_SHORE: (f64, f64) = (5.0, 200.0);
pub const ROCK_SHORE: (f64, f64) = (-0.9, 2.6);
/// Rocks stand on the waterline band or, as crags, anywhere past 6 m.
pub const ROCK_BAND: (f64, f64) = (ROCK_SHORE.0, 200.0);
pub const WOOD_SHORE: (f64, f64) = (2.0, 26.0);
pub const REED_SHORE: (f64, f64) = (-1.6, 0.7);
pub const COVER_SHORE: (f64, f64) = (0.7, 200.0);

pub struct Layers {
    pub trees: Vec<Item>,
    pub rocks: Vec<Item>,
    pub wood: Vec<Item>,
    pub reeds: Vec<Item>,
    pub cover: Vec<Item>,
}

pub fn place(w: &World, seed: u64) -> Layers {
    let tau = std::f64::consts::TAU;
    let mut rng = Rng::new(seed ^ 0x7EE5);
    let mut trees: Vec<Item> = Vec::new();
    for (x, z) in poisson(&mut rng, w.half, 9.5, 30) {
        let (d, s) = (w.shore(x, z), w.slope(x, z));
        if d < TREE_SHORE.0 || s > 0.7 || w.from_spot(x, z) < 9.0 {
            continue;
        }
        // Thinner on the wet valley floor and in open glades.
        let keep = 0.62 + 0.35 * w.colony(0x11, x, z) - 0.3 * w.wet(x, z);
        if rng.f() > keep {
            continue;
        }
        let (kind, lo, hi) = if s > 0.42 || w.height.sample(x, z) > 12.0 {
            ("cedar", 13.0, 19.0)
        } else if w.wet(x, z) > 0.35 {
            ("oak", 9.0, 14.0)
        } else if rng.f() < 0.6 {
            ("pine", 11.0, 17.0)
        } else {
            ("oak", 10.0, 15.0)
        };
        trees.push(Item { kind, x, z, yaw: rng.range(0.0, tau), size: rng.range(lo, hi) });
    }
    let mut rocks: Vec<Item> = Vec::new();
    for (x, z) in poisson(&mut rng, w.half, 3.6, 30) {
        let (d, s) = (w.shore(x, z), w.slope(x, z));
        let waterline = d >= ROCK_SHORE.0 && d <= ROCK_SHORE.1 && w.colony(0x21, x, z) > 0.05;
        let crag = d > 6.0 && s > 0.55 && w.colony(0x22, x, z) > 0.3;
        if !(waterline || crag) || w.from_spot(x, z) < 6.0 || w.in_lane(x, z, 3.0) || !clear_of(&trees, x, z, 3.5) {
            continue;
        }
        let kind = if crag { if s > 0.8 { "slab_moss" } else { "boulder_moss" } } else if d < 0.6 { "boulder_wet" } else { "boulder_moss" };
        rocks.push(Item { kind, x, z, yaw: rng.range(0.0, tau), size: rng.range(0.8, 1.8) });
    }
    let mut wood: Vec<Item> = Vec::new();
    for (x, z) in poisson(&mut rng, w.half, 9.0, 30) {
        let (d, s) = (w.shore(x, z), w.slope(x, z));
        if d < WOOD_SHORE.0 || d > WOOD_SHORE.1 || s > 0.3 || w.from_spot(x, z) < 5.0 {
            continue;
        }
        if !clear_of(&trees, x, z, 3.0) || !clear_of(&rocks, x, z, 2.5) || rng.f() > 0.5 {
            continue;
        }
        let kind = if rng.f() < 0.55 { "log" } else { "stump" };
        wood.push(Item { kind, x, z, yaw: rng.range(0.0, tau), size: rng.range(0.8, 1.2) });
    }
    let mut reeds: Vec<Item> = Vec::new();
    for (x, z) in poisson(&mut rng, w.half, 0.95, 20) {
        let d = w.shore(x, z);
        if d < REED_SHORE.0 || d > REED_SHORE.1 || w.slope(x, z) > 0.4 {
            continue;
        }
        // Reed beds where the margin is flat and fed by a stream.
        let bed = w.colony(0x31, x, z) + 0.6 * w.flow(x, z) - 0.15;
        if bed < 0.0 || w.in_lane(x, z, 3.2) || w.from_spot(x, z) < 3.2 || !clear_of(&rocks, x, z, 1.0) {
            continue;
        }
        let kind = if rng.f() < 0.5 { "reeds" } else { "reeds_b" };
        reeds.push(Item { kind, x, z, yaw: rng.range(0.0, tau), size: rng.range(0.75, 1.25) });
    }
    let mut cover: Vec<Item> = Vec::new();
    let cover_half = w.half.min(70.0);
    for (x, z) in poisson(&mut rng, cover_half, 1.35, 20) {
        let (d, s) = (w.shore(x, z), w.slope(x, z));
        if d < COVER_SHORE.0 || s > 0.65 || w.from_spot(x, z) < 1.8 {
            continue;
        }
        // Denser near the water and in colonies; sparse far up the hills.
        let near = 1.0 - (w.from_spot(x, z) / 75.0).min(1.0);
        let keep = 0.25 + 0.45 * near + 0.4 * w.colony(0x41, x, z);
        if rng.f() > keep || !clear_of(&trees, x, z, 1.2) || !clear_of(&rocks, x, z, 1.4) {
            continue;
        }
        let wet = w.wet(x, z);
        let kind = if wet > 0.5 { "tussock" } else if s > 0.35 || w.colony(0x42, x, z) > 0.3 { "fern" } else { "grass" };
        cover.push(Item { kind, x, z, yaw: rng.range(0.0, tau), size: rng.range(0.75, 1.3) });
    }
    Layers { trees, rocks, wood, reeds, cover }
}
