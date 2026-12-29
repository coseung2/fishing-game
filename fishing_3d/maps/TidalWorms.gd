extends Node3D
## 노을 갯골의 갯지렁이 캐기 화면과 자리. 규칙은 scripts/fishing/WormDig.gd가
## 정하고, 여기서는 지형 규칙으로 맵 전체에 자리를 찾고(TidalWorms.find_sites)
## 모델을 놓으며, Lake가 넘긴 E·왼쪽 버튼·마우스 내리기와 tick을 Session에
## 그대로 전한다. 호미는 기존 AnglerHands의 오른손에 쥐고, 맨손/손 클로즈업,
## 새 카메라 연출, 안내 문구는 두지 않는다.
##
## 모델은 assets/photoreal/tidal_worms/ 아래에 있다: hoe(호미), worm(청갯지렁이
## 전체·토막), box(경첩 미끼통), pit(캔 자국과 되메운 자리), marks(표면 흔적
## 12종), clods(뒤집힌 흙덩이).

const WormDig := preload("res://scripts/fishing/WormDig.gd")
const Shape := preload("res://maps/photoreal/TidalShape.gd")
const Baked := preload("res://maps/Baked.gd")
const AnglerHands := preload("res://assets/AnglerHands.gd")
const Hand := preload("res://assets/AnglerHand.gd")

const DIR := "res://assets/photoreal/tidal_worms/"
const HOE_SCENE := DIR + "hoe/TidalWormHoe.tscn"
const WORM_WHOLE := DIR + "worm/ragworm_whole.tscn"
const WORM_FRAGMENT := DIR + "worm/ragworm_fragment.tscn"
const BOX_SCENE := DIR + "box/BaitBox.tscn"
const PIT_OPEN := [DIR + "pit/cut_scoop.tscn", DIR + "pit/cut_slump.tscn"]
## 되메운 자리는 부스러진 흙 한 가지만 쓴다(이랑 진 fill_folds는 쓰지 않는다).
const PIT_FILL := [DIR + "pit/fill_crumb.tscn"]
const CLOD_SCENES := [DIR + "clods/01_heave.tscn", DIR + "clods/02_ragged.tscn", DIR + "clods/03_parting.tscn"]
const DRAGGED_FIELD := DIR + "clods/DraggedField.tscn"
const POOL_DELAY := 3.0
const POOL_FADE := 0.7
const GROUND_DIR := DIR + "ground/"
const GROUND_MUD_SHADER := GROUND_DIR + "WormGroundMud.gdshader"
const WET_STAIN_SHADER := GROUND_DIR + "WormWetStain.gdshader"
const PELLET_SHADER := GROUND_DIR + "WormPellet.gdshader"
const CONTACT_SHADER := GROUND_DIR + "WormContactShadow.gdshader"
const TRACE_SHADER := GROUND_DIR + "WormTrace.gdshader"
const MARKS := DIR + "marks/"
const WORM_TRACES := ["ragworm_cast_horse_shoe", "ragworm_cast_fan", "ragworm_cast_offset_grape"]
## 분변토 고리 지름 14~28 mm 안에 들어가는 중심 검은 구멍의 지름 비율(구멍 4~8 mm).
const TRACE_HOLE_RATIOS := [0.22, 0.33, 0.28]
const CRAB_MARKS := ["fiddler_chimney_crescent", "fiddler_chimney_crenel", "fiddler_chimney_collapsed",
	"marsh_crab_elliptic", "marsh_crab_swept", "marsh_crab_kidney"]
const SKIPPER_MARKS := ["mudskipper_pair_splayed", "mudskipper_pair_staggered", "mudskipper_pair_opposed"]

## 마우스 내리기 속도의 기준. 화면 높이 1080px를 1초에 내리는 속도를 1로 센다.
const MOUSE_REF_PX := 1080.0
## 자리 고르기: 고운 펄의 높이·경사·마른 정도·물길과의 거리.
const WALK_MARGIN := 1.5
const LAND_Z := 12.0
const SHORE_MIN := 2.2
const HEIGHT_RANGE := Vector2(0.085, 0.34)
const CUT_MAX := 0.003
const RILL_MAX := 0.0015
const DRY_MIN := 0.015
const MARSH_MAX := 0.10
const COLONY_GAP := 2.6
const DECOY_GAP := 0.9
const DECOY_FROM_COLONY := 0.85
## 고른 자리의 평평함(모형 외곽 표면이 그려진 지면에서 벗어나지 않는 범위, m).
const TRACE_SPAN := 0.004
const DECOY_SPAN := 0.006
const PIT_SPAN := 0.005
const CLOD_SPAN := 0.012
## 그려진 근접 지면(TidalMud 근접 메시)과 스캔 지형 메시 높이 허용.
const GROUND_MATCH := 0.0082
const TRACE_MATCH := 0.0075
const DECOY_MATCH := 0.0082
const PIT_RADIUS := 0.28
const TRACE_RADIUS := 0.045
## 스캔 지형 메시(400칸, 0.6 m)의 격자.
const SCAN_CELLS := 400
const SCAN_STEP := 0.6
const SCAN_HALF := 120.0
## 네트 줄이 선 띠(그 줄의 z 중심에서 이만큼 안은 피한다).
const NET_ROWS := [-20.0, -32.5, -45.0, -57.5]
const NET_ROW_HALF := 2.0
## 띠를 피하는 것은 물가에서 이만큼 떨어진 곳만(줄은 물가에서 7 m 밖부터 선다).
const NET_SHORE := 5.5
## 미끼통 자리: 갑문 앞 작업대 위, 시작 자리 오른쪽.
const BOX_AT := Vector3(1.18, 1.1, 18.35)
const BOX_YAW := -0.55
## 호미 손 자세: 기존 Tackle의 로드 홈 자세와 같다.
const ROD_HOME := Vector3(0.275, -0.295, -0.42)
const HOME_TURN := Vector3(0.18, 0.096, 0.0)
## 호미 자세(눈 공간): 들었을 때, 찌르는 중 가장 깊은 곳, 흙을 보며 당기기.
const RAISED_POS := ROD_HOME + Vector3(0.0, 0.055, -0.02)
const RAISED_RX := 0.66
const DIG_DEEP_POS := ROD_HOME + Vector3(0.0, -0.20, -0.22)
const DIG_DEEP_RX := -1.10
const WATCH_POS := ROD_HOME + Vector3(0.0, 0.02, -0.06)
const WATCH_RX := 0.42
const FILL_POS := ROD_HOME + Vector3(0.0, -0.04, -0.10)
const FILL_RX := 0.22
## 흔적·헛자리를 읽히게 하는 젖은 펄 표식.
## 무리 얼룩은 화면의 펄을 덮지 않고 0.45~0.60배로 곱해 어둡게 하며, 가장자리는
## 3~8cm에 걸쳐 고르지 않게 스며든다. 게·짱뚱어 표식은 각 모양을 유지한다.
const COLONY_DARK := Vector2(0.45, 0.60)
const COLONY_TINT := Vector3(1.0, 0.97, 0.92)
const COLONY_EDGE_CM := Vector2(3.0, 8.0)
const COLONY_FEATHER := 0.16
const COLONY_RADIUS := Vector2(0.34, 0.45)
const COLONY_BOUNDARY := Vector2(0.90, 1.10)
## 파낸 속펄 하나의 색(흙덩이보다 조금 밝고 갈색 기가 덜한 어두운 회갈색).
const TURNED_MUD := Vector3(0.027, 0.025, 0.023)
const CRAB_MUD := Vector3(0.034, 0.031, 0.028)
const CRAB_ROUGH := 0.50
const CRAB_PELLET_MUD := Vector3(0.058, 0.050, 0.041)
const CRAB_PELLET_ROUGH := 0.50
const CRAB_FAN_RADIUS := Vector2(0.08, 0.15)
const CRAB_FAN_SPAN_DEG := 112.0
const CRAB_PELLETS := Vector2i(24, 32)
const SKIPPER_MUD := Vector3(0.038, 0.038, 0.037)
const SKIPPER_ROUGH := 0.30
## 뒤집힌 흙덩이는 바닥이 넓고 수평인 모형을 땅 기울기에 맞춰 얕게만 묻는다.
## 깊이는 모형 메시의 바닥 꼭짓점에서 잰다.
const CLOD_SINK := 0.0035
## Dots's R2 fill keeps its full 3.99 cm heap and hoe folds; the shader blends its
## outer 9.5 cm back into the surrounding scan skin.
const FILL_HEIGHT_SCALE := 1.15
## Soil shaders sharing TidalMud's mud_albedo/mud_normal scan skin and sky-fill
## emission (no dedicated fill lamp).
const SOIL_MATS := [DIR + "pit/cut_scoop.tres", DIR + "pit/cut_slump.tres",
	DIR + "pit/fill_crumb.tres", DIR + "pit/fill_folds.tres", DIR + "clods/MudFinish.tres"]
## 호미를 들면 0.35초 동안 눈높이를 0.80 m로 낮춘다.
const WORK_EYE := 0.80
const WORK_EYE_TIME := 0.35
const WALK_EYE := 1.59
## 실행 중 height()/그 높이를 만드는 Shape.height 호출 표:
##   _site_dry()                         offers·key_spec·interact·tick 활성 자리
##                                       확인 때마다 자리당 1회 world.height(자리 xz)
##   find_sites / _fit_plane / _clod_xfs 맵 준비 때만   visual_ground·scanned_drawn_height
##   _build_views                       맵 준비 때만   _worm_slot·_fragment_pose·
##                                                     _colony_patch_arrays·_crab_ground_arrays·
##                                                     _skipper_ground_arrays·_shadow_mesh의 visual_ground
##   tick / _refresh_site / _refresh_worms / _show_fragment / _make_clods 실행 중 호출 없음
##     (지렁이 자리·토막 자리·흙덩이 그림자 메시를 view에 캐시해 둔다)
## 실행 중의 height 호출은 가까운 자리나 활성 자리의 수면 높이 확인뿐이다.

static var _sites_cache: Array = []
static var _sites_map_id := 0
static var _sites_ready := false
static var _shape_ready := false
static var _hgrid := PackedFloat32Array()
## Soil shaders read sky_fill / night_wet / mud_albedo / mud_normal straight from
## TidalMud so their emission uses the same line-754 formula as the ground.
var _soil_skin_key := ""
## Strong refs to the shared soil materials: their scan/palette/emission values
## must survive until the first pit/clod instance loads the same cached resource.
var _soil_mats: Array = []
static var _clod_verts_cache := {}
static var _trace_mesh_cache := {}
static var _trace_mats: Array = []
static var _worm_metrics_cache := {}
static var _pit_metrics_cache := {}
## 당기는 동안 몸길이의 최대 늘어남(부피를 지키려 폭은 그만큼 줄인다).
const PULL_MAX_STRETCH := 1.35
const PULL_REST_EXPOSE := 0.58
const PULL_START_EXPOSE := 0.60
const PULL_END_EXPOSE := 0.32
const WORM_PINCH_CENTRE := AnglerHands.FIST
## Left-hand pinch solved on AnglerHand's skeleton: index and thumb tips sit
## 11 mm apart across a point, so a 10 mm worm lies between the two pads.
## Hand-space point midway between the pad tips, in metres.
const LEFT_PINCH_MID := Vector3(0.0491, 0.0153, -0.1166)
const LEFT_PINCH_INDEX_TIP := Vector3(0.0483, 0.0134, -0.1114)
const LEFT_PINCH_THUMB_TIP := Vector3(0.0499, 0.0171, -0.1218)
const LEFT_PINCH_BENDS := [
	["Index_Metacarpal", -0.1356, -0.1339],
	["Index_Proximal", 0.4936, 0.0],
	["Index_Intermediate", 0.6988, 0.0],
	["Index_Distal", 0.4764, 0.0],
	["Thumb_Metacarpal", -0.1038, -0.6574],
	["Thumb_Proximal", 0.2566, 0.0],
	["Thumb_Distal", 0.2852, 0.0],
]
## Loose S hang on a steady pull: lateral amplitude as a fraction of the
## exposed length (about 7% more arc), zero for the fast/snap pull.
const PULL_SLACK_PART := 0.06

var game
var world
var session: WormDig.Session
var colonies: Array = []
var decoys: Array = []
var sites: Array = []
var _by_key: Dictionary = {}
var _views: Dictionary = {}
var _ground_root: Node3D
var _box: Node3D
var _hand_rig: Node3D
var _hand_hands: Node3D
var _hoe: Node3D
var _hand_real_hidden := false
var _down_px := 0.0
var _speed := 0.0
var _last_msec := -1
var _shown_day := -1
var _last_event := ""
var _rig_phase := ""
var _fragments_seen: Array = []
var _mat_colony: ShaderMaterial
var _mat_crab: ShaderMaterial
var _mat_skipper: ShaderMaterial
var _mat_pellet: ShaderMaterial
var _mat_shadow: ShaderMaterial


static func models_ready() -> bool:
	for path: String in [HOE_SCENE, WORM_WHOLE, WORM_FRAGMENT, BOX_SCENE]:
		if not ResourceLoader.exists(path, "PackedScene"):
			return false
	for path: String in PIT_OPEN + PIT_FILL + CLOD_SCENES:
		if not ResourceLoader.exists(path, "PackedScene"):
			return false
	for name: String in WORM_TRACES + CRAB_MARKS + SKIPPER_MARKS:
		if not ResourceLoader.exists(MARKS + name + ".tscn", "PackedScene"):
			return false
	return true


static func _ensure_shape_data() -> void:
	if _shape_ready and Shape.runs != null and Shape.rills != null:
		return
	var parts: Dictionary = Baked.read("tidal_flat")
	if Shape.runs == null:
		if parts.has("runnels_0"):
			Shape.lay(parts["runnels_0"])
		else:
			Shape.lay(Shape.work_out(true))
	if Shape.rills == null:
		if parts.has("rills_0"):
			Shape.lay_rills(parts["rills_0"])
		else:
			Shape.lay_rills(Shape.rills_made())
	_shape_ready = true


static func _lumps(x: float, z: float) -> float:
	return (Shape.n(x * 0.55 + 21.0, z * 0.55 + 3.0) - 0.5) * 0.032 \
		+ (Shape.n(x * 1.27 + 5.0, z * 1.27 + 62.0) - 0.5) * 0.024


## TidalMud의 가장 가까운 지면 메시가 그리는 높이: 같은 모양 함수에 넓은 혹을
## 더한 것. 자리는 말라 있고 물길이 없어 자갈·홈·물 고임 항은 0이다.
static func visual_ground(x: float, z: float) -> float:
	return Shape.height(x, z) + _lumps(x, z)


## TidalFlat.drawn_height가 스캔 지형 메시(scanned=true)에서 읽는 높이.
## 같은 Shape.height 격자(0.6 m)를 같은 두 삼각형 나눔으로 선형 보간한다.
## 격자 높이는 한 번씩만 계산해 둔다.
static func _grid_h(i: int, j: int) -> float:
	var row := SCAN_CELLS + 1
	if _hgrid.is_empty():
		_hgrid.resize(row * row)
		_hgrid.fill(NAN)
	var k := j * row + i
	var v := _hgrid[k]
	if is_nan(v):
		v = Shape.height(float(i) * SCAN_STEP - SCAN_HALF, float(j) * SCAN_STEP - SCAN_HALF)
		_hgrid[k] = v
	return v


static func scanned_drawn_height(x: float, z: float) -> float:
	var fx := clampf((x + SCAN_HALF) / SCAN_STEP, 0.0, float(SCAN_CELLS) - 0.001)
	var fz := clampf((z + SCAN_HALF) / SCAN_STEP, 0.0, float(SCAN_CELLS) - 0.001)
	var i := int(fx)
	var j := int(fz)
	var u := fx - float(i)
	var w := fz - float(j)
	var a := _grid_h(i, j)
	var b := _grid_h(i + 1, j)
	var c := _grid_h(i, j + 1)
	var d := _grid_h(i + 1, j + 1)
	if u >= w:
		return a + u * (b - a) + w * (d - b)
	return a + w * (c - a) + u * (d - c)


static func _rill_depth(x: float, z: float) -> float:
	if Shape.rills == null:
		return 0.0
	var uv := (Vector2(x, z) - Shape.RILL_AT) / Shape.RILL_SPAN
	if uv.x < 0.0 or uv.y < 0.0 or uv.x > 1.0 or uv.y > 1.0:
		return 0.0
	var w := Shape.rills.get_width()
	var h := Shape.rills.get_height()
	var col := Shape.rills.get_pixel(clampi(int(uv.x * float(w)), 0, w - 1), clampi(int(uv.y * float(h)), 0, h - 1))
	return col.r * 0.20


static func _dry_margin(x: float, z: float) -> float:
	if Shape.pool_field.is_empty() or Shape.ground_field.is_empty():
		return 1.0
	if x < Shape.RILL_AT.x or x >= Shape.RILL_AT.x + Shape.RILL_SPAN.x \
			or z < Shape.RILL_AT.y or z >= Shape.RILL_AT.y + Shape.RILL_SPAN.y:
		return 1.0
	var i := clampi(int((x - Shape.RILL_AT.x) / 0.10), 0, 1039)
	var j := clampi(int((z - Shape.RILL_AT.y) / 0.10), 0, 779)
	var k := j * 1040 + i
	return Shape.ground_field[k] - Shape.pool_field[k]


static func _in_hull(x: float, z: float, margin := 1.3) -> bool:
	for k in Shape.BERTHS.size():
		var b: Array = Shape.BERTHS[k]
		var at := Shape.berth(k)
		var way := Vector2(-sin(b[4]), -cos(b[4]))
		var off := Vector2(x - at.x, z - at.y)
		if absf(off.dot(way)) < float(b[5]) * 0.62 + margin and absf(off.cross(way)) < float(b[6]) * 0.5 + margin:
			return true
	return false


## 지형 규칙: 고운 펄이고, 돌살 둘레·나무길·배·물길(간조에도 젖는 곳)과
## 산책 범위 밖을 피한다. 카메라 자리나 손으로 찍은 좌표를 쓰지 않는다.
static func ground_ok(map: Node3D, x: float, z: float) -> bool:
	if not is_finite(x) or not is_finite(z):
		return false
	var walk := float(map.get("walk_radius")) if map.get("walk_radius") != null else 60.0
	if x * x + z * z > pow(walk - WALK_MARGIN, 2.0):
		return false
	if z > LAND_Z:
		return false
	# Concrete apron and its landing, the plank walk, the grounded hulls.
	if absf(x) < 9.2 and z > 13.0:
		return false
	if z > -36.0 and z < 20.0 and absf(x - (24.0 + z * 0.12)) <= 2.2:
		return false
	if _in_hull(x, z, 1.5):
		return false
	# 돌살의 지지 펄까지 피한다. 얼룩 끝도 지지 펄 밖에 둔다.
	if Vector2(x, z).distance_to(Shape.WEIR_AT) < Shape.WEIR_SPILL_OUT + WormDig.CLUSTER_RADIUS.y:
		return false
	# Stake and net rows leave the rows' band free (away from the creek bank,
	# where the rows begin).
	if Shape.shore(x, z) > NET_SHORE:
		for z0: float in NET_ROWS:
			if absf(z - z0) < NET_ROW_HALF:
				return false
	if Shape.shore(x, z) < SHORE_MIN:
		return false
	if Shape.cut(x, z) > CUT_MAX:
		return false
	if _rill_depth(x, z) > RILL_MAX:
		return false
	if _dry_margin(x, z) < DRY_MIN:
		return false
	if Shape.marsh(x, z) > MARSH_MAX:
		return false
	var h := Shape.height(x, z)
	return h >= HEIGHT_RANGE.x and h <= HEIGHT_RANGE.y


static func _ground_point_ok(x: float, z: float) -> bool:
	if Shape.cut(x, z) > CUT_MAX or _rill_depth(x, z) > RILL_MAX or _dry_margin(x, z) < DRY_MIN:
		return false
	var h := Shape.height(x, z)
	return h >= HEIGHT_RANGE.x and h <= HEIGHT_RANGE.y


## The near drawn ground at a point, or NAN when the point is off the fine
## mud rules (runnel, rill, pool, out of the firm height band).
static func _visual_at(x: float, z: float) -> float:
	if Shape.cut(x, z) > CUT_MAX or _rill_depth(x, z) > RILL_MAX or _dry_margin(x, z) < DRY_MIN:
		return NAN
	var h := Shape.height(x, z)
	if h < HEIGHT_RANGE.x or h > HEIGHT_RANGE.y:
		return NAN
	return h + _lumps(x, z)


## 이 점 둘레 반지름 안의 그려진 지면(TidalMud 근접 지면)에 평면을 맞춘다.
## span이 허용을 넘거나 많이 기울면 거절한다.
static func fit_plane(map: Node3D, x: float, z: float, radius: float, yaw: float, span_limit: float, match_limit := GROUND_MATCH) -> Dictionary:
	var pts: Array[Vector3] = []
	for p: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1),
			Vector2(0.7, 0.7), Vector2(-0.7, 0.7), Vector2(0.7, -0.7), Vector2(-0.7, -0.7)]:
		var px: float = x + p.x * radius
		var pz: float = z + p.y * radius
		var vg := _visual_at(px, pz)
		if is_nan(vg):
			return {"ok": false, "span": 99.0}
		pts.append(Vector3(p.x * radius, vg, p.y * radius))
	var n := pts.size()
	var mean := 0.0
	for p: Vector3 in pts:
		mean += p.y
	mean /= float(n)
	var sx := 0.0
	var sz := 0.0
	var xx := 0.0
	var zz := 0.0
	for p: Vector3 in pts:
		sx += p.x * (p.y - mean)
		sz += p.z * (p.y - mean)
		xx += p.x * p.x
		zz += p.z * p.z
	if xx <= 0.0 or zz <= 0.0:
		return {"ok": false, "span": 99.0}
	sx /= xx
	sz /= zz
	var hi := -INF
	var lo := INF
	for p: Vector3 in pts:
		var res := p.y - (mean + sx * p.x + sz * p.z)
		hi = maxf(hi, res)
		lo = minf(lo, res)
	var span := hi - lo
	var normal := Vector3(-sx, 1.0, -sz).normalized()
	if span > span_limit or normal.y < cos(deg_to_rad(10.0)):
		return {"ok": false, "span": span, "normal": normal}
	# The placed plane must sit within match_limit of the near drawn mud AND
	# the 0.6 m scanned terrain mesh at every sample (small models cover less
	# than this footprint, so their edges stay inside it).
	if maxf(hi, -lo) > match_limit:
		return {"ok": false, "span": span, "normal": normal}
	for p: Vector3 in pts:
		var py := mean + sx * p.x + sz * p.z
		if absf(py - scanned_drawn_height(x + p.x, z + p.z)) > match_limit:
			return {"ok": false, "span": span, "normal": normal}
	var x_axis := Vector3(cos(yaw), 0.0, -sin(yaw))
	x_axis = (x_axis - normal * x_axis.dot(normal)).normalized()
	var z_axis := x_axis.cross(normal).normalized()
	return {"ok": true, "span": span, "normal": normal,
		"xf": Transform3D(Basis(x_axis, normal, z_axis), Vector3(x, mean, z))}


static func _site_key(kind: String, x: float, z: float) -> String:
	return "%s:%d:%d" % [kind, roundi(x * 100.0), roundi(z * 100.0)]


static func _colony_fit(map: Node3D, x: float, z: float, radius: float, span_limit: float, yaw: float, match_limit := GROUND_MATCH) -> Dictionary:
	if not ground_ok(map, x, z):
		return {"ok": false}
	if absf(visual_ground(x, z) - scanned_drawn_height(x, z)) > match_limit:
		return {"ok": false}
	return fit_plane(map, x, z, radius, yaw, span_limit, match_limit)


static func _trace_list(map: Node3D, cx: float, cz: float, radius: float, count: int, rng: RandomNumberGenerator) -> Array:
	var out: Array = []
	var base_r := clampf(radius, COLONY_RADIUS.x, COLONY_RADIUS.y)
	# Each 14-28 mm cast ring with its 4-8 mm dark hole stays inside the stain.
	var inside := maxf(0.055, base_r * 0.72)
	for tries in 420:
		if out.size() >= count:
			break
		var a := rng.randf() * TAU
		var r := sqrt(rng.randf()) * inside
		var x := cx + cos(a) * r
		var z := cz + sin(a) * r
		var too_close := false
		for t: Dictionary in out:
			var p: Vector2 = t.pos
			if p.distance_to(Vector2(x, z)) < 0.034:
				too_close = true
				break
		if too_close:
			continue
		var yaw := rng.randf() * TAU
		var fit := fit_plane(map, x, z, 0.014, yaw, TRACE_SPAN, TRACE_SPAN)
		if not bool(fit.get("ok", false)):
			continue
		var style := out.size() % WORM_TRACES.size()
		# Fecal/cast ring 14-28 mm across with a 4-8 mm dark centre hole;
		# each style has its own hole/ring proportion, sizes and rims vary.
		var ratio: float = TRACE_HOLE_RATIOS[style]
		var diameter := rng.randf_range(0.014, 0.028)
		diameter = clampf(diameter, maxf(0.014, 0.004 / ratio), minf(0.028, 0.008 / ratio))
		var tilt := rng.randf_range(0.0, 18.0)
		if rng.randf() < 0.18:
			tilt = 0.0
		var roll := rng.randf() * TAU
		out.append({"pos": Vector2(x, z), "xf": fit.xf, "variant": style,
			"yaw": yaw, "size": diameter, "hole_ratio": ratio, "hole": diameter * ratio,
			"tilt_deg": tilt, "roll": roll})
	return out


## The shore and spawn are on the land side (+Z), and worm colonies lie at
## z <= LAND_Z, so a player walking onto the flat approaches from +Z toward -Z.
## At yaw 0 the pit's gentle open face looks back toward that land-side
## approach (+Z) and the steep cut face away. Turn it 25-46 degrees, with the
## side chosen by a hash of the site key, so the cut ridge and sides do not
## read as a symmetrical face. The yaw depends only on the site, never on a
## capture or camera direction; the clods use the same face yaw.
const PIT_TURN_MIN_DEG := 25.0
const PIT_TURN_MAX_DEG := 46.0

static func _pit_yaw(key: String) -> float:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(WormDig.stable_hash("pit-turn|" + key)) & 0x7fffffff
	var turn := rng.randf_range(PIT_TURN_MIN_DEG, PIT_TURN_MAX_DEG)
	if rng.randf() < 0.5:
		turn = -turn
	return deg_to_rad(turn)

## 맵 전체의 지렁이 무리와 헛자리(게·짱뚱어 구멍). 같은 맵이면 늘 같다.
## 원소: {key, kind, pos(Vector2), xf, radius, traces[...]} / {key, kind, pos, xf, variant, mark}
## The search takes six seconds and always ends the same: the place keeps what
## it found, so that find_sites() for it only hands that out.
static func prime(map: Node3D) -> void:
	_sites_cache = map.keep("worm_sites", find_sites.bind(map))
	_sites_map_id = map.get_instance_id()
	_sites_ready = true
	_warm(map)


## What setup() would otherwise load and work out on the screen's own thread as
## the finished place is put up: done here, while the place is being built.
static func _warm(map: Node3D) -> void:
	if not models_ready():
		return
	# Held by the place, so attaching finds them loaded.
	var paths: Array = [BOX_SCENE, WORM_WHOLE, WORM_FRAGMENT, WET_STAIN_SHADER,
		GROUND_MUD_SHADER, PELLET_SHADER, CONTACT_SHADER, TRACE_SHADER]
	paths.append_array(PIT_OPEN + PIT_FILL + SOIL_MATS)
	for mark: String in WORM_TRACES + CRAB_MARKS + SKIPPER_MARKS:
		paths.append(MARKS + mark + ".tscn")
	var held: Array = []
	for path: String in paths:
		if ResourceLoader.exists(path):
			held.append(load(path))
	map.set_meta(&"worm_assets", held)
	# Read off the models, so kept: bake the place again if they change.
	var read := func() -> Array: return [_worm_metrics(WORM_WHOLE), _worm_metrics(WORM_FRAGMENT), _pit_metrics()]
	var sizes: Array = map.keep("worm_sizes", read)
	_worm_metrics_cache[WORM_WHOLE] = sizes[0]
	_worm_metrics_cache[WORM_FRAGMENT] = sizes[1]
	_pit_metrics_cache = sizes[2]
	for style in WORM_TRACES.size():
		_trace_mesh(style)
	map.set_meta(&"worm_ground", map.keep("worm_ground", _all_ground.bind(_sites_cache)))


## {site key: the surface arrays of the ground under it}.
static func _all_ground(list: Array) -> Dictionary:
	var out := {}
	for one: Dictionary in list:
		out[str(one.key)] = _ground_arrays(one, str(one.key))
	return out


static func _ground_arrays(site: Dictionary, key: String) -> Dictionary:
	match str(site.kind):
		"worm":
			return {"patch": _colony_patch_arrays(site, key)}
		"crab":
			return _crab_ground_arrays(site, key)
		"skipper":
			return _skipper_ground_arrays(site, key)
	return {}


static func _arrays_of(verts: PackedVector3Array, normals: PackedVector3Array,
		colors: PackedColorArray, indices: PackedInt32Array) -> Array:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	if not colors.is_empty():
		arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	return arrays


static func _surface(arrays: Array) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func find_sites(map: Node3D) -> Array:
	var mid := map.get_instance_id()
	if _sites_ready and _sites_map_id == mid:
		return _sites_cache.duplicate(true)
	_ensure_shape_data()
	var out: Array = []
	var rng := RandomNumberGenerator.new()
	rng.seed = WormDig.PLACE_SEED
	var walk := float(map.get("walk_radius")) if map.get("walk_radius") != null else 60.0
	var bound := minf(walk - WALK_MARGIN, 58.0)
	# 지렁이 무리: 지형 격자 위의 후보를 고정 시드로 섞어 고른다. 한 번에
	# 한 점만 찍지 않고 맵 전체를 균등하게 훑어, 그려진 두 지면이 모두
	# ±1 cm 안에 드는 평평한 고운 펄을 찾는다.
	var colonies: Array = []
	var scan_rng := RandomNumberGenerator.new()
	scan_rng.seed = WormDig.PLACE_SEED + 101
	var cands: Array[Vector2] = []
	const STEP := 0.6
	var nx := int(floor(2.0 * bound / STEP))
	var nz := int(floor((bound + LAND_Z) / STEP))
	for iz in nz + 1:
		var z := -bound + iz * STEP
		for ix in nx + 1:
			var x := -bound + ix * STEP
			if x * x + z * z > bound * bound:
				continue
			if z > LAND_Z - 0.5:
				continue
			if ground_ok(map, x, z):
				cands.append(Vector2(x, z))
	for i in range(cands.size() - 1, 0, -1):
		var j := scan_rng.randi_range(0, i)
		var tmp := cands[i]
		cands[i] = cands[j]
		cands[j] = tmp
	for p: Vector2 in cands:
		if colonies.size() >= WormDig.WANT_COLONIES:
			break
		var x := p.x
		var z := p.y
		var clear := true
		for c: Dictionary in colonies:
			if (c.pos as Vector2).distance_to(p) < COLONY_GAP:
				clear = false
				break
		if not clear:
			continue
		var yaw := rng.randf() * TAU
		# The pit's own footprint (about 28 cm radius) must sit on both the near
		# mud mesh and the 0.6 m scanned terrain mesh.
		var fit := _colony_fit(map, x, z, PIT_RADIUS, PIT_SPAN, yaw, GROUND_MATCH)
		if not bool(fit.get("ok", false)):
			continue
		var radius := rng.randf_range(WormDig.CLUSTER_RADIUS.x, WormDig.CLUSTER_RADIUS.y)
		var count := rng.randi_range(WormDig.TRACES.x, WormDig.TRACES.y)
		var traces := _trace_list(map, x, z, radius, count, rng)
		if traces.size() < count:
			continue
		# R2 pit: open face back toward the land-side approach (+Z), turned a
		# key-hashed 25-46 degrees so the cut ridge and sides read as asymmetric.
		var key := _site_key("worm", x, z)
		var pit_yaw := _pit_yaw(key)
		var pit_fit := _colony_fit(map, x, z, PIT_RADIUS, PIT_SPAN, pit_yaw, GROUND_MATCH)
		var clod_list := _clod_xfs(map, x, z, key)
		var one := {"key": key, "kind": "worm", "pos": Vector2(x, z), "xf": fit.xf,
			"pit_xf": pit_fit.xf if bool(pit_fit.get("ok", false)) else fit.xf,
			"radius": radius, "traces": traces, "yaw": yaw,
			"clods": clod_list, "drag_field": _drag_field_xf(map, x, z, key, clod_list)}
		colonies.append(one)
		out.append(one)
	# 헛자리: 게 구멍(짝수 비율)과 짱뚱어 구멍, 모두 지렁이 무리의 두 배쯤.
	var want_decoys := int(round(float(colonies.size()) * WormDig.DECOY_RATIO))
	var want_crab := int(round(float(want_decoys) * 2.0 / 3.0))
	var want_skipper := want_decoys - want_crab
	var decoys: Array = []
	var got := {"crab": 0, "skipper": 0}
	var dtries := 0
	while decoys.size() < want_decoys and dtries < 80000:
		dtries += 1
		var kind := "crab" if got.crab < want_crab else "skipper"
		if got[kind] >= (want_crab if kind == "crab" else want_skipper):
			continue
		var a := rng.randf() * TAU
		var r := sqrt(rng.randf()) * bound
		var x := cos(a) * r
		var z := clampf(sin(a) * r, -bound, LAND_Z - 0.5)
		if x * x + z * z > bound * bound:
			continue
		var fp := 0.035 if kind == "crab" else 0.20
		if not ground_ok(map, x, z):
			continue
		var ok := true
		for c: Dictionary in colonies:
			if (c.pos as Vector2).distance_to(Vector2(x, z)) < DECOY_FROM_COLONY:
				ok = false
				break
		if not ok:
			continue
		for d: Dictionary in decoys:
			if (d.pos as Vector2).distance_to(Vector2(x, z)) < DECOY_GAP:
				ok = false
				break
		if not ok:
			continue
		var yaw := rng.randf() * TAU
		var fit := fit_plane(map, x, z, fp, yaw, DECOY_SPAN, DECOY_MATCH)
		if not bool(fit.get("ok", false)):
			continue
		# The dug pit uses the same larger footprint as a worm colony.
		var pit_fit := _colony_fit(map, x, z, PIT_RADIUS, PIT_SPAN, yaw, GROUND_MATCH)
		if not bool(pit_fit.get("ok", false)):
			continue
		var key := _site_key(kind, x, z)
		var variant := 0
		var mark := ""
		if kind == "crab":
			variant = got.crab % CRAB_MARKS.size()
			mark = CRAB_MARKS[variant]
		else:
			variant = got.skipper % SKIPPER_MARKS.size()
			mark = SKIPPER_MARKS[variant]
		var one := {"key": key, "kind": kind, "pos": Vector2(x, z), "xf": fit.xf,
			"pit_xf": pit_fit.xf, "variant": variant, "mark": mark, "yaw": yaw}
		decoys.append(one)
		out.append(one)
		got[kind] += 1
	_sites_cache = out
	_sites_map_id = mid
	_sites_ready = true
	return out.duplicate(true)


## 흙덩이 모형의 꼭짓점(장면 루트 기준). 바닥은 원점 근처의 평평한 면이므로
## 네 모서리와 최저 높이를 메시에서 읽어 땅 기울기에만 맞춘다.
static func _clod_vertices(scene_path: String) -> PackedVector3Array:
	if _clod_verts_cache.has(scene_path):
		return _clod_verts_cache[scene_path]
	var out := PackedVector3Array()
	if ResourceLoader.exists(scene_path, "PackedScene"):
		var packed := load(scene_path) as PackedScene
		var root := packed.instantiate() as Node3D if packed != null else null
		if root != null:
			for m: Node in root.find_children("*", "MeshInstance3D", true, false):
				var mi := m as MeshInstance3D
				if mi == null or mi.mesh == null:
					continue
				var xf := Transform3D.IDENTITY
				var n: Node = mi
				while n != null and n != root:
					if n is Node3D:
						xf = (n as Node3D).transform * xf
					n = n.get_parent()
				for s in mi.mesh.get_surface_count():
					var arr := mi.mesh.surface_get_arrays(s)
					var vv: Variant = arr[Mesh.ARRAY_VERTEX]
					if vv is PackedVector3Array:
						for v: Vector3 in (vv as PackedVector3Array):
							out.append(xf * v)
			root.free()
	_clod_verts_cache[scene_path] = out
	return out


## 지렁이 모형의 실제 치수와 중심선을 메시에서 읽는다. R2는 COLOR.r(0 머리,
## 1 꼬리)로 같은 호길이 구간을 칠하므로, 그 구간별 꼭짓점 평균으로 65점
## 중심선을 복원한다. 다른 모형이 와도 코드에 길이를 박지 않는다.
static func _worm_metrics(scene_path: String) -> Dictionary:
	if _worm_metrics_cache.has(scene_path):
		return _worm_metrics_cache[scene_path]
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var best_n := -1
	if ResourceLoader.exists(scene_path, "PackedScene"):
		var packed := load(scene_path) as PackedScene
		var scene := packed.instantiate() as Node3D if packed != null else null
		if scene != null:
			for node: Node in scene.find_children("*", "MeshInstance3D", true, false):
				var mi := node as MeshInstance3D
				if mi == null or mi.mesh == null:
					continue
				var xf := Transform3D.IDENTITY
				var n: Node = mi
				while n != null and n != scene:
					if n is Node3D:
						xf = (n as Node3D).transform * xf
					n = n.get_parent()
				for s in mi.mesh.get_surface_count():
					var arr := mi.mesh.surface_get_arrays(s)
					var vv: Variant = arr[Mesh.ARRAY_VERTEX]
					if not (vv is PackedVector3Array):
						continue
					var cvv: Variant = arr[Mesh.ARRAY_COLOR]
					var has_col: bool = cvv is PackedColorArray and (cvv as PackedColorArray).size() == (vv as PackedVector3Array).size()
					if (vv as PackedVector3Array).size() > best_n:
						best_n = (vv as PackedVector3Array).size()
						verts = PackedVector3Array()
						cols = PackedColorArray()
						for i in (vv as PackedVector3Array).size():
							verts.append(xf * (vv as PackedVector3Array)[i])
							if has_col:
								cols.append((cvv as PackedColorArray)[i])
			scene.free()
	var out := {"length": 0.1, "dx": 0.1, "span": 0.1, "radius": 0.004,
		"head": Vector3.ZERO, "tail": Vector3(0.1, 0, 0),
		"centerline": PackedVector3Array(), "min": Vector3.ZERO, "max": Vector3.ZERO}
	if verts.is_empty():
		_worm_metrics_cache[scene_path] = out
		return out
	var lo := Vector3(INF, INF, INF)
	var hi := Vector3(-INF, -INF, -INF)
	for v: Vector3 in verts:
		lo = lo.min(v)
		hi = hi.max(v)
	var samples: Array = []
	var sums: Array = []
	for k in 65:
		samples.append(null)
		sums.append([Vector3.ZERO, 0])
	var has_body: bool = cols.size() == verts.size()
	if has_body:
		for i in verts.size():
			var u := clampf(cols[i].r, 0.0, 1.0)
			var k := clampi(roundi(u * 64.0), 0, 64)
			sums[k][0] += verts[i]
			sums[k][1] += 1
		for k in 65:
			if int(sums[k][1]) > 0:
				samples[k] = (sums[k][0] as Vector3) / float(sums[k][1])
	else:
		# Fallback for a mesh without body paint: 65 even slices along its long axis.
		var length_axis := 0
		if hi.y - lo.y > hi.x - lo.x and hi.y - lo.y >= hi.z - lo.z:
			length_axis = 1
		elif hi.z - lo.z > hi.x - lo.x:
			length_axis = 2
		for k in 65:
			var target := lerpf(lo[length_axis], hi[length_axis], float(k) / 64.0)
			var acc := Vector3.ZERO
			var cnt := 0
			for v: Vector3 in verts:
				if absf(v[length_axis] - target) <= maxf((hi[length_axis] - lo[length_axis]) / 64.0, 0.001):
					acc += v
					cnt += 1
			if cnt > 0:
				samples[k] = acc / float(cnt)
	var first := -1
	var last := -1
	for k in 65:
		if samples[k] != null:
			if first < 0:
				first = k
			last = k
	if first < 0:
		_worm_metrics_cache[scene_path] = out
		return out
	for k in range(first, last + 1):
		if samples[k] != null:
			continue
		var a := k - 1
		while a >= 0 and samples[a] == null:
			a -= 1
		var b := k + 1
		while b < 65 and samples[b] == null:
			b += 1
		if a < 0:
			samples[k] = samples[b]
		elif b >= 65:
			samples[k] = samples[a]
		else:
			var t := float(k - a) / float(b - a)
			samples[k] = (samples[a] as Vector3).lerp(samples[b] as Vector3, t)
	for k in 65:
		if samples[k] == null:
			samples[k] = samples[first] if k < first else samples[last]
	var line := PackedVector3Array()
	var length := 0.0
	for k in 65:
		var p: Vector3 = samples[k]
		if k > 0:
			length += p.distance_to(samples[k - 1])
		line.append(p)
	var span: Vector3 = (samples[64] as Vector3) - (samples[0] as Vector3)
	var thick := minf(hi.y - lo.y, hi.z - lo.z)
	var radius := clampf(thick * 0.32, 0.0015, 0.006)
	# Lateral extent around the centreline, so a wider future model gets a wider pinch.
	var radial_max := 0.0
	var radial_sum := 0.0
	for v: Vector3 in verts:
		var near := line[0]
		var best := INF
		for i in range(0, 65, 4):
			var d := v.distance_squared_to(line[i])
			if d < best:
				best = d
				near = line[i]
		var r := (v - near).length()
		radial_sum += r
		radial_max = maxf(radial_max, r)
	var mean_r := radial_sum / float(verts.size())
	radius = clampf(maxf(radius, mean_r * 0.45), 0.0015, 0.008)
	out = {"length": length, "dx": maxf(span.x, 0.001), "span": span.length(), "radius": radius,
		"head": line[0], "tail": line[64], "centerline": line, "min": lo, "max": hi,
		"radial_max": radial_max}
	_worm_metrics_cache[scene_path] = out
	return out


## 구덩이 모형의 실제 바깥 크기(대각 포함)와 가장자리 안쪽 반지름을 읽는다.
static func _pit_metrics() -> Dictionary:
	if not _pit_metrics_cache.is_empty():
		return _pit_metrics_cache
	var ex := 0.0
	var ez := 0.0
	var max_r := 0.0
	var min_y := 0.0
	for scene_path: String in PIT_OPEN:
		if not ResourceLoader.exists(scene_path, "PackedScene"):
			continue
		var packed := load(scene_path) as PackedScene
		var scene := packed.instantiate() as Node3D if packed != null else null
		if scene == null:
			continue
		for node: Node in scene.find_children("*", "MeshInstance3D", true, false):
			var mi := node as MeshInstance3D
			if mi == null or mi.mesh == null:
				continue
			for s in mi.mesh.get_surface_count():
				var arr := mi.mesh.surface_get_arrays(s)
				var vv: Variant = arr[Mesh.ARRAY_VERTEX]
				if not (vv is PackedVector3Array):
					continue
				for v: Vector3 in (vv as PackedVector3Array):
					ex = maxf(ex, absf(v.x))
					ez = maxf(ez, absf(v.z))
					max_r = maxf(max_r, Vector2(v.x, v.z).length())
					min_y = minf(min_y, v.y)
		scene.free()
	var rim := maxf(minf(ex, ez) * 0.72, 0.12)
	if max_r <= 0.0:
		max_r = rim * 1.35
	_pit_metrics_cache = {"rim": rim, "max_radius": max_r, "depth": absf(min_y)}
	return _pit_metrics_cache


## 바닥 네 모서리(메시 바닥 근처의 x/z 경계)와 최저 높이.
static func _clod_bottom(verts: PackedVector3Array) -> Dictionary:
	if verts.is_empty():
		return {"corners": [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO], "min_y": 0.0}
	var min_y := INF
	var max_y := -INF
	var min_x := INF
	var max_x := -INF
	var min_z := INF
	var max_z := -INF
	for v: Vector3 in verts:
		min_y = minf(min_y, v.y)
		max_y = maxf(max_y, v.y)
		min_x = minf(min_x, v.x)
		max_x = maxf(max_x, v.x)
		min_z = minf(min_z, v.z)
		max_z = maxf(max_z, v.z)
	var band := maxf(0.002, (max_y - min_y) * 0.14)
	var bx0 := INF
	var bx1 := -INF
	var bz0 := INF
	var bz1 := -INF
	for v: Vector3 in verts:
		if v.y <= min_y + band:
			bx0 = minf(bx0, v.x)
			bx1 = maxf(bx1, v.x)
			bz0 = minf(bz0, v.z)
			bz1 = maxf(bz1, v.z)
	if not is_finite(bx0):
		bx0 = min_x
		bx1 = max_x
		bz0 = min_z
		bz1 = max_z
	return {"min_y": min_y, "max_y": max_y, "min_x": min_x, "max_x": max_x,
		"min_z": min_z, "max_z": max_z,
		"corners": [Vector3(bx0, min_y, bz0), Vector3(bx1, min_y, bz0),
			Vector3(bx1, min_y, bz1), Vector3(bx0, min_y, bz1)],
		"center": Vector3((bx0 + bx1) * 0.5, min_y, (bz0 + bz1) * 0.5)}


## 구덩이 옆에 놓을 흙덩이 두 개의 자세. 평평한 자리가 없으면 뺀다.
## 새 흙덩이는 원점이 바닥 한가운데이고 바닥이 수평이므로, 땅 기울기와
## 세로축 돌림만 맞추고 네 모서리가 땅에 닿도록 얕게 묻는다.
static func _clod_xfs(map: Node3D, x: float, z: float, key: String) -> Array:
	var out: Array = []
	var h := WormDig.stable_hash("clod|" + key)
	var pit := _pit_metrics()
	var rim := float(pit.get("rim", 0.18))
	# One clod sits at the side rim, the second a hand-span (15-30 cm) away at a
	# clearly different angle; neither caps the centre of the hole.
	var face := PI * 0.5 - _pit_yaw(key)
	var side_sign := 1.0 if (h % 2) == 0 else -1.0
	var side_base := face + side_sign * (PI * 0.5 + 0.18)
	var prev_r := 0.0
	var prev_a := side_base
	for k in 2:
		var scene_path: String = CLOD_SCENES[(h + k) % CLOD_SCENES.size()]
		var foot := _clod_bottom(_clod_vertices(scene_path))
		var cr := maxf(float(foot.max_x) - float(foot.min_x), float(foot.max_z) - float(foot.min_z)) * 0.5
		var edge_r := rim * 0.86 + cr * 0.55
		for attempt in 6:
			var a := side_base + 0.10 * float(attempt) * side_sign
			var rr := edge_r + 0.018 * float(attempt)
			if k == 1:
				a = prev_a + side_sign * (0.96 + 0.055 * float(attempt))
				rr = edge_r + 0.17 + 0.022 * float(attempt)
			var px := x + cos(a) * rr
			var pz := z + sin(a) * rr
			if not ground_ok(map, px, pz):
				continue
			# +Z is the hoe-cut face: turn it toward the pit centre, with a little
			# hand-set variation between the two clods.
			var yaw := atan2(x - px, z - pz) + (0.14 if k == 0 else -0.14)
			var fit := fit_plane(map, px, pz, 0.15, yaw, CLOD_SPAN, 0.012)
			if bool(fit.get("ok", false)):
				var ground_xf: Transform3D = fit.xf
				var basis := ground_xf.basis.orthonormalized()
				var origin := ground_xf.origin
				var lift := 0.0
				for c: Vector3 in (foot.corners as Array):
					var v: Vector3 = c - (foot.center as Vector3)
					var wp: Vector3 = origin + basis * v
					lift = maxf(lift, wp.y - visual_ground(wp.x, wp.z))
				origin.y -= lift + CLOD_SINK
				var sunk := Transform3D(basis, origin)
				out.append({"xf": sunk, "ground_xf": ground_xf, "scene": scene_path,
					"sink": CLOD_SINK, "scale_y": 1.0, "tilt_deg": 0.0,
					"corners": foot.corners, "center": foot.center,
					"azimuth": a, "radial": rr})
				prev_r = rr
				prev_a = a
				break
	return out


## 파낸 구덩이와 흙덩이 사이에 한 번만 놓는 끌린 자국·부스러기. 본체와
## 별도로 지면 기울기에 맞춰 얕게(1 mm 안팎) 놓는다.
static func _drag_field_xf(map: Node3D, x: float, z: float, key: String, clods: Array) -> Dictionary:
	if clods.is_empty():
		return {}
	var first: Dictionary = clods[0]
	var gxf: Transform3D = first.get("ground_xf", first.xf)
	var dir := Vector2(gxf.origin.x - x, gxf.origin.z - z)
	if dir.length() < 0.01:
		dir = Vector2(1.0, 0.0)
	dir = dir.normalized()
	var pit := _pit_metrics()
	var base := Vector2(x, z) + dir * (float(pit.rim) * 0.82 + 0.055)
	var yaw := atan2(dir.x, dir.y)
	for attempt in 4:
		var r := 0.12 - 0.02 * float(attempt)
		var at := base + dir * 0.025 * float(attempt)
		if not ground_ok(map, at.x, at.y):
			continue
		var fit := fit_plane(map, at.x, at.y, r, yaw, 0.012, 0.012)
		if bool(fit.get("ok", false)):
			var xf: Transform3D = fit.xf
			xf.origin.y += 0.001
			return {"scene": DRAGGED_FIELD, "xf": xf, "yaw": yaw, "dir": dir}
	return {}


# --- 흙 표식과 한 부모 -------------------------------------------------------------

func _sync_ground_height() -> void:
	if world == null or not world.has_method("tide_rise_now"):
		return
	# Site transforms and the apron box are authored at the low-water datum.
	# Reading a baseline at arrival would leave them floating at mid/high tide.
	var rise := float(world.tide_rise_now())
	_ground_root.position.y = -rise
	if _box != null:
		_box.position.y = BOX_AT.y - rise


func _shader_mat(path: String, params: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(path) as Shader
	for k: String in params:
		m.set_shader_parameter(k, params[k])
	return m


func _ground_material(kind: String) -> ShaderMaterial:
	match kind:
		"colony":
			if _mat_colony == null:
				_mat_colony = _shader_mat(WET_STAIN_SHADER, {"dark_min": COLONY_DARK.x,
					"dark_max": COLONY_DARK.y, "dark_tint": COLONY_TINT,
					"mottle": 0.85, "edge_break": 0.62, "alpha_base": 0.98})
				_mat_colony.render_priority = -10
			return _mat_colony
		"crab":
			if _mat_crab == null:
				_mat_crab = _shader_mat(GROUND_MUD_SHADER, {"mud_linear": CRAB_MUD,
					"roughness_base": CRAB_ROUGH, "mottle": 0.80, "grain": 0.85,
					"alpha_base": 0.74, "wet_sheen": 0.10, "edge_break": 0.55})
				_mat_crab.render_priority = -10
			return _mat_crab
		"skipper":
			if _mat_skipper == null:
				_mat_skipper = _shader_mat(GROUND_MUD_SHADER, {"mud_linear": SKIPPER_MUD,
					"roughness_base": SKIPPER_ROUGH, "mottle": 0.10, "grain": 0.10,
					"alpha_base": 0.72, "wet_sheen": 0.12, "edge_break": 0.45})
				_mat_skipper.render_priority = -10
			return _mat_skipper
		"pellet":
			if _mat_pellet == null:
				_mat_pellet = _shader_mat(PELLET_SHADER, {"mud_linear": CRAB_PELLET_MUD,
					"roughness": CRAB_PELLET_ROUGH, "wet_sheen": 0.10})
			return _mat_pellet
		"shadow":
			if _mat_shadow == null:
				_mat_shadow = _shader_mat(CONTACT_SHADER, {"strength": 0.55})
			return _mat_shadow
	return null


static func _mesh_of(verts: PackedVector3Array, normals: PackedVector3Array,
		colors: PackedColorArray, indices: PackedInt32Array) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _mesh_instance(nm: String, mesh: Mesh, mat: Material, shadows := false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = nm
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows \
		else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 34.0
	mi.visibility_range_end_margin = 4.0
	return mi


static func _colony_patch_arrays(site: Dictionary, key: String) -> Array:
	var center: Vector2 = site.pos
	var rng := RandomNumberGenerator.new()
	rng.seed = int(WormDig.stable_hash("blotch|" + key)) & 0x7fffffff
	var base_r := clampf(float(site.radius), COLONY_RADIUS.x, COLONY_RADIUS.y)
	var ph0 := rng.randf() * TAU
	var ph1 := rng.randf() * TAU
	var ph2 := rng.randf() * TAU
	var segs := 48
	var ss: Array[float] = [0.0, 0.32, 0.56, 0.74, 0.86, 0.92, 0.97, 1.0]
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	var cy := visual_ground(center.x, center.y) + 0.00025
	verts.append(Vector3(center.x, cy, center.y))
	norms.append(Vector3.UP)
	cols.append(Color(1, 1, 1, 1))
	for j in range(1, ss.size()):
		var s: float = ss[j]
		var alpha := clampf((1.0 - s) / COLONY_FEATHER, 0.0, 1.0)
		for i in segs:
			var a := TAU * float(i) / float(segs)
			var bnd := 1.0 + 0.10 * sin(2.0 * a + ph0) + 0.08 * sin(3.0 * a + ph1) \
				+ 0.055 * sin(5.0 * a + ph2) + 0.035 * sin(8.0 * a + ph0 * 1.7) \
				+ 0.022 * sin(13.0 * a + ph1 * 2.3)
			bnd = clampf(bnd, COLONY_BOUNDARY.x, COLONY_BOUNDARY.y)
			var rr := base_r * s * bnd
			var x := center.x + cos(a) * rr
			var z := center.y + sin(a) * rr
			verts.append(Vector3(x, visual_ground(x, z) + 0.00025, z))
			norms.append(Vector3.UP)
			cols.append(Color(1, 1, 1, alpha))
	for i in segs:
		var nxt := (i + 1) % segs
		idx.append(0)
		idx.append(1 + i)
		idx.append(1 + nxt)
	for j in range(1, ss.size() - 1):
		var a0 := 1 + (j - 1) * segs
		var a1 := 1 + j * segs
		for i in segs:
			var nxt := (i + 1) % segs
			idx.append(a0 + i)
			idx.append(a1 + i)
			idx.append(a1 + nxt)
			idx.append(a0 + i)
			idx.append(a1 + nxt)
			idx.append(a0 + nxt)
	return _arrays_of(verts, norms, cols, idx)


static func _append_pellet(v: PackedVector3Array, n: PackedVector3Array, idx: PackedInt32Array,
		c: Vector3, rad: Vector3, yaw: float) -> void:
	var rot := Basis(Vector3.UP, yaw)
	var segs := 6
	var lats: Array[float] = [-0.42 * PI, 0.0, 0.42 * PI]
	var top := v.size()
	v.append(c + rot * Vector3(0.0, rad.y, 0.0))
	n.append((rot * Vector3(0.0, 1.0, 0.0)).normalized())
	var rows: Array[int] = []
	for lat: float in lats:
		rows.append(v.size())
		for j in segs:
			var lon := TAU * float(j) / float(segs)
			var d := Vector3(cos(lat) * cos(lon), sin(lat), cos(lat) * sin(lon))
			v.append(c + rot * Vector3(d.x * rad.x, d.y * rad.y, d.z * rad.z))
			n.append((rot * Vector3(d.x / rad.x, d.y / rad.y, d.z / rad.z)).normalized())
	var bottom := v.size()
	v.append(c + rot * Vector3(0.0, -rad.y, 0.0))
	n.append((rot * Vector3(0.0, -1.0, 0.0)).normalized())
	for j in segs:
		var jn := (j + 1) % segs
		idx.append(top)
		idx.append(rows[0] + j)
		idx.append(rows[0] + jn)
	for r in range(lats.size() - 1):
		var a0: int = rows[r]
		var a1: int = rows[r + 1]
		for j in segs:
			var jn := (j + 1) % segs
			idx.append(a0 + j)
			idx.append(a1 + j)
			idx.append(a1 + jn)
			idx.append(a0 + j)
			idx.append(a1 + jn)
			idx.append(a0 + jn)
	for j in segs:
		var jn := (j + 1) % segs
		idx.append(bottom)
		idx.append(rows[lats.size() - 1] + jn)
		idx.append(rows[lats.size() - 1] + j)


static func _crab_ground_arrays(site: Dictionary, key: String) -> Dictionary:
	var center: Vector2 = site.pos
	var rng := RandomNumberGenerator.new()
	rng.seed = int(WormDig.stable_hash("crabground|" + key)) & 0x7fffffff
	var dir := rng.randf() * TAU
	var half := deg_to_rad(CRAB_FAN_SPAN_DEG) * 0.5
	var av := 10
	var rv := 4
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	for j in range(rv + 1):
		var s := float(j) / float(rv)
		var rad := lerpf(0.070, 0.158, s)
		for i in range(av + 1):
			var t := float(i) / float(av)
			var a := dir + (t - 0.5) * 2.0 * half
			var x := center.x + cos(a) * rad
			var z := center.y + sin(a) * rad
			var edge := smoothstep(0.0, 0.16, t) * smoothstep(0.0, 0.16, 1.0 - t)
			var ralpha := smoothstep(0.0, 0.18, s) * (1.0 - smoothstep(0.78, 1.0, s))
			verts.append(Vector3(x, visual_ground(x, z) + 0.00025, z))
			norms.append(Vector3.UP)
			cols.append(Color(1, 1, 1, minf(edge, ralpha)))
	for j in rv:
		for i in av:
			var a0 := j * (av + 1) + i
			var a1 := (j + 1) * (av + 1) + i
			idx.append(a0)
			idx.append(a1)
			idx.append(a1 + 1)
			idx.append(a0)
			idx.append(a1 + 1)
			idx.append(a0 + 1)
	var smear := _arrays_of(verts, norms, cols, idx)
	var pv := PackedVector3Array()
	var pn := PackedVector3Array()
	var pi := PackedInt32Array()
	var count := rng.randi_range(CRAB_PELLETS.x, CRAB_PELLETS.y)
	var min_r := 99.0
	var max_r := 0.0
	var min_a := 99.0
	var max_a := -99.0
	for k in count:
		var t := (float(k) + 0.5) / float(count) + rng.randf_range(-0.28, 0.28) / float(count)
		t = clampf(t, 0.01, 0.99)
		var a := dir + (t - 0.5) * 2.0 * half * 0.90
		var rr := lerpf(CRAB_FAN_RADIUS.x, CRAB_FAN_RADIUS.y, 0.04 + 0.92 * rng.randf())
		var x := center.x + cos(a) * rr
		var z := center.y + sin(a) * rr
		var gy := visual_ground(x, z)
		var rad_x := rng.randf_range(0.0055, 0.0095)
		var rad_z := rad_x * rng.randf_range(0.82, 1.18)
		var rad_y := rad_x * rng.randf_range(0.55, 0.78)
		_append_pellet(pv, pn, pi, Vector3(x, gy + rad_y * 0.45, z),
			Vector3(rad_x, rad_y, rad_z), a + rng.randf_range(-0.65, 0.65))
		min_r = minf(min_r, rr)
		max_r = maxf(max_r, rr)
		min_a = minf(min_a, a)
		max_a = maxf(max_a, a)
	return {"smear": smear, "pellets": _arrays_of(pv, pn, PackedColorArray(), pi), "count": count,
		"min_r": min_r, "max_r": max_r, "span_deg": rad_to_deg(max_a - min_a)}


static func _skipper_ground_arrays(site: Dictionary, key: String) -> Dictionary:
	var center: Vector2 = site.pos
	var xf: Transform3D = site.xf
	var ax := Vector2(xf.basis.x.x, xf.basis.x.z).normalized()
	var az := Vector2(xf.basis.z.x, xf.basis.z.z).normalized()
	var rx := 0.255
	var rz := 0.135
	match str(site.get("mark", "")):
		"mudskipper_pair_staggered":
			rx = 0.285
			rz = 0.160
		"mudskipper_pair_opposed":
			rx = 0.320
			rz = 0.190
	var segs := 36
	var ss: Array[float] = [0.0, 0.45, 0.68, 0.82, 0.90, 0.98, 1.12]
	var als: Array[float] = [0.16, 0.20, 0.48, 0.80, 0.90, 0.60, 0.0]
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	verts.append(Vector3(center.x, visual_ground(center.x, center.y) + 0.00025, center.y))
	norms.append(Vector3.UP)
	cols.append(Color(1, 1, 1, als[0]))
	for j in range(1, ss.size()):
		var s: float = ss[j]
		var bump := 0.0042 * exp(-pow((s - 0.88) / 0.14, 2.0)) * (1.0 - smoothstep(1.0, 1.12, s))
		var lift := 0.00025 + bump
		var alpha: float = als[j]
		for i in segs:
			var a := TAU * float(i) / float(segs)
			var lx := cos(a) * rx * s
			var lz := sin(a) * rz * s
			var x := center.x + ax.x * lx + az.x * lz
			var z := center.y + ax.y * lx + az.y * lz
			verts.append(Vector3(x, visual_ground(x, z) + lift, z))
			norms.append(Vector3.UP)
			cols.append(Color(1, 1, 1, alpha))
	for i in segs:
		var nxt := (i + 1) % segs
		idx.append(0)
		idx.append(1 + i)
		idx.append(1 + nxt)
	for j in range(1, ss.size() - 1):
		var a0 := 1 + (j - 1) * segs
		var a1 := 1 + j * segs
		for i in segs:
			var nxt := (i + 1) % segs
			idx.append(a0 + i)
			idx.append(a1 + i)
			idx.append(a1 + nxt)
			idx.append(a0 + i)
			idx.append(a1 + nxt)
			idx.append(a0 + nxt)
	return {"mesh": _arrays_of(verts, norms, cols, idx), "outer_radius": maxf(rx, rz) * 1.12}


func _shadow_mesh(ground_xf: Transform3D) -> ArrayMesh:
	var c: Vector3 = ground_xf.origin
	var ax := Vector2(ground_xf.basis.x.x, ground_xf.basis.x.z).normalized()
	var az := Vector2(ground_xf.basis.z.x, ground_xf.basis.z.z).normalized()
	var rx := 0.175
	var rz := 0.125
	var segs := 20
	var ss: Array[float] = [0.0, 0.55, 1.0]
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	verts.append(Vector3(c.x, visual_ground(c.x, c.z) + 0.0003, c.z))
	norms.append(Vector3.UP)
	cols.append(Color(1, 1, 1, 1))
	for j in range(1, ss.size()):
		var s: float = ss[j]
		var alpha := 1.0 - smoothstep(0.0, 1.0, s)
		for i in segs:
			var a := TAU * float(i) / float(segs)
			var lx := cos(a) * rx * s
			var lz := sin(a) * rz * s
			var x := c.x + ax.x * lx + az.x * lz
			var z := c.z + ax.y * lx + az.y * lz
			verts.append(Vector3(x, visual_ground(x, z) + 0.0003, z))
			norms.append(Vector3.UP)
			cols.append(Color(1, 1, 1, alpha))
	for i in segs:
		var nxt := (i + 1) % segs
		idx.append(0)
		idx.append(1 + i)
		idx.append(1 + nxt)
	for j in range(1, ss.size() - 1):
		var a0 := 1 + (j - 1) * segs
		var a1 := 1 + j * segs
		for i in segs:
			var nxt := (i + 1) % segs
			idx.append(a0 + i)
			idx.append(a1 + i)
			idx.append(a1 + nxt)
			idx.append(a0 + i)
			idx.append(a1 + nxt)
			idx.append(a0 + nxt)
	return _mesh_of(verts, norms, cols, idx)


func _make_ground_feature(view: Dictionary, site: Dictionary, key: String) -> void:
	var node := Node3D.new()
	node.name = "Ground_" + key.replace(":", "_")
	node.set_meta("worm_role", "ground")
	node.set_meta("worm_site", key)
	var meta := {}
	var all: Dictionary = world.get_meta(&"worm_ground", {}) if world != null else {}
	var d: Dictionary = all.get(key, {})
	if d.is_empty():
		d = _ground_arrays(site, key)
	match str(site.kind):
		"worm":
			var mi := _mesh_instance("ColonyBlotch", _surface(d.patch),
				_ground_material("colony"))
			node.add_child(mi)
			meta = {"kind": "colony_blotch", "dark_min": COLONY_DARK.x, "dark_max": COLONY_DARK.y,
				"dark_tint": COLONY_TINT, "edge_bleed_cm": COLONY_EDGE_CM, "multiply_under": true}
		"crab":
			var smear := _mesh_instance("CrabFanSmear", _surface(d.smear), _ground_material("crab"))
			node.add_child(smear)
			var pellets := _mesh_instance("CrabFanPellets", _surface(d.pellets), _ground_material("pellet"), true)
			node.add_child(pellets)
			meta = {"kind": "crab_fan", "mud_linear": CRAB_MUD, "roughness": CRAB_ROUGH,
				"pellet_count": int(d.count), "radius_min": float(d.min_r), "radius_max": float(d.max_r),
				"fan_span_deg": float(d.span_deg)}
		"skipper":
			var pad := _mesh_instance("SkipperPressedRim", _surface(d.mesh), _ground_material("skipper"))
			node.add_child(pad)
			meta = {"kind": "skipper_ring", "mud_linear": SKIPPER_MUD, "roughness": SKIPPER_ROUGH,
				"smooth_roughness": SKIPPER_ROUGH, "pellet_count": 0,
				"outer_radius": float(d.outer_radius)}
	node.set_meta("worm_ground", meta)
	_ground_root.add_child(node)
	view["ground"] = node


static func _worm_slot(site: Dictionary, i: int) -> Dictionary:
	var met := _worm_metrics(WORM_WHOLE)
	var pit := _pit_metrics()
	var length := maxf(float(met.get("dx", 0.1)), 0.02)
	var key_s := str(site.get("key", ""))
	var h := WormDig.stable_hash("wormslot|%s|%d" % [key_s, i])
	var rng := RandomNumberGenerator.new()
	rng.seed = h & 0x7fffffff
	var yaw := rng.randf() * TAU
	var dir := Vector2(cos(yaw), sin(yaw))
	var center: Vector2 = site.pos
	var gy := visual_ground(center.x, center.y)
	var exposure := PULL_REST_EXPOSE
	var line: PackedVector3Array = met.get("centerline", PackedVector3Array())
	var start_local := Vector3(length * exposure, 0.0, 0.0)
	if line.size() == 65:
		var f := exposure * 64.0
		var k := clampi(int(floor(f)), 0, 63)
		start_local = line[k].lerp(line[k + 1], f - float(k))
	# The visible tail starts well inside the rim and runs as a chord; the buried
	# front stays hidden by the shader. Even the chord's farthest end stays under
	# rim*0.90 so no resting tail reads as lying on the ground outside the hole.
	var vis_len := maxf(length - float(start_local.x), 0.02)
	var rim := float(pit.rim)
	var ang := rng.randf() * TAU
	var radial := Vector2(cos(ang), sin(ang))
	var tangent := Vector2(-radial.y, radial.x)
	var start_w2 := center + radial * rim * 0.44
	var tail_w2 := start_w2 + tangent * vis_len
	if tail_w2.distance_to(center) > rim * 0.90:
		tangent = -tangent
		tail_w2 = start_w2 + tangent * vis_len
	var head2 := start_w2 - tangent * float(start_local.x)
	var mesh_yaw := atan2(-tangent.y, tangent.x)
	# The R2 pit carrier renders on a 9.2 mm lifted depth plane; keep the visible
	# tail clear of that plane (the hidden front half sits in the wall).
	var head_y := visual_ground(head2.x, head2.y) + 0.023
	var start_w := Vector3(start_w2.x, head_y, start_w2.y)
	var shadow_y := visual_ground(start_w.x, start_w.z) + 0.0185
	var shadow_pos := Vector3(start_w.x, shadow_y, start_w.z)
	var radius := maxf(float(met.get("radius", 0.004)), 0.002)
	return {"pos": Vector3(head2.x, head_y, head2.y), "yaw": mesh_yaw,
		"center": Vector3(center.x, gy, center.y), "expose": exposure,
		"length": length, "shadow_pos": shadow_pos, "shadow_size": Vector2(vis_len * 0.62, radius * 2.8),
		"shadow_yaw": mesh_yaw, "tail_world": Vector3(tail_w2.x, head_y, tail_w2.y),
		"start_world": start_w}


static func _fragment_pose(site: Dictionary) -> Dictionary:
	var met := _worm_metrics(WORM_FRAGMENT)
	var center: Vector2 = site.pos
	var gy := visual_ground(center.x, center.y)
	return {"pos": Vector3(center.x, gy, center.y), "yaw": 0.0, "length": float(met.get("dx", 0.044))}


# --- 호수에 붙일 때 ---------------------------------------------------------------

func setup(owner_game, owner_world, owner_session) -> void:
	game = owner_game
	world = owner_world
	session = owner_session
	name = "TidalWorms"
	position = Vector3.ZERO
	# This late child follows the tide through its ground root and apron box.
	set_meta("tide_stays", true)
	sites = find_sites(world)
	colonies = []
	decoys = []
	_by_key = {}
	_views = {}
	for one: Dictionary in sites:
		_by_key[one.key] = one
		if one.kind == "worm":
			colonies.append(one)
		else:
			decoys.append(one)
	_ground_root = Node3D.new()
	_ground_root.name = "GroundRoot"
	add_child(_ground_root)
	_build_views()
	_place_box()
	_sync_ground_height()
	_sync_soil_skin()
	_shown_day = -1


static func _soil_vec3(v: Variant, fallback: Vector3) -> Vector3:
	if v is Color:
		var c := v as Color
		return Vector3(c.r, c.g, c.b)
	if v is Vector3:
		return v as Vector3
	return fallback


## TidalMud owns the scan and the sky fill. Copy its exact mud_albedo/mud_normal,
## palette and sky_fill/night_wet to every turned-soil material; each soil shader
## runs TidalMud's line-754 emission itself, so there is no separate fill light.
func _sync_soil_skin() -> void:
	var mud = world.get("_mud") if world != null else null
	var sm: ShaderMaterial = mud as ShaderMaterial if mud is ShaderMaterial else null
	var fill := Vector3.ZERO
	var night := 0.0
	var albedo: Texture2D = null
	var normal: Texture2D = null
	var wv := Vector3(0.315, 0.305, 0.290)
	var dv := Vector3(0.575, 0.555, 0.520)
	var dvv := Vector3(0.400, 0.345, 0.245)
	if sm != null:
		fill = _soil_vec3(sm.get_shader_parameter("sky_fill"), Vector3.ZERO)
		if sm.get_shader_parameter("night_wet") != null:
			night = float(sm.get_shader_parameter("night_wet"))
		albedo = sm.get_shader_parameter("mud_albedo") as Texture2D
		normal = sm.get_shader_parameter("mud_normal") as Texture2D
		wv = _soil_vec3(sm.get_shader_parameter("wet_mud"), wv)
		dv = _soil_vec3(sm.get_shader_parameter("dry_mud"), dv)
		dvv = _soil_vec3(sm.get_shader_parameter("diatoms"), dvv)
	# Headless/plain builds have no scanned TidalMud material; use the same
	# brown_mud_02 scan TidalMud.dress assigns so materials stay complete.
	if albedo == null:
		albedo = load("res://assets/photoreal/brown_mud_02_diff.webp") as Texture2D
	if normal == null:
		normal = load("res://assets/photoreal/brown_mud_02_nor.webp") as Texture2D
	var key := "%s|%.4f|%s|%s" % [str(fill), night, str(sm != null), str(albedo)]
	if key == _soil_skin_key:
		return
	_soil_skin_key = key
	var wet := Color(wv.x, wv.y, wv.z)
	var dry := Color(dv.x, dv.y, dv.z)
	var dia := Color(dvv.x, dvv.y, dvv.z)
	for path: String in SOIL_MATS:
		if not ResourceLoader.exists(path):
			continue
		var mat := load(path) as ShaderMaterial
		if mat == null:
			continue
		if _soil_mats.find(mat) < 0:
			_soil_mats.append(mat)
	for mat: ShaderMaterial in _soil_mats:
		mat.set_shader_parameter("mud_albedo", albedo)
		mat.set_shader_parameter("mud_normal", normal)
		mat.set_shader_parameter("wet_mud", wet)
		mat.set_shader_parameter("dry_mud", dry)
		mat.set_shader_parameter("diatoms", dia)
		mat.set_shader_parameter("sky_fill", fill)
		mat.set_shader_parameter("night_wet", night)
	for mat: ShaderMaterial in _trace_mats:
		mat.set_shader_parameter("mud_albedo", albedo)
		mat.set_shader_parameter("mud_normal", normal)
		mat.set_shader_parameter("wet_mud", wet)
		mat.set_shader_parameter("dry_mud", dry)
		mat.set_shader_parameter("diatoms", dia)
		mat.set_shader_parameter("sky_fill", fill)
		mat.set_shader_parameter("night_wet", night)


var _left_hand: Node3D
var _pull_snap_t := 0.0
var _pull_snap_key := ""
var _pull_node: Node3D
var _pull_shadow: MeshInstance3D
var _pull_collar: MeshInstance3D
var _left_pinch_posed := false
var _fragment_axis := Vector3.UP
var _pull_metrics := {}
var _pull_state := {"active": false, "key": "", "exposed": PULL_REST_EXPOSE,
	"stretch": 1.0, "thin": 0.0, "taut": 0.0, "anchor": Vector3.ZERO,
	"tail": Vector3.ZERO, "pinch_local": Vector3.ZERO, "speed": 0.0}
var _pull_pinch_local := Vector3.ZERO
var _pull_key_active := ""
var _fragment_pinch_local := Vector3.ZERO
var _fragment_view_key := ""
var _pull_hand_radius := 0.004

func _mark_scene(name: String) -> Node3D:
	var packed := load(MARKS + name + ".tscn") as PackedScene
	return packed.instantiate() as Node3D if packed != null else null


func _add_mark(view: Dictionary, name: String, xf: Transform3D, role: String, key: String) -> Node3D:
	var node := _mark_scene(name)
	if node == null:
		return null
	node.transform = xf
	# The mud paint sits just above the scanned surface; lift the real-size
	# marks by a hair so their spoil clumps still stand proud of it.
	node.position.y += 0.0015
	node.set_meta("worm_role", role)
	node.set_meta("worm_site", key)
	view.node.add_child(node)
	for m: Node in node.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		if mi != null:
			mi.visibility_range_end = 34.0
			mi.visibility_range_end_margin = 4.0
	return node


## Ragworm cast rings: outer diameter 14-28 mm, a dark 4-8 mm hole at the centre.
## Three shapes share one radial profile style: 0 low lumpy fecal mound ring,
## 1 wet dark hole with a thin raised rim, 2 knotted collar ring. UV.x is the
## radial fraction r / (outer radius) and the inner ring sits at hole_ratio.
static func _trace_mesh(style: int) -> ArrayMesh:
	if _trace_mesh_cache.has(style):
		return _trace_mesh_cache[style]
	var segs := 18
	var ratio: float = TRACE_HOLE_RATIOS[style % TRACE_HOLE_RATIOS.size()]
	var prof: Array = []
	var center_h := 0.03
	match style:
		0:
			prof = [[0.0, 0.05], [0.24, 0.17], [0.48, 0.23], [0.70, 0.18], [0.88, 0.08], [1.0, 0.0]]
			center_h = 0.028
		1:
			prof = [[0.0, 0.10], [0.24, 0.085], [0.50, 0.06], [0.74, 0.04], [0.90, 0.02], [1.0, 0.0]]
			center_h = 0.004
		_:
			prof = [[0.0, 0.06], [0.20, 0.15], [0.42, 0.20], [0.62, 0.13], [0.82, 0.07], [1.0, 0.0]]
			center_h = 0.015
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	verts.append(Vector3(0.0, center_h, 0.0))
	uvs.append(Vector2(0.0, 0.0))
	for j in prof.size():
		var s: float = prof[j][0]
		var hp: float = prof[j][1]
		var rho := ratio + (1.0 - ratio) * s
		for i in segs:
			var a := TAU * float(i) / float(segs)
			var lob := 1.0 + (0.12 * sin(3.0 * a + 0.7 + float(style)) + 0.07 * sin(5.0 * a + 2.1)) * s
			var rr := rho * 0.5 * lob
			var hh := hp
			if style == 0:
				hh += 0.025 * maxf(0.0, sin(4.0 * a + 1.2)) * s * (1.0 - s * 0.4)
			elif style == 2:
				hh += 0.030 * maxf(0.0, sin(3.0 * a + 0.4)) * s
			verts.append(Vector3(cos(a) * rr, hh, sin(a) * rr))
			uvs.append(Vector2(rho, 0.0))
	for i in segs:
		var nxt := (i + 1) % segs
		idx.append(0)
		idx.append(1 + i)
		idx.append(1 + nxt)
	for j in range(1, prof.size()):
		var a0 := 1 + (j - 1) * segs
		var a1 := 1 + j * segs
		for i in segs:
			var nxt := (i + 1) % segs
			idx.append(a0 + i)
			idx.append(a1 + i)
			idx.append(a1 + nxt)
			idx.append(a0 + i)
			idx.append(a1 + nxt)
			idx.append(a0 + nxt)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = idx
	var tool := SurfaceTool.new()
	tool.create_from_arrays(arrays)
	tool.generate_normals()
	tool.generate_tangents()
	var out := tool.commit()
	_trace_mesh_cache[style] = out
	return out


func _trace_material(style: int) -> ShaderMaterial:
	if _trace_mats.is_empty():
		# Ring is the same scan mud, darker damp fresh cast; centre is its wet
		# black hole. `ring_factor`/`center_factor` are the only colour scalars.
		var params: Array = [
			{"ring_factor": 0.66, "center_factor": 0.14, "roughness_center": 0.42,
				"roughness_rim": 0.86, "specular": 0.12},
			{"ring_factor": 0.62, "center_factor": 0.045, "roughness_center": 0.24,
				"roughness_rim": 0.42, "specular": 0.30},
			{"ring_factor": 0.64, "center_factor": 0.07, "roughness_center": 0.34,
				"roughness_rim": 0.68, "specular": 0.18},
		]
		for i in params.size():
			var p: Dictionary = (params[i] as Dictionary).duplicate()
			p["hole_ratio"] = TRACE_HOLE_RATIOS[i % TRACE_HOLE_RATIOS.size()]
			_trace_mats.append(_shader_mat(TRACE_SHADER, p))
	return _trace_mats[style % _trace_mats.size()]


func _add_worm_trace(view: Dictionary, t: Dictionary, key: String) -> Node3D:
	var style := int(t.get("variant", 0)) % WORM_TRACES.size()
	var size := clampf(float(t.get("size", 0.02)), 0.014, 0.028)
	var tilt := deg_to_rad(clampf(float(t.get("tilt_deg", 0.0)), 0.0, 20.0))
	var roll := float(t.get("roll", 0.0))
	var fit_xf: Transform3D = t.xf
	var ux := Basis(Vector3.RIGHT, tilt)
	var uy := Basis(Vector3.UP, roll)
	var basis := fit_xf.basis.orthonormalized() * uy * ux * Basis.from_scale(Vector3(size, size, size))
	var origin := fit_xf.origin + fit_xf.basis.y * 0.0007
	var mi := MeshInstance3D.new()
	mi.name = "WormTrace_%d" % (view.marks as Array).size()
	mi.mesh = _trace_mesh(style)
	mi.material_override = _trace_material(style)
	mi.transform = Transform3D(basis, origin)
	mi.set_meta("worm_role", "trace")
	mi.set_meta("worm_site", key)
	mi.set_meta("trace_style", style)
	mi.set_meta("trace_size_m", size)
	mi.set_meta("trace_hole_m", size * float(TRACE_HOLE_RATIOS[style]))
	mi.set_meta("trace_tilt_deg", rad_to_deg(tilt))
	mi.set_meta("trace_roll", roll)
	mi.visibility_range_end = 34.0
	mi.visibility_range_end_margin = 4.0
	view.node.add_child(mi)
	return mi


func _build_views() -> void:
	for one: Dictionary in sites:
		var key := str(one.key)
		var holder := Node3D.new()
		holder.name = "Site_" + key.replace(":", "_")
		holder.position = Vector3.ZERO
		_ground_root.add_child(holder)
		var view := {"node": holder, "site": one, "marks": [], "pit": null, "fill": null,
			"clods": [], "clod_shadows": [], "clod_shadow_meshes": [], "worms": [], "zoom": one.xf,
			"ground": null, "fragment": null, "fragment_ttl": 0.0, "worm_slots": [], "fragment_pose": {},
			"worm_shadows": [], "pool_t": 0.0, "pool_on": false, "pool_fade": 0.0,
			"drag_field": null, "ground_y": visual_ground(one.pos.x, one.pos.y)}
		if one.kind == "worm":
			view.worm_slots = [_worm_slot(one, 0), _worm_slot(one, 1)]
			view.fragment_pose = _fragment_pose(one)
			for t: Dictionary in one.traces:
				var m := _add_worm_trace(view, t, key)
				if m != null:
					view.marks.append(m)
		else:
			var m := _add_mark(view, str(one.mark), one.xf, "decoy", key)
			if m != null:
				view.marks.append(m)
		_make_ground_feature(view, one, key)
		_views[key] = view


func _exit_tree() -> void:
	if session != null:
		session.leave()
	_clear_work_eye()
	_free_node(_hand_rig)
	_hand_rig = null
	_hand_hands = null
	_left_hand = null
	_hoe = null
	_pull_collar = null
	if _hand_real_hidden and game != null and game.has_method("show_rod"):
		game.show_rod()
	_hand_real_hidden = false


func _place_box() -> void:
	if _box != null or not ResourceLoader.exists(BOX_SCENE, "PackedScene"):
		return
	_box = (load(BOX_SCENE) as PackedScene).instantiate() as Node3D
	if _box == null:
		return
	_box.name = "WormBaitBox"
	_box.position = BOX_AT
	_box.rotation.y = BOX_YAW
	add_child(_box)
	if _box.has_method("set_open_fraction"):
		_box.call("set_open_fraction", 1.0)
	_box.set_meta("worm_role", "box")


func _make_pit_node(view: Dictionary, scene_path: String, xf: Transform3D, role: String, key: String) -> Node3D:
	var packed := load(scene_path) as PackedScene
	if packed == null:
		return null
	var node := packed.instantiate() as Node3D
	if node == null:
		return null
	node.transform = xf
	node.set_meta("worm_role", role)
	node.set_meta("worm_site", key)
	node.set_meta("worm_scene", scene_path)
	_ground_root.add_child(node)
	return node


func _clear_clods(view: Dictionary) -> void:
	for c: Variant in view.clods:
		_free_node(c)
	view.clods = []
	for sh: Variant in view.clod_shadows:
		_free_node(sh)
	view.clod_shadows = []


func _make_clods(view: Dictionary, site: Dictionary, key: String) -> void:
	# These decals never appear until digging. Keep each mesh after its first use.
	var cached_shadows: Array = view.clod_shadow_meshes
	var clods: Array = site.get("clods", [])
	cached_shadows.resize(clods.size())
	for k in clods.size():
		var c: Dictionary = clods[k]
		if not ResourceLoader.exists(str(c.scene), "PackedScene"):
			continue
		var node := _make_pit_node(view, str(c.scene), c.xf, "clod", key)
		if node != null:
			node.set_meta("worm_sunk_m", float(c.get("sink", CLOD_SINK)))
			node.set_meta("worm_scale_y", float(c.get("scale_y", 1.0)))
			node.set_meta("clod_cut_forward", true)
			view.clods.append(node)
			var shadow_mesh := cached_shadows[k] as Mesh
			if shadow_mesh == null:
				shadow_mesh = _shadow_mesh(c.get("ground_xf", c.xf))
				cached_shadows[k] = shadow_mesh
			var shadow := _mesh_instance("ClodShadow_%d" % view.clods.size(),
				shadow_mesh, _ground_material("shadow"))
			shadow.set_meta("worm_role", "clod_shadow")
			shadow.set_meta("worm_site", key)
			_ground_root.add_child(shadow)
			view.clod_shadows.append(shadow)


func _free_node(node: Variant) -> void:
	if node != null and is_instance_valid(node):
		(node as Node).queue_free()


func _clear_transient(view: Dictionary) -> void:
	_set_pit_pool(view, false)
	_free_node(view.pit)
	view.pit = null
	_free_node(view.fill)
	view.fill = null
	_free_node(view.get("drag_field"))
	view.drag_field = null
	_clear_clods(view)
	view.pool_t = 0.0
	view.pool_on = false
	view.pool_fade = 0.0


func _free_fragment(view: Dictionary) -> void:
	var fkey := str(view.get("site", {}).get("key", ""))
	if _fragment_view_key == fkey:
		_fragment_view_key = ""
	_free_node(view.fragment)
	view.fragment = null
	view.fragment_ttl = 0.0
	if _left_hand != null and not _pull_state.get("active", false):
		_left_hand.visible = false


func _show_fragment(key: String) -> void:
	if not _views.has(key):
		return
	var view: Dictionary = _views[key]
	if view.fragment != null and is_instance_valid(view.fragment):
		(view.fragment as Node3D).visible = true
		view.fragment_ttl = 3.0
		_fragment_view_key = key
		_fragment_pinch_local = _pull_pinch_local if _pull_pinch_local != Vector3.ZERO else Vector3(0.02, -0.22, -0.72)
		_pose_left_pinch(_fragment_pinch_local, _pull_hand_radius, true, _fragment_axis)
		return
	if not ResourceLoader.exists(WORM_FRAGMENT, "PackedScene"):
		return
	var packed := load(WORM_FRAGMENT) as PackedScene
	var node := packed.instantiate() as Node3D
	if node == null:
		return
	node.name = "TornFragment_" + key.replace(":", "_")
	node.set_meta("worm_role", "fragment")
	node.set_meta("worm_site", key)
	node.set_meta("worm_scene", WORM_FRAGMENT)
	node.set_meta("worm_held_in_hand", true)
	var met := _worm_metrics(WORM_FRAGMENT)
	if node.has_method("set_body_line"):
		node.call("set_body_line", met.get("centerline", PackedVector3Array()), float(met.get("length", 0.044)))
	_fragment_pinch_local = _pull_pinch_local if _pull_pinch_local.length() > 0.01 else Vector3(0.02, -0.22, -0.72)
	_fragment_view_key = key
	var dir := Vector3(0.18, -0.62, -0.35).normalized()
	_fragment_axis = dir
	var up_hint := Vector3(0.0, 1.0, 0.0)
	var side := dir.cross(up_hint)
	if side.length() < 0.01:
		side = Vector3(1, 0, 0)
	side = side.normalized()
	var up2 := side.cross(dir).normalized()
	var basis := Basis(dir, up2, side)
	node.transform = Transform3D(basis, _fragment_pinch_local - dir * 0.006)
	if _hand_rig != null:
		_hand_rig.add_child(node)
	else:
		_ground_root.add_child(node)
	view.fragment = node
	view.fragment_ttl = 3.0
	_pose_left_pinch(_fragment_pinch_local, _pull_hand_radius, true, dir)


func _set_pit_pool(view: Dictionary, on: bool) -> void:
	var pit: Variant = view.get("pit")
	if pit == null or not is_instance_valid(pit):
		return
	var pool_node := (pit as Node).get_node_or_null("MuddyPool") as Node3D
	if pool_node == null:
		return
	(pit as Node).call("set_pool_visible", on)
	if not on:
		for mi: Node in pool_node.find_children("*", "MeshInstance3D", true, false):
			(mi as MeshInstance3D).transparency = 0.0
	view["pool_on"] = on
	if not on:
		view["pool_fade"] = 0.0


func _update_pit_pool(view: Dictionary, dt: float) -> void:
	var pit: Variant = view.get("pit")
	if pit == null or not is_instance_valid(pit):
		return
	if not bool(view.get("pool_on", false)):
		view["pool_t"] = float(view.get("pool_t", 0.0)) + dt
		if float(view["pool_t"]) < POOL_DELAY:
			return
		_set_pit_pool(view, true)
		view["pool_fade"] = 0.0
		var pool_node := (pit as Node).get_node_or_null("MuddyPool") as Node3D
		if pool_node != null:
			for mi: Node in pool_node.find_children("*", "MeshInstance3D", true, false):
				(mi as MeshInstance3D).transparency = 1.0
		return
	var fade := float(view.get("pool_fade", 0.0))
	if fade < 1.0:
		fade = minf(1.0, fade + dt / maxf(POOL_FADE, 0.01))
		view["pool_fade"] = fade
		var pool_node := (pit as Node).get_node_or_null("MuddyPool") as Node3D
		if pool_node != null:
			for mi: Node in pool_node.find_children("*", "MeshInstance3D", true, false):
				(mi as MeshInstance3D).transparency = 1.0 - fade


## 그 날의 흙 상태에 맞춰 흔적·구덩이·메운 자리를 바꾼다.
func _refresh_site(key: String, day: int) -> void:
	if not _views.has(key):
		return
	var view: Dictionary = _views[key]
	var site: Dictionary = view.site
	var rec: Dictionary = session.record(key)
	var pit_on: bool = WormDig.pit_visible(rec, day)
	var fill_on: bool = WormDig.fill_visible(rec, day)
	var disturbed := pit_on or fill_on
	# The colony stain is only for the undisturbed trace patch. Once the pit or
	# filled mound shows, the raw scan ground runs straight up to the rim, so the
	# turned soil and surrounding flat are visibly the same ground.
	if str(site.kind) == "worm" and view.get("ground") != null and is_instance_valid(view.get("ground")):
		(view.get("ground") as Node3D).visible = not disturbed
	for m: Variant in view.marks:
		if m != null and is_instance_valid(m):
			(m as Node3D).visible = not disturbed
	if not disturbed:
		if view.pit != null or view.fill != null or not (view.clods as Array).is_empty() \
				or not (view.clod_shadows as Array).is_empty():
			_clear_transient(view)
		if view.fragment != null:
			_free_fragment(view)
		_refresh_worms(key)
		return
	if fill_on and view.fragment != null:
		_free_fragment(view)
	if fill_on:
		_set_pit_pool(view, false)
	var variant := int(WormDig.stable_hash("pit|" + key)) & 0x7fffffff
	var pit_xf: Transform3D = site.get("pit_xf", site.xf)
	if pit_on and view.pit == null:
		var scene_path: String = PIT_OPEN[variant % PIT_OPEN.size()]
		view.pit = _make_pit_node(view, scene_path, pit_xf, "pit", key)
		view.pool_t = 0.0 if session.phase in ["watch", "dug"] else POOL_DELAY
		view.pool_on = false
		_set_pit_pool(view, false)
	if pit_on and view.drag_field == null:
		var drag: Dictionary = site.get("drag_field", {})
		if not drag.is_empty():
			view.drag_field = _make_pit_node(view, str(drag.scene), drag.xf, "drag_field", key)
	if pit_on and view.fill != null:
		_free_node(view.fill)
		view.fill = null
	if not pit_on and view.pit != null:
		_free_node(view.pit)
		view.pit = null
	if not pit_on and view.drag_field != null:
		_free_node(view.drag_field)
		view.drag_field = null
	if fill_on and view.fill == null:
		var scene_path: String = PIT_FILL[0]
		var fill_xf := Transform3D(pit_xf.basis * Basis.from_scale(Vector3(1.0, FILL_HEIGHT_SCALE, 1.0)),
			pit_xf.origin)
		view.fill = _make_pit_node(view, scene_path, fill_xf, "fill", key)
		if view.fill != null:
			view.fill.set_meta("height_scale", FILL_HEIGHT_SCALE)
	if pit_on and (view.clods as Array).is_empty():
		_make_clods(view, site, key)
	if not pit_on and not (view.clods as Array).is_empty():
		_clear_clods(view)
	_refresh_worms(key)


static func _contact_patch_mesh() -> ArrayMesh:
	var segs := 16
	var ss: Array[float] = [0.0, 0.55, 1.0]
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	verts.append(Vector3.ZERO)
	norms.append(Vector3.UP)
	cols.append(Color(1, 1, 1, 1))
	for j in range(1, ss.size()):
		var s: float = ss[j]
		var alpha := 1.0 - smoothstep(0.0, 1.0, s)
		for i in segs:
			var a := TAU * float(i) / float(segs)
			verts.append(Vector3(cos(a) * s, 0.0, sin(a) * s))
			norms.append(Vector3.UP)
			cols.append(Color(1, 1, 1, alpha))
	for i in segs:
		var nxt := (i + 1) % segs
		idx.append(0)
		idx.append(1 + i)
		idx.append(1 + nxt)
	for j in range(1, ss.size() - 1):
		var a0 := 1 + (j - 1) * segs
		var a1 := 1 + j * segs
		for i in segs:
			var nxt := (i + 1) % segs
			idx.append(a0 + i)
			idx.append(a1 + i)
			idx.append(a1 + nxt)
			idx.append(a0 + i)
			idx.append(a1 + nxt)
			idx.append(a0 + nxt)
	return _mesh_of(verts, norms, cols, idx)


static func _worm_line_point(line: PackedVector3Array, u: float) -> Vector3:
	if line.size() != 65:
		return Vector3(u * 0.1, 0.0, 0.0)
	var f := clampf(u, 0.0, 1.0) * 64.0
	var k := clampi(int(floor(f)), 0, 63)
	return line[k].lerp(line[k + 1], f - float(k))


func _init_worm_visual(node: Node3D, scene_path: String) -> void:
	if node == null:
		return
	var met := _worm_metrics(scene_path)
	if node.has_method("set_body_line"):
		node.call("set_body_line", met.get("centerline", PackedVector3Array()), float(met.get("length", 0.1)))
	if _pull_metrics.is_empty() and scene_path == WORM_WHOLE:
		_pull_metrics = met


func _ensure_pull_nodes() -> void:
	if _pull_node == null:
		if not ResourceLoader.exists(WORM_WHOLE, "PackedScene"):
			return
		var packed := load(WORM_WHOLE) as PackedScene
		var n := packed.instantiate() as Node3D if packed != null else null
		if n == null:
			return
		n.name = "PullingWorm"
		n.set_meta("worm_role", "worm_pulling")
		n.visible = false
		_ground_root.add_child(n)
		_pull_node = n
		_init_worm_visual(n, WORM_WHOLE)
	if _pull_shadow == null:
		_pull_shadow = MeshInstance3D.new()
		_pull_shadow.name = "PullingWormContact"
		_pull_shadow.mesh = _contact_patch_mesh()
		_pull_shadow.material_override = _ground_material("shadow")
		_pull_shadow.set_meta("worm_role", "worm_contact_shadow")
		_pull_shadow.visible = false
		_ground_root.add_child(_pull_shadow)
	if _pull_collar == null:
		_pull_collar = MeshInstance3D.new()
		_pull_collar.name = "PullingEntryCollar"
		_pull_collar.mesh = _trace_mesh(2)
		_pull_collar.material_override = _trace_material(2)
		_pull_collar.set_meta("worm_role", "worm_collar")
		_pull_collar.visible = false
		_ground_root.add_child(_pull_collar)


func _set_shadow(shadow: MeshInstance3D, pos: Vector3, size: Vector2, yaw: float) -> void:
	if shadow == null:
		return
	shadow.visible = true
	var b := Basis(Vector3.UP, yaw) * Basis.from_scale(Vector3(size.x, 1.0, size.y))
	shadow.transform = Transform3D(b, pos)


func _pose_left_pinch(pinch_local: Vector3, radius: float, active: bool, axis := Vector3.UP) -> void:
	if _left_hand == null:
		return
	if not active:
		_left_hand.visible = false
		return
	_left_hand.visible = true
	if not _left_pinch_posed:
		_left_pinch_posed = true
		_left_hand.open()
		for row: Array in LEFT_PINCH_BENDS:
			_left_hand.bend(str(row[0]), float(row[1]), float(row[2]))
		for finger: String in ["Middle", "Ring", "Little"]:
			_left_hand.bend(finger + "_Proximal", 0.72)
			_left_hand.bend(finger + "_Intermediate", 0.68)
			_left_hand.bend(finger + "_Distal", 0.42)
	var shoulder: Vector3 = AnglerHands.SHOULDER_LEFT
	# The tip separation stays perpendicular to the worm axis; sweep the roll
	# round the worm so the wrist sits up-left and toward the eye, clear of the
	# mud, while both pad tips stay slightly raised. `axis` is in the hand's
	# parent (camera rig) space, the same space as pinch_local.
	var sep := (LEFT_PINCH_THUMB_TIP - LEFT_PINCH_INDEX_TIP).normalized()
	var w_up := (Vector3.UP - sep * sep.y).normalized()
	var w_side := sep.cross(w_up).normalized()
	var local_b := Basis(sep, w_up, w_side)
	var along := axis.normalized() if axis.length() > 0.01 else Vector3.FORWARD
	var desired := Vector3(-0.42, 0.72, 0.28).normalized()
	var best_rot := Basis.IDENTITY
	var best_score := -1e9
	for flip: float in [1.0, -1.0]:
		var axial := along * flip
		var ref := Vector3.RIGHT - axial * axial.x
		if ref.length() < 0.01:
			ref = Vector3.UP - axial * axial.y
		ref = ref.normalized()
		var roll_ref := axial.cross(ref).normalized()
		for step in 96:
			var ang := TAU * float(step) / 96.0
			var dir := ref * cos(ang) + roll_ref * sin(ang)
			var world_b := Basis(dir, axial, dir.cross(axial)).orthonormalized()
			var rot := world_b * local_b.transposed()
			var wrist_off := -(rot * LEFT_PINCH_MID)
			var tip_i := rot * (LEFT_PINCH_INDEX_TIP - LEFT_PINCH_MID)
			var tip_t := rot * (LEFT_PINCH_THUMB_TIP - LEFT_PINCH_MID)
			var score := wrist_off.dot(desired) - maxf(0.0, 0.035 - wrist_off.y) * 3.0
			score -= maxf(0.0, 0.006 - minf(tip_i.y, tip_t.y)) * 2.0
			if score > best_score:
				best_score = score
				best_rot = rot
	_left_hand.transform = Transform3D(best_rot, pinch_local - best_rot * LEFT_PINCH_MID)
	_left_hand.reach_from(shoulder, Vector3(-0.75, -1.0, 0.1))
	_left_hand.visible = true


func _pull_geometry(view: Dictionary) -> Dictionary:
	var met: Dictionary = _pull_metrics if not _pull_metrics.is_empty() else _worm_metrics(WORM_WHOLE)
	var pit := _pit_metrics()
	var site: Dictionary = view.site
	var length := maxf(float(met.get("length", 0.15)), 0.02)
	var center_w := Vector3((site.pos as Vector2).x, float(view.get("ground_y", visual_ground((site.pos as Vector2).x, (site.pos as Vector2).y))), (site.pos as Vector2).y)
	var toward := Vector3(0.0, 0.0, 1.0)
	var right := Vector3(1.0, 0.0, 0.0)
	if game != null and game.get("p") != null and is_instance_valid(game.p.eye):
		var eye_b: Basis = game.p.eye.global_transform.basis
		toward = Vector3(eye_b.z.x, 0.0, eye_b.z.z)
		if toward.length() < 0.01:
			toward = Vector3(0, 0, 1)
		toward = toward.normalized()
		right = Vector3(eye_b.x.x, 0.0, eye_b.x.z)
		right = right.normalized() if right.length() > 0.01 else Vector3(1, 0, 0)
	var rim := float(pit.get("rim", 0.18))
	# Start of the exposed tail sits at the near rim surface; the buried head
	# continues into the pit wall only inside the shader discard.
	var exit_w := center_w + toward * rim * 0.95 - right * rim * 0.10
	# Clear the lifted carrier and the raised rim lip; the buried head points down
	# into the pit wall behind the near rim.
	exit_w.y = center_w.y + 0.032
	return {"center": center_w, "toward": toward, "right": right, "rim": rim,
		"exit": exit_w, "length": length, "radius": float(met.get("radius", 0.004)),
		"centerline": met.get("centerline", PackedVector3Array())}


func _pose_pulling(view: Dictionary, key: String, list: Array, phase_now: float, snap_t: float, snapping: bool) -> void:
	_ensure_pull_nodes()
	if _pull_node == null:
		return
	var geo := _pull_geometry(view)
	var length := float(geo.length)
	var radius := float(geo.radius)
	var toward: Vector3 = geo.toward
	var right: Vector3 = geo.right
	var exit_w: Vector3 = geo.exit
	var pull_dir: Vector3 = (toward * 0.38 - right * 0.90 + Vector3.UP * 0.18).normalized()
	var w: Dictionary = list[0] if not list.is_empty() else {}
	var progress := float(session.progress) if not snapping else 1.0
	var stretch := 1.0
	var thin := 0.0
	var taut := 0.0
	var rcut := PULL_START_EXPOSE
	var dist := 0.06
	var mode := "medium"
	if snapping:
		mode = "snap"
		rcut = PULL_END_EXPOSE
		stretch = PULL_MAX_STRETCH
		thin = 0.55
		taut = 1.0
		dist = (1.0 - rcut) * length * stretch
	elif not w.is_empty():
		var left := float(w.get("left", 1.0))
		var max_left := maxf(float(w.get("max", 1.0)), 0.1)
		var slip := clampf(1.0 - left / max_left, 0.0, 1.0)
		var speed := maxf(_speed, 0.0)
		if speed > WormDig.PULL_SLOW:
			# Even steady pulling stretches and thins the body a little; past the
			# fast threshold the taut pre-snap pose takes over.
			mode = "snap" if speed > WormDig.PULL_FAST else "medium"
			progress = clampf(float(session.progress), 0.0, 1.0)
			if mode == "snap":
				rcut = PULL_END_EXPOSE
				stretch = PULL_MAX_STRETCH
				thin = 0.55
				taut = 1.0
			else:
				rcut = lerpf(PULL_START_EXPOSE, PULL_END_EXPOSE, progress)
				stretch = lerpf(1.0, 1.22, progress)
				taut = progress * 0.75
				thin = progress * 0.10
			dist = (1.0 - rcut) * length * stretch
		elif slip > 0.04:
			mode = "slow"
			var st := PULL_START_EXPOSE
			rcut = lerpf(st, 0.90, slip)
			stretch = maxf(0.90, 1.0 - 0.10 * slip)
			taut = 0.20 * slip
			thin = 0.0
			dist = (1.0 - rcut) * length * stretch
		else:
			rcut = PULL_START_EXPOSE
			stretch = 1.0
			dist = (1.0 - rcut) * length
	else:
		rcut = PULL_START_EXPOSE
		dist = (1.0 - rcut) * length
	# Keep elongation inside the contract even if a future mesh/length changes.
	var max_dist := PULL_MAX_STRETCH * length * (1.0 - rcut) / maxf((1.0 - rcut), 0.01)
	var max_allowed := (1.0 - rcut) * length * PULL_MAX_STRETCH
	dist = clampf(dist, 0.01, max_allowed)
	stretch = dist / maxf((1.0 - rcut) * length, 0.001)
	var tail_w := exit_w + pull_dir * dist
	# Keep the tail (and the left-hand pinch) clear of the mud surface.
	var tail_min_y := visual_ground(tail_w.x, tail_w.z) + 0.030
	if tail_w.y < tail_min_y:
		tail_w.y = tail_min_y
	pull_dir = (tail_w - exit_w).normalized() if tail_w.distance_to(exit_w) > 0.001 else pull_dir
	# Node basis: local +X (head->tail) along the pull line, body length mapped
	# by the measured x span; thin handled in the shader, volume limit at 1.35x.
	var along := pull_dir
	var up_hint := Vector3.UP
	if absf(along.dot(up_hint)) > 0.96:
		up_hint = Vector3(0.0, 0.0, 1.0)
	var up := (up_hint - along * up_hint.dot(along)).normalized()
	var side := along.cross(up).normalized()
	var frame := Basis(along, up, side)
	var dx0 := float((_pull_metrics if not _pull_metrics.is_empty() else _worm_metrics(WORM_WHOLE)).get("dx", 0.15))
	var line: PackedVector3Array = geo.centerline
	var x_cut := float(_worm_line_point(line, rcut).x)
	var x_end := float(_worm_line_point(line, 1.0).x)
	var seg_dx := maxf(x_end - x_cut, 0.001)
	var local_len := maxf((x_end - float(_worm_line_point(line, 0.0).x)), 0.001)
	var scale_x := dist / seg_dx
	var inv := 1.0 / sqrt(maxf(scale_x, 0.05))
	var node_basis := frame * Basis.from_scale(Vector3(scale_x, inv, inv))
	var local_cut := _worm_line_point(line, rcut)
	var local_x0 := Vector3(local_cut.x, 0.0, 0.0)
	var origin := exit_w - node_basis * local_x0
	_pull_node.transform = Transform3D(node_basis, origin)
	_pull_node.visible = true
	_pull_node.set_meta("worm_site", key)
	var taut_v := clampf(taut, 0.0, 1.0)
	var slack := 0.0
	if mode == "medium" or mode == "slow":
		slack = clampf(PULL_SLACK_PART * dist, 0.0, 0.012)
	if _pull_node.has_method("set_pull"):
		_pull_node.call("set_pull", rcut, taut_v, thin, 1.0, slack)
	var amp := lerpf(0.0038, 0.0005, taut_v)
	if snapping:
		amp = 0.0002
	if _pull_node.has_method("set_wiggle"):
		_pull_node.call("set_wiggle", phase_now * (8.0 if snapping else 3.2) * (1.0 + taut_v * 0.8), amp)
	var pinch_local := Vector3.ZERO
	if game != null and game.get("p") != null and is_instance_valid(game.p.eye):
		pinch_local = game.p.eye.global_transform.affine_inverse() * tail_w
	else:
		pinch_local = Vector3(tail_w.x, tail_w.y, tail_w.z)
	_pull_pinch_local = pinch_local
	_pull_hand_radius = radius
	# Small mud collar where the worm enters the rim; only the top 3-4 mm of the
	# ring stands proud, with the dark hole round the buried body.
	if _pull_collar != null:
		var collar_d := clampf(radius * 4.8, 0.022, 0.030)
		var collar_pos := exit_w - along * 0.004
		collar_pos.y = exit_w.y - radius * 0.75
		var collar_basis := Basis(Vector3.UP, atan2(along.x, along.z) + 0.55) \
			* Basis.from_scale(Vector3(collar_d, collar_d * 0.65, collar_d))
		_pull_collar.visible = true
		_pull_collar.transform = Transform3D(collar_basis, collar_pos)
		_pull_collar.set_meta("worm_site", key)
	# The hand lives in the eye/rig's local space; convert the world pull
	# direction before orienting the fingers round the worm.
	var along_local := along
	var hand_parent := _left_hand.get_parent() as Node3D if _left_hand != null else null
	if hand_parent != null:
		along_local = (hand_parent.global_transform.basis.inverse() * along).normalized()
	_pose_left_pinch(pinch_local, radius, true, along_local)
	if _pull_shadow != null:
		var mid_w := exit_w.lerp(tail_w, 0.52)
		var mid_r := Vector2(mid_w.x - (view.site as Dictionary).pos.x, mid_w.z - (view.site as Dictionary).pos.y).length()
		var sh_lift := 0.0102 if mid_r < 0.12 else 0.0004
		var sh_y := visual_ground(mid_w.x, mid_w.z) + sh_lift
		var sh_yaw := atan2(-along.z, along.x)
		var sh_len := maxf(tail_w.distance_to(exit_w) * 0.82, radius * 4.0)
		_set_shadow(_pull_shadow, Vector3(mid_w.x, sh_y, mid_w.z),
			Vector2(sh_len, radius * 2.8), sh_yaw)
		_pull_shadow.set_meta("worm_site", key)
	_pull_state = {"active": true, "key": key, "mode": mode, "exposed": rcut,
		"stretch": stretch, "thin": thin, "taut": taut_v, "slack": slack, "anchor": exit_w,
		"tail": tail_w, "pinch_local": pinch_local, "speed": _speed,
		"pull_node": _pull_node, "shadow": _pull_shadow, "collar": _pull_collar, "left_hand": _left_hand}


func _end_pull_visual() -> void:
	if _pull_node != null:
		_pull_node.visible = false
		if _pull_node.has_method("set_pull"):
			_pull_node.call("set_pull", -1.0, 0.0, 0.0, 0.0)
	if _pull_shadow != null:
		_pull_shadow.visible = false
	if _pull_collar != null:
		_pull_collar.visible = false
	if _left_hand != null and _fragment_view_key.is_empty():
		_left_hand.visible = false
	_hold_clear_pull_state()


func _hold_clear_pull_state() -> void:
	var keep := _pull_state.duplicate()
	keep["active"] = false
	keep["key"] = ""
	_pull_state = keep


## 드러난 지렁이 모형을 session.reveals에 맞춘다. 고른 한 마리는 왼손으로
## 꼬리를 집어 벽에서 끌어내고, 나머지는 몸의 절반 이상을 펄 속에 둔 채 구덩이
## 안에만 둔다. 자리 높이는 만들 때 한 번 재어 view.worm_slots에 둔다.
func _refresh_worms(key: String) -> void:
	if not _views.has(key):
		return
	var view: Dictionary = _views[key]
	var site: Dictionary = view.site
	var list: Array = session.reveals.get(key, [])
	var watch: bool = session.phase == "watch" and session.current_key == key
	var snapping: bool = _pull_snap_key == key and _pull_snap_t > 0.0
	var pull_started := session.progress > 0.0001
	if not list.is_empty():
		var w0: Dictionary = list[0]
		if float(w0.get("left", 1.0)) < float(w0.get("max", 1.0)) * 0.94:
			pull_started = true
	# Holding the button still after digging is not yet a pull; the rest pose
	# stays visible until drag progress or slow-slip actually begins.
	var pulling: bool = watch and session.hold and not list.is_empty() and pull_started
	var want_expose_pull: bool = pulling or snapping
	# A held torn piece gives way as soon as the next worm is pulled.
	if pulling and _fragment_view_key == key:
		_free_fragment(view)
		_fragment_view_key = ""
	var need := list.size() if watch else 0
	var have: Array = view.worms
	var shadows: Array = view.worm_shadows
	while have.size() > need:
		var old: Variant = have.pop_back()
		_free_node(old)
		if shadows.size() >= have.size() + 1:
			_free_node(shadows.pop_back())
	while have.size() < need:
		if not ResourceLoader.exists(WORM_WHOLE, "PackedScene"):
			break
		var packed := load(WORM_WHOLE) as PackedScene
		var node := packed.instantiate() as Node3D
		if node == null:
			break
		node.set_meta("worm_role", "worm")
		node.set_meta("worm_site", key)
		node.visible = false
		_ground_root.add_child(node)
		_init_worm_visual(node, WORM_WHOLE)
		have.append(node)
		var sh := MeshInstance3D.new()
		sh.name = "WormContact_%d" % have.size()
		sh.mesh = _contact_patch_mesh()
		sh.material_override = _ground_material("shadow")
		sh.set_meta("worm_role", "worm_contact_shadow")
		sh.set_meta("worm_site", key)
		sh.visible = false
		_ground_root.add_child(sh)
		shadows.append(sh)
	view.worms = have
	view.worm_shadows = shadows
	var phase := float(Time.get_ticks_msec()) * 0.001
	for i in have.size():
		var node: Node3D = have[i]
		if node == null or not is_instance_valid(node):
			continue
		var pulling_this := want_expose_pull and i == 0 and watch
		var sh_i: MeshInstance3D = shadows[i] if i < shadows.size() else null
		if not watch or (pulling_this and (pulling or snapping)):
			node.visible = false
			if sh_i != null:
				sh_i.visible = false
			continue
		node.visible = true
		var slot: Dictionary = (view.worm_slots as Array)[i] if i < (view.worm_slots as Array).size() else _worm_slot(site, i)
		node.transform = Transform3D(Basis(Vector3.UP, float(slot.yaw)), slot.pos as Vector3)
		node.set_meta("worm_slot_exposed", float(slot.expose))
		if node.has_method("set_pull"):
			node.call("set_pull", float(slot.expose), 0.0, 0.0, 0.0)
		if node.has_method("set_wiggle"):
			var w: Dictionary = list[i] if i < list.size() else {}
			var hurry := clampf(1.0 - float(w.get("left", 4.0)) / maxf(float(w.get("max", 4.0)), 0.1), 0.0, 1.0)
			node.call("set_wiggle", phase * (2.2 + 1.5 * hurry) + float(i) * 1.7, 0.0038)
		if sh_i != null:
			_set_shadow(sh_i, slot.shadow_pos as Vector3, slot.shadow_size as Vector2, float(slot.shadow_yaw))
			sh_i.set_meta("worm_contact_u", float(slot.expose))
	# The selected worm seen from the hand (or the brief taut moment before the
	# torn piece appears).
	var view_is_active := watch and (not list.is_empty())
	if (want_expose_pull or (snapping and _pull_snap_key == key)) and (view_is_active or snapping):
		if not snapping and not pulling:
			_end_pull_visual()
		else:
			if snapping and (not view_is_active):
				# list may already be shorter after a snap; still render the pulled worm.
				if not _views.has(key):
					pass
			var draw_list := list
			if snapping and draw_list.is_empty():
				# keep pose at full tension without a reveals entry
				draw_list = []
			_pose_pulling(view, key, draw_list, phase, _pull_snap_t, snapping)
	else:
		if _pull_state.active and str(_pull_state.get("key", "")) == key:
			_end_pull_visual()
	# Held fragment stays pinched in the left hand until its time runs out.
	if _fragment_view_key == key and view.get("fragment") != null and is_instance_valid(view.get("fragment")):
		var _fr: Variant = view.get("fragment")
		if not (pulling or snapping):
			_pose_left_pinch(_fragment_pinch_local, _pull_hand_radius, true, _fragment_axis)


# --- 입력과 시간 -------------------------------------------------------------------

## 이 순간 왼쪽 버튼·마우스 움직임을 호미가 받는가.
func wants_mouse() -> bool:
	return session != null and session.phase in ["raised", "digging", "watch", "dug", "filling"]


## 끌고 있는 중이라 시점을 돌리지 않고 속도만 잰다.
func dragging() -> bool:
	return session != null and session.hold and session.phase in ["digging", "watch"]


func mouse_button(pressed: bool) -> bool:
	if not wants_mouse():
		return false
	if pressed:
		session.mouse_down()
	else:
		session.mouse_up()
	_refresh_rig()
	return true


## 마우스 움직임의 아래쪽 이동을 모은다. 받았으면 true(시점을 돌리지 않는다).
func mouse_motion(relative: Vector2) -> bool:
	if not dragging():
		return false
	_down_px += relative.y
	return true


func _current_day() -> int:
	if game != null and game.has_method("_day_out"):
		return int(game._day_out())
	return 0


func _current_minute() -> float:
	if game != null and game.clock != null:
		return float(game.clock.minute)
	return 0.0


## E를 눌렀을 때. 이 자리에서 캐기를 시작했거나 메우기 시작했으면 true.
func interact(at: Vector3) -> bool:
	if game == null or session == null:
		return false
	if game.screen != "play" or game.f.phase != "idle":
		return false
	var i := _near(at)
	if i < 0:
		return false
	var site: Dictionary = sites[i]
	var height := _site_height(site)
	if not WormDig.ground_dry(height):
		return false
	var key := str(site.key)
	var ok: bool = session.interact(key, str(site.kind), _current_day(), _current_minute(), height)
	if ok:
		_refresh_day(_current_day(), true)
		_refresh_site(key, _current_day())
		_refresh_rig()
	return ok


## 호미를 들고 흙을 만지는 동안 눈높이를 0.80 m로 낮춘다. 앉아 있으면
## Walker의 앉은 자세가 우선하고, 되메우기·자리 뜨기·걷기에서는 풀린다.
func _update_work_stance() -> void:
	if game == null or game.get("p") == null:
		return
	var p = game.p
	var seated: bool = false
	if game.get("camp") != null:
		var camp = game.camp
		if camp.has_method("seated"):
			seated = bool(camp.seated())
	var want: bool = session != null and session.phase in ["raised", "digging", "watch", "dug"] and not seated
	if want:
		var cur = p.get("work_eye")
		if cur == null:
			return
		if float(cur) <= 0.001:
			p.set("work_eye", WORK_EYE)
			p.set("work_eye_rate", absf(WALK_EYE - WORK_EYE) / WORK_EYE_TIME)
	else:
		_clear_work_eye()


func _clear_work_eye() -> void:
	if game != null and game.get("p") != null:
		var p = game.p
		var cur = p.get("work_eye")
		if cur != null and float(cur) != 0.0:
			p.set("work_eye", 0.0)
			p.set("work_eye_rate", 0.0)


## 걷기 입력이 들어오면 Lake가 부르고, 접은 자세로 서서 걷는다.
func stand_for_walk() -> void:
	if session != null and session.phase != "idle":
		session.leave()
		_refresh_rig()
	_clear_work_eye()


## 의자에 앉기 전에 호미 작업을 접는다.
func cancel_for_seat() -> void:
	if session != null and session.phase != "idle":
		session.leave()
		_refresh_rig()
	_clear_work_eye()


func _near(at: Vector3) -> int:
	var best := -1
	var best_d := WormDig.REACH + 0.0001
	for i in sites.size():
		var site: Dictionary = sites[i]
		var p: Vector2 = site.pos
		var d := Vector2(at.x - p.x, at.z - p.y).length()
		# Clay is underfoot: a little above or below the feet still counts.
		if d <= best_d and absf(at.y - ((site.xf as Transform3D).origin.y + _ground_root.position.y)) < 1.8:
			best_d = d
			best = i
	return best


func _site_height(site: Dictionary) -> float:
	if world == null or not world.has_method("height"):
		return INF
	var p: Vector2 = site.pos
	return float(world.height(p.x, p.y))


## 이 자리 땅이 수면(0)보다 2cm 넘게 높아 캘 수 있는가.
func _site_dry(site: Dictionary) -> bool:
	return WormDig.ground_dry(_site_height(site))


func _near_dry(at: Vector3) -> int:
	var i := _near(at)
	if i < 0 or not _site_dry(sites[i]):
		return -1
	return i


func offers(at: Vector3) -> bool:
	if session == null:
		return false
	if session.phase == "idle" and not WormDig.can_dig(_current_minute()):
		return false
	return _near_dry(at) >= 0


func key_spec(at: Vector3) -> Array:
	if session == null or game == null or game.screen != "play":
		return []
	match session.phase:
		"idle":
			if WormDig.can_dig(_current_minute()) and _near_dry(at) >= 0:
				return [[["E"]]]
		"raised", "digging", "watch":
			var ai := _active_site_index()
			if ai < 0 or not _site_dry(sites[ai]):
				return []
			return [[["icon:mouse_left"]]]
		"dug":
			var ai2 := _active_site_index()
			if ai2 < 0 or not _site_dry(sites[ai2]):
				return []
			return [[["E"]]]
	return []


## 한 프레임: 지렁이 숨기·파기·당기기·메우기 진행, 자세·모형 맞춤.
func tick(dt: float) -> void:
	if game == null or session == null:
		return
	var now := Time.get_ticks_msec()
	if _last_msec < 0:
		_last_msec = now
	var elapsed := dt
	if elapsed <= 0.0:
		elapsed = float(maxi(now - _last_msec, 1)) * 0.001
	_last_msec = now
	if dt <= 0.0:
		dt = elapsed
	_sync_ground_height()
	_sync_soil_skin()
	# 의자에 앉으면 호미 작업을 접고 앉은 자세에 맡긴다.
	if game.get("camp") != null and game.camp.has_method("seated") and game.camp.seated():
		if session.phase != "idle":
			session.leave()
			_refresh_rig()
	var speed := 0.0
	if elapsed > 0.0:
		var instant := maxf(0.0, _down_px / elapsed / MOUSE_REF_PX)
		# Smooth over a few frames so a burst of queued mouse events or one
		# idle frame does not snap or frighten the worm by itself.
		_speed = lerpf(_speed, instant, 0.35)
		speed = _speed
	_down_px = 0.0
	var day := _current_day()
	var minute := _current_minute()
	# 자리에서 멀어지면 호미를 내린다(흙과 드러난 지렁이는 그대로 남는다).
	if session.phase != "idle":
		var active_i := _active_site_index()
		var left_it := active_i < 0
		if not left_it and active_i >= 0 and not _site_dry(sites[active_i]):
			left_it = true
		if not left_it and game.get("p") != null:
			var p: Vector2 = sites[active_i].pos
			var at: Vector3 = game.p.global_position
			left_it = Vector2(at.x - p.x, at.z - p.y).length() > WormDig.REACH
		if left_it:
			session.leave()
			_refresh_rig()
	# 규칙 진행: 맵에 있을 때만 숨기 시계가 흐르고, 잠시 화면을 벗어나도 멈춘다.
	if game.screen == "play":
		var key_before: String = session.current_key
		var ev: String = session.update(dt, day, minute, speed)
		if not ev.is_empty():
			_last_event = ev
			if ev in ["dug", "filled"] and not key_before.is_empty():
				_refresh_site(key_before, day)
				_refresh_worms(key_before)
			elif ev == "snap" and not key_before.is_empty():
				_pull_snap_key = key_before
				_pull_snap_t = 0.16
				_refresh_worms(key_before)
	if _pull_snap_t > 0.0:
		_pull_snap_t = maxf(0.0, _pull_snap_t - dt)
		if _pull_snap_t <= 0.0:
			var snap_key := _pull_snap_key
			_pull_snap_key = ""
			_end_pull_visual()
			if not snap_key.is_empty():
				_show_fragment(snap_key)
	if day != _shown_day:
		_refresh_day(day, false)
	# 모형 맞춤.
	var phase_now := float(Time.get_ticks_msec()) * 0.001
	for one: Dictionary in sites:
		var key := str(one.key)
		var view: Dictionary = _views[key]
		_update_pit_pool(view, dt)
		if view.fragment != null:
			if not is_instance_valid(view.fragment):
				view.fragment = null
				view.fragment_ttl = 0.0
				if _fragment_view_key == key:
					_fragment_view_key = ""
			else:
				view.fragment_ttl = float(view.fragment_ttl) - dt
				if view.fragment_ttl <= 0.0:
					_free_fragment(view)
				elif (view.fragment as Node).has_method("set_wiggle"):
					(view.fragment as Node).call("set_wiggle", phase_now * 4.5, 0.0012)
		_refresh_worms(key)
	_update_work_stance()
	_refresh_rig()


## Session에 active 자리가 남아 있는지 거리로 본다.
func _active_site_index() -> int:
	if session == null or session.current_key.is_empty():
		return -1
	for i in sites.size():
		if str(sites[i].key) == session.current_key:
			return i
	return -1


func _refresh_day(day: int, force: bool) -> void:
	if day == _shown_day and not force:
		return
	_shown_day = day
	for one: Dictionary in sites:
		var key := str(one.key)
		_refresh_site(key, day)


func _make_rig() -> void:
	if _hand_rig != null:
		return
	if game == null or game.get("p") == null or not is_instance_valid(game.p.eye) or game.get("gear") == null:
		return
	if not ResourceLoader.exists(HOE_SCENE, "PackedScene"):
		return
	_hand_rig = Node3D.new()
	_hand_rig.name = "WormHandRig"
	game.p.eye.add_child(_hand_rig)
	var dummy := Node3D.new()
	dummy.name = "HoeRod"
	dummy.position = ROD_HOME
	dummy.rotation = HOME_TURN
	_hand_rig.add_child(dummy)
	_hand_hands = AnglerHands.new()
	_hand_hands.name = "HoeHands"
	dummy.add_child(_hand_hands)
	_hand_hands.setup(dummy, game.gear.reel)
	_hand_hands.left.visible = false
	if _hand_hands.has_method("pose_gyeonji"):
		_hand_hands.call("pose_gyeonji")
	_hand_hands.pose(0.0, 0.0, 1.0, 0.0)
	_hand_hands.left.visible = false
	_hoe = (load(HOE_SCENE) as PackedScene).instantiate() as Node3D
	if _hoe != null:
		# 견지 pose와 같은 손: 손바닥 가운데가 자루 중심에 오고 자루 축이 -Z.
		_hoe.transform = Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, AnglerHands.GRIP_AT))
		dummy.add_child(_hoe)
		_hoe.visible = false
		var handle_r := _hoe_handle_radius(_hoe)
		if _hand_hands.has_method("pose_worm_hoe"):
			_hand_hands.call("pose_worm_hoe", handle_r)
		for m: Node in _hoe.find_children("*", "MeshInstance3D", true, false):
			(m as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_left_hand = Hand.new()
	_left_hand.name = "WormPinchHand"
	_hand_rig.add_child(_left_hand)
	_left_hand.setup("l")
	_left_hand.visible = false
	_left_pinch_posed = false
	_hand_rig.visible = false


## 호미 자루의 굵기를 실제 메시에서 잰다(손잡이 부근 단면의 바깥 반지름).
static func _hoe_handle_radius(hoe: Node3D) -> float:
	var radii: Array[float] = []
	for node: Node in hoe.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			var arr := mi.mesh.surface_get_arrays(s)
			var vv: Variant = arr[Mesh.ARRAY_VERTEX]
			if not (vv is PackedVector3Array):
				continue
			for v: Vector3 in (vv as PackedVector3Array):
				if v.z < -0.015 or v.z > 0.065:
					continue
				var r := Vector2(v.x, v.y).length()
				if r > 0.003 and r < 0.030:
					radii.append(r)
	if radii.is_empty():
		return 0.015
	radii.sort()
	# Slightly inside the outermost bark/bevel vertices so the glove presses in.
	return radii[int(float(radii.size() - 1) * 0.88)]


func _refresh_rig() -> void:
	if session == null:
		return
	var active: bool = session.phase in ["raised", "digging", "watch", "dug", "filling"]
	if not active:
		if _hand_rig != null and _hand_rig.visible:
			_hand_rig.visible = false
			if _hoe != null:
				_hoe.visible = false
			if _left_hand != null:
				_left_hand.visible = false
			if _pull_node != null:
				_pull_node.visible = false
			if _pull_shadow != null:
				_pull_shadow.visible = false
			if _hand_real_hidden and game != null:
				_hand_real_hidden = false
				if game.has_method("show_rod"):
					game.show_rod()
		_rig_phase = ""
		return
	if not game.get("p") or not is_instance_valid(game.p.eye):
		return
	_make_rig()
	if _hand_rig == null:
		return
	_hand_rig.visible = true
	if _hoe != null:
		_hoe.visible = true
	if not _hand_real_hidden and game.gear != null:
		game.gear.rod.visible = false
		_hand_real_hidden = true
	var dummy := _hand_rig.get_node_or_null("HoeRod") as Node3D
	if dummy == null:
		return
	var dummy_pos := RAISED_POS
	var dummy_rx := RAISED_RX
	var lean_z := 0.0
	match session.phase:
		"raised":
			dummy_pos = RAISED_POS
			dummy_rx = RAISED_RX
		"digging":
			# 0.9 s: the tines go down into the wet mud and come back out.
			var u := clampf(session.progress / WormDig.DIG_S, 0.0, 1.0)
			var dip := pow(sin(PI * u), 0.62)
			dummy_pos = RAISED_POS.lerp(DIG_DEEP_POS, dip)
			dummy_rx = lerpf(RAISED_RX, DIG_DEEP_RX, dip)
			dummy_pos.z += 0.045 * smoothstep(0.25, 0.85, u)
		"filling":
			var u := clampf(session.progress / WormDig.FILL_S, 0.0, 1.0)
			var dip := pow(sin(PI * u), 0.72)
			dummy_pos = WATCH_POS.lerp(FILL_POS, dip)
			dummy_rx = lerpf(WATCH_RX, FILL_RX, dip)
		"watch":
			dummy_pos = WATCH_POS
			dummy_rx = WATCH_RX
			if session.hold:
				dummy_rx += -0.10 * session.progress
				dummy_pos.y += 0.03 * session.progress
				lean_z = 0.10 * session.progress
		"dug":
			dummy_pos = WATCH_POS
			dummy_rx = 0.34
	dummy.position = dummy_pos
	dummy.rotation = Vector3(dummy_rx, HOME_TURN.y, lean_z)
	_hand_hands.pose(0.0, 0.0, 1.0, 0.0)
	_hand_hands.left.visible = false
	_rig_phase = session.phase
