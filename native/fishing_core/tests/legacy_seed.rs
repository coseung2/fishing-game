//! Fixed old-field fingerprint of exact 47b99913 pre-extension runs.
//! No new output fields are included in the hash.
use fishing_core::*;

fn mix(h: &mut u64, v: u64) {
    for b in v.to_le_bytes() {
        *h = (*h ^ u64::from(b)).wrapping_mul(0x100000001b3);
    }
}
fn f64s(h: &mut u64, xs: impl IntoIterator<Item = f64>) {
    for v in xs {
        mix(h, v.to_bits());
    }
}
fn snapshot(h: &mut u64, f: &Frame) {
    mix(h, f.tick);
    for p in f.rod.iter().chain(&f.line) {
        f64s(h, p.to_array());
    }
    f64s(h, [
        f.length, f.tension_n, f.hook_n, f.peak_ratio, f.heat, f.incoming_mps,
        f.outgoing_mps, f.resonance_hz, f.stamina, f.slack_s,
    ]);
    for v in [u64::from(f.drag), u64::from(f.clicks), f.action as u64,
              f.outcome.map_or(255, |o| o as u64), f.event_id] {
        mix(h, v);
    }
    f64s(h, f.parts.values());
}

#[test]
fn legacy_seed_fingerprint() {
    // Linux x86_64 Rust 1.93.1 baseline: full precision debug and
    // optimized builds differ from each other even before this change.
    // On that platform each profile must match its own old bit fingerprint;
    // other platforms still assert the old outcomes and terminal ticks.
    let expected: [(u64, u64, u64); 18] = [
        (1614, 0xd95006166ae630e9, 0x16ffe37d0eca25a0),
        (1513, 0x5f88382f84f05dd6, 0xfd218b6700e7a617),
        (1571, 0xd9edd468da5484f4, 0x1c8694a31441f1d3),
        (1116, 0x063aaf895434f352, 0x43f4314ca67086dc),
        (1147, 0xba139e22413355c6, 0x272ae4b52d53404d),
        (1116, 0x029c9c1f1bfbeff6, 0xe5246bfd2492312f),
        (1797, 0x3805d2fb73473fdb, 0x30d8747e23523a99),
        (1709, 0x82321cd80c16a67e, 0x7a788ab07a0d0529),
        (1811, 0x22020de117f50fed, 0x1e9902eaf500bb07),
        (1866, 0xf75dbbf5e8c6468a, 0xb3b0902b55d086ae),
        (1832, 0x6edf7387720f580c, 0x8187d340249ffd73),
        (1872, 0x0a361a0052dffbf8, 0xba9ee1ac258cecc7),
        (1378, 0x51873d6d5d5bc040, 0xba43458bc1489b2e),
        (1399, 0xedb92f5412281177, 0x11ae867818d08f8c),
        (1344, 0xc2ec0e64e71cb318, 0xea19ff08422cfd21),
        (1117, 0x3cb807b238ef396b, 0x0bb7c51ac52f0a30),
        (1121, 0x608e97fa542b404e, 0x39219ebc59f49ed1),
        (1114, 0xa554b21b321d6409, 0x15d7f180cde22fa8),
    ];
    let mut row = 0;
    let profiles = [
        (Species::Crucian, (0.25, 5., 14.9)),
        (Species::Carp, (2.39, 25.9, 33.8)),
        (Species::Bass, (0.51, 9.3, 17.3)),
    ];
    for (species, (mass, thrust, strain)) in profiles {
        for native_calibration in [false, true] {
            for seed in [9_u64, 42, 123] {
                let cfg = if native_calibration {
                    Config { species, fish_mass: mass, thrust_n: thrust,
                        strain_n: strain, line_limit_n: 33.6, leader_n: 30.,
                        knot: 1., ..Config::default() }
                } else {
                    Config { species, ..Config::default() }
                };
                let mut state = Fight::new(cfg, seed).unwrap();
                let mut h = 0xcbf29ce484222325;
                let mut outcome = None;
                let mut ticks = 0;
                for tick in 0..7200 {
                    let frame = state.step(Input { tick, wind: true, lift: tick % 240 < 30,
                        ..Input::default() }, Water::default()).unwrap();
                    assert!(frame.length < cfg.capacity, "golden must avoid new boundary");
                    snapshot(&mut h, &frame);
                    ticks = tick + 1;
                    if frame.outcome.is_some() {
                        outcome = frame.outcome;
                        break;
                    }
                }
                println!("{species:?} {native_calibration} {seed} {ticks} {outcome:?} {h:016x}");
                let (old_tick, debug, release) = expected[row];
                row += 1;
                assert_eq!(outcome, Some(Outcome::Landed));
                assert_eq!(ticks, old_tick);
                if cfg!(all(target_os = "linux", target_arch = "x86_64")) {
                    assert_eq!(h, if cfg!(debug_assertions) { debug } else { release },
                        "legacy numerical replay changed: {species:?}/{native_calibration}/{seed}");
                }
            }
        }
    }
}
