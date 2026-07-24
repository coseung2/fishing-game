from __future__ import annotations

from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter


ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "godot_fishing_aquarium" / "assets" / "ui" / "production"


def ensure() -> None:
    OUT.mkdir(parents=True, exist_ok=True)


def px_rect(draw: ImageDraw.ImageDraw, xy: tuple[int, int, int, int], fill: tuple[int, int, int, int], outline=None, width: int = 1) -> None:
    draw.rectangle(xy, fill=fill, outline=outline, width=width)


def save_title_bg() -> None:
    w, h = 1366, 768
    img = Image.new("RGBA", (w, h), (18, 34, 44, 255))
    draw = ImageDraw.Draw(img)
    for y in range(h):
        if y < 320:
            t = y / 320
            color = (
                int(50 + 46 * (1 - t)),
                int(92 + 48 * (1 - t)),
                int(118 + 64 * (1 - t)),
                255,
            )
        else:
            t = (y - 320) / (h - 320)
            color = (
                int(18 + 18 * t),
                int(91 + 30 * (1 - t)),
                int(116 + 38 * (1 - t)),
                255,
            )
        draw.line([(0, y), (w, y)], fill=color)

    # distant hills and lake bands
    for x in range(-80, w + 160, 120):
        peak = 252 + ((x // 120) % 3) * 20
        draw.polygon([(x, 330), (x + 120, peak), (x + 250, 330)], fill=(47, 91, 76, 255))
    draw.rectangle((0, 334, w, 370), fill=(94, 142, 94, 255))
    draw.rectangle((0, 370, w, h), fill=(29, 118, 146, 255))
    for y in range(404, h, 34):
        offset = (y // 34) % 2 * 36
        for x in range(-80 + offset, w, 144):
            draw.rectangle((x, y, x + 72, y + 4), fill=(128, 198, 208, 95))
            draw.rectangle((x + 86, y + 12, x + 132, y + 14), fill=(239, 250, 236, 80))

    # dock, rod, bobber, and fish silhouettes
    draw.rectangle((120, 582, 490, 622), fill=(99, 68, 43, 255))
    for x in range(138, 480, 56):
        draw.rectangle((x, 616, x + 16, 700), fill=(79, 52, 34, 255))
    draw.line((386, 584, 792, 405), fill=(58, 38, 29, 255), width=6)
    draw.line((790, 405, 862, 496), fill=(18, 30, 35, 220), width=2)
    draw.rectangle((854, 496, 866, 512), fill=(226, 66, 72, 255))
    draw.rectangle((856, 512, 864, 524), fill=(248, 249, 231, 255))

    for i, (x, y, s, c) in enumerate(
        [
            (884, 612, 34, (243, 178, 61, 165)),
            (1010, 548, 24, (223, 92, 83, 130)),
            (1114, 666, 42, (239, 208, 91, 135)),
            (711, 690, 26, (63, 128, 119, 120)),
        ]
    ):
        draw.ellipse((x, y, x + s * 2, y + s), fill=c)
        draw.polygon([(x + s * 2, y + s // 2), (x + s * 2 + s // 2, y), (x + s * 2 + s // 2, y + s)], fill=c)
        draw.rectangle((x + s // 2, y + s // 3, x + s // 2 + 4, y + s // 3 + 4), fill=(20, 25, 28, 130))

    # foreground vignette
    overlay = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    od = ImageDraw.Draw(overlay)
    od.rectangle((0, 0, w, h), outline=(255, 250, 230, 42), width=12)
    for i in range(48):
        alpha = int(i * 2.2)
        od.rectangle((i, i, w - i, h - i), outline=(7, 14, 18, alpha), width=1)
    img = Image.alpha_composite(img, overlay)
    img.save(OUT / "title_lake_bg.png")


def panel(name: str, size: tuple[int, int], fill: tuple[int, int, int, int], edge: tuple[int, int, int, int], accent: tuple[int, int, int, int]) -> None:
    img = Image.new("RGBA", size, (0, 0, 0, 0))
    draw = ImageDraw.Draw(img)
    w, h = size
    px_rect(draw, (0, 0, w - 1, h - 1), fill, edge, 2)
    px_rect(draw, (4, 4, w - 5, h - 5), (fill[0] + 8, fill[1] + 8, fill[2] + 8, fill[3]), None)
    draw.rectangle((0, 0, 5, h), fill=accent)
    img.save(OUT / name)


def button(name: str, size: tuple[int, int], base: tuple[int, int, int, int], accent: tuple[int, int, int, int]) -> None:
    img = Image.new("RGBA", size, (0, 0, 0, 0))
    draw = ImageDraw.Draw(img)
    w, h = size
    px_rect(draw, (0, 0, w - 1, h - 1), base, (246, 239, 211, 255), 2)
    px_rect(draw, (4, 4, w - 5, h - 5), (min(base[0] + 12, 255), min(base[1] + 12, 255), min(base[2] + 12, 255), 255), None)
    draw.rectangle((0, h - 7, w, h), fill=accent)
    draw.rectangle((8, 8, w - 9, 10), fill=(255, 255, 255, 46))
    img.save(OUT / name)


def gauge() -> None:
    img = Image.new("RGBA", (180, 34), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img)
    draw.rectangle((0, 0, 179, 33), fill=(12, 20, 24, 178), outline=(230, 220, 190, 190), width=2)
    draw.rectangle((8, 12, 146, 22), fill=(4, 12, 15, 210))
    for x in range(8, 147, 23):
        draw.rectangle((x, 10, x + 1, 24), fill=(255, 255, 255, 46))
    img.save(OUT / "gauge_frame.png")


def idle_hud_background() -> None:
    w, h = 1188, 64
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img)
    draw.rectangle((0, 0, w - 1, h - 1), fill=(8, 14, 16, 184), outline=(255, 232, 164, 150), width=1)
    draw.rectangle((2, 2, w - 3, h - 3), outline=(14, 29, 31, 140), width=2)
    for x in range(8, w - 8, 19):
        a = 18 + (x * 7 % 24)
        draw.line((x, 5, min(w - 9, x + 9), 5), fill=(246, 228, 170, a))
        draw.line((x, h - 6, min(w - 9, x + 12), h - 6), fill=(45, 138, 142, a))
    for y in range(8, h - 8, 11):
        draw.line((4, y, 16, y), fill=(255, 255, 255, 18))
        draw.line((w - 17, y, w - 5, y), fill=(255, 255, 255, 18))
    img.save(OUT / "idle_hud_bottom_1188x64.png")


def idle_hud_cell_assets() -> None:
    sizes = [(104, 44), (116, 44), (184, 44), (208, 44), (230, 44), (268, 44), (558, 44), (632, 44)]
    for w, h in sizes:
        img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
        draw = ImageDraw.Draw(img)
        draw.rectangle((0, 0, w - 1, h - 1), fill=(9, 19, 21, 174), outline=(255, 232, 164, 132), width=1)
        draw.rectangle((2, 2, w - 3, h - 3), outline=(27, 84, 88, 92), width=1)
        draw.rectangle((1, 1, 4, h - 2), fill=(226, 109, 70, 110))
        for x in range(10, w - 8, 17):
            draw.point((x, 6 + (x * 5 % max(1, h - 12))), fill=(255, 255, 255, 34))
        img.save(OUT / f"idle_hud_cell_{w}x{h}.png")


def reward_cue_assets() -> None:
    for w, h in [(548, 76), (626, 76), (722, 76)]:
        img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
        draw = ImageDraw.Draw(img)
        draw.rectangle((0, 0, w - 1, h - 1), fill=(8, 16, 19, 218), outline=(255, 232, 164, 138), width=1)
        draw.rectangle((2, 2, w - 3, h - 3), outline=(24, 73, 77, 120), width=1)
        draw.rectangle((0, 0, 5, h - 1), fill=(242, 169, 59, 210))
        draw.rectangle((8, 7, w - 9, 8), fill=(255, 245, 198, 30))
        draw.rectangle((8, h - 9, w - 9, h - 8), fill=(50, 151, 151, 42))
        for x in range(18, w - 18, 31):
            draw.point((x, 14 + (x * 7 % 44)), fill=(255, 255, 255, 24))
        img.save(OUT / f"reward_cue_panel_{w}x76.png")

    for w, h in [(166, 25), (192, 25), (224, 25)]:
        img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
        draw = ImageDraw.Draw(img)
        draw.rectangle((0, 0, w - 1, h - 1), fill=(7, 15, 18, 190), outline=(246, 216, 145, 70), width=1)
        draw.rectangle((1, 1, 33, h - 2), fill=(242, 169, 59, 76))
        draw.rectangle((36, 4, w - 8, 5), fill=(255, 250, 220, 24))
        for x in range(42, w - 8, 23):
            draw.point((x, 11 + (x * 3 % 7)), fill=(255, 255, 255, 20))
        img.save(OUT / f"reward_cue_chip_{w}x25.png")


def icon_strip() -> None:
    img = Image.new("RGBA", (192, 32), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img)
    colors = [(214, 116, 72, 255), (120, 190, 214, 255), (236, 205, 90, 255), (154, 130, 225, 255), (96, 166, 116, 255), (238, 240, 220, 255)]
    for i, color in enumerate(colors):
        x = i * 32
        draw.rectangle((x + 3, 3, x + 28, 28), fill=(18, 28, 34, 190), outline=(244, 236, 208, 160))
        if i == 0:  # bait
            draw.ellipse((x + 10, 12, x + 23, 20), fill=color)
        elif i == 1:  # line
            draw.arc((x + 8, 7, x + 24, 25), 30, 320, fill=color, width=3)
        elif i == 2:  # hook
            draw.line((x + 16, 7, x + 16, 20), fill=color, width=3)
            draw.arc((x + 12, 14, x + 24, 27), 20, 220, fill=color, width=3)
        elif i == 3:  # float
            draw.rectangle((x + 14, 8, x + 18, 24), fill=color)
            draw.rectangle((x + 12, 13, x + 20, 17), fill=(238, 240, 220, 255))
        elif i == 4:  # rod
            draw.line((x + 8, 24, x + 24, 8), fill=color, width=3)
        else:  # gold
            draw.ellipse((x + 9, 8, x + 23, 22), fill=color)
            draw.rectangle((x + 13, 11, x + 19, 18), fill=(185, 134, 44, 255))
    img.save(OUT / "hud_icons.png")


def fishing_bg() -> None:
    w, h = 1366, 768
    img = Image.new("RGBA", (w, h), (0, 0, 0, 255))
    draw = ImageDraw.Draw(img)
    draw.rectangle((0, 0, w, 325), fill=(196, 224, 214, 255))
    draw.rectangle((0, 323, w, 370), fill=(116, 157, 90, 255))
    for x in range(-40, w + 40, 84):
        draw.polygon([(x, 370), (x + 42, 336), (x + 98, 370)], fill=(86, 134, 82, 210))
    for y in range(370, h):
        t = (y - 370) / (h - 370)
        draw.line((0, y, w, y), fill=(28, int(128 - t * 22), int(145 - t * 34), 255))
    for y in range(420, h, 42):
        for x in range(-120, w, 246):
            draw.rectangle((x + (y % 84), y, x + 190 + (y % 84), y + 2), fill=(177, 224, 224, 105))
    draw.rectangle((0, 368, w, 371), fill=(220, 244, 224, 120))
    img.save(OUT / "fishing_view_lake_bg.png")


def aquarium_bg() -> None:
    w, h = 1366, 768
    img = Image.new("RGBA", (w, h), (246, 226, 182, 255))
    draw = ImageDraw.Draw(img)
    tank = (78, 112, 1008, 456)
    draw.rectangle((0, 0, w, h), fill=(245, 228, 190, 255))
    draw.rectangle((tank[0] - 12, tank[1] - 12, tank[2] + 12, tank[3] + 22), fill=(77, 91, 92, 255))
    draw.rectangle(tank, fill=(124, 197, 205, 255))
    for y in range(tank[1], tank[3]):
        t = (y - tank[1]) / (tank[3] - tank[1])
        draw.line((tank[0], y, tank[2], y), fill=(int(140 - 30 * t), int(208 - 42 * t), int(214 - 35 * t), 255))
    draw.rectangle((tank[0], tank[3] - 48, tank[2], tank[3]), fill=(112, 78, 50, 255))
    for x in range(tank[0] + 16, tank[2] - 16, 52):
        draw.rectangle((x, tank[3] - 36, x + 30, tank[3] - 32), fill=(142, 103, 65, 170))
    for y in range(tank[1] + 32, tank[3] - 70, 54):
        draw.rectangle((tank[0] + 20, y, tank[2] - 20, y + 2), fill=(221, 249, 248, 54))
    draw.rectangle((tank[0] + 26, tank[1] + 22, tank[2] - 28, tank[1] + 28), fill=(239, 255, 250, 64))
    img.save(OUT / "aquarium_room_bg.png")


def map_world_bg() -> None:
    w, h = 2300, 920
    img = Image.new("RGBA", (w, h), (174, 211, 148, 255))
    draw = ImageDraw.Draw(img)
    # layered terrain
    for y in range(h):
        t = y / h
        draw.line((0, y, w, y), fill=(int(184 - 38 * t), int(218 - 46 * t), int(151 - 26 * t), 255))
    # paths
    draw.rectangle((70, 400, 1930, 480), fill=(215, 189, 134, 255))
    draw.rectangle((210, 140, 310, 570), fill=(215, 189, 134, 255))
    draw.rectangle((980, 190, 1090, 520), fill=(215, 189, 134, 255))
    draw.rectangle((1740, 190, 1840, 540), fill=(215, 189, 134, 255))
    # water bodies
    draw.rectangle((350, 90, 530, 650), fill=(31, 143, 179, 255))
    draw.ellipse((920, 160, 1300, 540), fill=(29, 114, 129, 255))
    draw.rectangle((1580, 0, 2300, 920), fill=(13, 88, 114, 255))
    draw.rectangle((1360, 520, 2300, 710), fill=(13, 88, 114, 255))
    for y in range(120, h, 42):
        for x in range(370, w, 170):
            if x > 1500 or 350 < x < 1300:
                draw.rectangle((x, y, x + 92, y + 3), fill=(191, 236, 236, 85))
    # docks and landmarks
    docks = [(350, 374, 530, 450), (950, 320, 1160, 392), (1600, 440, 1910, 516), (1660, 194, 2070, 262)]
    for rect in docks:
        draw.rectangle(rect, fill=(138, 96, 64, 255))
        for x in range(rect[0] + 8, rect[2], 32):
            draw.rectangle((x, rect[1], x + 4, rect[3]), fill=(95, 61, 38, 135))
    draw.rectangle((82, 110, 217, 190), fill=(129, 97, 68, 255))
    draw.rectangle((94, 94, 205, 112), fill=(86, 67, 55, 255))
    # foliage clusters
    for x, y, r in [(130, 540, 32), (620, 230, 42), (742, 604, 30), (1260, 668, 44), (1480, 330, 36), (2060, 760, 52)]:
        draw.ellipse((x - r, y - r, x + r, y + r), fill=(69, 126, 80, 225))
        draw.ellipse((x - r // 2, y - r - 12, x + r + 12, y + r // 2), fill=(81, 146, 88, 205))
    img.save(OUT / "map_world_bg.png")


def collection_bg() -> None:
    w, h = 1366, 768
    img = Image.new("RGBA", (w, h), (237, 229, 206, 255))
    draw = ImageDraw.Draw(img)
    draw.rectangle((0, 0, w, h), fill=(237, 229, 206, 255))
    draw.rectangle((54, 72, w - 54, h - 48), fill=(248, 242, 224, 255), outline=(154, 128, 92, 255), width=8)
    draw.line((w // 2, 84, w // 2, h - 60), fill=(187, 161, 116, 180), width=3)
    for y in range(122, h - 80, 68):
        draw.rectangle((94, y, w // 2 - 42, y + 2), fill=(205, 184, 145, 110))
        draw.rectangle((w // 2 + 42, y, w - 94, y + 2), fill=(205, 184, 145, 110))
    draw.rectangle((84, 96, 260, 124), fill=(31, 143, 179, 210))
    draw.rectangle((w // 2 + 84, 96, w // 2 + 260, 124), fill=(79, 128, 112, 210))
    img.save(OUT / "collection_book_bg.png")


def plant_sheet() -> None:
    cell_w, cell_h, frames = 48, 48, 4
    img = Image.new("RGBA", (cell_w * frames, cell_h), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img)
    greens = [(53, 135, 94, 255), (42, 112, 83, 255), (83, 164, 109, 255)]
    for frame in range(frames):
        ox = frame * cell_w
        sway = frame - 1.5
        draw.ellipse((ox + 12, 38, ox + 36, 46), fill=(82, 67, 45, 255))
        for i, x in enumerate([14, 20, 25, 30, 35]):
            lean = sway * (i - 2) * 0.8
            color = greens[i % len(greens)]
            draw.polygon(
                [
                    (ox + x, 42),
                    (ox + x + 4 + lean, 18 + i % 2 * 4),
                    (ox + x + 8 + lean, 42),
                ],
                fill=color,
            )
            draw.line((ox + x + 4, 41, ox + x + 4 + lean, 20 + i % 2 * 4), fill=(30, 80, 62, 210), width=1)
    img.save(OUT / "aquarium_plant_idle_48x48_4f_v02.png")


def bobber_sheet() -> None:
    cell = 32
    frames = 4
    img = Image.new("RGBA", (cell * frames, cell), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img)
    offsets = [0, 2, 5, 1]
    for frame, dy in enumerate(offsets):
        ox = frame * cell
        cx, cy = ox + 16, 15 + dy
        draw.ellipse((cx - 5, cy - 9, cx + 5, cy + 9), fill=(235, 241, 229, 255), outline=(28, 36, 42, 255), width=1)
        draw.rectangle((cx - 5, cy - 9, cx + 5, cy - 1), fill=(222, 68, 72, 255))
        draw.rectangle((cx - 1, cy + 9, cx + 1, cy + 14), fill=(31, 39, 44, 230))
        if frame >= 1:
            draw.arc((cx - 12, cy - 5, cx + 12, cy + 19), 20, 320, fill=(230, 248, 248, 140), width=2)
        if frame == 2:
            draw.arc((cx - 15, cy - 8, cx + 15, cy + 22), 20, 330, fill=(242, 169, 59, 210), width=2)
    img.save(OUT / "bobber_basic_bite_32x32_4f_v02.png")


def character_cast_sheet() -> None:
    cell = 64
    frames = 8
    img = Image.new("RGBA", (cell * frames, cell), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img)
    rod_angles = [-48, -58, -44, -26, -10, 4, -6, -14]
    arm_offsets = [-4, -7, -5, -2, 2, 4, 2, 0]
    for frame in range(frames):
        ox = frame * cell
        base_x = ox + 31
        base_y = 50
        # shadow
        draw.ellipse((ox + 19, 51, ox + 45, 58), fill=(0, 0, 0, 54))
        # legs and boots
        draw.rectangle((base_x - 8, base_y - 14, base_x - 3, base_y), fill=(39, 79, 91, 255))
        draw.rectangle((base_x + 3, base_y - 14, base_x + 8, base_y), fill=(39, 79, 91, 255))
        draw.rectangle((base_x - 10, base_y, base_x - 2, base_y + 3), fill=(49, 39, 33, 255))
        draw.rectangle((base_x + 2, base_y, base_x + 11, base_y + 3), fill=(49, 39, 33, 255))
        # body, vest, head, hat
        draw.rectangle((base_x - 10, base_y - 32, base_x + 10, base_y - 13), fill=(38, 91, 103, 255))
        draw.rectangle((base_x - 5, base_y - 32, base_x + 5, base_y - 13), fill=(233, 210, 136, 255))
        draw.ellipse((base_x - 9, base_y - 45, base_x + 9, base_y - 29), fill=(238, 190, 139, 255), outline=(87, 58, 42, 255))
        draw.rectangle((base_x - 13, base_y - 49, base_x + 13, base_y - 45), fill=(59, 93, 73, 255))
        draw.rectangle((base_x - 8, base_y - 55, base_x + 8, base_y - 48), fill=(45, 78, 62, 255))
        # casting arm and rod
        hand_x = base_x + 13 + arm_offsets[frame]
        hand_y = base_y - 28 + min(4, frame)
        draw.line((base_x + 8, base_y - 28, hand_x, hand_y), fill=(238, 190, 139, 255), width=4)
        angle = rod_angles[frame]
        tip_x = hand_x + int(46 * __import__("math").cos(__import__("math").radians(angle)))
        tip_y = hand_y + int(46 * __import__("math").sin(__import__("math").radians(angle)))
        draw.line((hand_x, hand_y, tip_x, tip_y), fill=(72, 48, 34, 255), width=2)
        draw.line((tip_x, tip_y, tip_x + 7, tip_y + 14), fill=(20, 28, 34, 180), width=1)
    img.save(OUT / "char_player_cast_64x64_8f_v02.png")


def main() -> None:
    ensure()
    save_title_bg()
    panel("panel_dark.png", (420, 128), (13, 24, 30, 218), (232, 221, 190, 190), (31, 143, 179, 255))
    panel("panel_light.png", (420, 128), (244, 237, 212, 238), (174, 151, 112, 220), (79, 128, 112, 255))
    panel("hud_panel.png", (384, 122), (10, 18, 22, 190), (235, 229, 204, 120), (242, 169, 59, 255))
    button("button_normal.png", (280, 54), (21, 85, 103, 245), (242, 169, 59, 255))
    button("button_focus.png", (280, 54), (38, 143, 179, 255), (255, 243, 163, 255))
    button("button_disabled.png", (280, 54), (74, 82, 88, 210), (120, 128, 132, 255))
    gauge()
    idle_hud_background()
    idle_hud_cell_assets()
    reward_cue_assets()
    icon_strip()
    fishing_bg()
    aquarium_bg()
    map_world_bg()
    collection_bg()
    plant_sheet()
    bobber_sheet()
    character_cast_sheet()


if __name__ == "__main__":
    main()
