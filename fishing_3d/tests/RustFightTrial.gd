extends SceneTree
## Run after native/fishing_godot/build.ps1 and import, with ++ --rust-fight [output dir].
var failures:=0
var captures:=0
func _initialize(): run.call_deferred()
func check(ok:bool,label:String):
	if not ok:
		failures+=1
		printerr('RUST_FAIL ',label)

func run():
	var args:=OS.get_cmdline_user_args()
	if not ClassDB.can_instantiate('RustFishingFight') or not args.has('--rust-fight'):
		printerr('Requires Windows extension and --rust-fight')
		quit(2)
		return
	var folder:=DirAccess.create_temp('rust-fight-XXXXXX')
	var lake=load('res://Lake.tscn').instantiate()
	lake.save_path=folder.get_current_dir().path_join('save.json')
	lake.aquarium_save_path=folder.get_current_dir().path_join('decor.json')
	lake._shop_profile_dir=folder.get_current_dir()
	root.add_child(lake)
	await process_frame
	lake.menu('play')
	lake.pointer.mode='drag'
	lake.set_physics_process(false)
	var f=lake.f
	f.landed.disconnect(lake.landed)
	f.landed.connect(func(_i,_cm): captures+=1)
	var ids:=['shiri','crucian_carp','mid_latitude_carp','largemouth_bass','largemouth_bass']
	var bass_attempt:=0
	for id in ids:
		if id=='largemouth_bass': bass_attempt+=1
		if bass_attempt==2: lake.f.landed.connect(lake.landed)
		seed(1221)
		if not f.bail_open: f.toggle_bail()
		f.click(true,lake.p,lake.w)
		f.tick(.3,lake.p)
		f.click(false,lake.p,lake.w)
		check(f.phase=='flight','accepted cast')
		for i in 1200:
			f.tick(1./60,lake.p,lake.gear.tip.global_position,lake.w)
			if f.phase=='bite':break
		check(f.phase=='bite','bite')
		f.index=f.catalog.find_custom(func(row):return row.species_id==id)
		f.tug_seed=123
		f.tug_length_cm=52.0 if id=='mid_latitude_carp' else 35.0
		if f.bail_open:f.toggle_bail()
		f.click(true,lake.p,lake.w)
		if id=='shiri':
			check(f.tug==null and f.phase=='fight','other species retain classic solver')
			f.cancel()
			continue
		check(f.native_fight(),'native '+id)
		if not f.native_fight():
			print('route ',f._spot_place,' ',f._cast_rig,' ',f.phase)
			quit(1)
			return
		var before:int=f.tug_drag
		var wheel:=InputEventMouseButton.new()
		wheel.button_index=MOUSE_BUTTON_WHEEL_UP
		wheel.pressed=true
		f._input(wheel)
		var got_curve:=false
		for tick in 4800:
			f.tick(1./60,lake.p,lake.gear.tip.global_position,lake.w)
			if f.phase!='fight':break
			if tick==0:check(f.tug_drag==before+1,'wheel once')
			if tick==2:
				wheel.button_index=MOUSE_BUTTON_WHEEL_DOWN
				for n in (4 if id=='largemouth_bass' and bass_attempt==2 else 1): f._input(wheel)
			lake.gear.update_gear(f,1./60)
			got_curve=got_curve or (f.tug.curve.size()==17 and f.tug.ratio>0.01 and lake.gear.tip.global_position.is_finite())
			if tick==60 and args.size()>1 and DisplayServer.get_name()!='headless':
				lake.landing.follow(1./60)
				for i in 8:await RenderingServer.frame_post_draw
				check(root.get_texture().get_image().save_png(args[1].path_join(id+'.png'))==OK,'capture')
		check(got_curve,'native rod curve')
		print('RUST_FIGHT ',id,' ',f.state.get('result'),' ',f.tug.time)
		if id=='largemouth_bass' and bass_attempt==1:
			check(f.state.get('result')=='hook_pulled','bass escapes at high drag')
		else:
			check(f.state.get('result')=='caught','landing '+id)
		f.cancel()
	check(lake.screen=='lift' and lake.pending.get('id',-1)==f.index,'actual landing and pending record')
	var restored=load('res://scripts/fishing/TackleWear.gd').new()
	restored.load_for(lake.save_path)
	print('WEAR ',restored.rows[0],' live ',f.equipment.rows[0])
	var max_error:=0.0
	for slot in restored.rows.size():
		for part in restored.PARTS.size():
			max_error=maxf(max_error,absf(restored.rows[slot][part]-f.equipment.rows[slot][part]))
	print('WEAR_ROUNDTRIP ',max_error)
	check(max_error<1e-12 and restored.rows[0][1]>0 and restored.rows[0][3]>.03,'actual wear persists after catch and escape')
	check(captures==3,'one landing signal per fight')
	lake.queue_free()
	await process_frame
	await process_frame
	print('RUST_TRIAL failures=',failures)
	quit(0 if failures==0 else 1)
