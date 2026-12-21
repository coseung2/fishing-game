/** Read only the version-locked upstream ThreeNative/Arbor skeleton.
 * Usage: node extract_sanbit_arbor_guides.mjs <0.1.28/dist/index.js> <guides.json>
 * No fetching, assets, dependency runtime, or vendor JS copy. Source Arbor is
 * by João Paulo Furtado, MIT, see the pinned package's LICENSES/Arbor-MIT.txt.
 */
import { createHash } from "node:crypto";
import { readFile, writeFile } from "node:fs/promises";
import { runInNewContext } from "node:vm";

const [bundlePath, output] = process.argv.slice(2);
if (!bundlePath || !output) throw Error("Usage: node extract_sanbit_arbor_guides.mjs <pinned-dist/index.js> <guides.json>");
const bundle = await readFile(bundlePath);
const hash = bytes => createHash("sha256").update(bytes).digest("hex");
const sha = hash(bundle);
if (sha !== "3ca652f2c3753d5a531a759a95b7988a50c84ddc909a9a55067c289aa25c3fab") {
  throw Error("Require exact ThreeNative procedural-environment 0.1.28 dist/index.js");
}
const js = bundle.toString("utf8");
const start = js.indexOf("var Arbor = (() => {");
const end = js.indexOf("var arbor_default = Arbor;", start);
if (start < 0 || end < 0) throw Error("Pinned Arbor module not found");
const raw = runInNewContext(js.slice(start, end) + `
  const sk = Arbor.grow("scotspine", {seed: 1});
  const m = Arbor.mesh(sk, {lod: 0});
  const glyphs = [];
  for (let i = 0; i < sk.leaves.length; i += 15) {
    const leaf = sk.leaves.slice(i, i + 15);
    glyphs.push({root:leaf.slice(0,3), aim:leaf.slice(3,6), cross_axis:leaf.slice(6,9), length:leaf[9], layer:leaf[14]});
  }
  ({
    version: Arbor.VERSION, height: sk.height, preset_id: sk.preset.id, seed: sk.seed,
    levels: sk.preset.levels, foliage: sk.preset.leaves, glyphs,
    branches: sk.branches.map(b => ({parent:b.parent, level:b.lvl, points:[...b.pts], radii:[...b.rr]})),
    bark_positions: m.bark.position, bark_indices: m.bark.index,
    original_leaf_positions: m.leaves.position, original_leaf_indices: m.leaves.index,
  });
`, undefined, {timeout:3000, contextCodeGeneration:{strings:false, wasm:false}});
const summary = {package_version:"0.1.28", bundle_sha256:sha, arbor_version:raw.version,
  source_preset_id:raw.preset_id, seed:raw.seed, height:raw.height,
  bark_positions_sha256:hash(Buffer.from(raw.bark_positions.buffer)),
  bark_indices_sha256:hash(Buffer.from(Uint32Array.from(raw.bark_indices).buffer)),
  original_leaf_positions_sha256:hash(Buffer.from(raw.original_leaf_positions.buffer)),
  original_leaf_indices_sha256:hash(Buffer.from(Uint32Array.from(raw.original_leaf_indices).buffer)),
  bark_positions:raw.bark_positions.length/3, bark_triangles:raw.bark_indices.length/3,
  original_leaf_triangles:raw.original_leaf_indices.length/3,
  branch_count:raw.branches.length, direct_spray_guide_count:raw.glyphs.length
};
await writeFile(output, JSON.stringify({summary, levels:raw.levels, foliage:raw.foliage,
  branches:raw.branches, glyphs:raw.glyphs}) + "\n");
console.log(JSON.stringify(summary,null,2));
