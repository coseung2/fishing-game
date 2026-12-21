"""Poly Haven's scanned boulders as single game stones.

    blender -b --python rocks.py -- <originals/rocks> <assets out dir>

Sets are split into their stones; each stands on z 0 with <n>_l0 and <n>_l1.
"""
import bpy, glob, os, sys
from mathutils import Vector
SRC, OUT = sys.argv[sys.argv.index('--')+1:][:2]
for scan, least in {'rock_moss_set_01': .5, 'rock_moss_set_02': .5, 'namaqualand_boulder_04': 0, 'namaqualand_boulder_06': 0}.items():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=glob.glob(os.path.join(SRC, scan, '*.gltf'))[0])
    ob = [o for o in bpy.data.objects if o.type == 'MESH']
    bpy.ops.object.select_all(action='DESELECT')
    for o in ob: o.select_set(True)
    bpy.context.view_layer.objects.active = ob[0]
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    if least:
        if len(ob) > 1: bpy.ops.object.join()
        bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT'); bpy.ops.mesh.remove_doubles(threshold=.0004)
        bpy.ops.mesh.separate(type='LOOSE'); bpy.ops.object.mode_set(mode='OBJECT')
    stones = [o for o in bpy.data.objects if o.type == 'MESH' and max(o.dimensions) > max(least, .1)]
    stones.sort(key=lambda o: -max(o.dimensions)); stones = stones[:6]; done = []; stat = []
    for n, o in enumerate(stones):
        vs = [v.co for v in o.data.vertices]; lo = Vector([min(v[i] for v in vs) for i in range(3)]); hi = Vector([max(v[i] for v in vs) for i in range(3)])
        for v in o.data.vertices: v.co -= Vector(((lo.x+hi.x)/2, (lo.y+hi.y)/2, lo.z))
        for level, want in ((0, 5000), (1, 600)):
            p = o.copy(); p.data = o.data.copy(); bpy.context.collection.objects.link(p); p.location = (0, 0, 0)
            t = sum(len(f.vertices)-2 for f in p.data.polygons)
            if t > want:
                m = p.modifiers.new('d', 'DECIMATE'); m.ratio = want/t
                bpy.ops.object.select_all(action='DESELECT'); p.select_set(True); bpy.context.view_layer.objects.active = p; bpy.ops.object.modifier_apply(modifier='d')
            p.name = p.data.name = '%d_l%d' % (n, level); p.data.shade_smooth(); p.data.materials.clear(); done.append(p)
        stat.append([round(x, 2) for x in hi-lo])
    for o in list(bpy.data.objects):
        if o not in done: bpy.data.objects.remove(o)
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, scan+'.glb'), export_format='GLB', export_yup=True, export_materials='NONE', export_animations=False)
    print('ROCK', scan, len(stones), stat, flush=True)

# Cobbles: scanned hand-sized stones, water-worn, one unit long, lying flat round
# their middle. <n>_l0..l2; the first five wear namaqualand_stones_01, the rest _rocks_01.
import numpy as np
bpy.ops.wm.read_factory_settings(use_empty=True); done = []; n = 0
for scan in ('namaqualand_stones_01', 'namaqualand_rocks_01'):
    had = set(bpy.data.objects); bpy.ops.import_scene.gltf(filepath=glob.glob(os.path.join(SRC, scan, '*.gltf'))[0])
    ob = sorted([o for o in bpy.data.objects if o not in had and o.type == 'MESH'], key=lambda o: o.name)
    bpy.ops.object.select_all(action='DESELECT')
    for o in ob: o.select_set(True)
    bpy.context.view_layer.objects.active = ob[0]
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    print('COBBLES', scan, [(o.name, len(o.data.polygons)) for o in ob], flush=True)
    for o in ob:
        bpy.ops.object.select_all(action='DESELECT'); o.select_set(True); bpy.context.view_layer.objects.active = o
        bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT'); bpy.ops.mesh.remove_doubles(threshold=1e-5); bpy.ops.object.mode_set(mode='OBJECT')
        m = o.modifiers.new('worn', 'SMOOTH'); m.factor = .5; m.iterations = 60; bpy.ops.object.modifier_apply(modifier='worn')
        a = np.empty(len(o.data.vertices)*3); o.data.vertices.foreach_get('co', a); a = a.reshape(-1, 3); a -= (a.max(0)+a.min(0))/2
        axes = np.linalg.svd(a-a.mean(0), full_matrices=False)[2]
        if np.linalg.det(axes) < 0: axes[2] *= -1
        a = a@axes.T; a -= (a.max(0)+a.min(0))/2; a /= np.ptp(a, axis=0).max(); o.data.vertices.foreach_set('co', a.ravel()); o.data.update()
        for level, want in ((0, 420), (1, 90), (2, 22)):
            p = o.copy(); p.data = o.data.copy(); bpy.context.collection.objects.link(p); p.location = (0, 0, 0)
            m = p.modifiers.new('d', 'DECIMATE'); m.ratio = want/sum(len(f.vertices)-2 for f in p.data.polygons)
            bpy.ops.object.select_all(action='DESELECT'); p.select_set(True); bpy.context.view_layer.objects.active = p; bpy.ops.object.modifier_apply(modifier='d')
            p.name = p.data.name = '%d_l%d' % (n, level); p.data.shade_smooth(); p.data.materials.clear(); done.append(p)
        n += 1
for o in list(bpy.data.objects):
    if o not in done: bpy.data.objects.remove(o)
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, 'cobbles.glb'), export_format='GLB', export_yup=True, export_materials='NONE', export_animations=False)
print('ROCK cobbles', n, [len(o.data.polygons) for o in done][:6], [round(x, 2) for x in done[0].dimensions], flush=True)
