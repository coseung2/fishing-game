//! Linux release core-only benchmark, exact native path rating formulas.
use fishing_core::*;
use std::{fs, io::{BufWriter, Write}, path::PathBuf, time::Instant};
const G: f64 = 9.80665;
const SEEDS: u64 = 24;
const TICKS: u64 = 7200;
fn config(mass: f64, speed: f64, drag: u8, stronger: bool) -> Config {
    // Augmented from TugFight.setup/RustTug.begin_native at 47b99913:
    // standard ShopCatalog line strength102 -> leader 3.06kgf.
    let force_kgf = 0.15 + 1.1 * mass.powf(0.85) * (0.8 + 0.4 * speed);
    // Hooks.MADE_FOR[5]=0.5 kg; [12]=10 kg, Hooks.fray uses true mass.
    let leader_kgf = if stronger { 108. * 0.03 * 9. / 3.06 } else { 3.06 };
    let rated_mass = if stronger { 10. } else { 0.5 };
    let chafe = (0.08 * (mass.max(0.001) / rated_mass).log2().max(0.)).min(0.18);
    Config {
        species: Species::Generic,
        fish_mass: mass,
        thrust_n: force_kgf * G,
        strain_n: (1.3 + 0.9 * mass).min(5.) * G,
        line_limit_n: leader_kgf * 1.12 * G,
        leader_n: leader_kgf * G,
        knot: 1.,
        chafe,
        drag,
        start: Vec3::new(0., -0.8, -15.),
        ..Config::default()
    }
}
fn input(tick: u64) -> Input {
    Input { tick, wind: true, lift: tick % 240 < 30, ..Input::default() }
}
fn water() -> Water { Water { bottom: -3., ..Water::default() } }

fn run(cfg: Config, label: &str, raw: &mut Option<BufWriter<fs::File>>) {
    let mut counts = [0u32; 7];
    let mut max_length: f64 = 0.;
    let mut max_paid: f64 = 0.;
    let mut max_increase: f64 = 0.;
    let mut max_heat: f64 = 0.;
    let mut bound = 0;
    let mut total_ticks = 0;
    for seed in 0..SEEDS {
        let mut state = Fight::new(cfg, seed).unwrap();
        let mut result = None;
        let mut paid = 0.;
        let mut ticks = 0;
        let mut hit_bound = false;
        let mut initial = None;
        let mut seed_length: f64 = 0.;
        let mut seed_increase: f64 = 0.;
        let mut seed_heat: f64 = 0.;
        let mut terminal = None;
        for tick in 0..TICKS {
            let f = state.step(input(tick), water()).unwrap();
            assert!(f.length <= cfg.capacity && f.remaining_m >= 0.);
            assert!((0.0..=1.0).contains(&f.heat));
            let start_length = *initial.get_or_insert(f.length - DT * (f.outgoing_mps - f.incoming_mps));
            seed_length = seed_length.max(f.length);
            seed_increase = seed_increase.max(f.length - start_length);
            seed_heat = seed_heat.max(f.heat);
            max_increase = max_increase.max(seed_increase);
            paid += f.outgoing_mps * DT;
            max_length = max_length.max(f.length);
            max_heat = max_heat.max(f.heat);
            hit_bound |= f.spool_bound;
            ticks = tick + 1;
            let broken = if f.parts.line == 1. { "line" } else if f.parts.leader == 1. { "leader" }
                else if f.parts.rod == 1. { "rod" } else { "none" };
            terminal = Some((f.remaining_m, f.spool_bound, broken));
            if f.outcome.is_some() {
                result = f.outcome;
                break;
            }
        }
        if let Some(raw) = raw.as_mut() {
            let (remaining, terminal_bound, broken) = terminal.unwrap();
            writeln!(raw, "{label},{},{},{seed},{ticks},{result:?},{seed_length:.9},{seed_increase:.9},{paid:.9},{seed_heat:.9},{hit_bound},{remaining:.9},{terminal_bound},{broken}",
                cfg.fish_mass, cfg.drag).unwrap();
        }
        counts[result.map_or(6, |o| o as usize)] += 1;
        total_ticks += ticks;
        bound += u64::from(hit_bound);
        max_paid = max_paid.max(paid);
    }
    println!("{label},{:.2},{},{:.4},{:.4},{:.4},{:.4},{bound},{total_ticks},{:.3},{},{},{},{},{},{},{}", cfg.fish_mass, cfg.drag,
        max_length, max_increase, max_paid, max_heat, total_ticks as f64 / SEEDS as f64 / 60.,
        counts[0],counts[1],counts[2],counts[3],counts[4],counts[5],counts[6]);
}
fn measure(cfg: Config, label: &str, raw: &mut Option<BufWriter<fs::File>>) {
    let mut samples = Vec::with_capacity(10800);
    let mut sample_trace = Vec::with_capacity(10800);
    let mut fight = Fight::new(cfg, 0).unwrap();
    let mut tick = 0;
    let mut seed = 0;
    for i in 0..11400 {
        let command = input(tick);
        let start = Instant::now();
        let frame = std::hint::black_box(fight.step(command, water()).unwrap());
        let nanos = start.elapsed().as_nanos();
        if i >= 600 { samples.push(nanos); sample_trace.push((seed,tick,nanos)); }
        tick += 1;
        if frame.outcome.is_some() {
            seed += 1;
            fight = Fight::new(cfg, seed).unwrap();
            tick = 0;
        }
    }
    // Write raw tick timings only after all measured steps have completed.
    if let Some(raw) = raw.as_mut() {
        for (index,(seed,tick,nanos)) in sample_trace.into_iter().enumerate() {
            writeln!(raw, "{label},{},{},{index},{seed},{tick},{nanos}", cfg.fish_mass, cfg.drag).unwrap();
        }
    }
    samples.sort_unstable();
    let mean = samples.iter().sum::<u128>() as f64 / samples.len() as f64;
    println!("profile,{label},mass={:.2},drag={},n={},mean_ns={:.0},p95_ns={},max_ns={},reset={seed}",
        cfg.fish_mass,cfg.drag,samples.len(),mean,samples[(samples.len()*95).div_ceil(100)-1],samples.last().unwrap());
}
fn main() {
    // Optional evidence export. Refuse to overwrite a prior measurement.
    let args: Vec<_> = std::env::args_os().skip(1).collect();
    let mut fights = None;
    let mut ticks = None;
    if !args.is_empty() {
        assert_eq!(args.len(), 2, "usage: line_drag_report [--raw-dir DIRECTORY]");
        assert_eq!(args[0], "--raw-dir");
        let dir = PathBuf::from(&args[1]);
        fs::create_dir_all(&dir).unwrap();
        fights = Some(BufWriter::new(fs::OpenOptions::new().write(true).create_new(true).open(dir.join("fights.csv")).unwrap()));
        ticks = Some(BufWriter::new(fs::OpenOptions::new().write(true).create_new(true).open(dir.join("ticks.csv")).unwrap()));
        writeln!(fights.as_mut().unwrap(), "label,mass_kg,drag,seed,ticks,outcome,max_length_m,max_increase_m,cumulative_payout_m,max_heat,ever_bound,terminal_remaining_m,terminal_bound,broken_part").unwrap();
        writeln!(ticks.as_mut().unwrap(),"label,mass_kg,drag,sample,seed,tick,elapsed_ns").unwrap();
    }
    println!("label,mass_kg,drag,max_length_m,max_increase_m,max_cumulative_payout_m,max_heat,bound_seeds,total_ticks,mean_elapsed_s,line_break,rod_break,slack,landed,worn,spool_out,timeout");
    for mass in [0.1,0.5,2.,5.,15.] {
        for drag in [2,6,12] { run(config(mass,1.,drag,false),"standard",&mut fights); }
    }
    for mass in [2.,5.,15.] {
        for drag in [2,6,12] {
            let strong = config(mass,1.,drag,true);
            run(strong,"reinforced_hook",&mut fights);
            if mass == 15. {
                run(Config { rod_limit_nm: 140., handle_torque: 16., ..strong },"rated_stronger_fixture",&mut fights);
            }
        }
    }
    for mass in [0.1,0.5,2.,5.,15.] {
        measure(config(mass,1.,6,false),"standard",&mut ticks);
    }
    if let Some(mut raw) = fights { raw.flush().unwrap(); }
    if let Some(mut raw) = ticks { raw.flush().unwrap(); }
}
