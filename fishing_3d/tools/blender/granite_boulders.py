"""Two boulder scans, made light enough for a shore.

blender --background --factory-startup --python tools/blender/granite_boulders.py -- <originals rocks dir> <out.glb>

Poly Haven namaqualand_boulder_04 and _06 (CC0, 2K, in ~/Sanbit-originals/rocks). Each is
decimated with its UVs kept, so the scan's own maps still fit, set to one metre across with its
foot at y = 0. The maps are only resized (granite_maps.py); the granite grading, the tide's wet
band and the weed are HarbourGranite.gdshader's.
"""
import bpy, sys
from mathutils import Vector
src, out = sys.argv[sys.argv.index('--') + 1:][:2]
bpy.ops.wm.read_factory_settings(use_empty=True)
done = []
for name, tris in (('namaqualand_boulder_04', 5200), ('namaqualand_boulder_06', 4200)):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath='%s/%s/%s_2k.gltf' % (src, name, name))
    o = [x for x in bpy.data.objects if x not in before and x.type == 'MESH'][0]
    bpy.ops.object.select_all(action='DESELECT'); o.select_set(True); bpy.context.view_layer.objects.active = o
    bpy.ops.object.parent_clear(type='CLEAR_KEEP_TRANSFORM'); bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    d = o.modifiers.new('d', 'DECIMATE'); d.ratio = tris / sum(len(p.vertices) - 2 for p in o.data.polygons)
    bpy.ops.object.modifier_apply(modifier='d')
    lo = Vector([min(v.co[i] for v in o.data.vertices) for i in range(3)]); hi = Vector([max(v.co[i] for v in o.data.vertices) for i in range(3)])
    k = 1 / max(hi.x - lo.x, hi.y - lo.y)
    for v in o.data.vertices: v.co = Vector(((v.co.x - (lo.x + hi.x) / 2) * k, (v.co.y - (lo.y + hi.y) / 2) * k, (v.co.z - lo.z) * k))
    for p in o.data.polygons: p.use_smooth = True
    o.name = o.data.name = name.replace('namaqualand_', ''); o.data.materials.clear(); done.append(o)
    print('BOULDER', o.name, sum(len(p.vertices) - 2 for p in o.data.polygons), [round((hi[i] - lo[i]) * k, 2) for i in range(3)])
for o in list(bpy.data.objects):
    if o not in done: bpy.data.objects.remove(o)
bpy.ops.export_scene.gltf(filepath=out, export_format='GLB', export_yup=True, export_materials='NONE', export_tangents=True)
