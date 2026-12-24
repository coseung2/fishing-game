extends SceneTree
## Isolated functional test: actual Fuji map/terrain + private dressing, no
## gameplay, display or save. --headless --audio-driver Dummy --script <this>
const Ground = preload('res://assets/photoreal/fuji/ground/FujiGround.gd')
var failed := 0
var checks := 0

func check(ok:bool,note:String) -> void:
	checks += 1
	if not ok:
		push_error(note)
		failed += 1

func _initialize() -> void:
	call_deferred('_trial')

func _trial() -> void:
	var world = load('res://maps/MapCatalog.gd').create('fuji_lake')
	# Only build the existing terrain here. Skip the integration hook: this
	# tests a *single* call and measures the exact physics before/after it.
	# These are normally parented by weather(); this terrain-only test does
	# not build the sky or start the mirror camera.
	world.add_child(world.sun)
	world.add_child(world.reflection)
	world.reflection.add_child(world.mirror)
	world.scanned = false
	world.terrain()
	var shape = world._land.mesh.surface_get_arrays(0)
	var old_bodies: int = world.find_children('*','CollisionObject3D',true,false).size()
	var probes := [Vector2(-3,12.5), Vector2(-11,16), Vector2(-17.5,20.2),Vector2(-24,2),Vector2(28,12),Vector2(34,-18)]
	var before := _fingerprint(world,probes)
	check(Ground.apply(world,world._land)==null,'headless/disabled should construct no dressing')
	world.scanned = true # exercise actual imported visual resources with the dummy renderer
	var recipe := Ground.plan(world)
	check(var_to_bytes(recipe) == var_to_bytes(Ground.plan(world)), 'different private placement for same seed')
	var stone_bank := 0
	var stone_submerged := 0
	for s: Array in recipe.stones:
		var at := Vector2(s[0],s[1])
		if world.drawn_height(at.x,at.y)<-.18: stone_submerged+=1
		if world.shore(at.x,at.y)>6.2: stone_bank+=1
		check(not Ground._hard(at,.095) and s[2]>.0 and s[4]>=.43, 'stone invades hard footprint or is unbedded')
	for t:Transform3D in recipe.susuki:
		var at := Vector2(t.origin.x,t.origin.z)
		check(not Ground._hard(at,.99) and (at.y < -12. or world.shore(at.x,at.y)>=9.9) and t.origin.y>.03, 'susuki in walkway or underwater')
	check(stone_submerged>20,'no drowned shore gravel')
	var soil = Ground.apply(world,world._land)
	check(soil!=null and soil.get_child_count()==2,'2 scan-displaced rings not built')
	if soil==null:
		world.free()
		quit(1)
		return
	var ring:PlaneMesh=soil.get_child(0).mesh
	check(is_equal_approx(ring.size.x/(ring.subdivide_width+1.),10./480.),'incorrect fine grid spacing')
	for channel in [&'main_height', &'alt_height']:
		var tx:Texture2D=world._land.material_override.get_shader_parameter(channel)
		check(tx!=null and tx.get_width()==1024,'incorrect scan height field')
	check(var_to_bytes(shape)==var_to_bytes(world._land.mesh.surface_get_arrays(0)), 'changed gameplay mesh')
	check(old_bodies==world.find_children('*','CollisionObject3D',true,false).size(),'created a collider')
	check(before==_fingerprint(world,probes),'changed terrain/standing/cast/spawn values')
	var set_:Node=world.get_node('FujiShoreDressing')
	for id in ['Leaf','Moss','Susuki']:
		var at:=set_.find_children(id+'*','MultiMeshInstance3D',true,false)
		check(not at.is_empty(),id+' has no imported forms')
	# No oak atlas or crossed-card leaf clusters under the named maples.
	for node:MultiMeshInstance3D in set_.find_children('Leaf*','MultiMeshInstance3D',true,false):
		var mat:=node.material_override as ShaderMaterial
		check(mat!=null and mat.shader.resource_path.ends_with("FujiMapleLitter.gdshader"),"maple ground species material")
		var next:=mat.next_pass as ShaderMaterial if mat!=null else null
		check(next!=null and next.shader.resource_path.ends_with("FujiMapleContact.gdshader"),"maple geometry contact pass")
		check(node.multimesh.mesh.get_aabb().size.y>.003,"maple leaf curled thickness")
	var buds:=Ground._forms(Ground.HERE+'susuki.glb','susuki_%d_l%d',3)
	check(buds.size()==3,'susuki species variations missing')
	for group:Array in buds:
		var previous:=100000
		for mesh:Mesh in group:
			var arrays:=mesh.surface_get_arrays(0)
			var tris:=int(arrays[Mesh.ARRAY_INDEX].size()/3.)
			check(tris < previous and tris>100 and mesh.get_aabb().size.y>1.4,'invalid opaque geometry/LOD')
			previous=tris
	print('FUJI_GROUND checks=%d failed=%d gravel=%d (outer=%d submerged=%d) leaves=%d moss=%d susuki=%d feet=%d bodies=%d spacing_mm=%.3f'%( [checks,failed,recipe.stones.size(),stone_bank,stone_submerged,recipe.leaves.size(),recipe.moss.size(),recipe.susuki.size(),recipe.feet.size(),old_bodies,ring.size.x/(ring.subdivide_width+1.)*1000.]))
	world.free()
	quit(1 if failed else 0)

func _fingerprint(world,probes:Array) -> Array:
	var out:=[world.spawn(),world.reset_point()]
	for p:Vector2 in probes:
		out.append([world.height(p.x,p.y),world.drawn_height(p.x,p.y),world.cast_blocked(Vector3(p.x,0,p.y))])
	return out
