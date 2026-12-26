extends SceneTree
## Isolated, fixed camera inspection through the production TidalFlat map, not a timing benchmark.
## -- --out=/absolute/folder --label=after [--old=res://some/local_baseline.gd] [--small]
func _initialize() -> void: run.call_deferred()
func run() -> void:
	var args:=OS.get_cmdline_user_args()
	var out:='';var label:='after';var old:=''
	for a in args:
		if a.begins_with('--out='): out=a.trim_prefix('--out=')
		if a.begins_with('--label='): label=a.trim_prefix('--label=')
		if a.begins_with('--old='): old=a.trim_prefix('--old=')
	if out=='': printerr('missing --out=');quit(1);return
	DirAccess.make_dir_recursive_absolute(out)
	var catalog:=preload('res://maps/MapCatalog.gd')
	var map=catalog.create('tidal_flat')
	if not map.scanned or RenderingServer.get_current_rendering_method()!='forward_plus':
		printerr('Production Forward+ required'); map.free();quit(1);return
	root.size=Vector2i(960,540) if args.has('--small') else Vector2i(1920,1080)
	root.add_child(map)
	var current:Node3D=map.find_child('TidalSluice',true,false)
	assert(current!=null)
	var baseline:Node3D
	if old!='':
		baseline=load(old).build(current.get_parent());baseline.visible=false
	var cam:=Camera3D.new()
	cam.fov=70.;cam.far=map.view_far
	root.add_child(cam);cam.current=true
	var shots=[
		['back',Vector3(0,2.72,19.2),Vector3(0,2.496,25.62)],
		['side',Vector3(1.67,2.72,23.10),Vector3(.95,2.34,25.52)],
		['guide',Vector3(1.55,2.72,24.23),Vector3(2.48,3.14,25.54)]]
	for shot in shots:
		cam.position=shot[1]
		cam.look_at(shot[2],Vector3.UP)
		for mode in (['before',label] if baseline!=null else [label]):
			current.visible=mode!='before' or baseline==null
			if baseline!=null: baseline.visible=mode=='before'
			for _i in (5 if args.has('--small') else 18):
				map.reflect_lake(cam);await process_frame
			await RenderingServer.frame_post_draw
			var im:=root.get_texture().get_image()
			var fn:=out.path_join('%s_%s.png'%[mode,shot[0]])
			if im.save_png(fn)!=OK: printerr('Cannot save ',fn);quit(1);return
			print('GATE_LOOK ',mode,' ',shot[0],' dimensions=',im.get_size(),' renderer=',RenderingServer.get_video_adapter_name())
	quit()

