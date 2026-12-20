// Nature kit: bakes the photoreal tier's trees, ground cover, deadwood and
// rocks to GLB with @threenative/procedural-environment (MIT; Arbor,
// forest-kit and Outcrop by João Paulo Furtado), bake time only.
//
//   cd tools/scenery/nature && npm ci --ignore-scripts && npm run bake
//
// Writes assets/photoreal/nature/<id>.glb, their textures, the rock scans,
// a Godot .import file for each of these and kit.json, which lists every piece
// with its size, triangles and scans. The same package version, presets and
// seeds write the same bytes, so this list is the source: add a row here and
// bake again rather than editing a GLB.
import { createHash } from "node:crypto";
import { mkdir, readdir, readFile, rename, rm, writeFile } from "node:fs/promises";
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
// Jeju's coast (the photoreal tier of JejuRocks.gd): dark basalt on the
// shared granite scans, so it adds no texture. Two sea stacks, two modules
// of one cliff (same seed, module 0 and 1 at 10 m) that join without a seam,
// and the shoulders and fragments that step its ends down to the ground.
const JEJU = {
  biome: "coastal",
  detail: 0.1,
  traits: { columnar: 0.6, fracture: 0.7, weathering: 0.3 },
  surface: { texture: "granite", rockA: "#2b2b2f", rockB: "#45423f", accent: "#5b3d2c", tide: 0.3, lichen: 0.1, sand: 0 },
};
const ROCKS = [
  { id: "boulder_moss", form: "boulder", biome: "forest", seed: 1 },
  { id: "boulder_wet", form: "boulder", biome: "wetland", seed: 2 },
  { id: "slab_moss", form: "slab", biome: "forest", seed: 3 },
  { id: "jeju_stack_a", form: "stack", seed: 1, ...JEJU },
  { id: "jeju_stack_b", form: "stack", seed: 2, ...JEJU },
  { id: "jeju_cliff_0", form: "cliff", seed: 7, module: 0, offset: [0, 0, 0], ...JEJU },
  { id: "jeju_cliff_1", form: "cliff", seed: 7, module: 1, offset: [10, 0, 0], ...JEJU },
  // The cliff's two ends, which the generator leaves as cut faces: a stepped
  // shoulder of basalt and a lower one, and loose fragments round their feet.
  { id: "jeju_shoulder_a", form: "stack", seed: 3, size: [4.4, 5.6, 4.2], ...JEJU },
  { id: "jeju_shoulder_b", form: "stack", seed: 4, size: [3.8, 3.2, 3.6], ...JEJU },
  { id: "jeju_shard_a", form: "boulder", seed: 5, size: [1.2, 0.8, 1.0], ...JEJU, detail: 0 },
  { id: "jeju_shard_b", form: "slab", seed: 6, size: [1.4, 0.55, 1.1], ...JEJU, detail: 0 },
];
// Mesh density of a rock's level 0 (0 is about 1 500 triangles, 1 about 70 000).
// A row may give its own (the wiki's baseline for new rocks is 0.1).
const ROCK_DETAIL = 0.2;

const work = join(OUT, ".bake");
await rm(work, { recursive: true, force: true });
await mkdir(work, { recursive: true });
const kit = { generator: "@threenative/procedural-environment 0.1.28", pieces: {} };

function record(row, bake) {
  kit.pieces[row.id] = {
    kind: row.form ? "rock" : row.kind,
    from: row.form
      ? `bakeRock ${row.form} ${row.biome} seed ${row.seed}${row.module !== undefined ? ` module ${row.module}` : ""}${row.detail !== undefined ? ` detail ${row.detail}` : ""}${row.size ? ` size ${row.size.join("x")}` : ""}`
      : `bakeVegetation ${row.preset} seed ${row.seed}`,
    triangles: bake.triangles,
    min: bake.bounds.min.map((v) => Math.round(v * 100) / 100),
    max: bake.bounds.max.map((v) => Math.round(v * 100) / 100),
    ...(bake.scan ? { scan: bake.scan } : {}),
    ...(bake.leafScan ? { leaf_scan: bake.leafScan } : {}),
  };
}

// The generator embeds each texture in its GLB. Godot would then extract a
// copy beside the GLB on every fresh import, uncompressed and untracked, so
// each texture is written out once as a webp of its own (pieces that share a
// texture share the file, named for the first piece that uses it) and the
// GLB points at it by uri. Godot then loads the committed, VRAM compressed
// texture and extracts nothing.
const textures = new Map(); // content hash -> file name
const normals = new Set(); // file names used as normal maps

async function externalize(id, glbPath) {
  const glb = await readFile(glbPath);
  const jsonLength = glb.readUInt32LE(12);
  const json = JSON.parse(glb.subarray(20, 20 + jsonLength).toString("utf8"));
  const binStart = 20 + jsonLength + 8;
  const bin = glb.subarray(binStart, binStart + glb.readUInt32LE(20 + jsonLength));
  const view = (i) => {
    const v = json.bufferViews[i];
    return bin.subarray(v.byteOffset ?? 0, (v.byteOffset ?? 0) + v.byteLength);
  };
  // What each image is for, from the materials that sample it.
  const roles = new Map();
  const source = (t) => json.textures[t].extensions?.EXT_texture_webp?.source ?? json.textures[t].source;
  for (const m of json.materials ?? []) {
    const part = m.name === "bark" ? "bark" : "leaf";
    const color = m.pbrMetallicRoughness?.baseColorTexture?.index;
    if (color !== undefined) roles.set(source(color), `${part}_color`);
    if (m.normalTexture) roles.set(source(m.normalTexture.index), `${part}_normal`);
  }
  const dropped = new Set();
  for (const [i, image] of (json.images ?? []).entries()) {
    if (image.bufferView === undefined) continue;
    const bytes = view(image.bufferView);
    const hash = createHash("sha256").update(bytes).digest("hex");
    let name = textures.get(hash);
    if (!name) {
      name = `${id}_${roles.get(i) ?? `image${i}`}.webp`;
      textures.set(hash, name);
      await writeFile(join(OUT, name), bytes);
    }
    if (roles.get(i)?.endsWith("normal")) normals.add(name);
    dropped.add(image.bufferView);
    json.images[i] = { uri: name, mimeType: image.mimeType };
  }
  // Repack the binary chunk without the image bytes.
  const index = new Map();
  const views = [];
  const parts = [];
  let offset = 0;
  for (const [i, v] of json.bufferViews.entries()) {
    if (dropped.has(i)) continue;
    index.set(i, views.length);
    const bytes = view(i);
    const pad = (4 - (offset % 4)) % 4;
    if (pad) parts.push(Buffer.alloc(pad));
    offset += pad;
    views.push({ ...v, byteOffset: offset });
    parts.push(bytes);
    offset += bytes.length;
  }
  for (const a of json.accessors ?? []) {
    if (a.bufferView !== undefined) a.bufferView = index.get(a.bufferView);
    if (a.sparse) {
      a.sparse.indices.bufferView = index.get(a.sparse.indices.bufferView);
      a.sparse.values.bufferView = index.get(a.sparse.values.bufferView);
    }
  }
  json.bufferViews = views;
  const binOut = Buffer.concat([...parts, Buffer.alloc((4 - (offset % 4)) % 4)]);
  json.buffers[0].byteLength = offset;
  let text = Buffer.from(JSON.stringify(json), "utf8");
  text = Buffer.concat([text, Buffer.alloc((4 - (text.length % 4)) % 4, 0x20)]);
  const header = Buffer.alloc(12);
  header.writeUInt32LE(0x46546c67, 0);
  header.writeUInt32LE(2, 4);
  header.writeUInt32LE(12 + 8 + text.length + 8 + binOut.length, 8);
  const chunk = (length, type) => {
    const c = Buffer.alloc(8);
    c.writeUInt32LE(length, 0);
    c.writeUInt32LE(type, 4);
    return c;
  };
  await writeFile(join(OUT, `${id}.glb`), Buffer.concat([header, chunk(text.length, 0x4e4f534a), text, chunk(binOut.length, 0x004e4942), binOut]));
}

for (const row of VEGETATION) {
  const [bake] = await bakeVegetation({ preset: row.preset, seed: row.seed, lods: [0], out: work });
  await externalize(row.id, bake.path);
  record({ ...row, kind: row.preset === "log" || row.preset === "stump" ? "debris" : bake.triangles > 5000 ? "tree" : "cover" }, bake);
}
for (const row of ROCKS) {
  const { id, kind, ...options } = row;
  const [bake] = await bakeRock({ ...options, lods: [0], detail: row.detail ?? ROCK_DETAIL, out: work });
  await rename(bake.path, join(OUT, `${row.id}.glb`));
  record(row, bake);
  // Every rock samples the same two scans (detail: albedo multiplier and
  // roughness in alpha; normal: tangent normal and height in alpha), taken
  // from the first rock; every row asks for the granite scans.
  if (!kit.rock) {
    kit.rock = { texture: bake.rock.texture, metres_per_repeat: bake.rock.tile, detail: "rock_detail.webp", normal: "rock_normal.webp" };
    await rename(bake.rock.detail, join(OUT, "rock_detail.webp"));
    await rename(bake.rock.normal, join(OUT, "rock_normal.webp"));
    normals.add("rock_normal.webp");
  } else {
    if (bake.rock.texture !== kit.rock.texture) throw new Error(`${row.id}: ${bake.rock.texture} scans, the kit shares ${kit.rock.texture}`);
    await rm(bake.rock.detail);
    await rm(bake.rock.normal);
  }
}
for (const name of await readdir(work)) if (name.endsWith(".glb")) await rm(join(work, name));
const left = await readdir(work);
await rm(work, { recursive: true, force: true });
if (left.length) console.log("NATURE unused bake files:", left.join(" "));
await writeFile(join(OUT, "kit.json"), JSON.stringify(kit, null, 2) + "\n");

// Godot .import files, written here so that a fresh checkout imports the kit
// with mipmaps and VRAM compression from the start (normal maps as RGTC, two
// channels; shaders rebuild z) and nothing is left for the editor to invent.
// The uid comes from the path, so a bake writes the same files again.
const UID = "abcdefghijklmnopqrstuvwxy012345678";
function uid(path) {
  let id = createHash("sha256").update(`sanbit nature ${path}`).digest().readBigUInt64BE(0) & 0x7fffffffffffffffn;
  let text = "";
  do {
    text = UID[Number(id % 34n)] + text;
    id /= 34n;
  } while (id);
  return `uid://${text}`;
}
const RES = "res://assets/photoreal/nature/";
const imported = (name) => `res://.godot/imported/${name}-${createHash("md5").update(RES + name).digest("hex")}`;
function textureImport(name) {
  const base = imported(name);
  return `[remap]

importer="texture"
type="CompressedTexture2D"
uid="${uid(RES + name)}"
path.s3tc="${base}.s3tc.ctex"
path.etc2="${base}.etc2.ctex"
metadata={
"imported_formats": ["s3tc_bptc", "etc2_astc"],
"vram_texture": true
}

[deps]

source_file="${RES + name}"
dest_files=["${base}.s3tc.ctex", "${base}.etc2.ctex"]

[params]

compress/mode=2
compress/high_quality=false
compress/lossy_quality=0.7
compress/uastc_level=0
compress/rdo_quality_loss=0.0
compress/hdr_compression=1
compress/normal_map=${normals.has(name) ? 1 : 0}
compress/channel_pack=0
mipmaps/generate=true
mipmaps/limit=-1
roughness/mode=0
roughness/src_normal=""
process/channel_remap/red=0
process/channel_remap/green=1
process/channel_remap/blue=2
process/channel_remap/alpha=3
process/fix_alpha_border=true
process/premult_alpha=false
process/normal_map_invert_y=false
process/hdr_as_srgb=false
process/hdr_clamp_exposure=false
process/size_limit=0
detect_3d/compress_to=1
`;
}
function sceneImport(name) {
  const base = imported(name);
  return `[remap]

importer="scene"
importer_version=1
type="PackedScene"
uid="${uid(RES + name)}"
path="${base}.scn"

[deps]

source_file="${RES + name}"
dest_files=["${base}.scn"]

[params]

nodes/root_type=""
nodes/root_name=""
nodes/root_script=null
nodes/apply_root_scale=true
nodes/root_scale=1.0
nodes/import_as_skeleton_bones=false
nodes/use_name_suffixes=true
nodes/use_node_type_suffixes=true
meshes/ensure_tangents=true
meshes/generate_lods=true
meshes/create_shadow_meshes=true
meshes/light_baking=1
meshes/lightmap_texel_size=0.2
meshes/force_disable_compression=false
skins/use_named_skins=true
animation/import=true
animation/fps=30
animation/trimming=false
animation/remove_immutable_tracks=true
animation/import_rest_as_RESET=false
import_script/path=""
materials/extract=0
materials/extract_format=0
materials/extract_path=""
_subresources={}
gltf/naming_version=2
gltf/embedded_image_handling=1
`;
}
for (const name of (await readdir(OUT)).sort()) {
  if (name.endsWith(".webp")) await writeFile(join(OUT, `${name}.import`), textureImport(name));
  else if (name.endsWith(".glb")) await writeFile(join(OUT, `${name}.import`), sceneImport(name));
}
for (const [id, p] of Object.entries(kit.pieces))
  console.log("NATURE", id.padEnd(13), p.kind.padEnd(6), String(p.triangles).padStart(6), "tris", `${(p.max[1] - p.min[1]).toFixed(1)} m tall`);
