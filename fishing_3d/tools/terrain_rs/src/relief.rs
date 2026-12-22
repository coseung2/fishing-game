//! Stage 1: base relief and the lake basin, before any erosion.
//! A valley of low wooded hills (domain-warped fractal noise plus ridged
//! crests that rise away from the lake) with an oval basin carved into its
//! floor. The water surface is y = 0, as every place in the game has it.

use crate::grid::{lerp, smoothstep, Grid};
use crate::noise::{fbm, ridged};

pub struct Basin {
    /// Middle of the lake (x, z), metres.
    pub cx: f64,
    pub cz: f64,
    /// Half widths of the oval along x and z.
    pub rx: f64,
    pub rz: f64,
    /// Deepest bed below the water, metres.
    pub depth: f64,
}

pub const BASIN: Basin = Basin { cx: 0.0, cz: -12.0, rx: 36.0, rz: 24.0, depth: 4.6 };

/// Ground height before erosion at world (x, z).
pub fn height(seed: u64, x: f64, z: f64) -> f64 {
    // Domain warp, so ridges and bays do not follow the grid.
    let wx = x + 9.0 * fbm(seed ^ 0x51, x * 0.011 + 3.1, z * 0.011, 3);
    let wz = z + 9.0 * fbm(seed ^ 0x52, x * 0.011, z * 0.011 - 7.4, 3);
    let dx = (wx - BASIN.cx) / 1.3;
    let dz = wz - BASIN.cz;
    let r = (dx * dx + dz * dz).sqrt();
    // Land: a valley floor about a metre over the water, hills rising toward
    // the edges, rough everywhere and craggy on the upper slopes.
    let hills = 21.0 * smoothstep(30.0, 108.0, r);
    let rough = fbm(seed ^ 0x61, wx / 58.0, wz / 58.0, 5) * (1.3 + 5.5 * smoothstep(20.0, 95.0, r));
    let crest = ridged(seed ^ 0x62, wx / 46.0, wz / 46.0, 4) * 7.5 * smoothstep(38.0, 100.0, r);
    let land = 1.15 + hills + rough + crest;
    // The basin: an oval whose rim wanders by a tenth of its radius.
    let ex = (x - BASIN.cx) / BASIN.rx;
    let ez = (z - BASIN.cz) / BASIN.rz;
    let q = (ex * ex + ez * ez).sqrt() * (1.0 + 0.11 * fbm(seed ^ 0x71, x / 24.0, z / 24.0, 3));
    let shelf = (1.0 - q * q).max(0.0);
    // Squared, so the margin is a shallow shelf (reeds) and the middle deep.
    let bed = -BASIN.depth * shelf * shelf + 0.35 * fbm(seed ^ 0x72, x / 9.0, z / 9.0, 3);
    lerp(bed, land, smoothstep(0.82, 1.45, q))
}

pub fn build(seed: u64, n: usize, cell: f64, origin: f64) -> Grid {
    let mut g = Grid::new(n, cell, origin);
    for j in 0..n {
        for i in 0..n {
            let h = height(seed, g.world(i), g.world(j));
            g.set(i, j, h);
        }
    }
    g
}
