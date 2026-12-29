//! Fixed-step, engine-independent fishing simulation. SI units, Y up, -Z forward.
#![forbid(unsafe_code)]
mod damage;
mod gear;
pub use gear::{GearStages, GearRatings, rated_strain_kgf};
mod wear;
pub use wear::Wear;
mod fish;
mod line;
mod reel;
mod rod;
pub use fish::Action;
pub use glam::{DVec2 as Axis, DVec3 as Vec3};
use std::f64::consts::PI;
pub const SECTIONS: usize = 16;
pub const NODES: usize = 32;
const LINKS: usize = NODES - 1;
pub const DT: f64 = 1. / 60.;
const SUBSTEPS: usize = 2;
const H: f64 = DT / SUBSTEPS as f64;
const G: f64 = 9.80665;
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Species {
    Crucian,
    Carp,
    Bass,
    /// Other catalog species use explicit physical inputs and temperament.
    Generic,
}
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Outcome {
    LineBreak,
    RodBreak,
    Slack,
    Landed,
    EquipmentWorn,
    /// Main line or leader physically failed while the spool could not pay out.
    SpoolOut,
}
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Error {
    InvalidConfig,
    InvalidInput,
    WrongTick,
    Finished,
    Unstable,
}
/// Relative action preferences for a generic fish. 1 is neutral, 0 is
/// less preferred and 2 more preferred; no action is forcibly enabled or
/// disabled by these values. The three legacy species ignore them.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Temperament {
    pub run: f64,
    pub turn: f64,
    pub dive: f64,
    pub rest: f64,
    pub shake: f64,
}
impl Default for Temperament {
    fn default() -> Self {
        Self {
            run: 1.,
            turn: 1.,
            dive: 1.,
            rest: 1.,
            shake: 1.,
        }
    }
}
impl Temperament {
    pub fn values(self) -> [f64; 5] {
        [self.run, self.turn, self.dive, self.rest, self.shake]
    }
    fn valid(self) -> bool {
        self.values().into_iter().all(|x| (0.0..=2.0).contains(&x))
    }
}
#[derive(Clone, Copy, Debug)]
pub struct Config {
    pub species: Species,
    pub temperament: Temperament,
    pub fish_mass: f64,
    pub thrust_n: f64,
    pub start: Vec3,
    /// Total usable paid-out line, metres (including the current line out).
    pub capacity: f64,
    pub diameter: f64,
    pub density: f64,
    pub axial_rigidity: f64,
    pub rod_scale: f64,
    pub rod_limit_nm: f64,
    pub handle_torque: f64,
    /// None keeps the legacy v1/v2 configuration and solver.
    pub gear: Option<GearStages>,
    pub drag: u8,
    pub line_limit_n: f64,
    pub knot: f64,
    pub wear: f64,
    pub parts: Wear,
    /// What the leader holds new. It is the hook's own and gives before the line.
    pub leader_n: f64,
    /// Share of the leader's strength lost per second at its full load: one too
    /// light for the fish frays while it is worked, by the square of the load,
    /// so easing off spares it far more than it slows it. 0 keeps it whole.
    pub chafe: f64,
    /// Load that tires this fish at the full rate. The hook itself never fails.
    pub strain_n: f64,
}
impl Default for Config {
    fn default() -> Self {
        Self {
            species: Species::Carp,
            temperament: Temperament::default(),
            fish_mass: 3.,
            thrust_n: 24.,
            start: Vec3::new(0., -1., -15.),
            capacity: 100.,
            diameter: 0.0003,
            density: 1150.,
            axial_rigidity: 320.,
            rod_scale: 1.,
            rod_limit_nm: 42.,
            handle_torque: 4.,
            gear: None,
            drag: 6,
            line_limit_n: 42.,
            knot: 0.9,
            wear: 0.,
            parts: Wear::default(),
            leader_n: 44.,
            chafe: 0.,
            strain_n: 36.,
        }
    }
}
impl Config {
    pub fn linear_density(self) -> f64 {
        self.density * PI * self.diameter.powi(2) / 4.
    }
    pub fn effective_line_n(self) -> f64 {
        self.line_limit_n * self.knot * (1. - self.wear)
    }
    fn valid(&self) -> bool {
        // The largest current 1.7x catalog trophy needs about 1557 N.
        // Keep the old three-species validation unchanged.
        let thrust_limit = if self.species == Species::Generic {
            2500.
        } else {
            500.
        };
        [
            self.fish_mass,
            self.density,
            self.axial_rigidity,
            self.rod_scale,
            self.rod_limit_nm,
            self.handle_torque,
            self.line_limit_n,
            self.strain_n,
            self.leader_n,
            self.effective_line_n(),
        ]
        .into_iter()
        .all(|x| (1e-6..=1e6).contains(&x))
            && self.parts.values().iter().all(|x| (0.0..1.0).contains(x))
            && self.start.is_finite()
            && (0.00005..=0.003).contains(&self.diameter)
            && self.temperament.valid()
            && self.gear.is_none_or(|g| g.ratings().is_some())
            && (0.0..=thrust_limit).contains(&self.thrust_n)
            && (1.0..=1000.).contains(&self.capacity)
            && self.drag <= 20
            && self.knot <= 1.
            && (0.0..1.).contains(&self.wear)
            && (0.0..=1.).contains(&self.chafe)
    }
}
#[derive(Clone, Copy, Debug)]
pub struct Input {
    pub tick: u64,
    pub hand: Vec3,
    pub yaw: f64,
    pub lift: bool,
    pub wind: bool,
    pub wheel: i16,
    /// Requested crank rate relative to the normal speed.
    pub wind_scale: f64,
    pub bail_open: bool,
}
impl Default for Input {
    fn default() -> Self {
        Self {
            tick: 0,
            hand: Vec3::Y * 1.4,
            yaw: 0.,
            lift: false,
            wind: false,
            wheel: 0,
            wind_scale: 1.0,
            bail_open: false,
        }
    }
}
#[derive(Clone, Copy, Debug)]
pub struct Water {
    pub current: Vec3,
    pub level: f64,
    pub bottom: f64,
}
impl Default for Water {
    fn default() -> Self {
        Self {
            current: Vec3::ZERO,
            level: 0.,
            bottom: -4.,
        }
    }
}
#[derive(Clone, Debug, PartialEq)]
pub struct Frame {
    pub tick: u64,
    pub rod: [Vec3; SECTIONS + 1],
    pub line: [Vec3; NODES],
    pub length: f64,
    pub capacity_m: f64,
    pub remaining_m: f64,
    /// At least one substep requested more payout than the spool allowed.
    pub spool_bound: bool,
    pub tension_n: f64,
    pub hook_n: f64,
    pub peak_ratio: f64,
    pub drag: u8,
    pub heat: f64,
    pub incoming_mps: f64,
    pub outgoing_mps: f64,
    pub clicks: u32,
    pub resonance_hz: f64,
    pub stamina: f64,
    pub action: Action,
    pub slack_s: f64,
    pub outcome: Option<Outcome>,
    pub event_id: u64,
    pub parts: Wear,
}
#[derive(Clone)]
pub struct Fight {
    config: Config,
    tick: u64,
    rod: rod::Rod,
    line: line::Line,
    reel: reel::Reel,
    fish: fish::Fish,
    damage: damage::Damage,
    clicks_m: f64,
    /// Seconds in all the fish has pulled at a bare spool, since it was last turned.
    bare_s: f64,
    finished: bool,
    event_id: u64,
}
/// With every metre out nothing gives any more: the leader stands this long
/// before it parts. A tuna turned by the wheel stays there some twenty seconds;
/// one left alone hangs about the last metres for as long as it is let.
const BARE_SPOOL_S: f64 = 30.;
/// Metres won back that count as having turned it.
const TURNED_M: f64 = 25.;
impl Fight {
    pub fn new(config: Config, seed: u64) -> Result<Self, Error> {
        let config = if let Some(stages) = config.gear { config.with_gear(stages)? } else { config };
        if !config.valid() {
            return Err(Error::InvalidConfig);
        }
        let rod = rod::Rod::new(
            Input::default().hand,
            Axis::new(0., 0.18),
            config.rod_scale * (1. - 0.35 * config.parts.rod),
        );
        let length = config.start.distance(rod.tip());
        if !(0.25..=config.capacity).contains(&length) {
            return Err(Error::InvalidConfig);
        }
        let line = line::Line::new(rod.tip(), config.start);
        Ok(Self {
            config,
            tick: 0,
            rod,
            line,
            reel: reel::Reel {
                length,
                drag: config.drag,
                ..Default::default()
            },
            fish: fish::Fish::new(seed, &config),
            damage: damage::Damage::default(),
            clicks_m: 0.,
            bare_s: 0.,
            finished: false,
            event_id: 0,
        })
    }
    pub fn reset(&mut self, seed: u64) -> Result<(), Error> {
        *self = Self::new(
            Config {
                drag: self.reel.drag,
                ..self.config
            },
            seed,
        )?;
        Ok(())
    }
    /// Failed steps never consume input, RNG, or a partial update.
    pub fn step(&mut self, input: Input, water: Water) -> Result<Frame, Error> {
        if self.finished {
            return Err(Error::Finished);
        }
        if input.tick != self.tick {
            return Err(Error::WrongTick);
        }
        if !(0.5..=2.7).contains(&input.wind_scale)
            || !input.hand.is_finite()
            || input.hand.distance(self.rod.points[0]) > 1.
            || !(-PI..=PI).contains(&input.yaw)
            || !water.current.is_finite()
            || water.current.length() > 30.
            || !water.level.is_finite()
            || !water.bottom.is_finite()
            || !(0.01..=1000.).contains(&(water.level - water.bottom))
            || water.level.abs() > 1000.
        {
            return Err(Error::InvalidInput);
        }
        let mut trial = self.clone();
        let frame = trial.advance(input, water);
        if !frame.peak_ratio.is_finite()
            || !trial.line.v.iter().all(|v| v.is_finite())
            || !trial.line.loads.iter().all(|v| v.is_finite())
            || !frame.rod.iter().all(|p| p.is_finite())
        {
            return Err(Error::Unstable);
        }
        *self = trial;
        Ok(frame)
    }
    fn advance(&mut self, input: Input, water: Water) -> Frame {
        let mut c = self.config;
        let pos = self.line.x[LINKS];
        let hand = self.rod.points[0];
        self.reel.drag = (i32::from(self.reel.drag) + i32::from(input.wheel)).clamp(0, 20) as u8;
        let action = self.fish.action;
        self.fish.decide(
            self.tick,
            &c,
            self.line.loads[LINKS - 1] / c.strain_n,
            pos.distance(hand),
            pos.y - water.bottom,
        );
        let mut peak: f64 = 0.;
        let mut incoming = 0.;
        let mut outgoing = 0.;
        let mut outcome = None;
        let mut spool_bound = false;
        for sub in 0..SUBSTEPS {
            c.parts = self.config.parts;
            let (a, b, constrained) = self.reel.advance(&c, &input, self.line.loads[0]);
            spool_bound |= constrained;
            incoming += a;
            outgoing += b;
            let target = Axis::new(input.yaw, if input.lift { 0.90 } else { 0.18 });
            let mut delta = target - self.rod.pose;
            delta.x = (delta.x + PI).rem_euclid(2. * PI) - PI;
            let pose = self.rod.pose + delta.clamp_length_max(2.5 * H);
            let grip = hand.lerp(input.hand, (sub + 1) as f64 / SUBSTEPS as f64);
            let old = self.rod.predict(grip, pose);
            let relative = self.line.x[LINKS] - grip;
            let force = self.fish.thrust(
                relative,
                self.tick as f64 * DT + sub as f64 * H,
                c.thrust_n,
                self.line.loads[LINKS - 1] / c.strain_n,
                c.gear.is_some(),
            );
            let u = water.current - self.line.v[LINKS];
            // Neutrally buoyant fish, implicit quadratic drag in water. A fish on a
            // line swims at three to five of its own lengths a second, not its
            // free burst: the drag is set so that full thrust gives that.
            let drag = 4.5 * (1. + c.fish_mass / 8.) * u.length();
            let accel = force / c.fish_mass + u * (drag / (c.fish_mass + H * drag));
            self.line
                .solve(&c, water, &mut self.rod, self.reel.length, accel);
            let moment = self.rod.finish(old);
            let hook = self.line.loads[LINKS - 1];
            let max = self.line.loads.into_iter().fold(0., f64::max);
            let [main_limit, leader_limit] = c.parts.limits(&c);
            let main = max / main_limit;
            let leader = hook / leader_limit;
            let ratios = [
                main.max(leader),
                moment / (c.rod_limit_nm * (1. - c.parts.rod)),
            ];
            let contact = if self.line.x[LINKS].y <= water.bottom + 0.04 {
                self.line.v[LINKS].length().min(12.) * H
            } else {
                0.
            };
            self.config.parts.accumulate(
                [main, leader, hook / c.strain_n, ratios[1]],
                [a, if input.bail_open { 0. } else { b }],
                self.reel.heat,
                input.wind_scale,
                contact,
            );
            self.config
                .parts
                .fray(H * c.chafe, hook / c.leader_n, leader);
            peak = ratios.into_iter().fold(peak, f64::max);
            let fish = self.line.x[LINKS];
            let excess = self.reel.length - fish.distance(self.rod.tip());
            outcome = self.damage.evaluate(
                ratios,
                hook >= 0.02 * G,
                excess,
                fish.distance(grip) <= 2.8 && self.fish.stamina <= 0.22,
            );
            // Finish real damage first (the worn part remains line or
            // leader). The new result only labels a line failure caused
            // while actual requested payout was constrained.
            self.config.parts.finish(outcome, leader > main);
            if outcome == Some(Outcome::LineBreak) && constrained {
                outcome = Some(Outcome::SpoolOut);
            }
            if constrained { self.bare_s += H } else if c.capacity - self.reel.length >= TURNED_M { self.bare_s = 0. }
            if outcome.is_none() && c.gear.is_some() && self.bare_s >= BARE_SPOOL_S {
                self.config.parts.finish(Some(Outcome::LineBreak), true);
                outcome = Some(Outcome::SpoolOut);
            }
            if outcome.is_none() && self.config.parts.values().contains(&1.) {
                outcome = Some(Outcome::EquipmentWorn);
            }
            if outcome.is_some() {
                self.finished = true;
                break;
            }
        }
        self.clicks_m += outgoing;
        let clicks = (self.clicks_m / 0.2).floor() as u32;
        self.clicks_m -= clicks as f64 * 0.2;
        if action != self.fish.action || clicks > 0 || outcome.is_some() {
            self.event_id += 1;
        }
        let mut air = 0.;
        for pair in self.line.x.windows(2) {
            let [a, b] = [pair[0], pair[1]];
            if a.y <= water.level {
                break;
            }
            if b.y <= water.level {
                air += a.distance(b) * (a.y - water.level) / (a.y - b.y);
                break;
            }
            air += a.distance(b);
        }
        let t = self.line.loads[0];
        let hz = if air >= 0.1 && t >= 0.02 * G {
            (t / c.linear_density()).sqrt() / (2. * air)
        } else {
            0.
        };
        self.tick += 1;
        Frame {
            tick: input.tick,
            rod: self.rod.points,
            line: self.line.x,
            length: self.reel.length,
            capacity_m: c.capacity,
            remaining_m: c.capacity - self.reel.length,
            spool_bound,
            tension_n: t,
            hook_n: self.line.loads[LINKS - 1],
            peak_ratio: peak,
            drag: self.reel.drag,
            heat: self.reel.heat,
            incoming_mps: incoming / DT,
            outgoing_mps: outgoing / DT,
            clicks,
            resonance_hz: hz,
            stamina: self.fish.stamina,
            action: self.fish.action,
            slack_s: self.damage.slack,
            outcome,
            event_id: self.event_id,
            parts: self.config.parts,
        }
    }
}

#[cfg(test)]
mod capacity_boundary_tests {
    use super::*;

    #[test]
    fn exact_capacity_without_requested_payout_does_not_cause_failure() {
        let config = Config { thrust_n: 0., drag: 20, ..Default::default() };
        let length = Fight::new(config, 7).unwrap().reel.length;
        let mut stationary = Fight::new(Config { capacity: length, ..config }, 7).unwrap();
        let frame = stationary.step(Input::default(), Water::default()).unwrap();
        assert_eq!(frame.remaining_m, 0.);
        assert!(!frame.spool_bound);
        assert_eq!(frame.outcome, None);
    }

    #[test]
    fn full_spool_but_no_attempted_payout_keeps_ordinary_line_break() {
        let cfg = Config { drag: 20, thrust_n: 80., line_limit_n: 0.01,
            leader_n: 250., rod_limit_nm: 1000., ..Default::default() };
        let capacity = Fight::new(cfg, 7).unwrap().reel.length;
        let mut fight = Fight::new(Config { capacity, ..cfg }, 7).unwrap();
        let f = fight.step(Input::default(), Water::default()).unwrap();
        assert_eq!(f.length, capacity);
        assert!(!f.spool_bound);
        assert_eq!(f.outcome, Some(Outcome::LineBreak));
        assert_eq!(f.parts.line, 1.);
        assert!(f.parts.leader < 1.);
    }
}
