extends SceneTree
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
const LAKE := preload("res://Lake.tscn")
const DT := 1.0 / 60.0
const DIG_DAY := 300
const DIG_MINUTE := 900.0
const GROUND_TOL := 0.01
const MOUSE_STEP := 6.0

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
	for n: Node in node.find_children("*", "MeshInstance3D", true, false):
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


func map_and_views() -> void:
	map = await _make_map()
	check(TidalWorms.models_ready(), "the delivered worm models are all there")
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
	check(shape_ok and trace_bad == 0, "every colony has 8-15 distinct traces inside a 30-50 cm radius")
	check(min_colony_gap >= TidalWorms.COLONY_GAP - 0.01, "colonies sit at least %.1f m apart: %.2f m" % [TidalWorms.COLONY_GAP, min_colony_gap])
	# Terrain rules.
	var rule_ok := true
	var bad_rule := ""
	for s: Dictionary in sites:
		var p: Vector2 = s.pos
		var why := ""
		if p.x * p.x + p.y * p.y > pow(map.walk_radius - TidalWorms.WALK_MARGIN + 0.01, 2.0): why = "walk"
		elif p.y > TidalWorms.LAND_Z: why = "land"
		elif p.distance_to(WormDig.WEIR_AT) < WormDig.WEIR_CLEAR - 0.001: why = "weir"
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
	# Every trace and decoy mark sits on the drawn ground within 1 cm.
	var trace_checked := 0
	var worst_trace := 0.0
	var trace_ok := true
	for c: Dictionary in colonies:
		var view: Dictionary = worms._views[str(c.key)]
		var marks: Array = view.marks
		if marks.size() != (c.traces as Array).size():
			trace_ok = false
		for m: Node3D in marks:
			var st := _point_states(m)
			if st.is_empty():
				trace_ok = false
				continue
			var miny: float = st.min_y
			var pts: Array[Vector3] = st.pts
			var center: Vector2 = st.origin
			var rmax: float = st.rmax
			for p: Vector3 in pts:
				var dh := TidalWorms.scanned_drawn_height(p.x, p.z)
				var vh := TidalWorms.visual_ground(p.x, p.z)
				if p.y <= miny + 0.0015:
					worst_trace = maxf(worst_trace, maxf(absf(p.y - dh), absf(p.y - vh)))
				if Vector2(p.x - center.x, p.z - center.y).length() >= rmax - 0.002:
					worst_trace = maxf(worst_trace, maxf(absf(p.y - dh), absf(p.y - vh)))
			trace_checked += 1
	check(trace_ok and trace_checked > 0 and worst_trace <= GROUND_TOL,
		"all %d worm traces touch the drawn ground within 1 cm (worst %.2f mm)" % [trace_checked, worst_trace * 1000.0])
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
	var clods: Array = v0.clods
	check(clods.size() == 2, "two clods of turned mud lie beside the pit (%d)" % clods.size())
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
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = down
		root.push_input(e, true)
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


func lake_case() -> void:
	var g = await _new_lake("worms")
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
	_place(g, Vector3(p.x, ground, p.y))
	await steps(5)
	# Time window: 15:00 is within two hours before low to flood start (day).
	check(g.clock.minute >= 890.0 and g.clock.minute < 1070.0 and WormDig.can_dig(g.clock.minute),
		"the fixed play clock is inside the digging window: %.1f" % g.clock.minute)
	# Out of the window E does nothing.
	g.clock.set_minute(600.0)
	await steps(1)
	check(not g.worms.offers(g.p.global_position), "in the middle of the ebb the colony is not offered")
	await _key(KEY_E)
	check(g.worm_session.phase == "idle", "E outside the digging window does nothing")
	g.clock.set_minute(DIG_MINUTE)
	await steps(1)
	check(g.worms.offers(g.p.global_position), "standing 1.2 m from a colony offers E")
	check(g._helm_key_spec() == [[["E"]]], "only the existing short [E] keycap shows: %s" % str(g._helm_key_spec()))
	check(g.f.phase == "idle" and g.f.chosen_bait() == "worm", "the rod is idle on the free worm bait")
	check(g.f.counted("worm") == false, "the free worm is not counted by the purse")
	check(g.worm_chip_note() == "" and g.chrome._bait_now()[1] == "지렁이", "an empty basket leaves the bait chip as before")
	# E raises the hoe.
	await _key(KEY_E)
	await steps(1)
	check(g.worm_session.phase == "raised" and g.worm_session.current_key == key, "E raises the hoe at that colony")
	check(g._helm_key_spec() == [[["icon:mouse_left"]]], "the existing left-mouse icon is the only keycap while digging")
	check(g.worms.wants_mouse() and not g.worms.dragging(), "the hoe is up; the left button is not held yet")
	check(g.worms._hand_rig != null and g.worms._hand_rig.visible and g.worms._hand_hands != null
		and g.worms._hoe != null and g.worms._hoe.visible
		and g.worms._hoe.get_parent() == g.worms._hand_hands.right
		and not g.worms._hand_hands.left.visible and not g.gear.rod.visible,
		"the existing AnglerHands right hand holds the hoe; left is hidden and the rod is put away")
	# Hold the left button for 0.9 s.
	await _mouse(true)
	check(g.worm_session.phase == "digging", "holding the left button turns the soil")
	var guard := 0
	while g.worm_session.phase == "digging" and guard < 90:
		await physics_frame
		guard += 1
	check(g.worm_session.phase == "watch" and g.worm_session.worms_left(key) == WormDig.dig_count(key, day),
		"after 0.9 s the worms are revealed: %d" % g.worm_session.worms_left(key))
	check(g.worms._last_event == "dug", "the dig event was raised")
	var view: Dictionary = g.worms._views[key]
	await process_frame
	check(view.pit != null and is_instance_valid(view.pit), "the dug colony shows its carved pit in the lake")
	check((view.worms as Array).size() == g.worm_session.worms_left(key), "worm models match the revealed worms")
	if view.pit != null:
		_ground_check(view.pit, "lake pit")
	await process_frame
	# Pull by moving the mouse down gently: 6 px per physics frame.
	var whole_before: int = g.worm_session.whole
	var pulled := 0
	while g.worm_session.whole == whole_before and pulled < 120 and g.worm_session.phase == "watch":
		_motion(MOUSE_STEP)
		await physics_frame
		pulled += 1
	check(g.worm_session.whole == whole_before + 1 and g.worm_session.torn == 0,
		"moving the mouse down gently pulls one whole worm into the basket (%d frames)" % pulled)
	check(g.worm_session.total() == 1 and g.worm_chip_note() == "캔 갯지렁이 1",
		"the basket counts it and the chip note says 캔 갯지렁이 1")
	var chip: Array = g.chrome._bait_now()
	check(chip[0] == "worm" and chip[1] == "캔 갯지렁이 1", "the existing tackle chip shows the dug worms: %s" % str(chip))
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
	await _key(KEY_E)
	await steps(1)
	check(g.worm_session.phase == "idle", "the filled colony refuses E on the same day")
	check(g.worm_session.total() == 1, "refusing does not empty the basket")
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
