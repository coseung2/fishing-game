use fishing_core::*;
fn main() {
    let mut fight = Fight::new(Config::default(), 123).unwrap();
    for tick in 0..5000 {
        let f = fight
            .step(
                Input {
                    tick,
                    wind: true,
                    lift: tick % 240 < 30,
                    ..Default::default()
                },
                Water::default(),
            )
            .unwrap();
        if tick % 60 == 0 || f.outcome.is_some() {
            println!(
                "{tick} {:?} len {:.2} z {:.2} t {:.2} hook {:.2} r {:.2} out {:.2} stamina {:.2} slack {:.2} {:?}",
                f.action,
                f.length,
                f.line[31].z,
                f.tension_n,
                f.hook_n,
                f.peak_ratio,
                f.outgoing_mps,
                f.stamina,
                f.slack_s,
                f.outcome
            );
        }
        if f.outcome.is_some() {
            break;
        }
    }
}
