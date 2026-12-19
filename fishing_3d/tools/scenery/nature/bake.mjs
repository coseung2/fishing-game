// Nature kit: bakes the photoreal tier's trees, ground cover, deadwood and
// rocks to GLB with @threenative/procedural-environment (MIT; Arbor,
// forest-kit and Outcrop by João Paulo Furtado), bake time only.
//
//   cd tools/scenery/nature && npm ci --ignore-scripts && npm run bake
//
// Writes assets/photoreal/nature/<id>.glb, the rock scans and kit.json, which
// lists every piece with its size, triangles and scans. The same package
// version, presets and seeds write the same bytes, so this list is the source:
// add a row here and bake again rather than editing a GLB.
import { mkdir, readdir, rename, rm, writeFile } from "node:fs/promises";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { bakeRock, bakeVegetation } from "@threenative/procedural-environment";

const OUT = resolve(dirname(fileURLToPath(import.meta.url)), "../../../assets/photoreal/nature");

// id: the file name in assets/photoreal/nature. Each piece is one level of
// detail; Godot's importer makes the far levels.
const VEGETATION = [
  // Waterside and meadow cover, a metre or two across.
  { id: "reeds", preset: "reeds", seed: 1 },
  { id: "reeds_b", preset: "reeds", seed: 2 },
  { id: "tussock", preset: "tussock", seed: 1 },
  { id: "grass", preset: "lushgrass", seed: 1 },
  { id: "fern", preset: "swordfern", seed: 1 },
  // Deadwood for banks and forest floor.
  { id: "log", preset: "log", seed: 1 },
  { id: "stump", preset: "stump", seed: 1 },
  // Trees: pine and oak for the Korean banks, cedar for Fuji.
  { id: "pine", preset: "scotspine", seed: 1 },
  { id: "oak", preset: "oak", seed: 1 },
  { id: "cedar", preset: "redcedar", seed: 1 },
];
const ROCKS = [
  { id: "boulder_moss", form: "boulder", biome: "forest", seed: 1 },
  { id: "boulder_wet", form: "boulder", biome: "wetland", seed: 2 },
  { id: "slab_moss", form: "slab", biome: "forest", seed: 3 },
];
// Mesh density of a rock's level 0 (0 is about 1 500 triangles, 1 about 70 000).
const ROCK_DETAIL = 0.2;

const work = join(OUT, ".bake");
await rm(work, { recursive: true, force: true });
await mkdir(work, { recursive: true });
const kit = { generator: "@threenative/procedural-environment 0.1.28", pieces: {} };

function record(row, bake) {
  kit.pieces[row.id] = {
    kind: row.form ? "rock" : row.kind,
    from: row.form ? `bakeRock ${row.form} ${row.biome} seed ${row.seed}` : `bakeVegetation ${row.preset} seed ${row.seed}`,
    triangles: bake.triangles,
    min: bake.bounds.min.map((v) => Math.round(v * 100) / 100),
    max: bake.bounds.max.map((v) => Math.round(v * 100) / 100),
    ...(bake.scan ? { scan: bake.scan } : {}),
    ...(bake.leafScan ? { leaf_scan: bake.leafScan } : {}),
  };
}

for (const row of VEGETATION) {
  const [bake] = await bakeVegetation({ preset: row.preset, seed: row.seed, lods: [0], out: work });
  await rename(bake.path, join(OUT, `${row.id}.glb`));
  record({ ...row, kind: row.preset === "log" || row.preset === "stump" ? "debris" : bake.triangles > 5000 ? "tree" : "cover" }, bake);
}
for (const row of ROCKS) {
  const [bake] = await bakeRock({ form: row.form, biome: row.biome, seed: row.seed, lods: [0], detail: ROCK_DETAIL, out: work });
  await rename(bake.path, join(OUT, `${row.id}.glb`));
  record(row, bake);
  // Every rock samples the same two scans (detail: albedo multiplier and
  // roughness in alpha; normal: tangent normal and height in alpha).
  kit.rock = { texture: bake.rock.texture, metres_per_repeat: bake.rock.tile, detail: "rock_detail.webp", normal: "rock_normal.webp" };
  await rename(bake.rock.detail, join(OUT, "rock_detail.webp"));
  await rename(bake.rock.normal, join(OUT, "rock_normal.webp"));
}
const left = await readdir(work);
await rm(work, { recursive: true, force: true });
if (left.length) console.log("NATURE unused bake files:", left.join(" "));
await writeFile(join(OUT, "kit.json"), JSON.stringify(kit, null, 2) + "\n");
for (const [id, p] of Object.entries(kit.pieces))
  console.log("NATURE", id.padEnd(13), p.kind.padEnd(6), String(p.triangles).padStart(6), "tris", `${(p.max[1] - p.min[1]).toFixed(1)} m tall`);
