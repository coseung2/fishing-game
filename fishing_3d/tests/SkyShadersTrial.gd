extends SceneTree
## CI: SKY_SHADERS failures=0
## Every sky a photoreal place wears is in SkyShaders.ALL, and Boot makes them
## ready, and lets a frame pass, before it builds a place on another thread.
##   godot --headless --path . --script res://tests/SkyShadersTrial.gd

const Skies := preload('res://maps/SkyShaders.gd')
const DIR := 'res://maps/photoreal/'


func _initialize() -> void:
	var failures := 0
	var found := 0
	for file: String in ResourceLoader.list_directory(DIR):
		if not file.ends_with('.gdshader') or not (load(DIR + file) as Shader).code.contains('shader_type sky'): continue
		found += 1
		if not DIR + file in Skies.ALL:
			failures += 1
			printerr('SKY_SHADERS %s is not made ready before a place is built' % file)
	if found != Skies.ALL.size():
		failures += 1
		printerr('SKY_SHADERS %d skies found, %d listed' % [found, Skies.ALL.size()])
	var boot := FileAccess.get_file_as_string('res://Boot.gd')
	var ready := boot.find('SkyShaders.gd")')
	var frame := boot.find('await _frames(1)', ready)
	var builds := boot.find('_builder.start(')
	if ready < 0 or frame < ready or builds < frame:
		failures += 1
		printerr('SKY_SHADERS Boot builds a place before the skies are ready')
	print('SKY_SHADERS failures=%d' % failures)
	quit(1 if failures > 0 else 0)
