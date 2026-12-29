extends "res://tools/CheckedTree.gd"
## CI: (?m)^WORM_DIG_TRIAL: [1-9]\d* checks, 0 failures$
## 노을 갯골 갯지렁이 캐기: 순수 규칙(WormDig), 실제 스캔 지형의 자리와 모형
## 접지(±1 cm), 통·토막·날짜, 미끼 효과와 Lake 안에서의 실제 입력(E·왼쪽
## 누르기·마우스 내리기)을 시험한다. 세이브는 user://의 새 임시 폴더에만 쓴다.

const WormDig := preload("res://scripts/fishing/WormDig.gd")
const TidalWorms := preload("res://maps/TidalWorms.gd")
const MapCatalog := preload("res://maps/MapCatalog.gd")
const Shape := preload("res://maps/photoreal/TidalShape.gd")
const GameClock := preload("res://scripts/fishing/GameClock.gd")
const Baits := preload("res://scripts/fishing/Baits.gd")
const BiteModel := preload("res://scripts/fishing/BiteModel.gd")
const WeatherLook := preload("res://maps/photoreal/WeatherLook.gd")
const AnglerHand := preload("res://assets/AnglerHand.gd")
const AnglerHands := preload("res://assets/AnglerHands.gd")
const LAKE := preload("res://Lake.tscn")
const DT := 1.0 / 60.0
const DIG_DAY := 300
const DIG_MINUTE := 900.0
const LOW_MINUTE := 1010.0
const HIGH_MINUTE := 680.0
const GROUND_TOL := 0.01
const MOUSE_STEP := 6.0


class HeightStub extends RefCounted:
	var value := 0.0
	func height(_x: float, _z: float) -> float:
		return value

var checks := 0
var failures := 0
var folder := ""
var map: Node3D
var worms: TidalWorms
var sites: Array = []
var session: WormDig.Session


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("WORM_DIG_FAIL: ", what)


func steps(n: int) -> void:
	for i in n:
		await physics_frame


func _remove_tree(path: String) -> void:
	if not DirAccess.dir_exists_absolute(path):
		return
	for f in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(f))
	for d in DirAccess.get_directories_at(path):
		_remove_tree(path.path_join(d))
	DirAccess.remove_absolute(path)


func run() -> void:
	folder = "user://worm-trial-" + Crypto.new().generate_random_bytes(8).hex_encode()
	DirAccess.make_dir_absolute(folder)
	rules()
	await map_and_views()
	await lake_case()
	TidalWorms._sites_cache = []
	TidalWorms._sites_map_id = 0
	TidalWorms._sites_ready = false
	_remove_tree(folder)
	print("WORM_DIG_TRIAL: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)


# --- 순수 규칙 ---------------------------------------------------------------------

func _key_with_count(day: int, want: int, skip: Array = []) -> String:
	for k in 400:
		var key := "probe:%d" % k
		if key in skip:
			continue
		if WormDig.dig_count(key, day) >= want:
			return key
	return "probe:none"


func _dig(s: WormDig.Session, key: String, kind: String, day: int, minute: float, hold_s := 1.0) -> String:
	s.interact(key, kind, day, minute)
	s.mouse_down()
	var ev := ""
	var t := 0.0
	while t < hold_s and ev != "dug":
		ev = s.update(DT, day, minute, 0.0)
		t += DT
	return ev


func rules() -> void:
	check(WormDig.PLACE == "tidal_flat" and WormDig.BAIT == "worm" and WormDig.MAX_KEPT == 12
		and is_equal_approx(WormDig.DIG_S, 0.9) and is_equal_approx(WormDig.FILL_S, 0.8)
		and is_equal_approx(WormDig.REACH, 1.2), "place, bait, twelve, 0.9 s, 0.8 s, 1.2 m")
	check(WormDig.HIDE_S.x >= 4.0 and WormDig.HIDE_S.y <= 7.0 and WormDig.HIDE_S.x < WormDig.HIDE_S.y,
		"revealed worms hide in 4-7 s")
	# Tide window around the fixed 290-minute low: 170..350 (02:50..05:50), night excluded.
	check(WormDig.can_dig(890.0) and WormDig.can_dig(1069.9), "2 hours before low through the last minute before flood")
	check(not WormDig.can_dig(889.9) and not WormDig.can_dig(1070.0), "before 2 hours and at flood start are closed")
	check(WormDig.can_dig(300.0) and WormDig.can_dig(349.9) and not WormDig.can_dig(350.0),
		"dawn part of the window opens at 05:00 and closes at the 05:50 flood")
	check(not WormDig.can_dig(200.0) and not WormDig.can_dig(290.0), "night is closed even inside the tide window")
	check(WormDig.can_dig(1040.0) and not WormDig.can_dig(1180.0) and not WormDig.can_dig(500.0)
		and not WormDig.can_dig(NAN), "dusk is open; night and the rest of the day are closed")
	# Water rule: only ground more than 2 cm above water level 0 may be dug.
	check(is_equal_approx(WormDig.DRY_ABOVE, 0.02) and WormDig.ground_dry(0.021)
		and not WormDig.ground_dry(0.02) and not WormDig.ground_dry(0.0)
		and not WormDig.ground_dry(-0.05) and not WormDig.ground_dry(NAN),
		"only ground more than 2 cm above the water surface can be dug")
	var wet := WormDig.Session.new()
	check(not wet.interact("k:wet", "worm", DIG_DAY, DIG_MINUTE, 0.02) and wet.phase == "idle"
		and not wet.interact("k:wet", "worm", DIG_DAY, DIG_MINUTE, 0.019) and wet.phase == "idle",
		"a submerged or 2 cm site refuses E and stays idle")
	check(wet.interact("k:dry", "worm", DIG_DAY, DIG_MINUTE, 0.021) and wet.phase == "raised",
		"21 mm above water is dry enough to raise the hoe")
	# Days.
	var fresh := {}
	var open := {"dug_day": DIG_DAY, "filled_day": -1}
	var filled := {"dug_day": DIG_DAY, "filled_day": DIG_DAY}
	check(WormDig.site_ready(fresh, DIG_DAY), "a never-dug place is ready")
	check(not WormDig.site_ready(filled, DIG_DAY) and WormDig.site_ready(filled, DIG_DAY + 1),
		"a filled place comes back the next day")
	check(not WormDig.site_ready(open, DIG_DAY + 1) and not WormDig.site_ready(open, DIG_DAY + 2)
		and WormDig.site_ready(open, DIG_DAY + 3), "an unfilled pit stays empty for three days")
	check(WormDig.pit_visible(open, DIG_DAY) and WormDig.pit_visible(open, DIG_DAY + 2)
		and not WormDig.pit_visible(open, DIG_DAY + 3) and not WormDig.pit_visible(filled, DIG_DAY),
		"the open pit shows until its third day; a filled one never shows as open")
	check(WormDig.fill_visible(filled, DIG_DAY) and not WormDig.fill_visible(filled, DIG_DAY + 1)
		and not WormDig.fill_visible(open, DIG_DAY), "the filled mound shows only on its day")
	# Deterministic dig count and hide time.
	var seen := {}
	var stable := true
	for i in 30:
		var k := "probe:%d" % i
		var n := WormDig.dig_count(k, DIG_DAY)
		seen[n] = int(seen.get(n, 0)) + 1
		if n < 0 or n > 2 or n != WormDig.dig_count(k, DIG_DAY):
			stable = false
		for j in n:
			var h := WormDig.hide_seconds(k, DIG_DAY, j)
			if h < 4.0 - 0.001 or h > 7.0 + 0.001 or not is_equal_approx(h, WormDig.hide_seconds(k, DIG_DAY, j)):
				stable = false
	check(stable and seen.has(0) and seen.has(1) and seen.has(2),
		"digs give 0-2 worms deterministically and hide times 4-7 s: %s" % str(seen))
	# Bait effects.
	check(is_equal_approx(WormDig.wait_scale("whole"), 0.92) and is_equal_approx(WormDig.wait_scale("fragment"), 1.0),
		"whole dug worm shortens the wait by 8%; a torn piece does not")
	var favor_ok := true
	for id: String in WormDig.FAVOR:
		if not is_equal_approx(WormDig.share_factor(id, "whole"), 1.3) or not is_equal_approx(WormDig.share_factor(id, "fragment"), 1.0):
			favor_ok = false
	check(favor_ok and is_equal_approx(WormDig.share_factor("channel_catfish", "whole"), 1.0)
		and is_equal_approx(WormDig.share_factor("munjeolmangduk", ""), 1.0),
		"gobies and mullet take 1.3x from a whole dug worm only")
	check(WormDig.basket_text(7) == "캔 갯지렁이 7" and WormDig.basket_text(0) == "캔 갯지렁이 0", "chip words")
	# Session: raising, digging, a zero-worm pit, filling.
	var s := WormDig.Session.new()
	check(s.total() == 0 and s.phase == "idle" and s.reserve() == "", "a fresh session is empty")
	var zero_key := ""
	for k in 400:
		var key := "probe:%d" % k
		if WormDig.dig_count(key, DIG_DAY) == 0:
			zero_key = key
			break
	check(not zero_key.is_empty(), "a key with a zero-worm dig exists")
	check(s.interact(zero_key, "worm", DIG_DAY, DIG_MINUTE) and s.phase == "raised", "E raises the hoe")
	check(s.mouse_down() and s.phase == "digging", "left held starts turning the soil")
	var half := s.update(0.4, DIG_DAY, DIG_MINUTE, 0.0)
	check(half != "dug" and s.phase == "digging", "before 0.9 s the soil is not turned")
	var done := s.update(0.51, DIG_DAY, DIG_MINUTE, 0.0)
	check(done == "dug" and s.phase == "dug" and s.worms_left(zero_key) == 0,
		"after 0.9 s the soil is turned and this spot has no worm")
	var rec := s.record(zero_key)
	check(int(rec.get("dug_day", -1)) == DIG_DAY and int(rec.get("filled_day", -99)) == -1,
		"the dug spot is recorded open on its day")
	# Releasing before 0.9 s puts the hoe back up.
	var s2 := WormDig.Session.new()
	s2.interact("k:release", "worm", DIG_DAY, DIG_MINUTE)
	s2.mouse_down()
	s2.update(0.5, DIG_DAY, DIG_MINUTE, 0.0)
	s2.mouse_up()
	check(s2.phase == "raised" and s2.progress == 0.0, "letting go before 0.9 s leaves the soil unturned")
	# Fill with E, 0.8 s.
	check(s.interact(zero_key, "worm", DIG_DAY, DIG_MINUTE) and s.phase == "filling", "E again starts filling the open pit")
	var fill_ev := s.update(0.4, DIG_DAY, DIG_MINUTE, 0.0)
	check(fill_ev != "filled" and s.phase == "filling", "filling takes the full 0.8 s")
	fill_ev = s.update(0.41, DIG_DAY, DIG_MINUTE, 0.0)
	check(fill_ev == "filled" and s.phase == "idle", "after 0.8 s the spot is filled")
	rec = s.record(zero_key)
	check(int(rec.get("filled_day", -1)) == DIG_DAY, "the filled day is recorded")
	# Decoy: crab or mudskipper hole turns only soil.
	var s3 := WormDig.Session.new()
	var dec_ev := _dig(s3, "crab:0", "crab", DIG_DAY, DIG_MINUTE, 1.0)
	check(dec_ev == "dug" and s3.worms_left("crab:0") == 0 and s3.phase == "dug" and s3.total() == 0,
		"a decoy hole turns only soil and gives no worm")
	# Pull: too fast snaps, too slow hides, in-band brings it in.
	var fast_key := _key_with_count(DIG_DAY, 1, [])
	var slow_key := _key_with_count(DIG_DAY, 1, [fast_key])
	var good_key := _key_with_count(DIG_DAY, 1, [fast_key, slow_key])
	check(fast_key != "probe:none" and slow_key != "probe:none" and good_key != "probe:none",
		"three probe spots with at least one worm")
	var sf := WormDig.Session.new()
	_dig(sf, fast_key, "worm", DIG_DAY, DIG_MINUTE, 1.0)
	check(sf.phase == "watch" and sf.worms_left(fast_key) >= 1, "a dig with worms reveals them")
	sf.mouse_down()
	var snap_ev := sf.update(DT, DIG_DAY, DIG_MINUTE, WormDig.PULL_FAST + 0.15)
	check(snap_ev == "snap" and sf.torn == 1 and sf.whole == 0, "too fast a pull snaps one piece (torn, not whole)")
	check(sf.worms_left(fast_key) == WormDig.dig_count(fast_key, DIG_DAY) - 1, "the snapped worm is gone")
	var ss := WormDig.Session.new()
	_dig(ss, slow_key, "worm", DIG_DAY, DIG_MINUTE, 1.0)
	ss.mouse_down()
	var hid := false
	for i in 200:
		var ev := ss.update(DT, DIG_DAY, DIG_MINUTE, WormDig.PULL_SLOW * 0.4)
		if ev == "hide":
			hid = true
			break
	check(hid and ss.whole == 0 and ss.torn == 0 and ss.worms_left(slow_key) == 0,
		"holding too slowly lets the worm hide and gains nothing")
	var sg := WormDig.Session.new()
	_dig(sg, good_key, "worm", DIG_DAY, DIG_MINUTE, 1.0)
	sg.mouse_down()
	var t := 0.0
	var caught := false
	while t < WormDig.PULL_S + 0.3:
		var ev := sg.update(DT, DIG_DAY, DIG_MINUTE, 0.30)
		t += DT
		if ev == "catch":
			caught = true
			break
	check(caught and sg.whole == 1 and sg.torn == 0, "pulling gently in the right speed band brings one whole worm in")
	# Letting go pauses the pull; the worm does not slip far while watched.
	var sr := WormDig.Session.new()
	var pause_key := _key_with_count(DIG_DAY, 1, [fast_key, slow_key, good_key])
	_dig(sr, pause_key, "worm", DIG_DAY, DIG_MINUTE, 1.0)
	sr.mouse_down()
	sr.update(DT, DIG_DAY, DIG_MINUTE, 0.30)
	var prog := sr.progress
	sr.mouse_up()
	sr.update(DT, DIG_DAY, DIG_MINUTE, 0.0)
	check(sr.progress == prog and sr.whole == 0, "letting go of the button stops the pull")
	# Basket cap and single use.
	var sb := WormDig.Session.new()
	var added := 0
	for i in 20:
		if sb.add_whole():
			added += 1
	check(added == 12 and sb.total() == 12 and not sb.add_whole() and not sb.add_torn(),
		"the basket takes twelve and refuses a thirteenth")
	var su := WormDig.Session.new()
	su.whole = 2
	su.torn = 1
	check(su.reserve() == "whole", "a whole dug worm is put on the hook before a torn one")
	su.use("whole")
	check(su.whole == 1 and su.torn == 1, "a whole worm is used up at one bite")
	su.use("whole")
	check(su.whole == 0 and su.torn == 1 and su.reserve() == "fragment", "then only the torn piece is left")
	su.use("fragment")
	check(su.total() == 0 and su.reserve() == "", "a torn piece is also used once")
	su.whole = 1
	check(su.reserve() == "whole" and su.whole == 1, "reserving does not take it before a bite")
	su.clear_basket()
	check(su.total() == 0 and su.reserve() == "", "leaving the map empties the basket")
	# Leaving a place keeps the pit and its day state.
	var sl := WormDig.Session.new()
	_dig(sl, zero_key, "worm", DIG_DAY, DIG_MINUTE, 1.0)
	sl.leave()
	check(sl.phase == "idle" and not WormDig.site_ready(sl.record(zero_key), DIG_DAY)
		and WormDig.site_ready(sl.record(zero_key), DIG_DAY + 3)
		and sl.interact(zero_key, "worm", DIG_DAY + 1, DIG_MINUTE),
		"walking away leaves the open pit as it stands; E fills it when back")


# --- 실제 스캔 지형의 자리와 모형 ---------------------------------------------------

func _make_map() -> Node3D:
	# The plain build in headless uses the same TidalShape ground, rills and pools
	# as the Forward+ scan; the scanned terrain mesh height is
	# TidalWorms.scanned_drawn_height and the near mud height visual_ground.
	var m: Node3D = MapCatalog.create("tidal_flat")
	root.add_child(m)
	await process_frame
	return m


func _point_states(node: Node3D) -> Dictionary:
	var pts: Array[Vector3] = []
	var cands: Array = node.find_children("*", "MeshInstance3D", true, false)
	if node is MeshInstance3D:
		cands.append(node)
	for n: Node in cands:
		var mi := n as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			var arr: Array = mi.mesh.surface_get_arrays(s)
			var vv: Variant = arr[Mesh.ARRAY_VERTEX]
			if not vv is PackedVector3Array:
				continue
			var xf := mi.global_transform
			for v: Vector3 in (vv as PackedVector3Array):
				pts.append(xf * v)
	if pts.is_empty():
		return {}
	var min_y := INF
	for p: Vector3 in pts:
		min_y = minf(min_y, p.y)
	var origin := node.global_position
	var rmax := 0.0
	for p: Vector3 in pts:
		rmax = maxf(rmax, Vector2(p.x - origin.x, p.z - origin.z).length())
	return {"pts": pts, "min_y": min_y, "rmax": rmax,
		"origin": Vector2(origin.x, origin.z)}


## 가장 낮은 점과 바깥 가장자리가 그려진 지면(지형 메시 높이와 TidalMud 근접
## 지면 높이 둘 다)에서 ±1 cm 안인가.
func _ground_check(node: Node3D, label: String) -> void:
	var st := _point_states(node)
	check(not st.is_empty(), "%s has mesh points" % label)
	if st.is_empty():
		return
	var pts: Array[Vector3] = st.pts
	var min_y: float = st.min_y
	var worst_low_drawn := 0.0
	var worst_low_vis := 0.0
	var worst_edge_drawn := 0.0
	var worst_edge_vis := 0.0
	var edge_n := 0
	var center: Vector2 = st.origin
	var rmax: float = st.rmax
	var seen_low := 0
	for p: Vector3 in pts:
		var dh := TidalWorms.scanned_drawn_height(p.x, p.z)
		var vh := TidalWorms.visual_ground(p.x, p.z)
		if p.y <= min_y + 0.0015:
			worst_low_drawn = maxf(worst_low_drawn, absf(p.y - dh))
			worst_low_vis = maxf(worst_low_vis, absf(p.y - vh))
			seen_low += 1
		var r := Vector2(p.x - center.x, p.z - center.y).length()
		if r >= rmax - 0.002:
			edge_n += 1
			worst_edge_drawn = maxf(worst_edge_drawn, absf(p.y - dh))
			worst_edge_vis = maxf(worst_edge_vis, absf(p.y - vh))
	check(worst_low_drawn <= GROUND_TOL and worst_low_vis <= GROUND_TOL,
		"%s lowest point (%.1f mm off drawn, %.1f mm off near ground; %d verts)" % [label, worst_low_drawn * 1000.0, worst_low_vis * 1000.0, seen_low])
	check(edge_n > 0 and worst_edge_drawn <= GROUND_TOL and worst_edge_vis <= GROUND_TOL,
		"%s outer edge (%.1f mm off drawn, %.1f mm off near ground; %d verts)" % [label, worst_edge_drawn * 1000.0, worst_edge_vis * 1000.0, edge_n])


func _ground_material(node: Variant) -> ShaderMaterial:
	if node == null or not is_instance_valid(node):
		return null
	for m: Node in (node as Node).find_children("*", "MeshInstance3D", true, false):
		var mat := (m as MeshInstance3D).material_override
		if mat is ShaderMaterial:
			return mat as ShaderMaterial
	return null


func _lum(v: Vector3) -> float:
	return 0.2126 * v.x + 0.7152 * v.y + 0.0722 * v.z


## Relative luminance of a linear albedo against TidalMud's wet mud base under
## the hour's warm light (WeatherLook.HOURS), used for day and dusk contrast.
func _mud_contrast(patch: Vector3, period: String) -> float:
	var warm: Color = WeatherLook.HOURS[period]["warm"]
	var base: Color = Color(0.315, 0.305, 0.290).srgb_to_linear()
	var ground := Vector3(base.r * warm.r, base.g * warm.g, base.b * warm.b)
	var lit := Vector3(patch.x * warm.r, patch.y * warm.g, patch.z * warm.b)
	return _lum(ground) / maxf(_lum(lit), 0.000001)


func map_and_views() -> void:
	map = await _make_map()
	check(TidalWorms.models_ready(), "the delivered worm models are all there")
	var wmet: Dictionary = TidalWorms._worm_metrics(TidalWorms.WORM_WHOLE)
	check((wmet.get("centerline") as PackedVector3Array).size() == 65 and absf(float(wmet.get("length", 0.0)) - 0.1577) < 0.003 \
		and FileAccess.get_file_as_string("res://maps/TidalWorms.gd").find("112.55") < 0,
		"worm length and its 65-point COLOR.r centerline are measured from the R2 mesh")
	check(ResourceLoader.exists(TidalWorms.DRAGGED_FIELD, "PackedScene") \
		and ResourceLoader.exists("res://assets/photoreal/tidal_worms/worm/models/ragworm_whole_lod1.glb") \
		and ResourceLoader.exists("res://assets/photoreal/tidal_worms/pit/cut_scoop_lod1.glb") \
		and not ResourceLoader.exists("res://assets/photoreal/tidal_worms/clods/MudHeight.png") \
		and not ResourceLoader.exists("res://assets/photoreal/tidal_worms/clods/MudOxidation.png") \
		and not ResourceLoader.exists("res://assets/photoreal/tidal_worms/clods/MudRoughness.png"),
		"R2 LOD/DraggedField assets are present and the unused old clod textures are gone")
	var rng_state: int = map._construction_rng.state
	var seed_before := 98765
	seed(seed_before)
	randi()
	var roll_next := randi()
	seed(seed_before)
	randi()
	sites = TidalWorms.find_sites(map)
	check(map._construction_rng.state == rng_state, "finding worm places draws nothing from the map construction stream")
	check(randi() == roll_next, "nor from the global random stream")
	var again := TidalWorms.find_sites(map)
	check(str(again) == str(sites), "finding them again gives the same places")
	TidalWorms._sites_ready = false
	var fresh_sites := TidalWorms.find_sites(map)
	check(str(fresh_sites) == str(sites), "recomputing from the terrain gives the same places")
	# Counts and shapes.
	var colonies: Array = sites.filter(func(s: Dictionary) -> bool: return s.kind == "worm")
	var crab: Array = sites.filter(func(s: Dictionary) -> bool: return s.kind == "crab")
	var skipper: Array = sites.filter(func(s: Dictionary) -> bool: return s.kind == "skipper")
	check(colonies.size() >= 14 and colonies.size() <= 20, "14-20 worm colonies: %d" % colonies.size())
	check(sites.size() - colonies.size() >= int(colonies.size() * 1.5) and sites.size() - colonies.size() <= int(colonies.size() * 2.5),
		"decoy holes are about twice the colonies: %d vs %d" % [sites.size() - colonies.size(), colonies.size()])
	check(crab.size() > 0 and skipper.size() > 0, "both crab holes and mudskipper pairs are scattered (%d crab, %d skipper)" % [crab.size(), skipper.size()])
	var keys := {}
	var shape_ok := true
	var trace_bad := 0
	var min_colony_gap := 999.0
	for c: Dictionary in colonies:
		var p: Vector2 = c.pos
		var key := str(c.key)
		if keys.has(key):
			shape_ok = false
		keys[key] = true
		if float(c.radius) < WormDig.CLUSTER_RADIUS.x - 0.001 or float(c.radius) > WormDig.CLUSTER_RADIUS.y + 0.001:
			shape_ok = false
		var tr: Array = c.traces
		if tr.size() < WormDig.TRACES.x or tr.size() > WormDig.TRACES.y:
			shape_ok = false
		for t: Dictionary in tr:
			var tp: Vector2 = t.pos
			if tp.distance_to(p) > float(c.radius) + 0.001:
				shape_ok = false
			if TidalWorms.WORM_TRACES.find(TidalWorms.WORM_TRACES[int(t.variant) % TidalWorms.WORM_TRACES.size()]) < 0:
				shape_ok = false
			for t2: Dictionary in tr:
				if t != t2 and tp.distance_to(t2.pos) < 0.001:
					trace_bad += 1
		for c2: Dictionary in colonies:
			if c != c2:
				min_colony_gap = minf(min_colony_gap, p.distance_to(c2.pos))
	for d: Dictionary in sites:
		if d.kind != "worm":
			var key := str(d.key)
			if keys.has(key):
				shape_ok = false
			keys[key] = true
			if d.kind == "crab" and TidalWorms.CRAB_MARKS.find(str(d.mark)) < 0:
				shape_ok = false
			if d.kind == "skipper" and TidalWorms.SKIPPER_MARKS.find(str(d.mark)) < 0:
				shape_ok = false
	check(shape_ok and trace_bad == 0, "every colony has 9-14 distinct cast rings inside a 30-50 cm radius")
	# Ragworm cast rings: 14-28 mm across with a 4-8 mm dark centre hole, three
	# shapes mixed, tilted and turned differently, all fully inside the stain.
	var trace_detail_ok := true
	var trace_detail_note := ""
	var variants_seen := {}
	var sizes_lo := 99.0
	var sizes_hi := 0.0
	var holes_lo := 99.0
	var holes_hi := 0.0
	var tilts_seen := {}
	var rolls_seen := {}
	for c: Dictionary in colonies:
		var edge := clampf(float(c.radius), TidalWorms.COLONY_RADIUS.x, TidalWorms.COLONY_RADIUS.y)
		var col_tilts := {}
		var col_rolls := {}
		for t: Dictionary in c.traces:
			var sz := float(t.get("size", 0.0))
			var hole := float(t.get("hole", 0.0))
			var tl := float(t.get("tilt_deg", 0.0))
			var rl := float(t.get("roll", 0.0))
			sizes_lo = minf(sizes_lo, sz)
			sizes_hi = maxf(sizes_hi, sz)
			holes_lo = minf(holes_lo, hole)
			holes_hi = maxf(holes_hi, hole)
			variants_seen[int(t.variant) % TidalWorms.WORM_TRACES.size()] = true
			tilts_seen[snappedf(tl, 0.5)] = true
			rolls_seen[snappedf(rl, 0.1)] = true
			col_tilts[snappedf(tl, 0.5)] = true
			col_rolls[snappedf(rl, 0.1)] = true
			if sz < 0.014 - 0.0001 or sz > 0.028 + 0.0001 or tl < 0.0 or tl > 20.0:
				trace_detail_ok = false
				trace_detail_note = "size/tilt %s" % str(t)
			if hole < 0.004 - 0.0001 or hole > 0.008 + 0.0001:
				trace_detail_ok = false
				trace_detail_note = "hole %s" % str(t)
			var tp: Vector2 = t.pos
			if tp.distance_to(c.pos) + sz * 0.55 > edge * 0.86 + 0.0005:
				trace_detail_ok = false
				trace_detail_note = "outside stain at %s" % str(tp)
		if col_tilts.size() < 2 or col_rolls.size() < 2:
			trace_detail_ok = false
			trace_detail_note = "same tilt/roll in one colony"
	if variants_seen.size() != TidalWorms.WORM_TRACES.size() or tilts_seen.size() < 4 or rolls_seen.size() < 6:
		trace_detail_ok = false
		trace_detail_note = "variants %d tilts %d rolls %d" % [variants_seen.size(), tilts_seen.size(), rolls_seen.size()]
	check(trace_detail_ok and sizes_lo >= 0.014 - 0.0001 and sizes_hi <= 0.028 + 0.0001 \
			and holes_lo >= 0.004 - 0.0001 and holes_hi <= 0.008 + 0.0001,
		"traces mix 3 kinds of 14-28 mm cast rings (%.0f-%.0f mm) with 4-8 mm dark holes (%.1f-%.1f mm), varied tilt/turn inside the stain%s" % [
			sizes_lo * 1000.0, sizes_hi * 1000.0, holes_lo * 1000.0, holes_hi * 1000.0,
			"" if trace_detail_ok else ": " + trace_detail_note])
	check(min_colony_gap >= TidalWorms.COLONY_GAP - 0.01, "colonies sit at least %.1f m apart: %.2f m" % [TidalWorms.COLONY_GAP, min_colony_gap])
	# Terrain rules.
	var rule_ok := true
	var bad_rule := ""
	for s: Dictionary in sites:
		var p: Vector2 = s.pos
		var why := ""
		if p.x * p.x + p.y * p.y > pow(map.walk_radius - TidalWorms.WALK_MARGIN + 0.01, 2.0): why = "walk"
		elif p.y > TidalWorms.LAND_Z: why = "land"
		elif p.distance_to(Shape.WEIR_AT) < Shape.WEIR_SPILL_OUT + WormDig.CLUSTER_RADIUS.y - 0.001: why = "weir"
		elif absf(p.x) < 9.2 and p.y > 13.0: why = "apron"
		elif p.y > -36.0 and p.y < 20.0 and absf(p.x - (24.0 + p.y * 0.12)) <= 2.2: why = "walkway"
		elif TidalWorms._in_hull(p.x, p.y, 1.5): why = "boat"
		elif Shape.shore(p.x, p.y) < TidalWorms.SHORE_MIN: why = "waterline"
		elif Shape.height(p.x, p.y) < TidalWorms.HEIGHT_RANGE.x or Shape.height(p.x, p.y) > TidalWorms.HEIGHT_RANGE.y: why = "height"
		elif Shape.cut(p.x, p.y) > TidalWorms.CUT_MAX: why = "runnel"
		elif TidalWorms._rill_depth(p.x, p.y) > TidalWorms.RILL_MAX: why = "rill"
		elif TidalWorms._dry_margin(p.x, p.y) < TidalWorms.DRY_MIN: why = "pool"
		elif Shape.marsh(p.x, p.y) > TidalWorms.MARSH_MAX: why = "marsh"
		if not why.is_empty():
			rule_ok = false
			bad_rule = "%s at %s" % [why, str(p)]
			break
	check(rule_ok, "all worm and decoy places follow the terrain rules%s" % ("" if rule_ok else ": " + bad_rule))
	# Model placement on the scanned terrain.
	session = WormDig.Session.new()
	worms = TidalWorms.new()
	worms.setup(null, map, session)
	root.add_child(worms)
	await process_frame
	check(worms._views.size() == sites.size(), "every place has its view")
	var dry_sites := true
	for one: Dictionary in sites:
		if not WormDig.ground_dry(float(map.height((one.pos as Vector2).x, (one.pos as Vector2).y))):
			dry_sites = false
	check(dry_sites, "every worm and decoy site stands more than 2 cm above water level 0 on the still flat")
	# Every placed model and ground mark hangs under one parent, and a tide
	# lift applied to the ground height moves that whole parent.
	var gro = worms.get("_ground_root")
	check(gro != null and gro is Node3D and gro.get_parent() == worms,
		"every placed worm thing hangs under one ground parent")
	var under_one := true
	for one: Dictionary in sites:
		var vv: Dictionary = worms._views[str(one.key)]
		if gro == null or (vv.node as Node).get_parent() != gro:
			under_one = false
	check(under_one, "all colony and decoy view holders are children of that parent")
	var unleavened := true
	for one: Dictionary in sites:
		if one.kind == "worm":
			continue
		for m: Variant in (worms._views[str(one.key)].marks as Array):
			if m != null and is_instance_valid(m) and not (m as Node3D).scale.is_equal_approx(Vector3.ONE):
				unleavened = false
	check(unleavened, "decoy models keep their real size; the mud itself carries the contrast")
	check(worms._box != null and is_instance_valid(worms._box) and (worms._box as Node3D).visible
		and (worms._box as Node).get_parent() == worms and not (worms._box as Node).is_ancestor_of(gro)
		if gro != null else false,
		"the bait box stays visible on the apron, outside the mud-height parent")

	# The muddy marks that make colonies and decoys readable.
	var patch_ok := true
	var patch_note := ""
	var day_contrast_min := 99.0
	var dusk_contrast_min := 99.0
	for c: Dictionary in colonies:
		var view: Dictionary = worms._views[str(c.key)]
		var gnd = view.get("ground")
		var mat: ShaderMaterial = _ground_material(gnd)
		if gnd == null or mat == null:
			patch_ok = false
			patch_note = "missing colony ground at %s" % str(c.key)
			continue
		var meta: Dictionary = gnd.get_meta("worm_ground", {}) if gnd.has_meta("worm_ground") else {}
		if str(meta.get("kind", "")) != "colony_blotch":
			patch_ok = false
			patch_note = "colony kind %s" % str(meta.get("kind", ""))
		var dark_lo = mat.get_shader_parameter("dark_min")
		var dark_hi = mat.get_shader_parameter("dark_max")
		var tint_param = mat.get_shader_parameter("dark_tint")
		var code: String = mat.shader.code if mat.shader != null else ""
		var edge_meta = meta.get("edge_bleed_cm", Vector2.ZERO)
		if dark_lo == null or dark_hi == null or not (tint_param is Vector3) \
				or float(dark_lo) < 0.45 - 0.001 or float(dark_hi) > 0.60 + 0.001 \
				or float(dark_hi) <= float(dark_lo) + 0.10 \
				or not (edge_meta is Vector2) or absf((edge_meta as Vector2).x - 3.0) > 0.01 \
				or absf((edge_meta as Vector2).y - 8.0) > 0.01 \
				or not bool(meta.get("multiply_under", false)) \
				or code.find("render_mode blend_mul, unshaded") < 0 \
				or code.find("hint_screen_texture") >= 0 or code.find("SCREEN_UV") >= 0 \
				or code.find("screen_tex") >= 0 \
				or code.find("ALBEDO = mix(vec3(1.0), factor, weight)") < 0:
			patch_ok = false
			patch_note = "colony multiply stain settings at %s" % str(c.key)
		else:
			var tint_v: Vector3 = tint_param
			if tint_v.x < tint_v.y - 0.001 or tint_v.y < tint_v.z - 0.001 or tint_v.x - tint_v.z > 0.12:
				patch_ok = false
				patch_note = "colony dark tint has blue: %s" % str(tint_v)
			var factor_lum := float(dark_hi) * _lum(tint_v)
			day_contrast_min = minf(day_contrast_min, 1.0 / maxf(factor_lum, 0.0001))
			dusk_contrast_min = minf(dusk_contrast_min, 1.0 / maxf(factor_lum, 0.0001))
		var pts: Array[Vector3] = []
		var alphas: Array[float] = []
		for mi: MeshInstance3D in (gnd as Node).find_children("*", "MeshInstance3D", true, false):
			for s in mi.mesh.get_surface_count():
				var arrays := mi.mesh.surface_get_arrays(s)
				var colors: Variant = arrays[Mesh.ARRAY_COLOR]
				for v: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
					pts.append(mi.global_transform * v)
				if colors is PackedColorArray:
					for col: Color in colors:
						alphas.append(col.a)
		var rmax := 0.0
		var rmin := 99.0
		var y_err := 0.0
		var root_y: float = (gro as Node3D).position.y if gro != null else 0.0
		for p: Vector3 in pts:
			var r := Vector2(p.x - (c.pos as Vector2).x, p.z - (c.pos as Vector2).y).length()
			rmax = maxf(rmax, r)
			rmin = minf(rmin, r)
			y_err = maxf(y_err, absf(p.y - (TidalWorms.visual_ground(p.x, p.z) + root_y)))
		var alpha_min := 9.0
		var alpha_max := -9.0
		for a: float in alphas:
			alpha_min = minf(alpha_min, a)
			alpha_max = maxf(alpha_max, a)
		if rmax * 2.0 < 0.60 or rmax * 2.0 > 1.00 or y_err > 0.004 \
				or alpha_min > 0.001 or alpha_max < 0.99:
			patch_ok = false
			patch_note = "colony blotch radius %.2f yerr %.4f alpha %.2f-%.2f" % [rmax, y_err, alpha_min, alpha_max]
	check(patch_ok, "every colony is a 0.6-1.0 m multiply-darkened wet stain with a 3-8 cm ragged edge%s" % ("" if patch_ok else ": " + patch_note))
	check(day_contrast_min >= 1.6, "colony stain stays readable by day (factor contrast min %.2fx)" % day_contrast_min)
	check(dusk_contrast_min >= 1.6, "and at dusk (factor contrast min %.2fx)" % dusk_contrast_min)
	var decoy_ground_ok := true
	var decoy_ground_note := ""
	var crab_grounds := 0
	var skipper_grounds := 0
	for d: Dictionary in sites:
		if d.kind == "worm":
			continue
		var view: Dictionary = worms._views[str(d.key)]
		var gnd = view.get("ground")
		var meta: Dictionary = gnd.get_meta("worm_ground", {}) if gnd != null and gnd.has_meta("worm_ground") else {}
		var mat: ShaderMaterial = _ground_material(gnd)
		var kind := str(meta.get("kind", ""))
		if d.kind == "crab":
			crab_grounds += 1
			if kind != "crab_fan" or int(meta.get("pellet_count", 0)) < 16 \
					or float(meta.get("radius_min", 0.0)) < 0.075 or float(meta.get("radius_max", 0.0)) > 0.155 \
					or float(meta.get("fan_span_deg", 0.0)) < 70.0 or mat == null:
				decoy_ground_ok = false
				decoy_ground_note = "crab %s: %s" % [str(d.key), str(meta)]
		else:
			skipper_grounds += 1
			if kind != "skipper_ring" or int(meta.get("pellet_count", -1)) != 0 or mat == null \
					or float(meta.get("smooth_roughness", 1.0)) > 0.36 \
					or float(meta.get("outer_radius", 0.0)) < 0.24:
				decoy_ground_ok = false
				decoy_ground_note = "skipper %s: %s" % [str(d.key), str(meta)]
	check(crab_grounds > 0 and skipper_grounds > 0 and decoy_ground_ok,
		"crab holes have a fan of scattered pellets (8-15 cm) and mudskippers a smooth pressed ring%s" % ("" if decoy_ground_ok else ": " + decoy_ground_note))
	# Every trace and decoy mark sits on the drawn ground within 1 cm.
	var trace_checked := 0
	var worst_trace := 0.0
	var trace_ok := true
	var trace_kind_ok := true
	var trace_kind_note := ""
	for c: Dictionary in colonies:
		var view: Dictionary = worms._views[str(c.key)]
		var marks: Array = view.marks
		var edge := clampf(float(c.radius), TidalWorms.COLONY_RADIUS.x, TidalWorms.COLONY_RADIUS.y)
		if marks.size() != (c.traces as Array).size():
			trace_ok = false
		var col_styles := {}
		for m: Node3D in marks:
			var st := _point_states(m)
			if st.is_empty():
				trace_ok = false
				continue
			var miny: float = st.min_y
			var pts: Array[Vector3] = st.pts
			var center: Vector2 = st.origin
			var rmax: float = st.rmax
			if center.distance_to(c.pos) + rmax > edge * 0.88 + 0.0006:
				trace_kind_ok = false
			var mi := m as MeshInstance3D
			var style := int(mi.get_meta("trace_style", -1)) if mi != null else -1
			col_styles[style] = true
			var mat := mi.material_override as ShaderMaterial if mi != null else null
			if mat == null or mi.mesh == null or style < 0 or style > 2:
				trace_kind_ok = false
				trace_kind_note = "missing material/style"
			else:
				var ring_f := float(mat.get_shader_parameter("ring_factor"))
				var ctr_f := float(mat.get_shader_parameter("center_factor"))
				var hole_ratio := float(mat.get_shader_parameter("hole_ratio"))
				var rc := float(mat.get_shader_parameter("roughness_center"))
				var rr := float(mat.get_shader_parameter("roughness_rim"))
				var arr: Array = mi.mesh.surface_get_arrays(0)
				var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
				var max_y := -99.0
				var min_ring_r := 99.0
				var max_r := 0.0
				for v: Vector3 in vs:
					max_y = maxf(max_y, v.y)
					var gr := sqrt(v.x * v.x + v.z * v.z)
					max_r = maxf(max_r, gr)
					if gr > 0.0005:
						min_ring_r = minf(min_ring_r, gr)
				var center_y := vs[0].y
				# The centre disc lies low; the raised ring starts at hole_ratio *
				# outer radius and reaches the unit outer radius.
				if absf(hole_ratio - float(TidalWorms.TRACE_HOLE_RATIOS[style])) > 0.001 \
						or absf(min_ring_r - hole_ratio * 0.5) > 0.001 \
						or max_r < 0.45 or max_r > 0.60 \
						or center_y >= max_y - 0.005 \
						or ctr_f >= ring_f * 0.5 or rc >= rr:
					trace_kind_ok = false
					trace_kind_note = "hole/ring style %d (hole r %.3f, min r %.3f, cy %.3f max %.3f)" % [
						style, hole_ratio, min_ring_r, center_y, max_y]
				if style == 0 and max_y < 0.20:
					trace_kind_ok = false
					trace_kind_note = "low fecal ring style"
				elif style == 1 and (max_y > 0.13 or rc > 0.30):
					trace_kind_ok = false
					trace_kind_note = "wet thin-rim style"
				elif style == 2 and max_y < 0.17:
					trace_kind_ok = false
					trace_kind_note = "knotted collar style"
				var sz_meta := float(mi.get_meta("trace_size_m", 0.0))
				var hole_meta := float(mi.get_meta("trace_hole_m", 0.0))
				if sz_meta < 0.014 - 0.0001 or sz_meta > 0.028 + 0.0001 \
						or hole_meta < 0.004 - 0.0001 or hole_meta > 0.008 + 0.0001:
					trace_kind_ok = false
					trace_kind_note = "mesh size/hole meta %s/%s" % [str(sz_meta), str(hole_meta)]
			for p: Vector3 in pts:
				var dh := TidalWorms.scanned_drawn_height(p.x, p.z)
				var vh := TidalWorms.visual_ground(p.x, p.z)
				if p.y <= miny + 0.0015:
					worst_trace = maxf(worst_trace, maxf(absf(p.y - dh), absf(p.y - vh)))
				if Vector2(p.x - center.x, p.z - center.y).length() >= rmax - 0.002:
					worst_trace = maxf(worst_trace, maxf(absf(p.y - dh), absf(p.y - vh)))
			trace_checked += 1
		if col_styles.size() < 3:
			trace_kind_ok = false
			trace_kind_note = "colony styles %d" % col_styles.size()
	check(trace_ok and trace_checked > 0 and worst_trace <= GROUND_TOL,
		"all %d worm traces touch the drawn ground within 1 cm (worst %.2f mm)" % [trace_checked, worst_trace * 1000.0])
	check(trace_kind_ok, "every colony mixes 3 cast-ring shapes: a low lumpy fecal ring, a thin wet rim round a dark hole and a knotted collar (14-28 mm / 4-8 mm hole), all inside the stain%s" % ("" if trace_kind_ok else ": " + trace_kind_note))
	var decoy_checked := 0
	var worst_decoy := 0.0
	for d: Dictionary in sites:
		if d.kind == "worm":
			continue
		var view: Dictionary = worms._views[str(d.key)]
		if (view.marks as Array).size() != 1:
			worst_decoy = 99.0
			continue
		for m: Node3D in view.marks:
			var st := _point_states(m)
			if st.is_empty():
				worst_decoy = 99.0
				continue
			var miny: float = st.min_y
			var pts: Array[Vector3] = st.pts
			var center: Vector2 = st.origin
			var rmax: float = st.rmax
			for p: Vector3 in pts:
				var dh := TidalWorms.scanned_drawn_height(p.x, p.z)
				var vh := TidalWorms.visual_ground(p.x, p.z)
				if p.y <= miny + 0.0015:
					worst_decoy = maxf(worst_decoy, maxf(absf(p.y - dh), absf(p.y - vh)))
				if Vector2(p.x - center.x, p.z - center.y).length() >= rmax - 0.002:
					worst_decoy = maxf(worst_decoy, maxf(absf(p.y - dh), absf(p.y - vh)))
			decoy_checked += 1
	check(decoy_checked == crab.size() + skipper.size() and worst_decoy <= GROUND_TOL,
		"all %d decoy holes touch the drawn ground within 1 cm (worst %.2f mm)" % [decoy_checked, worst_decoy * 1000.0])
	# A dug colony and a dug decoy show the carved pit; the pit and its clods
	# sit on the ground within 1 cm. Filling swaps it for the filled mound.
	var c0: Dictionary = colonies[0]
	var key0 := str(c0.key)
	# Use the session directly so the rules, not the player, open the pit.
	var sd := WormDig.Session.new()
	worms.session = sd
	_dig(sd, key0, "worm", DIG_DAY, DIG_MINUTE, 1.0)
	worms._refresh_site(key0, DIG_DAY)
	await process_frame
	var v0: Dictionary = worms._views[key0]
	check(v0.pit != null and is_instance_valid(v0.pit), "a dug colony shows the carved pit scene")
	var hidden_marks := true
	for m: Node3D in v0.marks:
		if m.visible:
			hidden_marks = false
	check(hidden_marks, "the surface traces give way to the pit")
	if v0.pit != null:
		_ground_check(v0.pit, "colony pit")
		var pool := (v0.pit as Node).get_node_or_null("MuddyPool") as Node3D
		check(pool != null and not pool.visible and not bool(v0.get("pool_on", true)),
			"a freshly dug pit starts dry (water hidden)")
		if pool != null:
			for i in 29:
				worms._update_pit_pool(v0, 0.1)
			var early_vis := pool.visible
			worms._update_pit_pool(v0, 0.1)
			worms._update_pit_pool(v0, 0.1)
			var pm: MeshInstance3D = null
			for n: Node in pool.find_children("*", "MeshInstance3D", true, false):
				pm = n as MeshInstance3D
				break
			var water_on := pool.visible and pm != null and pm.transparency > 0.8
			for i in 10:
				worms._update_pit_pool(v0, 0.1)
			var water_full := pm != null and pm.transparency <= 0.01
			check(not early_vis and water_on and water_full,
				"the pit pool waits about 3 s then fades in through transparency")
	var clods: Array = v0.clods
	check(clods.size() == 2, "two clods of turned mud lie beside the pit (%d)" % clods.size())
	# Turned soil shares TidalMud's scanned mud skin (triplanar world albedo/normal,
	# near-ground scale 1.86 = 0.62*3 plus a 3.2x detail mix), its palette colour
	# times one scalar (0.56 inner cut / 0.85 outer skin), and the exact line-754
	# sky-fill emission. No separate WormSkyFill lamp, pigment or oxidized colours.
	var clod_mat := load("res://assets/photoreal/tidal_worms/clods/MudFinish.tres") as ShaderMaterial
	var mud_mat := map.get("_mud") as ShaderMaterial
	var scan_a = clod_mat.get_shader_parameter("mud_albedo") if clod_mat != null else null
	var scan_n = clod_mat.get_shader_parameter("mud_normal") if clod_mat != null else null
	var soil_ok: bool = clod_mat != null and scan_a is Texture2D and scan_n is Texture2D \
		and (scan_a as Texture2D).resource_path.ends_with("brown_mud_02_diff.webp") \
		and (scan_n as Texture2D).resource_path.ends_with("brown_mud_02_nor.webp") \
		and clod_mat.get_shader_parameter("mud_fields") is Texture2D \
		and clod_mat.get_shader_parameter("wet_mud") is Color \
		and clod_mat.get_shader_parameter("dry_mud") is Color \
		and clod_mat.get_shader_parameter("sky_fill") != null
	var soil_note := ""
	var soil_paths := ["res://assets/photoreal/tidal_worms/clods/MudFinish.tres",
		"res://assets/photoreal/tidal_worms/pit/cut_scoop.tres",
		"res://assets/photoreal/tidal_worms/pit/cut_slump.tres",
		"res://assets/photoreal/tidal_worms/pit/fill_crumb.tres",
		"res://assets/photoreal/tidal_worms/pit/fill_folds.tres"]
	for path: String in soil_paths:
		var pm := load(path) as ShaderMaterial
		if pm == null or pm.get_shader_parameter("mud_albedo") != scan_a \
				or pm.get_shader_parameter("mud_normal") != scan_n \
				or pm.get_shader_parameter("sky_fill") == null \
				or pm.get_shader_parameter("wet_mud") == null \
				or (mud_mat != null and mud_mat.get_shader_parameter("sky_fill") != null \
					and pm.get_shader_parameter("sky_fill") != mud_mat.get_shader_parameter("sky_fill")):
			soil_ok = false
			soil_note = "scan sync missing on %s (a=%s/%s n=%s/%s sky=%s wet=%s mud_sky=%s)" % [path.get_file(),
				str(pm != null and pm.get_shader_parameter("mud_albedo") == scan_a),
				str(pm.get_shader_parameter("mud_albedo") if pm != null else null),
				str(pm != null and pm.get_shader_parameter("mud_normal") == scan_n),
				str(pm.get_shader_parameter("mud_normal") if pm != null else null),
				str(pm.get_shader_parameter("sky_fill") if pm != null else null),
				str(pm.get_shader_parameter("wet_mud") if pm != null else null),
				str(mud_mat.get_shader_parameter("sky_fill") if mud_mat != null else null)]
			continue
		for old_param: String in ["pigment_rgb", "substrate_linear", "contrast", "wet_glint",
				"wet_sky", "wet_linear", "oxidized_linear", "rough_min", "rough_max"]:
			if pm.get_shader_parameter(old_param) != null:
				soil_ok = false
				soil_note = "%s still carries %s" % [path.get_file(), old_param]
	check(soil_ok, "clods, pit and fill materials use the map's mud_albedo/mud_normal scan, sky_fill and palette with no old pigment/oxidized/substrate parameters%s" % ("" if soil_ok else ": " + soil_note))
	var pit_code := FileAccess.get_file_as_string("res://assets/photoreal/tidal_worms/pit/tidal_cut.gdshader")
	var clod_code := FileAccess.get_file_as_string("res://assets/photoreal/tidal_worms/clods/MudClod.gdshader")
	var trace_code := FileAccess.get_file_as_string("res://assets/photoreal/tidal_worms/ground/WormTrace.gdshader")
	var skin_code := FileAccess.get_file_as_string("res://assets/photoreal/tidal_worms/ground/TidalMudSkin.gdshaderinc")
	var worms_code := FileAccess.get_file_as_string("res://maps/TidalWorms.gd")
	var skin_ok: bool = skin_code.find("uniform sampler2D mud_albedo") >= 0 \
		and skin_code.find("uniform sampler2D mud_normal") >= 0 \
		and skin_code.find("scan_scale = 1.86") >= 0 \
		and skin_code.find("scan_detail_scale = 3.2") >= 0 \
		and skin_code.find("scan_detail_mix = 0.4") >= 0 \
		and skin_code.find("texture(mud_albedo, wp.zy * s)") >= 0 \
		and skin_code.find("texture(mud_albedo, wp.xz * s)") >= 0 \
		and skin_code.find("texture(mud_albedo, wp.xy * s)") >= 0 \
		and skin_code.find("texture(mud_normal, wp.zy * s)") >= 0 \
		and skin_code.find("texture(mud_normal, wp.xz * s)") >= 0 \
		and skin_code.find("texture(mud_normal, wp.xy * s)") >= 0 \
		and skin_code.find("mix(dry_mud * 1.08, wet_mud * 0.96") >= 0 \
		and skin_code.find("color * sky_fill * (0.35 + 0.65 * steep) * (1.0 + 2.2 * night_wet) * (1.0 - night_wet)") >= 0 \
		and skin_code.find("ground_color * pow(clamp(visible_factor, 0.0, 1.0), 2.2)") >= 0
	check(skin_ok, "shared soil skin samples TidalMud's mud_albedo/mud_normal triplanar at 1.86 + 3.2x/0.4 detail, palette colour and the exact line-754 sky-fill emission")
	var pit_ok: bool = pit_code.find("local_hit=vec3(local_xz.x,y,local_xz.y)") >= 0 \
		and pit_code.find("ALBEDO=skin_tint(gcol,fac);") >= 0 \
		and pit_code.find("mix(0.56,0.85,surface)") >= 0 \
		and pit_code.find("EMISSION=skin_sky_emission(ALBEDO,steep);") >= 0 \
		and pit_code.find("float fac=mix(0.56,0.85,surface);") >= 0 \
		and pit_code.find("to_edge=vec2(0.1985-abs(local_xz.x),0.2698-abs(local_xz.y))") >= 0 \
		and pit_code.find("float rim_blend=1.0-smoothstep(0.0,0.10,min(to_edge.x,to_edge.y))") >= 0 \
		and pit_code.find("instance uniform float fit_lift") >= 0 \
		and pit_code.find("pigment_rgb") < 0 and pit_code.find("substrate_linear") < 0 \
		and pit_code.find("wet_glint") < 0 and pit_code.find("wet_sky") < 0 \
		and pit_code.find("void light()") >= 0 \
		and pit_code.find("vis=1.-0.78*horizon;") >= 0
	var clod_ok: bool = clod_code.find("ALBEDO = skin_tint(gcol, fac);") >= 0 \
		and clod_code.find("mix(0.56, 0.85, skin)") >= 0 \
		and clod_code.find("EMISSION = skin_sky_emission(ALBEDO, steep);") >= 0 \
		and clod_code.find("mix(0.70, 0.42, cut)") >= 0 \
		and clod_code.find("wet_linear") < 0 and clod_code.find("oxidized_linear") < 0 \
		and clod_code.find("wet_sky") < 0
	check(pit_ok and clod_ok, "pit walls sample the scan at the ray-hit world point, darken the cavity with rim occlusion and blend the fill rim; clods keep matte skin / gloss cut and both run the shared emission (no pigment, oxidized or custom glint)")
	check(trace_code.find("skin_ground_mud(trace_wp") >= 0 and trace_code.find("skin_sky_emission(ALBEDO, steep)") >= 0,
		"worm cast rings also wear the shared scan skin and sky-fill emission")
	var fill_ok: bool = worms.get("_fill_light") == null \
		and worms_code.find("_fill_light") < 0 and worms_code.find("_sync_fill_light") < 0 \
		and worms_code.find("PROP_LIGHT_LAYER") < 0 and worms_code.find("FILL_LIGHT_ENERGY") < 0 \
		and worms_code.find("WormSkyFill") < 0
	for child: Node in worms.get_children():
		if child is DirectionalLight3D:
			fill_ok = false
	check(fill_ok, "the old WormSkyFill lamp and its layer bit are gone; soil emits the ground's own sky-fill formula")
	var clod_ground_ok := clods.size() == 2
	var cut_ok := clods.size() == 2
	var clod_note := ""
	var feet: Array = []
	for clod: Node3D in clods:
		var scene_path := str(clod.get_meta("worm_scene", ""))
		var foot := TidalWorms._clod_bottom(TidalWorms._clod_vertices(scene_path))
		feet.append(foot)
		var xf := clod.transform
		var max_gap := -INF
		var min_gap := INF
		for corner: Vector3 in (foot.corners as Array):
			var v: Vector3 = corner - (foot.center as Vector3)
			var wp: Vector3 = xf * v
			var gap := wp.y - TidalWorms.visual_ground(wp.x, wp.z)
			max_gap = maxf(max_gap, gap)
			min_gap = minf(min_gap, gap)
		if max_gap > 0.015 or min_gap < -0.012:
			clod_ground_ok = false
			clod_note = "corner gap %.1f..%.1f mm" % [min_gap * 1000.0, max_gap * 1000.0]
		var cen: Vector2 = Vector2(xf.origin.x, xf.origin.z)
		var e := 0.03
		var gx := (TidalWorms.visual_ground(cen.x + e, cen.y) - TidalWorms.visual_ground(cen.x - e, cen.y)) / (2.0 * e)
		var gz := (TidalWorms.visual_ground(cen.x, cen.y + e) - TidalWorms.visual_ground(cen.x, cen.y - e)) / (2.0 * e)
		var gn := Vector3(-gx, 1.0, -gz).normalized()
		var by := (xf.basis.y).normalized()
		var tilt := rad_to_deg(acos(clampf(by.dot(gn), -1.0, 1.0)))
		if tilt > 5.0 or absf(xf.basis.y.length() - 1.0) > 0.01 \
				or absf(float(clod.get_meta("worm_scale_y", 1.0)) - 1.0) > 0.01:
			clod_ground_ok = false
			clod_note = "tilt %.2f deg scale %.3f" % [tilt, xf.basis.y.length()]
		var to_pit := (c0.pos as Vector2) - cen
		var cut := Vector2(xf.basis.z.x, xf.basis.z.z)
		if to_pit.length() < 0.001 or cut.normalized().dot(to_pit.normalized()) < 0.8:
			cut_ok = false
	check(clod_ground_ok, "every turned clod sits upright at scale 1, tilted within 5 deg of the ground, with all four base corners within 1.5 cm%s" % ("" if clod_ground_ok else ": " + clod_note))
	check(cut_ok, "each clod's +Z hoe-cut face turns toward the pit")
	var rim_r := float(TidalWorms._pit_metrics().get("rim", 0.18))
	var cr0 := maxf(float(feet[0].max_x) - float(feet[0].min_x), float(feet[0].max_z) - float(feet[0].min_z)) * 0.5
	var cr1 := maxf(float(feet[1].max_x) - float(feet[1].min_x), float(feet[1].max_z) - float(feet[1].min_z)) * 0.5
	var p0 := Vector2((clods[0] as Node3D).transform.origin.x, (clods[0] as Node3D).transform.origin.z)
	var p1 := Vector2((clods[1] as Node3D).transform.origin.x, (clods[1] as Node3D).transform.origin.z)
	var overlap_frac := clampf((rim_r - (p0.distance_to(c0.pos) - cr0)) / maxf(2.0 * cr0, 0.01), 0.0, 1.0)
	var clod_dist := p0.distance_to(p1)
	var edge_or_lean: bool = overlap_frac >= 0.12 or clod_dist <= (cr0 + cr1) * 0.95
	check(edge_or_lean, "one clod hooks over the pit rim or leans on its neighbour (rim overlap %.0f%%, gap %.2f m)" % [overlap_frac * 100.0, clod_dist])
	# Composition: at yaw 0 the open face looks toward the land-side approach
	# (+Z, from the shore at z > LAND_Z onto the flat); the site-key hash turns
	# it 25-46 degrees without consulting any camera or capture direction. The
	# first clod sits at one side rim, the second 15-30 cm away at another angle.
	var pit_basis: Basis = (c0.pit_xf as Transform3D).basis
	var face_vec := Vector2(pit_basis.z.x, pit_basis.z.z).normalized()
	var land_face := Vector2(0.0, 1.0)
	var pit_turn := absf(rad_to_deg(face_vec.angle_to(land_face)))
	var face_az := atan2(face_vec.y, face_vec.x)
	var keyed_yaw := TidalWorms._pit_yaw(str(c0.get("key", "")))
	var keyed_dir := Vector2(sin(keyed_yaw), cos(keyed_yaw))
	var yaw_turns := {}
	for i in 8:
		yaw_turns[snappedf(TidalWorms._pit_yaw("worm-link-%d" % i), 0.0001)] = true
	check(pit_turn >= 24.9 and pit_turn <= 46.1 and face_vec.angle_to(keyed_dir) > -0.01 \
			and face_vec.angle_to(keyed_dir) < 0.01 and yaw_turns.size() >= 3,
		"the pit open face looks landward and is turned %.1f deg (25-46) by its site key, not a camera vector" % pit_turn)
	var a0 := atan2(p0.y - c0.pos.y, p0.x - c0.pos.x)
	var a1 := atan2(p1.y - c0.pos.y, p1.x - c0.pos.x)
	var side_off := minf(absf(angle_difference(a0, face_az + PI * 0.5)), absf(angle_difference(a0, face_az - PI * 0.5)))
	var rad0 := p0.distance_to(c0.pos)
	var side_edge := absf(rad0 - (rim_r * 0.86 + cr0 * 0.55)) <= 0.11 and side_off <= deg_to_rad(38.0)
	var spread_ok := clod_dist >= 0.15 - 0.005 and clod_dist <= 0.30 + 0.005 \
		and absf(angle_difference(a0, a1)) >= deg_to_rad(45.0)
	check(side_edge and spread_ok,
		"first clod sits at a side rim edge (%.0f deg off face, r %.2f m) and the second lies %.2f m away at another angle (%.0f deg)%s" % [
			rad_to_deg(side_off), rad0, clod_dist, rad_to_deg(absf(angle_difference(a0, a1))),
			"" if side_edge and spread_ok else " -- composition check failed"])
	var drag = v0.get("drag_field")
	var drag_ok: bool = drag != null and is_instance_valid(drag) and (drag as Node3D).visible \
		and (gro == null or (drag as Node).get_parent() == gro) \
		and str((drag as Node).get_meta("worm_scene", "")).ends_with("DraggedField.tscn")
	if drag_ok:
		_ground_check(drag, "dragged field")
		var dp := Vector2((drag as Node3D).transform.origin.x, (drag as Node3D).transform.origin.z)
		var d_rim := dp.distance_to(c0.pos)
		if d_rim < rim_r * 0.45 or dp.distance_to(p0) > 0.42:
			drag_ok = false
	check(drag_ok, "one dragged-crumb field lies between the pit and its clod on the ground")
	var csh = v0.get("clod_shadows")
	var shadow_ok: bool = csh is Array and (csh as Array).size() == clods.size()
	if shadow_ok:
		for sh: Variant in (csh as Array):
			if sh == null or not is_instance_valid(sh) or not (sh is Node3D) or not (sh as Node3D).visible \
					or (gro != null and (sh as Node).get_parent() != gro):
				shadow_ok = false
	check(shadow_ok, "each clod has a visible contact shadow on the ground")
	# worms revealed by the pit appear as models.
	check((v0.worms as Array).size() == WormDig.dig_count(key0, DIG_DAY), "revealed worms have models: %d" % (v0.worms as Array).size())
	check((v0.worms as Array).size() == 0 or ((v0.worms[0] as Node3D).visible), "revealed worm models are shown")
	# Decoy.
	sd.leave()
	var dec: Dictionary = sites.filter(func(s: Dictionary) -> bool: return s.kind == "crab")[0]
	var dkey := str(dec.key)
	worms.session = sd
	_dig(sd, dkey, "crab", DIG_DAY, DIG_MINUTE, 1.0)
	worms._refresh_site(dkey, DIG_DAY)
	await process_frame
	var vd: Dictionary = worms._views[dkey]
	check(vd.pit != null and is_instance_valid(vd.pit) and (vd.worms as Array).is_empty()
		and (vd.marks as Array).all(func(m: Node3D) -> bool: return not m.visible),
		"a dug crab hole turns the soil and shows no worm")
	if vd.pit != null:
		_ground_check(vd.pit, "decoy pit")
	# Fill.
	sd.leave()
	check(sd.interact(key0, "worm", DIG_DAY, DIG_MINUTE) and sd.phase == "filling", "E again fills the colony pit")
	sd.update(0.41, DIG_DAY, DIG_MINUTE, 0.0)
	var fev := sd.update(0.41, DIG_DAY, DIG_MINUTE, 0.0)
	check(fev == "filled" and sd.phase == "idle", "the colony pit is filled after 0.8 s")
	worms._refresh_site(key0, DIG_DAY)
	await process_frame
	await process_frame
	check(v0.pit == null and v0.fill != null and is_instance_valid(v0.fill), "the filled mound replaces the open pit")
	if v0.fill != null:
		_ground_check(v0.fill, "filled mound")
	check(v0.fill != null and v0.fill.has_meta("worm_scene") and str(v0.fill.get_meta("worm_scene")).ends_with("fill_crumb.tscn"),
		"the filled patch uses only fill_crumb, never the ribbed fill_folds")
	check(v0.fill != null and v0.fill.has_meta("height_scale") and is_equal_approx(float(v0.fill.get_meta("height_scale")), 1.15),
		"the filled mound keeps its full raised heap height, not a flat disc")
	var fill_raise := -INF
	if v0.fill != null:
		for fmi: Node in (v0.fill as Node).find_children("*", "MeshInstance3D", true, false):
			var fm := fmi as MeshInstance3D
			if fm == null or fm.mesh == null:
				continue
			var farr: Array = fm.mesh.surface_get_arrays(0)
			var fvs: PackedVector3Array = farr[Mesh.ARRAY_VERTEX]
			for fv: Vector3 in fvs:
				var wp: Vector3 = fm.global_transform * fv
				fill_raise = maxf(fill_raise, wp.y - TidalWorms.visual_ground(wp.x, wp.z))
	check(fill_raise >= 0.030 and fill_raise <= 0.055,
		"the filled mud heap stands 3-5.5 cm proud with hoe folds (max %.1f cm)" % (fill_raise * 100.0))
	var pit_shader := FileAccess.get_file_as_string("res://assets/photoreal/tidal_worms/pit/tidal_cut.gdshader")
	check(pit_shader.find("float rim_blend=1.0-smoothstep(0.0,0.10,min(to_edge.x,to_edge.y))") >= 0 \
		and pit_shader.find("fac=mix(fac,1.0,rim_blend)") >= 0,
		"the filled mound blends its outer 5-10 cm back into the surrounding ground colour")
	check((v0.clods as Array).is_empty() and (v0.get("clod_shadows") as Array).is_empty() if v0.get("clod_shadows") is Array else (v0.clods as Array).is_empty(),
		"filling removes the turned clods and their shadows from the pit")
	check(not bool(v0.get("pool_on", true)) and v0.get("drag_field") == null,
		"filling turns the pit pool off and removes the cut clod debris field")
	check((v0.marks as Array).all(func(m: Node3D) -> bool: return not m.visible), "the traces stay hidden under the mound on that day")
	var rec0 := sd.record(key0)
	check(not WormDig.site_ready(rec0, DIG_DAY) and WormDig.site_ready(rec0, DIG_DAY + 1),
		"a filled colony is back in the ground the next day")
	worms._refresh_day(DIG_DAY + 1, true)
	check(v0.fill == null and (v0.marks as Array).all(func(m: Node3D) -> bool: return m.visible),
		"on the next day the mound is gone and the traces are back")
	# Open pit after three days disappears too; the holes are back.
	worms._refresh_day(DIG_DAY + 3, true)
	check(vd.pit == null and (vd.marks as Array).all(func(m: Node3D) -> bool: return m.visible),
		"an unfilled pit is gone three days later and the hole is back")
	check(WormDig.site_ready(sd.record(dkey), DIG_DAY + 3), "and the spot may be dug again on the third day")
	root.remove_child(worms)
	worms.free()
	worms = null
	# The one built flat is handed to Lake below so the whole trial builds the
	# scanned terrain once.


# --- Lake 안에서 실제 입력 ---------------------------------------------------------

func _new_lake(name: String) -> Node:
	var dir := folder.path_join(name)
	DirAccess.make_dir_recursive_absolute(dir)
	var g = LAKE.instantiate()
	g.save_path = dir.path_join("journal.json")
	g.aquarium_save_path = dir.path_join("tank.json")
	g._shop_profile_dir = dir
	root.add_child(g)
	await process_frame
	g.clock.start_outing("day")
	g.clock.set_minute(DIG_MINUTE)
	g._sync_bite_conditions()
	await process_frame
	g.menu("play")
	g.pointer.mode = "drag"
	await steps(2)
	return g


func _free_lake(g) -> void:
	if is_instance_valid(g):
		g.queue_free()
	await process_frame
	await process_frame


func _travel_prepared(g, prepared: Node3D, id: String) -> bool:
	root.remove_child(prepared)
	g._ahead = prepared
	g._ahead_id = id
	g._ahead_work = null
	return g.travel(id)


func _key(code: Key) -> void:
	for down in [true, false]:
		await _key_down(code, down)


func _key_down(code: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = down
	root.push_input(e, true)
	if down:
		await physics_frame


## Press for Walker's polled physical-key map (push_input alone does not update it).
func _poll_key(code: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()
	await physics_frame


func _mouse(pressed: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = pressed
	e.position = Vector2(640, 360)
	e.global_position = e.position
	root.push_input(e, true)
	await physics_frame


func _motion(dy: float) -> void:
	var e := InputEventMouseMotion.new()
	e.position = Vector2(640, 360)
	e.relative = Vector2(0.0, dy)
	root.push_input(e, true)


func _place(g, at: Vector3) -> void:
	g.p.position = Vector3(at.x, at.y + 0.04, at.z)
	g.p.velocity = Vector3.ZERO
	g.p.clear_walk_recovery()


## Wrist bend in degrees: the hand's back (+Z) against wrist->elbow, as in
## GyeonjiTrial.
func _wrist_bend(g) -> float:
	var hand = g.worms._hand_hands.right
	var fore: Vector3 = ((hand.elbow as Vector3) - AnglerHand.WRIST).normalized()
	return rad_to_deg(acos(clampf(fore.dot(Vector3.BACK), -1.0, 1.0)))


## The hoe is held in the closed right hand: all four fingers curl round the
## measured handle, the thumb closes over its top side, and the palm does not
## bend the wrist past 25 degrees.
func _check_hoe_hand(g) -> void:
	var hands = g.worms._hand_hands
	var hoe: Node3D = g.worms._hoe
	if hands == null or hands.right == null or hoe == null or not is_instance_valid(hoe):
		check(false, "the right hand and hoe rig exist")
		return
	var hand = hands.right
	var sk: Skeleton3D = hand.skeleton
	var handle_r: float = g.worms._hoe_handle_radius(hoe)
	var grip_xf: Transform3D = hand.global_transform
	var axis: Vector3 = (grip_xf.basis * AnglerHands.GYEONJI_AXIS).normalized()
	var origin: Vector3 = grip_xf * AnglerHands.GYEONJI_CENTRE
	var worst := 0.0
	for fname in ["Index", "Middle", "Ring", "Little"]:
		var bi := sk.find_bone("%s_Distal_R" % fname)
		var tip: Vector3 = sk.to_global(sk.get_bone_global_pose(bi).origin)
		var rel := tip - origin
		var d := (rel - axis * rel.dot(axis)).length()
		worst = maxf(worst, d)
	check(worst <= handle_r + 0.018,
		"index, middle, ring and little fingers close round the %.1f mm hoe handle (worst %.3f m from axis)" % [handle_r * 2000.0, worst])
	var tb := sk.find_bone("Thumb_Distal_R")
	var thumb: Vector3 = sk.to_global(sk.get_bone_global_pose(tb).origin)
	var trel := thumb - origin
	var taxis := (trel - axis * trel.dot(axis)).length()
	var pb := sk.find_bone("Thumb_Proximal_R")
	var prox: Vector3 = sk.to_global(sk.get_bone_global_pose(pb).origin)
	var prel := prox - origin
	var pperp := prel - axis * prel.dot(axis)
	var paxis := pperp.length()
	var topside := pperp.dot(hand.global_basis.y.normalized())
	check(taxis <= handle_r + 0.014 and paxis <= handle_r + 0.032 and topside > 0.006,
		"the thumb lies over the top of the handle and closes round it (distal %.3f, proximal %.3f, top %.3f)" % [taxis, paxis, topside])
	check(_hoe_held_and_shadows(hoe),
		"the hoe is held in the right hand and every hoe mesh casts a shadow")
	var wb := _wrist_bend(g)
	check(wb <= 25.0, "the wrist bends at most 25 degrees while holding the hoe (%.1f)" % wb)


func _hoe_held_and_shadows(hoe: Node3D) -> bool:
	if hoe.get_parent() == null or hoe.get_parent().name != "HoeRod":
		return false
	for m: Node in hoe.find_children("*", "MeshInstance3D", true, false):
		if (m as MeshInstance3D).cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_ON:
			return false
	return true


## Signed height of the hoe's tine tip above the near drawn mud (negative =
## stuck into the mud).
func _hoe_tip_dy(g) -> float:
	var hoe: Node3D = g.worms._hoe
	if hoe == null: return 99.0
	var tip_node := hoe.get_node_or_null("tine_tip") as Node3D
	if tip_node == null: return 99.0
	var p: Vector3 = tip_node.global_position
	var gro = g.worms.get("_ground_root")
	var root_y: float = (gro as Node3D).position.y if gro != null else 0.0
	return p.y - (TidalWorms.visual_ground(p.x, p.z) + root_y)


## Skinned world positions of a mesh section selected by rest-pose local z.
## Used by the left wrist/sleeve connection check below (glove wrist ring and
## the sleeve's cuff mouth), so it measures the actual rendered surfaces.
func _skinned_world_section(mi: MeshInstance3D, skel: Skeleton3D, z_lo: float, z_hi: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	if mi == null or mi.mesh == null or skel == null:
		return out
	var arr: Array = mi.mesh.surface_get_arrays(0)
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
	var binds := {}
	if mi.skin != null:
		for bi in mi.skin.get_bind_count():
			var bone_idx := mi.skin.get_bind_bone(bi)
			if bone_idx < 0:
				var nm := mi.skin.get_bind_name(bi)
				if not str(nm).is_empty():
					bone_idx = skel.find_bone(str(nm))
			if bone_idx >= 0:
				binds[bone_idx] = mi.skin.get_bind_pose(bi)
	var skel_xf := skel.global_transform
	for i in vs.size():
		var v := vs[i]
		if v.z < z_lo or v.z > z_hi:
			continue
		var p := Vector3.ZERO
		for k in 4:
			var w := float(weights[i * 4 + k])
			if w <= 0.0:
				continue
			var b := int(bones[i * 4 + k])
			var pose := skel.get_bone_global_pose(b)
			if binds.has(b):
				pose = pose * (binds[b] as Transform3D)
			p += w * (pose * v)
		out.append(skel_xf * p)
	return out


## Measure the glove wrist ring against the sleeve cuff mouth on the posed hand
## and their clearance over the drawn mud.
func _wrist_link(g) -> Dictionary:
	var hand = g.worms.get("_left_hand")
	var root_y: float = (g.worms.get("_ground_root") as Node3D).global_position.y
	if hand == null or not is_instance_valid(hand):
		return {"ok": false, "note": "no left hand"}
	var glove: MeshInstance3D = null
	for c: Node in (hand as Node).find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		if mi != null and mi.name.to_lower().contains("glove"):
			glove = mi
			break
	var sleeve: MeshInstance3D = hand.get("sleeve") as MeshInstance3D
	var skel: Skeleton3D = hand.get("skeleton") as Skeleton3D
	var arm: Skeleton3D = hand.get("_arm") as Skeleton3D
	var gw := _skinned_world_section(glove, skel, -0.002, 0.032)
	var sc := _skinned_world_section(sleeve, arm, -0.012, 0.018)
	if gw.is_empty() or sc.is_empty():
		return {"ok": false, "note": "missing wrist/cuff points (%d/%d)" % [gw.size(), sc.size()]}
	var gc := Vector3.ZERO
	for p: Vector3 in gw:
		gc += p
	gc /= float(gw.size())
	var scc := Vector3.ZERO
	for p: Vector3 in sc:
		scc += p
	scc /= float(sc.size())
	var min_gap := INF
	var clear := INF
	for p: Vector3 in gw:
		clear = minf(clear, p.y - (root_y + TidalWorms.visual_ground(p.x, p.z)))
	for p: Vector3 in sc:
		clear = minf(clear, p.y - (root_y + TidalWorms.visual_ground(p.x, p.z)))
	for a: Vector3 in gw:
		for b: Vector3 in sc:
			min_gap = minf(min_gap, a.distance_to(b))
	return {"ok": true, "gap": gc.distance_to(scc), "min_gap": min_gap, "clear": clear,
		"glove": gw.size(), "cuff": sc.size(), "glove_c": gc, "cuff_c": scc}


func lake_case() -> void:
	var g = await _new_lake("worms")
	g.clock.set_minute(HIGH_MINUTE)
	check(_travel_prepared(g, map, WormDig.PLACE), "travels to the tidal flat")
	map = null
	await steps(3)
	check(g.worms != null and g.worms is TidalWorms and g.worms.game == g, "the tidal flat builds its worm node")
	if g.worms == null:
		await _free_lake(g)
		return
	check(g.worms.colonies.size() >= 14 and g.worms.colonies.size() <= 20,
		"Lake's flat uses the same 14-20 terrain-found colonies: %d" % g.worms.colonies.size())
	check(g.worm_session != null and g.f.worm_source == g.worm_session, "the angler reads the same session as the map")
	var day: int = g._day_out()
	var site: Dictionary = {}
	for c: Dictionary in g.worms.colonies:
		if WormDig.dig_count(str(c.key), day) > 0:
			site = c
			break
	check(not site.is_empty(), "a colony with a worm for this fixed day")
	if site.is_empty():
		await _free_lake(g)
		return
	var key := str(site.key)
	var p: Vector2 = site.pos
	var ground := TidalWorms.visual_ground(p.x, p.y)
	var ground_root := g.worms._ground_root as Node3D
	var box := g.worms._box as Node3D
	var site_node := g.worms._views[key].node as Node3D
	check(is_equal_approx(float(g.w.tide_rise_now()), 0.45)
		and absf(ground_root.position.y + 0.45) < 0.002
		and absf(box.position.y - TidalWorms.BOX_AT.y + 0.45) < 0.002,
		"joining at high water lowers the traces and apron box before the first dig")
	var site_high := site_node.global_position.y
	var land_high: float = g.w.height(p.x, p.y)
	check(land_high < 0.0 and not g.worms._site_dry(site), "the actual high tide submerges this colony")
	g.clock.set_minute(LOW_MINUTE)
	g.w.settle_tide()
	_place(g, Vector3(p.x, ground, p.y))
	await steps(5)
	check(absf(site_node.global_position.y - site_high - 0.45) < 0.002
		and absf(float(g.w.height(p.x, p.y)) - land_high - 0.45) < 0.002
		and box.position.is_equal_approx(TidalWorms.BOX_AT),
		"at low water the actual ground, traces and box return together")
	# The low slack is in the daytime digging window.
	check(g.clock.minute >= 890.0 and g.clock.minute < 1070.0 and WormDig.can_dig(g.clock.minute),
		"the fixed play clock is inside the digging window: %.1f" % g.clock.minute)
	# Out of the window E does nothing.
	g.clock.set_minute(600.0)
	await steps(1)
	check(not g.worms.offers(g.p.global_position), "in the middle of the ebb the colony is not offered")
	await _key(KEY_E)
	check(g.worm_session.phase == "idle", "E outside the digging window does nothing")
	g.clock.set_minute(LOW_MINUTE)
	g.w.settle_tide()
	await steps(1)
	check(g.worms.offers(g.p.global_position), "standing 1.2 m from a colony offers E")
	await _key(KEY_E)
	await _mouse(true)
	check(g.worm_session.phase == "digging", "the hoe starts digging on the dry ground")
	g.clock.set_minute(HIGH_MINUTE)
	g.w.settle_tide()
	await steps(2)
	check(g.worm_session.phase == "idle" and g.worm_session.record(key).is_empty()
		and not g.worms.wants_mouse() and g.worms.key_spec(g.p.global_position).is_empty(),
		"flooding cancels a held hoe without digging or keeping the input")
	await _mouse(false)
	g.clock.set_minute(LOW_MINUTE)
	g.w.settle_tide()
	_place(g, Vector3(p.x, ground, p.y))
	await steps(5)
	check(g._helm_key_spec() == [[["E"]]], "only the existing short [E] keycap shows: %s" % str(g._helm_key_spec()))
	# A submerged site (height() <= 2 cm above water level 0) is not offered,
	# shows no E keycap and refuses E, regardless of the dig window.
	var real_world = g.worms.world
	var stub := HeightStub.new()
	g.worms.world = stub
	stub.value = 0.02
	check(not g.worms.offers(g.p.global_position), "a colony at water level +2 cm is not offered")
	check(g._helm_key_spec().is_empty(), "no E keycap is shown over 2 cm ground")
	check(not g.worms.interact(g.p.global_position) and g.worm_session.phase == "idle",
		"E over 2 cm ground does nothing")
	stub.value = 0.019
	check(not g.worms.offers(g.p.global_position), "a colony below water level +2 cm is not offered either")
	stub.value = 0.021
	check(g.worms.offers(g.p.global_position), "21 mm above the water is dry enough")
	g.worms.world = real_world
	check(g.worms.offers(g.p.global_position), "restoring the dry flat offers the colony again")
	check(g.f.phase == "idle" and g.f.chosen_bait() == "worm", "the rod is idle on the free worm bait")
	check(g.f.counted("worm") == false, "the free worm is not counted by the purse")
	check(g.worm_chip_note() == "" and g.chrome._bait_now()[1] == "지렁이", "an empty basket leaves the bait chip as before")
	# E raises the hoe.
	await _key(KEY_E)
	await steps(1)
	check(g.worm_session.phase == "raised" and g.worm_session.current_key == key, "E raises the hoe at that colony")
	check(g._helm_key_spec() == [[["icon:mouse_left"]]], "the existing left-mouse icon is the only keycap while digging")
	await process_frame
	check(g.worms.wants_mouse() and not g.worms.dragging(), "the hoe is up; the left button is not held yet")
	check(g.worms._hand_rig != null and g.worms._hand_rig.visible and g.worms._hand_hands != null
		and g.worms._hoe != null and g.worms._hoe.visible
		and (g.worms._hoe.get_parent() == g.worms._hand_hands.right
			or g.worms._hoe.get_parent() == g.worms._hand_rig.get_node_or_null("HoeRod"))
		and not g.worms._hand_hands.left.visible and not g.gear.rod.visible,
		"the existing AnglerHands right hand holds the hoe; left is hidden and the rod is put away")
	# With the hoe out only the dug-worm count stays at the bottom right.
	check(not g.bail_control.visible, "the spinning-reel icon is hidden while the hoe is held")
	check(g.chrome.chip.visible and g.chrome._chip_text.text == "캔 갯지렁이 0",
		"the tackle chip shows only the dug worm count while the hoe is held: '%s'" % g.chrome._chip_text.text)
	# The body lowers to 0.80 m over 0.35 s once the hoe is up.
	var stand_eye: float = g.p.eye.position.y
	await steps(6)
	var mid_eye: float = g.p.eye.position.y
	check(mid_eye < stand_eye - 0.05 and mid_eye > 0.80,
		"the eye starts lowering for the hoe (%.2f from %.2f)" % [mid_eye, stand_eye])
	await steps(15)
	check(absf(g.p.eye.position.y - 0.80) <= 0.03, "after 0.35 s the eye is at 0.80 m (%.3f)" % g.p.eye.position.y)
	_check_hoe_hand(g)
	# Walking while bent stands straight up and starts walking at once.
	var walk_from: Vector3 = g.p.global_position
	await _poll_key(KEY_W, true)
	await steps(10)
	var work_eye_after = g.p.get("work_eye")
	var stood_walk: bool = (work_eye_after == null or float(work_eye_after) <= 0.001)
	check(stood_walk and g.worm_session.phase == "idle", "starting to walk stands up and leaves the hoe work")
	check(g.p.eye.position.y > 0.86, "walking raises the eye back up (%.2f)" % g.p.eye.position.y)
	var walked: float = Vector2(g.p.global_position.x - walk_from.x, g.p.global_position.z - walk_from.z).length()
	check(walked > 0.05, "and the angler walks immediately (%.3f m)" % walked)
	await _poll_key(KEY_W, false)
	await steps(2)
	_place(g, Vector3(p.x, ground, p.y))
	await steps(5)
	await _key(KEY_E)
	await steps(21)
	check(absf(g.p.eye.position.y - 0.80) <= 0.03 and g.worm_session.phase == "raised",
		"raising the hoe again lowers the eye (%.2f)" % g.p.eye.position.y)
	# Sitting on the stool while bent cancels the hoe work and uses the stool pose.
	g.press_slot(g.camp.SLOTS)
	await steps(26)
	check(g.camp.seated() and g.worm_session.phase == "idle",
		"sitting on the stool cancels hoe work instead of fighting the seat")
	check(g.p.eye.position.y > 0.95, "the seated eye is not pulled down by hoe work (%.2f)" % g.p.eye.position.y)
	g.camp.stand_up()
	await steps(34)
	check(g.p.eye.position.y > 1.45,
		"standing up from the stool returns to standing eye height (%.2f)" % g.p.eye.position.y)
	await _key(KEY_E)
	await steps(21)
	check(absf(g.p.eye.position.y - 0.80) <= 0.03 and g.worm_session.phase == "raised",
		"the hoe pose lowers again for the dig (%.2f)" % g.p.eye.position.y)
	# Hold the left button for 0.9 s; the tines go into the mud and come out.
	await _mouse(true)
	check(g.worm_session.phase == "digging", "holding the left button turns the soil")
	var guard := 0
	var tip_min := 99.0
	while g.worm_session.phase == "digging" and guard < 90:
		await physics_frame
		guard += 1
		tip_min = minf(tip_min, _hoe_tip_dy(g))
	await process_frame
	var tip_end := _hoe_tip_dy(g)
	check(tip_min <= -0.03, "the hoe tines enter the mud while turning (lowest %.3f m)" % tip_min)
	check(tip_end >= 0.02, "and come back out of the mud before the worms show (%.3f m)" % tip_end)
	check(g.worm_session.phase == "watch" and g.worm_session.worms_left(key) == WormDig.dig_count(key, day),
		"after 0.9 s the worms are revealed: %d" % g.worm_session.worms_left(key))
	check(g.worms._last_event == "dug", "the dig event was raised")
	var view: Dictionary = g.worms._views[key]
	await process_frame
	check(view.pit != null and is_instance_valid(view.pit), "the dug colony shows its carved pit in the lake")
	check((view.worms as Array).size() == g.worm_session.worms_left(key), "worm models match the revealed worms")
	if view.pit != null:
		_ground_check(view.pit, "lake pit")
	# Unpulled worms rest half buried along the rim, never floating over the hole.
	var rest_ok: bool = (view.worms as Array).size() > 0
	var rest_note := ""
	var rim_r := float(TidalWorms._pit_metrics().get("rim", 0.18))
	for i in (view.worms as Array).size():
		var wn: Node3D = view.worms[i]
		if not wn.visible or (view.worm_slots as Array).size() <= i:
			rest_ok = false
			rest_note = "worm %d not resting" % i
			continue
		var slot: Dictionary = view.worm_slots[i]
		if float(slot.expose) < 0.5:
			rest_ok = false
			rest_note = "expose %.2f" % float(slot.expose)
		var sw: Vector3 = slot.start_world
		var tw: Vector3 = slot.tail_world
		if Vector2(sw.x - p.x, sw.z - p.y).length() > rim_r * 0.93 \
				or Vector2(tw.x - p.x, tw.z - p.y).length() > rim_r * 0.93 \
				or absf(sw.y - ground) > 0.03 or absf(tw.y - ground) > 0.03:
			rest_ok = false
			rest_note = "rest outside rim or floating (tail %.2f rim, rim %.2f)" % [Vector2(tw.x - p.x, tw.z - p.y).length(), rim_r]
	var left_node = g.worms.get("_left_hand")
	var pull_node = g.worms.get("_pull_node")
	var pull_shadow = g.worms.get("_pull_shadow")
	check(rest_ok and (left_node == null or not left_node.visible) and (pull_node == null or not pull_node.visible),
		"unpulled worms rest more than half buried inside the pit rim, no hand or pull worm shown yet%s" % ("" if rest_ok else ": " + rest_note))
	await process_frame
	# Dragging too slowly lets the exposed body slip back into the pit wall.
	await _mouse(true)
	var slow_seen := false
	var slow_ok := false
	var slow_note := ""
	for k in 55:
		_motion(1.4)
		await physics_frame
		var ps_s: Dictionary = g.worms.get("_pull_state")
		if str(ps_s.get("mode", "")) == "slow" and bool(ps_s.get("active", false)):
			slow_seen = true
			var lnode_s = g.worms.get("_left_hand")
			slow_ok = float(ps_s.get("exposed", 0.0)) > TidalWorms.PULL_START_EXPOSE + 0.015 \
				and float(ps_s.get("stretch", 1.0)) <= 1.001 \
				and float(ps_s.get("slack", 0.0)) > 0.001 \
				and lnode_s != null and (lnode_s as Node3D).visible
			if not slow_ok:
				slow_note = "expose %.2f stretch %.2f slack %.3f" % [float(ps_s.get("exposed", 0.0)), float(ps_s.get("stretch", 1.0)), float(ps_s.get("slack", 0.0))]
			break
	await _mouse(false)
	await physics_frame
	check(slow_seen and slow_ok, "dragging too slowly slips the worm back into the pit wall with the hand still pinching%s" % ("" if slow_ok else ": " + slow_note))
	await _mouse(true)
	# Pull by moving the mouse down gently: 6 px per physics frame.
	var whole_before: int = g.worm_session.whole
	var pulled := 0
	var pull_seen := false
	var wrist_samples: Array = []
	var pull_ok := true
	var pull_note := ""
	var whole_len := float(TidalWorms._worm_metrics(TidalWorms.WORM_WHOLE).get("length", 0.1577))
	while g.worm_session.whole == whole_before and pulled < 120 and g.worm_session.phase == "watch":
		_motion(MOUSE_STEP)
		await physics_frame
		pulled += 1
		if not pull_seen and g.worm_session.phase == "watch" and g.worm_session.progress >= 0.32 and g.worm_session.progress <= 0.72:
			pull_seen = true
			var ps: Dictionary = g.worms.get("_pull_state")
			var pnode = g.worms.get("_pull_node")
			var lnode = g.worms.get("_left_hand")
			if not bool(ps.get("active", false)) or str(ps.get("key", "")) != key \
					or pnode == null or not (pnode as Node3D).visible \
					or lnode == null or not (lnode as Node3D).visible:
				pull_ok = false
				pull_note = "pull rig not shown"
			else:
				if (view.worms[0] as Node3D).visible:
					pull_ok = false
					pull_note = "resting worm left visible under pulling worm"
				var expo := float(ps.get("exposed", 0.0))
				var strch := float(ps.get("stretch", 1.0))
				var anchor_w: Vector3 = ps.get("anchor", Vector3.ZERO)
				var tail_w: Vector3 = ps.get("tail", Vector3.ZERO)
				var tail_eye: Vector3 = g.p.eye.global_transform * (ps.get("pinch_local", Vector3.ZERO) as Vector3)
				# Actual posed index and thumb pad tips must be on opposite sides of the
				# worm at the tail, not centimetres away at the palm.
				var idx_w: Vector3 = (lnode as Node3D).global_transform * (lnode.call("_tip", "Index") as Vector3)
				var thumb_w: Vector3 = (lnode as Node3D).global_transform * (lnode.call("_tip", "Thumb") as Vector3)
				var tip_mid: Vector3 = (idx_w + thumb_w) * 0.5
				if tip_mid.distance_to(tail_eye) > 0.004:
					pull_ok = false
					pull_note = "left pinch tips %.3f m off tail" % tip_mid.distance_to(tail_eye)
				var along_w := (tail_w - anchor_w).normalized()
				var d_idx := idx_w - tail_w
				d_idx -= along_w * d_idx.dot(along_w)
				var d_thumb := thumb_w - tail_w
				d_thumb -= along_w * d_thumb.dot(along_w)
				var worm_r := float(TidalWorms._worm_metrics(TidalWorms.WORM_WHOLE).get("radius", 0.005))
				if absf(d_idx.length() - worm_r) > 0.0045 or absf(d_thumb.length() - worm_r) > 0.0045 \
						or idx_w.distance_to(thumb_w) > 0.016:
					pull_ok = false
					pull_note = "tips off worm (index %.1f mm, thumb %.1f mm from axis, gap %.1f mm)" % [
						d_idx.length() * 1000.0, d_thumb.length() * 1000.0, idx_w.distance_to(thumb_w) * 1000.0]
				if expo < TidalWorms.PULL_END_EXPOSE - 0.001 or expo > TidalWorms.PULL_START_EXPOSE + 0.001 \
						or strch < 1.0 - 0.001 or strch > TidalWorms.PULL_MAX_STRETCH + 0.001:
					pull_ok = false
					pull_note = "expose/stretch %.2f/%.2f" % [expo, strch]
				var seg := tail_w.distance_to(anchor_w)
				var want := (1.0 - expo) * whole_len * strch
				if absf(seg - want) > 0.006:
					pull_ok = false
					pull_note = "tail length %.3f vs %.3f" % [seg, want]
				var sl := float(ps.get("slack", 0.0))
				if sl < 0.04 * seg or sl > 0.08 * seg + 0.0005:
					pull_ok = false
					pull_note = "steady slack %.3f for %.3f m (want 4-8%%)" % [sl, seg]
				if tail_w.y < float(view.ground_y) + 0.003:
					pull_ok = false
					pull_note = "tail below mud"
				var pshadow = g.worms.get("_pull_shadow")
				if pshadow == null or not (pshadow as Node3D).visible \
						or (pshadow as Node).get_parent() != g.worms.get("_ground_root"):
					pull_ok = false
					pull_note = "no pull contact shadow"
				var collar = g.worms.get("_pull_collar")
				if collar == null or not (collar as Node3D).visible \
						or (collar as Node).get_parent() != g.worms.get("_ground_root") \
						or str((collar as Node).get_meta("worm_role", "")) != "worm_collar" \
						or (collar as Node3D).global_transform.origin.distance_to(anchor_w) > 0.035:
					pull_ok = false
					pull_note = "no small soil collar at the buried entry"
				var rscale: Vector3 = (g.worms._hand_hands.right as Node3D).scale
				if not (lnode as Node3D).scale.is_equal_approx(rscale) or (lnode as Node).get_parent() != g.worms._hand_rig:
					pull_ok = false
					pull_note = "left hand size/parent"
				var pm: ShaderMaterial = null
				for child: Node in (pnode as Node).find_children("*", "MeshInstance3D", true, false):
					pm = (child as MeshInstance3D).material_override as ShaderMaterial
					break
				if pm == null or float(pm.get_shader_parameter("pull_rig")) < 0.5 \
						or absf(float(pm.get_shader_parameter("pull_slack")) - sl) > 0.0005:
					pull_ok = false
					pull_note = "pulled worm missing rig material/slack"
				var rag_code := FileAccess.get_file_as_string("res://assets/photoreal/tidal_worms/worm/material/rag_wiggle.gdshader")
				if rag_code.find("nc.z+=pull_slack*sin(6.2831853*s01)*s_env") < 0 \
						or rag_code.find("pull_exposed+0.026*sin(pull_ang*3.0+1.7)") < 0 \
						or rag_code.find("neck=1.0-0.38*pull_enter") < 0:
					pull_ok = false
					pull_note = "pull shader lacks loose S / ragged tapered buried root"
				if (view.worms as Array).size() > 1:
					var rm: ShaderMaterial = null
					for child: Node in (view.worms[1] as Node).find_children("*", "MeshInstance3D", true, false):
						rm = (child as MeshInstance3D).material_override as ShaderMaterial
						break
					if rm == null or float(rm.get_shader_parameter("pull_rig")) > 0.01:
						pull_ok = false
						pull_note = "rest worm shares pull rig"
		if pull_seen and wrist_samples.size() < 3:
			wrist_samples.append(_wrist_link(g))
	var wrist_ok := wrist_samples.size() == 3
	var wrist_note := ""
	var wrist_gap := 0.0
	var wrist_min := 0.0
	var wrist_clear := INF
	for smp: Dictionary in wrist_samples:
		if not bool(smp.get("ok", false)):
			wrist_ok = false
			wrist_note = str(smp.get("note", "bad wrist sample"))
			continue
		wrist_gap = maxf(wrist_gap, float(smp.get("gap", 1.0)))
		wrist_min = maxf(wrist_min, float(smp.get("min_gap", 1.0)))
		wrist_clear = minf(wrist_clear, float(smp.get("clear", -1.0)))
	if wrist_samples.size() != 3:
		wrist_ok = false
		wrist_note = "only %d wrist frames sampled" % wrist_samples.size()
	elif wrist_gap > 0.020 or wrist_min > 0.005 or wrist_clear < 0.08:
		wrist_ok = false
		wrist_note = "centers %.1f mm, surfaces %.1f mm, clearance %.1f mm" % [
			wrist_gap * 1000.0, wrist_min * 1000.0, wrist_clear * 1000.0]
	check(wrist_ok,
		"over three steady pull frames the glove wrist ring stays joined to the sleeve cuff mouth above the mud (centers %.1f mm, surfaces %.1f mm, clearance %.1f mm)%s" % [
			wrist_gap * 1000.0, wrist_min * 1000.0, wrist_clear * 1000.0, "" if wrist_ok else ": " + wrist_note])
	check(g.worm_session.whole == whole_before + 1 and g.worm_session.torn == 0,
		"moving the mouse down gently pulls one whole worm into the basket (%d frames)" % pulled)
	check(pull_seen and pull_ok,
		"while pulling steadily the left index and thumb tips touch the worm tail across it, the body hangs a loose 4-8%% S, and a small soil collar sits at the buried entry%s" % ("" if pull_ok else ": " + pull_note))
	check(g.worm_session.total() == 1 and g.worm_chip_note() == "캔 갯지렁이 1",
		"the basket counts it and the chip note says 캔 갯지렁이 1")
	var chip: Array = g.chrome._bait_now()
	check(chip[0] == "worm" and chip[1] == "캔 갯지렁이 1", "the existing tackle chip shows the dug worms: %s" % str(chip))
	await process_frame
	check(g.chrome._chip_text.text == "캔 갯지렁이 1" and not g.chrome._chip_alarm.visible,
		"while the hoe is out the chip text is only the dug count: '%s'" % g.chrome._chip_text.text)
	check(not g.bail_control.visible, "the reel icon stays hidden while pulling")
	check(absf(g.p.eye.position.y - 0.80) <= 0.03, "the angler stays bent while watching and pulling (%.2f)" % g.p.eye.position.y)
	await _mouse(false)
	check(not g.worm_session.hold, "letting go of the left button releases the pull")
	# Bait effect on the existing Angling: 8% wait, 1.3x gobies and mullet;
	# a torn piece is 1.0x; a free worm is unchanged; other maps unaffected.
	var f = g.f
	var old_place: String = f._spot_place
	var old_bait: String = f._cast_bait
	var old_rig: String = f._cast_rig
	var old_conditions: Dictionary = f.bite_conditions.duplicate(true)
	var old_spot: Dictionary = f.spot_conditions.duplicate(true)
	var old_dug: String = f._dug_kind
	f._spot_place = WormDig.PLACE
	f._cast_bait = "worm"
	f._cast_rig = "float"
	f._dug_kind = ""
	f.bite_conditions = {"time": "day", "weather": "clear", "tide": "low"}
	f.spot_conditions = {}
	var free_odds: Array = f._species_odds("worm", "float", true)
	f._dug_kind = "whole"
	var whole_odds: Array = f._species_odds("worm", "float", true)
	f._dug_kind = "fragment"
	var torn_odds: Array = f._species_odds("worm", "float", true)
	var favor_ok := true
	var other_ok := true
	var row_count := 0
	for i in range(mini(free_odds.size(), f.catalog.size())):
		var base := float(free_odds[i])
		if base <= 0.0:
			continue
		row_count += 1
		var id := str(f.catalog[i].get("species_id", ""))
		var whole_ratio := float(whole_odds[i]) / base
		var torn_ratio := float(torn_odds[i]) / base
		if absf(torn_ratio - 1.0) > 1e-4:
			other_ok = false
		var want := 1.3 if id in WormDig.FAVOR else 1.0
		if absf(whole_ratio - want) > 1e-3:
			favor_ok = false
	check(row_count > 0 and favor_ok and other_ok,
		"one whole dug worm lifts gobies and mullet 1.3x and leaves the rest; a torn piece is 1.0x (%d rows)" % row_count)
	seed(24680)
	f._dug_kind = ""
	var free_wait: float = f._bite_wait_seconds()
	seed(24680)
	f._dug_kind = "whole"
	var whole_wait: float = f._bite_wait_seconds()
	seed(24680)
	f._dug_kind = "fragment"
	var torn_wait: float = f._bite_wait_seconds()
	check(is_equal_approx(whole_wait, free_wait * 0.92) and is_equal_approx(torn_wait, free_wait),
		"a whole dug worm shortens the wait 8%%: %.3f -> %.3f (torn %.3f)" % [free_wait, whole_wait, torn_wait])
	# Other maps: no change at all even if a dug kind were held.
	var saved_whole_odds := whole_odds
	f._spot_place = "sanbit_reservoir"
	f._dug_kind = "whole"
	var res_river_whole: Array = f._species_odds("worm", "float", true)
	seed(24680)
	var river_wait_whole: float = f._bite_wait_seconds()
	f._dug_kind = ""
	var res_river_free: Array = f._species_odds("worm", "float", true)
	seed(24680)
	var river_wait_free: float = f._bite_wait_seconds()
	check(str(res_river_whole) == str(res_river_free) and is_equal_approx(river_wait_whole, river_wait_free),
		"another map ignores the dug worm bonus")
	f._spot_place = old_place
	f._cast_bait = old_bait
	f._cast_rig = old_rig
	f._dug_kind = old_dug
	f.bite_conditions = old_conditions
	f.spot_conditions = old_spot
	check(saved_whole_odds.size() == free_odds.size(), "odds arrays have the catalog's rows")
	# A reservation that never meets a bite is put back without being used.
	g.worm_session.whole = 2
	g.worm_session.torn = 1
	f._drop_dug()
	f._dug_kind = g.worm_session.reserve()
	check(f._dug_kind == "whole" and g.worm_session.total() == 3, "a cast reserves a whole worm without using it")
	f.cancel()
	check(f._dug_kind == "" and g.worm_session.total() == 3, "a cast brought in before a bite keeps the worm")
	f._dug_kind = g.worm_session.reserve()
	f._use_dug_for_bite()
	check(g.worm_session.whole == 1 and g.worm_session.torn == 1, "the first bite uses one whole worm")
	f._dug_kind = g.worm_session.reserve()
	f._use_dug_for_bite()
	f._dug_kind = g.worm_session.reserve()
	check(f._dug_kind == "fragment" and g.worm_session.whole == 0, "the last whole is used before the torn piece")
	f._use_dug_for_bite()
	check(g.worm_session.total() == 0 and f._dug_kind == "", "a torn piece is used once too")
	# E again fills the colony; same day refuses a re-dig; next day it is back.
	g.worm_session.whole = 1
	g.worm_session.torn = 0
	await _key(KEY_E)
	await steps(1)
	check(g.worm_session.phase == "filling", "E again starts filling the dug colony")
	guard = 0
	while g.worm_session.phase == "filling" and guard < 90:
		await physics_frame
		guard += 1
	await process_frame
	check(g.worm_session.phase == "idle" and int(g.worm_session.record(key).get("filled_day", -1)) == day,
		"0.8 s later the colony is filled and recorded today")
	check(view.fill != null and is_instance_valid(view.fill) and view.pit == null,
		"the filled mound is shown in place of the pit")
	check(g.worm_chip_note() == "캔 갯지렁이 1", "the basket still holds what was dug (%d)" % g.worm_session.total())
	await steps(28)
	check(g.p.get("work_eye") != null and float(g.p.get("work_eye")) <= 0.001 and g.p.eye.position.y > 1.45,
		"after filling the angler stands back up (eye %.2f)" % g.p.eye.position.y)
	check(g.bail_control.visible, "the reel icon comes back after the hoe is put away")
	await _key(KEY_E)
	await steps(1)
	check(g.worm_session.phase == "idle", "the filled colony refuses E on the same day")
	check(g.worm_session.total() == 1, "refusing does not empty the basket")
	# A too-fast pull breaks the worm and shows the torn fragment model in the pit.
	var site2: Dictionary = {}
	for c2: Dictionary in g.worms.colonies:
		if str(c2.key) != key and WormDig.dig_count(str(c2.key), day) > 0:
			site2 = c2
			break
	check(not site2.is_empty(), "a second colony with a worm exists for the torn-piece shot")
	if not site2.is_empty():
		var p2: Vector2 = site2.pos
		var g2 := TidalWorms.visual_ground(p2.x, p2.y)
		_place(g, Vector3(p2.x, g2, p2.y))
		await steps(5)
		await _key(KEY_E)
		await steps(22)
		await _mouse(true)
		guard = 0
		while g.worm_session.phase == "digging" and guard < 90:
			await physics_frame
			guard += 1
		_place(g, Vector3(p2.x, g2, p2.y))
		var snap_seen := false
		var snap_ok := true
		var snap_note := ""
		guard = 0
		while g.worm_session.phase == "watch" and guard < 12 and not snap_seen:
			_motion(70.0)
			await physics_frame
			guard += 1
			if float(g.worms.get("_pull_snap_t")) > 0.0:
				snap_seen = true
				var ps: Dictionary = g.worms.get("_pull_state")
				var pn = g.worms.get("_pull_node")
				var ln = g.worms.get("_left_hand")
				var v2: Dictionary = g.worms._views[str(site2.key)]
				if not bool(ps.get("active", false)) or str(ps.get("mode", "")) != "snap" \
						or float(ps.get("stretch", 0.0)) > TidalWorms.PULL_MAX_STRETCH + 0.001 \
						or float(ps.get("thin", 0.0)) < 0.3 or float(ps.get("taut", 0.0)) < 0.8 \
						or float(ps.get("slack", 1.0)) > 0.0005 \
						or pn == null or not (pn as Node3D).visible \
						or ln == null or not (ln as Node3D).visible \
						or v2.get("fragment") != null:
					snap_ok = false
					snap_note = "snap pose not straight/taut/thin or fragment too early"
		await _mouse(false)
		var frag_guard := 0
		while frag_guard < 30 and g.worms._views[str(site2.key)].get("fragment") == null:
			await physics_frame
			frag_guard += 1
		await process_frame
		var view2: Dictionary = g.worms._views[str(site2.key)]
		var hand_rig = g.worms.get("_hand_rig")
		var frag = view2.get("fragment")
		var frag_ok: bool = g.worm_session.torn >= 1 and frag != null and is_instance_valid(frag) \
			and (frag as Node3D).visible and str((frag as Node).get_meta("worm_role", "")) == "fragment" \
			and str((frag as Node).get_meta("worm_scene", "")).ends_with("ragworm_fragment.tscn") \
			and bool((frag as Node).get_meta("worm_held_in_hand", false)) \
			and hand_rig != null and (frag as Node).get_parent() == hand_rig \
			and g.worms.get("_left_hand") != null and (g.worms._left_hand as Node3D).visible
		check(snap_seen and snap_ok, "a too-fast pull goes straight, taut and thin without snapping instantly%s" % ("" if snap_ok else ": " + snap_note))
		check(frag_ok, "after the snap the torn fragment sits in the left hand")
		check(g.worm_session.torn == 1, "the snapped torn piece is counted once")
	# Leaving the flat empties the basket; another map has no worm places.
	check(g.travel("sanbit_reservoir"), "leaves for the reservoir")
	await steps(3)
	check(g.worms == null and g.worm_session.total() == 0 and g.worm_chip_note() == "",
		"leaving the tidal flat empties the basket")
	check(g.worm_session.reserve() == "", "nothing to put on the hook on another map")
	check(g.worms == null and g.w.get_node_or_null("TidalWorms") == null, "the reservoir has no worm node")
	check(g._helm_key_spec() == [], "no worm keycap on another map")
	check(g.gear.rod.visible, "leaving the flat restores the real rod in the hand")
	check(g.worm_session.sites.has(key), "the session remembers the pits for this run")
	await _free_lake(g)
