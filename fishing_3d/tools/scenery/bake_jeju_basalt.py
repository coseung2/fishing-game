"""Rebuild the two Jeju PBR tiers from the official four 8K CC0 JPEGs.

Usage: python -I tools/scenery/bake_jeju_basalt.py ORIGINAL_JPG_DIRECTORY [PROJECT]
Dependencies: Python 3, Pillow and numpy. No downloads, model inference or external tools.
"""
import argparse
import hashlib
from pathlib import Path

import numpy as np
from PIL import Image

ID = 'volcanic_rock_tiles'
# Provider filenames, content SHA-256 measured against files of official API size/MD5.
SOURCE = {
    'diff': 'f7a2f89811a2564023be1987f9e2ddfe1da9b852be920e1ee0d618540c0c691f',
    'nor_gl': '964dd455acf64af87a90349ab364e647958dd1c85fa626b2eec1ed9ea30a7100',
    'rough': 'b595a7170d6270f5f233e59976b1384823d9d1687f97cc53e9cb49a10ff51e66',
    'ao': '6c452fcb17b47fb953fa4a6bf156725b510c93f05284f471c3cef3c9c684fdf4',
}
# Centre coordinates in a one-eighth preview. The 240x240 native-texel
# interiors were checked against the original diffuse and occlusion: stone,
# not mortar, backing, grid or edge. Coordinates are shared by all four maps.
CENTRES = [(408,263),(683,754),(552,203),(853,886),(33,989),(346,720),(795,136),
           (363,978),(684,789),(992,549),(328,549),(517,420),(228,380),(81,583),
           (436,105),(410,769),(799,32),(795,373),(249,888),(899,201),(188,942),
           (21,419),(989,316),(596,750),(850,772),(125,308),(479,988),(77,275),
           (236,989),(431,65),(541,313),(387,373),(174,270),(843,604),(609,453),
           (556,480),(84,241),(424,615),(848,91),(27,653),(631,82),(990,764),
           (953,80),(904,931),(482,884),(419,1001),(112,29),(531,78),(381,38)]
SIZE, STEP, HALF, FADE = 2048, 128, 120, 18.0


def linear(s):
    return np.where(s <= .04045, s/12.92, ((s+.055)/1.055)**2.4)


def srgb(l):
    return np.where(l <= .0031308, 12.92*l, 1.055*np.maximum(l, 0)**(1/2.4)-.055)


def unit(v):
    return v/np.maximum(1e-6, np.linalg.norm(v, axis=2, keepdims=True))


def read_tiles(src):
    tiles = {k: [] for k in SOURCE}
    for name, sha in SOURCE.items():
        path = src / f'{ID}_{name}_8k.jpg'
        if hashlib.sha256(path.read_bytes()).hexdigest() != sha:
            raise ValueError(f'Unexpected source SHA-256: {path}')
        with Image.open(path) as im:
            if im.size != (8192, 8192):
                raise ValueError(f'Unexpected source size: {path}')
            for cx, cy in CENTRES:
                x, y = cx*8, cy*8
                patch = im.crop((x-HALF, y-HALF, x+HALF, y+HALF)).convert(
                    'RGB' if name in ('diff', 'nor_gl') else 'L')
                v = np.asarray(patch, dtype=np.float32)/255.
                if name == 'diff':
                    v = linear(v)
                elif name == 'nor_gl':
                    v = unit(v*2.-1.)
                tiles[name].append(v)
    # Ease albedo differences between cropped stones, in linear light; do
    # not paint veins, brighten waterlines, or derive other maps from colour.
    medians = np.array([np.median(t, axis=(0, 1)) for t in tiles['diff']])
    target = np.median(medians, axis=0)
    for i in range(len(CENTRES)):
        tiles['diff'][i] *= (target/np.maximum(1e-6, medians[i]))**.72
    return tiles


def synthesize(tiles):
    # The neighbours include the opposite edges of the atlas (periodic).
    rng = np.random.Generator(np.random.PCG64(209))
    patches = []
    offsets = np.arange(-HALF, HALF)
    dist = np.hypot(*np.meshgrid(offsets, offsets)).astype('float32')
    nearest = np.full((SIZE, SIZE), np.inf, np.float32)
    for gy in range(STEP//2, SIZE, STEP):
        for gx in range(STEP//2, SIZE, STEP):
            x, y = gx + int(rng.integers(-14,15)), gy + int(rng.integers(-14,15))
            ix = np.ix_((offsets+y) % SIZE, (offsets+x) % SIZE)
            i, turn = int(rng.integers(len(CENTRES))), int(rng.integers(4))
            patches.append((ix, i, turn))
            nearest[ix] = np.minimum(nearest[ix], dist)
    # Feather only a narrow boundary between nearest photographic samples.
    # RGBAO, RGB and signed GL normals get exactly the same contribution.
    acc = np.zeros((SIZE, SIZE, 8), np.float32)
    denom = np.zeros((SIZE, SIZE), np.float32)
    for ix, i, turn in patches:
        w = np.clip(1.-(dist-nearest[ix])/FADE, 0., 1.)
        w *= w*(3.-2.*w)
        rgb, norm, rough, ao = [np.rot90(tiles[k][i], turn) for k in SOURCE]
        nx, ny, nz = np.moveaxis(norm, 2, 0)
        # Rotate the tangent-space directions with the photograph (GL +Y up).
        nx, ny = [(nx, ny), (-ny, nx), (-nx, -ny), (ny, -nx)][turn]
        aligned = np.dstack((rgb, nx, ny, nz, ao, rough))
        acc[ix] += aligned*w[..., None]
        denom[ix] += w
    if np.min(denom) < .999: raise ValueError('Uncovered atlas texel')
    acc /= denom[..., None]
    return acc


def bake(src, project):
    acc = synthesize(read_tiles(src))
    for n, out in [(2048,'assets/photoreal/jeju'),(1024,'assets/materials/jeju')]:
        # Explicit box filter: linear albedo, direction vectors and scalar
        # channels are averaged separately; normals are renormalized below.
        tier = acc if n == SIZE else .25*(acc[::2,::2]+acc[1::2,::2]+acc[::2,1::2]+acc[1::2,1::2])
        d = project/out; d.mkdir(parents=True, exist_ok=True)
        aor = np.zeros((n,n,3),np.float32); aor[:,:,:2] = tier[:,:,6:8]
        for name, data in [('albedo',srgb(np.clip(tier[:,:,:3],0,1))),
                           ('normal',unit(tier[:,:,3:6])*.5+.5),('aor', aor)]:
            rgb = Image.fromarray((np.clip(data, 0, 1)*255+.5).astype('uint8'))
            path = d / f'jeju_basalt_{name}_{n//1024}k.webp'
            # Lossless for vectors/packed data: never chroma-subsample RG.
            rgb.save(path, 'WEBP', lossless=name!='albedo', quality=90, method=6)
            print(path.name, path.stat().st_size, hashlib.sha256(path.read_bytes()).hexdigest(), flush=True)


if __name__ == '__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('originals',type=Path); parser.add_argument('project',nargs='?',type=Path,
                        default=Path(__file__).resolve().parents[2]); opts=parser.parse_args()
    bake(opts.originals, opts.project)
