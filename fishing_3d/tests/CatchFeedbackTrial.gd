extends "res://tools/CheckedTree.gd"
## CI: (?m)^CATCH_FEEDBACK_TRIAL: [1-9]\d* checks, 0 failures$
## The result card's news for a catch: a species caught for the first time
## says so and rings a three-note bell, a longer fish of a known species
## rings a two-note bell for its personal best, and a smaller one is quiet.
## The bells are made in code (CatchChime). Every save lives in a fresh
## user:// folder that the test removes.

const LAKE := preload("res://Lake.tscn")
const CatchChime := preload("res://scripts/audio/CatchChime.gd")

var lake: Node
var checks := 0
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("CATCH_FEEDBACK_FAIL: ", description)


func remove_tree(path: String) -> void:
	for entry in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(entry))
	for entry in DirAccess.get_directories_at(path):
		remove_tree(path.path_join(entry))
	DirAccess.remove_absolute(path)


func peak(clip: AudioStreamWAV) -> int:
	var top := 0
	for i in range(0, clip.data.size(), 2):
		top = maxi(top, absi(clip.data.decode_s16(i)))
	return top


func chime_checks() -> void:
	for kind in [CatchChime.FIRST, CatchChime.RECORD]:
		var clip := CatchChime.clip(kind)
		check(clip != null and clip.format == AudioStreamWAV.FORMAT_16_BITS and clip.mix_rate == CatchChime.RATE
			and not clip.stereo and clip.loop_mode == AudioStreamWAV.LOOP_DISABLED, "%s bell is a mono one-shot" % kind)
		if clip == null:
			continue
		var seconds := clip.data.size() / 2.0 / CatchChime.RATE
		check(seconds > 0.4 and seconds < 1.2, "%s bell is short: %.2f s" % [kind, seconds])
		var top := peak(clip)
		check(top > 8000 and top < 30000, "%s bell is heard and never clips: %d" % [kind, top])
		check(absi(clip.data.decode_s16(clip.data.size() - 2)) < 200, "%s bell ends in silence" % kind)
	var first := CatchChime.clip(CatchChime.FIRST)
	var record := CatchChime.clip(CatchChime.RECORD)
	check(first.data.size() > record.data.size(), "a new species rings longer than a personal best")
	var louder := 20.0 * log(float(peak(first)) / float(peak(record))) / log(10.0)
	check(absf(louder) < 1.0, "both bells are about as loud: %.2f dB apart" % louder)
	check(CatchChime.clip(&"nothing") == null and CatchChime.clip(StringName()) == null, "no bell for anything else")


func present(row: int, cm: float, place: String) -> void:
	lake.pending = {"id": row, "cm": cm, "grams": 300}
	lake.present()
	if place != "":
		lake.decide(place)


func lake_checks(folder: String) -> void:
	lake = LAKE.instantiate()
	lake.save_path = folder.path_join("catch.json")
	lake.aquarium_save_path = folder.path_join("decor.json")
	lake._shop_profile_dir = folder
	root.add_child(lake)
	lake.set_process(false)
	lake.set_physics_process(false)
	lake.landing.set_process(false)
	await process_frame
	check(lake.catch_view().is_empty(), "a fresh profile has no catches")

	present(3, 24.0, "")
	check(lake.card.first_species and lake.card.headline().contains("처음 잡은 어종"), "a first catch says so: %s" % lake.card.headline())
	check(lake.catch_news == CatchChime.FIRST and lake.chime.stream != null and lake.chime.stream.resource_name == "first", "a first catch rings the three-note bell")
	check(not lake.chime.playing, "with sound off the bell stays silent")
	var first_bell: AudioStreamWAV = lake.chime.stream
	lake.decide("bag")
	check(lake.pending.is_empty() and lake.catch_view().size() == 1, "the first catch is kept")

	present(3, 30.0, "")
	check(not lake.card.first_species and lake.card.headline().contains("개인 최고 길이"), "a longer fish of a known species is a personal best: %s" % lake.card.headline())
	check(lake.catch_news == CatchChime.RECORD and lake.chime.stream.resource_name == "record", "a personal best rings the two-note bell")
	lake.decide("bag")

	present(3, 12.0, "")
	check(lake.card.headline() == "" and lake.catch_news == StringName() and lake.chime.stream == null, "a smaller fish of a known species is quiet")
	lake.decide("bag")

	# A real lift, so the release has a fish on the line to let go.
	lake.f.index = 4
	lake.f.hooked_cm = 20.0
	lake.f.target = Vector3(0, 0, 17)
	lake.f.bob = lake.f.target
	lake.landed(4, 20.0)
	lake.landing._process(2.1)
	check(lake.screen == "result" and lake.card.first_species and lake.catch_news == CatchChime.FIRST, "another species is new again")
	check(is_same(lake.chime.stream, first_bell), "the first-catch bell is made once and played again")
	lake.decide("release")
	lake.landing._process(1.2)
	check(lake.catch_view().filter(func(r): return int(r.id) == 4 and r.place == "release").size() == 1, "the released fish is in the record")
	present(4, 25.0, "")
	check(not lake.card.first_species, "a released fish still counts as seen: %s" % lake.card.headline())
	lake.decide("bag")

	# A species past the original nine keeps its catches in the second file.
	present(12, 31.0, "")
	check(lake.card.first_species and lake.catch_news == CatchChime.FIRST, "a newer species is new on its first catch")
	lake.decide("tank")
	check(lake.pending.is_empty() and lake.ext_records.size() == 1, "the newer species is kept in its own file")
	present(12, 35.0, "")
	check(not lake.card.first_species and lake.catch_news == CatchChime.RECORD, "the newer species is seen after its first catch, and a longer one is a best")
	lake.decide("bag")

	lake.set_audio(true)
	present(5, 18.0, "")
	check(lake.chime.playing, "with sound on the bell rings")
	lake.set_audio(false)
	check(not lake.chime.playing, "turning sound off stops the bell")
	lake.decide("bag")
	# Let the audio thread let go of the stopped clips, as MapCatalogTrial does.
	for i in 30:
		await process_frame
	lake.free()
	lake = null


func run() -> void:
	chime_checks()
	var folder := "user://catch-feedback-" + Crypto.new().generate_random_bytes(12).hex_encode()
	if DirAccess.make_dir_absolute(folder) != OK:
		check(false, "make a fresh folder")
	else:
		await lake_checks(folder)
		remove_tree(folder)
		check(not DirAccess.dir_exists_absolute(folder), "the trial folder is removed")
	if is_instance_valid(lake):
		lake.free()
	print("CATCH_FEEDBACK_TRIAL: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
