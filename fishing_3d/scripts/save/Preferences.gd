extends RefCounted
## What the player set and expects to find again: the sound, and whether the
## keys are listed beside the water. Kept beside the save, never inside it.
## The very first visit is heard (Lake). A file that says nothing, or a save made
## before there was one, stays muted, as it was.

const FILE := "settings.cfg"
## What an earlier player may have left without the journal itself.
const PLAYED := ["aquarium_decor_", "sanbit_shop_"]

var sound := false
var key_guide := true
var _path := ""


static func path_for(save_path: String) -> String:
	return save_path.get_base_dir().path_join(FILE)


## Nothing was ever kept here: no settings, nothing of this save, no shop or tank.
static func first_visit(save_path: String) -> bool:
	if FileAccess.file_exists(path_for(save_path)): return false
	var kept := save_path.get_file().get_basename()
	for name in DirAccess.get_files_at(save_path.get_base_dir()):
		if name.begins_with(kept): return false
		for other: String in PLAYED:
			if name.begins_with(other): return false
	return true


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
