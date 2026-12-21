extends SceneTree
## Run on Forward+ with --audio-driver Dummy. Checks the shared crowns path only.
const Catalog := preload('res://maps/MapCatalog.gd')

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	if not preload('res://maps/Fidelity.gd').photoreal():
		printerr('Require --rendering-method forward_plus')
		quit(2)
		return
	var profile := DirAccess.create_temp('solid-crown-trial-', true)
	if profile == null:
		quit(2)
		return
	var lake = load('res://Lake.tscn').instantiate()
	lake.save_path = profile.get_current_dir().path_join('journal.json')
	lake.aquarium_save_path = profile.get_current_dir().path_join('decor.json')
	lake._shop_profile_dir = profile.get_current_dir()
	root.add_child(lake)
	await process_frame
	lake.start_from_title(false)
	var failures := 0
	for id in Catalog.ids():
		if not lake.travel(id):
			failures += 1
			continue
		await RenderingServer.frame_post_draw
		var solid := 0
		var sheets := 0
		var fronds := 0
		for node in lake.w.find_children('*','MultiMeshInstance3D',true,false):
			fronds += int(node.get_meta('solid_fronds',0))
			var mat = node.material_override
			if not mat is ShaderMaterial or mat.shader == null: continue
			var path: String = mat.shader.resource_path
			if path.ends_with('/Frond.gdshader') or path.ends_with('/CrownLit.gdshader') or path.ends_with('/Crown.gdshader'):
				sheets += node.multimesh.instance_count
			if path.ends_with('/SolidCrown.gdshader') and not node.has_meta('solid_fronds'):
				solid += node.multimesh.instance_count
		print(id, ' solid=',solid,' sheets=',sheets,' fronds=',fronds)
		if id in ['amazon_blackwater','casimbu_riffle'] and not fronds: failures += 1
		if sheets or (solid == 0 and id not in ['tidal_flat','open_sea']): failures += 1
	lake.free()
	print('Solid crown trial: ', Catalog.ids().size(), ' maps, ', failures, ' failures')
	quit(0 if failures == 0 else 1)
