extends SceneTree
## A plant's material is shared by every place. What one place did to it (its
## greens, its ground) must not be seen in the next, and must last in its own.
## A place built ahead and not gone to gives them back.
##   godot --headless --path . --script res://tests/PlantSkinsTrial.gd
## CI: PLANT_SKINS failures=0

const Cover := preload('res://maps/photoreal/ScanCover.gd')

class Place extends Node3D:
	func windy(_m: Material) -> void: pass


func _initialize() -> void:
	var failures := 0
	for id: String in ['grass', 'fern', 'shrub', 'weed_moss', 'litter']:
		var first := Place.new()
		var second := Place.new()
		var skin := Cover.skin(first, id) as ShaderMaterial
		var before := _worn(skin)
		var image := ImageTexture.create_from_image(Image.create_empty(4, 4, false, Image.FORMAT_RF))
		var marks := {'season': 0.0, 'tint_a': Color.RED} if Cover.PIECES[id].has('wind') else {'ground_shape': image, 'ground_half': 77.0}
		for key: String in marks: skin.set_shader_parameter(key, marks[key])
		var dirty := _worn(skin)
		if dirty == before: failures += _fail(id, 'the marks changed nothing')
		Cover.forms(first, id)
		if _worn(skin) != dirty: failures += _fail(id, 'its own place lost what it had set')
		if Cover.skin(second, id) != skin: failures += _fail(id, 'the next place wears another material than the meshes')
		if _worn(skin) != before: failures += _fail(id, 'the next place wears what the last one left')
		Cover.settle(first)
		if _worn(skin) != dirty: failures += _fail(id, 'a trip called off left the first place without its own')
		Cover.forms(first, id)
		if _worn(skin) != dirty: failures += _fail(id, 'the first place lost its own after a trip called off')
		Cover.forms(second, id)
		Cover.settle(second)
		if _worn(skin) != before: failures += _fail(id, 'a trip made did not stay')
		first.free()
		second.free()
	print('PLANT_SKINS failures=%d' % failures)
	quit(1 if failures > 0 else 0)


func _fail(id: String, why: String) -> int:
	printerr('PLANT_SKINS %s: %s' % [id, why])
	return 1


func _worn(skin: ShaderMaterial) -> Dictionary:
	var out := {}
	for p: Dictionary in skin.shader.get_shader_uniform_list(): out[p.name] = skin.get_shader_parameter(p.name)
	return out
