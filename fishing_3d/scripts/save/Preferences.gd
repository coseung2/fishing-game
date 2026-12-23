extends RefCounted
## What the player set and expects to find again: the sound, and whether the
## keys are listed beside the water. Kept beside the save, never inside it.
## With no file the game starts muted, as it always has.

const FILE := "settings.cfg"

var sound := false
var key_guide := true
var _path := ""


static func path_for(save_path: String) -> String:
	return save_path.get_base_dir().path_join(FILE)


func _init(path := "") -> void:
	_path = path
	var file := ConfigFile.new()
	if path.is_empty() or file.load(path) != OK: return
	var heard: Variant = file.get_value("play", "sound", sound)
	var listed: Variant = file.get_value("play", "key_guide", key_guide)
	if heard is bool: sound = heard
	if listed is bool: key_guide = listed


## False when it could not be written; the choice still holds for this visit.
func store() -> bool:
	if _path.is_empty(): return false
	var file := ConfigFile.new()
	file.load(_path) # Keeps what a later version may have added.
	file.set_value("play", "sound", sound)
	file.set_value("play", "key_guide", key_guide)
	return file.save(_path) == OK
