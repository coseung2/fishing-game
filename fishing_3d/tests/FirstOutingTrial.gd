extends "res://tools/CheckedTree.gd"
## CI: (?m)^FIRST_OUTING_TRIAL: [1-9]\d* checks, 0 failures$
## A new angler's first outing starts before sunrise, the lodge's wind bell
## calls once when a first fish has been put away, and a finished request
## rings its own bell. A returning angler starts at the usual hour, uncalled.

const LAKE := preload("res://Lake.tscn")
const CatchChime := preload("res://scripts/audio/CatchChime.gd")
const DoorChime := preload("res://scripts/audio/DoorChime.gd")
const GameClock := preload("res://scripts/fishing/GameClock.gd")

var checks := 0
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FIRST_OUTING_FAIL: ", description)


func remove_tree(path: String) -> void:
	for entry in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(entry))
	for entry in DirAccess.get_directories_at(path):
		remove_tree(path.path_join(entry))
	DirAccess.remove_absolute(path)


func arrive(folder: String) -> Node:
	var lake: Node = LAKE.instantiate()
	lake.save_path = folder.path_join("catch.json")
	lake.aquarium_save_path = folder.path_join("decor.json")
	lake._shop_profile_dir = folder
	root.add_child(lake)
	lake.set_process(false)
	lake.set_physics_process(false)
	lake.landing.set_process(false)
	return lake


func leave(lake: Node) -> void:
	lake.set_audio(false)
	for i in 30: await process_frame
	lake.free()
	await process_frame


func bells() -> void:
	for kind: StringName in [&"stir", &"call"]:
		var clip := DoorChime.strikes(kind)
		var top := 0
		for i in range(0, clip.data.size(), 2): top = maxi(top, absi(clip.data.decode_s16(i)))
		check(top > 8000 and top < 30000, "the %s is heard and never clips: %d" % [kind, top])
		check(absi(clip.data.decode_s16(clip.data.size() - 2)) < 200, "the %s ends in silence" % kind)
	var request := CatchChime.clip(CatchChime.REQUEST)
	check(request != null and request.data != CatchChime.clip(CatchChime.FIRST).data, "a request has a bell of its own")


func run() -> void:
	bells()
	var folder := "user://first-outing-" + Crypto.new().generate_random_bytes(12).hex_encode()
	if DirAccess.make_dir_absolute(folder) != OK:
		printerr("FIRST_OUTING_FAIL: no folder")
		quit(1)
		return
	var lake := arrive(folder)
	await process_frame
	check(lake.clock.period() == GameClock.DAWN, "a first outing starts at dawn: %s" % lake.clock.text())
	check(lake.f.bite_conditions.get("time") == GameClock.DAWN, "and the fish bite as at dawn")
	var bell: DoorChime = lake.door_chime
	check(bell != null and bell.get_parent() == lake.w and bell.global_position.distance_to(lake.w.DOOR) < 1.5, "the wind bell hangs at the lodge's door")
	lake.screen = "play"
	lake._tend_door_chime(.016)
	check(not bell.called, "nothing calls before a first fish")
	lake.pending = {"id": 3, "cm": 24.0, "grams": 300}
	lake.present()
	lake.decide("bag")
	lake.screen = "play"
	lake._tend_door_chime(.016)
	check(bell.called and bell.stream != null and bell.stream.resource_name == "call", "the bell calls once the first fish is put away")
	check(not bell.playing, "but not aloud with the sound off")
	bell.stream = null
	lake._tend_door_chime(.016)
	check(bell.stream == null, "and only once")
	lake.set_audio(true)
	bell.tick(100.0)
	check(bell.playing and bell.stream.resource_name == "stir", "later the wind stirs it")
	lake.f.request_done.emit()
	check(lake.request_bell.playing and lake.request_bell.stream.resource_name == "request", "a finished request rings")
	lake.set_audio(false)
	check(not bell.playing and not lake.request_bell.playing, "turning sound off stops both")
	await leave(lake)

	lake = arrive(folder)
	await process_frame
	check(is_equal_approx(lake.clock.minute, GameClock.START), "the next outing starts at the usual hour: %s" % lake.clock.text())
	check(lake.door_chime.called, "and nobody is called to a door they know")
	await leave(lake)
	remove_tree(folder)
	print("FIRST_OUTING_TRIAL: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
