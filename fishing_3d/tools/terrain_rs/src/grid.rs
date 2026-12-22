//! A square height grid, row-major (row = z, column = x), as Godot's
//! MapBase.ground() walks it: vertex (i, j) stands at
//! (origin + i * cell, origin + j * cell).

#[derive(Clone)]
pub struct Grid {
    pub n: usize,
    pub cell: f64,
    pub origin: f64,
    pub v: Vec<f64>,
}

impl Grid {
    pub fn new(n: usize, cell: f64, origin: f64) -> Grid {
        Grid { n, cell, origin, v: vec![0.0; n * n] }
    }

    #[inline]
    pub fn at(&self, i: usize, j: usize) -> f64 {
        self.v[j * self.n + i]
    }

    #[inline]
    pub fn set(&mut self, i: usize, j: usize, h: f64) {
        let n = self.n;
        self.v[j * n + i] = h;
    }

    /// World x (or z) of column i (or row j).
    #[inline]
    pub fn world(&self, i: usize) -> f64 {
        self.origin + i as f64 * self.cell
    }

    /// Bilinear sample at world (x, z), clamped to the grid. Godot's
    /// TerrainTrial.gd samples the same way.
    pub fn sample(&self, x: f64, z: f64) -> f64 {
        let last = (self.n - 1) as f64;
        let fx = ((x - self.origin) / self.cell).clamp(0.0, last);
        let fz = ((z - self.origin) / self.cell).clamp(0.0, last);
        let i0 = (fx.floor() as usize).min(self.n - 2);
        let j0 = (fz.floor() as usize).min(self.n - 2);
        let u = fx - i0 as f64;
        let w = fz - j0 as f64;
        let a = self.at(i0, j0) + (self.at(i0 + 1, j0) - self.at(i0, j0)) * u;
        let b = self.at(i0, j0 + 1) + (self.at(i0 + 1, j0 + 1) - self.at(i0, j0 + 1)) * u;
        a + (b - a) * w
    }

    /// Height gradient (dh/dx, dh/dz) by central differences.
    pub fn gradient(&self, i: usize, j: usize) -> (f64, f64) {
        let n = self.n;
        let (il, ir) = (i.saturating_sub(1), (i + 1).min(n - 1));
        let (jl, jr) = (j.saturating_sub(1), (j + 1).min(n - 1));
        let gx = (self.at(ir, j) - self.at(il, j)) / ((ir - il) as f64 * self.cell);
        let gz = (self.at(i, jr) - self.at(i, jl)) / ((jr - jl) as f64 * self.cell);
        (gx, gz)
    }

    /// Slope as rise over run (tan of the slope angle), at a world point.
    pub fn slope_at(&self, x: f64, z: f64) -> f64 {
        let e = self.cell * 0.5;
        let gx = (self.sample(x + e, z) - self.sample(x - e, z)) / (2.0 * e);
        let gz = (self.sample(x, z + e) - self.sample(x, z - e)) / (2.0 * e);
        (gx * gx + gz * gz).sqrt()
    }

    pub fn min_max(&self) -> (f64, f64) {
        let mut lo = f64::INFINITY;
        let mut hi = f64::NEG_INFINITY;
        for &h in &self.v {
            lo = lo.min(h);
            hi = hi.max(h);
        }
        (lo, hi)
    }
}

pub fn smoothstep(a: f64, b: f64, x: f64) -> f64 {
    let t = ((x - a) / (b - a)).clamp(0.0, 1.0);
    t * t * (3.0 - 2.0 * t)
}

pub fn lerp(a: f64, b: f64, t: f64) -> f64 {
    a + (b - a) * t
}
