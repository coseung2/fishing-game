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
    pub fn advance(&mut self, c: &Config, input: &Input, tension: f64) -> (f64, f64, bool) {
        let wound = c.capacity - self.length;
        let r = (0.022_f64.powi(2) + c.diameter.powi(2) * wound / (4. * 0.018 * 0.8)).sqrt();
        let hot = ((self.heat - 0.55) / 0.45).clamp(0., 1.);
        let rating = c.gear.and_then(|gear| gear.ratings());
        let brake = (1. - 0.45 * c.parts.pad)
            * G
            * (0.1 + 0.3 * self.drag as f64)
            * 0.025
            * (1. + 0.6 * hot * hot * (3. - 2. * hot))
            * rating.map_or(1., |r| r.brake_scale);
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
        } else if self.omega > 0. || tension * r > brake * rating.map_or(1., |r| r.breakaway) {
            self.omega = ((2e-5 * self.omega + H * (tension * r - 0.9 * brake))
                / (2e-5 + H * 0.0004))
                .clamp(0., 12. / r);
            self.omega * r
        } else {
            0.
        };
        let requested = speed * H;
        let available = wound + incoming;
        let outgoing = requested.min(available);
        let constrained = requested > available;
        self.length = if constrained {
            // The spool is exactly at its hard end; no extra length or
            // heat is generated from requested but blocked travel.
            c.capacity
        } else {
            (self.length + outgoing - incoming).clamp(0.25, c.capacity)
        };
        if !input.bail_open {
            self.omega = outgoing / (r * H);
        }
        self.heat = (self.heat * (-H / 6.).exp() + 0.9 * brake * self.omega * H / 900.).min(1.);
        (incoming, outgoing, constrained)
    }
}


#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn full_spool_blocks_only_requested_travel_and_allows_retrieval() {
        let c = Config { capacity: 20., ..Config::default() };
        let mut r = Reel { length: c.capacity, drag: c.drag, heat: 0.5, ..Default::default() };
        let (incoming, outgoing, blocked) = r.advance(&c, &Input::default(), 0.);
        assert_eq!((incoming, outgoing, blocked), (0., 0., false));
        assert_eq!(r.length, c.capacity);
        let hot = r.heat;
        let (incoming, outgoing, blocked) = r.advance(&c, &Input::default(), 150.);
        assert_eq!((incoming, outgoing, blocked), (0., 0., true));
        assert_eq!(r.length, c.capacity);
        assert_eq!(r.omega, 0.);
        assert!(r.heat < hot, "blocked travel must not create drag heat");
        let (incoming, outgoing, blocked) = r.advance(&c, &Input { wind: true, ..Default::default() }, 0.);
        assert!(incoming > 0. && outgoing == 0. && !blocked);
        assert_eq!(r.length, c.capacity - incoming);
        r.length = c.capacity;
        let (incoming, outgoing, blocked) = r.advance(&c, &Input { bail_open: true, wind: true, ..Default::default() }, 8.);
        assert_eq!((incoming, outgoing, blocked), (0., 0., true));
        assert_eq!(r.length, c.capacity);
    }

    #[test]
    fn remaining_winding_alters_drag_and_crank_without_fake_payout() {
        let c = Config::default();
        let mut more = Reel { length: 1., drag: c.drag, ..Default::default() };
        let mut less = Reel { length: 99., drag: c.drag, ..Default::default() };
        let (_, a, ba) = more.advance(&c, &Input::default(), 20.);
        let (_, b, bb) = less.advance(&c, &Input::default(), 20.);
        assert!(a > 0. && b == 0. && !ba && !bb);
        let wind = Input { wind: true, ..Default::default() };
        more.omega = 0.;
        less.omega = 0.;
        let (a, _, _) = more.advance(&c, &wind, 0.);
        let (b, _, _) = less.advance(&c, &wind, 0.);
        assert!(a > b && b > 0.);
    }
}
