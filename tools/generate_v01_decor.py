#!/usr/bin/env python3
"""
v01 장식 오브젝트 생성 (Phase 4, map polish 9 phases).

50개 장식 오브젝트 (수변 15 / 잔디 10 / 시설 15 / 수족관 10) procedural 생성.
v08 타일셋과 동일 팔레트 사용. 한 atlas에 32x32(상단) + 64x64(하단) 섹션.

사용법:
    python3 tools/generate_v01_decor.py

산출물:
    godot_fishing_aquarium/assets/decor/map_decor_v01.png (256x416)
    godot_fishing_aquarium/assets/decor/map_decor_v01.png.import
    godot_fishing_aquarium/assets/decor/map_decor_v01.json
    godot_fishing_aquarium/assets/decor/map_decor_v01.manifest.json
"""
import json
import math
import os
import sys
from pathlib import Path

from PIL import Image, ImageDraw

# === 팔레트 (v08 타일셋과 통일) ===
PAL = {
    # 잔디 / 자연
    "GRASS_LIGHT": (0x52, 0xC9, 0x4A, 0xFF),
    "GRASS_MID":   (0x2F, 0xA8, 0x3A, 0xFF),
    "GRASS_DARK":  (0x1F, 0x7A, 0x32, 0xFF),
    "GRASS_LIME":  (0x86, 0xE3, 0x5C, 0xFF),
    "GRASS_DEEP":  (0x15, 0x60, 0x26, 0xFF),
    # 물
    "WATER_LIGHT": (0x74, 0xD7, 0xC7, 0xFF),
    "WATER_MID":   (0x38, 0xAE, 0xB5, 0xFF),
    "WATER_DEEP":  (0x1B, 0x72, 0x8D, 0xFF),
    "WATER_FOAM":  (0xE0, 0xFA, 0xF4, 0xFF),
    # 흙 / 길
    "PATH_LIGHT":  (0xEA, 0xD1, 0x9A, 0xFF),
    "PATH_MAIN":   (0xD8, 0xB7, 0x7A, 0xFF),
    "PATH_EDGE":   (0xB9, 0x8F, 0x58, 0xFF),
    "PATH_DARK":   (0x8A, 0x6B, 0x40, 0xFF),
    # 나무
    "WOOD_LIGHT":  (0xB0, 0x76, 0x42, 0xFF),
    "WOOD_MID":    (0x8A, 0x5A, 0x2E, 0xFF),
    "WOOD_DARK":   (0x5C, 0x3A, 0x1E, 0xFF),
    "BARK":        (0x4A, 0x2E, 0x18, 0xFF),
    # 돌
    "STONE_LIGHT": (0xC8, 0xC2, 0xB5, 0xFF),
    "STONE_MID":   (0x9C, 0x96, 0x8A, 0xFF),
    "STONE_DARK":  (0x6B, 0x66, 0x5C, 0xFF),
    # 금속 / 기타
    "METAL_LIGHT": (0xB8, 0xC4, 0xCC, 0xFF),
    "METAL_MID":   (0x6B, 0x78, 0x82, 0xFF),
    "METAL_DARK":  (0x3F, 0x4A, 0x52, 0xFF),
    # 강조
    "ACCENT_YEL":  (0xFF, 0xD8, 0x5A, 0xFF),
    "ACCENT_PINK": (0xFF, 0x8F, 0xB3, 0xFF),
    "ACCENT_PUR":  (0xB5, 0x8C, 0xFF, 0xFF),
    "ACCENT_WHITE":(0xF4, 0xFF, 0xF0, 0xFF),
    "ACCENT_RED":  (0xE6, 0x4A, 0x4A, 0xFF),
    "ACCENT_BLUE": (0x55, 0xA8, 0xE6, 0xFF),
    "ACCENT_ORG":  (0xF0, 0x8C, 0x36, 0xFF),
}

# === Atlas layout ===
SMALL_W = 32
SMALL_H = 32
SMALL_COLS = 8
SMALL_ROWS = 5
SMALL_GRID_W = SMALL_COLS * SMALL_W  # 256
SMALL_GRID_H = SMALL_ROWS * SMALL_H  # 160

LARGE_W = 64
LARGE_H = 64
LARGE_COLS = 4
LARGE_ROWS = 4
LARGE_GRID_W = LARGE_COLS * LARGE_W  # 256
LARGE_GRID_H = LARGE_ROWS * LARGE_H  # 256

ATLAS_W = max(SMALL_GRID_W, LARGE_GRID_W)  # 256
ATLAS_H = SMALL_GRID_H + LARGE_GRID_H     # 416


# === Prop 정의 ===
# (id, name, category, kind, draw_args)
# kind: 'small' (32x32 in small grid) or 'large' (64x64 in large grid)
# draw_args: draw 함수에 전달할 dict

# 50개 명세
PROP_DEFS = []


def add_small(name, category, drawer, drawer_args=None):
    if drawer_args is None:
        drawer_args = {}
    PROP_DEFS.append({
        "name": name, "category": category, "kind": "small",
        "drawer": drawer, "args": drawer_args,
    })


def add_large(name, category, drawer, drawer_args=None):
    if drawer_args is None:
        drawer_args = {}
    PROP_DEFS.append({
        "name": name, "category": category, "kind": "large",
        "drawer": drawer, "args": drawer_args,
    })


# === draw 함수들 ===

def draw_lily_pad(img, idx, ox, oy, args):
    """수변 1: 둥근 연잎 (32x32)"""
    cx, cy = 16, 18
    r_outer = 13
    r_inner = 11
    # 본체
    for y in range(32):
        for x in range(32):
            d = math.hypot(x - cx, y - cy)
            if d <= r_outer:
                # 안쪽 = LIME, 가장자리 = MID
                if d > r_inner:
                    img.putpixel((ox + x, oy + y), PAL["GRASS_MID"])
                else:
                    img.putpixel((ox + x, oy + y), PAL["GRASS_LIME"])
                # 광택 (좌상단)
                if d > 4 and d < 8 and x < cx and y < cy:
                    img.putpixel((ox + x, oy + y), PAL["GRASS_LIGHT"])
    # V자 노치 (오른쪽 위)
    for i in range(5):
        for j in range(i + 1):
            img.putpixel((ox + 16 + i, oy + 8 - j), (0, 0, 0, 0))


def draw_lily_pad_large(img, idx, ox, oy, args):
    """수변 2: 큰 연잎 + 꽃 (32x32)"""
    cx, cy = 16, 18
    r = 13
    for y in range(32):
        for x in range(32):
            d = math.hypot(x - cx, y - cy)
            if d <= r:
                if d > 11:
                    img.putpixel((ox + x, oy + y), PAL["GRASS_MID"])
                else:
                    img.putpixel((ox + x, oy + y), PAL["GRASS_DARK"])
    # 꽃 (5장 꽃잎)
    for ang_deg in range(0, 360, 72):
        ang = math.radians(ang_deg)
        fx = int(16 + math.cos(ang) * 5)
        fy = int(18 + math.sin(ang) * 5)
        for dy in range(-2, 3):
            for dx in range(-2, 3):
                if dx * dx + dy * dy <= 4:
                    img.putpixel((ox + fx + dx, oy + fy + dy), PAL["ACCENT_PINK"])
    # 꽃 중심
    for dy in range(-1, 2):
        for dx in range(-1, 2):
            img.putpixel((ox + 16 + dx, oy + 18 + dy), PAL["ACCENT_YEL"])


def draw_reed_cluster(img, idx, ox, oy, args):
    """수변 3: 갈대 3대 (32x32)"""
    # 배경 = 약간의 물/잔디 (반투명 표시는 안하므로 잔디로)
    # 갈대 3개, 각 다른 높이
    reeds = [(8, 26), (15, 22), (22, 28)]
    heights = [22, 18, 24]
    for (rx, base), h in zip(reeds, heights):
        for y in range(base - h, base):
            color = PAL["GRASS_DARK"] if y < base - 4 else PAL["GRASS_MID"]
            img.putpixel((ox + rx, oy + y), color)
        # 끝 부드럽게
        img.putpixel((ox + rx, oy + base - h), PAL["GRASS_LIME"])


def draw_reed_tall(img, idx, ox, oy, args):
    """수변 4: 갈대 1대 (큰)"""
    rx, base = 16, 30
    h = 26
    for y in range(base - h, base):
        color = PAL["GRASS_DARK"] if y < base - 4 else PAL["GRASS_MID"]
        img.putpixel((ox + rx, oy + y), color)
    img.putpixel((ox + rx, oy + base - h), PAL["GRASS_LIME"])
    # 곡선
    for i in range(5):
        img.putpixel((ox + rx + (1 if i % 2 == 0 else -1), oy + base - h + i), PAL["GRASS_MID"])


def draw_cattail(img, idx, ox, oy, args):
    """수변 5: 부들 (갈대 + 갈색 꼬치)"""
    rx = 16
    # 갈대 줄기
    for y in range(6, 30):
        img.putpixel((ox + rx, oy + y), PAL["GRASS_DARK"])
    # 부들 꼬치 (위쪽 8px 두꺼운 갈색)
    for y in range(2, 10):
        for x in range(rx - 1, rx + 2):
            color = PAL["ACCENT_YEL"] if y < 5 else PAL["WOOD_DARK"]
            img.putpixel((ox + x, oy + y), color)
    # 끝
    img.putpixel((ox + rx, oy + 1), PAL["BARK"])


def draw_shore_rock(img, idx, ox, oy, args):
    """수변 6: 호숫가 바위 (32x32)"""
    # 큰 바위 + 작은 바위
    # 큰 바위: 타원, 우하단
    cx, cy, rx, ry = 18, 22, 8, 6
    for y in range(32):
        for x in range(32):
            if (x - cx) ** 2 / rx ** 2 + (y - cy) ** 2 / ry ** 2 <= 1.0:
                if y < cy - 2 and x < cx:
                    img.putpixel((ox + x, oy + y), PAL["STONE_LIGHT"])
                elif y > cy + 1 and x > cx:
                    img.putpixel((ox + x, oy + y), PAL["STONE_DARK"])
                else:
                    img.putpixel((ox + x, oy + y), PAL["STONE_MID"])
    # 작은 바위: 좌상단
    cx2, cy2 = 9, 12
    for y in range(32):
        for x in range(32):
            if (x - cx2) ** 2 / 4 ** 2 + (y - cy2) ** 2 / 3 ** 2 <= 1.0:
                img.putpixel((ox + x, oy + y), PAL["STONE_MID"])
    # 이끼
    for y in range(8, 12):
        for x in range(5, 14):
            if (x - cx2) ** 2 + (y - cy2) ** 2 < 6:
                img.putpixel((ox + x, oy + y), PAL["GRASS_DARK"])


def draw_shore_rock_small(img, idx, ox, oy, args):
    """수변 7: 작은 바위 1개"""
    cx, cy = 16, 20
    rx, ry = 7, 5
    for y in range(32):
        for x in range(32):
            if (x - cx) ** 2 / rx ** 2 + (y - cy) ** 2 / ry ** 2 <= 1.0:
                if y < cy - 1 and x < cx:
                    img.putpixel((ox + x, oy + y), PAL["STONE_LIGHT"])
                elif y > cy and x > cx:
                    img.putpixel((ox + x, oy + y), PAL["STONE_DARK"])
                else:
                    img.putpixel((ox + x, oy + y), PAL["STONE_MID"])


def draw_shore_pebbles(img, idx, ox, oy, args):
    """수변 8: 자갈 3~4개"""
    pebbles = [(8, 22, 3, 2), (16, 25, 4, 3), (24, 23, 3, 2), (12, 18, 2, 2)]
    for cx, cy, rx, ry in pebbles:
        for y in range(32):
            for x in range(32):
                if (x - cx) ** 2 / rx ** 2 + (y - cy) ** 2 / ry ** 2 <= 1.0:
                    if y > cy:
                        img.putpixel((ox + x, oy + y), PAL["STONE_DARK"])
                    else:
                        img.putpixel((ox + x, oy + y), PAL["STONE_MID"])


def draw_driftwood(img, idx, ox, oy, args):
    """수변 9: 떠다니는 나뭇가지 (가로)"""
    # 수평으로 누운 나뭇가지
    for y in range(14, 20):
        for x in range(4, 28):
            edge = (y == 14 or y == 19)
            if edge:
                img.putpixel((ox + x, oy + y), PAL["WOOD_DARK"])
            else:
                color = PAL["WOOD_MID"]
                if y == 16 or y == 17:
                    color = PAL["WOOD_LIGHT"]
                img.putpixel((ox + x, oy + y), color)
    # 양 끝 둥글게
    for x in [3, 4, 27, 28]:
        for y in range(13, 21):
            if 14 <= y <= 19:
                img.putpixel((ox + x, oy + y), PAL["WOOD_DARK"])
    # 잔가지
    img.putpixel((ox + 8, oy + 12), PAL["WOOD_DARK"])
    img.putpixel((ox + 8, oy + 11), PAL["WOOD_DARK"])
    img.putpixel((ox + 20, oy + 21), PAL["WOOD_DARK"])


def draw_waterlily_white(img, idx, ox, oy, args):
    """수변 10: 흰 수련꽃 (작은 잎 + 흰 꽃)"""
    # 작은 잎 (대각선)
    for y in range(32):
        for x in range(32):
            d = math.hypot(x - 16, y - 20)
            if d <= 6:
                if d > 4:
                    img.putpixel((ox + x, oy + y), PAL["GRASS_MID"])
                else:
                    img.putpixel((ox + x, oy + y), PAL["GRASS_DARK"])
    # 꽃 (6장)
    cx, cy = 16, 14
    for ang_deg in range(0, 360, 60):
        ang = math.radians(ang_deg)
        fx = int(cx + math.cos(ang) * 4)
        fy = int(cy + math.sin(ang) * 4)
        for dy in range(-2, 3):
            for dx in range(-2, 3):
                if dx * dx + dy * dy <= 3:
                    img.putpixel((ox + fx + dx, oy + fy + dy), PAL["ACCENT_WHITE"])
    # 중심
    img.putpixel((ox + 16, oy + 14), PAL["ACCENT_YEL"])


def draw_waterlily_pink(img, idx, ox, oy, args):
    """수변 11: 분홍 수련"""
    for y in range(32):
        for x in range(32):
            d = math.hypot(x - 16, y - 20)
            if d <= 6:
                if d > 4:
                    img.putpixel((ox + x, oy + y), PAL["GRASS_MID"])
                else:
                    img.putpixel((ox + x, oy + y), PAL["GRASS_DARK"])
    cx, cy = 16, 14
    for ang_deg in range(0, 360, 60):
        ang = math.radians(ang_deg)
        fx = int(cx + math.cos(ang) * 4)
        fy = int(cy + math.sin(ang) * 4)
        for dy in range(-2, 3):
            for dx in range(-2, 3):
                if dx * dx + dy * dy <= 3:
                    img.putpixel((ox + fx + dx, oy + fy + dy), PAL["ACCENT_PINK"])
    img.putpixel((ox + 16, oy + 14), PAL["ACCENT_YEL"])


def draw_foam_pile(img, idx, ox, oy, args):
    """수변 12: 거품 더미"""
    # 흰색 거품 점들
    for y in range(32):
        for x in range(32):
            d = math.hypot(x - 16, y - 18)
            if d <= 10 and (x + y * 3) % 4 != 0:
                img.putpixel((ox + x, oy + y), PAL["WATER_FOAM"])
    # 약간의 그림자
    for y in range(22, 28):
        for x in range(8, 24):
            if (x + y) % 5 == 0:
                img.putpixel((ox + x, oy + y), PAL["WATER_LIGHT"])


def draw_ripple_stone(img, idx, ox, oy, args):
    """수변 13: 물속 바닥 (둥근 돌 + 잔물결)"""
    # 약간 푸른 배경
    for y in range(32):
        for x in range(32):
            img.putpixel((ox + x, oy + y), PAL["WATER_LIGHT"])
    # 큰 돌
    for y in range(32):
        for x in range(32):
            d = math.hypot(x - 18, y - 22)
            if d <= 6:
                img.putpixel((ox + x, oy + y), PAL["STONE_MID"])
    # 잔물결 (1px 흰색 가로)
    for y in [10, 14]:
        for x in range(4, 20):
            if (x + y) % 6 == 0:
                img.putpixel((ox + x, oy + y), PAL["WATER_FOAM"])


def draw_mossy_rock(img, idx, ox, oy, args):
    """수변 14: 이끼 낀 바위"""
    cx, cy, rx, ry = 16, 20, 9, 7
    for y in range(32):
        for x in range(32):
            if (x - cx) ** 2 / rx ** 2 + (y - cy) ** 2 / ry ** 2 <= 1.0:
                img.putpixel((ox + x, oy + y), PAL["STONE_MID"])
    # 이끼 (상단)
    for y in range(10, 18):
        for x in range(8, 24):
            if (x - cx) ** 2 / (rx - 1) ** 2 + (y - cy) ** 2 / (ry - 1) ** 2 <= 1.0 and y < 15:
                if (x + y) % 2 == 0:
                    img.putpixel((ox + x, oy + y), PAL["GRASS_DARK"])
                else:
                    img.putpixel((ox + x, oy + y), PAL["GRASS_MID"])


def draw_fishing_buoy(img, idx, ox, oy, args):
    """수변 15: 부표 (공 + 끈)"""
    # 공 (빨간색)
    for y in range(32):
        for x in range(32):
            d = math.hypot(x - 16, y - 18)
            if d <= 6:
                if d <= 4:
                    img.putpixel((ox + x, oy + y), PAL["ACCENT_RED"])
                else:
                    img.putpixel((ox + x, oy + y), PAL["WOOD_DARK"])
    # 줄
    for y in range(24, 31):
        img.putpixel((ox + 16, oy + y), PAL["WOOD_DARK"])
    # 하이라이트
    img.putpixel((ox + 13, oy + 16), PAL["ACCENT_WHITE"])
    img.putpixel((ox + 14, oy + 16), PAL["ACCENT_WHITE"])


# === 잔디 10 ===

def draw_grass_tuft(img, idx, ox, oy, args):
    """잔디 1: 잔디 한줌"""
    # 잔디 잎 여러 개
    blades = [(8, 26), (12, 27), (16, 26), (20, 27), (24, 26), (10, 25), (22, 25), (15, 27)]
    for bx, by in blades:
        h = 4 + (bx % 3)
        for y in range(by - h, by):
            color = PAL["GRASS_LIME"] if y < by - 2 else PAL["GRASS_MID"]
            img.putpixel((ox + bx, oy + y), color)


def draw_flower_yellow(img, idx, ox, oy, args):
    """잔디 2: 노란 꽃"""
    # 줄기
    for y in range(20, 30):
        img.putpixel((ox + 16, oy + y), PAL["GRASS_DARK"])
    # 잎
    img.putpixel((ox + 14, oy + 24), PAL["GRASS_MID"])
    img.putpixel((ox + 18, oy + 22), PAL["GRASS_MID"])
    # 꽃 (5장 노란 꽃잎)
    cx, cy = 16, 16
    for ang_deg in range(0, 360, 72):
        ang = math.radians(ang_deg - 90)
        fx = int(cx + math.cos(ang) * 3)
        fy = int(cy + math.sin(ang) * 3)
        for dy in range(-1, 2):
            for dx in range(-1, 2):
                if dx * dx + dy * dy <= 1:
                    img.putpixel((ox + fx + dx, oy + fy + dy), PAL["ACCENT_YEL"])
    img.putpixel((ox + 16, oy + 16), PAL["ACCENT_ORG"])


def draw_flower_pink(img, idx, ox, oy, args):
    """잔디 3: 분홍 꽃"""
    for y in range(20, 30):
        img.putpixel((ox + 16, oy + y), PAL["GRASS_DARK"])
    cx, cy = 16, 16
    for ang_deg in range(0, 360, 72):
        ang = math.radians(ang_deg - 90)
        fx = int(cx + math.cos(ang) * 3)
        fy = int(cy + math.sin(ang) * 3)
        for dy in range(-1, 2):
            for dx in range(-1, 2):
                if dx * dx + dy * dy <= 1:
                    img.putpixel((ox + fx + dx, oy + fy + dy), PAL["ACCENT_PINK"])
    img.putpixel((ox + 16, oy + 16), PAL["ACCENT_YEL"])


def draw_flower_white(img, idx, ox, oy, args):
    """잔디 4: 흰 꽃"""
    for y in range(20, 30):
        img.putpixel((ox + 16, oy + y), PAL["GRASS_DARK"])
    cx, cy = 16, 16
    for ang_deg in range(0, 360, 72):
        ang = math.radians(ang_deg - 90)
        fx = int(cx + math.cos(ang) * 3)
        fy = int(cy + math.sin(ang) * 3)
        for dy in range(-1, 2):
            for dx in range(-1, 2):
                if dx * dx + dy * dy <= 1:
                    img.putpixel((ox + fx + dx, oy + fy + dy), PAL["ACCENT_WHITE"])
    img.putpixel((ox + 16, oy + 16), PAL["ACCENT_YEL"])


def draw_flower_purple(img, idx, ox, oy, args):
    """잔디 5: 보라 꽃"""
    for y in range(20, 30):
        img.putpixel((ox + 16, oy + y), PAL["GRASS_DARK"])
    cx, cy = 16, 16
    for ang_deg in range(0, 360, 72):
        ang = math.radians(ang_deg - 90)
        fx = int(cx + math.cos(ang) * 3)
        fy = int(cy + math.sin(ang) * 3)
        for dy in range(-1, 2):
            for dx in range(-1, 2):
                if dx * dx + dy * dy <= 1:
                    img.putpixel((ox + fx + dx, oy + fy + dy), PAL["ACCENT_PUR"])
    img.putpixel((ox + 16, oy + 16), PAL["ACCENT_YEL"])


def draw_mushroom_red(img, idx, ox, oy, args):
    """잔디 6: 빨간 버섯 (독버섯)"""
    # 줄기
    for y in range(22, 30):
        for x in range(14, 19):
            img.putpixel((ox + x, oy + y), PAL["ACCENT_WHITE"])
    # 갓 (반원)
    for y in range(8, 22):
        for x in range(32):
            dx = x - 16
            if -7 <= dx <= 7:
                # 반원: |y-22|/14 + (dx/7)^2 <= 1
                if ((22 - y) / 14) ** 2 + (dx / 7) ** 2 <= 1.0:
                    img.putpixel((ox + x, oy + y), PAL["ACCENT_RED"])
    # 점
    for x, y in [(13, 14), (18, 13), (15, 17), (20, 16), (12, 18)]:
        img.putpixel((ox + x, oy + y), PAL["ACCENT_WHITE"])


def draw_mushroom_brown(img, idx, ox, oy, args):
    """잔디 7: 갈색 버섯 (식용)"""
    for y in range(22, 30):
        for x in range(15, 18):
            img.putpixel((ox + x, oy + y), PAL["ACCENT_WHITE"])
    for y in range(12, 22):
        for x in range(32):
            dx = x - 16
            if -6 <= dx <= 6:
                if ((22 - y) / 10) ** 2 + (dx / 6) ** 2 <= 1.0:
                    img.putpixel((ox + x, oy + y), PAL["WOOD_MID"])


def draw_small_bush(img, idx, ox, oy, args):
    """잔디 8: 작은 덤불"""
    cx, cy = 16, 22
    rx, ry = 9, 7
    for y in range(32):
        for x in range(32):
            d = math.hypot((x - cx) / rx, (y - cy) / ry)
            if d <= 1.0:
                if d > 0.8:
                    img.putpixel((ox + x, oy + y), PAL["GRASS_DARK"])
                else:
                    img.putpixel((ox + x, oy + y), PAL["GRASS_MID"])
    # 하이라이트
    for dx, dy in [(-3, -3), (-2, -4), (-1, -3)]:
        img.putpixel((ox + 16 + dx, oy + 22 + dy), PAL["GRASS_LIME"])


def draw_fallen_leaves(img, idx, ox, oy, args):
    """잔디 9: 낙엽 더미"""
    # 갈색/주황 잎 여러장
    leaves = [(8, 24, PAL["ACCENT_ORG"]), (12, 26, PAL["WOOD_DARK"]),
              (16, 25, PAL["ACCENT_ORG"]), (20, 24, PAL["WOOD_MID"]),
              (24, 26, PAL["ACCENT_ORG"]), (10, 28, PAL["WOOD_DARK"])]
    for x, y, color in leaves:
        for dy in range(-1, 2):
            for dx in range(-1, 2):
                if dx * dx + dy * dy <= 1:
                    img.putpixel((ox + x + dx, oy + y + dy), color)


def draw_acorn(img, idx, ox, oy, args):
    """잔디 10: 도토리"""
    # 도토리 몸체 (갈색)
    for y in range(32):
        for x in range(32):
            d = math.hypot(x - 16, y - 22)
            if d <= 5:
                img.putpixel((ox + x, oy + y), PAL["WOOD_MID"])
            elif d <= 7 and y < 18:
                # 모자
                img.putpixel((ox + x, oy + y), PAL["WOOD_DARK"])
    # 꼭지
    img.putpixel((ox + 16, oy + 14), PAL["BARK"])


# === 시설 15 (64x64) ===

def draw_wood_fence_h(img, idx, ox, oy, args):
    """시설 1: 가로 울타리 (3 기둥 + 2 가로 띠)"""
    # 가로 띠 (상/하)
    for y in [18, 36]:
        for x in range(8, 56):
            color = PAL["WOOD_LIGHT"] if (x // 4) % 2 == 0 else PAL["WOOD_MID"]
            img.putpixel((ox + x, oy + y), color)
            img.putpixel((ox + x, oy + y + 1), PAL["WOOD_DARK"])
    # 기둥
    for px in [12, 32, 52]:
        for y in range(12, 52):
            color = PAL["WOOD_MID"] if y < 30 else PAL["WOOD_DARK"]
            img.putpixel((ox + px, oy + y), color)
            img.putpixel((ox + px - 1, oy + y), PAL["WOOD_DARK"])


def draw_wood_fence_v(img, idx, ox, oy, args):
    """시설 2: 세로 울타리 (3 기둥 + 2 세로 띠)"""
    for x in [18, 36]:
        for y in range(8, 56):
            color = PAL["WOOD_LIGHT"] if (y // 4) % 2 == 0 else PAL["WOOD_MID"]
            img.putpixel((ox + x, oy + y), color)
            img.putpixel((ox + x + 1, oy + y), PAL["WOOD_DARK"])
    for py in [12, 32, 52]:
        for x in range(12, 52):
            color = PAL["WOOD_MID"] if x < 30 else PAL["WOOD_DARK"]
            img.putpixel((ox + x, oy + py), color)
            img.putpixel((ox + x, oy + py - 1), PAL["WOOD_DARK"])


def draw_lantern_standing(img, idx, ox, oy, args):
    """시설 3: 등불 기둥 (밤에 빛남)"""
    # 기둥
    for y in range(20, 60):
        color = PAL["WOOD_MID"] if y < 50 else PAL["WOOD_DARK"]
        img.putpixel((ox + 30, oy + y), color)
        img.putpixel((ox + 33, oy + y), PAL["WOOD_DARK"])
    # 받침
    for x in range(24, 40):
        for y in range(58, 62):
            img.putpixel((ox + x, oy + y), PAL["WOOD_DARK"])
    # 등불
    for y in range(8, 20):
        for x in range(26, 38):
            d = math.hypot(x - 32, y - 14)
            if d <= 6:
                if d <= 4:
                    img.putpixel((ox + x, oy + y), PAL["ACCENT_YEL"])
                else:
                    img.putpixel((ox + x, oy + y), PAL["METAL_MID"])
    # 지붕
    for y in range(4, 10):
        for x in range(22 + (y - 4), 42 - (y - 4)):
            img.putpixel((ox + x, oy + y), PAL["WOOD_DARK"])


def draw_sign_wood(img, idx, ox, oy, args):
    """시설 4: 나무 표지판"""
    # 기둥
    for y in range(30, 60):
        img.putpixel((ox + 30, oy + y), PAL["WOOD_MID"])
        img.putpixel((ox + 33, oy + y), PAL["WOOD_DARK"])
    # 판
    for y in range(8, 32):
        for x in range(16, 48):
            color = PAL["WOOD_LIGHT"] if (x + y) % 6 < 3 else PAL["WOOD_MID"]
            img.putpixel((ox + x, oy + y), color)
    # 가장자리
    for x in range(16, 48):
        img.putpixel((ox + x, oy + 8), PAL["WOOD_DARK"])
        img.putpixel((ox + x, oy + 31), PAL["WOOD_DARK"])
    # 글자 흉내
    for x in range(22, 42, 5):
        img.putpixel((ox + x, oy + 18), PAL["WOOD_DARK"])


def draw_barrel_fish(img, idx, ox, oy, args):
    """시설 5: 물고기 통 (나무 + 생선)"""
    # 통 본체
    for y in range(16, 56):
        for x in range(16, 48):
            dx = x - 32
            ddx = (dx / 16) ** 2
            dy = (y - 36) / 20
            if ddx + dy * dy <= 1.0:
                if abs(dx) > 12:
                    img.putpixel((ox + x, oy + y), PAL["WOOD_DARK"])
                else:
                    color = PAL["WOOD_MID"] if (y // 3) % 2 == 0 else PAL["WOOD_LIGHT"]
                    img.putpixel((ox + x, oy + y), color)
    # 테두리 띠
    for y in [22, 36, 50]:
        for x in range(16, 48):
            img.putpixel((ox + x, oy + y), PAL["BARK"])
    # 생선 (위쪽 튀어나온)
    for y in range(8, 18):
        for x in range(28, 36):
            img.putpixel((ox + x, oy + y), PAL["ACCENT_BLUE"])


def draw_crate_wood(img, idx, ox, oy, args):
    """시설 6: 나무 상자"""
    for y in range(20, 56):
        for x in range(8, 56):
            color = PAL["WOOD_LIGHT"] if (x // 4) % 2 == 0 else PAL["WOOD_MID"]
            img.putpixel((ox + x, oy + y), color)
    # 테두리
    for x in range(8, 56):
        img.putpixel((ox + x, oy + 20), PAL["WOOD_DARK"])
        img.putpixel((ox + x, oy + 55), PAL["WOOD_DARK"])
    for y in range(20, 56):
        img.putpixel((ox + 8, oy + y), PAL["WOOD_DARK"])
        img.putpixel((ox + 55, oy + y), PAL["WOOD_DARK"])
    # X 자 보강
    for i in range(20, 56):
        img.putpixel((ox + i, oy + i), PAL["WOOD_DARK"])
        img.putpixel((ox + i + 30, oy + i + 30) if i + 30 < 56 else None, oy + i) if False else None
    # 위에서 못 그렸으니 X자로 단순화
    for i in range(15, 40):
        if 20 <= i < 56 and 20 <= i < 56:
            img.putpixel((ox + 8 + i, oy + 20 + i), PAL["WOOD_DARK"])


def draw_anvil(img, idx, ox, oy, args):
    """시설 7: 모루 (금속)"""
    # 받침
    for y in range(40, 56):
        for x in range(16, 48):
            img.putpixel((ox + x, oy + y), PAL["METAL_DARK"])
    # 몸통
    for y in range(20, 40):
        for x in range(20, 44):
            img.putpixel((ox + x, oy + y), PAL["METAL_MID"])
    # 상판
    for y in range(14, 22):
        for x in range(8, 56):
            img.putpixel((ox + x, oy + y), PAL["METAL_MID"] if 14 < y < 20 else PAL["METAL_LIGHT"])
    # 하이라이트
    img.putpixel((ox + 10, oy + 16), PAL["METAL_LIGHT"])


def draw_workbench(img, idx, ox, oy, args):
    """시설 8: 작업대"""
    # 상판
    for y in range(16, 28):
        for x in range(8, 56):
            color = PAL["WOOD_LIGHT"] if y == 16 else PAL["WOOD_MID"]
            img.putpixel((ox + x, oy + y), color)
    # 다리 4개
    for x in [12, 50]:
        for y in range(28, 56):
            img.putpixel((ox + x, oy + y), PAL["WOOD_DARK"])
    # 도구 (망치)
    for y in range(8, 18):
        img.putpixel((ox + 36, oy + y), PAL["WOOD_MID"])
    img.putpixel((ox + 35, oy + 8), PAL["METAL_MID"])
    img.putpixel((ox + 37, oy + 8), PAL["METAL_MID"])
    img.putpixel((ox + 34, oy + 9), PAL["METAL_DARK"])
    img.putpixel((ox + 38, oy + 9), PAL["METAL_DARK"])


def draw_chest(img, idx, ox, oy, args):
    """시설 9: 보물상자"""
    # 본체
    for y in range(24, 56):
        for x in range(8, 56):
            color = PAL["WOOD_MID"] if (x // 4) % 2 == 0 else PAL["WOOD_DARK"]
            img.putpixel((ox + x, oy + y), color)
    # 뚜껑 (반원)
    for y in range(8, 24):
        for x in range(8, 56):
            d = (y - 24) ** 2 / 16 ** 2 + (x - 32) ** 2 / 24 ** 2
            if d <= 1.0:
                img.putpixel((ox + x, oy + y), PAL["WOOD_LIGHT"] if (x // 4) % 2 == 0 else PAL["WOOD_MID"])
    # 금속 띠
    for y in range(30, 36):
        for x in range(8, 56):
            img.putpixel((ox + x, oy + y), PAL["ACCENT_YEL"])
    # 자물쇠
    for y in range(36, 44):
        for x in range(28, 36):
            img.putpixel((ox + x, oy + y), PAL["METAL_DARK"])
    img.putpixel((ox + 32, oy + 44), PAL["METAL_LIGHT"])


def draw_net_drying(img, idx, ox, oy, args):
    """시설 10: 마른 그물"""
    # 그물 본체
    for y in range(20, 56):
        for x in range(8, 56):
            # 격자 무늬
            if (x + y) % 4 == 0 or (x - y) % 4 == 0:
                img.putpixel((ox + x, oy + y), PAL["ACCENT_WHITE"])
    # 기둥
    for y in range(8, 56):
        img.putpixel((ox + 8, oy + y), PAL["WOOD_DARK"])
        img.putpixel((ox + 55, oy + y), PAL["WOOD_DARK"])
    # 매달린 물고기
    for cx in [20, 32, 44]:
        for y in range(24, 32):
            for x in range(cx - 2, cx + 2):
                if (x - cx) ** 2 + (y - 28) ** 2 <= 4:
                    img.putpixel((ox + x, oy + y), PAL["ACCENT_BLUE"])


def draw_mailbox(img, idx, ox, oy, args):
    """시설 11: 우체통"""
    # 기둥
    for y in range(30, 56):
        img.putpixel((ox + 32, oy + y), PAL["WOOD_MID"])
        img.putpixel((ox + 34, oy + y), PAL["WOOD_DARK"])
    # 통 (빨간 둥근)
    for y in range(8, 30):
        for x in range(16, 48):
            d = math.hypot((x - 32) / 16, (y - 18) / 11)
            if d <= 1.0:
                if d > 0.8:
                    img.putpixel((ox + x, oy + y), PAL["WOOD_DARK"])
                else:
                    img.putpixel((ox + x, oy + y), PAL["ACCENT_RED"])
    # 편지봉투 (앞)
    for y in range(22, 28):
        for x in range(22, 42):
            img.putpixel((ox + x, oy + y), PAL["ACCENT_WHITE"])


def draw_well(img, idx, ox, oy, args):
    """시설 12: 우물 (둥근 + 지붕)"""
    # 받침
    for y in range(36, 60):
        for x in range(8, 56):
            d = math.hypot((x - 32) / 24, (y - 48) / 12)
            if d <= 1.0:
                img.putpixel((ox + x, oy + y), PAL["STONE_MID"] if d < 0.7 else PAL["STONE_DARK"])
    # 입구 (어두운 원)
    for y in range(40, 50):
        for x in range(24, 40):
            d = math.hypot(x - 32, y - 45)
            if d <= 7:
                img.putpixel((ox + x, oy + y), PAL["WATER_DEEP"])
    # 지붕 (빗장)
    for y in range(8, 22):
        for x in range(4 + (y - 8), 60 - (y - 8)):
            img.putpixel((ox + x, oy + y), PAL["WOOD_DARK"])
    # 기둥
    for y in range(22, 40):
        img.putpixel((ox + 4, oy + y), PAL["WOOD_MID"])
        img.putpixel((ox + 59, oy + y), PAL["WOOD_MID"])


def draw_stone_path_marker(img, idx, ox, oy, args):
    """시설 13: 이정표 (돌 + 화살표)"""
    # 받침돌
    for y in range(40, 56):
        for x in range(12, 52):
            img.putpixel((ox + x, oy + y), PAL["STONE_MID"])
    # 작은 돌
    for y in range(16, 40):
        for x in range(20, 44):
            d = math.hypot((x - 32) / 12, (y - 28) / 12)
            if d <= 1.0:
                if d > 0.8:
                    img.putpixel((ox + x, oy + y), PAL["STONE_DARK"])
                else:
                    img.putpixel((ox + x, oy + y), PAL["STONE_LIGHT"])
    # 화살표 (좌측)
    for y in range(24, 32):
        for x in range(20, 30):
            img.putpixel((ox + x, oy + y), PAL["BARK"])
        img.putpixel((ox + 19, oy + 28), PAL["BARK"])


def draw_flag_pole(img, idx, ox, oy, args):
    """시설 14: 깃대"""
    # 기둥
    for y in range(8, 60):
        img.putpixel((ox + 16, oy + y), PAL["WOOD_MID"])
        img.putpixel((ox + 18, oy + y), PAL["WOOD_DARK"])
    # 깃 (삼각형)
    for i in range(20):
        for x in range(20, 20 + 20 - i):
            img.putpixel((ox + x, oy + 8 + i), PAL["ACCENT_RED"] if i < 5 else PAL["ACCENT_BLUE"])
    # 받침
    for y in range(58, 62):
        for x in range(10, 24):
            img.putpixel((ox + x, oy + y), PAL["STONE_DARK"])


def draw_signboard(img, idx, ox, oy, args):
    """시설 15: 큰 표지판"""
    # 기둥 2개
    for y in range(28, 60):
        img.putpixel((ox + 12, oy + y), PAL["WOOD_MID"])
        img.putpixel((ox + 51, oy + y), PAL["WOOD_MID"])
    # 판
    for y in range(4, 30):
        for x in range(8, 56):
            color = PAL["WOOD_LIGHT"] if (x + y) % 4 < 2 else PAL["WOOD_MID"]
            img.putpixel((ox + x, oy + y), color)
    # 가장자리
    for x in range(8, 56):
        img.putpixel((ox + x, oy + 4), PAL["WOOD_DARK"])
        img.putpixel((ox + x, oy + 29), PAL["WOOD_DARK"])
    # 텍스트 흉내 (3줄)
    for y in [12, 17, 22]:
        for x in range(14, 50, 5):
            img.putpixel((ox + x, oy + y), PAL["BARK"])


# === 수족관 10 (32x32) ===

def draw_small_tank_a(img, idx, ox, oy, args):
    """수족관 1: 작은 수조 A (네모 유리)"""
    # 외곽 프레임
    for y in range(8, 30):
        for x in range(6, 26):
            edge = (y == 8 or y == 29 or x == 6 or x == 25)
            if edge:
                img.putpixel((ox + x, oy + y), PAL["METAL_DARK"])
            else:
                # 유리 (반투명 표현: 물색)
                img.putpixel((ox + x, oy + y), PAL["WATER_LIGHT"])
    # 모래
    for y in range(26, 29):
        for x in range(7, 25):
            img.putpixel((ox + x, oy + y), PAL["PATH_LIGHT"])
    # 물고기
    for y in range(16, 20):
        for x in range(14, 18):
            img.putpixel((ox + x, oy + y), PAL["ACCENT_RED"])


def draw_small_tank_b(img, idx, ox, oy, args):
    """수족관 2: 작은 수조 B (둥근)"""
    for y in range(32):
        for x in range(32):
            d = math.hypot((x - 16) / 10, (y - 19) / 11)
            if d <= 1.0:
                if d > 0.85:
                    img.putpixel((ox + x, oy + y), PAL["METAL_DARK"])
                else:
                    img.putpixel((ox + x, oy + y), PAL["WATER_LIGHT"])
    # 모래
    for y in range(26, 30):
        for x in range(8, 24):
            if math.hypot(x - 16, y - 28) < 9:
                img.putpixel((ox + x, oy + y), PAL["PATH_LIGHT"])
    # 작은 물고기
    img.putpixel((ox + 14, oy + 18), PAL["ACCENT_YEL"])
    img.putpixel((ox + 15, oy + 18), PAL["ACCENT_YEL"])
    img.putpixel((ox + 18, oy + 22), PAL["ACCENT_PINK"])


def draw_tank_filter(img, idx, ox, oy, args):
    """수족관 3: 여과기"""
    # 본체 (세로 박스)
    for y in range(6, 28):
        for x in range(10, 22):
            edge = (x == 10 or x == 21 or y == 6 or y == 27)
            if edge:
                img.putpixel((ox + x, oy + y), PAL["METAL_DARK"])
            else:
                img.putpixel((ox + x, oy + y), PAL["METAL_MID"])
    # 내부 거품
    for y in range(10, 20):
        for x in range(13, 19):
            if (x + y) % 3 == 0:
                img.putpixel((ox + x, oy + y), PAL["WATER_FOAM"])
    # 호스
    for y in range(20, 31):
        img.putpixel((ox + 16, oy + y), PAL["METAL_DARK"])


def draw_tank_plant_a(img, idx, ox, oy, args):
    """수족관 4: 수초 A (길게)"""
    # 여러 잎
    leaves = [(12, 26, 8, -1), (16, 28, 10, 0), (20, 26, 8, 1), (16, 24, 6, 0)]
    for cx, base, h, lean in leaves:
        for y in range(base - h, base):
            dx = int((y - (base - h)) * 0.3 * lean)
            x = cx + dx
            if 0 <= x < 32:
                color = PAL["GRASS_DARK"] if y < base - h + 3 else PAL["GRASS_MID"]
                img.putpixel((ox + x, oy + y), color)


def draw_tank_plant_b(img, idx, ox, oy, args):
    """수족관 5: 수초 B (둥근 잎)"""
    # 잎 3장
    for cx, cy in [(10, 22), (16, 18), (22, 22)]:
        for y in range(32):
            for x in range(32):
                d = math.hypot(x - cx, y - cy)
                if d <= 4:
                    if d > 3:
                        img.putpixel((ox + x, oy + y), PAL["GRASS_DARK"])
                    else:
                        img.putpixel((ox + x, oy + y), PAL["GRASS_MID"])


def draw_tank_decor_castle(img, idx, ox, oy, args):
    """수족관 6: 수족관 성 (장식)"""
    # 본체
    for y in range(18, 30):
        for x in range(8, 24):
            img.putpixel((ox + x, oy + y), PAL["STONE_MID"])
    # 탑
    for y in range(10, 18):
        for x in range(8, 12):
            img.putpixel((ox + x, oy + y), PAL["STONE_MID"])
    for y in range(10, 18):
        for x in range(20, 24):
            img.putpixel((ox + x, oy + y), PAL["STONE_MID"])
    # 중간
    for y in range(6, 14):
        for x in range(13, 19):
            img.putpixel((ox + x, oy + y), PAL["STONE_MID"])
    # 이빨
    for y in range(8, 10):
        for x in [8, 11, 13, 16, 20, 23]:
            img.putpixel((ox + x, oy + y), PAL["STONE_MID"])
    # 입구
    for y in range(24, 30):
        for x in range(14, 18):
            img.putpixel((ox + x, oy + y), PAL["BARK"])


def draw_tank_decor_shipwreck(img, idx, ox, oy, args):
    """수족관 7: 수족관 난파선"""
    # 선체 (대각선으로 기울어진)
    for y in range(18, 28):
        for x in range(6, 26):
            if 8 <= y - 18 <= 9 and (x + (y - 18) // 2) % 5 != 0:
                img.putpixel((ox + x, oy + y), PAL["WOOD_DARK"] if y < 23 else PAL["WOOD_MID"])
    # 돛대
    for y in range(6, 18):
        img.putpixel((ox + 18, oy + y), PAL["WOOD_DARK"])
    # 돛 (찢어진)
    for y in range(8, 16):
        for x in range(19, 26):
            if (x - 19) < (16 - y) * 1.5:
                img.putpixel((ox + x, oy + y), PAL["ACCENT_WHITE"])


def draw_tank_decor_cave(img, idx, ox, oy, args):
    """수족관 8: 수족관 동굴"""
    for y in range(32):
        for x in range(32):
            d = math.hypot((x - 16) / 10, (y - 20) / 8)
            if d <= 1.0:
                if d > 0.85:
                    img.putpixel((ox + x, oy + y), PAL["STONE_DARK"])
                else:
                    img.putpixel((ox + x, oy + y), PAL["STONE_MID"])
    # 입구 (어두운)
    for y in range(18, 26):
        for x in range(12, 20):
            d = math.hypot(x - 16, y - 22)
            if d <= 4:
                img.putpixel((ox + x, oy + y), PAL["BARK"])


def draw_tank_substrate_gravel(img, idx, ox, oy, args):
    """수족관 9: 자갈 바닥"""
    # 자갈 여러 개
    import random
    rng = random.Random(42)
    for _ in range(20):
        cx = rng.randint(2, 29)
        cy = rng.randint(8, 28)
        rx = rng.randint(2, 4)
        ry = rng.randint(1, 3)
        color = rng.choice([PAL["STONE_LIGHT"], PAL["STONE_MID"], PAL["STONE_DARK"]])
        for y in range(32):
            for x in range(32):
                if (x - cx) ** 2 / rx ** 2 + (y - cy) ** 2 / ry ** 2 <= 1.0:
                    img.putpixel((ox + x, oy + y), color)


def draw_tank_substrate_sand(img, idx, ox, oy, args):
    """수족관 10: 모래 바닥"""
    for y in range(32):
        for x in range(32):
            # 사인 패턴 + 노이즈
            n = (x * 7 + y * 13) % 5
            if n < 2:
                img.putpixel((ox + x, oy + y), PAL["PATH_LIGHT"])
            elif n < 4:
                img.putpixel((ox + x, oy + y), PAL["PATH_MAIN"])
            else:
                img.putpixel((ox + x, oy + y), PAL["PATH_EDGE"])


# === Prop 등록 (50개) ===

# 수변 15 (small 32x32)
add_small("lily_pad", "shoreline", draw_lily_pad)
add_small("lily_pad_flower", "shoreline", draw_lily_pad_large)
add_small("reed_cluster", "shoreline", draw_reed_cluster)
add_small("reed_tall", "shoreline", draw_reed_tall)
add_small("cattail", "shoreline", draw_cattail)
add_small("shore_rock", "shoreline", draw_shore_rock)
add_small("shore_rock_small", "shoreline", draw_shore_rock_small)
add_small("shore_pebbles", "shoreline", draw_shore_pebbles)
add_small("driftwood", "shoreline", draw_driftwood)
add_small("waterlily_white", "shoreline", draw_waterlily_white)
add_small("waterlily_pink", "shoreline", draw_waterlily_pink)
add_small("foam_pile", "shoreline", draw_foam_pile)
add_small("ripple_stone", "shoreline", draw_ripple_stone)
add_small("mossy_rock", "shoreline", draw_mossy_rock)
add_small("fishing_buoy", "shoreline", draw_fishing_buoy)

# 잔디 10 (small 32x32)
add_small("grass_tuft", "grass", draw_grass_tuft)
add_small("flower_yellow", "grass", draw_flower_yellow)
add_small("flower_pink", "grass", draw_flower_pink)
add_small("flower_white", "grass", draw_flower_white)
add_small("flower_purple", "grass", draw_flower_purple)
add_small("mushroom_red", "grass", draw_mushroom_red)
add_small("mushroom_brown", "grass", draw_mushroom_brown)
add_small("small_bush", "grass", draw_small_bush)
add_small("fallen_leaves", "grass", draw_fallen_leaves)
add_small("acorn", "grass", draw_acorn)

# 시설 15 (large 64x64)
add_large("wood_fence_h", "facility", draw_wood_fence_h)
add_large("wood_fence_v", "facility", draw_wood_fence_v)
add_large("lantern_standing", "facility", draw_lantern_standing)
add_large("sign_wood", "facility", draw_sign_wood)
add_large("barrel_fish", "facility", draw_barrel_fish)
add_large("crate_wood", "facility", draw_crate_wood)
add_large("anvil", "facility", draw_anvil)
add_large("workbench", "facility", draw_workbench)
add_large("chest", "facility", draw_chest)
add_large("net_drying", "facility", draw_net_drying)
add_large("mailbox", "facility", draw_mailbox)
add_large("well", "facility", draw_well)
add_large("stone_path_marker", "facility", draw_stone_path_marker)
add_large("flag_pole", "facility", draw_flag_pole)
add_large("signboard", "facility", draw_signboard)

# 수족관 10 (small 32x32)
add_small("small_tank_a", "aquarium", draw_small_tank_a)
add_small("small_tank_b", "aquarium", draw_small_tank_b)
add_small("tank_filter", "aquarium", draw_tank_filter)
add_small("tank_plant_a", "aquarium", draw_tank_plant_a)
add_small("tank_plant_b", "aquarium", draw_tank_plant_b)
add_small("tank_decor_castle", "aquarium", draw_tank_decor_castle)
add_small("tank_decor_shipwreck", "aquarium", draw_tank_decor_shipwreck)
add_small("tank_decor_cave", "aquarium", draw_tank_decor_cave)
add_small("tank_substrate_gravel", "aquarium", draw_tank_substrate_gravel)
add_small("tank_substrate_sand", "aquarium", draw_tank_substrate_sand)

assert len(PROP_DEFS) == 50, f"expected 50, got {len(PROP_DEFS)}"


# === 메인 ===

def main() -> int:
    out_dir = Path(__file__).resolve().parent.parent / "godot_fishing_aquarium" / "assets" / "decor"
    out_dir.mkdir(parents=True, exist_ok=True)

    img = Image.new("RGBA", (ATLAS_W, ATLAS_H), (0, 0, 0, 0))

    # small 그리기
    small_idx = 0
    large_idx = 0
    small_meta = []
    large_meta = []

    for prop in PROP_DEFS:
        if prop["kind"] == "small":
            col = small_idx % SMALL_COLS
            row = small_idx // SMALL_COLS
            ox = col * SMALL_W
            oy = row * SMALL_H
            prop["drawer"](img, small_idx, ox, oy, prop["args"])
            small_meta.append({
                "atlas_index": small_idx,
                "name": prop["name"],
                "category": prop["category"],
                "kind": "small",
                "atlas_pos": [col, row],
                "pixel_size": [SMALL_W, SMALL_H],
            })
            small_idx += 1
        else:
            col = large_idx % LARGE_COLS
            row = large_idx // LARGE_COLS
            ox = col * LARGE_W
            oy = SMALL_GRID_H + row * LARGE_H
            prop["drawer"](img, large_idx, ox, oy, prop["args"])
            large_meta.append({
                "atlas_index": 1000 + large_idx,  # 1000+ for large (avoid collision)
                "name": prop["name"],
                "category": prop["category"],
                "kind": "large",
                "atlas_pos": [col, SMALL_ROWS + row],  # atlas_pos는 atlas 좌표
                "pixel_size": [LARGE_W, LARGE_H],
            })
            large_idx += 1

    out_png = out_dir / "map_decor_v01.png"
    img.save(out_png, "PNG", optimize=True)

    import_path = out_dir / "map_decor_v01.png.import"
    import_path.write_text("""[remap]
importer="texture"
type="CompressedTexture2D"
uid="uid://b8v01decor"
path="res://.godot/imported/map_decor_v01.png-aabbccddeeff00112233445566778899.ctex"
metadata={
"vram_texture": false
}
[deps]
source_file="res://assets/decor/map_decor_v01.png"
dest_files=["res://.godot/imported/map_decor_v01.png-aabbccddeeff00112233445566778899.ctex"]
[params]
compress/mode=0
compress/high_quality=false
compress/lossy_quality=0.7
compress/hdr_compression=1
compress/normal_map=0
compress/channel_pack=0
mipmaps/generate=false
mipmaps/limit=-1
roughness/mode=0
roughness/src_normal=""
process/fix_alpha_border=true
process/premult_alpha=false
process/normal_map_invert_y=false
process/hdr_as_srgb=false
process/hdr_clamp_exposure=false
process/size_limit=0
detect_3d/compress_to=1
""")

    out_json = out_dir / "map_decor_v01.json"
    out_json.write_text(json.dumps({
        "asset_key": "map_decor_v01",
        "category": "decor_atlas",
        "path": "res://assets/decor/map_decor_v01.png",
        "atlas_width": ATLAS_W,
        "atlas_height": ATLAS_H,
        "sections": {
            "small_32x32": {
                "cell_size": [SMALL_W, SMALL_H],
                "cols": SMALL_COLS,
                "rows": SMALL_ROWS,
                "grid_offset": [0, 0],
            },
            "large_64x64": {
                "cell_size": [LARGE_W, LARGE_H],
                "cols": LARGE_COLS,
                "rows": LARGE_ROWS,
                "grid_offset": [0, SMALL_GRID_H],
            },
        },
        "props": small_meta + large_meta,
        "source_method": "procedural",
        "generator": "tools/generate_v01_decor.py",
        "palette_source": "tools/generate_v08_tileset.py (동일 팔레트)",
    }, ensure_ascii=False, indent=2) + "\n")

    manifest_path = out_dir / "map_decor_v01.manifest.json"
    manifest_path.write_text(json.dumps({
        "version": "v01",
        "phase": "Phase 4 (map polish 9 phases)",
        "prop_count": 50,
        "categories": {
            "shoreline": 15,
            "grass": 10,
            "facility": 15,
            "aquarium": 10,
        },
        "palette": {k: "#%02X%02X%02X" % v[:3] for k, v in PAL.items()},
        "names": [p["name"] for p in PROP_DEFS],
    }, ensure_ascii=False, indent=2) + "\n")

    print(f"OK: {out_png} ({out_png.stat().st_size} bytes)")
    print(f"OK: {out_json}")
    print(f"OK: {import_path}")
    print(f"OK: {manifest_path}")
    print(f"Small props: {len(small_meta)}")
    print(f"Large props: {len(large_meta)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
