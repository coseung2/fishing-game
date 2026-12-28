use fishing_core::*;

const G: f64 = 9.80665;

fn run_to_end(cfg: Config, seed: u64, max_ticks: u64, wind: bool) -> Frame {
    let mut fight = Fight::new(cfg, seed).unwrap();
    let mut previous = None;
    for tick in 0..max_ticks {
        let frame = fight.step(Input { tick, wind, lift: wind && tick % 240 < 30,
            ..Input::default() }, Water::default()).unwrap();
        assert!(frame.length <= cfg.capacity);
        assert_eq!(frame.capacity_m, cfg.capacity);
        assert_eq!(frame.remaining_m, cfg.capacity - frame.length);
        assert!((0.0..=1.0).contains(&frame.heat));
        if let Some(length) = previous {
            let expected: f64 = length + DT * (frame.outgoing_mps - frame.incoming_mps);
            assert!((frame.length - expected).abs() < 1e-9);
        }
        previous = Some(frame.length);
        if frame.outcome.is_some() {
            return frame;
        }
    }
    panic!("no end in {max_ticks} ticks");
}

#[test]
fn spool_out_labels_actual_main_or_leader_failure() {
    for leader_is_weak in [false, true] {
        let cfg = Config { capacity: 14., drag: 0, thrust_n: 80.,
            rod_limit_nm: 220.,
            line_limit_n: if leader_is_weak { 150. } else { 42. },
            leader_n: if leader_is_weak { 44. } else { 150. },
            ..Config::default() };
        let frame = run_to_end(cfg, 7, 1000, false);
        println!("weak_leader={leader_is_weak} outcome={:?}, wear={:?}, tick={}",frame.outcome,frame.parts,frame.tick);
        assert_eq!(frame.outcome, Some(Outcome::SpoolOut));
        assert_eq!(frame.remaining_m, 0.);
        assert!(frame.spool_bound);
        assert_eq!(frame.parts.leader == 1., leader_is_weak);
        assert_eq!(frame.parts.line == 1., !leader_is_weak);
        assert!(frame.parts.rod < 1.);
    }
}

#[test]
fn rod_failure_does_not_become_spool_out_even_at_full_line() {
    let cfg = Config { capacity: 14., drag: 0, thrust_n: 80.,
        rod_limit_nm: 30., line_limit_n: 200., leader_n: 200., ..Config::default() };
    let mut fight = Fight::new(cfg, 7).unwrap();
    let mut reached_bound = false;
    for tick in 0..1000 {
        // Lift against the fish only after the full-spool constraint was
        // actually observed, so a premature rod failure cannot pass.
        let f = fight.step(Input { tick, lift: reached_bound, ..Default::default() }, Water::default()).unwrap();
        reached_bound |= f.spool_bound;
        if let Some(result) = f.outcome {
            assert_eq!(result, Outcome::RodBreak);
            assert!(f.spool_bound, "fixture must actually constrain payout");
            assert_eq!(f.parts.rod, 1.);
            assert!(f.parts.leader < 1. && f.parts.line < 1.);
            return;
        }
    }
    panic!("rod was not physically overloaded after spool-bound lift");
}

#[test]
fn temperament_and_thrust_validation_is_finite_and_legacy_safe() {
    let cfg = Config { species: Species::Generic, thrust_n: 1556.352880, ..Default::default() };
    assert!(Fight::new(cfg, 0).is_ok());
    assert!(matches!(Fight::new(Config { species: Species::Carp, ..cfg }, 0), Err(Error::InvalidConfig)));
    for temperament in [
        Temperament { run: f64::NAN, ..Default::default() },
        Temperament { turn: f64::INFINITY, ..Default::default() },
        Temperament { dive: -0.001, ..Default::default() },
        Temperament { rest: 2.001, ..Default::default() },
        Temperament { shake: -1., ..Default::default() },
    ] {
        assert!(matches!(Fight::new(Config { temperament, ..cfg }, 0), Err(Error::InvalidConfig)));
    }
    assert!(matches!(Fight::new(Config { thrust_n: 2500.1, ..cfg }, 0), Err(Error::InvalidConfig)));
}

#[test]
fn extreme_catalog_trophies_enter_physical_fight_not_invalid_config() {
    // Exact catalog 1.7x nominal trophy inputs from bridge inventory, using
    // TugFight.setup formula and original starter rating/strain/chafe.
    for (mass, speed) in [(230.08050648_f64, 1.05), (214.39717875, 1.76), (58.16992, 1.72)] {
        let cfg = Config {
            species: Species::Generic, fish_mass: mass, thrust_n: (0.15 + 1.1 * mass.powf(0.85) * (0.8 + 0.4 * speed)) * G,
            line_limit_n: 3.06 * 1.12 * G, leader_n: 3.06 * G, knot: 1., strain_n: 5. * G,
            chafe: 0.18, drag: 12, ..Default::default()
        };
        let frame = run_to_end(cfg, 42, 7200, true);
        assert!(matches!(frame.outcome, Some(Outcome::LineBreak | Outcome::SpoolOut | Outcome::RodBreak)));
    }
}

#[test]
fn generic_temperament_changes_action_selection_without_random_drift() {
    let cfg = Config {
        species: Species::Generic,
        fish_mass: 2., thrust_n: (0.15 + 1.1 * 2_f64.powf(0.85) * 1.2) * G,
        drag: 3, ..Default::default()
    };
    let mut a = Fight::new(Config { temperament: Temperament { run: 2., turn: 0., dive: 0., rest: 0., shake: 0. }, ..cfg }, 123).unwrap();
    let mut replay = a.clone();
    let mut b = Fight::new(Config { temperament: Temperament { run: 0., turn: 0., dive: 0., rest: 2., shake: 0. }, ..cfg }, 123).unwrap();
    let mut changed = false;
    for tick in 0..500 {
        let i = Input { tick, wind: true, ..Default::default() };
        let fa = a.step(i, Water::default()).unwrap();
        let fb = b.step(i, Water::default()).unwrap();
        assert_eq!(fa, replay.step(i, Water::default()).unwrap());
        changed |= fa.action != fb.action;
        if fa.outcome.is_some() || fb.outcome.is_some() { break; }
    }
    assert!(changed);
}

fn native_fixture(mass: f64, drag: u8, strong: bool) -> Config {
    let speed = 1.0;
    let force = 0.15 + 1.1 * mass.powf(0.85) * (0.8 + 0.4 * speed);
    let leader = if strong { 108. * 0.03 * 9. / 3.06 } else { 3.06 };
    let made_for = if strong { 10. } else { 0.5 };
    Config {
        species: Species::Generic,
        fish_mass: mass,
        thrust_n: force * G,
        strain_n: (1.3 + 0.9 * mass).min(5.) * G,
        line_limit_n: leader * 1.12 * G,
        leader_n: leader * G,
        chafe: (0.08 * (mass.max(0.001) / made_for).log2().max(0.)).min(0.18),
        knot: 1.,
        start: Vec3::new(0., -0.8, -15.),
        drag,
        ..Default::default()
    }
}

fn native_to_end(cfg: Config, seed: u64) -> Frame {
    let mut state = Fight::new(cfg, seed).unwrap();
    for tick in 0..7200 {
        let f = state.step(Input { tick, wind: true, lift: tick % 240 < 30,
            ..Default::default() }, Water { bottom: -3., ..Default::default() }).unwrap();
        assert!((0.0..=1.0).contains(&f.heat));
        assert!((0.25..=cfg.capacity).contains(&f.length));
        if f.outcome.is_some() { return f; }
    }
    panic!("censored run must not count as a land/break");
}

#[test]
fn game_ratings_big_fish_force_drag_decision_and_raised_limits_can_land() {
    // Registered benchmark seeds and actual starter 100m/line102/hook5
    // ratings. Higher numeric rod/handle are an explicit core-only limit
    // fixture, not a claim of an available shop rod/handle.
    for seed in [0, 7, 13, 23] {
        for drag in [2, 6, 12] {
            let f = native_to_end(native_fixture(15., drag, false), seed);
            assert_eq!(f.outcome, Some(if drag == 2 { Outcome::SpoolOut } else { Outcome::LineBreak }));
            assert!(f.parts.line == 1. || f.parts.leader == 1.);
            if drag == 2 {
                assert_eq!(f.length, 100.);
                assert!(f.spool_bound);
            }
        }
        let f = native_to_end(Config { rod_limit_nm: 140., handle_torque: 16.,
            ..native_fixture(15., 12, true) }, seed);
        assert_eq!(f.outcome, Some(Outcome::Landed));
    }
}

#[test]
fn dull_hook_does_not_slide_out_or_change_generic_fight() {
    let cfg = native_fixture(0.5, 6, false);
    let clean = native_to_end(cfg, 42);
    let dull = native_to_end(Config { parts: Wear { hook: 0.8, ..Default::default() },
        ..cfg }, 42);
    assert_eq!(clean.outcome, Some(Outcome::Landed));
    assert_eq!(clean.outcome, dull.outcome);
    assert_eq!(clean.tick, dull.tick);
    assert_eq!(clean.length, dull.length);
    assert_eq!(clean.line, dull.line);
    assert_eq!(clean.parts.leader, dull.parts.leader);
    assert!(dull.parts.hook > clean.parts.hook && dull.parts.hook < 1.);
}

#[test]
fn rested_heavy_fish_can_reach_existing_net_with_rod_down_and_wind() {
    // Four formerly censored seeds. Periodic lifting overloaded the rod in
    // these exact fights; an observable near-bank rest is a chance to lower
    // the rod and wind instead. The controller never reads stamina, wear,
    // future outcomes, or any private solver state. The net and damage
    // evaluation remain the unchanged production path.
    let config = native_fixture(15., 12, true);
    let water = Water { bottom: -3., ..Default::default() };
    for seed in [0, 7, 13, 23] {
        for lower_when_calm in [false, true] {
            let mut state = Fight::new(config, seed).unwrap();
            let mut previous: Option<Frame> = None;
            let mut previous_distance = 0.;
            let mut outward = 0.;
            let mut calm = 0;
            let mut lowered = false;
            let mut retrieved_after_lowering = 0.;
            let mut terminal = None;
            for tick in 0..14_400 {
                if let Some(f) = previous.as_ref() {
                    let distance = f.line[NODES - 1].distance(f.rod[0]);
                    if tick > 1 {
                        outward = 0.9 * outward + 0.1 * (distance - previous_distance) / DT;
                    }
                    previous_distance = distance;
                    if f.action == Action::Rest && distance <= 8. && outward <= 0.05
                        && f.outgoing_mps <= 0.05 && f.peak_ratio < 0.65
                    {
                        calm += 1;
                    } else {
                        calm = 0;
                    }
                    if lower_when_calm && calm >= 12 {
                        lowered = true;
                    }
                }
                let f = state.step(Input { tick, wind: true,
                    lift: !lowered && tick % 240 < 30, ..Default::default() }, water).unwrap();
                if lowered {
                    retrieved_after_lowering += f.incoming_mps * DT;
                }
                if f.outcome.is_some() {
                    terminal = Some(f);
                    break;
                }
                previous = Some(f);
            }
            let f = terminal.expect("censored fight is not a catch");
            println!("seed={seed} lower={lower_when_calm} outcome={:?} grip_distance={:.6} rod_wear={:.6} elapsed_s={:.3} retrieved_after_lowering={retrieved_after_lowering:.6}", f.outcome, f.line[NODES-1].distance(f.rod[0]), f.parts.rod, (f.tick+1) as f64*DT);
            if lower_when_calm {
                assert!(lowered && retrieved_after_lowering > 0.);
                assert_eq!(f.outcome, Some(Outcome::Landed));
                assert!(f.line[NODES - 1].distance(f.rod[0]) <= 2.8);
                assert!(f.stamina <= 0.22 && f.parts.rod < 1.);
            } else {
                assert_eq!(f.outcome, Some(Outcome::RodBreak));
                assert_eq!(f.parts.rod, 1.);
            }
        }
    }
}
