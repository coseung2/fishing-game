use fishing_core::{Action, Config, Fight, Input, Outcome, Vec3, Water};
use godot::prelude::*;

struct FishingExtension;
#[gdextension(entry_symbol = fishing_init)]
unsafe impl ExtensionLibrary for FishingExtension {}

const G: f64 = 9.80665;

#[derive(GodotClass)]
#[class(init, base=RefCounted)]
struct RustFishingFight {
    fight: Option<Fight>,
    tick: u64,
    depth: f64,
}

#[godot_api]
impl RustFishingFight {
    #[allow(clippy::too_many_arguments)]
    /// limits_kgf: main line, leader, and the load that tires the fish.
    #[func]
    fn begin(
        &mut self,
        species: GString,
        seed: i64,
        mass: f64,
        force_kgf: f64,
        limits_kgf: Vector3,
        start: Vector3,
        depth: f64,
        drag: i64,
        wear: PackedFloat64Array,
        chafe: f64,
    ) -> bool {
        use fishing_core::Species::*;
        self.fight = None;
        let species = match species.to_string().as_str() {
            "mid_latitude_carp" => Carp,
            "crucian_carp" => Crucian,
            "largemouth_bass" => Bass,
            _ => return false,
        };
        let Ok(drag) = u8::try_from(drag) else {
            return false;
        };
        if !depth.is_finite() || depth < 0.1 {
            return false;
        }
        let Ok(values) = wear.as_slice().try_into() else {
            return false;
        };
        let Some(parts) = fishing_core::Wear::from_values(values) else {
            return false;
        };
        let c = Config {
            parts,
            species,
            fish_mass: mass,
            thrust_n: force_kgf * G,
            start: Vec3::new(start.x.into(), start.y.into(), start.z.into()),
            drag,
            // The host supplies the already corrected line rating.
            line_limit_n: f64::from(limits_kgf.x) * G,
            leader_n: f64::from(limits_kgf.y) * G,
            knot: 1.,
            chafe,
            strain_n: f64::from(limits_kgf.z) * G,
            ..Config::default()
        };
        self.depth = depth;
        self.tick = 0;
        self.fight = Fight::new(c, seed as u64).ok();
        self.fight.is_some()
    }

    #[allow(clippy::too_many_arguments)]
    #[func]
    fn advance(
        &mut self,
        feet: Vector2,
        yaw: f64,
        wind: bool,
        lift: bool,
        wheel: i64,
        bail_open: bool,
        wind_scale: f64,
    ) -> VarDictionary {
        let mut result = VarDictionary::new();
        let Some(f) = self.fight.as_mut() else {
            return result;
        };
        let input = Input {
            tick: self.tick,
            hand: Vec3::new(feet.x.into(), 1.4, -f64::from(feet.y)),
            yaw,
            wind,
            lift,
            wheel: wheel.clamp(-20, 20) as i16,
            bail_open,
            wind_scale,
        };
        let Ok(frame) = f.step(
            input,
            Water {
                bottom: -self.depth,
                ..Water::default()
            },
        ) else {
            return result;
        };
        self.tick += 1;
        let fish = frame.line[fishing_core::NODES - 1];
        let mode = match frame.action {
            Action::Run => "run",
            Action::Turn => "turn",
            Action::Dive => "dive",
            Action::Rest => "rest",
            Action::Shake => "shake",
        };
        let outcome = match frame.outcome {
            None => "",
            Some(Outcome::LineBreak) if frame.parts.leader >= 1. => "leader_break",
            Some(Outcome::LineBreak) => "line_break",
            Some(Outcome::EquipmentWorn) => "equipment_worn",
            Some(Outcome::RodBreak) => "rod_break",
            Some(Outcome::Slack) => "slack_off",
            Some(Outcome::Landed) => "landed",
        };
        result.set(
            "fish",
            Vector3::new(fish.x as f32, -fish.z as f32, -fish.y as f32),
        );
        result.set("mode", mode);
        result.set("result", outcome);
        result.set(
            "wear",
            &PackedFloat64Array::from(frame.parts.values().as_slice()),
        );
        result.set("line", frame.length);
        result.set("tension", frame.tension_n / G);
        result.set("ratio", frame.peak_ratio);
        result.set("drag", i64::from(frame.drag));
        result.set("heat", frame.heat);
        result.set("slack", frame.slack_s);
        result.set("stamina", frame.stamina);
        result.set("incoming", frame.incoming_mps);
        result.set("outgoing", frame.outgoing_mps);
        result.set("clicks", i64::from(frame.clicks));
        let rod: PackedVector3Array = frame
            .rod
            .into_iter()
            .map(|v| Vector3::new(v.x as f32, v.y as f32, v.z as f32))
            .collect();
        result.set("rod", &rod);
        result
    }
}
