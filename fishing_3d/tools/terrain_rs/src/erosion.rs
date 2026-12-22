//! Stages 2 and 3: hydraulic erosion (rain droplets that carry and drop
//! sediment, after Hans Theobald Beyer's "Implementation of a method for
//! hydraulic erosion", 2015) and thermal erosion (material slumping off
//! slopes steeper than its angle of repose).

use crate::grid::Grid;
use crate::noise::Rng;

pub struct Hydraulic {
    pub droplets: usize,
    pub lifetime: usize,
    pub inertia: f64,
    pub capacity: f64,
    pub min_slope: f64,
    pub deposit: f64,
    pub erode: f64,
    pub evaporate: f64,
    pub gravity: f64,
    pub radius: i64,
}

pub const HYDRAULIC: Hydraulic = Hydraulic {
    droplets: 60_000,
    lifetime: 48,
    inertia: 0.06,
    capacity: 0.9,
    min_slope: 0.01,
    deposit: 0.25,
    erode: 0.014,
    evaporate: 0.015,
    gravity: 4.0,
    radius: 3,
};

#[derive(Default, Debug)]
pub struct HydraulicStats {
    pub droplets: usize,
    pub steps: usize,
    pub eroded: f64,
    pub deposited: f64,
    pub into_lake: usize,
}

/// Height and gradient at a point in grid units (bilinear cell).
fn height_grad(g: &Grid, px: f64, pz: f64) -> (f64, f64, f64) {
    let i = px.floor() as usize;
    let j = pz.floor() as usize;
    let u = px - i as f64;
    let w = pz - j as f64;
    let h00 = g.at(i, j);
    let h10 = g.at(i + 1, j);
    let h01 = g.at(i, j + 1);
    let h11 = g.at(i + 1, j + 1);
    let gx = (h10 - h00) * (1.0 - w) + (h11 - h01) * w;
    let gz = (h01 - h00) * (1.0 - u) + (h11 - h10) * u;
    let h = h00 * (1.0 - u) * (1.0 - w) + h10 * u * (1.0 - w) + h01 * (1.0 - u) * w + h11 * u * w;
    (h, gx / g.cell, gz / g.cell)
}

fn add_bilinear(g: &mut Grid, px: f64, pz: f64, amount: f64) {
    let i = px.floor() as usize;
    let j = pz.floor() as usize;
    let u = px - i as f64;
    let w = pz - j as f64;
    let n = g.n;
    g.v[j * n + i] += amount * (1.0 - u) * (1.0 - w);
    g.v[j * n + i + 1] += amount * u * (1.0 - w);
    g.v[(j + 1) * n + i] += amount * (1.0 - u) * w;
    g.v[(j + 1) * n + i + 1] += amount * u * w;
}

pub fn hydraulic(g: &mut Grid, rng: &mut Rng, p: &Hydraulic, water_level: f64) -> HydraulicStats {
    let n = g.n;
    let last = (n - 2) as f64;
    // The erosion brush: weights falling off linearly to the radius.
    let mut brush: Vec<(i64, i64, f64)> = Vec::new();
    let mut total = 0.0;
    for dz in -p.radius..=p.radius {
        for dx in -p.radius..=p.radius {
            let d = ((dx * dx + dz * dz) as f64).sqrt();
            if d < p.radius as f64 {
                let w = p.radius as f64 - d;
                brush.push((dx, dz, w));
                total += w;
            }
        }
    }
    for b in brush.iter_mut() {
        b.2 /= total;
    }
    let mut stats = HydraulicStats::default();
    for _ in 0..p.droplets {
        // Rain falls everywhere; drops that land in the lake do nothing.
        let mut px = rng.range(1.0, last);
        let mut pz = rng.range(1.0, last);
        if height_grad(g, px, pz).0 <= water_level {
            continue;
        }
        stats.droplets += 1;
        let (mut dx, mut dz) = (0.0f64, 0.0f64);
        let (mut speed, mut water, mut sediment) = (1.0f64, 1.0f64, 0.0f64);
        for _ in 0..p.lifetime {
            stats.steps += 1;
            let (h, gx, gz) = height_grad(g, px, pz);
            dx = dx * p.inertia - gx * (1.0 - p.inertia);
            dz = dz * p.inertia - gz * (1.0 - p.inertia);
            let len = (dx * dx + dz * dz).sqrt();
            if len < 1e-9 {
                break;
            }
            dx /= len;
            dz /= len;
            let (ox, oz) = (px, pz);
            px += dx;
            pz += dz;
            if px < 1.0 || pz < 1.0 || px >= last || pz >= last {
                break;
            }
            let nh = height_grad(g, px, pz).0;
            let dh = nh - h;
            if nh <= water_level {
                // Into the lake: a quarter of the load settles as a small
                // delta just inside the water, spread like the erosion brush;
                // the rest is fine silt that the reservoir's outflow carries
                // away (not tracked), so the basin does not fill up.
                let (ci, cj) = (px.floor() as i64, pz.floor() as i64);
                let settle = sediment * 0.25;
                for &(bx, bz, w) in &brush {
                    let (i, j) = (ci + bx, cj + bz);
                    if i < 0 || j < 0 || i >= n as i64 || j >= n as i64 {
                        continue;
                    }
                    g.v[j as usize * n + i as usize] += settle * w;
                }
                stats.deposited += settle;
                stats.into_lake += 1;
                break;
            }
            let cap = (-dh).max(p.min_slope) * speed * water * p.capacity;
            if sediment > cap || dh > 0.0 {
                let amount = if dh > 0.0 { dh.min(sediment) } else { (sediment - cap) * p.deposit };
                sediment -= amount;
                add_bilinear(g, ox, oz, amount);
                stats.deposited += amount;
            } else {
                let amount = ((cap - sediment) * p.erode).min(-dh);
                let (ci, cj) = (ox.floor() as i64, oz.floor() as i64);
                for &(bx, bz, w) in &brush {
                    let (i, j) = (ci + bx, cj + bz);
                    if i < 0 || j < 0 || i >= n as i64 || j >= n as i64 {
                        continue;
                    }
                    g.v[j as usize * n + i as usize] -= amount * w;
                }
                sediment += amount;
                stats.eroded += amount;
            }
            speed = (speed * speed - dh * p.gravity).max(0.0).sqrt();
            water *= 1.0 - p.evaporate;
        }
    }
    stats
}

pub struct Thermal {
    pub iterations: usize,
    /// Angle of repose as rise over run, on land and under water.
    pub talus: f64,
    pub talus_wet: f64,
    /// Share of the excess that slumps each iteration.
    pub rate: f64,
}

pub const THERMAL: Thermal = Thermal { iterations: 40, talus: 0.78, talus_wet: 0.45, rate: 0.4 };

pub fn thermal(g: &mut Grid, p: &Thermal, water_level: f64) -> f64 {
    let n = g.n;
    let s2 = std::f64::consts::SQRT_2;
    let nb: [(i64, i64, f64); 8] = [
        (1, 0, 1.0), (-1, 0, 1.0), (0, 1, 1.0), (0, -1, 1.0),
        (1, 1, s2), (-1, 1, s2), (1, -1, s2), (-1, -1, s2),
    ];
    let mut moved = 0.0;
    let mut delta = vec![0.0f64; n * n];
    for _ in 0..p.iterations {
        delta.iter_mut().for_each(|d| *d = 0.0);
        for j in 0..n {
            for i in 0..n {
                let h = g.at(i, j);
                let talus = if h <= water_level { p.talus_wet } else { p.talus };
                let mut excess = [0.0f64; 8];
                let mut sum = 0.0;
                let mut most = 0.0f64;
                for (k, &(dx, dz, d)) in nb.iter().enumerate() {
                    let (a, b) = (i as i64 + dx, j as i64 + dz);
                    if a < 0 || b < 0 || a >= n as i64 || b >= n as i64 {
                        continue;
                    }
                    let e = h - g.at(a as usize, b as usize) - talus * d * g.cell;
                    if e > 0.0 {
                        excess[k] = e;
                        sum += e;
                        most = most.max(e);
                    }
                }
                if sum <= 0.0 {
                    continue;
                }
                let take = p.rate * most * 0.5;
                delta[j * n + i] -= take;
                moved += take;
                for (k, &(dx, dz, _)) in nb.iter().enumerate() {
                    if excess[k] > 0.0 {
                        let (a, b) = ((i as i64 + dx) as usize, (j as i64 + dz) as usize);
                        delta[b * n + a] += take * excess[k] / sum;
                    }
                }
            }
        }
        for (h, d) in g.v.iter_mut().zip(delta.iter()) {
            *h += d;
        }
    }
    moved
}
