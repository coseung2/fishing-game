extends SceneTree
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
	quit(0 if counts==[50,50] and totals[1]<totals[0] else 1)
