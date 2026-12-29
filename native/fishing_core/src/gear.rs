//! Approved native fight ratings. Inventory and persistence belong to the host.
use crate::{Config, Error, G};

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct GearStages {
    pub line: u8,
    pub rod: u8,
    pub reel: u8,
}

#[derive(Clone, Copy, Debug, PartialEq)]
pub struct GearRatings {
    pub line_kgf: f64,
    pub rod_nm: f64,
    pub handle_nm: f64,
    pub brake_scale: f64,
    pub breakaway: f64,
}

impl Default for GearStages {
    fn default() -> Self {
        Self { line: 1, rod: 1, reel: 1 }
    }
}
impl GearStages {
    pub fn ratings(self) -> Option<GearRatings> {
        let line = [3.8, 5.6, 8.1, 11.3, 37.5].get(self.line.checked_sub(1)? as usize)?;
        let rod = [75., 155., 215., 700.].get(self.rod.checked_sub(1)? as usize)?;
        let (handle_nm, brake_scale, breakaway) = match self.reel {
            1 => (8., 1., 1.),
            2 => (16., 2.25 / (G * 6.1 * 0.025), 1.18),
            3 => (60., 6.0 / (G * 6.1 * 0.025), 1.18),
            _ => return None,
        };
        Some(GearRatings { line_kgf: *line, rod_nm: *rod, handle_nm, brake_scale, breakaway })
    }
}

/// Full-rate fatigue load: continuous fish-only soft cap, not a line limit.
pub fn rated_strain_kgf(mass: f64) -> f64 {
    let raw = 1.3 + 0.9 * mass;
    if raw > 5. { 5. + 0.5 * (raw - 5.) } else { raw }
}

impl Config {
    /// Select the rated solver without changing the existing v1/v2 default.
    /// Use the same f32 boundary as Godot's limits Vector3, as in the trials.
    pub fn with_gear(mut self, stages: GearStages) -> Result<Self, Error> {
        let ratings = stages.ratings().ok_or(Error::InvalidConfig)?;
        self.line_limit_n = (ratings.line_kgf as f32 as f64) * G;
        self.rod_limit_nm = ratings.rod_nm;
        // A line for giants is thicker as well as stronger: with the light lines'
        // give it would stretch by most of its own length before it broke.
        if stages.line >= 5 { self.axial_rigidity *= ratings.line_kgf / 11.3; }
        self.handle_torque = ratings.handle_nm;
        self.strain_n = (rated_strain_kgf(self.fish_mass) as f32 as f64) * G;
        self.gear = Some(stages);
        Ok(self)
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn accepted_independent_grades_and_physical_ratings() {
        assert!(GearStages {line:0,rod:1,reel:1}.ratings().is_none());
        assert!(GearStages {line:1,rod:5,reel:1}.ratings().is_none());
        assert!(GearStages {line:1,rod:1,reel:4}.ratings().is_none());
        assert!(GearStages {line:6,rod:1,reel:1}.ratings().is_none());
        let nominal=[(1,1,1,3.06,100.),(2,2,1,4.5,100.),(3,2,2,6.5,100.),(4,3,2,9.,100.),(5,4,3,30.,250.)];
        for (line,rod,reel,leader,spool) in nominal {
            let full_r=(0.022_f64.powi(2)+0.0003_f64.powi(2)*spool/(4.*0.018*0.8)).sqrt();
            let spec=GearStages{line,rod,reel};
            let r=spec.ratings().unwrap();
            assert!(r.line_kgf>leader);
            assert!(r.rod_nm>2.16*leader*G);
            assert!(0.85*r.handle_nm/(5.2*full_r)>leader*G);
        }
        let small=GearStages::default().ratings().unwrap();
        assert_eq!((small.brake_scale,small.breakaway),(1.,1.));
        let mid=GearStages{line:3,rod:2,reel:2}.ratings().unwrap();
        assert!((mid.brake_scale*G*6.1*0.025-2.25).abs()<1e-12);
        assert_eq!(mid.breakaway,1.18);
        let big=GearStages{line:5,rod:4,reel:3}.ratings().unwrap();
        assert!((big.brake_scale*G*6.1*0.025-6.).abs()<1e-12);
        // Only the line for giants is stiffer; the four before it are as they were.
        let rigid=|line| Config::default().with_gear(GearStages{line,rod:4,reel:3}).unwrap().axial_rigidity;
        assert!((1..=4).all(|line| rigid(line)==Config::default().axial_rigidity));
        assert!(rigid(5)>3.*rigid(4));
        assert!((rated_strain_kgf(10.)-7.65).abs()<1e-12);
        assert!((rated_strain_kgf(1.)-2.2).abs()<1e-12);
    }
}
