from __future__ import annotations

import json
from pathlib import Path

from PIL import Image


ROOT = Path(__file__).resolve().parents[1]
MAIN = ROOT / "godot_fishing_aquarium" / "scripts" / "Main.gd"
SPRITE_MANIFEST = ROOT / "godot_fishing_aquarium" / "assets" / "sprites" / "ASSET_MANIFEST.json"
FISHING_INPUT = ROOT / "godot_fishing_aquarium" / "scripts" / "input" / "FishingInput.gd"


def main_source() -> str:
    return MAIN.read_text(encoding="utf-8")


def fishing_input_source() -> str:
    return FISHING_INPUT.read_text(encoding="utf-8")


def test_character_cast_asset_is_casting_context_only() -> None:
    source = main_source()

    assert 'player_sprite = _make_asset_sprite("PlayerCharacterSprite")' in source
    assert "if not (phase == FishingPhase.AIMING or phase == FishingPhase.CASTING):" in source
    assert "character cast sprite should not replace map player" in source
    assert "character cast sprite not visible while aiming" in source


def test_map_player_walk_uses_eight_direction_rows() -> None:
    source = main_source()
    metadata_path = ROOT / "godot_fishing_aquarium" / "assets" / "sprites" / "map" / "map_player_walk_v01.json"
    metadata = json.loads(metadata_path.read_text(encoding="utf-8"))
    image_path = ROOT / "godot_fishing_aquarium" / "assets" / "sprites" / "map" / "map_player_walk_v01.png"
    image = Image.open(image_path).convert("RGBA")

    assert metadata["rows"] == 8
    assert metadata["frames"] == 32
    assert image.size == (256, 512)
    assert metadata["direction_rows"] == [
        "south",
        "south_east",
        "east",
        "north_east",
        "north",
        "north_west",
        "west",
        "south_west",
    ]
    assert "const MAP_PLAYER_DIRECTION_ROWS := 8" in source
    assert "func map_player_direction_row(dir: Vector2) -> int:" in source
    assert "var row := map_player_direction_row(player_move_dir)" in source
    assert "return 2 # east" in source
    assert "return 4 # north" in source
    assert "return 6 # west" in source

    row_images = []
    for row in range(8):
        crop = image.crop((0, row * 64, 256, (row + 1) * 64))
        row_images.append(crop)
    assert all(crop.getchannel("A").getbbox() is not None for crop in row_images)
    assert row_images[0].tobytes() != row_images[4].tobytes()
    assert row_images[2].tobytes() != row_images[6].tobytes()
    assert row_images[1].tobytes() != row_images[3].tobytes()
    assert row_images[5].tobytes() != row_images[7].tobytes()


def test_near_bite_hook_input_is_bufferable_from_mouse_and_keys() -> None:
    main = main_source()
    input_source = fishing_input_source()

    assert "fishing_input.hook_requested.connect(request_hook_action)" in main
    assert "elif phase == FishingPhase.WAITING:" in main
    assert "buffer_hook_input()" in main
    assert "HOOK_INPUT_BUFFER_WINDOW := 0.34" in main
    assert "hook_input_buffer_time = HOOK_INPUT_BUFFER_WINDOW" in main
    assert "if hook_input_buffer_time > 0.0:" in main
    assert "set_hook()" in main
    assert "if phase == PHASE_WAITING or phase == PHASE_HOOK:" in input_source
    assert "hook_requested.emit()" in input_source


def test_telemetry_reset_requires_explicit_telemetry_path() -> None:
    source = main_source()

    assert 'var telemetry_arg := _user_arg_value("--telemetry-path")' in source
    assert 'if telemetry_arg != "":' in source
    assert 'telemetry_path = telemetry_arg' in source
    assert 'if _has_user_arg("--reset-telemetry") and telemetry_arg != "":' in source
    assert "DirAccess.remove_absolute(ProjectSettings.globalize_path(telemetry_path))" in source


def test_asset_review_screen_is_reachable() -> None:
    source = main_source()

    assert "ASSET_REVIEW" in source
    assert "KEY_4" in source
    assert "_draw_asset_review(size)" in source
    assert "asset_review_panel_text()" in source
    assert "--screen-asset-context-smoke" in source
    assert "SCREEN_ASSET_CONTEXT_SMOKE_OK" in source
    assert "--aquarium-turn-smoke" in source
    assert "AQUARIUM_TURN_SMOKE_OK" in source
    assert "--aquarium-patrol-smoke" in source
    assert "AQUARIUM_PATROL_SMOKE_OK" in source
    assert "--tilemap-region-snapshot-smoke" in source
    assert "TILEMAP_REGION_SNAPSHOT_SMOKE_OK" in source
    assert "--fishing-phase-snapshot-smoke" in source
    assert "FISHING_PHASE_SNAPSHOT_SMOKE_OK" in source
    assert "func apply_fishing_phase_review_state(kind: String) -> void:" in source
    assert "03_phase_aiming.png" in source
    assert "04_phase_fight_deep.png" in source
    assert "HOOK bobber should pulse larger than WAITING" in source
    assert "deep/far FIGHT fish should be dimmer and smaller than near fish" in source
    assert "active_fishing := view_mode == ViewMode.FISHERY and phase != FishingPhase.NONE" in source
    assert "idle_fishery := view_mode == ViewMode.FISHERY and phase == FishingPhase.NONE" in source
    assert "bottom_hud.visible = false" in source
    assert "func draw_fishery_idle_bottom_hud(size: Vector2) -> void:" in source
    assert "draw_fishery_idle_bottom_hud(size)" in source
    assert "side_panel.visible = false" in source
    assert "map/idling fishery should keep gear details in bottom HUD, not a floating side dock" in source
    assert "aquarium should hide right management panel so exhibit sprites stay primary" in source
    assert "var column_count := 5" in source
    assert "func fit_text_to_width(text: String, max_width: float, font_size: int) -> String:" in source
    assert "func fit_two_line_text(first_line: String, second_line: String, max_width: float, font_size: int) -> String:" in source
    assert "func draw_modular_fish_preview(rect: Rect2) -> void:" in source
    assert "func draw_modular_fish_layers(rect: Rect2, body_group: String, genes: Dictionary) -> void:" in source
    assert "교배 레이어 preview" in source
    assert 'const MODULAR_BODY_GROUPS := ["carp_like", "minnow_like", "catfish_like"]' in source
    assert "carp_like" in source
    assert "minnow_like" in source
    assert "catfish_like" in source
    assert "FishIndividualScript.create_default" in source
    assert "for group in MODULAR_BODY_GROUPS:" in source
    assert "for index in range(MODULAR_BODY_GROUPS.size())" in source
    assert "asset review panel should list modular breeding profile" in source
    assert "func manual_review_queue_status_text() -> String:" in source
    assert "reports/manual_review_command_suggestion.json" in source
    assert "다음 리뷰:" in source
    assert "다음 리뷰: #15 붕어" in source
    assert "다음 리뷰: #19 대물 농어" in source
    assert "asset review panel should show next manual review queue" in source
    assert "%s modular profile should load for breeding preview" in source
    assert "modular fish renderer should compose %s base, masks, pattern, fin, tail, and shine layers" in source
    assert "func draw_idle_hud_cell(rect: Rect2, icon_key: String, line_one: String, line_two: String" in source
    assert "title_text := fit_text_to_width" in source
    assert "active fishing should hide top navigation tabs" in source
    assert "var hook_input_buffer_time := 0.0" in source
    assert "func buffer_hook_input() -> void:" in source
    assert "func request_hook_action() -> void:" in source
    assert "near-bite hook input should be buffered" in source
    assert "buffered hookset did not enter FIGHT" in source
    assert "func fish_pattern_control_text() -> String:" in source
    assert "마우스 방향=줄회복" in source
    assert "우클릭/마우스↑=압력↓" in source
    assert "active tackle HUD should connect dash side matching to line recovery" in source
    assert "active tackle HUD should connect dive rod lift to pressure relief" in source


def test_all_current_vertical_assets_have_runtime_context_labels() -> None:
    source = main_source()

    for key in [
        "fish_minnow_swim",
        "fish_minnow_turn",
        "fish_sea_bream_swim",
        "fish_sea_bream_turn",
        "fish_ayu_swim",
        "fish_ayu_turn",
        "fish_catfish_swim",
        "fish_catfish_turn",
        "fish_jellyfish_pulse",
        "fish_jellyfish_turn",
        "fish_bass_swim",
        "fish_bass_turn",
        "fish_tuna_swim",
        "fish_tuna_turn",
        "fish_golden_carp_swim",
        "fish_golden_carp_turn",
        "fish_carp_swim",
        "fish_carp_turn",
        "bobber_basic_bite",
        "aquarium_plant_idle",
        "char_player_cast",
    ]:
        assert key in source
    assert "AIMING/CASTING 컷인" in source
    assert "WAITING/HOOK 찌" in source
    assert "수족관 + 전투 가시권" in source


def test_generated_first_person_parts_are_used_in_fishing_view() -> None:
    source = main_source()

    assert '"rod_parts_generated": "res://assets/props/rod_parts_first_person_v01.png"' in source
    assert "draw_first_person_rod_parts(hand, tip)" in source
    assert "draw_rod_part(\"reel_body\"" in source
    assert "icons_fishing_gear_generated" in source
    assert "draw_gear_icon" in source
    assert '"ui_hud_parts_generated": "res://assets/ui/production/ui_hud_parts_v02.png"' in source
    assert '"bobber_hookset_vfx": "res://assets/vfx/bobber_hookset_vfx_v01.png"' in source
    assert "draw_hud_part(\"cue_badge\"" in source
    assert "draw_vfx_cell(frame, 0" in source
    assert "03_hookset.png" in source


def test_camera_controller_contract_restores_after_fishing() -> None:
    source = main_source()

    assert "enum CameraMode { FOLLOW_PLAYER, FISHING_THIRD_PERSON, FISHING_FIRST_PERSON }" in source
    assert "var camera_mode := CameraMode.FOLLOW_PLAYER" in source
    assert "func enter_fishing_camera(first_person: bool = true) -> void:" in source
    assert "func restore_follow_camera() -> void:" in source
    assert "func update_camera_controller(size: Vector2) -> void:" in source
    assert "enter_fishing_camera(true)" in source
    assert "enter_fishing_camera(false)" in source
    assert "enter_fishing_camera(skip_phase_timer)" in source
    assert "if phase == FishingPhase.NONE or camera_mode == CameraMode.FISHING_THIRD_PERSON:" in source
    assert "(phase == FishingPhase.NONE or camera_mode == CameraMode.FISHING_THIRD_PERSON)" in source
    assert "if camera_mode == CameraMode.FISHING_THIRD_PERSON:" in source
    assert "camera_pan_tween = maxf(0.0, camera_pan_tween - delta)" in source
    assert "camera_pos = camera_pos.lerp(target, 0.35)" in source
    assert source.count("restore_follow_camera()") >= 7


def test_first_person_fight_hud_and_line_feedback_stay_compact() -> None:
    source = main_source()

    assert "active tackle HUD should not repeat long hookset control manual" in source
    assert "func fight_gear_summary_line(bait_text: String, bait_depth: float) -> String:" in source
    assert "fight tackle HUD should stay four compact rows or fewer" in source
    assert "fight tackle HUD should collapse gear into one summary row" in source
    assert "fight tackle HUD should not repeat the long control manual" in source
    assert "var width: float = 430.0 if phase == FishingPhase.FIGHT else 324.0" in source
    assert "입질 %s · 창 %d%% · 좌/F/Space" in source
    assert "var icon_keys := []" in source
    assert 'icon_keys = ["tension", "slack", "distance", "depth"]' in source
    assert "장력 %d%% · 줄 %d%%" in source
    assert "패턴 %s · %s · 로드 %s/%s · 깊이 %d%%" in source
    assert "func fish_pattern_label() -> String:" in source
    assert "var pattern_rect := Rect2" in source
    assert "func line_feedback_width(tension_ratio: float, slack: float) -> int:" in source
    assert "fight_warning_label() in [\"위험\", \"타격\"]" in source
    assert "tension_ratio > 0.82" in source
    assert "줄풀림" in source
    assert "로드 압력" in source
    assert "func start_strike_challenge(fish: Dictionary) -> void:" in source
    assert "func strike_width_for_fish(fish: Dictionary) -> float:" in source
    assert '{"common": 0.24, "uncommon": 0.19, "rare": 0.145, "legend": 0.105}' in source
    assert "func draw_strike_timing_arc(center: Vector2, radius: float) -> void:" in source
    assert "타격 반원: 노란 구간에서 F 또는 Space" in source
    assert "타격: 반원 노랑에 F/Space" in source
    assert "arrow_tip" in source
    assert "func risk_cue_is_actionable(tension_peak: float, warning_label: String) -> bool:" in source
    assert "const FIGHT_HIGH_TENSION_CUE_THRESHOLD := 88.0" in source
    assert "const FIGHT_LINE_OVERLOAD_GRACE := 1.65" in source
    assert "const FIGHT_LINE_OUT_GRACE := 2.10" in source
    assert "tension_peak > FIGHT_HIGH_TENSION_FAIL_THRESHOLD or float(current_fishing.get(\"tension_danger_time\", 0.0)) <= 4.4" in source
    assert "위험 안정: 릴 금지 · 우클릭 로드 유지" in source
    assert "버티기 %.1f초" in source
    assert "버티기: 좌떼기 · 우클릭 유지" in source
    assert "초록=좌홀드 · 빨강=좌떼기+휠↓ · 보라=휠↑+마우스좌우" in source


def test_post_catch_reward_cue_is_compact_and_player_facing() -> None:
    source = main_source()

    assert "func post_catch_reward_cue_text() -> String:" in source
    assert "Tab 수족관 · V 전시 +%.1fG/s · G 판매 %dG" in source
    assert "func post_catch_reward_action_labels() -> Array:" in source
    assert "return [" in source
    assert '{"icon": "aquarium", "key": "Tab", "text": "수족관"}' in source
    assert '{"icon": "aquarium", "key": "V", "text": "전시 +%.1fG/s" % next_exhibit_income_delta()}' in source
    assert '{"icon": "coin", "key": "G", "text": "판매 %dG" % bag_sell_value()}' in source
    assert "func draw_post_catch_reward_cue(size: Vector2) -> void:" in source
    assert "draw_post_catch_reward_cue(size)" in source
    assert "post-catch reward cue should stay compact but visible" in source
    assert "post-catch reward cue should expose three action chips" in source
    assert "post-catch reward cue should sit above the bottom HUD" in source
    assert "func post_catch_reward_cue_width(cue: String) -> float:" in source
    assert "return 722.0" in source
    assert "reward_cue_panel_asset_key(rect.size.x)" in source
    assert "reward_cue_chip_asset_key(chip_rect.size.x)" in source
    assert "rect.grow(3.0)" in source
    assert "draw_gear_icon(\"aquarium\"" in source
    assert "보상 선택" in source
    assert "chip_rect" in source
    assert "func post_catch_reward_pending() -> bool:" in source
    assert "return \"보상 대기 · Tab/V/G\"" in source
    assert "post-catch fishery side panel should switch to compact reward mode" in source
    assert "post-catch fishery side panel should not repeat the caught status line" in source
    assert "fishery idle side panel should remain folded into the bottom HUD" in source
    assert "side panel should stay hidden while idle; bottom HUD carries gear" in source
    assert "func idle_fishery_summary_text() -> String:" in source
    assert "func idle_fishery_goal_line_text() -> String:" in source
    assert "func idle_fishery_action_line_text() -> String:" in source
    assert "idle bottom HUD should keep rod upgrade control in fishing context" in source
    assert "idle bottom HUD should carry tier goal after removing side dock" in source
    assert "Tab 수족관 · V전시 · G판매" in source
    assert "T%d R%s · C%.1f" in source
    assert "Z%s · X%s" in source
    assert "func fishery_side_panel_size() -> Vector2:" in source
    assert "Vector2(236, 204) if post_catch_reward_pending() else Vector2(244, 228)" in source
    assert "func fishery_side_panel_rect(size: Vector2) -> Rect2:" in source
    assert "draw_fishery_gear_panel(fishery_rect)" in source
    assert "panel_body.custom_minimum_size = Vector2.ZERO" in source
    assert "return \"F 시작 · 포인트 근처\"" in source
    assert "var row_step := 31.0" in source
    assert "var row_height := 27.0" in source
    assert "func rod_upgrade_short_status_text() -> String:" in source
    assert "func hook_short_label() -> String:" in source
    assert "func line_short_label() -> String:" in source
    assert "T%d R%s · C%.1f" in source
    assert "Z%s · X%s" in source
    assert 'String(quest["label"]).replace("물고기 ", "")' in source
    assert "return [rows[0], rows[3], rows[4], rows[5]]" in source
    assert "보상은 하단 badge" in source
    assert "04_reward_cue_map.png" in source
    assert "status_text = \"%s 포획 · 보상 선택 대기\"" in source
    assert "status_text += \" · 리뷰: 보상\"" in source
    assert "result/aquarium/reward 체크" in source
    assert "--post-catch-reward-handoff-smoke" in source
    assert "POST_CATCH_REWARD_HANDOFF_SMOKE_OK" in source
    assert "func _run_post_catch_reward_handoff_smoke() -> void:" in source
    assert "func _seed_post_catch_reward_handoff_state(fish_index: int) -> void:" in source
    assert "func make_test_key_event(keycode: int) -> InputEventKey:" in source
    assert "V should exhibit the first bag fish directly from the post-catch map" in source
    assert "Tab should move from post-catch fishery map to aquarium" in source
    assert "G should sell the post-catch bag from the map" in source
    assert "G sell should confirm completion in status text" in source
    assert "elif key == KEY_V:" in source
    assert "if post_catch_reward_pending() or view_mode == ViewMode.AQUARIUM:" in source
    assert "get_viewport().set_input_as_handled()" in source
    assert "status_text = \"가방 판매 완료 · +%dG\" % total" in source


def test_fight_line_state_smoke_covers_neutral_danger_and_slack() -> None:
    source = main_source()

    assert "--fight-line-state-smoke" in source
    assert "FIGHT_LINE_STATE_SMOKE_OK" in source
    assert "func apply_fight_line_review_state(kind: String) -> void:" in source
    assert "04_fight_line_neutral.png" in source
    assert "04_fight_line_danger.png" in source
    assert "04_fight_line_slack.png" in source
    assert "neutral fight line should stay thin" in source
    assert "danger fight line should become emphasized" in source
    assert "slack fight line should fall back to thin line" in source


def test_agent_input_batch_exercises_rod_lift_for_depth_control() -> None:
    source = main_source()

    assert 'active_session["input_method"] = "agent_controlled_headless_input"' in source
    assert "var depth_ratio: float = float(current_fishing.get(\"fish_depth\", bait_depth))" in source
    assert "rod_lift_pressed = String(fish.get(\"pattern\", \"steady\")) == \"dive\" or depth_ratio > 0.68" in source
    assert "var fish_pattern := String(fish.get(\"pattern\", \"steady\"))" in source
    assert "pattern_pressure_scale := 0.78 if fish_pattern == \"dive\" and rod_lift > 0.0 and depth_match > 0.78 else 1.0" in source
    assert "dive_control_relief := rod_lift * depth_match" in source
    assert "dash_control_relief := direction_match * burst_pressure" in source
    assert "var controlled_hold_relief := 0.0" in source
    assert "if not is_reeling and float(current_fishing.get(\"tension_danger_time\", 0.0)) > 2.4:" in source
    assert "controlled_hold_relief = max(0.0, float(current_fishing[\"tension\"]) - 86.0)" in source
    assert "+ controlled_hold_relief" in source
    assert "1.30 if sin(time * 3.4 + difficulty) > 0.66 else 0.38" in source
    assert "randf_range(0.62, 0.98) if String(fish[\"pattern\"]) == \"dash\"" in source
    assert "line_brake_recovery := (5.4 + rod_tier * 0.32) * direction_match" in source
    assert "dash_lineout_scale := 1.38 if fish_pattern == \"dash\" else 1.0" in source
    assert "current_fishing[\"line_out_over_time\"] = float(current_fishing.get(\"line_out_over_time\", 0.0)) + delta" in source
    assert "elif updated_line_ratio >= 0.95 and burst_pressure > 0.0:" in source
    assert "delta * 0.20" in source
    assert "elif updated_line_ratio >= FIGHT_LINE_OUT_FAIL_RATIO and float(current_fishing.get(\"line_out_warning_time\", 0.0)) > 4.0:" in source
    assert "delta * 0.06" in source
    assert "elif updated_line_ratio >= 0.90 and burst_pressure > 0.0:" in source
    assert "delta * 0.09" in source
    assert "elif updated_line_ratio >= 0.82 and fish_pattern == \"dash\" and float(current_fishing.get(\"line_out_warning_time\", 0.0)) > 4.8:" in source
    assert "delta * 0.035" in source
    assert "float(current_fishing.get(\"line_overload_time\", 0.0)) > FIGHT_LINE_OVERLOAD_GRACE" in source
    assert "float(current_fishing.get(\"line_out_over_time\", 0.0)) > FIGHT_LINE_OUT_GRACE" in source
    assert "--fight-grace-window-smoke" in source
    assert "FIGHT_GRACE_WINDOW_SMOKE_OK" in source
    assert "line break should not fire before the new overload grace window" in source
    assert "overdrag should not fire before the new line-out grace window" in source
    assert "var starting_distance := 90.0 + float(fish[\"difficulty\"]) * 1.25" in source
    assert "if String(fish.get(\"pattern\", \"steady\")) == \"dash\":" in source
    assert "starting_distance += 14.0" in source
    assert "var sim_starting_distance := 82.0 + float(fish[\"difficulty\"]) * 0.85" in source
    assert "sim_starting_distance += 14.0" in source
    assert "var hit_power: float = 8.0 + rod_tier * 1.15" in source
    assert "current_fishing[\"distance\"] = max(0.0, float(current_fishing[\"distance\"]) - (6.5 + rod_tier * 0.8))" in source
    assert "((10.5 * reel_gain) if is_reeling else 2.0)" in source
    assert "((6.0 * reel_gain) if is_reeling else 0.5)" in source
    assert "current_fishing[\"distance\"] -= 3.2 * reel_gain * delta" in source
    assert "if scenario.has(\"input_actor\"):" in source
    assert "if tension > 92.0 and drag_level > 1:" in source
    assert "elif line_ratio_now > 0.82 and drag_level < 10:" in source
    assert "adjust_drag(-1)" in source
    assert "adjust_drag(1)" in source
    assert "rod_lift_pressed = false" in source


def test_fish_species_icon_atlas_is_manifested_and_used_by_catalog() -> None:
    source = main_source()
    manifest = json.loads(SPRITE_MANIFEST.read_text(encoding="utf-8"))
    metadata_path = ROOT / "godot_fishing_aquarium" / "assets" / "sprites" / "fish" / "fish_species_icons_v01.json"
    metadata = json.loads(metadata_path.read_text(encoding="utf-8"))

    for key in [
        "fish_minnow_icon",
        "fish_sea_bream_icon",
        "fish_ayu_icon",
        "fish_catfish_icon",
        "fish_jellyfish_icon",
        "fish_bass_icon",
        "fish_tuna_icon",
    ]:
        assert manifest[key] == "res://assets/sprites/fish/fish_species_icons_v01.json"
        assert key in metadata["cells"]
    assert "fish_asset_region(asset)" in source


def test_minnow_swim_sheet_is_manifested_and_catalog_uses_it() -> None:
    source = main_source()
    manifest = json.loads(SPRITE_MANIFEST.read_text(encoding="utf-8"))
    metadata_path = ROOT / "godot_fishing_aquarium" / "assets" / "sprites" / "fish" / "fish_minnow_swim_96x64_4f_v01.json"
    metadata = json.loads(metadata_path.read_text(encoding="utf-8"))

    assert '"asset_key": "fish_minnow_swim"' in source
    assert manifest["fish_minnow_swim"] == "res://assets/sprites/fish/fish_minnow_swim_96x64_4f_v01.json"
    assert metadata["path"] == "res://assets/sprites/fish/fish_minnow_swim_96x64_4f_v01.png"
    assert metadata["cell_width"] == 96
    assert metadata["cell_height"] == 64
    assert metadata["frames"] == 4
    assert metadata["columns"] == 2
    assert metadata["fps"] == 6


def test_p0_fish_swim_sheets_are_manifested_and_catalog_uses_them() -> None:
    source = main_source()
    manifest = json.loads(SPRITE_MANIFEST.read_text(encoding="utf-8"))
    expected = {
        "fish_sea_bream_swim": ("fish_sea_bream_swim_96x64_4f_v01", 96, 64, 7),
        "fish_ayu_swim": ("fish_ayu_swim_96x64_4f_v01", 96, 64, 8),
        "fish_catfish_swim": ("fish_catfish_swim_96x64_4f_v01", 96, 64, 6),
        "fish_jellyfish_pulse": ("fish_jellyfish_pulse_96x96_4f_v01", 96, 96, 6),
        "fish_bass_swim": ("fish_bass_swim_96x64_4f_v01", 96, 64, 7),
        "fish_tuna_swim": ("fish_tuna_swim_128x64_4f_v01", 128, 64, 6),
    }

    for key, (slug, cell_width, cell_height, fps) in expected.items():
        metadata_path = ROOT / "godot_fishing_aquarium" / "assets" / "sprites" / "fish" / f"{slug}.json"
        metadata = json.loads(metadata_path.read_text(encoding="utf-8"))
        assert f'"asset_key": "{key}"' in source
        assert manifest[key] == f"res://assets/sprites/fish/{slug}.json"
        assert metadata["path"] == f"res://assets/sprites/fish/{slug}.png"
        assert metadata["cell_width"] == cell_width
        assert metadata["cell_height"] == cell_height
        assert metadata["frames"] == 4
        assert metadata["columns"] == 2
        assert metadata["fps"] == fps


def test_fight_visible_fish_variants_are_manifested_and_preferred_in_fight() -> None:
    source = main_source()
    manifest = json.loads(SPRITE_MANIFEST.read_text(encoding="utf-8"))

    expected = {
        "fish_minnow_fight": "fish_minnow_fight_96x64_4f_v01",
        "fish_carp_fight": "fish_carp_fight_64x32_4f_v06",
        "fish_catfish_fight": "fish_catfish_fight_96x64_4f_v01",
        "fish_bass_fight": "fish_bass_fight_96x64_4f_v01",
        "fish_tuna_fight": "fish_tuna_fight_128x64_4f_v01",
    }
    for key, slug in expected.items():
        assert key in manifest
        metadata_path = ROOT / "godot_fishing_aquarium" / "assets" / "sprites" / "fish" / f"{slug}.json"
        metadata = json.loads(metadata_path.read_text(encoding="utf-8"))
        assert metadata["asset_key"] == key
        assert "fight_visibility" in metadata["contexts"]
        assert (ROOT / "godot_fishing_aquarium" / metadata["path"].removeprefix("res://")).exists()
        assert f'"fight_asset_key": "{key}"' in source

    assert 'if phase == FishingPhase.FIGHT and String(fish.get("fight_asset_key", "")) != "":' in source
    assert 'asset_db.get_asset(String(fish.get("fight_asset_key", "")))' in source


def test_bass_turn_sheet_is_manifested_and_used_by_aquarium_patrol() -> None:
    source = main_source()
    manifest = json.loads(SPRITE_MANIFEST.read_text(encoding="utf-8"))
    metadata_path = ROOT / "godot_fishing_aquarium" / "assets" / "sprites" / "fish" / "fish_bass_turn_128x96_8f_v01.json"
    metadata = json.loads(metadata_path.read_text(encoding="utf-8"))

    assert '"turn_asset_key": "fish_bass_turn"' in source
    assert manifest["fish_bass_turn"] == "res://assets/sprites/fish/fish_bass_turn_128x96_8f_v01.json"
    assert metadata["path"] == "res://assets/sprites/fish/fish_bass_turn_128x96_8f_v01.png"
    assert metadata["cell_width"] == 128
    assert metadata["cell_height"] == 96
    assert metadata["frames"] == 8
    assert metadata["columns"] == 2
    assert metadata["fps"] == 10
    assert "func fish_turn_asset(fish: Dictionary) -> Dictionary:" in source
    assert "sprite_animator.apply_frame_index(sprite, render_asset" in source
    assert "turn_at_left" in source
    assert "func _run_aquarium_turn_smoke() -> void:" in source
    assert "aquarium turn moment should render fish_bass_turn texture" in source
    assert "left-edge turn should face back into the tank" in source
    assert "08_aquarium_turn.png" in source


def test_aquarium_patrol_smoke_reviews_all_catalog_fish() -> None:
    source = main_source()

    assert "func _run_aquarium_patrol_smoke() -> void:" in source
    assert "for fish in fish_catalog:" in source
    assert "tank_limit = max(tank_limit, fish_catalog.size())" in source
    assert "missing turn asset for %s" in source
    assert "09_aquarium_patrol_left_turn.png" in source
    assert "10_aquarium_patrol_mid_swim.png" in source
    assert "11_aquarium_patrol_right_turn.png" in source
    assert "var lane_count: int = min(7, max(1, aquarium.size()))" in source
    assert "var lane_depth: float = float(lane)" in source
    assert "var species_speed: float = 0.86 + float(index % 3) * 0.07" in source
    assert "var density_scale: float = lerpf(1.0, 0.74" in source
    assert "var depth_scale: float = lerpf(0.84, 1.08, lane_depth)" in source
    assert "sprite.z_index = 20 + lane" in source
    assert "aquarium sprite z-index should be lane sorted" in source


def test_p0_additional_turn_sheets_are_manifested_and_catalog_uses_them() -> None:
    source = main_source()
    manifest = json.loads(SPRITE_MANIFEST.read_text(encoding="utf-8"))
    expected = {
        "fish_catfish_turn": ("fish_catfish_turn_128x96_8f_v01", 128, 96, 10),
        "fish_tuna_turn": ("fish_tuna_turn_160x96_8f_v01", 160, 96, 10),
        "fish_sea_bream_turn": ("fish_sea_bream_turn_128x96_8f_v01", 128, 96, 10),
        "fish_ayu_turn": ("fish_ayu_turn_128x96_8f_v01", 128, 96, 11),
        "fish_jellyfish_turn": ("fish_jellyfish_turn_128x128_8f_v01", 128, 128, 8),
        "fish_minnow_turn": ("fish_minnow_turn_128x96_8f_v01", 128, 96, 11),
        "fish_carp_turn": ("fish_carp_turn_128x96_8f_v02", 128, 96, 10),
        "fish_golden_carp_turn": ("fish_golden_carp_turn_128x96_8f_v01", 128, 96, 10),
    }

    for key, (slug, cell_width, cell_height, fps) in expected.items():
        metadata_path = ROOT / "godot_fishing_aquarium" / "assets" / "sprites" / "fish" / f"{slug}.json"
        metadata = json.loads(metadata_path.read_text(encoding="utf-8"))
        assert f'"turn_asset_key": "{key}"' in source
        assert manifest[key] == f"res://assets/sprites/fish/{slug}.json"
        assert metadata["path"] == f"res://assets/sprites/fish/{slug}.png"
        assert metadata["cell_width"] == cell_width
        assert metadata["cell_height"] == cell_height
        assert metadata["frames"] == 8
        assert metadata["columns"] == 2
        assert metadata["fps"] == fps


def test_player_facing_text_surfaces_use_fit_helper() -> None:
    source = main_source()

    assert "--ui-text-fit-smoke" in source
    assert "UI_TEXT_FIT_SMOKE_OK" in source
    assert "func text_fits_width(text: String, max_width: float, font_size: int) -> bool:" in source
    assert "top_label.text = fit_text_to_width" in source
    assert "status_label.text = fit_text_to_width(status_text" in source
    assert "bait_label.text = fit_two_line_text" in source
    assert "rod_label.text = fit_two_line_text" in source
    assert "fight_label.text = fit_two_line_text(idle_fishery_goal_line_text(), idle_fishery_action_line_text()" in source
    assert "action_button.text = fit_two_line_text" in source
    assert "fit_text_to_width(menu_status_text" in source
    assert "fit_text_to_width(String(option[\"label\"])" in source
    assert "fit_text_to_width(String(option[\"hint\"])" in source
    assert "fit_text_to_width(cast_text, panel.size.x - 28.0, 15)" in source
    assert "fitted_line := fit_text_to_width(String(lines[index])" in source
    assert "fit_text_to_width(cue, rect.size.x - 24, 17)" in source
    assert "fit_text_to_width(String(lines[index]), rect.size.x - 24, 13)" in source
    assert "if found:" in source
    assert "fit_text_to_width(detail, 118, 12)" in source
    assert "발견 후 단서 공개" in source
    assert "fit_text_to_width((\"%s · %s\" % [rarity_label" in source
    assert "V 전시 +12345.6G/s" in source
    assert "equatorial_tropical_catfish/rainbow/stripes/fork/long/rare" in source
    assert "two-line HUD text still overflows" in source
    assert "action chip text still overflows" in source


def test_aquarium_reward_summary_is_compact_visual_overlay() -> None:
    source = main_source()

    assert "func aquarium_reward_summary_lines() -> Array:" in source
    assert "func aquarium_reward_summary_rect(pos: Vector2, width: float) -> Rect2:" in source
    assert "aquarium visual reward summary should stay at three compact rows" in source
    assert "visual reward summary should remain compact under the tank" in source
    assert "compact_rect.size.y > 64.0 or compact_rect.size.x > 660.0" in source
    assert "draw_global_chrome_part(\"bottom_bar\", rect, Color(1, 1, 1, 0.76))" in source


def test_collection_layout_keeps_rows_inside_right_page_content_panel() -> None:
    source = main_source()

    assert '"ui_collection_parts_generated": "res://assets/ui/production/ui_collection_parts_v05.png"' in source
    assert "--collection-layout-smoke" in source
    assert "COLLECTION_LAYOUT_SMOKE_OK" in source
    assert "func collection_content_rect(size: Vector2) -> Rect2:" in source
    assert "var page_left := maxf(650.0, size.x * 0.50)" in source
    assert "func collection_list_rect(size: Vector2) -> Rect2:" in source
    assert "return Rect2(content_rect.position + Vector2(16.0, 82.0)" in source
    assert "draw_rect(content_rect, Color(1.0, 0.98, 0.90, 0.56), true)" in source
    assert "var x := list_rect.position.x" in source
    assert "collection card width should support two-column detail text" in source
