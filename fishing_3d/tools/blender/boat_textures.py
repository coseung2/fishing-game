"""Weathering textures for the charter boat: tileable, used triplanar in Godot.

python tools/blender/boat_textures.py assets/materials
"""
import sys, numpy as np
from PIL import Image
out = sys.argv[1]; S = 1024; rng = np.random.default_rng(7)

def noise(octaves, base):
    acc = np.zeros((S, S)); amp = 1.0
    for o in range(octaves):
        n = base * 2**o
        g = rng.random((n, n))
        g = np.kron(g, np.ones((S//n, S//n)))
        # Smooth by wrapping box blur to keep it tileable.
        k = max(1, S//n//2)
        for ax in (0, 1):
            g = sum(np.roll(g, s, ax) for s in range(-k, k+1)) / (2*k+1)
        acc += g*amp; amp *= .5
    acc -= acc.min(); return acc/acc.max()

def blur_y(a, k):
    return sum(np.roll(a, s, 0) for s in range(0, k)) / k

mott = noise(5, 4)
# Drips: thin vertical runs starting at random rows, fading downward.
drips = np.zeros((S, S))
for _ in range(140):
    x = rng.integers(S); y = rng.integers(S); ln = rng.integers(40, 380); w = rng.integers(1, 4)
    ys = (y + np.arange(ln)) % S
    fade = np.linspace(1, 0, ln)**1.5 * rng.uniform(.3, 1)
    for dx in range(w): drips[ys, (x+dx) % S] = np.maximum(drips[ys, (x+dx) % S], fade)
drips = blur_y(drips, 6)
# Scratches: short diagonal hairlines.
scr = np.zeros((S, S))
for _ in range(500):
    x, y = rng.integers(S, size=2); ln = rng.integers(8, 60); a = rng.uniform(0, np.pi)
    t = np.arange(ln); xs = (x + t*np.cos(a)).astype(int) % S; ys = (y + t*np.sin(a)).astype(int) % S
    scr[ys, xs] = rng.uniform(.3, 1)

# Gelcoat: off-white, faintly yellowed and grey in patches, brown drips.
white = np.array([.93, .92, .89])
c = white[None, None, :] * (.93 + .07*mott[..., None])
c = c*(1-.35*drips[..., None]) + np.array([.45, .36, .28])[None, None, :]*.25*drips[..., None]
c = c*(1-.12*scr[..., None])
Image.fromarray((np.clip(c, 0, 1)**(1/1.0)*255).astype(np.uint8)).save(f'{out}/boat_gelcoat_diff.webp', quality=88)
# Roughness: chalky, oxidised patches rougher, drips rougher, scratches rougher.
r = np.clip(.28 + .3*mott**2 + .3*drips + .25*scr, 0, 1)
Image.fromarray((r*255).astype(np.uint8)).convert('RGB').save(f'{out}/boat_gelcoat_rough.webp', quality=88)
# Normal from a height of fine orange peel + scratches.
h = .6*noise(3, 64) - .8*scr + .2*mott
gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * 2.0; gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * 2.0
n = np.dstack([-gx, gy, np.ones_like(h)]); n /= np.linalg.norm(n, axis=2, keepdims=True)
Image.fromarray(((n*.5+.5)*255).astype(np.uint8)).save(f'{out}/boat_gelcoat_nor.webp', quality=90)
# Antifouling and waterline: slimy greens and browns.
g = noise(5, 8)
c = np.array([.16, .12, .08])[None, None, :]*(1-g[..., None]) + np.array([.17, .22, .1])[None, None, :]*g[..., None]
Image.fromarray((np.clip(c, 0, 1)*255).astype(np.uint8)).save(f'{out}/boat_antifoul_diff.webp', quality=88)
print('textures ok')
