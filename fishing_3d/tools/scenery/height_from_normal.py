"""A scan's height from its normal map, for scans that came without one.

    python height_from_normal.py <scan>_nor.webp <scan>_height.webp

The slopes are integrated over the whole tile at once (Frankot-Chellappa), so
the result repeats as the scan does. OpenGL normals: green points up the picture.
"""
import sys
import numpy as np
from PIL import Image

n = np.asarray(Image.open(sys.argv[1]).convert('RGB'), float) / 127.5 - 1
z = np.maximum(n[..., 2], .2)
p, q = -n[..., 0] / z, n[..., 1] / z
h, w = p.shape
u, v = np.meshgrid(np.fft.fftfreq(w) * 2 * np.pi, np.fft.fftfreq(h) * 2 * np.pi)
d = u * u + v * v
d[0, 0] = 1
f = (-1j * u * np.fft.fft2(p) - 1j * v * np.fft.fft2(q)) / d
f[0, 0] = 0
# The longest waves are the scan's own bow, not stones.
f *= 1 - np.exp(-d / (2 * (2 * np.pi * 3 / w) ** 2))
a = np.real(np.fft.ifft2(f))
lo, hi = np.percentile(a, [1, 99])
a = np.clip((a - lo) / (hi - lo), 0, 1)
Image.fromarray((a * 255).astype('uint8')).resize((1024, 1024), Image.LANCZOS).save(sys.argv[2], quality=92)
print('height', a.mean().round(3), a.std().round(3))
