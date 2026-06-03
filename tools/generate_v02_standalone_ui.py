#!/usr/bin/env python3
"""Phase 6b: Standalone UI textures (gauge_frame, hud_panel, panel_dark, panel_light)"""
import sys
from pathlib import Path
from PIL import Image

PAL = {
    "PAPER":      (0xF4, 0xF0, 0xE0, 0xFF),
    "PAPER_DK":   (0xE8, 0xDD, 0xC8, 0xFF),
    "BORDER_LT":  (0xD8, 0xB7, 0x7A, 0xFF),
    "BORDER_MD":  (0xB9, 0x8F, 0x58, 0xFF),
    "BORDER_DK":  (0x8A, 0x6B, 0x40, 0xFF),
    "WOOD_BG":    (0xA0, 0x6E, 0x3A, 0xFF),
    "WOOD_MD":    (0x8A, 0x5A, 0x2E, 0xFF),
    "WOOD_DK":    (0x5C, 0x3A, 0x1E, 0xFF),
    "GREEN_BG":   (0x52, 0xC9, 0x4A, 0xFF),
    "GREEN_DK":   (0x2F, 0xA8, 0x3A, 0xFF),
    "YELLOW":     (0xFF, 0xD8, 0x5A, 0xFF),
    "WATER_LT":   (0x74, 0xD7, 0xC7, 0xFF),
    "BLUE_BG":    (0x38, 0xAE, 0xB5, 0xFF),
    "BLUE_DK":    (0x1B, 0x72, 0x8D, 0xFF),
}

def c(n): return PAL[n]
def rect(im, x0, y0, x1, y1, color):
    for y in range(y0, y1):
        for x in range(x0, x1):
            im.putpixel((x, y), color)
def hline(im, x0, x1, y, color):
    for x in range(x0, x1): im.putpixel((x, y), color)
def vline(im, y0, y1, x, color):
    for y in range(y0, y1): im.putpixel((x, y), color)

# gauge_frame (180×34) — 9-patchable 가로 게이지
def draw_gauge_frame():
    im = Image.new("RGBA", (180, 34), (0,0,0,0))
    rect(im, 4, 4, 176, 30, c("PAPER"))
    # 프레임 라인
    hline(im, 2, 178, 2, c("BORDER_DK"))
    hline(im, 2, 178, 31, c("BORDER_DK"))
    hline(im, 3, 177, 3, c("BORDER_LT"))
    hline(im, 3, 177, 30, c("BORDER_LT"))
    vline(im, 2, 32, 2, c("BORDER_DK"))
    vline(im, 2, 32, 177, c("BORDER_DK"))
    vline(im, 3, 31, 3, c("BORDER_LT"))
    vline(im, 3, 31, 176, c("BORDER_LT"))
    return im

# hud_panel (384×122) — 하단 HUD 프레임
def draw_hud_panel():
    im = Image.new("RGBA", (384, 122), (0,0,0,0))
    rect(im, 0, 0, 384, 122, c("WOOD_BG"))
    # 판자 결
    for y in range(0, 122, 12):
        hline(im, 0, 384, y, c("WOOD_MD"))
    hline(im, 0, 384, 0, c("WOOD_DK"))
    hline(im, 0, 384, 121, c("WOOD_DK"))
    vline(im, 0, 122, 0, c("WOOD_DK"))
    vline(im, 0, 122, 383, c("WOOD_DK"))
    # 상단 하이라이트
    hline(im, 2, 382, 1, c("BORDER_LT"))
    return im

# panel_dark (420×128) — 어두운 패널 (9-patch)
def draw_panel_dark():
    im = Image.new("RGBA", (420, 128), (0,0,0,0))
    rect(im, 4, 4, 416, 124, c("PAPER_DK"))
    top = c("BORDER_DK")
    hline(im, 2, 418, 2, top)
    hline(im, 2, 418, 125, top)
    vline(im, 2, 126, 2, top)
    vline(im, 2, 126, 417, top)
    hline(im, 4, 416, 3, c("BORDER_MD"))
    hline(im, 4, 416, 124, c("BORDER_MD"))
    return im

# panel_light (420×128) — 밝은 패널 (9-patch)
def draw_panel_light():
    im = Image.new("RGBA", (420, 128), (0,0,0,0))
    rect(im, 4, 4, 416, 124, c("PAPER"))
    top = c("BORDER_DK")
    hline(im, 2, 418, 2, top)
    hline(im, 2, 418, 125, top)
    vline(im, 2, 126, 2, top)
    vline(im, 2, 126, 417, top)
    hline(im, 4, 416, 3, c("BORDER_LT"))
    hline(im, 4, 416, 124, c("BORDER_LT"))
    return im

def main():
    out = Path(__file__).resolve().parent.parent / "godot_fishing_aquarium" / "assets" / "ui" / "production"
    for name, fn in [("gauge_frame.png", draw_gauge_frame),
                     ("hud_panel.png", draw_hud_panel),
                     ("panel_dark.png", draw_panel_dark),
                     ("panel_light.png", draw_panel_light)]:
        im = fn()
        im.save(out / name, "PNG", optimize=True)
        sz = (out / name).stat().st_size
        print(f"  {name} ({im.size[0]}×{im.size[1]}, {sz} bytes)")
    return 0

if __name__ == "__main__":
    sys.exit(main())
