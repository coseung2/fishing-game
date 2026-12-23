use crate::{H, Outcome};
/// Seconds the line and the rod stand a load past what they hold (a quarter
/// more parts them at once). The line sings for a while first, long enough to
/// be eased off.
const HOLDS_OUT: [f64; 2] = [1.5, 0.25];
#[derive(Default, Clone)]
pub(crate) struct Damage {
    ticks: [u16; 2],
    pub slack: f64,
}
impl Damage {
    pub fn evaluate(
        &mut self,
        ratios: [f64; 2],
        taut: bool,
        excess: f64,
        land: bool,
    ) -> Option<Outcome> {
        let mut worst = None;
        let mut peak = 0.;
        for (i, r) in ratios.into_iter().enumerate() {
            let count = &mut self.ticks[i];
            *count = if r >= 1. {
                *count + 1
            } else {
                count.saturating_sub(2)
            };
            if (r >= 1.25 || f64::from(*count) * H >= HOLDS_OUT[i]) && r > peak {
                peak = r;
                worst = Some([Outcome::LineBreak, Outcome::RodBreak][i]);
            }
        }
        if worst.is_some() {
            return worst;
        }
        self.slack = if taut {
            (self.slack - 2. * H).max(0.)
        } else {
            self.slack + H * (1. + 0.5 * excess.clamp(0., 4.))
        };
        // Avoid delaying an exact boundary by one substep due to rounding.
        if self.slack >= 4.0 - 1e-12 {
            Some(Outcome::Slack)
        } else if land {
            Some(Outcome::Landed)
        } else {
            None
        }
    }
}
#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn overload_recovery_and_precedence() {
        let mut d = Damage::default();
        for _ in 0..12 {
            assert_eq!(d.evaluate([0., 1.], true, 0., false), None);
        }
        for _ in 0..6 {
            d.evaluate([0.; 2], true, 0., false);
        }
        for _ in 0..29 {
            assert_eq!(d.evaluate([0., 1.], true, 0., false), None);
        }
        assert_eq!(
            d.evaluate([0., 1.], true, 0., true),
            Some(Outcome::RodBreak)
        );
        let mut line = Damage::default();
        for _ in 0..179 {
            assert_eq!(line.evaluate([1.1, 0.], true, 0., false), None);
        }
        assert_eq!(
            line.evaluate([1.1, 0.], true, 0., true),
            Some(Outcome::LineBreak)
        );
        assert_eq!(
            Damage::default().evaluate([1.25, 0.], true, 0., true),
            Some(Outcome::LineBreak)
        );
    }
    #[test]
    fn slack_is_time_and_excess_dependent() {
        let mut d = Damage::default();
        for _ in 0..159 {
            assert_eq!(d.evaluate([0.; 2], false, 4., false), None);
        }
        assert_eq!(d.evaluate([0.; 2], false, 4., false), Some(Outcome::Slack));
    }
}
