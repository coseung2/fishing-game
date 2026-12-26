extends SceneTree
## #758. Operates on real imported, batched meshes and the game lot RNG. No game frame-time claim.
const V := preload("res://maps/photoreal/harbour/HarbourVillage.gd")
var checks := 0
var failures := 0
var front_min := INF
var front_max := 0.
var back_min := INF
var contrast_min := INF
var contrast_max := 0.
var near_far_sources := Vector2i.ZERO
var rooms := 0
var lit := 0
var dark := 0
var fixtures := 0
var frame_rays := 0
var samples := 0
var active := {}
var lit_rows: Array = []

func _initialize() -> void:
	call_deferred("run")

func ck(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures <= 20:push_error(message)

func v(a: Array) -> Vector3:
	return Vector3(a[0],a[1],a[2])

func ray_hit(eye: Vector3, dir: Vector3, piece, limit := .40) -> float:
	var best := limit
	var vs: PackedVector3Array = piece.vertices
	var ix: PackedInt32Array = piece.indices
	var en := eye+dir*limit
	var lo := eye.min(en)-Vector3.ONE*.0003
	var hi := eye.max(en)+Vector3.ONE*.0003
	for k in range(0,ix.size(),3):
		var a := vs[ix[k]]
		var b := vs[ix[k+1]]
		var c := vs[ix[k+2]]
		if a.min(b).min(c).x > hi.x or a.max(b).max(c).x < lo.x or a.min(b).min(c).y > hi.y or a.max(b).max(c).y < lo.y or a.min(b).min(c).z > hi.z or a.max(b).max(c).z < lo.z:continue
		var hit: Variant = Geometry3D.ray_intersects_triangle(eye,dir,a,b,c)
		if hit!=null:
			var d := eye.distance_to(hit)
			if d<best:best=d
	return best

func field(p: Vector3, n: Vector3, lamp: Vector3) -> float:
	var ray := lamp-p
	return .103/(.05+ray.length_squared())*(.065+.935*maxf(0.,n.dot(ray.normalized())))

func check_house(kit, fixture: Dictionary, id: String, lod: String, serial: int, row: int, pose: Transform3D) -> void:
	var key := id+"_"+lod
	var states: Array = kit._window_states(id,lod,serial,row)
	var entry: Dictionary = kit._assets[key]
	var batches: Dictionary = kit._batches
	var js = batches["joinery"]
	var ws = batches["wall"]
	var gs = batches["glass"]
	var source: Dictionary
	for sl: Dictionary in entry["slices"]:
		if sl["tag"]=="joinery":source=sl
	ck((source["pose"] as Transform3D).is_equal_approx(Transform3D.IDENTITY),"unexpected nonidentity GLB mesh")
	var ar: Array = source["arrays"]
	var uv: PackedVector2Array = ar[Mesh.ARRAY_TEX_UV]
	var uv2: PackedVector2Array = ar[Mesh.ARRAY_TEX_UV2]
	var base: PackedVector3Array = ar[Mesh.ARRAY_VERTEX]
	var data: Array = fixture[id][lod]["windows"]
	ck(uv2.size()==js.vertices.size(),"actual indices not aligned")
	for rec: Dictionary in data:
		var rid: int=int(rec["id"])
		var state: int=states[rid]
		rooms+=1
		var lamp:=Vector3.ZERO
		var emit: Array[int]=[]
		var recv: Array[int]=[]
		for vi in uv2.size():
			var meta := uv2[vi]
			if roundi(meta.x*256.)-1!=rid:continue
			var extra := absf(absf(meta.y-.5)-.21875)<.001
			var rear := absf(absf(meta.y-.5)-.125)<.001
			if not extra and not rear:continue
			recv.append(vi)
			if extra and uv[vi].x>31.99 and uv[vi].x<32.01:
				lamp+=js.vertices[vi];emit.append(vi)
		ck(emit.size()>5 and recv.size()>emit.size()+8,"missing physical fixture or interior: "+key)
		if emit.is_empty():continue
		lamp/=emit.size()
		fixtures+=1
		var n: Vector3=(pose.basis*v(rec["normal_godot"])).normalized()
		var rim: Vector3=pose*v(rec["rim_probe"][0])
		var a: Vector3=pose*v(rec["aperture_corners"][0])
		var u: Vector3=((pose*v(rec["aperture_corners"][1]))-a).normalized()
		var edge: Vector3=a+u*(-.016)+Vector3.UP*(rim.y-a.y)
		var d0:=ray_hit(edge+n*.035,-n,ws,.06)
		if d0>=.059: # upper (uncut) wall strip, on same facade, for tight neighbours
			edge=(pose*v(rec["aperture_corners"][3]))+Vector3.UP*.010+u*.013
			d0=ray_hit(edge+n*.035,-n,ws,.06)
		var d1:=ray_hit(rim+n*.035,-n,js,.20)
		frame_rays+=2
		var actual:=d1-d0
		ck(absf(d0-.035)<.0025,"%s/%d facade-plane ray miss %.6f"%[key,rid,d0])
		ck(actual>=.08 and actual<=.12 and absf(actual-.10)<.003,"%s/%d actual rim -> frame %.6f"%[key,rid,actual])
		front_min=minf(front_min,actual);front_max=maxf(front_max,actual)
		# Frame and glass move together. Check actual view ray against pane and room's real opaque back.
		var pc0:=v(rec["pane_centers"][0])
		var scale_n: float = (pose.basis*v(rec["normal_godot"])).length()
		var pane:=pose*pc0+n*.10*(scale_n-1.)
		var gp:=ray_hit(pane+n*.045,-n,gs,.085)
		ck(absf(gp-.045)<.0025,"actual glass did not move with frame: "+key)
		var back: Vector3=pose*v(rec["back_corners"][0])
		var depth:=((pane+n*(.045-gp))-back).dot(n)
		ck(depth>.598,"shallow room: "+key)
		back_min=minf(back_min,depth)
		# One lamp stays physically inside each room, not at its glass or behind its back wall.
		ck((pane-lamp).dot(n)>.12 and (lamp-back).dot(n)>.025,"emitter not inside room: "+key)
		if state==0:dark+=1
		else:
			lit+=1;active[rec["room_type"]]=int(active.get(rec["room_type"],0))+1
			if lod=="near":near_far_sources.x+=1
			else:near_far_sources.y+=1
		var outer_rear: Array=entry["room_groups"][rid]
		for vi: int in recv:
			var f: Vector2=Vector2.ZERO if js.room_field.is_empty() else js.room_field[vi]
			if state==0:
				ck(f.is_zero_approx() and js.colors[vi].a>.94,"unselected room glows: "+key)
			else:
				var source_role:=vi in emit
				ck(f.y==float(state+(2 if source_role else 0)),"wrong lamp selector: "+key)
				var reconstructed: Vector3=js.vertices[vi]+Vector3(js.uvs[vi].x,js.uvs[vi].y,f.x)
				ck(reconstructed.distance_to(lamp)<.0002,"different lamp vectors on one room: "+key)
				if vi in outer_rear:ck(absf(float(js.colors[vi].a)-(.25 if state==1 else .75))<.005,"old back marker lost")
				else:ck(float(js.colors[vi].a)>.94,"unrelated alpha polluted")
		if state>0:
			var c0: Vector3=pose*v(rec["back_corners"][0]);var c1: Vector3=pose*v(rec["back_corners"][1]);var c3: Vector3=pose*v(rec["back_corners"][3])
			var low:=INF;var high:=0.
			for j in 17:
				for i in 23:
					var point:=c0+(c1-c0)*((i+.5)/23.)+(c3-c0)*((j+.5)/17.)
					var val:=field(point,n,lamp)
					low=minf(low,val);high=maxf(high,val);samples+=1
			var contrast:=high/low
			ck(contrast>3.,key+" apparently uniform room illumination")
			contrast_min=minf(contrast_min,contrast);contrast_max=maxf(contrast_max,contrast)
			lit_rows.append([serial,rid,rec["room_type"],state,low,high,contrast])

func run()->void:
	var kit:=V.new()
	ck(kit.prepare() and kit._window_kit_active,"kit failed to import")
	if not kit._ready:quit(1);return
	var fixture: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(V.WINDOW_ROOT+"window_contract.json"))
	var rng:=RandomNumberGenerator.new();rng.seed=9014
	var serial:=0;var houses:=0
	for row in 5:
		var x:=-7.0+row*3.
		while x<44.:
			var w:=rng.randf_range(6.,10.5);var d:=rng.randf_range(6.,7.6)
			var at:=Vector3(x+w*.5,1.2,49.+row*9.4+rng.randf_range(-.8,.8))
			if at.x+w*.5>46.:break
			if row>2 and rng.randf()<.34+.14*(row-3):
				x+=w*.8;continue
			var gable:=rng.randf()<.42
			var storeys:=1 if gable else rng.randi_range(2,3)
			if row>1:storeys=mini(storeys,2 if row==2 else 1+serial%2)
			var yaw:=PI+rng.randfn(0.,.03)
			if row>0:
				var id: String=V._variant(row,serial,gable,storeys);var lod:=V._lod(row)
				var t:=Transform3D(Basis(Vector3.UP,yaw),at)
				var nominal: Vector2=V.HOUSE_SIZE[id]
				var pose:=Transform3D(t.basis*Basis.from_scale(Vector3(w/nominal.x,1.,d/nominal.y)),at)
				kit._batches.clear() # isolate loaded indices for this true production add_house call
				ck(kit.add_house(t,Vector2(w,d),row,serial,gable,storeys),"add_house failed")
				check_house(kit,fixture,id,lod,serial,row,pose);houses+=1
			x+=w+rng.randf_range(1.2,3.4);serial+=1
	ck(houses==16 and rooms==101 and lit==31 and dark==70,"unexpected real hillside room map")
	ck(kit._lights_warm==18 and kit._lights_cool==13 and active.size()==3,"selection or style coverage changed")
	for style in 3:
		for far: bool in [false,true]:
			for state in 3:
				kit._batches.clear()
				ck(kit.add_window_insert_758(Transform3D(Basis(Vector3.UP,.27*style),Vector3.ZERO),Vector2(.94+style*.5,1.05),style,state,far),"insert assembly failed")
				ck(kit._batches.size()==2,"insert allocated excess batch")
				var j=kit._batches.joinery
				ck((j.room_field.size()==j.vertices.size())==(state!=0),"wrong per-insert room field")
				if state>0:
					var ee:=0
					for a: Vector2 in j.room_field:
						if a.y>2.5:ee+=1
					ck(ee>5,"missing standalone bulb")
	var material:=kit._material("joinery") as ShaderMaterial
	var glass:=kit._material("glass") as ShaderMaterial
	ck(material.shader.resource_path==V.WINDOW758_JOINERY and glass.shader.resource_path==V.WINDOW758_GLASS,"wrong actual material binding")
	ck(not material.shader.get_shader_uniform_list().is_empty() and not glass.shader.get_shader_uniform_list().is_empty(),"shader parser/program invalid")
	print("WINDOW758 true lots=",houses," total rooms=",rooms," physical fixtures=",fixtures," lit=",lit," dark=",dark," near/far lit=",near_far_sources," warm/cool=",kit._lights_warm,"/",kit._lights_cool)
	print("WINDOW758 front actual wall-hit to front-hit (m)=",front_min,"..",front_max," frame rays=",frame_rays," actual glass to opaque rear min (m)=",back_min," styles lit=",active)
	print("WINDOW758 sampled CPU shader falloff on exact batched backs: ",samples," samples; per-room max/min=",contrast_min,"..",contrast_max,". Not GPU timings/pixel values.")
	print("WINDOW758 checks=",checks," failures=",failures)
	quit(0 if failures==0 else 1)

