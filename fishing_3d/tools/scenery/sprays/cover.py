#!/usr/bin/env python3
"""Checks tree GLBs whose leaves are spray cards: the solid wood is closed and
wound outward, every card carries unit normals, and each lighter mesh covers as
much sky as the one it takes over from (a wood must not thin out with distance).

  read(glb)                         -> levels of (name, pos, normal, uv, colour, faces)
  wood(surface)                     -> faults of a solid
  silhouette(level, alphas, ...)    -> how much of each pixel a level covers
A picture of cards on the processor, for comparing meshes: not a render.
"""
import json
import math
import struct

import cv2
import numpy as np


def read(path):
    raw = path.read_bytes()
    length = struct.unpack_from('<I', raw, 12)[0]
    g = json.loads(raw[20:20 + length])
    buf = raw[28 + length:]

    def get(i):
        a = g['accessors'][i]
        v = g['bufferViews'][a['bufferView']]
        t = {5121: 'u1', 5123: '<u2', 5125: '<u4', 5126: '<f4'}[a['componentType']]
        n = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4}[a['type']]
        return np.frombuffer(buf, t, a['count'] * n, v.get('byteOffset', 0) + a.get('byteOffset', 0)).reshape(-1, n)
    names = [m['name'] for m in g['materials']]
    return {m['name']: [(names[p['material']], *(get(p['attributes'][k]) for k in ('POSITION', 'NORMAL', 'TEXCOORD_0', 'COLOR_0')), get(p['indices']).reshape(-1, 3))
                        for p in m['primitives']] for m in g['meshes'] if m['name'] != 'shade'}


def wood(surface):
    """Welded edges that do not pair up, faces against their normals, and the
    signed volume (positive when wound outward)."""
    _, p, n, _, _, f = surface
    _, ids = np.unique(p, axis=0, return_inverse=True)
    faces = ids.reshape(-1)[f]
    cross = np.cross(p[f[:, 1]] - p[f[:, 0]], p[f[:, 2]] - p[f[:, 0]])
    edges = np.concatenate([faces[:, [0, 1]], faces[:, [1, 2]], faces[:, [2, 0]]])
    sign = np.where(edges[:, 0] < edges[:, 1], 1, -1)
    _, at = np.unique(np.sort(edges, 1), axis=0, return_inverse=True)
    against = (np.sum(cross * (n[f[:, 0]] + n[f[:, 1]] + n[f[:, 2]]), 1) < -1e-7).mean()
    return {'open_or_turned_edges': int((np.bincount(at.reshape(-1), weights=sign) != 0).sum()),
            'against_normals': round(float(against), 4),
            'volume_m3': round(float((p[f[:, 0]] * np.cross(p[f[:, 1]], p[f[:, 2]])).sum() / 6), 3)}


def silhouette(level, alphas, azimuth, scale, frame, only_leaves=False, share=1.):
    """alphas: material name -> 0..1 cover picture at about this scale."""
    a = math.radians(azimuth)
    right = np.array((math.cos(a), 0, -math.sin(a)))
    size = int(frame * scale)
    out = np.zeros((size, size), np.float32)
    for name, p, _, uv, col, f in level:
        xy = np.stack((p @ right * scale + size / 2, size * .96 - p[:, 1] * scale), 1).astype(np.float32)
        alpha = alphas.get(name)
        if alpha is None:
            if not only_leaves:
                for t in xy[f]:
                    cv2.fillConvexPoly(out, np.round(t * 16).astype(np.int32), 1., cv2.LINE_AA, 4)
            continue
        h, w = alpha.shape
        tex = uv * np.array((w, h), np.float32)
        for tri in f:
            if col[tri[0], 2] / 255. > share and name.startswith('Beard'):
                continue
            d = xy[tri]
            s = tex[tri].astype(np.float32)
            lo = np.floor(d.min(0)).astype(int) - 1
            hi = np.ceil(d.max(0)).astype(int) + 2
            lo, hi = np.maximum(lo, 0), np.minimum(hi, size)
            if np.any(hi <= lo) or abs(np.cross(np.append(d[1] - d[0], 0), np.append(d[2] - d[0], 0))[2]) < .05:
                continue
            m = cv2.getAffineTransform(s, d - lo.astype(np.float32))
            box = (int(hi[0] - lo[0]), int(hi[1] - lo[1]))
            got = cv2.warpAffine(alpha, m, box, flags=cv2.INTER_LINEAR)
            stencil = np.zeros((box[1], box[0]), np.float32)
            cv2.fillConvexPoly(stencil, np.round((d - lo) * 16).astype(np.int32), 1., cv2.LINE_8, 4)
            part = out[lo[1]:hi[1], lo[0]:hi[0]]
            np.maximum(part, got * stencil, out=part)
    return out


def cover(path, keep, cut=.4, frame=30., turns=(0, 60, 120), scale=30, picture=None, share=1.):
    """Covered square metres of every level, from the side, in several turns.
    keep: material name -> (alpha picture path, per level) function."""
    rows = []
    sheet = []
    for name, level in read(path).items():
        alphas = keep(name)
        area = []
        for t in turns:
            s = silhouette(level, alphas, t, scale, frame, share=share)
            area.append(float(s.sum()) / scale ** 2)
            if t == turns[0]:
                sheet.append(s)
        rows.append(round(float(np.mean(area)), 2))
    if picture:
        cv2.imwrite(str(picture), (255 - np.hstack(sheet) * 255).clip(0, 255).astype('u1'))
    return rows
