extends RefCounted
## A place's shaders went with it when it was left, and coming to the next one
## built them again, a third of a second and more. Whatever has been used once
## stays here; it is code only, no picture or shape is kept.
const ROOTS: Array[String] = ['res://maps', 'res://assets', 'res://ui']
var _paths := PackedStringArray()
var _held := {}


## Called while the place about to be left still holds its own.
func hold() -> void:
	if _paths.is_empty(): _paths = _list()
	for path: String in _paths:
		if not _held.has(path) and ResourceLoader.has_cached(path): _held[path] = load(path)


func count() -> int:
	return _held.size()


## ResourceLoader lists an exported game as it does the project.
static func _list() -> PackedStringArray:
	var found := PackedStringArray()
	# The top folder's own shaders (crowns, water, clouds), not all beneath it.
	for entry: String in ResourceLoader.list_directory('res://'):
		if entry.ends_with('.gdshader'): found.append('res://' + entry)
	var folders := ROOTS.duplicate()
	while not folders.is_empty():
		var folder: String = folders.pop_back()
		for entry: String in ResourceLoader.list_directory(folder):
			if entry.ends_with('/'): folders.append(folder.path_join(entry.trim_suffix('/')))
			elif entry.ends_with('.gdshader'): found.append(folder.path_join(entry))
	return found
