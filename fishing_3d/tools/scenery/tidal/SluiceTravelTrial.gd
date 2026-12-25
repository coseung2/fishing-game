extends SceneTree
## Actual headless Boot -> Lake -> real travel("tidal_flat") with the scanned
## catalog world supplied through the production prefetch slot. No GPU claim.
## Use an isolated XDG_DATA_HOME/--user-data-dir so no player save is touched.
func _initialize() -> void: run.call_deferred()
func run() -> void:
	if not OS.get_user_data_dir().replace('\\','/').contains('/sluice-r34-qa/'):
		printerr('Refusing player save: set an isolated user-data root under sluice-r34-qa first.');quit(2);return
	var boot=load('res://Boot.tscn').instantiate()
	root.add_child(boot)
	for _i in 5: await process_frame
	var lake=current_scene
	if lake==null or not lake.has_method('travel'): printerr('Boot did not create Lake'); quit(1); return
	var map=preload('res://maps/MapCatalog.gd').create('tidal_flat')
	map.scanned=true
	var work:=Thread.new()
	work.start(map.make)
	while work.is_alive(): await process_frame
	work.wait_to_finish()
	lake._ahead_id='tidal_flat';lake._ahead=map
	var ok:bool=lake.travel('tidal_flat')
	var target=lake.w.find_child('TidalSluice',true,false)
	var camera:Camera3D=lake.p.eye
	var valid:bool=ok and lake.w==map and target!=null and target.find_child('RibbedLeaf',true,false)!=null and lake.p.position.distance_to(map.spawn().position)<.01 and camera.is_inside_tree()
	var samples:Array=[]
	for batch:MultiMeshInstance3D in map.find_children('*','MultiMeshInstance3D',true,false):
		if batch.multimesh and batch.multimesh.instance_count>=3:
			samples=[batch.multimesh.get_instance_transform(0),batch.multimesh.get_instance_transform(1),batch.multimesh.get_instance_transform(2)]
			if samples[0]!=samples[1] and samples[1]!=samples[2]: break
	var nontrivial=not samples.is_empty() and samples[0]!=samples[1] and samples[1]!=samples[2]
	print('TIDAL_BOOT_TRAVEL ok=',valid,' native_camera=',camera.is_inside_tree(),' spawn=',lake.p.position,' actual_tier=',map.scanned,' construction_thread=true',' sample_multimesh_varies=',nontrivial)
	lake.queue_free()
	if is_instance_valid(boot): boot.queue_free()
	for _i in 4: await process_frame
	quit(0 if valid else 1)

