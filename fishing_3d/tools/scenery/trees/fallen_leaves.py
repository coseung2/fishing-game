"""The leaves that lie on the forest floor, one atlas from three scans.

    python fallen_leaves.py <originals/leaves> <fishing_3d>

ambientCG LeafSet008, 012 and 028 (CC0, the 1K-JPG zips): every leaf is cut
out of its sheet, stood upright with its stalk down and set in a cell of
fallen_color.webp and fallen_normal.webp. litter.py takes the cells by row:
maple, oak, and small toothed leaves.
"""
import io, sys, zipfile
import cv2, numpy as np
from PIL import Image

SRC, GAME = sys.argv[1:3]
CELL, COLS = 256, 6
# sheet, how many leaves, quarter turns anticlockwise that put its stalk down
SHEETS = [('028', 6, None), ('012', 6, None), ('008', 6, None)]


def sheet(n):
    z = zipfile.ZipFile(f'{SRC}/LeafSet{n}_1K-JPG.zip')
    def get(part, mode): return np.asarray(Image.open(io.BytesIO(z.read(next(x for x in z.namelist() if part in x)))).convert(mode))
    return get('_Color', 'RGB'), get('_NormalGL', 'RGB'), get('_Opacity', 'L')


color = np.zeros((CELL * len(SHEETS), CELL * COLS, 4), np.uint8)
normal = np.full((CELL * len(SHEETS), CELL * COLS, 3), (128, 128, 255), np.uint8)
for row, (n, want, _) in enumerate(SHEETS):
    c, nm, a = sheet(n)
    count, label, stat, _ = cv2.connectedComponentsWithStats((a > 100).astype(np.uint8))
    order = sorted(range(1, count), key=lambda i: -stat[i][4])[:want]
    # Bright and dark by turns, so a row holds the whole range.
    order.sort(key=lambda i: c[label == i].mean())
    for col, i in enumerate(order):
        x, y, w, h, _ = stat[i]
        m = np.where(label == i, a, 0)[y:y + h, x:x + w]
        cc, nn = c[y:y + h, x:x + w].copy(), nm[y:y + h, x:x + w].astype(np.float32) / 127.5 - 1
        # The stalk is the thin end: turn it down.
        thick = {0: (m > 100)[-h // 6:].mean(), 1: (m > 100)[:, :max(1, w // 6)].mean(), 2: (m > 100)[:h // 6].mean(), 3: (m > 100)[:, -w // 6:].mean()}
        if w > h: thick.pop(0), thick.pop(2)
        else: thick.pop(1), thick.pop(3)
        turn = min(thick, key=thick.get)
        for _ in range(turn):  # a quarter anticlockwise: left goes down
            m, cc, nn = np.rot90(m), np.rot90(cc), np.rot90(nn)
            nn = np.stack([-nn[..., 1], nn[..., 0], nn[..., 2]], -1)
        h, w = m.shape
        # Most of the stalk goes: it only shrinks the leaf in its cell.
        wide = (m > 100).sum(1); blade = np.nonzero(wide > wide.max() * .18)[0]; end = min(h, blade[-1] + max(4, h // 12))
        m, cc, nn = m[:end], cc[:end], nn[:end]; h = end
        # Colour runs out past the edge, so far mips take no black in.
        hole = (m < 200).astype(np.uint8); cc = cv2.inpaint(np.ascontiguousarray(cc), hole, 5, cv2.INPAINT_TELEA)
        k = (CELL - 12) / max(h, w); size = (max(1, round(w * k)), max(1, round(h * k)))
        cc, m, nn = (cv2.resize(np.ascontiguousarray(v), size, interpolation=cv2.INTER_AREA) for v in (cc, m, nn))
        ox, oy = col * CELL + (CELL - size[0]) // 2, row * CELL + (CELL - size[1]) // 2
        cell = color[row * CELL:(row + 1) * CELL, col * CELL:(col + 1) * CELL]; cell[..., :3] = np.median(cc.reshape(-1, 3), 0)
        color[oy:oy + size[1], ox:ox + size[0]] = np.dstack([cc, m])
        nn /= np.linalg.norm(nn, axis=2, keepdims=True) + 1e-6
        inside = m[..., None] > 60
        normal[oy:oy + size[1], ox:ox + size[0]] = np.where(inside, (nn * 127.5 + 127.5).clip(0, 255), (128, 128, 255)).astype(np.uint8)
        print('LEAF', n, col, 'turn', turn, 'size', size)
out = GAME + '/assets/photoreal/understory/fallen_'
Image.fromarray(color).save(out + 'color.webp', quality=92, method=6, exact=True)
Image.fromarray(normal).save(out + 'normal.webp', quality=92, method=6)
