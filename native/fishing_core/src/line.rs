use crate::{Config, G, H, LINKS, NODES, Vec3, Water, rod::Rod};

#[derive(Clone)]
pub(crate) struct Line {
    pub x: [Vec3; NODES],
    pub v: [Vec3; NODES],
    pub loads: [f64; LINKS],
}
impl Line {
    pub fn new(tip: Vec3, fish: Vec3) -> Self {
        Self {
            x: std::array::from_fn(|i| tip.lerp(fish, i as f64 / LINKS as f64)),
            v: [Vec3::ZERO; NODES],
            loads: [0.; LINKS],
        }
    }
    fn water_step(&mut self, c: &Config, water: Water, rest: f64) {
        for i in 1..LINKS {
            let tangent = (self.x[i + 1] - self.x[i - 1]).normalize_or_zero();
            let wet = wet_fraction(self.x[i - 1].y, self.x[i].y, water.level) * 0.5
                + wet_fraction(self.x[i].y, self.x[i + 1].y, water.level) * 0.5;
            let v = &mut self.v[i];
            *v += H * G * Vec3::Y * (wet * 1000. / c.density - 1.);
            let relative = water.current - *v;
            let axial = tangent * relative.dot(tangent);
            let beta = 0.5 * 1000. * wet * c.diameter * rest * H / (c.linear_density() * rest);
            for (u, cd) in [(axial, 0.05), (relative - axial, 1.2)] {
                *v += u - u / (1. + cd * beta * u.length());
            }
        }
    }
    pub fn solve(&mut self, c: &Config, water: Water, rod: &mut Rod, length: f64, accel: Vec3) {
        let rest = length / LINKS as f64;
        let inv = 1. / (c.linear_density() * rest);
        let alpha = rest / (c.axial_rigidity * H * H);
        let old = self.x;
        self.water_step(c, water, rest);
        self.v[LINKS] += H * accel;
        for i in 1..NODES {
            self.x[i] += H * self.v[i];
        }
        // When the endpoints alone exhaust the rest length, condense the
        // series of axial springs to EA/L. Resolving the tiny interior masses
        // iteratively in this regime can leave a false slack signal.
        let taut = self.x[LINKS].distance(rod.tip()) > length;
        if taut {
            let compliance = length / (c.axial_rigidity * H * H);
            let mut pull = 0.0;
            for _ in 0..6 {
                let d = self.x[LINKS] - rod.tip();
                let n = d.normalize_or_zero();
                let w = rod.effective_mass_inv(n) + c.fish_mass.recip();
                let change = (d.length() - length - compliance * pull) / (w + compliance);
                let next = (pull + change).max(0.0);
                rod.project(pull - next);
                self.x[LINKS] -= n * ((next - pull) / c.fish_mass);
                self.x[LINKS].y = self.x[LINKS].y.clamp(water.bottom, water.level);
                pull = next;
            }
            for i in 1..LINKS {
                self.x[i] = rod.tip().lerp(self.x[LINKS], i as f64 / LINKS as f64);
            }
            self.loads.fill(pull / (H * H));
        } else {
            let mut lambda = [0.; LINKS];
            // Adjacent constraints share just one mass. Solve the tridiagonal
            // linearization together: a local sweep alone transmits loads too
            // slowly through 31 nearly massless links. Positive p = -lambda.
            for _ in 0..6 {
                self.x[0] = rod.tip();
                let mut n = [Vec3::ZERO; LINKS];
                let mut err = [0.; LINKS];
                for i in 0..LINKS {
                    let d = self.x[i + 1] - self.x[i];
                    let l = d.length();
                    if l > 1e-8 {
                        n[i] = d / l;
                    }
                    err[i] = l - rest;
                }
                let mut w = [inv; NODES];
                w[0] = rod.effective_mass_inv(n[0]);
                w[LINKS] = 1. / c.fish_mass;
                let mut diag = [0.; LINKS];
                let mut off = [0.; LINKS];
                for i in 0..LINKS {
                    diag[i] = w[i] + w[i + 1] + alpha;
                    err[i] += (w[i] + w[i + 1]) * lambda[i];
                    if i > 0 {
                        off[i] = -w[i] * n[i - 1].dot(n[i]);
                        err[i] += off[i] * lambda[i - 1];
                        err[i - 1] += off[i] * lambda[i];
                    }
                }
                let next = tension_only(diag, off, err);
                for i in 0..LINKS {
                    let delta = next[i] - lambda[i];
                    if i == 0 {
                        rod.project(-delta);
                    } else {
                        self.x[i] += n[i] * (delta * w[i]);
                    }
                    self.x[i + 1] -= n[i] * (delta * w[i + 1]);
                }
                lambda = next;
                for x in &mut self.x[1..LINKS] {
                    x.y = x.y.max(water.bottom);
                }
                self.x[LINKS].y = self.x[LINKS].y.clamp(water.bottom, water.level);
            }
            self.loads = lambda.map(|p| p / (H * H));
        }
        self.x[0] = rod.tip();
        for ((v, x), prior) in self.v.iter_mut().zip(self.x).zip(old) {
            *v = (x - prior) / H;
        }
    }
}
fn wet_fraction(a: f64, b: f64, surface: f64) -> f64 {
    if a.max(b) <= surface {
        1.
    } else if a.min(b) >= surface {
        0.
    } else {
        (surface - a.min(b)) / (a - b).abs()
    }
}

// Solve for the nonnegative tensile multipliers. Pin negative components
// to zero and refactor both resulting spans instead of pushing slack links.
fn tension_only(diag: [f64; LINKS], off: [f64; LINKS], rhs: [f64; LINKS]) -> [f64; LINKS] {
    let mut active = [true; LINKS];
    for _ in 0..=LINKS {
        let mut d = diag;
        let mut x = rhs;
        for i in 1..LINKS {
            if active[i] && active[i - 1] {
                let factor = off[i] / d[i - 1];
                d[i] -= factor * off[i];
                x[i] -= factor * x[i - 1];
            }
        }
        for i in (0..LINKS).rev() {
            if !active[i] {
                x[i] = 0.;
                continue;
            }
            if i + 1 < LINKS {
                x[i] -= off[i + 1] * x[i + 1];
            }
            x[i] /= d[i];
        }
        let mut valid = true;
        for i in 0..LINKS {
            if x[i] < 0. {
                active[i] = false;
                valid = false;
            }
        }
        if valid {
            return x;
        }
    }
    unreachable!()
}
