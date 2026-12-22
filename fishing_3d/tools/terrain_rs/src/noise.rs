//! Seeded random numbers and 2D gradient noise, built only from +, -, *, /
//! and sqrt so the same seed gives the same bits on every IEEE-754 machine.

/// SplitMix64: a small, well-mixed stream for placement and droplets.
pub struct Rng(u64);

impl Rng {
    pub fn new(seed: u64) -> Rng {
        Rng(seed)
    }
    pub fn next_u64(&mut self) -> u64 {
        self.0 = self.0.wrapping_add(0x9E37_79B9_7F4A_7C15);
        let mut z = self.0;
        z = (z ^ (z >> 30)).wrapping_mul(0xBF58_476D_1CE4_E5B9);
        z = (z ^ (z >> 27)).wrapping_mul(0x94D0_49BB_1331_11EB);
        z ^ (z >> 31)
    }
    /// Uniform in [0, 1).
    pub fn f(&mut self) -> f64 {
        (self.next_u64() >> 11) as f64 / (1u64 << 53) as f64
    }
    pub fn range(&mut self, lo: f64, hi: f64) -> f64 {
        lo + (hi - lo) * self.f()
    }
    pub fn below(&mut self, n: usize) -> usize {
        (self.next_u64() % n as u64) as usize
    }
}

fn hash2(seed: u64, x: i64, z: i64) -> u64 {
    let mut h = seed ^ (x as u64).wrapping_mul(0x8CB9_2BA7_2F3D_8DD7) ^ (z as u64).wrapping_mul(0xC2B2_AE3D_27D4_EB4F);
    h ^= h >> 33;
    h = h.wrapping_mul(0xFF51_AFD7_ED55_8CCD);
    h ^= h >> 33;
    h = h.wrapping_mul(0xC4CE_B9FE_1A85_EC53);
    h ^ (h >> 33)
}

/// Twelve gradient directions, written out so no sin/cos is needed.
const S: f64 = 0.707_106_781_186_547_6;
const GRAD: [(f64, f64); 12] = [
    (1.0, 0.0), (-1.0, 0.0), (0.0, 1.0), (0.0, -1.0),
    (S, S), (-S, S), (S, -S), (-S, -S),
    (0.866_025_403_784_438_6, 0.5), (-0.5, 0.866_025_403_784_438_6),
    (-0.866_025_403_784_438_6, -0.5), (0.5, -0.866_025_403_784_438_6),
];

#[inline]
fn fade(t: f64) -> f64 {
    t * t * t * (t * (t * 6.0 - 15.0) + 10.0)
}

/// Gradient (Perlin-style) noise, roughly in [-1, 1].
pub fn gradient(seed: u64, x: f64, z: f64) -> f64 {
    let x0 = x.floor();
    let z0 = z.floor();
    let (xi, zi) = (x0 as i64, z0 as i64);
    let (fx, fz) = (x - x0, z - z0);
    let dot = |ix: i64, iz: i64, dx: f64, dz: f64| {
        let g = GRAD[(hash2(seed, ix, iz) % 12) as usize];
        g.0 * dx + g.1 * dz
    };
    let n00 = dot(xi, zi, fx, fz);
    let n10 = dot(xi + 1, zi, fx - 1.0, fz);
    let n01 = dot(xi, zi + 1, fx, fz - 1.0);
    let n11 = dot(xi + 1, zi + 1, fx - 1.0, fz - 1.0);
    let (u, w) = (fade(fx), fade(fz));
    let a = n00 + (n10 - n00) * u;
    let b = n01 + (n11 - n01) * u;
    (a + (b - a) * w) * 1.4
}

/// Fractal sum of octaves, normalised to about [-1, 1].
pub fn fbm(seed: u64, x: f64, z: f64, octaves: u32) -> f64 {
    let (mut sum, mut amp, mut freq, mut norm) = (0.0, 1.0, 1.0, 0.0);
    for o in 0..octaves {
        sum += amp * gradient(seed.wrapping_add(o as u64 * 7919), x * freq, z * freq);
        norm += amp;
        amp *= 0.5;
        freq *= 2.03;
    }
    sum / norm
}

/// Ridged fractal: sharp crests where the noise crosses zero, in [0, 1].
pub fn ridged(seed: u64, x: f64, z: f64, octaves: u32) -> f64 {
    let (mut sum, mut amp, mut freq, mut norm) = (0.0, 1.0, 1.0, 0.0);
    for o in 0..octaves {
        let r = 1.0 - gradient(seed.wrapping_add(o as u64 * 104_729), x * freq, z * freq).abs();
        sum += amp * r * r;
        norm += amp;
        amp *= 0.5;
        freq *= 2.1;
    }
    sum / norm
}
