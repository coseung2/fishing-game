extends "res://tools/CheckedTree.gd"
## CI: (?m)^TACKLE_SOUNDS_TRIAL: [1-9]\d* checks, 0 failures$
## The rod's and reel's sounds: a swish on the strike, a snap on a broken
## line, a ratchet click for each stretch of line wound in and a drag click
## for each stretch a fish takes, and one hum of the line for a strike in
## time, a turned fish or a pump brought in. The clips are made in code (TackleSounds),
## and the lake plays them only with sound on. Every save lives in a fresh
## user:// folder that the test removes.

const LAKE := preload("res://Lake.tscn")
const TackleSounds := preload("res://scripts/audio/TackleSounds.gd")
const PcmClip := preload("res://scripts/audio/PcmClip.gd")

var lake: Node
var checks := 0
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("TACKLE_SOUNDS_FAIL: ", description)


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


func clip_checks() -> void:
	var hush := PcmClip.make(&"hush", PackedFloat32Array([0.0, 0.0, 0.0]), 0.5, TackleSounds.RATE)
	check(hush.resource_name == "hush" and hush.data.size() == 6 and hush.data.decode_s16(2) == 0, "a silent clip stays silent and does not divide by zero")
	var loud := PcmClip.make(&"loud", PackedFloat32Array([0.0, -4.0, 2.0]), 0.5, TackleSounds.RATE)
	check(loud.data.decode_s16(2) == -16384 and loud.data.decode_s16(4) == 8192 and loud.mix_rate == TackleSounds.RATE and loud.format == AudioStreamWAV.FORMAT_16_BITS, "the loudest sample is scaled to the peak asked for")
	for kind in [TackleSounds.STRIKE, TackleSounds.SNAP, TackleSounds.REEL, TackleSounds.DRAG, TackleSounds.WELL]:
		var clip := TackleSounds.clip(kind)
		check(clip != null and clip.format == AudioStreamWAV.FORMAT_16_BITS and clip.mix_rate == TackleSounds.RATE
			and not clip.stereo and clip.loop_mode == AudioStreamWAV.LOOP_DISABLED, "%s is a mono one-shot" % kind)
		if clip == null:
			continue
		var seconds := clip.data.size() / 2.0 / TackleSounds.RATE
		check(absf(seconds - float(TackleSounds.SHAPE[kind][1])) < 0.002, "%s lasts %.3f s" % [kind, seconds])
		var want := float(TackleSounds.SHAPE[kind][0]) * 32767.0
		check(absf(peak(clip) - want) < want * 0.01, "%s peaks where it should: %d" % [kind, peak(clip)])
		check(absi(clip.data.decode_s16(clip.data.size() - 2)) < 100, "%s ends in silence" % kind)
		check(clip.data == TackleSounds.clip(kind).data, "%s is the same every time" % kind)
	check(TackleSounds.clip(TackleSounds.SNAP).data.size() > TackleSounds.clip(TackleSounds.STRIKE).data.size(), "the snap rings longer than the swish")
	check(TackleSounds.clip(TackleSounds.REEL).data.size() < 2000 and TackleSounds.clip(TackleSounds.DRAG).data.size() < 2000, "the clicks are short")
	check(TackleSounds.clip(&"nothing") == null and TackleSounds.clip(StringName()) == null, "no clip for anything else")


func count(heard: Array, kind: StringName) -> int:
	return heard.filter(func(k): return k == kind).size()


func spool_checks() -> void:
	var spool := TackleSounds.new()
	spool.begin(30.0)
	var heard := []
	var at := 30.0
	for i in 30:
		at -= 0.04
		heard.append(spool.feed(at))
	check(count(heard, TackleSounds.REEL) == 3 and count(heard, TackleSounds.DRAG) == 0, "1.2 m wound in makes three ratchet clicks: %s" % str(heard))
	heard.clear()
	for i in 10:
		at += 0.05
		heard.append(spool.feed(at))
	check(count(heard, TackleSounds.DRAG) == 2 and count(heard, TackleSounds.REEL) == 0, "0.5 m taken by the fish makes two drag clicks: %s" % str(heard))
	heard.clear()
	for i in 10:
		heard.append(spool.feed(at))
	check(count(heard, StringName()) == 10, "a still line is quiet")
	check(spool.feed(at - 5.0) == TackleSounds.REEL and spool.feed(at - 5.0) == StringName(), "a long jump makes one click, not a burst")
	at -= 5.0
	spool.feed(at - 0.3)
	spool.begin(10.0)
	check(spool.feed(9.9) == StringName(), "a new fight starts its count again")
	check(spool.feed(INF) == StringName() and spool.feed(NAN) == StringName(), "a length that is not a number is quiet")
	var fresh := TackleSounds.new()
	check(fresh.feed(12.0) == StringName() and fresh.feed(11.6) == TackleSounds.REEL, "without begin the first length starts the count")
	var shaky := TackleSounds.new()
	shaky.begin(20.0)
	var shook := [shaky.feed(19.7), shaky.feed(19.8), shaky.feed(19.5)]
	check(count(shook, TackleSounds.REEL) == 1 and count(shook, TackleSounds.DRAG) == 0, "0.6 m wound in with 0.1 m given back between still clicks the ratchet: %s" % str(shook))
	var creep := TackleSounds.new()
	creep.begin(20.0)
	var crept := []
	var crept_at := 20.0
	for i in 20:
		crept_at -= 0.07
		crept.append(creep.feed(crept_at))
		crept_at += 0.02
		crept.append(creep.feed(crept_at))
	check(count(crept, TackleSounds.REEL) == 2 and count(crept, TackleSounds.DRAG) == 0, "1 m wound in net, with a little given back each turn, clicks the ratchet for the net run only: %s" % str(crept))
	var rock := TackleSounds.new()
	rock.begin(20.0)
	var rocked := []
	for i in 20:
		rocked.append(rock.feed(20.1))
		rocked.append(rock.feed(20.0))
	check(count(rocked, TackleSounds.REEL) == 0 and count(rocked, TackleSounds.DRAG) == 0, "a rod rocking 0.1 m out and back makes no sound: %s" % str(rocked))


## What Technique praises, by its own rules: each once, however many steps long.
func praise_checks() -> void:
	var tech = load("res://Technique.gd").new()
	var fish := {"pattern": "steady", "difficulty": 10}
	tech.begin(fish, false)
	check(not tech.praised and tech.flash == 0.0, "a late strike earns nothing")
	tech.begin(fish, true)
	check(tech.praised and tech.flash > 0.0, "a strike in time is praised")
	tech.praised = false
	# Weighted temperament can open on any pull; this fixture checks a side turn.
	tech.move = "side"
	tech.side = 0.0
	tech.window = 3.0
	tech.recovery = false
	# Turned against its run to the side, step by step.
	var state := {"tension": 40.0, "distance": 30.0}
	var turned := 0
	for i in 90:
		tech.resolve_pull(1.0 / 60.0, state, true, true, -tech.heading, false, false)
		turned += int(tech.praised)
		tech.praised = false
		if tech.move == "rest": break
	check(turned == 1 and tech.responses == 1, "a turned fish is praised once: %d" % turned)
	# Raised in the lull, then wound down: one pump, though it comes in over many steps.
	for i in 60: tech.resolve_pull(1.0 / 60.0, state, false, true, 0.0, true, false)
	check(tech.stored >= 4.0 and not tech.praised, "raising the rod earns nothing yet: %.1f" % tech.stored)
	var pumped := 0
	var bright := 0
	for i in 30:
		tech.resolve_pull(1.0 / 60.0, state, true, true, 0.0, false, false)
		pumped += int(tech.praised)
		bright += int(tech.flash == 1.05)
		tech.praised = false
	check(pumped == 1 and bright > 3, "a pump brought in is praised once while its mark stays lit: %d, %d steps" % [pumped, bright])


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

	# A bite that cannot become a fight is cancelled, and nothing swishes.
	lake.f.phase = "bite"
	lake.f.index = -1
	lake.f.click(true, lake.p, lake.w)
	check(lake.f.phase == "idle" and lake.tackle_news == StringName(), "a bite that comes to nothing stays quiet")
	# The real strike: a press on a bite, the same call that _input makes.
	lake.f.phase = "bite"
	lake.f.index = 3
	lake.f.click(true, lake.p, lake.w)
	check(lake.f.phase == "fight", "a press on a bite sets the hook")
	check(lake.tackle_news == TackleSounds.STRIKE and lake.tackle_audio.stream != null and lake.tackle_audio.stream.resource_name == "strike", "a strike swishes")
	check(not lake.tackle_audio.playing, "with sound off nothing plays")
	var hooked_at := float(lake.f.state.distance)
	check(is_equal_approx(lake.spool._last, hooked_at) and lake.spool.feed(hooked_at - 0.36) == TackleSounds.REEL, "the strike starts the reel count at the hooked distance")
	var swish: AudioStreamWAV = lake.tackle_audio.stream
	lake.f.state = {"distance": 30.0, "result": ""}
	lake.spool.begin(30.0)
	lake.f.state.distance = 29.6
	lake._tackle_sounds("fight")
	check(lake.tackle_news == TackleSounds.REEL and is_same(lake.tackle_audio.stream, swish), "winding leaves the rod's own player alone")
	check(not lake.reel_audio.playing, "with sound off the reel is not heard")
	lake.f.state.distance = 29.9
	lake._tackle_sounds("fight")
	check(lake.tackle_news == TackleSounds.DRAG and lake.spool_audio.stream.resource_name == "drag", "a run clicks the drag")
	# Near its limit the line sings, on a player of its own; well below it does not.
	var ratchet: AudioStream = lake.spool_audio.stream
	lake.f.state = {"distance": 29.9, "result": "", "tension": lake.f.line_limit() * 0.5}
	lake.tackle_news = StringName()
	lake._sing()
	check(lake.tackle_news == StringName(), "an easy line is silent")
	lake.f.state.tension = lake.f.line_limit() * 0.97
	lake._sing()
	check(lake.tackle_news == TackleSounds.CREAK and lake.creak_audio.stream.resource_name == "creak" and is_same(lake.spool_audio.stream, ratchet), "a line about to part sings over the reel")
	lake.f.phase = "idle"
	lake.f.state.result = "line_break"
	lake._tackle_sounds("fight")
	check(lake.tackle_news == TackleSounds.SNAP and lake.tackle_audio.stream.resource_name == "snap", "a broken line snaps")
	lake.tackle_news = StringName()
	lake.f.state.result = "slack_lost"
	lake._tackle_sounds("fight")
	lake._tackle_sounds("bite")
	lake._tackle_sounds("idle")
	check(lake.tackle_news == StringName(), "a slack line, a missed bite and an idle rod make no rod sound")
	check(is_same(lake.tackle_clip(TackleSounds.STRIKE), swish), "each clip is made once")

	# Something done well hums once, on a player of its own, and not in silence.
	lake.f.tech.praised = true
	lake._tackle_sounds("fight")
	check(lake.tackle_news == TackleSounds.WELL and lake.well_audio.stream.resource_name == "well" and is_same(lake.tackle_audio.stream, lake.tackle_clip(TackleSounds.SNAP)), "the hum leaves the rod's own sounds alone")
	check(not lake.well_audio.playing and not lake.f.tech.praised, "with sound off nothing hums, and it is not kept for later")
	lake.tackle_news = StringName()
	lake._tackle_sounds("idle")
	check(lake.tackle_news == StringName(), "it hums once")

	lake.set_audio(true)
	lake.f.phase = "bite"
	lake.f.index = 3
	lake.f.click(true, lake.p, lake.w)
	check(lake.tackle_audio.playing, "with sound on the strike plays")
	lake.f.tech.praised = true
	lake._tackle_sounds("fight")
	check(lake.well_audio.playing and lake.tackle_audio.playing, "with sound on the hum plays over the strike")
	await reel_checks()
	lake.reel_audio.wound(.35)
	lake.set_audio(false)
	check(not lake.reel_audio.playing, "turning sound off stops the winding")
	check(not lake.tackle_audio.playing and not lake.spool_audio.playing and not lake.well_audio.playing, "turning sound off stops the rod and reel")
	lake.f.phase = "idle"
	# Let the audio thread let go of the stopped clips, as MapCatalogTrial does.
	for i in 30:
		await process_frame
	lake.free()
	lake = null


## The winding runs on while line comes in, higher the faster it comes, and
## dies away by itself.
func reel_checks() -> void:
	var reel = lake.reel_audio
	reel.hush()
	lake.f.state = {"distance": 20.0, "result": ""}
	lake.spool.begin(20.0)
	lake.f.phase = "fight"
	lake.f.state.distance = 19.6
	lake._tackle_sounds("fight")
	check(reel.playing and reel.stream.loop, "line wound in starts the reel")
	reel.hush()
	var turn := func(gap: float) -> float:
		for i in 12:
			reel.wound(.35)
			for part in 4: reel._process(gap / 4.0)
			check(reel.playing and reel.hold > 0.0, "steady winding never drops out, %.2f s a step" % gap)
		return reel.pitch_scale
	var slow: float = turn.call(.6)
	check(reel.volume_db == reel.LOUD, "it is heard at its own level")
	var quick: float = turn.call(.2)
	check(quick > slow * 1.3 and quick <= 1.5 and slow >= .72, "faster winding is higher: %.2f, %.2f" % [slow, quick])
	for i in 60: reel._process(1.0 / 60.0)
	check(not reel.playing, "a hand that stops lets it die within a second")
	for kind: StringName in [TackleSounds.SNAP, TackleSounds.CUT]:
		reel.wound(.35)
		check(reel.playing, "the reel runs again")
		lake.play_tackle(kind)
		check(not reel.playing, "a line that parts stops it at once: %s" % kind)
	lake.f.phase = "idle"


func run() -> void:
	clip_checks()
	spool_checks()
	praise_checks()
	var folder := "user://tackle-sounds-" + Crypto.new().generate_random_bytes(12).hex_encode()
	if DirAccess.make_dir_absolute(folder) != OK:
		check(false, "make a fresh folder")
	else:
		await lake_checks(folder)
		remove_tree(folder)
		check(not DirAccess.dir_exists_absolute(folder), "the trial folder is removed")
	if is_instance_valid(lake):
		lake.free()
	print("TACKLE_SOUNDS_TRIAL: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
