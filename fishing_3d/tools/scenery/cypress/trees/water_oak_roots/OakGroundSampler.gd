extends "res://tools/scenery/cypress/trees/RootExposureTrial.gd"
## Capture the pinned 1m terrain triangles around every actual transformed oak.
## Cross-check each height against the production map's supplied ring probes.
func go()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=2:printerr("expected seats.json and output.json");quit(1);return
	noise.seed=4417;noise.frequency=.05
	var seats:Array=JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	if seats.size()!=254:printerr("expected actual 254 poses");quit(1);return
	var worst:=0.;var queries:=0;var sampled:Array=[]
	for entry:Dictionary in seats:
		var origin:=Vector3(entry.origin[0],entry.origin[1],entry.origin[2])
		var axis:Array=[]
		for col:Array in entry.basis:axis.append(Vector3(col[0],col[1],col[2]))
		var trans:=Transform3D(Basis(axis[0],axis[1],axis[2]),origin)
		var x0:=int(floorf(origin.x))-3;var z0:=int(floorf(origin.z))-3;var h:Array=[]
		for ix in 7:
			var zlist:Array=[]
			for iz in 7:zlist.append(height(x0+ix,z0+iz))
			h.append(zlist)
		for ring:Array in entry.drawn_height_local_rings:
			var r:float=ring[0]
			for ai in ring[1].size():
				var phase:=TAU*float(ai)/24.
				var b:=trans*Vector3(r*cos(phase),0,r*sin(phase))
				worst=maxf(worst,absf(drawn(b.x,b.z)-float(ring[1][ai])))
				queries+=1
		sampled.append({"origin":entry.origin,"basis":entry.basis,"variant":entry.variant,"h00":[x0,z0],"grid":h})
	var f:=FileAccess.open(args[1],FileAccess.WRITE)
	f.store_string(JSON.stringify({"gates":queries,"max_residual_m":worst,"poses":sampled}));f.close()
	print("OAK_SOIL_SAMPLER poses=",seats.size()," Godot terrain ring checks=",queries," maximum residual=",worst)
	quit(1 if worst>.00012 else 0)
