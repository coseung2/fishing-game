extends SceneTree
## CI: SKY_SHADERS failures=0
## Every sky shader of the game is in SkyShaders.ALL, and Boot makes them
## ready, and lets a frame pass, before it builds a place on another thread. So does
## Lake before a trip, for a game opened without Boot.
##   godot --headless --path . --script res://tests/SkyShadersTrial.gd

const Skies := preload('res://maps/SkyShaders.gd')


func _initialize() -> void:
	var failures := 0
	var found := 0
	for path: String in _shaders('res://'):
		if not FileAccess.get_file_as_string(path).contains('shader_type sky'): continue
		found += 1
		if not path in Skies.ALL:
			failures += 1
			printerr('SKY_SHADERS %s is not made ready before a place is built' % path)
	if found != Skies.ALL.size():
		failures += 1
		printerr('SKY_SHADERS %d skies found, %d listed' % [found, Skies.ALL.size()])
	var boot := FileAccess.get_file_as_string('res://Boot.gd')
	var ready := boot.find('SkyShaders.gd").ready()')
	var frame := boot.find('await _frames(1)', ready)
	var builds := boot.find('_builder.start(')
	if ready < 0 or frame < ready or builds < frame:
		failures += 1
		printerr('SKY_SHADERS Boot builds a place before the skies are ready')
	var lake := FileAccess.get_file_as_string('res://Lake.gd')
	ready = lake.find("SkyShaders.gd').ready()")
	if ready < 0 or lake.find('_ahead_work.start(') < ready:
		failures += 1
		printerr('SKY_SHADERS Lake builds a place before the skies are ready')
	print('SKY_SHADERS failures=%d' % failures)
	quit(1 if failures > 0 else 0)


func _shaders(dir: String) -> PackedStringArray:
	var out := PackedStringArray()
	for file: String in DirAccess.get_files_at(dir):
		if file.ends_with('.gdshader'): out.append(dir.path_join(file))
	for sub: String in DirAccess.get_directories_at(dir):
		if not sub.begins_with('.'): out.append_array(_shaders(dir.path_join(sub)))
	return out
