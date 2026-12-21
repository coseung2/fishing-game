"""Topmouth handoff only: compress photographed glints in the sRGB atlas."""
import hashlib
import sys
from pathlib import Path

import numpy as np
from PIL import Image

src, out = map(Path, sys.argv[1:])
if hashlib.sha256(src.read_bytes()).hexdigest() != '275f6195a5c3e52ec02d8b6f1ec90c0ce20e3c5150eb92ceca9adf3aabfa88da':
    raise ValueError('Expected the original 2026-12-18 body atlas, not a corrected copy')
rgb = np.asarray(Image.open(src).convert('RGB'), dtype=np.float32) / 255
h, w = rgb.shape[:2]
y, x = np.mgrid[:h, :w]
# Dorsal edge at row zero; roll off before the head / eye island.
def smooth(a):
    a = np.clip(a, 0, 1)
    return a * a * (3 - 2 * a)

back = (1 - smooth((y / h - .05) / .48))[:, :, None]
body = (1 - smooth((x / w - .72) / .14))[:, :, None]
luma = rgb @ np.array([.299, .587, .114], dtype=np.float32)
curve = np.interp(luma, [0, .25, .5, .72, 1], [0, .205, .415, .59, .77])
tint = np.array([.995, 1, .96]) - back * [.36, .35, .46]
color = rgb * (curve / np.maximum(luma, .001))[:, :, None] * tint
result = rgb + body * (color - rgb)
out.mkdir(parents=True, exist_ok=False)
Image.fromarray(np.rint(result.clip(0, 1)*255).astype('uint8')).save(out / 'topmouth_gudgeon_body.webp', quality=94, method=6)
