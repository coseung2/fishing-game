extends SceneTree
## Films what a chum band shows of itself off the Jeju rocks, from the angler's
## own eye: no band, one cast's band and a full one, at 15 and at 25 m.
## Forward+ through tools/hidden.ps1 with --fixed-fps 30. ++ <out dir>
## Stills every fifth of a second for eight seconds: <far>_<which>_<nn>.jpg

const Drift := preload("res://maps/ChumDrift.gd")
const Chum := preload("res://scripts/fishing/Chum.gd")


class Angler extends Node3D:
	var eye := Camera3D.new()


class Water:
	var chum := Chum.new()


class Clock:
	var minute := 0.0


class Game:
	var f := Water.new()
	var w
	var p := Angler.new()
	var map_id := "jeju_rocks"
	var clock := Clock.new()


func _initialize() -> void: run.call_deferred()


func run() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(1920, 1080)
	var game := Game.new()
	game.w = load("res://maps/MapCatalog.gd").create(game.map_id)
	root.add_child(game.w)
	root.add_child(game.p)
	game.p.add_child(game.p.eye)
	var start: Dictionary = game.w.spawn()
	game.p.position = start.position
	game.p.eye.position.y = 1.62
	game.p.eye.fov = 70
	game.p.eye.far = 2000.0
	game.p.eye.current = true
	var drift = Drift.new()
	game.w.add_child(drift)
	drift.setup(game)
	drift.arrive()
	for i in 40: await _frame(game)
	for far: float in [15.0, 25.0]:
		for which: String in ["none", "first", "full"]:
			game.f.chum.clear()
			drift._put_away()
			var at: Vector3 = game.p.position + Vector3(0, 0, -far)
			if which != "none":
				game.f.chum.feed(at)
				# A full one has been fed on by floats let down in step with it.
				if which == "full": game.f.chum.bands[0].strength = .88
				for i in 30 * 20: drift.tick(1.0 / 30.0)
			game.p.eye.rotation = Vector3(-.16, 0, 0)
			for i in 30: await _film(game, drift)
			for i in 240:
				await _film(game, drift)
				if i % 6: continue
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_jpg(out.path_join("%d_%s_%02d.jpg" % [int(far), which, i / 6]), .9)
			print("CHUM %d m %s: strength %.2f, up %.2f, %d bands, bed %.1f" % [int(far), which, drift._strength, drift._up, game.f.chum.bands.size(), game.w.height(at.x, at.z)])
	quit(0)


func _film(game: Game, drift: Node3D) -> void:
	drift.tick(1.0 / 30.0)
	await _frame(game)


func _frame(game: Game) -> void:
	game.w.reflect_lake(game.p.eye)
	await process_frame
