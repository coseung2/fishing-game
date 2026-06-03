#!/usr/bin/env python3
"""
Phase 6: UI 스킨 생성기 (v08 팔레트).

산출물 (godot_fishing_aquarium/assets/ui/production/ 덮어쓰기):
  - ui_hud_parts_v02.png       (512×64)   — HUD 부품 8종
  - ui_menu_parts_v02.png      (1024×128) — 메뉴 버튼 8종
  - ui_global_chrome_v02.png   (768×384)  — 크롬 8종
  - ui_collection_parts_v05.png (768×144) — 컬렉션 카드 8종

Maint.gd 상수는 그대로 유지 (파일명만 v01→v02).
"""
import sys
import json
from pathlib import Path
from PIL import Image

# === v08 팔레트 기반 UI 팔레트 ===
UI_PAL = {
    "PAPER":      (0xF4, 0xF0, 0xE0, 0xFF),  # 양피지 배경
    "PAPER_DARK": (0xE8, 0xDD, 0xC8, 0xFF),
    "BORDER_LT":  (0xD8, 0xB7, 0x7A, 0xFF),  # 밝은 테두리
    "BORDER_MD":  (0xB9, 0x8F, 0x58, 0xFF),  # 중간 테두리
    "BORDER_DK":  (0x8A, 0x6B, 0x40, 0xFF),  # 어두운 테두리
    "WOOD_BG":    (0xA0, 0x6E, 0x3A, 0xFF),  # 나무 배경
    "WOOD_MID":   (0x8A, 0x5A, 0x2E, 0xFF),
    "WOOD_DARK":  (0x5C, 0x3A, 0x1E, 0xFF),
    "GREEN_BG":   (0x52, 0xC9, 0x4A, 0xFF),  # 그린 버튼
    "GREEN_DK":   (0x2F, 0xA8, 0x3A, 0xFF),
    "BLUE_BG":    (0x38, 0xAE, 0xB5, 0xFF),  # 블루 수족관
    "BLUE_DK":    (0x1B, 0x72, 0x8D, 0xFF),
    "YELLOW":     (0xFF, 0xD8, 0x5A, 0xFF),  # 악센트
    "ORANGE":     (0xF0, 0x8C, 0x36, 0xFF),
    "RED":        (0xE6, 0x4A, 0x4A, 0xFF),
    "WHITE":      (0xFF, 0xFF, 0xFF, 0xFF),
    "TEXT":       (0x3A, 0x2A, 0x1A, 0xFF),  # 진한 갈색 텍스트
    "TEXT_LT":    (0xF4, 0xFF, 0xF0, 0xFF),  # 밝은 텍스트
    "HIGHLIGHT":  (0x86, 0xE3, 0x5C, 0xFF),  # 라임
    "WATER_LT":   (0x74, 0xD7, 0xC7, 0xFF),  # 물색 (depth badge)
    "SHADOW":     (0x00, 0x00, 0x00, 0x40),  # 반투명
}

# === 헬퍼 ===
def c(color_name):
    return UI_PAL[color_name]

def rect(img, ox, oy, x0, y0, x1, y1, color):
    for y in range(y0, y1):
        for x in range(x0, x1):
            img.putpixel((ox + x, oy + y), color)

def rect_outline(img, ox, oy, x0, y0, x1, y1, c1, c2=None):
    """외곽선 (1px, 상단/좌측=c1, 하단/우측=c2)"""
    for x in range(x0, x1):
        img.putpixel((ox + x, oy + y0), c1)
        img.putpixel((ox + x, oy + y1 - 1), c2 or c1)
    for y in range(y0, y1):
        img.putpixel((ox + x0, oy + y), c1)
        img.putpixel((ox + x1 - 1, oy + y), c2 or c1)

def bevel_rect(img, ox, oy, x0, y0, x1, y1, fill, light, dark):
    """입체감 있는 사각형 (bevel)"""
    rect(img, ox, oy, x0, y0, x1, y1, fill)
    hline(img, ox, oy, x0, x1, y0 + 1, light)
    hline(img, ox, oy, x0, x1, y1 - 2, dark)
    vline(img, ox, oy, y0, y1, x0 + 1, light)
    vline(img, ox, oy, y0, y1, x1 - 2, dark)

def hline(img, ox, oy, x0, x1, y, color):
    for x in range(x0, x1):
        img.putpixel((ox + x, oy + y), color)

def vline(img, ox, oy, y0, y1, x, color):
    for y in range(y0, y1):
        img.putpixel((ox + x, oy + y), color)

def fill_circle(img, ox, oy, cx, cy, r, color):
    for y in range(cy - r - 1, cy + r + 2):
        for x in range(cx - r - 1, cx + r + 2):
            if (x - cx) ** 2 + (y - cy) ** 2 <= r * r:
                img.putpixel((ox + x, oy + y), color)

# === HUD 파츠 (8 × 128×32) ===
def draw_hud_parts():
    part_w, part_h, cols = 128, 32, 4
    atlas = Image.new("RGBA", (part_w * cols, part_h * 2), (0, 0, 0, 0))

    # 0: gauge_frame — 낚시 게이지 프레임
    img = atlas
    ox, oy = 0, 0
    rect(img, ox, oy, 0, 0, 128, 32, c("PAPER"))
    rect_outline(img, ox, oy, 0, 0, 128, 32, c("BORDER_DK"), c("BORDER_LT"))
    hline(img, ox, oy, 4, 124, 2, c("BORDER_MD"))
    hline(img, ox, oy, 4, 124, 30, c("BORDER_MD"))
    # 눈금 표시
    for i, tick_x in enumerate([16, 36, 56, 76, 96, 116]):
        vline(img, ox, oy, 4, 28, tick_x, c("BORDER_LT"))
        if i % 2 == 0:
            vline(img, ox, oy, 8, 24, tick_x, c("BORDER_MD"))

    # 1: gauge_fill — 게이지 채움 (녹색→노랑→빨강 그라데이션)
    ox, oy = 128, 0
    for x in range(128):
        t = x / 127.0
        if t < 0.5:
            r, g, b = int(82 + (255-82) * t * 2), int(201 + (216-201) * t * 2), int(74 + (90-74) * t * 2)
        elif t < 0.8:
            r, g, b = 255, 216, int(90 + (58-90) * (t - 0.5) * 3.33)
        else:
            r, g, b = int(255 + (230-255) * (t - 0.8) * 5), 216, 58
        color = (min(r, 255), min(g, 255), min(b, 255), 200)
        vline(img, ox, oy, 4, 28, x, color)
    rect_outline(img, ox, oy, 0, 0, 128, 32, c("BORDER_DK"), c("BORDER_LT"))
    # 좌우 끝 둥글게
    vline(img, ox, oy, 3, 29, 1, c("BORDER_MD"))
    vline(img, ox, oy, 3, 29, 126, c("BORDER_MD"))

    # 2: cue_badge — 큐 배지
    ox, oy = 256, 0
    fill_circle(img, ox, oy, 16, 16, 14, c("ORANGE"))
    rect(img, ox, oy, 16, 2, 128, 30, c("ORANGE"))
    fill_circle(img, ox, oy, 112, 16, 14, c("ORANGE"))
    rect_outline(img, ox, oy, 1, 1, 127, 31, c("BORDER_DK"))
    # 느낌표
    hline(img, ox, oy, 14, 18, 6, c("WHITE"))
    hline(img, ox, oy, 14, 18, 10, c("WHITE"))
    hline(img, ox, oy, 14, 18, 14, c("WHITE"))
    hline(img, ox, oy, 14, 18, 18, c("WHITE"))
    hline(img, ox, oy, 14, 18, 24, c("WHITE"))

    # 3: reward_panel — 보상 패널
    ox, oy = 384, 0
    rect(img, ox, oy, 0, 0, 128, 32, c("PAPER_DARK"))
    rect_outline(img, ox, oy, 0, 0, 128, 32, c("BORDER_DK"))
    # 금화 아이콘
    fill_circle(img, ox, oy, 16, 16, 8, c("YELLOW"))
    hline(img, ox, oy, 12, 20, 16, c("ORANGE"))
    # 별 보상
    for sx in [50, 70, 90, 110]:
        img.putpixel((ox + sx, oy + 12), c("YELLOW"))
        img.putpixel((ox + sx, oy + 14), c("YELLOW"))
        img.putpixel((ox + sx, oy + 16), c("YELLOW"))
        img.putpixel((ox + sx, oy + 20), c("YELLOW"))

    # 4: tab — 탭
    ox, oy = 0, 32
    rect(img, ox, oy, 0, 0, 128, 32, c("WOOD_BG"))
    rect_outline(img, ox, oy, 0, 0, 128, 32, c("WOOD_DARK"), c("BORDER_MD"))
    hline(img, ox, oy, 2, 126, 30, c("WOOD_DARK"))
    # 탭 하단 노치
    for nx in [4, 8, 12, 16, 20, 24, 28, 32, 36, 40, 44, 48, 52]:
        img.putpixel((ox + nx, oy + 30), c("WOOD_DARK"))
        img.putpixel((ox + nx + 1, oy + 30), c("WOOD_DARK"))

    # 5: warning_badge — 경고 배지
    ox, oy = 128, 32
    fill_circle(img, ox, oy, 16, 16, 14, c("RED"))
    rect(img, ox, oy, 14, 2, 128, 30, c("RED"))
    fill_circle(img, ox, oy, 112, 16, 14, c("RED"))
    rect_outline(img, ox, oy, 1, 1, 127, 31, c("BORDER_DK"))
    hline(img, ox, oy, 14, 18, 16, c("WHITE"))

    # 6: divider — 구분선
    ox, oy = 256, 32
    rect(img, ox, oy, 0, 14, 128, 18, c("BORDER_MD"))
    img.putpixel((ox + 0, oy + 14), c("BORDER_DK"))
    img.putpixel((ox + 127, oy + 14), c("BORDER_DK"))

    # 7: vertical_gauge — 세로 게이지 프레임
    ox, oy = 384, 32
    rect(img, ox, oy, 0, 0, 32, 32, c("PAPER_DARK"))
    rect_outline(img, ox, oy, 0, 0, 32, 32, c("BORDER_DK"))
    # 눈금
    for i, tick_y in enumerate([4, 8, 12, 16, 20, 24, 28]):
        hline(img, ox, oy, 4, 28, tick_y, c("BORDER_LT"))

    return atlas


# === 메뉴 파츠 (8 × 256×64) ===
def draw_menu_parts():
    part_w, part_h, cols = 256, 64, 4
    atlas = Image.new("RGBA", (part_w * cols, part_h * 2), (0, 0, 0, 0))
    img = atlas

    # 0: button_normal
    ox, oy = 0, 0
    bevel_rect(img, ox, oy, 0, 0, 256, 64, c("WOOD_BG"), c("BORDER_LT"), c("WOOD_DARK"))
    rect_outline(img, ox, oy, 0, 0, 256, 64, c("WOOD_DARK"))
    hline(img, ox, oy, 6, 250, 8, c("BORDER_LT"))
    hline(img, ox, oy, 6, 250, 56, c("WOOD_DARK"))

    # 1: button_focus
    ox, oy = 256, 0
    bevel_rect(img, ox, oy, 0, 0, 256, 64, c("GREEN_BG"), c("HIGHLIGHT"), c("GREEN_DK"))
    rect_outline(img, ox, oy, 0, 0, 256, 64, c("GREEN_DK"))
    hline(img, ox, oy, 6, 250, 8, c("HIGHLIGHT"))
    hline(img, ox, oy, 6, 250, 56, c("GREEN_DK"))

    # 2: button_disabled
    ox, oy = 512, 0
    rect(img, ox, oy, 0, 0, 256, 64, c("PAPER_DARK"))
    rect_outline(img, ox, oy, 0, 0, 256, 64, c("BORDER_MD"))
    hline(img, ox, oy, 6, 250, 8, c("BORDER_LT"))
    hline(img, ox, oy, 6, 250, 56, c("BORDER_MD"))
    # 취소선 패턴
    for x in range(0, 256, 6):
        img.putpixel((ox + x, oy + 10 + x // 6), c("BORDER_MD"))
        img.putpixel((ox + x + 1, oy + 10 + x // 6), c("BORDER_MD"))

    # 3: focus_cursor — 포커스 커서 장식
    ox, oy = 768, 0
    rect(img, ox, oy, 0, 0, 256, 64, c("PAPER"))
    for cx in [4, 12, 20]:
        fill_circle(img, ox, oy, cx, 32, 4, c("BORDER_DK"))
    # 화살표 (우측)
    fill_circle(img, ox, oy, 240, 32, 6, c("BORDER_DK"))
    fill_circle(img, ox, oy, 238, 32, 4, c("BORDER_LT"))
    # 좌측 화살표
    fill_circle(img, ox, oy, 16, 32, 6, c("BORDER_DK"))
    fill_circle(img, ox, oy, 18, 32, 4, c("BORDER_LT"))

    # 4: status_panel
    ox, oy = 0, 64
    bevel_rect(img, ox, oy, 0, 0, 256, 64, c("BLUE_BG"), c("WATER_LT"), c("BLUE_DK"))
    rect_outline(img, ox, oy, 0, 0, 256, 64, c("BLUE_DK"))

    # 5: title_ornament
    ox, oy = 256, 64
    rect(img, ox, oy, 0, 0, 256, 64, c("PAPER"))
    # 장식 테두리
    for x in [0, 8, 248, 256]:
        rect(img, ox, oy, x, 0, x + 4, 64, c("BORDER_DK"))
    hline(img, ox, oy, 0, 256, 0, c("BORDER_DK"))
    hline(img, ox, oy, 0, 256, 63, c("BORDER_DK"))
    # 중앙 장식
    fill_circle(img, ox, oy, 128, 32, 10, c("YELLOW"))
    fill_circle(img, ox, oy, 128, 32, 6, c("ORANGE"))

    # 6: confirm_sparkle — 확인 버튼 반짝임
    ox, oy = 512, 64
    rect(img, ox, oy, 0, 0, 256, 64, c("GREEN_BG"))
    rect_outline(img, ox, oy, 0, 0, 256, 64, c("GREEN_DK"))
    for i in range(8):
        sx = 16 + i * 32
        sy = 12 + (i % 3) * 12
        img.putpixel((ox + sx, oy + sy), c("WHITE"))
        img.putpixel((ox + sx, oy + sy + 2), c("WHITE"))
        img.putpixel((ox + sx + 1, oy + sy + 1), c("WHITE"))

    # 7: separator
    ox, oy = 768, 64
    rect(img, ox, oy, 0, 0, 256, 64, c("PAPER"))
    hline(img, ox, oy, 8, 248, 20, c("BORDER_MD"))
    hline(img, ox, oy, 8, 248, 22, c("BORDER_LT"))
    hline(img, ox, oy, 8, 248, 44, c("BORDER_MD"))
    hline(img, ox, oy, 8, 248, 46, c("BORDER_LT"))
    # 중앙 마름모
    for dy in [-6, -4, -2, 0, 2, 4, 6]:
        w = 4 - abs(dy) // 2
        hline(img, ox, oy, 128 - w, 128 + w + 1, 32 + dy, c("BORDER_MD"))

    return atlas


# === 글로벌 크롬 (8 × 192×192) ===
def draw_global_chrome():
    part_w, part_h, cols = 192, 192, 4
    atlas = Image.new("RGBA", (part_w * cols, part_h * 2), (0, 0, 0, 0))
    img = atlas

    # 0: nav_tab
    ox, oy = 0, 0
    bevel_rect(img, ox, oy, 0, 0, 192, 192, c("WOOD_BG"), c("BORDER_LT"), c("WOOD_DARK"))
    rect_outline(img, ox, oy, 0, 0, 192, 192, c("WOOD_DARK"))

    # 1: nav_tab_active
    ox, oy = 192, 0
    bevel_rect(img, ox, oy, 0, 0, 192, 192, c("GREEN_BG"), c("HIGHLIGHT"), c("GREEN_DK"))
    rect_outline(img, ox, oy, 0, 0, 192, 192, c("GREEN_DK"))
    hline(img, ox, oy, 4, 188, 4, c("HIGHLIGHT"))

    # 2: right_panel — 우측 패널
    ox, oy = 384, 0
    bevel_rect(img, ox, oy, 0, 0, 192, 192, c("PAPER"), c("BORDER_LT"), c("BORDER_DK"))
    rect_outline(img, ox, oy, 0, 0, 192, 192, c("BORDER_DK"))

    # 3: bottom_bar — 하단 바
    ox, oy = 576, 0
    bevel_rect(img, ox, oy, 0, 0, 192, 192, c("WOOD_BG"), c("BORDER_LT"), c("WOOD_DARK"))
    rect_outline(img, ox, oy, 0, 0, 192, 192, c("WOOD_DARK"))
    # 판자 패턴
    for i in range(1, 6):
        hline(img, ox, oy, 4, 188, i * 32, c("WOOD_DARK"))

    # 4: stat_pill
    ox, oy = 0, 192
    fill_circle(img, ox, oy, 16, 16, 14, c("BLUE_BG"))
    rect(img, ox, oy, 14, 2, 178, 30, c("BLUE_BG"))
    fill_circle(img, ox, oy, 176, 16, 14, c("BLUE_BG"))
    rect_outline(img, ox, oy, 1, 1, 191, 31, c("BLUE_DK"))

    # 5: warning_pill
    ox, oy = 192, 192
    fill_circle(img, ox, oy, 16, 16, 14, c("RED"))
    rect(img, ox, oy, 14, 2, 178, 30, c("RED"))
    fill_circle(img, ox, oy, 176, 16, 14, c("RED"))
    rect_outline(img, ox, oy, 1, 1, 191, 31, c("BORDER_DK"))

    # 6: section_divider
    ox, oy = 384, 192
    rect(img, ox, oy, 0, 0, 192, 192, c("PAPER"))
    hline(img, ox, oy, 8, 184, 12, c("BORDER_MD"))
    hline(img, ox, oy, 8, 184, 14, c("BORDER_LT"))
    hline(img, ox, oy, 8, 184, 180, c("BORDER_MD"))
    hline(img, ox, oy, 8, 184, 182, c("BORDER_LT"))

    # 7: corner_focus
    ox, oy = 576, 192
    rect(img, ox, oy, 0, 0, 192, 192, c("PAPER"))
    # 모서리 장식
    for dx in range(0, 24, 2):
        img.putpixel((ox + dx, oy + 0), c("BORDER_DK"))
        img.putpixel((ox + 0, oy + dx), c("BORDER_DK"))
        img.putpixel((ox + 191 - dx, oy + 0), c("BORDER_DK"))
        img.putpixel((ox + 191, oy + dx), c("BORDER_DK"))
        img.putpixel((ox + dx, oy + 191), c("BORDER_DK"))
        img.putpixel((ox + 0, oy + 191 - dx), c("BORDER_DK"))
        img.putpixel((ox + 191 - dx, oy + 191), c("BORDER_DK"))
        img.putpixel((ox + 191, oy + 191 - dx), c("BORDER_DK"))

    return atlas


# === 컬렉션 파츠 (8 × 192×72) ===
def draw_collection_parts():
    part_w, part_h, cols = 192, 72, 4
    atlas = Image.new("RGBA", (part_w * cols, part_h * 2), (0, 0, 0, 0))
    img = atlas

    # 0: card_found
    ox, oy = 0, 0
    bevel_rect(img, ox, oy, 0, 0, 192, 72, c("PAPER"), c("BORDER_LT"), c("BORDER_DK"))
    rect_outline(img, ox, oy, 0, 0, 192, 72, c("BORDER_DK"))
    # 발견 스탬프
    fill_circle(img, ox, oy, 16, 16, 10, c("GREEN_BG"))
    hline(img, ox, oy, 12, 20, 14, c("WHITE"))
    hline(img, ox, oy, 12, 20, 16, c("WHITE"))
    hline(img, ox, oy, 14, 18, 18, c("WHITE"))

    # 1: card_unknown
    ox, oy = 192, 0
    rect(img, ox, oy, 0, 0, 192, 72, c("PAPER_DARK"))
    rect_outline(img, ox, oy, 0, 0, 192, 72, c("BORDER_MD"))
    # 물음표
    hline(img, ox, oy, 14, 20, 10, c("BORDER_MD"))
    hline(img, ox, oy, 14, 20, 14, c("BORDER_MD"))
    hline(img, ox, oy, 14, 20, 18, c("BORDER_MD"))
    hline(img, ox, oy, 14, 20, 26, c("BORDER_MD"))

    # 2: badge_found
    ox, oy = 384, 0
    fill_circle(img, ox, oy, 16, 16, 12, c("YELLOW"))
    rect_outline(img, ox, oy, 0, 0, 192, 72, c("BORDER_DK"))
    hline(img, ox, oy, 12, 20, 14, c("ORANGE"))
    hline(img, ox, oy, 12, 20, 16, c("ORANGE"))

    # 3: badge_unknown
    ox, oy = 576, 0
    fill_circle(img, ox, oy, 16, 16, 12, c("BORDER_MD"))
    rect_outline(img, ox, oy, 0, 0, 192, 72, c("BORDER_MD"))

    # 4: unknown_silhouette
    ox, oy = 0, 72
    rect(img, ox, oy, 0, 0, 192, 72, c("PAPER_DARK"))
    rect_outline(img, ox, oy, 0, 0, 192, 72, c("BORDER_MD"))
    # 실루엣 (물고기 모양)
    for y in range(20, 50):
        w = int(20 * (1 - ((y - 35) / 15) ** 2))
        if w > 0:
            hline(img, ox, oy, 50 - w, 50 + w, y, c("BORDER_MD"))
    hline(img, ox, oy, 30, 70, 20, c("BORDER_MD"))
    hline(img, ox, oy, 30, 70, 50, c("BORDER_MD"))

    # 5: depth_badge
    ox, oy = 192, 72
    fill_circle(img, ox, oy, 16, 16, 12, c("BLUE_BG"))
    rect_outline(img, ox, oy, 0, 0, 192, 72, c("BLUE_DK"))
    hline(img, ox, oy, 12, 20, 14, c("WATER_LT"))
    hline(img, ox, oy, 12, 20, 18, c("WATER_LT"))

    # 6: bait_badge
    ox, oy = 384, 72
    fill_circle(img, ox, oy, 16, 16, 12, c("ORANGE"))
    rect_outline(img, ox, oy, 0, 0, 192, 72, c("BORDER_DK"))

    # 7: rarity_badge
    ox, oy = 576, 72
    fill_circle(img, ox, oy, 12, 12, 8, c("YELLOW"))
    fill_circle(img, ox, oy, 24, 12, 8, c("RED"))
    fill_circle(img, ox, oy, 18, 22, 8, c("ORANGE"))
    rect_outline(img, ox, oy, 0, 0, 192, 72, c("BORDER_DK"))

    return atlas


# === 저장 ===
def save_atlas(atlas, rel_path, base_dir):
    out = base_dir / rel_path
    atlas.save(out, "PNG")
    print(f"  {out.name} ({atlas.size[0]}×{atlas.size[1]}, {out.stat().st_size} bytes)")


def main() -> int:
    base_dir = Path(__file__).resolve().parent.parent
    ui_dir = base_dir / "godot_fishing_aquarium" / "assets" / "ui" / "production"
    ui_dir.mkdir(parents=True, exist_ok=True)

    print("=== Phase 6: UI Skin Generator ===")
    base_dir_ui = base_dir / "godot_fishing_aquarium" / "assets" / "ui" / "production"

    print("Generating HUD parts...")
    hud = draw_hud_parts()
    save_atlas(hud, "ui_hud_parts_v02.png", base_dir_ui)

    print("Generating menu parts...")
    menu = draw_menu_parts()
    save_atlas(menu, "ui_menu_parts_v02.png", base_dir_ui)

    print("Generating global chrome...")
    chrome = draw_global_chrome()
    save_atlas(chrome, "ui_global_chrome_v02.png", base_dir_ui)

    print("Generating collection parts...")
    coll = draw_collection_parts()
    save_atlas(coll, "ui_collection_parts_v05.png", base_dir_ui)

    # JSON 스텁 생성 (기존 포맷 유지)
    for path_key, desc in [
        ("ui_hud_parts_v02.json", {"name": "hud_parts", "version": "v02", "ui_palette": True}),
        ("ui_menu_parts_v02.json", {"name": "menu_parts", "version": "v02", "ui_palette": True}),
        ("ui_global_chrome_v02.json", {"name": "global_chrome", "version": "v02", "ui_palette": True}),
        ("ui_collection_parts_v05.json", {"name": "collection_parts", "version": "v05", "ui_palette": True}),
    ]:
        (base_dir_ui / path_key).write_text(json.dumps(desc, indent=2))
        print(f"  {path_key}")

    print("Done! 4 texture atlases generated.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
