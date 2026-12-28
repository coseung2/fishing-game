use fishing_core::*;
fn input(tick: u64) -> Input {
    Input {
        tick,
        wind: true,
        lift: tick % 240 < 30,
        ..Input::default()
    }
}
#[test]
fn malformed_input_does_not_advance_state() {
    let mut a = Fight::new(Config::default(), 11).unwrap();
    let mut b = a.clone();
    assert_eq!(a.step(input(1), Water::default()), Err(Error::WrongTick));
    assert_eq!(
        a.step(
            Input {
                yaw: f64::NAN,
                ..input(0)
            },
            Water::default()
        ),
        Err(Error::InvalidInput)
    );
    assert_eq!(
        a.step(
            input(0),
            Water {
                bottom: 1.,
                ..Default::default()
            }
        ),
        Err(Error::InvalidInput)
    );
    assert_eq!(
        a.step(input(0), Water::default()),
        b.step(input(0), Water::default())
    );
    for cfg in [
        Config {
            wear: 1.,
            ..Default::default()
        },
        Config {
            fish_mass: 0.,
            ..Default::default()
        },
        Config {
            capacity: 5.,
            ..Default::default()
        },
        Config {
            diameter: f64::INFINITY,
            ..Default::default()
        },
    ] {
        assert!(matches!(Fight::new(cfg, 2), Err(Error::InvalidConfig)));
    }
}
#[test]
fn fixed_rate_replay_and_tackle_geometry() {
    for species in [Species::Carp, Species::Bass, Species::Crucian] {
        let cfg = Config {
            species,
            ..Config::default()
        };
        let mut a = Fight::new(cfg, 123).unwrap();
        let mut b = a.clone();
        let mut previous = None;
        let mut caught = false;
        let mut simultaneous = false;
        for tick in 0..3600 {
            let frame = a.step(input(tick), Water::default()).unwrap();
            assert_eq!(frame, b.step(input(tick), Water::default()).unwrap());
            assert_eq!(frame.rod[SECTIONS], frame.line[0]);
            for seg in frame.rod.windows(2) {
                assert!((seg[0].distance(seg[1]) - 2.16 / 16.).abs() < 1e-9);
            }
            if let Some(old) = previous {
                let expected: f64 = old + DT * (frame.outgoing_mps - frame.incoming_mps);
                assert!((frame.length - expected).abs() < 1e-9);
            }
            previous = Some(frame.length);
            simultaneous |= frame.outgoing_mps > frame.incoming_mps && frame.incoming_mps > 0.;
            let chord = frame.line[0].distance(frame.line[NODES - 1]);
            assert!(
                chord
                    <= frame.length * (1. + cfg.effective_line_n() * 1.25 / cfg.axial_rigidity)
                        + 0.01,
                "lost load at tick {tick}"
            );
            if let Some(result) = frame.outcome {
                assert_eq!(result, Outcome::Landed);
                caught = true;
                assert_eq!(
                    a.step(input(tick + 1), Water::default()),
                    Err(Error::Finished)
                );
                break;
            }
        }
        assert!(
            caught && simultaneous,
            "{species:?} caught={caught} slip={simultaneous}"
        );
    }
}
#[test]
fn wheel_once_open_bail_and_reset() {
    let mut f = Fight::new(Config::default(), 1).unwrap();
    let frame = f
        .step(
            Input {
                wheel: 1,
                bail_open: true,
                ..input(0)
            },
            Water::default(),
        )
        .unwrap();
    assert_eq!(frame.drag, 7);
    assert_eq!(frame.incoming_mps, 0.);
    f.reset(9).unwrap();
    let mut fresh = Fight::new(
        Config {
            drag: 7,
            parts: frame.parts,
            ..Config::default()
        },
        9,
    )
    .unwrap();
    assert_eq!(
        f.step(input(0), Water::default()),
        fresh.step(input(0), Water::default())
    );
}
#[test]
fn drag_tradeoff() {
    let run = |drag| {
        let mut f = Fight::new(
            Config {
                drag,
                ..Config::default()
            },
            9,
        )
        .unwrap();
        let mut paid = 0.;
        let mut peak: f64 = 0.;
        for i in 0..80 {
            let frame = f.step(input(i), Water::default()).unwrap();
            paid += frame.outgoing_mps * DT;
            peak = peak.max(frame.tension_n);
            if frame.outcome.is_some() {
                break;
            }
        }
        (paid, peak)
    };
    let loose = run(2);
    let tight = run(12);
    assert!(
        loose.0 > tight.0 && loose.1 < tight.1,
        "{loose:?} {tight:?}"
    );
}
#[test]
fn weak_line_breaks() {
    let c = Config {
        line_limit_n: 1.,
        ..Default::default()
    };
    let mut fight = Fight::new(c, 42).unwrap();
    let result = (0..100).find_map(|i| fight.step(input(i), Water::default()).unwrap().outcome);
    assert_eq!(result, Some(Outcome::LineBreak));
}
/// A small fish tires late for its size, so it comes to the rod tip still
/// lively. Winding on must hold it there until it gives up, not lose it.
#[test]
fn winding_on_lands_small_fish_at_the_usual_drag() {
    for (species, mass, thrust, strain) in [
        (Species::Crucian, 0.07, 2.7, 13.4),
        (Species::Crucian, 0.25, 5., 14.9),
        (Species::Bass, 0.51, 9.3, 17.3),
    ] {
        for seed in 0..20 {
            let mut f = Fight::new(
                Config {
                    species,
                    fish_mass: mass,
                    thrust_n: thrust,
                    strain_n: strain,
                    line_limit_n: 33.6,
                    leader_n: 30.,
                    knot: 1.,
                    ..Default::default()
                },
                seed,
            )
            .unwrap();
            let result = (0..3600).find_map(|tick| {
                let i = Input {
                    tick,
                    wind: true,
                    ..Input::default()
                };
                f.step(i, Water::default()).unwrap().outcome
            });
            assert_eq!(
                result,
                Some(Outcome::Landed),
                "{species:?} {mass} kg {seed}"
            );
        }
    }
}
#[test]
fn replay_across_render_rates() {
    fn replay(fps: usize) -> Vec<Frame> {
        let mut f = Fight::new(Config::default(), 54).unwrap();
        let mut frames = Vec::new();
        let mut acc = 0;
        for _ in 0..fps * 4 {
            acc += 60;
            while acc >= fps {
                acc -= fps;
                let i = frames.len() as u64;
                frames.push(f.step(input(i), Water::default()).unwrap());
            }
        }
        frames
    }
    let baseline = replay(60);
    assert_eq!(baseline.len(), 240);
    assert_eq!(baseline, replay(30));
    assert_eq!(baseline, replay(120));
}
#[test]
fn capacity_limits_payout_and_high_load_can_break() {
    let mut f = Fight::new(
        Config {
            capacity: 14.,
            drag: 0,
            thrust_n: 80.,
            ..Default::default()
        },
        7,
    )
    .unwrap();
    let mut ended = None;
    let mut saw_safe_bound = false;
    for tick in 0..600 {
        let frame = f
            .step(
                Input {
                    tick,
                    ..Default::default()
                },
                Water::default(),
            )
            .unwrap();
        assert!(frame.length <= 14.);
        assert_eq!(frame.capacity_m, 14.);
        assert_eq!(frame.remaining_m, 14. - frame.length);
        if frame.spool_bound && frame.outcome.is_none() {
            saw_safe_bound = true;
        }
        if frame.outcome.is_some() {
            assert!(frame.spool_bound);
            assert_eq!(frame.remaining_m, 0.);
            assert!(frame.parts.line == 1. || frame.parts.leader == 1.);
            assert!(frame.parts.rod < 1.);
            ended = frame.outcome;
            break;
        }
    }
    assert!(saw_safe_bound, "full spool alone must not lose the fish");
    assert_eq!(ended, Some(Outcome::SpoolOut));
}
#[test]
fn faster_crank_still_lifts_and_never_opens_drag() {
    let run = |wind_scale, wind| {
        let mut fight = Fight::new(Config::default(), 42).unwrap();
        fight
            .step(
                Input {
                    wind_scale,
                    wind,
                    lift: true,
                    ..Input::default()
                },
                Water::default(),
            )
            .unwrap()
    };
    let slow = run(0.5, true);
    let fast = run(1.8, true);
    assert!(fast.incoming_mps > slow.incoming_mps);
    assert!(fast.tension_n > slow.tension_n);
    assert_eq!(fast.drag, slow.drag);
    assert_eq!(run(2.7, false), run(1.0, false));
}

/// A carp too heavy for its leader frays it: held hard it is lost after a
/// fight, not at once; on a loose drag it can still be brought in.
#[test]
fn a_light_leader_frays_under_a_heavy_fish() {
    let run = |drag, chafe, seed| {
        let mut f = Fight::new(
            Config {
                fish_mass: 2.39,
                thrust_n: 25.9,
                strain_n: 33.8,
                line_limit_n: 33.6,
                leader_n: 30.,
                knot: 1.,
                drag,
                chafe,
                ..Default::default()
            },
            seed,
        )
        .unwrap();
        let mut wear = 0.;
        for tick in 0..60 * 120 {
            let i = Input {
                tick,
                wind: true,
                ..Input::default()
            };
            let frame = f.step(i, Water::default()).unwrap();
            assert!(frame.parts.leader >= wear, "wear never heals");
            wear = frame.parts.leader;
            if let Some(end) = frame.outcome {
                return (end, tick as f64 * DT);
            }
        }
        panic!("no end");
    };
    let mut lost = 0;
    let mut eased = 0;
    for seed in 0..30 {
        assert_eq!(run(6, 0., seed).0, Outcome::Landed);
        let (end, at) = run(6, 0.16, seed);
        if end == Outcome::LineBreak {
            lost += 1;
            assert!(at > 6., "it fights first: {at}");
        }
        eased += i32::from(run(2, 0.16, seed).0 == Outcome::Landed);
    }
    assert!(lost >= 20 && eased >= 20, "lost {lost}, eased {eased}");
}

#[test]
fn same_run_breaks_only_the_worn_component() {
    let test = |parts| {
        let mut fight = Fight::new(
            Config {
                parts,
                ..Config::default()
            },
            123,
        )
        .unwrap();
        for tick in 0..90 {
            let frame = fight.step(input(tick), Water::default()).unwrap();
            if let Some(result) = frame.outcome {
                return Some((result, frame.parts));
            }
        }
        None
    };
    assert!(test(Wear::default()).is_none());
    for slot in 0..3 {
        let mut v = [0.; 7];
        v[slot] = 0.95;
        let (result, parts) = test(Wear::from_values(v).unwrap()).unwrap();
        assert_eq!(
            result,
            if slot == 0 {
                Outcome::RodBreak
            } else {
                Outcome::LineBreak
            }
        );
        assert_eq!(parts.values()[slot], 1.);
        assert!(
            Fight::new(
                Config {
                    parts,
                    ..Default::default()
                },
                123
            )
            .is_err()
        );
    }
}

#[test]
fn high_load_and_worn_guide_accelerate_wear() {
    let run = |guide, wind_scale| {
        let mut fight = Fight::new(
            Config {
                parts: Wear {
                    guide,
                    ..Default::default()
                },
                ..Default::default()
            },
            123,
        )
        .unwrap();
        let mut prior = Wear::default();
        for tick in 0..60 {
            let frame = fight
                .step(
                    Input {
                        wind_scale,
                        ..input(tick)
                    },
                    Water::default(),
                )
                .unwrap();
            assert!(
                frame
                    .parts
                    .values()
                    .into_iter()
                    .zip(prior.values())
                    .all(|(a, b)| a >= b)
            );
            prior = frame.parts;
        }
        prior
    };
    let normal = run(0., 1.);
    assert!(normal.pad > 0. && normal.guide > 0. && normal.gear > 0.);
    assert!(run(0.8, 1.).line > normal.line);
    assert!(run(0., 1.8).gear > normal.gear);
    assert!(Wear::from_values([f64::NAN; 7]).is_none());
}
