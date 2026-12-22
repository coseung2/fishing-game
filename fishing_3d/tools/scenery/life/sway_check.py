"""Do plants side by side move apart, and does it stay so? The formulas of
maps/Wind.gdshaderinc (wind_sway) for 40 grasses in one square metre, after
10 s and after 30 min of play. Fails when neighbours move together or when
their tips speed up with the time played. Needs numpy.

    python sway_check.py
"""
import numpy as np

W = np.array([.72, .68]); W /= np.hypot(*W)
def f(x): return x - np.floor(x)
def h(x): return f(np.sin(x * 127.1) * 43758.5453)
def wn(x):
    i, u = np.floor(x), f(x); u = u * u * (3 - 2 * u); return h(i) * (1 - u) + h(i + 1) * u
def gust(x, z, t):
    s = t * .32 - (x * W[0] + z * W[1]) * .04
    return np.clip(wn(s) * .62 + wn(s * 2.3 + 7) * .28 + wn(s * 5.3 + 3) * .1, 0, 1)
def own(x, z):
    p = f(np.array([x, z, x, z]) * np.array([.1031, .1030, .0973, .1099]) * 37); p = p + np.dot(p, p[[3, 2, 0, 1]] + 33.33)
    return f((p[[0, 0, 1, 2]] + p[[1, 2, 2, 3]]) * p[[2, 1, 3, 0]])
def patch(x, z, t):
    q = np.array([x - W[0] * t * 1.9, z - W[1] * t * 1.9]) * .17; i = np.floor(q); u = q - i; u = u * u * (3 - 2 * u)
    H = lambda a, b: h(a + b * 57)
    return (H(i[0], i[1]) * (1 - u[0]) + H(i[0] + 1, i[1]) * u[0]) * (1 - u[1]) + (H(i[0], i[1] + 1) * (1 - u[0]) + H(i[0] + 1, i[1] + 1) * u[0]) * u[1]
def sway(x, z, t, tall=.4):
    o = own(x, z); l = t - .1 - o[0] * 2.4; g = gust(x, z, l) * (.45 + 1.1 * patch(x, z, l))
    b = 3 / max(tall, .12) ** .3 * (.7 + .7 * o[1]); p = o[2] * 6.2832
    r = .55 * np.sin(t * b + p) + .3 * np.sin(t * b * 1.37 + p * 2.3) + .25 * np.sin(t * b * .41 + p * .7)
    c = .6 * np.sin(t * b * .83 + p * 1.7) + .4 * np.sin(t * b * 1.21 + p * 3.1)
    a = (o[3] - .5) * 1.1; d = [W[0] * np.cos(a) - W[1] * np.sin(a), W[0] * np.sin(a) + W[1] * np.cos(a)]
    k = .62 + .83 * f(o[0] + o[3]); L = .14 + g * (.85 + .95 * r) + .17 * r; C = c * (.10 + .62 * g)
    return (d[0] * L - d[1] * C) * k, (d[1] * L + d[0] * C) * k

P = np.random.default_rng(1).uniform(10, 11, (40, 2)); seen = []
for t0 in (10, 1800):
    t = np.arange(t0, t0 + 40, 1 / 60)
    X, Z = np.array([sway(x, z, t) for x, z in P]).transpose(1, 0, 2)
    c = np.corrcoef(X)[np.triu_indices(40, 1)].mean()
    v = np.median(np.hypot(np.gradient(X, 1 / 60, axis=1), np.gradient(Z, 1 / 60, axis=1)))
    seen.append((c, v)); print('SWAY after %4d s: neighbours correlate %.2f, tip speed %.2f, lean %.2f' % (t0, c, v, np.hypot(X, Z).mean()))
ok = all(c < .3 for c, _ in seen) and seen[1][1] < seen[0][1] * 1.4
print('SWAY', 'OK' if ok else 'FAIL'); raise SystemExit(0 if ok else 1)
