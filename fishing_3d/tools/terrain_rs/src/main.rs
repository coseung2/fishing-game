//! terrain_rs: the offline terrain for the Rust terrain trial map
//! (fishing_3d/maps/terrain_trial). Standard library only, fixed seed.
//!
//!   cargo run --release                      write maps/terrain_trial/data/
//!   cargo run --release -- --check           regenerate in memory, compare
//!   cargo run --release -- --preview a.ppm   also draw a top-down sheet
//!
//! Stages: base relief and lake basin -> hydraulic erosion -> thermal
//! erosion -> lake settled, fishing pad -> shore distance and masks ->
//! placement -> files (heights, shore, masks, placement, manifest).

mod erosion;
mod grid;
mod masks;
mod noise;
mod place;
mod relief;
mod sha256;

use grid::{lerp, smoothstep, Grid};
use std::fmt::Write as _;
use std::path::PathBuf;

/// The one seed. Change it only together with the committed data.
const SEED: u64 = 20_261_222;
/// 201 x 201 vertices, a metre apart, centred on the origin: the same grid
/// MapBase.ground(200, 1.0) builds, so every Rust sample is a Godot vertex.
const N: usize = 201;
const CELL: f64 = 1.0;
const ORIGIN: f64 = -100.0;
const WATER: f64 = 0.0;
/// Hollows outside the lake are filled to this height.
const FILL_TO: f64 = 0.06;
/// The angler's pad: flat within PAD_FLAT, blended out to PAD_BLEND.
const PAD_HEIGHT: f64 = 0.42;
const PAD_FLAT: f64 = 2.2;
const PAD_BLEND: f64 = 5.5;
const PAD_FROM_SHORE: f64 = 1.7;
/// Angling.gd casts 14 + 12 * power metres from the eye.
const CAST_NEAR: f64 = 14.0;
const CAST_FAR: f64 = 26.0;
/// Depth every cast in the lane must reach (the game needs 0.12).
const CAST_DEPTH: f64 = 0.3;

struct Args {
    out: PathBuf,
    check: bool,
    preview: Option<PathBuf>,
}

fn args() -> Args {
    let mut a = Args {
        out: PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../maps/terrain_trial/data"),
        check: false,
        preview: None,
    };
    let mut it = std::env::args().skip(1);
    while let Some(s) = it.next() {
        match s.as_str() {
            "--out" => a.out = PathBuf::from(it.next().expect("--out needs a folder")),
            "--check" => a.check = true,
            "--preview" => a.preview = Some(PathBuf::from(it.next().expect("--preview needs a file"))),
            other => {
                eprintln!("unknown argument {other}; see the comment at the top of main.rs");
                std::process::exit(2);
            }
        }
    }
    a
}

fn f32le(g: &Grid) -> Vec<u8> {
    g.v.iter().flat_map(|&h| (h as f32).to_le_bytes()).collect()
}

/// Shortest text that reads back as the same f32.
fn f(v: f64) -> String {
    let s = format!("{}", v as f32);
    if s.contains('.') || s.contains('e') || s.contains("inf") || s.contains("NaN") { s } else { s + ".0" }
}

fn fail(msg: &str) -> ! {
    eprintln!("terrain_rs: {msg}");
    std::process::exit(1);
}

fn main() {
    let a = args();
    let mut log = String::new();
    let start = std::time::Instant::now();

    // 1. Base relief and lake basin.
    let mut h = relief::build(SEED, N, CELL, ORIGIN);
    let (lo0, hi0) = h.min_max();
    writeln!(log, "relief      {N}x{N} at {CELL} m, heights {lo0:.2}..{hi0:.2} m").ok();

    // 2. Hydraulic erosion.
    let before = h.clone();
    let mut rng = noise::Rng::new(SEED ^ 0xE205);
    let hs = erosion::hydraulic(&mut h, &mut rng, &erosion::HYDRAULIC, WATER);
    let change: f64 = h.v.iter().zip(before.v.iter()).map(|(a, b)| (a - b).abs()).fold(0.0, f64::max);
    let mean: f64 = h.v.iter().zip(before.v.iter()).map(|(a, b)| (a - b).abs()).sum::<f64>() / (N * N) as f64;
    writeln!(log, "hydraulic   {} droplets, {} steps, eroded {:.1} m3, deposited {:.1} m3, {} reached the lake, change mean {:.3} m, largest {:.2} m",
        hs.droplets, hs.steps, hs.eroded, hs.deposited, hs.into_lake, mean, change).ok();

    // 3. Thermal erosion.
    let moved = erosion::thermal(&mut h, &erosion::THERMAL, WATER);
    writeln!(log, "thermal     {} passes, talus {} (wet {}), moved {:.1} m3", erosion::THERMAL.iterations,
        erosion::THERMAL.talus, erosion::THERMAL.talus_wet, moved).ok();

    // 4. The lake after erosion, and the angler's pad on its south shore.
    let index = |w: f64| (((w - ORIGIN) / CELL) + 0.5).floor() as usize;
    let centre = (index(relief::BASIN.cx), index(relief::BASIN.cz));
    let (_, filled0) = masks::settle_lake(&mut h, centre, WATER, FILL_TO);
    let ci = centre.0;
    let mut shore_z = f64::NAN;
    for j in centre.1..N - 1 {
        let (a, b) = (h.at(ci, j), h.at(ci, j + 1));
        if a < WATER && b >= WATER {
            shore_z = h.world(j) + (WATER - a) / (b - a) * CELL;
            break;
        }
    }
    if !shore_z.is_finite() {
        fail("no south shore found from the lake middle");
    }
    let spot = (h.world(ci), shore_z + PAD_FROM_SHORE);
    for j in 0..N {
        for i in 0..N {
            let (x, z) = (h.world(i), h.world(j));
            let d = ((x - spot.0) * (x - spot.0) + (z - spot.1) * (z - spot.1)).sqrt();
            if d < PAD_BLEND {
                let t = smoothstep(PAD_FLAT, PAD_BLEND, d);
                h.set(i, j, lerp(PAD_HEIGHT, h.at(i, j), t));
            }
        }
    }
    // What Godot will read: f32 heights.
    for v in h.v.iter_mut() {
        *v = *v as f32 as f64;
    }
    let (lake, filled1) = masks::settle_lake(&mut h, centre, WATER, FILL_TO as f32 as f64);
    let lake_cells = lake.iter().filter(|&&w| w).count();
    let (lo, hi) = h.min_max();
    writeln!(log, "lake        {} cells ({:.0} m2), deepest {:.2} m, {} hollow cells filled, terrain {:.2}..{:.2} m",
        lake_cells, lake_cells as f64 * CELL * CELL, -lo, filled0 + filled1, lo, hi).ok();

    // 5. Shore distance and masks.
    let (shore, segments) = masks::shore_distance(&h, WATER);
    let m = masks::masks(&h, &lake, &shore);
    writeln!(log, "masks       shore from {segments} waterline segments; slope, D8 flow, wetness").ok();

    // 6. The fishing spot: its casts must all land in water deep enough.
    let lake_mid = (relief::BASIN.cx, relief::BASIN.cz);
    let (dx, dz) = (lake_mid.0 - spot.0, lake_mid.1 - spot.1);
    let len = (dx * dx + dz * dz).sqrt();
    let dir = (dx / len, dz / len);
    let yaw = (-dir.0).atan2(-dir.1);
    let spot_shore = shore.sample(spot.0, spot.1);
    if !(spot_shore > 0.5 && spot_shore <= 6.0) {
        fail(&format!("fishing spot is {spot_shore:.2} m from the water, wanted 0.5..6"));
    }
    let mut shallowest = f64::INFINITY;
    for turn in [-0.3f64, -0.15, 0.0, 0.15, 0.3] {
        let (c, s) = (turn.cos(), turn.sin());
        let d = (dir.0 * c - dir.1 * s, dir.0 * s + dir.1 * c);
        for k in 0..=24 {
            let r = CAST_NEAR + (CAST_FAR - CAST_NEAR) * k as f64 / 24.0;
            let depth = -h.sample(spot.0 + d.0 * r, spot.1 + d.1 * r);
            shallowest = shallowest.min(depth);
        }
    }
    if shallowest < CAST_DEPTH {
        fail(&format!("a cast from the spot lands in {shallowest:.2} m of water, wanted {CAST_DEPTH}"));
    }
    let spot_y = h.sample(spot.0, spot.1);
    writeln!(log, "spot        ({:.2}, {:.2}) at {:.2} m, {:.2} m from the water, casts land in {:.2} m or deeper",
        spot.0, spot.1, spot_y, spot_shore, shallowest).ok();

    // A short walk on the bank behind and beside the pad, for the trial test.
    let mut walk: Vec<(f64, f64)> = vec![spot];
    for (ox, oz) in [(3.5, 2.5), (-3.0, 4.5), (0.0, 5.0), (4.5, 0.5), (-4.5, 0.5), (2.0, 6.0)] {
        if walk.len() == 3 {
            break;
        }
        let from = *walk.last().unwrap();
        let to = (spot.0 + ox, spot.1 + oz);
        let ok = (0..=20).all(|k| {
            let t = k as f64 / 20.0;
            let (x, z) = (from.0 + (to.0 - from.0) * t, from.1 + (to.1 - from.1) * t);
            h.sample(x, z) > 0.15 && h.slope_at(x, z) < 0.45 && shore.sample(x, z) > 0.8
        });
        if ok {
            walk.push(to);
        } else if std::env::var("TERRAIN_DEBUG").is_ok() {
            let (mut mh, mut ms, mut md) = (f64::INFINITY, 0.0f64, f64::INFINITY);
            for k in 0..=20 {
                let t = k as f64 / 20.0;
                let (x, z) = (from.0 + (to.0 - from.0) * t, from.1 + (to.1 - from.1) * t);
                mh = mh.min(h.sample(x, z));
                ms = ms.max(h.slope_at(x, z));
                md = md.min(shore.sample(x, z));
            }
            eprintln!("walk to ({:.1}, {:.1}) refused: lowest {mh:.2}, steepest {ms:.2}, nearest water {md:.2}", to.0, to.1);
        }
    }
    if walk.len() < 3 {
        eprintln!("spot ({:.2}, {:.2}) shore {spot_shore:.2}", spot.0, spot.1);
        fail("no walkable bank beside the fishing spot");
    }

    // 7. Placement.
    let world = place::World { height: &h, shore: &shore, masks: &m, seed: SEED, spot, lake: lake_mid, half: 92.0 };
    let layers = place::place(&world, SEED);
    writeln!(log, "placement   {} trees, {} rocks, {} deadwood, {} reeds, {} cover",
        layers.trees.len(), layers.rocks.len(), layers.wood.len(), layers.reeds.len(), layers.cover.len()).ok();

    // Height probes: every 20th vertex, flagged where nothing solid stands
    // over it, so Godot can raycast the ground there.
    let solid_near = |x: f64, z: f64| {
        layers.trees.iter().any(|t| (t.x - x).powi(2) + (t.z - z).powi(2) < 2.5 * 2.5)
            || layers.rocks.iter().any(|t| (t.x - x).powi(2) + (t.z - z).powi(2) < 3.0 * 3.0)
            || layers.wood.iter().any(|t| (t.x - x).powi(2) + (t.z - z).powi(2) < 3.5 * 3.5)
    };
    let mut probes = String::new();
    for j in (0..N).step_by(20) {
        for i in (0..N).step_by(20) {
            let (x, z) = (h.world(i), h.world(j));
            if !probes.is_empty() {
                probes.push_str(",\n    ");
            }
            write!(probes, "[{}, {}, {}, {}]", f(x), f(z), f(h.at(i, j)), if solid_near(x, z) { 0 } else { 1 }).ok();
        }
    }

    // 8. Files.
    let height_bin = f32le(&h);
    let shore_bin = f32le(&shore);
    let masks_bin = masks::to_bytes(&m);
    let mut placement = String::from("{\n  \"format\": 1,\n  \"columns\": [\"kind\", \"x\", \"z\", \"yaw\", \"size\"],\n");
    let layer_list: [(&str, &Vec<place::Item>); 5] = [
        ("trees", &layers.trees), ("rocks", &layers.rocks), ("wood", &layers.wood),
        ("reeds", &layers.reeds), ("cover", &layers.cover),
    ];
    for (k, (name, items)) in layer_list.iter().enumerate() {
        write!(placement, "  \"{name}\": [").ok();
        for (n, it) in items.iter().enumerate() {
            write!(placement, "{}\n    [\"{}\", {}, {}, {}, {}]", if n == 0 { "" } else { "," },
                it.kind, f(it.x), f(it.z), f(it.yaw), f(it.size)).ok();
        }
        write!(placement, "\n  ]{}\n", if k + 1 < layer_list.len() { "," } else { "" }).ok();
    }
    placement.push_str("}\n");

    let files: [(&str, &[u8], &str); 4] = [
        ("height.bin", &height_bin, "f32le"),
        ("shore.bin", &shore_bin, "f32le"),
        ("masks.bin", &masks_bin, "u8x3"),
        ("placement.json", placement.as_bytes(), "json"),
    ];
    let mut file_rows = String::new();
    for (k, (name, bytes, kind)) in files.iter().enumerate() {
        write!(file_rows, "    \"{}\": {{\"type\": \"{}\", \"bytes\": {}, \"sha256\": \"{}\"}}{}\n",
            name.split('.').next().unwrap(), kind, bytes.len(), sha256::hex(bytes),
            if k + 1 < files.len() { "," } else { "" }).ok();
    }
    let walk_rows: Vec<String> = walk.iter().map(|w| format!("[{}, {}]", f(w.0), f(w.1))).collect();
    let mut manifest = String::new();
    write!(manifest, concat!(
        "{{\n",
        "  \"format\": 1,\n",
        "  \"generator\": \"fishing_3d/tools/terrain_rs {version}\",\n",
        "  \"seed\": {seed},\n",
        "  \"size\": {n},\n",
        "  \"cell\": {cell},\n",
        "  \"origin\": {origin},\n",
        "  \"water_level\": {water},\n",
        "  \"layout\": \"row-major, row = z, column = x; vertex (i, j) at (origin + i * cell, origin + j * cell)\",\n",
        "  \"masks\": [\"slope (255 = rise/run 1.5)\", \"flow (sqrt D8 share)\", \"wetness\"],\n",
        "  \"files\": {{\n{files}  }},\n",
        "  \"lake\": {{\"centre\": [{lcx}, {lcz}], \"cells\": {cells}, \"deepest\": {deep}}},\n",
        "  \"spawn\": {{\"x\": {sx}, \"y\": {sy}, \"z\": {sz}, \"yaw\": {yaw}, \"pitch\": -0.12, \"shore\": {ss}}},\n",
        "  \"cast\": {{\"near\": {near}, \"far\": {far}, \"shallowest\": {shallow}}},\n",
        "  \"walk\": [{walk}],\n",
        "  \"bands\": {{\"trees\": [{t0}, {t1}], \"rocks\": [{r0}, {r1}], \"wood\": [{w0}, {w1}], \"reeds\": [{e0}, {e1}], \"cover\": [{c0}, {c1}]}},\n",
        "  \"counts\": {{\"trees\": {nt}, \"rocks\": {nr}, \"wood\": {nw}, \"reeds\": {ne}, \"cover\": {nc}}},\n",
        "  \"probes_columns\": [\"x\", \"z\", \"height\", \"open\"],\n",
        "  \"probes\": [\n    {probes}\n  ]\n",
        "}}\n"),
        version = env!("CARGO_PKG_VERSION"), seed = SEED, n = N, cell = f(CELL), origin = f(ORIGIN), water = f(WATER),
        files = file_rows, lcx = f(lake_mid.0), lcz = f(lake_mid.1), cells = lake_cells, deep = f(-lo),
        sx = f(spot.0), sy = f(spot_y + 0.05), sz = f(spot.1), yaw = f(yaw), ss = f(spot_shore),
        near = f(CAST_NEAR), far = f(CAST_FAR), shallow = f(shallowest), walk = walk_rows.join(", "),
        t0 = f(place::TREE_SHORE.0), t1 = f(place::TREE_SHORE.1), r0 = f(place::ROCK_BAND.0), r1 = f(place::ROCK_BAND.1),
        w0 = f(place::WOOD_SHORE.0), w1 = f(place::WOOD_SHORE.1), e0 = f(place::REED_SHORE.0), e1 = f(place::REED_SHORE.1),
        c0 = f(place::COVER_SHORE.0), c1 = f(place::COVER_SHORE.1),
        nt = layers.trees.len(), nr = layers.rocks.len(), nw = layers.wood.len(), ne = layers.reeds.len(), nc = layers.cover.len(),
        probes = probes).ok();

    let mut outputs: Vec<(&str, Vec<u8>)> = files.iter().map(|(n, b, _)| (*n, b.to_vec())).collect();
    outputs.push(("manifest.json", manifest.into_bytes()));
    if a.check {
        let mut same = true;
        for (name, bytes) in &outputs {
            let on_disk = std::fs::read(a.out.join(name)).unwrap_or_default();
            let ok = on_disk == *bytes;
            same &= ok;
            println!("{:<15} {}", name, if ok { "same" } else { "DIFFERENT" });
        }
        if !same {
            fail("the committed data differs from what this generator makes");
        }
    } else {
        std::fs::create_dir_all(&a.out).unwrap_or_else(|e| fail(&format!("{}: {e}", a.out.display())));
        for (name, bytes) in &outputs {
            std::fs::write(a.out.join(name), bytes).unwrap_or_else(|e| fail(&format!("{name}: {e}")));
            println!("wrote {:<15} {:>7} bytes", name, bytes.len());
        }
    }
    if let Some(path) = a.preview {
        preview(&path, &h, &m, &layers, spot);
    }
    print!("{log}");
    println!("done in {:.1} s", start.elapsed().as_secs_f64());
}

/// A top-down sheet: hillshade, water by depth, placement as dots (PPM).
fn preview(path: &PathBuf, h: &Grid, m: &masks::Masks, l: &place::Layers, spot: (f64, f64)) {
    let s = 4usize;
    let w = h.n * s;
    let mut px = vec![0u8; w * w * 3];
    for y in 0..w {
        for x in 0..w {
            let (i, j) = (x / s, y / s);
            let v = h.at(i, j);
            let (gx, gz) = h.gradient(i, j);
            let shade = (0.75 - 0.45 * (gx * 0.7 + gz * 0.7)).clamp(0.2, 1.0);
            let wet = m.wet[j * h.n + i];
            let c = if v < 0.0 {
                let d = (-v / 4.0).min(1.0);
                [40.0 + 40.0 * (1.0 - d), 90.0 + 50.0 * (1.0 - d), 120.0 + 40.0 * (1.0 - d)]
            } else {
                [(120.0 - 40.0 * wet) * shade, (128.0 - 10.0 * wet) * shade, (80.0 - 10.0 * wet) * shade]
            };
            let k = (y * w + x) * 3;
            for c3 in 0..3 {
                px[k + c3] = c[c3].clamp(0.0, 255.0) as u8;
            }
        }
    }
    let mut dot = |x: f64, z: f64, r: i64, c: [u8; 3]| {
        let cx = ((x - h.origin) / h.cell * s as f64) as i64;
        let cz = ((z - h.origin) / h.cell * s as f64) as i64;
        for dy in -r..=r {
            for dx in -r..=r {
                let (a, b) = (cx + dx, cz + dy);
                if a >= 0 && b >= 0 && (a as usize) < w && (b as usize) < w && dx * dx + dy * dy <= r * r {
                    let k = (b as usize * w + a as usize) * 3;
                    px[k..k + 3].copy_from_slice(&c);
                }
            }
        }
    };
    for t in &l.cover { dot(t.x, t.z, 1, [170, 190, 90]); }
    for t in &l.reeds { dot(t.x, t.z, 1, [200, 180, 90]); }
    for t in &l.wood { dot(t.x, t.z, 3, [120, 70, 40]); }
    for t in &l.rocks { dot(t.x, t.z, 3, [150, 150, 150]); }
    for t in &l.trees { dot(t.x, t.z, 5, [20, 70, 30]); }
    dot(spot.0, spot.1, 6, [255, 40, 40]);
    let mut out = format!("P6 {w} {w} 255\n").into_bytes();
    out.extend_from_slice(&px);
    std::fs::write(path, out).unwrap_or_else(|e| fail(&format!("{}: {e}", path.display())));
}
