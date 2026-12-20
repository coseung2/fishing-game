extends SceneTree
## CI: (?m)^CATCH_PRESSURE_OK$
const Size := preload('res://scripts/data/SizeClass.gd')
func _initialize():
	_run.call_deferred()

func _run():
	var folder := DirAccess.create_temp('catch-pressure')
	var lake=load('res://Lake.tscn').instantiate()
	lake.save_path=folder.get_current_dir().path_join('scratch.json')
	lake.aquarium_save_path=folder.get_current_dir().path_join('decor.json')
	root.add_child(lake)
	await process_frame
	var rod=lake.f
	var rare=false
	for id in rod.catalog.size():
		rod.index=id
		var bonus=int(rod.catalog[id].rarity=='rare')
		rare=rare or bonus==1
		for rank in 3:
			rod.hooked_cm=Size.length_for(id,[.5,.85,.98][rank])
			rod.tech=preload('res://Technique.gd').new()
			lake._landed_once=false
			rod.struck.emit(20.0)
			if rod.tech.pressure!=0: quit(1); return
			lake._landed_once=true
			rod.struck.emit(20.0)
			if rod.tech.pressure!=rank+bonus: quit(2); return
	if not rare: quit(3); return
	var state={'distance':35.0,'tension':75.0}
	var tech=rod.tech
	tech.move='run'
	tech.window=2.7
	for i in 135: tech.resolve_pull(1.0/60,state,true,true,0,false,false)
	if state.tension<95 or state.distance<50: quit(4); return
	for i in 75: tech.resolve_pull(1.0/60,state,false,true,0,false,true)
	if tech.strain>0.01 or state.tension>78: quit(5); return
	print('CATCH_PRESSURE_OK')
	quit()
