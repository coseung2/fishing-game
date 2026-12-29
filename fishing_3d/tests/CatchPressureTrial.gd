extends "res://tools/CheckedTree.gd"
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
	const Pressure=preload('res://scripts/fishing/CatchPressure.gd')
	for row in [['float',102,'line'],['float',108,'hook'],['float_shallow',108,'leader'],['bottom',108,'rod'],['lure',102,'hook']]:
		var limits=Pressure.ratings(row[0],row[1])
		var part=Pressure.weakest(limits)
		if part!=row[2]: quit(6); return
		# Past its limit a part holds a while (a rod .25 s, the rest 1.5 s), past 1.25 times it not at all.
		var data={'rod_tier':2,'line_strength':row[1]}
		var holds=15 if part=='rod' else 90
		var result={'fish':rod.catalog[0],'distance':20.0,'weakest':part,'break_limit':limits[part]}
		var ticks=0
		while ticks<120 and result.get('result','')=='':
			result.tension=limits[part]*1.1
			result=rod.model.update_fight_state(result,{'time':0.0},data,1.0/60)
			ticks+=1
		if result.get('broken_part')!=part or result.result!='line_break' or absi(ticks-holds)>1: quit(7); return
		var snap={'fish':rod.catalog[0],'distance':20.0,'tension':limits[part]*1.35,'weakest':part,'break_limit':limits[part]}
		if rod.model.update_fight_state(snap,{'time':0.0},data,1.0/60).result!='line_break': quit(8); return
		snap.tension=limits[part]*1.1
		snap.over=.2
		snap=rod.model.update_fight_state(snap,{'time':0.0},data,.01)
		snap.tension=limits[part]*.5
		if rod.model.update_fight_state(snap,{'time':0.0},data,1.0/60).over>=.2: quit(9); return
	print('CATCH_PRESSURE_OK')
	quit()
