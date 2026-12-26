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

const DIR := "res://assets/photoreal/tidal_worms/"
const HOE_SCENE := DIR + "hoe/TidalWormHoe.tscn"
const WORM_WHOLE := DIR + "worm/ragworm_whole.tscn"
const WORM_FRAGMENT := DIR + "worm/ragworm_fragment.tscn"
const BOX_SCENE := DIR + "box/BaitBox.tscn"
const PIT_OPEN := [DIR + "pit/cut_scoop.tscn", DIR + "pit/cut_slump.tscn"]
## 되메운 자리는 부스러진 흙 한 가지만 쓴다(이랑 진 fill_folds는 쓰지 않는다).
const PIT_FILL := [DIR + "pit/fill_crumb.tscn"]
const CLOD_SCENES := [DIR + "clods/01_heave.tscn", DIR + "clods/02_ragged.tscn", DIR + "clods/03_parting.tscn"]
const GROUND_DIR := DIR + "ground/"
const GROUND_MUD_SHADER := GROUND_DIR + "WormGroundMud.gdshader"
const WET_STAIN_SHADER := GROUND_DIR + "WormWetStain.gdshader"
const PELLET_SHADER := GROUND_DIR + "WormPellet.gdshader"
const CONTACT_SHADER := GROUND_DIR + "WormContactShadow.gdshader"
const MARKS := DIR + "marks/"
const WORM_TRACES := ["ragworm_cast_horse_shoe", "ragworm_cast_fan", "ragworm_cast_offset_grape"]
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
## 뒤집힌 흙덩이를 3~4 cm 묻고, 되메운 자리는 절반 높이로 낮춘다.
const CLOD_SINK := 0.035
const CLOD_VERTICAL_SCALE := 0.65
const FILL_HEIGHT_SCALE := 0.5
## 호미를 들면 0.35초 동안 눈높이를 0.80 m로 낮춘다.
const WORK_EYE := 0.80
const WORK_EYE_TIME := 0.35
const WALK_EYE := 1.59
## 물때 높이 변화를 재는 기준점(갯벌). _sync_ground_height 표를 본다.
const GROUND_REF := Vector2(0.0, 0.0)
## 실행 중 height()/그 높이를 만드는 Shape.height 호출 표:
##   _sync_ground_height()               tick마다 1회  world.height(GROUND_REF) — 부모 높이 차
##                                       (setup에서도 1회 초기 기준 높이를 잰다)
##   _site_dry()                         offers·key_spec·interact·tick 활성 자리
##                                       확인 때마다 자리당 1회 world.height(자리 xz)
##   find_sites / _fit_plane / _clod_xfs 맵 준비 때만   visual_ground·scanned_drawn_height
##   _build_views                       맵 준비 때만   _worm_slot·_fragment_pose·
##                                                     _colony_patch_mesh·_crab_ground_meshes·
##                                                     _skipper_ground·_shadow_mesh의 visual_ground
##   tick / _refresh_site / _refresh_worms / _show_fragment / _make_clods 실행 중 호출 없음
##     (지렁이 자리·토막 자리·흙덩이 그림자 메시를 view에 캐시해 둔다)
## 실행 중 매 프레임 도는 height 호출은 _sync_ground_height의 1회와, 가까운 자리의
## 수면 높이 확인(_site_dry)뿐이다.

static var _sites_cache: Array = []
static var _sites_map_id := 0
static var _sites_ready := false
static var _shape_ready := false
static var _hgrid := PackedFloat32Array()
static var _clod_verts_cache := {}

var game
var world
var session: WormDig.Session
var colonies: Array = []
var decoys: Array = []
var sites: Array = []
var _by_key: Dictionary = {}
var _views: Dictionary = {}
var _ground_root: Node3D
var _base_ref_height := 0.0
var _has_base_ref := false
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
	# 돌살 둘레 10.2 m.
	if Vector2(x, z).distance_to(WormDig.WEIR_AT) < WormDig.WEIR_CLEAR:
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
	for tries in 200:
		if out.size() >= count:
			break
		var a := rng.randf() * TAU
		var r := sqrt(rng.randf()) * maxf(radius - 0.035, 0.05)
		var x := cx + cos(a) * r
		var z := cz + sin(a) * r
		if absf(cos(a) * r) > radius or absf(sin(a) * r) > radius:
			continue
		var too_close := false
		for t: Dictionary in out:
			var p: Vector2 = t.pos
			if p.distance_to(Vector2(x, z)) < 0.075:
				too_close = true
				break
		if too_close:
			continue
		var yaw := rng.randf() * TAU
		var fit := fit_plane(map, x, z, TRACE_RADIUS, yaw, TRACE_SPAN, TRACE_MATCH)
		if not bool(fit.get("ok", false)):
			continue
		out.append({"pos": Vector2(x, z), "xf": fit.xf, "variant": out.size() % WORM_TRACES.size(),
			"yaw": yaw})
	return out


## 맵 전체의 지렁이 무리와 헛자리(게·짱뚱어 구멍). 같은 맵이면 늘 같다.
## 원소: {key, kind, pos(Vector2), xf, radius, traces[...]} / {key, kind, pos, xf, variant, mark}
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
		var key := _site_key("worm", x, z)
		var one := {"key": key, "kind": "worm", "pos": Vector2(x, z), "xf": fit.xf,
			"radius": radius, "traces": traces, "yaw": yaw,
			"clods": _clod_xfs(map, x, z, key)}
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


## 흙덩이 모형의 꼭짓점(장면 루트 기준). 뿔의 방향을 찾아 옆·아래로 기울이고
## 세로를 낮춘 뒤 가장 낮은 점만 3~4cm 묻도록 자리를 잡는다.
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


## 구덩이 옆에 놓을 흙덩이 두 개의 자세. 평평한 자리가 없으면 뺀다.
static func _clod_xfs(map: Node3D, x: float, z: float, key: String) -> Array:
	var out: Array = []
	var h := WormDig.stable_hash("clod|" + key)
	var base := fmod(float(h % 360), 360.0) * PI / 180.0
	for k in 2:
		for attempt in 5:
			var a := base + PI * float(k) + (float(k) * 0.7) + 0.35 * float(attempt)
			var rr := 0.33 + 0.03 * float(k) + 0.025 * float(attempt)
			var px := x + cos(a) * rr
			var pz := z + sin(a) * rr
			if not ground_ok(map, px, pz):
				continue
			var yaw := a + 0.6 * float(k)
			var fit := fit_plane(map, px, pz, 0.15, yaw, CLOD_SPAN, 0.012)
			if bool(fit.get("ok", false)):
				var ground_xf: Transform3D = fit.xf
				var scene_path: String = CLOD_SCENES[(h + k) % CLOD_SCENES.size()]
				var verts := _clod_vertices(scene_path)
				var top_dir := Vector2.RIGHT
				if not verts.is_empty():
					var max_y := -INF
					for v: Vector3 in verts:
						max_y = maxf(max_y, v.y)
					var top := Vector2.ZERO
					var n_top := 0
					for v: Vector3 in verts:
						if v.y >= max_y - 0.035:
							top += Vector2(v.x, v.z)
							n_top += 1
					if n_top > 0:
						top /= float(n_top)
					if top.length() > 0.01:
						top_dir = top.normalized()
				# Rotate about the horizontal axis square to the horn so the horn
				# tilts down and to the side, then flatten the model vertically.
				var axis := Vector3(-top_dir.y, 0.0, top_dir.x).normalized()
				var tilt_deg := 30.0 + 4.0 * float(posmod(h + k, 4))
				var rot := Basis(axis, -deg_to_rad(tilt_deg))
				var scale := Basis.from_scale(Vector3(1.0, CLOD_VERTICAL_SCALE, 1.0))
				var basis := ground_xf.basis * rot * scale
				var origin := ground_xf.origin
				if not verts.is_empty():
					var min_off := INF
					for v: Vector3 in verts:
						var wp: Vector3 = origin + basis * v
						min_off = minf(min_off, wp.y - visual_ground(wp.x, wp.z))
					if is_finite(min_off):
						origin.y += -CLOD_SINK - min_off
					else:
						origin.y -= CLOD_SINK
				else:
					origin.y -= CLOD_SINK
				var sunk := Transform3D(basis, origin)
				out.append({"xf": sunk, "ground_xf": ground_xf, "scene": scene_path,
					"sink": CLOD_SINK, "scale_y": CLOD_VERTICAL_SCALE, "tilt_deg": tilt_deg})
				break
	return out


# --- 흙 표식과 한 부모 -------------------------------------------------------------

func _sync_ground_height() -> void:
	if _ground_root == null or world == null or not world.has_method("height"):
		return
	var h := float(world.height(GROUND_REF.x, GROUND_REF.y))
	if not is_finite(h):
		return
	if not _has_base_ref:
		_base_ref_height = h
		_has_base_ref = true
	_ground_root.position.y = h - _base_ref_height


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


static func _mesh_from_arrays(verts: PackedVector3Array, normals: PackedVector3Array,
		indices: PackedInt32Array) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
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


func _colony_patch_mesh(site: Dictionary, key: String) -> ArrayMesh:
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
	return _mesh_of(verts, norms, cols, idx)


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


func _crab_ground_meshes(site: Dictionary, key: String) -> Dictionary:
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
	var smear := _mesh_of(verts, norms, cols, idx)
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
	return {"smear": smear, "pellets": _mesh_from_arrays(pv, pn, pi), "count": count,
		"min_r": min_r, "max_r": max_r, "span_deg": rad_to_deg(max_a - min_a)}


func _skipper_ground(site: Dictionary, key: String) -> Dictionary:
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
	return {"mesh": _mesh_of(verts, norms, cols, idx), "outer_radius": maxf(rx, rz) * 1.12}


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
	match str(site.kind):
		"worm":
			var mi := _mesh_instance("ColonyBlotch", _colony_patch_mesh(site, key),
				_ground_material("colony"))
			node.add_child(mi)
			meta = {"kind": "colony_blotch", "dark_min": COLONY_DARK.x, "dark_max": COLONY_DARK.y,
				"dark_tint": COLONY_TINT, "edge_bleed_cm": COLONY_EDGE_CM, "multiply_under": true}
		"crab":
			var d := _crab_ground_meshes(site, key)
			var smear := _mesh_instance("CrabFanSmear", d.smear as Mesh, _ground_material("crab"))
			node.add_child(smear)
			var pellets := _mesh_instance("CrabFanPellets", d.pellets as Mesh, _ground_material("pellet"), true)
			node.add_child(pellets)
			meta = {"kind": "crab_fan", "mud_linear": CRAB_MUD, "roughness": CRAB_ROUGH,
				"pellet_count": int(d.count), "radius_min": float(d.min_r), "radius_max": float(d.max_r),
				"fan_span_deg": float(d.span_deg)}
		"skipper":
			var d := _skipper_ground(site, key)
			var pad := _mesh_instance("SkipperPressedRim", d.mesh as Mesh, _ground_material("skipper"))
			node.add_child(pad)
			meta = {"kind": "skipper_ring", "mud_linear": SKIPPER_MUD, "roughness": SKIPPER_ROUGH,
				"smooth_roughness": SKIPPER_ROUGH, "pellet_count": 0,
				"outer_radius": float(d.outer_radius)}
	node.set_meta("worm_ground", meta)
	_ground_root.add_child(node)
	view["ground"] = node


static func _worm_slot(site: Dictionary, i: int) -> Dictionary:
	var center: Vector2 = site.pos
	var place_at := Vector2(0.100, -0.030) if i == 0 else Vector2(-0.085, 0.070)
	var yaw := 0.55 if i == 0 else 2.35
	var body := 0.11255131
	var head := center + place_at - Vector2(cos(yaw), sin(yaw)) * body * 0.5
	var gy := visual_ground(head.x, head.y) + 0.005
	return {"pos": Vector3(head.x, gy, head.y), "yaw": yaw}


static func _fragment_pose(site: Dictionary) -> Dictionary:
	var center: Vector2 = site.pos + Vector2(0.100, -0.030)
	var yaw := 0.90
	var body := 0.044
	var head := center - Vector2(cos(yaw), sin(yaw)) * body * 0.5
	var gy := visual_ground(head.x, head.y) + 0.006
	return {"pos": Vector3(head.x, gy, head.y), "yaw": yaw}


# --- 호수에 붙일 때 ---------------------------------------------------------------

func setup(owner_game, owner_world, owner_session) -> void:
	game = owner_game
	world = owner_world
	session = owner_session
	name = "TidalWorms"
	position = Vector3.ZERO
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
	_has_base_ref = false
	_sync_ground_height()
	_build_views()
	_place_box()
	_sync_wet_sky()
	_shown_day = -1


## 파낸 흙·흙덩이도 둘레 펄처럼 해 질 녘 하늘빛을 조금 받게, 맵 지면의 sky_fill을
## 재질 셰이더의 wet_sky로 옮긴다. 낮에는 거의 0이라 흙 색은 그대로다.
var _wet_sky_mats: Array = []
var _wet_sky := Vector3(-1.0, -1.0, -1.0)

func _sync_wet_sky() -> void:
	if world == null:
		return
	var mud = world.get("_mud")
	if not (mud is ShaderMaterial):
		return
	var fill = (mud as ShaderMaterial).get_shader_parameter("sky_fill")
	if not (fill is Vector3):
		return
	var want: Vector3 = fill
	if want.is_equal_approx(_wet_sky):
		return
	_wet_sky = want
	if _wet_sky_mats.is_empty():
		for path: String in [DIR + "clods/MudFinish.tres", DIR + "pit/cut_scoop.tres",
				DIR + "pit/cut_slump.tres", DIR + "pit/fill_crumb.tres"]:
			var mat := load(path) as ShaderMaterial
			if mat != null:
				_wet_sky_mats.append(mat)
	for mat: ShaderMaterial in _wet_sky_mats:
		mat.set_shader_parameter("wet_sky", _wet_sky)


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


func _build_views() -> void:
	for one: Dictionary in sites:
		var key := str(one.key)
		var holder := Node3D.new()
		holder.name = "Site_" + key.replace(":", "_")
		holder.position = Vector3.ZERO
		_ground_root.add_child(holder)
		var view := {"node": holder, "site": one, "marks": [], "pit": null, "fill": null,
			"clods": [], "clod_shadows": [], "clod_shadow_meshes": [], "worms": [], "zoom": one.xf,
			"ground": null, "fragment": null, "fragment_ttl": 0.0, "worm_slots": [], "fragment_pose": {}}
		if one.kind == "worm":
			view.worm_slots = [_worm_slot(one, 0), _worm_slot(one, 1)]
			view.fragment_pose = _fragment_pose(one)
			var shadow_meshes: Array = []
			for c: Dictionary in one.get("clods", []):
				shadow_meshes.append(_shadow_mesh(c.get("ground_xf", c.xf)))
			view.clod_shadow_meshes = shadow_meshes
			for t: Dictionary in one.traces:
				var m := _add_mark(view, WORM_TRACES[int(t.variant) % WORM_TRACES.size()], t.xf, "trace", key)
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
	_hoe = null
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
	var cached_shadows: Array = view.get("clod_shadow_meshes", [])
	var k := 0
	for c: Dictionary in site.get("clods", []):
		if not ResourceLoader.exists(str(c.scene), "PackedScene"):
			continue
		var node := _make_pit_node(view, str(c.scene), c.xf, "clod", key)
		if node != null:
			node.set_meta("worm_sunk_m", float(c.get("sink", CLOD_SINK)))
			node.set_meta("worm_scale_y", float(c.get("scale_y", CLOD_VERTICAL_SCALE)))
			node.set_meta("horn_tilt_deg", float(c.get("tilt_deg", 0.0)))
			view.clods.append(node)
			var shadow_mesh: Mesh = null
			if k < cached_shadows.size():
				shadow_mesh = cached_shadows[k] as Mesh
			else:
				shadow_mesh = _shadow_mesh(c.get("ground_xf", c.xf))
			var shadow := _mesh_instance("ClodShadow_%d" % view.clods.size(),
				shadow_mesh, _ground_material("shadow"))
			shadow.set_meta("worm_role", "clod_shadow")
			shadow.set_meta("worm_site", key)
			_ground_root.add_child(shadow)
			view.clod_shadows.append(shadow)
		k += 1


func _free_node(node: Variant) -> void:
	if node != null and is_instance_valid(node):
		(node as Node).queue_free()


func _clear_transient(view: Dictionary) -> void:
	_free_node(view.pit)
	view.pit = null
	_free_node(view.fill)
	view.fill = null
	_clear_clods(view)


func _free_fragment(view: Dictionary) -> void:
	_free_node(view.fragment)
	view.fragment = null
	view.fragment_ttl = 0.0


func _show_fragment(key: String) -> void:
	if not _views.has(key):
		return
	var view: Dictionary = _views[key]
	if view.fragment != null and is_instance_valid(view.fragment):
		(view.fragment as Node3D).visible = true
		view.fragment_ttl = 3.0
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
	var pose: Dictionary = view.fragment_pose
	node.transform = Transform3D(Basis(Vector3.UP, float(pose.yaw)), pose.pos as Vector3)
	_ground_root.add_child(node)
	view.fragment = node
	view.fragment_ttl = 3.0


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
	for m: Variant in view.marks:
		if m != null and is_instance_valid(m):
			(m as Node3D).visible = not disturbed
	# The wet mud coat stays under the pit/fill as the fresh soil halo so the
	# turned rim and crumb heap blend into the surrounding flat instead of
	# ending on a hard edge.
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
	var variant := int(WormDig.stable_hash("pit|" + key)) & 0x7fffffff
	var pit_xf: Transform3D = site.get("pit_xf", site.xf)
	if pit_on and view.pit == null:
		var scene_path: String = PIT_OPEN[variant % PIT_OPEN.size()]
		view.pit = _make_pit_node(view, scene_path, pit_xf, "pit", key)
	if pit_on and view.fill != null:
		_free_node(view.fill)
		view.fill = null
	if not pit_on and view.pit != null:
		_free_node(view.pit)
		view.pit = null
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


## 드러난 지렁이 모형을 session.reveals에 맞춘다. 자리 높이는 만들 때 한 번
## 재어 view.worm_slots에 두므로 매 프레임 height를 다시 부르지 않는다.
func _refresh_worms(key: String) -> void:
	if not _views.has(key):
		return
	var view: Dictionary = _views[key]
	var site: Dictionary = view.site
	var list: Array = session.reveals.get(key, [])
	var need := list.size()
	var have: Array = view.worms
	while have.size() > need:
		var old: Variant = have.pop_back()
		_free_node(old)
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
		have.append(node)
	view.worms = have
	var phase := float(Time.get_ticks_msec()) * 0.001
	for i in have.size():
		var node: Node3D = have[i]
		if node == null or not is_instance_valid(node):
			continue
		node.visible = true
		var w: Dictionary = list[i]
		var slot: Dictionary
		if i < (view.worm_slots as Array).size():
			slot = view.worm_slots[i]
		else:
			slot = _worm_slot(site, i)
		var lifted := 0.0
		if i == 0 and key == session.current_key and session.phase == "watch" and session.hold:
			lifted = session.progress * 0.055
		node.transform = Transform3D(Basis(Vector3.UP, float(slot.yaw)),
			(slot.pos as Vector3) + Vector3(0.0, lifted, 0.0))
		if node.has_method("set_wiggle"):
			var hurry := clampf(1.0 - float(w.get("left", 4.0)) / maxf(float(w.get("max", 4.0)), 0.1), 0.0, 1.0)
			node.call("set_wiggle", phase * (2.2 + 1.5 * hurry) + float(i) * 1.7, 0.0038)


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
		if d <= best_d and absf(at.y - float((site.xf as Transform3D).origin.y)) < 1.8:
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
	_sync_wet_sky()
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
				_refresh_worms(key_before)
				_show_fragment(key_before)
	if day != _shown_day:
		_refresh_day(day, false)
	# 모형 맞춤.
	var phase_now := float(Time.get_ticks_msec()) * 0.001
	for one: Dictionary in sites:
		var key := str(one.key)
		var view: Dictionary = _views[key]
		if view.fragment != null:
			if not is_instance_valid(view.fragment):
				view.fragment = null
				view.fragment_ttl = 0.0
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
	_hand_rig.visible = false


func _refresh_rig() -> void:
	if session == null:
		return
	var active: bool = session.phase in ["raised", "digging", "watch", "dug", "filling"]
	if not active:
		if _hand_rig != null and _hand_rig.visible:
			_hand_rig.visible = false
			if _hoe != null:
				_hoe.visible = false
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
