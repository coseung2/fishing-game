use crate::{Config, H, Species, Vec3};
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Action {
    Run,
    Turn,
    Dive,
    Rest,
    Shake,
}
#[derive(Clone)]
pub(crate) struct Fish {
    pub action: Action,
    pub stamina: f64,
    seed: u64,
    since: u64,
    direction: f64,
    previous: Option<Action>,
    rush: bool,
    endurance: f64,
}
impl Fish {
    pub fn new(seed: u64, config: &Config) -> Self {
        Self {
            action: Action::Run,
            stamina: 1.,
            seed,
            since: 0,
            direction: 1.,
            previous: None,
            rush: false,
            // TugFight's existing weight^0.39 endurance scaling, normalized
            // to a 2 kg fish, bounded for tiny and trophy catalog rows. This
            // changes only generic action persistence / fatigue, not force.
            endurance: if config.species == Species::Generic {
                (config.fish_mass / 2.).powf(0.39).clamp(0.5, 4.)
            } else {
                1.
            },
        }
    }
    fn random(&mut self) -> f64 {
        self.seed = self
            .seed
            .wrapping_mul(6364136223846793005)
            .wrapping_add(1442695040888963407);
        (self.seed >> 11) as f64 / (1_u64 << 53) as f64
    }
    pub fn decide(&mut self, tick: u64, config: &Config, ratio: f64, distance: f64, room: f64) {
        let kind = config.species;
        use Action::*;
        let forced = self.action == Dive && room < 0.3;
        if !forced && (!tick.is_multiple_of(18) || tick - self.since < 36) {
            return;
        }
        let s = self.stamina;
        let r = ratio.min(1.);
        let d = (distance / 20.).min(1.);
        let moves = [Run, Turn, Dive, Rest, Shake];
        let mut score = [
            1.2 * s + 0.6 * r - 0.3 * d,
            0.5 * s + 0.8 * r,
            0.7 * s + 0.9 * (room / 2.).min(1.),
            1.8 * (1. - s),
            0.6 * s + 0.7 * (1. - d),
        ];
        match kind {
            Species::Carp => score[0] += 0.5,
            Species::Crucian => score[1] += 0.4,
            Species::Bass => score[4] += 0.6,
            Species::Generic => {
                // Neutral generic scores depend on actual size and thrust,
                // not a species id. Large/powerful fish favor sustained runs;
                // small fish may turn or rest. Keep the force/line/drag
                // calculations and RNG ordering on the original solver path.
                let size = (config.fish_mass / 5.).sqrt().min(1.);
                let power = (config.thrust_n / 40.).min(1.);
                let size_bias = [
                    0.65 * size + 0.35 * power,
                    0.20 * (1. - size),
                    0.15 * size,
                    0.20 * (1. - size),
                    0.10 * (1. - size),
                ];
                for (i, preference) in config.temperament.values().into_iter().enumerate() {
                    score[i] += size_bias[i] + 0.8 * (preference - 1.);
                }
            }
        }
        for (i, a) in moves.iter().enumerate() {
            if self.previous == Some(*a) {
                score[i] -= 0.4;
            }
        }
        if room < 0.3 {
            score[2] = f64::NEG_INFINITY;
        }
        let now = score[self.action as usize];
        // A long action must eventually exhaust its utility.
        score[self.action as usize] -=
            0.45 * ((tick - self.since) as f64 / 60. / self.endurance - 1.).max(0.);
        let max = score.into_iter().fold(f64::NEG_INFINITY, f64::max);
        let mut weights = [0.; 5];
        for i in 0..5 {
            if forced || moves[i] == self.action || score[i] >= score[self.action as usize] + 0.15 {
                weights[i] = ((score[i] - max) / 0.35).exp();
            }
        }
        let mut draw = self.random() * weights.iter().sum::<f64>();
        let mut chosen = if now.is_finite() { self.action } else { Rest };
        for i in 0..5 {
            draw -= weights[i];
            if draw < 0. {
                chosen = moves[i];
                break;
            }
        }
        if kind == Species::Carp && !self.rush && distance < 4. && s > 0.22 {
            chosen = Run;
            self.rush = true;
        }
        if chosen != self.action {
            self.previous = Some(self.action);
            self.since = tick;
            self.action = chosen;
            self.direction = if self.random() < 0.5 { -1. } else { 1. };
        }
    }
    pub fn thrust(&mut self, relative: Vec3, seconds: f64, force: f64, ratio: f64, rated: bool) -> Vec3 {
        let away = (relative * Vec3::new(1., 0., 1.)).normalize_or_zero();
        let side = away.cross(Vec3::Y) * self.direction;
        let (dir, effort) = match self.action {
            Action::Run => (away, 1.),
            Action::Turn => (side - away * 0.7, 0.7),
            Action::Dive => (away * 0.35 - Vec3::Y, 0.9),
            Action::Rest => (Vec3::ZERO, 0.),
            Action::Shake => (side * (seconds * 36.).sin(), 0.85),
        };
        let recovery = if self.action == Action::Rest && ratio < 0.15 {
            0.018
        } else {
            0.
        };
        if rated {
            // Low actual hook load retains the fish's energy. Further payout
            // and a possible SpoolOut still come only from the real solver.
            let x = ((ratio - 0.35) / (0.85 - 0.35)).clamp(0., 1.);
            let work = x*x*(3.-2.*x);
            let drain = (0.003 + 0.025*effort)*(0.30+0.70*work)+0.065*work;
            let recovery = if self.action == Action::Rest {0.020*(1.-work)} else {0.};
            self.stamina=(self.stamina+H*(recovery-drain)/self.endurance).clamp(0.,1.);
        } else {
            self.stamina = (self.stamina
                + H * (recovery - 0.003 - 0.025 * effort - 0.045 * ratio.min(1.)) / self.endurance)
            .clamp(0., 1.);
        }
        dir.clamp_length_max(1.) * force * (0.25 + 0.75 * self.stamina) * effort
    }
}
