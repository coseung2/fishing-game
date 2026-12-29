extends SceneTree

const MapCatalog = preload("res://maps/MapCatalog.gd")
const MOVE_TIMEOUT_SECONDS := 60.0
const DWELL_MAX_SECONDS := 20.0
const CSV_HEADER := "seed,trip,map,elapsed_seconds,static_memory_bytes,node_count,orphan_node_count,resource_count,map_visit,unique_maps_seen,total_maps,status"

var _rng := RandomNumberGenerator.new()
var _seed := 1
var _duration_seconds := 28800.0
var _csv_path := ""
var _status_path := ""
var _temp_dir := ""
var _lake
var _csv: FileAccess
var _trip := 0
var _map_visits := {}
var _maps_seen := {}
var _order: Array[String] = []
var _order_at := 0
var _last_metrics := {}
var _started_usec := 0


func _initialize() -> void:
	if not _parse_arguments():
		quit(2)
		return
	_run.call_deferred()


func _parse_arguments() -> bool:
	var args := OS.get_cmdline_user_args()
	var values := {}
	var i := 0
	while i < args.size():
		var key: String = args[i]
		if not key.begins_with("--") or i + 1 >= args.size():
			push_error("Expected --option value, got: " + key)
			return false
		values[key.substr(2)] = args[i + 1]
		i += 2
	if not values.has("seed") or not values.has("csv") or not values.has("status"):
		push_error("Required options: --seed, --csv, --status")
		return false
	_seed = int(values.seed)
	_duration_seconds = float(values.get("duration-seconds", "28800"))
	_csv_path = str(values.csv)
	_status_path = str(values.status)
	if _seed < 0 or _duration_seconds <= 0.0:
		push_error("Seed must be non-negative and duration must be positive")
		return false
	_rng.seed = _seed
	return true


func _run() -> void:
	_started_usec = Time.get_ticks_usec()
	Engine.max_fps = 60
	_temp_dir = DirAccess.create_temp("travel-soak-%d-" % _seed).get_current_dir()
	_write_status("starting")
	_csv = FileAccess.open(_csv_path, FileAccess.WRITE)
	if _csv == null:
		push_error("Cannot open CSV: " + _csv_path)
		quit(2)
		return
	_csv.store_line(CSV_HEADER)
	_csv.flush()
	_lake = load("res://Lake.tscn").instantiate()
	_lake.save_path = _temp_dir.path_join("reservoir.json")
	_lake.aquarium_save_path = _temp_dir.path_join("aquarium.json")
	_lake._shop_profile_dir = _temp_dir
	root.add_child(_lake)
	await process_frame
	if not is_instance_valid(_lake) or not _lake.is_inside_tree() or _lake.w == null:
		push_error("Lake.tscn did not finish starting")
		await _finish(2)
		return
	_last_metrics = _metrics()
	_shuffle_places()
	_write_status("idle")
	while (Time.get_ticks_usec() - _started_usec) / 1000000.0 < _duration_seconds:
		_trip += 1
		var target := _next_place()
		var source := str(_lake.map_id)
		var move_started_usec := Time.get_ticks_usec()
		_write_status("travel", target, source, move_started_usec)
		var accepted: bool = _lake.travel(target)
		if not accepted or str(_lake.map_id) != target or str(_lake.w.place_id) != target:
			push_error("Travel failed: seed=%d trip=%d from=%s to=%s" % [_seed, _trip, source, target])
			await _finish(2)
			return
		await process_frame
		var elapsed := float(Time.get_ticks_usec() - move_started_usec) / 1000000.0
		var map_visit := int(_map_visits.get(target, 0)) + 1
		_map_visits[target] = map_visit
		_maps_seen[target] = true
		_last_metrics = _metrics()
		var move_status := "HANG" if elapsed >= MOVE_TIMEOUT_SECONDS else "OK"
		_write_csv(target, elapsed, move_status, _last_metrics, map_visit, _maps_seen.size())
		if move_status == "HANG":
			push_error("HANG: seed=%d trip=%d map=%s elapsed=%.3f" % [_seed, _trip, target, elapsed])
			_write_status("hang", target, source, move_started_usec)
			await _finish(2)
			return
		_write_status("idle", target)
		var dwell := _rng.randf_range(0.0, DWELL_MAX_SECONDS)
		await create_timer(dwell).timeout
	_write_status("done")
	print("TRAVEL_SOAK_DONE seed=%d trips=%d" % [_seed, _trip])
	await _finish(0)


func _shuffle_places() -> void:
	_order = []
	for id in MapCatalog.ids():
		_order.append(str(id))
	for i in range(_order.size() - 1, 0, -1):
		var j := _rng.randi_range(0, i)
		var swap := _order[i]
		_order[i] = _order[j]
		_order[j] = swap
	if _order.size() > 1 and _order[0] == str(_lake.map_id):
		var j := _rng.randi_range(1, _order.size() - 1)
		var swap := _order[0]
		_order[0] = _order[j]
		_order[j] = swap
	_order_at = 0


func _next_place() -> String:
	if _order_at >= _order.size():
		_shuffle_places()
	var target := _order[_order_at]
	_order_at += 1
	return target


func _metrics() -> Dictionary:
	return {
		"static_memory_bytes": int(Performance.get_monitor(Performance.MEMORY_STATIC)),
		"node_count": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		"orphan_node_count": int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),
		"resource_count": int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)),
	}


func _write_csv(map_id: String, elapsed: float, status: String, metrics: Dictionary,
		map_visit: int, unique_maps_seen: int) -> void:
	_csv.store_line("%d,%d,%s,%.3f,%d,%d,%d,%d,%d,%d,%d,%s" % [
		_seed, _trip, map_id, elapsed,
		metrics.static_memory_bytes, metrics.node_count,
		metrics.orphan_node_count, metrics.resource_count, map_visit,
		unique_maps_seen, MapCatalog.ids().size(), status,
	])
	_csv.flush()


func _write_status(phase: String, target := "", source := "", move_started_usec := 0) -> void:
	var now := Time.get_ticks_usec()
	var reported_visit := int(_map_visits.get(target, 0))
	var reported_unique := _maps_seen.size()
	if phase == "travel":
		reported_visit += 1
		if not _maps_seen.has(target):
			reported_unique += 1
	var payload := {
		"seed": _seed,
		"trip": _trip,
		"phase": phase,
		"map": str(_lake.map_id) if is_instance_valid(_lake) else "",
		"from_map": source,
		"target_map": target,
		"map_visit": reported_visit,
		"unique_maps_seen": reported_unique,
		"total_maps": MapCatalog.ids().size(),
		"temp_dir": _temp_dir,
		"trip_started_unix": Time.get_unix_time_from_system() - float(now - move_started_usec) / 1000000.0 if move_started_usec > 0 else 0.0,
		"updated_unix": Time.get_unix_time_from_system(),
		"last_metrics": _last_metrics,
	}
	var temporary := _status_path + ".tmp"
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return
	file.store_string(JSON.stringify(payload))
	file.flush()
	file.close()
	DirAccess.rename_absolute(temporary, _status_path)


func _finish(exit_code: int) -> void:
	if _csv != null:
		_csv.flush()
		_csv.close()
	if is_instance_valid(_lake):
		_lake.queue_free()
		await process_frame
	if not _temp_dir.is_empty():
		_remove_tree(_temp_dir)
	quit(exit_code)


func _remove_tree(path: String) -> void:
	var directory := DirAccess.open(path)
	if directory == null:
		return
	directory.list_dir_begin()
	var name := directory.get_next()
	while not name.is_empty():
		if name != "." and name != "..":
			var child := path.path_join(name)
			if directory.current_is_dir():
				_remove_tree(child)
			else:
				DirAccess.remove_absolute(child)
		name = directory.get_next()
	directory.list_dir_end()
	DirAccess.remove_absolute(path)
