extends Node2D

const AquariumManagerScript := preload("res://scripts/economy/AquariumManager.gd")
const FishingInputScript := preload("res://scripts/input/FishingInput.gd")
const FishingViewModelScript := preload("res://scripts/views/FishingViewModel.gd")
const FishSpawnerScript := preload("res://scripts/fishing/FishSpawner.gd")
const ProgressionManagerScript := preload("res://scripts/progression/ProgressionManager.gd")
const WalkableMapScript := preload("res://scripts/world/WalkableMap.gd")
const WorldTileMapRendererScript := preload("res://scripts/world/WorldTileMapRenderer.gd")
const WorldPropRendererScript := preload("res://scripts/world/WorldPropRenderer.gd")
const WorldMapOverlayRendererScript := preload("res://scripts/world/WorldMapOverlayRenderer.gd")
const PropPlacementCursorScript := preload("res://scripts/tools/PropPlacementCursor.gd")
const AssetDBScript := preload("res://scripts/assets/AssetDB.gd")
const SpriteSheetAnimatorScript := preload("res://scripts/assets/SpriteSheetAnimator.gd")
const ModularFishRendererScript := preload("res://scripts/assets/ModularFishRenderer.gd")
const DataDBScript := preload("res://scripts/data/DataDB.gd")
const FishIndividualScript := preload("res://scripts/data/FishIndividual.gd")
const FishSpeciesScript := preload("res://scripts/data/FishSpecies.gd")
const BreedingManagerScript := preload("res://scripts/breeding/BreedingManager.gd")
# P0 추가: 맵 선택/자유 낚시
const MapSelectionScript := preload("res://scripts/ui/MapSelection.gd")
const RegionMapScript := preload("res://scripts/world/RegionMap.gd")
const FishingDetectorScript := preload("res://scripts/fishing/FishingDetector.gd")
# (smoke_test.gd에서만 직접 사용. Main.gd는 RegionMap.detector로 위임)
const SaveManagerScript := preload("res://scripts/data/SaveManager.gd")
const NetworkClientScript := preload("res://scripts/net/NetworkClient.gd")
const NetworkConfigScript := preload("res://scripts/net/NetworkConfig.gd")
const SnapshotInterpolatorScript := preload("res://scripts/net/SnapshotInterpolator.gd")
const GameStateScript := preload("res://scripts/shared/GameState.gd")
const SupabaseClientScript := preload("res://scripts/data/SupabaseClient.gd")
const AquariumDecorSystemScript := preload("res://scripts/aquarium/AquariumManager.gd")
# Phase 1: 기준 화면 상수/워프 (map polish 9 phases)
const ReferenceScreenScript := preload("res://scripts/world/ReferenceScreen.gd")

enum OnlineMode { OFFLINE, CLIENT, SERVER }
enum ViewMode { FISHERY, AQUARIUM, COLLECTION, ASSET_REVIEW }
enum FishingPhase { NONE, AIMING, CASTING, WAITING, HOOK, FIGHT, LANDING }
enum CameraMode { FOLLOW_PLAYER, FISHING_THIRD_PERSON, FISHING_FIRST_PERSON }

const WORLD_SIZE := Vector2(2300, 920)
const VIEW_NAMES := ["낚시터", "수족관", "도감", "에셋"]
const BAIT_KEYS := ["worm", "shrimp", "minnow", "lure"]
const KEY_HINT := "WASD 이동/낚싯대  F 투척/훅셋  Space 릴  Q/E 미끼  C/Shift+C 찌수심  Z 줄  X 바늘  4 에셋"
const LINE_SETUPS := [
	{"label": "1.5호", "strength": 84.0, "control": 1.18, "cost": 0},
	{"label": "2.5호", "strength": 104.0, "control": 1.0, "cost": 24},
	{"label": "4호", "strength": 126.0, "control": 0.84, "cost": 42},
]
const HOOK_SETUPS := [
	{"label": "작은 바늘", "bite": 1.18, "hold": 0.82},
	{"label": "표준 바늘", "bite": 1.0, "hold": 1.0},
	{"label": "대물 바늘", "bite": 0.78, "hold": 1.28},
]
const MIN_FLOAT_DEPTH := 0.5
const MAX_FLOAT_DEPTH := 8.0
const FIGHT_HIGH_TENSION_CUE_THRESHOLD := 88.0
const FIGHT_HIGH_TENSION_FAIL_THRESHOLD := 100.0
const FIGHT_LINE_OUT_CUE_RATIO := 0.72
const FIGHT_LINE_OUT_FAIL_RATIO := 0.96
const FIGHT_LINE_OVERLOAD_GRACE := 1.65
const FIGHT_LINE_OUT_GRACE := 2.10
const FIGHT_SLACK_GRACE := 4.8
const STRIKE_ARC_MIN := -PI * 0.92
const STRIKE_ARC_MAX := -PI * 0.08
const SAVE_PATH := "user://nakksigwang_save.json"

# === Z-index 계층 (Low → High) ===
# Phase 7: 모든 레이어 일원화. docs/map-polish/reference-screen-spec.md 참조.
const Z_TILEMAP := -250          # 지면 타일
const Z_WATER_OVERLAY := -220   # 수면 반사/파문 타일
const Z_WATER_SURFACE := -200   # CPU ripple (WaterSurfaceEffect, over water only via culling)
const Z_DEPTH_DEBUG := -195     # Shift+D 수심 디버그
const Z_PROPS_V07 := -185       # 레거시 v07 props
const Z_DECOR_SMALL := -180     # Phase 4 소형 장식
const Z_FACILITY := -170        # Phase 5 시설 건물
const Z_PLAYER := -150          # 플레이어
const Z_REGION_MAP := -300      # 지역맵 (가장 뒤)
const Z_UI := 100               # HUD/UI CanvasLayer
const UI_ASSET_PATHS := {
	"title_bg": "res://assets/ui/production/title_lake_bg.png",
	"title_bg_generated": "res://assets/backgrounds/bg_main_menu_lake_v01.png",
	"button_normal": "res://assets/ui/production/button_normal.png",
	"button_focus": "res://assets/ui/production/button_focus.png",
	"button_disabled": "res://assets/ui/production/button_disabled.png",
	"panel_dark": "res://assets/ui/production/panel_dark.png",
	"panel_light": "res://assets/ui/production/panel_light.png",
	"hud_panel": "res://assets/ui/production/hud_panel.png",
	"idle_hud_bottom_1188x64": "res://assets/ui/production/idle_hud_bottom_1188x64.png",
	"idle_hud_cell_104x44": "res://assets/ui/production/idle_hud_cell_104x44.png",
	"idle_hud_cell_116x44": "res://assets/ui/production/idle_hud_cell_116x44.png",
	"idle_hud_cell_184x44": "res://assets/ui/production/idle_hud_cell_184x44.png",
	"idle_hud_cell_208x44": "res://assets/ui/production/idle_hud_cell_208x44.png",
	"idle_hud_cell_230x44": "res://assets/ui/production/idle_hud_cell_230x44.png",
	"idle_hud_cell_268x44": "res://assets/ui/production/idle_hud_cell_268x44.png",
	"idle_hud_cell_558x44": "res://assets/ui/production/idle_hud_cell_558x44.png",
	"idle_hud_cell_632x44": "res://assets/ui/production/idle_hud_cell_632x44.png",
	"reward_cue_panel_548x76": "res://assets/ui/production/reward_cue_panel_548x76.png",
	"reward_cue_panel_626x76": "res://assets/ui/production/reward_cue_panel_626x76.png",
	"reward_cue_panel_722x76": "res://assets/ui/production/reward_cue_panel_722x76.png",
	"reward_cue_chip_166x25": "res://assets/ui/production/reward_cue_chip_166x25.png",
	"reward_cue_chip_192x25": "res://assets/ui/production/reward_cue_chip_192x25.png",
	"reward_cue_chip_224x25": "res://assets/ui/production/reward_cue_chip_224x25.png",
	"gauge_frame": "res://assets/ui/production/gauge_frame.png",
	"hud_icons": "res://assets/ui/production/hud_icons.png",
	"icons_fishing_gear_generated": "res://assets/icons/icons_fishing_gear_v01.png",
	"ui_hud_parts_generated": "res://assets/ui/production/ui_hud_parts_v02.png",
	"ui_menu_parts_generated": "res://assets/ui/production/ui_menu_parts_v01.png",
	"ui_collection_parts_generated": "res://assets/ui/production/ui_collection_parts_v05.png",
	"ui_global_chrome_generated": "res://assets/ui/production/ui_global_chrome_v02.png",
	"aquarium_tank_parts_generated": "res://assets/ui/production/aquarium_tank_parts_v01.png",
	"rod_parts_generated": "res://assets/props/rod_parts_first_person_v01.png",
	"bobber_hookset_vfx": "res://assets/vfx/bobber_hookset_vfx_v01.png",
	"fishing_view_lake_bg": "res://assets/ui/production/fishing_view_lake_bg.png",
	"fishing_view_river_generated": "res://assets/backgrounds/bg_fishing_river_upper_v01.png",
	"fishing_view_lake_generated": "res://assets/backgrounds/bg_fishing_lake_v01.png",
	"fishing_view_sea_generated": "res://assets/backgrounds/bg_fishing_sea_breakwater_v01.png",
	"aquarium_room_bg": "res://assets/ui/production/aquarium_room_bg.png",
	"aquarium_room_generated": "res://assets/backgrounds/bg_aquarium_room_v01.png",
	"map_world_bg": "res://assets/ui/production/map_world_bg.png",
	"collection_book_bg": "res://assets/ui/production/collection_book_bg.png",
	"collection_book_generated": "res://assets/backgrounds/bg_collection_book_v01.png",
	"map_player_walk_generated": "res://assets/sprites/map/map_player_walk_v01.png",
}
const GEAR_ICON_SIZE := Vector2(32, 32)
const GEAR_ICON_COLUMNS := 8
const GEAR_ICON_INDEX := {
	"bait_worm": 0,
	"bait_dough": 1,
	"line": 2,
	"hook": 3,
	"float": 4,
	"rod": 5,
	"drag": 6,
	"depth": 7,
	"distance": 8,
	"stamina": 9,
	"tension": 10,
	"slack": 11,
	"aquarium": 12,
	"coin": 13,
	"quest": 14,
	"collection": 15,
}
const ROD_PART_SIZE := Vector2(96, 96)
const ROD_PART_COLUMNS := 4
const ROD_PART_INDEX := {
	"rod_segment": 0,
	"rod_tip": 1,
	"reel_body": 2,
	"reel_handle": 3,
	"hand_grip": 4,
	"rod_butt": 5,
	"line_spool": 6,
	"hook_cue": 7,
}
const HUD_PART_SIZE := Vector2(128, 32)
const HUD_PART_COLUMNS := 4
const HUD_PART_INDEX := {
	"gauge_frame": 0,
	"gauge_fill": 1,
	"cue_badge": 2,
	"reward_panel": 3,
	"tab": 4,
	"warning_badge": 5,
	"divider": 6,
	"vertical_gauge": 7,
}
const MENU_PART_SIZE := Vector2(256, 64)
const MENU_PART_COLUMNS := 4
const MENU_PART_INDEX := {
	"button_normal": 0,
	"button_focus": 1,
	"button_disabled": 2,
	"focus_cursor": 3,
	"status_panel": 4,
	"title_ornament": 5,
	"confirm_sparkle": 6,
	"separator": 7,
}
const COLLECTION_PART_SIZE := Vector2(192, 72)
const COLLECTION_PART_COLUMNS := 4
const COLLECTION_PART_INDEX := {
	"card_found": 0,
	"card_unknown": 1,
	"badge_found": 2,
	"badge_unknown": 3,
	"unknown_silhouette": 4,
	"depth_badge": 5,
	"bait_badge": 6,
	"rarity_badge": 7,
}
const GLOBAL_CHROME_PART_SIZE := Vector2(192, 192)
const GLOBAL_CHROME_COLUMNS := 4
const GLOBAL_CHROME_INDEX := {
	"nav_tab": 0,
	"nav_tab_active": 1,
	"right_panel": 2,
	"bottom_bar": 3,
	"stat_pill": 4,
	"warning_pill": 5,
	"section_divider": 6,
	"corner_focus": 7,
}
const AQUARIUM_PART_SIZE := Vector2(384, 192)
const AQUARIUM_PART_COLUMNS := 4
const AQUARIUM_PART_INDEX := {
	"tank_frame": 0,
	"water_shimmer": 1,
	"gravel": 2,
	"plant_cluster": 3,
	"glass_shine": 4,
	"water_surface": 5,
	"bubbles": 6,
	"reward_plaque": 7,
}
const MAP_PLAYER_CELL_SIZE := Vector2(64, 64)
const MAP_PLAYER_COLUMNS := 4
const MAP_PLAYER_DIRECTION_ROWS := 8
const VFX_CELL_SIZE := Vector2(64, 64)
const VFX_COLUMNS := 4

var bait_catalog := {
	"worm": {"label": "지렁이", "cost": 25},
	"shrimp": {"label": "새우", "cost": 38},
	"minnow": {"label": "작은 생미끼", "cost": 55},
	"lure": {"label": "스푼 루어", "cost": 70},
}

var fish_catalog := [
	{"name": "송사리", "habitats": ["river", "lake"], "baits": ["worm"], "rarity": "common", "value": 7, "appeal": 1, "color": Color("#f3d46b"), "speed": 0.9, "difficulty": 18, "pattern": "steady", "depth_min": 0.3, "depth_max": 1.2, "asset_key": "fish_minnow_swim", "fight_asset_key": "fish_minnow_fight", "turn_asset_key": "fish_minnow_turn"},
	{"name": "붕어", "habitats": ["lake"], "baits": ["worm", "shrimp"], "rarity": "common", "value": 12, "appeal": 2, "color": Color("#bd9a57"), "speed": 0.65, "difficulty": 24, "pattern": "steady", "depth_min": 1.0, "depth_max": 2.5, "asset_key": "fish_carp_swim", "fight_asset_key": "fish_carp_fight", "turn_asset_key": "fish_carp_turn"},
	{"name": "청줄돔", "habitats": ["sea"], "baits": ["shrimp", "lure"], "rarity": "common", "value": 14, "appeal": 2, "color": Color("#4da3c7"), "speed": 1.1, "difficulty": 28, "pattern": "dash", "depth_min": 1.0, "depth_max": 3.5, "asset_key": "fish_sea_bream_swim", "turn_asset_key": "fish_sea_bream_turn"},
	{"name": "비단잉어", "habitats": ["lake"], "baits": ["worm", "shrimp"], "rarity": "uncommon", "value": 28, "appeal": 5, "color": Color("#df6b57"), "speed": 0.72, "difficulty": 38, "pattern": "steady", "depth_min": 1.0, "depth_max": 2.8, "asset_key": "fish_golden_carp_swim", "turn_asset_key": "fish_golden_carp_turn"},
	{"name": "은어", "habitats": ["river"], "baits": ["lure", "worm"], "rarity": "uncommon", "value": 32, "appeal": 5, "color": Color("#c9d8dd"), "speed": 1.35, "difficulty": 44, "pattern": "dash", "depth_min": 0.4, "depth_max": 1.6, "asset_key": "fish_ayu_swim", "turn_asset_key": "fish_ayu_turn"},
	{"name": "메기", "habitats": ["river", "lake"], "baits": ["minnow", "shrimp"], "rarity": "rare", "value": 58, "appeal": 9, "color": Color("#5b5547"), "speed": 0.55, "difficulty": 58, "pattern": "dive", "depth_min": 2.0, "depth_max": 5.0, "asset_key": "fish_catfish_swim", "fight_asset_key": "fish_catfish_fight", "turn_asset_key": "fish_catfish_turn"},
	{"name": "야광해파리", "habitats": ["sea"], "baits": ["shrimp"], "rarity": "rare", "value": 68, "appeal": 12, "color": Color("#9d8cff"), "speed": 0.45, "difficulty": 48, "pattern": "erratic", "depth_min": 2.0, "depth_max": 6.5, "asset_key": "fish_jellyfish_pulse", "turn_asset_key": "fish_jellyfish_turn"},
	{"name": "대물 농어", "habitats": ["lake", "sea"], "baits": ["lure", "minnow"], "rarity": "rare", "value": 82, "appeal": 14, "color": Color("#4f8070"), "speed": 1.2, "difficulty": 70, "pattern": "dash", "depth_min": 1.0, "depth_max": 4.0, "asset_key": "fish_bass_swim", "fight_asset_key": "fish_bass_fight", "turn_asset_key": "fish_bass_turn"},
	{"name": "황금참치", "habitats": ["sea"], "baits": ["minnow", "lure"], "rarity": "legend", "value": 150, "appeal": 24, "color": Color("#f2a93b"), "speed": 1.45, "difficulty": 88, "pattern": "dive", "depth_min": 5.0, "depth_max": 9.0, "asset_key": "fish_tuna_swim", "fight_asset_key": "fish_tuna_fight", "turn_asset_key": "fish_tuna_turn"},
]

var fishing_spots := [
	{"name": "강 상류", "habitat": "river", "pos": Vector2(470, 410), "dock": Rect2(350, 374, 180, 76), "depth_profile": {"near": 0.6, "mid": 1.2, "far": 2.0, "max_cast": 34.0, "turbidity": 0.88}},
	{"name": "숲 호수", "habitat": "lake", "pos": Vector2(1080, 355), "dock": Rect2(950, 320, 210, 72), "depth_profile": {"near": 1.0, "mid": 2.6, "far": 4.0, "max_cast": 52.0, "turbidity": 0.72}},
	{"name": "남쪽 방파제", "habitat": "sea", "pos": Vector2(1790, 480), "dock": Rect2(1600, 440, 310, 76), "depth_profile": {"near": 3.0, "mid": 5.8, "far": 8.8, "max_cast": 68.0, "turbidity": 0.56}},
	{"name": "해안 암초", "habitat": "sea", "pos": Vector2(1990, 230), "dock": Rect2(1660, 194, 410, 68), "depth_profile": {"near": 2.4, "mid": 4.8, "far": 7.4, "max_cast": 58.0, "turbidity": 0.62}},
]

var view_mode := ViewMode.FISHERY
var phase := FishingPhase.NONE
var player_pos := Vector2(260, 420)
var player_facing := 1.0
var player_move_dir := Vector2.DOWN
var player_is_moving := false
var player_walk_time := 0.0
var camera_pos := Vector2.ZERO
var camera_mode := CameraMode.FOLLOW_PLAYER
var camera_zoom := 1.0
var camera_pan_tween := 0.0
var current_world_size := WORLD_SIZE
var active_region_key := "base"
var base_fishing_spots := []
var base_fish_catalog := []
var region_fishing_spots_cache := {}
# P0 추가: 맵 선택/자유 낚시 상태
var current_map_key := "base"
var map_selection_layer
var current_region_map
var current_fishing_context: Dictionary = {}
var map_positions: Dictionary = {}  # map_key -> Vector2 saved
var current_time_band: String = "day"
# Phase 1: 맵 manifest 정규화 결과 저장 (world size, spawn, hotspot zones)
# _load_map_manifest() → _apply_map_manifest() 흐름으로 채워짐
var manifest_spawn: Dictionary = {}
var manifest_hotspot_zones: Array = []
var manifest_tile_size: float = 32.0

# 온라인 멀티플레이
var online_mode := OnlineMode.OFFLINE
var network_client  # NetworkClient
var snap_interpolator  # SnapshotInterpolator
var remote_player_colors := {}
var server_hotspots: Dictionary = {}  # hotspot_id -> {pos, active, remaining}
# Phase 6: Supabase DB 연동 (선택적 — null이면 스킵)
var _supabase  # SupabaseClient; init_supabase()에서 생성
var _supabase_player_id := ""
# Phase 0: 수족관 시스템 매니저
var _aquarium_manager: Node = null  # AquariumDecorSystem 인스턴스
var _cached_map_data: Dictionary = {}
var _server_fight_active := false  # Phase 5: 서버가 전투 관리 중이면 로컬 시뮬레이션 스킵
var _strike_triggered := false  # Phase 5: 1회성 strike 입력
var interest_visual_state: InterestAreaVisualState = null  # Phase 7: hotspot의 사람 몰림 시각화
# Phase 7.5: Interest Area 사운드 큐
var _sfx_interest_attention: AudioStreamWAV = preload("res://assets/audio/sfx/water_splash.wav")
var _sfx_interest_decline: AudioStreamWAV = preload("res://assets/audio/sfx/line_snap.wav")
var _sfx_interest_gone: AudioStreamWAV = preload("res://assets/audio/sfx/fish_caught.wav")
var _sfx_interest_players: Array[AudioStreamPlayer] = []  # 3개 pre-alloc, 전역 UI 알림용
var water_surface_effect: Node2D
var region_scene_host: Node2D  # RegionMap 인스턴스들이 add_child되는 부모
var gold := 80.0
var bait := {"worm": 10, "shrimp": 4, "minnow": 2, "lure": 3}
var selected_bait := "worm"
var rod_tier := 1
var line_setup := 1
var hook_setup := 1
# Phase 11: Server connection target (configurable via --server-ip --server-port)
var server_host := NetworkConfigScript.DEFAULT_HOST
var server_port := NetworkConfigScript.DEFAULT_PORT
var float_depth_m := 1.2
# Phase 12c: Online player count tracking
var _online_player_count := 0
var bag := []
var aquarium := []
var discovered := []
var discovered_by_region := {}
var tank_limit := 4
var status_text := "낚시 포인트로 이동하세요"
var current_fishing := {}
var reeling := false
var reel_burst := 0.0
var rod_aim := 0.0
var rod_pitch := 0.0
var rod_pitch_mouse := 0.0
var fishing_input: Node
var cast_charging := false
var cast_power := 0.0
var cast_power_dir := 1.0
var cast_target_screen := Vector2.ZERO
var cast_target_world := Vector2.ZERO
var cast_timer := 0.0
var casting_controller
var casting_power_gauge: Control
var casting_visual_layer: Node2D
var casting_hud_layer: CanvasLayer
var mouse_reeling := false
var hook_input_buffer_time := 0.0
const HOOK_INPUT_BUFFER_WINDOW := 0.34
var rod_lift_pressed := false
var drag_level := 4
var landing_timer := 0.0
var session_seconds := 0.0
var metrics := {
	"caught": 0,
	"failed": 0,
	"exhibited": 0,
	"sold": 0,
	"rare": 0,
	"earned": 0,
	"visited": {},
	"log": [],
}

var hud_layer: CanvasLayer
var top_label: Label
var status_label: Label
var action_button: Button
var bait_label: Label
var rod_label: Label
var fight_label: Label
var panel_title: Label
var panel_body: RichTextLabel
var quest_body: RichTextLabel
var side_panel: PanelContainer
var mode_buttons := []
var hud_root: Control
var nav_tabs: HBoxContainer
var bottom_hud: HBoxContainer
var asset_db := AssetDBScript.new()
var sprite_animator := SpriteSheetAnimatorScript
var modular_fish_renderer := ModularFishRendererScript.new()
var breeding_manager := BreedingManagerScript.new()
var ui_assets := {}
var world_tilemap: Node2D
var world_props: Node2D
var world_water_overlays: Node2D
var prop_placement_cursor: Node2D
var depth_overlay: Node2D
var depth_gauge: CanvasLayer
var sprite_layer: Node2D
var player_sprite: Sprite2D
var fight_fish_sprite: Sprite2D
var bobber_sprite: Sprite2D
var aquarium_prop_sprite: Sprite2D
var aquarium_fish_sprites := []
var active_session := {}
var completed_sessions := []
var telemetry_path := "user://playtest_sessions.jsonl"
var telemetry_source_override := ""
var save_path := SAVE_PATH
var main_menu_visible := true
var menu_index := 0
var menu_status_text := "새로운 낚시 여정을 시작하세요"
var autosave_timer := 0.0
var breeding_seed := 17
var breeding_parent_a_index := 0
var breeding_parent_b_index := 1
var latest_offspring_id := ""
const MODULAR_BODY_GROUPS := ["carp_like", "minnow_like", "catfish_like"]


func _ready() -> void:
	randomize()
	# Phase 11: --server flag → load dedicated server scene directly
	if _has_user_arg("--server") or "--server" in OS.get_cmdline_user_args():
		var server_scene: PackedScene = load("res://scenes/server/DedicatedServer.tscn")
		var instance: Node = server_scene.instantiate()
		add_child(instance)
		# Don't initialize client-side systems — server handles itself
		set_process(false)
		return
	var ip_arg := _user_arg_value("--server-ip")
	if ip_arg != "":
		server_host = ip_arg
	var port_arg := _user_arg_value("--server-port")
	if port_arg != "":
		server_port = int(port_arg)
	if not is_automation_run():
		get_window().mode = Window.MODE_FULLSCREEN
	var telemetry_arg := _user_arg_value("--telemetry-path")
	if telemetry_arg != "":
		telemetry_path = telemetry_arg
	var save_arg := _user_arg_value("--save-path")
	if save_arg != "":
		save_path = save_arg
	if _has_user_arg("--reset-telemetry") and telemetry_arg != "":
		if FileAccess.file_exists(telemetry_path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(telemetry_path))
	load_production_ui_assets()
	fish_catalog = FishSpeciesScript.ensure_catalog_species_ids(fish_catalog)
	base_fish_catalog = fish_catalog.duplicate(true)
	base_fishing_spots = fishing_spots.duplicate(true)
	if is_automation_run() and not (_has_user_arg("--main-menu-smoke") or _has_user_arg("--visual-snapshot-smoke")):
		main_menu_visible = false
	_create_world_tilemap()
	_create_asset_layer()
	_create_input()
	_create_casting_system()
	_create_ui()
	_update_ui()
	# Phase 0: 수족관 매니저 초기화 (장식/점수/뷰어 시스템)
	_aquarium_manager = AquariumDecorSystemScript.new()
	add_child(_aquarium_manager)
	interest_visual_state = InterestAreaVisualState.new()
	# Phase 7.5: interest 사운드 AudioStreamPlayer 3개 생성 (미리 할당해 pool 재생)
	for i in 3:
		var ap := AudioStreamPlayer.new()
		ap.bus = &"Master"
		ap.volume_db = -7.0
		add_child(ap)
		_sfx_interest_players.append(ap)
	# signal 연결 (Main.gd의 _on_interest_sound_cue)
	interest_visual_state.interest_sound_cue.connect(_on_interest_sound_cue)
	set_process(true)
	if _has_user_arg("--vertical-slice-smoke"):
		call_deferred("_run_vertical_slice_smoke")
	elif _has_user_arg("--aquarium-reward-smoke"):
		call_deferred("_run_aquarium_reward_smoke")
	elif _has_user_arg("--aquarium-turn-smoke"):
		call_deferred("_run_aquarium_turn_smoke")
	elif _has_user_arg("--aquarium-patrol-smoke"):
		call_deferred("_run_aquarium_patrol_smoke")
	elif _has_user_arg("--ui-text-fit-smoke"):
		call_deferred("_run_ui_text_fit_smoke")
	elif _has_user_arg("--ui-resolution-snapshot-smoke"):
		call_deferred("_run_ui_resolution_snapshot_smoke")
	elif _has_user_arg("--collection-layout-smoke"):
		call_deferred("_run_collection_layout_smoke")
	elif _has_user_arg("--failure-reason-smoke"):
		call_deferred("_run_failure_reason_smoke")
	elif _has_user_arg("--input-loop-smoke"):
		call_deferred("_run_input_loop_smoke")
	elif _has_user_arg("--left-click-cast-smoke"):
		call_deferred("_run_left_click_cast_smoke")
	elif _has_user_arg("--walkability-rule-smoke"):
		call_deferred("_run_walkability_rule_smoke")
	elif _has_user_arg("--fishing-hotspot-smoke"):
		call_deferred("_run_fishing_hotspot_smoke")
	elif _has_user_arg("--manual-source-smoke"):
		call_deferred("_run_manual_source_smoke")
	elif _has_user_arg("--agent-input-batch"):
		call_deferred("_run_agent_input_batch")
	elif _has_user_arg("--ui-cue-smoke"):
		call_deferred("_run_ui_cue_smoke")
	elif _has_user_arg("--risk-cue-telemetry-smoke"):
		call_deferred("_run_risk_cue_telemetry_smoke")
	elif _has_user_arg("--fight-grace-window-smoke"):
		call_deferred("_run_fight_grace_window_smoke")
	elif _has_user_arg("--telemetry-progress-smoke"):
		call_deferred("_run_telemetry_progress_smoke")
	elif _has_user_arg("--balance-sim-smoke"):
		call_deferred("_run_balance_sim_smoke")
	elif _has_user_arg("--main-menu-smoke"):
		call_deferred("_run_main_menu_smoke")
	elif _has_user_arg("--screen-asset-context-smoke"):
		call_deferred("_run_screen_asset_context_smoke")
	elif _has_user_arg("--fish-individual-save-smoke"):
		call_deferred("_run_fish_individual_save_smoke")
	elif _has_user_arg("--breeding-flow-smoke"):
		call_deferred("_run_breeding_flow_smoke")
	elif _has_user_arg("--region-fish-catalog-smoke"):
		call_deferred("_run_region_fish_catalog_smoke")
	elif _has_user_arg("--region-map-runtime-smoke"):
		call_deferred("_run_region_map_runtime_smoke")
	elif _has_user_arg("--region-switch-smoke"):
		call_deferred("_run_region_switch_smoke")
	elif _has_user_arg("--region-save-smoke"):
		call_deferred("_run_region_save_smoke")
	elif _has_user_arg("--region-collection-smoke"):
		call_deferred("_run_region_collection_smoke")
	elif _has_user_arg("--region-visual-snapshot-smoke"):
		call_deferred("_run_region_visual_snapshot_smoke")
	elif _has_user_arg("--region-aquarium-loop-smoke"):
		call_deferred("_run_region_aquarium_loop_smoke")
	elif _has_user_arg("--post-catch-reward-handoff-smoke"):
		call_deferred("_run_post_catch_reward_handoff_smoke")
	elif _has_user_arg("--tilemap-smoke"):
		call_deferred("_run_tilemap_smoke")
	elif _has_user_arg("--tilemap-region-snapshot-smoke"):
		call_deferred("_run_tilemap_region_snapshot_smoke")
	elif _has_user_arg("--fishing-phase-snapshot-smoke"):
		call_deferred("_run_fishing_phase_snapshot_smoke")
	elif _has_user_arg("--fight-line-state-smoke"):
		call_deferred("_run_fight_line_state_smoke")
	elif _has_user_arg("--visual-snapshot-smoke"):
		call_deferred("_run_visual_snapshot_smoke")
	elif _has_user_arg("--diagnostic-boot"):
		call_deferred("_run_diagnostic_boot")


func _run_diagnostic_boot() -> void:
	var failures := []
	
	# 1. Open map selection and test click
	print("=== DIAGNOSTIC BOOT ===")
	print("Testing map selection...")
	
	# Force main_menu_visible=false to simulate being in-game
	main_menu_visible = false
	view_mode = ViewMode.FISHERY
	phase = FishingPhase.NONE
	player_pos = Vector2(260, 420)
	
	# Push a deferred frame to let _process() run once
	await get_tree().process_frame
	await get_tree().process_frame
	
	# Test is_walkable
	print("--- Walkable test ---")
	for d_x in [-5.0, 0.0, 5.0]:
		for d_y in [-5.0, 0.0, 5.0]:
			var pos := player_pos + Vector2(d_x, d_y)
			var w := is_walkable(pos)
			if not w:
				print("  BLOCKED at (%0.1f, %0.1f)" % [pos.x, pos.y])
				failures.append("walkable(%0.1f,%0.1f)=false" % [pos.x, pos.y])
			else:
				print("  OK at (%0.1f, %0.1f)" % [pos.x, pos.y])
	
	# Test map selection open
	print("--- MapSelection test ---")
	open_map_selection()
	await get_tree().process_frame
	
	if map_selection_layer == null:
		print("  FAIL: map_selection_layer is null")
		failures.append("map_selection_layer creation failed")
	else:
		print("  map_selection_layer visible=%s" % map_selection_layer.visible)
		if not map_selection_layer.visible:
			failures.append("map_selection_layer not visible")
		else:
			print("  Calling _on_map_selection_chosen('equatorial')...")
			_on_map_selection_chosen("equatorial")
			await get_tree().process_frame
			print("  After: current_map_key=%s" % current_map_key)
			if current_map_key != "equatorial":
				failures.append("map did NOT change to equatorial; still=%s" % current_map_key)
	
	# Test _update_player
	print("--- Movement simulation ---")
	var before_pos: Vector2 = player_pos
	print("  player_pos before=%s" % before_pos)
	# Simulate pressing W
	var ev := InputEventKey.new()
	ev.keycode = KEY_W
	ev.pressed = true
	Input.parse_input_event(ev)
	
	# Let _process run with input held
	for i in range(5):
		await get_tree().process_frame
		if player_pos.distance_to(before_pos) > 1.0:
			print("  player_pos after=%s (moved)" % player_pos)
			break
		elif i == 4:
			print("  player_pos after=%s (STILL STUCK)" % player_pos)
			failures.append("player did NOT move when pressing W")
	
	# Release key
	var ev_up := InputEventKey.new()
	ev_up.keycode = KEY_W
	ev_up.pressed = false
	Input.parse_input_event(ev_up)
	
	print("--- STATE DUMP ---")
	print("current_map_key=%s" % current_map_key)
	print("current_world_size=%s" % current_world_size)
	print("fishing_spots count=%d" % fishing_spots.size())
	print("base_fishing_spots count=%d" % base_fishing_spots.size())
	
	print("--- RESULTS ---")
	if failures.is_empty():
		print("ALL CHECKS PASSED")
	else:
		for f in failures:
			print("FAIL: %s" % f)
	get_tree().quit(0)


func _has_user_arg(flag: String) -> bool:
	for arg in OS.get_cmdline_user_args():
		if String(arg) == flag:
			return true
	return false


func _user_arg_value(name: String) -> String:
	var prefix := "%s=" % name
	for arg in OS.get_cmdline_user_args():
		var value := String(arg)
		if value.begins_with(prefix):
			return value.substr(prefix.length())
	return ""


func is_automation_run() -> bool:
	for flag in [
		"--vertical-slice-smoke",
		"--aquarium-reward-smoke",
		"--aquarium-turn-smoke",
		"--aquarium-patrol-smoke",
		"--ui-text-fit-smoke",
		"--ui-resolution-snapshot-smoke",
		"--collection-layout-smoke",
		"--failure-reason-smoke",
		"--input-loop-smoke",
		"--left-click-cast-smoke",
		"--walkability-rule-smoke",
		"--fishing-hotspot-smoke",
		"--manual-source-smoke",
		"--agent-input-batch",
		"--ui-cue-smoke",
		"--risk-cue-telemetry-smoke",
		"--fight-grace-window-smoke",
		"--telemetry-progress-smoke",
		"--balance-sim-smoke",
		"--screen-asset-context-smoke",
		"--fish-individual-save-smoke",
		"--breeding-flow-smoke",
		"--region-fish-catalog-smoke",
		"--region-map-runtime-smoke",
		"--region-switch-smoke",
		"--region-save-smoke",
		"--region-collection-smoke",
		"--region-visual-snapshot-smoke",
		"--region-aquarium-loop-smoke",
		"--post-catch-reward-handoff-smoke",
		"--tilemap-smoke",
		"--tilemap-region-snapshot-smoke",
		"--fishing-phase-snapshot-smoke",
		"--fight-line-state-smoke",
		"--visual-snapshot-smoke",
	]:
		if _has_user_arg(flag):
			return true
	return false


func load_production_ui_assets() -> void:
	ui_assets.clear()
	for key in UI_ASSET_PATHS.keys():
		var path := String(UI_ASSET_PATHS[key])
		var texture := load_ui_texture(path)
		if texture != null:
			ui_assets[key] = texture


func load_ui_texture(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		var resource := load(path)
		if resource is Texture2D:
			return resource
	var image := Image.new()
	if image.load(path) != OK:
		return null
	return ImageTexture.create_from_image(image)


func _run_vertical_slice_smoke() -> void:
	var failures := []
	for key in ["fish_carp_swim", "bobber_basic_bite", "aquarium_plant_idle"]:
		if not asset_db.has_asset(key):
			failures.append("missing asset: %s" % key)

	var smoke_fish: Dictionary = fish_catalog[1].duplicate(true)
	smoke_fish["habitat"] = "lake"
	smoke_fish["size"] = 24
	smoke_fish["dir"] = 1.0
	smoke_fish["asset_key"] = "fish_carp_swim"

	active_session = {
		"source": "smoke",
		"fish_id": String(smoke_fish["name"]),
		"fish_pattern": String(smoke_fish.get("pattern", "steady")),
		"fish_depth_min_preference": float(smoke_fish.get("depth_min", 0.0)),
		"fish_depth_max_preference": float(smoke_fish.get("depth_max", 0.0)),
		"bait": "worm",
		"line": String(LINE_SETUPS[line_setup]["label"]),
		"hook": String(HOOK_SETUPS[hook_setup]["label"]),
		"float_depth": float_depth_m,
		"rod_tier": rod_tier,
		"cast_power": 0.82,
		"cast_distance": 28.0,
		"bite_wait_time": 1.2,
		"hook_success": true,
		"hookset_quality": "solid",
		"hookset_window_remaining": 0.55,
		"fight_duration": 2.4,
		"max_tension": 76.0,
		"min_tension": 38.0,
		"slack_time": 0.0,
		"tension_danger_time": 0.0,
		"line_out_warning_time": 0.0,
		"strike_window_time": 0.0,
		"risk_cue_time": 0.0,
		"line_overload_time": 0.0,
		"line_out_over_time": 0.0,
		"slack_events": 0,
		"max_line_out_ratio": 0.09,
		"max_fish_depth": 1.5,
		"min_fish_depth": 1.2,
		"max_abs_fish_side": 0.35,
		"max_abs_rod_aim": 0.0,
		"max_rod_pitch": 0.0,
		"min_rod_pitch": 0.0,
		"avg_depth_match": 1.0,
		"strike_attempts": 1,
		"perfect_hits": 1,
		"result": "started",
		"fail_reason": "",
	}
	current_fishing = {
		"fish": smoke_fish,
		"spot": fishing_spots[1],
		"tension": 58.0,
		"distance": 3.0,
		"stamina": 12.0,
		"slack": 0.0,
		"line_out": 18.0,
		"line_capacity": 200.0,
		"drag_level": drag_level,
		"cast_distance": 28.0,
		"bottom_depth": 3.0,
		"bait_depth": 1.6,
		"fish_depth": 1.5,
		"fish_side": 0.35,
		"burst_side": 0.0,
		"burst_timer": 0.0,
		"burst_cooldown": 1.0,
		"strike_window": 0.0,
		"strike_cursor": 0.0,
		"strike_target": 0.5,
		"strike_width": 0.16,
		"strike_speed": 0.55,
		"strike_duration": 0.0,
		"impact": 0.0,
		"perfect_hits": 1,
		"strike_attempts": 1,
		"tension_danger_time": 0.0,
		"line_out_warning_time": 0.0,
		"strike_window_time": 0.0,
		"risk_cue_time": 0.0,
		"line_overload_time": 0.0,
		"line_out_over_time": 0.0,
		"slack_events": 0,
		"slack_active": false,
		"max_line_out_ratio": 0.09,
		"fight_duration": 2.4,
		"max_tension": 76.0,
		"min_tension": 38.0,
		"max_abs_rod_aim": 0.0,
		"max_rod_pitch": 0.0,
		"min_rod_pitch": 0.0,
		"depth_match_sum": 0.0,
		"depth_match_sample_time": 0.0,
		"avg_depth_match": 1.0,
	}
	view_mode = ViewMode.FISHERY
	phase = FishingPhase.NONE
	_update_asset_sprites()
	if player_sprite != null and player_sprite.visible:
		failures.append("character cast sprite should not replace map player")
	phase = FishingPhase.AIMING
	_update_asset_sprites()
	if player_sprite == null or not player_sprite.visible:
		failures.append("character cast sprite not visible while aiming")
	phase = FishingPhase.WAITING
	_update_asset_sprites()
	if bobber_sprite == null or not bobber_sprite.visible:
		failures.append("bobber sprite not visible while waiting")
	phase = FishingPhase.HOOK
	_update_asset_sprites()
	if bobber_sprite == null or not bobber_sprite.visible:
		failures.append("bobber bite sprite not visible during hook phase")
	phase = FishingPhase.FIGHT
	view_mode = ViewMode.FISHERY
	_update_asset_sprites()
	if fight_fish_sprite == null or not fight_fish_sprite.visible:
		failures.append("fight fish sprite not visible for visible hooked fish")
	finish_fishing()
	if bag.size() != 1:
		failures.append("caught fish did not enter bag")
	if completed_sessions.is_empty() or String(completed_sessions[0].get("result", "")) != "caught":
		failures.append("caught session telemetry missing")
	if completed_sessions.is_empty() or not String(completed_sessions[0].get("feedback", "")).contains("수족관") or not String(completed_sessions[0].get("feedback", "")).contains("V 전시"):
		failures.append("caught feedback should mention aquarium and exhibit before sell")
	if completed_sessions.is_empty() or not completed_sessions[0].has("asset_visual_review_state"):
		failures.append("telemetry should record asset visual review state")
	elif not (String(completed_sessions[0].get("asset_visual_review_state", "")) in ["final_visual_blocked", "final_visual_ready"]):
		failures.append("telemetry should record a valid asset visual review state")
	if completed_sessions.is_empty() or not completed_sessions[0].has("asset_placeholder_keys"):
		failures.append("telemetry should record placeholder asset keys")
	elif not asset_placeholder_keys().is_empty() and not (completed_sessions[0].get("asset_placeholder_keys", []) as Array).has("bobber_basic_bite"):
		failures.append("placeholder telemetry should include bobber_basic_bite before RunPod replacement")
	if completed_sessions.is_empty() or String(completed_sessions[0].get("review_hint", "")) == "":
		failures.append("caught telemetry should include review hint")
	if not String(status_text).contains("리뷰:"):
		failures.append("caught status text should include review hint")
	var post_catch_cue := post_catch_reward_cue_text()
	if not post_catch_cue.contains("Tab") or not post_catch_cue.contains("V 전시") or not post_catch_cue.contains("G 판매"):
		failures.append("post-catch reward cue should expose Tab/V/G actions before aquarium entry")
	var post_catch_rect := post_catch_reward_cue_rect(get_viewport_rect().size)
	if post_catch_rect.size.x > 726.0 or post_catch_rect.size.y > 80.0:
		failures.append("post-catch reward cue should stay compact but visible")
	if post_catch_reward_action_labels().size() != 3:
		failures.append("post-catch reward cue should expose three action chips")
	if post_catch_rect.position.y > get_viewport_rect().size.y - 112.0:
		failures.append("post-catch reward cue should sit above the bottom HUD")
	_update_ui()
	if side_panel != null and side_panel.size.y > 318.0:
		failures.append("post-catch fishery side panel should switch to compact reward mode")
	if fishery_panel_subtitle_text().contains("포획"):
		failures.append("post-catch fishery side panel should not repeat the caught status line")
	if side_panel != null and side_panel.size.x > 244.0:
		failures.append("fishery idle side panel should remain folded into the bottom HUD")

	set_view(ViewMode.AQUARIUM)
	exhibit_first_bag_fish()
	_update_asset_sprites()
	if aquarium.size() != 1:
		failures.append("bag fish did not enter aquarium")
	if aquarium_prop_sprite == null or not aquarium_prop_sprite.visible:
		failures.append("aquarium prop sprite not visible")
	if aquarium_fish_sprites.is_empty() or not aquarium_fish_sprites[0].visible:
		failures.append("aquarium fish sprite not visible")
	var reward_lines := aquarium_reward_lines()
	if reward_lines.size() < 3:
		failures.append("aquarium reward summary should expose income, appeal, and next goal")
	elif not String(reward_lines[0]).contains("수익") or not String(reward_lines[1]).contains("매력"):
		failures.append("aquarium reward summary missing income or appeal")
	var compact_reward_lines := aquarium_reward_summary_lines()
	if compact_reward_lines.size() > 3:
		failures.append("aquarium visual reward summary should stay at three compact rows")
	var compact_reward_rect := aquarium_reward_summary_rect(Vector2.ZERO, 900.0)
	if compact_reward_rect.size.y > 64.0 or compact_reward_rect.size.x > 660.0:
		failures.append("aquarium visual reward summary should not become a large panel")

	if failures.is_empty():
		print("VERTICAL_SLICE_SMOKE_OK")
		get_tree().quit(0)
	else:
		push_error("VERTICAL_SLICE_SMOKE_FAILED: %s" % "; ".join(failures))
		get_tree().quit(1)


func _run_post_catch_reward_handoff_smoke() -> void:
	var failures := []
	main_menu_visible = false

	_seed_post_catch_reward_handoff_state(1)
	var cue := post_catch_reward_cue_text()
	if not cue.contains("Tab") or not cue.contains("V 전시") or not cue.contains("G 판매"):
		failures.append("post-catch reward cue should expose Tab/V/G actions")
	if post_catch_reward_action_labels().size() != 3:
		failures.append("post-catch reward cue should expose exactly three action chips")

	var start_aquarium_count := aquarium.size()
	var start_bag_count := bag.size()
	_unhandled_input(make_test_key_event(KEY_V))
	if bag.size() != start_bag_count - 1 or aquarium.size() != start_aquarium_count + 1:
		failures.append("V should exhibit the first bag fish directly from the post-catch map")
	if not String(status_text).contains("전시 완료"):
		failures.append("V exhibit should confirm completion in status text")

	_seed_post_catch_reward_handoff_state(1)
	var sell_value := bag_sell_value()
	var start_gold := gold
	_unhandled_input(make_test_key_event(KEY_G))
	if not bag.is_empty():
		failures.append("G should sell the post-catch bag from the map")
	if int(gold) < int(start_gold) + sell_value:
		failures.append("G should add bag sell value to gold")
	if not String(status_text).contains("판매 완료"):
		failures.append("G sell should confirm completion in status text")

	_seed_post_catch_reward_handoff_state(1)
	_unhandled_input(make_test_key_event(KEY_TAB))
	if view_mode != ViewMode.AQUARIUM:
		failures.append("Tab should move from post-catch fishery map to aquarium")

	if failures.is_empty():
		print("POST_CATCH_REWARD_HANDOFF_SMOKE_OK")
		get_tree().quit(0)
	else:
		push_error("POST_CATCH_REWARD_HANDOFF_SMOKE_FAILED: %s" % "; ".join(failures))
		get_tree().quit(1)


func _seed_post_catch_reward_handoff_state(fish_index: int) -> void:
	view_mode = ViewMode.FISHERY
	phase = FishingPhase.NONE
	current_fishing = {}
	active_session = {}
	aquarium.clear()
	bag.clear()
	var fish: Dictionary = fish_catalog[fish_index].duplicate(true)
	fish["size"] = int(fish.get("size", 24))
	bag.append(fish)
	completed_sessions.push_front({
		"result": "caught",
		"fish_id": String(fish.get("name", "")),
		"feedback_action_key": "aquarium_or_sell",
		"feedback_controls": "Tab,V,G",
	})
	status_text = "%s 포획 · 보상 선택 대기" % String(fish.get("name", "물고기"))
	_update_ui()


func make_test_key_event(keycode: int) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = keycode
	event.pressed = true
	event.echo = false
	return event


func _run_main_menu_smoke() -> void:
	var failures := []
	if not main_menu_visible:
		failures.append("main menu should be visible on boot")
	for key in ["title_bg_generated", "title_bg", "button_normal", "button_focus", "hud_panel", "gauge_frame"]:
		if ui_texture(key) == null:
			failures.append("missing production UI asset: %s" % key)
	var options := main_menu_options()
	if options.size() < 4:
		failures.append("main menu should expose new, continue, asset review, quit")
	elif String(options[0].get("id", "")) != "new" or String(options[1].get("id", "")) != "continue":
		failures.append("main menu first actions should be new game and continue")
	for resolution in [Vector2(1280, 720), Vector2(1536, 864), Vector2(1920, 1080)]:
		var status_rect: Rect2 = main_menu_layout(resolution)["status"]
		for index in range(options.size()):
			var rect := menu_button_rect(index, resolution)
			if rect.intersects(status_rect):
				failures.append("main menu button overlaps status panel at %dx%d" % [int(resolution.x), int(resolution.y)])
			if rect.end.x > resolution.x or rect.end.y > resolution.y:
				failures.append("main menu button exits viewport at %dx%d" % [int(resolution.x), int(resolution.y)])
		if status_rect.end.x > resolution.x or status_rect.end.y > resolution.y:
			failures.append("main menu status exits viewport at %dx%d" % [int(resolution.x), int(resolution.y)])
	start_new_game()
	if main_menu_visible:
		failures.append("new game should enter gameplay")
	if not has_save_game():
		failures.append("new game should create a save")
	main_menu_visible = true
	if not load_game():
		failures.append("continue should load saved state")
	if int(rod_tier) != 1 or selected_bait == "":
		failures.append("loaded state should restore core game values")
	activate_menu_option("asset_review")
	if main_menu_visible or view_mode != ViewMode.ASSET_REVIEW:
		failures.append("asset review menu action should open asset review screen")
	if failures.is_empty():
		print("MAIN_MENU_SMOKE_OK")
		get_tree().quit(0)
	else:
		push_error("MAIN_MENU_SMOKE_FAILED: %s" % "; ".join(failures))
		get_tree().quit(1)


func _run_screen_asset_context_smoke() -> void:
	var failures := []
	main_menu_visible = false

	for key in vertical_slice_asset_keys():
		if not asset_db.has_asset(key):
			failures.append("manifest asset should load: %s" % key)
	for key in UI_ASSET_PATHS.keys():
		if ui_texture(String(key)) == null:
			failures.append("production UI texture should load: %s" % key)

	view_mode = ViewMode.FISHERY
	phase = FishingPhase.NONE
	current_fishing = {}
	_update_ui()
	_update_asset_sprites()
	if side_panel != null and side_panel.visible:
		failures.append("map/idling fishery should keep gear details in bottom HUD, not a floating side dock")
	if not String(rod_label.text).contains("R"):
		failures.append("idle bottom HUD should keep rod upgrade control in fishing context")
	if not String(fight_label.text).contains("목표"):
		failures.append("idle bottom HUD should carry tier goal after removing side dock")
	if player_sprite != null and player_sprite.visible:
		failures.append("char_player_cast must not replace map player")
	if bobber_sprite != null and bobber_sprite.visible:
		failures.append("bobber should not appear before fishing starts")
	if fight_fish_sprite != null and fight_fish_sprite.visible:
		failures.append("fight fish sprite should not appear on map")

	current_fishing = _screen_asset_context_state()
	phase = FishingPhase.AIMING
	_update_ui()
	_update_asset_sprites()
	if player_sprite == null or not player_sprite.visible:
		failures.append("char_player_cast should appear as AIMING cut-in")
	if bobber_sprite != null and bobber_sprite.visible:
		failures.append("bobber should not replace the cast cut-in while aiming")
	if side_panel == null or side_panel.visible:
		failures.append("active fishing should hide management side panel")
	if nav_tabs != null and nav_tabs.visible:
		failures.append("active fishing should hide top navigation tabs")
	if bottom_hud != null and bottom_hud.visible:
		failures.append("active fishing should hide bottom global HUD")

	phase = FishingPhase.CASTING
	cast_timer = 0.35
	_update_asset_sprites()
	if player_sprite == null or not player_sprite.visible:
		failures.append("char_player_cast should remain visible during CASTING")

	phase = FishingPhase.WAITING
	_update_asset_sprites()
	if player_sprite != null and player_sprite.visible:
		failures.append("char_player_cast should hide after casting resolves")
	if bobber_sprite == null or not bobber_sprite.visible:
		failures.append("bobber_basic_bite should be the WAITING bobber")

	phase = FishingPhase.HOOK
	current_fishing["hook_window"] = 1.0
	current_fishing["hook_timer"] = 0.2
	_update_asset_sprites()
	if bobber_sprite == null or not bobber_sprite.visible:
		failures.append("bobber_basic_bite should remain visible during HOOK")
	if bobber_sprite != null and bobber_sprite.visible and bobber_sprite.scale.x <= 1.0:
		failures.append("HOOK bobber should pulse larger than idle waiting bobber")

	phase = FishingPhase.FIGHT
	current_fishing = _screen_asset_context_state()
	current_fishing["distance"] = 18.0
	current_fishing["fish_depth"] = 1.3
	current_fishing["bottom_depth"] = 3.4
	_update_asset_sprites()
	var near_alpha := 0.0
	var near_scale := 0.0
	if fight_fish_sprite == null or not fight_fish_sprite.visible:
		failures.append("fight fish sprite should appear when fish is close and shallow enough")
	else:
		near_alpha = fight_fish_sprite.modulate.a
		near_scale = absf(fight_fish_sprite.scale.x)

	current_fishing["distance"] = 92.0
	current_fishing["fish_depth"] = 3.3
	current_fishing["bottom_depth"] = 3.4
	_update_asset_sprites()
	if fight_fish_sprite != null and fight_fish_sprite.visible:
		if fight_fish_sprite.modulate.a >= near_alpha or absf(fight_fish_sprite.scale.x) >= near_scale:
			failures.append("deep/far fight fish should become less prominent than close fish")

	view_mode = ViewMode.AQUARIUM
	phase = FishingPhase.NONE
	var fish_a: Dictionary = fish_catalog[1].duplicate(true)
	fish_a["habitat"] = "lake"
	fish_a["size"] = 24
	fish_a["dir"] = 1.0
	var fish_b: Dictionary = fish_catalog[3].duplicate(true)
	fish_b["habitat"] = "lake"
	fish_b["size"] = 30
	fish_b["dir"] = -1.0
	aquarium = [fish_a, fish_b]
	_update_ui()
	_update_asset_sprites()
	if side_panel != null and side_panel.visible:
		failures.append("aquarium should hide right management panel so exhibit sprites stay primary")
	if aquarium_prop_sprite == null or not aquarium_prop_sprite.visible:
		failures.append("aquarium_plant_idle should appear behind aquarium fish")
	var visible_fish := 0
	for sprite in aquarium_fish_sprites:
		if sprite.visible:
			visible_fish += 1
	if visible_fish < 2:
		failures.append("aquarium should show fish sprites for exhibited fish with assets")

	view_mode = ViewMode.ASSET_REVIEW
	_update_ui()
	_update_asset_sprites()
	var review_text := asset_review_panel_text()
	for key in vertical_slice_asset_keys():
		if not review_text.contains(asset_short_label(key)):
			failures.append("asset review panel should list %s" % key)
	if not review_text.contains("carp_like"):
		failures.append("asset review panel should list modular breeding profile")
	if not review_text.contains("다음 리뷰:"):
		failures.append("asset review panel should show next manual review queue")
	for group in MODULAR_BODY_GROUPS:
		var modular_profile: Dictionary = modular_fish_renderer.get_profile(group)
		if modular_profile.is_empty():
			failures.append("%s modular profile should load for breeding preview" % group)
			continue
		var modular_layers: Dictionary = modular_profile.get("layers", {})
		if modular_layers.size() < 12:
			failures.append("%s modular profile should expose enough recombinable layers" % group)
		var defaults: Dictionary = modular_profile.get("gene_defaults", {})
		var preview_fish = FishIndividualScript.create_default("smoke_modular_%s" % group, "preview", group, defaults)
		var layer_plan := modular_fish_renderer.layer_plan(group, preview_fish.genes)
		if layer_plan.size() < 5:
			failures.append("modular fish renderer should compose %s base, masks, pattern, fin, tail, and shine layers" % group)
	if aquarium_prop_sprite != null and aquarium_prop_sprite.visible:
		failures.append("asset review should not leave aquarium runtime sprites active")

	if failures.is_empty():
		print("SCREEN_ASSET_CONTEXT_SMOKE_OK")
		get_tree().quit(0)
	else:
		push_error("SCREEN_ASSET_CONTEXT_SMOKE_FAILED: %s" % "; ".join(failures))
		get_tree().quit(1)


func _run_fish_individual_save_smoke() -> void:
	var failures := []
	reset_game_state()
	var fish: Dictionary = fish_catalog[1].duplicate(true)
	fish["habitat"] = "lake"
	fish["size"] = 33
	fish["dir"] = -1.0
	fish = ensure_fish_individual_fields(fish)
	bag = [fish]
	aquarium = [ensure_fish_individual_fields(fish_catalog[5].duplicate(true))]
	save_game()
	var raw_file := FileAccess.open(save_path, FileAccess.READ)
	if raw_file == null:
		failures.append("fish individual save smoke should write save payload")
	else:
		var payload = JSON.parse_string(raw_file.get_as_text())
		raw_file.close()
		if not payload is Dictionary:
			failures.append("fish individual save payload should be JSON dictionary")
		else:
			var data: Dictionary = payload
			var saved_bag: Array = data.get("bag", [])
			if saved_bag.is_empty() or not saved_bag[0] is Dictionary:
				failures.append("bag save should contain individual records")
			else:
				var record: Dictionary = saved_bag[0]
				if not record.has("species_id") or record.has("name"):
					failures.append("fish save record should store species_id instead of duplicating catalog name")
				for key in ["individual_id", "species_id", "genes", "parents", "generation", "body_group"]:
					if not record.has(key):
						failures.append("fish save record missing individual field: %s" % key)
	if failures.is_empty() and not load_game():
		failures.append("fish individual save smoke should load saved payload")
	if failures.is_empty():
		if bag.is_empty() or String(bag[0].get("species_id", "")) != "carp":
			failures.append("loaded bag fish should hydrate from species_id")
		elif not bag[0].has("name") or not bag[0].has("value") or not bag[0].has("asset_key"):
			failures.append("loaded individual should regain catalog fields from FishSpecies")
		if aquarium.is_empty() or String(aquarium[0].get("species_id", "")) != "catfish":
			failures.append("loaded aquarium fish should preserve individual species ids")
	if failures.is_empty():
		print("FISH_INDIVIDUAL_SAVE_SMOKE_OK")
		get_tree().quit(0)
	else:
		push_error("FISH_INDIVIDUAL_SAVE_SMOKE_FAILED: %s" % "; ".join(failures))
		get_tree().quit(1)


func _run_breeding_flow_smoke() -> void:
	var failures := []
	reset_game_state()
	tank_limit = 4
	view_mode = ViewMode.AQUARIUM
	var parent_a := ensure_fish_individual_fields(fish_catalog[1].duplicate(true))
	parent_a["habitat"] = "lake"
	parent_a["size"] = 31
	var parent_b := ensure_fish_individual_fields(fish_catalog[3].duplicate(true))
	parent_b["habitat"] = "lake"
	parent_b["size"] = 35
	var nonmatching := ensure_fish_individual_fields(fish_catalog[5].duplicate(true))
	nonmatching["habitat"] = "lake"
	aquarium = [parent_a, nonmatching, parent_b]
	breeding_parent_a_index = 0
	breeding_parent_b_index = 1
	var fallback_pair := breeding_pair_indices()
	if fallback_pair != [0, 2]:
		failures.append("breeding selection should fall back to first compatible pair")
	breeding_parent_b_index = 2
	if breeding_selection_label().find("A1") < 0 or breeding_selection_label().find("B3") < 0:
		failures.append("breeding selection label should expose explicit parent slots")
	var preview := breeding_preview_child()
	if preview.is_empty():
		failures.append("breeding flow should preview a compatible offspring")
	else:
		if String(preview.get("body_group", "")) != "carp_like":
			failures.append("breeding preview should preserve parent body_group")
		if not preview.has("genes") or Dictionary(preview.get("genes", {})).is_empty():
			failures.append("breeding preview should carry recombinable genes")
	var lines := aquarium_breeding_summary_lines()
	for line in lines:
		if not text_fits_width(String(line), 636.0, 12):
			failures.append("breeding summary text should fit aquarium strip")
	var before_count := aquarium.size()
	breed_first_compatible_pair()
	if aquarium.size() != before_count + 1:
		failures.append("B breeding action should add one offspring to aquarium")
	else:
		var child: Dictionary = aquarium[aquarium.size() - 1]
		if String(child.get("breeding_state", "")) != "offspring":
			failures.append("created child should be marked as offspring")
		for key in ["individual_id", "species_id", "genes", "parents", "generation", "body_group"]:
			if not child.has(key):
				failures.append("offspring missing field: %s" % key)
		if Array(child.get("parents", [])).size() != 2:
			failures.append("offspring should remember two parent ids")
		if latest_offspring_index() < 0:
			failures.append("breeding flow should track latest offspring for decision actions")
		if offspring_sell_value(child) <= 0:
			failures.append("offspring sell value should be positive")
	var hint_text := breeding_hint_text()
	if hint_text.find("광택") < 0 or hint_text.find("변이") < 0:
		failures.append("breeding UI should expose shine and mutation hints")
	var gold_before := gold
	var count_before_sale := aquarium.size()
	sell_latest_offspring()
	if aquarium.size() != count_before_sale - 1 or gold <= gold_before:
		failures.append("O offspring sale should remove latest offspring and add gold")
	save_game()
	if failures.is_empty() and not load_game():
		failures.append("breeding flow should reload saved offspring")
	if failures.is_empty() and aquarium.size() != before_count:
		failures.append("saved breeding offspring sale decision should persist after load")
	if failures.is_empty():
		print("BREEDING_FLOW_SMOKE_OK")
		get_tree().quit(0)
	else:
		push_error("BREEDING_FLOW_SMOKE_FAILED: %s" % "; ".join(failures))
		get_tree().quit(1)


func _run_region_fish_catalog_smoke() -> void:
	var failures := []
	var catalogs := DataDBScript.get_all_region_fish_catalogs()
	if catalogs.size() != DataDBScript.REGION_KEYS.size():
		failures.append("all planned region fish catalogs should load")
	var total_species := 0
	var seen_species := {}
	for region_key in DataDBScript.REGION_KEYS:
		var catalog: Dictionary = catalogs.get(region_key, {})
		var species: Array = catalog.get("species", [])
		if catalog.is_empty():
			failures.append("region catalog missing: %s" % region_key)
			continue
		if String(catalog.get("region_key", "")) != region_key:
			failures.append("region catalog should identify itself: %s" % region_key)
		if species.size() < 5:
			failures.append("region catalog should contain at least five species: %s" % region_key)
		total_species += species.size()
		for fish_data in species:
			if not fish_data is Dictionary:
				failures.append("region species entry should be a dictionary: %s" % region_key)
				continue
			var fish: Dictionary = fish_data
			for field in ["species_id", "name", "habitats", "baits", "rarity", "value", "appeal", "color", "speed", "difficulty", "pattern", "depth_min", "depth_max", "body_group", "genes", "asset_key", "fight_asset_key"]:
				if not fish.has(field):
					failures.append("%s species missing field: %s" % [region_key, field])
			var species_id := String(fish.get("species_id", ""))
			if species_id.is_empty():
				failures.append("%s species should have a species_id" % region_key)
			elif seen_species.has(species_id):
				failures.append("species_id should be unique across regions: %s" % species_id)
			else:
				seen_species[species_id] = true
			if float(fish.get("depth_min", 0.0)) >= float(fish.get("depth_max", 0.0)):
				failures.append("%s depth range should be ordered" % species_id)
			var genes: Dictionary = fish.get("genes", {})
			for gene_key in ["body_color", "pattern", "tail_type", "fin_type", "shine"]:
				if not genes.has(gene_key):
					failures.append("%s missing gene key: %s" % [species_id, gene_key])
			for asset_field in ["asset_key", "fight_asset_key"]:
				var asset_key := String(fish.get(asset_field, ""))
				var asset: Dictionary = asset_db.get_asset(asset_key)
				if asset.is_empty():
					failures.append("%s should load asset %s" % [species_id, asset_key])
					continue
				if String(asset.get("species_id", "")) != species_id:
					failures.append("%s asset metadata should point back to species" % asset_key)
				var contexts: Array = asset.get("contexts", [])
				if not contexts.has("region_expansion"):
					failures.append("%s should carry region_expansion context" % asset_key)
				if asset_field == "fight_asset_key" and not contexts.has("fight_visibility"):
					failures.append("%s should carry fight_visibility context" % asset_key)
	if total_species < 15:
		failures.append("regional expansion should expose at least fifteen species")
	if failures.is_empty():
		print("REGION_FISH_CATALOG_SMOKE_OK")
		get_tree().quit(0)
	else:
		push_error("REGION_FISH_CATALOG_SMOKE_FAILED: %s" % "; ".join(failures))
		get_tree().quit(1)


func _run_region_map_runtime_smoke() -> void:
	var failures := []
	var source_data: Dictionary = world_tilemap.get_map_data() if world_tilemap != null and world_tilemap.has_method("get_map_data") else {}
	var source_width := int(source_data.get("width", 72))
	var source_height := int(source_data.get("height", 29))
	var source_expansion: Dictionary = source_data.get("region_expansion", {})
	var source_is_production_size := int(source_expansion.get("area_multiplier", 1)) >= 4 or source_width >= 512 or source_height >= 288
	var region_maps := DataDBScript.get_all_region_maps()
	if region_maps.size() != DataDBScript.REGION_KEYS.size():
		failures.append("all planned region maps should load")
	for region_key in DataDBScript.REGION_KEYS:
		var data: Dictionary = region_maps.get(region_key, {})
		if data.is_empty():
			failures.append("region map missing: %s" % region_key)
			continue
		if String(data.get("region_key", "")) != region_key:
			failures.append("region map should identify itself: %s" % region_key)
		var expansion: Dictionary = data.get("region_expansion", {})
		if int(expansion.get("area_multiplier", 0)) != 4:
			failures.append("%s should declare area_multiplier 4" % region_key)
		var expected_width := source_width if source_is_production_size else source_width * 2
		var expected_height := source_height if source_is_production_size else source_height * 2
		if int(data.get("width", 0)) != expected_width or int(data.get("height", 0)) != expected_height:
			failures.append("%s should match production 4x map size %dx%d" % [region_key, expected_width, expected_height])
		if Array(expansion.get("candidate_species", [])).size() < 5:
			failures.append("%s should include at least five candidate species" % region_key)
		var layers: Array = data.get("layers", [])
		if layers.size() < 4:
			failures.append("%s should include production tile layers" % region_key)
		for layer_data in layers:
			if not layer_data is Dictionary:
				failures.append("%s layer should be a dictionary" % region_key)
				continue
			var cells: Array = layer_data.get("cells", [])
			if cells.size() != int(data.get("height", 0)):
				failures.append("%s layer height mismatch: %s" % [region_key, String(layer_data.get("name", ""))])
				continue
			if not cells.is_empty() and cells[0] is Array and Array(cells[0]).size() != int(data.get("width", 0)):
				failures.append("%s layer width mismatch: %s" % [region_key, String(layer_data.get("name", ""))])
		var texture_path := String(data.get("tileset", ""))
		if texture_path.is_empty() or not FileAccess.file_exists(texture_path):
			failures.append("%s tileset should exist" % region_key)
		var renderer := WorldTileMapRendererScript.new()
		add_child(renderer)
		if not renderer.setup_for_path(DataDBScript.get_region_map_path(region_key)):
			failures.append("%s should setup in WorldTileMapRenderer" % region_key)
		else:
			var stats: Dictionary = renderer.stats()
			if int(stats.get("painted_cells", 0)) < int(data.get("width", 0)) * int(data.get("height", 0)):
				failures.append("%s should paint at least one full layer" % region_key)
			if int(stats.get("layers", 0)) < 4:
				failures.append("%s renderer should expose all regional layers" % region_key)
		renderer.queue_free()
	if failures.is_empty():
		print("REGION_MAP_RUNTIME_SMOKE_OK")
		get_tree().quit(0)
	else:
		push_error("REGION_MAP_RUNTIME_SMOKE_FAILED: %s" % "; ".join(failures))
		get_tree().quit(1)


func _run_region_switch_smoke() -> void:
	var failures := []
	main_menu_visible = false
	view_mode = ViewMode.FISHERY
	phase = FishingPhase.NONE
	var base_count := base_fish_catalog.size()
	for region_key in DataDBScript.REGION_KEYS:
		if not apply_region(region_key):
			failures.append("region should apply: %s" % region_key)
			continue
		if active_region_key != region_key:
			failures.append("active region key should update: %s" % region_key)
		if current_world_size.x <= WORLD_SIZE.x or current_world_size.y <= WORLD_SIZE.y:
			failures.append("%s world bounds should grow beyond base map" % region_key)
		if fishing_spots.size() < 4:
			failures.append("%s should expose playable fishing spots" % region_key)
		if fish_catalog.size() < 5 or fish_catalog.size() == base_count:
			failures.append("%s should swap to regional fish catalog" % region_key)
		if world_tilemap == null or not bool(world_tilemap.call("is_ready")):
			failures.append("%s tilemap should stay ready after switching" % region_key)
		if world_tilemap != null and world_tilemap.has_method("stats"):
			var stats: Dictionary = world_tilemap.call("stats")
			if int(stats.get("painted_cells", 0)) < 144 * 58:
				failures.append("%s tilemap should paint regional cells" % region_key)
		var spot: Dictionary = fishing_spots[0] if not fishing_spots.is_empty() else {}
		if not spot.is_empty():
			var bait_key := String(fish_catalog[0].get("baits", ["worm"])[0])
			var depth_profile: Dictionary = spot.get("depth_profile", {})
			var bottom_depth := float(depth_profile.get("mid", 3.0))
			var catch_fish := create_catch(spot, bait_key, bottom_depth, bottom_depth, 48.0)
			if catch_fish.is_empty():
				failures.append("%s regional fish should be catchable at generated spots" % region_key)
			elif not String(catch_fish.get("species_id", "")).begins_with(region_key):
				failures.append("%s catch should use regional species, got %s" % [region_key, String(catch_fish.get("species_id", ""))])
		if not idle_fishery_action_line_text().contains("5") and not status_text.contains(active_region_label(region_key)):
			failures.append("%s UI should expose region switching context" % region_key)
	if not apply_region("base"):
		failures.append("base region should restore")
	elif active_region_key != "base" or fish_catalog.size() != base_count:
		failures.append("base region should restore base fish catalog")
	if failures.is_empty():
		print("REGION_SWITCH_SMOKE_OK")
		get_tree().quit(0)
	else:
		push_error("REGION_SWITCH_SMOKE_FAILED: %s" % "; ".join(failures))
		get_tree().quit(1)


func _run_region_save_smoke() -> void:
	var failures := []
	main_menu_visible = false
	view_mode = ViewMode.FISHERY
	phase = FishingPhase.NONE
	if not apply_region("polar"):
		failures.append("polar region should apply before save")
	var saved_spot_count := fishing_spots.size()
	var saved_fish_count := fish_catalog.size()
	save_game()
	var raw_file := FileAccess.open(save_path, FileAccess.READ)
	if raw_file == null:
		failures.append("region save smoke should write save payload")
	else:
		var payload = JSON.parse_string(raw_file.get_as_text())
		if not payload is Dictionary:
			failures.append("region save payload should be a dictionary")
		elif String(payload.get("active_region_key", "")) != "polar":
			failures.append("save payload should store active_region_key")
	if failures.is_empty() and not apply_region("base"):
		failures.append("base should apply before load")
	if failures.is_empty() and not load_game():
		failures.append("region save smoke should load saved payload")
	if failures.is_empty():
		if active_region_key != "polar":
			failures.append("load should restore active region")
		if current_world_size.x <= WORLD_SIZE.x or current_world_size.y <= WORLD_SIZE.y:
			failures.append("load should restore regional world size")
		if fishing_spots.size() != saved_spot_count or fish_catalog.size() != saved_fish_count:
			failures.append("load should restore regional spots and catalog")
		if world_tilemap == null or not bool(world_tilemap.call("is_ready")):
			failures.append("load should leave regional tilemap ready")
	if failures.is_empty():
		print("REGION_SAVE_SMOKE_OK")
		get_tree().quit(0)
	else:
		push_error("REGION_SAVE_SMOKE_FAILED: %s" % "; ".join(failures))
		get_tree().quit(1)


func _run_region_collection_smoke() -> void:
	var failures := []
	main_menu_visible = false
	view_mode = ViewMode.COLLECTION
	phase = FishingPhase.NONE
	apply_region("equatorial")
	var equatorial_name := String(fish_catalog[0].get("name", ""))
	discovered = [equatorial_name]
	store_current_region_discovery()
	apply_region("polar")
	if collection_header_title() != "극지방 도감" or not collection_header_subtitle().contains("5 지역 전환"):
		failures.append("collection header should expose active region and switch control")
	if not text_fits_width(collection_header_title(), 410.0, 24) or not text_fits_width(collection_header_subtitle(), 410.0, 13):
		failures.append("regional collection header should fit narrow collection page")
	if discovered.has(equatorial_name):
		failures.append("regional discovery should not leak into another region")
	var polar_name := String(fish_catalog[0].get("name", ""))
	discovered = [polar_name]
	store_current_region_discovery()
	if not collection_text().contains(polar_name):
		failures.append("collection should show current regional discovery")
	apply_region("equatorial")
	if not discovered.has(equatorial_name):
		failures.append("returning to a region should restore its discoveries")
	if discovered.has(polar_name):
		failures.append("returning to a region should not include other region discoveries")
	save_game()
	apply_region("base")
	if failures.is_empty() and not load_game():
		failures.append("region collection smoke should reload saved payload")
	if failures.is_empty():
		if active_region_key != "equatorial":
			failures.append("load should restore collection region")
		if not discovered.has(equatorial_name):
			failures.append("load should restore active region discoveries")
		if not discovered_by_region.has("polar") or not Array(discovered_by_region.get("polar", [])).has(polar_name):
			failures.append("load should preserve inactive region discoveries")
	if failures.is_empty():
		print("REGION_COLLECTION_SMOKE_OK")
		get_tree().quit(0)
	else:
		push_error("REGION_COLLECTION_SMOKE_FAILED: %s" % "; ".join(failures))
		get_tree().quit(1)


func _run_region_visual_snapshot_smoke() -> void:
	set_process(false)
	var failures := []
	var snapshot_dir := _user_arg_value("--snapshot-dir")
	if snapshot_dir == "":
		snapshot_dir = "user://region_visual_snapshots"
	var absolute_dir := ProjectSettings.globalize_path(snapshot_dir)
	DirAccess.make_dir_recursive_absolute(absolute_dir)
	main_menu_visible = false
	view_mode = ViewMode.FISHERY
	phase = FishingPhase.NONE
	var can_snapshot := not String(DisplayServer.get_name()).to_lower().contains("headless")
	for region_key in DataDBScript.REGION_KEYS:
		if not load_map_selection(region_key):
			failures.append("region visual should load map selection: %s" % region_key)
			continue
		var map_data: Dictionary = world_tilemap.call("get_map_data") if world_tilemap != null and world_tilemap.has_method("get_map_data") else {}
		if int(map_data.get("width", 0)) < 288 or int(map_data.get("height", 0)) < 116:
			failures.append("%s visual map should use 4x-area regional dimensions" % region_key)
		if fishing_spots.is_empty():
			failures.append("%s visual map should have camera anchor spots" % region_key)
			continue
		player_pos = Vector2(fishing_spots[0].get("pos", player_pos))
		camera_pos = Vector2(player_pos.x - 1280.0 * 0.42, player_pos.y - 720.0 * 0.52).clamp(Vector2.ZERO, current_world_size - Vector2(1280, 720))
		_update_world_tilemap_visibility()
		if world_tilemap == null or not world_tilemap.visible:
			failures.append("%s world tilemap should be visible for region visual review" % region_key)
		if world_props != null and world_props.has_method("is_ready") and bool(world_props.call("is_ready")) and not world_props.visible:
			failures.append("%s props should be visible for region visual review" % region_key)
		if not text_fits_width("%s 지역 · 5키로 지역 전환" % active_region_label(region_key), 410.0, 13):
			failures.append("%s region status text should fit map HUD" % region_key)
		if can_snapshot:
			_update_ui()
			_update_asset_sprites()
			await save_visual_snapshot(absolute_dir, "region_%s_map.png" % region_key)
			if not FileAccess.file_exists(absolute_dir.path_join("region_%s_map.png" % region_key)):
				failures.append("missing region visual snapshot: %s" % region_key)
			var old_width_px := float(int(map_data.get("width", 0)) / 2) * float(map_data.get("tile_size", 32))
			var old_height_px := float(int(map_data.get("height", 0)) / 2) * float(map_data.get("tile_size", 32))
			player_pos = Vector2(minf(current_world_size.x - 260.0, old_width_px + 960.0), minf(current_world_size.y - 220.0, old_height_px + 760.0))
			camera_pos = Vector2(player_pos.x - 1280.0 * 0.42, player_pos.y - 720.0 * 0.52).clamp(Vector2.ZERO, current_world_size - Vector2(1280, 720))
			_update_ui()
			_update_asset_sprites()
			await save_visual_snapshot(absolute_dir, "region_%s_expanded.png" % region_key)
			if not FileAccess.file_exists(absolute_dir.path_join("region_%s_expanded.png" % region_key)):
				failures.append("missing expanded region visual snapshot: %s" % region_key)
	if failures.is_empty():
		print("REGION_VISUAL_SNAPSHOT_SMOKE_OK%s" % (" %s" % absolute_dir if can_snapshot else ""))
		get_tree().quit(0)
	else:
		push_error("REGION_VISUAL_SNAPSHOT_SMOKE_FAILED: %s" % "; ".join(failures))
		get_tree().quit(1)


func _run_region_aquarium_loop_smoke() -> void:
	var failures := []
	main_menu_visible = false
	view_mode = ViewMode.FISHERY
	phase = FishingPhase.NONE
	tank_limit = max(tank_limit, 8)
	for region_key in DataDBScript.REGION_KEYS:
		if not apply_region(region_key):
			failures.append("region aquarium loop should apply: %s" % region_key)
			continue
		var spot: Dictionary = fishing_spots[0] if not fishing_spots.is_empty() else {}
		if spot.is_empty():
			failures.append("%s should have a regional spot" % region_key)
			continue
		var bait_options: Array = fish_catalog[0].get("baits", ["worm"])
		var bait_key := String(bait_options[0] if not bait_options.is_empty() else "worm")
		selected_bait = bait_key if bait.has(bait_key) else "worm"
		bait[selected_bait] = int(bait.get(selected_bait, 0)) + 1
		var profile: Dictionary = spot.get("depth_profile", {})
		var bottom_depth := float(profile.get("mid", 3.0))
		var caught := create_catch(spot, selected_bait, bottom_depth, bottom_depth, 48.0)
		if caught.is_empty():
			failures.append("%s should create a regional catch" % region_key)
			continue
		current_fishing = {
			"spot": spot,
			"fish": caught,
			"bottom_depth": bottom_depth,
			"bait_depth": bottom_depth,
			"fish_depth": bottom_depth,
			"fish_side": 0.0,
			"tension": 52.0,
			"distance": 2.0,
			"stamina": 0.0,
			"line_out": 30.0,
			"line_capacity": 180.0,
			"cast_distance": 48.0,
			"fight_duration": 4.0,
			"max_tension": 72.0,
			"min_tension": 42.0,
			"risk_cue_time": 0.0,
			"slack": 0.0,
			"strike_window": 0.0,
			"perfect_hits": 0,
			"strike_attempts": 0,
		}
		active_session = {
			"source": "region_aquarium_loop_smoke",
			"fish_id": String(caught.get("name", "")),
			"fish_pattern": String(caught.get("pattern", "")),
			"hookset_quality": "solid",
			"hookset_window_remaining": 0.55,
		}
		phase = FishingPhase.FIGHT
		var before_bag := bag.size()
		finish_fishing()
		if bag.size() != before_bag + 1:
			failures.append("%s regional catch should enter bag" % region_key)
			continue
		var bag_fish: Dictionary = bag[bag.size() - 1]
		if not String(bag_fish.get("species_id", "")).begins_with(region_key):
			failures.append("%s bag fish should keep regional species id" % region_key)
		var before_aquarium := aquarium.size()
		exhibit_first_bag_fish()
		if aquarium.size() != before_aquarium + 1:
			failures.append("%s regional fish should exhibit into aquarium" % region_key)
			continue
		var exhibited: Dictionary = aquarium[aquarium.size() - 1]
		if not String(exhibited.get("species_id", "")).begins_with(region_key):
			failures.append("%s exhibited fish should keep regional species id" % region_key)
		if not aquarium_list_text().contains(String(exhibited.get("name", ""))):
			failures.append("%s aquarium list should show regional fish" % region_key)
		if income_per_second() <= 0.0:
			failures.append("%s regional exhibit should contribute income" % region_key)
		save_game()
		if not load_game():
			failures.append("%s regional exhibit should reload" % region_key)
		elif aquarium.is_empty() or not String(aquarium[aquarium.size() - 1].get("species_id", "")).begins_with(region_key):
			failures.append("%s loaded aquarium should preserve regional exhibit" % region_key)
	if failures.is_empty():
		print("REGION_AQUARIUM_LOOP_SMOKE_OK")
		get_tree().quit(0)
	else:
		push_error("REGION_AQUARIUM_LOOP_SMOKE_FAILED: %s" % "; ".join(failures))
		get_tree().quit(1)


func _run_tilemap_smoke() -> void:
	var failures := []
	main_menu_visible = false
	view_mode = ViewMode.FISHERY
	phase = FishingPhase.NONE
	player_pos = Vector2(260, 420)
	camera_pos = Vector2.ZERO
	if world_tilemap == null:
		failures.append("world tilemap node missing")
	elif not world_tilemap.has_method("is_ready") or not bool(world_tilemap.call("is_ready")):
		failures.append("world tilemap should build from PNG tileset and JSON map")
	else:
		var stats: Dictionary = world_tilemap.call("stats")
		if int(stats.get("layers", 0)) < 2:
			failures.append("world tilemap should have ground and details layers")
		if int(stats.get("painted_cells", 0)) < 1000:
			failures.append("world tilemap should paint the overworld from tile data")
		var data: Dictionary = world_tilemap.call("get_map_data") if world_tilemap.has_method("get_map_data") else {}
		if String(data.get("name", "")) != "basemap_mid_lake_v01":
			failures.append("world tilemap should inspect the promoted basemap")
		if String(data.get("tileset", "")) != "res://assets/tilesets/basemap_raw_atlas_v12_16px.png":
			failures.append("world tilemap should use the current image-generated basemap atlas")
		var layer_names := []
		for layer in data.get("layers", []):
			if layer is Dictionary:
				layer_names.append(String(layer.get("name", "")))
		for required_layer in ["ground", "water_base", "shore_detail_overlay", "water_life_overlay"]:
			if not layer_names.has(required_layer):
				failures.append("world tilemap should include basemap layer: %s" % required_layer)
	if world_props == null:
		failures.append("world prop renderer missing")
	elif not world_props.has_method("is_ready") or not bool(world_props.call("is_ready")):
		failures.append("world props should build from PNG prop atlas and placement JSON")
	else:
		var prop_stats: Dictionary = world_props.call("stats")
		if int(prop_stats.get("props", 0)) < 10:
			failures.append("world prop layer should place production prop sprites")
	if world_water_overlays == null:
		failures.append("world water overlay renderer missing")
	elif world_water_overlays.has_method("stats"):
		var overlay_stats: Dictionary = world_water_overlays.call("stats")
		if int(overlay_stats.get("overlays", 0)) > 0 and int(overlay_stats.get("atlases", 0)) <= 0:
			failures.append("world water overlay layer should load an atlas when overlay sprites are placed")
	_update_world_tilemap_visibility()
	if world_tilemap == null or not world_tilemap.visible:
		failures.append("world tilemap should be visible on idle map screen")
	if world_props == null or not world_props.visible:
		failures.append("world prop sprites should be visible on idle map screen")
	phase = FishingPhase.AIMING
	_update_world_tilemap_visibility()
	if world_tilemap != null and world_tilemap.visible:
		failures.append("world tilemap should hide in first-person fishing")
	if world_props != null and world_props.visible:
		failures.append("world prop sprites should hide in first-person fishing")
	if world_water_overlays != null and world_water_overlays.visible:
		failures.append("world water overlays should hide in first-person fishing")
	if failures.is_empty():
		print("TILEMAP_SMOKE_OK")
		get_tree().quit(0)
	else:
		push_error("TILEMAP_SMOKE_FAILED: %s" % "; ".join(failures))
		get_tree().quit(1)


func _run_tilemap_region_snapshot_smoke() -> void:
	set_process(false)
	var failures := []
	var snapshot_dir := _user_arg_value("--snapshot-dir")
	if snapshot_dir == "":
		snapshot_dir = "user://tilemap_region_snapshots"
	var absolute_dir := ProjectSettings.globalize_path(snapshot_dir)
	DirAccess.make_dir_recursive_absolute(absolute_dir)
	main_menu_visible = false
	view_mode = ViewMode.FISHERY
	phase = FishingPhase.NONE
	if world_tilemap == null:
		failures.append("world tilemap node missing for region snapshots")
	elif not world_tilemap.has_method("is_ready") or not bool(world_tilemap.call("is_ready")):
		failures.append("world tilemap should be ready for region snapshots")
	else:
		var stats: Dictionary = world_tilemap.call("stats")
		var data: Dictionary = world_tilemap.call("get_map_data")
		if String(data.get("name", "")) != "basemap_mid_lake_v01":
			failures.append("region snapshot smoke should inspect promoted basemap")
		if String(data.get("tileset", "")) != "res://assets/tilesets/basemap_raw_atlas_v12_16px.png":
			failures.append("region snapshot should render the current image-generated basemap atlas")
		var water_count := 0
		var shore_detail_count := 0
		var water_life_count := 0
		for layer in data.get("layers", []):
			if layer is Dictionary and String(layer.get("name", "")) == "water_base":
				for row in layer.get("cells", []):
					if row is Array:
						for tile in row:
							if int(tile) >= 0:
								water_count += 1
			if layer is Dictionary and String(layer.get("name", "")) == "shore_detail_overlay":
				for row in layer.get("cells", []):
					if row is Array:
						for tile in row:
							if int(tile) >= 0:
								shore_detail_count += 1
			if layer is Dictionary and String(layer.get("name", "")) == "water_life_overlay":
				for row in layer.get("cells", []):
					if row is Array:
						for tile in row:
							if int(tile) >= 0:
								water_life_count += 1
		if water_count < 500:
			failures.append("basemap should render enough water_base cells")
		if shore_detail_count < 10:
			failures.append("basemap should render visual shore detail overlay")
		if water_life_count < 10:
			failures.append("basemap should render visible water-life overlay")
	var can_snapshot := not String(DisplayServer.get_name()).to_lower().contains("headless")
	var frames := [
		{"name": "02_basemap_full.png", "camera": Vector2(0, 0), "player": Vector2(136, 552)},
		{"name": "02_basemap_lake.png", "camera": Vector2(280, 120), "player": Vector2(488, 392)},
		{"name": "02_basemap_pond.png", "camera": Vector2(560, 260), "player": Vector2(920, 472)},
		{"name": "02_basemap_spawn_path.png", "camera": Vector2(0, 360), "player": Vector2(136, 552)},
	]
	if can_snapshot:
		for frame in frames:
			camera_pos = frame["camera"]
			player_pos = frame["player"]
			_update_asset_sprites()
			_update_ui()
			await save_visual_snapshot(absolute_dir, String(frame["name"]))
			if not FileAccess.file_exists(absolute_dir.path_join(String(frame["name"]))):
				failures.append("missing tilemap region snapshot: %s" % String(frame["name"]))
	if failures.is_empty():
		print("TILEMAP_REGION_SNAPSHOT_SMOKE_OK%s" % (" %s" % absolute_dir if can_snapshot else ""))
		get_tree().quit(0)
	else:
		push_error("TILEMAP_REGION_SNAPSHOT_SMOKE_FAILED: %s" % "; ".join(failures))
		get_tree().quit(1)


func _run_walkability_rule_smoke() -> void:
	set_process(false)
	var failures := []
	main_menu_visible = false
	view_mode = ViewMode.FISHERY
	phase = FishingPhase.NONE
	load_map_selection("base")
	await get_tree().process_frame
	if current_region_map == null or not current_region_map.is_ready():
		failures.append("current RegionMap should be ready for walkability rules")
	else:
		var stats: Dictionary = current_region_map.collision_stats() if current_region_map.has_method("collision_stats") else {}
		if int(stats.get("water_cells", 0)) < 500:
			failures.append("walkability should index basemap water_base cells")
		if int(stats.get("solid_props", 0)) < 10:
			failures.append("walkability should index collision.solid_props")
		var data: Dictionary = current_region_map.map_data
		var tile_size := int(data.get("tile_size", 32))
		var spawn_cell := _spawn_cell_for_smoke(data)
		var spawn_pos := _tile_center(spawn_cell, tile_size)
		if not current_region_map.is_walkable(spawn_pos):
			failures.append("basemap spawn tile should be walkable")
		var water_cell := _first_layer_cell_with_any(data, "water_base", _water_tile_ids_for_smoke(data))
		if water_cell == Vector2i(-1, -1) or not current_region_map.is_water(_tile_center(water_cell, tile_size)):
			failures.append("water_base cell should be detected as water")
		elif current_region_map.is_walkable(_tile_center(water_cell, tile_size)):
			failures.append("water_base cell should block walking")
		var solid_cell := _first_solid_prop_cell(data)
		if solid_cell == Vector2i(-1, -1):
			failures.append("collision.solid_props should contain tile coordinates")
		elif current_region_map.is_walkable(_tile_center(solid_cell, tile_size)):
			failures.append("solid prop tile should block walking")
		for edge in data.get("fishing_edges", []):
			if not edge is Dictionary:
				continue
			var candidate := _fishing_edge_candidate_for_smoke(data, edge, current_region_map, tile_size)
			if candidate.is_empty():
				failures.append("fishing edge should expose a walkable bank tile: %s" % String(edge.get("id", "")))
	if failures.is_empty():
		print("WALKABILITY_RULE_SMOKE_OK")
		get_tree().quit(0)
	else:
		push_error("WALKABILITY_RULE_SMOKE_FAILED: %s" % "; ".join(failures))
		get_tree().quit(1)


func _run_fishing_hotspot_smoke() -> void:
	set_process(false)
	var failures := []
	main_menu_visible = false
	view_mode = ViewMode.FISHERY
	phase = FishingPhase.NONE
	load_map_selection("base")
	await get_tree().process_frame
	if current_region_map == null or not current_region_map.is_ready():
		failures.append("current RegionMap should be ready for fishing hotspot checks")
	else:
		var data: Dictionary = current_region_map.map_data
		var tile_size := int(data.get("tile_size", 32))
		var fishing_edge_count := 0
		for edge in data.get("fishing_edges", []):
			if not edge is Dictionary:
				continue
			fishing_edge_count += 1
			var candidate := _fishing_edge_candidate_for_smoke(data, edge, current_region_map, tile_size)
			if candidate.is_empty():
				failures.append("fishing edge has no standable adjacent water: %s" % String(edge.get("id", "")))
				continue
			var player_world: Vector2 = candidate["player_world"]
			var facing: Vector2 = candidate["facing"]
			var context: Dictionary = current_region_map.get_fishing_context(player_world, facing, current_time_band)
			if context.is_empty():
				failures.append("FishingDetector returns no context at fishing edge: %s tile=%s" % [String(edge.get("id", "")), String(candidate["player_tile"])])
			elif not Rect2i(candidate["zone_rect"]).has_point(context.get("tile_pos", Vector2i(-1, -1))):
				failures.append("FishingDetector picked water outside edge zone: %s tile=%s" % [String(edge.get("id", "")), String(context.get("tile_pos", Vector2i(-1, -1)))])
		if fishing_edge_count <= 0:
			failures.append("map should declare at least one fishing edge")
	if failures.is_empty():
		print("FISHING_HOTSPOT_SMOKE_OK")
		get_tree().quit(0)
	else:
		push_error("FISHING_HOTSPOT_SMOKE_FAILED: %s" % "; ".join(failures))
		get_tree().quit(1)


func _fishing_candidate_for_zone(data: Dictionary, zone: Dictionary, region_map: RegionMap, tile_size: int) -> Dictionary:
	var rect := Rect2i(int(zone.get("x", 0)), int(zone.get("y", 0)), int(zone.get("w", 0)), int(zone.get("h", 0)))
	var search := rect.grow(1)
	search.position.x = maxi(0, search.position.x)
	search.position.y = maxi(0, search.position.y)
	search.size.x = mini(int(data.get("width", 0)) - search.position.x, search.size.x)
	search.size.y = mini(int(data.get("height", 0)) - search.position.y, search.size.y)
	var dirs: Array[Vector2i] = [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]
	for y in range(search.position.y, search.end.y):
		for x in range(search.position.x, search.end.x):
			var tile := Vector2i(x, y)
			var player_world := _tile_center(tile, tile_size)
			if not region_map.is_walkable(player_world):
				continue
			for dir in dirs:
				var water_tile: Vector2i = tile + dir
				if not rect.has_point(water_tile):
					continue
				var water_world := _tile_center(water_tile, tile_size)
				if region_map.is_water(water_world):
					return {
						"player_tile": tile,
						"player_world": player_world,
						"water_tile": water_tile,
						"facing": (water_world - player_world).normalized(),
					}
	return {}


func _zone_contains_prop_token_for_smoke(rect: Rect2i, props: Array, token: String) -> bool:
	for item in props:
		if not item is Dictionary:
			continue
		var haystack := "%s %s" % [String(item.get("kind", "")), String(item.get("label", ""))]
		if not haystack.to_lower().contains(token):
			continue
		var pos: Array = item.get("position", [])
		if pos.size() >= 2 and rect.has_point(Vector2i(floori(float(pos[0]) / 32.0), floori((float(pos[1]) - 1.0) / 32.0))):
			return true
		var tile := Vector2i(int(item.get("x", -1)), int(item.get("y", -1)))
		if tile.x >= 0 and rect.has_point(tile):
			return true
	return false


func _tile_center(cell: Vector2i, tile_size: int) -> Vector2:
	return Vector2(float(cell.x * tile_size) + float(tile_size) * 0.5, float(cell.y * tile_size) + float(tile_size) * 0.5)


func _collision_ids(data: Dictionary, key: String) -> Dictionary:
	var result := {}
	for value in data.get("collision", {}).get(key, []):
		result[int(value)] = true
	return result


func _water_tile_ids_for_smoke(data: Dictionary) -> Dictionary:
	var result := _collision_ids(data, "water_tiles")
	if not result.is_empty():
		return result
	var tile_index: Dictionary = data.get("tile_index", {})
	for name in ["water_a", "water_b", "deep_water_a", "deep_water_b", "shallow_water_base", "deep_water_base"]:
		if tile_index.has(name):
			result[int(tile_index[name])] = true
	return result


func _spawn_cell_for_smoke(data: Dictionary) -> Vector2i:
	var tile_size := int(data.get("tile_size", 32))
	var spawn = data.get("spawn", [136.0, 552.0])
	if spawn is Dictionary:
		return Vector2i(int(spawn.get("x", 0)), int(spawn.get("y", 0)))
	if spawn is Array and Array(spawn).size() >= 2:
		return Vector2i(floori(float(spawn[0]) / float(tile_size)), floori(float(spawn[1]) / float(tile_size)))
	return Vector2i(0, 0)


func _water_zone_rect_for_smoke(data: Dictionary, zone_id: String) -> Rect2i:
	for zone in data.get("water_zones", []):
		if not zone is Dictionary or String(zone.get("id", "")) != zone_id:
			continue
		var bounds: Dictionary = zone.get("bounds_tiles", {})
		return Rect2i(
			int(bounds.get("x", 0)),
			int(bounds.get("y", 0)),
			int(bounds.get("w", 0)),
			int(bounds.get("h", 0))
		)
	return Rect2i()


func _fishing_edge_candidate_for_smoke(data: Dictionary, edge: Dictionary, region_map: RegionMap, tile_size: int) -> Dictionary:
	var zone_rect := _water_zone_rect_for_smoke(data, String(edge.get("zone_id", "")))
	if zone_rect.size.x <= 0 or zone_rect.size.y <= 0:
		return {}
	var dirs: Array[Vector2i] = [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]
	for raw_tile in edge.get("tiles", []):
		if not raw_tile is Array or Array(raw_tile).size() < 2:
			continue
		var player_tile := Vector2i(int(raw_tile[0]), int(raw_tile[1]))
		var player_world := _tile_center(player_tile, tile_size)
		if not region_map.is_walkable(player_world):
			continue
		for dir in dirs:
			var water_tile := player_tile + dir
			if not zone_rect.has_point(water_tile):
				continue
			if region_map.is_water(_tile_center(water_tile, tile_size)):
				return {
					"player_tile": player_tile,
					"player_world": player_world,
					"facing": Vector2(dir),
					"zone_rect": zone_rect,
				}
	return {}


func _tile_ids_for_names(data: Dictionary, names: Array) -> Dictionary:
	var result := {}
	var tile_index: Dictionary = data.get("tile_index", {})
	for name in names:
		if tile_index.has(name):
			result[int(tile_index[name])] = true
	return result


func _first_layer_cell_with_any(data: Dictionary, layer_name: String, tile_ids: Dictionary) -> Vector2i:
	for layer in data.get("layers", []):
		if not layer is Dictionary or String(layer.get("name", "")) != layer_name:
			continue
		var cells: Array = layer.get("cells", [])
		for y in range(cells.size()):
			var row = cells[y]
			if not row is Array:
				continue
			for x in range(row.size()):
				if tile_ids.has(int(row[x])):
					return Vector2i(x, y)
	return Vector2i(-1, -1)


func _first_solid_prop_cell(data: Dictionary) -> Vector2i:
	for item in data.get("collision", {}).get("solid_props", []):
		if item is Dictionary:
			return Vector2i(int(item.get("x", -1)), int(item.get("y", -1)))
	return Vector2i(-1, -1)


func _hotspot_zone_cell(data: Dictionary, zone_id: String) -> Vector2i:
	for zone in data.get("hotspot_zones", []):
		if zone is Dictionary and String(zone.get("id", "")) == zone_id:
			return Vector2i(int(zone.get("x", 0)) + int(zone.get("w", 1)) / 2, int(zone.get("y", 0)) + int(zone.get("h", 1)) / 2)
	return Vector2i(-1, -1)


func _has_walkable_path(region_map: RegionMap, start: Vector2i, target: Vector2i, tile_size: int, max_steps: int) -> bool:
	var queue: Array[Vector2i] = [start]
	var visited := {_cell_key_for_smoke(start): true}
	var head := 0
	var dirs := [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]
	while head < queue.size() and visited.size() < max_steps:
		var current: Vector2i = queue[head]
		head += 1
		if current.distance_to(target) <= 4.0:
			return true
		for dir in dirs:
			var next_cell: Vector2i = current + dir
			var key := _cell_key_for_smoke(next_cell)
			if visited.has(key):
				continue
			if region_map.is_walkable(_tile_center(next_cell, tile_size)):
				visited[key] = true
				queue.append(next_cell)
	return false


func _cell_key_for_smoke(cell: Vector2i) -> String:
	return "%d,%d" % [cell.x, cell.y]


func _screen_asset_context_state() -> Dictionary:
	var fish: Dictionary = fish_catalog[3].duplicate(true)
	fish["habitat"] = "lake"
	fish["size"] = 30
	fish["dir"] = 1.0
	fish["asset_key"] = "fish_golden_carp_swim"
	return {
		"spot": fishing_spots[1],
		"fish": fish,
		"tension": 54.0,
		"distance": 32.0,
		"stamina": 44.0,
		"slack": 0.0,
		"line_out": 36.0,
		"line_capacity": 180.0,
		"cast_distance": 48.0,
		"bottom_depth": 3.4,
		"bait_depth": 1.6,
		"fish_depth": 1.8,
		"fish_side": 0.35,
		"burst_side": 0.0,
		"burst_timer": 0.0,
		"burst_cooldown": 1.0,
		"strike_window": 0.0,
		"impact": 0.0,
		"timer": 0.0,
		"wait": 2.0,
	}


func apply_fishing_phase_review_state(kind: String) -> void:
	main_menu_visible = false
	view_mode = ViewMode.FISHERY
	current_fishing = _screen_asset_context_state()
	current_fishing["spot"] = fishing_spots[1]
	current_fishing["bottom_depth"] = 3.8
	current_fishing["bait_depth"] = 1.7
	current_fishing["cast_distance"] = 48.0
	cast_power = 0.76
	cast_target_screen = get_viewport_rect().size * Vector2(0.52, 0.58)
	reeling = false
	mouse_reeling = false
	rod_lift_pressed = false
	reel_burst = 0.0
	match kind:
		"aiming":
			phase = FishingPhase.AIMING
			current_fishing["distance"] = 120.0
			current_fishing["fish_depth"] = 1.8
			current_fishing["fish_side"] = 0.0
		"waiting":
			phase = FishingPhase.WAITING
			current_fishing["distance"] = 120.0
			current_fishing["fish_depth"] = 1.8
			current_fishing["fish_side"] = 0.0
		"hook":
			phase = FishingPhase.HOOK
			current_fishing["hook_window"] = 1.0
			current_fishing["hook_timer"] = 0.36
			current_fishing["impact"] = 0.62
			current_fishing["fish_depth"] = 1.8
			current_fishing["fish_side"] = 0.0
		"fight_near":
			phase = FishingPhase.FIGHT
			current_fishing["tension"] = 62.0
			current_fishing["distance"] = 18.0
			current_fishing["stamina"] = 42.0
			current_fishing["slack"] = 0.0
			current_fishing["line_out"] = 38.0
			current_fishing["line_capacity"] = 180.0
			current_fishing["fish_depth"] = 1.2
			current_fishing["fish_side"] = 0.34
			current_fishing["impact"] = 0.16
			current_fishing["strike_window"] = 0.0
		"fight_deep":
			phase = FishingPhase.FIGHT
			current_fishing["tension"] = 78.0
			current_fishing["distance"] = 108.0
			current_fishing["stamina"] = 58.0
			current_fishing["slack"] = 0.0
			current_fishing["line_out"] = 82.0
			current_fishing["line_capacity"] = 180.0
			current_fishing["fish_depth"] = 3.5
			current_fishing["fish_side"] = -0.42
			current_fishing["impact"] = 0.24
			current_fishing["strike_window"] = 0.0
		"landing":
			phase = FishingPhase.LANDING
			current_fishing["distance"] = 2.2
			current_fishing["fish_depth"] = 0.8
			current_fishing["fish_side"] = 0.18
			current_fishing["tension"] = 48.0
			current_fishing["line_out"] = 14.0
			current_fishing["line_capacity"] = 180.0
		_:
			phase = FishingPhase.WAITING
	_update_asset_sprites()
	_update_ui()


func _run_visual_snapshot_smoke() -> void:
	set_process(false)
	var failures := []
	var snapshot_dir := _user_arg_value("--snapshot-dir")
	if snapshot_dir == "":
		snapshot_dir = "user://visual_snapshots"
	var absolute_dir := ProjectSettings.globalize_path(snapshot_dir)
	DirAccess.make_dir_recursive_absolute(absolute_dir)
	if String(DisplayServer.get_name()).to_lower().contains("headless"):
		print("VISUAL_SNAPSHOT_SMOKE_SKIPPED_HEADLESS %s" % absolute_dir)
		get_tree().quit(0)
		return

	main_menu_visible = true
	_update_asset_sprites()
	_update_ui()
	await save_visual_snapshot(absolute_dir, "01_main_menu.png")

	start_new_game()
	view_mode = ViewMode.FISHERY
	phase = FishingPhase.NONE
	_update_asset_sprites()
	_update_ui()
	await save_visual_snapshot(absolute_dir, "02_map.png")

	phase = FishingPhase.AIMING
	current_fishing = {
		"spot": fishing_spots[1],
		"fish": fish_catalog[1].duplicate(true),
		"bottom_depth": 3.2,
		"bait_depth": 1.4,
		"fish_depth": 1.8,
		"fish_side": 0.0,
	}
	cast_power = 0.74
	cast_target_screen = get_viewport_rect().size * Vector2(0.52, 0.58)
	_update_asset_sprites()
	_update_ui()
	await save_visual_snapshot(absolute_dir, "03_casting.png")

	phase = FishingPhase.HOOK
	current_fishing["hook_window"] = 1.0
	current_fishing["hook_timer"] = 0.42
	current_fishing["impact"] = 0.55
	_update_asset_sprites()
	_update_ui()
	await save_visual_snapshot(absolute_dir, "03_hookset.png")

	var fight_fish: Dictionary = fish_catalog[3].duplicate(true)
	fight_fish["habitat"] = "lake"
	fight_fish["size"] = 30
	fight_fish["dir"] = 1.0
	fight_fish["asset_key"] = "fish_golden_carp_swim"
	current_fishing = {
		"spot": fishing_spots[1],
		"fish": fight_fish,
		"tension": 68.0,
		"distance": 34.0,
		"stamina": 46.0,
		"slack": 0.0,
		"line_out": 42.0,
		"line_capacity": 180.0,
		"cast_distance": 48.0,
		"bottom_depth": 3.8,
		"bait_depth": 1.7,
		"fish_depth": 2.4,
		"fish_side": 0.45,
		"burst_side": 0.0,
		"burst_timer": 0.0,
		"burst_cooldown": 1.2,
		"strike_window": 0.28,
		"impact": 0.4,
		"fight_duration": 4.0,
		"max_tension": 68.0,
		"min_tension": 38.0,
	}
	phase = FishingPhase.FIGHT
	_update_asset_sprites()
	_update_ui()
	await save_visual_snapshot(absolute_dir, "04_fight.png")

	active_session = {
		"source": "visual_snapshot",
		"fish_id": fight_fish["name"],
		"fish_pattern": fight_fish["pattern"],
		"hookset_quality": "solid",
		"hookset_window_remaining": 0.55,
	}
	finish_fishing()
	_update_asset_sprites()
	_update_ui()
	await save_visual_snapshot(absolute_dir, "04_reward_cue_map.png")

	set_view(ViewMode.AQUARIUM)
	exhibit_first_bag_fish()
	_update_asset_sprites()
	_update_ui()
	await save_visual_snapshot(absolute_dir, "05_aquarium.png")

	set_view(ViewMode.COLLECTION)
	discovered.append("비단잉어")
	_update_asset_sprites()
	_update_ui()
	await save_visual_snapshot(absolute_dir, "06_collection.png")

	set_view(ViewMode.ASSET_REVIEW)
	_update_asset_sprites()
	_update_ui()
	await save_visual_snapshot(absolute_dir, "07_asset_review.png")

	for name in ["01_main_menu.png", "02_map.png", "03_casting.png", "03_hookset.png", "04_fight.png", "04_reward_cue_map.png", "05_aquarium.png", "06_collection.png", "07_asset_review.png"]:
		if not FileAccess.file_exists(absolute_dir.path_join(name)):
			failures.append("missing snapshot: %s" % name)
	if OS.has_feature("headless") and not failures.is_empty():
		print("VISUAL_SNAPSHOT_SMOKE_SKIPPED_HEADLESS %s" % absolute_dir)
		get_tree().quit(0)
		return
	if failures.is_empty():
		print("VISUAL_SNAPSHOT_SMOKE_OK %s" % absolute_dir)
		get_tree().quit(0)
	else:
		push_error("VISUAL_SNAPSHOT_SMOKE_FAILED: %s" % "; ".join(failures))
		get_tree().quit(1)


func apply_fight_line_review_state(kind: String) -> void:
	main_menu_visible = false
	view_mode = ViewMode.FISHERY
	phase = FishingPhase.FIGHT
	current_fishing = _screen_asset_context_state()
	current_fishing["distance"] = 34.0
	current_fishing["stamina"] = 46.0
	current_fishing["cast_distance"] = 48.0
	current_fishing["line_capacity"] = 180.0
	current_fishing["bottom_depth"] = 3.8
	current_fishing["bait_depth"] = 1.7
	current_fishing["fish_depth"] = 2.4
	current_fishing["fish_side"] = 0.36
	current_fishing["fight_duration"] = 4.0
	current_fishing["max_tension"] = 68.0
	current_fishing["min_tension"] = 38.0
	current_fishing["impact"] = 0.1
	current_fishing["strike_window"] = 0.0
	match kind:
		"danger":
			current_fishing["tension"] = 96.0
			current_fishing["slack"] = 0.0
			current_fishing["line_out"] = 58.0
			current_fishing["impact"] = 0.26
		"slack":
			current_fishing["tension"] = 34.0
			current_fishing["slack"] = 3.2
			current_fishing["line_out"] = 42.0
			current_fishing["fish_side"] = -0.28
		_:
			current_fishing["tension"] = 54.0
			current_fishing["slack"] = 0.0
			current_fishing["line_out"] = 42.0
	_update_asset_sprites()
	_update_ui()


func _run_fight_line_state_smoke() -> void:
	set_process(false)
	var failures := []
	var state_specs := [
		{"kind": "neutral", "file": "04_fight_line_neutral.png"},
		{"kind": "danger", "file": "04_fight_line_danger.png"},
		{"kind": "slack", "file": "04_fight_line_slack.png"},
	]
	var snapshot_dir := _user_arg_value("--snapshot-dir")
	if snapshot_dir == "":
		snapshot_dir = "user://fight_line_state_snapshots"
	var absolute_dir := ProjectSettings.globalize_path(snapshot_dir)
	DirAccess.make_dir_recursive_absolute(absolute_dir)
	var can_snapshot := not String(DisplayServer.get_name()).to_lower().contains("headless")
	for spec in state_specs:
		var kind := String(spec["kind"])
		apply_fight_line_review_state(kind)
		var tension_ratio := clampf(float(current_fishing.get("tension", 0.0)) / 100.0, 0.0, 1.0)
		var slack := float(current_fishing.get("slack", 0.0))
		var width := line_feedback_width(tension_ratio, slack)
		var color := line_feedback_color()
		match kind:
			"neutral":
				if width > 3:
					failures.append("neutral fight line should stay thin")
				if color.a > 0.62:
					failures.append("neutral fight line should stay translucent")
			"danger":
				if width < 4:
					failures.append("danger fight line should become emphasized")
				if color.a < 0.82:
					failures.append("danger fight line should be readable")
			"slack":
				if width != 2:
					failures.append("slack fight line should fall back to thin line")
				if fight_warning_label() != "느슨":
					failures.append("slack fight state should report loose line")
		if can_snapshot:
			await save_visual_snapshot(absolute_dir, String(spec["file"]))
			if not FileAccess.file_exists(absolute_dir.path_join(String(spec["file"]))):
				failures.append("missing fight line snapshot: %s" % String(spec["file"]))
	if failures.is_empty():
		print("FIGHT_LINE_STATE_SMOKE_OK%s" % (" %s" % absolute_dir if can_snapshot else ""))
		get_tree().quit(0)
	else:
		push_error("FIGHT_LINE_STATE_SMOKE_FAILED: %s" % "; ".join(failures))
		get_tree().quit(1)


func _run_fishing_phase_snapshot_smoke() -> void:
	set_process(false)
	var failures := []
	var snapshot_dir := _user_arg_value("--snapshot-dir")
	if snapshot_dir == "":
		snapshot_dir = "user://fishing_phase_snapshots"
	var absolute_dir := ProjectSettings.globalize_path(snapshot_dir)
	DirAccess.make_dir_recursive_absolute(absolute_dir)
	var can_snapshot := not String(DisplayServer.get_name()).to_lower().contains("headless")
	var waiting_bobber_scale := 0.0
	var near_alpha := 0.0
	var near_scale := 0.0
	var phase_specs := [
		{"kind": "aiming", "file": "03_phase_aiming.png"},
		{"kind": "waiting", "file": "03_phase_waiting.png"},
		{"kind": "hook", "file": "03_phase_hook.png"},
		{"kind": "fight_near", "file": "04_phase_fight_near.png"},
		{"kind": "fight_deep", "file": "04_phase_fight_deep.png"},
		{"kind": "landing", "file": "04_phase_landing.png"},
	]
	for spec in phase_specs:
		var kind := String(spec["kind"])
		apply_fishing_phase_review_state(kind)
		match kind:
			"aiming":
				if player_sprite == null or not player_sprite.visible:
					failures.append("AIMING should show character cast cut-in")
				if bobber_sprite != null and bobber_sprite.visible:
					failures.append("AIMING should not show bobber sprite")
				if nav_tabs != null and nav_tabs.visible:
					failures.append("AIMING should hide top navigation")
			"waiting":
				if player_sprite != null and player_sprite.visible:
					failures.append("WAITING should hide character cast cut-in")
				if bobber_sprite == null or not bobber_sprite.visible:
					failures.append("WAITING should show bobber sprite")
				else:
					waiting_bobber_scale = absf(bobber_sprite.scale.x)
				if fishing_cue_text() != "찌 움직임을 보세요":
					failures.append("WAITING cue should focus on bobber motion")
			"hook":
				if bobber_sprite == null or not bobber_sprite.visible:
					failures.append("HOOK should keep bobber bite sprite visible")
				elif waiting_bobber_scale > 0.0 and absf(bobber_sprite.scale.x) <= waiting_bobber_scale:
					failures.append("HOOK bobber should pulse larger than WAITING")
				if not fishing_cue_text().contains("지금"):
					failures.append("HOOK cue should read as immediate hookset")
				if hookset_window_remaining() <= 0.0:
					failures.append("HOOK should expose remaining hookset window")
			"fight_near":
				if fight_fish_sprite == null or not fight_fish_sprite.visible:
					failures.append("near FIGHT should show fish sprite")
				else:
					near_alpha = fight_fish_sprite.modulate.a
					near_scale = absf(fight_fish_sprite.scale.x)
				if line_feedback_width(0.62, 0.0) < 2:
					failures.append("near FIGHT line should remain readable")
			"fight_deep":
				if fight_fish_sprite != null and fight_fish_sprite.visible:
					if fight_fish_sprite.modulate.a >= near_alpha or absf(fight_fish_sprite.scale.x) >= near_scale:
						failures.append("deep/far FIGHT fish should be dimmer and smaller than near fish")
				if fish_visibility() >= near_alpha:
					failures.append("deep/far FIGHT fish visibility should be lower than near fish")
			"landing":
				if not fishing_cue_text().contains("랜딩"):
					failures.append("LANDING cue should ask for landing action")
				if player_sprite != null and player_sprite.visible:
					failures.append("LANDING should not show cast cut-in")
		if can_snapshot:
			await save_visual_snapshot(absolute_dir, String(spec["file"]))
			if not FileAccess.file_exists(absolute_dir.path_join(String(spec["file"]))):
				failures.append("missing fishing phase snapshot: %s" % String(spec["file"]))
	if failures.is_empty():
		print("FISHING_PHASE_SNAPSHOT_SMOKE_OK%s" % (" %s" % absolute_dir if can_snapshot else ""))
		get_tree().quit(0)
	else:
		push_error("FISHING_PHASE_SNAPSHOT_SMOKE_FAILED: %s" % "; ".join(failures))
		get_tree().quit(1)


func save_visual_snapshot(absolute_dir: String, filename: String) -> void:
	queue_redraw()
	await get_tree().process_frame
	await get_tree().process_frame
	var viewport_texture := get_viewport().get_texture()
	if viewport_texture == null:
		return
	var image := viewport_texture.get_image()
	if image == null:
		return
	image.save_png(absolute_dir.path_join(filename))


func _run_aquarium_reward_smoke() -> void:
	var failures := []
	var smoke_fish: Dictionary = fish_catalog[3].duplicate(true)
	smoke_fish["habitat"] = "lake"
	smoke_fish["size"] = 28
	smoke_fish["dir"] = 1.0
	smoke_fish["asset_key"] = "fish_golden_carp_swim"

	bag = [smoke_fish]
	var before_exhibited := int(metrics.get("exhibited", 0))
	set_view(ViewMode.AQUARIUM)
	exhibit_first_bag_fish()
	_update_asset_sprites()

	if not bag.is_empty():
		failures.append("exhibition should remove fish from bag")
	if aquarium.size() != 1:
		failures.append("exhibition should add one fish to aquarium")
	if int(metrics.get("exhibited", 0)) != before_exhibited + 1:
		failures.append("exhibited metric should increment")
	if income_per_second() <= 0.0:
		failures.append("aquarium income should be positive after exhibition")
	if total_appeal() <= 0.0:
		failures.append("aquarium appeal should be positive after exhibition")
	if not String(status_text).contains("전시"):
		failures.append("status text should confirm exhibition")

	var list_text := aquarium_list_text()
	if not list_text.contains(String(smoke_fish["name"])) or not list_text.contains("매력"):
		failures.append("aquarium list should show exhibited fish and appeal")

	var reward_lines := aquarium_reward_lines()
	if reward_lines.size() < 4:
		failures.append("reward summary should include income, appeal, goal, and actions")
	else:
		if not String(reward_lines[0]).contains("수익") or not String(reward_lines[0]).contains("전시"):
			failures.append("reward summary should expose income and exhibit count")
		if not String(reward_lines[1]).contains("매력") or not String(reward_lines[1]).contains("보너스"):
			failures.append("reward summary should expose appeal and bonus")
		if not String(reward_lines[2]).contains("다음 목표") and not String(reward_lines[2]).contains("활성 보너스"):
			failures.append("reward summary should expose next goal or active bonus")
		bag = [fish_catalog[4].duplicate(true)]
		reward_lines = aquarium_reward_lines()
		if not String(reward_lines[3]).contains("가방") or not String(reward_lines[3]).contains("V 전시") or not String(reward_lines[3]).contains("+") or not String(reward_lines[3]).contains("G 판매"):
			failures.append("reward summary should expose exhibit/sell tradeoff")
		var compact_lines := aquarium_reward_summary_lines()
		if compact_lines.size() != 3:
			failures.append("visual reward summary should reduce aquarium status to three compact rows")
		if not String(compact_lines[0]).contains("수익") or not String(compact_lines[0]).contains("매력"):
			failures.append("visual reward summary first row should combine income and appeal")
		var compact_rect := aquarium_reward_summary_rect(Vector2.ZERO, 900.0)
		if compact_rect.size.y > 64.0 or compact_rect.size.x > 660.0:
			failures.append("visual reward summary should remain compact under the tank")
		bag.clear()

	if failures.is_empty():
		print("AQUARIUM_REWARD_SMOKE_OK")
		get_tree().quit(0)
	else:
		push_error("AQUARIUM_REWARD_SMOKE_FAILED: %s" % "; ".join(failures))
		get_tree().quit(1)


func _run_aquarium_turn_smoke() -> void:
	set_process(false)
	var failures := []
	main_menu_visible = false
	set_view(ViewMode.AQUARIUM)
	phase = FishingPhase.NONE
	var bass: Dictionary = catalog_fish_by_name("대물 농어")
	if bass.is_empty():
		failures.append("bass catalog fish missing")
	else:
		bass["habitat"] = "lake"
		bass["size"] = 32
		bass["dir"] = 1.0
		aquarium = [bass]
		session_seconds = 0.0
		_update_ui()
		_update_asset_sprites()
		var turn_asset := fish_turn_asset(bass)
		if turn_asset.is_empty():
			failures.append("bass turn asset should load")
		if aquarium_fish_sprites.is_empty() or aquarium_fish_sprites[0] == null:
			failures.append("aquarium fish sprite node missing")
		else:
			var sprite: Sprite2D = aquarium_fish_sprites[0]
			if not sprite.visible:
				failures.append("bass turn sprite should be visible in aquarium")
			elif not turn_asset.is_empty():
				if sprite.texture != turn_asset.get("texture", null):
					failures.append("aquarium turn moment should render fish_bass_turn texture")
				if sprite.region_rect.size != Vector2(float(turn_asset.get("cell_width", 0)), float(turn_asset.get("cell_height", 0))):
					failures.append("turn sprite region should match turn cell size")
				if sprite.scale.x <= 0.0:
					failures.append("left-edge turn should face back into the tank")
	var snapshot_dir := _user_arg_value("--snapshot-dir")
	if snapshot_dir != "" and not String(DisplayServer.get_name()).to_lower().contains("headless"):
		var absolute_dir := ProjectSettings.globalize_path(snapshot_dir)
		DirAccess.make_dir_recursive_absolute(absolute_dir)
		await save_visual_snapshot(absolute_dir, "08_aquarium_turn.png")
		if not FileAccess.file_exists(absolute_dir.path_join("08_aquarium_turn.png")):
			failures.append("missing aquarium turn snapshot")
	if failures.is_empty():
		print("AQUARIUM_TURN_SMOKE_OK")
		get_tree().quit(0)
	else:
		push_error("AQUARIUM_TURN_SMOKE_FAILED: %s" % "; ".join(failures))
		get_tree().quit(1)


func _run_aquarium_patrol_smoke() -> void:
	set_process(false)
	var failures := []
	main_menu_visible = false
	set_view(ViewMode.AQUARIUM)
	phase = FishingPhase.NONE
	aquarium.clear()
	tank_limit = max(tank_limit, fish_catalog.size())
	for fish in fish_catalog:
		var display_fish: Dictionary = fish.duplicate(true)
		var habitats: Array = display_fish.get("habitats", [])
		display_fish["habitat"] = String(habitats[0]) if not habitats.is_empty() else "lake"
		display_fish["size"] = int(display_fish.get("size", 28))
		display_fish["dir"] = 1.0
		aquarium.append(display_fish)
	var size := get_viewport_rect().size
	var tank_rect := aquarium_tank_rect(size)
	for fish in aquarium:
		var asset := fish_asset(fish)
		if asset.is_empty():
			failures.append("missing swim/pulse asset for %s" % String(fish.get("name", "?")))
		var turn_asset := fish_turn_asset(fish)
		if turn_asset.is_empty():
			failures.append("missing turn asset for %s" % String(fish.get("name", "?")))
	for time_value in [0.0, 3.8, 7.6]:
		session_seconds = float(time_value)
		_update_ui()
		_update_asset_sprites()
		var visible_count := 0
		for index in range(min(aquarium.size(), aquarium_fish_sprites.size())):
			var sprite: Sprite2D = aquarium_fish_sprites[index]
			if sprite.visible:
				visible_count += 1
				if not tank_rect.grow(12.0).has_point(sprite.position):
					failures.append("aquarium sprite outside tank at %.1fs: %s" % [time_value, String(aquarium[index].get("name", "?"))])
				if absf(sprite.scale.x) <= 0.0 or absf(sprite.scale.y) <= 0.0:
					failures.append("aquarium sprite scale invalid at %.1fs: %s" % [time_value, String(aquarium[index].get("name", "?"))])
				if sprite.z_index < 20:
					failures.append("aquarium sprite z-index should be lane sorted at %.1fs: %s" % [time_value, String(aquarium[index].get("name", "?"))])
		if visible_count < min(aquarium.size(), aquarium_fish_sprites.size()):
			failures.append("not all catalog fish visible at %.1fs" % time_value)
	var snapshot_dir := _user_arg_value("--snapshot-dir")
	if snapshot_dir != "" and not String(DisplayServer.get_name()).to_lower().contains("headless"):
		var absolute_dir := ProjectSettings.globalize_path(snapshot_dir)
		DirAccess.make_dir_recursive_absolute(absolute_dir)
		var frames := [
			{"time": 0.0, "name": "09_aquarium_patrol_left_turn.png"},
			{"time": 3.8, "name": "10_aquarium_patrol_mid_swim.png"},
			{"time": 7.6, "name": "11_aquarium_patrol_right_turn.png"},
		]
		for frame in frames:
			session_seconds = float(frame["time"])
			_update_ui()
			_update_asset_sprites()
			await save_visual_snapshot(absolute_dir, String(frame["name"]))
			if not FileAccess.file_exists(absolute_dir.path_join(String(frame["name"]))):
				failures.append("missing patrol snapshot: %s" % String(frame["name"]))
	if failures.is_empty():
		print("AQUARIUM_PATROL_SMOKE_OK")
		get_tree().quit(0)
	else:
		push_error("AQUARIUM_PATROL_SMOKE_FAILED: %s" % "; ".join(failures))
		get_tree().quit(1)


func _run_ui_text_fit_smoke() -> void:
	set_process(false)
	var failures := []
	var samples := [
		{"text": "F 시작 · 낚시터에서 새 물고기 확보 후 같은 서식지 3마리 또는 희귀 2마리 목표", "width": 264.0, "size": 13},
		{"text": "T10 목표 · 극도로 긴 낚싯대 업그레이드 완료 조건 설명", "width": 210.0, "size": 12},
		{"text": "줄 위험: 좌클릭 떼기 · 휠↓ · 우클릭 버티기", "width": 620.0, "size": 17},
		{"text": "가방 8 · V 전시 +123.4G/s · G 판매 9999G", "width": 676.0, "size": 14},
		{"text": "황금잉어회전 · fish_golden_carp_turn", "width": 222.0, "size": 12},
		{"text": "전설 · 작은 생미끼/스푼 루어/새우/지렁이", "width": 268.0, "size": 10},
		{"text": "패턴 돌진 오른쪽: 마우스 좌우 맞추고 좌클릭 짧게 릴", "width": 620.0, "size": 16},
		{"text": "부모A gold/spots/fan/veil · 부모B white/stripes/fork/long", "width": 602.0, "size": 11},
		{"text": "자식 preview carp_like/gold/spots · 세대 3 · 매력 8.5+", "width": 602.0, "size": 11},
		{"text": "확률: 광택 42% · 변이 38% · 교차 변이", "width": 602.0, "size": 11},
		{"text": "N/M 부모 전환 · B 생성 · O 최근 자식 판매", "width": 602.0, "size": 11},
		{"text": "극지방 도감", "width": 410.0, "size": 24},
		{"text": "5 지역 전환 · 15/15 발견 · 서식지/수심/미끼 단서", "width": 410.0, "size": 13},
		{"text": "위험 안정: 릴 금지 · 우클릭 로드 유지 · 휠↓", "width": 188.0, "size": 12},
		{"text": "V 전시 +12345.6G/s", "width": 86.0, "size": 13},
		{"text": "Tab 수족관 · V 전시 +12345.6G/s · G 판매 999999G", "width": 362.0, "size": 14},
		{"text": "체크: 위험/풀림/돌진/잠수 손동작 칩이 바로 보이는가", "width": 214.0, "size": 11},
		{"text": "equatorial_tropical_catfish/rainbow/stripes/fork/long/rare", "width": 172.0, "size": 10},
		{"text": "다음 리뷰: #15 붕어 · caught · steady/solid · 대기 6", "width": 214.0, "size": 11},
		{"text": "다음 리뷰: #19 대물 농어 · failed:overdrag · dash/solid · 대기 6", "width": 214.0, "size": 11},
	]
	for sample in samples:
		var width := float(sample["width"])
		var font_size := int(sample["size"])
		var fitted := fit_text_to_width(String(sample["text"]), width, font_size)
		if not text_fits_width(fitted, width, font_size):
			failures.append("text still overflows: %s" % String(sample["text"]))
	var two_line := fit_two_line_text("T10 R극대업그레이드완료 · C12.5", "Z최고급합사라인 · X희귀대물바늘", 118.0, 12)
	for line in two_line.split("\n"):
		if not text_fits_width(line, 118.0, 12):
			failures.append("two-line HUD text still overflows: %s" % line)
	for chip_text in ["좌떼기", "짧게 릴", "우클릭 로드 유지", "V 전시 +12345.6G/s"]:
		var chip_width := minf(96.0, maxf(48.0, ThemeDB.fallback_font.get_string_size(chip_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 22.0))
		if not text_fits_width(fit_text_to_width(chip_text, chip_width - 13.0, 12), chip_width - 13.0, 12):
			failures.append("action chip text still overflows: %s" % chip_text)
	if fit_text_to_width("짧음", 200.0, 14) != "짧음":
		failures.append("short text should remain unchanged")
	if failures.is_empty():
		print("UI_TEXT_FIT_SMOKE_OK")
		get_tree().quit(0)
	else:
		push_error("UI_TEXT_FIT_SMOKE_FAILED: %s" % "; ".join(failures))
		get_tree().quit(1)


func _run_ui_resolution_snapshot_smoke() -> void:
	set_process(false)
	var failures := []
	var snapshot_dir := _user_arg_value("--snapshot-dir")
	if snapshot_dir == "":
		snapshot_dir = "user://ui_resolution_snapshots"
	var absolute_dir := ProjectSettings.globalize_path(snapshot_dir)
	DirAccess.make_dir_recursive_absolute(absolute_dir)
	var resolutions := [
		Vector2i(1280, 720),
		Vector2i(1366, 768),
		Vector2i(1600, 900),
		Vector2i(1920, 1080),
	]
	main_menu_visible = false
	view_mode = ViewMode.FISHERY
	phase = FishingPhase.NONE
	for resolution in resolutions:
		get_window().size = resolution
		await get_tree().process_frame
		await get_tree().process_frame
		var size := Vector2(resolution)
		var layout := fishery_idle_bottom_hud_layout(size)
		var rect: Rect2 = layout["rect"]
		if rect.end.x > size.x or rect.end.y > size.y:
			failures.append("idle HUD outside viewport at %dx%d" % [resolution.x, resolution.y])
		for key in ["action", "bait", "rod", "goal"]:
			var cell: Rect2 = layout[key]
			if cell.end.x > rect.end.x or cell.end.y > rect.end.y:
				failures.append("%s cell outside HUD at %dx%d" % [key, resolution.x, resolution.y])
			if idle_hud_cell_asset_key(cell.size) == "":
				failures.append("%s cell missing exact generated asset for %.0fx%.0f at %dx%d" % [key, cell.size.x, cell.size.y, resolution.x, resolution.y])
		if int(round(rect.size.x)) == 1188 and ui_texture("idle_hud_bottom_1188x64") == null:
			failures.append("missing exact idle HUD bottom asset at %dx%d" % [resolution.x, resolution.y])
		if not String(DisplayServer.get_name()).to_lower().contains("headless"):
			await save_visual_snapshot(absolute_dir, "ui_%dx%d_idle_hud.png" % [resolution.x, resolution.y])
	if failures.is_empty():
		print("UI_RESOLUTION_SNAPSHOT_SMOKE_OK%s" % (" %s" % absolute_dir if not String(DisplayServer.get_name()).to_lower().contains("headless") else ""))
		get_tree().quit(0)
	else:
		push_error("UI_RESOLUTION_SNAPSHOT_SMOKE_FAILED: %s" % "; ".join(failures))
		get_tree().quit(1)


func _run_collection_layout_smoke() -> void:
	set_process(false)
	var failures := []
	var size := Vector2(1365, 768)
	var content_rect := collection_content_rect(size)
	var list_rect := collection_list_rect(size)
	if content_rect.position.x < size.x * 0.49:
		failures.append("collection content should stay clear of book spine")
	if list_rect.position.x <= content_rect.position.x:
		failures.append("collection list should have inner padding")
	if list_rect.end.x > content_rect.end.x:
		failures.append("collection list should fit inside content rect")
	if list_rect.end.y > content_rect.end.y:
		failures.append("collection list should fit vertically inside content rect")
	if collection_card_width(size) < 400.0:
		failures.append("collection card width should support two-column detail text")
	if failures.is_empty():
		print("COLLECTION_LAYOUT_SMOKE_OK")
		get_tree().quit(0)
	else:
		push_error("COLLECTION_LAYOUT_SMOKE_FAILED: %s" % "; ".join(failures))
		get_tree().quit(1)


func _run_failure_reason_smoke() -> void:
	var failures := []
	var reasons := ["line_break", "slack_lost", "missed_hookset", "overdrag"]
	var before_count := completed_sessions.size()
	for reason in reasons:
		_seed_smoke_failure_session(reason)
		fail_fishing(reason)
	var created_count := completed_sessions.size() - before_count
	if created_count != reasons.size():
		failures.append("expected %d failed sessions, got %d" % [reasons.size(), created_count])
	for reason in reasons:
		var found := false
		for session in completed_sessions:
			if String(session.get("result", "")) == "failed" and String(session.get("fail_reason", "")) == reason:
				found = true
				if String(session.get("feedback", "")) == "":
					failures.append("missing result feedback for: %s" % reason)
				var feedback := String(session.get("feedback", ""))
				if String(session.get("feedback_action_key", "")) == "":
					failures.append("missing feedback action key for: %s" % reason)
				if String(session.get("feedback_controls", "")) == "":
					failures.append("missing feedback controls for: %s" % reason)
				if String(session.get("practice_focus", "")) == "":
					failures.append("missing practice focus for: %s" % reason)
				if String(session.get("review_metric", "")) == "":
					failures.append("missing review metric for: %s" % reason)
				if String(session.get("review_hint", "")) == "":
					failures.append("missing review hint for: %s" % reason)
				var hint := session_review_hint_text(session)
				match reason:
					"line_break":
						if not hint.contains("위험"):
							failures.append("line break review hint should mention danger label")
						if not feedback.contains("좌클릭") or not feedback.contains("휠↓"):
							failures.append("line break feedback should mention release/reduce drag controls")
						if not String(session.get("practice_focus", "")).contains("휠↓"):
							failures.append("line break practice focus should mention drag-down response")
						if not String(session.get("review_metric", "")).contains("danger_reel_time"):
							failures.append("line break review metric should include danger-reel telemetry")
						if String(session.get("feedback_action_key", "")) != "release_reel_reduce_drag":
							failures.append("line break action key mismatch")
					"slack_lost":
						if not hint.contains("느슨"):
							failures.append("slack review hint should mention slack label")
						if not feedback.contains("좌클릭") or not feedback.contains("짧게"):
							failures.append("slack feedback should mention short reel control")
						if String(session.get("feedback_action_key", "")) != "short_reel_recover_slack":
							failures.append("slack action key mismatch")
					"missed_hookset":
						if not hint.contains("타격"):
							failures.append("missed hookset review hint should mention strike label")
						if not feedback.contains("F") or not feedback.contains("Space"):
							failures.append("missed hookset feedback should mention hookset controls")
						if String(session.get("feedback_action_key", "")) != "hookset_on_bobber_spike":
							failures.append("missed hookset action key mismatch")
					"overdrag":
						if not hint.contains("풀림"):
							failures.append("overdrag review hint should mention line-out label")
						if not feedback.contains("휠↑") or not feedback.contains("마우스"):
							failures.append("overdrag feedback should mention drag and side controls")
						if String(session.get("feedback_action_key", "")) != "raise_drag_match_side":
							failures.append("overdrag action key mismatch")
				break
		if not found:
			failures.append("missing failed telemetry reason: %s" % reason)
		if fail_reason_label(reason) == reason:
			failures.append("missing user-facing label for: %s" % reason)
	if not session_summary_text().contains("다음:"):
		failures.append("recent session summary should show next-action feedback")
	if not session_summary_text().contains("조작:"):
		failures.append("recent session summary should show concrete feedback controls")
	if not session_summary_text().contains("연습:"):
		failures.append("recent session summary should show next practice focus")
	if not session_summary_text().contains("관찰:"):
		failures.append("recent session summary should show review metric")
	if not session_summary_text().contains("훅셋:"):
		failures.append("recent session summary should show hookset quality")
	if not session_summary_text().contains("리뷰:"):
		failures.append("recent session summary should show manual review hint")
	if failures.is_empty():
		print("FAILURE_REASON_SMOKE_OK")
		get_tree().quit(0)
	else:
		push_error("FAILURE_REASON_SMOKE_FAILED: %s" % "; ".join(failures))
		get_tree().quit(1)


func _run_input_loop_smoke() -> void:
	var failures := []
	telemetry_source_override = "input_smoke"
	view_mode = ViewMode.FISHERY
	player_pos = Vector2(fishing_spots[1]["pos"])
	selected_bait = "worm"
	float_depth_m = 1.4
	begin_cast_charge(Vector2(640, 390))
	if phase != FishingPhase.AIMING:
		failures.append("cast charge did not enter AIMING")
	else:
		for _i in range(52):
			update_cast_charge(1.0 / 60.0)
		release_cast(Vector2(675, 350))
		if phase != FishingPhase.CASTING:
			failures.append("cast release did not enter CASTING")
		else:
			for _i in range(240):
				_process(1.0 / 60.0)
				await get_tree().process_frame
				if phase == FishingPhase.WAITING:
					break
			if phase != FishingPhase.WAITING:
				failures.append("cast did not settle into WAITING")
			else:
				current_fishing["timer"] = max(0.0, float(current_fishing["wait"]) - 0.12)
				request_hook_action()
				if hook_input_buffer_time <= 0.0:
					failures.append("near-bite hook input should be buffered")
				_update_fishing(0.13)
				if phase != FishingPhase.FIGHT:
					failures.append("buffered hookset did not enter FIGHT")
				else:
					if String(current_fishing.get("hookset_quality", "")) == "":
						failures.append("buffered hookset should record quality")
					if hook_input_buffer_time != 0.0:
						failures.append("buffered hookset should clear hook buffer")
					if phase != FishingPhase.FIGHT:
						failures.append("hookset did not enter FIGHT")
					else:
						current_fishing["distance"] = 4.0
						current_fishing["stamina"] = 0.0
						current_fishing["fight_duration"] = 9.5
						current_fishing["max_tension"] = 74.0
						current_fishing["min_tension"] = 32.0
						start_landing()
						landing_timer = 0.0
						try_landing()
						if bag.is_empty():
							failures.append("input loop catch did not enter bag")
						if completed_sessions.is_empty() or String(completed_sessions[0].get("source", "")) != "input_smoke":
							failures.append("input loop telemetry source missing")
						if completed_sessions.is_empty() or String(completed_sessions[0].get("result", "")) != "caught":
							failures.append("input loop telemetry did not record caught")
						set_view(ViewMode.AQUARIUM)
						exhibit_first_bag_fish()
						if aquarium.is_empty():
							failures.append("input loop catch did not enter aquarium")
	telemetry_source_override = ""
	if failures.is_empty():
		print("INPUT_LOOP_SMOKE_OK")
		get_tree().quit(0)
	else:
		push_error("INPUT_LOOP_SMOKE_FAILED: %s" % "; ".join(failures))
		get_tree().quit(1)


func _run_left_click_cast_smoke() -> void:
	var failures := []
	telemetry_source_override = "left_click_cast_smoke"
	main_menu_visible = false
	view_mode = ViewMode.FISHERY
	phase = FishingPhase.NONE
	player_pos = Vector2(fishing_spots[1]["pos"])
	selected_bait = "worm"
	float_depth_m = 1.4
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = Vector2(640, 390)
	if fishing_input == null or not fishing_input.process_input(press, phase, view_mode, true):
		failures.append("left click press was not accepted by FishingInput")
	if phase != FishingPhase.AIMING:
		failures.append("left click press did not enter AIMING; phase=%d status=%s" % [phase, status_text])
	for _i in range(18):
		update_cast_charge(1.0 / 60.0)
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.pressed = false
	release.position = Vector2(675, 350)
	if fishing_input == null or not fishing_input.process_input(release, phase, view_mode, true):
		failures.append("left click release was not accepted by FishingInput")
	if phase != FishingPhase.CASTING:
		failures.append("left click release did not enter CASTING; phase=%d status=%s" % [phase, status_text])
	for _i in range(240):
		_process(1.0 / 60.0)
		await get_tree().process_frame
		if phase == FishingPhase.WAITING:
			break
	if phase != FishingPhase.WAITING:
		failures.append("left click cast did not settle into WAITING; phase=%d status=%s" % [phase, status_text])
	telemetry_source_override = ""
	if failures.is_empty():
		print("LEFT_CLICK_CAST_SMOKE_OK")
		get_tree().quit(0)
	else:
		push_error("LEFT_CLICK_CAST_SMOKE_FAILED: %s" % "; ".join(failures))
		get_tree().quit(1)


func _run_ui_cue_smoke() -> void:
	var failures := []
	view_mode = ViewMode.FISHERY
	phase = FishingPhase.NONE
	current_fishing = {}
	_update_ui()
	if side_panel != null and side_panel.visible:
		failures.append("side panel should stay hidden while idle; bottom HUD carries gear")

	phase = FishingPhase.HOOK
	current_fishing = _ui_cue_smoke_state()
	_update_ui()
	if side_panel == null or side_panel.visible:
		failures.append("side panel should hide during active fishing")
	if not fishing_cue_text().contains("F"):
		failures.append("hook cue should mention hookset input")
	var hud_lines := active_tackle_hud_lines()
	if hud_lines.size() < 2:
		failures.append("active tackle HUD should expose compact setup lines")
	elif not String(hud_lines[0]).contains("미끼") or not String(hud_lines[0]).contains("찌"):
		failures.append("active tackle HUD should show bait and float depth")
	elif not String(hud_lines[1]).contains("줄") or not String(hud_lines[1]).contains("바늘"):
		failures.append("active tackle HUD should show line and hook")
	if not "\n".join(hud_lines).contains("대응") or not "\n".join(hud_lines).contains("훅셋"):
		failures.append("active tackle HUD should show immediate hookset response")
	if not "\n".join(hud_lines).contains("좌") or not "\n".join(hud_lines).contains("Space"):
		failures.append("active tackle HUD should show compact mouse/key hookset control")
	if "\n".join(hud_lines).contains("조작"):
		failures.append("active tackle HUD should not repeat long hookset control manual")
	if not "\n".join(hud_lines).contains("입질") or not "\n".join(hud_lines).contains("창"):
		failures.append("active tackle HUD should show hookset timing window")
	current_fishing["hook_timer"] = float(current_fishing.get("hook_window", 1.0)) * 0.72
	if hookset_timing_label() != "늦음" or hookset_window_remaining() > 0.33:
		failures.append("hookset timing label should become late as the window closes")
	var late_tension_before := float(current_fishing.get("tension", 0.0))
	set_hook()
	if phase != FishingPhase.FIGHT:
		failures.append("late hookset should enter fight")
	if String(current_fishing.get("hookset_quality", "")) != "late":
		failures.append("late hookset quality should be recorded")
	if float(current_fishing.get("tension", 0.0)) <= late_tension_before:
		failures.append("late hookset should add tension pressure")

	phase = FishingPhase.FIGHT
	current_fishing = _ui_cue_smoke_state()
	current_fishing["tension"] = 98.0
	current_fishing["tension_danger_time"] = 1.4
	if fight_warning_label() != "위험" or not fishing_cue_text().contains("줄 위험"):
		failures.append("high tension cue missing")
	if active_action_chips() != ["좌떼기", "휠↓", "우클릭"]:
		failures.append("high tension context cue should expose separate hand-action chips")
	if tackle_hud_accent_color() != fight_warning_color():
		failures.append("active tackle HUD accent should match high-tension warning color")
	hud_lines = active_tackle_hud_lines()
	if hud_lines.size() > 4:
		failures.append("fight tackle HUD should stay four compact rows or fewer")
	if not String(hud_lines[0]).contains("T") or not String(hud_lines[0]).contains("D") or not String(hud_lines[0]).contains("찌"):
		failures.append("fight tackle HUD should collapse gear into one summary row")
	if not "\n".join(hud_lines).contains("대응") or not "\n".join(hud_lines).contains("위험") or not "\n".join(hud_lines).contains("좌떼기") or not "\n".join(hud_lines).contains("휠↓"):
		failures.append("active tackle HUD should show high-tension release and drag response")
	if "\n".join(hud_lines).contains("조작"):
		failures.append("fight tackle HUD should not repeat the long control manual")
	if active_tackle_hud_line_color("대응 위험: 좌떼기 · 휠↓ · 우클릭 버티기") != fight_warning_color():
		failures.append("active tackle HUD response line should use warning color")
	if active_tackle_hud_line_color("장력 98%  ·  줄풀림 20%") != fight_warning_color():
		failures.append("active tackle HUD fight metric line should use warning color")
	if not "\n".join(hud_lines).contains("위험 1.4초"):
		failures.append("active tackle HUD should show accumulated high-tension time")
	if not "\n".join(hud_lines).contains("로드") or not "\n".join(hud_lines).contains("깊이") or not "\n".join(hud_lines).contains("패턴"):
		failures.append("active tackle HUD should show rod pitch/depth-match feedback")
	current_fishing["tension"] = 5.0
	current_fishing["slack"] = 3.1
	if fight_warning_label() != "느슨" or not fishing_cue_text().contains("릴"):
		failures.append("slack cue missing")
	hud_lines = active_tackle_hud_lines()
	if not "\n".join(hud_lines).contains("느슨") or not "\n".join(hud_lines).contains("짧게"):
		failures.append("active tackle HUD should label slack response")
	if not "\n".join(hud_lines).contains("느슨 3.1/4초"):
		failures.append("active tackle HUD should show slack loss countdown")
	if not active_control_hint_text().contains("좌떼기"):
		failures.append("active control hint should explain release-to-loosen during fight")
	current_fishing["slack"] = 0.0
	current_fishing["line_out"] = 160.0
	current_fishing["line_capacity"] = 180.0
	if fight_warning_label() != "풀림" or not fishing_cue_text().contains("휠↑") or not fishing_cue_text().contains("마우스"):
		failures.append("line-out cue missing")
	if active_action_chips() != ["휠↑", "마우스", "좌우"]:
		failures.append("line-out context cue should expose drag and side-match chips")
	hud_lines = active_tackle_hud_lines()
	if not "\n".join(hud_lines).contains("풀림") or not "\n".join(hud_lines).contains("휠↑") or not "\n".join(hud_lines).contains("마우스"):
		failures.append("active tackle HUD should label line-out response")
	if not "\n".join(hud_lines).contains("한계 88%"):
		failures.append("active tackle HUD should show line-out limit pressure")
	current_fishing["line_out"] = 40.0
	current_fishing["strike_window"] = 0.4
	if fight_warning_label() != "타격" or not fishing_cue_text().contains("Space"):
		failures.append("strike cue missing")
	hud_lines = active_tackle_hud_lines()
	if not "\n".join(hud_lines).contains("타격") or not "\n".join(hud_lines).contains("Space"):
		failures.append("active tackle HUD should label strike response")
	if not "\n".join(hud_lines).contains("반원") or not "\n".join(hud_lines).contains("0.4초"):
		failures.append("active tackle HUD should show strike arc window seconds")
	current_fishing["strike_window"] = 0.0
	current_fishing["tension"] = 48.0
	current_fishing["fish"]["pattern"] = "dash"
	current_fishing["fish_side"] = -0.55
	if not fishing_cue_text().contains("패턴") or not fishing_cue_text().contains("왼쪽") or not fishing_cue_text().contains("짧게"):
		failures.append("dash behavior cue missing")
	if active_action_chips() != ["마우스", "짧게 릴"]:
		failures.append("dash context cue should expose pattern action chips")
	hud_lines = active_tackle_hud_lines()
	if not "\n".join(hud_lines).contains("좌") or not "\n".join(hud_lines).contains("짧게") or not "\n".join(hud_lines).contains("돌진"):
		failures.append("active tackle HUD should show dash response")
	if not "\n".join(hud_lines).contains("마우스 방향=줄회복"):
		failures.append("active tackle HUD should connect dash side matching to line recovery")
	current_fishing["fish"]["pattern"] = "dive"
	current_fishing["fish_depth"] = 2.8
	current_fishing["bottom_depth"] = 3.2
	if not fishing_cue_text().contains("잠수") or not fishing_cue_text().contains("로드") or not fishing_cue_text().contains("마우스"):
		failures.append("dive behavior cue missing")
	if active_action_chips() != ["우클릭", "마우스↑"]:
		failures.append("dive context cue should expose rod-lift chips")
	hud_lines = active_tackle_hud_lines()
	if not "\n".join(hud_lines).contains("우클릭/마우스↑=압력↓"):
		failures.append("active tackle HUD should connect dive rod lift to pressure relief")
	handle_mouse_aim(Vector2(get_viewport_rect().size.x * 0.5, get_viewport_rect().size.y * 0.2), Vector2(0, -12))
	if rod_pitch_mouse <= 0.55:
		failures.append("mouse vertical aim should raise rod pitch target")
	var tip_before := rod_tip_position(get_viewport_rect().size)
	update_rod_aim(0.25)
	if rod_pitch <= 0.3:
		failures.append("mouse vertical aim should influence rod pitch")
	var tip_after := rod_tip_position(get_viewport_rect().size)
	if tip_after.y >= tip_before.y:
		failures.append("rod tip should visually rise when rod pitch increases")
	if rod_pitch_label() != "상":
		failures.append("rod pitch label should show raised rod")

	phase = FishingPhase.LANDING
	if not fishing_cue_text().contains("랜딩"):
		failures.append("landing cue missing")

	if failures.is_empty():
		print("UI_CUE_SMOKE_OK")
		get_tree().quit(0)
	else:
		push_error("UI_CUE_SMOKE_FAILED: %s" % "; ".join(failures))
		get_tree().quit(1)


func _run_risk_cue_telemetry_smoke() -> void:
	var failures := []
	var previous_line_setup := line_setup
	var previous_rod_tier := rod_tier
	var previous_mouse_reeling := mouse_reeling
	var previous_reeling := reeling
	var previous_lift := rod_lift_pressed
	line_setup = 2
	rod_tier = max(rod_tier, 2)
	mouse_reeling = false
	reeling = false
	rod_lift_pressed = false
	phase = FishingPhase.FIGHT
	active_session = {"source": "risk_cue_smoke", "slack_time": 0.0}

	current_fishing = _risk_cue_telemetry_state()
	current_fishing["tension"] = 96.0
	update_fight(0.2)
	if float(current_fishing.get("tension_danger_time", 0.0)) <= 0.0:
		failures.append("danger time should accumulate during high-tension cue")
	if float(current_fishing.get("risk_cue_time", 0.0)) <= 0.0:
		failures.append("risk cue time should accumulate during high-tension cue")

	current_fishing = _risk_cue_telemetry_state()
	current_fishing["tension"] = 5.0
	current_fishing["slack"] = 3.1
	active_session = {"source": "risk_cue_smoke", "slack_time": 0.0}
	update_fight(0.2)
	if float(active_session.get("slack_time", 0.0)) <= 0.0:
		failures.append("active session slack time should accumulate during slack cue")
	if float(current_fishing.get("risk_cue_time", 0.0)) <= 0.0:
		failures.append("risk cue time should accumulate during slack cue")

	current_fishing = _risk_cue_telemetry_state()
	current_fishing["line_out"] = 160.0
	current_fishing["line_capacity"] = 180.0
	update_fight(0.2)
	if float(current_fishing.get("line_out_warning_time", 0.0)) <= 0.0:
		failures.append("line-out warning time should accumulate near line capacity")
	if float(current_fishing.get("risk_cue_time", 0.0)) <= 0.0:
		failures.append("risk cue time should accumulate during line-out cue")

	current_fishing = _risk_cue_telemetry_state()
	current_fishing["strike_window"] = 0.8
	update_fight(0.2)
	if float(current_fishing.get("strike_window_time", 0.0)) <= 0.0:
		failures.append("strike-window time should accumulate while strike cue is open")
	if float(current_fishing.get("risk_cue_time", 0.0)) <= 0.0:
		failures.append("risk cue time should accumulate during strike cue")

	line_setup = previous_line_setup
	rod_tier = previous_rod_tier
	mouse_reeling = previous_mouse_reeling
	reeling = previous_reeling
	rod_lift_pressed = previous_lift
	active_session = {}
	phase = FishingPhase.NONE
	if failures.is_empty():
		print("RISK_CUE_TELEMETRY_SMOKE_OK")
		get_tree().quit(0)
	else:
		push_error("RISK_CUE_TELEMETRY_SMOKE_FAILED: %s" % "; ".join(failures))
		get_tree().quit(1)


func _run_fight_grace_window_smoke() -> void:
	var failures := []
	var previous_line_setup := line_setup
	var previous_drag := drag_level
	var previous_rod_tier := rod_tier
	var previous_mouse_reeling := mouse_reeling
	var previous_reeling := reeling
	var previous_lift := rod_lift_pressed
	var previous_rod_aim := rod_aim
	var previous_rod_pitch := rod_pitch
	line_setup = 0
	drag_level = 7
	rod_tier = 0
	mouse_reeling = false
	reeling = false
	rod_lift_pressed = false
	rod_aim = 0.0
	rod_pitch = 0.0
	phase = FishingPhase.FIGHT
	active_session = {"source": "fight_grace_window_smoke", "slack_time": 0.0}

	current_fishing = _risk_cue_telemetry_state()
	current_fishing["tension"] = 124.0
	current_fishing["line_overload_time"] = 0.70
	update_fight(0.14)
	if phase != FishingPhase.FIGHT:
		failures.append("line break should not fire before the new overload grace window")
	if float(current_fishing.get("line_overload_time", 0.0)) <= 0.70:
		failures.append("line overload timer should still accumulate while grace holds")

	line_setup = 2
	rod_tier = max(previous_rod_tier, 3)
	current_fishing = _risk_cue_telemetry_state()
	current_fishing["fish"]["pattern"] = "dash"
	current_fishing["fish_side"] = 0.55
	current_fishing["burst_timer"] = 0.8
	current_fishing["line_out"] = 165.0
	current_fishing["line_capacity"] = 180.0
	current_fishing["line_out_warning_time"] = 2.1
	current_fishing["line_out_over_time"] = 0.82
	rod_aim = 0.55
	update_fight(0.16)
	if phase != FishingPhase.FIGHT:
		failures.append("overdrag should not fire before the new line-out grace window")
	if float(current_fishing.get("line_out_over_time", 0.0)) >= 1.15:
		failures.append("line-out pressure should stay below failure threshold during early warning")
	if float(current_fishing.get("line_out", 0.0)) >= 165.0:
		failures.append("matched rod direction and high drag should recover some line before failure")
	if not fishing_cue_text().contains("휠↑") or not fishing_cue_text().contains("마우스"):
		failures.append("line-out cue should expose drag and side response")

	line_setup = previous_line_setup
	drag_level = previous_drag
	rod_tier = previous_rod_tier
	mouse_reeling = previous_mouse_reeling
	reeling = previous_reeling
	rod_lift_pressed = previous_lift
	rod_aim = previous_rod_aim
	rod_pitch = previous_rod_pitch
	active_session = {}
	phase = FishingPhase.NONE
	if failures.is_empty():
		print("FIGHT_GRACE_WINDOW_SMOKE_OK")
		get_tree().quit(0)
	else:
		push_error("FIGHT_GRACE_WINDOW_SMOKE_FAILED: %s" % "; ".join(failures))
		get_tree().quit(1)


func _risk_cue_telemetry_state() -> Dictionary:
	var fish: Dictionary = fish_catalog[1].duplicate(true)
	fish["size"] = 24
	fish["habitat"] = "lake"
	fish["pattern"] = "steady"
	return {
		"spot": fishing_spots[1],
		"fish": fish,
		"timer": 0.0,
		"wait": 1.0,
		"hook_timer": 0.0,
		"hook_window": 1.0,
		"tension": 48.0,
		"distance": 95.0,
		"stamina": 80.0,
		"slack": 0.0,
		"line_out": 40.0,
		"line_capacity": 180.0,
		"drag_level": drag_level,
		"cast_distance": 35.0,
		"bottom_depth": 3.2,
		"bait_depth": 1.4,
		"fish_depth": 1.5,
		"fish_side": 0.0,
		"burst_side": 0.0,
		"burst_timer": 0.0,
		"burst_cooldown": 10.0,
		"strike_window": 0.0,
		"impact": 0.0,
		"perfect_hits": 0,
		"strike_attempts": 0,
		"tension_danger_time": 0.0,
		"line_out_warning_time": 0.0,
		"strike_window_time": 0.0,
		"risk_cue_time": 0.0,
		"line_overload_time": 0.0,
		"line_out_over_time": 0.0,
		"slack_events": 0,
		"slack_active": false,
		"max_line_out_ratio": 40.0 / 180.0,
		"max_fish_depth": 1.5,
		"min_fish_depth": 1.5,
		"max_abs_fish_side": 0.0,
		"max_abs_rod_aim": 0.0,
		"max_rod_pitch": 0.0,
		"min_rod_pitch": 0.0,
		"depth_match_sum": 0.0,
		"depth_match_sample_time": 0.0,
		"avg_depth_match": 1.0,
		"fight_duration": 0.0,
		"max_tension": 48.0,
		"min_tension": 48.0,
	}


func _run_telemetry_progress_smoke() -> void:
	ensure_telemetry_parent_dir()
	var file: FileAccess = FileAccess.open(telemetry_path, FileAccess.WRITE)
	if file == null:
		push_error("TELEMETRY_PROGRESS_SMOKE_FAILED: could not open telemetry file")
		get_tree().quit(1)
		return
	file.store_line(JSON.stringify({"source": "real_input", "result": "caught"}))
	file.store_line(JSON.stringify({"source": "real_input", "result": "failed", "fail_reason": "slack_lost"}))
	file.store_line(JSON.stringify({"source": "smoke", "result": "caught"}))
	file.close()
	var summary := telemetry_real_input_summary()
	var progress := playtest_progress_text()
	var focus := playtest_focus_text()
	var playtest_card := playtest_one_session_card_text()
	var checklist := playtest_checklist_text()
	var asset_status := asset_status_text()
	var failures := []
	if int(summary.get("sessions", 0)) != 2:
		failures.append("expected 2 real_input sessions, got %d" % int(summary.get("sessions", 0)))
	if int(summary.get("caught", 0)) != 1 or int(summary.get("failed", 0)) != 1:
		failures.append("caught/failed counts should ignore smoke sessions")
	if String(summary.get("top_fail_reason", "")) != "slack_lost":
		failures.append("summary should expose the top real-input fail reason")
	if not progress.contains("2/5"):
		failures.append("progress text should show 2/5")
	if not focus.contains("3회 더 수집"):
		failures.append("focus text should show remaining real-input sessions")
	if not focus.contains("장력") and not focus.contains("실패"):
		failures.append("focus text should include a gameplay observation target")
	if not focus.contains("slack_lost") or not focus.contains("튜닝"):
		failures.append("focus text should surface failure-specific tuning focus")
	if not playtest_card.contains("한판:") or not playtest_card.contains("관찰:"):
		failures.append("one-session playtest card should include objective and observation labels")
	if not playtest_card.contains("실패: slack_lost") or not playtest_card.contains("slack 시간"):
		failures.append("one-session playtest card should include failure diagnostic focus")
	if not playtest_card.contains("기록:") or not playtest_card.contains("suggested review"):
		failures.append("one-session playtest card should point to the review command after a run")
	if not playtest_card.contains("감시:") or not playtest_card.contains("watcher"):
		failures.append("one-session playtest card should mention the watcher flow")
	if not playtest_card.contains("linked"):
		failures.append("one-session playtest card should mention linked review evidence")
	if not playtest_card.contains("점수:") or not playtest_card.contains("체크:"):
		failures.append("one-session playtest card should show score/check review seeds")
	if not checklist.contains("체크"):
		failures.append("checklist text should include manual review checkpoints")
	if not checklist.contains("랜딩") and not checklist.contains("실패"):
		failures.append("checklist should adapt to mixed progress")
	if not checklist.contains("손동작 칩") or not checklist.contains("줄풀림") or not checklist.contains("로드 압력"):
		failures.append("checklist text should include latest cue polish checkpoints")
	if asset_status.contains("OK "):
		failures.append("asset status should classify sources instead of showing generic OK")
	if not asset_status.contains("완료") or not asset_status.contains("임시"):
		failures.append("asset status should summarize ready and placeholder counts")
	var placeholders_present := not asset_placeholder_keys().is_empty()
	if placeholders_present and not asset_status.contains("다음: RunPod raw"):
		failures.append("asset status should include next RunPod receive action while placeholders remain")
	if placeholders_present and (not asset_status.contains("현재: fallback") or not asset_status.contains("비주얼 최종 보류")):
		failures.append("asset status should distinguish fallback feel testing from final visual review")
	if failures.is_empty():
		print("TELEMETRY_PROGRESS_SMOKE_OK")
		get_tree().quit(0)
	else:
		push_error("TELEMETRY_PROGRESS_SMOKE_FAILED: %s" % "; ".join(failures))
		get_tree().quit(1)


func _ui_cue_smoke_state() -> Dictionary:
	var fish: Dictionary = fish_catalog[1].duplicate(true)
	fish["size"] = 24
	fish["habitat"] = "lake"
	return {
		"spot": fishing_spots[1],
		"fish": fish,
		"tension": 52.0,
		"distance": 75.0,
		"stamina": 80.0,
		"slack": 0.0,
		"line_out": 36.0,
		"line_capacity": 180.0,
		"drag_level": drag_level,
		"bottom_depth": 3.2,
		"bait_depth": 1.4,
		"fish_depth": 1.5,
		"fish_side": 0.45,
		"strike_window": 0.0,
	}


func _run_balance_sim_smoke() -> void:
	var before_count := completed_sessions.size()
	var scenarios := [
		{"fish_index": 1, "drag": 4, "reel_bias": 0.72},
		{"fish_index": 3, "drag": 5, "reel_bias": 0.76},
		{"fish_index": 4, "drag": 3, "reel_bias": 0.58},
		{"fish_index": 5, "drag": 4, "reel_bias": 0.54},
		{"fish_index": 7, "drag": 4, "reel_bias": 0.56},
		{"fish_index": 2, "drag": 3, "reel_bias": 0.58},
	]
	seed(240525)
	telemetry_source_override = "balance_sim"
	for scenario in scenarios:
		_run_single_balance_sim(scenario)
	telemetry_source_override = ""
	var created_count := completed_sessions.size() - before_count
	var caught_count := 0
	var failed_count := 0
	for index in range(created_count):
		var session: Dictionary = completed_sessions[index]
		if String(session.get("source", "")) != "balance_sim":
			continue
		if String(session.get("result", "")) == "caught":
			caught_count += 1
		elif String(session.get("result", "")) == "failed":
			failed_count += 1
	if created_count != scenarios.size():
		push_error("BALANCE_SIM_SMOKE_FAILED: expected %d sessions, got %d" % [scenarios.size(), created_count])
		get_tree().quit(1)
	elif caught_count == 0 or failed_count == 0:
		push_error("BALANCE_SIM_SMOKE_FAILED: expected mixed caught/failed outcomes, got caught=%d failed=%d" % [caught_count, failed_count])
		get_tree().quit(1)
	else:
		print("BALANCE_SIM_SMOKE_OK caught=%d failed=%d" % [caught_count, failed_count])
		get_tree().quit(0)


func _run_agent_input_batch() -> void:
	var before_count := completed_sessions.size()
	var scenarios := [
		{"fish_index": 1, "drag": 4, "reel_bias": 0.72, "input_actor": "codex_agent"},
		{"fish_index": 3, "drag": 5, "reel_bias": 0.76, "input_actor": "codex_agent"},
		{"fish_index": 4, "drag": 3, "reel_bias": 0.58, "input_actor": "codex_agent"},
		{"fish_index": 5, "drag": 4, "reel_bias": 0.54, "input_actor": "codex_agent"},
		{"fish_index": 7, "drag": 4, "reel_bias": 0.56, "input_actor": "codex_agent"},
		{"fish_index": 2, "drag": 3, "reel_bias": 0.58, "input_actor": "codex_agent"},
	]
	seed(240531)
	telemetry_source_override = ""
	for scenario in scenarios:
		_run_single_balance_sim(scenario)
	var created_count := completed_sessions.size() - before_count
	var real_input_count := 0
	var caught_count := 0
	var failed_count := 0
	for index in range(created_count):
		var session: Dictionary = completed_sessions[index]
		if String(session.get("source", "")) != "real_input":
			continue
		if String(session.get("input_actor", "")) != "codex_agent":
			continue
		real_input_count += 1
		if String(session.get("result", "")) == "caught":
			caught_count += 1
		elif String(session.get("result", "")) == "failed":
			failed_count += 1
	if real_input_count < 5:
		push_error("AGENT_INPUT_BATCH_FAILED: expected at least 5 codex_agent real_input sessions, got %d" % real_input_count)
		get_tree().quit(1)
	elif caught_count < 4:
		push_error("AGENT_INPUT_BATCH_FAILED: expected assisted input to catch most fish, got caught=%d failed=%d" % [caught_count, failed_count])
		get_tree().quit(1)
	else:
		print("AGENT_INPUT_BATCH_OK real_input=%d caught=%d failed=%d" % [real_input_count, caught_count, failed_count])
		get_tree().quit(0)


func _run_single_balance_sim(scenario: Dictionary) -> void:
	var fish: Dictionary = fish_catalog[int(scenario["fish_index"])].duplicate(true)
	var habitats: Array = fish.get("habitats", ["lake"])
	fish["habitat"] = String(habitats[0] if not habitats.is_empty() else "lake")
	fish["size"] = 28 + int(fish.get("difficulty", 20)) / 3
	fish["dir"] = 1.0
	var bottom_depth := clampf(preferred_depth(fish) + 1.6, 1.2, 7.5)
	var bait_depth := clampf(preferred_depth(fish), 0.5, bottom_depth - 0.1)
	var sim_starting_distance := 82.0 + float(fish["difficulty"]) * 0.85
	if String(fish.get("pattern", "steady")) == "dash":
		sim_starting_distance += 14.0
	drag_level = int(scenario["drag"])
	active_session = {
		"source": telemetry_source_override if telemetry_source_override != "" else "real_input",
		"fish_id": String(fish["name"]),
		"fish_pattern": String(fish.get("pattern", "steady")),
		"fish_depth_min_preference": float(fish.get("depth_min", 0.0)),
		"fish_depth_max_preference": float(fish.get("depth_max", 0.0)),
		"bait": "sim",
		"line": String(LINE_SETUPS[line_setup]["label"]),
		"hook": String(HOOK_SETUPS[hook_setup]["label"]),
		"float_depth": bait_depth,
		"rod_tier": rod_tier,
		"cast_power": 0.8,
		"cast_distance": 32.0,
		"bite_wait_time": 1.4,
		"hook_success": true,
		"hookset_quality": "solid",
		"hookset_window_remaining": 0.55,
		"fight_duration": 0.0,
		"max_tension": 42.0,
		"min_tension": 42.0,
		"slack_time": 0.0,
		"tension_danger_time": 0.0,
		"line_out_warning_time": 0.0,
		"strike_window_time": 0.0,
		"risk_cue_time": 0.0,
		"line_overload_time": 0.0,
		"line_out_over_time": 0.0,
		"slack_events": 0,
		"max_line_out_ratio": 32.0 / 170.0,
		"max_fish_depth": bait_depth,
		"min_fish_depth": bait_depth,
		"max_abs_fish_side": 0.0,
		"max_abs_rod_aim": 0.0,
		"max_rod_pitch": 0.0,
		"min_rod_pitch": 0.0,
		"avg_depth_match": 1.0,
		"strike_attempts": 0,
		"perfect_hits": 0,
		"result": "started",
		"fail_reason": "",
	}
	if scenario.has("input_actor"):
		active_session["input_actor"] = String(scenario["input_actor"])
		active_session["input_method"] = "agent_controlled_headless_input"
	current_fishing = {
		"phase": "fight",
		"spot": fishing_spots[1],
		"fish": fish,
		"timer": 0.0,
		"wait": 1.4,
		"hook_timer": 0.0,
		"hook_window": 1.0,
		"tension": 42.0,
		"distance": sim_starting_distance,
		"stamina": 100.0,
		"slack": 0.0,
		"line_out": 32.0,
		"line_capacity": 170.0,
		"drag_level": drag_level,
		"cast_distance": 32.0,
		"bottom_depth": bottom_depth,
		"bait_depth": bait_depth,
		"fish_depth": bait_depth,
		"fish_side": 0.0,
		"burst_side": 0.0,
		"burst_timer": 0.0,
		"burst_cooldown": 0.45,
		"strike_window": 0.0,
		"impact": 0.0,
		"perfect_hits": 0,
		"strike_attempts": 0,
		"tension_danger_time": 0.0,
		"line_out_warning_time": 0.0,
		"strike_window_time": 0.0,
		"risk_cue_time": 0.0,
		"line_overload_time": 0.0,
		"line_out_over_time": 0.0,
		"slack_events": 0,
		"slack_active": false,
		"max_line_out_ratio": 32.0 / 170.0,
		"max_fish_depth": bait_depth,
		"min_fish_depth": bait_depth,
		"max_abs_fish_side": 0.0,
		"max_abs_rod_aim": 0.0,
		"max_rod_pitch": 0.0,
		"min_rod_pitch": 0.0,
		"depth_match_sum": 0.0,
		"depth_match_sample_time": 0.0,
		"avg_depth_match": 1.0,
		"reel_time": 0.0,
		"reel_release_time": 0.0,
		"danger_reel_time": 0.0,
		"rod_lift_time": 0.0,
		"side_match_time": 0.0,
		"depth_match_time": 0.0,
		"reel_start_count": 0,
		"reel_release_count": 0,
		"drag_adjustments": 0,
		"was_reeling": false,
		"fight_duration": 0.0,
		"max_tension": 42.0,
		"min_tension": 42.0,
	}
	phase = FishingPhase.FIGHT
	for _step in range(220):
		if phase != FishingPhase.FIGHT:
			break
		var tension: float = float(current_fishing.get("tension", 42.0))
		var desired_pitch: float = 1.0 - (float(current_fishing.get("fish_depth", bait_depth)) / max(0.8, bottom_depth)) * 2.0
		var depth_ratio: float = float(current_fishing.get("fish_depth", bait_depth)) / max(0.8, bottom_depth)
		rod_aim = clampf(float(current_fishing.get("fish_side", 0.0)) * 1.25, -1.0, 1.0)
		rod_pitch = clampf(desired_pitch, -1.0, 1.0)
		rod_lift_pressed = String(fish.get("pattern", "steady")) == "dive" or depth_ratio > 0.68
		if scenario.has("input_actor"):
			var line_ratio_now: float = float(current_fishing.get("line_out", 0.0)) / max(1.0, float(current_fishing.get("line_capacity", 1.0)))
			if tension > 92.0 and drag_level > 1:
				adjust_drag(-1)
			elif line_ratio_now > 0.82 and drag_level < 10:
				adjust_drag(1)
		mouse_reeling = tension < 88.0 and randf() < float(scenario["reel_bias"])
		reeling = mouse_reeling
		if strike_timing_is_hit():
			timing_strike()
		update_fight(0.16)
		if phase == FishingPhase.LANDING:
			landing_timer = 0.0
			try_landing()
	if phase == FishingPhase.FIGHT:
		fail_fishing("overdrag")
	rod_lift_pressed = false


func _run_manual_source_smoke() -> void:
	var before_count := completed_sessions.size()
	telemetry_source_override = ""
	_run_single_balance_sim({"fish_index": 1, "drag": 4, "reel_bias": 0.72})
	if completed_sessions.size() <= before_count:
		push_error("MANUAL_SOURCE_SMOKE_FAILED: no telemetry session was completed")
		get_tree().quit(1)
		return
	var latest_session: Dictionary = completed_sessions[0]
	if String(latest_session.get("source", "")) != "real_input":
		push_error("MANUAL_SOURCE_SMOKE_FAILED: expected real_input session source, got %s" % String(latest_session.get("source", "")))
		get_tree().quit(1)
		return
	var latest_row := _read_latest_telemetry_row()
	if latest_row.is_empty():
		push_error("MANUAL_SOURCE_SMOKE_FAILED: telemetry file did not contain a session row")
		get_tree().quit(1)
		return
	if String(latest_row.get("source", "")) != "real_input":
		push_error("MANUAL_SOURCE_SMOKE_FAILED: expected real_input telemetry row source, got %s" % String(latest_row.get("source", "")))
		get_tree().quit(1)
		return
	print("MANUAL_SOURCE_SMOKE_OK source=%s result=%s" % [String(latest_row.get("source", "")), String(latest_row.get("result", ""))])
	get_tree().quit(0)


func _read_latest_telemetry_row() -> Dictionary:
	if not FileAccess.file_exists(telemetry_path):
		return {}
	var file := FileAccess.open(telemetry_path, FileAccess.READ)
	if file == null:
		return {}
	var latest_line := ""
	while not file.eof_reached():
		var line := file.get_line().strip_edges()
		if line != "":
			latest_line = line
	if latest_line == "":
		return {}
	var parsed = JSON.parse_string(latest_line)
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	return parsed


func _seed_smoke_failure_session(reason: String) -> void:
	var smoke_fish: Dictionary = fish_catalog[1].duplicate(true)
	smoke_fish["habitat"] = "lake"
	smoke_fish["size"] = 24
	smoke_fish["dir"] = 1.0
	active_session = {
		"source": "smoke",
		"fish_id": String(smoke_fish["name"]),
		"fish_pattern": String(smoke_fish.get("pattern", "steady")),
		"fish_depth_min_preference": float(smoke_fish.get("depth_min", 0.0)),
		"fish_depth_max_preference": float(smoke_fish.get("depth_max", 0.0)),
		"bait": "worm",
		"line": String(LINE_SETUPS[line_setup]["label"]),
		"hook": String(HOOK_SETUPS[hook_setup]["label"]),
		"float_depth": float_depth_m,
		"rod_tier": rod_tier,
		"cast_power": 0.72,
		"cast_distance": 24.0,
		"bite_wait_time": 1.4,
		"hook_success": reason != "missed_hookset",
		"hookset_quality": "late" if reason == "missed_hookset" else "solid",
		"hookset_window_remaining": 0.18 if reason == "missed_hookset" else 0.55,
		"fight_duration": 3.6,
		"max_tension": 128.0 if reason == "line_break" else 74.0,
		"min_tension": 4.0 if reason == "slack_lost" else 32.0,
		"slack_time": 4.8 if reason == "slack_lost" else 0.0,
		"max_fish_depth": 1.8,
		"min_fish_depth": 1.0,
		"max_abs_fish_side": 0.35,
		"max_abs_rod_aim": 0.0,
		"max_rod_pitch": 0.0,
		"min_rod_pitch": 0.0,
		"avg_depth_match": 1.0,
		"result": "started",
		"fail_reason": "",
	}
	current_fishing = {
		"fish": smoke_fish,
		"tension": float(active_session["max_tension"]),
		"distance": 80.0,
		"stamina": 70.0,
		"slack": float(active_session["slack_time"]),
		"fight_duration": float(active_session["fight_duration"]),
		"max_tension": float(active_session["max_tension"]),
		"min_tension": float(active_session["min_tension"]),
		"max_abs_rod_aim": 0.0,
		"max_rod_pitch": 0.0,
		"min_rod_pitch": 0.0,
		"avg_depth_match": 1.0,
	}
	phase = FishingPhase.FIGHT


func _create_world_tilemap() -> void:
	world_tilemap = WorldTileMapRendererScript.new()
	world_tilemap.name = "WorldTileMap"
	world_tilemap.z_index = Z_TILEMAP
	world_tilemap.show_behind_parent = true
	add_child(world_tilemap)
	if world_tilemap.has_method("setup"):
		world_tilemap.call("setup")
	world_props = WorldPropRendererScript.new()
	world_props.name = "WorldProps"
	world_props.z_index = Z_PROPS_V07
	world_props.show_behind_parent = true
	add_child(world_props)
	if world_tilemap.has_method("get_map_data") and world_props.has_method("setup"):
		world_props.call("setup", world_tilemap.call("get_map_data"))
	world_water_overlays = WorldMapOverlayRendererScript.new()
	world_water_overlays.name = "WorldWaterOverlays"
	world_water_overlays.z_index = Z_WATER_OVERLAY
	world_water_overlays.show_behind_parent = true
	add_child(world_water_overlays)
	if world_tilemap.has_method("get_map_data") and world_water_overlays.has_method("setup"):
		world_water_overlays.call("setup", world_tilemap.call("get_map_data"))
	prop_placement_cursor = PropPlacementCursorScript.new()
	prop_placement_cursor.name = "PropPlacementCursor"
	prop_placement_cursor.visible = false
	add_child(prop_placement_cursor)
	if world_tilemap.has_method("get_map_data") and prop_placement_cursor.has_method("configure_from_map"):
		prop_placement_cursor.call("configure_from_map", world_tilemap.call("get_map_data"))
	# Water depth overlay (toggled with Shift+D)
	var DepthLayerScript := preload("res://scripts/views/WaterDepthLayer.gd")
	depth_overlay = DepthLayerScript.new()
	depth_overlay.name = "WaterDepthOverlay"
	depth_overlay.z_index = Z_DEPTH_DEBUG
	add_child(depth_overlay)
	if world_tilemap.has_method("get_map_data"):
		depth_overlay.call("set_map_data", world_tilemap.call("get_map_data"))
	_cached_map_data = world_tilemap.call("get_map_data") if world_tilemap != null and world_tilemap.has_method("get_map_data") else {}
	# Water surface effect (always-on ripples)
	var SurfaceEffectScript := preload("res://scripts/views/WaterSurfaceEffect.gd")
	water_surface_effect = SurfaceEffectScript.new()
	water_surface_effect.name = "WaterSurfaceEffect"
	water_surface_effect.z_index = Z_WATER_SURFACE
	water_surface_effect.visible = false
	water_surface_effect.set_process(false)
	add_child(water_surface_effect)
	if false and not _cached_map_data.is_empty():
		water_surface_effect.set_map_data(_cached_map_data)
	# RegionSceneHost: RegionMap 인스턴스들이 add_child되는 부모 노드
	region_scene_host = Node2D.new()
	region_scene_host.name = "RegionSceneHost"
	region_scene_host.z_index = Z_REGION_MAP
	add_child(region_scene_host)


func _create_asset_layer() -> void:
	sprite_layer = Node2D.new()
	sprite_layer.name = "SpriteAssetLayer"
	add_child(sprite_layer)

	player_sprite = _make_asset_sprite("PlayerCharacterSprite")
	sprite_layer.add_child(player_sprite)
	sprite_animator.configure(player_sprite, asset_db.get_asset("char_player_cast"))

	fight_fish_sprite = _make_asset_sprite("FightFishSprite")
	sprite_layer.add_child(fight_fish_sprite)

	bobber_sprite = _make_asset_sprite("BobberBiteSprite")
	sprite_layer.add_child(bobber_sprite)
	sprite_animator.configure(bobber_sprite, asset_db.get_asset("bobber_basic_bite"))

	aquarium_prop_sprite = _make_asset_sprite("AquariumPropSprite")
	sprite_layer.add_child(aquarium_prop_sprite)
	sprite_animator.configure(aquarium_prop_sprite, asset_db.get_asset("aquarium_plant_idle"))

	for index in range(12):
		var fish_sprite := _make_asset_sprite("AquariumFishSprite%d" % index)
		sprite_layer.add_child(fish_sprite)
		aquarium_fish_sprites.append(fish_sprite)


func _make_asset_sprite(node_name: String) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.name = node_name
	sprite.visible = false
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	return sprite


func _create_input() -> void:
	fishing_input = FishingInputScript.new()
	add_child(fishing_input)
	fishing_input.cast_charge_started.connect(begin_cast_charge)
	fishing_input.cast_released.connect(release_cast)
	fishing_input.hook_requested.connect(request_hook_action)
	fishing_input.reel_changed.connect(func(pressed: bool): mouse_reeling = pressed)
	fishing_input.rod_lift_changed.connect(func(pressed: bool): rod_lift_pressed = pressed)
	fishing_input.drag_changed.connect(adjust_drag)
	fishing_input.aim_changed.connect(handle_mouse_aim)
	fishing_input.float_depth_changed.connect(adjust_float_depth)
	fishing_input.landing_requested.connect(try_landing)


func _create_casting_system() -> void:
	# Casting visual layer (world-space children: rod, bobber, splash)
	casting_visual_layer = Node2D.new()
	casting_visual_layer.name = "CastingVisualLayer"
	add_child(casting_visual_layer)

	# Rod swing visual
	var rod_visual := preload("res://scripts/fishing/RodSwingVisual.gd").new()
	rod_visual.name = "RodSwingVisual"
	casting_visual_layer.add_child(rod_visual)

	# Bobber projectile
	var bobber := preload("res://scripts/fishing/BobberProjectile.gd").new()
	bobber.name = "BobberProjectile"
	casting_visual_layer.add_child(bobber)

	# Water splash effect
	var splash := preload("res://scripts/fishing/WaterSplashEffect.gd").new()
	splash.name = "WaterSplashEffect"
	casting_visual_layer.add_child(splash)

	# Casting HUD (screen-space: power gauge)
	casting_hud_layer = CanvasLayer.new()
	casting_hud_layer.name = "CastingHudLayer"
	casting_hud_layer.layer = 20
	add_child(casting_hud_layer)

	# Power gauge
	var gauge := preload("res://scripts/ui/CastingPowerGauge.gd").new()
	gauge.name = "CastingPowerGauge"
	casting_hud_layer.add_child(gauge)
	casting_power_gauge = gauge

	# Casting controller
	var CtrlScript := preload("res://scripts/fishing/CastingController.gd")
	var controller = CtrlScript.new()
	controller.name = "CastingController"
	controller.call("setup", rod_visual, bobber, splash, gauge)
	controller.cast_sequence_finished.connect(_on_cast_sequence_finished)
	add_child(controller)
	casting_controller = controller


func _process(delta: float) -> void:
	session_seconds += delta
	camera_pan_tween = maxf(0.0, camera_pan_tween - delta)
	if main_menu_visible:
		_update_ui()
		queue_redraw()
		return
	if phase == FishingPhase.NONE and view_mode == ViewMode.FISHERY:
		_update_player(delta)
	update_cast_charge(delta)
	_update_fishing(delta)
	# Phase 7: Interest Area 시각 상태 갱신 (fade in/out, stale 감지)
	if interest_visual_state != null:
		interest_visual_state.update(delta)
	if online_mode != OnlineMode.CLIENT:
		gold += income_per_second() * delta
	autosave_timer += delta
	if autosave_timer >= 8.0 and online_mode != OnlineMode.CLIENT:
		save_game()
		autosave_timer = 0.0
	_update_asset_sprites()
	_update_ui()
	_update_depth_gauge()
	# 온라인: 주기적으로 입력 전송
	if online_mode == OnlineMode.CLIENT and snap_interpolator != null:
		_send_online_input()
		# Phase 12c: Update player count & status
		var all_players: Dictionary = snap_interpolator.call("get_all_players")
		var remote_count := all_players.size()
		# Subtract self if we appear in the snapshot
		var my_pid := multiplayer.get_unique_id() if multiplayer.multiplayer_peer != null else 0
		if all_players.has(str(my_pid)):
			remote_count -= 1
		if remote_count != _online_player_count:
			_online_player_count = remote_count
			if remote_count > 0:
				status_text = "서버 접속 중 · %d명 온라인" % remote_count
			else:
				status_text = "서버 접속 중 · 혼자입니다"
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if main_menu_visible:
		handle_main_menu_input(event)
		return
	if fishing_input != null and fishing_input.process_input(event, phase, view_mode, true):
		return
	if event is InputEventKey:
		var key_event := event as InputEventKey
		var key: int = key_event.keycode
		if event.pressed and not event.echo:
			if key == KEY_F or key == KEY_ENTER:
				primary_action()
			elif key == KEY_SPACE:
				if phase == FishingPhase.HOOK:
					set_hook()
				elif phase == FishingPhase.WAITING:
					buffer_hook_input()
				elif phase == FishingPhase.FIGHT:
					timing_strike()
					if online_mode == OnlineMode.CLIENT:
						_strike_triggered = true
				reeling = true
			elif key == KEY_Q:
				cycle_bait(-1)
			elif key == KEY_E:
				cycle_bait(1)
			elif key == KEY_R:
				upgrade_rod()
			elif key == KEY_B:
				if view_mode == ViewMode.AQUARIUM:
					breed_first_compatible_pair()
				else:
					buy_bait()
			elif key == KEY_N and view_mode == ViewMode.AQUARIUM:
				cycle_breeding_parent(0, 1)
			elif key == KEY_M and view_mode == ViewMode.AQUARIUM:
				cycle_breeding_parent(1, 1)
			elif key == KEY_V:
				if post_catch_reward_pending() or view_mode == ViewMode.AQUARIUM:
					exhibit_first_bag_fish()
			elif key == KEY_G:
				sell_bag()
			elif key == KEY_D and event.shift_pressed:
				if depth_overlay != null and depth_overlay.has_method("toggle_overlay"):
					depth_overlay.call("toggle_overlay")
			elif key == KEY_F8:
				# Phase 1: 기준 화면 워프 (map polish 9 phases)
				warp_to_reference_screen()
			elif key == KEY_O and view_mode == ViewMode.AQUARIUM:
				sell_latest_offspring()
			elif key == KEY_Z:
				cycle_line()
			elif key == KEY_X:
				cycle_hook()
			elif key == KEY_C:
				adjust_float_depth(-0.5 if key_event.shift_pressed else 0.5)
			elif key == KEY_1:
				set_view(ViewMode.FISHERY)
			elif key == KEY_2:
				set_view(ViewMode.AQUARIUM)
			elif key == KEY_3:
				set_view(ViewMode.COLLECTION)
			elif key == KEY_4:
				set_view(ViewMode.ASSET_REVIEW)
			elif key == KEY_5:
				cycle_region()
			elif key == KEY_TAB:
				set_view((view_mode + 1) % VIEW_NAMES.size())
			elif key == KEY_ESCAPE:
				_cancel_casting_if_active()
				save_game()
				main_menu_visible = true
				menu_status_text = "진행 상황을 저장했습니다"
		elif not event.pressed and key == KEY_SPACE:
			reeling = false


func _draw() -> void:
	var size := get_viewport_rect().size
	if main_menu_visible:
		_draw_main_menu(size)
		return
	if view_mode == ViewMode.FISHERY:
		if phase == FishingPhase.NONE or camera_mode == CameraMode.FISHING_THIRD_PERSON:
			_draw_map(size)
		else:
			_draw_first_person(size)
			if phase == FishingPhase.AIMING:
				_draw_cast_aim(size)
	elif view_mode == ViewMode.AQUARIUM:
		_draw_aquarium(size)
	elif view_mode == ViewMode.COLLECTION:
		_draw_collection(size)
	else:
		_draw_asset_review(size)
	_draw_global_ui_chrome(size)


func _update_asset_sprites() -> void:
	_hide_asset_sprites()
	_update_world_tilemap_visibility()
	if main_menu_visible:
		return
	var size := get_viewport_rect().size
	if view_mode == ViewMode.AQUARIUM:
		_update_aquarium_asset_sprites(size)
	elif view_mode == ViewMode.FISHERY:
		_update_player_asset_sprite(size)
		if not current_fishing.is_empty():
			_update_fishing_asset_sprites(size)


func _hide_asset_sprites() -> void:
	if player_sprite != null:
		player_sprite.visible = false
	if fight_fish_sprite != null:
		fight_fish_sprite.visible = false
	if bobber_sprite != null:
		bobber_sprite.visible = false
	if aquarium_prop_sprite != null:
		aquarium_prop_sprite.visible = false
	for sprite in aquarium_fish_sprites:
		sprite.visible = false


func _update_world_tilemap_visibility() -> void:
	if world_tilemap == null:
		return
	var show_map := not main_menu_visible and view_mode == ViewMode.FISHERY and (phase == FishingPhase.NONE or camera_mode == CameraMode.FISHING_THIRD_PERSON)
	world_tilemap.visible = show_map and world_tilemap.has_method("is_ready") and bool(world_tilemap.call("is_ready"))
	if world_tilemap.visible:
		world_tilemap.call("set_camera", camera_pos)
	if world_props != null:
		world_props.visible = show_map and world_props.has_method("is_ready") and bool(world_props.call("is_ready"))
		if world_props.visible:
			world_props.call("set_camera", camera_pos)
	if world_water_overlays != null:
		world_water_overlays.visible = show_map and world_water_overlays.has_method("is_ready") and bool(world_water_overlays.call("is_ready"))
		if world_water_overlays.visible:
			world_water_overlays.call("set_camera", camera_pos)
	if prop_placement_cursor != null and prop_placement_cursor.has_method("set_camera"):
		prop_placement_cursor.call("set_camera", camera_pos)


func main_menu_options() -> Array:
	return [
		{"id": "new", "label": "새게임", "enabled": true, "hint": "처음부터 낚시터로 들어갑니다"},
		{"id": "continue", "label": "이어하기", "enabled": has_save_game(), "hint": "저장된 수족관과 장비로 계속합니다"},
		{"id": "online", "label": "온라인 접속", "enabled": true, "hint": "서버 %s:%d · 접속해서 다른 낚시꾼과 만납니다" % [server_host, server_port]},
		{"id": "asset_review", "label": "에셋 보기", "enabled": true, "hint": "현재 적용된 PNG/Sprite 에셋을 검수합니다"},
		{"id": "quit", "label": "종료", "enabled": true, "hint": "게임을 닫습니다"},
	]


func handle_main_menu_input(event: InputEvent) -> void:
	var options := main_menu_options()
	if event is InputEventKey:
		var key_event := event as InputEventKey
		if not key_event.pressed or key_event.echo:
			return
		match key_event.keycode:
			KEY_DOWN, KEY_S:
				menu_index = next_enabled_menu_index(1)
			KEY_UP, KEY_W:
				menu_index = next_enabled_menu_index(-1)
			KEY_ENTER, KEY_SPACE, KEY_F:
				activate_menu_option(String(options[menu_index]["id"]))
			KEY_ESCAPE:
				activate_menu_option("quit")
	elif event is InputEventMouseMotion:
		var mouse_event := event as InputEventMouseMotion
		for index in range(options.size()):
			if bool(options[index]["enabled"]) and menu_button_rect(index, get_viewport_rect().size).has_point(mouse_event.position):
				menu_index = index
	elif event is InputEventMouseButton:
		var button_event := event as InputEventMouseButton
		if button_event.pressed and button_event.button_index == MOUSE_BUTTON_LEFT:
			for index in range(options.size()):
				if bool(options[index]["enabled"]) and menu_button_rect(index, get_viewport_rect().size).has_point(button_event.position):
					menu_index = index
					activate_menu_option(String(options[index]["id"]))


func next_enabled_menu_index(direction: int) -> int:
	var options := main_menu_options()
	var next := menu_index
	for _step in range(options.size()):
		next = (next + direction + options.size()) % options.size()
		if bool(options[next]["enabled"]):
			return next
	return menu_index


func activate_menu_option(option_id: String) -> void:
	match option_id:
		"new":
			start_new_game()
		"continue":
			if load_game():
				main_menu_visible = false
				menu_status_text = "저장된 진행을 불러왔습니다"
			else:
				menu_status_text = "저장된 진행이 없습니다"
		"asset_review":
			main_menu_visible = false
			set_view(ViewMode.ASSET_REVIEW)
			status_text = "에셋 검수 화면"
		"online":
			_connect_online()
		"quit":
			get_tree().quit()


func _connect_online() -> void:
	if online_mode == OnlineMode.CLIENT:
		_disconnect_online()
		return
	if network_client == null:
		network_client = NetworkClientScript.new()
		add_child(network_client)
		network_client.connected_to_server.connect(_on_online_connected)
		network_client.connection_failed.connect(_on_online_failed)
		network_client.disconnected_from_server.connect(_on_online_disconnected)
	if snap_interpolator == null:
		snap_interpolator = SnapshotInterpolatorScript.new()
	var host := server_host
	var port := server_port
	menu_status_text = "서버 %s:%d 에 접속하는 중..." % [host, port]
	if not network_client.connect_to_server(host, port):
		menu_status_text = "서버 접속 실패"

func _on_online_connected() -> void:
	online_mode = OnlineMode.CLIENT
	main_menu_visible = false
	menu_status_text = ""
	status_text = "서버에 접속했습니다"
	start_new_game()

func _on_online_failed() -> void:
	menu_status_text = "서버 접속에 실패했습니다"

func _on_online_disconnected() -> void:
	online_mode = OnlineMode.OFFLINE
	menu_status_text = "서버 연결이 끊어졌습니다"
	main_menu_visible = true

func _disconnect_online() -> void:
	if network_client != null:
		network_client.disconnect_from_server()
	online_mode = OnlineMode.OFFLINE
	snap_interpolator = null


func _send_online_input() -> void:
	if not network_client or not network_client.connected:
		return
	var dir := [0.0, 0.0]
	if Input.is_key_pressed(KEY_W):
		dir[1] = -1.0
	if Input.is_key_pressed(KEY_S):
		dir[1] = 1.0
	if Input.is_key_pressed(KEY_A):
		dir[0] = -1.0
	if Input.is_key_pressed(KEY_D):
		dir[0] = 1.0
	var actions := []
	if Input.is_key_pressed(KEY_F):
		actions.append("cast")
	if Input.is_key_pressed(KEY_SPACE):
		actions.append("reel")
	# 빈 입력은 전송하지 않음 (트래픽 절약)
	if dir == [0.0, 0.0] and actions.is_empty():
		return
	var command := {GameStateScript.C_MOVE_DIR: dir}
	if actions.size() > 0:
		command[GameStateScript.C_ACTIONS] = actions
	# Phase 5: 전투 입력 (서버 권위 fight)
	if phase == FishingPhase.FIGHT:
		var fight_cmd := {
			"rod_aim": rod_aim,
			"rod_pitch": rod_pitch,
			"reeling": reeling or Input.is_key_pressed(KEY_SPACE),
			"reel_burst": reel_burst,
			"strike": _strike_triggered,
		}
		command["fight"] = fight_cmd
		_strike_triggered = false
	rpc_id(1, "submit_input", command)


# 서버로부터 월드 스냅샷 수신 (ServerWorld.rpc 호출)
# 서버로부터 월드 스냅샷 수신 (ServerWorld.rpc 호출)
@rpc("authority", "unreliable")
func receive_world_snapshot(snapshot: Dictionary) -> void:
	var my_peer_id := multiplayer.get_unique_id() if multiplayer.multiplayer_peer != null else 0
	var my_key := str(my_peer_id)

	# 0.1 Phase 7: Interest Area (player_count) 추출 — _interest 비어도 처리 (0명이면 키 자체가 안 옴)
	var interest_data: Dictionary = {}
	if snapshot.has("_interest"):
		interest_data = snapshot["_interest"]
		snapshot.erase("_interest")

	# 0. 핫스팟 데이터 추출 (snapshot에 포함된 경우)
	if snapshot.has("_hotspots"):
		server_hotspots = snapshot["_hotspots"]
		snapshot.erase("_hotspots")
		if interest_visual_state != null:
			interest_visual_state.apply_snapshot(server_hotspots, interest_data)

	# Phase 5: 전투 상태 추출 (서버 권위)
	if snapshot.has("_fight"):
		var fight_data: Dictionary = snapshot["_fight"].get(str(my_peer_id), {})
		if not fight_data.is_empty() and fight_data.get("active", false):
			_apply_server_fight_state(fight_data)
			_server_fight_active = true
		else:
			_server_fight_active = false
		snapshot.erase("_fight")
	else:
		_server_fight_active = false

	# 1. 내 캐릭터 위치: 서버 authoritative (client-side prediction + reconciliation)
	if snapshot.has(my_key):
		var my_data: Dictionary = snapshot[my_key]
		GameStateScript.apply_network(self, my_data)
		# Phase 10: 서버 인벤토리 → 로컬 HUD 반영
		if my_data.has("_inv"):
			var inv_data: Dictionary = my_data["_inv"]
			gold = float(inv_data.get("gold", gold))
			if inv_data.get("bait", {}) is Dictionary:
				bait = inv_data["bait"]
			selected_bait = String(inv_data.get("selected_bait", selected_bait))
			rod_tier = int(inv_data.get("rod_tier", rod_tier))
			line_setup = int(inv_data.get("line_setup", line_setup))
			hook_setup = int(inv_data.get("hook_setup", hook_setup))
		if my_data.has("_bag"):
			var bag_data: Dictionary = my_data["_bag"]
			# bag count/value from server — currently we still track bag locally
			# for display. Server authoritative bag is in inventory save.

	# 2. 나머지 원격 플레이어는 snap_interpolator로 전달 (보간 렌더링용)
	if snap_interpolator != null:
		var remote_snapshot: Dictionary = {}
		for key in snapshot.keys():
			if key != my_key:
				remote_snapshot[key] = snapshot[key]
		snap_interpolator.call("apply_snapshot", remote_snapshot)

	# 3. snap_interpolator 업데이트
	if snap_interpolator != null:
		snap_interpolator.call("update", get_process_delta_time())


func _draw_remote_players() -> void:
	if snap_interpolator == null:
		return
	var remotes: Dictionary = snap_interpolator.call("get_all_players")
	var my_peer_id := multiplayer.get_unique_id() if multiplayer.multiplayer_peer != null else 0
	for peer_key in remotes.keys():
		var pid := int(peer_key)
		if pid == my_peer_id:
			continue
		var player: Dictionary = remotes.get(peer_key, {})
		if player.is_empty():
			continue
		var pos: Vector2 = snap_interpolator.call("get_render_pos", pid)
		if pos == Vector2.ZERO:
			continue
		var p := _screen(pos)
		var state: Dictionary = player.get("state", {})
		var facing := float(state.get("facing", 1.0))
		var phase := int(state.get("phase", 0))
		var is_moving := bool(state.get("is_moving", false))
		var name_tag := String(state.get("display_name", "P%d" % pid))
		var color: Color = remote_player_colors.get(pid, Color("#44ccff"))
		
		# Phase-based color tint
		var phase_tint := Color.WHITE
		match phase:
			3, 4:  # WAITING, HOOK
				phase_tint = Color(1.0, 0.9, 0.4)
			5:  # FIGHT
				phase_tint = Color(1.0, 0.6, 0.3)
		
		# Draw player figure
		var body_color := color * phase_tint
		var head_color := color.lightened(0.3) * phase_tint
		
		# Body (torso)
		draw_circle(p, 14, body_color)
		# Head
		draw_circle(p + Vector2(0, -22), 10, head_color)
		# Facing indicator (eyes/nose dot)
		var face_dir := facing * 4.0
		draw_circle(p + Vector2(face_dir, -24), 3, Color("#222222"))
		# Feet when moving
		if is_moving:
			draw_circle(p + Vector2(-5, 16), 4, body_color.darkened(0.2))
			draw_circle(p + Vector2(5, 16), 4, body_color.darkened(0.2))
		
		# Rod tool when fishing
		if phase >= 2 and phase <= 5:  # CASTING through FIGHT
			var rod_base := p + Vector2(0, -8)
			var rod_tip := rod_base + Vector2(facing * 14, -24)
			draw_line(rod_base, rod_tip, Color("#8B4513"), 3.0)
			# Line hanging from rod tip
			var line_end := rod_tip + Vector2(facing * -2, 20)
			draw_line(rod_tip, line_end, Color("#aaaaaa"), 1.5)
		
		# Name tag
		draw_string(ThemeDB.fallback_font, p + Vector2(-40, -38), fit_text_to_width(name_tag, 80, 11), HORIZONTAL_ALIGNMENT_CENTER, 80, 11, Color("#fffaf0"))
		# Phase label
		var phase_labels := ["", "조준", "캐스팅", "대기", "바이트", "전투"]
		if phase > 0 and phase < phase_labels.size():
			draw_string(ThemeDB.fallback_font, p + Vector2(-40, -48), phase_labels[phase], HORIZONTAL_ALIGNMENT_LEFT, 80, 10, Color("#fff3a3"))


func _draw_hotspots() -> void:
	if server_hotspots.is_empty():
		return
	var t := Time.get_ticks_msec() * 0.003  # animation phase
	for hid in server_hotspots.keys():
		var h: Dictionary = server_hotspots[hid]
		if not h.get("a", false):
			continue
		var pos_arr: Array = h.get("p", [0, 0])
		var pos := Vector2(float(pos_arr[0]), float(pos_arr[1]))
		var p := _screen(pos)
		var remaining := float(h.get("r", 0.0))
		var alpha := clampf(remaining / 30.0, 0.3, 1.0)
		
		# Pulsing glow
		var pulse := 0.7 + 0.3 * sin(t + hid.hash())
		var hotspot_color := Color(1.0, 0.85, 0.2, alpha * pulse)
		var glow_radius := 24.0 + 4.0 * sin(t * 1.3 + hid.hash() * 0.7)
		
		# Outer glow
		draw_circle(p, glow_radius, Color(hotspot_color.r * 0.4, hotspot_color.g * 0.4, 0.0, alpha * 0.3 * pulse))
		# Middle ring
		draw_circle(p, 16, Color(hotspot_color.r, hotspot_color.g, hotspot_color.b, alpha * 0.5))
		# Core
		draw_circle(p, 10, hotspot_color)
		# Center
		draw_circle(p, 4, Color(1.0, 1.0, 1.0, alpha * pulse))
		
		var time_str := "%.0fs" % remaining
		draw_string(ThemeDB.fallback_font, p + Vector2(-20, -28), time_str, HORIZONTAL_ALIGNMENT_LEFT, 40, 10, Color("#fffaf0"))


func _draw_interest_areas() -> void:
	## Phase 7: 핫스팟 주변 사람 몰림(Interest Area) 시각화.
	## tier 색상으로 "여기 지금 사람 많다" 신호 제공. 기존 hotspot marker 위에 추가 렌더.
	if interest_visual_state == null:
		return
	var items: Array = interest_visual_state.get_draw_items()
	if items.is_empty():
		return
	var font := ThemeDB.fallback_font
	for it in items:
		var pos: Vector2 = it["pos"]
		var radius: float = float(it["radius"])
		if radius <= 0.0:
			continue
		var p := _screen(pos)
		var base_color: Color = InterestAreaVisualState.color_for_tier(int(it["tier"]))
		var a: float = clampf(float(it["alpha"]), 0.0, 1.0)
		# 외부 테두리 호 (반경 그대로)
		var ring_alpha: float = a * 0.55
		draw_arc(p, radius, 0.0, TAU, 48, Color(base_color.r, base_color.g, base_color.b, ring_alpha), 2.0)
		# 내부 반투명 채움 (반경 60%)
		var fill_color := Color(base_color.r, base_color.g, base_color.b, a * 0.18)
		draw_circle(p, radius * 0.6, fill_color)
		# tier 변화 시 펄스 호 (반경 1.0~1.25)
		var pulse: float = float(it.get("pulse", 0.0))
		if pulse > 0.0:
			var pulse_r := radius * (1.0 + pulse * 0.25)
			draw_arc(p, pulse_r, 0.0, TAU, 36, Color(base_color.r, base_color.g, base_color.b, a * 0.7), 1.5)
		# zone_id + count 라벨
		var zone_id: String = String(it.get("zone_id", ""))
		if zone_id != "":
			draw_string(font, p + Vector2(0, -radius - 10), zone_id, HORIZONTAL_ALIGNMENT_CENTER, 140, 11, Color(1, 1, 1, a * 0.9))


# ===== Phase 7.5: Interest Area 사운드 큐 =====
func _on_interest_sound_cue(type: String, hid: int) -> void:
	## InterestAreaVisualState에서 emit된 사운드 cue를 pool player로 재생.
	## type: "attention", "decline", "gone"
	match type:
		"attention":
			_play_interest_sfx(_sfx_interest_attention, -6.0, 0.9)
		"decline":
			_play_interest_sfx(_sfx_interest_decline, -10.0, 0.85)
		"gone":
			_play_interest_sfx(_sfx_interest_gone, -8.0, 0.8)


func _play_interest_sfx(stream: AudioStreamWAV, volume: float, pitch: float) -> void:
	## pool에서 idle player 찾아 재생. 모두 busy면 가장 오래된 player를 재사용.
	var player: AudioStreamPlayer = null
	for ap in _sfx_interest_players:
		if not ap.playing:
			player = ap
			break
	if player == null:
		player = _sfx_interest_players[0]  # fallback: 첫 번째 재사용
	player.stream = stream
	player.volume_db = volume
	player.pitch_scale = pitch
	player.play()


func _apply_server_fight_state(fight_data: Dictionary) -> void:
	## Phase 5: 서버 권위 전투 상태를 current_fishing에 적용
	if fight_data.get("done", false):
		# 중복 완료 처리 방지 (서버가 완료 상태를 재전송할 경우)
		if current_fishing.is_empty() or phase != FishingPhase.FIGHT:
			return
		var result := String(fight_data.get("result", ""))
		if result == "caught":
			finish_fishing()
		else:
			fail_fishing(result)
		return
	# current_fishing에 서버 상태 덮어쓰기 (HUD 렌더링이 이 dict를 읽음)
	current_fishing["tension"] = fight_data.get("tension", float(current_fishing.get("tension", 0.0)))
	current_fishing["distance"] = fight_data.get("distance", float(current_fishing.get("distance", 120.0)))
	current_fishing["stamina"] = fight_data.get("stamina", float(current_fishing.get("stamina", 100.0)))
	current_fishing["slack"] = fight_data.get("slack", float(current_fishing.get("slack", 0.0)))
	current_fishing["fish_side"] = fight_data.get("fish_side", float(current_fishing.get("fish_side", 0.0)))
	current_fishing["fish_depth"] = fight_data.get("fish_depth", float(current_fishing.get("fish_depth", 1.5)))
	current_fishing["bottom_depth"] = fight_data.get("bottom_depth", float(current_fishing.get("bottom_depth", 3.0)))
	current_fishing["impact"] = fight_data.get("impact", float(current_fishing.get("impact", 0.0)))
	current_fishing["strike_window"] = fight_data.get("strike_window", float(current_fishing.get("strike_window", 0.0)))
	current_fishing["line_strength"] = fight_data.get("line_strength", float(current_fishing.get("line_strength", 104.0)))
	# Phase 8d: 서버 벡터 상태 적용 (fallback, 없으면 기존 scalar 사용)
	if fight_data.has("lure_pos"):
		current_fishing["lure_pos"] = fight_data["lure_pos"]
	if fight_data.has("fish_pos"):
		current_fishing["fish_pos"] = fight_data["fish_pos"]
	if fight_data.has("line_vector"):
		current_fishing["line_vector"] = fight_data["line_vector"]
	if fight_data.has("tension_vector"):
		current_fishing["tension_vector"] = fight_data["tension_vector"]
	var server_fish: Dictionary = fight_data.get("fish", {})
	if not server_fish.is_empty():
		current_fishing["fish"] = server_fish
	if phase != FishingPhase.FIGHT:
		phase = FishingPhase.FIGHT
		status_text = "%s 와의 전투 시작!" % current_fishing["fish"].get("name", "???")


func menu_button_rect(index: int, size: Vector2) -> Rect2:
	var layout := main_menu_layout(size)
	var button_step := float(layout["button_step"])
	return Rect2(Vector2(float(layout["button_x"]), float(layout["button_y"]) + float(index) * button_step), Vector2(float(layout["button_w"]), float(layout["button_h"])))


func main_menu_layout(size: Vector2) -> Dictionary:
	var button_count := main_menu_options().size()
	var button_h := 50.0
	var button_gap := 10.0
	var status_h := 76.0
	var status_y := maxf(560.0, size.y - status_h - 42.0)
	var title_bottom := minf(size.y * 0.32, 260.0)
	var total_buttons_h := float(button_count) * button_h + float(maxi(0, button_count - 1)) * (button_h + button_gap - button_h)
	var button_y := maxf(title_bottom + 28.0, status_y - 24.0 - total_buttons_h)
	var button_w := minf(280.0, maxf(220.0, size.x * 0.20))
	var left_x := maxf(36.0, size.x * 0.08)
	return {
		"button_x": left_x + maxf(0.0, button_w * 0.55),
		"button_y": button_y,
		"button_w": button_w,
		"button_h": button_h,
		"button_step": button_h + button_gap,
		"status": Rect2(Vector2(left_x + 24.0, status_y), Vector2(minf(520.0, maxf(360.0, size.x * 0.34)), status_h)),
	}


func has_save_game() -> bool:
	return SaveManagerScript.has_save_game(save_path)


func start_new_game() -> void:
	reset_game_state()
	main_menu_visible = false
	menu_status_text = "새 게임을 시작했습니다"
	status_text = "낚시 포인트로 이동하세요"
	save_game()


func reset_game_state() -> void:
	view_mode = ViewMode.FISHERY
	phase = FishingPhase.NONE
	apply_region("base")
	player_pos = Vector2(260, 420)
	player_facing = 1.0
	camera_pos = Vector2.ZERO
	gold = 80.0
	bait = {"worm": 10, "shrimp": 4, "minnow": 2, "lure": 3}
	selected_bait = "worm"
	rod_tier = 1
	line_setup = 1
	hook_setup = 1
	float_depth_m = 1.2
	bag.clear()
	aquarium.clear()
	discovered.clear()
	discovered_by_region = {"base": []}
	tank_limit = 4
	current_fishing = {}
	reeling = false
	mouse_reeling = false
	rod_lift_pressed = false
	drag_level = 4
	metrics = {
		"caught": 0,
		"failed": 0,
		"exhibited": 0,
		"sold": 0,
		"rare": 0,
		"earned": 0,
		"visited": {},
		"log": [],
	}


func save_game() -> void:
	if online_mode == OnlineMode.CLIENT:
		return  # server handles persistence
	store_current_region_discovery()
	var state := _build_save_state()
	SaveManagerScript.save_game(state, save_path)
	_sync_supabase(state)


# Phase 6: Supabase 로그인 (player_name으로)
func init_supabase(player_name: String) -> void:
	if _supabase != null:
		return
	_supabase = SupabaseClientScript.new()
	add_child(_supabase)
	_supabase.login_completed.connect(_on_supabase_login)
	_supabase.login(player_name)


func _on_supabase_login(success: bool, player_id: String, player_data: Dictionary) -> void:
	if not success:
		push_log("Supabase: 로그인 실패 (로컬 저장 유지)")
		return
	_supabase_player_id = player_id
	push_log("Supabase: 로그인 성공 (%s)" % player_data.get("player_name", ""))


func _sync_supabase(state: Dictionary) -> void:
	if _supabase == null or _supabase_player_id == "":
		return
	var player_data := {
		gold = state.get("gold", 80.0),
		rod_tier = state.get("rod_tier", 1),
		line_setup = state.get("line_setup", "light"),
		drag_level = state.get("drag_level", 5),
		bait_index = state.get("bait_index", 0),
	}
	_supabase.save_player(_supabase_player_id, player_data)


func _sync_supabase_fish(fish_data: Dictionary) -> void:
	if _supabase == null or _supabase_player_id == "":
		return
	_supabase.save_fish(_supabase_player_id, fish_data)


func _build_save_state() -> Dictionary:
	return {
		"version": 2,
		"gold": gold,
		"bait": bait,
		"selected_bait": selected_bait,
		"rod_tier": rod_tier,
		"line_setup": line_setup,
		"hook_setup": hook_setup,
		"float_depth_m": float_depth_m,
		"tank_limit": tank_limit,
		"active_region_key": active_region_key,
		"current_map_key": current_map_key,
		"map_positions": SaveManagerScript.serialize_map_positions(map_positions),
		"player_pos": [player_pos.x, player_pos.y],
		"bag": serialize_fish_list(bag),
		"aquarium": serialize_fish_list(aquarium),
		"discovered": discovered,
		"discovered_by_region": discovered_by_region,
		"metrics": metrics,
	}





func load_game() -> bool:
	var data: Dictionary = SaveManagerScript.load_game(save_path)
	if data.is_empty():
		return false
	var version := int(data.get("version", 1))
	reset_game_state()
	var saved_region := String(data.get("active_region_key", "base"))
	var saved_map_key := String(data.get("current_map_key", ""))
	if saved_map_key == "":
		# v1 → v2 마이그레이션: v1은 map_key 개념 없음, region_key로 폴백
		saved_map_key = _v1_to_v2_map_key(saved_region)
	if not DataDBScript.is_map_selection_key(saved_map_key):
		saved_map_key = "base"
	if saved_region != "base" and not apply_region(saved_region):
		apply_region("base")
	# P0-9: v2에서 저장된 current_map_key가 active_region과 다를 수 있음 → load_map_selection으로 통일
	if version >= 2 and saved_map_key != current_map_key:
		load_map_selection(saved_map_key)
	gold = float(data.get("gold", gold))
	if data.get("bait", {}) is Dictionary:
		bait = data["bait"]
	selected_bait = String(data.get("selected_bait", selected_bait))
	rod_tier = int(data.get("rod_tier", rod_tier))
	line_setup = clampi(int(data.get("line_setup", line_setup)), 0, LINE_SETUPS.size() - 1)
	hook_setup = clampi(int(data.get("hook_setup", hook_setup)), 0, HOOK_SETUPS.size() - 1)
	float_depth_m = float(data.get("float_depth_m", float_depth_m))
	tank_limit = int(data.get("tank_limit", tank_limit))
	var pos = data.get("player_pos", [])
	if pos is Array and pos.size() >= 2:
		player_pos = Vector2(float(pos[0]), float(pos[1]))
	# P0-9: map_positions 복원
	if version >= 2 and data.get("map_positions", {}) is Dictionary:
		map_positions = SaveManagerScript.deserialize_map_positions(data["map_positions"])
	# v1 player_pos는 current_map_key 위치로 매핑
	if version == 1 and not pos is Array:
		pass
	elif version == 1 and pos is Array and pos.size() >= 2:
		# v1의 player_pos는 현재 맵 위치로 사용
		map_positions[saved_map_key] = player_pos
	if data.get("bag", []) is Array:
		bag = deserialize_fish_list(data["bag"])
	if data.get("aquarium", []) is Array:
		aquarium = deserialize_fish_list(data["aquarium"])
	if data.get("discovered_by_region", {}) is Dictionary:
		discovered_by_region = data["discovered_by_region"]
	if data.get("discovered", []) is Array:
		discovered_by_region[active_region_key] = data["discovered"]
		restore_current_region_discovery()
	if data.get("metrics", {}) is Dictionary:
		metrics = data["metrics"]
	status_text = "저장된 진행을 불러왔습니다 (v%d → v2)" % version if version < 2 else "저장된 진행을 불러왔습니다"
	return true




func _v1_to_v2_map_key(region_key: String) -> String:
	# v1은 "base"/"equatorial"/"mid_latitude"/"polar"을 region_key로 사용
	# v2의 map_key는 같은 4개 값
	if DataDBScript.is_map_selection_key(region_key):
		return region_key
	return "base"


func serialize_fish_list(items: Array) -> Array:
	var output := []
	for fish in items:
		if fish is Dictionary:
			output.append(serialize_fish(fish))
	return output


func serialize_fish(fish: Dictionary) -> Dictionary:
	return FishSpeciesScript.individual_save_record(ensure_fish_individual_fields(fish))


func deserialize_fish_list(items: Array) -> Array:
	var output := []
	for item in items:
		if item is Dictionary:
			output.append(deserialize_fish(item))
	return output


func deserialize_fish(data: Dictionary) -> Dictionary:
	return ensure_fish_individual_fields(FishSpeciesScript.hydrate_individual(data, fish_catalog))


func ensure_fish_individual_fields(fish: Dictionary) -> Dictionary:
	var result := fish.duplicate(true)
	var species_id := FishSpeciesScript.species_id_for(result)
	result["species_id"] = species_id
	if String(result.get("individual_id", "")) == "":
		var size_part := int(result.get("size", 20))
		var habitat_part := String(result.get("habitat", "wild"))
		result["individual_id"] = "%s_%s_%d_%d" % [species_id, habitat_part, size_part, Time.get_unix_time_from_system()]
	var body_group := FishSpeciesScript.body_group_for_species(species_id)
	if body_group != "" and String(result.get("body_group", "")) == "":
		result["body_group"] = body_group
	var genes: Dictionary = result.get("genes", {})
	if genes.is_empty() and String(result.get("body_group", "")) != "":
		var profile := modular_fish_renderer.get_profile(String(result["body_group"]))
		if not profile.is_empty():
			genes = profile.get("gene_defaults", {})
	result["genes"] = genes
	if not result.has("parents"):
		result["parents"] = []
	if not result.has("generation"):
		result["generation"] = 0
	if not result.has("mutation_flags"):
		result["mutation_flags"] = []
	if not result.has("rarity_score"):
		result["rarity_score"] = 1.0
	if not result.has("aquarium_appeal"):
		result["aquarium_appeal"] = float(result.get("appeal", 1.0))
	return result


func catalog_fish_by_name(name: String) -> Dictionary:
	for fish in fish_catalog:
		if String(fish.get("name", "")) == name:
			return fish.duplicate(true)
	return {}


func _update_player_asset_sprite(size: Vector2) -> void:
	if camera_mode == CameraMode.FISHING_THIRD_PERSON:
		return
	if not (phase == FishingPhase.AIMING or phase == FishingPhase.CASTING):
		return
	var asset: Dictionary = asset_db.get_asset("char_player_cast")
	if asset.is_empty() or player_sprite == null:
		return
	sprite_animator.configure(player_sprite, asset)
	player_sprite.position = Vector2(size.x * 0.82, size.y * 0.78)
	player_sprite.scale = Vector2(1.55, 1.55)
	var action_time := cast_timer + cast_power * 0.55
	if phase == FishingPhase.CASTING:
		action_time += 0.45
	sprite_animator.apply_frame(player_sprite, asset, action_time)
	player_sprite.modulate = Color(1, 1, 1, 0.86)
	player_sprite.visible = true


func _update_aquarium_asset_sprites(size: Vector2) -> void:
	var prop_asset: Dictionary = asset_db.get_asset("aquarium_plant_idle")
	if not prop_asset.is_empty() and aquarium_prop_sprite != null:
		sprite_animator.configure(aquarium_prop_sprite, prop_asset)
		aquarium_prop_sprite.visible = true
		var tank_rect := aquarium_tank_rect(size)
		aquarium_prop_sprite.position = tank_rect.position + Vector2(88, tank_rect.size.y - 58)
		aquarium_prop_sprite.scale = Vector2(1.28, 1.28)
		aquarium_prop_sprite.modulate = Color(1, 1, 1, 0.88)
		sprite_animator.apply_frame(aquarium_prop_sprite, prop_asset, session_seconds)

	for index in range(min(aquarium.size(), aquarium_fish_sprites.size())):
		var fish: Dictionary = aquarium[index]
		var asset: Dictionary = fish_asset(fish)
		if asset.is_empty():
			continue
		var sprite: Sprite2D = aquarium_fish_sprites[index]
		var fish_tank_rect := aquarium_tank_rect(size)
		var cell_width: float = max(1.0, float(asset.get("cell_width", 64)))
		var inner_margin_x: float = maxf(92.0, cell_width * 0.42 + 34.0)
		var swim_width: float = max(1.0, fish_tank_rect.size.x - inner_margin_x * 2.0)
		var lane_count: int = min(7, max(1, aquarium.size()))
		var lane: int = index % lane_count
		var row_wrap: int = int(index / max(1, lane_count))
		var lane_depth: float = float(lane) / maxf(1.0, float(lane_count - 1))
		var species_speed: float = 0.86 + float(index % 3) * 0.07
		var cycle := fmod(session_seconds * 0.042 * float(fish.get("speed", 1.0)) * species_speed + index * 0.137 + row_wrap * 0.071, 1.0)
		var turn_span: float = 0.085 + float(index % 4) * 0.012
		var turn_progress := 0.0
		var turn_at_left := false
		var turning := false
		var x := fish_tank_rect.position.x + inner_margin_x
		var dir := 1.0
		if cycle < turn_span:
			turning = true
			turn_at_left = true
			turn_progress = cycle / turn_span
			x = fish_tank_rect.position.x + inner_margin_x
			dir = 1.0
		elif cycle < 0.5:
			var move_progress: float = (cycle - turn_span) / maxf(0.001, 0.5 - turn_span)
			x = lerpf(fish_tank_rect.position.x + inner_margin_x, fish_tank_rect.position.x + inner_margin_x + swim_width, move_progress)
			dir = 1.0
		elif cycle < 0.5 + turn_span:
			turning = true
			turn_at_left = false
			turn_progress = (cycle - 0.5) / turn_span
			x = fish_tank_rect.position.x + inner_margin_x + swim_width
			dir = -1.0
		else:
			var return_progress: float = (cycle - 0.5 - turn_span) / maxf(0.001, 0.5 - turn_span)
			x = lerpf(fish_tank_rect.position.x + inner_margin_x + swim_width, fish_tank_rect.position.x + inner_margin_x, return_progress)
			dir = -1.0
		var lane_height := minf(40.0, maxf(24.0, (fish_tank_rect.size.y - 172.0) / maxf(1.0, float(lane_count - 1))))
		var y := fish_tank_rect.position.y + 86.0 + lane * lane_height + row_wrap * minf(12.0, lane_height * 0.35) + sin(session_seconds * (2.1 + lane_depth * 0.35) + index) * (3.5 + lane_depth * 2.5)
		var turn_asset := fish_turn_asset(fish)
		var render_asset := turn_asset if turning and not turn_asset.is_empty() else asset
		sprite_animator.configure(sprite, render_asset)
		sprite.position = Vector2(x, y)
		var density_scale: float = lerpf(1.0, 0.74, clampf((float(aquarium.size()) - 4.0) / 5.0, 0.0, 1.0))
		var render_cell_width: float = max(1.0, float(render_asset.get("cell_width", 64)))
		var depth_scale: float = lerpf(0.84, 1.08, lane_depth)
		var visual_scale: float = (1.04 if render_cell_width <= 64.0 else 0.82) * density_scale * depth_scale
		if turning and not turn_asset.is_empty():
			sprite.scale = Vector2(visual_scale if turn_at_left else -visual_scale, visual_scale)
			sprite_animator.apply_frame_index(sprite, render_asset, int(round(clampf(turn_progress, 0.0, 1.0) * float(max(1, int(render_asset.get("frames", 1))) - 1))))
		else:
			sprite.scale = Vector2(visual_scale * dir, visual_scale)
			sprite_animator.apply_frame(sprite, render_asset, session_seconds)
		sprite.z_index = 20 + lane
		sprite.modulate = Color(1, 1, 1, lerpf(0.70, 0.94, lane_depth))
		sprite.visible = true


func _update_fishing_asset_sprites(size: Vector2) -> void:
	var bobber_pos := current_bobber_screen_position(size)
	var bobber_asset: Dictionary = asset_db.get_asset("bobber_basic_bite")
	if not bobber_asset.is_empty() and bobber_sprite != null and (phase == FishingPhase.WAITING or phase == FishingPhase.HOOK):
		sprite_animator.configure(bobber_sprite, bobber_asset)
		bobber_sprite.position = bobber_pos
		var bite_scale := 1.35 if phase == FishingPhase.HOOK else 1.0
		bobber_sprite.scale = Vector2(bite_scale, bite_scale)
		bobber_sprite.visible = true
		sprite_animator.apply_frame(bobber_sprite, bobber_asset, session_seconds if phase == FishingPhase.HOOK else session_seconds * 0.35)

	if phase != FishingPhase.FIGHT:
		return
	var fish: Dictionary = current_fishing.get("fish", {})
	var asset: Dictionary = fish_asset(fish)
	var visibility: float = fish_visibility()
	if asset.is_empty() or visibility <= 0.24 or fight_fish_sprite == null:
		return
	sprite_animator.configure(fight_fish_sprite, asset)
	fight_fish_sprite.position = current_fish_screen_position(size)
	var fish_side := float(current_fishing.get("fish_side", 0.0))
	var depth_ratio: float = clampf(float(current_fishing.get("fish_depth", 0.5)) / max(0.8, float(current_fishing.get("bottom_depth", 1.0))), 0.0, 1.0)
	var scale_value: float = max(0.35, float(FishingViewModelScript.new().fish_scale(current_fishing)) * lerpf(1.35, 0.86, depth_ratio))
	fight_fish_sprite.scale = Vector2(scale_value if fish_side >= 0.0 else -scale_value, scale_value)
	var brightness: float = lerpf(1.0, 0.48, depth_ratio)
	fight_fish_sprite.modulate = Color(brightness, brightness, brightness, clampf(visibility, 0.0, 1.0))
	fight_fish_sprite.visible = true
	sprite_animator.apply_frame(fight_fish_sprite, asset, session_seconds)


func fish_asset(fish: Dictionary) -> Dictionary:
	if phase == FishingPhase.FIGHT and String(fish.get("fight_asset_key", "")) != "":
		var fight_asset := asset_db.get_asset(String(fish.get("fight_asset_key", "")))
		if not fight_asset.is_empty():
			return fight_asset
	return asset_db.get_asset(String(fish.get("asset_key", "")))


func fish_turn_asset(fish: Dictionary) -> Dictionary:
	return asset_db.get_asset(String(fish.get("turn_asset_key", "")))


func current_bobber_screen_position(size: Vector2) -> Vector2:
	if phase == FishingPhase.AIMING:
		return cast_target_screen
	var fight_side: float = float(current_fishing.get("fish_side", 0.0)) if phase == FishingPhase.FIGHT else 0.0
	return Vector2(size.x * (0.52 + fight_side * 0.22) + sin(session_seconds * 5.0) * 10.0, size.y * 0.62)


func current_fish_screen_position(size: Vector2) -> Vector2:
	var fight_side: float = float(current_fishing.get("fish_side", 0.0))
	var fish_depth: float = float(current_fishing.get("fish_depth", 0.5))
	var bottom_depth: float = float(current_fishing.get("bottom_depth", 1.0))
	var fish_scale: float = float(FishingViewModelScript.new().fish_scale(current_fishing))
	var depth_screen_offset: float = clampf(fish_depth / max(0.8, bottom_depth), 0.0, 1.0)
	return Vector2(size.x * (0.5 + fight_side * 0.27), lerpf(size.y * 0.61, size.y * 0.83, depth_screen_offset) - fish_scale * 24.0)


func _create_ui() -> void:
	hud_layer = CanvasLayer.new()
	add_child(hud_layer)

	hud_root = Control.new()
	hud_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_layer.add_child(hud_root)

	top_label = Label.new()
	top_label.position = Vector2(14, 8)
	top_label.add_theme_font_size_override("font_size", 14)
	hud_root.add_child(top_label)

	nav_tabs = HBoxContainer.new()
	nav_tabs.position = Vector2(336, 7)
	hud_root.add_child(nav_tabs)
	for index in range(VIEW_NAMES.size()):
		var button := Button.new()
		button.text = "%d %s" % [index + 1, VIEW_NAMES[index]]
		button.custom_minimum_size = Vector2(86, 26)
		button.add_theme_font_size_override("font_size", 12)
		_make_control_chrome_transparent(button)
		button.pressed.connect(func(i := index): set_view(i))
		nav_tabs.add_child(button)
		mode_buttons.append(button)

	status_label = Label.new()
	status_label.position = Vector2(14, 38)
	status_label.add_theme_font_size_override("font_size", 12)
	hud_root.add_child(status_label)

	bottom_hud = HBoxContainer.new()
	bottom_hud.position = Vector2(18, 692)
	bottom_hud.size = Vector2(1000, 56)
	hud_root.add_child(bottom_hud)

	action_button = Button.new()
	action_button.text = "F 상호작용"
	action_button.custom_minimum_size = Vector2(124, 48)
	_make_control_chrome_transparent(action_button)
	action_button.pressed.connect(primary_action)
	action_button.button_down.connect(func(): reeling = phase == FishingPhase.FIGHT)
	action_button.button_up.connect(func(): reeling = false)
	bottom_hud.add_child(action_button)

	bait_label = Label.new()
	bait_label.custom_minimum_size = Vector2(184, 48)
	bait_label.add_theme_font_size_override("font_size", 12)
	bait_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	bottom_hud.add_child(bait_label)

	rod_label = Label.new()
	rod_label.custom_minimum_size = Vector2(252, 48)
	rod_label.add_theme_font_size_override("font_size", 12)
	rod_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	bottom_hud.add_child(rod_label)

	fight_label = Label.new()
	fight_label.custom_minimum_size = Vector2(426, 48)
	fight_label.add_theme_font_size_override("font_size", 12)
	fight_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	bottom_hud.add_child(fight_label)

	side_panel = PanelContainer.new()
	side_panel.position = Vector2(1018, 86)
	side_panel.size = Vector2(330, 610)
	side_panel.clip_contents = true
	_make_panel_chrome_transparent(side_panel)
	hud_root.add_child(side_panel)

	var side_box := VBoxContainer.new()
	side_panel.add_child(side_box)

	panel_title = Label.new()
	panel_title.add_theme_font_size_override("font_size", 18)
	side_box.add_child(panel_title)

	panel_body = RichTextLabel.new()
	panel_body.bbcode_enabled = true
	panel_body.fit_content = true
	panel_body.scroll_active = false
	panel_body.custom_minimum_size = Vector2(300, 250)
	side_box.add_child(panel_body)

	quest_body = RichTextLabel.new()
	quest_body.bbcode_enabled = true
	quest_body.fit_content = true
	quest_body.scroll_active = false
	quest_body.custom_minimum_size = Vector2(300, 260)
	side_box.add_child(quest_body)

	# Depth gauge HUD (auto-shows during WAITING/FIGHTING)
	var DepthGaugeScript := preload("res://scripts/ui/DepthGauge.gd")
	depth_gauge = DepthGaugeScript.new()
	depth_gauge.name = "DepthGauge"
	add_child(depth_gauge)
	depth_gauge.hide_gauge()


func set_view(next_view: int) -> void:
	_cancel_casting_if_active()
	view_mode = next_view
	status_text = "%s 화면" % VIEW_NAMES[view_mode]


func _cancel_casting_if_active() -> void:
	if casting_controller != null and (casting_controller.call("is_charging") or casting_controller.call("is_casting_sequence_active")):
		casting_controller.call("cancel_charge", "view_changed")
		phase = FishingPhase.NONE
		current_fishing = {}
		cast_charging = false
		restore_follow_camera()


func _update_depth_gauge() -> void:
	if depth_gauge == null:
		return
	if view_mode != ViewMode.FISHERY or main_menu_visible or current_fishing.is_empty():
		depth_gauge.hide_gauge()
		return
	if phase == FishingPhase.WAITING or phase == FishingPhase.HOOK or phase == FishingPhase.FIGHT:
		var bottom: float = float(current_fishing.get("bottom_depth", 0.0))
		var bait: float = float(current_fishing.get("bait_depth", 0.0))
		var fish: float = float(current_fishing.get("fish_depth", 0.0))
		depth_gauge.call("set_depth", bottom, bait, fish)
		depth_gauge.call("show_gauge")
	else:
		depth_gauge.hide_gauge()


func region_sequence() -> Array:
	var sequence := ["base"]
	for region_key in DataDBScript.REGION_KEYS:
		sequence.append(region_key)
	return sequence


func cycle_region() -> void:
	# P0 deprecated: 이제 open_map_selection()으로 라우팅
	open_map_selection()


# ---- Phase 1: 기준 화면 (map polish 9 phases) ----

## 기준 화면으로 워프 (F8 디버그 키에서 호출)
## 화면 1366×768에 REFERENCE_CAMERA_CENTER가 화면 중앙에 오도록 camera_pos를 정렬하고,
## player_pos를 REFERENCE_PLAYER_SPAWN으로 이동한다.
## 낚시 중에는 호출하지 않는다 (phase == NONE 제약).
func warp_to_reference_screen() -> void:
	if phase != FishingPhase.NONE:
		status_text = "낚시 중에는 기준 화면으로 워프할 수 없습니다"
		return
	player_pos = ReferenceScreenScript.REFERENCE_PLAYER_SPAWN
	# viewport는 main loop에서 결정; 1366×768 가정. clamp로 world 안에 묶음.
	var viewport_size := Vector2(ReferenceScreenScript.SCREEN_WIDTH, ReferenceScreenScript.SCREEN_HEIGHT)
	camera_pos = Vector2(
		ReferenceScreenScript.REFERENCE_CAMERA_CENTER.x - viewport_size.x * 0.5,
		ReferenceScreenScript.REFERENCE_CAMERA_CENTER.y - viewport_size.y * 0.5
	).clamp(Vector2.ZERO, current_world_size - viewport_size)
	# camera transform이 즉시 따라가도록 다음 프레임에 redraw
	queue_redraw()
	print("REFERENCE_SCREEN_WARP player=%s camera=%s viewport=%s" % [player_pos, camera_pos, viewport_size])


## 맵 manifest 정규화/적용 헬퍼 (Phase 1: 월드 크기 manifest 우선 정책)
## _load_map_manifest: map_path의 tilemap을 setup 후 map_data(dict)를 반환
## _apply_map_manifest: map_data를 current_world_size / manifest_spawn / manifest_hotspot_zones에 반영
func _load_map_manifest(map_path: String) -> Dictionary:
	if world_tilemap == null or not world_tilemap.has_method("setup_for_path"):
		return {}
	if not bool(world_tilemap.call("setup_for_path", map_path)):
		return {}
	if not world_tilemap.has_method("get_map_data"):
		return {}
	return world_tilemap.call("get_map_data")


func _apply_map_manifest(map_data: Dictionary) -> void:
	if map_data.is_empty():
		push_warning("_apply_map_manifest: map_data empty, fallback to WORLD_SIZE")
		current_world_size = WORLD_SIZE
		manifest_spawn = {}
		manifest_hotspot_zones = []
		manifest_tile_size = 32.0
		return
	var tile_size := float(map_data.get("tile_size", 32))
	if tile_size <= 0.0:
		tile_size = 32.0
	var w := float(map_data.get("width", int(WORLD_SIZE.x / tile_size)))
	var h := float(map_data.get("height", int(WORLD_SIZE.y / tile_size)))
	current_world_size = Vector2(w * tile_size, h * tile_size)
	manifest_tile_size = tile_size
	var spawn_raw: Variant = map_data.get("spawn", {})
	# spawn 좌표는 **타일 단위** (예: {"x":16, "y":18} → 픽셀 중심 (16*32+16, 18*32+16) = (528, 592))
	# Phase 5에서 manifest_spawn을 player_pos 픽셀 좌표로 환산하여 적용 예정
	manifest_spawn = spawn_raw if spawn_raw is Dictionary else {}
	# hotspot_zones는 일관성 위해 Array[Dictionary]로 정규화
	var zones_raw: Variant = map_data.get("hotspot_zones", [])
	var zones: Array = []
	if zones_raw is Array:
		for z in zones_raw:
			if z is Dictionary:
				zones.append(z)
	manifest_hotspot_zones = zones


func apply_region(region_key: String) -> bool:
	if phase != FishingPhase.NONE:
		return false
	store_current_region_discovery()
	var map_data := {}
	if region_key == "base":
		active_region_key = "base"
		fishing_spots = base_fishing_spots.duplicate(true)
		fish_catalog = base_fish_catalog.duplicate(true)
		map_data = _load_map_manifest(WorldTileMapRendererScript.MAP_PATH)
		if map_data.is_empty():
			push_error("apply_region(base): _load_map_manifest returned empty, abort")
			return false
		_apply_map_manifest(map_data)
	else:
		map_data = DataDBScript.get_region_map_data(region_key)
		if map_data.is_empty():
			return false
		var region_fish := regional_fish_catalog_for_runtime(region_key)
		if region_fish.is_empty():
			return false
		active_region_key = region_key
		fishing_spots = region_fishing_spots(region_key, map_data)
		fish_catalog = FishSpeciesScript.ensure_catalog_species_ids(region_fish)
		# manifest 우선: current_world_size는 _apply_map_manifest로 일원화
		var region_map_path := DataDBScript.get_region_map_path(region_key)
		if world_tilemap != null and world_tilemap.has_method("setup_for_path"):
			if not bool(world_tilemap.call("setup_for_path", region_map_path)):
				return false
		# map_data는 DataDBScript가 이미 채워준 dict 사용 + manifest 동기화
		_apply_map_manifest(map_data)
	_update_region_world_nodes(map_data)
	# Phase 6: WaterDepthLayer region transition + map data update
	# ★ transition → set_map_data 순서 중요
	if depth_overlay != null:
		if depth_overlay.has_method("transition_palette"):
			depth_overlay.transition_palette(region_key, 0.5)
		if depth_overlay.has_method("set_map_data"):
			depth_overlay.set_map_data(map_data)
	if not fishing_spots.is_empty():
		player_pos = Vector2(fishing_spots[0].get("pos", player_pos))
	camera_pos = Vector2.ZERO
	restore_current_region_discovery()
	status_text = "%s 지역 · 5키로 지역 전환" % active_region_label()
	_update_world_tilemap_visibility()
	return true


# ---- P0: 맵 선택 / 자유 낚시 ----

func open_map_selection() -> void:
	if phase != FishingPhase.NONE:
		status_text = "낚시 중에는 맵을 바꿀 수 없습니다"
		return
	if view_mode != ViewMode.FISHERY:
		return
	if map_selection_layer == null:
		map_selection_layer = MapSelectionScript.new()
		map_selection_layer.name = "MapSelectionLayer"
		map_selection_layer.map_selected.connect(_on_map_selection_chosen)
		map_selection_layer.closed.connect(_on_map_selection_closed)
		add_child(map_selection_layer)
	map_selection_layer.open(current_map_key)


func _on_map_selection_chosen(key: String) -> void:
	if key == current_map_key:
		status_text = "이미 %s 맵에 있습니다" % active_region_label()
		return
	if load_map_selection(key):
		status_text = "%s 맵으로 이동했습니다" % DataDBScript.get_map_selection_entry(key).get("label", key)


func _on_map_selection_closed() -> void:
	pass


func load_map_selection(key: String) -> bool:
	if phase != FishingPhase.NONE:
		return false
	if not DataDBScript.is_map_selection_key(key):
		return false
	var entry := DataDBScript.get_map_selection_entry(key)
	if entry.is_empty():
		return false
	# 현재 위치 저장
	map_positions[current_map_key] = player_pos
	# 새 맵 로드
	current_map_key = key
	active_region_key = "base" if bool(entry.get("is_base", false)) else key
	var map_path := String(entry.get("map_path", ""))
	var map_data: Dictionary = {}
	if world_tilemap != null and world_tilemap.has_method("setup_for_path"):
		if not bool(world_tilemap.call("setup_for_path", map_path)):
			return false
		map_data = world_tilemap.call("get_map_data") if world_tilemap.has_method("get_map_data") else {}
	# Phase 1: manifest 우선 — current_world_size / manifest_* 일원화
	_apply_map_manifest(map_data)
	_cached_map_data = map_data
	if false and water_surface_effect != null and water_surface_effect.has_method("set_map_data"):
		water_surface_effect.set_map_data(map_data)
	if world_props != null and world_props.has_method("setup"):
		world_props.call("setup", map_data)
	if world_water_overlays != null and world_water_overlays.has_method("setup"):
		world_water_overlays.call("setup", map_data)
	if prop_placement_cursor != null and prop_placement_cursor.has_method("configure_from_map"):
		prop_placement_cursor.call("configure_from_map", map_data)
	if depth_overlay != null and depth_overlay.has_method("set_map_data"):
		depth_overlay.call("set_map_data", map_data)
		if depth_overlay.call("is_overlay_visible"):
			depth_overlay.hide_overlay()
	# 어종 카탈로그 갱신
	if bool(entry.get("is_base", false)):
		if not base_fish_catalog.is_empty():
			fish_catalog = base_fish_catalog.duplicate(true)
	else:
		var region_fish := regional_fish_catalog_for_runtime(key)
		if not region_fish.is_empty():
			fish_catalog = FishSpeciesScript.ensure_catalog_species_ids(region_fish)
	# fishing_spots는 자유 낚시에서는 직접 쓰지 않지만, 회귀 안전을 위해 갱신 시도
	# (기존 nearest_spot fallback이 동작하도록)
	if bool(entry.get("is_base", false)):
		fishing_spots = base_fishing_spots.duplicate(true) if not base_fishing_spots.is_empty() else fishing_spots
	else:
		fishing_spots = region_fishing_spots(key, map_data)
	# 스폰 위치 (저장된 위치가 맵 안일 때만 복원)
	var spawn_array: Array = entry.get("spawn", [260.0, 420.0])
	var default_spawn := Vector2(float(spawn_array[0]), float(spawn_array[1]))
	var saved_pos = map_positions.get(key, default_spawn)
	if not _is_inside_map(saved_pos, map_data):
		saved_pos = default_spawn
	player_pos = saved_pos
	camera_pos = Vector2.ZERO
	# 가시성 갱신
	if world_tilemap != null and world_tilemap.has_method("set_camera"):
		world_tilemap.call("set_camera", camera_pos)
	if world_props != null and world_props.has_method("set_camera"):
		world_props.call("set_camera", camera_pos)
	if world_water_overlays != null and world_water_overlays.has_method("set_camera"):
		world_water_overlays.call("set_camera", camera_pos)
	if depth_overlay != null and depth_overlay.has_method("set_camera"):
		depth_overlay.call("set_camera", camera_pos)
	if has_method("_update_world_tilemap_visibility"):
		_update_world_tilemap_visibility()
	# RegionMap 인스턴스: 기존 렌더러와 병행 (passive, query용)
	if region_scene_host != null:
		if current_region_map != null and is_instance_valid(current_region_map):
			current_region_map.queue_free()
			current_region_map = null
		var scene_path := String(entry.get("scene_path", ""))
		var runtime_entry := entry.duplicate(true)
		runtime_entry["key"] = key
		if scene_path != "":
			var scene := load(scene_path) as PackedScene
			if scene != null:
				current_region_map = scene.instantiate() as RegionMap
		else:
			current_region_map = RegionMapScript.new() as RegionMap
		if current_region_map != null:
			current_region_map.name = "RegionMap_%s" % key
			region_scene_host.add_child(current_region_map)
			current_region_map.inject_renderers(world_tilemap, world_props, world_water_overlays)
			current_region_map.setup_from_entry(runtime_entry)
	return true


func _is_inside_map(pos: Vector2, map_data: Dictionary) -> bool:
	if map_data.is_empty():
		return true
	var w := float(map_data.get("width", 0)) * 32.0
	var h := float(map_data.get("height", 0)) * 32.0
	return pos.x >= 16.0 and pos.y >= 16.0 and pos.x < w - 16.0 and pos.y < h - 16.0


func get_free_fishing_context() -> Dictionary:
	if current_region_map == null or not current_region_map.is_ready():
		current_fishing_context = {}
		return current_fishing_context
	current_fishing_context = current_region_map.get_fishing_context(
		player_pos, player_move_dir, current_time_band
	)
	return current_fishing_context


func store_current_region_discovery() -> void:
	discovered_by_region[active_region_key] = discovered.duplicate(true)


func restore_current_region_discovery() -> void:
	var saved = discovered_by_region.get(active_region_key, [])
	discovered = saved.duplicate(true) if saved is Array else []


func _update_region_world_nodes(map_data: Dictionary) -> void:
	if map_data.is_empty() and world_tilemap != null and world_tilemap.has_method("get_map_data"):
		map_data = world_tilemap.call("get_map_data")
	if world_props != null and world_props.has_method("setup"):
		world_props.call("setup", map_data)
	if world_water_overlays != null and world_water_overlays.has_method("setup"):
		world_water_overlays.call("setup", map_data)
	_cached_map_data = map_data
	if false and water_surface_effect != null and water_surface_effect.has_method("set_map_data"):
		water_surface_effect.set_map_data(map_data)


func regional_fish_catalog_for_runtime(region_key: String) -> Array:
	var result := []
	for fish_data in DataDBScript.get_region_fish_catalog(region_key):
		if not fish_data is Dictionary:
			continue
		var fish: Dictionary = fish_data.duplicate(true)
		var color_value = fish.get("color", "#fffaf0")
		if color_value is String:
			fish["color"] = Color(String(color_value))
		if not fish.has("name") and fish.has("species_id"):
			fish["name"] = String(fish["species_id"])
		result.append(fish)
	return result


func region_fishing_spots(region_key: String, map_data: Dictionary) -> Array:
	if region_fishing_spots_cache.has(region_key):
		return region_fishing_spots_cache[region_key].duplicate(true)
	var expansion: Dictionary = map_data.get("region_expansion", {})
	var themes: Array = expansion.get("themes", [])
	var depth_range: Array = expansion.get("depth_range_m", [0.6, 8.0])
	var min_depth := float(depth_range[0]) if depth_range.size() > 0 else 0.6
	var max_depth := float(depth_range[1]) if depth_range.size() > 1 else 8.0
	var width_px := float(map_data.get("width", 72)) * 32.0
	var height_px := float(map_data.get("height", 29)) * 32.0
	var spots := []
	for index in range(min(4, themes.size())):
		var theme := String(themes[index])
		var x := lerpf(width_px * 0.18, width_px * 0.82, float(index) / maxf(1.0, float(min(4, themes.size()) - 1)))
		var y := height_px * (0.38 + 0.14 * float(index % 2))
		var depth_mid := lerpf(min_depth, max_depth, 0.32 + float(index) * 0.14)
		spots.append({
			"name": "%s %s" % [active_region_label(region_key), theme.replace("_", " ")],
			"habitat": theme,
			"pos": Vector2(x, y),
			"dock": Rect2(Vector2(x - 72.0, y - 28.0), Vector2(144.0, 58.0)),
			"depth_profile": {
				"near": maxf(0.3, depth_mid * 0.45),
				"mid": depth_mid,
				"far": min(max_depth, depth_mid * 1.42),
				"max_cast": 54.0 + index * 8.0,
				"turbidity": 0.70,
			},
		})
	region_fishing_spots_cache[region_key] = spots.duplicate(true)
	return spots


func active_region_label(region_key: String = "") -> String:
	var key := active_region_key if region_key == "" else region_key
	match key:
		"equatorial":
			return "적도"
		"mid_latitude":
			return "중위도"
		"polar":
			return "극지방"
		_:
			return "기본"


func primary_action() -> void:
	if view_mode != ViewMode.FISHERY:
		return
	# Phase 9c: 온라인 모드 — 서버에 캐스팅 요청 RPC 전송
	if online_mode == OnlineMode.CLIENT:
		if phase == FishingPhase.NONE:
			rpc_id(1, "request_cast", {})
			status_text = "서버에 캐스팅 요청 중..."
		elif phase == FishingPhase.WAITING or phase == FishingPhase.HOOK:
			# 버퍼 훅 입력 (서버 fight snapshot에 반영)
			buffer_hook_input()
		elif phase == FishingPhase.FIGHT:
			timing_strike()
			reel_burst = 0.42
		return
	# 오프라인 모드 — 기존 로컬 낚시
	if phase == FishingPhase.NONE:
		start_fishing()
	elif phase == FishingPhase.AIMING:
		release_cast(cast_target_screen)
	elif phase == FishingPhase.WAITING:
		buffer_hook_input()
	elif phase == FishingPhase.HOOK:
		set_hook()
	elif phase == FishingPhase.FIGHT:
		timing_strike()
		reel_burst = 0.42
	elif phase == FishingPhase.LANDING:
		try_landing()


func buffer_hook_input() -> void:
	if phase != FishingPhase.WAITING or current_fishing.is_empty():
		return
	var wait_remaining: float = float(current_fishing.get("wait", 0.0)) - float(current_fishing.get("timer", 0.0))
	if wait_remaining <= HOOK_INPUT_BUFFER_WINDOW:
		hook_input_buffer_time = HOOK_INPUT_BUFFER_WINDOW
		status_text = "훅셋 입력 예약: 찌가 잠기면 바로 반응"
	else:
		status_text = "조금 이릅니다. 찌 링이 커질 때 훅셋"


func request_hook_action() -> void:
	if phase == FishingPhase.HOOK:
		set_hook()
	elif phase == FishingPhase.WAITING:
		buffer_hook_input()


func start_fishing() -> void:
	# P0: 자유 낚시 컨텍스트 우선, 없으면 기존 nearest_spot
	var ctx: Dictionary = get_free_fishing_context()
	if not ctx.is_empty():
		current_fishing = {
			"spot": ctx,
			"cast_distance": 0.0,
			"bottom_depth": float(ctx.get("depth_m", 2.0)),
			"bait_depth": rig_depth(float(ctx.get("depth_m", 2.0))),
			"is_free_fishing": true,
		}
		begin_cast_charge(get_viewport_rect().size * 0.5, ctx)
		return
	# fallback: 기존 nearest_spot 시스템
	var spot := nearest_spot()
	if spot.is_empty():
		status_text = "낚시 포인트 근처에서 F를 누르세요"
		return
	begin_cast_charge(get_viewport_rect().size * 0.5)


func begin_cast_charge(screen_pos: Vector2, spot_override: Dictionary = {}) -> bool:
	if view_mode != ViewMode.FISHERY or phase != FishingPhase.NONE:
		debug_cast_block_reason("bad_state", "view=%d phase=%d" % [view_mode, phase])
		return false
	var spot: Dictionary = spot_override if not spot_override.is_empty() else nearest_spot()
	if spot.is_empty():
		debug_cast_block_reason("not_near_fishing_point")
		return false
	if int(bait[selected_bait]) <= 0:
		debug_cast_block_reason("no_bait", String(bait_catalog[selected_bait]["label"]))
		return false
	if bag.size() >= 8:
		debug_cast_block_reason("bag_full")
		return false
	cast_charging = true
	cast_power = 0.0
	cast_power_dir = 1.0
	cast_target_screen = screen_pos
	cast_target_world = screen_pos
	current_fishing = {
		"spot": spot,
		"cast_distance": 0.0,
		"bottom_depth": spot_bottom_depth(spot, 0.0),
		"bait_depth": rig_depth(spot_bottom_depth(spot, 0.0)),
	}
	phase = FishingPhase.AIMING
	enter_fishing_camera(true)
	status_text = "%s 1인칭 조준. 좌클릭 파워 모은 후 떼서 캐스팅" % spot["name"]
	# Notify casting controller
	if casting_controller != null:
		casting_controller.call("begin_charge", spot, player_pos, screen_pos)
	return true


func release_cast(screen_pos: Vector2) -> bool:
	if phase != FishingPhase.AIMING:
		debug_cast_block_reason("release_bad_state", "phase=%d" % phase)
		return false
	cast_charging = false
	cast_target_screen = screen_pos
	cast_target_world = screen_pos
	# Use controller power if available (Main.cast_power is stale when controller handles charging)
	var release_power := cast_power
	if casting_controller != null:
		release_power = casting_controller.call("get_power")
	if release_power < 0.12:
		phase = FishingPhase.NONE
		current_fishing = {}
		restore_follow_camera()
		debug_cast_block_reason("power_too_low")
		if casting_controller != null:
			casting_controller.call("cancel_charge", "power_too_low")
		return false
	var spot: Dictionary = current_fishing.get("spot", nearest_spot())
	if spot.is_empty():
		phase = FishingPhase.NONE
		current_fishing = {}
		restore_follow_camera()
		debug_cast_block_reason("spot_lost")
		if casting_controller != null:
			casting_controller.call("cancel_charge", "spot_lost")
		return false
	# Delegate to casting controller for visual sequence
	phase = FishingPhase.CASTING
	enter_fishing_camera(false)
	status_text = "%s 캐스팅 중..." % spot["name"]
	if casting_controller != null:
		casting_controller.call("release_charge", screen_pos)
	else:
		# Fallback: immediate cast (old behavior)
		start_fishing_with_cast(spot, cast_target_screen, cast_power)
	return true


func debug_cast_block_reason(reason: String, detail: String = "") -> void:
	var message := ""
	match reason:
		"bad_state":
			message = "CAST_BLOCKED: already casting or not in fishery"
		"release_bad_state":
			message = "CAST_BLOCKED: release ignored outside aiming"
		"not_near_fishing_point":
			message = "CAST_BLOCKED: not near fishing point"
		"no_bait":
			message = "CAST_BLOCKED: no bait"
		"bag_full":
			message = "CAST_BLOCKED: bag full"
		"power_too_low":
			message = "CAST_BLOCKED: power too low"
		"spot_lost":
			message = "CAST_BLOCKED: fishing point lost"
		_:
			message = "CAST_BLOCKED: %s" % reason
	if detail != "":
		message = "%s (%s)" % [message, detail]
	print(message)
	status_text = _cast_block_status_text(reason)


func _cast_block_status_text(reason: String) -> String:
	match reason:
		"not_near_fishing_point":
			return "낚시 포인트 근처에서 좌클릭/F를 누르세요"
		"no_bait":
			return "%s 미끼가 부족합니다" % bait_catalog[selected_bait]["label"]
		"bag_full":
			return "가방이 가득 찼습니다. G로 판매하거나 수족관에 전시하세요"
		"power_too_low":
			return "캐스팅 파워가 부족합니다"
		"spot_lost":
			return "낚시 포인트를 벗어났습니다"
		_:
			return "지금은 캐스팅할 수 없습니다"


func update_cast_charge(delta: float) -> void:
	if casting_controller != null:
		casting_controller.call("update_charge", delta)
		return
	# Fallback: old logic when no casting controller
	if phase != FishingPhase.AIMING or not cast_charging:
		return
	cast_power += cast_power_dir * delta * 0.95
	if cast_power >= 1.0:
		cast_power = 1.0
		cast_power_dir = -1.0
	elif cast_power <= 0.0:
		cast_power = 0.0
		cast_power_dir = 1.0


func start_fishing_with_cast(spot: Dictionary, target_screen: Vector2, power: float, skip_phase_timer: bool = false) -> void:
	if int(bait[selected_bait]) <= 0:
		status_text = "%s 미끼가 부족합니다" % bait_catalog[selected_bait]["label"]
		phase = FishingPhase.NONE
		restore_follow_camera()
		return
	if bag.size() >= 8:
		status_text = "가방이 가득 찼습니다. G로 판매하거나 수족관에 전시하세요"
		phase = FishingPhase.NONE
		restore_follow_camera()
		return
	bait[selected_bait] -= 1
	var cast_distance: float = first_person_cast_distance(spot, target_screen, power)
	var bottom_depth: float = spot_bottom_depth(spot, cast_distance)
	var bait_depth: float = rig_depth(bottom_depth)
	var fish := create_catch(spot, selected_bait, bait_depth, bottom_depth, cast_distance)
	if fish.is_empty():
		phase = FishingPhase.NONE
		restore_follow_camera()
		status_text = "이 포인트에 반응하는 물고기가 없습니다"
		return
	var depth_score: float = depth_preference_score(fish, bait_depth, bottom_depth)
	var bite_factor: float = float(HOOK_SETUPS[hook_setup]["bite"]) * depth_score
	var fish_depth: float = clampf(preferred_depth_center(fish, bottom_depth) + randf_range(-0.35, 0.35), 0.25, bottom_depth)
	var fish_side: float = randf_range(-0.45, 0.45)
	var starting_distance := 90.0 + float(fish["difficulty"]) * 1.25
	if String(fish.get("pattern", "steady")) == "dash":
		starting_distance += 14.0
	current_fishing = {
		"phase": "waiting",
		"spot": spot,
		"fish": fish,
		"timer": 0.0,
		"wait": randf_range(1.2, 3.2) / clampf(bite_factor, 0.55, 1.25),
		"hook_timer": 0.0,
		"hook_window": (1.0 + rod_tier * 0.035) * float(HOOK_SETUPS[hook_setup]["hold"]),
		"tension": 42.0,
		"distance": starting_distance,
		"stamina": 100.0,
		"slack": 0.0,
		"line_out": cast_distance,
		"line_capacity": float(LINE_SETUPS[line_setup].get("capacity", 170.0 + line_setup * 30.0)),
		"drag_level": drag_level,
		"cast_distance": cast_distance,
		"bottom_depth": bottom_depth,
		"bait_depth": bait_depth,
		"fish_depth": fish_depth,
		"fish_side": fish_side,
		"burst_side": 0.0,
		"burst_timer": 0.0,
		"burst_cooldown": randf_range(1.1, 2.2),
		"strike_window": 0.0,
		"impact": 0.0,
		"perfect_hits": 0,
		"strike_attempts": 0,
		"tension_danger_time": 0.0,
		"line_out_warning_time": 0.0,
		"strike_window_time": 0.0,
		"risk_cue_time": 0.0,
		"slack_events": 0,
		"slack_active": false,
		"max_line_out_ratio": cast_distance / max(1.0, float(LINE_SETUPS[line_setup].get("capacity", 170.0 + line_setup * 30.0))),
		"max_fish_depth": fish_depth,
		"min_fish_depth": fish_depth,
		"max_abs_fish_side": abs(fish_side),
		"max_abs_rod_aim": 0.0,
		"max_rod_pitch": 0.0,
		"min_rod_pitch": 0.0,
		"depth_match_sum": 0.0,
		"depth_match_sample_time": 0.0,
		"avg_depth_match": 1.0,
		"reel_time": 0.0,
		"reel_release_time": 0.0,
		"danger_reel_time": 0.0,
		"rod_lift_time": 0.0,
		"side_match_time": 0.0,
		"depth_match_time": 0.0,
		"reel_start_count": 0,
		"reel_release_count": 0,
		"drag_adjustments": 0,
		"was_reeling": false,
		"fight_duration": 0.0,
		"max_tension": 42.0,
		"min_tension": 42.0,
	}
	active_session = {
		"source": telemetry_source_override if telemetry_source_override != "" else "real_input",
		"fish_id": String(fish["name"]),
		"fish_pattern": String(fish.get("pattern", "steady")),
		"fish_depth_min_preference": float(fish.get("depth_min", 0.0)),
		"fish_depth_max_preference": float(fish.get("depth_max", 0.0)),
		"bait": selected_bait,
		"line": String(LINE_SETUPS[line_setup]["label"]),
		"hook": String(HOOK_SETUPS[hook_setup]["label"]),
		"float_depth": float_depth_m,
		"rod_tier": rod_tier,
		"cast_power": power,
		"cast_distance": cast_distance,
		"bite_wait_time": current_fishing["wait"],
		"hook_success": false,
		"hookset_quality": "",
		"hookset_window_remaining": 0.0,
		"fight_duration": 0.0,
		"max_tension": 42.0,
		"min_tension": 42.0,
		"slack_time": 0.0,
		"tension_danger_time": 0.0,
		"line_out_warning_time": 0.0,
		"strike_window_time": 0.0,
		"risk_cue_time": 0.0,
		"slack_events": 0,
		"max_line_out_ratio": cast_distance / max(1.0, float(current_fishing["line_capacity"])),
		"max_fish_depth": fish_depth,
		"min_fish_depth": fish_depth,
		"max_abs_fish_side": abs(fish_side),
		"max_abs_rod_aim": 0.0,
		"max_rod_pitch": 0.0,
		"min_rod_pitch": 0.0,
		"avg_depth_match": 1.0,
		"reel_time": 0.0,
		"reel_release_time": 0.0,
		"danger_reel_time": 0.0,
		"rod_lift_time": 0.0,
		"side_match_time": 0.0,
		"depth_match_time": 0.0,
		"reel_start_count": 0,
		"reel_release_count": 0,
		"drag_adjustments": 0,
		"strike_attempts": 0,
		"perfect_hits": 0,
		"result": "started",
		"fail_reason": "",
	}
	phase = FishingPhase.CASTING if not skip_phase_timer else FishingPhase.WAITING
	enter_fishing_camera(skip_phase_timer)
	cast_timer = 0.45 if not skip_phase_timer else 0.0
	metrics["visited"][spot["name"]] = int(metrics["visited"].get(spot["name"], 0)) + 1
	push_log("%s: %.1fm 지점 / 찌 %.1fm / 바닥 %.1fm" % [spot["name"], cast_distance, bait_depth, bottom_depth])
	if skip_phase_timer:
		status_text = "%s 착수. 찌와 수심을 관찰하세요" % spot["name"]
	else:
		status_text = "%s %.1fm 지점으로 캐스팅" % [spot["name"], cast_distance]


func first_person_cast_distance(spot: Dictionary, target_screen: Vector2, power: float) -> float:
	var size := get_viewport_rect().size
	var horizon_y: float = size.y * 0.48
	var water_bottom_y: float = size.y * 0.92
	var far_factor: float = clampf(1.0 - (target_screen.y - horizon_y) / max(1.0, water_bottom_y - horizon_y), 0.0, 1.0)
	var center_bias: float = 1.0 - clampf(abs(target_screen.x - size.x * 0.52) / (size.x * 0.52), 0.0, 0.45)
	var max_distance: float = max_cast_distance(spot) * (0.72 + rod_tier * 0.035)
	return clampf(lerpf(8.0, max_distance, far_factor) * clampf(power, 0.22, 1.0) * center_bias, 6.0, max_distance)


func _on_cast_sequence_finished(result: Dictionary) -> void:
	# Guard: only process if we're actually in casting phase
	if phase != FishingPhase.CASTING:
		return
	# Casting visual sequence complete — now start the actual fishing
	var spot: Dictionary = result.get("context", current_fishing.get("spot", {}))
	if spot.is_empty():
		spot = nearest_spot()
	if spot.is_empty():
		phase = FishingPhase.NONE
		restore_follow_camera()
		status_text = "낚시 포인트를 벗어났습니다"
		return
	var power: float = result.get("power", cast_power)
	var target_screen: Vector2 = result.get("target_screen", cast_target_screen)
	start_fishing_with_cast(spot, target_screen, power, true)  # skip_phase_timer: visual sequence already played


func start_fishing_after_cast_motion(result: Dictionary) -> void:
	# Alias for backward compatibility
	_on_cast_sequence_finished(result)


func _update_fishing(delta: float) -> void:
	if phase == FishingPhase.NONE:
		return
	hook_input_buffer_time = max(0.0, hook_input_buffer_time - delta)
	if phase == FishingPhase.CASTING:
		# During visual casting sequence, skip old timer — handled by CastingController
		if casting_controller != null and casting_controller.call("is_casting_sequence_active"):
			return
		cast_timer -= delta
		if cast_timer <= 0.0:
			phase = FishingPhase.WAITING
			status_text = "%s 착수. 찌와 수심을 관찰하세요" % current_fishing["spot"]["name"]
	elif phase == FishingPhase.WAITING:
		current_fishing["timer"] += delta
		if current_fishing["timer"] >= current_fishing["wait"]:
			phase = FishingPhase.HOOK
			current_fishing["hook_timer"] = 0.0
			status_text = "입질! F 또는 Space로 훅셋"
			if hook_input_buffer_time > 0.0:
				set_hook()
	elif phase == FishingPhase.HOOK:
		current_fishing["hook_timer"] += delta
		if current_fishing["hook_timer"] > current_fishing["hook_window"]:
			fail_fishing("missed_hookset")
	elif phase == FishingPhase.FIGHT:
		if _server_fight_active:
			# 서버 권위 전투: 로컬 시뮬레이션 스킵 (서버에서 계산된 상태를 snapshot으로 수신)
			pass
		else:
			update_fight(delta)
	elif phase == FishingPhase.LANDING:
		landing_timer = max(0.0, landing_timer - delta)


func handle_mouse_aim(screen_pos: Vector2, _relative: Vector2) -> void:
	cast_target_screen = screen_pos
	cast_target_world = screen_pos
	if phase == FishingPhase.FIGHT:
		var viewport_size := get_viewport_rect().size
		var width: float = max(1.0, viewport_size.x)
		var height: float = max(1.0, viewport_size.y)
		rod_aim = clampf((screen_pos.x - width * 0.5) / (width * 0.32), -1.0, 1.0)
		rod_pitch_mouse = clampf((height * 0.54 - screen_pos.y) / (height * 0.28), -1.0, 1.0)


func adjust_drag(delta_steps: int) -> void:
	drag_level = clampi(drag_level + delta_steps, 1, 10)
	if not current_fishing.is_empty():
		current_fishing["drag_level"] = drag_level
		current_fishing["drag_adjustments"] = int(current_fishing.get("drag_adjustments", 0)) + 1
	push_log("드래그: %d/10" % drag_level)


func start_landing() -> void:
	phase = FishingPhase.LANDING
	landing_timer = 1.4
	mouse_reeling = false
	reeling = false
	status_text = "가까이 왔습니다. 좌클릭 또는 F로 랜딩하세요"


func try_landing() -> void:
	if phase != FishingPhase.LANDING:
		return
	if landing_timer > 0.15 and randf() < 0.12:
		current_fishing["distance"] = 18.0
		phase = FishingPhase.FIGHT
		status_text = "%s 마지막 도주!" % current_fishing["fish"]["name"]
		return
	finish_fishing()


func set_hook() -> void:
	if phase != FishingPhase.HOOK:
		return
	hook_input_buffer_time = 0.0
	var remaining := hookset_window_remaining()
	var quality := hookset_quality_from_remaining(remaining)
	apply_hookset_quality(quality)
	phase = FishingPhase.FIGHT
	rod_aim = 0.0
	rod_pitch_mouse = 0.0
	active_session["hook_success"] = true
	active_session["hookset_quality"] = quality
	active_session["hookset_window_remaining"] = remaining
	current_fishing["hookset_quality"] = quality
	current_fishing["hookset_window_remaining"] = remaining
	status_text = "%s %s 훅셋! 마우스 좌우로 방향 대응, 우클릭/마우스↑ 로드" % [current_fishing["fish"]["name"], hookset_quality_label(quality)]


func hookset_quality_from_remaining(remaining: float) -> String:
	if remaining > 0.66:
		return "perfect"
	if remaining > 0.32:
		return "solid"
	return "late"


func hookset_quality_label(quality: String) -> String:
	match quality:
		"perfect":
			return "완벽"
		"solid":
			return "안정"
		"late":
			return "늦은"
		_:
			return quality


func apply_hookset_quality(quality: String) -> void:
	match quality:
		"perfect":
			current_fishing["stamina"] = max(0.0, float(current_fishing.get("stamina", 100.0)) - 10.0)
			current_fishing["distance"] = max(0.0, float(current_fishing.get("distance", 90.0)) - 7.0)
			current_fishing["tension"] = clampf(float(current_fishing.get("tension", 42.0)) + 3.5, 0.0, 125.0)
			current_fishing["impact"] = 0.85
		"solid":
			current_fishing["stamina"] = max(0.0, float(current_fishing.get("stamina", 100.0)) - 4.0)
			current_fishing["distance"] = max(0.0, float(current_fishing.get("distance", 90.0)) - 2.5)
			current_fishing["tension"] = clampf(float(current_fishing.get("tension", 42.0)) + 5.0, 0.0, 125.0)
			current_fishing["impact"] = 0.55
		"late":
			current_fishing["tension"] = clampf(float(current_fishing.get("tension", 42.0)) + 9.0, 0.0, 125.0)
			current_fishing["distance"] = min(260.0, float(current_fishing.get("distance", 90.0)) + 4.0)
			current_fishing["impact"] = 0.35


func update_fight(delta: float) -> void:
	var fish: Dictionary = current_fishing["fish"]
	reel_burst = max(0.0, reel_burst - delta)
	current_fishing["impact"] = max(0.0, float(current_fishing["impact"]) - delta * 1.8)
	update_strike_challenge(delta)
	update_rod_aim(delta)
	update_fish_motion(delta, fish)
	var is_reeling := mouse_reeling or reeling or Input.is_key_pressed(KEY_SPACE) or reel_burst > 0.0
	var was_reeling := bool(current_fishing.get("was_reeling", false))
	if is_reeling and not was_reeling:
		current_fishing["reel_start_count"] = int(current_fishing.get("reel_start_count", 0)) + 1
	elif not is_reeling and was_reeling:
		current_fishing["reel_release_count"] = int(current_fishing.get("reel_release_count", 0)) + 1
	current_fishing["was_reeling"] = is_reeling
	var drag_ratio := float(drag_level) / 10.0
	var rod_lift := 1.0 if rod_lift_pressed else 0.0
	var rod_control: float = (1.0 + rod_tier * 0.085) * float(LINE_SETUPS[line_setup]["control"])
	var max_tension: float = min(136.0, float(LINE_SETUPS[line_setup]["strength"]) + rod_tier * 3.0 + 12.0)
	var fish_pattern := String(fish.get("pattern", "steady"))
	var fish_pull := fish_pattern_pull(fish, Time.get_ticks_msec() * 0.001) * 0.135
	var fish_side: float = float(current_fishing["fish_side"])
	var direction_match: float = 1.0 - clampf(abs(rod_aim - fish_side), 0.0, 1.5) / 1.5
	var depth_match: float = rod_depth_match()
	current_fishing["max_abs_rod_aim"] = max(float(current_fishing.get("max_abs_rod_aim", 0.0)), abs(rod_aim))
	current_fishing["max_rod_pitch"] = max(float(current_fishing.get("max_rod_pitch", rod_pitch)), rod_pitch)
	current_fishing["min_rod_pitch"] = min(float(current_fishing.get("min_rod_pitch", rod_pitch)), rod_pitch)
	current_fishing["depth_match_sum"] = float(current_fishing.get("depth_match_sum", 0.0)) + depth_match * delta
	current_fishing["depth_match_sample_time"] = float(current_fishing.get("depth_match_sample_time", 0.0)) + delta
	current_fishing["avg_depth_match"] = float(current_fishing["depth_match_sum"]) / max(0.001, float(current_fishing["depth_match_sample_time"]))
	if is_reeling:
		current_fishing["reel_time"] = float(current_fishing.get("reel_time", 0.0)) + delta
	else:
		current_fishing["reel_release_time"] = float(current_fishing.get("reel_release_time", 0.0)) + delta
	if rod_lift_pressed:
		current_fishing["rod_lift_time"] = float(current_fishing.get("rod_lift_time", 0.0)) + delta
	if direction_match > 0.72:
		current_fishing["side_match_time"] = float(current_fishing.get("side_match_time", 0.0)) + delta
	if depth_match > 0.72:
		current_fishing["depth_match_time"] = float(current_fishing.get("depth_match_time", 0.0)) + delta
	var burst_pressure: float = 1.0 if float(current_fishing["burst_timer"]) > 0.0 else 0.0
	var reel_tension := ((8.2 + float(fish["difficulty"]) * 0.036) * lerpf(0.50, 0.96, drag_ratio)) if is_reeling else 0.0
	var rod_lift_tension := rod_lift * (2.6 + rod_tier * 0.30) * (0.56 + depth_match * 0.18)
	var line_relax := 0.0 if is_reeling else 7.0
	var pattern_pressure_scale := 0.78 if fish_pattern == "dive" and rod_lift > 0.0 and depth_match > 0.78 else 1.0
	var mismatch_tension: float = ((1.0 - direction_match) + (1.0 - depth_match) * 0.65) * (6.2 + float(fish["difficulty"]) * 0.085) * burst_pressure * pattern_pressure_scale
	var dive_tension_scale := 0.54 if fish_pattern == "dive" and rod_lift > 0.0 and depth_match > 0.70 else 0.86
	var dive_tension: float = max(0.0, float(current_fishing["fish_depth"]) - float(current_fishing["bait_depth"])) * 0.82 * dive_tension_scale
	var dive_control_relief := rod_lift * depth_match * (5.8 + rod_tier * 0.55) if fish_pattern == "dive" else 0.0
	var dash_control_relief := direction_match * burst_pressure * (2.1 + rod_tier * 0.22) if fish_pattern == "dash" and direction_match > 0.62 else 0.0
	var controlled_hold_relief := 0.0
	if not is_reeling and float(current_fishing.get("tension_danger_time", 0.0)) > 2.4:
		var control_match := clampf((direction_match + depth_match) * 0.5, 0.0, 1.0)
		if control_match > 0.76:
			controlled_hold_relief = max(0.0, float(current_fishing["tension"]) - 86.0) * 0.18 * control_match * rod_control
		if fish_pattern == "dive" and rod_lift > 0.0:
			controlled_hold_relief += rod_lift * depth_match * (1.0 + rod_tier * 0.10)
	var relief: float = max(0.0, float(current_fishing["tension"]) - 62.0) * 0.28 * rod_control * (0.68 + direction_match * 0.40 + depth_match * 0.24) + dive_control_relief + dash_control_relief + controlled_hold_relief
	var previous_tension: float = float(current_fishing["tension"])

	current_fishing["tension"] = clampf(float(current_fishing["tension"]) + (fish_pull + reel_tension + rod_lift_tension + mismatch_tension + dive_tension - line_relax - relief) * delta, 0.0, 125.0)
	var tension := float(current_fishing["tension"])
	current_fishing["fight_duration"] = float(current_fishing.get("fight_duration", 0.0)) + delta
	current_fishing["max_tension"] = max(float(current_fishing.get("max_tension", tension)), tension)
	current_fishing["min_tension"] = min(float(current_fishing.get("min_tension", tension)), tension)
	var line_ratio: float = float(current_fishing["line_out"]) / max(1.0, float(current_fishing["line_capacity"]))
	current_fishing["max_line_out_ratio"] = max(float(current_fishing.get("max_line_out_ratio", 0.0)), line_ratio)
	if max(previous_tension, tension) > FIGHT_HIGH_TENSION_CUE_THRESHOLD:
		current_fishing["tension_danger_time"] = float(current_fishing.get("tension_danger_time", 0.0)) + delta
		if is_reeling:
			current_fishing["danger_reel_time"] = float(current_fishing.get("danger_reel_time", 0.0)) + delta
	if float(current_fishing.get("strike_window", 0.0)) > 0.0:
		current_fishing["strike_window_time"] = float(current_fishing.get("strike_window_time", 0.0)) + delta
	var reel_gain: float = 0.45 + direction_match * 0.58 + depth_match * 0.32

	if tension > FIGHT_HIGH_TENSION_CUE_THRESHOLD:
		current_fishing["stamina"] = clampf(float(current_fishing["stamina"]) - (9.0 + rod_tier * 0.35) * delta, 0.0, 100.0)
		current_fishing["distance"] -= ((10.5 * reel_gain) if is_reeling else 2.0) * delta
	elif tension > 45.0:
		current_fishing["stamina"] = clampf(float(current_fishing["stamina"]) - (5.0 + rod_tier * 0.25) * delta, 0.0, 100.0)
		current_fishing["distance"] -= ((6.0 * reel_gain) if is_reeling else 0.5) * delta
	elif is_reeling:
		current_fishing["distance"] -= 3.2 * reel_gain * delta
	else:
		current_fishing["distance"] += float(fish["speed"]) * 1.2 * delta
	if burst_pressure > 0.0 and direction_match < 0.45:
		current_fishing["distance"] += (8.0 + float(fish["speed"]) * 4.0) * delta
	if burst_pressure > 0.0 and drag_ratio < 0.42:
		var dash_lineout_scale := 1.38 if fish_pattern == "dash" else 1.0
		current_fishing["line_out"] = min(float(current_fishing["line_capacity"]), float(current_fishing["line_out"]) + (10.0 + float(fish["speed"]) * 5.0) * dash_lineout_scale * delta)
		current_fishing["distance"] += (3.0 + float(fish["speed"]) * 2.0) * delta
	elif is_reeling:
		current_fishing["line_out"] = max(0.0, float(current_fishing["line_out"]) - (7.0 + 12.0 * drag_ratio) * delta)
	elif drag_ratio >= 0.52 and direction_match > 0.62 and line_ratio > 0.76:
		var line_brake_recovery := (5.4 + rod_tier * 0.32) * direction_match * lerpf(0.74, 1.06, drag_ratio)
		current_fishing["line_out"] = max(0.0, float(current_fishing["line_out"]) - line_brake_recovery * delta)
	update_bait_depth(delta, is_reeling)
	if is_reeling:
		current_fishing["fish_depth"] = move_toward(float(current_fishing["fish_depth"]), 0.35, delta * (0.22 + max(0.0, rod_pitch) * 0.45 + depth_match * 0.3))

	current_fishing["distance"] = clampf(float(current_fishing["distance"]), 0.0, 260.0)

	if tension < 8.0 and not is_reeling:
		current_fishing["slack"] += delta
		active_session["slack_time"] = float(active_session.get("slack_time", 0.0)) + delta
		if not bool(current_fishing.get("slack_active", false)):
			current_fishing["slack_events"] = int(current_fishing.get("slack_events", 0)) + 1
			current_fishing["slack_active"] = true
	else:
		current_fishing["slack"] = max(0.0, float(current_fishing["slack"]) - delta * 2.6)
		if float(current_fishing["slack"]) <= 0.05:
			current_fishing["slack_active"] = false

	var updated_line_ratio: float = float(current_fishing["line_out"]) / max(1.0, float(current_fishing["line_capacity"]))
	if updated_line_ratio > FIGHT_LINE_OUT_CUE_RATIO:
		current_fishing["line_out_warning_time"] = float(current_fishing.get("line_out_warning_time", 0.0)) + delta
	if updated_line_ratio >= 1.0:
		current_fishing["line_out_over_time"] = float(current_fishing.get("line_out_over_time", 0.0)) + delta * 0.58
	elif updated_line_ratio >= 0.95 and burst_pressure > 0.0:
		current_fishing["line_out_over_time"] = float(current_fishing.get("line_out_over_time", 0.0)) + delta * 0.20
	elif updated_line_ratio >= FIGHT_LINE_OUT_FAIL_RATIO and float(current_fishing.get("line_out_warning_time", 0.0)) > 4.0:
		current_fishing["line_out_over_time"] = float(current_fishing.get("line_out_over_time", 0.0)) + delta * 0.06
	elif updated_line_ratio >= 0.90 and burst_pressure > 0.0:
		current_fishing["line_out_over_time"] = float(current_fishing.get("line_out_over_time", 0.0)) + delta * 0.09
	elif updated_line_ratio >= 0.82 and fish_pattern == "dash" and float(current_fishing.get("line_out_warning_time", 0.0)) > 4.8:
		current_fishing["line_out_over_time"] = float(current_fishing.get("line_out_over_time", 0.0)) + delta * 0.035
	else:
		current_fishing["line_out_over_time"] = max(0.0, float(current_fishing.get("line_out_over_time", 0.0)) - delta * 2.0)
	var high_tension_cue: bool = max(previous_tension, tension) > FIGHT_HIGH_TENSION_CUE_THRESHOLD
	var warning_label := fight_warning_label()
	if risk_cue_is_actionable(max(previous_tension, tension), warning_label) or (high_tension_cue and float(current_fishing.get("tension_danger_time", 0.0)) <= 3.2):
		current_fishing["risk_cue_time"] = float(current_fishing.get("risk_cue_time", 0.0)) + delta

	if tension >= max_tension:
		current_fishing["line_overload_time"] = float(current_fishing.get("line_overload_time", 0.0)) + delta
	else:
		current_fishing["line_overload_time"] = max(0.0, float(current_fishing.get("line_overload_time", 0.0)) - delta * 2.4)

	if float(current_fishing.get("line_overload_time", 0.0)) > FIGHT_LINE_OVERLOAD_GRACE:
		fail_fishing("line_break")
	elif float(current_fishing["slack"]) > FIGHT_SLACK_GRACE:
		fail_fishing("slack_lost")
	elif float(current_fishing.get("line_out_over_time", 0.0)) > FIGHT_LINE_OUT_GRACE:
		fail_fishing("overdrag")
	elif float(current_fishing["distance"]) <= 5.0:
		start_landing()


func update_rod_aim(delta: float) -> void:
	var target := 0.0
	var pitch_target := 0.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		target -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		target += 1.0
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		pitch_target += 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		pitch_target -= 1.0
	if target == 0.0:
		target = rod_aim * 0.58
	if pitch_target == 0.0:
		pitch_target = rod_pitch_mouse if abs(rod_pitch_mouse) > 0.03 else rod_pitch * 0.58
	rod_aim = move_toward(rod_aim, target, delta * 3.8)
	rod_pitch = move_toward(rod_pitch, pitch_target, delta * 3.8)


func update_fish_motion(delta: float, fish: Dictionary) -> void:
	var side: float = float(current_fishing["fish_side"])
	var burst_timer: float = max(0.0, float(current_fishing["burst_timer"]) - delta)
	var cooldown: float = max(0.0, float(current_fishing["burst_cooldown"]) - delta)
	if cooldown <= 0.0 and burst_timer <= 0.0:
		burst_timer = randf_range(0.62, 0.98) if String(fish["pattern"]) == "dash" else randf_range(0.75, 1.2)
		cooldown = randf_range(1.3, 2.6) / float(fish["speed"])
		current_fishing["burst_side"] = -1.0 if randf() < 0.5 else 1.0
		start_strike_challenge(fish)
		status_text = "%s 도주! %s으로 낚싯대 대응" % [fish["name"], "왼쪽" if float(current_fishing["burst_side"]) < 0.0 else "오른쪽"]
	var target_side: float = float(current_fishing["burst_side"]) if burst_timer > 0.0 else sin(Time.get_ticks_msec() * 0.0017 * float(fish["speed"]) + float(fish["difficulty"])) * 0.45
	side = move_toward(side, target_side, delta * (1.8 + float(fish["speed"]) * (2.1 if burst_timer > 0.0 else 0.8)))
	var bottom_depth: float = float(current_fishing["bottom_depth"])
	var target_depth: float = preferred_depth_center(fish, bottom_depth)
	if burst_timer > 0.0 and String(fish["pattern"]) == "dive":
		target_depth = min(bottom_depth, target_depth + 1.9)
	elif burst_timer > 0.0:
		target_depth = clampf(target_depth + randf_range(-0.55, 0.85), 0.25, bottom_depth)
	current_fishing["fish_depth"] = move_toward(float(current_fishing["fish_depth"]), target_depth, delta * (0.45 + float(fish["speed"]) * 0.4))
	current_fishing["fish_side"] = clampf(side, -1.0, 1.0)
	current_fishing["max_fish_depth"] = max(float(current_fishing.get("max_fish_depth", current_fishing["fish_depth"])), float(current_fishing["fish_depth"]))
	current_fishing["min_fish_depth"] = min(float(current_fishing.get("min_fish_depth", current_fishing["fish_depth"])), float(current_fishing["fish_depth"]))
	current_fishing["max_abs_fish_side"] = max(float(current_fishing.get("max_abs_fish_side", 0.0)), abs(float(current_fishing["fish_side"])))
	current_fishing["burst_timer"] = burst_timer
	current_fishing["burst_cooldown"] = cooldown


func _complete_session(result: String, fail_reason: String = "") -> void:
	if active_session.is_empty():
		return
	active_session["result"] = result
	active_session["fail_reason"] = fail_reason
	active_session["asset_source_summary"] = asset_source_summary()
	active_session["asset_placeholder_keys"] = asset_placeholder_keys()
	active_session["asset_visual_review_state"] = "final_visual_blocked" if not asset_placeholder_keys().is_empty() else "final_visual_ready"
	active_session["feedback"] = result_feedback_text(result, fail_reason)
	active_session["feedback_action_key"] = result_feedback_action_key(result, fail_reason)
	active_session["feedback_controls"] = result_feedback_controls(result, fail_reason)
	active_session["practice_focus"] = result_practice_focus(result, fail_reason)
	active_session["review_metric"] = result_review_metric(result, fail_reason)
	active_session["review_hint"] = session_review_hint_text(active_session)
	if not current_fishing.is_empty():
		active_session["fight_duration"] = float(current_fishing.get("fight_duration", active_session.get("fight_duration", 0.0)))
		active_session["max_tension"] = float(current_fishing.get("max_tension", active_session.get("max_tension", 0.0)))
		active_session["min_tension"] = float(current_fishing.get("min_tension", active_session.get("min_tension", 0.0)))
		active_session["tension_danger_time"] = float(current_fishing.get("tension_danger_time", active_session.get("tension_danger_time", 0.0)))
		active_session["line_out_warning_time"] = float(current_fishing.get("line_out_warning_time", active_session.get("line_out_warning_time", 0.0)))
		active_session["strike_window_time"] = float(current_fishing.get("strike_window_time", active_session.get("strike_window_time", 0.0)))
		active_session["risk_cue_time"] = float(current_fishing.get("risk_cue_time", active_session.get("risk_cue_time", 0.0)))
		active_session["line_overload_time"] = float(current_fishing.get("line_overload_time", active_session.get("line_overload_time", 0.0)))
		active_session["line_out_over_time"] = float(current_fishing.get("line_out_over_time", active_session.get("line_out_over_time", 0.0)))
		active_session["slack_events"] = int(current_fishing.get("slack_events", active_session.get("slack_events", 0)))
		active_session["max_line_out_ratio"] = float(current_fishing.get("max_line_out_ratio", active_session.get("max_line_out_ratio", 0.0)))
		active_session["hookset_quality"] = String(current_fishing.get("hookset_quality", active_session.get("hookset_quality", "")))
		active_session["hookset_window_remaining"] = float(current_fishing.get("hookset_window_remaining", active_session.get("hookset_window_remaining", 0.0)))
		active_session["max_fish_depth"] = float(current_fishing.get("max_fish_depth", active_session.get("max_fish_depth", 0.0)))
		active_session["min_fish_depth"] = float(current_fishing.get("min_fish_depth", active_session.get("min_fish_depth", 0.0)))
		active_session["max_abs_fish_side"] = float(current_fishing.get("max_abs_fish_side", active_session.get("max_abs_fish_side", 0.0)))
		active_session["max_abs_rod_aim"] = float(current_fishing.get("max_abs_rod_aim", active_session.get("max_abs_rod_aim", 0.0)))
		active_session["max_rod_pitch"] = float(current_fishing.get("max_rod_pitch", active_session.get("max_rod_pitch", 0.0)))
		active_session["min_rod_pitch"] = float(current_fishing.get("min_rod_pitch", active_session.get("min_rod_pitch", 0.0)))
		active_session["avg_depth_match"] = float(current_fishing.get("avg_depth_match", active_session.get("avg_depth_match", 0.0)))
		active_session["reel_time"] = float(current_fishing.get("reel_time", active_session.get("reel_time", 0.0)))
		active_session["reel_release_time"] = float(current_fishing.get("reel_release_time", active_session.get("reel_release_time", 0.0)))
		active_session["danger_reel_time"] = float(current_fishing.get("danger_reel_time", active_session.get("danger_reel_time", 0.0)))
		active_session["rod_lift_time"] = float(current_fishing.get("rod_lift_time", active_session.get("rod_lift_time", 0.0)))
		active_session["side_match_time"] = float(current_fishing.get("side_match_time", active_session.get("side_match_time", 0.0)))
		active_session["depth_match_time"] = float(current_fishing.get("depth_match_time", active_session.get("depth_match_time", 0.0)))
		active_session["reel_start_count"] = int(current_fishing.get("reel_start_count", active_session.get("reel_start_count", 0)))
		active_session["reel_release_count"] = int(current_fishing.get("reel_release_count", active_session.get("reel_release_count", 0)))
		active_session["drag_adjustments"] = int(current_fishing.get("drag_adjustments", active_session.get("drag_adjustments", 0)))
		active_session["strike_attempts"] = int(current_fishing.get("strike_attempts", active_session.get("strike_attempts", 0)))
		active_session["perfect_hits"] = int(current_fishing.get("perfect_hits", active_session.get("perfect_hits", 0)))
	completed_sessions.push_front(active_session.duplicate(true))
	if completed_sessions.size() > 12:
		completed_sessions.pop_back()
	_write_session_telemetry(active_session)
	active_session = {}


func _write_session_telemetry(session: Dictionary) -> void:
	ensure_telemetry_parent_dir()
	var file: FileAccess = FileAccess.open(telemetry_path, FileAccess.READ_WRITE)
	if file == null:
		file = FileAccess.open(telemetry_path, FileAccess.WRITE)
	if file == null:
		return
	file.seek_end()
	file.store_line(JSON.stringify(session))
	file.close()


func ensure_telemetry_parent_dir() -> void:
	var absolute_path := ProjectSettings.globalize_path(telemetry_path)
	var base_dir := absolute_path.get_base_dir()
	if base_dir != "":
		DirAccess.make_dir_recursive_absolute(base_dir)


func timing_strike() -> void:
	if phase != FishingPhase.FIGHT:
		return
	var fish: Dictionary = current_fishing["fish"]
	current_fishing["strike_attempts"] = int(current_fishing.get("strike_attempts", 0)) + 1
	if strike_timing_is_hit():
		var hit_power: float = 8.0 + rod_tier * 1.15 + float(HOOK_SETUPS[hook_setup]["hold"]) * 2.8
		current_fishing["stamina"] = clampf(float(current_fishing["stamina"]) - hit_power, 0.0, 100.0)
		current_fishing["distance"] = max(0.0, float(current_fishing["distance"]) - (6.5 + rod_tier * 0.8))
		current_fishing["tension"] = clampf(float(current_fishing["tension"]) + 3.5, 0.0, 125.0)
		current_fishing["strike_window"] = 0.0
		current_fishing["impact"] = 1.0
		current_fishing["perfect_hits"] = int(current_fishing["perfect_hits"]) + 1
		status_text = "타격 성공! %s 균형 붕괴" % fish["name"]
	elif float(current_fishing.get("strike_window", 0.0)) > 0.0:
		current_fishing["tension"] = clampf(float(current_fishing["tension"]) + 6.0, 0.0, 125.0)
		current_fishing["distance"] = min(260.0, float(current_fishing["distance"]) + 2.5)
		current_fishing["strike_window"] = max(0.35, float(current_fishing.get("strike_window", 0.0)) - 0.25)
		status_text = "타격 빗나감: 반원 노란 구간에서 F/Space"
	else:
		current_fishing["tension"] = clampf(float(current_fishing["tension"]) + 9.5, 0.0, 125.0)
		current_fishing["distance"] = min(260.0, float(current_fishing["distance"]) + 5.0)
		status_text = "타이밍이 빨랐습니다. 장력이 튑니다"


func start_strike_challenge(fish: Dictionary) -> void:
	current_fishing["strike_duration"] = strike_duration_for_fish(fish)
	current_fishing["strike_window"] = current_fishing["strike_duration"]
	current_fishing["strike_width"] = strike_width_for_fish(fish)
	current_fishing["strike_speed"] = strike_speed_for_fish(fish)
	current_fishing["strike_cursor"] = randf_range(0.02, 0.18)
	current_fishing["strike_target"] = randf_range(0.30, 0.78)


func update_strike_challenge(delta: float) -> void:
	if current_fishing.is_empty() or float(current_fishing.get("strike_window", 0.0)) <= 0.0:
		return
	current_fishing["strike_window"] = max(0.0, float(current_fishing.get("strike_window", 0.0)) - delta)
	var cursor := float(current_fishing.get("strike_cursor", 0.0))
	var speed := float(current_fishing.get("strike_speed", 0.55))
	current_fishing["strike_cursor"] = fmod(cursor + delta * speed, 1.0)


func strike_timing_is_hit() -> bool:
	if current_fishing.is_empty() or float(current_fishing.get("strike_window", 0.0)) <= 0.0:
		return false
	var cursor := float(current_fishing.get("strike_cursor", 0.0))
	var target := float(current_fishing.get("strike_target", 0.5))
	var width := float(current_fishing.get("strike_width", 0.16))
	return abs(cursor - target) <= width * 0.5


func strike_width_for_fish(fish: Dictionary) -> float:
	var rarity := String(fish.get("rarity", "common"))
	var rarity_width: float = float({"common": 0.24, "uncommon": 0.19, "rare": 0.145, "legend": 0.105}.get(rarity, 0.18))
	var difficulty_trim := clampf(float(fish.get("difficulty", 30.0)) / 120.0, 0.0, 0.18)
	return clampf(float(rarity_width) - difficulty_trim * 0.35, 0.075, 0.26)


func strike_duration_for_fish(fish: Dictionary) -> float:
	var rarity := String(fish.get("rarity", "common"))
	var rarity_duration: float = float({"common": 3.0, "uncommon": 2.8, "rare": 2.55, "legend": 2.35}.get(rarity, 2.7))
	return float(rarity_duration) + rod_tier * 0.03


func strike_speed_for_fish(fish: Dictionary) -> float:
	var speed := 0.42 + float(fish.get("speed", 1.0)) * 0.16 + float(fish.get("difficulty", 30.0)) * 0.0018
	if String(fish.get("rarity", "common")) == "legend":
		speed += 0.08
	return clampf(speed, 0.42, 0.78)


func update_bait_depth(delta: float, is_reeling: bool) -> void:
	var bottom_depth: float = float(current_fishing["bottom_depth"])
	if selected_bait == "lure":
		var target: float = 0.65 if is_reeling else min(bottom_depth, float(current_fishing["bait_depth"]) + 1.4)
		current_fishing["bait_depth"] = move_toward(float(current_fishing["bait_depth"]), target, delta * (0.7 + float(current_fishing["fish"]["speed"]) * 0.35))
	else:
		current_fishing["bait_depth"] = rig_depth(bottom_depth)


func rod_depth_match() -> float:
	var bottom_depth: float = max(0.8, float(current_fishing["bottom_depth"]))
	var fish_depth: float = float(current_fishing["fish_depth"])
	var desired_pitch: float = 1.0 - (fish_depth / bottom_depth) * 2.0
	return 1.0 - clampf(abs(rod_pitch - desired_pitch), 0.0, 2.0) / 2.0


func max_cast_distance(spot: Dictionary) -> float:
	return float(spot["depth_profile"]["max_cast"])


func spot_bottom_depth(spot: Dictionary, cast_distance: float) -> float:
	var profile: Dictionary = spot["depth_profile"]
	var t: float = clampf(cast_distance / max_cast_distance(spot), 0.0, 1.0)
	if t < 0.5:
		return lerpf(float(profile["near"]), float(profile["mid"]), t / 0.5)
	return lerpf(float(profile["mid"]), float(profile["far"]), (t - 0.5) / 0.5)


func rig_depth(bottom_depth: float) -> float:
	return clampf(float_depth_m, MIN_FLOAT_DEPTH, min(MAX_FLOAT_DEPTH, bottom_depth - 0.08))


func depth_preference_score(fish: Dictionary, bait_depth: float, bottom_depth: float) -> float:
	var min_depth: float = min(float(fish["depth_min"]), bottom_depth)
	var max_depth: float = min(float(fish["depth_max"]), bottom_depth)
	if bait_depth >= min_depth and bait_depth <= max_depth:
		return 1.0
	var gap: float = min(abs(bait_depth - min_depth), abs(bait_depth - max_depth))
	return clampf(1.0 - gap * 0.34, 0.12, 0.72)


func preferred_depth_center(fish: Dictionary, bottom_depth: float) -> float:
	return clampf((float(fish["depth_min"]) + float(fish["depth_max"])) * 0.5, 0.25, bottom_depth)


func fish_pattern_pull(fish: Dictionary, time: float) -> float:
	var difficulty := float(fish["difficulty"])
	match String(fish["pattern"]):
		"dash":
			return difficulty * (1.30 if sin(time * 3.4 + difficulty) > 0.66 else 0.38)
		"dive":
			return difficulty * (1.08 if sin(time * 1.8 + difficulty) > 0.15 else 0.24)
		"erratic":
			return difficulty * (0.25 + abs(sin(time * 5.2 + difficulty) * cos(time * 2.7)) * 1.25)
		_:
			return difficulty * (0.35 + max(0.0, sin(time * 2.0 + difficulty)) * 0.65)


func preferred_depth(fish: Dictionary) -> float:
	return (float(fish["depth_min"]) + float(fish["depth_max"])) * 0.5


func finish_fishing() -> void:
	if online_mode == OnlineMode.CLIENT:
		# Server handles bag/metrics/persistence — just clean up local state
		phase = FishingPhase.NONE
		current_fishing = {}
		reeling = false
		mouse_reeling = false
		rod_lift_pressed = false
		restore_follow_camera()
		return
	var fish: Dictionary = ensure_fish_individual_fields(current_fishing["fish"])
	bag.append(fish)
	if not discovered.has(fish["name"]):
		discovered.append(fish["name"])
		store_current_region_discovery()
	metrics["caught"] += 1
	if fish["rarity"] == "rare" or fish["rarity"] == "legend":
		metrics["rare"] += 1
	push_log("성공: %s %dcm" % [fish["name"], fish["size"]])
	status_text = "%s 포획 · 보상 선택 대기" % fish["name"]
	_complete_session("caught")
	status_text += " · 리뷰: 보상"
	phase = FishingPhase.NONE
	current_fishing = {}
	reeling = false
	mouse_reeling = false
	rod_lift_pressed = false
	restore_follow_camera()
	save_game()
	_sync_supabase_fish(fish)


func fail_fishing(reason: String) -> void:
	if online_mode == OnlineMode.CLIENT:
		# Server handles metrics/persistence — just clean up local state
		phase = FishingPhase.NONE
		current_fishing = {}
		reeling = false
		mouse_reeling = false
		rod_lift_pressed = false
		restore_follow_camera()
		return
	metrics["failed"] += 1
	var label := fail_reason_label(reason)
	push_log("실패: %s" % label)
	status_text = "낚시 실패: %s · %s" % [label, result_feedback_text("failed", reason)]
	_complete_session("failed", reason)
	status_text += " · 리뷰: %s" % latest_session_review_hint()
	phase = FishingPhase.NONE
	current_fishing = {}
	reeling = false
	mouse_reeling = false
	rod_lift_pressed = false
	restore_follow_camera()
	save_game()


func fail_reason_label(reason: String) -> String:
	match reason:
		"line_break":
			return "장력 초과로 줄이 끊어짐"
		"slack_lost":
			return "줄이 너무 느슨해져 탈출"
		"missed_hookset":
			return "훅셋 타이밍 놓침"
		"overdrag":
			return "드래그/줄 풀림 과다"
		_:
			return reason


func result_feedback_text(result: String, fail_reason: String = "") -> String:
	if result == "caught":
		return "Tab 수족관 · V 전시 / G 판매"
	match fail_reason:
		"line_break":
			return "좌클릭을 떼고 휠↓로 드래그를 낮춰 장력 피크를 줄이세요"
		"slack_lost":
			return "좌클릭을 짧게 눌러 느슨함을 먼저 지우세요"
		"missed_hookset":
			return "찌가 크게 움직일 때 F 또는 Space"
		"overdrag":
			return "휠↑로 드래그를 올리고 마우스 좌우로 도주 방향에 로드를 맞추세요"
		_:
			return "장력과 줄풀림을 보고 다음 캐스팅을 조정하세요"


func result_feedback_action_key(result: String, fail_reason: String = "") -> String:
	if result == "caught":
		return "aquarium_or_sell"
	match fail_reason:
		"line_break":
			return "release_reel_reduce_drag"
		"slack_lost":
			return "short_reel_recover_slack"
		"missed_hookset":
			return "hookset_on_bobber_spike"
		"overdrag":
			return "raise_drag_match_side"
		_:
			return "read_tension_lineout"


func result_feedback_controls(result: String, fail_reason: String = "") -> String:
	if result == "caught":
		return "Tab,V,G"
	match fail_reason:
		"line_break":
			return "좌클릭 release,휠↓"
		"slack_lost":
			return "좌클릭 short"
		"missed_hookset":
			return "F,Space"
		"overdrag":
			return "휠↑,마우스좌우"
		_:
			return "HUD,cue"


func result_practice_focus(result: String, fail_reason: String = "") -> String:
	if result == "caught":
		return "전시/판매를 바로 선택하고 보상 변화를 확인"
	match fail_reason:
		"line_break":
			return "위험 라벨이 뜨면 좌클릭을 떼고 휠↓로 드래그를 낮추는 연습"
		"slack_lost":
			return "느슨 라벨이 뜨면 짧게 감아 줄 장력을 복구"
		"missed_hookset":
			return "찌가 크게 잠길 때 1초 안에 훅셋"
		"overdrag":
			return "줄풀림 라벨에서 드래그와 좌우 로드 대응"
		_:
			return "하단 cue를 보고 한 행동씩만 조정"


func result_review_metric(result: String, fail_reason: String = "") -> String:
	if result == "caught":
		return "보상 선택까지 5초 안에 이해되는가"
	match fail_reason:
		"line_break":
			return "max_tension, danger_reel_time, 드래그 조절 반응"
		"slack_lost":
			return "slack_time과 짧은 릴 반응"
		"missed_hookset":
			return "hookset_window_remaining과 입질 가독성"
		"overdrag":
			return "max_line_out_ratio와 드래그 조절"
		_:
			return "실패 원인이 결과창에서 바로 읽히는가"


func create_catch(spot: Dictionary, bait_key: String, bait_depth: float, bottom_depth: float, cast_distance: float) -> Dictionary:
	return FishSpawnerScript.new().roll(spot, bait_key, bait_depth, bottom_depth, cast_distance, fish_catalog, hook_setup, rod_tier)


func _update_player(delta: float) -> void:
	var dir := Vector2.ZERO
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		dir.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		dir.x += 1.0
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		dir.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		dir.y += 1.0
	if dir == Vector2.ZERO:
		player_is_moving = false
		return
	dir = dir.normalized()
	player_is_moving = true
	player_move_dir = dir
	player_walk_time += delta
	if dir.x != 0:
		player_facing = sign(dir.x)
	var next_x := player_pos + Vector2(dir.x * 250.0 * delta, 0)
	var next_y := player_pos + Vector2(0, dir.y * 250.0 * delta)
	if is_walkable(next_x):
		player_pos.x = next_x.x
	if is_walkable(next_y):
		player_pos.y = next_y.y


func is_walkable(pos: Vector2) -> bool:
	if current_region_map != null and current_region_map.is_ready():
		return current_region_map.is_walkable(pos)
	return WalkableMapScript.new().is_walkable(pos, current_world_size, fishing_spots)


func is_water(pos: Vector2) -> bool:
	if current_region_map != null and current_region_map.is_ready():
		return current_region_map.is_water(pos)
	return WalkableMapScript.new().is_water(pos)


func nearest_spot() -> Dictionary:
	for spot in fishing_spots:
		if player_pos.distance_to(spot["pos"]) < 66.0:
			return spot
	return {}


func cycle_bait(direction: int) -> void:
	if online_mode == OnlineMode.CLIENT:
		rpc_id(1, "request_cycle_bait", direction)
		return
	var index := BAIT_KEYS.find(selected_bait)
	selected_bait = BAIT_KEYS[(index + direction + BAIT_KEYS.size()) % BAIT_KEYS.size()]
	push_log("미끼: %s" % bait_catalog[selected_bait]["label"])


func buy_bait() -> void:
	if online_mode == OnlineMode.CLIENT:
		rpc_id(1, "request_buy_bait")
		return
	var cost := int(bait_catalog[selected_bait]["cost"])
	if gold < cost:
		status_text = "골드가 부족합니다"
		return
	gold -= cost
	bait[selected_bait] += 5
	push_log("%s 5개 구매" % bait_catalog[selected_bait]["label"])
	save_game()


func cycle_line() -> void:
	if online_mode == OnlineMode.CLIENT:
		rpc_id(1, "request_cycle_line")
		return
	line_setup = (line_setup + 1) % LINE_SETUPS.size()
	push_log("줄: %s" % LINE_SETUPS[line_setup]["label"])


func cycle_hook() -> void:
	if online_mode == OnlineMode.CLIENT:
		rpc_id(1, "request_cycle_hook")
		return
	hook_setup = (hook_setup + 1) % HOOK_SETUPS.size()
	push_log("바늘: %s" % HOOK_SETUPS[hook_setup]["label"])


func adjust_float_depth(amount: float) -> void:
	float_depth_m = clampf(float_depth_m + amount, MIN_FLOAT_DEPTH, MAX_FLOAT_DEPTH)
	push_log("찌 수심: %.1fm" % float_depth_m)


func upgrade_rod() -> void:
	if online_mode == OnlineMode.CLIENT:
		rpc_id(1, "request_upgrade_rod")
		return
	if rod_tier >= 10:
		status_text = "낚싯대가 이미 티어 10입니다"
		return
	if not quest_for_next_tier_done():
		status_text = "다음 티어 퀘스트를 먼저 완료하세요"
		return
	var cost := rod_upgrade_cost()
	if gold < cost:
		status_text = "티어 업 비용 %dG가 필요합니다" % cost
		return
	gold -= cost
	rod_tier += 1
	push_log("낚싯대 티어 %d 달성" % rod_tier)
	status_text = "낚싯대 티어 %d" % rod_tier
	save_game()


func quest_for_next_tier_done() -> bool:
	return ProgressionManagerScript.new().quest_for_next_tier_done(rod_tier, metrics, aquarium, discovered)


func current_tier_quest() -> Dictionary:
	return ProgressionManagerScript.new().current_tier_quest(rod_tier, metrics, aquarium, discovered)


func rod_upgrade_cost() -> int:
	return ProgressionManagerScript.new().rod_upgrade_cost(rod_tier)


func sell_bag() -> void:
	if online_mode == OnlineMode.CLIENT:
		rpc_id(1, "request_sell_bag")
		return
	if bag.is_empty():
		status_text = "판매할 물고기가 없습니다"
		return
	var total := bag_sell_value()
	gold += total
	metrics["earned"] += total
	metrics["sold"] += bag.size()
	bag.clear()
	status_text = "가방 판매 완료 · +%dG" % total
	push_log("가방 판매 %dG" % total)
	save_game()


func exhibit_first_bag_fish() -> void:
	if bag.is_empty():
		return
	if not AquariumManagerScript.new().can_exhibit(aquarium, tank_limit):
		status_text = "전시 수조가 가득 찼습니다"
		return
	var fish: Dictionary = bag.pop_front()
	aquarium.append(fish)
	metrics["exhibited"] += 1
	status_text = "%s 전시 완료 · 수익 %.1fG/s" % [String(fish["name"]), income_per_second()]
	push_log("전시: %s" % fish["name"])
	save_game()


func breeding_pair_indices() -> Array:
	return breeding_manager.selected_pair(aquarium, breeding_parent_a_index, breeding_parent_b_index)


func breeding_preview_child() -> Dictionary:
	return FishSpeciesScript.hydrate_individual(breeding_manager.preview_selected_offspring(aquarium, breeding_parent_a_index, breeding_parent_b_index, breeding_seed), fish_catalog)


func cycle_breeding_parent(slot: int, direction: int) -> void:
	if aquarium.size() < 2:
		status_text = "교배할 부모가 부족합니다"
		return
	if slot == 0:
		breeding_parent_a_index = wrapi(breeding_parent_a_index + direction, 0, aquarium.size())
		if breeding_parent_a_index == breeding_parent_b_index:
			breeding_parent_a_index = wrapi(breeding_parent_a_index + direction, 0, aquarium.size())
	else:
		breeding_parent_b_index = wrapi(breeding_parent_b_index + direction, 0, aquarium.size())
		if breeding_parent_b_index == breeding_parent_a_index:
			breeding_parent_b_index = wrapi(breeding_parent_b_index + direction, 0, aquarium.size())
	status_text = "교배 부모 선택 · %s" % breeding_selection_label()


func breeding_selection_label() -> String:
	var pair := breeding_pair_indices()
	if pair.size() < 2:
		return "호환 쌍 없음"
	var parent_a: Dictionary = aquarium[int(pair[0])]
	var parent_b: Dictionary = aquarium[int(pair[1])]
	return "A%d %s + B%d %s" % [int(pair[0]) + 1, String(parent_a.get("name", "?")), int(pair[1]) + 1, String(parent_b.get("name", "?"))]


func breed_first_compatible_pair() -> void:
	if not AquariumManagerScript.new().can_exhibit(aquarium, tank_limit):
		status_text = "교배 결과를 둘 공간이 없습니다"
		return
	var pair := breeding_pair_indices()
	if pair.size() < 2:
		status_text = "같은 체형 부모 2마리가 필요합니다"
		return
	var child_record: Dictionary = breeding_manager.breed_pair(aquarium[int(pair[0])], aquarium[int(pair[1])], breeding_seed, true)
	var child := ensure_fish_individual_fields(FishSpeciesScript.hydrate_individual(child_record, fish_catalog))
	aquarium.append(child)
	latest_offspring_id = String(child.get("individual_id", ""))
	breeding_seed += 11
	status_text = "교배 성공 · %s %s" % [String(child.get("name", "자식")), String(child.get("body_group", ""))]
	push_log("교배: %s" % String(child.get("individual_id", "")))
	save_game()


func breeding_hint_text() -> String:
	var pair := breeding_pair_indices()
	if pair.size() < 2:
		return "힌트: 같은 체형끼리만 preview 가능"
	var hint: Dictionary = breeding_manager.offspring_hint(aquarium[int(pair[0])], aquarium[int(pair[1])], breeding_seed)
	return "힌트: 광택 %d%% · 변이 %d%% · 매력 %.1f+" % [int(hint.get("shine_chance", 0)), int(hint.get("mutation_chance", 0)), float(hint.get("appeal_min", 1.0))]


func breeding_probability_text() -> String:
	var pair := breeding_pair_indices()
	if pair.size() < 2:
		return "확률: 호환 부모를 먼저 선택"
	var hint: Dictionary = breeding_manager.offspring_hint(aquarium[int(pair[0])], aquarium[int(pair[1])], breeding_seed)
	var same_text := "동종 안정" if bool(hint.get("same_species", false)) else "교차 변이"
	return "확률: 광택 %d%% · 변이 %d%% · %s" % [int(hint.get("shine_chance", 0)), int(hint.get("mutation_chance", 0)), same_text]


func breeding_gene_summary(fish: Dictionary) -> String:
	var genes: Dictionary = fish.get("genes", {})
	return "%s/%s/%s/%s" % [
		String(genes.get("body_color", "-")),
		String(genes.get("pattern", "-")),
		String(genes.get("tail_type", "-")),
		String(genes.get("fin_type", "-")),
	]


func latest_offspring_index() -> int:
	for index in range(aquarium.size() - 1, -1, -1):
		var fish: Dictionary = aquarium[index]
		if String(fish.get("individual_id", "")) == latest_offspring_id or String(fish.get("breeding_state", "")) == "offspring":
			return index
	return -1


func offspring_sell_value(fish: Dictionary) -> int:
	return max(1, int(round(float(fish.get("value", 8)) * (0.75 + float(fish.get("rarity_score", 1.0)) * 0.30))))


func sell_latest_offspring() -> void:
	var index := latest_offspring_index()
	if index < 0:
		status_text = "판매할 교배 자식이 없습니다"
		return
	var fish: Dictionary = aquarium.pop_at(index)
	var value := offspring_sell_value(fish)
	gold += value
	metrics["earned"] += value
	metrics["sold"] += 1
	status_text = "교배 자식 판매 · +%dG" % value
	push_log("교배 판매: %s" % String(fish.get("individual_id", "")))
	latest_offspring_id = ""
	save_game()


func income_per_second() -> float:
	return AquariumManagerScript.new().income_per_second(aquarium, rod_tier)


func total_appeal() -> float:
	return AquariumManagerScript.new().total_appeal(aquarium)


func bag_sell_value() -> int:
	var total := 0
	for fish in bag:
		total += int(fish["value"])
	return total


func next_exhibit_income_delta() -> float:
	if bag.is_empty():
		return 0.0
	if not AquariumManagerScript.new().can_exhibit(aquarium, tank_limit):
		return 0.0
	var preview := aquarium.duplicate(true)
	preview.append(bag[0])
	var manager := AquariumManagerScript.new()
	return max(0.0, manager.income_per_second(preview, rod_tier) - manager.income_per_second(aquarium, rod_tier))


func aquarium_bonuses() -> Array:
	return AquariumManagerScript.new().bonuses(aquarium)


func aquarium_bonus_multiplier() -> float:
	return AquariumManagerScript.new().bonus_multiplier(aquarium)


func count_by(items: Array, key: String) -> Dictionary:
	var counts := {}
	for item in items:
		var value := String(item.get(key, "unknown"))
		counts[value] = int(counts.get(value, 0)) + 1
	return counts


func habitat_label(habitat: String) -> String:
	return {"river": "강", "lake": "호수", "sea": "바다"}.get(habitat, habitat)


func rarity_label(rarity: String) -> String:
	return {"common": "일반", "uncommon": "희귀", "rare": "대물", "legend": "전설"}.get(rarity, rarity)


func push_log(text: String) -> void:
	metrics["log"].push_front(text)
	if metrics["log"].size() > 6:
		metrics["log"].pop_back()


func _update_ui() -> void:
	if main_menu_visible:
		if hud_root != null:
			hud_root.visible = false
		return
	if hud_root != null:
		hud_root.visible = true
	var active_fishing := view_mode == ViewMode.FISHERY and phase != FishingPhase.NONE
	var idle_fishery := view_mode == ViewMode.FISHERY and phase == FishingPhase.NONE
	var viewport_width := get_viewport_rect().size.x
	top_label.text = fit_text_to_width("낚시 수족관 · %dG · %s x%d · %d/8 · T%d" % [int(gold), bait_catalog[selected_bait]["label"], int(bait[selected_bait]), bag.size(), rod_tier], 310.0, 14)
	status_label.text = fit_text_to_width(status_text, maxf(280.0, viewport_width - 80.0), 12)
	bait_label.text = fit_two_line_text("Q/E %s x%d" % [bait_catalog[selected_bait]["label"], int(bait[selected_bait])], "가방 %d/8" % bag.size(), 176.0, 12)
	rod_label.text = fit_two_line_text("T%d R%s · C%.1f" % [rod_tier, rod_upgrade_short_status_text(), float_depth_m], "Z%s · X%s" % [line_short_label(), hook_short_label()], 244.0, 12)
	fight_label.text = fit_two_line_text(idle_fishery_goal_line_text(), idle_fishery_action_line_text(), 418.0, 12) if idle_fishery else fit_text_to_width(fight_text(), 304.0, 14)
	action_button.text = fit_two_line_text("F", action_text().replace("상호작용", "상호작용"), 104.0, 12)
	top_label.visible = not active_fishing
	status_label.visible = idle_fishery
	action_button.visible = idle_fishery
	if nav_tabs != null:
		nav_tabs.visible = not active_fishing
	if bottom_hud != null:
		bottom_hud.visible = false
	for index in range(mode_buttons.size()):
		mode_buttons[index].button_pressed = index == view_mode
	if side_panel != null:
		side_panel.visible = false
		_update_side_panel()
		_update_side_panel_layout()
	else:
		_update_side_panel()


func action_text() -> String:
	match phase:
		FishingPhase.AIMING:
			return "릴리즈 캐스팅"
		FishingPhase.CASTING:
			return "착수 중"
		FishingPhase.WAITING:
			return "입질 대기"
		FishingPhase.HOOK:
			return "F 훅셋"
		FishingPhase.FIGHT:
			return "F/Space 릴"
		FishingPhase.LANDING:
			return "F 랜딩"
		_:
			var spot := nearest_spot()
			return "F %s 낚시" % spot["name"] if not spot.is_empty() else "F 상호작용"


func fight_text() -> String:
	if phase == FishingPhase.NONE:
		return "장력 -  거리 -  피로도 -"
	var side := float(current_fishing.get("fish_side", 0.0))
	var side_text := "좌" if side < -0.22 else ("우" if side > 0.22 else "중")
	var timing_text := " HIT" if float(current_fishing.get("strike_window", 0.0)) > 0.0 else ""
	return "%s  장력 %d%%  거리 %dm  줄 %dm  드래그 %d/10  수심 %.1f/%.1fm  방향 %s%s" % [fight_warning_label(), int(current_fishing.get("tension", 0)), int(current_fishing.get("distance", 0)), int(current_fishing.get("line_out", 0)), drag_level, float(current_fishing.get("fish_depth", 0.0)), float(current_fishing.get("bottom_depth", 0.0)), side_text, timing_text]


func fight_warning_label() -> String:
	if current_fishing.is_empty():
		return "대기"
	var tension := float(current_fishing.get("tension", 0.0))
	var slack := float(current_fishing.get("slack", 0.0))
	var line_out := float(current_fishing.get("line_out", 0.0))
	var capacity: float = max(1.0, float(current_fishing.get("line_capacity", 1.0)))
	if tension > FIGHT_HIGH_TENSION_CUE_THRESHOLD:
		return "위험"
	if slack > 3.0:
		return "느슨"
	if line_out / capacity > FIGHT_LINE_OUT_CUE_RATIO:
		return "풀림"
	if float(current_fishing.get("strike_window", 0.0)) > 0.0:
		return "타격"
	if tension > 56.0:
		return "유지"
	return "감기"


func risk_cue_is_actionable(tension_peak: float, warning_label: String) -> bool:
	match warning_label:
		"위험":
			return tension_peak > FIGHT_HIGH_TENSION_FAIL_THRESHOLD or float(current_fishing.get("tension_danger_time", 0.0)) <= 4.4
		"느슨", "풀림", "타격":
			return true
		_:
			return false


func fishing_cue_text() -> String:
	match phase:
		FishingPhase.AIMING:
			return "좌클릭을 떼서 캐스팅"
		FishingPhase.CASTING:
			return "착수 중"
		FishingPhase.WAITING:
			return "찌 움직임을 보세요"
		FishingPhase.HOOK:
			return "지금 F 또는 Space"
		FishingPhase.FIGHT:
			match fight_warning_label():
				"위험":
					if float(current_fishing.get("tension_danger_time", 0.0)) > 4.4 and float(current_fishing.get("tension", 0.0)) < FIGHT_HIGH_TENSION_FAIL_THRESHOLD:
						return "위험 안정: 릴 금지 · 우클릭 로드 유지"
					return "줄 위험: 좌클릭 떼기 · 휠↓ · 우클릭으로 버티기"
				"느슨":
					return "줄 느슨함: 짧게 릴 감기"
				"풀림":
					return "줄풀림: 휠↑ 드래그 · 마우스 좌우 맞추기"
				"타격":
					return "타격 반원: 노란 구간에서 F 또는 Space"
				_:
					return fish_behavior_cue_text()
		FishingPhase.LANDING:
			return "가까움: F 또는 좌클릭 랜딩"
		_:
			return ""


func fish_behavior_cue_text() -> String:
	if current_fishing.is_empty():
		return ""
	var fish: Dictionary = current_fishing.get("fish", {})
	var side := float(current_fishing.get("fish_side", 0.0))
	var side_text := "왼쪽" if side < -0.22 else ("오른쪽" if side > 0.22 else "중앙")
	var depth_ratio: float = float(current_fishing.get("fish_depth", 0.0)) / max(0.8, float(current_fishing.get("bottom_depth", 1.0)))
	match String(fish.get("pattern", "steady")):
		"dash":
			return "패턴 돌진 %s: 마우스 좌우 맞춤 · 좌클릭 짧게" % side_text
		"dive":
			if depth_ratio > 0.68:
				return "잠수 깊음: 우클릭/마우스↑ 로드 리프트"
			return "잠수 준비: W/S·마우스 상하 각도"
		"erratic":
			return "흔들림 %s: 방향 바뀔 때 마우스 좌우" % side_text
		_:
			return "유지 %s: 장력 45~75%%" % side_text


func fish_pattern_label() -> String:
	if current_fishing.is_empty():
		return "유지"
	var fish: Dictionary = current_fishing.get("fish", {})
	match String(fish.get("pattern", "steady")):
		"dash":
			return "돌진"
		"dive":
			return "잠수"
		"erratic":
			return "흔들림"
		_:
			return "유지"


func fight_warning_color() -> Color:
	match fight_warning_label():
		"위험":
			return Color("#df6b57")
		"느슨":
			return Color("#f2a93b")
		"풀림":
			return Color("#9d8cff")
		"타격":
			return Color("#fff3a3")
		_:
			return Color("#fffaf0")


func _update_side_panel() -> void:
	var use_custom_fishery_panel := view_mode == ViewMode.FISHERY
	if panel_title != null:
		panel_title.visible = not use_custom_fishery_panel
	if panel_body != null:
		panel_body.visible = not use_custom_fishery_panel
	if quest_body != null:
		quest_body.visible = not use_custom_fishery_panel
	if view_mode == ViewMode.FISHERY:
		panel_title.text = "장비"
		panel_body.text = ""
	elif view_mode == ViewMode.AQUARIUM:
		panel_title.text = "수족관"
		panel_body.text = "[b]운영[/b]\n전시 %d/%d · %.1fG/s\n매력 %.1f · x%.2f\n%s\n\n[b]전시[/b]\n%s" % [aquarium.size(), tank_limit, income_per_second(), total_appeal(), aquarium_bonus_multiplier(), aquarium_bonus_short_text(), aquarium_list_text()]
	elif view_mode == ViewMode.COLLECTION:
		panel_title.text = "도감"
		panel_body.text = "[b]진행[/b]\n발견 %d/%d · %.0f%%\n%s\n\n[b]다음 단서[/b]\n%s" % [discovered.size(), fish_catalog.size(), collection_completion_ratio() * 100.0, collection_rarity_summary(), collection_next_hint()]
	else:
		panel_title.text = "에셋 검수"
		panel_body.text = asset_review_panel_text()
	var quest := current_tier_quest()
	if view_mode == ViewMode.FISHERY:
		quest_body.text = ""
	elif view_mode == ViewMode.AQUARIUM:
		quest_body.text = "[b]보관[/b]\n%s\n\n[b]조작[/b]\nV 전시 · G 판매\n1 낚시터 · 3 도감" % [String(aquarium_reward_lines()[3])]
	elif view_mode == ViewMode.COLLECTION:
		quest_body.text = "[b]전략[/b]\n수심/미끼/서식지 단서로 다음 포인트 선택\n\n[b]조작[/b]\n1 낚시터 · 2 수족관\nTab 화면 전환"
	else:
		quest_body.text = "[b]낚싯대 티어[/b]\nT%d / T10\n%s\n%s\n\n[b]조작[/b]\n좌클릭 홀드/릴리즈 캐스팅\n좌클릭 릴 · 우클릭 로드\n휠 드래그 · 마우스 방향\n수족관 전시: V" % [rod_tier, quest["label"], quest["progress"]]


func _update_side_panel_layout() -> void:
	if side_panel == null or panel_body == null or quest_body == null:
		return
	var viewport_size := get_viewport_rect().size
	if view_mode == ViewMode.FISHERY:
		var compact_size := fishery_side_panel_size()
		side_panel.position = Vector2(maxf(18.0, viewport_size.x - compact_size.x - 22.0), 92.0)
		side_panel.custom_minimum_size = compact_size
		side_panel.set_size(compact_size)
		panel_body.fit_content = false
		quest_body.fit_content = false
		panel_body.custom_minimum_size = Vector2.ZERO
		quest_body.custom_minimum_size = Vector2.ZERO
		panel_body.add_theme_font_size_override("normal_font_size", 13)
		quest_body.add_theme_font_size_override("normal_font_size", 13)
	elif view_mode == ViewMode.AQUARIUM:
		var aquarium_size := Vector2(286, 430)
		side_panel.position = Vector2(maxf(18.0, viewport_size.x - aquarium_size.x - 30.0), 92.0)
		side_panel.custom_minimum_size = aquarium_size
		side_panel.set_size(aquarium_size)
		panel_body.fit_content = false
		quest_body.fit_content = false
		panel_body.custom_minimum_size = Vector2(258, 236)
		quest_body.custom_minimum_size = Vector2(258, 128)
		panel_body.add_theme_font_size_override("normal_font_size", 13)
		quest_body.add_theme_font_size_override("normal_font_size", 13)
	elif view_mode == ViewMode.COLLECTION:
		var collection_size := Vector2(266, 336)
		side_panel.position = Vector2(maxf(18.0, viewport_size.x - collection_size.x - 36.0), 108.0)
		side_panel.custom_minimum_size = collection_size
		side_panel.set_size(collection_size)
		panel_body.fit_content = false
		quest_body.fit_content = false
		panel_body.custom_minimum_size = Vector2(238, 158)
		quest_body.custom_minimum_size = Vector2(238, 116)
		panel_body.add_theme_font_size_override("normal_font_size", 13)
		quest_body.add_theme_font_size_override("normal_font_size", 13)
	else:
		side_panel.position = Vector2(maxf(18.0, viewport_size.x - 350.0), 86.0)
		side_panel.custom_minimum_size = Vector2(330, 610)
		side_panel.set_size(Vector2(330, 610))
		panel_body.fit_content = true
		quest_body.fit_content = true
		panel_body.custom_minimum_size = Vector2(300, 250)
		quest_body.custom_minimum_size = Vector2(300, 260)
		panel_body.add_theme_font_size_override("normal_font_size", 14)
		quest_body.add_theme_font_size_override("normal_font_size", 14)


func compact_log_text() -> String:
	if metrics["log"].is_empty():
		return "아직 기록 없음"
	var lines := []
	for index in range(min(4, metrics["log"].size())):
		lines.append(String(metrics["log"][index]))
	return "\n".join(lines)


func compact_session_summary_text() -> String:
	if completed_sessions.is_empty():
		return "최근 낚시 결과 없음"
	var session: Dictionary = completed_sessions[0]
	var result := String(session.get("result", "-"))
	var reason := String(session.get("fail_reason", ""))
	var label := fail_reason_label(reason) if reason != "" else result
	return "%s · %s\n장력 %d-%d · %.1fs" % [
		String(session.get("fish_id", "-")),
		label,
		int(session.get("min_tension", 0)),
		int(session.get("max_tension", 0)),
		float(session.get("fight_duration", 0.0)),
	]


func session_summary_text() -> String:
	if completed_sessions.is_empty():
		return "기록 없음"
	var session: Dictionary = completed_sessions[0]
	var reason := fail_reason_label(String(session.get("fail_reason", ""))) if String(session.get("fail_reason", "")) != "" else "-"
	var summary := "%s · %s · %.1fs · 장력 %d-%d · 느슨함 %.1fs" % [
		String(session.get("fish_id", "-")),
		String(session.get("result", "-")) if reason == "-" else reason,
		float(session.get("fight_duration", 0.0)),
		int(session.get("min_tension", 0)),
		int(session.get("max_tension", 0)),
		float(session.get("slack_time", 0.0)),
	]
	var feedback := String(session.get("feedback", ""))
	if feedback != "":
		summary += "\n다음: %s" % feedback
	var hook_quality := String(session.get("hookset_quality", ""))
	if hook_quality != "":
		var remaining := int(float(session.get("hookset_window_remaining", 0.0)) * 100.0)
		summary += "\n훅셋: %s · 창 %d%%" % [hookset_quality_label(hook_quality), remaining]
	var controls := String(session.get("feedback_controls", ""))
	if controls != "":
		summary += "\n조작: %s" % controls
	var practice := String(session.get("practice_focus", ""))
	if practice != "":
		summary += "\n연습: %s" % practice
	var review_metric := String(session.get("review_metric", ""))
	if review_metric != "":
		summary += "\n관찰: %s" % review_metric
	var review_hint := String(session.get("review_hint", ""))
	if review_hint == "":
		review_hint = session_review_hint_text(session)
	if review_hint != "":
		summary += "\n리뷰: %s" % review_hint
	return summary


func latest_session_review_hint() -> String:
	if completed_sessions.is_empty():
		return "input·readability 체크"
	var hint := String(completed_sessions[0].get("review_hint", ""))
	if hint == "":
		hint = session_review_hint_text(completed_sessions[0])
	return hint


func session_review_hint_text(session: Dictionary) -> String:
	var result := String(session.get("result", ""))
	var reason := String(session.get("fail_reason", ""))
	var pattern := String(session.get("fish_pattern", ""))
	var hook_quality := String(session.get("hookset_quality", ""))
	if hook_quality == "late":
		return "cue·입질 링·타격 라벨·훅셋 타이밍 체크"
	if result == "caught":
		return "result/aquarium/reward 체크"
	match reason:
		"missed_hookset":
			return "cue·result·타격 라벨 체크"
		"slack_lost":
			return "cue·tackle·느슨 라벨 체크"
		"line_break":
			return "tackle·cue·위험 라벨 체크"
		"overdrag":
			return "tackle·cue·풀림 라벨 체크"
	if pattern in ["dash", "dive", "erratic"]:
		return "pattern·cue 체크"
	if result == "failed":
		return "result·cue 체크"
	return "input·readability 체크"


func telemetry_real_input_summary() -> Dictionary:
	var summary := {"sessions": 0, "caught": 0, "failed": 0, "fail_counts": {}, "top_fail_reason": "", "top_fail_count": 0}
	if not FileAccess.file_exists(telemetry_path):
		return summary
	var file: FileAccess = FileAccess.open(telemetry_path, FileAccess.READ)
	if file == null:
		return summary
	while not file.eof_reached():
		var line := file.get_line().strip_edges()
		if line == "":
			continue
		var parsed = JSON.parse_string(line)
		if typeof(parsed) != TYPE_DICTIONARY:
			continue
		if String(parsed.get("source", "unknown")) != "real_input":
			continue
		summary["sessions"] = int(summary["sessions"]) + 1
		var result := String(parsed.get("result", ""))
		if result == "caught":
			summary["caught"] = int(summary["caught"]) + 1
		elif result == "failed":
			summary["failed"] = int(summary["failed"]) + 1
			var reason := String(parsed.get("fail_reason", "unknown"))
			if reason == "":
				reason = "unknown"
			var fail_counts: Dictionary = summary["fail_counts"]
			fail_counts[reason] = int(fail_counts.get(reason, 0)) + 1
			if int(fail_counts[reason]) > int(summary.get("top_fail_count", 0)):
				summary["top_fail_reason"] = reason
				summary["top_fail_count"] = int(fail_counts[reason])
	file.close()
	return summary


func failure_review_focus_text(reason: String) -> String:
	match reason:
		"line_break":
			return "튜닝: 릴 떼기/휠↓ cue와 장력 스파이크"
		"slack_lost":
			return "튜닝: 짧게 릴 회복 cue와 slack 시간"
		"missed_hookset":
			return "튜닝: 찌 움직임/타격 링/훅셋 창"
		"overdrag":
			return "튜닝: 풀림 한계/드래그 경고"
		"unknown":
			return "튜닝: 실패 원인 표시"
	return "튜닝: 실패 원인과 다음 조작"


func playtest_progress_text() -> String:
	var summary := telemetry_real_input_summary()
	var sessions := int(summary.get("sessions", 0))
	var caught := int(summary.get("caught", 0))
	var failed := int(summary.get("failed", 0))
	var remaining: int = max(0, 5 - sessions)
	var suffix: String = "목표 표본 확보" if remaining == 0 else "%d회 더 필요" % remaining
	return "실플레이 %d/5 · 성공 %d / 실패 %d · %s" % [sessions, caught, failed, suffix]


func playtest_focus_text() -> String:
	var summary := telemetry_real_input_summary()
	var sessions := int(summary.get("sessions", 0))
	var caught := int(summary.get("caught", 0))
	var failed := int(summary.get("failed", 0))
	var remaining: int = max(0, 5 - sessions)
	var lines := []
	if sessions == 0:
		lines.append("다음 검수: 캐스팅→입질→훅셋→결과 1회")
		lines.append("관찰: HUD/하단 cue가 실패 이유를 설명하는가")
	else:
		if remaining > 0:
			lines.append("다음 검수: 실제 입력 %d회 더 수집" % remaining)
		else:
			lines.append("다음 검수: 목표표본 확보 · strict 검증")
		if caught == 0:
			lines.append("관찰: 1회 이상 랜딩해 보상 흐름 확인")
		elif failed == 0:
			lines.append("관찰: 1회 이상 실패해 실패 이유 확인")
		else:
			lines.append("관찰: 장력/느슨함/줄풀림이 조작과 맞는가")
		var top_fail_reason := String(summary.get("top_fail_reason", ""))
		if top_fail_reason != "":
			lines.append("%s %d회 · %s" % [top_fail_reason, int(summary.get("top_fail_count", 0)), failure_review_focus_text(top_fail_reason)])
	return "\n".join(lines)


func playtest_one_session_card_text() -> String:
	var summary := telemetry_real_input_summary()
	var sessions := int(summary.get("sessions", 0))
	var caught := int(summary.get("caught", 0))
	var failed := int(summary.get("failed", 0))
	var remaining: int = max(0, 5 - sessions)
	var objective := "한판: 캐스팅→입질→훅셋→결과"
	var observe := "관찰: HUD/cue가 실패 이유를 말하는가"
	if sessions > 0:
		objective = "한판: 실제 입력 %d회 더 수집" % remaining if remaining > 0 else "한판: 목표표본 확보 · strict 검증"
		if caught == 0:
			observe = "관찰: 랜딩→가방→수족관 보상 흐름"
		elif failed == 0:
			observe = "관찰: 실패 이유와 재시도 조작"
		else:
			observe = "관찰: 장력/느슨함/줄풀림 대응"
	var failure_line := ""
	var top_fail_reason := String(summary.get("top_fail_reason", ""))
	if top_fail_reason != "":
		failure_line = "\n실패: %s %d회 · %s" % [top_fail_reason, int(summary.get("top_fail_count", 0)), failure_review_focus_text(top_fail_reason)]
	return "%s\n%s%s\n감시: watcher로 새 real_input 확인\n기록: 종료 후 suggested review 명령 · linked evidence\n점수: input/readability/fight/reward/aquarium/visual\n체크: cast/hud/tackle/cue/pattern/result/aquarium/reward" % [objective, observe, failure_line]


func playtest_checklist_text() -> String:
	var summary := telemetry_real_input_summary()
	var sessions := int(summary.get("sessions", 0))
	var caught := int(summary.get("caught", 0))
	var failed := int(summary.get("failed", 0))
	var checks := []
	if sessions == 0:
		checks = ["체크: 찌/하단 cue가 입질 타이밍을 말하는가", "체크: 실패해도 원인이 바로 읽히는가"]
	elif caught == 0:
		checks = ["체크: 한 번은 랜딩해 가방→수족관 흐름 확인", "체크: 릴 감기와 줄 풀림 변화가 보이는가"]
	elif failed == 0:
		checks = ["체크: 한 번은 실패해 line/slack/overdrag 문구 확인", "체크: 재시도 행동이 결과 피드백과 연결되는가"]
	else:
		checks = ["체크: 성공/실패 원인이 조작 선택과 연결되는가", "체크: dash/dive/erratic 대응이 서로 다르게 느껴지는가"]
	checks.append("체크: 위험/풀림/돌진/잠수 손동작 칩이 바로 보이는가")
	checks.append("체크: 줄풀림 링·방향 arrow·로드 압력 라벨이 조작을 돕는가")
	return "\n".join(checks)


func asset_status_text() -> String:
	var source_summary := asset_source_summary()
	var ready: Array = source_summary.get("ready", [])
	var temporary: Array = source_summary.get("temporary", [])
	var review: Array = source_summary.get("review", [])
	var missing: Array = source_summary.get("missing", [])
	var lines := []
	lines.append("완료 %d · 임시 %d · 확인 %d · 누락 %d" % [ready.size(), temporary.size(), review.size(), missing.size()])
	if not ready.is_empty():
		lines.append("완료: %s" % ", ".join(ready))
	if not temporary.is_empty():
		lines.append("임시: %s" % ", ".join(temporary))
	if not review.is_empty():
		lines.append("확인: %s" % ", ".join(review))
	if not missing.is_empty():
		lines.append("누락: %s" % ", ".join(missing))
	if not temporary.is_empty() or not missing.is_empty():
		lines.append("현재: fallback 손맛/가독성 검수 · 비주얼 최종 보류")
		lines.append("다음: RunPod raw 수신 후 receive")
	return "\n".join(lines)


func asset_review_panel_text() -> String:
	var lines := []
	lines.append("[b]적용 정책[/b]")
	lines.append("모든 manifest 에셋을 게임에 사용")
	lines.append("단, 용도별 위치 고정")
	lines.append("")
	lines.append("[b]용도[/b]")
	for key in vertical_slice_asset_keys():
		var asset: Dictionary = asset_db.get_asset(key)
		var state := "로드" if not asset.is_empty() else "누락"
		lines.append("%s · %s · %s" % [asset_short_label(key), asset_context_label(key), state])
	lines.append("")
	lines.append("[b]교배/모듈러[/b]")
	lines.append(modular_breeding_review_text())
	lines.append("")
	lines.append("[b]수동 리뷰 체크[/b]")
	lines.append("cue: 손동작 칩 · 위험/느슨/풀림/타격")
	lines.append("pattern: 줄풀림 링 · 방향 arrow · 로드 압력")
	lines.append("reward: Tab/V/G 보상 칩 · 전시/판매 비교")
	lines.append(manual_review_queue_status_text())
	lines.append("")
	lines.append("[b]주의[/b]")
	lines.append("캐스팅 에셋은 맵 캐릭터로 쓰지 않음")
	return "\n".join(lines)


func manual_review_queue_status_text() -> String:
	var report_path := ProjectSettings.globalize_path("res://../reports/manual_review_command_suggestion.json")
	if not FileAccess.file_exists(report_path):
		return "다음 리뷰: suggested review 리포트 생성 후 세션 큐 확인"
	var file := FileAccess.open(report_path, FileAccess.READ)
	if file == null:
		return "다음 리뷰: suggested review 리포트 읽기 실패"
	var parsed = JSON.parse_string(file.get_as_text())
	file.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		return "다음 리뷰: suggested review 리포트 파싱 실패"
	var queue: Array = parsed.get("review_queue", [])
	var debt := int(parsed.get("review_debt", 0) or 0)
	if queue.is_empty():
		return "다음 리뷰: 대기 없음 · debt %d" % debt
	var first = queue[0]
	if typeof(first) != TYPE_DICTIONARY:
		return "다음 리뷰: 큐 형식 확인 필요 · debt %d" % debt
	var session_index := int(first.get("session_index", 0) or 0)
	var fish_id := String(first.get("fish_id", "unknown"))
	var result := String(first.get("result", "unknown"))
	var fail_reason := String(first.get("fail_reason", ""))
	var pattern := String(first.get("fish_pattern", "unknown"))
	var hook := String(first.get("hookset_quality", ""))
	var result_text := result if fail_reason == "" else "%s:%s" % [result, fail_reason]
	return "다음 리뷰: #%d %s · %s · %s/%s · 대기 %d" % [session_index, fish_id, result_text, pattern, hook if hook != "" else "-", debt]


func modular_breeding_review_text() -> String:
	var parts := []
	for group in MODULAR_BODY_GROUPS:
		var profile: Dictionary = modular_fish_renderer.get_profile(group)
		if profile.is_empty():
			parts.append("%s 누락" % group)
			continue
		var layers: Dictionary = profile.get("layers", {})
		parts.append("%s %dL" % [group, layers.size()])
	return " · ".join(parts)


func asset_source_summary() -> Dictionary:
	var ready := []
	var temporary := []
	var review := []
	var missing := []
	for key in vertical_slice_asset_keys():
		var asset := asset_db.get_asset(key)
		var label := asset_short_label(key)
		match asset_source_label(asset):
			"임시":
				temporary.append(label)
			"누락":
				missing.append(label)
			"RunPod", "RAW":
				ready.append(label)
			_:
				review.append(label)
	return {
		"ready": ready,
		"temporary": temporary,
		"review": review,
		"missing": missing,
		"ready_count": ready.size(),
		"temporary_count": temporary.size(),
		"review_count": review.size(),
		"missing_count": missing.size(),
	}


func asset_placeholder_keys() -> Array:
	var keys := []
	for key in vertical_slice_asset_keys():
		if asset_source_label(asset_db.get_asset(key)) == "임시":
			keys.append(key)
	return keys


func vertical_slice_asset_keys() -> Array:
	return ["fish_minnow_swim", "fish_minnow_turn", "fish_sea_bream_swim", "fish_sea_bream_turn", "fish_ayu_swim", "fish_ayu_turn", "fish_catfish_swim", "fish_catfish_turn", "fish_jellyfish_pulse", "fish_jellyfish_turn", "fish_bass_swim", "fish_bass_turn", "fish_tuna_swim", "fish_tuna_turn", "fish_golden_carp_swim", "fish_golden_carp_turn", "fish_carp_swim", "fish_carp_turn", "bobber_basic_bite", "aquarium_plant_idle", "char_player_cast"]


func asset_short_label(key: String) -> String:
	match key:
		"fish_minnow_swim":
			return "송사리"
		"fish_minnow_turn":
			return "송사리회전"
		"fish_catfish_swim":
			return "메기"
		"fish_catfish_turn":
			return "메기회전"
		"fish_sea_bream_swim":
			return "청줄돔"
		"fish_sea_bream_turn":
			return "청줄돔회전"
		"fish_ayu_swim":
			return "은어"
		"fish_ayu_turn":
			return "은어회전"
		"fish_jellyfish_pulse":
			return "해파리"
		"fish_jellyfish_turn":
			return "해파리회전"
		"fish_bass_swim":
			return "농어"
		"fish_bass_turn":
			return "농어회전"
		"fish_tuna_swim":
			return "참치"
		"fish_tuna_turn":
			return "참치회전"
		"fish_golden_carp_swim":
			return "황금잉어"
		"fish_golden_carp_turn":
			return "황금잉어회전"
		"fish_carp_swim":
			return "잉어"
		"fish_carp_turn":
			return "잉어회전"
		"bobber_basic_bite":
			return "찌"
		"aquarium_plant_idle":
			return "수초"
		"char_player_cast":
			return "캐스팅"
		_:
			return key


func asset_context_label(key: String) -> String:
	match key:
		"fish_minnow_swim", "fish_sea_bream_swim", "fish_ayu_swim", "fish_catfish_swim", "fish_jellyfish_pulse", "fish_bass_swim", "fish_tuna_swim", "fish_golden_carp_swim", "fish_carp_swim":
			return "수족관/전투 물고기"
		"fish_minnow_turn", "fish_sea_bream_turn", "fish_ayu_turn", "fish_catfish_turn", "fish_jellyfish_turn", "fish_bass_turn", "fish_tuna_turn", "fish_golden_carp_turn", "fish_carp_turn":
			return "수족관 방향전환"
		"bobber_basic_bite":
			return "입질/훅셋 찌"
		"aquarium_plant_idle":
			return "수족관 바닥 소품"
		"char_player_cast":
			return "캐스팅 액션 전용"
		_:
			return "미지정"


func asset_source_label(asset: Dictionary) -> String:
	if asset.is_empty():
		return "누락"
	var source_method := String(asset.get("source_method", "")).to_lower()
	if source_method.contains("image_gen"):
		return "image_gen"
	var sources: Array = asset.get("source_frames", [])
	if sources.is_empty():
		return "출처?"
	var has_placeholder := false
	var has_runpod := false
	var has_raw := false
	for source in sources:
		var value := String(source).to_lower()
		if value.contains("generated_placeholder"):
			has_placeholder = true
		elif value.contains("runpod"):
			has_runpod = true
		elif value.contains("outputs/ltx/raw") or value.contains("outputs\\ltx\\raw"):
			has_raw = true
	if has_placeholder:
		return "임시"
	if has_runpod:
		return "RunPod"
	if has_raw:
		return "RAW"
	return "출처?"


func aquarium_bonus_text() -> String:
	var bonuses := aquarium_bonuses()
	if bonuses.is_empty():
		return "세트 보너스 없음"
	var lines := []
	for bonus in bonuses:
		lines.append("+ %s" % String(bonus.get("label", "보너스")))
	return "\n".join(lines)


func aquarium_list_text() -> String:
	if aquarium.is_empty():
		return "전시 물고기 없음"
	var lines := []
	for index in range(min(aquarium.size(), 6)):
		var fish: Dictionary = aquarium[index]
		lines.append("%d. %s · %s · 매력 %d" % [index + 1, fish["name"], habitat_label(fish["habitat"]), int(fish["appeal"])])
	if aquarium.size() > 6:
		lines.append("+%d 더 있음" % [aquarium.size() - 6])
	return "\n".join(lines)


func aquarium_bonus_short_text() -> String:
	var bonus_text := aquarium_bonus_text()
	if bonus_text == "세트 보너스 없음":
		return "세트 없음 · 같은 서식지 3마리 목표"
	return bonus_text.replace("\n", " / ")


func collection_text() -> String:
	var lines := []
	for fish in fish_catalog:
		var found := discovered.has(fish["name"])
		lines.append("%s %s" % ["✓" if found else "?", fish["name"] if found else "미발견"])
	return "\n".join(lines)


func collection_completion_ratio() -> float:
	return clampf(float(discovered.size()) / maxf(1.0, float(fish_catalog.size())), 0.0, 1.0)


func collection_rarity_summary() -> String:
	var found_by_rarity := {}
	var total_by_rarity := {}
	for fish in fish_catalog:
		var rarity := String(fish.get("rarity", "common"))
		total_by_rarity[rarity] = int(total_by_rarity.get(rarity, 0)) + 1
		if discovered.has(fish["name"]):
			found_by_rarity[rarity] = int(found_by_rarity.get(rarity, 0)) + 1
	var parts := []
	for rarity in ["common", "uncommon", "rare", "legend"]:
		if total_by_rarity.has(rarity):
			parts.append("%s %d/%d" % [rarity_label(rarity), int(found_by_rarity.get(rarity, 0)), int(total_by_rarity[rarity])])
	return " · ".join(parts)


func collection_next_hint() -> String:
	for fish in fish_catalog:
		if discovered.has(fish["name"]):
			continue
		var habitats: Array = fish.get("habitats", [])
		var habitat := "서식지 미상"
		if not habitats.is_empty():
			habitat = habitat_label(String(habitats[0]))
		var baits: Array = fish.get("baits", [])
		var bait_label := "미끼 미상"
		if not baits.is_empty() and bait_catalog.has(String(baits[0])):
			bait_label = String(bait_catalog[String(baits[0])].get("label", baits[0]))
		return "%s · %s · %.1f-%.1fm" % [
			habitat,
			bait_label,
			float(fish.get("depth_min", 0.0)),
			float(fish.get("depth_max", 0.0)),
		]
	return "모든 기본 어종 발견"


func collection_header_title() -> String:
	return "%s 도감" % active_region_label()


func collection_header_subtitle() -> String:
	return "5 지역 전환 · %d/%d 발견 · 서식지/수심/미끼 단서" % [discovered.size(), fish_catalog.size()]


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		get_tree().quit()


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_V:
				if view_mode == ViewMode.AQUARIUM:
					exhibit_first_bag_fish()
					get_viewport().set_input_as_handled()
			KEY_F11:
				var win := get_window()
				win.mode = Window.MODE_FULLSCREEN if win.mode == Window.MODE_WINDOWED else Window.MODE_FULLSCREEN
				get_viewport().set_input_as_handled()


func _screen(pos: Vector2) -> Vector2:
	return pos - camera_pos


func ui_texture(key: String) -> Texture2D:
	return ui_assets.get(key, null)


func draw_ui_texture(key: String, rect: Rect2, modulate: Color = Color.WHITE) -> bool:
	var texture := ui_texture(key)
	if texture == null:
		return false
	draw_texture_rect(texture, rect, false, modulate)
	return true


func draw_sheet_part(texture_key: String, index: int, columns: int, cell_size: Vector2, rect: Rect2, modulate: Color = Color.WHITE) -> bool:
	var texture := ui_texture(texture_key)
	if texture == null:
		return false
	var region := Rect2(Vector2((index % columns) * cell_size.x, int(index / columns) * cell_size.y), cell_size)
	draw_texture_rect_region(texture, rect, region, modulate)
	return true


func draw_sheet_part_tiled(texture_key: String, index: int, columns: int, cell_size: Vector2, rect: Rect2, modulate: Color = Color.WHITE) -> bool:
	var texture := ui_texture(texture_key)
	if texture == null:
		return false
	var base_pos := Vector2((index % columns) * cell_size.x, int(index / columns) * cell_size.y)
	var y := rect.position.y
	while y < rect.end.y - 0.01:
		var tile_h := minf(cell_size.y, rect.end.y - y)
		var x := rect.position.x
		while x < rect.end.x - 0.01:
			var tile_w := minf(cell_size.x, rect.end.x - x)
			var dest := Rect2(Vector2(x, y), Vector2(tile_w, tile_h))
			var source := Rect2(base_pos, Vector2(tile_w, tile_h))
			draw_texture_rect_region(texture, dest, source, modulate)
			x += tile_w
		y += tile_h
	return true


func draw_menu_part(part_key: String, rect: Rect2, modulate: Color = Color.WHITE) -> bool:
	if not MENU_PART_INDEX.has(part_key):
		return false
	return draw_sheet_part("ui_menu_parts_generated", int(MENU_PART_INDEX[part_key]), MENU_PART_COLUMNS, MENU_PART_SIZE, rect, modulate)


func draw_collection_part(part_key: String, rect: Rect2, modulate: Color = Color.WHITE) -> bool:
	if not COLLECTION_PART_INDEX.has(part_key):
		return false
	return draw_sheet_part("ui_collection_parts_generated", int(COLLECTION_PART_INDEX[part_key]), COLLECTION_PART_COLUMNS, COLLECTION_PART_SIZE, rect, modulate)


func draw_fish_thumbnail(fish: Dictionary, rect: Rect2, found: bool) -> bool:
	if not found:
		var locked_asset := fish_asset(fish)
		if not locked_asset.is_empty() and locked_asset.get("texture", null) != null:
			draw_fish_asset_region(locked_asset, rect, Color(0.24, 0.25, 0.24, 0.62))
			return true
		return draw_collection_part("unknown_silhouette", rect.grow(-4), Color(1, 1, 1, 0.56))
	var asset := fish_asset(fish)
	if not asset.is_empty() and asset.get("texture", null) != null:
		draw_fish_asset_region(asset, rect)
		return true
	_draw_fish(rect.get_center(), fish.get("color", Color("#f3d46b")), minf(rect.size.x, rect.size.y) * 0.28, 1.0)
	return true


func draw_fish_asset_region(asset: Dictionary, rect: Rect2, modulate: Color = Color.WHITE) -> void:
	var texture: Texture2D = asset["texture"]
	var cell_width := float(asset.get("cell_width", 64))
	var cell_height := float(asset.get("cell_height", 32))
	var scale_value: float = minf(rect.size.x / cell_width, rect.size.y / cell_height) * 0.92
	var draw_size := Vector2(cell_width, cell_height) * scale_value
	var draw_rect := Rect2(rect.get_center() - draw_size * 0.5, draw_size)
	draw_texture_rect_region(texture, draw_rect, fish_asset_region(asset), modulate)


func fish_asset_region(asset: Dictionary) -> Rect2:
	var cell_width := int(asset.get("cell_width", 64))
	var cell_height := int(asset.get("cell_height", 32))
	var columns: int = max(1, int(asset.get("columns", 1)))
	var frame: int = max(0, int(asset.get("frame_offset", 0)))
	return Rect2((frame % columns) * cell_width, int(frame / columns) * cell_height, cell_width, cell_height)


func fish_habitat_summary(fish: Dictionary) -> String:
	var habitats: Array = fish.get("habitats", [])
	if habitats.is_empty():
		return "-"
	var labels := []
	for habitat in habitats:
		labels.append(habitat_label(String(habitat)))
	return "/".join(labels)


func fish_bait_summary(fish: Dictionary) -> String:
	var baits: Array = fish.get("baits", [])
	if baits.is_empty():
		return "-"
	var labels := []
	for bait_key in baits:
		var key := String(bait_key)
		if bait_catalog.has(key):
			labels.append(String(bait_catalog[key].get("label", key)))
		else:
			labels.append(key)
	return "/".join(labels)


func draw_global_chrome_part(part_key: String, rect: Rect2, modulate: Color = Color.WHITE) -> bool:
	if not GLOBAL_CHROME_INDEX.has(part_key):
		return false
	return draw_sheet_part_tiled("ui_global_chrome_generated", int(GLOBAL_CHROME_INDEX[part_key]), GLOBAL_CHROME_COLUMNS, GLOBAL_CHROME_PART_SIZE, rect, modulate)


func draw_aquarium_part(part_key: String, rect: Rect2, modulate: Color = Color.WHITE) -> bool:
	if not AQUARIUM_PART_INDEX.has(part_key):
		return false
	return draw_sheet_part("aquarium_tank_parts_generated", int(AQUARIUM_PART_INDEX[part_key]), AQUARIUM_PART_COLUMNS, AQUARIUM_PART_SIZE, rect, modulate)


func draw_map_player_sprite(center: Vector2) -> bool:
	var texture := ui_texture("map_player_walk_generated")
	if texture == null:
		return false
	var frame := 1
	if player_is_moving:
		frame = int(player_walk_time * 8.0) % MAP_PLAYER_COLUMNS
	var row := map_player_direction_row(player_move_dir)
	var region := Rect2(Vector2(frame * MAP_PLAYER_CELL_SIZE.x, row * MAP_PLAYER_CELL_SIZE.y), MAP_PLAYER_CELL_SIZE)
	var sprite_size := Vector2(54, 54)
	draw_texture_rect_region(texture, Rect2(center - sprite_size * 0.5 + Vector2(0, -10), sprite_size), region)
	return true


func map_player_direction_row(dir: Vector2) -> int:
	if dir.length() <= 0.01:
		dir = player_move_dir
	if dir.length() <= 0.01:
		return 0
	var angle := atan2(dir.y, dir.x)
	var octant := int(round(angle / (PI / 4.0))) % MAP_PLAYER_DIRECTION_ROWS
	if octant < 0:
		octant += MAP_PLAYER_DIRECTION_ROWS
	match octant:
		0:
			return 2 # east
		1:
			return 1 # south-east
		2:
			return 0 # south
		3:
			return 7 # south-west
		4:
			return 6 # west
		5:
			return 5 # north-west
		6:
			return 4 # north
		7:
			return 3 # north-east
		_:
			return 0


func _make_control_chrome_transparent(control: Control) -> void:
	for key in ["normal", "hover", "pressed", "disabled", "focus", "hover_pressed"]:
		control.add_theme_stylebox_override(key, StyleBoxEmpty.new())


func _make_panel_chrome_transparent(panel: Control) -> void:
	panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())


func aquarium_tank_rect(size: Vector2) -> Rect2:
	return Rect2(Vector2(220, 146), Vector2(maxf(460.0, size.x - 560.0), 312.0))


func fishery_side_panel_size() -> Vector2:
	return Vector2(236, 204) if post_catch_reward_pending() else Vector2(244, 228)


func fishery_side_panel_rect(size: Vector2) -> Rect2:
	var panel_size := fishery_side_panel_size()
	return Rect2(Vector2(maxf(18.0, size.x - panel_size.x - 22.0), 92.0), panel_size)


func fishery_idle_bottom_hud_rect(size: Vector2) -> Rect2:
	var width: float = minf(1188.0, size.x - 28.0)
	return Rect2(Vector2(14.0, size.y - 74.0), Vector2(width, 64.0))


func fishery_idle_bottom_hud_layout(size: Vector2) -> Dictionary:
	var rect := fishery_idle_bottom_hud_rect(size)
	var gap := 6.0
	var inner_left := rect.position.x + 10.0
	var inner_y := rect.position.y + 10.0
	var inner_height := rect.size.y - 20.0
	var compact := size.x < 1360.0
	var action_w := 104.0 if compact else 116.0
	var bait_w := 184.0 if compact else 208.0
	var rod_w := 230.0 if compact else 268.0
	var action_rect := Rect2(Vector2(inner_left, inner_y), Vector2(action_w, inner_height))
	var bait_rect := Rect2(action_rect.position + Vector2(action_rect.size.x + gap, 0), Vector2(bait_w, inner_height))
	var rod_rect := Rect2(bait_rect.position + Vector2(bait_rect.size.x + gap, 0), Vector2(rod_w, inner_height))
	var goal_width := maxf(160.0, rect.end.x - (rod_rect.end.x + gap) - 10.0)
	var goal_rect := Rect2(rod_rect.position + Vector2(rod_rect.size.x + gap, 0), Vector2(goal_width, inner_height))
	return {
		"rect": rect,
		"action": action_rect,
		"bait": bait_rect,
		"rod": rod_rect,
		"goal": goal_rect,
	}


func draw_idle_hud_cell(rect: Rect2, icon_key: String, line_one: String, line_two: String, accent: Color = Color("#fffaf0")) -> void:
	var cell_key := idle_hud_cell_asset_key(rect.size)
	if cell_key == "" or not draw_ui_texture(cell_key, rect, Color(1, 1, 1, 0.96)):
		draw_rect(rect, Color(0.04, 0.08, 0.09, 0.60), true)
		draw_rect(rect, Color(1.0, 0.91, 0.64, 0.52), false, 1.0)
	var icon_rect := Rect2(rect.position + Vector2(8, 10), Vector2(24, 24))
	if not draw_gear_icon(icon_key, icon_rect, Color(1, 1, 1, 0.92)):
		draw_rect(icon_rect, Color("#f2a93b"), true, 3.0)
	var text_x := rect.position.x + 38.0
	var text_width := rect.size.x - 46.0
	draw_string(ThemeDB.fallback_font, Vector2(text_x, rect.position.y + 20.0), fit_text_to_width(line_one, text_width, 12), HORIZONTAL_ALIGNMENT_LEFT, text_width, 12, accent)
	draw_string(ThemeDB.fallback_font, Vector2(text_x, rect.position.y + 39.0), fit_text_to_width(line_two, text_width, 11), HORIZONTAL_ALIGNMENT_LEFT, text_width, 11, Color("#b9cfd2"))


func idle_hud_cell_asset_key(cell_size: Vector2) -> String:
	var w := int(round(cell_size.x))
	var h := int(round(cell_size.y))
	if h != 44:
		return ""
	match w:
		104, 116, 184, 208, 230, 268, 558, 632:
			return "idle_hud_cell_%dx44" % w
	return ""


func draw_fishery_idle_bottom_hud(size: Vector2) -> void:
	var layout := fishery_idle_bottom_hud_layout(size)
	var rect: Rect2 = layout["rect"]
	if int(round(rect.size.x)) == 1188 and int(round(rect.size.y)) == 64:
		if not draw_ui_texture("idle_hud_bottom_1188x64", rect, Color(1, 1, 1, 0.96)):
			draw_rect(rect, Color(0.03, 0.05, 0.06, 0.64), true)
			draw_rect(rect, Color(1.0, 0.91, 0.64, 0.56), false, 1.0)
	else:
		draw_rect(rect, Color(0.03, 0.05, 0.06, 0.64), true)
		draw_rect(rect, Color(1.0, 0.91, 0.64, 0.56), false, 1.0)
	var action_rect: Rect2 = layout["action"]
	var bait_rect: Rect2 = layout["bait"]
	var rod_rect: Rect2 = layout["rod"]
	var goal_rect: Rect2 = layout["goal"]
	draw_idle_hud_cell(action_rect, "quest", "F", "상호작용", Color("#fff3a3"))
	draw_idle_hud_cell(bait_rect, bait_icon_key(), "5 %s · Q/E %s" % [active_region_label(), bait_catalog[selected_bait]["label"]], "가방 %d/8 · %d종" % [bag.size(), fish_catalog.size()])
	draw_idle_hud_cell(rod_rect, "rod", "T%d R%s · C%.1f" % [rod_tier, rod_upgrade_short_status_text(), float_depth_m], "Z%s · X%s" % [line_short_label(), hook_short_label()])
	draw_idle_hud_cell(goal_rect, "coin" if post_catch_reward_pending() else "quest", idle_fishery_goal_line_text(), idle_fishery_action_line_text(), Color("#fff3a3") if post_catch_reward_pending() else Color("#fffaf0"))


func _draw_global_ui_chrome(size: Vector2) -> void:
	if view_mode == ViewMode.FISHERY and phase != FishingPhase.NONE:
		return
	if nav_tabs != null and nav_tabs.visible:
		for index in range(mode_buttons.size()):
			var button: Button = mode_buttons[index]
			if not button.visible:
				continue
			var rect := Rect2(button.global_position - Vector2(9, 7), button.size + Vector2(18, 14))
			var key := "button_focus" if index == view_mode else "button_normal"
			if not draw_menu_part(key, rect, Color(1, 1, 1, 0.86)):
				draw_global_chrome_part("nav_tab_active" if index == view_mode else "nav_tab", rect, Color(1, 1, 1, 0.96))
	if view_mode == ViewMode.FISHERY and phase == FishingPhase.NONE:
		draw_fishery_idle_bottom_hud(size)
	if bottom_hud != null and bottom_hud.visible:
		draw_global_chrome_part("bottom_bar", Rect2(bottom_hud.global_position - Vector2(4, 2), bottom_hud.size + Vector2(8, 4)), Color(1, 1, 1, 0.86))
	if side_panel != null and side_panel.visible:
		if view_mode == ViewMode.FISHERY:
			var fishery_rect := fishery_side_panel_rect(size)
			draw_global_chrome_part("right_panel", fishery_rect, Color(1, 1, 1, 0.64))
			draw_fishery_gear_panel(fishery_rect)
		else:
			var panel_size := side_panel.size
			draw_global_chrome_part("right_panel", Rect2(side_panel.global_position, panel_size), Color(1, 1, 1, 0.86))


func draw_gear_icon(icon_key: String, rect: Rect2, modulate: Color = Color.WHITE) -> bool:
	var texture := ui_texture("icons_fishing_gear_generated")
	if texture == null or not GEAR_ICON_INDEX.has(icon_key):
		return false
	var index := int(GEAR_ICON_INDEX[icon_key])
	var region := Rect2(
		Vector2((index % GEAR_ICON_COLUMNS) * GEAR_ICON_SIZE.x, int(index / GEAR_ICON_COLUMNS) * GEAR_ICON_SIZE.y),
		GEAR_ICON_SIZE
	)
	draw_texture_rect_region(texture, rect, region, modulate)
	return true


func draw_rod_part(part_key: String, center: Vector2, size: Vector2, rotation: float = 0.0, modulate: Color = Color.WHITE) -> bool:
	var texture := ui_texture("rod_parts_generated")
	if texture == null or not ROD_PART_INDEX.has(part_key):
		return false
	var index := int(ROD_PART_INDEX[part_key])
	var region := Rect2(
		Vector2((index % ROD_PART_COLUMNS) * ROD_PART_SIZE.x, int(index / ROD_PART_COLUMNS) * ROD_PART_SIZE.y),
		ROD_PART_SIZE
	)
	draw_set_transform(center, rotation, Vector2.ONE)
	draw_texture_rect_region(texture, Rect2(Vector2(-size.x * 0.5, -size.y * 0.5), size), region, modulate)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	return true


func draw_hud_part(part_key: String, rect: Rect2, modulate: Color = Color.WHITE) -> bool:
	var texture := ui_texture("ui_hud_parts_generated")
	if texture == null or not HUD_PART_INDEX.has(part_key):
		return false
	return draw_sheet_part_tiled("ui_hud_parts_generated", int(HUD_PART_INDEX[part_key]), HUD_PART_COLUMNS, HUD_PART_SIZE, rect, modulate)


func draw_vfx_cell(frame_index: int, row: int, center: Vector2, size: Vector2, modulate: Color = Color.WHITE) -> bool:
	var texture := ui_texture("bobber_hookset_vfx")
	if texture == null:
		return false
	var clamped_frame := clampi(frame_index, 0, VFX_COLUMNS - 1)
	var region := Rect2(Vector2(clamped_frame * VFX_CELL_SIZE.x, row * VFX_CELL_SIZE.y), VFX_CELL_SIZE)
	draw_texture_rect_region(texture, Rect2(center - size * 0.5, size), region, modulate)
	return true


func draw_first_person_rod_parts(hand: Vector2, tip: Vector2) -> bool:
	var direction: Vector2 = tip - hand
	var length: float = maxf(1.0, direction.length())
	var rotation: float = direction.angle() + PI * 0.5
	var mid: Vector2 = hand + direction * 0.5
	var ok: bool = draw_rod_part("rod_segment", mid, Vector2(28, length + 36), rotation, Color(1, 1, 1, 0.96))
	ok = draw_rod_part("rod_tip", tip, Vector2(36, 44), rotation, Color(1, 1, 1, 0.94)) or ok
	ok = draw_rod_part("hand_grip", hand + Vector2(4, 12), Vector2(58, 58), 0.0, Color(1, 1, 1, 1.0)) or ok
	ok = draw_rod_part("reel_body", hand + Vector2(-34, -2), Vector2(42, 42), 0.0, Color(1, 1, 1, 0.94)) or ok
	return ok


func bait_icon_key() -> String:
	if selected_bait == "worm":
		return "bait_worm"
	return "bait_dough"


func rod_upgrade_status_text() -> String:
	if rod_tier >= 10:
		return "MAX"
	if not quest_for_next_tier_done():
		return "퀘스트 필요"
	return "%dG" % rod_upgrade_cost()


func rod_upgrade_short_status_text() -> String:
	if rod_tier >= 10:
		return "MAX"
	if not quest_for_next_tier_done():
		return "퀘필"
	return "%dG" % rod_upgrade_cost()


func hook_short_label() -> String:
	return String(HOOK_SETUPS[hook_setup]["label"]).replace(" 바늘", "")


func line_short_label() -> String:
	return String(LINE_SETUPS[line_setup]["label"]).replace("호", "")


func idle_fishery_goal_line_text() -> String:
	var quest := current_tier_quest()
	return "목표 %s" % String(quest["progress"])


func idle_fishery_action_line_text() -> String:
	if post_catch_reward_pending():
		return "Tab 수족관 · V전시 · G판매"
	return "F 포인트 · G판매"


func idle_fishery_summary_text() -> String:
	return "%s\n%s" % [idle_fishery_goal_line_text(), idle_fishery_action_line_text()]


func post_catch_reward_pending() -> bool:
	return post_catch_reward_cue_text() != ""


func fishery_panel_subtitle_text() -> String:
	if post_catch_reward_pending():
		return "보상 대기 · Tab/V/G"
	return "F 시작 · 포인트 근처"


func fishery_gear_rows(reward_pending: bool = false) -> Array:
	var line_strength := int(LINE_SETUPS[line_setup]["strength"]) + rod_tier * 2
	var bait_count := int(bait[selected_bait])
	var rows := [
		{"icon": bait_icon_key(), "label": "미끼", "value": "%s x%d" % [bait_catalog[selected_bait]["label"], bait_count], "hint": "Q/E · B"},
		{"icon": "line", "label": "줄", "value": "%s · 한계 %d" % [LINE_SETUPS[line_setup]["label"], line_strength], "hint": "Z"},
		{"icon": "hook", "label": "바늘", "value": String(HOOK_SETUPS[hook_setup]["label"]), "hint": "X"},
		{"icon": "float", "label": "찌", "value": "%.1fm" % float_depth_m, "hint": "C"},
		{"icon": "rod", "label": "낚싯대", "value": "T%d · %s" % [rod_tier, rod_upgrade_short_status_text()], "hint": "R"},
		{"icon": "coin", "label": "가방", "value": "%d/8 · %dG" % [bag.size(), bag_sell_value()], "hint": "G"},
	]
	if reward_pending:
		return [rows[4], rows[5]]
	return [rows[0], rows[3], rows[4], rows[5]]


func draw_fishery_gear_panel(rect: Rect2) -> void:
	var pad := 16.0
	var title_pos := rect.position + Vector2(pad, 30)
	var quest := current_tier_quest()
	var reward_pending := post_catch_reward_pending()
	draw_string(ThemeDB.fallback_font, title_pos, "낚시 준비", HORIZONTAL_ALIGNMENT_LEFT, rect.size.x - pad * 2.0, 18, Color("#fffaf0"))
	draw_string(ThemeDB.fallback_font, title_pos + Vector2(0, 22), fit_text_to_width(fishery_panel_subtitle_text(), rect.size.x - pad * 2.0, 13), HORIZONTAL_ALIGNMENT_LEFT, rect.size.x - pad * 2.0, 13, Color("#b9cfd2"))

	var row_y := rect.position.y + 62.0
	if reward_pending:
		var reward_rect := Rect2(rect.position + Vector2(12, 58), Vector2(rect.size.x - 24, 34))
		if not draw_global_chrome_part("stat_pill", reward_rect, Color(1, 1, 1, 0.66)):
			draw_rect(reward_rect, Color(0.05, 0.10, 0.12, 0.50), true, 5.0)
		draw_gear_icon("coin", Rect2(reward_rect.position + Vector2(8, 5), Vector2(22, 22)), Color(1, 1, 1, 0.92))
		draw_string(ThemeDB.fallback_font, reward_rect.position + Vector2(38, 14), fit_text_to_width("보상은 하단 badge", reward_rect.size.x - 48, 12), HORIZONTAL_ALIGNMENT_LEFT, reward_rect.size.x - 48, 12, Color("#fff3a3"))
		draw_string(ThemeDB.fallback_font, reward_rect.position + Vector2(38, 28), fit_text_to_width("다음 캐스팅 준비", reward_rect.size.x - 48, 10), HORIZONTAL_ALIGNMENT_LEFT, reward_rect.size.x - 48, 10, Color("#b9cfd2"))
		row_y = rect.position.y + 96.0
	var rows := fishery_gear_rows(reward_pending)
	var row_step := 31.0
	for index in range(rows.size()):
		var row: Dictionary = rows[index]
		var row_height := 27.0
		var row_rect := Rect2(rect.position + Vector2(12, row_y + index * row_step), Vector2(rect.size.x - 24, row_height))
		if not draw_hud_part("gauge_frame", row_rect, Color(1, 1, 1, 0.72)):
			draw_rect(row_rect, Color(0.05, 0.11, 0.13, 0.45), true, 4.0)
		var icon_rect := Rect2(row_rect.position + Vector2(7, 4), Vector2(19, 19))
		if not draw_gear_icon(String(row["icon"]), icon_rect, Color(1, 1, 1, 0.95)):
			draw_rect(icon_rect, Color("#f2a93b"), true, 3.0)
		draw_string(ThemeDB.fallback_font, row_rect.position + Vector2(33, 13), fit_text_to_width(String(row["label"]), 38, 11), HORIZONTAL_ALIGNMENT_LEFT, 38, 11, Color("#b9cfd2"))
		draw_string(ThemeDB.fallback_font, row_rect.position + Vector2(72, 14), fit_text_to_width(String(row["value"]), row_rect.size.x - 116, 12), HORIZONTAL_ALIGNMENT_LEFT, row_rect.size.x - 116, 12, Color("#fffaf0"))
		draw_string(ThemeDB.fallback_font, row_rect.position + Vector2(row_rect.size.x - 38, 14), fit_text_to_width(String(row["hint"]), 33, 10), HORIZONTAL_ALIGNMENT_RIGHT, 33, 10, Color("#fff3a3"))

	var quest_rect := Rect2(rect.position + Vector2(12, rect.size.y - 43), Vector2(rect.size.x - 24, 31))
	if not draw_global_chrome_part("stat_pill", quest_rect, Color(1, 1, 1, 0.70)):
		draw_rect(quest_rect, Color(0.05, 0.10, 0.12, 0.52), true, 5.0)
	draw_gear_icon("quest", Rect2(quest_rect.position + Vector2(8, 5), Vector2(21, 21)), Color(1, 1, 1, 0.90))
	var quest_title := "목표 · %s" % String(quest["label"]).replace("물고기 ", "")
	if reward_pending:
		quest_title = "다음 목표 · T%d/10" % rod_tier
	draw_string(ThemeDB.fallback_font, quest_rect.position + Vector2(36, 13), fit_text_to_width(quest_title, quest_rect.size.x - 46, 12), HORIZONTAL_ALIGNMENT_LEFT, quest_rect.size.x - 46, 12, Color("#fffaf0"))
	draw_string(ThemeDB.fallback_font, quest_rect.position + Vector2(36, 27), fit_text_to_width(String(quest["progress"]), quest_rect.size.x - 46, 11), HORIZONTAL_ALIGNMENT_LEFT, quest_rect.size.x - 46, 11, Color("#b9cfd2"))


func _draw_main_menu(size: Vector2) -> void:
	if not draw_ui_texture("title_bg_generated", Rect2(Vector2.ZERO, size)) and not draw_ui_texture("title_bg", Rect2(Vector2.ZERO, size)):
		draw_rect(Rect2(Vector2.ZERO, size), Color("#1d7281"))
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.04, 0.05, 0.20))
	draw_rect(Rect2(0, 0, size.x * 0.48, size.y), Color(0.02, 0.04, 0.05, 0.34))

	var title_pos := Vector2(size.x * 0.08, 118)
	draw_string(ThemeDB.fallback_font, title_pos, "낚시 수족관", HORIZONTAL_ALIGNMENT_LEFT, 520, 52, Color("#fffaf0"))
	draw_string(ThemeDB.fallback_font, title_pos + Vector2(2, 44), "FISHING AQUARIUM TYCOON", HORIZONTAL_ALIGNMENT_LEFT, 520, 18, Color("#f2a93b"))
	draw_string(ThemeDB.fallback_font, title_pos + Vector2(0, 86), "1인칭 낚시와 수족관 성장을 하나의 루프로", HORIZONTAL_ALIGNMENT_LEFT, 520, 18, Color("#d7e9e9"))

	var options := main_menu_options()
	var layout := main_menu_layout(size)
	for index in range(options.size()):
		var option: Dictionary = options[index]
		var rect := menu_button_rect(index, size)
		var enabled := bool(option["enabled"])
		var key := "button_disabled" if not enabled else ("button_focus" if index == menu_index else "button_normal")
		if not draw_menu_part(key, rect):
			draw_ui_texture(key, rect)
		draw_string(ThemeDB.fallback_font, rect.position + Vector2(62, 32), fit_text_to_width(String(option["label"]), rect.size.x - 88, 20), HORIZONTAL_ALIGNMENT_LEFT, rect.size.x - 88, 20, Color("#fffaf0") if enabled else Color("#aeb6b9"))
		if index == menu_index:
			var cursor_rect := Rect2(rect.position + Vector2(rect.size.x + 8, 10), Vector2(34, 30))
			if cursor_rect.end.x <= size.x - 12.0:
				draw_menu_part("focus_cursor", cursor_rect)
			var hint_width := minf(360.0, size.x - (rect.position.x + rect.size.x + 32.0))
			var hint_pos := rect.position + Vector2(rect.size.x + 18, 31)
			if hint_width < 180.0:
				hint_width = rect.size.x
				hint_pos = rect.position + Vector2(12.0, rect.size.y - 2.0)
			draw_string(ThemeDB.fallback_font, hint_pos, fit_text_to_width(String(option["hint"]), hint_width, 14), HORIZONTAL_ALIGNMENT_LEFT, hint_width, 14, Color("#fff3a3") if enabled else Color("#aeb6b9"))

	var status_rect: Rect2 = layout["status"]
	if not draw_menu_part("status_panel", status_rect, Color(1, 1, 1, 0.92)):
		draw_ui_texture("panel_dark", status_rect, Color(1, 1, 1, 0.92))
	draw_string(ThemeDB.fallback_font, status_rect.position + Vector2(18, 27), fit_text_to_width(menu_status_text, status_rect.size.x - 36, 15), HORIZONTAL_ALIGNMENT_LEFT, status_rect.size.x - 36, 15, Color("#fffaf0"))
	draw_string(ThemeDB.fallback_font, status_rect.position + Vector2(18, 52), fit_text_to_width("W/S 또는 마우스 선택 · Enter/F 확인 · Esc 종료", status_rect.size.x - 36, 13), HORIZONTAL_ALIGNMENT_LEFT, status_rect.size.x - 36, 13, Color("#b9cfd2"))

	var save_text := "저장 있음" if has_save_game() else "저장 없음"
	draw_string(ThemeDB.fallback_font, Vector2(size.x - 170, size.y - 28), save_text, HORIZONTAL_ALIGNMENT_RIGHT, 140, 14, Color("#fffaf0"))


func set_camera_mode(next_mode: int, pan_tween: float = 0.0, zoom: float = 1.0) -> void:
	camera_mode = next_mode
	camera_pan_tween = maxf(0.0, pan_tween)
	camera_zoom = maxf(0.25, zoom)


func enter_fishing_camera(first_person: bool = true) -> void:
	set_camera_mode(CameraMode.FISHING_FIRST_PERSON if first_person else CameraMode.FISHING_THIRD_PERSON, 0.18, 1.0)


func restore_follow_camera() -> void:
	set_camera_mode(CameraMode.FOLLOW_PLAYER, 0.18, 1.0)


func update_camera_controller(size: Vector2) -> void:
	if camera_mode != CameraMode.FOLLOW_PLAYER and camera_mode != CameraMode.FISHING_THIRD_PERSON:
		return
	var target := Vector2(player_pos.x - size.x * 0.42, player_pos.y - size.y * 0.52).clamp(Vector2.ZERO, current_world_size - size)
	if camera_pan_tween > 0.0:
		camera_pos = camera_pos.lerp(target, 0.35)
	else:
		camera_pos = target


func _draw_map(size: Vector2) -> void:
	update_camera_controller(size)
	_update_world_tilemap_visibility()
	var has_runtime_tilemap := world_tilemap != null and world_tilemap.visible
	if not has_runtime_tilemap:
		var map_texture := ui_texture("map_world_bg")
		if map_texture != null:
			draw_texture_rect_region(map_texture, Rect2(Vector2.ZERO, size), Rect2(camera_pos, size))
		else:
			draw_rect(Rect2(Vector2.ZERO, size), Color("#b8d3a2"))
			_draw_world_rect(Rect2(70, 400, 1860, 80), Color("#d7bd86"))
			_draw_world_rect(Rect2(210, 140, 100, 430), Color("#d7bd86"))
			_draw_world_rect(Rect2(980, 190, 110, 330), Color("#d7bd86"))
			_draw_world_rect(Rect2(1740, 190, 100, 350), Color("#d7bd86"))
			_draw_world_rect(Rect2(82, 110, 135, 80), Color("#816144"))
			_draw_fallback_water(size)
			for spot in fishing_spots:
				_draw_world_rect(spot["dock"], Color("#8a6040"))
	for spot in fishing_spots:
		var p := _screen(spot["pos"])
		draw_circle(p, 14.0 + sin(Time.get_ticks_msec() * 0.006) * 2.0, Color("#f2a93b") if nearest_spot() == spot else Color("#fffaf0"))
		draw_arc(p, 17, 0, TAU, 24, Color("#5d3924"), 3)
	_draw_player()
	_draw_remote_players()
	_draw_hotspots()
	_draw_interest_areas()
	draw_post_catch_reward_cue(size)
	_draw_world_minimap(size)


func _draw_cast_aim(size: Vector2) -> void:
	var hand := first_person_hand_position(size)
	var target_screen := cast_target_screen
	draw_line(hand, target_screen, Color(1, 1, 1, 0.34), 2)
	draw_arc(target_screen, 18.0 + cast_power * 18.0, 0, TAU, 36, Color("#f2a93b"), 3)
	var panel_width := minf(360.0, maxf(280.0, size.x - 56.0))
	var panel := Rect2(Vector2(size.x * 0.5 - panel_width * 0.5, size.y - 116.0), Vector2(panel_width, 54.0))
	draw_rect(panel, Color(0.02, 0.04, 0.05, 0.58), true)
	draw_rect(panel, Color(1.0, 0.93, 0.68, 0.58), false, 1.0)
	var bar_pos := panel.position + Vector2(14.0, 30.0)
	var bar_width := panel.size.x - 28.0
	draw_rect(Rect2(bar_pos, Vector2(bar_width, 14)), Color(0, 0, 0, 0.42))
	draw_rect(Rect2(bar_pos, Vector2(bar_width * cast_power, 14)), Color("#f2a93b"))
	var spot: Dictionary = current_fishing.get("spot", {})
	var distance := first_person_cast_distance(spot, target_screen, max(cast_power, 0.22)) if not spot.is_empty() else 0.0
	var bottom := spot_bottom_depth(spot, distance) if not spot.is_empty() else 0.0
	var cast_text := "좌클릭 릴리즈/F %.0f%% · %.1fm · 바닥 %.1fm" % [cast_power * 100.0, distance, bottom]
	draw_string(ThemeDB.fallback_font, panel.position + Vector2(14.0, 21.0), fit_text_to_width(cast_text, panel.size.x - 28.0, 15), HORIZONTAL_ALIGNMENT_LEFT, panel.size.x - 28.0, 15, Color("#fffaf0"))


func _draw_world_minimap(size: Vector2) -> void:
	if _cached_map_data.is_empty() or current_world_size.x <= 0.0 or current_world_size.y <= 0.0:
		return
	var panel_size := Vector2(172, 118)
	if size.x < 760.0:
		panel_size = Vector2(136, 96)
	var panel_pos := Vector2(size.x - panel_size.x - 18.0, 72.0)
	if size.y < 620.0:
		panel_pos.y = 54.0
	var panel := Rect2(panel_pos, panel_size)
	draw_rect(panel, Color(0.04, 0.07, 0.06, 0.62), true)
	draw_rect(panel, Color(0.96, 0.88, 0.62, 0.72), false, 2.0)

	var pad := 9.0
	var map_area := Rect2(panel.position + Vector2(pad, pad + 12.0), panel.size - Vector2(pad * 2.0, pad * 2.0 + 12.0))
	var map_ratio := current_world_size.x / current_world_size.y
	var area_ratio := map_area.size.x / map_area.size.y
	var view_size := map_area.size
	if area_ratio > map_ratio:
		view_size.x = map_area.size.y * map_ratio
	else:
		view_size.y = map_area.size.x / map_ratio
	var view := Rect2(map_area.position + (map_area.size - view_size) * 0.5, view_size)
	draw_rect(view, Color("#2e8f42"), true)
	_draw_minimap_from_tile_layers(view)

	var depth_layer: Array = _cached_map_data.get("depth_layer", [])
	var tile_size := float(_cached_map_data.get("tile_size", 32))
	if not depth_layer.is_empty():
		var height := depth_layer.size()
		var width := 0
		if height > 0 and depth_layer[0] is Array:
			width = (depth_layer[0] as Array).size()
		var step := maxi(1, int(ceil(float(maxi(width, height)) / 56.0)))
		for y in range(0, height, step):
			var row: Array = depth_layer[y]
			if not row is Array:
				continue
			for x in range(0, row.size(), step):
				var val = row[x]
				if typeof(val) != TYPE_FLOAT and typeof(val) != TYPE_INT:
					continue
				if float(val) < 0.0:
					continue
				var world_pos := Vector2(float(x) * tile_size, float(y) * tile_size)
				var cell_pos := _minimap_point(world_pos, view)
				var cell_size := maxf(1.0, ceil(float(step) * tile_size * view.size.x / current_world_size.x))
				draw_rect(Rect2(cell_pos, Vector2(cell_size, cell_size)), _minimap_water_color(float(val)), true)

	for zone in manifest_hotspot_zones:
		if not zone is Dictionary:
			continue
		var z: Dictionary = zone
		var zone_pos := Vector2(float(z.get("x", 0)) * manifest_tile_size, float(z.get("y", 0)) * manifest_tile_size)
		var zone_size := Vector2(float(z.get("w", 0)) * manifest_tile_size, float(z.get("h", 0)) * manifest_tile_size)
		var zone_rect := Rect2(_minimap_point(zone_pos, view), Vector2(zone_size.x * view.size.x / current_world_size.x, zone_size.y * view.size.y / current_world_size.y))
		var zone_color := Color("#f2a93b") if String(z.get("kind", "")) == "lake" else Color(1, 1, 1, 0.34)
		draw_rect(zone_rect, Color(zone_color.r, zone_color.g, zone_color.b, 0.16), true)
		draw_rect(zone_rect, Color(zone_color.r, zone_color.g, zone_color.b, 0.62), false, 1.0)

	var viewport_rect := Rect2(_minimap_point(camera_pos, view), Vector2(size.x * view.size.x / current_world_size.x, size.y * view.size.y / current_world_size.y))
	draw_rect(viewport_rect, Color(1, 1, 1, 0.18), true)
	draw_rect(viewport_rect, Color(1, 1, 1, 0.78), false, 1.0)
	draw_circle(_minimap_point(player_pos, view), 3.6, Color("#df6b57"))
	draw_string(ThemeDB.fallback_font, panel.position + Vector2(10, 16), current_map_key.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, panel.size.x - 20.0, 11, Color("#fffaf0"))


func _draw_minimap_from_tile_layers(view: Rect2) -> void:
	if _cached_map_data.is_empty():
		return
	var layers: Array = _cached_map_data.get("layers", [])
	var tile_index: Dictionary = _cached_map_data.get("tile_index", {})
	var tile_categories := _minimap_tile_categories(tile_index)
	var width := int(_cached_map_data.get("width", 0))
	var height := int(_cached_map_data.get("height", 0))
	if width <= 0 or height <= 0:
		return
	var step := maxi(1, int(ceil(float(maxi(width, height)) / 72.0)))
	var tile_size := float(_cached_map_data.get("tile_size", 32))
	for y in range(0, height, step):
		for x in range(0, width, step):
			var color := _minimap_color_at_cell(layers, tile_categories, Vector2i(x, y))
			if color.a <= 0.0:
				continue
			var world_pos := Vector2(float(x) * tile_size, float(y) * tile_size)
			var cell_pos := _minimap_point(world_pos, view)
			var cell_size := Vector2(
				maxf(1.0, ceil(float(step) * tile_size * view.size.x / current_world_size.x)),
				maxf(1.0, ceil(float(step) * tile_size * view.size.y / current_world_size.y))
			)
			draw_rect(Rect2(cell_pos, cell_size), color, true)


func _minimap_tile_categories(tile_index: Dictionary) -> Dictionary:
	var result := {}
	for key in tile_index.keys():
		var name := String(key).to_lower()
		var id := int(tile_index[key])
		if name.contains("deep_water"):
			result[id] = "deep_water"
		elif name.contains("water") or name.contains("foam") or name.contains("submerged"):
			result[id] = "water"
		elif name.contains("cliff") or name.contains("bank") or name.contains("edge") or name.contains("shore") or name.contains("wet"):
			result[id] = "shore"
		elif name.contains("path") or name.contains("dirt") or name.contains("sand") or name.contains("stone"):
			result[id] = "path"
		elif name.contains("grass"):
			result[id] = "forest" if name.contains("dark") else "plain"
		elif name.contains("dock") or name.contains("pier") or name.contains("wood"):
			result[id] = "dock"
	return result


func _minimap_color_at_cell(layers: Array, tile_categories: Dictionary, cell: Vector2i) -> Color:
	var color := Color(0, 0, 0, 0)
	var palette := _minimap_region_palette()
	for layer in layers:
		if not layer is Dictionary:
			continue
		var layer_name := String(layer.get("name", "")).to_lower()
		var tile_id := _tile_id_at_layer(layer.get("cells", []), cell)
		if tile_id < 0:
			continue
		var category := String(tile_categories.get(tile_id, _minimap_v08_category(tile_id)))
		if layer_name.contains("water") or category == "water":
			color = palette["water"]
		elif category == "deep_water":
			color = palette["deep_water"]
		elif category == "shore":
			color = palette["shore"]
		elif category == "path":
			color = palette["path"]
		elif category == "dock":
			color = palette["dock"]
		elif category == "forest":
			color = palette["forest"]
		elif category == "plain":
			color = palette["plain"]
	return color


func _minimap_region_palette() -> Dictionary:
	match current_map_key:
		"equatorial":
			return {
				"water": Color("#149ca4"),
				"deep_water": Color("#08657d"),
				"shore": Color("#7f5c2e"),
				"path": Color("#d9a246"),
				"dock": Color("#6f471e"),
				"forest": Color("#1a6f2e"),
				"plain": Color("#28a637"),
			}
		"mid_latitude":
			return {
				"water": Color("#3989ab"),
				"deep_water": Color("#1f5681"),
				"shore": Color("#8e643e"),
				"path": Color("#b98f53"),
				"dock": Color("#79502e"),
				"forest": Color("#2c7637"),
				"plain": Color("#4c9d48"),
			}
		"polar":
			return {
				"water": Color("#3787b3"),
				"deep_water": Color("#184c77"),
				"shore": Color("#c7d7da"),
				"path": Color("#b0bcb7"),
				"dock": Color("#6f7174"),
				"forest": Color("#85a6aa"),
				"plain": Color("#dfeee6"),
			}
		_:
			return {
				"water": Color("#2aa8c1"),
				"deep_water": Color("#0d5872"),
				"shore": Color("#9f7a45"),
				"path": Color("#d4a94b"),
				"dock": Color("#8a6040"),
				"forest": Color("#1f6f37"),
				"plain": Color("#4da35a"),
			}


func _minimap_v08_category(tile_id: int) -> String:
	match tile_id:
		14, 15, 17, 18, 19, 25:
			return "water"
		16:
			return "deep_water"
		3, 4, 5, 12, 13, 23, 27:
			return "shore"
		6, 7, 8, 9, 10, 11, 22, 26, 30, 31:
			return "path"
		20, 21, 28, 29:
			return "dock"
		2:
			return "forest"
		0, 1, 24:
			return "plain"
	return ""


func _tile_id_at_layer(cells: Array, cell: Vector2i) -> int:
	if cell.y < 0 or cell.y >= cells.size() or not cells[cell.y] is Array:
		return -1
	var row: Array = cells[cell.y]
	if cell.x < 0 or cell.x >= row.size():
		return -1
	return int(row[cell.x])


func _minimap_point(world_pos: Vector2, view: Rect2) -> Vector2:
	return view.position + Vector2(
		clampf(world_pos.x / current_world_size.x, 0.0, 1.0) * view.size.x,
		clampf(world_pos.y / current_world_size.y, 0.0, 1.0) * view.size.y
	)


func _minimap_water_color(depth: float) -> Color:
	if depth < 1.0:
		return Color("#65d7dc")
	if depth < 3.0:
		return Color("#2aa8c1")
	return Color("#0d5872")


func _draw_world_rect(rect: Rect2, color: Color) -> void:
	draw_rect(Rect2(_screen(rect.position), rect.size), color)


func _draw_fallback_water(size: Vector2) -> void:
	var dl: Array = _cached_map_data.get("depth_layer", []) if not _cached_map_data.is_empty() else []
	var ts: int = _cached_map_data.get("tile_size", 32) if not _cached_map_data.is_empty() else 32
	if dl.is_empty():
		_draw_world_rect(Rect2(350, 90, 180, 560), Color("#1f8fb3"))
		draw_circle(_screen(Vector2(1110, 360)), 190, Color("#1d7281"))
		_draw_world_rect(Rect2(1580, 0, 720, 920), Color("#0d5872"))
		_draw_world_rect(Rect2(1360, 520, 940, 190), Color("#0d5872"))
		return
	for y in range(dl.size()):
		var row: Array = dl[y]
		if not row is Array: continue
		for x in range(row.size()):
			var val = row[x]
			if typeof(val) != TYPE_FLOAT and typeof(val) != TYPE_INT: continue
			if float(val) < 0.0: continue
			draw_rect(Rect2(_screen(Vector2(x * ts, y * ts)), Vector2(ts, ts)),
				_depth_palette_color(float(val)))


func _depth_palette_color(depth: float) -> Color:
	if depth < 0.5:  return Color("#4fc3f7")
	if depth < 1.5:  return Color("#29b6f6")
	if depth < 2.5:  return Color("#039be5")
	if depth < 3.5:  return Color("#0277bd")
	if depth < 4.5:  return Color("#01579b")
	if depth < 6.0:  return Color("#0d47a1")
	return Color("#0a0a3a")


func _draw_player() -> void:
	if player_sprite != null and player_sprite.visible:
		return
	var p := _screen(player_pos)
	draw_circle(p + Vector2(0, 18), 16, Color(0, 0, 0, 0.18))
	if draw_map_player_sprite(p):
		return
	draw_circle(p + Vector2(0, -14), 12, Color("#f0c28d"))
	draw_rect(Rect2(p + Vector2(-10, -2), Vector2(20, 30)), Color("#24586b"))
	draw_line(p + Vector2(8 * player_facing, 5), p + Vector2(30 * player_facing, 18), Color("#5d3924"), 4)


func _draw_first_person(size: Vector2) -> void:
	if current_fishing.is_empty() or not current_fishing.has("spot"):
		_draw_map(size)
		return
	var habitat := String(current_fishing["spot"]["habitat"])
	var bg_key := "fishing_view_lake_generated"
	if habitat == "river":
		bg_key = "fishing_view_river_generated"
	elif habitat == "sea":
		bg_key = "fishing_view_sea_generated"
	if not draw_ui_texture(bg_key, Rect2(Vector2.ZERO, size)) and not draw_ui_texture("fishing_view_lake_bg", Rect2(Vector2.ZERO, size)):
		var sky_color := Color("#b8e0ed") if habitat == "sea" else Color("#cde8dc")
		draw_rect(Rect2(0, 0, size.x, size.y * 0.45), sky_color)
		draw_rect(Rect2(0, size.y * 0.42, size.x, size.y * 0.12), Color("#7ea35f"))
		var bd := float(current_fishing.get("bottom_depth", 3.0))
		draw_first_person_water(size, habitat, bd)
	var fight_side: float = float(current_fishing.get("fish_side", 0.0)) if phase == FishingPhase.FIGHT else 0.0
	var fight_distance: float = float(current_fishing.get("distance", 120.0)) if phase == FishingPhase.FIGHT else 130.0
	var impact: float = float(current_fishing.get("impact", 0.0)) if phase == FishingPhase.FIGHT else 0.0
	var tip := rod_tip_position(size)
	var hand := first_person_hand_position(size)
	var bobber := current_bobber_screen_position(size)
	var rod_parts_drawn := draw_first_person_rod_parts(hand, tip)
	if not rod_parts_drawn:
		draw_line(hand, tip, Color("#5d3924"), 9)
	draw_tension_line(tip, bobber)
	draw_rod_load_feedback(hand, tip)
	if phase != FishingPhase.AIMING and (bobber_sprite == null or not bobber_sprite.visible):
		draw_circle(bobber, 14 if phase == FishingPhase.HOOK else 9, Color("#df6b57") if phase == FishingPhase.HOOK else Color.WHITE)
	if phase == FishingPhase.HOOK:
		draw_hookset_feedback(bobber)
	if not rod_parts_drawn:
		draw_circle(hand, 30, Color("#f0c28d"))
	if phase == FishingPhase.FIGHT:
		draw_reel_feedback(hand + Vector2(-34, -2), mouse_reeling or reeling or Input.is_key_pressed(KEY_SPACE) or reel_burst > 0.0)
	if phase == FishingPhase.FIGHT:
		var tension := float(current_fishing["tension"]) / 100.0
		var fish_depth: float = float(current_fishing["fish_depth"])
		var bottom_depth: float = float(current_fishing["bottom_depth"])
		var visibility: float = fish_visibility()
		var fish_scale: float = clampf(1.28 - fight_distance / 250.0, 0.18, 1.05) * lerpf(0.7, 1.0, visibility)
		var fish_pos := current_fish_screen_position(size)
		var fish_color: Color = current_fishing["fish"]["color"]
		fish_color.a = clampf(visibility, 0.0, 1.0)
		draw_fish_pressure_wake(fish_pos, visibility, fight_side)
		if fight_fish_sprite != null and fight_fish_sprite.visible:
			pass
		elif visibility > 0.16:
			_draw_fish(fish_pos, fish_color, 28.0 * fish_scale, 1.0 if fight_side >= 0.0 else -1.0)
		else:
			draw_filled_ellipse(fish_pos, Vector2(32.0 * fish_scale, 11.0 * fish_scale), Color(0.03, 0.12, 0.16, 0.18))
		draw_circle(fish_pos, 30.0 * fish_scale + impact * 28.0, Color(1, 1, 1, (0.06 + impact * 0.26) * max(0.35, visibility)))
		draw_arc(Vector2(size.x * 0.5, size.y * 0.72), 34 + tension * 20, 0, TAU, 48, Color("#df6b57") if tension > 0.85 else Color(1, 1, 1, 0.5), 3)
		draw_strike_timing_arc(bobber, 34 + impact * 18)
		draw_fight_mini_gauges(Vector2(size.x - 322, size.y * 0.55))
		draw_depth_gauge(Vector2(size.x - 118, size.y * 0.55), 150.0)
		draw_drag_gauge(Vector2(size.x - 220, size.y - 58))
	_draw_tackle_hud(size)
	_draw_context_cue(size)


func draw_first_person_water(size: Vector2, habitat: String, bottom_depth: float) -> void:
	var water_top := size.y * 0.48
	var water_rect := Rect2(0, water_top, size.x, size.y * 0.52)
	var water_color := _habitat_water_color(habitat)
	# Depth darkening: deeper water = darker surface
	var max_depth := _habitat_max_depth(habitat)
	var deep_factor := clampf(bottom_depth / max_depth, 0.0, 1.0)
	if deep_factor > 0.4:
		water_color = water_color.darkened((deep_factor - 0.4) * 0.35)
	draw_rect(water_rect, water_color)
	# Multi-wave surface: 3 sine components, continuous lines
	var t := Time.get_ticks_msec() * 0.001
	var intensity := _surface_wave_intensity(habitat)
	var wave_start_y := int(water_top)
	for y in range(wave_start_y, int(size.y), 2):
		var depth_ratio := clampf(float(y - wave_start_y) / (size.y * 0.52), 0.0, 1.0)
		var amp := lerpf(7.0, 1.5, depth_ratio) * intensity
		# 3-component sine composite
		var wave1 := sin(t * 1.8 + float(y) * 0.07) * amp
		var wave2 := cos(t * 2.4 + float(y) * 0.04) * amp * 0.5
		var wave3 := sin(t * 0.9 + float(y) * 0.12) * amp * 0.3
		var offset: float = wave1 + wave2 + wave3
		var line_y := float(y) + offset
		var alpha := lerpf(0.35, 0.05, depth_ratio)
		draw_line(Vector2(0, line_y), Vector2(size.x, line_y), Color(1, 1, 1, alpha), 1.2)


func _habitat_water_color(habitat: String) -> Color:
	match habitat:
		"lake":  return Color("#1d7281")
		"river": return Color("#2a7a5c")
		"sea":   return Color("#0d5872")
		_:       return Color("#1d7281")


func _surface_wave_intensity(habitat: String) -> float:
	match habitat:
		"lake":  return 0.7
		"river": return 1.0
		"sea":   return 1.4
		_:       return 0.7


func _habitat_max_depth(habitat: String) -> float:
	match habitat:
		"lake":  return 5.0
		"river": return 3.0
		"sea":   return 8.0
		_:       return 5.0


func active_tackle_hud_lines() -> Array:
	var lines := []
	var bait_text := "%s x%d" % [bait_catalog[selected_bait]["label"], int(bait[selected_bait])]
	var bottom_depth: float = float(current_fishing.get("bottom_depth", 0.0))
	var bait_depth: float = float(current_fishing.get("bait_depth", rig_depth(max(0.8, bottom_depth))))
	if phase == FishingPhase.FIGHT:
		var line_ratio: float = float(current_fishing.get("line_out", 0.0)) / max(1.0, float(current_fishing.get("line_capacity", 1.0)))
		var risk_text := fight_risk_status_text()
		var metric_line := "장력 %d%% · 줄 %d%%" % [int(current_fishing.get("tension", 0)), int(line_ratio * 100.0)]
		if risk_text != "":
			metric_line += " · %s" % risk_text
		lines.append(fight_gear_summary_line(bait_text, bait_depth))
		lines.append(metric_line)
		lines.append("패턴 %s · %s · 로드 %s/%s · 깊이 %d%%" % [fish_pattern_label(), fish_pattern_control_text(), rod_side_label(), rod_pitch_label(), int(rod_depth_match() * 100.0)])
		var fight_response := active_response_hint_text()
		if fight_response != "":
			lines.append("대응 %s" % fight_response)
		return lines
	lines.append("미끼 %s · 찌 %.1fm · T%d D%d" % [bait_text, bait_depth, rod_tier, drag_level])
	lines.append("줄 %s · 바늘 %s" % [LINE_SETUPS[line_setup]["label"], HOOK_SETUPS[hook_setup]["label"]])
	if phase == FishingPhase.WAITING:
		var wait_remaining: float = float(current_fishing.get("wait", 0.0)) - float(current_fishing.get("timer", 0.0))
		if wait_remaining <= HOOK_INPUT_BUFFER_WINDOW:
			lines.append("예고 %.1f초 · F/Space 예약 가능" % maxf(0.0, wait_remaining))
	if phase == FishingPhase.HOOK:
		lines.append("입질 %s · 창 %d%% · 좌/F/Space" % [hookset_timing_label(), int(hookset_window_remaining() * 100.0)])
	var response := active_response_hint_text()
	if response != "":
		lines.append("대응 %s" % response)
	return lines


func fight_gear_summary_line(bait_text: String, bait_depth: float) -> String:
	return "%s · T%d · D%d · 찌 %.1fm" % [bait_text, rod_tier, drag_level, bait_depth]


func fight_risk_status_text() -> String:
	if phase != FishingPhase.FIGHT or current_fishing.is_empty():
		return ""
	match fight_warning_label():
		"위험":
			var danger_time := float(current_fishing.get("tension_danger_time", 0.0))
			if danger_time > 4.4 and float(current_fishing.get("tension", 0.0)) < FIGHT_HIGH_TENSION_FAIL_THRESHOLD:
				return "버티기 %.1f초" % danger_time
			return "위험 %.1f초" % danger_time
		"느슨":
			return "느슨 %.1f/4초" % float(current_fishing.get("slack", 0.0))
		"풀림":
			var line_ratio: float = float(current_fishing.get("line_out", 0.0)) / max(1.0, float(current_fishing.get("line_capacity", 1.0)))
			return "한계 %d%%" % int(line_ratio * 100.0)
		"타격":
			var width_pct := int(float(current_fishing.get("strike_width", 0.16)) * 100.0)
			return "반원 %d%% · %.1f초" % [width_pct, float(current_fishing.get("strike_window", 0.0))]
		_:
			return ""


func line_feedback_color() -> Color:
	if phase == FishingPhase.HOOK:
		return Color("#fff3a3", 0.84)
	if phase == FishingPhase.FIGHT and not current_fishing.is_empty():
		match fight_warning_label():
			"위험":
				return Color("#df6b57", 0.90)
			"느슨":
				return Color("#9d8cff", 0.64)
			"풀림":
				return Color("#8dcbd2", 0.70)
			"타격":
				return Color("#fff3a3", 0.90)
			_:
				var tension_ratio := clampf(float(current_fishing.get("tension", 0.0)) / 100.0, 0.0, 1.0)
				var color := Color("#d9f2ff", 0.42).lerp(Color("#f2a93b", 0.76), clampf((tension_ratio - 0.50) / 0.34, 0.0, 1.0))
				return color
	return Color("#172026", 0.82)


func line_feedback_width(tension_ratio: float, slack: float) -> int:
	if phase == FishingPhase.HOOK:
		return 4
	if phase != FishingPhase.FIGHT:
		return 2
	if slack > 2.0:
		return 2
	if fight_warning_label() in ["위험", "타격"]:
		return int(lerpf(4.0, 5.0, tension_ratio))
	return int(lerpf(2.0, 4.0, clampf((tension_ratio - 0.34) / 0.48, 0.0, 1.0)))


func strike_arc_point(center: Vector2, radius: float, t: float) -> Vector2:
	var angle := lerpf(STRIKE_ARC_MIN, STRIKE_ARC_MAX, clampf(t, 0.0, 1.0))
	return center + Vector2(cos(angle), sin(angle)) * radius


func draw_strike_timing_arc(center: Vector2, radius: float) -> void:
	var active := phase == FishingPhase.FIGHT and not current_fishing.is_empty() and float(current_fishing.get("strike_window", 0.0)) > 0.0
	if not active:
		draw_arc(center, radius, STRIKE_ARC_MIN, STRIKE_ARC_MAX, 36, Color(1, 1, 1, 0.30), 3)
		return
	var target := float(current_fishing.get("strike_target", 0.5))
	var width := float(current_fishing.get("strike_width", 0.16))
	var cursor := float(current_fishing.get("strike_cursor", 0.0))
	var remaining := clampf(float(current_fishing.get("strike_window", 0.0)) / max(0.1, float(current_fishing.get("strike_duration", 2.6))), 0.0, 1.0)
	var start_t := clampf(target - width * 0.5, 0.0, 1.0)
	var end_t := clampf(target + width * 0.5, 0.0, 1.0)
	draw_arc(center, radius, STRIKE_ARC_MIN, STRIKE_ARC_MAX, 42, Color(1, 1, 1, 0.34), 4)
	draw_arc(center, radius, lerpf(STRIKE_ARC_MIN, STRIKE_ARC_MAX, start_t), lerpf(STRIKE_ARC_MIN, STRIKE_ARC_MAX, end_t), 18, Color("#fff3a3"), 7)
	var cursor_pos := strike_arc_point(center, radius, cursor)
	draw_circle(cursor_pos, 7.0, Color("#f2a93b"))
	draw_circle(cursor_pos, 11.0, Color("#f2a93b", 0.25))
	draw_string(ThemeDB.fallback_font, center + Vector2(-64, -radius - 16), "F/Space", HORIZONTAL_ALIGNMENT_CENTER, 128, 13, Color("#fff3a3"))
	draw_string(ThemeDB.fallback_font, center + Vector2(-64, radius * 0.40), "타격 %.1f초" % maxf(0.0, float(current_fishing.get("strike_window", 0.0))), HORIZONTAL_ALIGNMENT_CENTER, 128, 12, Color("#b9cfd2").lerp(Color("#df6b57"), 1.0 - remaining))


func draw_tension_line(tip: Vector2, bobber: Vector2) -> void:
	var points := PackedVector2Array()
	var slack := 0.0
	var tension_ratio := 0.18
	if phase == FishingPhase.FIGHT and not current_fishing.is_empty():
		slack = float(current_fishing.get("slack", 0.0))
		tension_ratio = clampf(float(current_fishing.get("tension", 0.0)) / 100.0, 0.0, 1.0)
	elif phase == FishingPhase.HOOK:
		tension_ratio = 0.62
	var sag := clampf(slack * 12.0 + (1.0 - tension_ratio) * 18.0, 3.0, 52.0)
	var pull_side: float = float(current_fishing.get("fish_side", 0.0)) if phase == FishingPhase.FIGHT and not current_fishing.is_empty() else 0.0
	var control := (tip + bobber) * 0.5 + Vector2(pull_side * 34.0, sag)
	for index in range(13):
		var t := float(index) / 12.0
		var a := tip.lerp(control, t)
		var b := control.lerp(bobber, t)
		points.append(a.lerp(b, t))
	var width := line_feedback_width(tension_ratio, slack)
	draw_polyline(points, Color(0.02, 0.04, 0.05, 0.20), width + 2, true)
	draw_polyline(points, line_feedback_color(), width, true)
	if phase == FishingPhase.FIGHT and not current_fishing.is_empty():
		var line_ratio := clampf(float(current_fishing.get("line_out", 0.0)) / max(1.0, float(current_fishing.get("line_capacity", 1.0))), 0.0, 1.0)
		if line_ratio > FIGHT_LINE_OUT_CUE_RATIO:
			var pulse := 0.5 + sin(Time.get_ticks_msec() * 0.014) * 0.5
			var pressure_color := Color("#9d8cff", 0.16 + pulse * 0.18)
			for marker in range(3):
				var t := 0.34 + marker * 0.16
				var p := points[clampi(int(t * float(points.size() - 1)), 0, points.size() - 1)]
				draw_arc(p, 9.0 + pulse * 5.0 + marker * 2.0, 0, TAU, 24, pressure_color, 2)
			var label_pos := bobber + Vector2(-54, -28)
			draw_string(ThemeDB.fallback_font, label_pos, "줄풀림", HORIZONTAL_ALIGNMENT_CENTER, 96, 12, Color("#d8c8ff", 0.78 + pulse * 0.18))
	if phase == FishingPhase.FIGHT and tension_ratio > 0.82:
		var spark_count := 2 + int(tension_ratio * 3.0)
		for spark in range(spark_count):
			var t := 0.22 + spark * 0.12
			var p := points[clampi(int(t * float(points.size() - 1)), 0, points.size() - 1)]
			draw_line(p + Vector2(-5, -3), p + Vector2(5, 3), Color("#fff3a3", 0.20 + tension_ratio * 0.28), 1)


func draw_rod_load_feedback(hand: Vector2, tip: Vector2) -> void:
	if phase != FishingPhase.FIGHT or current_fishing.is_empty():
		return
	var tension_ratio := clampf(float(current_fishing.get("tension", 0.0)) / 100.0, 0.0, 1.0)
	var load := clampf((tension_ratio - 0.38) / 0.52, 0.0, 1.0)
	if load <= 0.02:
		return
	var mid := hand.lerp(tip, 0.58)
	var direction := (tip - hand).normalized()
	var normal := Vector2(-direction.y, direction.x)
	var color := Color("#f2a93b").lerp(Color("#df6b57"), load)
	draw_arc(mid + normal * 18.0, 22.0 + load * 16.0, -0.4, 2.8, 24, Color(color.r, color.g, color.b, 0.18 + load * 0.24), 3)
	draw_arc(tip, 14.0 + load * 14.0, 0, TAU, 32, Color(color.r, color.g, color.b, 0.14 + load * 0.22), 2)
	if load > 0.72:
		draw_string(ThemeDB.fallback_font, tip + Vector2(-58, -28), "로드 압력", HORIZONTAL_ALIGNMENT_CENTER, 108, 12, color)


func draw_fish_pressure_wake(fish_pos: Vector2, visibility: float, side: float) -> void:
	if phase != FishingPhase.FIGHT or current_fishing.is_empty() or visibility <= 0.08:
		return
	var tension_ratio := clampf(float(current_fishing.get("tension", 0.0)) / 100.0, 0.0, 1.0)
	var alpha := clampf(visibility * (0.12 + tension_ratio * 0.26), 0.04, 0.34)
	var wake_dir := -1.0 if side >= 0.0 else 1.0
	for index in range(3):
		var offset := Vector2(wake_dir * (30.0 + index * 17.0), 7.0 + index * 3.0)
		var radius := 16.0 + index * 9.0 + tension_ratio * 10.0
		draw_arc(fish_pos + offset, radius, 0.15, PI - 0.15, 24, Color(1, 1, 1, alpha * (1.0 - index * 0.22)), 2)
	if abs(side) > 0.20:
		var arrow_color := Color("#fff3a3", clampf(visibility * 0.36, 0.14, 0.48))
		var arrow_tip := fish_pos + Vector2(sign(side) * 42.0, -18.0)
		draw_line(arrow_tip - Vector2(sign(side) * 22.0, 0), arrow_tip, arrow_color, 3)
		draw_line(arrow_tip, arrow_tip - Vector2(sign(side) * 9.0, 7.0), arrow_color, 3)
		draw_line(arrow_tip, arrow_tip - Vector2(sign(side) * 9.0, -7.0), arrow_color, 3)


func rod_tip_position(size: Vector2) -> Vector2:
	var lift_offset := 0.09 if rod_lift_pressed else 0.0
	var pitch_offset: float = clampf(rod_pitch, -1.0, 1.0) * 0.075 if phase == FishingPhase.FIGHT else 0.0
	var tension_pull := 0.0
	var side_pull := 0.0
	if phase == FishingPhase.FIGHT and not current_fishing.is_empty():
		var tension_ratio := clampf(float(current_fishing.get("tension", 0.0)) / 100.0, 0.0, 1.0)
		tension_pull = tension_ratio * 0.052
		side_pull = float(current_fishing.get("fish_side", 0.0)) * tension_ratio * 0.035
	return Vector2(
		size.x * (0.60 + rod_aim * 0.12 + side_pull) + sin(Time.get_ticks_msec() * 0.004) * 7,
		size.y * (0.35 - lift_offset - pitch_offset + tension_pull)
	)


func first_person_hand_position(size: Vector2) -> Vector2:
	return Vector2(size.x * 0.81, size.y * 0.91)


func rod_side_label() -> String:
	if rod_aim < -0.22:
		return "좌"
	if rod_aim > 0.22:
		return "우"
	return "중"


func rod_pitch_label() -> String:
	if rod_pitch > 0.22:
		return "상"
	if rod_pitch < -0.22:
		return "하"
	return "중"


func hookset_window_remaining() -> float:
	if phase != FishingPhase.HOOK or current_fishing.is_empty():
		return 0.0
	var window: float = max(0.001, float(current_fishing.get("hook_window", 1.0)))
	var timer: float = float(current_fishing.get("hook_timer", 0.0))
	return clampf(1.0 - timer / window, 0.0, 1.0)


func hookset_timing_label() -> String:
	var remaining := hookset_window_remaining()
	if remaining > 0.66:
		return "초반"
	if remaining > 0.32:
		return "중반"
	return "늦음"


func active_control_hint_text() -> String:
	match phase:
		FishingPhase.AIMING:
			return "좌클릭 떼기 캐스팅 · 마우스 조준"
		FishingPhase.WAITING:
			return "찌가 튀면 F/Space · 미리 눌러도 예약"
		FishingPhase.HOOK:
			return "좌클릭/F/Space 훅셋 · 찌 링이 사라지기 전"
		FishingPhase.FIGHT:
			return "초록=좌홀드 · 빨강=좌떼기+휠↓ · 보라=휠↑+마우스좌우"
		FishingPhase.LANDING:
			return "좌클릭/F 랜딩"
		_:
			return ""


func active_response_hint_text() -> String:
	match phase:
		FishingPhase.WAITING:
			if not current_fishing.is_empty():
				var wait_remaining: float = float(current_fishing.get("wait", 0.0)) - float(current_fishing.get("timer", 0.0))
				if wait_remaining <= HOOK_INPUT_BUFFER_WINDOW:
					return "예고: F/Space 누르면 예약"
			return "찌 움직임 대기"
		FishingPhase.HOOK:
			return "%s: F/Space 훅셋" % hookset_timing_label()
		FishingPhase.FIGHT:
			match fight_warning_label():
				"위험":
					if float(current_fishing.get("tension_danger_time", 0.0)) > 4.4 and float(current_fishing.get("tension", 0.0)) < FIGHT_HIGH_TENSION_FAIL_THRESHOLD:
						return "버티기: 좌떼기 · 우클릭 유지"
					return "위험: 좌떼기 · 휠↓ · 우클릭"
				"느슨":
					return "느슨: 좌클릭 짧게 감기"
				"풀림":
					return "풀림: 휠↑ · 마우스 좌우"
				"타격":
					return "타격: 반원 노랑에 F/Space"
				_:
					return "지금: %s" % fish_behavior_action_hint()
		FishingPhase.LANDING:
			return "F/좌클릭 랜딩"
		_:
			return ""


func active_action_chips() -> Array:
	match phase:
		FishingPhase.HOOK:
			return ["F", "Space"]
		FishingPhase.FIGHT:
			match fight_warning_label():
				"위험":
					return ["좌떼기", "휠↓", "우클릭"]
				"느슨":
					return ["좌클릭", "짧게"]
				"풀림":
					return ["휠↑", "마우스", "좌우"]
				"타격":
					return ["반원", "F", "Space"]
				_:
					return fish_behavior_action_chips()
		FishingPhase.LANDING:
			return ["F", "좌클릭"]
		_:
			return []


func fish_behavior_action_chips() -> Array:
	if current_fishing.is_empty():
		return []
	var fish: Dictionary = current_fishing.get("fish", {})
	match String(fish.get("pattern", "steady")):
		"dash":
			return ["마우스", "짧게 릴"]
		"dive":
			return ["우클릭", "마우스↑"]
		"erratic":
			return ["마우스", "전환"]
		_:
			return ["좌홀드", "좌떼기"]


func fish_behavior_action_hint() -> String:
	if current_fishing.is_empty():
		return ""
	var fish: Dictionary = current_fishing.get("fish", {})
	var side := float(current_fishing.get("fish_side", 0.0))
	var side_text := "좌" if side < -0.22 else ("우" if side > 0.22 else "중앙")
	var depth_ratio: float = float(current_fishing.get("fish_depth", 0.0)) / max(0.8, float(current_fishing.get("bottom_depth", 1.0)))
	match String(fish.get("pattern", "steady")):
		"dash":
			return "돌진 %s · 마우스 좌우 · 짧게 릴" % side_text
		"dive":
			return "잠수 · 우클릭/마우스↑" if depth_ratio > 0.68 else "잠수준비 · W/S 각도"
		"erratic":
			return "흔들림 %s · 마우스 좌우 전환" % side_text
		_:
			return "유지 %s · 장력 45~75%%" % side_text


func fish_pattern_control_text() -> String:
	if current_fishing.is_empty():
		return "장력 유지"
	var fish: Dictionary = current_fishing.get("fish", {})
	match String(fish.get("pattern", "steady")):
		"dash":
			return "마우스 방향=줄회복"
		"dive":
			return "우클릭/마우스↑=압력↓"
		"erratic":
			return "마우스 전환=흔들림 억제"
		_:
			return "릴 짧게=안정"


func tackle_hud_accent_color() -> Color:
	if phase in [FishingPhase.FIGHT, FishingPhase.HOOK, FishingPhase.LANDING]:
		return fight_warning_color()
	return Color("#f2a93b")


func active_tackle_hud_line_color(line: String) -> Color:
	if line.begins_with("대응"):
		return tackle_hud_accent_color()
	if line.begins_with("패턴"):
		return Color("#fff3a3")
	if phase == FishingPhase.FIGHT and (line.begins_with("장력") or line.contains("줄풀림")):
		return fight_warning_color()
	return Color("#fffaf0")


func _draw_tackle_hud(_size: Vector2) -> void:
	if current_fishing.is_empty():
		return
	var lines: Array = active_tackle_hud_lines()
	var width: float = 430.0 if phase == FishingPhase.FIGHT else 324.0
	var row_height: float = 20.0 if phase == FishingPhase.FIGHT else 19.0
	var height: float = 18.0 + lines.size() * row_height
	var rect: Rect2 = Rect2(Vector2(18, 64), Vector2(width, height))
	if not draw_ui_texture("hud_panel", rect, Color(1, 1, 1, 0.92)):
		draw_rect(rect, Color(0.03, 0.05, 0.06, 0.48))
	var icon_keys := []
	if phase == FishingPhase.FIGHT:
		icon_keys = ["tension", "slack", "distance", "depth"]
	var icon_pos := rect.position + Vector2(rect.size.x - icon_keys.size() * 22.0 - 12.0, 8.0)
	for icon_index in range(icon_keys.size()):
		var icon_rect := Rect2(icon_pos + Vector2(icon_index * 22.0, 0), Vector2(18, 18))
		if not draw_gear_icon(String(icon_keys[icon_index]), icon_rect, Color(1, 1, 1, 0.95)):
			draw_rect(icon_rect, Color(1, 1, 1, 0.18))
	draw_rect(Rect2(rect.position, Vector2(4, rect.size.y)), tackle_hud_accent_color())
	for index in range(lines.size()):
		var fitted_line := fit_text_to_width(String(lines[index]), rect.size.x - 30, 14)
		draw_string(
			ThemeDB.fallback_font,
			rect.position + Vector2(14, 24 + index * row_height),
			fitted_line,
			HORIZONTAL_ALIGNMENT_LEFT,
			rect.size.x - 30,
			14,
			active_tackle_hud_line_color(String(lines[index]))
		)


func draw_fight_mini_gauges(pos: Vector2) -> void:
	if current_fishing.is_empty():
		return
	var tension_ratio: float = clampf(float(current_fishing.get("tension", 0.0)) / 100.0, 0.0, 1.0)
	var line_ratio: float = clampf(float(current_fishing.get("line_out", 0.0)) / max(1.0, float(current_fishing.get("line_capacity", 1.0))), 0.0, 1.0)
	var distance_ratio: float = clampf(float(current_fishing.get("distance", 0.0)) / max(1.0, float(current_fishing.get("cast_distance", 80.0))), 0.0, 1.0)
	draw_mini_bar(pos, "장력", tension_ratio, Color("#df6b57") if tension_ratio > 0.84 else Color("#f2a93b"))
	draw_mini_bar(pos + Vector2(0, 34), "줄", line_ratio, Color("#9d8cff") if line_ratio > 0.82 else Color("#8dcbd2"))
	draw_mini_bar(pos + Vector2(0, 68), "거리", distance_ratio, Color("#fffaf0"))


func draw_mini_bar(pos: Vector2, label: String, ratio: float, color: Color) -> void:
	var bar_rect := Rect2(pos + Vector2(48, 5), Vector2(96, 8))
	draw_string(ThemeDB.fallback_font, pos + Vector2(0, 15), label, HORIZONTAL_ALIGNMENT_LEFT, 44, 12, Color("#fffaf0"))
	if not draw_hud_part("gauge_frame", Rect2(pos + Vector2(42, -5), Vector2(132, 25)), Color(1, 1, 1, 0.88)):
		draw_ui_texture("gauge_frame", Rect2(pos + Vector2(42, -5), Vector2(132, 25)), Color(1, 1, 1, 0.82))
	draw_rect(bar_rect, Color(0.02, 0.05, 0.06, 0.48))
	draw_rect(Rect2(bar_rect.position, Vector2(bar_rect.size.x * clampf(ratio, 0.0, 1.0), bar_rect.size.y)), color)
	draw_string(ThemeDB.fallback_font, pos + Vector2(150, 15), "%d%%" % int(ratio * 100.0), HORIZONTAL_ALIGNMENT_LEFT, 38, 12, Color("#fffaf0"))


func _draw_context_cue(size: Vector2) -> void:
	var cue := fishing_cue_text()
	if cue == "":
		return
	var warning := fight_warning_label() if phase == FishingPhase.FIGHT else ""
	var pattern_label := fish_pattern_label() if phase == FishingPhase.FIGHT else ""
	var show_pattern_chip := phase == FishingPhase.FIGHT and pattern_label != "유지"
	var action_chips := active_action_chips()
	var width: float = min(size.x - 64.0, max(660.0, cue.length() * 15.8 + float(action_chips.size()) * 68.0 + (230.0 if show_pattern_chip else 140.0))) if phase == FishingPhase.FIGHT else min(size.x - 150.0, max(420.0, cue.length() * 15.0 + 86.0))
	var height := 78.0 if phase == FishingPhase.FIGHT else 36.0
	var rect := Rect2(Vector2(size.x * 0.5 - width * 0.5, size.y - 136.0 if phase == FishingPhase.FIGHT else size.y - 104.0), Vector2(width, height))
	if not draw_hud_part("cue_badge", rect, Color(1, 1, 1, 0.86)) and not draw_ui_texture("panel_dark", rect, Color(1, 1, 1, 0.82)):
		draw_rect(rect, Color(0.03, 0.05, 0.06, 0.62))
	draw_rect(Rect2(rect.position, Vector2(5, rect.size.y)), fight_warning_color())
	if phase == FishingPhase.FIGHT:
		var chip_rect := Rect2(rect.position + Vector2(16, 10), Vector2(72, 24))
		var pattern_rect := Rect2(rect.position + Vector2(96, 10), Vector2(82, 24))
		var text_x := 106.0
		if show_pattern_chip:
			text_x = 190.0
		draw_rect(chip_rect, Color(0.02, 0.05, 0.06, 0.42))
		draw_rect(Rect2(chip_rect.position, Vector2(4, chip_rect.size.y)), fight_warning_color())
		draw_string(
			ThemeDB.fallback_font,
			chip_rect.position + Vector2(10, 17),
			fit_text_to_width(warning, chip_rect.size.x - 14.0, 13),
			HORIZONTAL_ALIGNMENT_LEFT,
			chip_rect.size.x - 14.0,
			13,
			fight_warning_color()
		)
		if show_pattern_chip:
			draw_rect(pattern_rect, Color(0.02, 0.05, 0.06, 0.42))
			draw_rect(Rect2(pattern_rect.position, Vector2(4, pattern_rect.size.y)), Color("#fff3a3"))
			draw_string(
				ThemeDB.fallback_font,
				pattern_rect.position + Vector2(10, 17),
				fit_text_to_width(pattern_label, pattern_rect.size.x - 14.0, 13),
				HORIZONTAL_ALIGNMENT_LEFT,
				pattern_rect.size.x - 14.0,
				13,
				Color("#fff3a3")
			)
		draw_string(
			ThemeDB.fallback_font,
			rect.position + Vector2(text_x, 25),
			fit_text_to_width(cue, rect.size.x - text_x - 20.0, 16),
			HORIZONTAL_ALIGNMENT_LEFT,
			rect.size.x - text_x - 20.0,
			16,
			Color("#fffaf0")
		)
		var response_line := active_response_hint_text()
		if show_pattern_chip:
			response_line = "%s · %s" % [response_line, fish_pattern_control_text()]
		draw_string(
			ThemeDB.fallback_font,
			rect.position + Vector2(text_x, 45),
			fit_text_to_width(response_line, rect.size.x - text_x - 20.0, 12),
			HORIZONTAL_ALIGNMENT_LEFT,
			rect.size.x - text_x - 20.0,
			12,
			Color("#b9cfd2")
		)
		var chip_x := text_x
		var chip_y := rect.position.y + 53.0
		for chip in action_chips:
			var chip_text := String(chip)
			var chip_width := minf(96.0, maxf(48.0, ThemeDB.fallback_font.get_string_size(chip_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 22.0))
			if chip_x + chip_width > rect.end.x - 16.0:
				break
			var action_rect := Rect2(Vector2(chip_x, chip_y), Vector2(chip_width, 18.0))
			draw_rect(action_rect, Color(0.02, 0.05, 0.06, 0.48), true)
			draw_rect(Rect2(action_rect.position, Vector2(3.0, action_rect.size.y)), fight_warning_color(), true)
			draw_string(
				ThemeDB.fallback_font,
				action_rect.position + Vector2(9, 13),
				fit_text_to_width(chip_text, action_rect.size.x - 13.0, 12),
				HORIZONTAL_ALIGNMENT_LEFT,
				action_rect.size.x - 13.0,
				12,
				Color("#fffaf0")
			)
			chip_x += chip_width + 6.0
		return
	draw_string(
		ThemeDB.fallback_font,
		rect.position + Vector2(16, 24),
		fit_text_to_width(cue, rect.size.x - 24, 17),
		HORIZONTAL_ALIGNMENT_LEFT,
		rect.size.x - 24,
		17,
		fight_warning_color()
	)


func post_catch_reward_cue_text() -> String:
	if view_mode != ViewMode.FISHERY or phase != FishingPhase.NONE:
		return ""
	if bag.is_empty() or completed_sessions.is_empty():
		return ""
	var latest: Dictionary = completed_sessions[0]
	if String(latest.get("result", "")) != "caught":
		return ""
	return "Tab 수족관 · V 전시 +%.1fG/s · G 판매 %dG" % [next_exhibit_income_delta(), bag_sell_value()]


func post_catch_reward_action_labels() -> Array:
	if post_catch_reward_cue_text() == "":
		return []
	return [
		{"icon": "aquarium", "key": "Tab", "text": "수족관"},
		{"icon": "aquarium", "key": "V", "text": "전시 +%.1fG/s" % next_exhibit_income_delta()},
		{"icon": "coin", "key": "G", "text": "판매 %dG" % bag_sell_value()},
	]


func post_catch_reward_cue_rect(size: Vector2) -> Rect2:
	var cue := post_catch_reward_cue_text()
	if cue == "":
		return Rect2(Vector2.ZERO, Vector2.ZERO)
	var width := post_catch_reward_cue_width(cue)
	return Rect2(Vector2(size.x * 0.5 - width * 0.5, size.y - 194.0), Vector2(width, 76.0))


func post_catch_reward_cue_width(cue: String) -> float:
	var raw_width: float = maxf(548.0, float(cue.length()) * 12.4)
	if raw_width <= 548.0:
		return 548.0
	if raw_width <= 626.0:
		return 626.0
	return 722.0


func reward_cue_panel_asset_key(width: float) -> String:
	return "reward_cue_panel_%dx76" % int(round(width))


func reward_cue_chip_asset_key(width: float) -> String:
	return "reward_cue_chip_%dx25" % int(round(width))


func draw_post_catch_reward_cue(size: Vector2) -> void:
	var cue := post_catch_reward_cue_text()
	if cue == "":
		return
	var rect := post_catch_reward_cue_rect(size)
	if not draw_ui_texture(reward_cue_panel_asset_key(rect.size.x), rect, Color(1, 1, 1, 0.96)) and not draw_hud_part("cue_badge", rect, Color(1, 1, 1, 0.90)) and not draw_ui_texture("panel_dark", rect, Color(1, 1, 1, 0.84)):
		draw_rect(rect, Color(0.03, 0.05, 0.06, 0.66))
	var pulse := 0.5 + sin(Time.get_ticks_msec() * 0.010) * 0.5
	draw_rect(rect.grow(3.0), Color("#f2a93b", 0.05 + pulse * 0.05), false, 2.0)
	draw_gear_icon("aquarium", Rect2(rect.position + Vector2(16, 11), Vector2(24, 24)), Color(1, 1, 1, 0.94))
	draw_string(
		ThemeDB.fallback_font,
		rect.position + Vector2(48, 27),
		fit_text_to_width("보상 선택", 112.0, 15),
		HORIZONTAL_ALIGNMENT_LEFT,
		112.0,
		15,
		Color("#fff3a3")
	)
	draw_string(
		ThemeDB.fallback_font,
		rect.position + Vector2(162, 27),
		fit_text_to_width(cue, rect.size.x - 178, 14),
		HORIZONTAL_ALIGNMENT_LEFT,
		rect.size.x - 178,
		14,
		Color("#fffaf0")
	)
	var actions := post_catch_reward_action_labels()
	var chip_gap := 8.0
	var chip_width: float = (rect.size.x - 34.0 - chip_gap * float(max(0, actions.size() - 1))) / max(1.0, float(actions.size()))
	for index in range(actions.size()):
		var action: Dictionary = actions[index]
		var chip_rect := Rect2(rect.position + Vector2(14.0 + float(index) * (chip_width + chip_gap), 43.0), Vector2(chip_width, 25.0))
		if not draw_ui_texture(reward_cue_chip_asset_key(chip_rect.size.x), chip_rect, Color(1, 1, 1, 0.96)):
			draw_rect(chip_rect, Color(0.03, 0.05, 0.06, 0.42))
			draw_rect(Rect2(chip_rect.position, Vector2(34, chip_rect.size.y)), Color("#f2a93b", 0.30))
		draw_gear_icon(String(action["icon"]), Rect2(chip_rect.position + Vector2(7, 4), Vector2(17, 17)), Color(1, 1, 1, 0.92))
		draw_string(ThemeDB.fallback_font, chip_rect.position + Vector2(33, 17), fit_text_to_width("%s %s" % [String(action["key"]), String(action["text"])], chip_rect.size.x - 42, 13), HORIZONTAL_ALIGNMENT_LEFT, chip_rect.size.x - 42, 13, Color("#fffaf0"))


func draw_hookset_feedback(pos: Vector2) -> void:
	var remaining := hookset_window_remaining()
	var radius := 20.0 + (1.0 - remaining) * 24.0
	var color := Color("#fff3a3") if remaining > 0.32 else Color("#df6b57")
	var frame := clampi(int((1.0 - remaining) * 3.99), 0, 3)
	var vfx_drawn := draw_vfx_cell(frame, 0, pos, Vector2(radius * 2.1, radius * 2.1), Color(1, 1, 1, 0.76))
	vfx_drawn = draw_vfx_cell(frame, 1, pos + Vector2(0, 7), Vector2(82, 82), Color(1, 1, 1, 0.86)) or vfx_drawn
	draw_circle(pos, 17.0 + sin(Time.get_ticks_msec() * 0.020) * 3.0, Color(color.r, color.g, color.b, 0.10 + remaining * 0.13))
	draw_arc(pos, radius, -PI * 0.5, -PI * 0.5 + TAU * remaining, 48, color, 6)
	draw_arc(pos, radius + 8.0, 0, TAU, 48, Color(1, 1, 1, 0.20), 2)
	draw_arc(pos, maxf(12.0, radius - 10.0), 0, TAU, 36, Color(0.09, 0.13, 0.15, 0.26), 2)
	if not vfx_drawn:
		draw_line(pos + Vector2(-14, 0), pos + Vector2(14, 0), Color(1, 1, 1, 0.28), 2)
		draw_line(pos + Vector2(0, -14), pos + Vector2(0, 14), Color(1, 1, 1, 0.28), 2)
	draw_string(
		ThemeDB.fallback_font,
		pos + Vector2(-48, -radius - 15),
		"F/Space · %s %d%%" % [hookset_timing_label(), int(remaining * 100.0)],
		HORIZONTAL_ALIGNMENT_CENTER,
		96,
		14,
		color
	)


func _draw_aquarium(size: Vector2) -> void:
	if not draw_ui_texture("aquarium_room_generated", Rect2(Vector2.ZERO, size)) and not draw_ui_texture("aquarium_room_bg", Rect2(Vector2.ZERO, size)):
		draw_rect(Rect2(Vector2.ZERO, size), Color("#f7e7c3"))
		draw_rect(Rect2(80, 120, size.x - 440, 300), Color("#8dcbd2"))
		draw_rect(Rect2(80, 400, size.x - 440, 48), Color("#6b4a34"))
	var tank_rect := aquarium_tank_rect(size)
	draw_aquarium_part("water_shimmer", tank_rect.grow(-34), Color(1, 1, 1, 0.09))
	for index in range(aquarium.size()):
		var fish: Dictionary = aquarium[index]
		if index < aquarium_fish_sprites.size() and aquarium_fish_sprites[index].visible:
			continue
		var swim_width: float = max(1.0, tank_rect.size.x - 110.0)
		var x := tank_rect.position.x + 55.0 + fmod(Time.get_ticks_msec() * 0.04 * float(fish["speed"]) + index * 110.0, swim_width)
		var y := tank_rect.position.y + 72.0 + (index % 4) * 48.0 + sin(Time.get_ticks_msec() * 0.004 + index) * 8.0
		_draw_fish(Vector2(x, y), fish["color"], 16.0 + float(fish["size"]) / 8.0, float(fish["dir"]))
	draw_aquarium_part("bubbles", Rect2(tank_rect.position + Vector2(tank_rect.size.x - 144, 58), Vector2(74, 170)), Color(1, 1, 1, 0.24))
	draw_aquarium_part("water_surface", Rect2(tank_rect.position + Vector2(42, 36), Vector2(tank_rect.size.x - 84, 38)), Color(1, 1, 1, 0.24))
	draw_aquarium_part("glass_shine", Rect2(tank_rect.position + Vector2(12, 16), Vector2(190, 150)), Color(1, 1, 1, 0.08))
	draw_aquarium_reward_summary(tank_rect.position + Vector2(26, tank_rect.size.y + 20), minf(tank_rect.size.x - 52.0, 700.0))
	draw_aquarium_breeding_summary(tank_rect.position + Vector2(26, tank_rect.size.y + 90), minf(tank_rect.size.x - 52.0, 700.0))


func aquarium_reward_lines() -> Array:
	var lines := []
	lines.append("수익 %.1fG/s  ·  전시 %d/%d" % [income_per_second(), aquarium.size(), tank_limit])
	lines.append("매력 %.1f  ·  보너스 x%.2f" % [total_appeal(), aquarium_bonus_multiplier()])
	var bonus_text := aquarium_bonus_text()
	if bonus_text == "세트 보너스 없음":
		lines.append("다음 목표: 같은 서식지 3마리 또는 희귀 2마리")
	else:
		lines.append("활성 보너스: %s" % bonus_text.replace("\n", " / "))
	if bag.is_empty():
		lines.append("가방 0  ·  낚시터에서 새 물고기 확보")
	else:
		lines.append("가방 %d  ·  V 전시 +%.1fG/s  ·  G 판매 %dG" % [bag.size(), next_exhibit_income_delta(), bag_sell_value()])
	return lines


func aquarium_reward_summary_lines() -> Array:
	var lines := []
	lines.append("수익 %.1fG/s · 전시 %d/%d · 매력 %.1f · x%.2f" % [income_per_second(), aquarium.size(), tank_limit, total_appeal(), aquarium_bonus_multiplier()])
	var bonus_text := aquarium_bonus_text()
	if bonus_text == "세트 보너스 없음":
		lines.append("목표: 같은 서식지 3마리 / 희귀 2마리")
	else:
		lines.append("보너스: %s" % bonus_text.replace("\n", " / "))
	if bag.is_empty():
		lines.append("가방 0 · 낚시터에서 확보")
	else:
		lines.append("가방 %d · V 전시 +%.1fG/s · G 판매 %dG" % [bag.size(), next_exhibit_income_delta(), bag_sell_value()])
	return lines


func aquarium_breeding_summary_lines() -> Array:
	var pair := breeding_pair_indices()
	if pair.size() < 2:
		return [
			"교배: 같은 체형 부모 2마리 필요",
			"N/M 부모 선택 · B 생성 · O 최근 자식 판매",
			"유전자: 몸색/무늬/꼬리/지느러미 레이어 조합",
			breeding_probability_text(),
		]
	var parent_a: Dictionary = aquarium[int(pair[0])]
	var parent_b: Dictionary = aquarium[int(pair[1])]
	var child := breeding_preview_child()
	var child_label := "%s/%s/%s" % [
		String(child.get("body_group", "-")),
		String(child.get("genes", {}).get("body_color", "-")),
		String(child.get("genes", {}).get("pattern", "-")),
	]
	return [
		"교배: %s → %s" % [breeding_selection_label(), String(child.get("name", "자식"))],
		"부모A %s · 부모B %s" % [breeding_gene_summary(parent_a), breeding_gene_summary(parent_b)],
		"자식 preview %s · 세대 %d · 매력 %.1f+" % [child_label, int(child.get("generation", 0)), float(child.get("aquarium_appeal", child.get("appeal", 1.0)))],
		breeding_probability_text(),
		"N/M 부모 전환 · B 생성 · O 최근 자식 판매",
	]


func aquarium_reward_summary_rect(pos: Vector2, width: float) -> Rect2:
	return Rect2(pos, Vector2(min(width, 660.0), 62.0))


func draw_aquarium_reward_summary(pos: Vector2, width: float) -> void:
	var lines := aquarium_reward_summary_lines()
	var rect := aquarium_reward_summary_rect(pos, width)
	if not draw_global_chrome_part("bottom_bar", rect, Color(1, 1, 1, 0.76)) and not draw_ui_texture("panel_dark", rect, Color(1, 1, 1, 0.72)):
		draw_rect(rect, Color(0.03, 0.05, 0.06, 0.48))
	for index in range(lines.size()):
		draw_string(
			ThemeDB.fallback_font,
			rect.position + Vector2(14, 18 + index * 17),
			fit_text_to_width(String(lines[index]), rect.size.x - 24, 13),
			HORIZONTAL_ALIGNMENT_LEFT,
			rect.size.x - 24,
			13,
			Color("#fffaf0") if index == 0 else Color(1.0, 0.98, 0.90, 0.88)
		)


func aquarium_breeding_summary_rect(pos: Vector2, width: float) -> Rect2:
	return Rect2(pos, Vector2(min(width, 720.0), 92.0))


func draw_aquarium_breeding_summary(pos: Vector2, width: float) -> void:
	var rect := aquarium_breeding_summary_rect(pos, width)
	if not draw_ui_texture("panel_light", rect, Color(1, 1, 1, 0.82)):
		draw_rect(rect, Color(1.0, 0.96, 0.82, 0.86), true)
	draw_rect(Rect2(rect.position, Vector2(4.0, rect.size.y)), Color("#7b5bb8"), true)
	draw_rect(rect, Color(0.10, 0.12, 0.13, 0.18), false, 1.0)
	var lines := aquarium_breeding_summary_lines()
	for index in range(min(5, lines.size())):
		draw_string(
			ThemeDB.fallback_font,
			rect.position + Vector2(14, 16 + index * 16),
			fit_text_to_width(String(lines[index]), rect.size.x - 118.0, 11),
			HORIZONTAL_ALIGNMENT_LEFT,
			rect.size.x - 118.0,
			11,
			Color("#172026") if index == 0 else Color("#65727e")
		)
	var child := breeding_preview_child()
	if not child.is_empty() and String(child.get("body_group", "")) != "":
		var preview_rect := Rect2(rect.position + Vector2(rect.size.x - 100.0, 22.0), Vector2(78.0, 46.0))
		draw_modular_fish_layers(preview_rect, String(child.get("body_group", "")), child.get("genes", {}))


func collection_content_rect(size: Vector2) -> Rect2:
	var page_left := maxf(650.0, size.x * 0.50)
	var page_right := minf(size.x - 176.0, 1164.0)
	var usable_width := maxf(410.0, page_right - page_left)
	return Rect2(Vector2(page_left, 92.0), Vector2(usable_width, minf(592.0, size.y - 126.0)))


func collection_card_width(size: Vector2) -> float:
	return minf(438.0, collection_content_rect(size).size.x - 32.0)


func collection_list_rect(size: Vector2) -> Rect2:
	var content_rect := collection_content_rect(size)
	var card_height := 48.0
	var gap_y := 7.0
	var row_count := fish_catalog.size()
	var list_height: float = float(row_count) * card_height + maxf(0.0, float(row_count - 1)) * gap_y
	return Rect2(content_rect.position + Vector2(16.0, 82.0), Vector2(collection_card_width(size), list_height))


func _draw_collection(size: Vector2) -> void:
	if not draw_ui_texture("collection_book_generated", Rect2(Vector2.ZERO, size)) and not draw_ui_texture("collection_book_bg", Rect2(Vector2.ZERO, size)):
		draw_rect(Rect2(Vector2.ZERO, size), Color("#f7f3ea"))
	var content_rect := collection_content_rect(size)
	var list_rect := collection_list_rect(size)
	var page_left := content_rect.position.x + 16.0
	var usable_width := content_rect.size.x - 32.0
	var card_width := list_rect.size.x
	var card_height := 48.0
	var gap_y := 7.0
	draw_rect(content_rect, Color(1.0, 0.98, 0.90, 0.56), true)
	draw_rect(Rect2(content_rect.position, Vector2(4.0, content_rect.size.y)), Color("#4f8070"), true)
	draw_string(ThemeDB.fallback_font, Vector2(page_left, 112), fit_text_to_width(collection_header_title(), usable_width, 24), HORIZONTAL_ALIGNMENT_LEFT, usable_width, 24, Color("#172026"))
	draw_string(ThemeDB.fallback_font, Vector2(page_left, 138), fit_text_to_width(collection_header_subtitle(), usable_width, 13), HORIZONTAL_ALIGNMENT_LEFT, usable_width, 13, Color("#65727e"))
	var progress_rect := Rect2(Vector2(page_left, 154), Vector2(usable_width, 8))
	draw_rect(progress_rect, Color("#d9cda9"))
	draw_rect(Rect2(progress_rect.position, Vector2(progress_rect.size.x * collection_completion_ratio(), progress_rect.size.y)), Color("#4f8070"))
	for index in range(fish_catalog.size()):
		var fish: Dictionary = fish_catalog[index]
		var found := discovered.has(fish["name"])
		var x := list_rect.position.x
		var y := list_rect.position.y + index * (card_height + gap_y)
		var card_rect := Rect2(x, y, card_width, card_height)
		var card_key := "card_found" if found else "card_unknown"
		if not draw_collection_part(card_key, card_rect, Color(1, 1, 1, 0.94 if found else 0.42)) and not draw_ui_texture("panel_light", card_rect, Color(1, 1, 1, 0.88 if found else 0.46)):
			draw_rect(card_rect, Color("#edf8ef") if found else Color("#ede7dc"))
		var thumb_rect := Rect2(Vector2(x + 12, y + 10), Vector2(38, 28))
		draw_fish_thumbnail(fish, thumb_rect, found)
		if found:
			draw_collection_part("rarity_badge", Rect2(Vector2(x + card_width - 30, y + 14), Vector2(18, 18)), Color(1, 1, 1, 0.76))
		else:
			draw_collection_part("badge_unknown", Rect2(Vector2(x + card_width - 30, y + 14), Vector2(18, 18)), Color(1, 1, 1, 0.58))
		var text_x := x + 60.0
		draw_string(ThemeDB.fallback_font, Vector2(text_x, y + 20), fit_text_to_width(fish["name"] if found else "미발견", 112, 15), HORIZONTAL_ALIGNMENT_LEFT, 112, 15, Color("#172026"))
		var detail := "%s · %.1f-%.1fm" % [fish_habitat_summary(fish), float(fish.get("depth_min", 0.0)), float(fish.get("depth_max", 0.0))]
		if found:
			draw_string(ThemeDB.fallback_font, Vector2(text_x + 118, y + 20), fit_text_to_width(detail, 118, 12), HORIZONTAL_ALIGNMENT_LEFT, 118, 12, Color("#65727e"))
		draw_string(ThemeDB.fallback_font, Vector2(text_x, y + 38), fit_text_to_width(("%s · %s" % [rarity_label(String(fish["rarity"])), fish_bait_summary(fish)]) if found else "발견 후 단서 공개", card_width - 92, 10), HORIZONTAL_ALIGNMENT_LEFT, card_width - 92, 10, Color("#7b6752"))


func _draw_asset_review(size: Vector2) -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("#edf1ee"))
	draw_string(ThemeDB.fallback_font, Vector2(70, 106), "에셋 검수 / 실제 적용 위치 확인", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color("#172026"))
	draw_string(ThemeDB.fallback_font, Vector2(70, 132), "4번 화면은 생성 에셋을 게임 맥락별로 확인하는 내부 검수 화면입니다.", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color("#65727e"))
	var card_size := Vector2(246, 96)
	var start := Vector2(36, 144)
	var column_count := 5
	var keys := vertical_slice_asset_keys()
	for index in range(keys.size()):
		var key := String(keys[index])
		var col := index % column_count
		var row := int(index / column_count)
		var pos := start + Vector2(col * 264, row * 100)
		var rect := Rect2(pos, card_size)
		draw_rect(rect, Color("#fffaf0"))
		draw_rect(Rect2(rect.position, Vector2(5, rect.size.y)), Color("#1f8fb3"))
		var title_text := fit_text_to_width("%s · %s" % [asset_short_label(key), key], rect.size.x - 24, 12)
		draw_string(ThemeDB.fallback_font, pos + Vector2(12, 22), title_text, HORIZONTAL_ALIGNMENT_LEFT, rect.size.x - 24, 12, Color("#172026"))
		draw_string(ThemeDB.fallback_font, pos + Vector2(12, 38), fit_text_to_width(asset_context_label(key), rect.size.x - 24, 10), HORIZONTAL_ALIGNMENT_LEFT, rect.size.x - 24, 10, Color("#65727e"))
		var asset := asset_db.get_asset(key)
		if asset.is_empty() or asset.get("texture", null) == null:
			draw_string(ThemeDB.fallback_font, pos + Vector2(14, 90), "asset missing", HORIZONTAL_ALIGNMENT_LEFT, rect.size.x - 28, 13, Color("#df6b57"))
			continue
		var texture: Texture2D = asset["texture"]
		var cell_width: int = int(asset.get("cell_width", 32))
		var cell_height: int = int(asset.get("cell_height", 32))
		var frames: int = max(1, int(asset.get("frames", 1)))
		var columns: int = max(1, int(asset.get("columns", frames)))
		var rows: int = max(1, int(ceil(float(frames) / float(columns))))
		var preview_scale: float = min(1.1, min(52.0 / max(1.0, float(cell_width)), 36.0 / max(1.0, float(cell_height))))
		var preview_rect := Rect2(pos + Vector2(14, 50), Vector2(cell_width, cell_height) * preview_scale)
		draw_texture_rect_region(texture, preview_rect, Rect2(0, 0, cell_width, cell_height))
		var center := preview_rect.get_center()
		draw_line(Vector2(center.x, preview_rect.position.y), Vector2(center.x, preview_rect.end.y), Color(1, 1, 1, 0.38), 1)
		draw_line(Vector2(preview_rect.position.x, center.y), Vector2(preview_rect.end.x, center.y), Color(1, 1, 1, 0.38), 1)
		var sheet_width: int = cell_width * columns
		var sheet_height: int = cell_height * rows
		var sheet_scale: float = min(1.0, min(128.0 / max(1.0, float(sheet_width)), 34.0 / max(1.0, float(sheet_height))))
		var sheet_rect := Rect2(pos + Vector2(104, 50), Vector2(sheet_width, sheet_height) * sheet_scale)
		draw_texture_rect_region(texture, sheet_rect, Rect2(0, 0, sheet_width, sheet_height))
		draw_string(ThemeDB.fallback_font, pos + Vector2(104, 46), fit_text_to_width("%dx%d · %df · %dfps" % [cell_width, cell_height, frames, int(asset.get("fps", 0))], 132, 9), HORIZONTAL_ALIGNMENT_LEFT, 132, 9, Color("#172026"))
		draw_string(ThemeDB.fallback_font, pos + Vector2(104, 88), fit_text_to_width(asset_runtime_use_label(key), 132, 9), HORIZONTAL_ALIGNMENT_LEFT, 132, 9, Color("#172026"))
	var grid_rows := int(ceil(float(keys.size()) / float(column_count)))
	var modular_y := maxf(start.y + float(grid_rows) * 100.0 + 10.0, size.y - 104.0)
	draw_modular_fish_preview(Rect2(Vector2(36, modular_y), Vector2(minf(1296.0, size.x - 72.0), 92.0)))


func draw_modular_fish_preview(rect: Rect2) -> void:
	draw_rect(rect, Color("#fffaf0"))
	draw_rect(Rect2(rect.position, Vector2(5, rect.size.y)), Color("#7b4ab8"))
	draw_string(ThemeDB.fallback_font, rect.position + Vector2(16, 24), fit_text_to_width("교배 레이어 preview", 150.0, 15), HORIZONTAL_ALIGNMENT_LEFT, 150.0, 15, Color("#172026"))
	draw_string(ThemeDB.fallback_font, rect.position + Vector2(16, 46), fit_text_to_width(modular_breeding_review_text(), 154.0, 11), HORIZONTAL_ALIGNMENT_LEFT, 154.0, 11, Color("#65727e"))
	for index in range(MODULAR_BODY_GROUPS.size()):
		var group := String(MODULAR_BODY_GROUPS[index])
		var profile: Dictionary = modular_fish_renderer.get_profile(group)
		var preview_rect := Rect2(rect.position + Vector2(190 + index * 184, 30), Vector2(112, 54))
		draw_rect(preview_rect.grow(4), Color(0.08, 0.12, 0.13, 0.08))
		if profile.is_empty():
			draw_string(ThemeDB.fallback_font, preview_rect.position + Vector2(0, 24), "profile missing", HORIZONTAL_ALIGNMENT_LEFT, preview_rect.size.x, 11, Color("#df6b57"))
			continue
		var defaults: Dictionary = profile.get("gene_defaults", {})
		var fish = FishIndividualScript.create_default("preview_%s" % group, "preview", group, defaults)
		draw_modular_fish_layers(preview_rect, group, fish.genes)
		draw_string(ThemeDB.fallback_font, preview_rect.position + Vector2(0, -10), fit_text_to_width(group, preview_rect.size.x, 11), HORIZONTAL_ALIGNMENT_LEFT, preview_rect.size.x, 11, Color("#172026"))
		draw_string(ThemeDB.fallback_font, preview_rect.position + Vector2(0, 68), fit_text_to_width(modular_gene_short_text(fish.genes), 172, 10), HORIZONTAL_ALIGNMENT_LEFT, 172, 10, Color("#65727e"))
	var info := "레이어 조합: base + tint mask + pattern + tail + fin + shine"
	draw_string(ThemeDB.fallback_font, rect.position + Vector2(766, 52), fit_text_to_width(info, rect.size.x - 790, 13), HORIZONTAL_ALIGNMENT_LEFT, rect.size.x - 790, 13, Color("#172026"))
	draw_string(ThemeDB.fallback_font, rect.position + Vector2(766, 74), fit_text_to_width("체형별 profile을 같은 FishIndividual renderer로 검수", rect.size.x - 790, 12), HORIZONTAL_ALIGNMENT_LEFT, rect.size.x - 790, 12, Color("#65727e"))


func draw_modular_fish_layers(rect: Rect2, body_group: String, genes: Dictionary) -> void:
	var plan := modular_fish_renderer.layer_plan(body_group, genes)
	for layer in plan:
		var layer_key := String(layer.get("layer_key", ""))
		var texture: Texture2D = modular_fish_renderer.texture_for_layer(body_group, layer_key)
		if texture == null:
			continue
		var source_size := texture.get_size()
		var scale: float = min(rect.size.x / maxf(1.0, source_size.x), rect.size.y / maxf(1.0, source_size.y))
		var draw_size := source_size * scale
		var draw_rect := Rect2(rect.position + (rect.size - draw_size) * 0.5, draw_size)
		draw_texture_rect(texture, draw_rect, false, layer.get("modulate", Color.WHITE))


func modular_gene_short_text(genes: Dictionary) -> String:
	return "%s/%s/%s/%s" % [
		String(genes.get("body_color", "gold")),
		String(genes.get("pattern", "none")),
		String(genes.get("tail_type", "round")),
		String(genes.get("shine", "none")),
	]


func fit_text_to_width(text: String, max_width: float, font_size: int) -> String:
	if max_width <= 0.0:
		return ""
	if ThemeDB.fallback_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x <= max_width:
		return text
	var suffix := "..."
	var suffix_width := ThemeDB.fallback_font.get_string_size(suffix, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	if suffix_width >= max_width:
		return ""
	var kept := text
	while kept.length() > 0:
		kept = kept.substr(0, kept.length() - 1)
		var candidate := kept + suffix
		if ThemeDB.fallback_font.get_string_size(candidate, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x <= max_width:
			return candidate
	return suffix


func fit_two_line_text(first_line: String, second_line: String, max_width: float, font_size: int) -> String:
	return "%s\n%s" % [
		fit_text_to_width(first_line, max_width, font_size),
		fit_text_to_width(second_line, max_width, font_size),
	]


func text_fits_width(text: String, max_width: float, font_size: int) -> bool:
	if max_width <= 0.0:
		return text == ""
	return ThemeDB.fallback_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x <= max_width


func asset_runtime_use_label(key: String) -> String:
	match key:
		"fish_minnow_swim", "fish_sea_bream_swim", "fish_ayu_swim", "fish_catfish_swim", "fish_jellyfish_pulse", "fish_bass_swim", "fish_tuna_swim", "fish_golden_carp_swim", "fish_carp_swim":
			return "수족관 + 전투 가시권"
		"fish_minnow_turn", "fish_sea_bream_turn", "fish_ayu_turn", "fish_catfish_turn", "fish_jellyfish_turn", "fish_bass_turn", "fish_tuna_turn", "fish_golden_carp_turn", "fish_carp_turn":
			return "수족관 방향전환"
		"bobber_basic_bite":
			return "WAITING/HOOK 찌"
		"aquarium_plant_idle":
			return "수족관 바닥"
		"char_player_cast":
			return "AIMING/CASTING 컷인"
		_:
			return "미지정"


func fish_visibility() -> float:
	return FishingViewModelScript.new().fish_visibility(current_fishing)


func draw_depth_gauge(pos: Vector2, height: float) -> void:
	var bottom_depth: float = max(0.8, float(current_fishing["bottom_depth"]))
	var fish_depth: float = clampf(float(current_fishing["fish_depth"]) / bottom_depth, 0.0, 1.0)
	var bait_depth: float = clampf(float(current_fishing["bait_depth"]) / bottom_depth, 0.0, 1.0)
	draw_rect(Rect2(pos, Vector2(12, height)), Color(0.02, 0.08, 0.11, 0.42))
	draw_rect(Rect2(pos + Vector2(2, 2), Vector2(8, height - 4)), Color(0.18, 0.58, 0.72, 0.38))
	draw_circle(pos + Vector2(6, height * bait_depth), 5, Color("#fffaf0"))
	draw_circle(pos + Vector2(6, height * fish_depth), 6, Color("#f2a93b"))
	draw_string(ThemeDB.fallback_font, pos + Vector2(-78, -10), "수심 %.1f / %.1fm" % [float(current_fishing["fish_depth"]), bottom_depth], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("#fffaf0"))


func draw_drag_gauge(pos: Vector2) -> void:
	draw_string(ThemeDB.fallback_font, pos + Vector2(0, -8), "DRAG", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("#fffaf0"))
	for index in range(10):
		var filled := index < drag_level
		draw_rect(Rect2(pos + Vector2(index * 14, 6), Vector2(9, 24)), Color("#f2a93b") if filled else Color(1, 1, 1, 0.24))


func draw_reel_feedback(pos: Vector2, active: bool) -> void:
	if ui_texture("rod_parts_generated") != null:
		var reel_color := Color(1, 1, 1, 1.0) if active else Color(1, 1, 1, 0.72)
		draw_rod_part("reel_body", pos, Vector2(36, 36), 0.0, reel_color)
		var angle := session_seconds * (12.0 if active else 2.5)
		var handle_center := pos + Vector2(cos(angle), sin(angle)) * 15.0
		draw_rod_part("reel_handle", handle_center, Vector2(23, 23), angle, reel_color)
		return
	var radius := 20.0
	var reel_color := Color("#f2a93b") if active else Color(1, 1, 1, 0.58)
	draw_circle(pos, radius, Color(0.02, 0.08, 0.11, 0.45))
	draw_arc(pos, radius, 0, TAU, 32, reel_color, 3)
	var angle := session_seconds * (12.0 if active else 2.5)
	var handle := pos + Vector2(cos(angle), sin(angle)) * 15.0
	draw_line(pos, handle, reel_color, 3)
	draw_circle(handle, 4.0, reel_color)
	draw_string(ThemeDB.fallback_font, pos + Vector2(-18, 34), "REEL", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("#fffaf0"))


func _draw_fish(pos: Vector2, color: Color, size: float, direction: float) -> void:
	draw_filled_ellipse(pos, Vector2(size * 1.4, size * 0.65), color)
	var tail := PackedVector2Array([
		pos + Vector2(-size * 1.2 * direction, 0),
		pos + Vector2(-size * 2.0 * direction, -size * 0.7),
		pos + Vector2(-size * 2.0 * direction, size * 0.7),
	])
	draw_colored_polygon(tail, color)
	draw_circle(pos + Vector2(size * 0.75 * direction, -size * 0.12), max(2.0, size * 0.12), Color("#172026"))


func draw_filled_ellipse(center: Vector2, radii: Vector2, color: Color, points := 28) -> void:
	var verts := PackedVector2Array()
	for index in range(points):
		var angle := TAU * float(index) / float(points)
		verts.append(center + Vector2(cos(angle) * radii.x, sin(angle) * radii.y))
	draw_colored_polygon(verts, color)
