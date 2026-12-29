extends "res://tools/CheckedTree.gd"
## CI: (?m)^NEGRO_WIRE_TRIAL: [1-9]\d* checks, 0 failures$
## Blackwater teeth and the wire leader: purchase with existing points and
## shelf, old purse files unchanged, the wire condition on the blackwater's
## bite odds and wait only, teeth fray without wire (including lure) and not
## with it, the fray time at the spec's 1.4 over, and the non-text signs
## (frayed line end, bite chatter, tip tremble) that carry the damage.
## No save overwrite, no new catalog rows, no hint sentence added.
const Purse := preload("res://scripts/shop/Purse.gd")
const Teeth := preload("res://scripts/fishing/Teeth.gd")
const TackleSounds := preload("res://scripts/audio/TackleSounds.gd")
const MapCatalog := preload("res://maps/MapCatalog.gd")
const Technique := preload("res://Technique.gd")
const Shelf := preload("res://ui/ShopShelf.gd")
const TacklePictures := preload("res://ui/TacklePictures.gd")
const TackleItems := preload("res://assets/TackleItems.gd")
const CoverRun := preload("res://scripts/fishing/CoverRun.gd")
const SizeClass := preload("res://scripts/data/SizeClass.gd")

var checks := 0
var failures := 0
var lake


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, name: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("NEGRO_WIRE_FAIL: " + name)


func _row(catalog: Array, id: String) -> int:
	for i in catalog.size():
		if str(catalog[i].get("species_id", "")) == id:
			return i
	return -1


func _write(path: String, data: Dictionary) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(data))
	f.close()


func _strike(id: String, cm: float, wire: bool, rig := "float", place := "amazon_blackwater", wear := 0.0) -> Dictionary:
	var f = lake.f
	f.cancel()
	f.tug = null
	f.phase = "fight"
	f._spot_place = place
	f._cast_rig = rig
	f.rig = rig
	f.index = _row(f.catalog, id)
	f.hooked_cm = cm
	f.hook_size = 5
	f.tech = Technique.new()
	f.state = {}
	f.wear_slot = -1
	f.bail_open = false
	f.equipment.rows[0].fill(0.0)
	if wear > 0.0:
		var row: PackedFloat64Array = f.equipment.rows[0]
		row[2] = wear
		f.equipment.rows[0] = row
	f.purse.set_wire(wire)
	f.struck.emit(30.0)
	return f.state


## Sets up a cast outside the fight with no fish on the line, so the leader
## under the float is the rod's saved one.
func _float_phase(phase_name := "wait", wire := false) -> void:
	var f = lake.f
	if not f.purse.set_wire(wire):
		f.purse.wire = true
		f.purse.set_wire(wire)
	f.phase = phase_name
	f.rig = "float"
	f.tech = Technique.new()
	f.spin = null
	f.clung = null
	f.story = null
	f.start = lake.p.eye.global_position + Vector3(0, -.2, -2.0)
	f.target = f.start
	f.in_from = f.start
	f.in_s = 1.0
	f.timer = 1.0
	f.bob = lake.p.eye.global_position + Vector3(.15, -1.0, -1.5)
	f.wear_slot = -1
	f.cover.reset()
	lake.gear.update_gear(f, 1.0 / 60.0)


func _set_wear(slot: int, value: float) -> void:
	var row: PackedFloat64Array = lake.f.equipment.rows[slot]
	row[2] = value
	lake.f.equipment.rows[slot] = row


func _run() -> void:
	var folder := DirAccess.create_temp("negro-wire-XXXXXX")
	var root_dir := folder.get_current_dir()
	lake = load("res://Lake.tscn").instantiate()
	lake.save_path = root_dir.path_join("save.json")
	lake.aquarium_save_path = root_dir.path_join("decor.json")
	lake._shop_profile_dir = root_dir
	root.add_child(lake)
	await process_frame
	lake.menu("play")
	lake.pointer.mode = "drag"
	lake.set_physics_process(false)
	lake._landed_once = true
	for call: Dictionary in lake.f.landed.get_connections(): lake.f.landed.disconnect(call.callable)

	# --- Old purse files read unchanged; the wire is bought for 300 once. ---
	var old_path := root_dir.path_join("old.purse-v1.json")
	_write(old_path, {"version": 1, "points": 350, "bait": {}, "hooks": [5], "paid": [], "settled": {}})
	var old := Purse.new(old_path)
	_check(not old.locked and not old.has_wire() and not old.wire_fitted() and old.points == 350, "an old purse reads without a wire")
	_check(not old._data().has("wire") and not old._data().has("wire_on"), "an old purse keeps its old keys")
	_check(Purse.WIRE_PRICE == 300 and old.buy_wire() == "" and old.points == 50 and old.has_wire() and old.wire_fitted(), "the wire costs 300 and is fitted when bought")
	_check(old._data().wire == true and old._data().wire_on == true and old.buy_wire() == "이미 있어요" and old.points == 50, "it is bought once and its two booleans are kept")
	var loaded := Purse.new(old_path)
	_check(loaded.has_wire() and loaded.wire_fitted() and loaded.points == 50, "the wire survives a reload")
	_check(loaded.set_wire(false) and not loaded.wire_fitted() and Purse.new(old_path).has_wire() and not Purse.new(old_path).wire_fitted(), "leaving the wire off is saved")
	_check(loaded.set_wire(true) and loaded.wire_fitted(), "and fitting it again is saved")
	var poor_path := root_dir.path_join("poor.purse-v1.json")
	_write(poor_path, {"version": 1, "points": 299, "bait": {}, "hooks": [5], "paid": [], "settled": {}})
	var poor := Purse.new(poor_path)
	_check(poor.buy_wire() == "100원이 모자라요" and not poor.has_wire() and poor.points == 299, "299 points cannot buy it")
	var bad_path := root_dir.path_join("bad-wire.purse-v1.json")
	_write(bad_path, {"version": 1, "points": 1, "bait": {}, "hooks": [5], "paid": [], "settled": {}, "wire": false, "wire_on": true})
	_check(Purse._read(bad_path).is_empty(), "a fitted wire without ownership is not a purse")

	# --- The lodge shelf sells it in the hooks-and-leaders column. ---
	var shelf := Shelf.new()
	root.add_child(shelf)
	await process_frame
	var shop_purse := Purse.new(root_dir.path_join("shelf.purse-v1.json"))
	shop_purse.earn(350)
	shelf.open(shop_purse, 5)
	_check(shelf._rows.has("wire") and shelf._rows["wire"].buy.visible and shop_purse.points == 350, "the shelf shows the wire at 300")
	shelf.buy("wire")
	_check(shop_purse.has_wire() and shop_purse.points == 50 and shop_purse.wire_fitted(), "buying on the shelf spends the purse's points")
	_check(shelf._rows["wire"].had.text == "쓰는 중" and not shelf._rows["wire"].buy.visible, "the shelf marks it as fitted")
	shelf.queue_free()
	await process_frame

	# --- Wire odds only on the blackwater, and only while fitted. ---
	var f = lake.f
	f.purse = loaded
	f.species_weights = MapCatalog.NEGRO
	f._spot_place = "amazon_blackwater"
	f._cast_rig = "float"
	f.rig = "float"
	f._cast_bait = "worm"
	f.spot_conditions = {}
	f.bite_conditions = {"time": "day", "weather": "clear"}
	f.gathered = 0.0
	f.chum_read = {}
	f.purse.set_wire(true)
	var no_wire: Array = f._species_odds("worm", "float", false, false)
	var with_wire: Array = f._species_odds("worm", "float", false, true)
	var peacock := _row(f.catalog, "peacock_bass")
	var piranha := _row(f.catalog, "red_piranha")
	_check(is_equal_approx(float(with_wire[peacock]) / maxf(float(no_wire[peacock]), 1e-9), .8), "the wire cuts a peacock bass's odds to 0.8")
	_check(is_equal_approx(float(with_wire[piranha]) / maxf(float(no_wire[piranha]), 1e-9), 1.0), "a piranha's odds stay as they were")
	var wait_scale: float = f._wire_wait_scale()
	var before_sum := 0.0
	var after_sum := 0.0
	for i in no_wire.size():
		before_sum += float(no_wire[i])
		after_sum += float(with_wire[i])
	_check(wait_scale > 1.0 and is_equal_approx(wait_scale, before_sum / after_sum), "the wire stretches the wait by before sum over after sum: %.4f" % wait_scale)
	_check(f._wire_condition() == {"wire": "on"}, "the wire condition is put on the blackwater")
	f.purse.set_wire(false)
	_check(f._wire_condition().is_empty() and is_equal_approx(f._wire_wait_scale(), 1.0), "leaving the wire off restores old odds and wait")
	f.purse.set_wire(true)
	f._spot_place = "sanbit_reservoir"
	_check(f._wire_condition().is_empty() and is_equal_approx(f._wire_wait_scale(), 1.0), "other maps never get the wire condition")
	f._spot_place = "amazon_blackwater"
	f.purse.set_wire(false)
	# The bench offers both leaders once owned, and the plain one can be chosen.
	var opts: Array = lake.tackle_bench._options(&"leader")
	_check(opts.size() == 2 and opts[0].id == "leader" and opts[1].id == "wire" and opts[1].owned and not opts[1].chosen, "the tackle page offers the wire once owned")
	_check(f.set_wire(true) and lake.tackle_bench._options(&"leader")[1].chosen, "the tackle page marks the fitted wire")
	f.rig = "lure"
	f.phase = "idle"
	var lure_opts: Array = lake.tackle_bench._options(&"leader")
	_check(lure_opts[0].selectable and lure_opts[1].selectable and f.set_wire(true) and lake.tackle_bench.spec(&"leader") == "와이어 목줄", "the wire leader can be fitted on a lure rod too")
	f.set_wire(false)
	f.rig = "float"
	_check(TacklePictures.key_of(&"leader", {"wire": true}) == "leader:wire" and TacklePictures.key_of(&"leader", {"wire": false}) == "leader", "the wire leader has its own picture key")
	var plain_item: Node3D = TackleItems.build(&"leader", {"worn": 0.0, "wire": false}, Callable())
	var wire_item: Node3D = TackleItems.build(&"leader", {"worn": 0.0, "wire": true}, Callable())
	var plain_part: MeshInstance3D = plain_item.find_children("*", "MeshInstance3D", true, false)[0]
	var wire_part: MeshInstance3D = wire_item.find_children("*", "MeshInstance3D", true, false)[0]
	_check(plain_part.material_override != wire_part.material_override, "the wire leader card shows a different finish from the soft leader")
	plain_item.free()
	wire_item.free()

	# --- Teeth fray: red piranha on the blackwater, no wire -> fray 2.8 a s. ---
	f.purse.set_wire(false)
	var p_ps := _strike("red_piranha", 20.0, false)
	_check(p_ps.get("fray", 0.0) > 0.0 and p_ps.get("fray_from", "") == "teeth" and p_ps.get("scars", false) == true, "a hooked red piranha marks the leader as tooth-worn")
	_check(is_equal_approx(float(p_ps.fray), 2.0 * 1.4) and is_equal_approx(float(p_ps.leader_new), 111.0), "the first bite starts at 1.4 over, x2.8 a second")
	var lure_state := _strike("red_piranha", 20.0, false, "lure")
	_check(lure_state.get("fray_from", "") == "teeth" and lure_state.get("fray", 0.0) > 0.0, "a lure hook is frayed by the same teeth")
	var bass_state := _strike("peacock_bass", 45.0, false)
	_check(not bass_state.has("fray_from") and bass_state.get("fray", 0.0) == 0.0, "a peacock bass without teeth does not fray the leader")
	var wire_state := _strike("red_piranha", 20.0, true)
	_check(not wire_state.has("fray_from") and wire_state.get("fray", 0.0) == 0.0 and not wire_state.get("scars", false), "a fitted wire stops the piranha's teeth")
	var other_state := _strike("red_piranha", 20.0, false, "lure", "sanbit_reservoir")
	_check(not other_state.has("fray_from"), "the teeth rule is off on other maps")

	# The spec's 1.4 table: tension 78 parts a fresh 111 leader in 20-24 s;
	# below 45 it is spared. The same test drives Angling._fray directly.
	f.state = {"tension": 78.0, "fray": 2.0 * 1.4, "fray_from": "teeth", "leader_new": 111.0,
		"leader": 111.0, "break_limit": 106.4, "weakest": "line", "scars": true, "whole": 106.4}
	var dt := 1.0 / 60.0
	var t := 0.0
	while float(f.state.leader) > 78.0 and t < 60.0:
		f._fray(dt)
		t += dt
	_check(t >= 20.0 and t <= 24.0, "at tension 78 the tooth-worn leader reaches the break in 20-24 s: %.2f s" % t)
	f.state.tension = 45.0
	f.state.leader = 111.0
	f.state.break_limit = 106.4
	f.state.weakest = "line"
	for i in 3600:
		f._fray(dt)
	_check(is_equal_approx(float(f.state.leader), 111.0), "at 45 and below the teeth spare the leader for a minute")
	f.state.fray = 0.0
	f.state.tension = 78.0
	f.state.leader = 111.0
	f._fray(60.0)
	_check(is_equal_approx(float(f.state.leader), 111.0), "no fray rate means no loss")

	# Saving the worn leader: the existing wear slot keeps the loss.
	f.state = {"tension": 60.0, "fray": 2.8, "fray_from": "teeth", "leader_new": 111.0,
		"leader": 80.0, "scars": true, "whole": 106.4}
	var slot: int = f.hand_slot()
	f.wear_slot = slot
	f.equipment.rows[slot].fill(0.0)
	f.save_wear()
	_check(slot >= 0 and f.equipment.rows[slot][2] > 0.0, "the tooth-worn leader is saved in the existing leader wear slot")

	# --- Non-text signs: frayed end, chatter, tip tremble. ---
	f.phase = "fight"
	f.state = {"tension": 70.0, "fray": 2.8, "fray_from": "teeth", "leader_new": 111.0,
		"leader": 100.0, "scars": true, "whole": 106.4, "fish_side": 0.0, "distance": 20.0}
	f.tech = Technique.new()
	var amount: float = lake.gear._fray_amount(f)
	_check(amount >= .35 and amount <= 1.0 and is_equal_approx(amount, Teeth.fray_amount(f.state)), "the tackle draws the frayed end for a tooth-worn leader: %.2f" % amount)
	f.rig = "float"
	f.start = lake.p.eye.global_position
	f.bob = f.start + Vector3(0, -.4, -7.0)
	f.target = f.bob
	f.state.distance = 20.0
	f.state.weakest = "leader"
	f.state.break_limit = 100.0
	lake.gear.update_gear(f, 1.0 / 60.0)
	_check(lake.gear._frayed > 0.0 and lake.gear.hung_line.size() > 1 and lake.gear.line.mesh == lake.gear.cast_line, "the hanging line is drawn with a frayed tip above the water")
	# The tooth wear belongs to the leader under the float, at its true place:
	# a 36 cm leader and the existing HookRig below the float, not fur from the float.
	# During the fight the display follows the fight state.
	f.phase = "fight"
	f.rig = "float"
	f.purse.set_wire(false)
	f.tech = Technique.new()
	f.start = lake.p.eye.global_position + Vector3(0, -.2, -2.0)
	f.target = f.start
	f.in_from = f.start
	f.in_s = 1.0
	f.timer = 1.0
	f.bob = lake.p.eye.global_position + Vector3(.15, -1.0, -1.5)
	f.cover.reset()
	f.wear_slot = -1
	for row: PackedFloat64Array in f.equipment.rows: row.fill(0.0)
	var common := {"tension": 70.0, "fish_side": 0.0, "distance": 20.0, "weakest": "leader", "break_limit": 100.0, "whole": 106.4}
	var leader_vertices := func() -> int:
		if lake.gear._leader_mesh.get_surface_count() == 0:
			return 0
		return (lake.gear._leader_mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	var fuzz_vertices := func() -> int:
		if lake.gear._fuzz_mesh.get_surface_count() == 0:
			return 0
		return (lake.gear._fuzz_mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	# Intact: straight leader and hook, no fuzz.
	f.state = common.merged({"fray_from": "", "leader_new": 111.0, "leader": 111.0})
	f.purse.set_wire(false)
	lake.gear.update_gear(f, 1.0 / 60.0)
	var plain_info: Dictionary = lake.gear._leader_state(f)
	_check(lake.gear.leader_line.visible and not lake.gear.wire_line.visible and not lake.gear.leader_fuzz.visible and lake.gear._hook_rig != null and lake.gear._hook_rig.visible, "an intact float rig hangs the leader and hook under the float")
	_check(not plain_info.broken and is_equal_approx(float(plain_info.damage), 0.0) and leader_vertices.call() > 0, "an intact leader has a clean tube and no fray")
	# 35%: lower part slightly kinked and scuffed, hook and no lint yet.
	f.state = common.merged({"fray_from": "teeth", "leader_new": 111.0, "leader": 111.0, "scars": true})
	lake.gear.update_gear(f, 1.0 / 60.0)
	var light_info: Dictionary = lake.gear._leader_state(f)
	_check(is_equal_approx(float(light_info.damage), .35) and lake.gear._hook_rig.visible and fuzz_vertices.call() == 0, "35 percent tooth wear kinks and scuffs the leader while keeping the hook")
	# 70%: more kink plus a few short thin lint fibers, still with the hook.
	f.state["leader"] = 111.0 - ((.70 - .35) / .65) * 111.0 * .25
	lake.gear.update_gear(f, 1.0 / 60.0)
	var mid_info: Dictionary = lake.gear._leader_state(f)
	_check(is_equal_approx(float(mid_info.damage), .70) and lake.gear._hook_rig.visible and fuzz_vertices.call() > 0, "70 percent tooth wear adds short fuzz fibers without dropping the hook")
	# 100% (broken): no hook, only a short curled remainder.
	f.state = common.merged({"fray_from": "teeth", "leader_new": 111.0, "leader": 0.0, "broken_part": "leader", "scars": true})
	lake.gear.update_gear(f, 1.0 / 60.0)
	var broken_info: Dictionary = lake.gear._leader_state(f)
	_check(bool(broken_info.broken) and not lake.gear._hook_rig.visible and lake.gear.leader_line.visible and fuzz_vertices.call() > 0, "a broken leader shows a short curled end and no hook")
	# Wire: straight silver leader, full hook, unaffected by tooth damage.
	f.state["leader"] = 111.0 - 27.75
	f.purse.set_wire(true)
	lake.gear.update_gear(f, 1.0 / 60.0)
	var wire_info: Dictionary = lake.gear._leader_state(f)
	_check(bool(wire_info.wire) and not wire_info.broken and is_equal_approx(float(wire_info.damage), 0.0), "the wire leader ignores tooth wear")
	_check(lake.gear.wire_line.visible and not lake.gear.leader_line.visible and not lake.gear.leader_fuzz.visible and lake.gear._hook_rig.visible and (lake.gear._wire_mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() > 0, "a fitted wire draws a straight silver leader and hook")
	f.purse.set_wire(false)
	f.state.erase("fray_from")
	_check(lake.gear._fray_amount(f) == 0.0, "other leaders draw no tooth fray")
	var clip: AudioStreamWAV = TackleSounds.clip(TackleSounds.FRAY)
	_check(clip != null and clip.resource_name == "fray" and clip.data.size() > 2 * 2000, "the tooth chatter is a real short clip")
	lake.audible = true
	lake._next_creak = 0.0
	f.state["tension"] = 70.0
	f.state["fray_from"] = "teeth"
	lake._sing()
	_check(lake.tackle_news == TackleSounds.FRAY and lake.creak_audio.stream.resource_name == "fray", "the worn leader chatters over the line's player")
	f.phase = "idle"
	f.cancel()

	# --- Between fights the rod shows the leader now tied on it ---
	for row: PackedFloat64Array in f.equipment.rows: row.fill(0.0)
	lake.camp.hand = 0
	var slot0: int = f.hand_slot()
	# ① Broken, then replaced: a fresh cast is clean, even with stale state.
	f.phase = "fight"
	f.state = common.merged({"fray_from": "teeth", "leader_new": 111.0, "leader": 0.0, "broken_part": "leader", "scars": true})
	f.wear_slot = slot0
	lake.gear.update_gear(f, 1.0 / 60.0)
	var fight_broken: Dictionary = lake.gear._leader_state(f)
	_check(bool(fight_broken.broken), "during the fight the broken leader comes from the fight state")
	f.cancel()
	_check(not f.state.has("broken_part") and not f.state.has("fray_from"), "cancel clears the fight's leader marks")
	_check(is_equal_approx(f.equipment.rows[slot0][2], 1.0), "the broken leader is saved in the rod's wear slot")
	_set_wear(slot0, 0.0)
	f.state = {"broken_part": "leader", "fray_from": "teeth", "leader_new": 111.0, "leader": 0.0}
	_float_phase("wait", false)
	var fresh_info: Dictionary = lake.gear._leader_state(f)
	_check(not fresh_info.broken and is_equal_approx(float(fresh_info.damage), 0.0) and lake.gear._hook_rig.visible and not lake.gear.leader_fuzz.visible, "after replacing a broken leader the next cast hangs a clean leader and hook")
	# ② 70% worn and not replaced: the next cast still shows 70%.
	_set_wear(slot0, 0.70)
	_float_phase("wait", false)
	var worn_info: Dictionary = lake.gear._leader_state(f)
	_check(is_equal_approx(float(worn_info.damage), 0.70) and not worn_info.broken and lake.gear._hook_rig.visible and fuzz_vertices.call() > 0, "a 70 percent worn leader is still shown at 70 percent on the next cast")
	_float_phase("wait", true)
	var wire_saved_info: Dictionary = lake.gear._leader_state(f)
	_check(bool(wire_saved_info.wire) and not wire_saved_info.broken and is_equal_approx(float(wire_saved_info.damage), 0.0) and lake.gear.wire_line.visible and lake.gear._hook_rig.visible, "a fitted wire still overrides the saved leader wear")
	f.purse.set_wire(false)
	# ③ The drowned forest breaks the leader; after replacing it the hook is back.
	for row: PackedFloat64Array in f.equipment.rows: row.fill(0.0)
	f.phase = "fight"
	f.state = common.merged({"tension": 50.0, "fray_from": "teeth", "leader_new": 111.0, "leader": 0.0, "broken_part": "leader", "result": "leader_break", "scars": true})
	f.cover.reset()
	f.cover.begin(true, "peacock_bass", SizeClass.BIG, 1.0, Vector3.RIGHT)
	f.cover.active = true
	f.cover.elapsed = CoverRun.GRACE
	f.cover.loose = 1.0
	var cover_snap: bool = f.cover.tick(1.0 / 60.0, 50.0)
	if cover_snap:
		f.state.result = "leader_break"
		f.state.broken_part = "leader"
		f.wear_slot = slot0
		f.cancel()
	_check(cover_snap and f.cover.snapped and is_equal_approx(f.equipment.rows[slot0][2], 1.0) and not f.state.has("broken_part") and not f.state.has("fray_from"), "the drowned-forest break saves the leader and clears its marks")
	_set_wear(slot0, 0.0)
	_float_phase("wait", false)
	var forest_info: Dictionary = lake.gear._leader_state(f)
	_check(not forest_info.broken and is_equal_approx(float(forest_info.damage), 0.0) and lake.gear._hook_rig.visible and not lake.gear.leader_fuzz.visible, "after the drowned-forest leader is replaced the next cast shows the hook again")
	# ④ Another rod shows its own saved leader wear.
	for row: PackedFloat64Array in f.equipment.rows: row.fill(0.0)
	lake.camp.hand = 0
	_set_wear(0, 0.70)
	_float_phase("wait", false)
	var rod_one: Dictionary = lake.gear._leader_state(f)
	_check(is_equal_approx(float(rod_one.damage), 0.70), "rod 1 shows its own 70 percent leader")
	lake.camp.hand = 1
	_set_wear(1, 0.40)
	_float_phase("wait", false)
	var rod_two: Dictionary = lake.gear._leader_state(f)
	_check(is_equal_approx(float(rod_two.damage), 0.40) and not rod_two.broken and lake.gear._hook_rig.visible, "switching rods shows that rod's saved leader wear")
	_set_wear(1, 0.0)
	_float_phase("wait", false)
	var rod_two_new: Dictionary = lake.gear._leader_state(f)
	_check(is_equal_approx(float(rod_two_new.damage), 0.0) and lake.gear._hook_rig.visible, "the other rod's new leader shows clean")
	lake.camp.hand = 0
	for row: PackedFloat64Array in f.equipment.rows: row.fill(0.0)
	# ⑤ A 50% worn leader keeps its bend from the wait into the fight, then
	# tooth wear grows on past it from the same place.
	_set_wear(0, 0.50)
	_float_phase("wait", false)
	var before_fight: Dictionary = lake.gear._leader_state(f)
	_check(is_equal_approx(float(before_fight.damage), .50) and not before_fight.broken and lake.gear._hook_rig.visible, "a 50 percent worn leader waits bent at 50 percent")
	f.phase = "fight"
	f.state = {"tension": 70.0, "fish_side": 0.0, "distance": 20.0, "leader_new": 111.0, "leader": 111.0, "scars": false, "weakest": "leader", "break_limit": 100.0}
	f.tech = Technique.new()
	f.cover.reset()
	f.wear_slot = -1
	lake.gear.update_gear(f, 1.0 / 60.0)
	var at_fight: Dictionary = lake.gear._leader_state(f)
	_check(is_equal_approx(float(at_fight.damage), .50) and not at_fight.broken and lake.gear._hook_rig.visible, "the 50 percent leader stays at 50 percent as the fish is hooked")
	f.state = {"tension": 70.0, "fish_side": 0.0, "distance": 20.0, "fray_from": "teeth", "leader_new": 111.0,
		"leader": 111.0 - ((.70 - .35) / .65) * 111.0 * .25, "scars": true, "weakest": "leader", "break_limit": 100.0}
	lake.gear.update_gear(f, 1.0 / 60.0)
	var growing: Dictionary = lake.gear._leader_state(f)
	_check(float(growing.damage) > .50 and is_equal_approx(float(growing.damage), .70) and not growing.broken, "tooth wear grows on past the saved 50 percent in the fight")
	f.phase = "idle"
	f.cancel()
	for row: PackedFloat64Array in f.equipment.rows: row.fill(0.0)
	# ⑥ A real tooth-fish strike on a 50% worn leader starts at 50% and grows
	# to .95, instead of jumping to .95 on the hook-set.
	lake.camp.hand = 0
	var tooth_seed: Dictionary = _strike("red_piranha", 20.0, false, "float", "amazon_blackwater", 0.50)
	_check(is_equal_approx(float(tooth_seed.get(Teeth.START_FIELD, -1.0)), 111.0 - .50 * 85.0)
		and is_equal_approx(float(tooth_seed.get(Teeth.WORN_FIELD, -1.0)), .50),
		"a real tooth-fish strike records the 50 percent leader it started on")
	f.state["tension"] = 70.0
	f.state["fish_side"] = 0.0
	f.state["distance"] = 20.0
	f.rig = "float"
	f.start = lake.p.eye.global_position + Vector3(0, -.2, -2.0)
	f.target = f.start
	f.bob = lake.p.eye.global_position + Vector3(.15, -1.0, -1.5)
	f.cover.reset()
	f.wear_slot = -1
	lake.gear.update_gear(f, 1.0 / 60.0)
	var tooth_hook: Dictionary = lake.gear._leader_state(f)
	_check(is_equal_approx(float(tooth_hook.damage), .50) and not tooth_hook.broken and lake.gear._hook_rig.visible,
		"a tooth fish hooked on a 50 percent worn leader starts at 50 percent, not .95")
	var start_leader: float = float(f.state[Teeth.START_FIELD])
	f.state["leader"] = start_leader * .90
	lake.gear.update_gear(f, 1.0 / 60.0)
	var tooth_mid: Dictionary = lake.gear._leader_state(f)
	_check(float(tooth_mid.damage) > .50 and float(tooth_mid.damage) < .95 and not tooth_mid.broken,
		"tooth wear grows on from the saved 50 percent without jumping")
	f.state["leader"] = start_leader * .75
	lake.gear.update_gear(f, 1.0 / 60.0)
	var tooth_end: Dictionary = lake.gear._leader_state(f)
	_check(is_equal_approx(float(tooth_end.damage), .95) and not tooth_end.broken,
		"tooth wear reaches .95 before the leader parts")
	f.phase = "idle"
	f.cancel()
	for row: PackedFloat64Array in f.equipment.rows: row.fill(0.0)

	lake.queue_free()
	await process_frame
	print("NEGRO_WIRE_TRIAL: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
