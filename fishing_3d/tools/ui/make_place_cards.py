"""The place cards: photographs of the game's own places, not paintings.

Shoot the places with tests/PhotorealShot.gd (Forward+, through
tools/hidden.ps1), then crop the views below into ui/art/place_<id>.webp.
Shoot again whenever a place's look changes. Needs Pillow.

    python tools/ui/make_place_cards.py <folder of PhotorealShot pictures>
"""
import sys
from pathlib import Path

from PIL import Image

# The view that says the most about each place, and how far down (0..1) the
# 2:1 crop sits.
VIEWS = {
    'sanbit_reservoir': ('spawn', .35), 'mist_valley': ('falls', .3), 'solgae_bend': ('left', .35),
    'estuary_breakwater': ('left', .4), 'cypress_bayou': ('left', .35), 'fuji_lake': ('spawn', .3),
    'amazon_blackwater': ('left', .4), 'casimbu_riffle': ('spawn', .4), 'tidal_flat': ('above', .2),
    'open_sea': ('above', .9), 'jeju_rocks': ('spawn', .4),
}

if __name__ == '__main__':
    out = Path(__file__).resolve().parents[2] / 'ui/art'
    for place, (view, down) in VIEWS.items():
        shot = Image.open(Path(sys.argv[1]) / f'{place}_{view}_forward_plus.png').convert('RGB')
        w, h = shot.size
        top = int((h - w // 2) * down)
        shot.crop((0, top, w, top + w // 2)).resize((640, 320), Image.LANCZOS).save(out / f'place_{place}.webp', quality=88, method=6)
