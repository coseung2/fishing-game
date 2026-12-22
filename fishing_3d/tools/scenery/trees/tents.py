"""Takes the sails out of a finished tree: where a fork of twigs was simplified
too far it closed into a flat triangle many times wider than any twig.

    python tents.py <tree.glb> ...

A twig surface's triangle wider than WIDE (its height over its longest edge,
in the scan's own metres) is folded to nothing in place; on the lighter meshes,
whose bark shares the leaves' material, so is one wider than FAR_WIDE that is
painted from the bark strip and stands above the trunk. Run after assemble.py.
"""
import json, struct, sys
import numpy as np

WIDE, FAR_WIDE = .055, .16
TYPE = {5121: np.uint8, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}; N = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4}

for path in sys.argv[1:]:
    raw = bytearray(open(path, 'rb').read())
    size = struct.unpack_from('<I', raw, 12)[0]; doc = json.loads(raw[20:20 + size]); base = 20 + size + 8

    def view(i):
        a = doc['accessors'][i]; v = doc['bufferViews'][a['bufferView']]; t = np.dtype(TYPE[a['componentType']]); n = N[a['type']]
        return np.ndarray((a['count'], n), t, raw, base + v.get('byteOffset', 0) + a.get('byteOffset', 0), (v.get('byteStride') or t.itemsize * n, t.itemsize))
    for node in doc['nodes']:
        if 'mesh' not in node or node['name'] not in ('l0', 'l1', 'l2'): continue
        parts = doc['meshes'][node['mesh']]['primitives']; barks = [p for p in parts if doc['materials'][p['material']]['name'].startswith('bark')]
        for p in parts:
            name = doc['materials'][p['material']]['name']; near = name.startswith('bark')
            # The surface with the trunk in it keeps its wide triangles.
            if near and (len(barks) < 2 or name != 'bark0'): continue
            if node['name'] == 'l0' and not near: continue
            P = view(p['attributes']['POSITION']); I = view(p['indices']); F = I.reshape(-1, 3).astype(int); T = P[F].astype(float)
            edge = np.linalg.norm(T - np.roll(T, 1, 1), axis=2).max(1)
            wide = np.linalg.norm(np.cross(T[:, 1] - T[:, 0], T[:, 2] - T[:, 0]), axis=1) / np.maximum(edge, 1e-9)
            bad = wide > (WIDE if near else FAR_WIDE)
            if not near:
                uv = view(p['attributes']['TEXCOORD_0'])[F][..., 1]; rows = {'l1': 7, 'l2': 6}[node['name']]
                bad &= (uv > 1 - 1 / rows).all(1) & (T[..., 1].min(1) > P[:, 1].max() * .3)
            for k in np.nonzero(bad)[0]: I[k * 3 + 1] = I[k * 3 + 2] = I[k * 3]
            print('TENTS', path.split('/')[-1], node['name'], name, int(bad.sum()), 'of', len(F))
    open(path, 'wb').write(raw)
