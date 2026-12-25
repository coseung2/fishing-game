extends SceneTree
## Reproduce original source construction RNG, no changes to map source.
## Triangle sectional geometry at exposed bed/water and 1.3m above, not pixels.
const R=preload("res://maps/photoreal/CypressRootShapes.gd")
const DIR="res://assets/photoreal/cypress/trees/"
const SPAN=4294967296.0
var noise:=FastNoiseLite.new()
var rng:=RandomNumberGenerator.new()
var fl:=PackedFloat32Array([0.0])
func _rf()->float:
	fl[0]=float(rng.randi())/SPAN
	return fl[0]
func _range(low:float,high:float)->float:
	var selector:=rng.randi()
	var value:=0.0
	if selector!=0:
		var scale:=1.0/(SPAN*SPAN)
		while (selector & 0x80000000)==0:
			selector <<= 1
			scale*=.5
		value=(float(rng.randi()|0x80000000)*SPAN+float(rng.randi()|1))*scale
	return value*(high-low)+low
func radius_at(a:float)->float:
	return 58.0+9.0*sin(a*3.0+.6)+5.0*sin(a*7.0+2.1)
func height(x:float,z:float)->float:
	var v:=Vector2(x,z+24.0)
	var s:=v.length()-radius_at(v.angle())
	if s<0:return -(.28+minf(-s,22)*.1)+noise.get_noise_2d(x*.4,z*.4)*.18
	var h:=minf(s,6)*.07+maxf(0,s-6)*.12+maxf(0,s-30)*.25
	h+=.52*exp(-pow((x-11.0)/1.9,2.0)-pow((z-37.6)/1.3,2.0))
	return h+smoothstep(2,10,s)*noise.get_noise_2d(x*.7,z*.7)*.5
func drawn(x:float,z:float)->float:
	var x0:=floorf(x);var z0:=floorf(z)
	var u:=x-x0;var w:=z-z0
	var h00:=height(x0,z0);var h11:=height(x0+1,z0+1)
	if u>=w:
		var h10:=height(x0+1,z0)
		return h00+u*(h10-h00)+w*(h11-h10)
	var h01:=height(x0,z0+1)
	return h00+w*(h01-h00)+u*(h11-h01)
func fixture()->Dictionary:
	rng.seed=1849
	noise.seed=4417;noise.frequency=.05
	# Original scanned build pylon loop consumes 15x2 range draws, no paint
	# warm draws in scanned route and ground/other scenery are deterministic.
	for i in 30:_range(-.03,.03)
	for i in 3:_range(1.0,1.4)
	var poses:=[];var knees:=0
	for i in 2600:
		if poses.size()>=110:break
		var p:Vector3
		if i%3==0:p=Vector3(_range(-30,30),0,_range(-60,-12))
		else:
			var a:=_rf()*TAU
			var r:=radius_at(a)+_range(-22,6)
			p=Vector3(cos(a)*r,0,-24+sin(a)*r)
		if Vector2(p.x,p.z-15).length()<14 or Vector2(p.x-11,p.z-43).length()<9:continue
		if absf(p.x)<6 and p.z<0 and p.z>-36:continue
		if absf(p.x)<11.0 and p.z<2.0 and p.z>-26.0:continue
		var clear:=true
		for entry in poses:
			if Vector2(p.x-entry.p.x,p.z-entry.p.z).length()<4.5:clear=false;break
		if not clear:continue
		var s:=_range(.75,1.25)
		var y:=minf(height(p.x,p.z),.3)
		_range(.9,1.2)
		var yaw:=_rf()*TAU
		poses.append({"p":p,"s":s,"y":y-.03,"yaw":yaw,"kind":posmod(floori(p.x*3.31)+floori(p.z*5.27),2),"bed":drawn(p.x,p.z)})
		for tier in 3:
			_range(4,6);_rf();_range(-1,1);_range(-1,1)
		for m in rng.randi_range(8,13):
			_rf();_range(.6,3.4);_range(1.1,2.0);_range(2.4,4.6);_range(2,6)
		for k in rng.randi_range(3,7):
			var ang:=_rf()*TAU
			var rr:=_range(1.4,3.4)*s
			var kp:=Vector3(p.x+cos(ang)*rr,0,p.z+sin(ang)*rr)
			_rf();_range(.5,1.4)
			var h:=drawn(kp.x,kp.z)-.1
			if h<-.87 or h>.22:continue
			if absf(kp.x)<6 and kp.z>-36 and kp.z<7:continue
			knees+=1
	return {"poses":poses,"knees":knees}

func _root(parent:PackedInt32Array,i:int)->int:
	while parent[i]!=i:i=parent[i]
	return i
func triangles(m:ArrayMesh)->Array:
	var a:=m.surface_get_arrays(0)
	var v:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
	var idx:PackedInt32Array=a[Mesh.ARRAY_INDEX]
	# Only the closed bole shell, not nearby low bough cross-sections.
	var parents:=PackedInt32Array()
	parents.resize(v.size())
	var at:Dictionary={}
	var bottom:=0
	for i in v.size():
		parents[i]=i
		if v[i].y<v[bottom].y:bottom=i
		var key:=Vector3i(roundi(v[i].x*1000000),roundi(v[i].y*1000000),roundi(v[i].z*1000000))
		if at.has(key):parents[i]=at[key]
		else:at[key]=i
	for i in range(0,idx.size(),3):
		var r:=_root(parents,idx[i])
		for j in [1,2]:
			var q:=_root(parents,idx[i+j])
			if q!=r:parents[q]=r
	var base:=_root(parents,bottom)
	var out:=[]
	for i in range(0,idx.size(),3):
		if _root(parents,idx[i])!=base:continue
		var p:=v[idx[i]];var q:=v[idx[i+1]];var r:=v[idx[i+2]]
		if minf(p.y,minf(q.y,r.y))>7.5:continue
		out.append([p,q,r])
	return out

func section(tris:Array,y:float,scale:float)->Dictionary:
	var samples:=PackedVector2Array()
	for f in tris:
		for i in 3:
			var a:Vector3=f[i];var b:Vector3=f[(i+1)%3]
			if (a.y<y)==(b.y<y):continue
			var p:=a.lerp(b,(y-a.y)/(b.y-a.y))
			samples.append(Vector2(p.x,p.z))
	if samples.size()<3:return {}
	var center:=Vector2.ZERO
	for p in samples:center+=p/samples.size()
	var minimum:=INF;var maximum:=0.0;var diam:=0.0
	for i in samples.size():
		var r:=samples[i].distance_to(center)
		minimum=minf(minimum,r);maximum=maxf(maximum,r)
		for j in range(i+1,samples.size()):diam=maxf(diam,samples[i].distance_to(samples[j]))
	return {"diameter":diam*scale,"amp":(maximum-minimum)*scale}

func summary(values:Array)->Dictionary:
	values.sort()
	return {"min":values[0],"median":values[values.size()/2],"max":values[-1]}

func _initialize()->void:call_deferred("go")
func go()->void:
	var f:=fixture()
	var poses:Array=f.poses
	var old:=[];var new:=[]
	for id in ["bald_fluted","bald_fork"]:
		var doc:=GLTFDocument.new();var state:=GLTFState.new()
		if doc.append_from_file(DIR+id+".glb",state)!=OK:quit(2);return
		var scene:=doc.generate_scene(state)
		var m:ArrayMesh=(scene.find_child("l0",true,false) as MeshInstance3D).mesh
		old.append(triangles(m));new.append(triangles(R.tree(m,id)))
		scene.free()
	var rows:=[];var bed_old:=[];var bed_new:=[];var ext_old:=[];var ext_new:=[];var amp_old:=[];var amp_new:=[];var breast:=[];var ratio:=[];var depths:=[];var deep_gain:=[];var shallow_gain:=[];var bad:=0
	for entry in poses:
		var scale:float=entry.s
		var kind:int=entry.kind
		var anchor:float=entry.y
		var base_y:float=maxf(entry.bed,0.0)
		var exposed:float=(base_y-anchor)/scale
		var bur:float=(entry.bed-anchor)/scale
		var before:=section(old[kind],exposed,scale*1.08)
		var after:=section(new[kind],exposed,scale*1.08)
		var high:=section(new[kind],exposed+1.3/scale,scale*1.08)
		var b0:=section(old[kind],bur,scale*1.08)
		var b1:=section(new[kind],bur,scale*1.08)
		if before.is_empty() or after.is_empty() or high.is_empty() or b0.is_empty() or b1.is_empty():bad+=1;continue
		var depth:float=maxf(0.,-entry.bed)
		depths.append(depth)
		bed_old.append(b0.diameter);bed_new.append(b1.diameter)
		ext_old.append(before.diameter);ext_new.append(after.diameter);amp_old.append(before.amp);amp_new.append(after.amp)
		breast.append(high.diameter);ratio.append(after.diameter/high.diameter)
		if depth>.9:deep_gain.append(after.diameter/before.diameter)
		else:shallow_gain.append(after.diameter/before.diameter)
		rows.append({"x":entry.p.x,"z":entry.p.z,"scale":scale,"bed":entry.bed,"base_world_y":base_y,"local_exposed":exposed,"old_exposed":before,"new_exposed":after,"new_at_plus_1_3m":high,"new_ground":b1,"old_ground":b0})
	var report:Dictionary={"pose_count":poses.size(),"knee_count":f.knees,"valid_sections":rows.size(),"missing_sections":bad,"depth":summary(depths),"old_bed_diameter":summary(bed_old),"new_bed_diameter":summary(bed_new),"old_exposed_diameter":summary(ext_old),"new_exposed_diameter":summary(ext_new),"old_exposed_flute_amp":summary(amp_old),"new_exposed_flute_amp":summary(amp_new),"new_breast_diameter":summary(breast),"new_exposed_to_breast_ratio":summary(ratio),"deep_water_exposed_gain_ratio":summary(deep_gain),"shallow_water_exposed_gain_ratio":summary(shallow_gain),"rows":rows}
	print("ROOT_EXPOSURE_REPORT "+JSON.stringify(report))
	quit(1 if bad>0 or poses.size()!=110 or f.knees!=138 or float(report.new_exposed_to_breast_ratio.min)<=1.0 else 0)
