"""Bake Poly Haven tree models into billboard impostors for the photoreal tier.

blender --background --factory-startup --python tools/blender/bake_tree_impostors.py -- <originals dir> <out dir> [id ...]

<originals dir> holds <id>/<id>_1k.gltf for each tree id: the ids given, or
TREES (the slots of nature/trees.webp: pine, birch, spruce, broadleaf). For each
tree a front orthographic camera renders, with Cycles:

  colour: the material's base colour times ambient occlusion, so the inside
          of the crown is darker than its outer leaves, with leaf alpha;
  normal: the surface normal in camera space packed to 0..1 (OpenGL, Y up),
          which is the billboard's tangent space, with the same alpha.

Each render is 1168x2048 (the crown sheets are 0.57 wide for 1 high), the
tree standing on the bottom edge. The script writes <id>_color.png and
<id>_normal.png; tools/blender/pack_tree_atlas.py squeezes them into the
4096x2048 atlases the game loads.
"""
import math
import sys
from pathlib import Path

import bpy
from mathutils import Vector

TREES = ['pine_sapling_medium', 'island_tree_02', 'fir_tree_01', 'island_tree_01']
ASPECT = 0.57
HEIGHT_PX = 2048
SAMPLES = 64


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.engine = 'CYCLES'
    prefs = bpy.context.preferences.addons['cycles'].preferences
    for kind in ('OPTIX', 'CUDA'):
        try:
            prefs.compute_device_type = kind
            prefs.get_devices()
            for d in prefs.devices:
                d.use = True
            scene.cycles.device = 'GPU'
            break
        except Exception:
            continue
    scene.cycles.samples = SAMPLES
    scene.cycles.use_denoising = False
    scene.render.film_transparent = True
    scene.render.resolution_x = round(HEIGHT_PX * ASPECT)
    scene.render.resolution_y = HEIGHT_PX
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = 'PNG'
    scene.render.image_settings.color_mode = 'RGBA'
    scene.render.image_settings.color_depth = '8'
    scene.view_settings.view_transform = 'Standard'
    scene.view_settings.look = 'None'
    scene.view_settings.exposure = 0.0
    scene.view_settings.gamma = 1.0
    world = bpy.data.worlds.new('w')
    world.use_nodes = True
    world.node_tree.nodes['Background'].inputs['Color'].default_value = (0, 0, 0, 1)
    scene.world = world
    return scene


def principled(mat):
    if not mat or not mat.use_nodes:
        return None
    for n in mat.node_tree.nodes:
        if n.type == 'BSDF_PRINCIPLED':
            return n
    return None


def socket_source(nodes, links, inp, fallback):
    """The node output feeding inp, or a constant node with its value."""
    if inp is not None and inp.is_linked:
        return inp.links[0].from_socket
    if inp is not None and fallback == 'color':
        rgb = nodes.new('ShaderNodeRGB')
        rgb.outputs[0].default_value = inp.default_value
        return rgb.outputs[0]
    val = nodes.new('ShaderNodeValue')
    val.outputs[0].default_value = inp.default_value if inp is not None else 1.0
    return val.outputs[0]


def override(mode):
    """Rewire every material to emit colour*AO or the camera-space normal."""
    for mat in bpy.data.materials:
        p = principled(mat)
        if p is None:
            continue
        nt = mat.node_tree
        nodes, links = nt.nodes, nt.links
        out = next((n for n in nodes if n.type == 'OUTPUT_MATERIAL' and n.is_active_output), None)
        if out is None:
            continue
        alpha = socket_source(nodes, links, p.inputs.get('Alpha'), 'value')
        emit = nodes.new('ShaderNodeEmission')
        if mode == 'color':
            base = socket_source(nodes, links, p.inputs.get('Base Color'), 'color')
            ao = nodes.new('ShaderNodeAmbientOcclusion')
            ao.samples = 16
            ao.inputs['Distance'].default_value = 0.6
            # AO mapped to .35..1 darkens the inner crown, never to black.
            mul = nodes.new('ShaderNodeMix')
            mul.data_type = 'RGBA'
            mul.blend_type = 'MULTIPLY'
            mul.inputs['Factor'].default_value = 1.0
            links.new(base, mul.inputs['A'])
            lift = nodes.new('ShaderNodeMapRange')
            lift.inputs['To Min'].default_value = 0.35
            lift.inputs['To Max'].default_value = 1.0
            links.new(ao.outputs['AO'], lift.inputs['Value'])
            gray = nodes.new('ShaderNodeCombineColor')
            for k in ('Red', 'Green', 'Blue'):
                links.new(lift.outputs['Result'], gray.inputs[k])
            links.new(gray.outputs['Color'], mul.inputs['B'])
            links.new(mul.outputs['Result'], emit.inputs['Color'])
        else:
            geo = nodes.new('ShaderNodeNewGeometry')
            to_cam = nodes.new('ShaderNodeVectorTransform')
            to_cam.vector_type = 'NORMAL'
            to_cam.convert_from = 'WORLD'
            to_cam.convert_to = 'CAMERA'
            links.new(geo.outputs['Normal'], to_cam.inputs['Vector'])
            # n*.5+.5, then undone through the sRGB curve the PNG writer
            # applies ('Raw' is gone from Blender 5): (c+.055)/1.055 ^ 2.4.
            pack = nodes.new('ShaderNodeVectorMath')
            pack.operation = 'MULTIPLY_ADD'
            pack.inputs[1].default_value = (0.5 / 1.055,) * 3
            pack.inputs[2].default_value = ((0.5 + 0.055) / 1.055,) * 3
            curve = nodes.new('ShaderNodeGamma')
            curve.inputs['Gamma'].default_value = 2.4
            # Blender's camera looks down -Z; a normal facing the camera has
            # +Z in camera space, which is the billboard's +Z (out of it).
            links.new(to_cam.outputs['Vector'], pack.inputs[0])
            links.new(pack.outputs['Vector'], curve.inputs['Color'])
            links.new(curve.outputs['Color'], emit.inputs['Color'])
        transparent = nodes.new('ShaderNodeBsdfTransparent')
        mix = nodes.new('ShaderNodeMixShader')
        links.new(alpha, mix.inputs['Fac'])
        links.new(transparent.outputs[0], mix.inputs[1])
        links.new(emit.outputs[0], mix.inputs[2])
        links.new(mix.outputs[0], out.inputs['Surface'])


def keep_tallest(scene):
    """Models that ship several trees side by side: keep the tallest one.

    Mesh objects whose footprints overlap in x and y are one tree (trunk,
    branches and leaf cards are often separate objects)."""
    def box(o):
        ws = [o.matrix_world @ Vector(c) for c in o.bound_box]
        return [min(w.x for w in ws), max(w.x for w in ws), min(w.y for w in ws),
                max(w.y for w in ws), min(w.z for w in ws), max(w.z for w in ws)]
    meshes = [o for o in scene.objects if o.type == 'MESH']
    groups = []
    for o in meshes:
        b = box(o)
        hit = [g for g in groups if g['b'][0] < b[1] and b[0] < g['b'][1] and g['b'][2] < b[3] and b[2] < g['b'][3]]
        merged = {'objs': [o], 'b': b}
        for g in hit:
            groups.remove(g)
            merged['objs'] += g['objs']
            gb = g['b']
            merged['b'] = [min(merged['b'][0], gb[0]), max(merged['b'][1], gb[1]), min(merged['b'][2], gb[2]),
                           max(merged['b'][3], gb[3]), min(merged['b'][4], gb[4]), max(merged['b'][5], gb[5])]
        groups.append(merged)
    if len(groups) < 2:
        return
    best = max(groups, key=lambda g: g['b'][5] - g['b'][4])
    for g in groups:
        if g is not best:
            for o in g['objs']:
                bpy.data.objects.remove(o, do_unlink=True)
    print(f'IMPOSTOR kept 1 of {len(groups)} trees')


def frame(scene):
    lo = Vector((math.inf,) * 3)
    hi = Vector((-math.inf,) * 3)
    for ob in scene.objects:
        if ob.type != 'MESH':
            continue
        for c in ob.bound_box:
            w = ob.matrix_world @ Vector(c)
            lo = Vector(map(min, lo, w))
            hi = Vector(map(max, hi, w))
    height = hi.z - lo.z
    width = max(hi.x - lo.x, 1e-3)
    # Fit the tree's height, or its width if it is wider than the sheet.
    view_h = max(height, width / ASPECT) * 1.01
    cam_data = bpy.data.cameras.new('c')
    cam_data.type = 'ORTHO'
    cam_data.ortho_scale = view_h  # the longer side (height) of the frame
    cam_data.clip_start = 0.01
    cam_data.clip_end = (hi.y - lo.y) * 4 + 100
    cam = bpy.data.objects.new('c', cam_data)
    scene.collection.objects.link(cam)
    cx = (lo.x + hi.x) * 0.5
    # Bottom of the frame on the ground, the trunk's base at the sheet's foot.
    cam.location = (cx, lo.y - (hi.y - lo.y) - 20, lo.z + view_h * 0.5)
    cam.rotation_euler = (math.pi / 2, 0, 0)
    scene.camera = cam
    return height, width


def main():
    argv = sys.argv[sys.argv.index('--') + 1:]
    src, out = Path(argv[0]), Path(argv[1])
    out.mkdir(parents=True, exist_ok=True)
    for tree in argv[2:] or TREES:
        for mode in ('color', 'normal'):
            scene = reset()
            bpy.ops.import_scene.gltf(filepath=str(src / tree / f'{tree}_1k.gltf'))
            keep_tallest(scene)
            h, w = frame(scene)
            override(mode)
            scene.render.filepath = str(out / f'{tree}_{mode}.png')
            bpy.ops.render.render(write_still=True)
            print(f'IMPOSTOR {tree} {mode} height={h:.2f} width={w:.2f} view={scene.view_settings.view_transform}')


main()
