from __future__ import annotations

from pathlib import Path

from PIL import Image, ImageStat


ROOT = Path(__file__).resolve().parents[1]
ASSET_DIR = ROOT / "godot_fishing_aquarium" / "assets" / "ui" / "production"
MAIN = ROOT / "godot_fishing_aquarium" / "scripts" / "Main.gd"


def image_variance(path: Path) -> float:
    image = Image.open(path).convert("RGB")
    stat = ImageStat.Stat(image.resize((64, 64)))
    return float(sum(stat.var))


def test_production_ui_asset_pack_exists_and_is_not_flat() -> None:
    required = {
        "title_lake_bg.png": (1366, 768),
        "button_normal.png": (280, 54),
        "button_focus.png": (280, 54),
        "button_disabled.png": (280, 54),
        "hud_panel.png": (384, 122),
        "panel_dark.png": (420, 128),
        "panel_light.png": (420, 128),
        "gauge_frame.png": (180, 34),
        "hud_icons.png": (192, 32),
        "fishing_view_lake_bg.png": (1366, 768),
        "aquarium_room_bg.png": (1366, 768),
        "map_world_bg.png": (2300, 920),
        "collection_book_bg.png": (1366, 768),
        "ui_collection_parts_v04.png": (768, 144),
        "aquarium_plant_idle_48x48_4f_v02.png": (192, 48),
        "bobber_basic_bite_32x32_4f_v02.png": (128, 32),
        "char_player_cast_64x64_8f_v02.png": (512, 64),
    }

    for name, size in required.items():
        path = ASSET_DIR / name
        assert path.exists(), name
        with Image.open(path) as image:
            assert image.size == size
        assert image_variance(path) > 20.0


def test_main_menu_and_ui_assets_are_wired_in_godot() -> None:
    source = MAIN.read_text(encoding="utf-8")

    assert "title_lake_bg.png" in source
    assert "fishing_view_lake_bg.png" in source
    assert "aquarium_room_bg.png" in source
    assert "map_world_bg.png" in source
    assert "collection_book_bg.png" in source
    assert "ui_collection_parts_v05.png" in source
    assert "button_normal.png" in source
    assert "main_menu_visible" in source
    assert "새게임" in source
    assert "이어하기" in source
    assert "--main-menu-smoke" in source
    assert "--visual-snapshot-smoke" in source
    assert "save_game()" in source
    assert "load_game()" in source
