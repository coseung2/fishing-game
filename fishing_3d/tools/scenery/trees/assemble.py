"""Photoscanned trees to game trees, step 2 of 2 (Blender, headless).

    blender -b --python assemble.py -- <work dir from scan_trees.py> <assets out dir>

Simplifies each scan's own bark for four distances, joins it to the twig
sprays and writes one GLB per tree with the meshes l0 to l3.
"""
import bpy, glob, os, sys
import numpy as np

WORK, OUT = sys.argv[sys.argv.index('--')+1:][:2]
# triangles of bark, and the smallest loose branch kept (metres), per distance
# (the far conifers keep the trunk alone: a bough cut to three triangles is a sail)
BARK = [(13000, 0.0), (420, .6), (90, .6), (24, .6)]
# Broadleaves fork low, and a fork simplified too far closes into a tent.
# Their twigs hang at eye level by the path, so the near mesh keeps them round.
BROAD = [(36000, 0.0), (1700, .5), (420, 1.0), (60, 1.6)]


def bark(d, level, height, broad):
    want, least = (BROAD if broad else BARK)[level]; objs = []
    names = [str(n) for n in d['bark_names']]; total = 0; sets = []
    for i, n in enumerate(names):
        size = least*height if level and not broad else least
        keep = d['b%d_E' % i] >= (size if 'trunk' not in n and 'island' not in n else 0)
        if level and 'dead' in n: keep[:] = False
        sets.append(d['b%d_I' % i][keep]); total += len(sets[-1])
    for i, (n, T) in enumerate(zip(names, sets)):
        if len(T) == 0: continue
        P = d['b%d_P' % i]; U = d['b%d_U' % i]
        _, first, w = np.unique(np.round(P, 4), axis=0, return_index=True, return_inverse=True); w = w.ravel()
        F = w[T]; ok = (F[:, 0] != F[:, 1]) & (F[:, 1] != F[:, 2]) & (F[:, 0] != F[:, 2]); F, T2 = F[ok], T[ok]
        used, F = np.unique(F, return_inverse=True); F = F.reshape(-1, 3); V = P[first][used]
        me = bpy.data.meshes.new('bark%d' % i)
        me.from_pydata([(x, -z, y) for x, y, z in V.tolist()], [], F.tolist())
        uv = me.uv_layers.new(name='UVMap'); q = U[T2.ravel()].copy(); q[:, 1] = 1-q[:, 1]
        if len(uv.data) == len(q): uv.data.foreach_set('uv', q.astype(np.float32).ravel())
        mat = bpy.data.materials.get('bark%d' % i) or bpy.data.materials.new('bark%d' % i); me.materials.append(mat)
        o = bpy.data.objects.new(me.name, me); bpy.context.collection.objects.link(o)
        share = want*len(T)/total
        # A trunk carries the tree up close: it keeps more than its share of a far mesh.
        m = o.modifiers.new('d', 'DECIMATE'); m.ratio = min(1, share/len(F)); m.use_collapse_triangulate = True
        bpy.context.view_layer.objects.active = o; o.select_set(True); bpy.ops.object.modifier_apply(modifier='d')
        o.data.shade_smooth(); c = o.data.color_attributes.new('Color', 'FLOAT_COLOR', 'POINT')
        a = np.empty(len(o.data.vertices)*3); o.data.vertices.foreach_get('co', a); a = a.reshape(-1, 3)
        r = np.clip(np.hypot(a[:, 0], a[:, 1])/4, 0, 1); up = np.clip(a[:, 2]/height, 0, 1)
        if level:
            # The far meshes wear the bark strip at the foot of their atlas.
            rows = {1: 7, 2: 6, 3: 4}[level]; l = o.data.uv_layers.active.data; vi = np.empty(len(o.data.loops), np.int32); o.data.loops.foreach_get('vertex_index', vi)
            ang = np.arctan2(a[:, 1], a[:, 0])/np.pi; v = .06+.88*np.abs(ang); u = a[:, 2]/height*.96+.02
            l.foreach_set('uv', np.column_stack([u, (1-v)/rows]).astype(np.float32)[vi].ravel())
            o.data.materials.clear(); o.data.materials.append(bpy.data.materials.get('leaf') or bpy.data.materials.new('leaf'))
        c.data.foreach_set('color', np.column_stack([1-.45*np.clip(up*1.6-.3, 0, 1), r, np.zeros_like(r), np.ones_like(r)]).astype(np.float32).ravel())
        o.select_set(False); objs.append(o)
    return objs


def leaves(d, level):
    g = lambda k: d['l%d_%s' % (level, k)]
    P, N, U, C, I = g('P'), g('N'), g('U').copy(), g('C'), g('I')
    me = bpy.data.meshes.new('leaf')
    me.from_pydata([(x, -z, y) for x, y, z in P.tolist()], [], I.tolist())
    U[:, 1] = 1-U[:, 1]
    lv = np.empty(len(me.loops), np.int32); me.loops.foreach_get('vertex_index', lv)
    me.uv_layers.new(name='UVMap').data.foreach_set('uv', U[lv].astype(np.float32).ravel())
    me.materials.append(bpy.data.materials.get('leaf') or bpy.data.materials.new('leaf'))
    me.color_attributes.new('Color', 'FLOAT_COLOR', 'POINT').data.foreach_set('color', np.column_stack([C, np.ones(len(C))]).astype(np.float32).ravel())
    me.shade_smooth(); me.normals_split_custom_set_from_vertices([(x, -z, y) for x, y, z in N.tolist()])
    o = bpy.data.objects.new('leaf', me); bpy.context.collection.objects.link(o); return o


os.makedirs(OUT, exist_ok=True)
for path in sorted(glob.glob(os.path.join(WORK, '*.npz'))):
    id = os.path.basename(path)[:-4]; d = np.load(path)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    height = float(d['l0_P'][:, 1].max()); done = []; stat = []
    for level in range(4):
        parts = bark(d, level, height, id.startswith('broad'))+[leaves(d, level)]
        bpy.ops.object.select_all(action='DESELECT')
        for o in parts: o.select_set(True)
        bpy.context.view_layer.objects.active = parts[-1]; bpy.ops.object.join()
        o = bpy.context.view_layer.objects.active; o.name = o.data.name = 'l%d' % level; done.append(o)
        o.data.color_attributes.active_color_index = 0; o.data.color_attributes.render_color_index = 0
        stat.append(sum(len(p.vertices)-2 for p in o.data.polygons))
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, id+'.glb'), export_format='GLB', export_yup=True, export_normals=True,
                              export_tangents=False, export_materials='EXPORT', export_vertex_color='ACTIVE', export_animations=False)
    print('TREE', id, 'height %.1f' % height, 'triangles', stat, flush=True)
