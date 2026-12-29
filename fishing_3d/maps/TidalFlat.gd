extends 'res://maps/MapBase.gd'
## 노을 갯골: a tidal creek winding out across a West Sea mudflat on a clear
## evening late in October, at mid tide. The angler stands on the concrete
## apron of a small sluice in the sea dike, at the head of the creek, and casts
## down the channel into the low sun. The mud comes down to the water in soft
## steps, cut by runnels that branch back into the flat; ripple marks and crab
## holes cover it and every hollow keeps a film of water with the sky in it.
## Red seepweed lies in broken patches along the dike with islands of dry reed
## among it, rows of old stakes carry torn nets, two boats lie heeled on the
## mud waiting for the flood, and low hills stand far off in the haze.
## Shorebirds on passage work the water's edge; crabs and mudskippers go down
## their holes when somebody comes.

const Shape:=preload('res://maps/photoreal/TidalShape.gd')
const Works:=preload('res://maps/photoreal/TidalWorks.gd')
const Plants:=preload('res://maps/photoreal/TidalPlants.gd')
const Weir:=preload('res://scripts/fishing/Weir.gd')
## The stone weir is put in the creek's east bank by the terrain rule
## (scripts/fishing/Weir.gd). Tests and A/B timing set this false before the
## place is built to leave it out.
var place_weir:=true
var _weir=null

## The creek's head under the apron, and where the flats meet the open sea.
const HEAD_Z:=20.0
const SEA_Z:=-150.0
## The sluice apron the angler stands on.
const FRONT:=17.0
const APRON_TOP:=1.1
## The dike crest behind the apron.
const DIKE_TOP:=3.2
## By day the lamp rises with the painted sun and takes daylight's colour (its
## base is the low evening sun, so WeatherLook's shared day fix leaves it
## orange here), the sky fill on the mud drops to a neutral fill, and the
## sky's ambient light is held down so the sun, not blue sky light, gives the
## mud its grey-brown colour. The day's thinner air comes from WeatherLook.
const DAY_SUN_UP:=33.0
const DAY_SUN_COLOUR:=Color(0.99, 0.94, 0.87)
const DAY_AMBIENT:=0.55
const DAY_SKY_AMBIENT:=0.42
const DAY_FILL:=Vector3(0.13, 0.125, 0.115)
## The lamp's bearing. The sun is painted on the same bearing, lower: a lamp
## as low as an evening sun would lose every shadow that ties things down.
const SUN_YAW:=230.0

func _init():
	super()
	process_priority=1 # after WeatherLook, so the day lamp and sky fill are set last
	walk_radius=60.0
	# The hills across the bay stand far past the usual view.
	view_far=5200.0

## Centre line of the creek, meandering more as it nears the sea, 0 at the head.
static func cx(z:float)->float: return Shape.cx(z)
## Half width of the creek: narrow at the sluice, opening seaward.
static func half_width(z:float)->float: return Shape.half_width(z)
## Signed distance from the creek's bank, water negative; the head is rounded.
static func creek(x:float,z:float)->float: return Shape.creek(x,z)
static func shore_at(x:float,z:float)->float: return Shape.shore(x,z)

func shore(x,z): return Shape.shore(x,z)
func height(x,z):
	var h:float=Shape.height(x,z)
	return (Weir.pool_ground(h,x,z) if place_weir else h) - _tide_rise
## The angler's [E] at the stone weir: a fallen stone put back, or a fish scooped.
func place_e(player):
	return _weir!=null and _weir.use_e(player)
## Lake hands the tidal flat its save path and clock on arrival.
func bind_weir(save_path:String,clock,day:=-1)->void:
	if _weir!=null: _weir.bind(save_path,clock,day)
	_tide_bind_clock(clock,day)

## Only the plain look reads this: the photoreal mud colours itself.
func ground_color(x,z)->Color:
	var d:=shore_at(x,z)
	if scanned: return Color(1,1,1,0)
	if d<0.0: return Color(Color('5a5045'),0)
	var wet:=Color('5f564b').lerp(Color('857766'),smoothstep(0.0,40.0,d)).lerp(Color('8e4a3c'),Shape.marsh(x,z)*.6)
	return Color(wet,smoothstep(22.0,26.0,z))

func spawn()->Dictionary:
	return {'position':Vector3(0,APRON_TOP+.04-_tide_rise,19.2),'yaw':0.0,'pitch':-.14}
func reset_point()->Dictionary:
	return spawn()
func cast_blocked(target:Vector3)->bool:
	# Under the apron and against the sluice wall. What lies on the flat never
	# sits on castable water.
	return absf(target.x)<3.6 and target.z>FRONT-.5
func ambience()->Dictionary:
	return {'birds':-22.0,'wind':-20.0,'shore':-14.0,
		'birds_stream':'res://maps/audio/gulls.ogg','shore_stream':'res://maps/audio/lapping.ogg'}

## The terrain mesh's own heights, row by row, once it is laid.
var _level:=PackedFloat32Array()
func drawn_height(x:float,z:float)->float:
	if _level.is_empty(): return super.drawn_height(x,z) - _tide_rise
	var row:=roundi(_ground_half*2.0/_ground_step)+1
	var fx:=clampf((x+_ground_half)/_ground_step,0.0,row-1.001)
	var fz:=clampf((z+_ground_half)/_ground_step,0.0,row-1.001)
	var i:=int(fz)*row+int(fx)
	var u:=fx-floorf(fx)
	var w:=fz-floorf(fz)
	var a:=_level[i]
	var d:=_level[i+row+1]
	if u>=w: return a+u*(_level[i+1]-a)+w*(d-_level[i+1]) - _tide_rise
	return a+w*(_level[i+row]-a)+u*(d-_level[i+row]) - _tide_rise

func build():
	Props.bind_place(self)
	_seed_construction(52101)
	set_wind(Vector2(.7,.7),.45)
	terrain()
	Works.build(self)
	if place_weir:
		_weir=preload('res://maps/TidalWeir.gd').new()
		_weir.name='TidalWeir'
		add_child(_weir)
		_weir.setup(self)
	if scanned: Plants.build(self)
	var env:Environment=weather({'sky_light':true,
		'horizon':Vector3(1.0,.62,.34),'zenith':Vector3(.26,.34,.58),
		'cloud_light':Vector3(1.0,.68,.42),'cloud_dark':Vector3(.34,.32,.40),'cover':Vector2(.24,.58),
		'ambient':Color('c4ab92'),'ambient_energy':.55,
		'fog':.0050,'fog_sky':.52,'fog_color':Color('c09a84'),'sun_scatter':.16,
		'sun_angle':Vector3(-10,SUN_YAW,0),'sun_color':Color('ffb26a'),'sun_energy':1.9,
		'deep':Vector3(.04,.05,.05),'shallow':Vector3(.08,.08,.075),
		'reflect_far':Vector3(.90,.64,.42),'reflect_near':Vector3(.3,.3,.31),
		'murk':.6,'clarity':.15,'water_size':6400.0,
		'tonemap':Environment.TONE_MAPPER_FILMIC,'exposure':1.02,'white':5.0,'bloom':.3,'bloom_threshold':.9,
		'mirror_far':5200.0,
	})
	_env=env
	_sun_base=sun.light_color
	_fill_energy=env.ambient_light_energy
	_sky_contribution=env.ambient_light_sky_contribution
	if scanned: _evening(env)
	life()
	if scanned: _night_lamps()
	_shadow_atlas=4096
	var had:=get_child_count()
	waterside_kit()
	# The kit's tufts are midsummer green; here the year is nearly out.
	var cut:={}
	for i in range(had,get_child_count()):
		if get_child(i) is GeometryInstance3D:
			var gi:=get_child(i) as GeometryInstance3D
			gi.set_instance_shader_parameter('season',.9)
			gi.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			# The scanned MultiMesh tufts are replaced by own_tufts below, in
			# this same detached build; its new skin never reads this material.
			# Do not enumerate shader properties to duplicate an unused skin.
			if scanned and gi is MultiMeshInstance3D and _shipped_bake(): continue
			var gm:Material=gi.material_override
			if gm==null and gi is MultiMeshInstance3D and (gi as MultiMeshInstance3D).multimesh.mesh!=null:
				gm=(gi as MultiMeshInstance3D).multimesh.mesh.surface_get_material(0)
			if gm is ShaderMaterial and (gm as ShaderMaterial).shader!=null and (gm as ShaderMaterial).shader.resource_path.ends_with('NatureFoliage.gdshader'):
				if not cut.has(gm):
					var fm:ShaderMaterial=(gm as ShaderMaterial).duplicate() as ShaderMaterial
					fm.set_shader_parameter('tide_cut',.06)
					cut[gm]=fm
				gi.material_override=cut[gm]
	if scanned:
		Plants.own_tufts(self,get_children().slice(had))
		preload('res://maps/photoreal/TidalMud.gd').settle(_mud)
	Props.release()
	wade=.48
	if scanned: load('res://maps/TidalWorms.gd').prime(self)
	_tide_bind()

## The shipped shader graph is known for these inherited builders. A source or
## modified/include-mismatched shader still uses MapBase's actual uniform list.
## Hashing Shader.code and ShaderInclude.code is CPU-only; it must not ask the
## renderer to enumerate the uniform list just to find swell_time.
const SHADED_PROOFS:={
	'res://maps/Ground.gdshader':['182728c88d192ef4448108a5158ff19e29d818eb6cd4ec30dac6514c405013b1',true,['res://maps/photoreal/GroundRelief.gdshaderinc','res://maps/Swell.gdshaderinc','res://maps/Swash.gdshaderinc']],
	'res://maps/Blade.gdshader':['89b2429de005c457cdd604e80f7e975fa4b651f8a7dc54508b193a61e5feca29',false,['res://maps/Wind.gdshaderinc']],
	'res://maps/Gull.gdshader':['6f49952e9c43bfab95d8cc4856e25c5f1eb4e81a31e303051f97dad9679e829a',false,[]],
	'res://maps/Flag.gdshader':['0774128bdf8ad96a0a404091fe326df5b2128f6b8931c836af5f8e84474f9053',false,['res://maps/Wind.gdshaderinc']],
	'res://maps/Ripple.gdshader':['65ad18ff5c2660f0b70e49a86850a4a2a8806327b8c9cee65fc5e62952a5134f',false,[]],
	'res://maps/Leaf.gdshader':['647434f6e06e97973b0d677bc3426cf9c947b9e3860b51020aab39eaa572fde1',false,['res://maps/Wind.gdshaderinc']],
	'res://maps/Glow.gdshader':['15dae7c61f630e4b82476662ed3290533aea5078668baeec75f0273a131ceef0',false,[]]}
const SHADED_INCLUDES:={
	'res://maps/photoreal/GroundRelief.gdshaderinc':'7d41edb63df3100eabea8452523a32ec8f37b5d6b5e3d5b5df6d8a783da7a120',
	'res://maps/Swell.gdshaderinc':'de6f1fd338b13b47b30f83857c952fe3a494988b15315d55f67e625436c73c36',
	'res://maps/Swash.gdshaderinc':'ea442bd38f6792313b595986a8a83c08e4706a0ec7329aa89b2a1437c0c3e15f',
	'res://maps/Wind.gdshaderinc':'8c99ae72fd2ce88066abef0562ab3570722fdbdefd1d4817cdd7b5a05e77700f'}

func _shipped_bake()->bool:
	return bake!=null and not bake.parts.is_empty() and not FileAccess.file_exists((get_script() as Script).resource_path)

func shaded(path:String,params:={})->ShaderMaterial:
	if not _shipped_bake() or not SHADED_PROOFS.has(path):
		return super.shaded(path,params)
	var proof:Array=SHADED_PROOFS[path]
	var shader:=load(path) as Shader
	if shader==null or shader.code.replace('\r\n','\n').sha256_text()!=proof[0]: return super.shaded(path,params)
	for inc_path:String in proof[2]:
		if not ResourceLoader.exists(inc_path): return super.shaded(path,params)
		var inc:=load(inc_path) as ShaderInclude
		if inc==null or inc.code.replace('\r\n','\n').sha256_text()!=SHADED_INCLUDES[inc_path]: return super.shaded(path,params)
	var m:=ShaderMaterial.new()
	m.shader=shader
	for k in params: m.set_shader_parameter(k,params[k])
	if proof[1]:
		m.set_shader_parameter('swell_time',_clock)
		_swell_mats.append(m)
	return m

## The ground, on its own so the kit sheet (tools/scenery/place_kit_preview.gd)
## can lay it as the game does.
func terrain():
	if scanned:
		Shape.lay(keep('runnels',func()->Array: return Shape.work_out(true)))
		Shape.lay_rills(keep('rills',func()->Array: return Shape.rills_made()))
		Shape.lay_flat_n(keep('flat_n',func()->Array: return Shape.flat_n_made()))
	noise.seed=5210
	noise.frequency=.05
	var land:MeshInstance3D=ground(400 if scanned else 200,.6 if scanned else 1.2,preload('res://assets/materials/brown_mud_leaves_01_diff.webp'),preload('res://assets/materials/brown_mud_leaves_01_nor.webp'),.22,.45,
		[preload('res://assets/materials/brown_mud_leaves_01_diff.webp'),preload('res://assets/materials/brown_mud_leaves_01_nor.webp'),.3,1.1])
	for v:Vector3 in _land_points: _level.append(v.y)
	if place_weir: _weir_floor()
	if not scanned: return
	_mud=preload('res://maps/photoreal/TidalMud.gd').dress(land)
	_swell_mats.append(_mud)
	_shore_ground()
	_clip_mirror()
	preload('res://maps/photoreal/TidalMud.gd').new().setup(self,_mud)


## The coarse ground mesh cannot follow the weir's narrow pool and crescent
## underfoot; a fine collision-only sheet over the ring gives the walker the
## same 5 mm floor as height().
func _weir_floor()->void:
	if _land==null: return
	const STEP:=0.20
	const HALF:=10.2
	# Cut the coarse collision away inside this square first: an interpolated
	# coarse triangle 6 cm above the fine pocket would win every downward ray.
	for c in _land.get_children():
		if c is StaticBody3D:
			for ch in c.get_children():
				if ch is CollisionShape3D:
					var cs := (ch as CollisionShape3D).shape
					if cs is ConcavePolygonShape3D:
						var old := (cs as ConcavePolygonShape3D).get_faces()
						# The runs of corners that stay, start and end in turn.
						var runs:PackedInt32Array=keep('weir_cut',func()->PackedInt32Array:
							var out:=PackedInt32Array()
							for t in range(0, old.size(), 3):
								var cen := (old[t] + old[t + 1] + old[t + 2]) / 3.0
								if absf(cen.x - Shape.WEIR_AT.x) <= HALF - 0.2 and absf(cen.z - Shape.WEIR_AT.y) <= HALF - 0.2: continue
								if out.is_empty() or out[-1]!=t: out.append_array([t,t])
								out[-1]=t+3
							return out)
						var kept := PackedVector3Array()
						for r in range(0,runs.size(),2): kept.append_array(old.slice(runs[r],runs[r+1]))
						(cs as ConcavePolygonShape3D).set_faces(kept)
	var n:=int(HALF*2.0/STEP)
	var verts:PackedVector3Array=keep('weir_floor',func()->PackedVector3Array:
		var out:=PackedVector3Array()
		for j in n+1:
			for i in n+1:
				var x:=Shape.WEIR_AT.x-HALF+float(i)*STEP
				var z:=Shape.WEIR_AT.y-HALF+float(j)*STEP
				out.append(Vector3(x,float(height(x,z)),z))
		return out)
	var idx:=PackedInt32Array()
	var row:=n+1
	for j in n:
		for i in n:
			var a:=j*row+i
			idx.append_array([a,a+row,a+1,a+1,a+row,a+row+1])
	var arr:=[]
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX]=verts
	arr[Mesh.ARRAY_INDEX]=idx
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
	var patch:=MeshInstance3D.new()
	patch.name="TidalFlat_weir_floor"
	patch.mesh=mesh
	patch.visible=false
	_land.add_child(patch)
	# The collision-only grid already has its CPU positions and topology.
	# Do not ask the renderer to reconstruct the same triangles from its RID.
	# Match TriangleMesh::create's 0.1 mm vertex lattice; the collision and
	# visual surfaces remain distinct and the vertices read from the bake unchanged.
	var snapped:=PackedVector3Array()
	snapped.resize(verts.size())
	for k in verts.size(): snapped[k]=verts[k].snappedf(0.0001)
	var faces:=PackedVector3Array()
	faces.resize(idx.size())
	for k in idx.size():
		faces[k]=snapped[idx[k]]
	var surface:=ConcavePolygonShape3D.new()
	surface.backface_collision=true
	surface.set_faces(faces)
	var body:=StaticBody3D.new()
	var collider:=CollisionShape3D.new()
	collider.shape=surface
	body.add_child(collider)
	patch.add_child(body)

# --- The evening ---------------------------------------------------------------

var _mud:ShaderMaterial
var _sky:ShaderMaterial
var _env:Environment
var _sun_base:=Color.WHITE
var _fill_energy:=0.0
var _sky_contribution:=0.0
var _far:Array[ShaderMaterial]=[]
var _hour:={'noon':0.0,'dark':0.0}
var _goal:={'noon':0.0,'dark':0.0}
var _told:=[]
## Which way the painted sun stands: on the lamp's bearing, low by dusk and at
## dawn, high by day.
func _sun_way()->Vector3:
	var lamp:=Basis.from_euler(sun.rotation).z
	if _hour.dark>0.5: return lamp.normalized()
	var up:=deg_to_rad(lerpf(9.5,33.0,_hour.noon))
	return (Vector3(lamp.x,0,lamp.z).normalized()*cos(up)+Vector3.UP*sin(up)).normalized()

func _evening(env:Environment)->void:
	_sky=ShaderMaterial.new()
	_sky.shader=load('res://maps/photoreal/TidalSky.gdshader')
	env.sky.sky_material=_sky
	skies._sky=_sky
	_view_msaa=Viewport.MSAA_2X
	# The painted sun throws its own light on the water and the wet mud.
	sun.light_specular=0.0
	var m:ShaderMaterial=water.material_override
	# Silt in suspension: it takes every colour nearly alike, blue most, and
	# below a hand's depth of water it hides the bed altogether.
	m.set_shader_parameter('absorb',Vector3(1.3,1.45,1.8))
	m.set_shader_parameter('clarity',.11)
	m.set_shader_parameter('silt',1.4)
	m.set_shader_parameter('lake',2.4)
	m.set_shader_parameter('chop',1.5)
	m.set_shader_parameter('rise_broken',1.0)
	# The same sky lies on it over the shelf as over the channel.
	m.set_shader_parameter('shallow_mirror',1.0)
	m.set_shader_parameter('shallow_fade',.36)
	# Steep stone faces cut the edge to a crisp line; only flat mud keeps the
	# broad shallow fade. The meniscus gives a faint ripple line at the wall.
	m.set_shader_parameter('edge_steep',1.0)
	m.set_shader_parameter('meniscus',.65)
	m.set_shader_parameter('refraction',.012)
	_hills()
	_tell()

## Hills across the bay and islands off the coast: [bearing from the middle in
## degrees clockwise from the sea, distance, length, height, seed, air at the
## foot and at the crest]. Three layers deep: dark forested ridges a kilometre
## or so off, low islands beyond the creek's mouth, middle shoulders, and the
## faintest ranges almost lost in the sky.
const HILLS:=[
	# Nearest forested ridges: low and far apart, so the sea shows between them.
	[-38.0,1260.0,1200.0,34.0,65,.44,.30],[36.0,1180.0,1100.0,30.0,67,.44,.30],[76.0,1040.0,900.0,36.0,69,.48,.34],[-82.0,1120.0,1000.0,32.0,71,.48,.34],
	[-116.0,1040.0,900.0,38.0,73,.50,.36],[132.0,1000.0,850.0,34.0,75,.50,.36],[170.0,1160.0,1000.0,40.0,77,.48,.34],[-152.0,1240.0,900.0,42.0,79,.52,.40],
	# Low flat islands off the mouth of the creek.
	[3.0,560.0,210.0,10.0,87,.38,.28],[-8.0,660.0,240.0,11.0,81,.40,.30],[12.0,720.0,300.0,13.0,85,.42,.32],[-19.0,640.0,220.0,9.5,83,.40,.30],
	# Middle shoulders behind them.
	[-34.0,2050.0,1700.0,52.0,3,.76,.62],[56.0,1900.0,1500.0,54.0,29,.76,.60],[-62.0,2600.0,1800.0,62.0,7,.82,.68],[-92.0,1700.0,1300.0,48.0,31,.78,.64],[84.0,1900.0,1300.0,50.0,37,.78,.64],[118.0,1650.0,1100.0,46.0,47,.78,.64],[150.0,1750.0,1300.0,56.0,43,.76,.60],[-124.0,1850.0,1300.0,60.0,41,.76,.60],
	# Farthest ranges, nearly the colour of the sky.
	[33.0,3500.0,1400.0,38.0,13,.94,.86],[9.0,4100.0,700.0,26.0,17,.96,.90],[-20.0,2700.0,560.0,17.0,11,.90,.78],[-168.0,2600.0,1600.0,58.0,53,.88,.72]]
func _hills()->void:
	for r:Array in HILLS:
		var o:=MeshInstance3D.new()
		o.mesh=Works.ridge(r[2],r[3],r[4])
		var a:=deg_to_rad(r[0])
		o.position=Vector3(sin(a)*r[1],-2.0,-cos(a)*r[1])
		o.rotation.y=-a
		o.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var m:=ShaderMaterial.new()
		m.shader=load('res://maps/photoreal/TidalFar.gdshader')
		m.set_shader_parameter('air',Vector2(r[5],r[6]))
		m.set_shader_parameter('crest',r[3])
		o.material_override=m
		add_child(o)
		_far.append(m)

var _night_lights:Node3D
var _boat_lamp:OmniLight3D

## Lights across the water: the far village on the opposite shore (six to ten
## warm and white globes with a weak reflection on the tide) and a lamp left
## burning aboard the stranded boat.
func _night_lamps()->void:
	_night_lights=Node3D.new(); _night_lights.name='TidalNightLights'; _night_lights.visible=false
	add_child(_night_lights)
	var rng:=RandomNumberGenerator.new(); rng.seed=22871
	var globe:=SphereMesh.new(); globe.radius=1.0; globe.height=2.0; globe.radial_segments=10; globe.rings=5
	# Three hamlets on the far shore, two or three lamps each, at different
	# heights and brightness, with long weak reflections down the water.
	var groups:Array=[[Vector2(-45.0,-154.0),3],[Vector2(-4.0,-158.0),2],[Vector2(40.0,-153.0),3]]
	var li:=0
	for g:Array in groups:
		var centre:Vector2=g[0]
		for k in int(g[1]):
			li+=1
			var at:Vector2=centre+Vector2((k-0.5*(int(g[1])-1))*5.4+rng.randf_range(-1.2,1.2),rng.randf_range(-3.0,3.0))
			var warm:=li%3!=2
			var col:=Color('ffb765') if warm else Color('ffe9cc')
			var rad:=rng.randf_range(.18,.32)
			var bright:=rng.randf_range(2.4,4.8)
			var bulb:=MeshInstance3D.new(); bulb.mesh=globe
			var bm:=StandardMaterial3D.new(); bm.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
			bm.albedo_color=col*bright; bm.disable_fog=true
			bulb.material_override=bm
			bulb.position=Vector3(at.x,1.9+rng.randf_range(.0,2.2),at.y)
			bulb.scale=Vector3.ONE*rad
			bulb.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_night_lights.add_child(bulb)
			var refl:=QuadMesh.new(); refl.size=Vector2(rad*3.4,rng.randf_range(28.0,46.0))
			var rm:=StandardMaterial3D.new(); rm.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
			rm.albedo_color=Color(col.r,col.g,col.b,.28); rm.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
			rm.blend_mode=BaseMaterial3D.BLEND_MODE_ADD; rm.disable_fog=true; rm.cull_mode=BaseMaterial3D.CULL_DISABLED
			refl.material=rm
			var mi:=MeshInstance3D.new(); mi.mesh=refl
			mi.rotation.x=-PI*.5
			mi.position=Vector3(at.x,.06,at.y+refl.size.y*.5+1.0)
			mi.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_night_lights.add_child(mi)
	# A warm lamp left on aboard the big boat.
	var berth:Vector2=Shape.berth(0)
	var by:=Shape.height(berth.x,berth.y)+2.25
	var lamp_mesh:=SphereMesh.new(); lamp_mesh.radius=.09; lamp_mesh.height=.18; lamp_mesh.radial_segments=10; lamp_mesh.rings=4
	var lm:=StandardMaterial3D.new(); lm.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	lm.albedo_color=Color('ffd28a')*5.5; lm.disable_fog=true
	var bulb2:=MeshInstance3D.new(); bulb2.mesh=lamp_mesh; bulb2.material_override=lm
	bulb2.position=Vector3(berth.x,by,berth.y); bulb2.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_night_lights.add_child(bulb2)
	_boat_lamp=OmniLight3D.new(); _boat_lamp.position=Vector3(berth.x,by+.1,berth.y)
	_boat_lamp.light_color=Color('ffc887'); _boat_lamp.omni_range=9.0; _boat_lamp.shadow_enabled=false
	_boat_lamp.light_energy=0.0
	add_child(_boat_lamp)

## Hands the hour on: the sky's own numbers to the hills, and the sun as it is
## painted to whatever shines.
func _tell()->void:
	var to:=_sun_way()
	for m:ShaderMaterial in [_sky]+_far:
		m.set_shader_parameter('sun_to',to)
		for k in _hour: m.set_shader_parameter(k,_hour[k])
	for m in _far:
		for k in ['energy','tint','deck','deck_colour','glow','glow_to']:
			var v:Variant=_sky.get_shader_parameter(k)
			if v!=null: m.set_shader_parameter(k,v)
	var now:Dictionary=skies.now
	var clear:float=clampf(1.0-now.deck*1.15,0.0,1.0)*now.sky
	var day_light:Vector3=Vector3(1.0,.56,.26).lerp(Vector3(1.0,.90,.78),_hour.noon)*clear*(1.0-_hour.dark)
	# The moon lays its own path on the water and the wet mud.
	var moon_light:Vector3=Vector3(.56,.68,.95)*clear*_hour.dark*1.7
	var light:Vector3=day_light+moon_light
	_mud.set_shader_parameter('sun_to',to)
	_mud.set_shader_parameter('sun_glint',(day_light+moon_light*.5*(1.0-.75*_hour.dark))*2.6)
	_mud.set_shader_parameter('sky_fill',Vector3(.34,.36,.46).lerp(DAY_FILL,_hour.noon)*(1.0-.93*_hour.dark)*now.sky + Vector3(.42,.50,.64)*_hour.dark*1.75)
	# By day the lamp rises with the painted sun and whitens, and the blue sky
	# ambient is held back, so direct daylight rather than sky fill colours the
	# mud grey-brown. (WeatherLook is left as it is; this map only overrides its
	# own lamp and environment for the day.)
	if _hour.noon>0.0:
		# WeatherLook leaves the lamp at the evening's ten degrees and (its own
		# base being the low orange sun) orange at noon; by day it rises with
		# the painted sun and takes daylight's colour.
		var turn:Vector3=sun.rotation_degrees
		turn.x=-lerpf(9.5,DAY_SUN_UP,_hour.noon)
		sun.rotation_degrees=turn
		sun.light_color=Color(_sun_base*now.warm).lerp(DAY_SUN_COLOUR,_hour.noon)
	if _env!=null:
		# More of the ambient comes from the warm ground colour and less from
		# the blue sky by day; at dusk the place's own 0.9 sky share stands.
		_env.ambient_light_sky_contribution=lerpf(_sky_contribution,DAY_SKY_AMBIENT,_hour.noon)
		if _hour.noon>0.0:
			var fill:float=float(_fill_energy)*float(now.sky)*lerpf(.55,1.0,minf(1.0,float(now.sun)))*lerpf(1.0,1.0/maxf(float(now.dome),.1),_env.ambient_light_sky_contribution)
			_env.ambient_light_energy=fill*lerpf(1.0,DAY_AMBIENT,_hour.noon)
	_mud.set_shader_parameter('night_wet',_hour.dark)
	_mud.set_shader_parameter('day_k',_hour.noon)
	_mud.set_shader_parameter('sky_horizon', Vector3(1.0,.62,.34).lerp(Vector3(.76,.84,.92),_hour.noon)*(1.0-_hour.dark)*float(now.sky) + Vector3(.10,.14,.22)*_hour.dark)
	_mud.set_shader_parameter('sky_zenith', Vector3(.26,.34,.58).lerp(Vector3(.34,.50,.80),_hour.noon)*(1.0-_hour.dark)*float(now.sky) + Vector3(.035,.050,.085)*_hour.dark)
	# Silt throws back the light it gets: at night that is little, and barely
	# blue. The creek and the weir pool keep the same dim muddy water body,
	# with the night sky only in their reflection.
	var lit:Dictionary=look.air
	for k in ['deep','shallow']:
		var c:Vector3=_shader_value(lit[k])
		# Night water keeps a dim navy sky below the moon, not a black hole;
		# this follows the other places' night water rather than crushing it.
		var night_c:=Vector3(.160,.165,.195)
		water.material_override.set_shader_parameter(k,c.lerp(night_c,_hour.dark))
	water.material_override.set_shader_parameter('shore_foam',0.0)
	water.material_override.set_shader_parameter('glint_to',to)
	water.material_override.set_shader_parameter('glint',(day_light+moon_light*(1.0-.75*_hour.dark))*2.2)
	# By night the lake's quiet wavelets are stirred into finer chop, so the
	# moon's path breaks into glitter rather than one bright blade, and the
	# glint fades across the last few centimetres of water at the wet edge.
	water.material_override.set_shader_parameter('chop',lerpf(1.5,7.0,_hour.dark))
	water.material_override.set_shader_parameter('glint_thin',_hour.dark)
	water.material_override.set_shader_parameter('glint_sparkle',_hour.dark*.85)
	# By day the sun's glint breaks over the ripple crests instead of one
	# smooth sheet; at night the moon's own sparkle above takes over.
	water.material_override.set_shader_parameter('glint_break',1.0-_hour.dark)
	# WeatherLook already turns the mirror tint for the hour; the water keeps
	# its night sky rather than being darkened to black here.
	if _night_lights!=null: _night_lights.visible=_hour.dark>.05
	if _boat_lamp!=null: _boat_lamp.light_energy=_hour.dark*3.2
	if living!=null and living.has_method('set_night'): living.set_night(_hour.dark>.5)

var living
func hear(period:String,weather_id:String,rod_tip:=Vector3.INF)->void:
	super.hear(period,weather_id,rod_tip)
	if living!=null: living.hear(period,weather_id)
	if _sky==null: return
	_goal={'noon':1.0 if period=='day' else 0.0,'dark':1.0 if period=='night' else 0.0}
	if _told.is_empty(): _hour=_goal.duplicate()
func heard(period:String,weather_id:String)->PackedStringArray:
	return living.heard(period,weather_id) if living!=null else PackedStringArray()

func _process(dt):
	super._process(dt)
	_tide_tick(dt)
	if _sky==null: return
	for k in _hour: _hour[k]=move_toward(lerpf(_hour[k],_goal[k],1.0-exp(-minf(dt,.1)/5.0)),_goal[k],dt*.004)
	var state:=[_hour.noon,_hour.dark,skies.now.sky,skies.now.deck,sun.rotation.y]
	if state==_told: return
	_told=state
	_tell()

# --- What the nature kit asks (MapBase.waterside_kit) ----------------------------
# Only low salt-marsh tufts, in one or two clumps on each 10 m of the creek's
# upper banks below the sluice, so most of the bank's mud lies bare.
const KIT_FROM:=-24.0
const KIT_TO:=16.0
const KIT_STEP:=10.0
const KIT_ROOM:=4.5
func kit_spot(rng:RandomNumberGenerator,_band:String,d_from:float,d_to:float)->Vector2:
	var d:=rng.randf_range(d_from,d_to)
	var c:=Vector3(KIT_TO,1.0,1.0)
	if not _clumps().is_empty(): c=_kit_clumps[rng.randi()%_kit_clumps.size()]
	var z:=c.x+rng.randf_range(-c.y,c.y)
	return Vector2(cx(z)+c.z*(half_width(z)+d),z)
## The clumps (z of the middle, half its length along the bank, side), fixed by
## the kit's seed, so the sheet and the game lay the same ones.
var _kit_clumps:=PackedVector3Array()
func _clumps()->PackedVector3Array:
	if not _kit_clumps.is_empty() or not look.get('kit') is Dictionary: return _kit_clumps
	var r=RandomNumberGenerator.new()
	r.seed=int(look.kit.get('seed',1))+1
	for side in [-1.0,1.0]:
		var top:=KIT_TO
		while top>KIT_FROM+.5:
			var n:=1 if r.randf()<.5 else 2
			var share:=KIT_STEP/n
			for i in n:
				var half:float=r.randf_range(.7,.9) if n==1 else r.randf_range(.45,.5)
				var mid:float=top-share*(i+.5)
				var slack:=maxf(share*.5-half-.3,0.0)
				_kit_clumps.append(Vector3(mid+r.randf_range(-slack,slack),half,side))
			top-=KIT_STEP
	return _kit_clumps
## Each 10 m of bank (one side) keeps at least KIT_BARE of its mud bare: the
## tufts' footprints may cover at most the rest of 10 m by KIT_BAND.
const KIT_BAND:=1.7
const KIT_BARE:=.8
var _kit_used:={}
func kit_keep(piece:String,at:Vector2,scale:float)->bool:
	var p:Dictionary=load('res://maps/photoreal/NatureKit.gd').kit().get('pieces',{}).get(piece,{})
	if p.is_empty(): return true
	var area:=PI*.25*(float(p.max[0])-float(p.min[0]))*(float(p.max[2])-float(p.min[2]))*scale*scale
	var cell:=Vector2i(int(signf(at.x-cx(at.y))),floori((KIT_TO-at.y)/KIT_STEP))
	var used:float=_kit_used.get(cell,0.0)
	if used+area>KIT_STEP*KIT_BAND*(1.0-KIT_BARE): return false
	_kit_used[cell]=used+area
	# The weir's pool and the ring of mud under its stones and fallen spills
	# are bare of tufts; a rejected cell keeps its share used either way, so
	# the rest of the cover keeps its places. TidalPlants holds the same ring
	# for its seepweed, reeds and swards.
	if place_weir:
		if Weir.in_pool(at.x,at.y,.35): return false
		if Vector2(at.x-Weir.SITE.x,at.y-Weir.SITE.y).length() < Weir.R_OUT + 3.2: return false
	return true
## Only on the stretch, clear of where the angler stands and of the apron.
## Tall stalks follow the ground itself: firm low mud beside the marsh, off
## dense seepweed, steep slumped banks and the driest crowns.
func kit_clear(x:float,z:float,margin:float)->bool:
	if z<KIT_FROM or z>KIT_TO: return false
	# On mud the tide has left, not on the shelf under water or down a runnel.
	var h: float = Shape.height(x,z)
	if h<.075 or h>.215 or Shape.cut(x,z)>.03: return false
	if Shape.marsh(x,z)>.28: return false
	# Nothing tall on a steep bank face or standing in a hollow that holds water.
	var dx := absf(float(Shape.height(x+.6,z))-float(Shape.height(x-.6,z)))
	var dz := absf(float(Shape.height(x,z+.6))-float(Shape.height(x,z-.6)))
	if dx>.15 or dz>.15: return false
	if Shape.pool_field.size()>0 and _pool_above(x,z)>.012: return false
	var stand:Dictionary=spawn()
	if Vector2(x-stand.position.x,z-stand.position.z).length()<KIT_ROOM+margin: return false
	return not (absf(x)<3.6+margin and z>FRONT-.5-margin)
## How far the nearest water sits above the ground at (x,z), zero when dry.
func _pool_above(x:float,z:float)->float:
	var i := clampi(int((x-Shape.RILL_AT.x)/.10),0,1039)
	var j := clampi(int((z-Shape.RILL_AT.y)/.10),0,779)
	return Shape.pool_field[j*1040+i]-Shape.ground_field[j*1040+i]

## What lives here (TidalLife.gd), gulls over the flats and mullet rolling in
## the creek.
func life():
	if ResourceLoader.exists('res://maps/TidalLife.gd'):
		living=load('res://maps/TidalLife.gd').new()
		living.setup(self)
	var gulls=flock(Vector3(-20,26,-70),46,6,1.0,Color('dcdad4'),Color('2a2a2c'),4.2)
	gull_cries(gulls,18.0,50.0,20.0,-6.0)
	fish_rises(scan_rise_spots(70,3.0,-1.2),7.0,.4,Color('6d6a5e'))

# --- Tide level -----------------------------------------------------------------
# The water plane stays at y=0 for every fishing calculation; instead the flat
# (terrain, collision, weir, boardwalk, grass, crabs, holes) is lowered by the
# tide's rise. Floating and water things (water, boats, gulls, fish) stay.
const Tides:=preload('res://scripts/fishing/Tides.gd')
const TIDE_PLACE:='tidal_flat'
const TIDE_STEP:=.001        # at most one millimetre of ground per frame
var _tide_clock=null
var _tide_day:=-1
var _tide_last_min:=-1.0
var _tide_preview:=NAN
var _tide_active:=false
var _tide_snap:=false
var _tide_rise:=0.0
var _tide_inner_lag:=0.0
var _tide_target:=0.0
var _tide_follow:Array=[]

func _tide_bind_clock(clock,day:=-1)->void:
	_tide_clock=clock
	_tide_day=day if day>=0 else floori(Time.get_unix_time_from_datetime_dict(Time.get_date_dict_from_system())/86400.0)
	_tide_last_min=fposmod(float(clock.minute),1440.0) if clock!=null else -1.0
	_tide_preview=NAN
	_tide_active=true
	_tide_snap=true
	_tide_tick(0.0)

func _tide_abs_minute()->float:
	if _tide_clock==null:
		return _tide_preview if is_finite(_tide_preview) else 0.0
	var m:=fposmod(float(_tide_clock.minute),1440.0)
	if _tide_last_min>=0.0 and m+600.0<_tide_last_min: _tide_day+=1
	_tide_last_min=m
	return float(_tide_day)*1440.0+m

## Shows the flat at an exact absolute game minute with no clock (photographs).
func preview_tide_minute(abs_minute:float)->void:
	if not is_finite(abs_minute): return
	_tide_preview=abs_minute
	_tide_active=true
	_tide_snap=true
	_tide_tick(0.0)

## Jumps the ground to the clock's present tide (trials and photographs).
func settle_tide()->void:
	_tide_snap=true
	_tide_tick(0.0)

func tide_rise_now()->float: return _tide_rise
func inner_water_lag()->float: return _tide_inner_lag
## Water levels relative to the ground's base (metres): outside the wall and
## inside it (higher by the trapped lag on the ebb).
func water_level_away()->float: return _tide_rise
func water_level_inside()->float: return _tide_rise + _tide_inner_lag

func _tide_gaps()->int:
	if _weir!=null and _weir.get("_state")!=null: return int((_weir._state as Weir).gap_count())
	return 0

func _tide_tick(dt:float=0.0)->void:
	if not _tide_active: return
	var minute:=_tide_abs_minute()
	var target:=Tides.level_at(TIDE_PLACE,minute)
	var lag_target:=Tides.weir_lag_at(TIDE_PLACE,minute,_tide_gaps())
	if _tide_snap:
		_tide_snap=false
		_tide_rise=target
		_tide_inner_lag=lag_target
	else:
		_tide_rise=move_toward(_tide_rise,target,TIDE_STEP)
		_tide_inner_lag=move_toward(_tide_inner_lag,lag_target,TIDE_STEP)
	_tide_target=target
	_tide_apply()

func _tide_apply()->void:
	for pair: Array in _tide_follow:
		var n: Variant=pair[0]
		if is_instance_valid(n): (n as Node3D).position.y=float(pair[1])-_tide_rise
	if _weir!=null and _weir.has_method('set_tide_rise'):
		_weir.set_tide_rise(_tide_rise)
		_weir.set_inner_lag(_tide_inner_lag)
		if _weir.has_method('set_wet_above'):
			# 6 cm at high, higher after the ebb dries it back down.
			_weir.set_wet_above(.06 + .08 * clampf(1.0 - _tide_rise / .45, 0.0, 1.0))
	if _mud!=null: _mud.set_shader_parameter('tide_rise',_tide_rise)

## The travel sign is built by Lake._arrive after build() has already run
## _tide_bind(), so it is not in _tide_follow. Register the late direct child
## here; its y already includes this tide's rise (spawn() subtracts it), so
## keep the unlowered base and do not take the rise off twice.
func build_travel_sign() -> void:
	super.build_travel_sign()
	var sign_node := get_node_or_null("TravelSign") as Node3D
	if sign_node == null: return
	for pair: Array in _tide_follow:
		if pair[0] == sign_node: return
	sign_node.position.y += _tide_rise
	_tide_follow.append([sign_node, sign_node.position.y])
	sign_node.position.y -= _tide_rise


func _tide_bind()->void:
	_tide_follow.clear()
	var keep:={}
	if water!=null: keep[water]=true
	if reflection!=null: keep[reflection]=true
	for fl: Dictionary in _flocks: keep[fl.get('node')]=true
	for o in _rings: keep[o]=true
	if _jumper!=null: keep[_jumper]=true
	# Water effects, far-shore lamps and the lamp on the floating boat stay at
	# the water plane.
	if _live!=null: keep[_live]=true
	if blocks!=null: keep[blocks]=true
	if _splash_fx!=null: keep[_splash_fx]=true
	if _night_lights!=null: keep[_night_lights]=true
	if _boat_lamp!=null: keep[_boat_lamp]=true
	for c in get_children():
		if c==_weir or keep.has(c): continue
		if not (c is Node3D): continue
		# TidalMud follows the tide in its vertex shader (world height lowered
		# by tide_rise), so its node stays put. The far-sea and dike meshes share
		# that shader and are lowered there; the land mesh (part 0) moves by its
		# node, carrying its collision child.
		if String(c.name) == 'TidalMud': continue
		if c is WorldEnvironment or c is DirectionalLight3D or c is Camera3D or c is SubViewport or c is CanvasLayer or c is Control: continue
		if c.has_meta('tide_stays'): continue
		if c is MeshInstance3D:
			var mm:Variant=(c as MeshInstance3D).material_override
			if mm is ShaderMaterial and (mm as ShaderMaterial).shader!=null and (mm as ShaderMaterial).shader.resource_path.ends_with('TidalFar.gdshader'): continue
			if mm==_mud and c!=_land: continue
		_tide_follow.append([c,(c as Node3D).position.y])
