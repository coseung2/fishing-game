extends "res://tools/CheckedTree.gd"
## CI: Audio toggle: 46 checks, 0 failures
## Source-checkout regression, after importing the project:
## godot --headless --audio-driver Dummy --path fishing_3d --script res://tests/AudioToggleTrial.gd
## Checks key routing and playback state, not speaker output.

const LAKE := preload("res://Lake.tscn")
var lake: Node
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("AUDIO_TOGGLE_FAIL: ", description)

func key(code: Key, down: bool, repeat := false) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	event.echo = repeat
	root.push_input(event, true)

func tap(code: Key) -> void:
	key(code, true)
	key(code, false)

func muted() -> bool:
	return not lake.audible and not lake.audio.playing and not lake.wind.playing \
		and not lake.shore_audio.playing and not lake.splash.playing

func ambience_on() -> bool:
	return lake.audible and lake.audio.playing and lake.wind.playing and lake.shore_audio.playing

func playback_ids() -> Array[int]:
	var ids: Array[int] = []
	for layer in [lake.audio, lake.wind, lake.shore_audio]:
		var playback: AudioStreamPlayback = layer.get_stream_playback() if layer.playing else null
		ids.append(playback.get_instance_id() if playback != null else 0)
	return ids

func enter_via_mouse() -> bool:
	# Current main enters/resumes only on a real left press + release.
	var unchanged_target: Vector3 = lake.f.target
	var unchanged_audio: bool = lake.audible
	var unchanged_playbacks := playback_ids()
	var safe: bool = lake.f.phase == "idle" and not lake.f.held
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		event.position = Vector2(root.size) * 0.5
		event.global_position = event.position
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		root.push_input(event, true)
		safe = safe and lake.screen == "play" and lake.f.phase == "idle" and not lake.f.held
	return safe and lake.f.target == unchanged_target and lake.audible == unchanged_audio \
		and playback_ids() == unchanged_playbacks

func check_hold(screen: String, clean_entry := true) -> void:
	check(clean_entry and lake.screen == screen and muted(), screen + ": begins muted with no entry cast")
	key(KEY_M, true)
	check(ambience_on(), screen + ": first press enables all three ambience players")
	var first := playback_ids()
	var stayed_on := true
	var kept_playbacks := 0 not in first
	for _i in 7:
		key(KEY_M, true, true)
		stayed_on = stayed_on and ambience_on()
		kept_playbacks = kept_playbacks and playback_ids() == first
	check(stayed_on, screen + ": repeated down events cannot mute")
	check(kept_playbacks, screen + ": repeated down events cannot restart the tracks")
	key(KEY_M, false)
	check(ambience_on(), screen + ": keyup leaves the state alone")
	tap(KEY_M)
	check(muted(), screen + ": the next fresh press turns audio off")
	# A failed negative control must not poison the following screen's checks.
	lake.set_audio(false)

func run() -> void:
	if DisplayServer.get_name() != "headless":
		printerr("Run AudioToggleTrial with --headless --audio-driver Dummy.")
		quit(2)
		return
	var folder := "user://audio-toggle-trial-" + Crypto.new().generate_random_bytes(12).hex_encode()
	if DirAccess.dir_exists_absolute(folder) or DirAccess.make_dir_absolute(folder) != OK:
		printerr("Cannot create a fresh audio trial folder.")
		quit(2)
		return
	lake = LAKE.instantiate()
	lake.save_path = folder.path_join("journal.json")
	root.add_child(lake)
	lake.set_process(false)
	lake.set_physics_process(false)
	lake.landing.set_process(false)
	await process_frame
	var initial_tank_children: int = lake.tank.get_child_count()

	check(lake.screen == "intro" and muted(), "intro starts muted")
	tap(KEY_M)
	check(not muted(), "M turns the sound on from the title")
	tap(KEY_M)
	check(muted(), "and off again")
	check_hold("play", enter_via_mouse())

	# Enter the real lift/card/release presentation without replaying the whole
	# fishing loop or invoking any choice that would write a journal record.
	lake.f.index = 4
	lake.f.hooked_cm = 36.6
	lake.f.target = Vector3(0, 0, 17)
	lake.f.bob = lake.f.target
	lake.landed(4, 36.6)
	var pending: Dictionary = lake.pending.duplicate(true)
	check(pending.get("id") == 4 and is_equal_approx(float(pending.get("cm", 0)), 36.6), "lift has a live pending catch")
	check_hold("lift")
	lake.landing._process(2.1)
	check(lake.card.visible, "normal lift opens the result card")
	check_hold("result")
	check(lake.card.visible and lake.pending == pending, "audio cannot dismiss or dispose the pending catch")
	lake._finish_catch("release", "")
	check(not lake.card.visible and lake.pending.is_empty(), "release presentation closes the result card")
	check_hold("release")
	lake.landing._process(1.2)
	check(lake.screen == "play" and muted(), "normal release returns to muted play")

	tap(KEY_M)
	check(ambience_on(), "a fresh M still enables ambience after returning to play")
	tap(KEY_ESCAPE)
	check(lake.screen == "pause" and ambience_on() and not lake.picker.visible, "Esc opens the menu, not the place cards, and the sound goes on")
	tap(KEY_M)
	check(lake.screen == "pause" and muted(), "M turns it off from the menu")
	tap(KEY_M)
	check(ambience_on(), "and on again")
	tap(KEY_ESCAPE)
	check(lake.screen == "play" and ambience_on(), "a second Esc goes back to the water")
	tap(KEY_ESCAPE)
	check(enter_via_mouse() and lake.screen == "play" and ambience_on(), "click resumes without casting, still heard")
	for visit in ["tank", "shop"]:
		lake.menu(visit)
		if visit == "tank": lake._leave_aquarium()
		else: lake._leave_shop()
		check(lake.screen == "play" and ambience_on(), "the sound lasts through a visit to the " + visit)
	lake.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	check(lake.screen == "pause" and muted(), "the app-focus-loss handler pauses and mutes")
	lake.notification(NOTIFICATION_APPLICATION_FOCUS_IN)
	check(ambience_on(), "and the sound comes back with the window")
	var kept = lake.Preferences.new(lake.Preferences.path_for(lake.save_path))
	check(kept.sound, "the choice is there for the next visit")

	check(lake.records.is_empty() and lake.tank.get_child_count() == initial_tank_children, "audio actions create no catch record or tank resident")
	var directory := DirAccess.open(folder)
	# The fish let go above stays in the reservoir (HomeWater), in a file of its own.
	var ledger: String = lake.home.path.get_file()
	check(directory != null and directory.get_files() == PackedStringArray([ledger, "settings.cfg"]) and directory.get_directories().is_empty(),
		"nothing but the settings and the fish let go was written")
	directory.remove("settings.cfg")
	directory.remove(ledger)
	directory = null

	# Drain playback stops before freeing the scene so Dummy shuts down cleanly.
	lake.set_audio(false)
	await create_timer(0.55).timeout
	for layer in [lake.audio, lake.wind, lake.shore_audio, lake.splash]:
		layer.stream = null
	await create_timer(0.22).timeout
	lake.queue_free()
	await process_frame
	await process_frame
	check(DirAccess.remove_absolute(folder) == OK, "unused private trial directory was removed")
	print("Audio toggle: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
