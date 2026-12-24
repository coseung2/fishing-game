extends SceneTree
## Import once, then --headless --path fishing_3d --script res://tools/scenery/fuji/props/verify.gd.
## This is a mesh/finish smoke test, not a photograph, hardware benchmark or walk/cast sign-off.
const Kit := preload('res://assets/photoreal/fuji/props/FujiWaterfront.gd')
const BOUNDS := {
	&'lantern': [Vector3(.95,2.2,.95),Vector3(1.02,2.27,1.02)],
	&'torii': [Vector3(7.55,7.22,.6),Vector3(7.76,7.35,.75)],
	&'shrine': [Vector3(3.42,3.49,2.9),Vector3(3.53,3.60,3.08)],
	&'bridge': [Vector3(2.59,6.75,19.97),Vector3(2.70,6.95,20.10)],
	&'pier': [Vector3(2.16,3.49,13.16),Vector3(2.25,3.57,13.21)],
	&'rowboat': [Vector3(1.58,.78,3.65),Vector3(1.66,.86,3.73)]
}
var failures: Array[String] = []
var checks := 0

func check(ok: bool, note: String) -> void:
	checks += 1
	if not ok: failures.append(note)

func _initialize() -> void:
	call_deferred('run')

func _mooring_views(kit, mesh: ArrayMesh) -> void:
	# The old static AABB passed while the deck still occluded the actual
	# stern at the locked camera. Test the actual mesh, eye and float bounds.
	var pier := load('res://assets/photoreal/fuji/props/pier.obj') as ArrayMesh
	var pier_box := pier.get_aabb()
	var jetty := Vector3(-24.0,.97,3.25) # fc84eea0: FujiLake.JETTY
	var pier_west := jetty.x + pier_box.position.x
	var pier_east := jetty.x + pier_box.end.x
	var pier_top := jetty.y + pier_box.end.y
	# Rendered land end must reach the existing 13.2m collider's z=+7.2.
	check(absf(pier_box.end.z-7.2)<.02, 'timber landing reaches landward deck collider')
	check(absf(pier_box.end.y-.07)<.01, 'landing fasteners flush with deck collider top')
	var eye := Vector3(-24.0,2.66,5.2) # jetty_shallows
	var stern := PackedVector3Array()
	for i in mesh.get_surface_count():
		var vertices: PackedVector3Array = mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]
		for v in vertices:
			if v.z > 1.7: stern.append(v)
	check(not stern.is_empty(), 'actual imported stern vertices')
	var min_hull := INF
	var min_eye := INF
	var samples := 0
	# Fuji still-water swell=0, amount=.6, wind<=.3. MapBase produces
	# pitch <=.018, roll <=.0354, heave <=.042, yaw drawn within +/-.1.
	for y in 21:
		var yaw := PI*.5-.1+y*.01
		for pitch: float in [-.018,0.,.018]:
			for roll: float in [-.0354,0.,.0354]:
				var rot := Basis.from_euler(Vector3(pitch,yaw,roll))
				var box := Transform3D(rot,Vector3.ZERO)*mesh.get_aabb()
				for i in 3:
					var mooring: Vector3 = kit.mooring_at(i,jetty)
					var gap := pier_west - (mooring.x + box.end.x) if i%2==0 else mooring.x + box.position.x - pier_east
					min_hull = minf(min_hull,gap)
				for heave: float in [-.042,.042]:
					var origin: Vector3 = kit.mooring_at(0,jetty)+Vector3(0.,heave,0.)
					for v in stern:
						var world := rot*v+origin
						if world.x >= pier_west or world.y >= eye.y: continue
						var t := (pier_west-world.x)/(eye.x-world.x)
						var ray_y := lerpf(world.y,eye.y,t)
						min_eye = minf(min_eye,ray_y-pier_top)
					samples += 1
	check(samples==378, 'all yaw/pitch/roll/heave sample combinations')
	check(min_hull > 1.10, 'full float envelope sampled hull gap %.6f m' % min_hull)
	check(min_eye > .20, 'locked jetty eye beyond actual stern clears deck top by %.6f m' % min_eye)
	print('Mooring: %d float samples, %d stern vertices, hull gap %.6fm, deck sightline gap %.6fm' % [samples,stern.size(),min_hull,min_eye])

func _lantern_moss_contact(node: MeshInstance3D) -> void:
	var mesh := node.mesh as ArrayMesh
	var tris: Array[PackedVector3Array] = []
	var bounds: Array[AABB] = []
	var moss := {}
	for i in mesh.get_surface_count():
		var data := mesh.surface_get_arrays(i)
		var verts: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = data[Mesh.ARRAY_INDEX]
		var mat := node.get_surface_override_material(i)
		if mat.resource_name=='Fuji_lantern_granite':
			for j in range(0,idx.size(),3):
				var a := verts[idx[j]]
				var b := verts[idx[j+1]]
				var c := verts[idx[j+2]]
				var n := (b-a).cross(c-a).normalized()
				tris.append(PackedVector3Array([a,b,c,n]))
				bounds.append(AABB(a,Vector3.ZERO).expand(b).expand(c).grow(.010))
		elif mat.resource_name=='Fuji_lantern_moss':
			for v in verts: moss[v]=true
	check(moss.size()>100 and not tris.is_empty(),'real moss and granite triangle resources')
	var max_dist := 0.
	var gaps := 0
	for key: Vector3 in moss:
		var best := INF
		for j in tris.size():
			if not bounds[j].has_point(key): continue
			var t := tris[j]
			var a := t[0]
			var b := t[1]
			var c := t[2]
			var n := t[3]
			var h := (key-a).dot(n)
			var p := key-h*n
			var e0 := (b-a).cross(p-a).dot(n)
			var e1 := (c-b).cross(p-b).dot(n)
			var e2 := (a-c).cross(p-c).dot(n)
			if minf(e0,minf(e1,e2))>=-1.e-7:
				best=minf(best,absf(h))
			else:
				best=minf(best,key.distance_to(Geometry3D.get_closest_point_to_segment(key,a,b)))
				best=minf(best,key.distance_to(Geometry3D.get_closest_point_to_segment(key,b,c)))
				best=minf(best,key.distance_to(Geometry3D.get_closest_point_to_segment(key,c,a)))
		if best>.010: gaps+=1
		max_dist=maxf(max_dist,best)
	check(gaps==0 and max_dist<.006,'all imported moss vertices lie within 6mm actual granite, max %.6f m' % max_dist)
	print('Lantern contact: %d unique moss verts, %d granite triangles, max distance %.3fmm, gaps over 1cm %d' % [moss.size(),tris.size(),max_dist*1000.,gaps])

func run() -> void:
	var kit := Kit.new()
	var scene := Node3D.new()
	root.add_child(scene)
	var triangles := 0
	var bridge_slots := 0
	var lantern_slots := 0
	var moss_slots := 0
	for kind in Kit.KINDS:
		var a := kit.place(scene,kind,Vector3(-1,.7,2),.47)
		var b := kit.place(scene,kind,Vector3(1,1.2,-4),-.11)
		check(a.mesh == b.mesh, '%s resource instance reuse' % kind)
		check(a.position.is_equal_approx(Vector3(-1,.7,2)) and absf(a.rotation.y-.47)<.0001, '%s location yaw' % kind)
		check(a.get_child_count()==0 and a.find_children('*','CollisionObject3D',true,false).is_empty(), '%s render-only' % kind)
		var mesh := a.mesh as ArrayMesh
		check(mesh.shadow_mesh!=null,'%s imported shadow mesh' % kind)
		var ext: Vector3 = mesh.get_aabb().size
		var lo: Vector3 = BOUNDS[kind][0]
		var hi: Vector3 = BOUNDS[kind][1]
		check(ext.x>=lo.x and ext.y>=lo.y and ext.z>=lo.z and ext.x<=hi.x and ext.y<=hi.y and ext.z<=hi.z,
				'%s metre limits %s' % [kind,ext])
		if kind==&'rowboat':
			_mooring_views(kit,mesh)
		if kind==&'lantern':
			_lantern_moss_contact(a)
		var local_tris := 0
		for i in mesh.get_surface_count():
			var data := mesh.surface_get_arrays(i)
			var pos: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
			var nor: PackedVector3Array = data[Mesh.ARRAY_NORMAL]
			var tex: PackedVector2Array = data[Mesh.ARRAY_TEX_UV]
			var tanarr: PackedFloat32Array = data[Mesh.ARRAY_TANGENT]
			var idx: PackedInt32Array = data[Mesh.ARRAY_INDEX]
			var mat := a.get_surface_override_material(i) as ShaderMaterial
			check(pos.size()>0 and idx.size()%3==0 and tex.size()==pos.size() and nor.size()==pos.size()
				and tanarr.size()==pos.size()*4,'%s slot %d position, index, uv, normal, tangents' % [kind,i])
			check(mat != null and mat == b.get_surface_override_material(i), '%s shared mounted finish %d' % [kind,i])
			if mat == null: continue
			var bridge_lacquer: bool = kind==&'bridge' and mat.resource_name=='Fuji_bridge_lacquer'
			var lantern_granite: bool = kind==&'lantern' and mat.resource_name=='Fuji_lantern_granite'
			var lantern_moss: bool = kind==&'lantern' and mat.resource_name=='Fuji_lantern_moss'
			if bridge_lacquer: bridge_slots+=1
			if lantern_granite:
				lantern_slots+=1
				var repeat_m: Vector2 = mat.get_shader_parameter('repeats_per_metre')
				check(absf(1.0/repeat_m.x-.178125)<.000001 and repeat_m.x==repeat_m.y,'actual granite scanned 192px tile scale')
			if lantern_moss: moss_slots+=1
			var mode: int = mat.get_shader_parameter('finish_mode')
			check(mode==(1 if bridge_lacquer else (2 if lantern_granite else (3 if lantern_moss else 0))), '%s isolated finish mode %d' % [kind,i])
			for path in ['grain','relief','arm']:
				var img := mat.get_shader_parameter(path) as Texture2D
				var size := 512 if lantern_granite else 1024
				check(img!=null and img.get_width() >= size and img.get_height() >= size,'%s material scan %d/%s' % [kind,i,path])
				if lantern_granite: check('bank_granite_' in img.resource_path, 'lantern uses Fuji granite atlas '+path)
			if bridge_lacquer:
				var wear := mat.get_shader_parameter('wear_scan') as Texture2D
				check(wear!=null and wear.get_width()>=1024 and 'wood_peeling_paint_weathered' in wear.resource_path, 'bridge CC0 worn lacquer scan')
			var nbad := 0
			var degenerate := 0
			var bad_tangent := 0
			var inward := 0
			for j in range(0,idx.size(),3):
				var a0 := idx[j]
				var a1 := idx[j+1]
				var a2 := idx[j+2]
				var geometric := (pos[a2]-pos[a0]).cross(pos[a1]-pos[a0])
				# 16-bit position quantization applies after import; micro-bevels at the waterline still need an actual area.
				if geometric.length_squared() < 1.0e-20: degenerate += 1
				if geometric.dot(nor[a0]+nor[a1]+nor[a2]) < -1.0e-10: inward += 1
			for j in nor.size():
				if not nor[j].is_finite() or nor[j].length_squared()<.95 or not tex[j].is_finite(): nbad += 1
				var tangent := Vector3(tanarr[j*4],tanarr[j*4+1],tanarr[j*4+2])
				if not tangent.is_finite() or tangent.length_squared()<.93 or absf(tanarr[j*4+3])<.95: bad_tangent+=1
			check(inward==0 and nbad==0 and bad_tangent==0 and degenerate==0,'%s slot %d normals=%d tangents=%d backwards=%d collapsed=%d' % [kind,i,nbad,bad_tangent,inward,degenerate])
			local_tris += idx.size()/3
		triangles += local_tris
		print('%s %d tris, %d material slots, bounds %s' % [kind,local_tris,mesh.get_surface_count(),ext])
	check(bridge_slots==1 and lantern_slots==1 and moss_slots==1, 'exactly one bridge lacquer, one lantern granite and one crevice moss slot')
	scene.free()
	for e in failures: push_error(e)
	print('Fuji waterfront: %d/%d checks, %d triangles across unique meshes.' % [checks-failures.size(),checks,triangles])
	quit(1 if not failures.is_empty() else 0)
