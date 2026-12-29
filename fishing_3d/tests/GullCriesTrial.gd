extends "res://tools/CheckedTree.gd"
## CI: (?m)^GULL_CRIES_TRIAL: [1-9]\d* checks, 0 failures$
## The gulls are one real bird's cries: near ones come from a place at uneven
## times, never at night, and the far bed runs on without a seam.

const MapBase := preload("res://maps/MapBase.gd")
var checks := 0
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, what: String) -> void:
	checks += 1
	if ok: return
	failures += 1
	printerr("GULL_CRIES_FAIL: ", what)


func run() -> void:
	var place: Node3D = MapBase.new()
	root.add_child(place)
	place.set_process(false)
	place.set_physics_process(false)
	var gull: AudioStreamPlayer3D = place.gull_cries(Vector3(4, 12, -30), 5.0, 9.0)
	var pool := gull.stream as AudioStreamRandomizer
	check(pool != null and pool.streams_count == 5, "five cries to choose from")
	check(gull.position == Vector3(4, 12, -30), "it cries where the bird is")
	for i in pool.streams_count:
		var cry := pool.get_stream(i) as AudioStreamOggVorbis
		check(cry != null and not cry.loop and cry.get_length() > 0.6 and cry.get_length() < 1.6, "cry %d is one short call" % (i + 1))
	place._sound(20.0)
	check(not gull.playing, "muted, nothing cries")
	place.audible = true
	place.hear("night", "clear")
	for i in 6: place._sound(20.0)
	check(not gull.playing, "at night nothing cries")
	place.hear("day", "clear")
	place._sound(20.0)
	check(gull.playing, "by day it does")
	gull.stop()
	place._sound(1.0)
	check(not gull.playing, "and then waits")
	var bed := load("res://maps/audio/gulls.ogg") as AudioStreamOggVorbis
	check(bed != null and bed.get_length() > 90.0, "the far gulls do not come round for a minute and a half")
	place.set_audible(false)
	await create_timer(0.3).timeout
	place.queue_free()
	await process_frame
	await process_frame
	# A bare base leaves parts it never hung in the tree; nothing else frees them.
	for id: int in Node.get_orphan_node_ids():
		if is_instance_id_valid(id): instance_from_id(id).free()
	print("GULL_CRIES_TRIAL: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
