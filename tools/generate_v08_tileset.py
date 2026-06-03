#!/usr/bin/env python3
"""
v08 타일셋 생성 (map polish 9 phases - Phase 2).

기준 화면 스펙 (docs/map-polish/reference-screen-spec.md) 팔레트 + 24타일 명세를
PIL로 procedural 생성. deterministic hash로 시드 고정, 외부 의존 없음.

사용법:
    python3 tools/generate_v08_tileset.py

산출물:
    godot_fishing_aquarium/assets/tilesets/map_tiles_fishery_generated_v08.png (256x128)
    godot_fishing_aquarium/assets/tilesets/map_tiles_fishery_generated_v08.png.import
    godot_fishing_aquarium/assets/tilesets/map_tiles_fishery_generated_v08.json
    godot_fishing_aquarium/assets/tilesets/map_tiles_fishery_generated_v08.manifest.json
"""
import json
import os
import sys
from pathlib import Path

from PIL import Image, ImageDraw

# --- 팔레트 (불변, reference-screen-spec.md §3) ---
PAL = {
    "GRASS_LIGHT": (0x52, 0xC9, 0x4A, 0xFF),
    "GRASS_MID":   (0x2F, 0xA8, 0x3A, 0xFF),
    "GRASS_DARK":  (0x1F, 0x7A, 0x32, 0xFF),
    "GRASS_LIME":  (0x86, 0xE3, 0x5C, 0xFF),
    "WATER_LIGHT": (0x74, 0xD7, 0xC7, 0xFF),
    "WATER_MID":   (0x38, 0xAE, 0xB5, 0xFF),
    "WATER_DEEP":  (0x1B, 0x72, 0x8D, 0xFF),
    "PATH_LIGHT":  (0xEA, 0xD1, 0x9A, 0xFF),
    "PATH_MAIN":   (0xD8, 0xB7, 0x7A, 0xFF),
    "PATH_EDGE":   (0xB9, 0x8F, 0x58, 0xFF),
    "WOOD_LIGHT":  (0xB0, 0x76, 0x42, 0xFF),
    "WOOD_MID":    (0x8A, 0x5A, 0x2E, 0xFF),
    "WOOD_DARK":   (0x5C, 0x3A, 0x1E, 0xFF),
    "ACCENT_YEL":  (0xFF, 0xD8, 0x5A, 0xFF),
    "ACCENT_PINK": (0xFF, 0x8F, 0xB3, 0xFF),
    "ACCENT_PUR":  (0xB5, 0x8C, 0xFF, 0xFF),
    "ACCENT_WHITE":(0xF4, 0xFF, 0xF0, 0xFF),
    # 뎁스 그림자용 (메인 색상의 어두운 변형)
    "GRASS_DEEP":  (0x15, 0x60, 0x26, 0xFF),
    "WATER_FOAM":  (0xE0, 0xFA, 0xF4, 0xFF),  # 거품/하이라이트
}

# --- 타일 정의 (24개) ---
TILE_DEFS = [
    # (id, name, role)
    (0,  "grass_base",          "기본 잔디"),
    (1,  "grass_lime",          "밝은 잔디/하이라이트"),
    (2,  "grass_dark",          "짙은 잔디/그늘"),
    (3,  "grass_edge_water",    "잔디-물 엣지 (shore)"),
    (4,  "grass_edge_path",     "잔디-길 엣지"),
    (5,  "grass_corner",        "잔디 코너 (양쪽 엣지)"),
    (6,  "path_main",           "메인 흙길 (전체)"),
    (7,  "path_vertical",       "세로 길"),
    (8,  "path_horizontal",     "가로 길"),
    (9,  "path_t",              "T자 길"),
    (10, "path_cross",          "+자 길 (교차로)"),
    (11, "path_corner",         "코너 길"),
    (12, "path_edge_grass",     "길-잔디 가장자리"),
    (13, "path_edge_water",     "길-물 가장자리"),
    (14, "water_shallow",       "얕은 물"),
    (15, "water_mid",           "중간 물"),
    (16, "water_deep",          "깊은 물"),
    (17, "water_edge_grass",    "물-잔디 shore"),
    (18, "water_edge_path",     "물-길 shore"),
    (19, "water_edge_corner",   "물 코너 shore"),
    (20, "bridge_horizontal",   "가로 다리"),
    (21, "bridge_vertical",     "세로 다리"),
    (22, "plaza_sand",          "모래/베이지 광장"),
    (23, "plaza_sand_edge",     "모래-잔디 가장자리"),
]
# 24~31 슬롯은 v07 호환 alias로 채움 (같은 타일을 가리킴)
ALIAS = {
    24: 0,   # 옛 grass
    25: 14,  # 옛 water base
    26: 6,   # 옛 path base
    27: 17,  # 옛 shore
    28: 20,  # 옛 bridge_h
    29: 21,  # 옛 bridge_v
    30: 22,  # 옛 plaza
    31: 7,   # 옛 path_v
}


# === deterministic noise ===

def h1(x: int, y: int, seed: int = 0x5F3759DF) -> int:
    """32-bit integer hash (deterministic, no numpy)."""
    h = (x * 374761393 + y * 668265263 + seed) & 0xFFFFFFFF
    h = (h ^ (h >> 13)) * 1274126177 & 0xFFFFFFFF
    h = (h ^ (h >> 16)) & 0xFFFFFFFF
    return h


def n01(x: int, y: int, seed: int = 0) -> float:
    """0.0~1.0 deterministic noise."""
    return (h1(x, y, seed) & 0xFFFF) / 65535.0


def n_threshold(x: int, y: int, t: float, seed: int = 0) -> bool:
    return n01(x, y, seed) < t


# === pixel helpers ===

def fill_tile(img: Image.Image, idx: int, color: tuple) -> None:
    """단일 색으로 타일 채우기 (0~23 슬롯 위치)."""
    ox = (idx % 8) * 32
    oy = (idx // 8) * 32
    for y in range(32):
        for x in range(32):
            img.putpixel((ox + x, oy + y), color)


def put(img: Image.Image, idx: int, x: int, y: int, color: tuple) -> None:
    """타일 좌표 (x,y)에 픽셀 1개 그리기."""
    if 0 <= x < 32 and 0 <= y < 32:
        ox = (idx % 8) * 32
        oy = (idx // 8) * 32
        img.putpixel((ox + x, oy + y), color)


def put_safe(img: Image.Image, idx: int, x: int, y: int, color: tuple) -> None:
    put(img, idx, x, y, color)


# === 타일별 그리기 ===

def draw_grass_base(img: Image.Image, idx: int) -> None:
    fill_tile(img, idx, PAL["GRASS_MID"])
    # 잔디 잎 표현: 작은 세로 획 (GRASS_LIGHT/GRASS_DARK)
    for x in range(32):
        for y in range(32):
            n = n01(x, y, seed=0xA1)
            if n < 0.06 and y < 30:
                put(img, idx, x, y, PAL["GRASS_LIME"])
            elif n < 0.10 and y < 30:
                put(img, idx, x, y, PAL["GRASS_DARK"])
            # 하이라이트 점
            if 0.92 < n < 0.95:
                put(img, idx, x, y, PAL["GRASS_LIGHT"])


def draw_grass_lime(img: Image.Image, idx: int) -> None:
    fill_tile(img, idx, PAL["GRASS_LIME"])
    # 가장자리는 GRASS_MID
    for x in range(32):
        for y in range(32):
            edge = (x < 3 or x > 28 or y < 3 or y > 28)
            if edge and n01(x, y, 0xB2) < 0.7:
                put(img, idx, x, y, PAL["GRASS_MID"])
    # 중앙에 GRASS_LIGHT 점묘
    for x in range(8, 24):
        for y in range(8, 24):
            if n01(x, y, 0xB3) < 0.12:
                put(img, idx, x, y, PAL["GRASS_LIGHT"])


def draw_grass_dark(img: Image.Image, idx: int) -> None:
    fill_tile(img, idx, PAL["GRASS_DARK"])
    # GRASS_MID 점묘 + GRASS_DEEP 그림자
    for x in range(32):
        for y in range(32):
            n = n01(x, y, 0xC3)
            if n < 0.08:
                put(img, idx, x, y, PAL["GRASS_MID"])
            elif n < 0.13:
                put(img, idx, x, y, PAL["GRASS_LIME"])
            # 하단 + 우측 그림자 (좌상단 광원)
            if (x > 22 and y > 22) and n01(x, y, 0xC4) < 0.6:
                put(img, idx, x, y, PAL["GRASS_DEEP"])


def draw_grass_edge_water(img: Image.Image, idx: int) -> None:
    """상단 잔디, 하단 물, 경계 6~9px 불규칙"""
    # 잔디 윗부분
    for x in range(32):
        for y in range(32):
            if y < 18:
                # 잔디 (random lime/dark 톤)
                n = n01(x, y, 0xD1)
                if n < 0.1:
                    put(img, idx, x, y, PAL["GRASS_LIME"])
                elif n < 0.15:
                    put(img, idx, x, y, PAL["GRASS_DARK"])
                else:
                    put(img, idx, x, y, PAL["GRASS_MID"])
            elif y < 23:
                # 경계: 거품 + 흙 흔들림
                if n01(x, y, 0xD2) < 0.4:
                    put(img, idx, x, y, PAL["GRASS_DARK"])
                else:
                    put(img, idx, x, y, PAL["WATER_FOAM"])
            else:
                # 물 (얕은)
                n = n01(x, y, 0xD3)
                if n < 0.05:
                    put(img, idx, x, y, PAL["WATER_FOAM"])
                else:
                    put(img, idx, x, y, PAL["WATER_LIGHT"])


def draw_grass_edge_path(img: Image.Image, idx: int) -> None:
    """상단 잔디, 하단 길, 경계 4~7px 지그재그"""
    for x in range(32):
        for y in range(32):
            if y < 22:
                n = n01(x, y, 0xE1)
                if n < 0.1:
                    put(img, idx, x, y, PAL["GRASS_LIME"])
                elif n < 0.15:
                    put(img, idx, x, y, PAL["GRASS_DARK"])
                else:
                    put(img, idx, x, y, PAL["GRASS_MID"])
            elif y < 26:
                # 경계: 흙먼지/길 침범
                if n01(x, y, 0xE2) < 0.5:
                    put(img, idx, x, y, PAL["PATH_EDGE"])
                else:
                    put(img, idx, x, y, PAL["PATH_LIGHT"])
            else:
                put(img, idx, x, y, PAL["PATH_MAIN"])


def draw_grass_corner(img: Image.Image, idx: int) -> None:
    """L자 코너: 우측+하단이 다른 terrain (여기선 path)"""
    for x in range(32):
        for y in range(32):
            in_corner = (x > 20 and y > 20)  # 우하단 코너
            near_right = (x > 24 and y > 16)
            near_bot = (y > 24 and x > 16)
            if in_corner or near_right or near_bot:
                if n01(x, y, 0xF1) < 0.5:
                    put(img, idx, x, y, PAL["PATH_LIGHT"])
                else:
                    put(img, idx, x, y, PAL["PATH_MAIN"])
            else:
                n = n01(x, y, 0xF2)
                if n < 0.1:
                    put(img, idx, x, y, PAL["GRASS_LIME"])
                elif n < 0.15:
                    put(img, idx, x, y, PAL["GRASS_DARK"])
                else:
                    put(img, idx, x, y, PAL["GRASS_MID"])


def draw_path_main(img: Image.Image, idx: int) -> None:
    fill_tile(img, idx, PAL["PATH_MAIN"])
    # 가장자리 PATH_EDGE (좌/우/상/하 1~2px)
    for x in range(32):
        for x2 in [0, 1, 30, 31]:
            if n01(x2, x, 0x101) < 0.7:
                put(img, idx, x2, x, PAL["PATH_EDGE"])
    for y in range(32):
        for y2 in [0, 1, 30, 31]:
            if n01(y, y2, 0x102) < 0.7:
                put(img, idx, y, y2, PAL["PATH_EDGE"])
    # PATH_LIGHT 중앙 점묘
    for x in range(32):
        for y in range(32):
            n = n01(x, y, 0x103)
            if n < 0.08:
                put(img, idx, x, y, PAL["PATH_LIGHT"])


def draw_path_strip(img: Image.Image, idx: int, vertical: bool) -> None:
    """세로 또는 가로 길 스트립."""
    # 배경은 잔디
    for x in range(32):
        for y in range(32):
            n = n01(x, y, 0x110 if vertical else 0x111)
            if n < 0.1:
                col = PAL["GRASS_LIME"]
            elif n < 0.15:
                col = PAL["GRASS_DARK"]
            else:
                col = PAL["GRASS_MID"]
            put(img, idx, x, y, col)
    # 길 (vertical: x=10~22, horizontal: y=10~22)
    if vertical:
        for x in range(10, 23):
            for y in range(32):
                edge = (x == 10 or x == 22)
                if edge and n01(x, y, 0x112) < 0.6:
                    put(img, idx, x, y, PAL["PATH_EDGE"])
                else:
                    n = n01(x, y, 0x113)
                    col = PAL["PATH_LIGHT"] if n < 0.1 else PAL["PATH_MAIN"]
                    put(img, idx, x, y, col)
    else:
        for y in range(10, 23):
            for x in range(32):
                edge = (y == 10 or y == 22)
                if edge and n01(x, y, 0x114) < 0.6:
                    put(img, idx, x, y, PAL["PATH_EDGE"])
                else:
                    n = n01(x, y, 0x115)
                    col = PAL["PATH_LIGHT"] if n < 0.1 else PAL["PATH_MAIN"]
                    put(img, idx, x, y, col)


def draw_path_t(img: Image.Image, idx: int) -> None:
    """T자: 상+좌+우 연결, 하단은 잔디"""
    for x in range(32):
        for y in range(32):
            in_path = (y < 23) or (10 <= x < 22 and y >= 23)
            n = n01(x, y, 0x120)
            if in_path:
                edge_h = (y == 22)
                edge_v = (x == 10 or x == 22)
                if (edge_h or edge_v) and n01(x, y, 0x121) < 0.5:
                    put(img, idx, x, y, PAL["PATH_EDGE"])
                else:
                    col = PAL["PATH_LIGHT"] if n < 0.08 else PAL["PATH_MAIN"]
                    put(img, idx, x, y, col)
            else:
                if n < 0.1:
                    put(img, idx, x, y, PAL["GRASS_LIME"])
                elif n < 0.15:
                    put(img, idx, x, y, PAL["GRASS_DARK"])
                else:
                    put(img, idx, x, y, PAL["GRASS_MID"])


def draw_path_cross(img: Image.Image, idx: int) -> None:
    """+자: 상하좌우 모두 연결"""
    for x in range(32):
        for y in range(32):
            in_path = (10 <= x < 22) or (10 <= y < 22)
            n = n01(x, y, 0x130)
            if in_path:
                if n < 0.08:
                    put(img, idx, x, y, PAL["PATH_LIGHT"])
                else:
                    put(img, idx, x, y, PAL["PATH_MAIN"])
            else:
                if n < 0.1:
                    put(img, idx, x, y, PAL["GRASS_LIME"])
                elif n < 0.15:
                    put(img, idx, x, y, PAL["GRASS_DARK"])
                else:
                    put(img, idx, x, y, PAL["GRASS_MID"])


def draw_path_corner(img: Image.Image, idx: int) -> None:
    """L 코너: 우+하 연결"""
    for x in range(32):
        for y in range(32):
            in_path = (y >= 10 and x >= 10) and (y >= 10 or x >= 10) and not (y < 10 and x < 10)
            in_path = (x >= 10 and y < 10) or (x < 10 and y >= 10) or (x >= 10 and y >= 10)
            # 다시 명확히: 우측(x>=10) 또는 하단(y>=10) 영역 = 길
            in_path = x >= 10 or y >= 10
            n = n01(x, y, 0x140)
            if in_path:
                if n < 0.08:
                    put(img, idx, x, y, PAL["PATH_LIGHT"])
                else:
                    put(img, idx, x, y, PAL["PATH_MAIN"])
            else:
                if n < 0.1:
                    put(img, idx, x, y, PAL["GRASS_LIME"])
                elif n < 0.15:
                    put(img, idx, x, y, PAL["GRASS_DARK"])
                else:
                    put(img, idx, x, y, PAL["GRASS_MID"])


def draw_path_edge_grass(img: Image.Image, idx: int) -> None:
    """우측 길, 좌측 잔디, 경계 지그재그"""
    for x in range(32):
        for y in range(32):
            boundary = 14 + int(n01(x, 0, 0x150) * 6) - 3
            if x >= boundary:
                n = n01(x, y, 0x151)
                if n < 0.08:
                    put(img, idx, x, y, PAL["PATH_LIGHT"])
                else:
                    put(img, idx, x, y, PAL["PATH_MAIN"])
            else:
                n = n01(x, y, 0x152)
                if n < 0.1:
                    put(img, idx, x, y, PAL["GRASS_LIME"])
                elif n < 0.15:
                    put(img, idx, x, y, PAL["GRASS_DARK"])
                else:
                    put(img, idx, x, y, PAL["GRASS_MID"])


def draw_path_edge_water(img: Image.Image, idx: int) -> None:
    """우측 물, 좌측 길 + 진흙"""
    for x in range(32):
        for y in range(32):
            boundary = 14 + int(n01(x, 0, 0x160) * 4) - 2
            if x >= boundary:
                # 물
                n = n01(x, y, 0x161)
                if n < 0.05:
                    put(img, idx, x, y, PAL["WATER_FOAM"])
                else:
                    put(img, idx, x, y, PAL["WATER_LIGHT"])
            elif x >= boundary - 3:
                # 진흙 (PATH_EDGE)
                put(img, idx, x, y, PAL["PATH_EDGE"])
            else:
                n = n01(x, y, 0x162)
                if n < 0.08:
                    put(img, idx, x, y, PAL["PATH_LIGHT"])
                else:
                    put(img, idx, x, y, PAL["PATH_MAIN"])


def draw_water(img: Image.Image, idx: int, depth: int) -> None:
    """depth 0=shallow, 1=mid, 2=deep"""
    base = [PAL["WATER_LIGHT"], PAL["WATER_MID"], PAL["WATER_DEEP"]][depth]
    foam_count = [1, 2, 3][depth]  # 깊은 물일수록 잔물결 많음
    fill_tile(img, idx, base)
    # 잔물결 (1~3줄, 흰색/foam 짧은 획)
    for i in range(foam_count):
        y_base = 6 + i * 8
        for x in range(2, 30):
            if n01(x, y_base, 0x200 + depth * 10) < 0.3:
                put(img, idx, x, y_base, PAL["WATER_FOAM"])
    # 깊은 물: 가장자리 WATER_MID 음영
    if depth == 2:
        for x in range(32):
            for y in range(32):
                if (x < 4 or x > 27 or y < 4 or y > 27) and n01(x, y, 0x201) < 0.5:
                    put(img, idx, x, y, PAL["WATER_MID"])
    # 깊은 물: 중앙 어둡게
    if depth == 2:
        for x in range(10, 22):
            for y in range(10, 22):
                if n01(x, y, 0x202) < 0.4:
                    put(img, idx, x, y, PAL["WATER_DEEP"])


def draw_water_edge_grass(img: Image.Image, idx: int) -> None:
    """하단 물, 상단 잔디 shore"""
    for x in range(32):
        for y in range(32):
            if y < 22:
                n = n01(x, y, 0x210)
                if n < 0.1:
                    put(img, idx, x, y, PAL["GRASS_LIME"])
                elif n < 0.15:
                    put(img, idx, x, y, PAL["GRASS_DARK"])
                else:
                    put(img, idx, x, y, PAL["GRASS_MID"])
            elif y < 25:
                # 거품 shore
                if n01(x, y, 0x211) < 0.5:
                    put(img, idx, x, y, PAL["WATER_FOAM"])
                else:
                    put(img, idx, x, y, PAL["GRASS_DARK"])
            else:
                n = n01(x, y, 0x212)
                if n < 0.05:
                    put(img, idx, x, y, PAL["WATER_FOAM"])
                else:
                    put(img, idx, x, y, PAL["WATER_LIGHT"])


def draw_water_edge_path(img: Image.Image, idx: int) -> None:
    """하단 물, 상단 길 (진흙 shore)"""
    for x in range(32):
        for y in range(32):
            if y < 22:
                n = n01(x, y, 0x220)
                if n < 0.08:
                    put(img, idx, x, y, PAL["PATH_LIGHT"])
                else:
                    put(img, idx, x, y, PAL["PATH_MAIN"])
            elif y < 25:
                # 진흙
                if n01(x, y, 0x221) < 0.5:
                    put(img, idx, x, y, PAL["PATH_EDGE"])
                else:
                    put(img, idx, x, y, PAL["WATER_FOAM"])
            else:
                n = n01(x, y, 0x222)
                if n < 0.05:
                    put(img, idx, x, y, PAL["WATER_FOAM"])
                else:
                    put(img, idx, x, y, PAL["WATER_LIGHT"])


def draw_water_edge_corner(img: Image.Image, idx: int) -> None:
    """L자 코너: 우+하 물, 좌+상 잔디"""
    for x in range(32):
        for y in range(32):
            in_water = (x > 20 and y > 20) or (x > 26 and y > 12) or (x > 12 and y > 26)
            if in_water:
                n = n01(x, y, 0x230)
                if n < 0.05:
                    put(img, idx, x, y, PAL["WATER_FOAM"])
                else:
                    put(img, idx, x, y, PAL["WATER_LIGHT"])
            elif x > 22 and y < 20:
                # shore 거품 띠
                if n01(x, y, 0x231) < 0.4:
                    put(img, idx, x, y, PAL["WATER_FOAM"])
                else:
                    put(img, idx, x, y, PAL["GRASS_DARK"])
            elif y > 22 and x < 20:
                if n01(x, y, 0x232) < 0.4:
                    put(img, idx, x, y, PAL["WATER_FOAM"])
                else:
                    put(img, idx, x, y, PAL["GRASS_DARK"])
            else:
                n = n01(x, y, 0x233)
                if n < 0.1:
                    put(img, idx, x, y, PAL["GRASS_LIME"])
                elif n < 0.15:
                    put(img, idx, x, y, PAL["GRASS_DARK"])
                else:
                    put(img, idx, x, y, PAL["GRASS_MID"])


def draw_bridge(img: Image.Image, idx: int, vertical: bool) -> None:
    """목재 다리. 양 끝은 길과 연결, 중앙은 물 위로."""
    # 배경 = 물 (다리 위)
    for x in range(32):
        for y in range(32):
            n = n01(x, y, 0x300)
            if n < 0.05:
                put(img, idx, x, y, PAL["WATER_FOAM"])
            else:
                put(img, idx, x, y, PAL["WATER_LIGHT"])
    # 다리 몸체
    if vertical:
        for y in range(32):
            for x in range(10, 22):
                wood = (y // 4) % 4
                if wood == 0:
                    col = PAL["WOOD_DARK"]
                elif wood == 1:
                    col = PAL["WOOD_LIGHT"]
                elif wood == 2:
                    col = PAL["WOOD_MID"]
                else:
                    col = PAL["WOOD_LIGHT"]
                put(img, idx, x, y, col)
                # 가장자리 그림자
                if x == 10 or x == 21:
                    put(img, idx, x, y, PAL["WOOD_DARK"])
        # 양 끝에 PATH_LIGHT 연결
        for x in range(10, 22):
            put(img, idx, x, 0, PAL["PATH_MAIN"])
            put(img, idx, x, 31, PAL["PATH_MAIN"])
    else:
        for x in range(32):
            for y in range(10, 22):
                wood = (x // 4) % 4
                if wood == 0:
                    col = PAL["WOOD_DARK"]
                elif wood == 1:
                    col = PAL["WOOD_LIGHT"]
                elif wood == 2:
                    col = PAL["WOOD_MID"]
                else:
                    col = PAL["WOOD_LIGHT"]
                put(img, idx, x, y, col)
                if y == 10 or y == 21:
                    put(img, idx, x, y, PAL["WOOD_DARK"])
        for y in range(10, 22):
            put(img, idx, 0, y, PAL["PATH_MAIN"])
            put(img, idx, 31, y, PAL["PATH_MAIN"])


def draw_plaza_sand(img: Image.Image, idx: int) -> None:
    fill_tile(img, idx, PAL["PATH_LIGHT"])
    for x in range(32):
        for y in range(32):
            n = n01(x, y, 0x400)
            if n < 0.06:
                put(img, idx, x, y, PAL["PATH_MAIN"])
            elif n < 0.10:
                put(img, idx, x, y, PAL["PATH_EDGE"])


def draw_plaza_sand_edge(img: Image.Image, idx: int) -> None:
    """모래 + 우하단 잔디 가장자리"""
    for x in range(32):
        for y in range(32):
            boundary_x = 20 + int(n01(0, y, 0x410) * 6) - 3
            boundary_y = 20 + int(n01(x, 0, 0x411) * 6) - 3
            in_grass = x > boundary_x and y > boundary_y
            if in_grass:
                n = n01(x, y, 0x412)
                if n < 0.1:
                    put(img, idx, x, y, PAL["GRASS_LIME"])
                elif n < 0.15:
                    put(img, idx, x, y, PAL["GRASS_DARK"])
                else:
                    put(img, idx, x, y, PAL["GRASS_MID"])
            else:
                n = n01(x, y, 0x413)
                if n < 0.06:
                    put(img, idx, x, y, PAL["PATH_MAIN"])
                elif n < 0.10:
                    put(img, idx, x, y, PAL["PATH_EDGE"])
                else:
                    put(img, idx, x, y, PAL["PATH_LIGHT"])


# === dispatcher ===

DRAWERS = {
    "grass_base":        draw_grass_base,
    "grass_lime":        draw_grass_lime,
    "grass_dark":        draw_grass_dark,
    "grass_edge_water":  draw_grass_edge_water,
    "grass_edge_path":   draw_grass_edge_path,
    "grass_corner":      draw_grass_corner,
    "path_main":         draw_path_main,
    "path_vertical":     lambda img, idx: draw_path_strip(img, idx, True),
    "path_horizontal":   lambda img, idx: draw_path_strip(img, idx, False),
    "path_t":            draw_path_t,
    "path_cross":        draw_path_cross,
    "path_corner":       draw_path_corner,
    "path_edge_grass":   draw_path_edge_grass,
    "path_edge_water":   draw_path_edge_water,
    "water_shallow":     lambda img, idx: draw_water(img, idx, 0),
    "water_mid":         lambda img, idx: draw_water(img, idx, 1),
    "water_deep":        lambda img, idx: draw_water(img, idx, 2),
    "water_edge_grass":  draw_water_edge_grass,
    "water_edge_path":   draw_water_edge_path,
    "water_edge_corner": draw_water_edge_corner,
    "bridge_horizontal": lambda img, idx: draw_bridge(img, idx, False),
    "bridge_vertical":   lambda img, idx: draw_bridge(img, idx, True),
    "plaza_sand":        draw_plaza_sand,
    "plaza_sand_edge":   draw_plaza_sand_edge,
}


def main() -> int:
    out_dir = Path(__file__).resolve().parent.parent / "godot_fishing_aquarium" / "assets" / "tilesets"
    out_dir.mkdir(parents=True, exist_ok=True)

    img = Image.new("RGBA", (256, 128), (0, 0, 0, 0))
    tiles_meta = []
    for idx, name, role in TILE_DEFS:
        if name not in DRAWERS:
            print(f"missing drawer for {name}", file=sys.stderr)
            return 1
        DRAWERS[name](img, idx)
        tiles_meta.append({
            "id": idx,
            "name": name,
            "role": role,
        })
    # alias 슬롯 (24~31): 같은 타일을 다시 그려서 v07 호환
    for alias_idx, src_idx in ALIAS.items():
        ox_src = (src_idx % 8) * 32
        oy_src = (src_idx // 8) * 32
        ox_dst = (alias_idx % 8) * 32
        oy_dst = (alias_idx // 8) * 32
        src_crop = img.crop((ox_src, oy_src, ox_src + 32, oy_src + 32))
        img.paste(src_crop, (ox_dst, oy_dst))

    out_png = out_dir / "map_tiles_fishery_generated_v08.png"
    img.save(out_png, "PNG", optimize=True)

    # .import 파일
    import_path = out_dir / "map_tiles_fishery_generated_v08.png.import"
    import_path.write_text("""[remap]
importer="texture"
type="CompressedTexture2D"
uid="uid://b8v08map_tiles"
path="res://.godot/imported/map_tiles_fishery_generated_v08.png-abcdef1234567890abcdef1234567890.ctex"
metadata={
"vram_texture": false
}
[deps]
source_file="res://assets/tilesets/map_tiles_fishery_generated_v08.png"
dest_files=["res://.godot/imported/map_tiles_fishery_generated_v08.png-abcdef1234567890abcdef1234567890.ctex"]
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

    # JSON
    out_json = out_dir / "map_tiles_fishery_generated_v08.json"
    out_json.write_text(json.dumps({
        "asset_key": "map_tiles_fishery_v08",
        "category": "tileset",
        "path": "res://assets/tilesets/map_tiles_fishery_generated_v08.png",
        "cell_width": 32,
        "cell_height": 32,
        "frames": 32,
        "columns": 8,
        "rows": 4,
        "fps": 1,
        "contexts": ["map"],
        "source_method": "procedural",
        "generator": "tools/generate_v08_tileset.py",
        "palette_source": "docs/map-polish/reference-screen-spec.md §3",
        "tiles": tiles_meta,
        "reserved_aliases": {str(k): v for k, v in ALIAS.items()},
    }, ensure_ascii=False, indent=2) + "\n")

    # manifest
    manifest_path = out_dir / "map_tiles_fishery_generated_v08.manifest.json"
    manifest_path.write_text(json.dumps({
        "version": "v08",
        "phase": "Phase 2 (map polish 9 phases)",
        "tile_count": 24,
        "alias_count": 8,
        "palette": {k: "#%02X%02X%02X" % v[:3] for k, v in PAL.items()},
        "tile_definitions": [{"id": t[0], "name": t[1], "role": t[2]} for t in TILE_DEFS],
    }, ensure_ascii=False, indent=2) + "\n")

    print(f"OK: {out_png} ({out_png.stat().st_size} bytes)")
    print(f"OK: {out_json}")
    print(f"OK: {import_path}")
    print(f"OK: {manifest_path}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
