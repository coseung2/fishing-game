extends SceneTree
## Contract, mesh/finish and contact, not an RTX replay or optical sign-off.
const Kit := preload('res://maps/photoreal/CypressProps.gd')
const Bayou := preload('res://maps/CypressBayou.gd')
# Dimensions in metres from the authored geometry, before Godot import (3 mm tolerance).
const DIM := {'catwalk':Vector3(2.440,1.301,30.039),'pile':Vector3(.283,3.2,.282),
	'landing':Vector3(9.011,3.254,9.019),'boathouse':Vector3(9.612,4.497,5.83),
	'bait_shop':Vector3(8.240,5.867,9.160),'jon':Vector3(1.562,1.034,4.658),
	'painter_link':Vector3(.030,1.,.030)}
const TRIS := {'catwalk':19328,'pile':240,'landing':10752,'boathouse':19324,
	'bait_shop':42562,'jon':5282,'painter_link':216}
var errors: Array[String] = []
var count:=0

func ck(ok: bool, note: String) -> void:
	count+=1
	if not ok: errors.append(note)

func _initialize() -> void:
	call_deferred('run')

func check_geometry(kit) -> void:
	var triangles:=0
	for kind:String in DIM:
		var m:ArrayMesh=kit.mesh(kind)
		var before:ArrayMesh=load(kit.DIR+kind+'.obj')
		ck(m!=before and kit.mesh(kind)==m and m.shadow_mesh!=null,kind+' cached per-kit copy, with shadow mesh')
		ck((m.get_aabb().size-Vector3(DIM[kind])).length()<.004,kind+' metre-scale import '+str(m.get_aabb()))
		var tris:=0
		for s in m.get_surface_count():
			var mat:=m.surface_get_material(s) as ShaderMaterial
			ck(mat!=null and before.surface_get_material(s)!=mat,kind+' non-mutating slot '+str(s))
			if mat==null: continue
			if mat.shader==kit.FINISH:
				for scan:String in ['albedo_scan','normal_scan','arm_scan']:
					var tex:=mat.get_shader_parameter(scan) as Texture2D
					ck(tex!=null and tex.get_width()==2048 and tex.get_height()==2048,kind+' '+scan)
			else: ck(mat.shader in [kit.GLASS,kit.SCREEN], kind+' non-painted glass or screen')
			var v:=m.surface_get_arrays(s)
			var vertices:PackedVector3Array=v[Mesh.ARRAY_VERTEX]
			var normal:PackedVector3Array=v[Mesh.ARRAY_NORMAL]
			var uv:PackedVector2Array=v[Mesh.ARRAY_TEX_UV]
			var tangent:PackedFloat32Array=v[Mesh.ARRAY_TANGENT]
			var indices:PackedInt32Array=v[Mesh.ARRAY_INDEX]
			ck(vertices.size()==uv.size() and normal.size()==vertices.size() and tangent.size()==4*vertices.size() and indices.size()%3==0,kind+' render data')
			var errors_v:=0
			var bad_faces:=0
			for j in vertices.size():
				var t:=Vector3(tangent[4*j],tangent[4*j+1],tangent[4*j+2])
				if not vertices[j].is_finite() or not uv[j].is_finite() or normal[j].length_squared()<.95 or not normal[j].is_finite() or t.length_squared()<.93 or not t.is_finite() or absf(tangent[4*j+3])<.95:
					errors_v+=1
			for j in range(0,indices.size(),3):
				var i:=indices[j]
				var k:=indices[j+1]
				var l:=indices[j+2]
				var n:=(vertices[l]-vertices[i]).cross(vertices[k]-vertices[i])
				if n.length_squared()<1e-20 or n.dot(normal[i]+normal[k]+normal[l]) < -1e-10: bad_faces+=1
			ck(errors_v==0 and bad_faces==0,'%s/%s vertices=%d faces=%d'%[kind,mat.resource_name,errors_v,bad_faces])
			tris+=indices.size()/3
		ck(tris==TRIS[kind],'%s triangle count %d'%[kind,tris])
		triangles+=tris
	print('Meshes: ', triangles, ' imported unique finest LOD triangles')

func sig(at:Vector3,sz:Vector3) -> String:
	# 10 micrometres: indexed as strings to preserve duplicates and avoid fuzzy dictionary keys.
	return '%d/%d/%d:%d/%d/%d'%[roundi(at.x*100000),roundi(at.y*100000),roundi(at.z*100000),
		roundi(sz.x*100000),roundi(sz.y*100000),roundi(sz.z*100000)]

func old_contract(w) -> Dictionary:
	var gold:={}
	var d:float=w.DECK
	var base:=Vector3(11,0,43)
	var y:float=w.height(11,43)
	gold[sig(Vector3(0,d-.06,17.5),Vector3(2.4,.12,37))]=true
	for x:float in [-1.2,1.2]: gold[sig(Vector3(x,d+.5,21),Vector3(.12,1,30))]=false
	gold[sig(Vector3(0,d-.06,1.5),Vector3(9,.12,9))]=true
	for x:float in [-4.3,4.3]:
		for z:float in [1.2,3.6,6.]: gold[sig(Vector3(x,d+1.5,z),Vector3(.2,3,.2))]=false
	for x:float in [-3.6,3.6]:
		for z:float in [-2.8,2.8]: gold[sig(base+Vector3(x,y+.5,z),Vector3(.22,1.2,.22))]=false
	gold[sig(base+Vector3(0,y+2.5,.8),Vector3(7.4,3,4.6))]=false
	gold[sig(base+Vector3(0,y+1.,-.4),Vector3(7.6,.14,7))]=true
	for i in 4: gold[sig(base+Vector3(0,y+.12+i*.25,-4.1-(3-i)*.32),Vector3(1.6,.1,.34))]=true
	return gold

func setup_world(tier:bool):
	var w:=Bayou.new()
	w.place_id='cypress_bayou'
	w.scanned=tier
	w.enable_private_construction_rng()
	w._seed_construction(1849)
	w.noise.seed=4417
	w.noise.frequency=.05
	w._learn_look()
	w.Props.bind_place(w)
	# We deliberately don't invoke make()/ground()/weather() in this unit test.
	w.add_child(w.sun)
	w.add_child(w.reflection)
	w.reflection.add_child(w.mirror)
	return w

func check_waterfront(tier:bool) -> void:
	var w=setup_world(tier)
	var kit:=Kit.new()
	var d:float=w.DECK
	var gold:=old_contract(w)
	kit.pier(w)
	kit.boathouse(w)
	kit.bait_shop(w)
	var hits:=0
	var floors:=0
	for n:CollisionShape3D in w.find_children('*','CollisionShape3D',true,false):
		var body:=n.get_parent() as StaticBody3D
		if body==null: continue
		var s:=n.shape as BoxShape3D
		var xf:Transform3D=w.within(n,w)
		ck(s!=null and xf.basis.is_equal_approx(Basis.IDENTITY) and body.collision_layer==1 and body.collision_mask==1,'unmodified box basis/layer/mask')
		if s==null: continue
		var key:=sig(xf.origin,s.size)
		var found:=gold.has(key)
		ck(found,'physical shape not in the old map: '+key)
		if not found: continue
		var need:bool=gold[key]
		ck((body.get_meta(&'footstep_surface',&'')==&'wood')==need,'wood tag '+key)
		floors+=int(need)
		gold.erase(key)
		hits+=1
	ck(gold.is_empty() and hits==20 and floors==7,'20 colliders, 7 tread surfaces '+str(gold))
	for id:String in ['folding_wooden_stool','metal_jerrycan','wooden_crate_01']:
		var bounds:AABB=kit._bounds_in(w,w.get_node('Caddo_'+id))
		ck(absf(bounds.position.y-d)<.002,id+' on the deck rather than the bed')
	var jacket:AABB=kit._bounds_in(w,w.get_node('Caddo_life_jacket'))
	var crate:AABB=kit._bounds_in(w,w.get_node('Caddo_wooden_crate_01'))
	ck(absf(jacket.position.y-crate.end.y)<.002 and jacket.size.y<.16,'jacket laid flat on crate')
	var chair:AABB=kit._bounds_in(w,w.get_node('Caddo_plastic_monobloc_chair_01'))
	ck(absf(chair.position.y-(w.height(11,43)+1.07))<.002,'chair on the shop porch')
	var ring:AABB=kit._bounds_in(w,w.get_node('Caddo_lifebuoy'))
	ck(absf(ring.position.y-d-1.6)<.002 and ring.size.x<.15 and ring.size.y>.72,'lifebuoy upright on back rail')
	var f:Array=w._floating
	ck(f.size()==1 and f[0].pos.is_equal_approx(Vector3(6.2,0,1.2)) and absf(f[0].rot.y-.08)<.00001 and absf(f[0].k-.7)<.00001,'original floating contract')
	var line=w.get_node('Caddo_Mooring')
	ck(line.multimesh.instance_count==10 and line.bollard.is_equal_approx(Vector3(4.38,d+.095,-.6)),'10 catenary pieces to cleat')
	var boat:Node3D=f[0].node
	var old_eye:Vector3=line.last_eye
	boat.position.y+=.08
	boat.rotation.z+=.027
	line._sync()
	ck(line.last_eye.distance_to(boat.transform*Vector3(0,.235,-2.106))<.000001 and old_eye.distance_to(line.last_eye)>.06,'rope updates to actual floating bow eye')
	ck(w.spawn()==w.reset_point() and w.spawn().position.is_equal_approx(Vector3(.4,1.52,-1.6)) and w.cast_blocked(Vector3(0,0,23)) and not w.cast_blocked(Vector3(0,0,-9)),'spawn/reset and near casting channel')
	# Measured on the three stock placement helpers at 24d748d6, same private seed.
	ck(w._construction_rng.state==(1267223913345366553 if tier else 3799426286101438904),'baseline construction stream')
	ck(w.motion_rng.state==7876114888984157585 and absf(f[0].seed-328.216791152954)<.000001,'baseline motion stream and boat track')
	print('scanned=',tier,' colliders=',hits,' treads=',floors,' build_rng=',w._construction_rng.state,' motion_rng=',w.motion_rng.state,' boat_track=',f[0].seed)
	w.Props.release()
	w.free()

func run() -> void:
	check_geometry(Kit.new())
	check_waterfront(false)
	check_waterfront(true)
	for e in errors: push_error(e)
	print('Cypress marina: %d/%d checks.'%[count-errors.size(),count])
	quit(int(not errors.is_empty()))
