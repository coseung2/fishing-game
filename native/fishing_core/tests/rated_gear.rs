//! Production-rated solver: paired, deterministic 24 seed challenge grid.
use fishing_core::*;

const G: f64 = 9.80665;
const SEEDS: u64 = 24;
const MAX_TICKS: u64 = 14_400;

fn challenge(mass: f64, rated: f64, leader: f64, stages: GearStages, notch: u8, wear: f64) -> (u64, u64) {
    let config = Config {
        species: Species::Generic,
        fish_mass: mass,
        thrust_n: (0.15 + 1.1 * mass.powf(0.85) * 1.2) * G,
        leader_n: (leader as f32 as f64) * G,
        knot: 1.,
        chafe: (0.08 * (mass / rated).log2()).clamp(0., 0.18),
        drag: notch,
        parts: Wear{leader:wear, ..Wear::default()},
        start: Vec3::new(0., -0.8_f32 as f64, -15.),
        ..Config::default()
    }.with_gear(stages).unwrap();
    let water = Water { bottom: -3., ..Water::default() };
    let (mut landed, mut timeout) = (0, 0);
    for seed in 0..SEEDS {
        let mut fight = Fight::new(config.clone(), seed).unwrap();
        let mut previous: Option<Frame> = None;
        let (mut last_distance, mut outward, mut calm, mut lowered) = (0., 0., 0, false);
        for tick in 0..MAX_TICKS {
            if let Some(p) = previous.as_ref() {
                let dist = p.line[NODES-1].distance(p.rod[0]);
                if tick > 1 { outward = 0.9*outward + 0.1*(dist-last_distance)/DT; }
                last_distance = dist;
                if p.action == Action::Rest && dist <= 8. && outward <= 0.05
                    && p.outgoing_mps <= 0.05 && p.peak_ratio < 0.65 { calm += 1; } else { calm = 0; }
                if calm >= 12 { lowered = true; }
            }
            let frame = fight.step(Input { tick, wind: true, lift: !lowered && tick % 240 < 30,
                ..Input::default() }, water).unwrap();
            assert!(frame.length <= config.capacity && frame.remaining_m >= 0.
                && frame.heat.is_finite() && frame.peak_ratio.is_finite());
            if let Some(outcome) = frame.outcome {
                if outcome == Outcome::Landed {
                    assert!(frame.line[NODES-1].distance(frame.rod[0]) <= 2.8+1e-9);
                    assert!(frame.stamina <= 0.22+1e-9);
                    landed += 1;
                }
                break;
            }
            if tick + 1 == MAX_TICKS { timeout += 1; }
            previous = Some(frame);
        }
    }
    println!("RATED_GRID grades={stages:?} mass={mass} step={notch} landed={landed}/{SEEDS} timeout={timeout} failed={}",SEEDS-landed-timeout);
    (landed, timeout)
}

#[test]
fn starter_six_clicks_and_paired_drag_tradeoff() {
    let starter = GearStages::default();
    for mass in [0.1, 0.25, 0.5] {
        assert_eq!(challenge(mass, 0.5, 3.06, starter, 6, 0.).0, 24);
    }
    for mass in [0.25,0.5,1.] {
        assert_eq!(challenge(mass, 0.5, 3.06, starter,5,0.25).0, 24);
        assert_eq!(challenge(mass, 0.5, 3.06, starter,4,0.4).0, if mass==1.{2}else{24});
    }
    for (stages, mass, rated, leader, clicks, expected) in [
        (GearStages{line:2,rod:2,reel:1}, 2.5, 1.3, 4.5, [4,9,11,12,14], [0,24,24,24,10]),
        (GearStages{line:3,rod:2,reel:2}, 5., 3.5, 6.5, [4,9,10,11,14], [0,24,24,24,11]),
        (GearStages{line:4,rod:3,reel:2}, 10., 10., 9., [6,12,15,16,19], [0,24,24,24,0]),
    ] {
        let actual = clicks.map(|click| challenge(mass, rated, leader, stages, click, 0.).0);
        assert_eq!(actual, expected);
    }
}
