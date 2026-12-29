extends RefCounted
## Casimbu-only scanned soil, wet riverbank and fine sandbar.
## No new bodies: the original 220-cell collision/height field remains authoritative.
const Patch := preload('res://maps/photoreal/GroundPatch.gd')
const DIR := 'res://assets/photoreal/'
const MAIN := 'forest_leaves_03'
const ALT := 'dry_river_pebbles'
const BEACH := 'coast_sand_01'
const SOIL := 'forest_ground_04'
const ROCK := 'dark_rock'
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
	var d := _scan(SOIL)
	var e := _scan(ROCK)
	if a.is_empty() or b.is_empty() or c.is_empty() or d.is_empty() or e.is_empty() or not Patch.ready_for(SOIL, ALT): return null
	var old: ShaderMaterial = land.material_override
	var old_uniforms := {}
	for uniform in old.shader.get_shader_uniform_list():
		old_uniforms[uniform.name] = old.get_shader_parameter(uniform.name)
	var mat := ShaderMaterial.new()
	mat.shader = preload('res://maps/photoreal/CasimbuGround.gdshader')
	for uniform in mat.shader.get_shader_uniform_list():
		if old_uniforms.has(uniform.name) and old_uniforms[uniform.name] != null:
			mat.set_shader_parameter(uniform.name, old_uniforms[uniform.name])
	for pair in [['main',a],['alt',b],['beach',c],['soil',d],['rock',e]]:
		mat.set_shader_parameter(pair[0]+'_albedo',pair[1].diff)
		mat.set_shader_parameter(pair[0]+'_normal',pair[1].nor)
		mat.set_shader_parameter(pair[0]+'_arm',pair[1].arm)
	mat.set_shader_parameter('use_arm',true)
	mat.set_shader_parameter('main_scale',.38)
	mat.set_shader_parameter('soil_scale',.38)
	mat.set_shader_parameter('rock_scale',.68)
	mat.set_shader_parameter('alt_scale',.52)
	mat.set_shader_parameter('alt_gain',1.0)
	mat.set_shader_parameter('tint_gain',1.0)
	mat.set_shader_parameter('steep',.92)
	mat.set_shader_parameter('sheen',.12)
	land.material_override = mat
	# Protect existing hard shelf/deck contact from extra lift.
	var calm := [[Rect2(13,-5,10,11),.08],[Rect2(-32,-8,16,20),.40]]
	var soil := Patch.lay(world,land,1.0,110.0,SOIL,ALT,Vector2(.034,.044),calm)
	world._soil = soil
	return soil

## Independent deterministic loose pebble swaths. All are visual-only;
## existing snags, collision, rod stances and construction RNG are untouched.
static func scatter(world, soil) -> Dictionary:
	if soil == null: return {'count':0}
	if not ResourceLoader.exists(Patch.COBBLES): return {'count':0}
	# Kept: some 1,600 heights and seats, the same every time.
	var laid: Array = world.keep('shore_stones',_stone_rows.bind(world,soil))
	if not laid[0].is_empty(): soil.stones(world,laid[0])
	return {'count':laid[1]+laid[2],'shore_count':laid[1],'bed_count':laid[2],'seed':SEED,'bed_seed':SEED+17}

## [every stone's row, how many on the shore, how many on the bed].
static func _stone_rows(world, soil) -> Array:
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
	var rows: Array = []
	if not spots.is_empty(): rows = soil.bed_stones(spots,rng)
	# Real, larger submerged cobbles are sparse in the gravel bars but do not
	# appear on the clear sand flats. They sit well below walkable shore, so
	# can show an actual depth silhouette without inventing a cast snag.
	var bed_rng:=RandomNumberGenerator.new()
	bed_rng.seed=SEED+17
	var bed_spots: Array=[]
	var cells:= {}
	for i in 560:
		var z:=bed_rng.randf_range(-16.0,32.0)
		var side: float=1.0 if bed_rng.randf()<.52 else -1.0
		var d:=bed_rng.randf_range(-7.0,-2.0)
		var x: float=world.cx(z)+side*(world.hw(z)+d)
		var y: float=world.drawn_height(x,z)
		if y>-.74 or Vector2(x-13.2,z-9.0).length()<4.0 or Vector2(x-17.6,z+.4).length()<6.0: continue
		var weight:=regions(x,z)
		if weight.z<.31 or bed_rng.randf()>.56: continue
		var cell:=Vector2i(floori(x*1.8),floori(z*1.8))
		if cells.has(cell): continue
		cells[cell]=true
		var radius:=bed_rng.randf_range(.16,.34)
		var dye:=Color(.50,.49,.44).lerp(Color(.81,.75,.62),bed_rng.randf())
		bed_spots.append([x,z,radius,dye,bed_rng.randf_range(.39,.58)])
	if not bed_spots.is_empty(): rows.append_array(soil.bed_stones(bed_spots,bed_rng))
	return [rows,spots.size(),bed_spots.size()]

## CPU twin of the material zone masks (not gameplay). Exposed so test points
## can guard the edge and the material share independent of camera/lighting.
static func _cx(z: float) -> float:
	return 3.0*sin(z*.028)+1.5*sin(z*.07+.9)+.018*pow(maxf(0.0,z-52.0),2.0)-.02*pow(maxf(0.0,-50.0-z),2.0)

static func _shore(x: float,z: float) -> float:
	return absf(x-_cx(z))-(15.0+2.5*sin(z*.05+.3))

static func beach_preference(x: float,z: float) -> float:
	if x>_cx(z): return 0.0
	var d:=maxf(_shore(x,z),0.0)
	var upper:=z+2.9*sin(d*.23+.9)+1.1*sin(d*.69+z*.09)
	var lower:=z+4.1*sin(d*.17+2.5)+1.5*sin(d*.53+z*.13)
	return smoothstep(-29.0,-13.0,upper)*(1.0-smoothstep(24.0,43.0,lower))

static func regions(x: float,z: float) -> Vector4:
	var d:=_shore(x,z)
	var beach:=beach_preference(x,z)
	var rough:=.72*sin(x*.58+z*.31)+.41*sin(x*1.5-z*.84+1.3)
	var forest:=smoothstep(lerpf(1.8,9.5,beach),lerpf(5.2,15.5,beach),d+rough)
	var bed:=1.0-smoothstep(-.45,.45,d)
	var rapid:=1.0-smoothstep(-27.0,-16.0,z)
	var ribbon:=.50+.26*sin(x*.69+z*.17)+.24*sin(x*1.48-z*.29+1.7)
	var cobble:=smoothstep(.35,.72,ribbon)
	var sand_in_bed:=lerpf(.86,.24,cobble)*lerpf(1.0,.44,rapid)
	var sand:=clampf(lerpf(beach*.94,sand_in_bed,bed),0.0,1.0)
	var stony:=.50+.27*sin(x*.43+z*.20+2.0)+.23*sin(x*.96-z*.52)
	var rock:=clampf((1.0-sand)*lerpf(.12,.46,smoothstep(.4,.86,stony))*lerpf(1.0-beach,.40+.6*rapid,bed),0.0,1.0-sand)
	return Vector4(forest,(1.0-forest)*sand,(1.0-forest)*(1.0-sand-rock),(1.0-forest)*rock)

static func litter_share(x: float,z: float) -> float:
	var patch:=.5+.24*sin(x*.31+z*.28)+.16*sin(x*1.63-z*.92+1.3)+.10*sin(x*3.9+z*3.3)
	return lerpf(.13,.49,smoothstep(.28,.76,patch))
