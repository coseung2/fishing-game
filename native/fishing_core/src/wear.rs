//! Fraction consumed per component. Array order is the version-one save/bridge ABI.
use crate::{Config, H, Outcome};
#[derive(Clone, Copy, Default, Debug, PartialEq)]
pub struct Wear {
    pub rod: f64,
    pub line: f64,
    pub leader: f64,
    pub hook: f64,
    pub gear: f64,
    pub pad: f64,
    pub guide: f64,
}
impl Wear {
    pub fn values(self) -> [f64; 7] {
        [
            self.rod,
            self.line,
            self.leader,
            self.hook,
            self.gear,
            self.pad,
            self.guide,
        ]
    }
    pub fn from_values(v: [f64; 7]) -> Option<Self> {
        if !v.iter().all(|x| (0.0..=1.0).contains(x)) {
            return None;
        }
        let [rod, line, leader, hook, gear, pad, guide] = v;
        Some(Self {
            rod,
            line,
            leader,
            hook,
            gear,
            pad,
            guide,
        })
    }
    pub(crate) fn limits(self, c: &Config) -> [f64; 2] {
        [
            c.effective_line_n() * (1. - self.line),
            c.leader_n * (1. - self.leader),
        ]
    }
    // The hook only dulls; it never pulls out or breaks.
    // Wear per second at rated load, and per metre of sliding line. These
    // are gameplay tuning coefficients, not measured material lifetimes.
    pub(crate) fn accumulate(
        &mut self,
        load: [f64; 4],
        travel: [f64; 2],
        heat: f64,
        crank: f64,
        contact: f64,
    ) {
        let [line, leader, hook, rod] = load.map(|r| r.clamp(0., 1.25));
        let [wound, paid] = travel;
        let sliding = wound + paid;
        let abrasion = sliding * line * (1. + 4. * self.guide);
        self.line += H * 0.0015 * line.powi(4) + 0.00018 * abrasion;
        self.leader += H * 0.0015 * leader.powi(4) + contact * leader * 0.002;
        self.rod += H * 0.002 * rod.powi(4);
        self.hook += H * 0.0012 * hook.powi(3);
        self.gear += wound * 0.00025 * crank * line.powi(2);
        self.pad += paid * 0.0004 * line * (1. + 3. * heat);
        self.guide += sliding * 0.00008 * line;
    }
    /// A leader too light for the fish. It frays fast at first and ever slower
    /// as the load nears what is left of it, so the strain is seen and heard
    /// for some seconds before it parts.
    pub(crate) fn fray(&mut self, rate: f64, load: f64, ratio: f64) {
        self.leader += rate * load.min(1.).powi(2) * (4. * (1.08 - ratio)).clamp(0.25, 1.);
    }
    pub(crate) fn finish(&mut self, outcome: Option<Outcome>, leader_failed: bool) {
        match outcome {
            Some(Outcome::RodBreak) => self.rod = 1.,
            Some(Outcome::LineBreak) if leader_failed => self.leader = 1.,
            Some(Outcome::LineBreak) => self.line = 1.,
            _ => {}
        }
        *self = Self::from_values(self.values().map(|w| w.min(1.))).unwrap();
    }
}
