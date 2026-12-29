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

/// The giants: too loose and the spool runs out, screwed down and the leader
/// goes at the first run, and between the two the fish is brought in.
#[test]
fn giants_are_a_matter_of_drag() {
    let stages = GearStages { line: 5, rod: 4, reel: 3 };
    let run = |mass: f64, speed: f64, drag: u8, seed: u64| {
        let config = Config {
            species: Species::Generic,
            fish_mass: mass,
            thrust_n: (0.15 + 1.1 * mass.powf(0.85) * (0.8 + 0.4 * speed)) * G,
            leader_n: 30. * G,
            knot: 1.,
            chafe: (0.08 * (mass / 90.).log2()).clamp(0., 0.18),
            drag,
            capacity: 250.,
            start: Vec3::new(0., -0.8, -15.),
            ..Config::default()
        }.with_gear(stages).unwrap();
        let water = Water { bottom: -3., ..Water::default() };
        let mut fight = Fight::new(config, seed).unwrap();
        let (mut last, mut outward, mut calm, mut lowered) = (0., 0., 0, false);
        let mut previous: Option<Frame> = None;
        for tick in 0..21_600 {
            if let Some(p) = previous.as_ref() {
                let dist = p.line[NODES - 1].distance(p.rod[0]);
                if tick > 1 { outward = 0.9 * outward + 0.1 * (dist - last) / DT; }
                last = dist;
                let resting = p.action == Action::Rest && dist <= 8. && outward <= 0.05 && p.outgoing_mps <= 0.05 && p.peak_ratio < 0.65;
                calm = if resting { calm + 1 } else { 0 };
                lowered |= calm >= 12;
            }
            let frame = fight.step(Input { tick, wind: true, lift: !lowered && tick % 240 < 30, ..Input::default() }, water).unwrap();
            assert!(frame.length <= config.capacity && frame.heat.is_finite());
            if frame.outcome.is_some() { return frame.outcome; }
            previous = Some(frame);
        }
        None
    };
    for seed in 0..6 {
        for (mass, speed) in [(46.8, 1.05), (43.6, 1.76)] {
            assert_eq!(run(mass, speed, 13, seed), Some(Outcome::Landed), "{mass} kg, seed {seed}");
        }
        assert_eq!(run(79., 1.76, 16, seed), Some(Outcome::Landed), "a big bluefin, seed {seed}");
        assert_eq!(run(79., 1.76, 6, seed), Some(Outcome::SpoolOut), "left loose, seed {seed}");
        assert!(matches!(run(79., 1.76, 20, seed), Some(o) if o != Outcome::Landed && o != Outcome::SpoolOut), "screwed down, seed {seed}");
    }
}

/// A tuna left on a loose drag takes all the line and is gone soon after; one
/// that is turned in time, by the wheel alone, still comes in.
#[test]
fn a_bare_spool_ends_the_fight_unless_the_drag_is_screwed_down() {
    let config = |drag| Config {
        species: Species::Generic,
        fish_mass: 43.6,
        thrust_n: (0.15 + 1.1 * 43.6_f64.powf(0.85) * (0.8 + 0.4 * 1.76)) * G,
        leader_n: 30. * G,
        knot: 1.,
        drag,
        capacity: 250.,
        start: Vec3::new(0., -5., -30.),
        ..Config::default()
    }.with_gear(GearStages { line: 5, rod: 4, reel: 3 }).unwrap();
    let water = Water { bottom: -12., ..Water::default() };
    // With 101 and 2026 the leader gives at the first jolt of the bare spool.
    for (seed, savable) in [(7, true), (19, true), (43, true), (101, false), (2026, false)] {
        for tighten in [false, true] {
            let mut fight = Fight::new(config(4), seed).unwrap();
            let (mut bare, mut end) = (None, None);
            for tick in 0..60 * 700 {
                let held = bare.map_or(0, |at| tick - at);
                let wheel = i32::from(tighten && held >= 180 && held % 15 == 0 && held < 180 + 15 * 12) as _;
                let frame = fight.step(Input { tick, wind: true, wheel, ..Input::default() }, water).unwrap();
                if frame.spool_bound && bare.is_none() { bare = Some(tick); }
                if frame.outcome.is_some() { end = Some((tick, frame.outcome.unwrap(), frame.parts)); break; }
            }
            let bare = bare.expect("a loose drag empties the spool");
            let (tick, outcome, parts) = end.expect("the fight ends");
            if tighten && savable {
                assert_eq!(outcome, Outcome::Landed, "turned three seconds in, seed {seed}");
            } else {
                assert_eq!(outcome, Outcome::SpoolOut, "left alone, seed {seed}");
                let after = (tick - bare) as f64 / 60.;
                assert!((8.0..150.).contains(&after), "gone {after:.1} s after the last metre, seed {seed}");
                assert!(parts.leader == 1. && parts.line < 1., "the leader parts, not the line");
                println!("seed {seed}: gone {after:.0} s after the last metre");
            }
        }
    }
}
