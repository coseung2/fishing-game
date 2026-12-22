// Runs inside headless Chrome, bundled by generate.mjs with TreeGen's own
// esbuild. "treegen/..." is an alias for the pinned ProcThreeTree checkout.
// For each job it grows one plant, exports TreeGen's standalone glTF group as
// a binary GLB and posts it, with its numbers, back to generate.mjs.
import * as T from 'three'
import { GLTFExporter } from 'three/addons/exporters/GLTFExporter.js'
import { createTree, rules } from 'treegen/src/index.js'
import { standaloneGroup } from 'treegen/editor/export.js'
import { setLeafOpacity } from 'treegen/src/leaf-opacity.js'
import { isPatchMesh } from 'treegen/src/plants/catalog.js'

const say = (text) => fetch('/progress', { method: 'POST', body: text })

function leafMaterials(group) {
  const found = []
  group.traverse((mesh) => {
    if (!mesh.isMesh) return
    for (const material of [mesh.material].flat()) if (/leaf/i.test(material.name)) found.push(material)
  })
  return found
}

function counts(group) {
  let triangles = 0
  let vertices = 0
  const materials = new Set()
  group.traverse((mesh) => {
    if (!mesh.isMesh) return
    const g = mesh.geometry
    triangles += (g.index ? g.index.count : g.attributes.position.count) / 3
    vertices += g.attributes.position.count
    for (const material of [mesh.material].flat()) materials.add(material)
  })
  return { triangles, vertices, materials: materials.size }
}

async function one(job) {
  // The species' own leaf opacity before this export forces the cutout.
  const native = rules({ species: job.species })
  const input = { species: job.species, seed: job.seed, branchCards: job.card, leafOpacity: 1 }
  // Grasses and flowers are crossed picture planes at 'balanced' detail and a
  // real 3D patch mesh at 'closeup'; plants.json asks for closeup there.
  if (job.detail) input.detail = job.detail
  const tree = createTree(input)
  try {
    if (tree.recipe.species !== job.species)
      throw Error(`TreeGen has no "${job.species}" (it fell back to ${tree.recipe.species})`)
    const leaf = tree.children.find((m) => m.name === 'leaf')
    const built = leaf?.geometry?.userData?.branchCards ?? 'off'
    const meta = {
      job: job.file,
      species: job.species,
      requested_card: job.card,
      card_mode: built,
      recipe_branch_cards: tree.recipe.branchCards ?? null,
      seed: tree.recipe.seed ?? null,
      detail: tree.recipe.detail ?? null,
      asset: tree.recipe.asset ?? 'tree',
      native_leaf_opacity: native.leafOpacity ?? null,
      // Whole plant drawn as a few crossed textured planes (a billboard).
      billboard: Boolean(tree.recipe.planes) && !tree.recipe.asset && !isPatchMesh(tree.recipe),
      generated_triangles: tree.stats.triangles,
    }
    if (job.card !== 'off' && built !== job.card) {
      meta.skipped = `Branch Cards "${job.card}" does not apply to this species (built: ${built})`
      return meta
    }
    const group = standaloneGroup(tree, null)
    // TreeGen's "cutout" export: leaves are alpha tested (glTF alphaMode MASK).
    for (const material of leafMaterials(group)) setLeafOpacity(material, 1)
    Object.assign(meta, counts(group))
    const box = new T.Box3().setFromObject(group)
    const size = box.getSize(new T.Vector3())
    meta.size_m = [size.x, size.y, size.z].map((v) => Math.round(v * 1000) / 1000)
    const glb = await new GLTFExporter().parseAsync(group, { binary: true, includeCustomExtensions: true })
    const sent = await fetch('/glb/' + job.file, { method: 'POST', body: glb })
    if (!sent.ok) throw Error('The runner refused ' + job.file)
    group.traverse((mesh) => {
      if (!mesh.isMesh) return
      for (const material of [mesh.material].flat()) {
        for (const value of Object.values(material)) if (value?.isTexture) value.dispose()
        material.dispose()
      }
    })
    return meta
  } finally {
    tree.dispose()
  }
}

async function run() {
  const jobs = await (await fetch('/jobs.json')).json()
  const results = []
  for (const job of jobs) {
    const started = performance.now()
    const meta = await one(job)
    meta.seconds = Math.round((performance.now() - started) / 100) / 10
    await fetch('/meta/' + job.file, { method: 'POST', body: JSON.stringify(meta) })
    await say(`${job.file}: ${meta.skipped ?? meta.triangles + ' triangles'} (${meta.seconds} s)`)
    results.push(meta)
  }
  await fetch('/result', { method: 'POST', body: 'PASS ' + results.length })
}
run().catch((e) => fetch('/result', { method: 'POST', body: 'FAIL ' + (e?.stack || e) }))
