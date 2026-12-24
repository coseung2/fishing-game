extends SceneTree
## Local Forward+ 1080p asset bench. No gameplay systems loaded.
## godot --path fishing_3d --fixed-fps 60 --script this -- ABS_OUT [MusselClump,Crab,Turtle]
func _initialize():run.call_deferred()
func _bounds(n:Node3D,parent:Transform3D,acc:Array)->void:
	var xf:=parent*n.transform
	if n is MeshInstance3D and n.mesh!=null:
		var b: AABB=n.mesh.get_aabb()
		for k in 8:
			var p:=xf*Vector3(b.position.x+(b.size.x if k&1 else 0.),b.position.y+(b.size.y if k&2 else 0.),b.position.z+(b.size.z if k&4 else 0.))
			acc.append(p)
	for child in n.get_children():
		if child is Node3D:_bounds(child,xf,acc)
func run():
	var args:=OS.get_cmdline_user_args()
	if args.is_empty():printerr('Provide output folder');quit(2);return
	DirAccess.make_dir_recursive_absolute(args[0]);root.size=Vector2i(1920,1080)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var bench:=Node3D.new();root.add_child(bench)
	var env:=WorldEnvironment.new();var e:=Environment.new()
	e.background_mode=Environment.BG_COLOR;e.background_color=Color('242b32');e.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;e.ambient_light_color=Color('dee2ea');e.ambient_light_energy=.55;e.tonemap_mode=Environment.TONE_MAPPER_AGX
	env.environment=e;bench.add_child(env)
	for l:Array in [[Vector3(-38,-35,0),Color('fff4e5'),2.4],[Vector3(-25,145,0),Color('a9c3e1'),.85],[Vector3(-60,45,0),Color('ffffff'),.45]]:
		var sun:=DirectionalLight3D.new();sun.rotation_degrees=l[0];sun.light_color=l[1];sun.light_energy=l[2];sun.shadow_enabled=l[2]>2.;bench.add_child(sun)
	var eye:=Camera3D.new();bench.add_child(eye);eye.current=true;eye.fov=38.;eye.near=.002;eye.far=20.
	var wanted:Array=['MusselClump','Crab','Turtle','SeaweedClump','Starfish','FreshwaterMussel'] if args.size()<2 else Array(args[1].split(','))
	for asset:String in wanted:
		var source=load('res://assets/bycatch/'+asset+'.gd')
		var specs:Array=[]
		match asset:
			'MusselClump':specs=[[60,.12],[61,.16],[62,.20]]
			'Crab':specs=[[60,.04],[61,.12]]
			'Turtle':specs=[[60,.20],[61,.30],[62,.40]]
			'SeaweedClump':specs=[[60,.18],[61,.24],[62,.32]]
			'Starfish':specs=[[60,.20],[61,.16]]
			'FreshwaterMussel':specs=[[60,.06],[61,.09],[62,.12]]
		for spec:Array in specs:
			var obj:Node3D=source.build(spec[0],spec[1]);bench.add_child(obj)
			var modes:Array=['lifted','swim'] if obj.has_method('set_lifted') else ['caught']
			for mode:String in modes:
				if obj.has_method('set_lifted'):obj.call('set_lifted',mode=='lifted')
				obj.call('pose',.7,.7)
				var points:Array=[];_bounds(obj,Transform3D.IDENTITY,points)
				var box:=AABB(points[0],Vector3.ZERO)
				for p:Vector3 in points:box=box.expand(p)
				var target:=box.get_center();var distance:=maxf(.14,box.size.length()*1.9)
				for v:Array in [['three_quarter',Vector3(.6,.50,1.)],['side',Vector3(.08,.28,1.)],['top',Vector3(.25,1.,.17)]]:
					eye.position=target+(v[1] as Vector3).normalized()*distance
					eye.look_at(target)
					for i in 32:await process_frame
					await RenderingServer.frame_post_draw
					root.get_texture().get_image().save_png(args[0].path_join('%s_%d_%s_%s.png'%[asset,spec[0],mode,v[0]]))
			obj.queue_free();await process_frame
	quit()
