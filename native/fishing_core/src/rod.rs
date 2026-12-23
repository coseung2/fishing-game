use crate::{Axis, H, SECTIONS, Vec3};

const LENGTH: f64 = 2.16;
const SEG: f64 = LENGTH / SECTIONS as f64;

#[derive(Clone)]
pub(crate) struct Rod {
    pub points: [Vec3; SECTIONS + 1],
    angles: [Axis; SECTIONS],
    velocity: [Axis; SECTIONS],
    inverse: [f64; SECTIONS],
    stiffness: [f64; SECTIONS],
    // Derivatives of each link with respect to yaw and pitch.
    tangent: [[Vec3; 2]; SECTIONS],
    gradient: [Axis; SECTIONS],
    pub pose: Axis,
}
impl Rod {
    pub fn new(base: Vec3, pose: Axis, scale: f64) -> Self {
        let stiffness = std::array::from_fn(|i| {
            let t = i as f64 / SECTIONS as f64;
            let outer = 0.016 - 0.011 * t;
            let inner = outer * 0.84;
            scale * 55e9 * std::f64::consts::PI / 64.0 * (outer.powi(4) - inner.powi(4)) / SEG
        });
        let mut rod = Self {
            points: [base; SECTIONS + 1],
            angles: [Axis::ZERO; SECTIONS],
            velocity: [Axis::ZERO; SECTIONS],
            inverse: [0.; SECTIONS],
            stiffness,
            tangent: [[Vec3::ZERO; 2]; SECTIONS],
            gradient: [Axis::ZERO; SECTIONS],
            pose,
        };
        rod.rebuild();
        rod
    }
    pub fn tip(&self) -> Vec3 {
        self.points[SECTIONS]
    }
    fn rebuild(&mut self) {
        let mut pose = self.pose;
        for i in 0..SECTIONS {
            pose += self.angles[i];
            let (sy, cy) = pose.x.sin_cos();
            let (sp, cp) = pose.y.sin_cos();
            self.points[i + 1] = self.points[i] + SEG * Vec3::new(sy * cp, sp, -cy * cp);
            self.tangent[i] = [
                SEG * Vec3::new(cy * cp, 0., sy * cp),
                SEG * Vec3::new(-sy * sp, cp, cy * sp),
            ];
        }
    }
    pub fn predict(&mut self, base: Vec3, pose: Axis) -> [Axis; SECTIONS] {
        let old = self.angles;
        self.points[0] = base;
        self.pose = pose;
        for (i, angle) in self.angles.iter_mut().enumerate() {
            let l = LENGTH - i as f64 * SEG;
            let inertia = 0.12 * l.powi(3) / (3.0 * LENGTH);
            let k = self.stiffness[i];
            let damping = 1.4 * (inertia * k).sqrt();
            self.inverse[i] = (inertia + H * damping + H * H * k).recip();
            *angle += (self.velocity[i] * inertia - *angle * (H * k)) * self.inverse[i] * H;
        }
        self.rebuild();
        old
    }
    // A joint rotates every downstream segment. Accumulate tip Jacobians once.
    pub fn effective_mass_inv(&mut self, n: Vec3) -> f64 {
        let mut jac = Axis::ZERO;
        let mut w = 0.;
        for i in (0..SECTIONS).rev() {
            jac -= Axis::new(self.tangent[i][0].dot(n), self.tangent[i][1].dot(n));
            self.gradient[i] = jac;
            w += jac.length_squared() * self.inverse[i];
        }
        w
    }
    pub fn project(&mut self, delta: f64) {
        for i in 0..SECTIONS {
            self.angles[i] += self.gradient[i] * (delta * self.inverse[i]);
        }
        self.rebuild();
    }
    pub fn finish(&mut self, old: [Axis; SECTIONS]) -> f64 {
        let mut moment: f64 = 0.;
        for (i, a) in old.iter().enumerate() {
            self.velocity[i] = (self.angles[i] - *a) / H;
            moment = moment.max(self.angles[i].length() * self.stiffness[i]);
        }
        moment
    }
}
