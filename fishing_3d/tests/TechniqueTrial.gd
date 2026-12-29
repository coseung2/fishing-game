extends "res://tools/CheckedTree.gd"
## CI: caught \[50,\s*50\] mean seconds
func _initialize():
	trial.call_deferred()
func trial():
	var lake=load("res://Lake.tscn").instantiate()
	root.add_child(lake)
	await process_frame
	var f=lake.f
	f.landed.disconnect(lake.landed)
	var totals=[0.0,0.0]
	var counts=[0,0]
	for mode in 2:
		for run in 50:
			seed(1200+run)
			f.index=run%f.catalog.size()
			f.phase='bite'
			f.timer=.5
			f.power=.8
			f.start=lake.p.eye.global_position
			f.target=f.start-lake.p.basis.z*22
			f.click(true,lake.p,lake.w)
			var elapsed:=0.0
			for frame in 7200:
				var keys=[]
				if mode==1 and frame%12==0:
					match f.tech.move:
						'run': keys=[KEY_SHIFT]
						'dive': keys=[KEY_SPACE]
						'side': keys=[KEY_A if f.tech.heading>0 else KEY_D]
					for k in [KEY_SHIFT,KEY_A,KEY_D,KEY_SPACE]:
						var e=InputEventKey.new()
						e.physical_keycode=k
						e.pressed=k in keys
						Input.parse_input_event(e)
					Input.flush_buffered_events()
				f.tick(1./60,lake.p)
				elapsed=(frame+1)/60.0
				if f.phase!='fight': break
			if f.phase=='land': counts[mode]+=1
			totals[mode]+=elapsed
			f.cancel()
	print('caught ',counts,' mean seconds ',totals[0]/50,' vs ',totals[1]/50)
	var pressure_ok:=true
	for fish in ['bluegill','mid_latitude_catfish']:
		var held:=replay(lake,fish,0)
		var pulse:=replay(lake,fish,1)
		var rest:=replay(lake,fish,2)
		print('PRESSURE ',fish,' same seed 4029 ',[held,pulse,rest])
		# Inputs change the actual load AND the line remaining. No UI or
		# separate noise generator is involved in this trace.
		pressure_ok=pressure_ok and held.y-held.x>8.0 and pulse.y-pulse.x>8.0 and absf(held.z-pulse.z)>.05 and absf(rest.z-held.z)>1.0
	quit(0 if pressure_ok and counts==[50,50] and totals[1]<totals[0] else 1)

## For each fish replay the same cast: steady LMB, a lift/wind/ease cycle,
## then a completely unattended rod. Record tension p10/p90 and actual line.
func replay(lake, species:String, mode:int)->Vector3:
	var f=lake.f
	for k in [KEY_SHIFT,KEY_A,KEY_D,KEY_SPACE]:
		var e=InputEventKey.new()
		e.physical_keycode=k
		e.pressed=false
		Input.parse_input_event(e)
	Input.flush_buffered_events()
	f.cancel()
	seed(4029)
	f.index=f.catalog.find_custom(func(r):return str(r.species_id)==species)
	f.phase='bite'
	f.timer=.5
	f.power=.8
	f.start=lake.p.eye.global_position
	f.target=f.start-lake.p.basis.z*22.0
	f.bail_open=false
	f.click(true,lake.p,lake.w)
	var samples:=PackedFloat32Array()
	for i in 600:
		if f.phase!='fight': break
		f.held=mode==0 or (mode==1 and i%180>=35 and i%180<125)
		f.pulling=mode==1 and i%180<35
		f.tick(1./60,lake.p)
		samples.append(f.state.tension)
	var remaining:float=f.state.distance
	f.cancel()
	if samples.size()<2: return Vector3.ZERO
	samples.sort()
	return Vector3(samples[floori(samples.size()*.1)],samples[floori(samples.size()*.9)],remaining)
