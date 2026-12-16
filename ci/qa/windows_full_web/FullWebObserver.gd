extends Node
## Disposable CI autoload. Reads only public scene fields. Never writes a save,
## changes scene/config, calls gameplay methods or sends any input.
var _lake: Node
var _last := -1000
var _phase := ""
var _yaw := 0.0
var _seq := 0

func _process(_dt: float) -> void:
	if not OS.has_feature("web"):
		return
	if not is_instance_valid(_lake):
		_lake = get_tree().current_scene
		if not is_instance_valid(_lake) or _lake.scene_file_path != "res://Lake.tscn":
			_lake = null
			return
	var now := Time.get_ticks_msec()
	var key := str(_lake.screen) + "/" + str(_lake.f.phase)
	var yaw: float = _lake.p.rotation.y
	if key == _phase and now - _last < 125 and _lake.f.phase != "charge" and absf(_yaw - yaw) < 0.004:
		return
	_last = now
	_phase = key
	_yaw = yaw
	_seq += 1
	var v := get_tree().root
	var p: Vector3 = _lake.p.global_position
	var size := v.get_visible_rect().size
	var ref: Vector2i = _lake.w.reflection.size
	var valid_result: bool = _lake.screen == "result" and _lake.card.is_visible_in_tree() \
		and _lake.pending.get("id", -1) >= 0 and _lake.pending.get("id", -1) < 5 \
		and _lake.pending.get("cm", 0) > 0 and _lake.pending.get("grams", 0) > 0
	print("WINDOWS_WEB_OBS ", JSON.stringify({
		"seq": _seq, "tick": Engine.get_physics_frames(), "frame": Engine.get_process_frames(),
		"screen": _lake.screen, "phase": _lake.f.phase, "pos": [p.x, p.y, p.z],
		"yaw": yaw, "floor": _lake.p.is_on_floor(), "pointer": _lake.pointer.mode,
		"power": _lake.f.power, "assist": _lake.f.beginner, "records": _lake.records.size(),
		"caught": valid_result, "method": RenderingServer.get_current_rendering_method(),
		"draw_calls": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		"clock_hz": Engine.physics_ticks_per_second, "time_scale": Engine.time_scale,
		"camera": v.get_camera_3d() == _lake.p.eye, "root_3d": not v.disable_3d,
		"shadow": _lake.w.sun.shadow_enabled, "reflect_mode": _lake.w.reflection.render_target_update_mode,
		"reflect_px": [ref.x, ref.y], "viewport_px": [size.x, size.y],
	}))
