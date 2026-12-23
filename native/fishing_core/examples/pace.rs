//! How fast hooked fish move and how long they take to bring in, for tuning.
use fishing_core::*;
fn main() {
    for (species, mass, thrust, strain) in [
        (Species::Crucian, 0.07, 2.7, 13.4),
        (Species::Crucian, 0.25, 5., 14.9),
        (Species::Bass, 0.51, 9.3, 17.3),
        (Species::Carp, 2.39, 25.9, 33.8),
    ] {
        let mut speeds = vec![];
        let mut times = vec![];
        for seed in 0..12 {
            let mut f = Fight::new(
                Config { species, fish_mass: mass, thrust_n: thrust, strain_n: strain, line_limit_n: 33.6, leader_n: 30., knot: 1., ..Default::default() },
                seed,
            )
            .unwrap();
            let mut last: Option<glam::DVec3> = None;
            for tick in 0..7200 {
                let frame = f.step(Input { tick, wind: true, ..Default::default() }, Water::default()).unwrap();
                let at = frame.line[NODES - 1];
                if let Some(was) = last {
                    speeds.push(at.distance(was) * 60.);
                }
                last = Some(at);
                if frame.outcome.is_some() {
                    times.push(tick / 60);
                    break;
                }
            }
        }
        speeds.sort_by(f64::total_cmp);
        times.sort();
        let at = |p: f64| speeds[(speeds.len() as f64 * p) as usize];
        println!("{species:?} {mass} kg: m/s median {:.2} p95 {:.2} max {:.2}; s {times:?}", at(0.5), at(0.95), at(0.999));
    }
}
