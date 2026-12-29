extends RefCounted
## Not mountains: a patch of surveyed Caddo bottomland outside the playable
## square, with separate flooded, bank and dry-shelf woodland. No collision,
## no casting data, no changes to the lake terrain or to its RNG stream.

const Trees := preload('res://maps/photoreal/CypressTrees.gd')
const DIR := 'res://assets/photoreal/cypress/ridges/'
const PHOTO := 'res://assets/photoreal/'
const INNER := 100.0
const OUTER := 352.0
const DATUM := 51.638
const SEED := 184924
const TYPES := ['bald_cypress','water_tupelo','water_oak','loblolly']
const NOMINAL := [20.5,16.7,17.8,23.0]
const RINGS := [100.0,102.0,108.0,117.0,130.0,149.0,174.0,207.0,248.0,296.0,352.0]
const SUN_YAW := -96.0 # DirectionalLight3D rotation (looks along -Z).
const SUN_ELEVATION := 29.0918
# Radiance disc centre (1230.5,346.5) of 2048x1024. Godot 4.6 samples
# panorama u = atan2(dir.x, -dir.z)/TAU after inverting sky rotation.
# The sun-facing Basis.z of this light has bearing 276 degrees from -Z.
const SKY_YAW := -59.701171875 # local HDR bearing 216.298828125 - world 276.
const SEGMENTS := 200 # exact metre-matched edge of the existing playable grid
const SECTORS := 8 # 45° culling wedges; no tree changes detail at runtime.

## The weather clock slews its own light between day parts. Rotate only this
## environment's panorama with it: no new sky bake, shadow or light is made.
## RD's sky pass samples EYEDIR in sky-local space; its dusk glow takes the
## same rotated space as the photographed disc. No night strength is changed.
class SkyCompass extends Node:
	var environment:Environment
	var light:DirectionalLight3D
	var offset:float
	func _process(_delta:float) -> void:
		if environment==null or not is_instance_valid(light): return
		var turn:=light.rotation.y+offset
		if absf(angle_difference(environment.sky_rotation.y,turn))>.00003:
			environment.sky_rotation=Vector3(0.,turn,0.)
		var painted:=environment.sky.sky_material as ShaderMaterial
		if painted==null or painted.shader==null or painted.shader.resource_path!='res://maps/photoreal/WeatherSky.gdshader': return
		var sunward:=light.basis.z
		var glow:=Basis(Vector3.UP,-turn)*Vector3(sunward.x,.10,sunward.z).normalized()
		var was:Variant=painted.get_shader_parameter('glow_to')
		if not was is Vector3 or (was as Vector3).distance_squared_to(glow)>.000001:
			painted.set_shader_parameter('glow_to',glow)

static func _image() -> Image:
	return load(DIR+'caddo_bare_earth.png') as Image

static func _survey(im: Image, x: float, z: float) -> float:
	# Square Web-Mercator crop centred on the geotag of the E reference.
	# Pixel centres span 256 samples; +z is south, just like DEM row order.
	var u := clampf((x/(OUTER*2.0)+.5)*(im.get_width()-1),0.0,im.get_width()-1.0)
	var v := clampf((z/(OUTER*2.0)+.5)*(im.get_height()-1),0.0,im.get_height()-1.0)
	var ax := floori(u); var ay := floori(v)
	var bx := mini(ax+1,im.get_width()-1); var by := mini(ay+1,im.get_height()-1)
	var f := lerpf(lerpf(im.get_pixel(ax,ay).r,im.get_pixel(bx,ay).r,u-ax),
		lerpf(im.get_pixel(ax,by).r,im.get_pixel(bx,by).r,u-ax),v-ay)
	return (51.5-DATUM)+f*(255.0/32.0)

static func ground_at(world, im:Image, x:float, z:float) -> float:
	var edge := maxf(absf(x),absf(z))
	if edge<=INNER: return float(world.height(x,z))
	var outer := .19 + maxf(0.0,_survey(im,x,z))
	if edge>=149.0: return outer
	var pull := INNER/edge
	var rim := float(world.height(x*pull,z*pull))
	return lerpf(rim,outer,smoothstep(INNER,149.0,edge))

static func _soil() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader=load(DIR+'FloodplainSoil.gdshader')
	for key in {'colour':'diff','relief':'nor','arm':'arm'}:
		var suffix: String={'colour':'diff','relief':'nor','arm':'arm'}[key]
		mat.set_shader_parameter(key,load(PHOTO+'mud_forest_'+suffix+'.webp'))
	return mat

## The bayou's own trees at their far meshes, so the backdrop is the same wood
## as the shore before it. Tupelo stands in with the oak's broad crown, pine
## with the reservoir's scanned one. [mesh, its height]
static func _tree(world,kind:int,near:bool) -> Array:
	if kind==3:
		var scans := load('res://maps/photoreal/ScanTrees.gd')
		return [scans.meshes(world,'pine_a')[2],scans.height('pine_a')]
	return Trees.far(world,['bald_fluted','water_oak','water_oak'][kind],near,.88 if kind==0 else .74)

static func _edge(side:int,t:float,r:float)->Vector2:
	match side:
		0: return Vector2(t,-1.0)*r
		1: return Vector2(1.0,t)*r
		2: return Vector2(-t,1.0)*r
		_: return Vector2(-1.0,-t)*r

static func _apron_arrays(world,im:Image,side:int)->Array:
	var vertices:=PackedVector3Array(); var normals:=PackedVector3Array()
	var tangents:=PackedFloat32Array();var uvs:=PackedVector2Array(); var colors:=PackedColorArray(); var indices:=PackedInt32Array()
	for j in RINGS.size():
		for i in SEGMENTS+1:
			var p:=_edge(side,float(i)*2.0/SEGMENTS-1.0,RINGS[j])
			var h:=ground_at(world,im,p.x,p.y)
			var nx:=ground_at(world,im,p.x-.60,p.y)-ground_at(world,im,p.x+.60,p.y)
			var nz:=ground_at(world,im,p.x,p.y-.60)-ground_at(world,im,p.x,p.y+.60)
			vertices.append(Vector3(p.x,h,p.y))
			var normal:=Vector3(nx,1.20,nz).normalized(); normals.append(normal)
			var tangent:=(Vector3.RIGHT-normal*normal.x).normalized()
			tangents.append_array(PackedFloat32Array([tangent.x,tangent.y,tangent.z,-1.0]))
			uvs.append(p*.19)
			colors.append(Color(1.0,clampf(.25+h*.12,.25,.96),1.0))
			if i>0 and j>0:
				var d:=j*(SEGMENTS+1)+i; var c:=d-1; var b:=d-(SEGMENTS+1); var a:=b-1
				indices.append_array(PackedInt32Array([a,c,b,b,c,d]))
	var arrays:=[]; arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=vertices; arrays[Mesh.ARRAY_NORMAL]=normals; arrays[Mesh.ARRAY_TANGENT]=tangents; arrays[Mesh.ARRAY_TEX_UV]=uvs
	arrays[Mesh.ARRAY_COLOR]=colors; arrays[Mesh.ARRAY_INDEX]=indices
	return arrays

static func _apron(world, im:Image, group:Node3D, mat:Material) -> void:
	for side in 4:
		var arrays:Array=world.keep("cypress_ridge_apron_%d"%side,_apron_arrays.bind(world,im,side)) if world._construction_rng != null else _apron_arrays(world,im,side)
		var mesh:=ArrayMesh.new(); mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		mesh.surface_set_material(0,mat)
		var ni:=MeshInstance3D.new(); ni.mesh=mesh;ni.name='SurveyedSill%d'%side
		ni.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ni.layers=1;group.add_child(ni)


## The casting channel should lose its near wall well before the backdrop.
## This is a visual window, not a new traversable/fishable watercourse.
static func _window_width(z:float, band:int) -> float:
	if z > -100.0: return 0.0
	return [23.0,16.5,6.0][band]

static func _river_axis(z:float)->float:
	return .17*z + 9.0*sin(-z*.024+.20)+5.0*cos(z*.043)

static func _near_minimum(p:Vector2, cells:Dictionary, spacing:float)->bool:
	var tile:=Vector2i(floori(p.x/6.0),floori(p.y/6.0))
	for v in range(-1,2):
		for u in range(-1,2):
			for old:Vector2 in cells.get(tile+Vector2i(u,v),[]):
				if old.distance_squared_to(p)<spacing*spacing: return true
	return false

## Each row is world-space, with a fixed mesh detail per grove. No camera-
## dependent thresholds can swap seats or flash in the reflected skyline.
static func stands(world, im:Image) -> Array:
	var rng:=RandomNumberGenerator.new();rng.seed=SEED
	var cells:={}; var rows:=[]
	for band in 3:
		var groups:int=[28,34,42][band]
		var lo:float=[109.,150.,216.][band];var hi:float=[145.,210.,316.][band]
		var phase:=rng.randf_range(0,TAU)
		for i in groups:
			var a:=phase+TAU*(float(i)+rng.randf_range(-.43,.43))/groups
			var n:=Vector2(cos(a),sin(a))
			var cr:=rng.randf_range(lo,hi)
			var at:=n*cr/maxf(absf(n.x),absf(n.y))
			var line:=n.orthogonal().rotated(rng.randf_range(-.79,.79))
			var length:=rng.randf_range(9.,25.)*(1.+.18*band);var depth:=rng.randf_range(4.,11.)
			var height_bias:=rng.randf_range(.82,1.14)
			var count:=rng.randi_range(6,12)
			for k in count:
				var p:=at+line*rng.randf_range(-length,length)+line.orthogonal()*rng.randf_range(-depth,depth)
				var edge:=maxf(absf(p.x),absf(p.y))
				if edge<102. or edge>327.: continue
				var aperture:=_window_width(p.y,band)
				if aperture>0. and absf(p.x-_river_axis(p.y))<aperture: continue
				if _near_minimum(p,cells,5.1 if band<2 else 5.7): continue
				var tile:=Vector2i(floori(p.x/6.),floori(p.y/6.))
				if not cells.has(tile): cells[tile]=[]
				cells[tile].append(p)
				var elev:=_survey(im,p.x,p.y)
				var choice:=rng.randf()
				var kind:int
				if elev<.65:
					kind=0 if choice<.59 else (1 if choice<.86 else 2)
				elif elev<2.3:
					kind=2 if choice<.63 else (1 if choice<.90 else 3)
				else:
					kind=3 if choice<.56 else 2
				var tall:float=NOMINAL[kind]*height_bias*rng.randf_range(.72,1.14)
				if k%5==3: tall*=.66 # a shorter second tier and bank-edge saplings
				var width:=rng.randf_range(.84,1.18)
				var scl:=tall/float(NOMINAL[kind]);var y:=ground_at(world,im,p.x,p.y)
				var pose:=Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3(scl*width,scl,scl*width)),Vector3(p.x,y-.07,p.y))
				rows.append([kind,edge<147.,pose,band,tall])
	return rows

static func _plant(world:Node3D, group:Node3D, rows:Array)->bool:
	var mesh_table:={};var batches:={}
	for k in TYPES.size():
		for near:bool in [false,true]:
			var made:=_tree(world,k,near)
			if made.is_empty() or made[0]==null: return false
			mesh_table[Vector2i(k,int(near))]=[made[0],float(NOMINAL[k])/float(made[1])]
	for row:Array in rows:
		var t:Transform3D=row[2];var p:=t.origin
		var sector:=wrapi(floori((atan2(p.x,-p.z)+PI+PI/SECTORS)/(TAU/SECTORS)),0,SECTORS)
		var key:=Vector3i(int(row[0]),int(row[1]),sector)
		if not batches.has(key): batches[key]=[]
		batches[key].append(t)
	for key:Vector3i in batches:
		var at:=Vector3.ZERO
		for pose:Transform3D in batches[key]: at+=pose.origin
		at=(at/float(batches[key].size())).snapped(Vector3.ONE); at.y=0.
		var mm:=MultiMesh.new(); mm.transform_format=MultiMesh.TRANSFORM_3D
		var made:Array=mesh_table[Vector2i(key.x,key.y)]
		mm.use_custom_data=true;mm.mesh=made[0];mm.instance_count=batches[key].size()
		for i in mm.instance_count:
			var t:Transform3D=batches[key][i]; t.basis*=float(made[1]); t.origin-=at;mm.set_instance_transform(i,t)
			mm.set_instance_custom_data(i,Color(fposmod(t.origin.x*.37,1.),fposmod(t.origin.z*.41,1.),0,1))
		var node:=MultiMeshInstance3D.new();node.position=at;node.multimesh=mm
		node.layers=1;node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.name='LeveeGrove_%d_%d_%d'%[key.x,key.y,key.z]
		group.add_child(node)
	return true

## Called by this map's _photoreal_air override AFTER its super, so the shared
## WeatherLook learns the actual panorama, lighting and water before first tick.
## No game clock/night multiplier is set here.
static func sky(world, env:Environment, options:Dictionary) -> void:
	var photo:=load(DIR+'autumn_field_puresky_2k.hdr') as Texture2D
	if photo==null: push_error('Caddo HDR sky missing');return
	var material:=PanoramaSkyMaterial.new()
	material.panorama=photo
	material.energy_multiplier=float(options.get('sky_energy',1.00))
	env.sky.sky_material=material
	env.sky_rotation=Vector3(0.,deg_to_rad(SKY_YAW),0.)
	env.ambient_light_source=Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution=.86
	env.ambient_light_color=Color('c6d0c8')
	env.ambient_light_energy=float(options.get('bayou_bounce',1.48))
	# Shaded bark keeps its grooves readable without flattening the sunlit wood.
	env.ssao_intensity=minf(env.ssao_intensity,1.0)
	env.ssil_intensity=maxf(env.ssil_intensity,2.0)
	env.reflected_light_source=Environment.REFLECTION_SOURCE_SKY
	env.fog_light_color=Color('c5d0ca')
	env.volumetric_fog_albedo=env.fog_light_color
	world.sun.rotation_degrees=Vector3(-SUN_ELEVATION,SUN_YAW,0)
	world.sun.light_color=Color('fff0dc')
	var compass:=world.get_node_or_null('CaddoSkyCompass') as SkyCompass
	if compass==null:
		compass=SkyCompass.new();compass.name='CaddoSkyCompass'
		compass.process_priority=1 # after the default-priority weather component
		compass.environment=env;compass.light=world.sun;compass.offset=deg_to_rad(SKY_YAW-SUN_YAW)
		world.add_child(compass)
	else:
		compass.environment=env;compass.light=world.sun;compass.offset=deg_to_rad(SKY_YAW-SUN_YAW)

## The sunlit channel reflects the actual sky, and the shaded cypress stand
## reflects itself. Tea colour belongs to the body, not a brown tint on the sky.
static func water_finish(water:MeshInstance3D) -> void:
	if water==null or not water.material_override is ShaderMaterial: return
	var mat:=water.material_override as ShaderMaterial
	mat.set_shader_parameter('lake',1.85)
	mat.set_shader_parameter('mirror_wobble',.022)
	mat.set_shader_parameter('roughness',.072)
	mat.set_shader_parameter('absorb',Vector3(.36,.41,.80))
	mat.set_shader_parameter('refraction',.075)
	mat.set_shader_parameter('silt',.54)
	# Leaves an eighth of a pixel wide: the small mirror needs its samples to
	# show crowns with air in them, not solid blots.
	var glass:=water.get_parent()
	if glass!=null and glass.get('reflection') is SubViewport: glass.reflection.msaa_3d=Viewport.MSAA_4X

## Call once after weather(air), instead of the generic mountain strip.
## Returns false without attaching a partially built scene if a PCK is bad.
static func build(world:Node3D) -> bool:
	if world.get_node_or_null('CaddoFloodplain')!=null: return true
	var im:=_image()
	if im==null or im.get_size()!=Vector2i(257,257):
		push_error('Caddo floodplain data missing');return false
	var group:=Node3D.new();group.name='CaddoFloodplain'
	var rows:=stands(world,im)
	if not _plant(world,group,rows): group.free();push_error('Caddo floodplain mesh missing');return false
	_apron(world,im,group,_soil())
	world.add_child(group)
	return true
