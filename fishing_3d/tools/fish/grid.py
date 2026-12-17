"""Draw the measuring grid over a side view, 2000 px wide with the head to the right.

blender -b --factory-startup -P tools/fish/grid.py -- <image> <grid.png> [flip] [left,upper,right,lower]

Red lines every 100 px, blue every 500 px. flip and the crop fractions must match
the "flip" and "crop" values in the species JSON.
"""
import sys
from pathlib import Path

import bpy
import numpy as np

args = sys.argv[sys.argv.index("--") + 1:]
source, target = (str(Path(a).resolve()) for a in args[:2])
crop = next(([float(v) for v in a.split(",")] for a in args[2:] if "," in a), [0, 0, 1, 1])
image = bpy.data.images.load(source)
w, h = image.size
pixels = np.array(image.pixels[:], np.float32).reshape(h, w, -1)[::-1]
pixels = pixels[int(crop[1] * h):int(crop[3] * h), int(crop[0] * w):int(crop[2] * w)]
if "flip" in args[2:]:
    pixels = pixels[:, ::-1]
part = bpy.data.images.new("part", pixels.shape[1], pixels.shape[0], alpha=True)
part.pixels.foreach_set(pixels[::-1].astype(np.float32).ravel())
W, H = 2000, round(pixels.shape[0] * 2000 / pixels.shape[1])
part.scale(W, H)
rgba = np.array(part.pixels[:], np.float32).reshape(H, W, 4)[::-1].copy()
rgba[..., :3] = rgba[..., :3] * rgba[..., 3:] + np.array([.93, .95, 1]) * (1 - rgba[..., 3:])
rgba[..., 3] = 1
for step, colour, thick in ((100, (1, 0, 0), 1), (500, (0, 0, 1), 3)):
    for k in range(0, W, step):
        rgba[:, k:k + thick, :3] = colour
    for k in range(0, H, step):
        rgba[k:k + thick, :, :3] = colour
out = bpy.data.images.new("grid", W, H)
out.pixels.foreach_set(rgba[::-1].astype(np.float32).ravel())
out.filepath_raw, out.file_format = target, "PNG"
out.save()
print("GRID", W, H)
