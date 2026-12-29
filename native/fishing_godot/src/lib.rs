use fishing_core::{Action, Config, Fight, GearStages, Input, Outcome, Species, Temperament, Vec3, Water};
use godot::prelude::*;

struct FishingExtension;
#[gdextension(entry_symbol = fishing_init)]
unsafe impl ExtensionLibrary for FishingExtension {}

const G: f64 = 9.80665;
const ABI_VERSION: i64 = 3;

#[derive(GodotClass)]
#[class(init, base=RefCounted)]
struct RustFishingFight {
    fight: Option<Fight>,
    tick: u64,
    depth: f64,
}

#[godot_api]
impl RustFishingFight {
    /// An old DLL does not advertise this method. The host never calls v2 on it.
    #[func]
    fn abi_version(&self) -> i64 {
        ABI_VERSION
    }

    #[allow(clippy::too_many_arguments)]
    /// Original method ABI remains callable by older scripts for the three named species.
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
        self.fight = None;
        let Some(species) = Self::legacy_species(&species) else { return false };
        self.begin_config(species, seed, mass, force_kgf, limits_kgf, start, depth, drag,
            wear, chafe, Config::default().capacity, Temperament::default(), None)
    }

    /// v2: cast-confirmed spool capacity in meters; neutral temperament until the
    /// catalog profile implementation is connected. Position and kgf ABI unchanged.
    #[allow(clippy::too_many_arguments)]
    #[func]
    fn begin_v2(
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
        capacity: f64,
        temperament: PackedFloat64Array,
    ) -> bool {
        self.fight = None;
        if species.to_string().is_empty() { return false; }
        let species = Self::legacy_species(&species).unwrap_or(Species::Generic);
        let Ok([run, turn, dive, rest, shake]): Result<[f64; 5], _> = temperament.as_slice().try_into() else {
            return false;
        };
        let temperament = Temperament { run, turn, dive, rest, shake };
        self.begin_config(species, seed, mass, force_kgf, limits_kgf, start, depth, drag,
            wear, chafe, capacity, temperament, None)
    }

    /// v3 accepts independent line (1..4), rod (1..3), reel (1..2) grades.
    /// v1/v2 remain exact older solvers, never silently select rated damage.
    #[allow(clippy::too_many_arguments)]
    #[func]
    fn begin_v3(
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
        capacity: f64,
        temperament: PackedFloat64Array,
        stages: Vector3i,
    ) -> bool {
        self.fight = None;
        if species.to_string().is_empty() { return false; }
        let species = Self::legacy_species(&species).unwrap_or(Species::Generic);
        let Ok([run, turn, dive, rest, shake]): Result<[f64; 5], _> = temperament.as_slice().try_into() else { return false; };
        let Some(gear) = Self::stages(stages) else { return false; };
        if !limits_kgf.y.is_finite() || limits_kgf.y <= 0. { return false; }
        self.begin_config(species, seed, mass, force_kgf, limits_kgf, start, depth, drag,
            wear, chafe, capacity, Temperament {run, turn, dive, rest, shake}, Some(gear))
    }

    /// Rating parity/readback for the host. No fight or storage mutation.
    #[func]
    fn gear_ratings(&self, stages: Vector3i) -> VarDictionary {
        let mut result = VarDictionary::new();
        let Some(r) = Self::stages(stages).and_then(|gear| gear.ratings()) else { return result; };
        result.set("line_kgf",r.line_kgf);
        result.set("rod_nm",r.rod_nm);
        result.set("handle_nm",r.handle_nm);
        result.set("brake_scale",r.brake_scale);
        result.set("breakaway",r.breakaway);
        result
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
            Some(Outcome::SpoolOut) => "spool_out",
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
        let broken_part = match frame.outcome {
            Some(Outcome::LineBreak | Outcome::SpoolOut) if frame.parts.leader >= 1. => "leader",
            Some(Outcome::LineBreak | Outcome::SpoolOut) => "line",
            Some(Outcome::RodBreak) => "rod",
            _ => "",
        };
        result.set("broken_part", broken_part);
        result.set(
            "wear",
            &PackedFloat64Array::from(frame.parts.values().as_slice()),
        );
        result.set("line", frame.length);
        result.set("capacity", frame.capacity_m);
        result.set("remaining", frame.remaining_m);
        result.set("spool_bound", frame.spool_bound);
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


impl RustFishingFight {
    fn stages(v: Vector3i) -> Option<GearStages> {
        let gear = GearStages {
            line: u8::try_from(v.x).ok()?,
            rod: u8::try_from(v.y).ok()?,
            reel: u8::try_from(v.z).ok()?,
        };
        gear.ratings()?;
        Some(gear)
    }

    fn legacy_species(species: &GString) -> Option<Species> {
        match species.to_string().as_str() {
            "mid_latitude_carp" => Some(Species::Carp),
            "crucian_carp" => Some(Species::Crucian),
            "largemouth_bass" => Some(Species::Bass),
            _ => None,
        }
    }

    #[allow(clippy::too_many_arguments)]
    fn begin_config(
        &mut self,
        species: Species,
        seed: i64,
        mass: f64,
        force_kgf: f64,
        limits_kgf: Vector3,
        start: Vector3,
        depth: f64,
        drag: i64,
        wear: PackedFloat64Array,
        chafe: f64,
        capacity: f64,
        temperament: Temperament,
        gear: Option<GearStages>,
    ) -> bool {
        let Ok(drag) = u8::try_from(drag) else { return false };
        if !depth.is_finite() || depth < 0.1 { return false; }
        let Ok(values) = wear.as_slice().try_into() else { return false };
        let Some(parts) = fishing_core::Wear::from_values(values) else { return false };
        let c = Config {
            parts,
            species,
            fish_mass: mass,
            thrust_n: force_kgf * G,
            start: Vec3::new(start.x.into(), start.y.into(), start.z.into()),
            drag,
            capacity,
            temperament,
            // The host supplies the already corrected line rating.
            line_limit_n: f64::from(limits_kgf.x) * G,
            leader_n: f64::from(limits_kgf.y) * G,
            knot: 1.,
            chafe,
            strain_n: f64::from(limits_kgf.z) * G,
            gear,
            ..Config::default()
        };
        self.depth = depth;
        self.tick = 0;
        self.fight = Fight::new(c, seed as u64).ok();
        self.fight.is_some()
    }
}
