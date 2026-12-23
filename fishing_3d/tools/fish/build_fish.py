"""Model one fish in Blender from a licensed side photograph.

blender -b --factory-startup -P tools/fish/build_fish.py -- <spec.json> <photo> <output folder>

Writes <name>.glb (body, eyes, fins, bones, Swim and Hover), <name>_body.webp,
<name>_normal.webp and <name>_fins.webp. The spec measures the photo in pixels
after scaling it to photo_width and turning the head to the right. The result is
one unit long, head toward +X, centred on x = 0.

With "-" for the photo only the .glb is made, from the spec and the size of the
fin sheet already in the output folder: for a changed outline, mouth or gill
cover when the photograph is gone (skinmap.py works on the skin itself).
"""
import json
import math
import sys
from pathlib import Path

import bmesh
import bpy
import numpy as np
from mathutils import Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
from fin_tone import lift

spec_path, photo, out = sys.argv[sys.argv.index("--") + 1:]
SKIN = photo != "-"  # Is there a photograph to paint from?
spec_path, photo, out = [Path(p).resolve() for p in (spec_path, photo, out)]
spec = json.loads(spec_path.read_text(encoding="utf-8"))
name = spec["name"]
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene


# ---- photograph -> textures -------------------------------------------------
def blur(a, r):
    """Separable box blur, twice, with edge padding."""
    for axis in (0, 1, 0, 1):
        pad = [(0, 0)] * a.ndim
        pad[axis] = (r + 1, r)
        c = np.cumsum(np.pad(a, pad, mode="edge"), axis=axis)
        n = a.shape[axis]
        a = (np.take(c, range(2 * r + 1, 2 * r + 1 + n), axis) - np.take(c, range(0, n), axis)) / (2 * r + 1)
    return a


def inside(poly, xx, yy):
    hit = np.zeros(xx.shape, bool)
    for (x1, y1), (x2, y2) in zip(poly, poly[1:] + poly[:1]):
        if y1 != y2:
            cross = (x2 - x1) * (yy - y1) / (y2 - y1) + x1
            hit ^= ((y1 > yy) != (y2 > yy)) & (xx < cross)
    return hit


W = spec["photo_width"]
at = lambda key, x: np.interp(x, *np.array(spec[key], float).T)
tail_x = min(p[0] for f in spec["fins"].values() for p in f["polygon"])
nose_x = spec["top"][-1][0]
if SKIN:
    img = bpy.data.images.load(str(photo))
    if "crop" in spec:
        w, h = img.size
        left, upper, right, lower = spec["crop"]
        part = np.array(img.pixels[:], np.float32).reshape(h, w, -1)[::-1]
        part = part[int(upper * h):int(lower * h), int(left * w):int(right * w)][::-1]
        img = bpy.data.images.new("crop", part.shape[1], part.shape[0])
        img.pixels.foreach_set(part.astype(np.float32).ravel())
    H = round(img.size[1] * W / img.size[0])
    img.scale(W, H)
    raw = np.array(img.pixels[:], np.float32).reshape(H, W, img.channels)[::-1].copy()
    if spec["flip"]:
        raw = raw[:, ::-1].copy()
    rgb = raw[..., :3].copy()
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)

    # Fins: keep what differs from the backdrop, inside each measured region.
    if spec.get("cutout"):
        differs = raw[..., 3].copy()
        # An open jaw shows the dark of the mouth, not the removed backdrop.
        rgb = rgb * differs[..., None] + np.array([.13, .07, .06], np.float32) * (1 - differs[..., None])
    else:
        background = np.array(spec["background"], np.float32)
        differs = np.clip((np.abs(rgb - background).max(2) - .10) / .16, 0, 1)
        closed = 1 - blur(np.clip(1 - blur(differs, 3) * 1.6, 0, 1), 2)
        differs = np.maximum(differs, np.clip(closed * 1.4 - .4, 0, 1))
    alpha = np.zeros((H, W), np.float32)
    whole = np.ones((H, W), np.float32)
    if spec.get("cutout"):  # Solid closes thin membrane; it must not paint the empty backdrop.
        closed = 1 - blur(np.clip(1 - blur(differs, 3) * 1.6, 0, 1), 2)
        whole = np.maximum(np.clip(differs * 3, 0, 1), np.clip(closed * 1.4 - .4, 0, 1))
    for fin in spec["fins"].values():
        area = blur(inside(fin["polygon"], xx, yy).astype(np.float32), 1)
        alpha = np.maximum(alpha, area * (whole if fin.get("solid") else differs))
    solid = ((alpha > .85) & ((differs > .85) | (not spec.get("cutout")))).astype(np.float32)
    fin_rgb, weight = rgb * solid[..., None], solid
    for r in (2, 5, 14, 40):
        b, w = blur(fin_rgb, r), blur(weight, r)
        gap = (weight < .5) & (w > 1e-3)
        fin_rgb[gap] = b[gap] / w[gap, None]
        weight = np.where(gap, 1, weight)

    # Body: paint the near pectoral out with neighbouring scales.
    body = rgb.copy()
    for patch in spec.get("clone", []):
        dx, dy = patch["offset"]
        mask = blur(inside(patch["polygon"], xx, yy).astype(np.float32), 5)[..., None]
        src = body[np.clip(yy + dy, 0, H - 1).astype(int), np.clip(xx + dx, 0, W - 1).astype(int)]
        body = body * (1 - mask) + src * mask

    # Let the skin colour run past the outline, so no backdrop or fin tints the rim.
    outside = (yy < at("top", xx[0]) + 5) | (yy > at("bottom", xx[0]) - 5)
    outside |= (xx < spec["top"][0][0] + 5) | (xx > spec["top"][-1][0] - 4)
    if spec.get("cutout"):
        outside |= (raw[..., 3] < .6) & (xx < spec["scales_end"])
    body[outside] = np.nan
    for r in (3, 9, 27):
        known = ~np.isnan(body[..., 0])
        spread = blur(np.nan_to_num(body), r) / np.maximum(blur(known.astype(np.float32), r), 1e-6)[..., None]
        reach = blur(known.astype(np.float32), r) > 1e-3
        body = np.where((~known & reach)[..., None], spread, body)
    body = np.nan_to_num(body, nan=.2).astype(np.float32)


def to_mouth(px, py):
    """Distance in photo pixels from the line where the lips meet."""
    best = np.full(np.broadcast(px, py).shape, 1e9)
    line = spec["mouth"]
    for (ax, ay), (bx, by) in zip(line, line[1:]):
        f = np.clip(((px - ax) * (bx - ax) + (py - ay) * (by - ay)) / ((bx - ax) ** 2 + (by - ay) ** 2), 0, 1)
        best = np.minimum(best, np.hypot(px - ax - f * (bx - ax), py - ay - f * (by - ay)))
    return best


def section(px, angle):
    """Solid cross-section: angle runs from the back (0) down one flank to the belly (pi)."""
    hi, lo = at("top", px), at("bottom", px)
    t = np.cos(angle)
    ridge = 1 - .16 * np.clip(t, 0, 1) ** 2
    reach = at("half_width", px) * np.sin(angle) ** .92 * ridge
    py = (hi + lo) / 2 - t * (lo - hi) / 2
    gap = to_mouth(px, py)
    relief = 5 * np.exp(-((gap - 8) / 5) ** 2) - 7 * np.exp(-(gap / 4) ** 2)
    return py, np.maximum(0, reach + relief * np.clip(reach / 12, 0, 1))


# Lengthwise positions are spaced by distance along the skin, so the snout
# gets its own texels instead of a smear.
start = spec["top"][0][0]
fine = np.linspace(start, nose_x, 4000)
profile = np.hypot(at("half_width", fine), (at("bottom", fine) - at("top", fine)) / 2)
along = np.concatenate([[0], np.cumsum(np.hypot(np.diff(fine), np.diff(profile)))])
along /= along[-1]
x_at = lambda u: np.interp(u, along, fine)
ANGLES = np.linspace(0, math.pi, 400)


def around(px):
    """Skin distance from the back midline for every sample angle at px."""
    py, reach = section(np.full(ANGLES.shape, float(px)), ANGLES)
    return np.concatenate([[0], np.cumsum(np.hypot(np.diff(py), np.diff(reach)))]), py, reach


if SKIN:
    # Paint the whole skin, back midline to belly midline. The photograph covers
    # the flank. Where the surface turns away from the camera, carry the scale
    # pattern on at true size over the flank's own edge colour.
    TW, TH = 1536, 768
    smooth = blur(body, 16)
    detail = body / np.maximum(smooth, .03)
    grain = body - blur(body, 2)
    skin = np.zeros((TH, TW, 3), np.float32)
    look = lambda a, x, y: a[np.clip(np.rint(y), 0, H - 1).astype(int), np.clip(np.rint(x), 0, W - 1).astype(int)]
    head_from = spec["scales_end"]
    for col in range(TW):
        px = x_at((col + .5) / TW)
        arc, py, reach = around(px)
        s = (np.arange(TH) + .5) / TH * arc[-1]
        y = np.interp(s, arc, py)
        facing = np.abs(np.gradient(y, s))  # 1 on the flank, 0 on back and belly
        seen = np.where(facing > .62)[0]
        scale = np.clip((head_from - px) / 60, 0, 1)
        if len(seen) < 8:
            seen = np.array([TH // 2 - 1, TH // 2])
        first, last = s[seen[0]], s[seen[-1]]
        inner = np.clip(s, first, last)
        folded = np.where(s < first, 2 * first - s, np.where(s > last, 2 * last - s, s))
        folded = np.clip(folded, first, last)
        y_rim, y_fold = np.interp(inner, s, y), np.interp(folded, s, y)
        xs = np.full(TH, px)
        base = look(smooth, xs, np.clip(y_rim, at("top", px) + 20, max(at("top", px) + 20, at("bottom", px) - 20)))
        carried = base * (1 + (look(detail, xs, y_fold) - 1) * scale) + look(grain, np.full(TH, spec["plain_skin"][0]) + s % 60, spec["plain_skin"][1] + (col * .7 + s * .3) % 60) * (1 - scale)
        edge = np.minimum(s - first, last - s) / max(14.0, .10 * arc[-1])
        flank = np.clip(edge, 0, 1)[:, None]
        flank = flank * flank * (3 - 2 * flank)
        colour = look(body, xs, y) * flank + carried * (1 - flank)
        gape = to_mouth(xs, y)[:, None]
        lips = np.exp(-(gape / 13) ** 4) * spec.get("lip_strength", .45)
        colour = colour * (1 - lips) + np.array(spec["lip_colour"]) * lips
        skin[:, col] = colour * (1 - .85 * np.exp(-(gape / 3.6) ** 2))
    skin = np.clip(skin, 0, 1)

    grey = skin @ np.array([.3, .59, .11], np.float32)
    relief = blur(grey, 1) - blur(grey, 10)
    gx, gy = np.gradient(relief, axis=1), np.gradient(relief, axis=0)
    normal = np.dstack([-gx * 6, gy * 6, np.ones_like(gx)])
    normal /= np.linalg.norm(normal, axis=2, keepdims=True)

    # A fin that was wet and black in the photograph (fin_tone.py).
    for fin in spec["fins"].values():
        if "tone" in fin:
            fin_rgb = lift(fin_rgb, blur(inside(fin["polygon"], xx, yy).astype(np.float32), 1), fin["tone"])

    # The eyes borrow a corner of the fin sheet, at their own place in the photo.
    ex, ey = spec["eye"]["at"]
    disc = np.hypot(xx - ex, yy - ey) < spec["eye"]["radius"] + 6
    alpha[disc], fin_rgb[disc] = 1, rgb[disc]
    for strand in spec.get("strands", []):
        cx, cy = strand["colour_at"]
        dot = np.hypot(xx - cx, yy - cy) < 14
        alpha[dot], fin_rgb[dot] = 1, body[cy, cx]

margin = 24
x0, x1 = max(0, tail_x - margin), min(W, nose_x + margin)
ys = [p[1] for f in spec["fins"].values() for p in f["polygon"]] + [p[1] for p in spec["top"] + spec["bottom"]]
y0 = max(0, min(ys) - margin)
if SKIN:
    y1 = min(H, max(ys) + margin)
else:
    sheet = bpy.data.images.load(str(out / f"{name}_fins.webp"))
    y1 = y0 + sheet.size[1] * (x1 - x0) / sheet.size[0]


def save(tag, part, width, a=None):
    a = np.ones(part.shape[:2], np.float32) if a is None else a
    data = np.dstack([part, a])[::-1].astype(np.float32)
    im = bpy.data.images.new(tag, data.shape[1], data.shape[0], alpha=True)
    im.alpha_mode = "CHANNEL_PACKED"
    im.colorspace_settings.name = "sRGB" if tag != "normal" else "Non-Color"
    im.pixels.foreach_set(data.ravel())
    im.scale(width, round(data.shape[0] * width / data.shape[1]))
    im.file_format = "WEBP"
    im.filepath_raw = str(out / f"{name}_{tag}.webp")
    im.save(quality=88)


out.mkdir(parents=True, exist_ok=True)
if SKIN:
    save("body", skin, TW)
    save("normal", normal * .5 + .5, 1024)
    save("fins", np.clip(fin_rgb, 0, 1)[y0:y1, x0:x1], 1024, alpha[y0:y1, x0:x1])


# ---- geometry ---------------------------------------------------------------
LENGTH = nose_x - tail_x
MID_X = (nose_x + tail_x) / 2
MID_Y = (at("top", 1200) + at("bottom", 1200)) / 2 - (np.interp(1200, *np.array(spec["bend"], float).T) if spec.get("bend") else 0)


def place(px, py, lateral=0.0):
    """Photo pixels (and a sideways distance in the same pixels) to Blender space."""
    if spec.get("bend"):  # Straighten a fish photographed with a drooping head.
        py = py - np.interp(px, *np.array(spec["bend"], float).T)
    return Vector(((px - MID_X) / LENGTH, lateral / LENGTH, (MID_Y - py) / LENGTH))


def uv(px, py):
    return ((px - x0) / (x1 - x0), 1 - (py - y0) / (y1 - y0))


def make(tag, verts, coords, faces, flesh=None):
    mesh = bpy.data.meshes.new(tag)
    mesh.from_pydata(verts, [], faces)
    layer = mesh.uv_layers.new(name="UVMap")
    for loop in mesh.loops:
        layer.data[loop.index].uv = coords[loop.vertex_index]
    if flesh:  # A second set marks what is not skin: Skin.gdshader paints it.
        layer = mesh.uv_layers.new(name="Flesh")
        for loop in mesh.loops:
            layer.data[loop.index].uv = (flesh.get(loop.vertex_index, 0.0), 0.0)
    mesh.polygons.foreach_set("use_smooth", [True] * len(faces))
    obj = bpy.data.objects.new(tag, mesh)
    scene.collection.objects.link(obj)
    return obj


HALF = 26  # steps from back to belly on one side
stations = [x_at(u) for u in np.linspace(0, 1, 110)]
verts, coords, faces = [], [], []
# A fish whose spec says "jaw" has its mouth cut open along the line its lips
# meet in, from the corner to the snout. Towards the corner the rings lean over
# until one of their steps lies on that line, so the cut is a clean edge.
jaw = spec.get("jaw")
corner_x, corner_y = spec["mouth"][0]
# The painted lips may run past the chin at the very tip; "cut" says where to split it.
lips_at = lambda px: float(np.interp(px, *np.array((jaw or {}).get("cut", spec["mouth"]), float).T))
SPLIT, CUT = None, None  # the step on the line, the first ring cut through
if jaw:
    arc, ring_y, _ = around(corner_x)
    SPLIT = int(round(HALF * np.interp(corner_y, ring_y, arc) / arc[-1]))
    CUT = next(i for i, px in enumerate(stations) if px >= corner_x)


def step_at(px, step, arc, ring_y):
    """How far round the ring a step stands, 0 at the back and 1 at the belly."""
    even = step / HALF
    if not jaw or px <= corner_x - 130:
        return even
    lean = min(1.0, (px - corner_x + 130) / 130)
    lean = lean * lean * (3 - 2 * lean)
    line = float(np.clip(np.interp(lips_at(max(px, corner_x)), ring_y, arc) / arc[-1], .06, .94))
    fitted = line * step / SPLIT if step <= SPLIT else line + (1 - line) * (step - SPLIT) / (HALF - SPLIT)
    return even + (fitted - even) * lean


def skin_at(px, step):
    """Photo height, sideways reach and texture row of one step of the ring at px."""
    arc, ring_y, _ = around(px)
    v = step_at(px, step, arc, ring_y)
    py, reach = section(np.array([px]), np.array([np.interp(v * arc[-1], arc, ANGLES)]))
    return float(py[0]), float(reach[0]), v


# The gill cover is cut free along its own rear edge. The rings around it lean
# until one of them, GILL, lies on that edge from step TOP to step LOW.
GILL, TOP, LOW, lean_px = None, 0, 0, [0.0] * (HALF + 1)
if jaw:
    edge = np.array(jaw["edge"], float)
    middle_px = (edge[:, 0].min() + edge[:, 0].max()) / 2
    GILL = min(range(len(stations)), key=lambda n: abs(stations[n] - middle_px))
    on_edge = {}
    for step in range(1, HALF):
        px = stations[GILL]
        for _ in range(12):
            py = skin_at(px, step)[0]
            px = (px + float(np.interp(py, edge[:, 1], edge[:, 0]))) / 2
        if edge[0, 1] <= py <= edge[-1, 1]:
            on_edge[step] = px
    TOP, LOW = min(on_edge), max(on_edge)
    for step in range(HALF + 1):
        near = min(max(step, TOP), LOW)
        away = min(1.0, abs(step - near) / 6)
        lean_px[step] = (on_edge[near] - stations[GILL]) * (1 - away * away * (3 - 2 * away))
    LEAN = 2.2 * max(abs(d) for d in lean_px)
    HINGE = jaw["hinge"]
smooth01 = lambda f: min(1.0, max(0.0, f)) ** 2 * (3 - 2 * min(1.0, max(0.0, f)))
flap = lambda step: max(0.0, math.sin(math.pi * (step - TOP) / (LOW - TOP))) ** .6 if jaw and TOP < step < LOW else 0.0


def leaned(ring, step):
    if not jaw:
        return stations[ring]
    return stations[ring] + lean_px[step] * (1 - smooth01(abs(stations[ring] - stations[GILL]) / LEAN))


def raised(px, step):
    """The cover stands a little proud of the shoulder behind it."""
    return 7 * flap(step) * (1 - smooth01((px - leaned(GILL, step)) / 80))


def opens(px, step):
    """How much of the cover's swing a point of it takes, from the hinge back."""
    rear = leaned(GILL, step)
    return flap(step) * smooth01((max(HINGE, rear + 60) - px) / (max(HINGE, rear + 60) - rear))


cover = {}  # vertex -> its share of the gill bone
for i in range(len(stations)):
    # One closed ring: down the near flank, up the far one. Back and belly
    # vertices are shared, so there is no seam to open between the sides.
    rows = []
    for step in range(HALF + 1):
        px = leaned(i, step)
        py, reach, v = skin_at(px, step)
        rows.append((px, py, reach, v))
    for k in range(2 * HALF):
        side, step = (1, k) if k <= HALF else (-1, 2 * HALF - k)
        px, py, reach, v = rows[step]
        if jaw and i > GILL and flap(step) > 0:
            reach += raised(px, step)
            if opens(px, step) > 0:  # Ahead of the hinge it is the face, and may be the jaw.
                cover[len(verts)] = opens(px, step)
        verts.append(place(px, py, 0.0 if step in (0, HALF) else side * reach))
        coords.append((float(np.interp(px, fine, along)), 1 - v))
RING = 2 * HALF
chin = {}  # vertex on the lips -> its twin on the lower one
if jaw:
    for i in range(CUT + 1, len(stations)):
        for k in (SPLIT, RING - SPLIT):
            chin[i * RING + k] = len(verts)
            verts.append(verts[i * RING + k].copy())
            coords.append(coords[i * RING + k])
flesh = {}  # vertex -> 1 in the gills, .5 in the mouth
lid = {}  # vertex on the gill edge -> its twin on the cover
if jaw:
    for side in (1, -1):
        slot = lambda step: step if side > 0 else RING - step
        for step in range(TOP, LOW + 1):
            px = leaned(GILL, step)
            py, reach, v = skin_at(px, step)
            at_edge = GILL * RING + slot(step)
            lid[at_edge] = len(verts)
            cover[len(verts)] = opens(px, step)
            verts.append(place(px, py, side * (reach + raised(px, step))))
            coords.append(coords[at_edge])
        # Two sheets from the edge forward: the gills on the body, and the
        # lining of the cover. They meet at the back of the slit.
        IN = 5
        sheets = []
        for lining in (False, True):
            grid_ = []
            for step in range(TOP, LOW + 1):
                for n in range(IN + 1):
                    px = leaned(GILL, step) + n * 13
                    py, reach, _ = skin_at(px, step)
                    room = flap(step) * min(1.0, reach / 60)
                    # Where the slit closes the sheets join, a little under the skin.
                    if n and step in (TOP, LOW):
                        lateral = reach - 3
                    elif n == IN or (lining and n > 0):
                        lateral = reach + raised(px, step) - max(6 * room, 3)
                    elif lining:
                        lateral = reach + raised(px, step)
                    else:
                        lateral = reach - max(30 * room * math.sin(math.pi * .5 * min(1.0, n / 2)), 4) * (1 if n else 0)
                    grid_.append(len(verts))
                    share = opens(px, step)
                    cover[len(verts)] = share if lining or n == IN else share * smooth01((n - 2) / (IN - 2)) * .6
                    flesh[len(verts)] = 1.0
                    verts.append(place(px, py, side * lateral))
                    coords.append((n / IN, (step - TOP) / (LOW - TOP)))
            sheets.append(grid_)
        for grid_ in sheets:
            for row in range(LOW - TOP):
                for n in range(IN):
                    a = row * (IN + 1) + n
                    faces.append((grid_[a], grid_[a + 1], grid_[a + IN + 2], grid_[a + IN + 1]))
for i in range(len(stations) - 1):
    for k in range(RING):
        a, b = i * RING + k, i * RING + (k + 1) % RING
        quad = (a, a + RING, b + RING, b)
        if jaw and SPLIT <= k < RING - SPLIT:
            quad = tuple(chin.get(v, v) for v in quad)
        if jaw and i == GILL:
            quad = tuple(lid.get(v, v) for v in quad)
        faces.append(quad)
faces.append(tuple(range(RING)))
last = (len(stations) - 1) * RING
if not jaw:
    faces.append(tuple(reversed(range(last, last + RING))))
# The inside of the mouth: a roof under the upper lip and a floor over the
# lower one, meeting at the corner. The floor swells into a tongue, or one
# would look in at one side of the mouth and out at the other.
roof, floor = [], []
if jaw:
    ACROSS = 8
    for sheet, way in ((roof, 1), (floor, -1)):
        base = len(verts)
        for i in range(CUT, len(stations)):
            left, right = verts[i * RING + SPLIT], verts[i * RING + RING - SPLIT]
            px = stations[i]
            deep = min(1.0, (px - stations[CUT]) / 60)
            tall = lips_at(px) - float(at("top", px))
            for m in range(ACROSS + 1):
                f = m / ACROSS
                spot = left.lerp(right, f)
                spot.z += (.60 if way > 0 else .38) * deep * min(tall, 70) / LENGTH * math.sin(math.pi * f)
                sheet.append(len(verts))
                flesh[len(verts)] = .5
                verts.append(spot)
                coords.append((1 - (px - stations[CUT]) / (stations[-1] - stations[CUT]), f))
        wide = ACROSS + 1
        for i in range(len(stations) - CUT - 1):
            for m in range(ACROSS):
                a = base + i * wide + m
                faces.append((a, a + 1, a + wide + 1, a + wide))
    # The snout's end is two rims, each following its own sheet across. They
    # wear the skin beside the lips, not the dark crease painted on them.
    part = coords[last + SPLIT][1]
    over, under = roof[-ACROSS:-1], floor[-ACROSS:-1]
    rims = ([last + k for k in range(SPLIT + 1)] + over + [last + k for k in range(RING - SPLIT, RING)],
            [chin.get(last + k, last + k) for k in range(SPLIT, RING - SPLIT + 1)] + under[::-1])
    for rim, group in zip(rims, (roof, floor)):
        own = []
        for v in rim:
            own.append(len(verts))
            group.append(len(verts))
            level = coords[v][1] if v not in flesh else part
            verts.append(verts[v].copy())
            coords.append((.996, max(level, min(.97, part + .09)) if group is roof else min(level, max(.03, part - .09))))
        faces.append(tuple(reversed(own)))
body_obj = make("Body", verts, coords, faces, flesh)


def surface(px, py):
    """Sideways reach of the body at a photo position."""
    hi, lo = at("top", px), at("bottom", px)
    t = np.clip(((hi + lo) / 2 - py) / ((lo - hi) / 2), -1, 1)
    return float(section(np.array([float(px)]), np.array([math.acos(t)]))[1][0])


eye = spec["eye"]
verts, coords, faces = [], [], []
for side in (1, -1):
    base = len(verts)
    ex, ey = eye["at"]
    for ring in range(9):
        reach = ring / 8
        for k in range(24):
            px = ex + math.cos(math.tau * k / 24) * reach * eye["radius"]
            py = ey + math.sin(math.tau * k / 24) * reach * eye["radius"]
            lift = eye["bulge"] * math.sqrt(1 - reach ** 2) - 1.5 * reach
            verts.append(place(px, py, side * (surface(px, py) + lift)))
            coords.append(uv(px, py))
    for ring in range(8):
        for k in range(24):
            a, b = base + ring * 24 + k, base + ring * 24 + (k + 1) % 24
            faces.append((a, b, b + 24, a + 24))
eye_obj = make("Eyes", verts, coords, faces)

fin_groups = {}
barbels = {}
verts, coords, faces = [], [], []
for tag, fin in spec["fins"].items():
    poly = np.array(fin["polygon"], float)
    (ax, ay), (bx, by) = poly.min(0), poly.max(0)
    nx, ny = max(4, round((bx - ax) / 26)), max(4, round((by - ay) / 26))
    for side in ((1, -1) if fin["kind"] == "pair" else (0,)):
        base = len(verts)
        sink = 0.0
        if side and fin["bone"] != "pectoral":  # Beside the keel the belly is higher: root the fin in it.
            hx, hy = fin["hinge"]
            around_y, around_reach = section(np.full(200, float(hx)), np.linspace(math.pi / 2, math.pi, 200))
            sink = max(0.0, hy - float(np.interp(-fin["lateral"], -around_reach, around_y))) + 6
        for j in range(ny + 1):
            for i in range(nx + 1):
                px, py = ax + (bx - ax) * i / nx, ay + (by - ay) * j / ny
                lateral = 0.0
                if side:
                    hx, hy = fin["hinge"]
                    away = max(0.0, hx - px)
                    root = fin["lateral"] + (surface(hx, hy) if fin["bone"] == "pectoral" else 0)
                    lateral = root + fin["splay"][0] * away + fin["splay"][1] * max(0.0, py - hy)
                    if fin["bone"] == "pectoral":  # Never sink into the flank behind it.
                        lateral = max(lateral, surface(px, py) + 3)
                    lateral *= side
                verts.append(place(px, py - sink, lateral))
                coords.append(uv(px, py))
        for j in range(ny):
            for i in range(nx):
                a = base + j * (nx + 1) + i
                faces.append((a, a + 1, a + nx + 2, a + nx + 1))
        group = tag if not side else tag + ("_L" if side > 0 else "_R")
        fin_groups[group] = (range(base, len(verts)), fin.get("bone"))
for number, strand in enumerate(spec.get("strands", [])):  # Barbels: tapered tubes on both sides.
    line = np.array(strand["line"], float)
    knots = np.concatenate([[0], np.cumsum(np.hypot(*np.diff(line, axis=0).T))])
    for side in (1, -1):
        base, steps = len(verts), 14
        for j in range(steps + 1):
            f = j / steps
            px, py = (np.interp(f * knots[-1], knots, line[:, c]) for c in (0, 1))
            lateral = surface(*line[0]) * .9 + .30 * f * knots[-1]
            r = strand["radius"] * (1 - .5 * f)  # Finer than this it breaks into dots a cast away.
            for k in range(6):
                a = math.tau * k / 6
                verts.append(place(px + r * math.cos(a), py, side * (lateral + r * math.sin(a))))
                coords.append(uv(*(a_ + (b_ - a_) * f for a_, b_ in zip(strand["colour_at"], strand.get("colour_to", strand["colour_at"])))))
        for j in range(steps):
            for k in range(6):
                a, b = base + j * 6 + k, base + j * 6 + (k + 1) % 6
                faces.append((a, b, b + 6, a + 6))
        tag = f"strand{number}_{side}"
        fin_groups[tag] = (range(base, len(verts)), "head")
        if jaw:  # A barbel hangs from the lip it grows on and bends in two places.
            root = "jaw" if line[0][1] > lips_at(line[0][0]) else "head"
            middle = [sum((verts[base + j * 6 + k] for k in range(6)), Vector()) / 6 for j in (0, steps // 2, steps)]
            barbels[f"barbel{number}_{'L' if side > 0 else 'R'}"] = (root, middle, base, steps)
fins_obj = make("Fins", verts, coords, faces)

for obj in (body_obj, eye_obj):
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    if obj is body_obj:
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    else:  # Open caps: face each one away from the midline.
        for face in bm.faces:
            face.normal_update()
            if face.normal.y * face.calc_center_median().y < 0:
                face.normal_flip()
    bm.to_mesh(obj.data)
    bm.free()

# ---- bones and motion -------------------------------------------------------
JOINTS = [.30, .16, .02, -.11, -.23, -.335, -.42]  # x of each spine joint, head to tail
arm = bpy.data.armatures.new("Skeleton")
rig = bpy.data.objects.new("Skeleton", arm)
scene.collection.objects.link(rig)
bpy.context.view_layer.objects.active = rig
bpy.ops.object.mode_set(mode="EDIT")
lip_z = place(nose_x, (spec["top"][-1][1] + spec["bottom"][-1][1]) / 2).z


def bone(tag, head, tail, parent=None):
    b = arm.edit_bones.new(tag)
    b.head, b.tail = head, tail
    b.roll = 0
    b.parent = arm.edit_bones[parent] if parent else None


bone("head", (JOINTS[0], 0, 0), (.45, 0, 0))
bone("lip", (.5, 0, lip_z), (.53, 0, lip_z), "head")
for i, x in enumerate(JOINTS):
    tail = JOINTS[i + 1] if i + 1 < len(JOINTS) else -.5
    bone(f"spine{i}", (x, 0, 0), (tail, 0, 0), f"spine{i - 1}" if i else "head")
pec = spec["fins"].get("pectoral")
if pec:
    hx, hy = pec["hinge"]
    for tag, side in (("pectoral_L", 1), ("pectoral_R", -1)):
        root = place(hx, hy, side * (surface(hx, hy) + pec["lateral"]))
        bone(tag, root, root + Vector((-.08, 0, 0)), "head")
for tag, side in (("eye_L", 1), ("eye_R", -1)):
    root = place(*eye["at"], side * surface(*eye["at"]))
    bone(tag, root, root + Vector((.03, 0, 0)), "head")
if jaw:
    hinge = place(corner_x, corner_y)
    bone("jaw", hinge, Vector((.5, 0, hinge.z)), "head")
    for tag, side in (("gill_L", 1), ("gill_R", -1)):
        root = place(HINGE, eye["at"][1], side * surface(HINGE, eye["at"][1]))
        bone(tag, root, root + Vector((-.06, 0, 0)), "head")
    for tag, (root, middle, _, _) in barbels.items():
        bone(tag + "_a", middle[0], middle[1], root)
        bone(tag + "_b", middle[1], middle[2], tag + "_a")
bpy.ops.object.mode_set(mode="OBJECT")


def spine_weights(x):
    """Blend between neighbouring segments, centred on each joint."""
    centres = [.40] + [(a + b) / 2 for a, b in zip(JOINTS, JOINTS[1:] + [-.5])]
    names = ["head"] + [f"spine{i}" for i in range(len(JOINTS))]
    if x >= centres[0]:
        return [("head", 1.0)]
    for i in range(len(centres) - 1):
        if x >= centres[i + 1]:
            f = (centres[i] - x) / (centres[i] - centres[i + 1])
            f = f * f * (3 - 2 * f)
            return [(names[i], 1 - f), (names[i + 1], f)]
    return [(names[-1], 1.0)]


owner = {}
for tag, (indices, kind) in fin_groups.items():
    if kind in ("pectoral", "head"):
        owner.update(dict.fromkeys(indices, tag if kind == "pectoral" else "head"))
soft = lambda f: min(1.0, max(0.0, f)) ** 2 * (3 - 2 * min(1.0, max(0.0, f)))
below = set(chin.values()) | set(floor)
above = set(chin) | set(roof)


def face_weights(vertex):
    """The share of the jaw and the gill covers in one point of the head."""
    px = vertex.co.x * LENGTH + MID_X
    py = MID_Y - vertex.co.z * LENGTH
    if vertex.index in cover:
        w = cover[vertex.index]
        return [("gill_L" if vertex.co.y > 0 else "gill_R", w)] if w > .01 else []
    if vertex.index in above:
        return []
    if vertex.index in below:
        return [("jaw", 1.0)]
    ring, step = divmod(vertex.index, RING)
    if CUT < ring < len(stations):  # Past the corner the cut itself says whose a point is.
        return [("jaw", soft((px - corner_x + 90) / 130))] if SPLIT < step < RING - SPLIT else []
    under = py - (lips_at(px) if px > corner_x else corner_y + (corner_x - px) * .25)
    if under > 0:
        w = soft((px - corner_x + 90) / 130) * (1.0 if px > corner_x else soft(under / 40))
        if w > 0:
            return [("jaw", w)]
    return []


hung = {}
for tag, (_, _, base, steps) in barbels.items():
    for j in range(steps + 1):
        bent = soft((j / steps - .35) / .3)
        for k in range(6):
            hung[base + j * 6 + k] = [(tag + "_a", 1 - bent), (tag + "_b", bent)]
for obj in (body_obj, eye_obj, fins_obj):
    for vertex in obj.data.vertices:
        fixed = owner.get(vertex.index) if obj is fins_obj else None
        if obj is eye_obj:
            fixed = "eye_L" if vertex.co.y > 0 else "eye_R"
        shares = [(fixed, 1.0)] if fixed else spine_weights(vertex.co.x)
        if obj is fins_obj and vertex.index in hung:
            shares = [share for share in hung[vertex.index] if share[1] > 0]
        elif obj is body_obj and jaw:
            taken = face_weights(vertex)
            rest = 1 - sum(w for _, w in taken)
            shares = [(group, w * rest) for group, w in shares if w * rest > 0] + taken
        for group, w in shares:
            (obj.vertex_groups.get(group) or obj.vertex_groups.new(name=group)).add([vertex.index], w, "REPLACE")
    obj.parent = rig
    obj.modifiers.new("Armature", "ARMATURE").object = rig

if jaw:  # A lip left behind when the jaw drops stretches over the open mouth.
    owns = lambda index, tag: sum(g.weight for g in body_obj.data.vertices[index].groups if body_obj.vertex_groups[g.group].name == tag)
    for i in range(CUT + 1, len(stations)):
        for k in range(RING):
            lower = SPLIT < k < RING - SPLIT
            assert (owns(i * RING + k, "jaw") > .5) == lower, f"{name}: ring {i} step {k} is on the wrong lip"
    assert all(owns(index, "jaw") == 1.0 for index in below)

for tag in ("body", "eyes", "fins"):
    material = bpy.data.materials.new(tag)
    material.use_nodes = True
    material.use_backface_culling = tag != "fins"
    {"body": body_obj, "eyes": eye_obj, "fins": fins_obj}[tag].data.materials.append(material)

scene.render.fps = 24
rig.animation_data_create()


def turn(pose, angle):
    """Swing a bone sideways about the world's up axis."""
    local = pose.bone.matrix_local.to_3x3().inverted() @ Vector((0, 0, 1))
    pose.rotation_mode = "QUATERNION"
    from mathutils import Quaternion
    pose.rotation_quaternion = Quaternion(local, angle)


def action(tag, frames, sway, paddle):
    act = bpy.data.actions.new(tag)
    rig.animation_data.action = act
    for frame in range(0, frames + 1, 2):
        phase = math.tau * frame / frames
        turn(rig.pose.bones["head"], sway * .35 * math.sin(phase + .6))
        for i in range(len(JOINTS)):
            turn(rig.pose.bones[f"spine{i}"], sway * (.22 + .20 * i) * math.sin(phase - i * .62))
        for side, label in ((1, "L"), (-1, "R")):
            if f"pectoral_{label}" in rig.pose.bones:
                turn(rig.pose.bones[f"pectoral_{label}"], side * paddle * (math.sin(phase * 2 + .8) - 1) * .5)
        for pose in rig.pose.bones:
            if not pose.name.startswith(("lip", "eye", "jaw", "gill", "barbel")):  # Those are the game's to move.
                pose.keyframe_insert("rotation_quaternion", frame=frame)
    track = rig.animation_data.nla_tracks.new()
    track.name = tag
    track.strips.new(tag, 0, act).name = tag
    rig.animation_data.action = None


action("Swim", 24, .20, .10)
action("Hover", 48, .055, .30)
for pose in rig.pose.bones:
    pose.rotation_quaternion = (1, 0, 0, 0)

bpy.ops.export_scene.gltf(
    filepath=str(out / f"{name}.glb"), export_format="GLB", export_animation_mode="NLA_TRACKS",
    export_yup=True, export_apply=False, export_skins=True, export_image_format="NONE",
    export_force_sampling=False, export_optimize_animation_size=False)
if SKIN:
    bpy.ops.wm.save_as_mainfile(filepath=str(out / f"{name}.blend"))
print("FISH", name, {o.name: len(o.data.polygons) for o in (body_obj, eye_obj, fins_obj)})
