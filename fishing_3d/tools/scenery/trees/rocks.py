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

# Pebbles: patches of real stones, small enough to lie by the thousand.
import math, random
from mathutils import Matrix
bpy.ops.wm.read_factory_settings(use_empty=True); rnd = random.Random(5)
bpy.ops.import_scene.gltf(filepath=glob.glob(os.path.join(SRC, 'namaqualand_boulder_06', '*.gltf'))[0])
o = next(o for o in bpy.data.objects if o.type == 'MESH'); vs = [v.co.copy() for v in o.data.vertices]
mid = sum(vs, Vector())/len(vs); big = max(o.dimensions); o.data.transform(Matrix.Scale(1/big, 4)@Matrix.Translation(-mid)); done = []
def cut(want):
    p = o.copy(); p.data = o.data.copy(); bpy.context.collection.objects.link(p); m = p.modifiers.new('d', 'DECIMATE'); m.ratio = want/len(p.data.polygons)
    bpy.ops.object.select_all(action='DESELECT'); p.select_set(True); bpy.context.view_layer.objects.active = p; bpy.ops.object.modifier_apply(modifier='d'); return p
forms = [cut(150), cut(28)]
for n in range(4):
    lay = [(math.sqrt(rnd.random())*.62, rnd.random()*math.tau, .045+rnd.random()**2.6*.17, [rnd.random()*math.tau for _ in range(3)], rnd.uniform(.42, .8)) for _ in range(30)]
    for level in (0, 1):
        made = []
        for r, a, s, e, flat in lay:
            q = forms[level].copy(); q.data = q.data.copy(); bpy.context.collection.objects.link(q)
            q.data.transform(Matrix.Translation((math.cos(a)*r, math.sin(a)*r, s*flat*.16))@Matrix.Rotation(e[2], 4, 'Z')@Matrix.Diagonal((s, s, s*flat, 1))@Matrix.Rotation(e[0], 4, 'X')@Matrix.Rotation(e[1], 4, 'Y'))
            made.append(q)
        bpy.ops.object.select_all(action='DESELECT')
        for q in made: q.select_set(True)
        bpy.context.view_layer.objects.active = made[0]; bpy.ops.object.join(); q = made[0]
        q.name = q.data.name = '%d_l%d' % (n, level); q.data.shade_smooth(); q.data.materials.clear(); done.append(q)
for q in list(bpy.data.objects):
    if q not in done: bpy.data.objects.remove(q)
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, 'pebbles.glb'), export_format='GLB', export_yup=True, export_materials='NONE', export_animations=False)
print('ROCK pebbles', [len(q.data.polygons) for q in done], flush=True)
