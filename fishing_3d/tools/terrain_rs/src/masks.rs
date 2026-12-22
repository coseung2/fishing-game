//! Stages 4 and 5: the lake settled after erosion, and the masks that the
//! placement and Godot's ground colour read: signed shore distance, slope,
//! flow accumulation and wetness.

use crate::grid::{smoothstep, Grid};
use std::collections::VecDeque;

/// The one lake: cells below the water connected (4-way) to the basin's
/// middle. Any other hollow below the water is filled to just above it, since
/// the game draws one water plane over the whole map at y = 0.
/// Returns (lake mask, how many hollow cells were filled).
pub fn settle_lake(g: &mut Grid, centre: (usize, usize), water_level: f64, fill_to: f64) -> (Vec<bool>, usize) {
    let n = g.n;
    let mut lake = vec![false; n * n];
    let mut queue = VecDeque::new();
    if g.at(centre.0, centre.1) < water_level {
        lake[centre.1 * n + centre.0] = true;
        queue.push_back(centre);
    }
    while let Some((i, j)) = queue.pop_front() {
        let nb = [(i.wrapping_sub(1), j), (i + 1, j), (i, j.wrapping_sub(1)), (i, j + 1)];
        for (a, b) in nb {
            if a >= n || b >= n || lake[b * n + a] || g.at(a, b) >= water_level {
                continue;
            }
            lake[b * n + a] = true;
            queue.push_back((a, b));
        }
    }
    let mut filled = 0;
    for k in 0..n * n {
        if !lake[k] && g.v[k] < fill_to {
            g.v[k] = fill_to;
            filled += 1;
        }
    }
    (lake, filled)
}

/// Signed horizontal distance to the waterline in metres, land positive,
/// as MapBase.shore(x, z) is defined. The waterline is traced by marching
/// squares on the h = water_level contour (linear crossings on cell edges),
/// so the distance is good to well under a cell.
pub fn shore_distance(g: &Grid, water_level: f64) -> (Grid, usize) {
    let n = g.n;
    let mut segs: Vec<(f64, f64, f64, f64)> = Vec::new();
    let cross = |a: f64, b: f64| (water_level - a) / (b - a);
    for j in 0..n - 1 {
        for i in 0..n - 1 {
            let c = [g.at(i, j), g.at(i + 1, j), g.at(i + 1, j + 1), g.at(i, j + 1)];
            let p = [(0.0, 0.0), (1.0, 0.0), (1.0, 1.0), (0.0, 1.0)];
            let mut pts: Vec<(f64, f64)> = Vec::new();
            for e in 0..4 {
                let (a, b) = (c[e], c[(e + 1) % 4]);
                if (a < water_level) != (b < water_level) {
                    let t = cross(a, b);
                    let (pa, pb) = (p[e], p[(e + 1) % 4]);
                    pts.push((pa.0 + (pb.0 - pa.0) * t, pa.1 + (pb.1 - pa.1) * t));
                }
            }
            let world = |q: (f64, f64)| (g.world(i) + q.0 * g.cell, g.world(j) + q.1 * g.cell);
            let mut k = 0;
            while k + 1 < pts.len() {
                let (a, b) = (world(pts[k]), world(pts[k + 1]));
                segs.push((a.0, a.1, b.0, b.1));
                k += 2;
            }
        }
    }
    let mut out = Grid::new(n, g.cell, g.origin);
    for j in 0..n {
        for i in 0..n {
            let (x, z) = (g.world(i), g.world(j));
            let mut best = f64::INFINITY;
            for &(ax, az, bx, bz) in &segs {
                let (vx, vz) = (bx - ax, bz - az);
                let len2 = vx * vx + vz * vz;
                let t = if len2 > 0.0 { (((x - ax) * vx + (z - az) * vz) / len2).clamp(0.0, 1.0) } else { 0.0 };
                let (dx, dz) = (x - (ax + vx * t), z - (az + vz * t));
                best = best.min(dx * dx + dz * dz);
            }
            let d = best.sqrt();
            out.set(i, j, if g.at(i, j) >= water_level { d } else { -d });
        }
    }
    (out, segs.len())
}

pub struct Masks {
    /// Rise over run.
    pub slope: Vec<f64>,
    /// Upslope cells draining through each cell (D8), lake cells are sinks.
    pub flow: Vec<f64>,
    /// 0 dry .. 1 soaked.
    pub wet: Vec<f64>,
}

pub fn masks(g: &Grid, lake: &[bool], shore: &Grid) -> Masks {
    let n = g.n;
    let mut slope = vec![0.0; n * n];
    for j in 0..n {
        for i in 0..n {
            let (gx, gz) = g.gradient(i, j);
            slope[j * n + i] = (gx * gx + gz * gz).sqrt();
        }
    }
    // D8 flow: every land cell passes its water to its steepest lower
    // neighbour, highest cells first.
    let mut order: Vec<usize> = (0..n * n).collect();
    order.sort_by(|&a, &b| g.v[b].partial_cmp(&g.v[a]).unwrap().then(a.cmp(&b)));
    let mut flow = vec![1.0f64; n * n];
    let s2 = std::f64::consts::SQRT_2;
    for &k in &order {
        if lake[k] {
            continue;
        }
        let (i, j) = ((k % n) as i64, (k / n) as i64);
        let mut best = 0.0;
        let mut to = usize::MAX;
        for (dx, dz, d) in [(1, 0, 1.0), (-1, 0, 1.0), (0, 1, 1.0), (0, -1, 1.0), (1, 1, s2), (-1, 1, s2), (1, -1, s2), (-1, -1, s2)] {
            let (a, b) = (i + dx, j + dz);
            if a < 0 || b < 0 || a >= n as i64 || b >= n as i64 {
                continue;
            }
            let m = b as usize * n + a as usize;
            let drop = (g.v[k] - g.v[m]) / d;
            if drop > best {
                best = drop;
                to = m;
            }
        }
        if to != usize::MAX {
            flow[to] += flow[k];
        }
    }
    let mut wet = vec![0.0; n * n];
    for k in 0..n * n {
        if lake[k] {
            wet[k] = 1.0;
            continue;
        }
        let near = 1.0 - smoothstep(0.0, 7.0, shore.v[k]);
        let f = flow[k].sqrt();
        let channel = f / (f + 9.0);
        let flat = 1.0 - (slope[k] / 0.6).min(1.0);
        wet[k] = near.max(channel * (0.45 + 0.55 * flat)).clamp(0.0, 1.0);
    }
    Masks { slope, flow, wet }
}

/// The masks as bytes, one plane each, for maps/terrain_trial/data/masks.bin:
/// slope (255 = rise over run 1.5), flow (sqrt-compressed share), wetness.
pub fn to_bytes(m: &Masks) -> Vec<u8> {
    let q = |v: f64| (v.clamp(0.0, 1.0) * 255.0 + 0.5).floor() as u8;
    let mut out = Vec::with_capacity(m.slope.len() * 3);
    out.extend(m.slope.iter().map(|&s| q(s / 1.5)));
    out.extend(m.flow.iter().map(|&a| {
        let f = a.sqrt();
        q(f / (f + 6.0))
    }));
    out.extend(m.wet.iter().map(|&w| q(w)));
    out
}
