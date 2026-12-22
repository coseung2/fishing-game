"""Eroded hill country round a place, baked to a height grid the game meshes.

    python hills_bake.py <out dir> <name> [seed]

Writes <name>_dem.bin (uint16 decimetres) and <name>_dem.json. Folded ridges,
then rain: 900,000 droplets cut the gullies and lay the fans, and slopes too
steep to stand slump. The middle is left low for the place's own basin.
"""
import json, os, sys
import numpy as np
from numba import njit

OUT, NAME = sys.argv[1], sys.argv[2]
SEED = int(sys.argv[3]) if len(sys.argv) > 3 else 1287
N, CELL = 768, 4.0


def noise(n, period, rng):
    k = n//period+3; g = rng.standard_normal((k, k, 2)); g /= np.linalg.norm(g, axis=2, keepdims=True)
    t = np.arange(n)/period; i = t.astype(int); f = t-i; u = f*f*f*(f*(f*6-15)+10)
    X, Y = np.meshgrid(f, f); I, J = np.meshgrid(i, i); a, b = np.meshgrid(u, u)
    d = lambda x, y: g[J+y, I+x, 0]*(X-x)+g[J+y, I+x, 1]*(Y-y)
    return (d(0, 0)*(1-a)+d(1, 0)*a)*(1-b)+(d(0, 1)*(1-a)+d(1, 1)*a)*b


@njit(cache=True)
def rain(h, count, seed):
    np.random.seed(seed); n = h.shape[0]
    for _ in range(count):
        x, y = np.random.random()*(n-3)+1, np.random.random()*(n-3)+1
        dx = dy = 0.0; v, w, s = 1.0, 1.0, 0.0
        for _s in range(70):
            i, j = int(x), int(y); u, t = x-i, y-j
            a, b, c, d = h[j, i], h[j, i+1], h[j+1, i], h[j+1, i+1]
            gx = (b-a)*(1-t)+(d-c)*t; gy = (c-a)*(1-u)+(d-b)*u
            z = a*(1-u)*(1-t)+b*u*(1-t)+c*(1-u)*t+d*u*t
            dx = dx*.12-gx*.88; dy = dy*.12-gy*.88; l = (dx*dx+dy*dy)**.5
            if l < 1e-6: break
            dx /= l; dy /= l; x += dx; y += dy
            if x < 1 or y < 1 or x >= n-2 or y >= n-2: break
            i2, j2 = int(x), int(y); p, q = x-i2, y-j2
            z2 = h[j2, i2]*(1-p)*(1-q)+h[j2, i2+1]*p*(1-q)+h[j2+1, i2]*(1-p)*q+h[j2+1, i2+1]*p*q
            dz = z2-z; cap = max(-dz, .01)*v*w*5.0
            if s > cap or dz > 0:
                e = min(dz, s) if dz > 0 else (s-cap)*.28
                s -= e
                h[j, i] += e*(1-u)*(1-t); h[j, i+1] += e*u*(1-t); h[j+1, i] += e*(1-u)*t; h[j+1, i+1] += e*u*t
            else:
                e = min((cap-s)*.26, -dz)
                for jj in range(max(0, j-1), min(n, j+3)):
                    for ii in range(max(0, i-1), min(n, i+3)):
                        k = max(0.0, 2.0-((ii-x+dx)**2+(jj-y+dy)**2)**.5)
                        h[jj, ii] -= e*k*.12
                s += e
            v = max(.05, (v*v-dz*.35))**.5 if v*v-dz*.35 > 0 else .05
            v = min(v, 4.0); w *= .982


@njit(cache=True)
def slump(h, limit, steps):
    n = h.shape[0]
    for _ in range(steps):
        for j in range(1, n-1):
            for i in range(1, n-1):
                for dj, di in ((0, 1), (1, 0), (0, -1), (-1, 0)):
                    d = h[j, i]-h[j+dj, i+di]-limit
                    if d > 0: h[j, i] -= d*.2; h[j+dj, i+di] += d*.2


rng = np.random.default_rng(SEED)
c = (np.arange(N)-(N-1)/2)*CELL; X, Z = np.meshgrid(c, c); R = np.hypot(X, Z)
wx, wz = noise(N, 150, rng)*42, noise(N, 150, rng)*42
def bend(a):
    import cv2
    m, k = np.meshgrid(np.arange(N, dtype=np.float32), np.arange(N, dtype=np.float32))
    return cv2.remap(a.astype(np.float32), m+wx.astype(np.float32), k+wz.astype(np.float32), cv2.INTER_CUBIC, borderMode=cv2.BORDER_REFLECT)
ridge = np.zeros((N, N)); amp, gate = 1.0, 1.0
for p in (128, 64, 32, 16, 8):
    r = 1-np.abs(bend(noise(N, p, rng)))*1.45; r = r.clip(0, 1)**1.5; ridge += r*amp*gate; gate = (.25+r*.95).clip(0, 1); amp *= .52
ridge = (ridge-ridge.min())/(np.percentile(ridge, 99.7)-ridge.min())
broad = noise(N, 260, rng); broad = (broad-broad.min())/np.ptp(broad)
rise = np.clip((R-150)/620, 0, 1); rise = rise*rise*(3-2*rise)
h = 18+rise*(40+245*(1.1*np.tanh(ridge/.95))**1.5*(.5+.8*broad))+ridge*46*np.clip((R-130)/200, 0, 1)
h = h.astype(np.float64); rain(h, 900000, SEED); slump(h, CELL*.72, 40)
import cv2
h = h*.35+cv2.GaussianBlur(h, (0, 0), 1.6)*.65
h = np.clip(h, 0, 6000)
os.makedirs(OUT, exist_ok=True)
(h*10).round().astype('<u2').tofile(os.path.join(OUT, NAME+'_dem.bin'))
json.dump({'grid': N, 'cell_m': CELL, 'base_m': 0.0, 'generator': 'tools/scenery/hills_bake.py', 'seed': SEED}, open(os.path.join(OUT, NAME+'_dem.json'), 'w'))
import cv2
gy, gx = np.gradient(h, CELL); l = ((-gx*.6+gy*.35+.7)/np.sqrt(gx**2+gy**2+1)).clip(0, 1)
cv2.imwrite(os.path.join(os.environ.get('TEMP', '.'), NAME+'_relief.png'), (l*255).astype(np.uint8))
print('relief', h.min().round(1), h.max().round(1), 'near', h[R < 160].max().round(1))
