"""Convert the two original measured Poly Haven Displacement PNGs, not their colour or normal maps.
python bake_relief.py /path/to/originals /path/to/fishing_3d/assets/photoreal/fuji/ground
Requires numpy and Pillow. Filenames, original bytes and source hashes are pinned.
"""
from pathlib import Path
from argparse import ArgumentParser
from hashlib import sha256

import numpy as np
from PIL import Image

SOURCES = {
    "bicolour_gravel": "e53124a4cbdd527d07815fdd39c8a2b1885bf2387a7da30657b7ef7e157de4f0",
    "forest_leaves_02": "c5d626de38deda9fcbdb00f53f1898698bef11d264b8a2bdeb4fdcd42d399e90",
}


def bake(originals, out):
    out.mkdir(parents=True, exist_ok=True)
    for name, expected in SOURCES.items():
        src = originals / f"{name}_disp_1k.png"
        if sha256(src.read_bytes()).hexdigest() != expected:
            raise ValueError(f"Wrong source file: {src}")
        with Image.open(src) as image:
            heights = np.asarray(image)
        if heights.shape != (1024, 1024) or heights.dtype != np.uint16:
            raise ValueError(f"Expected 16-bit 1024² data: {src}")
        lo, hi = np.percentile(heights, [.5, 99.5])
        sample = np.rint(255 * np.clip((heights.astype(float) - lo) / (hi - lo), 0, 1)).astype("uint8")
        dst = out / f"{name}_height.webp"
        Image.fromarray(sample).save(dst, format="WEBP", lossless=True, method=6)
        assert np.array_equal(sample, np.asarray(Image.open(dst).convert("L")))
        print(name, "16-bit endpoints", lo, hi, "output", dst.stat().st_size, sha256(dst.read_bytes()).hexdigest())


if __name__ == "__main__":
    p = ArgumentParser(description=__doc__)
    p.add_argument("originals", type=Path)
    p.add_argument("out", type=Path)
    args = p.parse_args()
    bake(args.originals, args.out)
