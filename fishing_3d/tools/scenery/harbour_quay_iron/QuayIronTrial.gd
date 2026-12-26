extends SceneTree
## Isolated asset/mount checks. Does not simulate Windows Forward+ or gameplay.
## Supply --with-hook after ++ to also test the optional HarbourVillage.finish() hunk.
const DIR := "res://assets/photoreal/harbour_quay_iron/"
const ORDER := ["WestAccess","OvalWest","PinWest","OvalEast","PinEast"]
const MODELS := ["quay_ladder","oval_eye","pin_d","oval_eye","pin_d"]
const ORIGINS := [Vector3(3.14,1.30,33.98077),Vector3(7.84,.80,33.977141),Vector3(14.70,.85,33.962412),Vector3(26.00,.77,33.960999),Vector3(33.03,.83,33.988611)]
var passed := 0
var failures: Array[String] = []
var noise := FastNoiseLite.new()
var checked_meshes := {}
var envelope := {}
var layout := {}
var geo := {}
var minimum := {"tire_x_gap_m":999., "kerb_gap_x_m":999., "cast_end_gap_x_m":999., "rope_clear_lower_bound_m":999., "ladder_to_bed_m":999., "mount_embed_m":999., "mount_face_outside_m":999.}

func check(test:bool,detail:String)->void:
	if test: passed+=1
	else:
		failures.append(detail)
		if failures.size()<10: push_error(detail)

func scan_casts()->Array:
	# af2d0042 EstuaryBreakwater._quay_scan and Harbour.cast, rounded seed 31.
	# Width 1.30, top nominal y=1.20; our plates sit away from the .05 edge bevel.
	var rng := RandomNumberGenerator.new()
	rng.seed=31
	var z := -2.4
	var blocks: Array=[]
	while z<42.35:
		var l:=minf(6.*rng.randf_range(.98,1.02),42.4-z)
		if 42.4-z-l<1.8: l=42.4-z
		var yaw:=rng.randfn(0.,.0016);var roll:=rng.randfn(0.,.0022)
		var dx:=rng.randfn(0.,.008);var dy:=rng.randfn(0.,.006)
		var rot:=Basis(Vector3.UP,clampf(yaw,-.0005,.0005))*Basis(Vector3.BACK,roll)
		var tf:=Transform3D(Basis(Vector3.UP,PI*.5),Vector3(0,0,34.62))*Transform3D(rot,Vector3(dx,-2.4+dy,z+l*.5))
		blocks.append([z,z+l,tf*Vector3(.65,0.,0.),tf.basis*Vector3.RIGHT])
		z+=l
	return blocks

func bed_vertex(x:float,z:float)->float:
	return 1.2 if z>=34. else -(.35+(34.-z)*.16+noise.get_noise_2d(x*.3,z*.3)*.3)
func drawn_bed(x:float,z:float)->float:
	# MapBase.drawn_height()/ground(230,1.3...), same ground diagonal.
	var h:=149.5;var step:=1.3
	var fx:=(x+h)/step;var fz:=(z+h)/step
	var u:=fx-floorf(fx);var w:=fz-floorf(fz)
	var x0:=floorf(fx)*step-h;var z0:=floorf(fz)*step-h
	var a:=bed_vertex(x0,z0);var d:=bed_vertex(x0+step,z0+step)
	if u>=w:
		var b:=bed_vertex(x0+step,z0);return a+u*(b-a)+w*(d-b)
	var c:=bed_vertex(x0,z0+step);return a+w*(c-a)+u*(d-c)

func mesh_checks(mi:MeshInstance3D,key:String)->void:
	if checked_meshes.has(key): return
	checked_meshes[key]=true
	var mesh:=mi.mesh as ArrayMesh
	check(mesh!=null,key+": not ArrayMesh")
	if mesh==null:return
	check(mesh.get_surface_count()==1,key+": surfaces")
	var mat:=mesh.surface_get_material(0) as BaseMaterial3D
	check(mat!=null,key+": missing material")
	if mat!=null:
		check(mat.albedo_texture!=null,key+": missing base")
		check(mat.normal_enabled and mat.normal_texture!=null,key+": missing normal")
		check(mat.ao_enabled and mat.ao_texture!=null,key+": missing AO")
		if mat is StandardMaterial3D:
			var sm:=mat as StandardMaterial3D
			check(sm.metallic_texture!=null and sm.roughness_texture!=null,key+": missing M/R")
	var arr:=mesh.surface_get_arrays(0)
	var p:PackedVector3Array=arr[Mesh.ARRAY_VERTEX];var n:PackedVector3Array=arr[Mesh.ARRAY_NORMAL]
	var uv:PackedVector2Array=arr[Mesh.ARRAY_TEX_UV];var ix:PackedInt32Array=arr[Mesh.ARRAY_INDEX]
	check(p.size()==n.size() and p.size()==uv.size() and p.size()>0,key+": array sizes")
	check(ix.size()%3==0 and ix.size()>0,key+": invalid triangles")
	var bad_v:=0;var bad_i:=0;var bad_t:=0;var bad_w:=0
	for j in p.size():
		if not p[j].is_finite() or not n[j].is_finite() or absf(n[j].length()-1.)>.02 or not uv[j].is_finite() or uv[j].x<0. or uv[j].x>1. or uv[j].y<0. or uv[j].y>1.:bad_v+=1
	for k in range(0,ix.size(),3):
		var a:=ix[k];var b:=ix[k+1];var c:=ix[k+2]
		if mini(a,mini(b,c))<0 or maxi(a,maxi(b,c))>=p.size():bad_i+=1;continue
		var cr:=(p[c]-p[a]).cross(p[b]-p[a])
		if cr.length_squared()<1e-22:bad_t+=1;continue
		if cr.dot(n[a]+n[b]+n[c]) < -1e-10:bad_w+=1
	check(bad_v==0,key+": invalid vertices "+str(bad_v));check(bad_i==0,key+": indices "+str(bad_i))
	check(bad_t==0,key+": zero triangles "+str(bad_t));check(bad_w==0,key+": reversed "+str(bad_w))
	envelope[key]=mesh.get_aabb()
	geo[key]={"triangles":ix.size()/3,"vertices_tested":p.size(),"surfaces":mesh.get_surface_count(),"normal_range":mat.normal_scale if mat else 0}

func placement(i:int,anchor:Node3D,mi:MeshInstance3D,blocks:Array)->void:
	var aabb:AABB=anchor.transform*mi.mesh.get_aabb();var bad_seats:=0
	for t in 15:
		var xx:=4.2+t*2.35+.3*sin(t*2.)
		var dx:=maxf(aabb.position.x-xx,xx-aabb.end.x)-.314
		check(dx>.02,ORDER[i]+": tyre overlap");minimum.tire_x_gap_m=minf(minimum.tire_x_gap_m,dx)
	# True nonlinear 13-point rope centerline. Distance to an inflated enclosing AABB,
	# sampled at <=0.008m chord step; subtract both a sample spacing allowance and rope radius.
	for row:Array in [[5.2,6.0],[13.,13.],[16.6,13.1],[24.4,27.],[27.8,27.1],[35.6,34.]]:
		var a:=Vector3(row[0],1.05,32.30);var b:=Vector3(row[1],1.66,34.90)
		for k in 12:
			var t0:=k/12.;var t1:=(k+1)/12.
			var p0:=a.lerp(b,t0)-Vector3.UP*.14*4.*t0*(1.-t0)
			var p1:=a.lerp(b,t1)-Vector3.UP*.14*4.*t1*(1.-t1)
			var n:=ceili(p0.distance_to(p1)/.008)
			for j in n+1:
				var p:=p0.lerp(p1,j/float(n))
				var gap:=p.distance_to(p.clamp(aabb.position,aabb.end))-.016-.0041
				minimum.rope_clear_lower_bound_m=minf(float(minimum.rope_clear_lower_bound_m),gap)
	# Flat slab-face seating: backing penetrates concrete, front lip is outside, including lower brackets.
	var embed:float=999.;var clear:float=999.;var side:float=999.
	for b:Array in blocks:
		if anchor.position.x<=b[0] or anchor.position.x>=b[1]:continue
		side=minf(aabb.position.x-float(b[0]),float(b[1])-aabb.end.x)
		var pq:Vector3=b[2];var normal:Vector3=b[3]
		var samples:Array=[]
		if i==0:
			for x:float in [-.246,.246]:
				for yy:float in [-.39,-1.19]: samples.append([x,yy,.104,.145,-.023,.012])
		else:samples=[[0.,0.,.225 if i in [1,3] else .350,.253 if i in [1,3] else .197,-.021,.015 if i in [1,3] else .016]]
		for q:Array in samples:
			for h in 5:
				for j in 5:
					var x:=float(q[0])+float(q[2])*(h/4.-.5);var y:=float(q[1])+float(q[3])*(j/4.-.5)
					var bot:=anchor.transform*Vector3(x,y,q[4]);var front:=anchor.transform*Vector3(x,y,q[5])
					embed=minf(embed,-(bot-pq).dot(normal));clear=minf(clear,(front-pq).dot(normal))
					if (bot-pq).dot(normal)>=-.008 or (front-pq).dot(normal)<=.005:bad_seats+=1
	check(bad_seats==0 and embed<.04,ORDER[i]+": mount not bedded")
	check(side>.055,ORDER[i]+": over block joint")
	minimum.mount_embed_m=minf(minimum.mount_embed_m,embed);minimum.mount_face_outside_m=minf(minimum.mount_face_outside_m,clear)
	minimum.cast_end_gap_x_m=minf(minimum.cast_end_gap_x_m,side)
	if i==0:
		# Left of the first yellow/black kerb, right of west ramp. Include 12 mm for first kerb yaw.
		var kerb_gap:float=(4.10-1.22*.5-.012)-aabb.end.x;minimum.kerb_gap_x_m=kerb_gap
		check(kerb_gap>.012,"ladder clips first kerb")
		check(aabb.position.x-2.7>.10,"ladder clips west ramp")
		var ar:=mi.mesh.surface_get_arrays(0)
		for pp:Vector3 in ar[Mesh.ARRAY_VERTEX]:
			var p:Vector3=anchor.transform*pp
			if pp.y < -1.5 and pp.z>.19:
				minimum.ladder_to_bed_m=minf(minimum.ladder_to_bed_m,p.y-drawn_bed(p.x,p.z))
		check(minimum.ladder_to_bed_m>.005,"ladder feet intersect drawn bed")
		check(aabb.end.y>1.96 and aabb.position.y<-.2,"ladder vertical reach")
	layout[ORDER[i]]={"xyz":[anchor.position.x,anchor.position.y,anchor.position.z],"block_joint_x_gap_m":side,"embedded_min_m":embed,"exposed_min_m":clear}

func _initialize()->void:
	noise.seed=9003;noise.frequency=.05
	var scene:=load(DIR+"QuayIronFitments.tscn") as PackedScene
	check(scene!=null,"missing kit");if scene==null:quit(1);return
	var kit:=scene.instantiate() as Node3D
	check(kit.get_child_count()==5,"5 anchored assets")
	check(kit.find_children("*","CollisionObject3D",true,false).is_empty(),"collision introduced")
	check(kit.find_children("*","Light3D",true,false).is_empty(),"light introduced")
	var blocks:=scan_casts()
	for i in ORDER.size():
		var anchor:=kit.get_node_or_null(NodePath(ORDER[i])) as Node3D
		check(anchor!=null and anchor.get_child_count()==3,"missing anchor "+ORDER[i])
		check(anchor.position.distance_to(ORIGINS[i])<.00005,"pose changed")
		check((anchor.basis*Vector3.BACK).dot(Vector3.FORWARD)>.99999,"mount faces water")
		var ne:=AABB();var prev:=1000000;var previous_end:=0.
		for li in 3:
			var lid:String=["Near","Mid","Far"][li];var id:String=MODELS[i]+"_"+lid.to_lower()
			var mi:=anchor.get_node(NodePath(lid+"/Hardware")) as MeshInstance3D
			check(mi!=null,id+" missing actual mesh child")
			check(mi.visibility_range_end>mi.visibility_range_begin and is_equal_approx(mi.visibility_range_begin,previous_end),id+" LOD hole")
			previous_end=mi.visibility_range_end
			mesh_checks(mi,id)
			var tri:int=geo[id].triangles;check(tri<prev,id+" nondecreasing tris");prev=tri
			var box:AABB=envelope[id]
			if li==0:
				ne=box;placement(i,anchor,mi,blocks)
			else:
				check(ne.position.distance_to(box.position)<.012 and ne.end.distance_to(box.end)<.012,id+" LOD drift")
		# Exactly one LOD over 20cm bins up to the cull distance; none beyond it.
		for j in 326:
			var dist:=float(j)*.2+.031;var nshow:=0
			for li in 3:
				var g:MeshInstance3D=anchor.get_child(li).get_child(0)
				if dist>=g.visibility_range_begin and dist<g.visibility_range_end:nshow+=1
			check(nshow==(1 if dist<previous_end else 0),ORDER[i]+" LOD overlap")
	check(minimum.rope_clear_lower_bound_m>.06,"overlaps baseline rope envelope")
	if "--with-hook" in OS.get_cmdline_user_args():
		var vg:=load("res://maps/photoreal/harbour/HarbourVillage.gd") as Script
		var plain:=Node3D.new()
		var av=vg.new();av._ready=true;var plain_stats:Dictionary=av.finish(plain)
		check(not plain.has_node("QuayIronFitments"),"kit attached without apron")
		var with_apron:=Node3D.new();var apr:=MeshInstance3D.new();apr.name="SolbaramQuayApron";with_apron.add_child(apr)
		var pose:=apr.transform;var v2=vg.new();v2._ready=true;var after:Dictionary=v2.finish(with_apron)
		check(plain_stats==after,"village stats changed");check(with_apron.get_child_count()==2 and with_apron.get_child(0)==apr,"old node moved or replaced")
		check(apr.transform==pose,"old transform changed");check(with_apron.has_node("QuayIronFitments"),"optional finish hunk missing")
		v2.finish(with_apron);check(with_apron.get_child_count()==2,"duplicate attached")
		with_apron.free();plain.free()
	kit.free()
	print("QUAY_IRON_QA ",JSON.stringify({"passed":passed,"failed":failures.size(),"errors":failures.slice(0,15),"assets":geo,"minimum":minimum,"mounts":layout}))
	quit(1 if failures else 0)
