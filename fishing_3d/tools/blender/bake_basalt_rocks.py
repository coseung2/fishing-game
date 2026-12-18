"""Bake porous black basalt boulders for Jeju's photoreal coast.

blender --background --factory-startup --python tools/blender/bake_basalt_rocks.py -- \
    <originals photoreal dir> <staging dir> [--only name ...]

Each rock is sculped in numpy from an icosphere: an ellipsoid pushed out with
low-frequency lumps, cut by random fracture planes (angular lava blocks),
flattened on top where it is a wave-cut bench and on its foot, then pitted
with two scales of stretched Voronoi vesicles (porous basalt gas holes) and a
fine weathered skin. A decimated low-poly copy (about 2k triangles for a
boulder, 160 for a wall stone) gets smart-projected UVs and the high-poly
detail is baked to 1024 (boulders) or 512 (wall stones) maps:

    <name>_diff.png   basalt albedo: dark charcoal scan detail, mottled patches,
                      dark pits, pale lichen on upward faces, a salt-bleached
                      band and a wet, glossy foot;
    <name>_nor.png    tangent-space normal map (OpenGL, +Y up);
    <name>_rough.png  roughness (wet foot glossy, dry rock rough);
    <name>_ao.png     ambient occlusion from the pits and hollows.

All meshes are saved into one basalt_boulders.glb (Y up, origin at the rock's
centre, foot about -0.34 m, footprint about one metre across) and the maps
stay next to it as WebP in assets/photoreal; tools/scenery/produce.py imports
them. Geometry is normalised to the size of RockKit.rock(), so the same
MultiMesh transforms place either.

Source scan: Poly Haven seaside_rock (CC0, 2K jpg in ~/Sanbit-originals).
Seeds and shapes are fixed in BOULDERS / STONES below, so re-running rebuilds
byte-comparable rocks.
"""
import math
import sys
import os
from pathlib import Path

import bpy
import numpy as np
from mathutils import Vector

# name, seed, half extents (x, y, z), lumps, freq, fracture planes, plane
# depth (0..1 how far a plane cuts into the rock), plane flatness, bench, pit
# strength, pore stretch, target triangles, texture size.
BOULDERS = [
    dict(name='boulder_0', seed=640, axes=(.55, .47, .52), lump=.13, lobes=4, freq=1.7, planes=4, cut=.88, flat=1.0, bench=.15, pits=1.05, stretch=(1.0, .72, 1.55), tris=1750, res=7),
    dict(name='boulder_1', seed=641, axes=(.54, .50, .50), lump=.12, lobes=5, freq=2.0, planes=6, cut=.92, flat=1.0, bench=.21, pits=1.2, stretch=(1.0, .8, 1.3), tris=1850, res=7),
    dict(name='boulder_2', seed=642, axes=(.62, .42, .54), lump=.10, lobes=4, freq=1.8, planes=5, cut=.88, flat=1.0, bench=.27, pits=1.0, stretch=(1.25, .7, 1.0), tris=1700, res=7),
    dict(name='boulder_3', seed=643, axes=(.53, .48, .55), lump=.15, lobes=5, freq=2.0, planes=7, cut=.95, flat=1.0, bench=.15, pits=1.3, stretch=(1.0, .75, 1.45), tris=1900, res=7),
    dict(name='boulder_4', seed=644, axes=(.52, .52, .48), lump=.14, lobes=5, freq=2.2, planes=8, cut=1.0, flat=1.0, bench=.21, pits=1.15, stretch=(1.1, .68, 1.4), tris=1900, res=7),
    dict(name='boulder_5', seed=645, axes=(.60, .45, .52), lump=.16, lobes=6, freq=1.7, planes=9, cut=1.02, flat=1.0, bench=.27, pits=1.4, stretch=(1.0, .7, 1.6), tris=1900, res=7),
]
STONES = [
    dict(name='stone_0', seed=901, axes=(.34, .27, .30), lump=.12, lobes=3, freq=2.6, planes=4, cut=.88, flat=1.0, bench=.06, pits=1.25, stretch=(1.0, .8, 1.4), tris=70, res=5),
    dict(name='stone_1', seed=902, axes=(.36, .24, .32), lump=.10, lobes=4, freq=2.8, planes=5, cut=.92, flat=1.0, bench=.12, pits=1.15, stretch=(1.2, .8, 1.0), tris=62, res=5),
]
WEBS = {'boulder_0', 'boulder_1', 'boulder_2', 'boulder_3', 'boulder_4', 'boulder_5', 'stone_0', 'stone_1'}


def log(*a):
    print('BASALT', *a, flush=True)


# --- numpy sculpting -------------------------------------------------------

def icosphere(subdiv):
    t = (1.0 + math.sqrt(5.0)) * 0.5
    v = np.array([[-1, t, 0], [1, t, 0], [-1, -t, 0], [1, -t, 0],
                  [0, -1, t], [0, 1, t], [0, -1, -t], [0, 1, -t],
                  [t, 0, -1], [t, 0, 1], [-t, 0, -1], [-t, 0, 1]], dtype=np.float64)
    v /= np.linalg.norm(v, axis=1, keepdims=True)
    f = np.array([[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11],
                  [1, 5, 9], [5, 11, 4], [11, 10, 2], [10, 7, 6], [7, 1, 8],
                  [3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9],
                  [4, 9, 5], [2, 4, 11], [6, 2, 10], [8, 6, 7], [9, 8, 1]], dtype=np.int64)
    for _ in range(subdiv):
        e = np.concatenate([f[:, [0, 1]], f[:, [1, 2]], f[:, [2, 0]]], axis=0)
        e = np.sort(e, axis=1)
        edges, inv = np.unique(e, axis=0, return_inverse=True)
        mid = v[edges[:, 0]] + v[edges[:, 1]]
        mid /= np.linalg.norm(mid, axis=1, keepdims=True)
        base = len(v)
        v = np.vstack([v, mid])
        a = f[:, 0]
        b = f[:, 1]
        c = f[:, 2]
        m0 = base + inv[0:len(f)]
        m1 = base + inv[len(f):2 * len(f)]
        m2 = base + inv[2 * len(f):]
        f = np.concatenate([
            np.stack([a, m0, m2], axis=1), np.stack([b, m1, m0], axis=1),
            np.stack([c, m2, m1], axis=1), np.stack([m0, m1, m2], axis=1)], axis=0)
    return v, f


def _hash(ix, iy, iz, seed):
    n = (ix * np.int64(374761393) + iy * np.int64(668265263) + iz * np.int64(2147483647)
         + np.int64(seed) * np.int64(1442695041)) & np.int64(0xFFFFFFFF)
    n = ((n ^ (n >> 13)) * np.int64(1274126177)) & np.int64(0xFFFFFFFF)
    n = (n ^ (n >> 16)) & np.int64(0xFFFFFFFF)
    return n.astype(np.float64) / 4294967295.0


def vnoise(p, seed):
    i = np.floor(p).astype(np.int64)
    f = p - i
    u = f * f * (3.0 - 2.0 * f)
    ix, iy, iz = i[:, 0], i[:, 1], i[:, 2]
    ux, uy, uz = u[:, 0], u[:, 1], u[:, 2]

    def h(dx, dy, dz):
        return _hash(ix + dx, iy + dy, iz + dz, seed)

    c00 = h(0, 0, 0) * (1 - ux) + h(1, 0, 0) * ux
    c10 = h(0, 1, 0) * (1 - ux) + h(1, 1, 0) * ux
    c01 = h(0, 0, 1) * (1 - ux) + h(1, 0, 1) * ux
    c11 = h(0, 1, 1) * (1 - ux) + h(1, 1, 1) * ux
    c0 = c00 * (1 - uy) + c10 * uy
    c1 = c01 * (1 - uy) + c11 * uy
    return c0 * (1 - uz) + c1 * uz


def fbm(p, seed, octaves=4, lac=2.03, gain=.5):
    s = np.zeros(len(p))
    a = .5
    q = p.copy()
    for k in range(octaves):
        s += a * vnoise(q, seed + k * 37)
        q = q * lac
        a *= gain
    return s


def voronoi(p, seed):
    """Distance (in cells) to the nearest hash-jittered feature point."""
    i = np.floor(p).astype(np.int64)
    f = p - i
    best = np.full(len(p), 9.0)
    fx = f[:, 0]; fy = f[:, 1]; fz = f[:, 2]
    for dx in (-1, 0, 1):
        for dy in (-1, 0, 1):
            for dz in (-1, 0, 1):
                cx = i[:, 0] + dx
                cy = i[:, 1] + dy
                cz = i[:, 2] + dz
                # Three hash fields per cell: jittered feature point.
                h0 = _hash(cx, cy, cz, seed)
                h1 = _hash(cx + 31, cy + 17, cz + 7, seed)
                h2 = _hash(cx + 5, cy + 53, cz + 29, seed)
                px = dx + h0 - fx
                py = dy + h1 - fy
                pz = dz + h2 - fz
                d = np.sqrt(px * px + py * py + pz * pz)
                best = np.minimum(best, d)
    return best


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def sculpt(cfg):
    """Return (verts, faces, masks) of the high-poly rock in metres."""
    seed = cfg['seed']
    v, f = icosphere(cfg['res'])
    d = v / np.linalg.norm(v, axis=1, keepdims=True)
    rng = np.random.default_rng(seed)
    ax = np.array(cfg['axes'], dtype=np.float64)
    # Lumpy lobed mass: a few protruding knobs and weathered dents, plus
    # broad noise, so no two faces share a smooth ellipsoid outline.
    lobe = np.zeros(len(d))
    for k in range(cfg['lobes']):
        u = rng.normal(size=3); u /= np.linalg.norm(u)
        lobe += rng.uniform(.10, .26) * np.maximum(d @ u, 0.0) ** 2.2
    for k in range(2):
        u = rng.normal(size=3); u /= np.linalg.norm(u)
        lobe -= rng.uniform(.07, .16) * np.maximum(d @ u, 0.0) ** 2.0
    n1 = fbm(d * cfg['freq'] + seed * .13, seed, 4) - .5
    n2 = fbm(d * cfg['freq'] * 2.6 + 5.0, seed + 41, 3) - .5
    p = (d * ax) * (1.0 + lobe + cfg['lump'] * (n1 * 2.2 + n2 * 1.0))[:, None]
    # Fracture planes: flat broken faces cut the lumpy mass into angular blocks.
    flat = cfg['flat']
    for k in range(cfg['planes']):
        nrm = rng.normal(size=3)
        nrm /= np.linalg.norm(nrm)
        # Bias some planes upright so stacks read as broken columns/ledges.
        if k % 3 == 0:
            nrm[1] *= .35
            nrm /= np.linalg.norm(nrm)
        d0 = rng.uniform(cfg['cut'] * .52, cfg['cut']) * float(np.abs(nrm) @ ax)
        s = p @ nrm - d0
        m = s > 0.0
        if not np.any(m):
            continue
        p[m] -= np.outer(s[m], nrm) * flat
        # Keep the cut face from looking machine-planed.
        p += d * ((fbm(d * 3.3 + k * 1.7, seed + 5 + k, 2) - .5) * .022)[:, None]
    # A couple of shallow spall scars across the faces (weathering planes).
    for k in range(3):
        nrm = rng.normal(size=3); nrm /= np.linalg.norm(nrm)
        d0 = rng.uniform(.40, .58) * float(np.abs(nrm) @ ax)
        s = p @ nrm - d0
        m = s > 0.0
        if np.any(m):
            p[m] -= np.outer(s[m] * .5, nrm)
    # Carve a few narrow cooling cracks along random planes.
    for k in range(4):
        nrm = rng.normal(size=3); nrm /= np.linalg.norm(nrm)
        d0 = rng.uniform(-.25, .3) * float(np.abs(nrm) @ ax)
        s = p @ nrm - d0
        w = rng.uniform(.014, .026)
        g = np.exp(-(s / w) ** 2) * rng.uniform(.018, .040)
        p -= nrm[None, :] * g[:, None]
    # Wave-cut bench: flatten the top; flat foot so it sits into the ground.
    top = float(p[:, 1].max()) * (1.0 - cfg['bench'] * .72)
    m = p[:, 1] > top
    p[m, 1] = top + (p[m, 1] - top) * .16
    foot = float(p[:, 1].min()) * .74
    m = p[:, 1] < foot
    p[m, 1] = foot + (p[m, 1] - foot) * .22
    # Fine broad irregularity before pitting.
    p *= (1.0 + (fbm(d * 5.2 + 9.0, seed + 33, 3) - .5) * .09)[:, None]
    # Normalise to RockKit.rock() size: ~1 m across, foot at -0.34, origin
    # at the rock's centre.
    hx = np.percentile(np.abs(p[:, 0]), 99.6)
    hz = np.percentile(np.abs(p[:, 2]), 99.6)
    p[:, 0] *= .54 / max(hx, 1e-6)
    p[:, 2] *= .54 / max(hz, 1e-6)
    ymin, ymax = float(p[:, 1].min()), float(p[:, 1].max())
    target_h = .74 + cfg['bench'] * .22 + (cfg['axes'][1] - .45) * .4
    p[:, 1] = -.34 + (p[:, 1] - ymin) / max(ymax - ymin, 1e-6) * target_h
    h = target_h
    # Vesicles: two scales of stretched gas holes plus hand-sized cavities.
    q = p * np.array(cfg['stretch'])
    patch = smooth(.30, .66, fbm(p * 2.3 + seed * .07, seed + 61, 3))
    patch2 = smooth(.40, .78, fbm(p * 1.4 + 3.0, seed + 83, 3))
    patch3 = smooth(.55, .86, fbm(p * 1.1 + seed * .03, seed + 99, 2))
    d1 = voronoi(q * 34.0 + seed * .01, seed + 3)
    r1 = .30 + .17 * vnoise(q * 14.0, seed + 19)
    pit1 = np.clip(1.0 - d1 / r1, 0.0, 1.0) ** 1.3 * patch
    d2 = voronoi(q * 18.5 + 11.0, seed + 9)
    r2 = .26 + .17 * vnoise(q * 8.0 + 2.0, seed + 27)
    pit2 = np.clip(1.0 - d2 / r2, 0.0, 1.0) ** 1.1 * patch2
    d3 = voronoi(q * 8.8 + 23.0, seed + 15)
    r3 = .22 + .08 * vnoise(q * 4.2, seed + 45)
    pit3 = np.clip(1.0 - d3 / r3, 0.0, 1.0) * patch3
    depth = (pit1 * .022 + pit2 * .038 + pit3 * .065) * cfg['pits'] * (.7 + .3 * (h / .8))
    # Fine weathered skin: gentle micro relief so faces are not glassy.
    micro = (fbm(p * 15.0 + seed, seed + 55, 3) - .5) * .014
    micro += (fbm(p * 4.5 + seed, seed + 71, 2) - .5) * .014
    out = p / np.maximum(np.linalg.norm(p, axis=1, keepdims=True), 1e-6)
    p = p - out * (depth + micro)[:, None] * np.array([1.0, .85, 1.0])
    # Per-vertex masks for the bake shader: R pit, G tone patches, B height
    # above the foot (0 foot .. 1 top), A lichen opportunity (upward faces).
    pit = np.clip((pit1 + pit2 * 1.6 + pit3 * 2.2), 0.0, 1.0)
    tone = fbm(p * 2.8 + seed * .11, seed + 121, 3)
    height = np.clip((p[:, 1] + .34) / max(h, 1e-6), 0.0, 1.0)
    up = np.clip(d[:, 1] * .8 + .35, 0.0, 1.0)
    mask = np.stack([pit, tone, height, up], axis=1)
    return p, f, mask


# --- Blender helpers -------------------------------------------------------

def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.render.engine = 'CYCLES'
    prefs = bpy.context.preferences.addons['cycles'].preferences
    try:
        prefs.compute_device_type = 'OPTIX'
        prefs.get_devices()
        for d in prefs.devices:
            d.use = d.type in ('OPTIX', 'CUDA')
        sc.cycles.device = 'GPU'
    except Exception:
        sc.cycles.device = 'CPU'
    sc.cycles.samples = 16
    sc.cycles.use_denoising = False
    sc.render.bake.margin = 10
    sc.render.bake.use_selected_to_active = True
    sc.render.bake.cage_extrusion = 0.03
    sc.render.bake.max_ray_distance = 0.08
    return sc


def new_mesh(name, verts, faces, mask=None):
    me = bpy.data.meshes.new(name)
    n = len(verts)
    m = len(faces)
    me.vertices.add(n)
    me.vertices.foreach_set('co', np.asarray(verts, dtype=np.float32).ravel())
    me.loops.add(m * 3)
    me.loops.foreach_set('vertex_index', np.asarray(faces, dtype=np.int32).ravel())
    me.polygons.add(m)
    me.polygons.foreach_set('loop_start', np.arange(0, m * 3, 3, dtype=np.int32))
    me.polygons.foreach_set('loop_total', np.full(m, 3, dtype=np.int32))
    me.update(calc_edges=True)
    me.validate()
    me.polygons.foreach_set('use_smooth', np.ones(m, dtype=bool))
    if mask is not None:
        ca = me.color_attributes.new('Mask', 'FLOAT_COLOR', 'POINT')
        ca.data.foreach_set('color', np.asarray(mask, dtype=np.float32).ravel())
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def img_node(nodes, name, image=None):
    n = nodes.new('ShaderNodeTexImage')
    n.name = name
    if image is not None:
        n.image = image
    return n


def high_material(src, cfg):
    """Basalt high-poly shader: scan detail, pits, lichen, salt and wet foot."""
    mat = bpy.data.materials.new(cfg['name'] + '_high')
    mat.use_nodes = True
    nt = mat.node_tree
    nodes, links = nt.nodes, nt.links
    bsdf = next(n for n in nodes if n.type == 'BSDF_PRINCIPLED')

    def c_mix(kind, fac, a, b):
        n = nodes.new('ShaderNodeMix')
        n.data_type = 'RGBA'
        n.blend_type = kind
        return n

    def link_or_set(sock, val):
        if isinstance(val, (tuple, list)):
            sock.default_value = tuple(val) + (1.0,) if len(val) == 3 else tuple(val)
        else:
            links.new(val, sock)

    tc = nodes.new('ShaderNodeTexCoord')
    mp = nodes.new('ShaderNodeMapping')
    mp.inputs['Scale'].default_value = (0.62, 0.62, 0.62)
    links.new(tc.outputs['Object'], mp.inputs['Vector'])
    # Scan albedo, box projected.
    diff = img_node(nodes, 'scan_diff')
    diff.image = bpy.data.images.load(str(src / 'seaside_rock_diff_2k.jpg'))
    diff.projection = 'BOX'
    diff.projection_blend = 0.35
    links.new(mp.outputs['Vector'], diff.inputs['Vector'])
    # Basalt: cool the brown scan, darken, add mottling from vertex mask G.
    tint = c_mix('MULTIPLY', 1.0, None, (0.72, 0.76, 0.84))
    tint.inputs[0].default_value = 1.0
    links.new(diff.outputs['Color'], tint.inputs[6])
    tint.inputs[7].default_value = (0.66, 0.72, 0.84, 1.0)
    attr = nodes.new('ShaderNodeAttribute')
    attr.attribute_name = 'Mask'
    sep = nodes.new('ShaderNodeSeparateColor')
    links.new(attr.outputs['Color'], sep.inputs['Color'])
    tone = c_mix('MULTIPLY', 1.0, None, None)
    tone.inputs[0].default_value = 1.0
    links.new(tint.outputs[2], tone.inputs[6])
    ramp = nodes.new('ShaderNodeMapRange')
    ramp.inputs['To Min'].default_value = 0.62
    ramp.inputs['To Max'].default_value = 1.38
    links.new(sep.outputs['Green'], ramp.inputs['Value'])
    comb = nodes.new('ShaderNodeCombineColor')
    for k in ('Red', 'Green', 'Blue'):
        links.new(ramp.outputs[0], comb.inputs[k])
    links.new(comb.outputs[0], tone.inputs[7])
    # Pits darken the albedo and open the roughness.
    pit_dark = c_mix('MIX', 0.0, None, None)
    pit_fac = nodes.new('ShaderNodeMapRange')
    pit_fac.inputs['To Max'].default_value = 0.82
    links.new(sep.outputs['Red'], pit_fac.inputs['Value'])
    links.new(pit_fac.outputs[0], pit_dark.inputs[0])
    links.new(tone.outputs[2], pit_dark.inputs[6])
    pit_col = c_mix('MULTIPLY', 1.0, None, None)
    pit_col.inputs[0].default_value = 1.0
    links.new(tone.outputs[2], pit_col.inputs[6])
    pit_col.inputs[7].default_value = (0.28, 0.27, 0.26, 1.0)
    links.new(pit_col.outputs[2], pit_dark.inputs[7])
    col = pit_dark.outputs[2]
    # Pale lichen / barnacle flecks on upward faces.
    noise = nodes.new('ShaderNodeTexNoise')
    noise.inputs['Scale'].default_value = 13.0
    noise.inputs['Detail'].default_value = 3.0
    noise.inputs['Roughness'].default_value = 0.6
    links.new(mp.outputs['Vector'], noise.inputs['Vector'])
    lich = nodes.new('ShaderNodeMapRange')
    lich.inputs['From Min'].default_value = 0.66
    lich.inputs['From Max'].default_value = 0.77
    links.new(noise.outputs[0], lich.inputs['Value'])
    upmul = nodes.new('ShaderNodeMath')
    upmul.operation = 'MULTIPLY'
    links.new(lich.outputs[0], upmul.inputs[0])
    links.new(attr.outputs['Alpha'], upmul.inputs[1])
    upscale = nodes.new('ShaderNodeMath')
    upscale.operation = 'MULTIPLY'
    upscale.inputs[1].default_value = 0.42
    links.new(upmul.outputs[0], upscale.inputs[0])
    lich_mix = c_mix('MIX', 0.0, None, None)
    links.new(upscale.outputs[0], lich_mix.inputs[0])
    links.new(col, lich_mix.inputs[6])
    lich_mix.inputs[7].default_value = (0.38, 0.37, 0.34, 1.0)
    col = lich_mix.outputs[2]
    # Salt-bleached band just above the wet foot, then dark wet foot.
    pos = nodes.new('ShaderNodeSeparateXYZ')
    links.new(tc.outputs['Object'], pos.inputs['Vector'])
    ymap = nodes.new('ShaderNodeMapRange')
    ymap.inputs['From Min'].default_value = -0.34
    ymap.inputs['From Max'].default_value = 0.42
    links.new(pos.outputs['Y'], ymap.inputs['Value'])
    wet = nodes.new('ShaderNodeMapRange')
    wet.inputs['From Min'].default_value = 0.04
    wet.inputs['From Max'].default_value = 0.17
    wet.inputs['To Min'].default_value = 1.0
    wet.inputs['To Max'].default_value = 0.0
    links.new(ymap.outputs[0], wet.inputs['Value'])
    wet_mix = c_mix('MULTIPLY', 0.0, None, None)
    links.new(wet.outputs[0], wet_mix.inputs[0])
    links.new(col, wet_mix.inputs[6])
    wet_mix.inputs[7].default_value = (0.38, 0.39, 0.42, 1.0)
    col = wet_mix.outputs[2]
    salt = nodes.new('ShaderNodeMapRange')
    salt.inputs['From Min'].default_value = 0.13
    salt.inputs['From Max'].default_value = 0.19
    salt.inputs['To Min'].default_value = 0.0
    salt.inputs['To Max'].default_value = 1.0
    links.new(ymap.outputs[0], salt.inputs['Value'])
    salt2 = nodes.new('ShaderNodeMapRange')
    salt2.inputs['From Min'].default_value = 0.25
    salt2.inputs['From Max'].default_value = 0.34
    salt2.inputs['To Min'].default_value = 1.0
    salt2.inputs['To Max'].default_value = 0.0
    links.new(ymap.outputs[0], salt2.inputs['Value'])
    salt_mul = nodes.new('ShaderNodeMath')
    salt_mul.operation = 'MULTIPLY'
    links.new(salt.outputs[0], salt_mul.inputs[0])
    links.new(salt2.outputs[0], salt_mul.inputs[1])
    salt_vol = nodes.new('ShaderNodeMath')
    salt_vol.operation = 'MULTIPLY'
    salt_vol.inputs[1].default_value = 0.34
    links.new(salt_mul.outputs[0], salt_vol.inputs[0])
    saltmix = c_mix('SCREEN', 0.0, None, None)
    links.new(salt_vol.outputs[0], saltmix.inputs[0])
    links.new(col, saltmix.inputs[6])
    saltmix.inputs[7].default_value = (0.36, 0.35, 0.32, 1.0)
    col = saltmix.outputs[2]
    links.new(col, bsdf.inputs['Base Color'])
    # Roughness: scan arm G, pits rougher, wet foot glossy.
    arm = img_node(nodes, 'scan_arm')
    arm.image = bpy.data.images.load(str(src / 'seaside_rock_arm_2k.jpg'))
    arm.image.colorspace_settings.name = 'Non-Color'
    arm.projection = 'BOX'
    arm.projection_blend = 0.35
    links.new(mp.outputs['Vector'], arm.inputs['Vector'])
    arm_sep = nodes.new('ShaderNodeSeparateColor')
    links.new(arm.outputs['Color'], arm_sep.inputs['Color'])
    r_scan = nodes.new('ShaderNodeMath')
    r_scan.operation = 'MULTIPLY_ADD'
    r_scan.inputs[1].default_value = 0.55
    r_scan.inputs[2].default_value = 0.42
    links.new(arm_sep.outputs['Green'], r_scan.inputs[0])
    r_pit = nodes.new('ShaderNodeMath')
    r_pit.operation = 'MULTIPLY_ADD'
    r_pit.inputs[1].default_value = 0.5
    r_pit.inputs[2].default_value = 0.48
    links.new(sep.outputs['Red'], r_pit.inputs[0])
    r_max = nodes.new('ShaderNodeMath')
    r_max.operation = 'MAXIMUM'
    links.new(r_scan.outputs[0], r_max.inputs[0])
    links.new(r_pit.outputs[0], r_max.inputs[1])
    r_wet = nodes.new('ShaderNodeMix')
    r_wet.data_type = 'FLOAT'
    links.new(r_max.outputs[0], r_wet.inputs[2])
    r_wet.inputs[3].default_value = 0.26
    links.new(wet.outputs[0], r_wet.inputs[0])
    links.new(r_wet.outputs[0], bsdf.inputs['Roughness'])
    # Scan normal for micro relief on top of the sculpted pores.
    nor = img_node(nodes, 'scan_nor')
    nor.image = bpy.data.images.load(str(src / 'seaside_rock_nor_gl_2k.jpg'))
    nor.image.colorspace_settings.name = 'Non-Color'
    nor.projection = 'BOX'
    nor.projection_blend = 0.35
    links.new(mp.outputs['Vector'], nor.inputs['Vector'])
    nmap = nodes.new('ShaderNodeNormalMap')
    nmap.inputs['Strength'].default_value = 0.9
    links.new(nor.outputs['Color'], nmap.inputs['Color'])
    links.new(nmap.outputs['Normal'], bsdf.inputs['Normal'])
    bsdf.inputs['Metallic'].default_value = 0.0
    return mat


def bake_set(sc, high, low, mat_low, out_dir, name, res):
    """Bake diff / nor / rough / ao from high onto low's UVs."""
    def make_img(suffix, is_data):
        img = bpy.data.images.new(f'{name}_{suffix}', res, res, alpha=False)
        img.colorspace_settings.name = 'Non-Color' if is_data else 'sRGB'
        return img

    results = {}
    jobs = [
        ('diff', 'DIFFUSE', {'COLOR'}, False, 1),
        ('rough', 'ROUGHNESS', set(), True, 1),
        ('nor', 'NORMAL', set(), True, 1),
        ('ao', 'AO', set(), True, 24),
    ]
    for suffix, kind, pf, is_data, samples in jobs:
        img = make_img(suffix, is_data)
        node = img_node(mat_low.node_tree.nodes, 'bake_target', img)
        for n in mat_low.node_tree.nodes:
            n.select = False
        node.select = True
        mat_low.node_tree.nodes.active = node
        sc.cycles.samples = samples
        for o in bpy.context.view_layer.objects:
            o.select_set(False)
        high.select_set(True)
        low.select_set(True)
        bpy.context.view_layer.objects.active = low
        kwargs = dict(type=kind, use_selected_to_active=True, use_clear=True, margin=10,
                      cage_extrusion=0.035, max_ray_distance=0.09)
        if pf:
            kwargs['pass_filter'] = pf
        if kind == 'NORMAL':
            kwargs['normal_space'] = 'TANGENT'
        bpy.ops.object.bake(**kwargs)
        path = out_dir / f'{name}_{suffix}.png'
        img.filepath_raw = str(path)
        img.file_format = 'PNG'
        img.save()
        results[suffix] = img
        log(name, suffix, 'baked', path.name)
    return results


def save_packed_ao(sc, mat_high, mats, name, out_dir, res, high):
    """AO bake needs a material target too; done separately on the high mesh
    into the shared target image."""
    return


def build_glb(objs, path):
    bpy.context.view_layer.update()
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    kw = dict(filepath=str(path), export_format='GLB', use_selection=True, export_apply=True,
              export_texcoords=True, export_normals=True, export_tangents=False,
              export_cameras=False, export_lights=False, export_yup=True)
    try:
        bpy.ops.export_scene.gltf(export_materials='NONE', **kw)
    except TypeError:
        bpy.ops.export_scene.gltf(**kw)


def one_rock(sc, src_dir, out_dir, cfg):
    name = cfg['name']
    verts, faces, mask = sculpt(cfg)
    log(name, 'high', len(verts), 'verts', len(faces), 'tris')
    high = new_mesh(name + '_high', verts, faces, mask)
    mat_high = high_material(src_dir, cfg)
    high.data.materials.append(mat_high)
    # Low-poly copy, decimated and UV unwrapped.
    low = high.copy()
    low.data = high.data.copy()
    low.name = name
    low.data.name = name
    sc.collection.objects.link(low)
    sc.view_layers[0].objects.active = low
    mod = low.modifiers.new('dec', 'DECIMATE')
    mod.decimate_type = 'COLLAPSE'
    mod.ratio = min(1.0, cfg['tris'] / max(1, len(faces)))
    mod.use_collapse_triangulate = True
    bpy.ops.object.modifier_apply(modifier=mod.name)
    # Drop vertex colour mask from the low mesh (not needed for baking).
    while low.data.color_attributes:
        low.data.color_attributes.remove(low.data.color_attributes[0])
    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    low.select_set(True)
    bpy.context.view_layer.objects.active = low
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.uv.smart_project(angle_limit=math.radians(80.0), island_margin=0.015,
                             area_weight=0.0, correct_aspect=True, scale_to_bounds=False)
    bpy.ops.object.mode_set(mode='OBJECT')
    low.data.polygons.foreach_set('use_smooth', np.ones(len(low.data.polygons), dtype=bool))
    low.data.update()
    mat_low = bpy.data.materials.new(name + '_low')
    mat_low.use_nodes = True
    low.data.materials.clear()
    low.data.materials.append(mat_low)
    res = 512 if name.startswith('stone') else 1024
    mapped = bake_set(sc, high, low, mat_low, out_dir, name, res)
    # AO bake goes onto the low through the high mesh; if Cycles refused to
    # blend it, the image still holds the high mesh's own occlusion.
    tris = len(low.data.polygons)
    log(name, 'low', tris, 'tris')
    mesh = low.data
    mesh.name = name
    mesh.materials.clear()
    bpy.data.objects.remove(high, do_unlink=True)
    bpy.data.objects.remove(low, do_unlink=True)
    return mesh, tris


def main():
    argv = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
    if len(argv) < 2:
        sys.exit('usage: -- <originals photoreal dir> <staging dir> [name ...]')
    src = Path(argv[0])
    out = Path(argv[1])
    out.mkdir(parents=True, exist_ok=True)
    only = set(argv[2:])
    sc = reset_scene()
    rocks = []
    for cfg in BOULDERS + STONES:
        if only and cfg['name'] not in only:
            continue
        mesh, tris = one_rock(sc, src, out, cfg)
        rocks.append((mesh, tris, cfg))
    if not only:
        # Objects only exist now, one per rock (no overlap during bakes).
        objs = []
        for mesh, tris, cfg in rocks:
            ob = bpy.data.objects.new(cfg['name'], mesh)
            sc.collection.objects.link(ob)
            objs.append(ob)
        glb = out / 'basalt_boulders.glb'
        build_glb(objs, glb)
        log('exported', glb, 'meshes', [o.name for o in objs])
        log('triangles', {r[0].name: r[1] for r in rocks})


main()
