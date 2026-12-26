extends SceneTree
## Rio Negro geometry/collider/step/float contract independent of foliage,
## weather and the cached full-map bake. Headless never substitutes for RTX.
const Place=preload('res://maps/AmazonBlackwater.gd')
const Kit=preload('res://maps/photoreal/AmazonProps.gd')
var checks:=0
var errors:=0
var mesh_triangles:=0

func ck(x:bool,why:String)->void:
	checks+=1
	if not x:
		errors+=1
		printerr('FAILED: ',why)

func sig(xf:Transform3D,size:Vector3)->String:
	return str(xf)+'|'+str(size)

func expected(w)->Dictionary:
	var e:={}
	e[sig(Transform3D(Basis(),Vector3(0,.29,15)),Vector3(7.2,.12,9.2))]=true
	for x:float in [-3.3,3.3]:
		for z:float in [16.2,19.3]:
			e[sig(Transform3D(Basis(),Vector3(x,1.55,z)),Vector3(.16,2.4,.16))]=false
	for i in 8:
		var t:float=(i+.5)/8.
		var z:=lerpf(19.6,31.,t)
		var span:float=(33.-2.-15.-4.6)/8
		var low:=lerpf(.35,2.7,smoothstep(.15,1.,i/8.))
		var high:=lerpf(.35,2.7,smoothstep(.15,1.,(i+1)/8.))
		var xf:=Transform3D(Basis(Vector3.RIGHT,-atan2(high-low,span)),Vector3(0,(low+high)*.5-.05,z))
		e[sig(xf,Vector3(1.4,.1,Vector2(span,high-low).length()+.02))]=true
	var g:float=w.height(0,33.)
	for x:float in [-4.,-1.4,1.4,4.]:
		for z:float in [31.,34.5,38.]:
			e[sig(Transform3D(Basis(),Vector3(x,(g+2.7)*.5-.4,z)),Vector3(.28,2.7-g+1.,.28))]=false
	e[sig(Transform3D(Basis(),Vector3(0,2.63,34.6)),Vector3(9.2,.14,7.6))]=true
	e[sig(Transform3D(Basis(),Vector3(0,4.,36.2)),Vector3(8.,2.6,4.2))]=false
	for x:float in [-2.8,2.8]:
		e[sig(Transform3D(Basis(),Vector3(x,3.2,30.9)),Vector3(3.4,1,.12))]=false
	return e

func setup_world(scanned:bool):
	var w:=Place.new()
	w.place_id='amazon_blackwater'
	w.scanned=scanned
	w.enable_private_construction_rng()
	w._seed_construction(6015)
	w.noise.seed=811
	w.noise.frequency=.05
	w._learn_look()
	w.Props.bind_place(w,w.PAINTS)
	w.add_child(w.sun)
	w.add_child(w.reflection)
	w.reflection.add_child(w.mirror)
	return w

func bounds(w,node:Node3D)->AABB:
	var b:=AABB()
	var first:=true
	for mi:MeshInstance3D in node.find_children('*','MeshInstance3D',true,false):
		var a:AABB=w.within(mi,w)*mi.get_aabb()
		b=a if first else b.merge(a)
		first=false
	return b

func check_world(tier:bool)->void:
	var w=setup_world(tier)
	var k:=Kit.new()
	k.dock(w)
	k.palafita(w)
	k.riverboat(w)
	var known:=expected(w)
	var cnt:=0
	var wood:=0
	for col:CollisionShape3D in w.find_children('*','CollisionShape3D',true,false):
		var b:=col.get_parent() as StaticBody3D
		if b!=null and b.name=='Negro_BankStepsSlope':
			ck(b.get_meta(&'footstep_surface',&'')==&'wood','the steps to the sand sound of wood')
			continue
		var s:=col.shape as BoxShape3D
		ck(s!=null and b!=null and b.collision_layer==1 and b.collision_mask==1,'unchanged static box/layer/mask')
		if not (s and b):continue
		var key:=sig(w.within(col,w),s.size)
		var exists:=known.has(key)
		ck(exists,'authored shape preserved: '+key)
		if exists:
			var tagged:bool=b.get_meta(&'footstep_surface',&'')==&'wood'
			ck(tagged==known[key],'wood only on the 10 actual tread bodies')
			wood+=int(tagged)
			known.erase(key)
		cnt+=1
	ck(cnt==29 and wood==10 and known.is_empty(),'29 physical shapes; 10 wooden tops')
	for id:String in ['metal_jerrycan','plastic_crate_01','wooden_bucket_01','folding_wooden_stool','plastic_monobloc_chair_01','pot_enamel_01']:
		var n:=w.get_node('Negro_'+id) as Node3D
		var bb:=bounds(w,n)
		var deck:float=.35 if id not in ['plastic_monobloc_chair_01','pot_enamel_01'] else 2.7
		ck(absf(bb.position.y-deck)<.001,id+' actual AABB sole on elevated deck')
		ck(bb.size.y>.05 and bb.size.y<1., id+' retains original fitted scale')
	var pile_count:=0
	for pile:MeshInstance3D in w.find_children('Negro_BedPile_*','MeshInstance3D',true,false):
		var bb:=pile.transform*pile.get_aabb()
		ck(absf(bb.end.y-float(pile.get_meta('bearing_y')))<.002,'post bearing actually reaches its beam')
		var above:=0.
		for i in 8:
			var a:=TAU*i/8
			var x:=bb.get_center().x+cos(a)*.115
			var z:=bb.get_center().z+sin(a)*.115
			above=maxf(above,bb.position.y-maxf(w.height(x,z),w.drawn_height(x,z))+.08)
		ck(above<.01,'no floating stumps under deck, ramp or house')
		pile_count+=1
	ck(pile_count==22,'12 house + 8 ramp footings + 2 guide piles')
	var f:Array=w._floating
	ck(f.size()==2,'exact 2 moored boats')
	ck(f[0].pos.is_equal_approx(Vector3(5.4,0,15)) and absf(f[0].rot.y-.05)<.00001 and absf(f[0].k-.5)<.00001,'5.2m canoe fixed origin/yaw/buoy scale')
	ck(f[1].pos.is_equal_approx(Vector3(-46,0,4)) and absf(f[1].rot.y-(PI*.5+.06))<.00001 and absf(f[1].k-.12)<.00001,'22m recreio fixed origin/yaw/buoy scale')
	var craft:Node3D=f[0].node
	var ferry:Node3D=f[1].node
	var eng:=ferry.find_children('*','AudioStreamPlayer3D',true,false)
	ck(eng.size()==1 and eng[0].position==Vector3.ZERO and eng[0].stream.resource_path.ends_with('/engine.ogg') and not eng[0].playing,'motor remains with correct moored root and initially muted')
	var tint:=ferry.find_children('*','Label3D',true,false)
	ck(tint.size()==1 and tint[0].text=='N/M BOTO ROSA','existing fictional name only')
	var arr:=w.get_node('Negro_CanoePainter')
	ck(arr.multimesh.instance_count==arr.PARTS,'painter wires, not a diagonal flat ribbon')
	# MultiMesh.get_instance_transform is unavailable under RenderingServer dummy;
	# use endpoint stored by the real update, including an exaggerated roll.
	ck(arr.last_eye.is_equal_approx(craft.transform*Vector3(0,.245,2.44)),'painter joins original boat eye')
	craft.rotation.x+=.09; craft.position.y+=.14
	arr._sync()
	ck(arr.last_eye.is_equal_approx(craft.transform*Vector3(0,.245,2.44)),'painter follows heave/pitch without moving wood collider')
	ck(w.cast_blocked(Vector3(5.4,0,15)) and w.cast_blocked(Vector3(-46,0,4)) and not w.cast_blocked(Vector3(0,0,3.3)),'boats block, open cast lane stays open')
	if tier:check_materials(k)
	w.Props.release()
	w.free()

func worktop(m:ArrayMesh,xz:Vector2)->float:
	# Ray down to real imported surfaces. A flat decal would give equal
	# height for the bore, the flange and the pliers' hinge.
	var y:=-INF
	var origin:=Vector3(xz.x,.079,xz.y)
	for j in m.get_surface_count():
		var a:=m.surface_get_arrays(j)
		var v:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
		var idx:PackedInt32Array=a[Mesh.ARRAY_INDEX]
		for i in range(0,idx.size(),3):
			var v0:=v[idx[i]];var v1:=v[idx[i+1]];var v2:=v[idx[i+2]]
			if xz.x<minf(v0.x,minf(v1.x,v2.x)) or xz.x>maxf(v0.x,maxf(v1.x,v2.x)):continue
			if xz.y<minf(v0.z,minf(v1.z,v2.z)) or xz.y>maxf(v0.z,maxf(v1.z,v2.z)):continue
			var point:Variant=Geometry3D.ray_intersects_triangle(origin,Vector3.DOWN,v0,v1,v2)
			if point!=null:y=maxf(y,(point as Vector3).y)
	return y

func check_materials(k:RefCounted)->void:
	for name:String in ['landing','palafita','ramp_tread','piling','canoa','recreio','rope_link']:
		var m:ArrayMesh=k.mesh(name)
		var ny:=0
		var bad_faces:=0;var degenerate:=0;var count:=0
		ck(m!=null and m.get_surface_count()>0,'imported mesh '+name)
		for j in m.get_surface_count():
			var data:=m.surface_get_arrays(j)
			var coords:PackedVector3Array=data[Mesh.ARRAY_VERTEX]
			var normals:PackedVector3Array=data[Mesh.ARRAY_NORMAL]
			var uv:PackedVector2Array=data[Mesh.ARRAY_TEX_UV]
			var idx:PackedInt32Array=data[Mesh.ARRAY_INDEX]
			var mat:=m.surface_get_material(j) as ShaderMaterial
			ck(mat!=null and normals.size()==coords.size() and uv.size()==coords.size(),'UV+normal and non-placeholder material, '+name)
			if mat.shader==k.FINISH:
				for key:String in ['albedo_scan','normal_scan','arm_scan']:
					var tex:Texture2D=mat.get_shader_parameter(key)
					ck(tex!=null and tex.get_width()>=1024,'real packed PBR '+name+'/'+key)
			for i in range(0,idx.size(),3):
				var a:=idx[i];var b:=idx[i+1];var c:=idx[i+2]
				var nn:=(coords[c]-coords[a]).cross(coords[b]-coords[a]) # Godot clockwise
				var nnlen:=nn.length()
				if nnlen<.00000000004:degenerate+=1
				elif nn.dot(normals[a]+normals[b]+normals[c])<-.006*nnlen:bad_faces+=1
				count+=1
				if nn.y>0.:ny+=1
		ck(degenerate==0 and bad_faces==0,name+' imported base winding; collapsed='+str(degenerate)+' opposingNormals='+str(bad_faces))
		ck(ny>0 and count>100,name+' three-dimensional geometry')
		mesh_triangles+=count
	var raft:ArrayMesh=k.mesh('landing')
	var hole:=worktop(raft,Vector2(.851,-1.921))
	var flange:=worktop(raft,Vector2(.906,-1.921))
	var shank:=worktop(raft,Vector2(1.00,-1.922))
	ck(hole>.017 and hole<.030,'work plank visible down real centre bore of leader spool')
	ck(flange-hole>.016 and flange<.055,'leader spool has protruding cheeks on the wharf')
	ck(shank>.035 and shank<.048,'real leader pliers pinned above the plank; no UI/rule')
	var c:Mesh=k.mesh('canoa')
	var b:Mesh=k.mesh('recreio')
	ck(c.get_aabb().size.z>5.17 and c.get_aabb().size.z<5.23 and c.get_aabb().size.x<.77,'canoe stays within casting envelope')
	ck(b.get_aabb().size.z>21.8 and b.get_aabb().size.z<22.1 and b.get_aabb().size.x<5.8,'recreio stays within casting envelope')
	ck(k.PANE.code.contains('hint_screen_texture') and k.PANE.code.contains('cull_back') and k.PANE.code.contains('ALPHA'),'refractive wheelhouse window')
	for sh:Shader in [k.FINISH,k.PALM,k.WEAVE]:
		ck(sh.code.contains('CAMERA_VISIBLE_LAYERS') and sh.code.contains('discard') and sh.code.contains('cull_back'),'submerged geometry filtered only for mirror pass; cull remains on')

func _initialize()->void:
	check_world(false)
	check_world(true)
	print('AMAZON_PROPS_TRIAL ',checks,' checks, ',errors,' failed; imported triangles=',mesh_triangles)
	quit(1 if errors else 0)
