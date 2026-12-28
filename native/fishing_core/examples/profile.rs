use fishing_core::*;
use std::time::Instant;
fn main() {
    for species in [Species::Carp, Species::Bass, Species::Crucian] {
        let mut fight = Fight::new(
            Config {
                species,
                ..Config::default()
            },
            123,
        )
        .unwrap();
        let mut samples = Vec::with_capacity(10800);
        let mut tick = 0;
        let mut ends = [0; 6];
        for i in 0..11400 {
            let input = Input {
                tick,
                wind: true,
                lift: tick % 240 < 30,
                ..Input::default()
            };
            let start = Instant::now();
            let frame = std::hint::black_box(fight.step(input, Water::default()).unwrap());
            if i >= 600 {
                samples.push(start.elapsed().as_nanos());
            }
            tick += 1;
            if let Some(result) = frame.outcome {
                ends[result as usize] += 1;
                fight = Fight::new(
                    Config {
                        species,
                        ..Config::default()
                    },
                    i,
                )
                .unwrap();
                tick = 0;
            }
        }
        samples.sort_unstable();
        println!(
            "{species:?}: n={} p95={} ns max={} ns endings [line,rod,slack,land,worn,spool]={ends:?}",
            samples.len(),
            samples[10259],
            samples.last().unwrap()
        );
    }
}
