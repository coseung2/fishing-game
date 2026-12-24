extends SceneTree
## Direct comparison with the original CC0 placement for both promenade benches.
const Map:=preload('res://maps/FujiLake.gd')
const Kit:=preload('res://assets/photoreal/fuji/props/FujiWaterfront.gd')
const Ground:=preload('res://maps/photoreal/GroundPatch.gd')
var errors:Array[String]=[]
var count:=0
func ck(ok:bool, note:String) -> void:
	count+=1
	if not ok: errors.append(note)
func _initialize() -> void: call_deferred('run')
func run() -> void:
	for tier in [false,true]:
		var w:=Map.new()
		w.scanned=tier
		w.place_id='fuji_lake'
		w.noise.seed=2236
		w.noise.frequency=.05
		w.enable_private_construction_rng()
		w._seed_construction(3776)
		w.add_child(w.sun)
		w.add_child(w.reflection)
		w.reflection.add_child(w.mirror)
		var patch:=Ground.new()
		patch.name='GroundPatch'
		w.add_child(patch)
		var kit:=Kit.new()
		var shared_material:Material
		for x:float in [-14.,14.]:
			var at:=Vector3(x,w.WALK,w._shore_z(x)+3.6)
			var stock:Node3D=w.scenery('painted_wooden_bench',at,1.6,PI,90.)
			var initial_rng:int=w._construction_rng.state
			var candidate:=kit.bench(w,at)
			ck(candidate.transform.is_equal_approx(stock.transform),'identical parent pose')
			ck(w._construction_rng.state==initial_rng,'construction stream')
			ck(stock.find_children('*','CollisionShape3D',true,false).is_empty() and candidate.find_children('*','CollisionShape3D',true,false).is_empty(),'same collision footprint (none)')
			var old:MeshInstance3D=stock.find_children('*','MeshInstance3D',true,false)[0]
			var part:MeshInstance3D=candidate.find_children('*','MeshInstance3D',true,false)[0]
			ck(old.mesh==part.mesh and old.get_aabb()==part.get_aabb() and w.within(old,w).is_equal_approx(w.within(part,w)),'exact scan geometry, bounds, final transform')
			ck(old.visibility_range_end==part.visibility_range_end and is_equal_approx(part.visibility_range_end,90.),'retained 90 m range')
			var mat:=part.get_surface_override_material(0) as ShaderMaterial
			ck(mat!=null and old.get_surface_override_material(0)==null and mat.shader==Kit.BENCH_SHADER,'per-instance-only scan rematerialization')
			if mat==null: continue
			if shared_material!=null: ck(shared_material==mat,'texture/material reuse')
			shared_material=mat
			var names:=[]
			for param:Dictionary in mat.shader.get_shader_uniform_list(): names.append(str(param.name))
			for t:String in ['wood_colour','wood_arm','wood_normal','old_colour','old_normal','old_rough']:
				var tex:=mat.get_shader_parameter(t) as Texture2D
				ck(names.has(t) and tex!=null and tex.get_width()>=(2048 if t.begins_with('wood') else 256),'uploaded scan '+t)
			var data:=part.mesh.surface_get_arrays(0)
			var points:PackedVector3Array=data[Mesh.ARRAY_VERTEX]
			var indices:PackedInt32Array=data[Mesh.ARRAY_INDEX]
			ck(indices.size()==1890,'original 630 triangles')
			var tf:Transform3D=w.within(part,w)
			var min_y:=[]
			for sole:Vector2 in Kit.SOLES:
				var low:=INF
				for p:Vector3 in points:
					if Vector2(p.x,p.z).distance_to(sole)<.055:
						var actual:=tf*p
						low=minf(low,actual.y-w.drawn_height(actual.x,actual.z))
				var foot:=tf*Vector3(sole.x,0.,sole.y)
				min_y.append(snappedf(low*1000.,.01))
				ck(is_finite(low) and absf(low)<.002,'actual sole within 2 mm of base ground: '+str(low))
				var heap:=patch.heaped(foot.x,foot.z)
				ck(heap>.001 and heap<=.0121,'localized contact heap '+str(heap))
			ck(patch.heaped(at.x,at.z)==0.,'no solid seat-wide shadow patch')
			print('scanned=',tier,' anchor=',at,' sole-to-ground in mm=',min_y)
		w.free()
	for e in errors: push_error(e)
	print('Fuji bench: %d/%d checks.'%[count-errors.size(),count])
	quit(int(not errors.is_empty()))
