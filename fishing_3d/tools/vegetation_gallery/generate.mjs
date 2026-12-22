// Grow every candidate in plants.json with TreeGen (ProcThreeTree) and save
// one GLB per plant and Branch Cards mode. Runs in CI only (see README.md):
//   node generate.mjs --treegen <ProcThreeTree checkout after npm ci> --out <dir>
// TreeGen's GLB export needs a browser canvas, so the plants are grown in
// headless Chrome (CHROME, default google-chrome) on a page this script
// serves on 127.0.0.1; the page posts each GLB back here. Fails when the
// checkout is not the pinned commit, a species is missing, or any glTF
// material is alpha blended (the leaves must stay alphaMode MASK).
import { createHash } from 'node:crypto'
import { spawn, execFileSync } from 'node:child_process'
import { mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs'
import { createServer } from 'node:http'
import { createRequire } from 'node:module'
import { tmpdir } from 'node:os'
import { dirname, join, resolve } from 'node:path'
import { fileURLToPath } from 'node:url'

const here = dirname(fileURLToPath(import.meta.url))
const arg = (name) => {
  const i = process.argv.indexOf(name)
  if (i < 0 || !process.argv[i + 1]) throw Error(`Pass ${name} <path>`)
  return resolve(process.argv[i + 1])
}
const treegen = arg('--treegen')
const out = arg('--out')
const spec = JSON.parse(readFileSync(join(here, 'plants.json'), 'utf8'))

const commit = execFileSync('git', ['-C', treegen, 'rev-parse', 'HEAD'], { encoding: 'utf8' }).trim()
if (commit !== spec.treegen.commit) throw Error(`TreeGen checkout is ${commit}, plants.json pins ${spec.treegen.commit}`)
const version = JSON.parse(readFileSync(join(treegen, 'package.json'), 'utf8')).version
if (version !== spec.treegen.version) throw Error(`TreeGen package.json says ${version}, plants.json says ${spec.treegen.version}`)
const threeVersion = JSON.parse(readFileSync(join(treegen, 'node_modules/three/package.json'), 'utf8')).version
console.log(`TREEGEN ${version} ${commit} three ${threeVersion}`)

const jobs = []
for (const plant of spec.plants)
  for (const card of plant.cards)
    jobs.push({ file: `${plant.id}_${card}`, id: plant.id, species: plant.species, seed: plant.seed, card, detail: plant.detail ?? null })

const { build } = createRequire(join(treegen, 'package.json'))('esbuild')
const bundle = (
  await build({
    entryPoints: [join(here, 'page.js')],
    bundle: true,
    write: false,
    format: 'iife',
    alias: { treegen: treegen },
    nodePaths: [join(treegen, 'node_modules')],
    define: { 'process.env.THUMBS': '""', 'process.env.EXPORT_SHARD': '"1/1"' },
    logLevel: 'warning',
  })
).outputFiles[0].text

mkdirSync(join(out, 'glb'), { recursive: true })
const metas = new Map()
const glbs = new Map()
let finish
const finished = new Promise((r) => (finish = r))

// Keep only safe job file names as paths.
const jobName = (url, prefix) => {
  const name = decodeURIComponent(url.slice(prefix.length))
  return jobs.some((j) => j.file === name) ? name : null
}
const server = createServer(async (req, res) => {
  if (req.method === 'POST') {
    const parts = []
    for await (const part of req) parts.push(part)
    const body = Buffer.concat(parts)
    if (req.url.startsWith('/glb/') && jobName(req.url, '/glb/')) {
      const name = jobName(req.url, '/glb/')
      writeFileSync(join(out, 'glb', name + '.glb'), body)
      glbs.set(name, body)
    } else if (req.url.startsWith('/meta/') && jobName(req.url, '/meta/')) {
      metas.set(jobName(req.url, '/meta/'), JSON.parse(body.toString()))
    } else if (req.url === '/progress') console.log('  ' + body.toString())
    else if (req.url === '/result') finish(body.toString())
    else return res.writeHead(404).end()
    return res.end('ok')
  }
  if (req.url === '/jobs.json') {
    res.setHeader('Content-Type', 'application/json')
    return res.end(JSON.stringify(jobs))
  }
  if (req.url === '/page.js') {
    res.setHeader('Content-Type', 'text/javascript')
    return res.end(bundle)
  }
  if (req.url === '/') {
    res.setHeader('Content-Type', 'text/html; charset=utf-8')
    return res.end(`<!doctype html><meta charset="utf-8"><script>
 const fail=e=>fetch('/result',{method:'POST',body:'FAIL '+e})
 onerror=(msg,url,line,col,error)=>fail(msg+' '+(error&&error.stack))
 onunhandledrejection=e=>fail((e.reason&&e.reason.stack)||e.reason)
 </script><script defer src="/page.js"></script>`)
  }
  res.writeHead(404).end()
})
await new Promise((r) => server.listen(0, '127.0.0.1', r))

const profile = mkdtempSync(join(tmpdir(), 'veg-chrome-'))
const chrome = spawn(
  process.env.CHROME || 'google-chrome',
  [
    '--headless=new',
    '--no-sandbox',
    '--window-size=800,600',
    '--disable-dev-shm-usage',
    '--enable-unsafe-swiftshader',
    '--use-angle=swiftshader',
    '--no-first-run',
    '--disable-sync',
    '--disable-extensions',
    '--disable-background-networking',
    '--disable-component-update',
    '--disable-default-apps',
    '--user-data-dir=' + profile,
    `http://127.0.0.1:${server.address().port}/`,
  ],
  { stdio: ['ignore', 'ignore', 'pipe'] },
)
let stderr = ''
chrome.stderr.on('data', (s) => (stderr = (stderr + s).slice(-3000)))
chrome.on('close', (code) => finish(`FAIL Chrome exited (${code})`))
const limit = setTimeout(() => finish('FAIL Timed out after 30 minutes'), 30 * 60 * 1000)
const result = await finished
clearTimeout(limit)
chrome.removeAllListeners('close')
const closed = new Promise((r) => (chrome.exitCode !== null ? r() : chrome.once('close', r)))
chrome.kill()
await Promise.race([closed, new Promise((r) => setTimeout(r, 10000))])
server.close()
server.closeAllConnections()
// Chrome's helpers may still be writing the throwaway profile; leaving it is harmless.
try {
  rmSync(profile, { recursive: true, force: true, maxRetries: 5, retryDelay: 500 })
} catch (e) {
  console.log('  (Chrome profile left in ' + profile + ': ' + e.code + ')')
}
if (!result.startsWith('PASS')) {
  console.error(stderr)
  throw Error(result)
}

// The glTF JSON chunk of a GLB.
function gltfJson(data) {
  if (data.readUInt32LE(0) !== 0x46546c67) throw Error('Not a GLB')
  const length = data.readUInt32LE(12)
  if (data.readUInt32LE(16) !== 0x4e4f534a) throw Error('First GLB chunk is not JSON')
  return JSON.parse(data.subarray(20, 20 + length).toString('utf8'))
}

const rows = []
let blended = 0
for (const job of jobs) {
  const plant = spec.plants.find((p) => p.id === job.id)
  const meta = metas.get(job.file)
  if (!meta) throw Error('No result for ' + job.file)
  if (meta.skipped) {
    console.log(`VEG_SKIP ${job.file} ${meta.skipped}`)
    continue
  }
  // fishing_3d/AGENTS.md: no crossed-plane picture plants in the game.
  if (meta.billboard) throw Error(`${job.file} came out as crossed picture planes (${meta.triangles} triangles); give it "detail": "closeup" in plants.json`)
  const data = glbs.get(job.file)
  if (!data) throw Error('No GLB for ' + job.file)
  const gltf = gltfJson(data)
  const materials = (gltf.materials ?? []).map((m) => ({
    name: m.name ?? '',
    alphaMode: m.alphaMode ?? 'OPAQUE',
    alphaCutoff: m.alphaMode === 'MASK' ? (m.alphaCutoff ?? 0.5) : null,
    doubleSided: m.doubleSided === true,
  }))
  const leaves = materials.filter((m) => /leaf/i.test(m.name))
  for (const m of materials)
    if (m.alphaMode === 'BLEND') {
      console.error(`VEG_BLEND ${job.file} material "${m.name}" is alphaMode BLEND`)
      blended++
    }
  const leafAlpha = leaves.length ? [...new Set(leaves.map((m) => m.alphaMode))].join('+') : 'no leaf material'
  rows.push({
    file: job.file + '.glb',
    id: plant.id,
    ko: plant.ko,
    en: plant.en,
    species: plant.species,
    botanical: plant.botanical,
    places: plant.places,
    places_ko: plant.places.map((p) => spec.places[p]),
    note: plant.note ?? '',
    treegen_version: version,
    treegen_commit: commit,
    three_version: threeVersion,
    preset: plant.species,
    detail: meta.detail,
    billboard: meta.billboard,
    asset: meta.asset,
    seed: meta.seed,
    card_mode: meta.card_mode,
    triangles: meta.triangles,
    vertices: meta.vertices,
    materials: meta.materials,
    gltf_materials: materials,
    leaf_alpha_gltf: leafAlpha,
    native_leaf_opacity: meta.native_leaf_opacity,
    size_m: meta.size_m,
    glb_bytes: data.length,
    glb_sha256: createHash('sha256').update(data).digest('hex'),
    generate_seconds: meta.seconds,
  })
  console.log(
    `VEG_GLB ${job.file} tris=${meta.triangles} verts=${meta.vertices} mats=${meta.materials} card=${meta.card_mode} seed=${meta.seed} leaf=${leafAlpha} bytes=${data.length}`,
  )
}
writeFileSync(join(out, 'treegen_meta.json'), JSON.stringify({ treegen: { ...spec.treegen, three: threeVersion }, places: spec.places, plants: rows }, null, 2))
if (blended) throw Error(`${blended} glTF material(s) are alpha blended`)
if (rows.length < 12) throw Error(`Only ${rows.length} plants exported`)
console.log(`VEG_GENERATE ${rows.length} GLBs OK`)
