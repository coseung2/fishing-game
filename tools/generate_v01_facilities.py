#!/usr/bin/env python3
"""
v01 시설 아트 생성 (Phase 5, map polish 9 phases).

6개 핵심 시설 건물: 미끼상점/부화장/사료통/연구장비/선착장/다리.
기존 map_decor_v01.png (256×416) 아래에 64×64 섹션 추가 (256×480).

사용법:
    python3 tools/generate_v01_facilities.py

산출물 (기존 decor atlas 덮어쓰기):
    godot_fishing_aquarium/assets/decor/map_decor_v01.png (256×480)
    godot_fishing_aquarium/assets/decor/map_decor_v01.json (업데이트)
    godot_fishing_aquarium/assets/decor/map_decor_v01.manifest.json (업데이트)
"""
import json
import math
import sys
from pathlib import Path

from PIL import Image

# 기존 decor 팔레트와 통일
PAL = {
    "GRASS_LIGHT": (0x52, 0xC9, 0x4A, 0xFF), "GRASS_MID":   (0x2F, 0xA8, 0x3A, 0xFF),
    "GRASS_DARK":  (0x1F, 0x7A, 0x32, 0xFF), "GRASS_LIME":  (0x86, 0xE3, 0x5C, 0xFF),
    "WATER_LIGHT": (0x74, 0xD7, 0xC7, 0xFF), "WATER_MID":   (0x38, 0xAE, 0xB5, 0xFF),
    "WATER_DEEP":  (0x1B, 0x72, 0x8D, 0xFF), "WATER_FOAM":  (0xE0, 0xFA, 0xF4, 0xFF),
    "PATH_LIGHT":  (0xEA, 0xD1, 0x9A, 0xFF), "PATH_MAIN":   (0xD8, 0xB7, 0x7A, 0xFF),
    "PATH_EDGE":   (0xB9, 0x8F, 0x58, 0xFF), "PATH_DARK":   (0x8A, 0x6B, 0x40, 0xFF),
    "WOOD_LIGHT":  (0xB0, 0x76, 0x42, 0xFF), "WOOD_MID":    (0x8A, 0x5A, 0x2E, 0xFF),
    "WOOD_DARK":   (0x5C, 0x3A, 0x1E, 0xFF), "BARK":        (0x4A, 0x2E, 0x18, 0xFF),
    "STONE_LIGHT": (0xC8, 0xC2, 0xB5, 0xFF), "STONE_MID":   (0x9C, 0x96, 0x8A, 0xFF),
    "STONE_DARK":  (0x6B, 0x66, 0x5C, 0xFF),
    "METAL_LIGHT": (0xB8, 0xC4, 0xCC, 0xFF), "METAL_MID":   (0x6B, 0x78, 0x82, 0xFF),
    "METAL_DARK":  (0x3F, 0x4A, 0x52, 0xFF),
    "ACCENT_YEL":  (0xFF, 0xD8, 0x5A, 0xFF), "ACCENT_PINK": (0xFF, 0x8F, 0xB3, 0xFF),
    "ACCENT_PUR":  (0xB5, 0x8C, 0xFF, 0xFF), "ACCENT_WHITE":(0xF4, 0xFF, 0xF0, 0xFF),
    "ACCENT_RED":  (0xE6, 0x4A, 0x4A, 0xFF), "ACCENT_BLUE": (0x55, 0xA8, 0xE6, 0xFF),
    "ACCENT_ORG":  (0xF0, 0x8C, 0x36, 0xFF), "ROOF":        (0xA0, 0x3A, 0x36, 0xFF),
    "ROOF_DARK":   (0x6E, 0x28, 0x24, 0xFF), "WINDOW":      (0xC8, 0xE0, 0xF0, 0xFF),
    "WINDOW_DARK": (0x6E, 0x88, 0x98, 0xFF),
}

SMALL_W = SMALL_H = 32
SMALL_COLS = 8
SMALL_ROWS = 5
SMALL_GRID_H = SMALL_ROWS * SMALL_H  # 160

LARGE_W = LARGE_H = 64
LARGE_COLS = 4
LARGE_ROWS = 6  # 기존 4 + Phase5 시설 2행 (4+1+1)
LARGE_GRID_H = LARGE_ROWS * LARGE_H  # 384

ATLAS_W = 256
ATLAS_H = SMALL_GRID_H + LARGE_GRID_H  # 544

# === 픽셀 헬퍼 ===
def hline(img, ox, oy, x0, x1, y, color):
    for x in range(x0, x1):
        img.putpixel((ox + x, oy + y), color)


def vline(img, ox, oy, y0, y1, x, color):
    for y in range(y0, y1):
        img.putpixel((ox + x, oy + y), color)


def rect(img, ox, oy, x0, y0, x1, y1, color):
    for y in range(y0, y1):
        for x in range(x0, x1):
            img.putpixel((ox + x, oy + y), color)


def rect_outline(img, ox, oy, x0, y0, x1, y1, color):
    hline(img, ox, oy, x0, x1, y0, color)
    hline(img, ox, oy, x0, x1, y1 - 1, color)
    vline(img, ox, oy, y0, y1, x0, color)
    vline(img, ox, oy, y0, y1, x1 - 1, color)


def fill_circle(img, ox, oy, cx, cy, r, color):
    for y in range(cy - r - 1, cy + r + 2):
        for x in range(cx - r - 1, cx + r + 2):
            if (x - cx) ** 2 + (y - cy) ** 2 <= r * r:
                img.putpixel((ox + x, oy + y), color)


def fill_ellipse(img, ox, oy, cx, cy, rx, ry, color):
    for y in range(cy - ry - 1, cy + ry + 2):
        for x in range(cx - rx - 1, cx + rx + 2):
            if ((x - cx) / rx) ** 2 + ((y - cy) / ry) ** 2 <= 1.0:
                img.putpixel((ox + x, oy + y), color)


# === 시설 6개 (64x64) ===

def draw_bait_shop(img, ox, oy):
    """미끼상점 (64×64) — 빨간 지붕 + 현관 + 미끼간판 + 통"""
    # 지면 (잔디 베이스)
    rect(img, ox, oy, 0, 56, 64, 64, PAL["GRASS_MID"])
    # 건물 본체 (벽)
    rect(img, ox, oy, 8, 28, 56, 56, PAL["WOOD_LIGHT"])
    # 벽 결
    for y in range(32, 56, 4):
        hline(img, ox, oy, 8, 56, y, PAL["WOOD_MID"])
    # 지붕 (빗장)
    for y in range(8, 28):
        w = (y - 8) * 2 + 4
        hline(img, ox, oy, 32 - w, 32 + w, y, PAL["ROOF"] if y < 24 else PAL["ROOF_DARK"])
    # 굴뚝
    rect(img, ox, oy, 14, 12, 20, 24, PAL["STONE_DARK"])
    # 문
    rect(img, ox, oy, 28, 40, 36, 56, PAL["WOOD_DARK"])
    rect_outline(img, ox, oy, 28, 40, 36, 56, PAL["BARK"])
    # 손잡이
    img.putpixel((ox + 32, oy + 48), PAL["ACCENT_YEL"])
    # 창문
    rect(img, ox, oy, 12, 36, 20, 44, PAL["WINDOW"])
    rect_outline(img, ox, oy, 12, 36, 20, 44, PAL["WOOD_DARK"])
    # 십자 창살
    hline(img, ox, oy, 12, 20, 40, PAL["WOOD_DARK"])
    vline(img, ox, oy, 36, 44, 16, PAL["WOOD_DARK"])
    # 우측 창문
    rect(img, ox, oy, 44, 36, 52, 44, PAL["WINDOW"])
    rect_outline(img, ox, oy, 44, 36, 52, 44, PAL["WOOD_DARK"])
    # 간판 (지붕 위)
    rect(img, ox, oy, 38, 4, 58, 12, PAL["WOOD_MID"])
    rect_outline(img, ox, oy, 38, 4, 58, 12, PAL["BARK"])
    # 미끼 (갈고리 그림)
    img.putpixel((ox + 48, oy + 8), PAL["METAL_MID"])
    img.putpixel((ox + 49, oy + 9), PAL["METAL_MID"])
    img.putpixel((ox + 50, oy + 10), PAL["METAL_MID"])
    # 미끼 통 (좌측)
    rect(img, ox, oy, 4, 46, 10, 56, PAL["WOOD_DARK"])
    fill_circle(img, ox, oy, 7, 50, 2, PAL["ACCENT_RED"])


def draw_hatchery(img, ox, oy):
    """부화장 (64×64) — 둥근 지붕 + 여러 수조"""
    # 잔디 베이스
    rect(img, ox, oy, 0, 56, 64, 64, PAL["GRASS_MID"])
    # 본체
    rect(img, ox, oy, 6, 24, 58, 56, PAL["STONE_LIGHT"])
    # 벽 결
    vline(img, ox, oy, 24, 56, 16, PAL["STONE_MID"])
    vline(img, ox, oy, 24, 56, 32, PAL["STONE_MID"])
    vline(img, ox, oy, 24, 56, 48, PAL["STONE_MID"])
    # 반원 지붕
    for y in range(2, 24):
        for x in range(0, 64):
            if (x - 32) ** 2 / 30 ** 2 + (y - 24) ** 2 / 22 ** 2 <= 1.0:
                img.putpixel((ox + x, oy + y), PAL["ROOF"])
    # 지붕 하이라이트
    hline(img, ox, oy, 8, 56, 12, PAL["ROOF_DARK"])
    # 입구
    rect(img, ox, oy, 28, 36, 36, 56, PAL["WATER_DEEP"])
    rect_outline(img, ox, oy, 28, 36, 36, 56, PAL["STONE_DARK"])
    # 좌측 수조 (유리창)
    rect(img, ox, oy, 8, 40, 20, 52, PAL["WINDOW"])
    rect_outline(img, ox, oy, 8, 40, 20, 52, PAL["STONE_DARK"])
    # 우측 수조
    rect(img, ox, oy, 44, 40, 56, 52, PAL["WINDOW"])
    rect_outline(img, ox, oy, 44, 40, 56, 52, PAL["STONE_DARK"])
    # 수조 안 물고기
    img.putpixel((ox + 14, oy + 46), PAL["ACCENT_YEL"])
    img.putpixel((ox + 50, oy + 46), PAL["ACCENT_PINK"])
    # 굴뚝
    rect(img, ox, oy, 30, 4, 36, 14, PAL["STONE_DARK"])


def draw_feed_storage(img, ox, oy):
    """사료통 / 사일로 (64×64) — 큰 원통 + 작은 부속"""
    # 잔디
    rect(img, ox, oy, 0, 56, 64, 64, PAL["GRASS_MID"])
    # 메인 사일로 (원기둥)
    rect(img, ox, oy, 20, 8, 44, 56, PAL["METAL_MID"])
    # 원기둥 음영 (좌측 어둡게)
    for y in range(8, 56):
        img.putpixel((ox + 20, oy + y), PAL["METAL_DARK"])
        img.putpixel((ox + 21, oy + y), PAL["METAL_DARK"])
    # 하이라이트 (우측)
    for y in range(8, 56):
        img.putpixel((ox + 42, oy + y), PAL["METAL_LIGHT"])
    # 디스크 (마디)
    hline(img, ox, oy, 20, 44, 16, PAL["METAL_DARK"])
    hline(img, ox, oy, 20, 44, 17, PAL["METAL_DARK"])
    hline(img, ox, oy, 20, 44, 32, PAL["METAL_DARK"])
    hline(img, ox, oy, 20, 44, 33, PAL["METAL_DARK"])
    hline(img, ox, oy, 20, 44, 48, PAL["METAL_DARK"])
    hline(img, ox, oy, 20, 44, 49, PAL["METAL_DARK"])
    # 지붕 (반원)
    for y in range(0, 10):
        for x in range(16, 48):
            if (x - 32) ** 2 / 16 ** 2 + (y - 10) ** 2 / 12 ** 2 <= 1.0:
                img.putpixel((ox + x, oy + y), PAL["ROOF_DARK"])
    # 사료 라벨 (F)
    rect(img, ox, oy, 26, 22, 30, 30, PAL["ACCENT_YEL"])
    rect(img, ox, oy, 26, 22, 30, 30, PAL["BARK"])
    hline(img, ox, oy, 26, 30, 22, PAL["BARK"])
    hline(img, ox, oy, 26, 30, 25, PAL["BARK"])
    hline(img, ox, oy, 26, 28, 27, PAL["BARK"])
    # 작은 부속 건물
    rect(img, ox, oy, 48, 36, 60, 56, PAL["WOOD_LIGHT"])
    rect_outline(img, ox, oy, 48, 36, 60, 56, PAL["WOOD_DARK"])
    # 지붕
    for y in range(30, 36):
        w = (y - 30) * 2 + 1
        hline(img, ox, oy, 54 - w, 54 + w, y, PAL["ROOF"])
    # 문
    rect(img, ox, oy, 52, 46, 56, 56, PAL["WOOD_DARK"])


def draw_research_equipment(img, ox, oy):
    """연구장비 (64×64) — 거대한 현미경/장비"""
    # 잔디
    rect(img, ox, oy, 0, 56, 64, 64, PAL["GRASS_MID"])
    # 작업대 (나무)
    rect(img, ox, oy, 4, 44, 60, 56, PAL["WOOD_MID"])
    rect_outline(img, ox, oy, 4, 44, 60, 56, PAL["WOOD_DARK"])
    # 다리
    vline(img, ox, oy, 56, 64, 8, PAL["WOOD_DARK"])
    vline(img, ox, oy, 56, 64, 56, PAL["WOOD_DARK"])
    # 현미경 본체 (좌측)
    # 받침
    rect(img, ox, oy, 8, 36, 18, 44, PAL["METAL_DARK"])
    # 기둥
    vline(img, ox, oy, 20, 36, 12, PAL["METAL_MID"])
    vline(img, ox, oy, 20, 36, 14, PAL["METAL_MID"])
    # 접안렌즈 (위)
    rect(img, ox, oy, 10, 14, 16, 22, PAL["METAL_MID"])
    rect_outline(img, ox, oy, 10, 14, 16, 22, PAL["METAL_DARK"])
    # 슬라이드 (오른쪽으로 뻗는 팔)
    rect(img, ox, oy, 16, 22, 24, 24, PAL["METAL_MID"])
    img.putpixel((ox + 22, oy + 24), PAL["ACCENT_YEL"])
    img.putpixel((ox + 22, oy + 25), PAL["ACCENT_YEL"])
    # 우측 비커
    rect(img, ox, oy, 30, 30, 38, 44, PAL["WINDOW"])
    rect_outline(img, ox, oy, 30, 30, 38, 44, PAL["WINDOW_DARK"])
    # 비커 안 액체
    rect(img, ox, oy, 32, 36, 36, 44, PAL["ACCENT_BLUE"])
    # 비커 입구
    rect(img, ox, oy, 30, 30, 38, 32, PAL["METAL_DARK"])
    # 우측 노트북
    rect(img, ox, oy, 42, 36, 56, 44, PAL["METAL_MID"])
    rect_outline(img, ox, oy, 42, 36, 56, 44, PAL["METAL_DARK"])
    # 화면
    rect(img, ox, oy, 44, 28, 54, 36, PAL["WINDOW_DARK"])
    rect_outline(img, ox, oy, 44, 28, 54, 36, PAL["METAL_DARK"])
    # 화면에 차트
    hline(img, ox, oy, 46, 52, 32, PAL["ACCENT_YEL"])
    hline(img, ox, oy, 46, 50, 30, PAL["ACCENT_PINK"])
    img.putpixel((ox + 46, oy + 34), PAL["ACCENT_RED"])


def draw_pier(img, ox, oy):
    """선착장 (64×64) — 가로 다리 + 말단 확장 + 그늘"""
    # 배경 = 물
    rect(img, ox, oy, 0, 0, 64, 64, PAL["WATER_LIGHT"])
    # 거품 (배경)
    for y in range(2, 64, 6):
        for x in range(0, 64, 12):
            img.putpixel((ox + x + (y // 6) % 3, oy + y), PAL["WATER_FOAM"])
    # 다리 본체 (가로 띠)
    for y in range(28, 44):
        for x in range(0, 64):
            edge = (y == 28 or y == 43)
            if edge:
                img.putpixel((ox + x, oy + y), PAL["WOOD_DARK"])
            else:
                # 판자 줄무늬
                plank_x = (x // 8) % 2
                if y == 29 or y == 42:
                    img.putpixel((ox + x, oy + y), PAL["WOOD_DARK"])
                else:
                    color = PAL["WOOD_LIGHT"] if plank_x == 0 else PAL["WOOD_MID"]
                    img.putpixel((ox + x, oy + y), color)
    # 좌측 말단 확장 (위로)
    for y in range(0, 28):
        for x in range(0, 24):
            edge = (x == 0 or x == 23 or y == 27)
            if edge:
                img.putpixel((ox + x, oy + y), PAL["WOOD_DARK"])
            else:
                plank_y = (y // 8) % 2
                if x == 1 or x == 22:
                    img.putpixel((ox + x, oy + y), PAL["WOOD_DARK"])
                else:
                    color = PAL["WOOD_LIGHT"] if plank_y == 0 else PAL["WOOD_MID"]
                    img.putpixel((ox + x, oy + y), color)
    # 우측 말단 (계단)
    for y in range(44, 56):
        for x in range(48, 64):
            img.putpixel((ox + x, oy + y), PAL["WOOD_MID"])
    # 기둥 (다리 아래)
    for x in [12, 32, 52]:
        vline(img, ox, oy, 44, 64, x, PAL["WOOD_DARK"])
    # 기둥 그늘 (물 위)
    for x in [12, 32, 52]:
        vline(img, ox, oy, 56, 60, x, PAL["WATER_DEEP"])
    # 말단 그늘
    for y in range(28, 40):
        for x in range(2, 22):
            if y - 28 > 0 and y - 28 < 10:
                pass  # 물이므로 가만
    # 그네 / 닻 (말단)
    rect(img, ox, oy, 56, 44, 60, 52, PAL["METAL_DARK"])
    img.putpixel((ox + 58, oy + 53), PAL["METAL_MID"])


def draw_bridge_wood(img, ox, oy):
    """다리 (64×64) — 물 위로 가로 다리"""
    # 물
    rect(img, ox, oy, 0, 0, 64, 64, PAL["WATER_LIGHT"])
    for y in range(2, 64, 6):
        for x in range(0, 64, 12):
            img.putpixel((ox + x + (y // 6) % 3, oy + y), PAL["WATER_FOAM"])
    # 다리 (가운데 가로 띠)
    for y in range(24, 40):
        for x in range(0, 64):
            edge = (y == 24 or y == 39)
            if edge:
                img.putpixel((ox + x, oy + y), PAL["WOOD_DARK"])
            else:
                plank_x = (x // 6) % 2
                if y == 25 or y == 38:
                    img.putpixel((ox + x, oy + y), PAL["WOOD_DARK"])
                else:
                    color = PAL["WOOD_LIGHT"] if plank_x == 0 else PAL["WOOD_MID"]
                    img.putpixel((ox + x, oy + y), color)
    # 난간 (좌/우)
    for x in [4, 8, 12, 16, 20, 24, 28, 32, 36, 40, 44, 48, 52, 56, 60]:
        # 좌측
        vline(img, ox, oy, 14, 24, x, PAL["WOOD_DARK"])
        # 우측
        vline(img, ox, oy, 40, 50, x, PAL["WOOD_DARK"])
    # 난간 가로 띠
    hline(img, ox, oy, 0, 64, 18, PAL["WOOD_MID"])
    hline(img, ox, oy, 0, 64, 44, PAL["WOOD_MID"])
    # 기둥 (물속)
    for x in [8, 24, 40, 56]:
        vline(img, ox, oy, 40, 64, x, PAL["WOOD_DARK"])
        vline(img, ox, oy, 56, 60, x, PAL["WATER_DEEP"])
    # 말단 (좌/우)
    for y in range(20, 44):
        for x in [0, 1, 2, 3]:
            img.putpixel((ox + x, oy + y), PAL["PATH_EDGE"])
        for x in [60, 61, 62, 63]:
            img.putpixel((ox + x, oy + y), PAL["PATH_EDGE"])


# === 메인 ===

def main() -> int:
    out_dir = Path(__file__).resolve().parent.parent / "godot_fishing_aquarium" / "assets" / "decor"
    decor_json = out_dir / "map_decor_v01.json"
    decor_png = out_dir / "map_decor_v01.png"
    decor_manifest = out_dir / "map_decor_v01.manifest.json"

    # 기존 JSON 로드 (50 prop)
    with open(decor_json) as f:
        meta = json.load(f)

    # 기존 PNG 로드 + 새 캔버스 (256×480)
    img = Image.new("RGBA", (ATLAS_W, ATLAS_H), (0, 0, 0, 0))
    img.paste(Image.open(decor_png).convert("RGBA"), (0, 0))

    # 새 시설 6개 그리기 (LARGE_ROWS=6, row=4,5)
    # 기존 LARGE_ROWS=4 → LARGE_ROWS=6 로 확장
    # row=4 (y=160+4*64=416): 4개 (bait_shop, hatchery, feed_storage, research_equipment)
    # row=5 (y=160+5*64=480): 2개 (pier, bridge_wood)
    new_facilities = [
        ("bait_shop", draw_bait_shop, 4, 0),
        ("hatchery", draw_hatchery, 4, 1),
        ("feed_storage", draw_feed_storage, 4, 2),
        ("research_equipment", draw_research_equipment, 4, 3),
        ("pier", draw_pier, 5, 0),
        ("bridge_wood", draw_bridge_wood, 5, 1),
    ]
    for i, (name, drawer, row, col) in enumerate(new_facilities):
        ox = col * LARGE_W
        oy = SMALL_GRID_H + row * LARGE_H
        drawer(img, ox, oy)
        # 메타 추가
        meta["props"].append({
            "atlas_index": 1015 + i,
            "name": name,
            "category": "facility",
            "kind": "large",
            "atlas_pos": [col, 5 + row],
            "pixel_size": [LARGE_W, LARGE_H],
        })

    # 섹션 메타 업데이트
    meta["sections"]["large_64x64"]["rows"] = LARGE_ROWS
    meta["atlas_height"] = ATLAS_H

    # PNG 저장
    img.save(decor_png, "PNG", optimize=True)

    # JSON 저장
    meta_str = json.dumps(meta, ensure_ascii=False, indent=2) + "\n"
    decor_json.write_text(meta_str)

    # manifest 업데이트
    with open(decor_manifest) as f:
        manifest = json.load(f)
    manifest["prop_count"] = len(meta["props"])
    manifest["categories"]["facility"] = 15 + 6  # 기존 15 + 6 시설
    manifest["names"] = [p["name"] for p in meta["props"]]
    manifest["version"] = "v01 + facilities"
    manifest["phase"] = "Phase 4 + 5 (map polish 9 phases)"
    manifest_str = json.dumps(manifest, ensure_ascii=False, indent=2) + "\n"
    decor_manifest.write_text(manifest_str)

    print(f"OK: {decor_png} ({decor_png.stat().st_size} bytes)")
    print(f"Total props: {len(meta['props'])}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
