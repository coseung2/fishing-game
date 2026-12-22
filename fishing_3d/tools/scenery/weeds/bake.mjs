// Weeds and moss for the foot of walls, posts, trunks and boulders, modelled
// leaf by leaf by WeedsJS (MIT, Max Liebscher) and written as plain GLBs.
//
//   npm ci --ignore-scripts && npm run bake          (from this folder)
//
// Each file holds <n>_l0 (close) and <n>_l1. Vertex colour is the plant's own
// linear pigment; its alpha is how much light a leaf lets through. Same
// version, same seed, same bytes.
import { writeFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import * as THREE from 'three'
import { getPlantData, createSurfaceField, getSurfaceData } from 'weedsjs/geometry'

const OUT = process.argv[2] ?? fileURLToPath(new URL('../../../assets/photoreal/understory/', import.meta.url))
let seed = 20261222
const rnd = () => { seed = (seed * 1664525 + 1013904223) >>> 0; return seed / 4294967296 }
const span = (a, b) => a + (b - a) * rnd()

// file: [[species, plants in a clump, its radius, size from, to, maturity from, to], ...]
const CLUMPS = {
  plantain: [['plantain', 4, .17, .8, 1.5, .35, .95]],
  clover: [['whiteClover', 13, .27, .75, 1.35, .3, .7]],
  dandelion: [['dandelion', 2, .1, .9, 1.6, .25, .45], ['whiteClover', 4, .2, .7, 1.1, .3, .5]],
  sorrel: [['sorrel', 2, .1, .45, .8, .3, .8], ['plantain', 1, .15, .8, 1.2, .4, .8]],
  nettle: [['nettle', 5, .22, .35, .62, .4, .9]],
  sedge: [['sedge', 2, .09, .55, .95, .5, .95]],
  stems: [['dryStems', 4, .14, .45, .85, .6, 1]],
  // Under the lake: ribbon leaves (standing in for Vallisneria) and a bushy weed.
  ribbon: [['turtleGrass', 6, .2, 1.1, 2.1, .6, 1]],
  bushy: [['coralWeed', 9, .17, 1.3, 2.4, .6, 1]],
}

function join(parts) {
  const nv = parts.reduce((n, p) => n + p.position.length / 3, 0), ni = parts.reduce((n, p) => n + p.index.length, 0)
  const out = { position: new Float32Array(nv * 3), normal: new Float32Array(nv * 3), color: new Float32Array(nv * 4), index: new Uint32Array(ni) }
  let v = 0, i = 0
  for (const p of parts) {
    out.position.set(p.position, v * 3); out.normal.set(p.normal, v * 3); out.color.set(p.color, v * 4)
    for (let k = 0; k < p.index.length; k++) out.index[i + k] = p.index[k] + v
    v += p.position.length / 3; i += p.index.length
  }
  return out
}

function moved(position, normal, colour, alpha, index, m) {
  const n3 = new THREE.Matrix3().getNormalMatrix(m), a = new THREE.Vector3(), n = position.length / 3
  const out = { position: new Float32Array(n * 3), normal: new Float32Array(n * 3), color: new Float32Array(n * 4), index }
  for (let k = 0; k < n; k++) {
    a.fromArray(position, k * 3).applyMatrix4(m).toArray(out.position, k * 3)
    a.fromArray(normal, k * 3).applyMatrix3(n3).normalize().toArray(out.normal, k * 3)
    out.color.set([colour[k * 3], colour[k * 3 + 1], colour[k * 3 + 2], alpha ? alpha[k] : 0], k * 4)
  }
  return out
}

function clump(rows, lod, plan) {
  const parts = []
  for (const p of plan) {
    const d = getPlantData(p.species, { lod, variant: p.variant, maturity: p.maturity })
    parts.push(moved(d.attributes.position, d.attributes.normal, d.attributes.color, d.attributes.transmission, d.index, p.at))
  }
  return join(parts)
}

// A cushion of moss: WeedsJS grows it over a low, lumpy mound.
function cushion(n, lod) {
  const g = new THREE.SphereGeometry(.2, 26, 9, 0, Math.PI * 2, 0, Math.PI * .5), p = g.attributes.position
  for (let i = 0; i < p.count; i++) {
    const x = p.getX(i), z = p.getZ(i), a = Math.atan2(z, x)
    const out = 1 + .22 * Math.sin(a * 3 + n) + .12 * Math.sin(a * 5 + n * 2.3)
    p.setXYZ(i, x * out, p.getY(i) * (.13 + .05 * Math.sin(x * 23 + n) * Math.cos(z * 19)), z * out * (.7 + .1 * n))
  }
  g.computeVertexNormals()
  const f = createSurfaceField({ geometry: g, seed: 713 + n, species: ['cushionMoss', 'featherMoss', 'cushionMoss'][n], coverage: .95, spacing: .03, wetness: .7, shade: .7 })
  const d = getSurfaceData(f, { lod: lod === 'near' ? 'near' : 'mid', maxTufts: lod === 'near' ? 110 : 0 })
  const live = i => d.attributes.layer[i * 4] > .2, index = []
  for (let k = 0; k < d.index.length; k += 3) if (live(d.index[k]) || live(d.index[k + 1]) || live(d.index[k + 2])) index.push(d.index[k], d.index[k + 1], d.index[k + 2])
  const parts = [moved(d.attributes.position, d.attributes.normal, d.attributes.color, null, index, new THREE.Matrix4())]
  for (const t of d.tufts) for (let k = 0; k < t.count; k++) {
    const a = t.template.attributes ?? t.template, c = a.color ?? null, count = a.position.length / 3
    const pigment = new Float32Array(count * 3)
    for (let i = 0; i < count * 3; i++) pigment[i] = (c ? c[i] : 1) * t.color[k * 3 + i % 3]
    parts.push(moved(a.position, a.normal, pigment, null, t.template.index, new THREE.Matrix4().fromArray(t.matrix, k * 16)))
  }
  return join(parts)
}

function glb(meshes) {
  const bins = [], views = [], accessors = [], json = { asset: { version: '2.0', generator: 'sanbit weeds bake' }, scene: 0, scenes: [{ nodes: [] }], nodes: [], meshes: [], materials: [{ name: 'weed', doubleSided: true }] }
  let at = 0
  const push = (array, target, componentType, type, extra = {}) => {
    const b = Buffer.from(array.buffer, array.byteOffset, array.byteLength), pad = (4 - b.length % 4) % 4
    views.push({ buffer: 0, byteOffset: at, byteLength: b.length, target }); bins.push(b, Buffer.alloc(pad)); at += b.length + pad
    const per = { SCALAR: 1, VEC3: 3, VEC4: 4 }[type]
    accessors.push({ bufferView: views.length - 1, componentType, count: array.length / per, type, ...extra }); return accessors.length - 1
  }
  for (const [name, m] of meshes) {
    const lo = [1e9, 1e9, 1e9], hi = [-1e9, -1e9, -1e9]
    m.position.forEach((v, i) => { lo[i % 3] = Math.min(lo[i % 3], v); hi[i % 3] = Math.max(hi[i % 3], v) })
    const colour = new Uint8Array(m.color.length); m.color.forEach((v, i) => { colour[i] = Math.round(Math.min(1, Math.max(0, v)) * 255) })
    json.meshes.push({ name, primitives: [{ material: 0, attributes: { POSITION: push(m.position, 34962, 5126, 'VEC3', { min: lo, max: hi }), NORMAL: push(m.normal, 34962, 5126, 'VEC3'), COLOR_0: push(colour, 34962, 5121, 'VEC4', { normalized: true }) }, indices: push(m.index, 34963, 5125, 'SCALAR') }] })
    json.nodes.push({ name, mesh: json.meshes.length - 1 }); json.scenes[0].nodes.push(json.nodes.length - 1)
  }
  json.accessors = accessors; json.bufferViews = views; json.buffers = [{ byteLength: at }]
  let text = Buffer.from(JSON.stringify(json)); text = Buffer.concat([text, Buffer.alloc((4 - text.length % 4) % 4, 32)])
  const head = Buffer.alloc(12), a = Buffer.alloc(8), b = Buffer.alloc(8)
  head.writeUInt32LE(0x46546C67, 0); head.writeUInt32LE(2, 4); head.writeUInt32LE(28 + text.length + at, 8)
  a.writeUInt32LE(text.length, 0); a.writeUInt32LE(0x4E4F534A, 4); b.writeUInt32LE(at, 0); b.writeUInt32LE(0x004E4942, 4)
  return Buffer.concat([head, a, text, b, ...bins])
}

for (const [name, rows] of Object.entries(CLUMPS)) {
  const meshes = []
  for (let n = 0; n < 3; n++) {
    const plan = []
    for (const [species, count, radius, s0, s1, m0, m1] of rows) for (let k = 0; k < count; k++) {
      const a = rnd() * Math.PI * 2, r = Math.sqrt(rnd()) * radius, s = span(s0, s1)
      const at = new THREE.Matrix4().compose(new THREE.Vector3(Math.cos(a) * r, 0, Math.sin(a) * r), new THREE.Quaternion().setFromEuler(new THREE.Euler(span(-.14, .14), rnd() * Math.PI * 2, span(-.14, .14))), new THREE.Vector3(s, s, s))
      plan.push({ species, variant: k % 3, maturity: span(m0, m1), at })
    }
    meshes.push([`${n}_l0`, clump(rows, 'mid', plan)], [`${n}_l1`, clump(rows, 'far', plan)])
  }
  const b = glb(meshes); writeFileSync(OUT + `/weed_${name}.glb`, b)
  console.log('WEED', name, b.length, meshes.map(([, m]) => m.index.length / 3).join(' '))
}
const moss = []
for (let n = 0; n < 3; n++) moss.push([`${n}_l0`, cushion(n, 'near')], [`${n}_l1`, cushion(n, 'mid')])
const b = glb(moss); writeFileSync(OUT + '/weed_moss.glb', b)
console.log('WEED moss', b.length, moss.map(([, m]) => m.index.length / 3).join(' '))
