class_name MapExportAndClipboard
extends Node

var original_data := {}
var current_data := {}
var source_path := ""
var last_summary := ""


func configure(original: Dictionary, current: Dictionary, path: String) -> void:
	original_data = original.duplicate(true)
	current_data = current
	source_path = path


func validate_schema(data: Dictionary = {}) -> Array[String]:
	var target: Dictionary = data if not data.is_empty() else current_data
	var warnings: Array[String] = []
	_validate_dictionary_keys("root", original_data, target, warnings)
	_validate_layers(target, warnings)
	_validate_props(target, warnings)
	_validate_hotspots(target, warnings)
	_validate_collision(target, warnings)
	return warnings


func export_full_map(path: String = "") -> bool:
	var target_path := path if not path.is_empty() else source_path
	var schema_warnings := validate_schema(current_data)
	if not schema_warnings.is_empty():
		last_summary = _build_failed_summary(schema_warnings)
		print(last_summary)
		return false
	var global_path := ProjectSettings.globalize_path(target_path)
	var backup_path := create_backup(target_path)
	if backup_path.is_empty():
		last_summary = "Export failed: could not create backup for %s" % target_path
		print(last_summary)
		return false
	var file := FileAccess.open(global_path, FileAccess.WRITE)
	if file == null:
		last_summary = "Export failed: could not write %s" % target_path
		print(last_summary)
		return false
	file.store_string(JSON.stringify(current_data, "\t"))
	last_summary = build_change_summary(backup_path, [])
	print(last_summary)
	return true


func create_backup(path: String = "") -> String:
	var target_path := path if not path.is_empty() else source_path
	var global_path := ProjectSettings.globalize_path(target_path)
	if not FileAccess.file_exists(global_path):
		return ""
	var timestamp := Time.get_datetime_string_from_system(false, true).replace(":", "").replace("-", "").replace("T", "_")
	var backup_path := global_path.get_basename() + ".backup_%s.json" % timestamp
	var read_file := FileAccess.open(global_path, FileAccess.READ)
	if read_file == null:
		return ""
	var write_file := FileAccess.open(backup_path, FileAccess.WRITE)
	if write_file == null:
		return ""
	write_file.store_string(read_file.get_as_text())
	return backup_path


func copy_selected_prop_json(prop: Dictionary) -> void:
	_copy_json(prop)


func copy_selected_hotspot_json(zone: Dictionary) -> void:
	_copy_json(zone)


func copy_change_summary() -> void:
	DisplayServer.clipboard_set(last_summary if not last_summary.is_empty() else build_change_summary("", validate_schema()))


func copy_full_map_json() -> void:
	_copy_json(current_data)


func build_change_summary(backup_path: String = "", schema_warnings: Array[String] = []) -> String:
	var lines := [
		"# Map Debug Export Summary",
		"",
		"Map:",
		"- %s" % source_path,
		"",
		"Changed:",
		"- props.items: %s" % _count_array_delta(["props", "items"]),
		"- hotspot_zones: %s" % _count_array_delta(["hotspot_zones"]),
		"- collision.solid_props: %s" % _count_array_delta(["collision", "solid_props"]),
		"- layers: %s" % _count_layer_cell_delta(),
		"",
		"Validation:",
		"- schema: %s" % ("OK" if schema_warnings.is_empty() else "FAILED"),
	]
	if not backup_path.is_empty():
		lines.append("- backup: %s" % backup_path)
	for warning in schema_warnings:
		lines.append("- %s" % warning)
	return "\n".join(lines)


func _copy_json(value: Variant) -> void:
	var text := JSON.stringify(value, "\t")
	DisplayServer.clipboard_set(text)
	print(text)


func _build_failed_summary(schema_warnings: Array[String]) -> String:
	return build_change_summary("", schema_warnings)


func _validate_dictionary_keys(path: String, original: Dictionary, target: Dictionary, warnings: Array[String]) -> void:
	for key in target.keys():
		if not original.has(key):
			warnings.append("%s has new key: %s" % [path, String(key)])
	for key in original.keys():
		if not target.has(key):
			warnings.append("%s missing key: %s" % [path, String(key)])


func _validate_layers(data: Dictionary, warnings: Array[String]) -> void:
	var width := int(data.get("width", 0))
	var height := int(data.get("height", 0))
	var original_layers: Array = original_data.get("layers", [])
	var layers: Array = data.get("layers", [])
	if layers.size() != original_layers.size():
		warnings.append("layers count changed: %d -> %d" % [original_layers.size(), layers.size()])
	for i in range(layers.size()):
		if i >= original_layers.size() or not layers[i] is Dictionary or not original_layers[i] is Dictionary:
			continue
		var layer: Dictionary = layers[i]
		var original_layer: Dictionary = original_layers[i]
		_validate_dictionary_keys("layers[%d]" % i, original_layer, layer, warnings)
		var cells: Array = layer.get("cells", [])
		if cells.size() != height:
			warnings.append("layers[%d].cells height mismatch: %d != %d" % [i, cells.size(), height])
		for y in range(cells.size()):
			if not cells[y] is Array:
				warnings.append("layers[%d].cells[%d] is not Array" % [i, y])
				continue
			var row: Array = cells[y]
			if row.size() != width:
				warnings.append("layers[%d].cells[%d] width mismatch: %d != %d" % [i, y, row.size(), width])


func _validate_props(data: Dictionary, warnings: Array[String]) -> void:
	var original_prop_data: Dictionary = original_data.get("props", {})
	var prop_data: Dictionary = data.get("props", {})
	_validate_dictionary_keys("props", original_prop_data, prop_data, warnings)
	var original_items: Array = original_prop_data.get("items", [])
	var allowed_item_keys := _collect_allowed_keys(original_items)
	for i in range(prop_data.get("items", []).size()):
		var item = prop_data.get("items", [])[i]
		if not item is Dictionary:
			warnings.append("props.items[%d] is not Dictionary" % i)
			continue
		_validate_only_allowed_keys("props.items[%d]" % i, item, allowed_item_keys, warnings)
		var pos: Array = item.get("position", [])
		if pos.size() != 2:
			warnings.append("props.items[%d].position must be [x, y]" % i)
		if not item.has("kind") or String(item.get("kind", "")).is_empty():
			warnings.append("props.items[%d] missing kind" % i)


func _validate_hotspots(data: Dictionary, warnings: Array[String]) -> void:
	var original_zones: Array = original_data.get("hotspot_zones", [])
	var allowed_zone_keys := _collect_allowed_keys(original_zones)
	var zones: Array = data.get("hotspot_zones", [])
	for i in range(zones.size()):
		if not zones[i] is Dictionary:
			warnings.append("hotspot_zones[%d] is not Dictionary" % i)
			continue
		_validate_only_allowed_keys("hotspot_zones[%d]" % i, zones[i], allowed_zone_keys, warnings)
		for key in ["id", "kind", "x", "y", "w", "h"]:
			if not zones[i].has(key):
				warnings.append("hotspot_zones[%d] missing %s" % [i, key])


func _validate_collision(data: Dictionary, warnings: Array[String]) -> void:
	var collision: Dictionary = data.get("collision", {})
	var original_collision: Dictionary = original_data.get("collision", {})
	_validate_dictionary_keys("collision", original_collision, collision, warnings)
	var solid = collision.get("solid_props", [])
	if not solid is Array:
		warnings.append("collision.solid_props must be Array")
		return
	for i in range(solid.size()):
		if not solid[i] is String:
			warnings.append("collision.solid_props[%d] must be String" % i)


func _collect_allowed_keys(items: Array) -> Array:
	var keys := []
	for item in items:
		if item is Dictionary:
			for key in item.keys():
				if not keys.has(key):
					keys.append(key)
	return keys


func _validate_only_allowed_keys(path: String, item: Dictionary, allowed_keys: Array, warnings: Array[String]) -> void:
	if allowed_keys.is_empty():
		return
	for key in item.keys():
		if not allowed_keys.has(key):
			warnings.append("%s has new key: %s" % [path, String(key)])


func _count_array_delta(path: Array) -> String:
	var original: Variant = _get_nested(original_data, path)
	var current: Variant = _get_nested(current_data, path)
	if not original is Array or not current is Array:
		return "unavailable"
	return "%d -> %d" % [(original as Array).size(), (current as Array).size()]


func _count_layer_cell_delta() -> String:
	var original_layers: Array = original_data.get("layers", [])
	var current_layers: Array = current_data.get("layers", [])
	var changed := 0
	for i in range(min(original_layers.size(), current_layers.size())):
		if not original_layers[i] is Dictionary or not current_layers[i] is Dictionary:
			continue
		var a: Array = original_layers[i].get("cells", [])
		var b: Array = current_layers[i].get("cells", [])
		for y in range(min(a.size(), b.size())):
			if not a[y] is Array or not b[y] is Array:
				continue
			var row_a: Array = a[y]
			var row_b: Array = b[y]
			for x in range(min(row_a.size(), row_b.size())):
				if int(row_a[x]) != int(row_b[x]):
					changed += 1
	return "%d cells modified" % changed


func _get_nested(data: Dictionary, path: Array) -> Variant:
	var value: Variant = data
	for key in path:
		if not value is Dictionary or not (value as Dictionary).has(key):
			return null
		value = (value as Dictionary)[key]
	return value
