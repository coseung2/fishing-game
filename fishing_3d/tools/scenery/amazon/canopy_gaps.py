"""Where the sun gets through a closed crown: a tile of 40 m, white where open.
python tools/scenery/amazon/canopy_gaps.py assets/photoreal/amazon_blackwater/trees/canopy_gaps.png"""
import sys
import numpy as np
from PIL import Image

N = 512
rng = np.random.default_rng(90616)


def blot(cells):
    g = rng.random((cells, cells))
    t = np.arange(N) / N * cells
    c = t.astype(int)
    f = t - c
    f = f * f * (3 - 2 * f)
    a, b = c % cells, (c + 1) % cells
    y, x = f[:, None], f[None, :]
    return (g[np.ix_(a, a)] * (1 - x) + g[np.ix_(a, b)] * x) * (1 - y) + (g[np.ix_(b, a)] * (1 - x) + g[np.ix_(b, b)] * x) * y


# Gaps a few paces apart, each a cluster of flecks.
field = .52 * blot(6) + .36 * blot(34) + .12 * blot(110)
# Half grey is the edge: an eighth of the canopy is open.
edge = np.quantile(field, .875)
Image.fromarray(np.clip((.5 + (field - edge) * 4) * 255, 0, 255).astype('uint8'), 'L').save(sys.argv[1], optimize=True)
print('open share', float((field > edge).mean()))
