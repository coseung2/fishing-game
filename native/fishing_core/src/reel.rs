use crate::{Config, G, H, Input};

#[derive(Clone, Default)]
pub(crate) struct Reel {
    pub length: f64,
    pub drag: u8,
    pub heat: f64,
    pub omega: f64,
}
/// The drag gives at its setting and little more however fast the spool runs
/// (0.0004 N m s), so backing it off really spares the line; it takes 900 J of
/// slipping to run hot.
impl Reel {
    pub fn advance(&mut self, c: &Config, input: &Input, tension: f64) -> (f64, f64) {
        let wound = c.capacity - self.length;
        let r = (0.022_f64.powi(2) + c.diameter.powi(2) * wound / (4. * 0.018 * 0.8)).sqrt();
        let hot = ((self.heat - 0.55) / 0.45).clamp(0., 1.);
        let brake = (1. - 0.45 * c.parts.pad)
            * G
            * (0.1 + 0.3 * self.drag as f64)
            * 0.025
            * (1. + 0.6 * hot * hot * (3. - 2. * hot));
        let wind = if input.wind && !input.bail_open {
            let stall = 0.85 * (1. - 0.55 * c.parts.gear) * c.handle_torque / (5.2 * r);
            H * 5.2 * r * 7.854 * input.wind_scale * (1. - tension / stall).max(0.)
        } else {
            0.
        };
        let incoming = wind.min(self.length - 0.25);
        let speed = if input.bail_open {
            self.omega = 0.;
            (tension * 1.5).min(12.)
        } else if self.omega > 0. || tension * r > brake {
            self.omega = ((2e-5 * self.omega + H * (tension * r - 0.9 * brake))
                / (2e-5 + H * 0.0004))
                .clamp(0., 12. / r);
            self.omega * r
        } else {
            0.
        };
        let outgoing = (speed * H).min(wound + incoming);
        self.length = (self.length + outgoing - incoming).clamp(0.25, c.capacity);
        if !input.bail_open {
            self.omega = outgoing / (r * H);
        }
        self.heat = (self.heat * (-H / 6.).exp() + 0.9 * brake * self.omega * H / 900.).min(1.);
        (incoming, outgoing)
    }
}
