extends RefCounted
## Casimbu-only scanned soil, wet riverbank and fine sandbar.
## No new bodies: the original 220-cell collision/height field remains authoritative.
const Patch := preload('res://maps/photoreal/GroundPatch.gd')
const DIR := 'res://assets/photoreal/'
const MAIN := 'forest_leaves_03'
const ALT := 'dry_river_pebbles'
const BEACH := 'coast_sand_01'
const SEED := 528174403

static func _scan(id: String) -> Dictionary:
	var out := {}
	for part in ['diff','nor','arm']:
		var path: String = DIR + id + '_' + part + '.webp'
		if not ResourceLoader.exists(path): return {}
		out[part] = load(path)
		if out[part] == null: return {}
	return out

## Run immediately after original terrain(); before any props or vegetation.
## The original material's mirror, wetness and swash keys are retained.
static func lay(world) -> Node3D:
	if not world.scanned: return null
	var land: MeshInstance3D = world._land
	if land == null or not land.material_override is ShaderMaterial: return null
	var a := _scan(MAIN)
	var b := _scan(ALT)
	var c := _scan(BEACH)
	if a.is_empty() or b.is_empty() or c.is_empty() or not Patch.ready_for(MAIN, ALT): return null
	var old: ShaderMaterial = land.material_override
	var old_uniforms := {}
	for uniform in old.shader.get_shader_uniform_list():
		old_uniforms[uniform.name] = old.get_shader_parameter(uniform.name)
	var mat := ShaderMaterial.new()
	mat.shader = preload('res://maps/photoreal/CasimbuGround.gdshader')
	for uniform in mat.shader.get_shader_uniform_list():
		if old_uniforms.has(uniform.name) and old_uniforms[uniform.name] != null:
			mat.set_shader_parameter(uniform.name, old_uniforms[uniform.name])
	for pair in [['main',a],['alt',b],['beach',c]]:
		mat.set_shader_parameter(pair[0]+'_albedo',pair[1].diff)
		mat.set_shader_parameter(pair[0]+'_normal',pair[1].nor)
		mat.set_shader_parameter(pair[0]+'_arm',pair[1].arm)
	mat.set_shader_parameter('use_arm',true)
	mat.set_shader_parameter('main_scale',.38)
	mat.set_shader_parameter('alt_scale',.52)
	mat.set_shader_parameter('alt_gain',1.0)
	mat.set_shader_parameter('tint_gain',1.0)
	mat.set_shader_parameter('steep',.92)
	mat.set_shader_parameter('sheen',.12)
	land.material_override = mat
	# Protect existing hard shelf/deck contact from extra lift.
	var calm := [[Rect2(13,-5,10,11),.08],[Rect2(-32,-8,16,20),.40]]
	var soil := Patch.lay(world,land,1.0,110.0,MAIN,ALT,Vector2(.034,.044),calm)
	world._soil = soil
	return soil

## Independent deterministic loose pebble swaths. All are visual-only;
## existing snags, collision, rod stances and construction RNG are untouched.
static func scatter(world, soil) -> Dictionary:
	if soil == null: return {'count':0}
	if not ResourceLoader.exists(Patch.COBBLES): return {'count':0}
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var spots := []
	var used := {}
	for i in 1050:
		var z := rng.randf_range(-16.0,46.0)
		var side := 1.0 if rng.randf() < .78 else -1.0
		var d := rng.randf_range(-.65,3.4)
		# Across the river, leave the broad white sand clean.
		if side < 0.0 and z > -26.0 and z < 40.0: continue
		var x: float = world.cx(z)+side*(world.hw(z)+d)
		if Vector2(x-17.6,z+.4).length()<5.5 or Vector2(x-13.2,z-9.0).length()<3.8: continue
		var y: float = world.drawn_height(x,z)
		if y < -.52 or y > 1.2: continue
		var key := Vector2i(floori(x*4.0),floori(z*4.0))
		if used.has(key): continue
		used[key] = true
		var scale := rng.randf_range(.045,.17)
		if d < .05: scale *= 1.24
		var tint := Color(.61,.57,.50).lerp(Color(.94,.88,.74),rng.randf())
		spots.append([x,z,scale,tint,rng.randf_range(.32,.55)])
	# Existing Poly Haven cobble scans are placed as real model LODs rather
	# than painting a gravel pattern onto the shore. No construction cache key.
	if not spots.is_empty():
		var rows: Array = soil.bed_stones(spots,rng)
		soil.stones(world,rows)
	return {'count':spots.size(),'seed':SEED}
