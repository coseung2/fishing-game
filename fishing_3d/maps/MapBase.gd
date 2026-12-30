extends Node3D
## Shared map contract and building blocks. Every fishing place is a Node3D
## whose surface is y=0 water, a height field, solids for walking and the
## methods below, which Lake, Angling, Hud and Landing read.
##
## Contract (defaults are the Sanbit reservoir's, so it overrides nothing):
##   shore(x,z)       signed metres from the waterline, land positive
##   height(x,z)      ground or bed height; casts need <= -0.12 at the target
##   cast_blocked(p)  water that must not be fished (under a pier, a rock)
##   spawn / reset    where the angler stands and looks on arrival and on R
##   species_weights  relative odds per catalog row, from MapCatalog; [] keeps the old pool
const WaterBlocks := preload('res://maps/WaterBlocks.gd')
const Props=preload('res://assets/Props.gd')
const MapCatalog=preload('res://maps/MapCatalog.gd')
const Spots=preload('res://scripts/fishing/Spots.gd')
const Fidelity=preload('res://maps/Fidelity.gd')
const RockKitScan=preload('res://maps/RockKit.gd')
const BirdHabitat=preload('res://maps/photoreal/BirdHabitat.gd')
const PLANKS=['855841','704d3b','80543b','936447','51362a','432e27','4c3528','855139','72422a','6b4836','634838','614535']
var noise=FastNoiseLite.new()
var mats={}
var trees=[]
var sun=DirectionalLight3D.new()
var water
## The last ground built by ground(), for the waterside wet rim.
var _land:MeshInstance3D
var _land_points:=PackedVector3Array() # The ground mesh's corners.
var reflection=SubViewport.new()
var mirror=Camera3D.new()
## The angler may not walk further than this from the origin.
var walk_radius:=71.0
## How deep the angler may wade, in metres: up to the waist, so that a shallow
## is walked into and a ford is crossed. Deeper water turns the angler back.
var wade:=.85
## Set by MapCatalog.create; the reservoir is also built directly by Lake.
var place_id:='sanbit_reservoir'
## True on the desktop Forward+ tier (see maps/Fidelity.gd). Maps read it to
## swap in scanned surfaces and neutral ground tints; the web never sets it.
var scanned:=Fidelity.photoreal()
## The photoreal tier's water, swapped in for Water.gdshader when scanned.
const REAL_WATER:='res://maps/photoreal/WaterReal.gdshader'
## Photoreal tier: the Poly Haven plants that scenery() sets down, and how
## stiff each one is (the nature kit's cover is 1.2, its trees 5), so they
## bend in the place's wind as the kit's own cover does. Each one wears
## NatureFoliage.gdshader, built from the material it was downloaded with.
## The web keeps them still. root_cluster_01 is deadwood and never moves.
const SWAYING:={'fern_02':1.2,'grass_medium_01':1.0,'grass_medium_02':1.0,'nettle_plant':1.2,
	'weed_plant_02':1.0,'shrub_01':1.6,'shrub_02':2.6,'shrub_03':1.6,'shrub_04':1.6,
	'dandelion_01':1.0}
const FOLIAGE:='res://maps/photoreal/NatureFoliage.gdshader'
## Places whose downloaded plants stay as they are (left untouched on request).
const STILL_PLANTS:=['cypress_bayou']
## The kit's leaf backlight (NatureKit.LEAF_BACKLIGHT): every swaying plant is leaves, so all its faces get it.
const LEAF_GLOW:=Color(0.2,0.24,0.1)
var _sway_mats:={}
## The photoreal look of this place, from maps/photoreal/<place_id>.json
## (written by tools/scenery/produce.py): ground and rock scans, the baked
## tree set and light/fog keys merged into weather(). Empty on the web.
var look:={}
func _enter_tree():
	_learn_look()

## Set once the place has been built.
var _made:=false
## How the place wants the view drawn, kept until it is the one being seen.
var _view_msaa:=-1
var _shadow_atlas:=0
## A standalone map keeps its original HIGH filter. Lake supplies the selected
## filter before add_child, so _ready never applies a temporary HIGH.
var entry_shadow_filter := RenderingServer.SHADOW_QUALITY_SOFT_HIGH

## Builds the place. It may run on another thread while the place is still
## outside the scene, so nothing under build() asks for the viewport or for
## global transforms; entering the scene builds it there and then if nobody
## has.
func make()->void:
	if _made: return
	_made=true
	_learn_look()
	if scanned: bake=preload('res://maps/Baked.gd').for_place(place_id,(get_script() as Script).resource_path)
	build()
	if leaf_shade!=null: leaf_shade.set_shader_parameter('to_sun',Basis.from_euler(sun.rotation).z)
func build()->void: pass

## A part worked out the same way every time, read from the place's baked file
## when there is one (maps/Baked.gd). `make` must draw on no random stream that
## anything after it uses, or hand its state back with the part.
var bake
var _keep_depth:=0
func keep(part:String,make:Callable)->Variant:
	_keep_depth+=1
	var part_data:Variant=bake.keep(part,make) if bake!=null else make.call()
	_keep_depth-=1
	return part_data

## Some Godot resources schedule updates on the main queue as soon as their
## setters are used. Build their immutable specs (including any random choices)
## on the builder, then create/configure those resources with this helper.
## Capture only finished values and parents already owned by the place (not
## unattached nodes); the callbacks cannot be relied on during construction.
## The queue belongs only to this place. Lake/Boot join the builder before adding
## the place to the tree, so no main-thread callback can race its construction.
var _later:Array[Callable]=[]
func later(what:Callable)->void:
	if _keep_depth>0:
		push_error("MapBase.later must not be used inside keep()")
		return
	if OS.get_thread_caller_id()==OS.get_main_thread_id():
		what.call()
	else:
		_later.append(what)

## Diagnostics: read only on the owning builder or after its join.
func later_pending()->int:
	return _later.size()

func _flush_later()->void:
	var pending:=_later
	_later=[]
	# Nested later() calls on the main thread are immediate, as on a direct build.
	for what:Callable in pending: what.call()

func _notification(what:int)->void:
	if what==NOTIFICATION_PREDELETE:
		# An unused off-tree place must not create any queued resources.
		_later.clear()

func _ready():
	make()
	_flush_later()
	_prepare_flocks()
	if is_instance_valid(_live_sea_birds): _live_sea_birds.prepare_live_gulls()
	if _shadow_atlas>0:
		preload('res://scripts/save/Graphics.gd').apply_shadow_filter(entry_shadow_filter)
		RenderingServer.directional_shadow_atlas_set_size(_shadow_atlas,true)
	if scanned and mirror.is_inside_tree(): preload('res://maps/MirrorAir.gd').give(self,mirror)
	var view:=get_viewport()
	if _view_msaa>=0 and view:
		view.msaa_3d=_view_msaa as Viewport.MSAA
		view.screen_space_aa=Viewport.SCREEN_SPACE_AA_SMAA

## What stands in the water (WaterBlocks), once a line is to be drawn through
## it: a place only looked at has none.
var blocks:Node3D
func ready_blocks(angler:CollisionObject3D=null)->Node3D:
	if blocks==null:
		blocks=load('res://maps/WaterBlocks.gd').new()
		blocks.name='WaterBlocks'
		add_child(blocks)
		blocks.gather(self)
	if angler!=null: blocks.leave_out(angler)
	return blocks

## The bed with what lies on it, as a lure meets it.
func bed_at(x:float,z:float)->float:
	var bed:=float(height(x,z))
	return bed if blocks==null else maxf(bed,blocks.top(x,z))

## A new flock holds whatever was in memory until it is first moved: nothing
## is drawn of it before that.
static func unseen(mm:MultiMesh)->void:
	var buffer:=PackedFloat32Array()
	buffer.resize(mm.instance_count*(12+(4 if mm.use_colors else 0)+(4 if mm.use_custom_data else 0)))
	mm.buffer=buffer

## Where a node stands in `top`'s space, in the scene or out of it.
static func within(node:Node3D,top:Node)->Transform3D:
	var at:=Transform3D.IDENTITY
	var n:Node=node
	while n!=null and n!=top:
		if n is Node3D: at=(n as Node3D).transform*at
		n=n.get_parent()
	return at

func _learn_look():
	if not scanned or not look.is_empty(): return
	var path:='res://maps/photoreal/%s.json'%place_id
	if FileAccess.file_exists(path):
		var parsed=JSON.parse_string(FileAccess.get_file_as_string(path))
		if parsed is Dictionary: look=parsed
	if stone_scan=='': stone_scan=look.get('stone','')
	Fidelity.rock_scan=look.get('rock','')
func _init():
	motion_rng.seed=hash(get_script().resource_path)
	_track.noise_type=FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_track.frequency=.05

# --- Contract -------------------------------------------------------------

func shore(x,z):
	return Vector2(x,z).length()-37
func height(x,z):
	return -shore(x,z)*-.1
func cast_blocked(target:Vector3)->bool:
	return false
func spawn()->Dictionary:
	return {'position':Vector3(.31,.62,27),'yaw':.43,'pitch':-.11}
func reset_point()->Dictionary:
	return {'position':Vector3(0,.65,36),'yaw':0.0,'pitch':-.11}
func species_weights()->Array:
	return MapCatalog.find(place_id).get('species',[])
func has_shop()->bool:
	return false
## Muffles the outdoor ambience while under a roof.
func indoor(_at:Vector3)->bool:
	return false
## Ambience levels in dB at the waterline: birds, wind and lapping water.
func ambience()->Dictionary:
	return {'birds':-19.0,'wind':-19.0,'shore':-10.0}
## Where the wooden "other places" sign stands: just to the angler's right
## on arrival, on the floor they stand on. Pressing E beside it opens the
## place picker. Maps whose spawn edge is awkward may move it.
func travel_sign()->Dictionary:
	var s:=spawn()
	var yaw:float=s.yaw
	var right:=Vector3(cos(yaw),0,-sin(yaw))
	var ahead:=Vector3(-sin(yaw),0,-cos(yaw))
	return {'position':s.position+right*1.25+ahead*.35,'yaw':yaw}

## Set once the sign is built; Lake measures the angler's distance to it.
var travel_sign_at:=Vector3.INF

func build_travel_sign() -> void:
	if has_node('TravelSign'): return
	var at:=travel_sign()
	var root:=Node3D.new()
	root.name='TravelSign'
	root.position=at.position
	root.rotation.y=at.yaw
	add_child(root)
	# Knee to waist high, so it stands beside the view and not in it.
	var wood:Material=Fidelity.scan_material('weathered_brown_planks',.9,Color('b9a58c')) if scanned else null
	if wood==null: wood=material('704d3b')
	var stake:=[Vector2(0,-1.6),Vector2(.034,-1.6),Vector2(.036,.2),Vector2(.032,.86),Vector2(.027,.895),Vector2(.014,.91),Vector2(0,.912)]
	Props.lathe(root,Vector3.ZERO,stake,wood,18,Vector3(.02,0,-.025))
	# The boards turn to face the arrival spot (local -x, slightly behind).
	var board:=Node3D.new()
	board.position=Vector3(0,.70,0)
	board.rotation.y=atan2(-1.25,.35)
	root.add_child(board)
	Props.rounded(board,Vector3(.012,.058,.047),Vector3(.60,.112,.024),.007,wood,Vector3(0,0,.012),8)
	Props.rounded(board,Vector3(-.006,-.062,.047),Vector3(.57,.112,.024),.007,wood,Vector3(0,0,-.010),8)
	for y in [.058,-.062]: Props.lathe(board,Vector3(0,y,.058),[Vector2(0,.004),Vector2(.006,.003),Vector2(.008,0)],material('3b3632'),10,Vector3(PI*.5,0,0))
	for k in 2:
		var caption:=Label3D.new()
		caption.font=preload('res://maps/PlaceFont.gd').font()
		caption.font_size=64
		caption.pixel_size=.00135
		caption.double_sided=false
		caption.shaded=true
		caption.modulate=Color('efe4c6')
		caption.outline_size=0
		caption.text=['다른','낚시터'][k]
		caption.position=Vector3([-.15,.10][k],[.060,-.060][k],.0605)
		caption.rotation.z=[.012,-.010][k]
		board.add_child(caption)
	travel_sign_at=at.position

## A place opened by the catalogue gets a private construction stream before entering the
## tree. The original direct Reservoir boot still uses the legacy globals.
var _construction_rng: RandomNumberGenerator
var _construction_float := PackedFloat32Array([0.0])
const BUILD_UINT32_SPAN := 4294967296.0

func enable_private_construction_rng() -> void:
	_construction_rng=RandomNumberGenerator.new()

func _seed_construction(value: int) -> void:
	if _construction_rng==null:
		seed(value)
	else:
		_construction_rng.seed=value

func _build_randf() -> float:
	if _construction_rng==null:
		return randf()
	# Godot 4.6.1's global randf uses one PCG word rounded as binary32,
	# unlike RandomNumberGenerator.randf(). Preserve the authored layout.
	_construction_float[0]=float(_construction_rng.randi())/BUILD_UINT32_SPAN
	return _construction_float[0]

func _build_randf_range(low: float, high: float) -> float:
	if _construction_rng==null:
		return randf_range(low,high)
	# Match the double sampler used by the pinned Godot build's global range.
	# The local real_t range normally consumes a different number of words.
	var selector := _construction_rng.randi()
	var value := 0.0
	if selector!=0:
		var scale := 1.0/(BUILD_UINT32_SPAN*BUILD_UINT32_SPAN)
		while (selector & 0x80000000)==0:
			selector <<= 1
			scale *= 0.5
		var upper := _construction_rng.randi() | 0x80000000
		var lower := _construction_rng.randi() | 1
		var significand := float(upper)*BUILD_UINT32_SPAN+float(lower)
		value=significand*scale
	return value*(high-low)+low

func _build_randi_range(low: int, high: int) -> int:
	return randi_range(low,high) if _construction_rng==null else _construction_rng.randi_range(low,high)

func _build_pick(values: Array) -> Variant:
	if _construction_rng==null or values.is_empty():
		return values.pick_random()
	return values[_construction_rng.randi()%values.size()]

# --- Building blocks (unchanged from the original reservoir) ---------------

## Photoreal tier: a scanned material for a flat colour named in the place's
## look ("paint": {"<hex>": {...}}), or null. Keys: scan (Poly Haven id),
## scale (repeats per metre), tint (0 the scan's own colour .. 1 multiplied
## by the hex), detail_only (keep the flat colour, take only the scan's
## relief, roughness and occlusion: painted steel, gelcoat), rough, metal.
func _look_paint(hex:String,rough:=-1.0,metal:=-1.0):
	if not scanned or not look.has('paint'): return null
	var spec=look.paint.get(hex)
	if not spec is Dictionary: return null
	var m:=Fidelity.scan_material(spec.get('scan',''),spec.get('scale',.5),Color.WHITE)
	if m==null: return null
	var base:=Color(hex)
	if spec.get('detail_only',false):
		m.albedo_texture=null
		m.albedo_color=base
	else:
		m.albedo_color=Color.WHITE.lerp(base,spec.get('tint',.5))
	if spec.has('rough'):
		m.roughness_texture=null
		m.roughness=spec.rough
	elif rough>=0.0 and spec.get('detail_only',false):
		m.roughness_texture=null
		m.roughness=rough
	if spec.has('metal'): m.metallic=spec.metal
	elif metal>0.0: m.metallic=metal
	return m

## Photoreal tier: plain pigment finishes get world-scale relief, dust and
## grime so painted scenery and props read as made surfaces, not clay.
func finish_material(hex, rough := .7, metal := 0.0):
	var c := Color(hex)
	var kind := 0
	if metal >= .45: kind = 2
	elif rough >= .76 and c.r > c.b * 1.35 and c.g > c.b * 1.10: kind = 1
	var m := ShaderMaterial.new()
	m.shader = preload('res://maps/photoreal/FinishWear.gdshader')
	m.set_shader_parameter('pigment', c)
	m.set_shader_parameter('finish_roughness', rough)
	m.set_shader_parameter('finish_metal', metal)
	m.set_shader_parameter('finish_kind', kind)
	m.set_shader_parameter('dusting', float(look.get('dusting', 1.0)))
	return m

func material(hex):
	if not mats.has(hex) and _look_paint(hex)!=null:
		mats[hex]=_look_paint(hex)
	if not mats.has(hex) and scanned and hex != 'ffcf80':
		mats[hex] = finish_material(hex, .83, 0.0)
	if not mats.has(hex):
		var m = StandardMaterial3D.new()
		m.albedo_color = Color(hex)
		m.roughness = .83
		if hex == 'ffcf80':
			m.emission_enabled = true
			m.emission = Color('ffb04c')
			m.emission_energy_multiplier = .34
		if hex in PLANKS:
			m.albedo_texture = preload('res://nature/weathered_planksDiffuse.webp')
			m.normal_enabled = true
			m.normal_texture = preload('res://nature/weathered_planksnor_gl.webp')
			m.uv1_triplanar=true
			m.uv1_world_triplanar=true
			m.uv1_scale=Vector3(.23,.34,.41)
			m.albedo_color = Color('cdbaa5').lerp(Color.WHITE,_build_randf()*.52)
		mats[hex] = m
	return mats[hex]
func draw_mesh(parent,geo,pos,mat):
	var o = MeshInstance3D.new()
	o.mesh = geo
	o.position = pos
	o.material_override = mat
	parent.add_child(o)
	return o
func solid(pos,size,surface: StringName = &"", parent: Node = null):
	var b = StaticBody3D.new()
	var c = CollisionShape3D.new()
	c.shape = BoxShape3D.new()
	c.shape.size = size
	b.add_child(c)
	b.position = pos
	if not surface.is_empty(): b.set_meta(&"footstep_surface",surface)
	(parent if parent != null else self).add_child(b)
func box(pos,size,hex,collide=false,surface: StringName = &""):
	var g = BoxMesh.new()
	g.size = size
	if collide: solid(pos,size,surface)
	return draw_mesh(self,g,pos,material(hex))
func batch(geo,poses,mat,parent: Node = null):
	var mm=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.mesh=geo
	mm.instance_count=poses.size()
	for i in poses.size(): mm.set_instance_transform(i,poses[i])
	var node=MultiMeshInstance3D.new()
	node.multimesh=mm
	node.material_override=mat
	if WaterBlocks.hard(mat if mat!=null else geo.surface_get_material(0)): WaterBlocks.laid(node,poses.duplicate())
	(parent if parent != null else self).add_child(node)
	return node
func reflect_lake(cam):
	var size=get_viewport().get_visible_rect().size
	# The outlines of trees and ridges show in it, so it is two thirds as wide
	# as a full picture: at 640 they came apart in steps ("mirror_width").
	var width=int(look.get('mirror_width',1280 if scanned else 640)) if sun.shadow_enabled else 384
	var resolution=Vector2i(width,maxi(144,roundi(width*size.y/size.x)))
	if reflection.size!=resolution: reflection.size=resolution
	mirror.fov=cam.fov
	var direction=(-cam.global_basis.z).bounce(Vector3.UP)
	var point=cam.global_position*Vector3(1,-1,1)
	mirror.look_at_from_position(point,point+direction,Vector3.UP)

# --- Building blocks for the newer places ----------------------------------

## A solid box turned by a basis, for ramps, decks and arches.
func solid_at(xf:Transform3D,size:Vector3,parent: Node = null):
	var b=StaticBody3D.new()
	var c=CollisionShape3D.new()
	c.shape=BoxShape3D.new()
	c.shape.size=size
	b.add_child(c)
	b.transform=xf
	(parent if parent != null else self).add_child(b)
	return b
## Visible and walkable box turned by a basis.
func slab(xf:Transform3D,size:Vector3,mat,collide=true):
	var g=BoxMesh.new()
	g.size=size
	var o=MeshInstance3D.new()
	o.mesh=g
	o.transform=xf
	o.material_override=mat
	add_child(o)
	if collide: solid_at(xf,size)
	return o
## Scanned or photographed surface from assets/materials, tiled in world space.
func surface(id,scale:=.5,tint:=Color.WHITE):
	var key='surface:%s:%.2f:%s'%[id,scale,tint.to_html()]
	# Photoreal tier: "surface": {"<asset id>": "<scan id>"} in the place's
	# look swaps a 1K asset material for a 2K scan at the same scale and tint.
	if not mats.has(key) and scanned and look.get('surface',{}) is Dictionary and look.get('surface',{}).has(id):
		var m=Fidelity.scan_material(look.surface[id],scale,tint)
		if m!=null: mats[key]=m
	if not mats.has(key):
		var m=StandardMaterial3D.new()
		m.albedo_texture=load(Props.DIR+id+'_diff.webp')
		m.normal_enabled=true
		m.normal_texture=load(Props.DIR+id+'_nor.webp')
		m.roughness_texture=load(Props.DIR+id+'_rough.webp')
		m.uv1_triplanar=true
		m.uv1_world_triplanar=true
		m.uv1_scale=Vector3.ONE*scale
		m.albedo_color=tint
		mats[key]=m
	return mats[key]
## Stone for rocks, banks and slabs. On the photoreal tier, wet stone darkens
## and shines within about 0.4 m of the water (every place's water is at y 0);
## pass wet=false for stonework that never meets the water, like a shrine.
func stone(tint:=Color('897e70'),wet:=true):
	var key='stone:%s:%s'%[tint.to_html(),wet]
	if not mats.has(key) and scanned and stone_scan!='':
		if wet: mats[key]=Fidelity.wet_scan_material(stone_scan,.32,tint.lerp(Color.WHITE,.55))
		if mats.get(key)==null: mats[key]=Fidelity.scan_material(stone_scan,.32,tint.lerp(Color.WHITE,.55))
	if not mats.has(key) or mats[key]==null:
		var m=StandardMaterial3D.new()
		m.albedo_texture=preload('res://nature/rocky_terrain_02Diffuse.webp')
		m.normal_enabled=true
		m.normal_texture=preload('res://nature/rocky_terrain_02nor_gl.webp')
		m.uv1_world_triplanar=true
		m.uv1_triplanar=true
		m.albedo_color=tint
		mats[key]=m
	return mats[key]
func paint(hex,rough:=.7,metal:=0.0):
	var key='paint:%s:%.2f:%.2f'%[hex,rough,metal]
	if not mats.has(key):
		var scanned_paint=_look_paint(hex,rough,metal)
		if scanned_paint!=null: mats[key]=scanned_paint
	if not mats.has(key):
		mats[key]=finish_material(hex,rough,metal) if scanned else _flat_paint(hex,rough,metal)
	return mats[key]
func _flat_paint(hex,rough,metal):
	var m=StandardMaterial3D.new()
	m.albedo_color=Color(hex)
	m.roughness=rough
	m.metallic=metal
	return m
func glow(hex,energy:=1.0):
	var key='glow:%s:%.2f'%[hex,energy]
	if not mats.has(key):
		var m=StandardMaterial3D.new()
		m.albedo_color=Color(hex)
		m.emission_enabled=true
		m.emission=Color(hex)
		m.emission_energy_multiplier=energy
		mats[key]=m
	return mats[key]

## Height field from height(x,z) and ground_color(x,z), cells metres apart,
## with collision for the walker. The ground texture is tiled in world space.
## Ambient occlusion is baked once into the vertex colours from the height
## grid (open sky over each vertex in six directions), so hollows, banks and
## gorge floors darken without any runtime cost.
## alt: [albedo, normal, uv scale, gain] of a second ground texture, shown
## where ground_color's alpha is 0 (sand, gravel); main where it is 1.
## The last ground()'s mesh cell and half its width, for drawn_height().
var _ground_step:=0.0
var _ground_half:=0.0
## The ground's height as ground() draws it: on the triangle of its mesh over
## (x, z), whose corners are height() at the mesh's vertices, so between them
## it can lie a few centimetres off height() where the ground curves, and well
## off it across a step in height() (a steep shore), which the mesh draws as a
## slope across one cell. The nature kit stands on this (waterside_kit), so
## nothing of it floats over the drawn ground or sinks into it. height() where
## no ground() has been made.
func drawn_height(x:float,z:float)->float:
	# Read from the laid mesh's own heights where there is one: thousands of
	# plants ask, and working each out afresh takes seconds.
	if _soil!=null and absf(x)<_ground_half-1.0 and absf(z)<_ground_half-1.0: return _soil.level(x,z)
	if _ground_step<=0.0: return height(x,z)
	var fx:=(x+_ground_half)/_ground_step
	var fz:=(z+_ground_half)/_ground_step
	var u:=fx-floorf(fx)
	var w:=fz-floorf(fz)
	var x0:=floorf(fx)*_ground_step-_ground_half
	var z0:=floorf(fz)*_ground_step-_ground_half
	var h00:=float(height(x0,z0))
	var h11:=float(height(x0+_ground_step,z0+_ground_step))
	# ground() splits each cell along the diagonal from its first corner to
	# its last.
	if u>=w:
		var h10:=float(height(x0+_ground_step,z0))
		return h00+u*(h10-h00)+w*(h11-h10)
	var h01:=float(height(x0,z0+_ground_step))
	return h00+w*(h01-h00)+u*(h11-h01)
func ground(cells:int,step:float,diffuse:Texture2D,normal:Texture2D,uv:=.25,ao_strength:=.55,alt:=[]):
	# Photoreal tier with a ground in the place's look: its scans replace the
	# web textures (main where ground_color's alpha is 1, alt where 0).
	var arms:=[]
	if scanned and look.has('ground'):
		var g:Dictionary=look.ground
		var a:=Fidelity.scan(g.get('main',''))
		var b:=Fidelity.scan(g.get('alt',g.get('main','')))
		if not a.is_empty() and not b.is_empty():
			diffuse=a.albedo
			normal=a.normal
			uv=g.get('uv',uv)
			alt=[b.albedo,b.normal,g.get('alt_uv',.3),g.get('alt_gain',1.0)]
			arms=[a.arm,b.arm,g.get('saturation',1.0),g.get('gain',1.0)]
	_ground_step=step
	_ground_half=cells*.5*step
	var shape:Array=keep('ground',_ground_shape.bind(cells,step,ao_strength))
	var mat=StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo=true
	mat.vertex_color_is_srgb=true
	mat.albedo_texture=diffuse
	mat.normal_enabled=true
	mat.normal_texture=normal
	mat.uv1_triplanar=true
	mat.uv1_world_triplanar=true
	mat.uv1_scale=Vector3.ONE*uv
	mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	if alt.size()>=2:
		mat=shaded('res://maps/Ground.gdshader',{'main_albedo':diffuse,'main_normal':normal,'main_scale':uv,
			'alt_albedo':alt[0],'alt_normal':alt[1],'alt_scale':alt[2] if alt.size()>2 else .3,'alt_gain':alt[3] if alt.size()>3 else 1.8})
	if arms.size()==4:
		mat.set_shader_parameter('main_arm',arms[0])
		mat.set_shader_parameter('alt_arm',arms[1])
		mat.set_shader_parameter('use_arm',true)
		mat.set_shader_parameter('tint_saturation',arms[2])
		mat.set_shader_parameter('tint_gain',arms[3])
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,shape)
	var land=draw_mesh(self,mesh,Vector3.ZERO,mat)
	_ground_body(land,shape)
	_land_points=shape[Mesh.ARRAY_VERTEX]
	_land=land
	_clip_mirror()
	_shore_ground()
	return land

## What create_trimesh_collision() makes, from the arrays in hand: it would read
## the whole ground back from the renderer, and wait for a drawn frame to do it.
## The faces go in last: a shape that has them already is sorted a second time
## as it is attached, and each time the drawn frame stands still for it.
func _ground_body(land:MeshInstance3D,shape:Array)->void:
	var faces:PackedVector3Array=shape[Mesh.ARRAY_VERTEX]
	if shape[Mesh.ARRAY_INDEX]!=null:
		var points:=faces
		var order:PackedInt32Array=shape[Mesh.ARRAY_INDEX]
		faces=PackedVector3Array()
		faces.resize(order.size())
		for i in order.size(): faces[i]=points[order[i]]
	var solid:=ConcavePolygonShape3D.new()
	var body:=StaticBody3D.new()
	body.name=String(land.name)+'_col'
	var one:=CollisionShape3D.new()
	one.shape=solid
	body.add_child(one)
	land.add_child(body)
	solid.set_faces(_ground_faces(faces))

## What of the ground is stood on, for a place that lays a finer floor in it.
func _ground_faces(faces:PackedVector3Array)->PackedVector3Array: return faces

## The ground's mesh: its height, smooth normals, and ground_color with the
## shade of the slopes round it.
func _ground_shape(cells:int,step:float,ao_strength:float)->Array:
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half=cells*.5*step
	var row=cells+1
	var hs=PackedFloat32Array()
	hs.resize(row*row)
	for j in row:
		for i in row:
			hs[j*row+i]=height(i*step-half,j*step-half)
	var dirs=[Vector2i(1,0),Vector2i(-1,0),Vector2i(0,1),Vector2i(0,-1),Vector2i(1,1),Vector2i(-1,-1)]
	for j in row:
		for i in row:
			var x=i*step-half
			var z=j*step-half
			var h0=hs[j*row+i]
			var open=0.0
			for d in dirs:
				var rise=0.0
				for k in [1,3,6,10]:
					var ii=clampi(i+d.x*k,0,cells)
					var jj=clampi(j+d.y*k,0,cells)
					rise=maxf(rise,(hs[jj*row+ii]-h0)/(k*step*(1.41 if d.x!=0 and d.y!=0 else 1.0)))
				open+=1.0-clampf(atan(rise)/1.3,0.0,1.0)
			var ao=lerpf(1.0,open/dirs.size(),ao_strength)
			var c:Color=ground_color(x,z)
			st.set_color(Color(c.r*ao,c.g*ao,c.b*ao,c.a))
			# Smooth normal from the height field: faceted per-triangle normals
			# showed as bands across the bank and the trodden trail.
			var hx=(hs[j*row+mini(i+1,cells)]-hs[j*row+maxi(i-1,0)])/maxf(1.0,float(mini(i+1,cells)-maxi(i-1,0))*step)
			var hz=(hs[mini(j+1,cells)*row+i]-hs[maxi(j-1,0)*row+i])/maxf(1.0,float(mini(j+1,cells)-maxi(j-1,0))*step)
			st.set_normal(Vector3(-hx,1.0,-hz).normalized())
			st.add_vertex(Vector3(x,h0,z))
			if i>0 and j>0:
				var t=j*row+i
				for v in [t-row-1,t-row,t,t-row-1,t,t-1]: st.add_index(v)
	return st.commit().surface_get_arrays(0)
func ground_color(_x,_z)->Color:
	return Color('8d8a74')

## Metres to push a waterline in or out at (x, z): broken, uneven bays and
## spits a metre or so deep, so shores do not follow a smooth curve. Plain
## sums of sines, so static, deterministic and the same on every tier.
static func ragged(x:float,z:float)->float:
	return .85*sin(x*.31+z*.17)*sin(x*.13-z*.29+1.7)+.45*sin(x*.73+z*.61+.4)+.22*sin(x*1.37-z*1.11+2.3)

## JSON specs give vectors as arrays ([x, y, z] or [x, y]): turn them into
## Vector3/Vector2 so they reach vec3/vec2 shader uniforms.
static func _shader_value(v):
	if v is Array:
		if v.size()>=3: return Vector3(float(v[0]),float(v[1]),float(v[2]))
		if v.size()==2: return Vector2(float(v[0]),float(v[1]))
	return v

## Sky, fog, sun and the reflective water plane. Every key is optional.
func weather(o:Dictionary):
	if scanned and look.has('air'):
		o=o.duplicate()
		o.merge(look.air,true)
	var env=Environment.new()
	var world=WorldEnvironment.new()
	world.environment=env
	env.background_mode=Environment.BG_SKY
	env.sky=Sky.new()
	var sky=ShaderMaterial.new()
	sky.shader=preload('res://Clouds.gdshader')
	for k in ['horizon','zenith','cloud_light','cloud_dark','cover']:
		if o.has(k): sky.set_shader_parameter(k,_shader_value(o[k]))
	env.sky.sky_material=sky
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=o.get('ambient',Color('c3d2dc'))
	env.ambient_light_energy=o.get('ambient_energy',.73)
	# Opt-in: light from the sky itself rather than one flat colour. Shaded
	# sides take the sky's tint, and glossy surfaces (gelcoat, wet rock,
	# mud) reflect it, which is what keeps them from looking like clay.
	if o.get('sky_light',false):
		env.ambient_light_source=Environment.AMBIENT_SOURCE_SKY
		env.ambient_light_sky_contribution=o.get('sky_contribution',.7)
		env.ambient_light_energy=o.get('ambient_energy',.6)
		env.reflected_light_source=Environment.REFLECTION_SOURCE_SKY
		env.adjustment_enabled=true
		env.adjustment_contrast=o.get('contrast',1.08)
		env.adjustment_saturation=o.get('saturation',1.05)
	env.fog_enabled=true
	env.fog_density=o.get('fog',.0056)
	env.fog_light_color=o.get('fog_color',Color('97abb4'))
	haze_color=env.fog_light_color
	haze_density=env.fog_density
	env.fog_sun_scatter=o.get('sun_scatter',0.0)
	# Fog thickens the distance but leaves the sky its own blue: at 1 the
	# whole sky took the fog's grey, a milky veil over every place.
	env.fog_sky_affect=o.get('fog_sky',.3)
	# Film curve and a soft bloom for the newer places (Hable is FILMIC).
	env.tonemap_mode=o.get('tonemap',Environment.TONE_MAPPER_LINEAR)
	env.tonemap_exposure=o.get('exposure',1.0)
	env.tonemap_white=o.get('white',1.0)
	if o.get('bloom',0.0)>0.0:
		env.glow_enabled=true
		env.glow_intensity=o.bloom
		env.glow_bloom=.04
		env.glow_hdr_threshold=o.get('bloom_threshold',1.0)
		env.glow_blend_mode=Environment.GLOW_BLEND_MODE_SOFTLIGHT
	add_child(world)
	sun.rotation_degrees=o.get('sun_angle',Vector3(-32,72,0))
	sun.light_color=o.get('sun_color',Color('ffe3ba'))
	sun.light_energy=o.get('sun_energy',1.04)
	sun.light_angular_distance=.25
	sun.shadow_enabled=true
	sun.directional_shadow_max_distance=48
	add_child(sun)
	var g=PlaneMesh.new()
	var span=o.get('water_size',110.0)
	swell=o.get('swell',0.0)
	g.size=Vector2(span,span)
	if o.get('swell',0.0)>0.0:
		g.subdivide_width=int(span/5.0)
		g.subdivide_depth=int(span/5.0)
	var m=ShaderMaterial.new()
	# Photoreal tier: Forward+ water with refraction, depth absorption and
	# shore foam (maps/photoreal, which the web exports leave out).
	var real:=scanned and ResourceLoader.exists(REAL_WATER)
	m.shader=load(REAL_WATER if real else 'res://Water.gdshader')
	# The real water is opaque where it is deep, so the shore foam, surf and
	# ripples (transparent, depth_draw_never) must draw after it even when
	# their centre lies further from the camera than the water's.
	if real: m.render_priority=-1
	if real and _live==null: _live=_live_water(m)
	# Its swell runs on this place's clock (swell_time), set each frame, on
	# both tiers.
	if o.get('swell',0.0)>0.0: _swell_mats.append(m)
	for k in ['deep','shallow','reflect_far','reflect_near','flow','swell','murk','clarity','shore_fade','shore_foam','meniscus','mirror_wobble','wave_strength']:
		if o.has(k): m.set_shader_parameter(k,_shader_value(o[k]))
	if real and float(o.get('sea',0.0))>0.0:
		var spectrum=load('res://maps/photoreal/SeaWaves.gd')
		m.set_shader_parameter('waves',spectrum.texture(keep('waves',spectrum.tile)))
		m.set_shader_parameter('sea',float(o.sea))
		m.set_shader_parameter('run_to',o.get('run_to',wind_dir))
		if o.has('shelter'): m.set_shader_parameter('shelter',o.shelter)
	# Sunlight netted on the shallow bed, where the place's waterside kit asks.
	if real and look.get('kit') is Dictionary:
		m.set_shader_parameter('caustics',float(look.kit.get('caustics',0.0)))
		# The place's sun_energy, before _photoreal_air() below raises the
		# light itself by 1.45 (the preview passes its own sun the same way),
		# set once here: a sun that changed strength later would leave the
		# caustics where they were.
		m.set_shader_parameter('sunlight',sun.light_energy)
	# The edge creeping up the bank and back (maps/Swash.gdshaderinc), on
	# the place's clock like the swell, so it laps with the ground's film:
	# the kit's swash, or the look's "shore" at a place without a kit.
	var lap:=float(_shore_spec().get('swash',0.0)) if real else 0.0
	if lap>0.0:
		m.set_shader_parameter('swash',lap)
		if not _swell_mats.has(m): _swell_mats.append(m)
	water=draw_mesh(self,g,o.get('water_at',Vector3.ZERO),m)
	_clip_mirror()
	_shore_ground()
	water.layers=2
	water.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(reflection)
	reflection.size=Vector2i(640,360)
	reflection.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	reflection.add_child(mirror)
	mirror.cull_mask=1
	mirror.current=true
	mirror.far=o.get('mirror_far',4000.0)
	m.set_shader_parameter('surface',reflection.get_texture())
	if scanned and not real: m.set_shader_parameter('photoreal',1.0)
	if scanned:
		_photoreal_air(env,o)
		skies=preload('res://maps/photoreal/WeatherLook.gd').new()
		skies.setup(self,env)
	return env

## One weather for sky, light, wind, water, ground and rain (photoreal tier).
var skies=null
## Materials that take no light, dimmed with the hour.
var unlit:Array[StandardMaterial3D]=[]

## Photoreal tier: a real mountain from a baked elevation grid
## (tools/scenery/dem_bake.py writes assets/photoreal/<dem>_dem.bin/.json).
## The summit stands at `summit` (its foot at y 0 is real height `floor_m`),
## real metres times `scale`, turned so the real bearing from the summit to
## `viewer_real` (metres east, north) points at `viewer` in the game. Only a
## disc of `radius_km` round the summit is built, every `step`th sample. Null
## when the grid is missing (the web never has it).
## How far the player's eye must see in this place (Lake sets the camera's
## far plane to at least this). 0: the usual 420.
var view_far:=0.0
func dem_mountain(dem:String,summit:Vector3,scale:float,floor_m:float,viewer:Vector3,viewer_real:Vector2,radius_km:=12.0,step:=2,params:={})->MeshInstance3D:
	var meta_path:=Fidelity.DIR+dem+'_dem.json'
	if not scanned or not FileAccess.file_exists(meta_path): return null
	var meta:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(meta_path))
	var raw:=FileAccess.get_file_as_bytes(Fidelity.DIR+dem+'_dem.bin')
	var N:int=int(meta.grid)
	var cell:float=float(meta.cell_m)
	var base:float=float(meta.base_m)
	var mid:=(N-1)*.5
	var M:=int((N-1)/step)+1
	var pos:=PackedVector3Array()
	var real:=PackedFloat32Array()
	pos.resize(M*M)
	real.resize(M*M)
	# Game axes: +z is real north, +x real west (a viewer looking south has
	# the west on the right).
	for j in M:
		for i in M:
			var h:=base+raw.decode_u16(((j*step)*N+i*step)*2)*.1
			real[j*M+i]=h
			pos[j*M+i]=Vector3((mid-i*step)*cell,h-floor_m,(mid-j*step)*cell)*scale
			# Past radius_km the ground runs down below the horizon over
			# 1.2 km, so the foot meets the nearer hills instead of hanging
			# in the sky.
			var out:=(Vector2(i*step-mid,j*step-mid).length()*cell-radius_km*1000.0)/1200.0
			if out>0.0:
				pos[j*M+i].y=lerpf(pos[j*M+i].y,-.02*Vector2(pos[j*M+i].x,pos[j*M+i].z).length(),smoothstep(0.0,1.0,out))
	var nrm:=PackedVector3Array()
	var col:=PackedColorArray()
	nrm.resize(M*M)
	col.resize(M*M)
	for j in M:
		for i in M:
			var k:=j*M+i
			var tx:=pos[j*M+mini(i+1,M-1)]-pos[j*M+maxi(i-1,0)]
			var tz:=pos[mini(j+1,M-1)*M+i]-pos[maxi(j-1,0)*M+i]
			var n:=tx.cross(tz).normalized()
			if n.y<0: n=-n
			nrm[k]=n
			# Hollowness: how far the ground sits below the mean of a ring
			# of samples ~300 m out. Gullies and hollows darken and hold snow.
			var r:=maxi(1,int(220.0/(cell*step)))
			var ring:=0.0
			for d in [Vector2i(r,0),Vector2i(-r,0),Vector2i(0,r),Vector2i(0,-r),Vector2i(r,r),Vector2i(-r,-r),Vector2i(r,-r),Vector2i(-r,r)]:
				ring+=real[clampi(j+d.y,0,M-1)*M+clampi(i+d.x,0,M-1)]
			var hollow:=clampf((ring/8.0-real[k])/22.0,0.0,1.0)
			col[k]=Color(hollow,real[k]/4000.0,0,1)
	var idx:=PackedInt32Array()
	var lim:=(radius_km+1.2)*1000.0/cell
	for j in M-1:
		for i in M-1:
			var di:=(i*step-mid)
			var dj:=(j*step-mid)
			if di*di+dj*dj>lim*lim: continue
			var a:=j*M+i
			var b:=a+1
			var c:=a+M
			var d:=c+1
			# Godot culls counter-clockwise faces: wind so the top faces up.
			if (pos[c]-pos[a]).cross(pos[b]-pos[a]).y>0:
				idx.append_array([a,b,c,b,d,c])
			else:
				idx.append_array([a,c,b,b,c,d])
	var arrays:=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=pos
	arrays[Mesh.ARRAY_NORMAL]=nrm
	arrays[Mesh.ARRAY_COLOR]=col
	arrays[Mesh.ARRAY_INDEX]=idx
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var m:=ShaderMaterial.new()
	m.shader=load('res://maps/Mountain.gdshader')
	m.set_shader_parameter('haze',haze_color)
	m.set_shader_parameter('unit_m',1.0/scale)
	for key in params: m.set_shader_parameter(key,params[key])
	var o:=MeshInstance3D.new()
	o.mesh=mesh
	o.material_override=m
	o.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Turn the real bearing summit -> viewer onto the game's.
	var want:=Vector2(viewer.x-summit.x,viewer.z-summit.z)
	var have:=Vector2(-viewer_real.x,viewer_real.y)
	o.rotation.y=have.angle()-want.angle()
	o.position=summit
	add_child(o)
	view_far=maxf(view_far,Vector2(summit.x-viewer.x,summit.z-viewer.z).length()+(radius_km+1.2)*1000.0*scale+50.0)
	return o

## Photoreal tier: rock transforms lowered by part of their height so they
## sit in the ground instead of on it. Unchanged on the web.
func seated(poses:Array,amount:=.16)->Array:
	if not scanned: return poses
	var out:=[]
	for xf in poses:
		var t:Transform3D=xf
		t.origin.y-=t.basis.y.length()*amount
		out.append(t)
	return out

## The photoreal tier's light: contact shadows and bounce light in the
## cracks, screen-space reflections on wet rock, light shafts through
## volumetric fog, softer and longer sun shadows and a sharper water mirror.
## Keys: vfog (volumetric density, 0 off), vfog_length, haze (scales depth fog).
func _photoreal_air(env:Environment,o:Dictionary):
	env.ssao_enabled=true
	env.ssao_radius=.68
	env.ssao_intensity=1.85
	env.ssao_light_affect=.25
	env.ssao_power=1.25
	env.ssao_detail=.7
	env.ssil_enabled=true
	env.ssil_radius=4.0
	env.ssil_intensity=.7
	env.ssr_enabled=true
	env.ssr_max_steps=64
	env.ssr_fade_in=.12
	env.ssr_fade_out=2.5
	# vfog 0 keeps clear air (distant ridges skip depth fog but not this).
	env.volumetric_fog_enabled=o.get('vfog',.0025)>0.0
	env.volumetric_fog_density=o.get('vfog',.0025)
	env.volumetric_fog_albedo=env.fog_light_color
	env.volumetric_fog_anisotropy=.55
	env.volumetric_fog_length=o.get('vfog_length',120.0)
	env.volumetric_fog_ambient_inject=.15
	env.volumetric_fog_sky_affect=.0
	env.fog_density*=o.get('haze',.6)
	# Real daylight: the sky fills far less than the sun lights, so faces
	# away from the sun fall into shade and shadows read. The web keeps its
	# brighter, flatter fill.
	env.ambient_light_energy*=o.get('fill',.53)
	sun.light_energy*=1.45
	# Keep the map's film curve; the screen-space passes already deepen it.
	env.adjustment_enabled=true
	env.adjustment_contrast=o.get('contrast',1.08)*1.02
	env.adjustment_saturation=o.get('saturation',1.05)*1.1
	# A photographed sky ("hdri": a Poly Haven pure-sky panorama in
	# assets/photoreal/sky_<id>.hdr): it is the background, the ambient and
	# the reflections, turned by hdri_yaw so its sun stands where this
	# place's sun does; hdri_sun sets the sun's height and bearing to match.
	if o.has('hdri') and ResourceLoader.exists(Fidelity.DIR+'sky_%s.hdr'%o.hdri):
		var pano:=PanoramaSkyMaterial.new()
		pano.panorama=load(Fidelity.DIR+'sky_%s.hdr'%o.hdri)
		pano.energy_multiplier=o.get('sky_energy',1.0)
		env.sky.sky_material=pano
		env.sky_rotation=Vector3(0,deg_to_rad(o.get('hdri_yaw',0.0)),0)
		env.ambient_light_source=Environment.AMBIENT_SOURCE_SKY
		env.ambient_light_sky_contribution=1.0
		# Light that has come off leaves and litter, which no sky holds: a
		# share of the ambient in the wood's own colour, for shade that is
		# dim and warm and not black.
		if o.has('bounce'):
			env.ambient_light_sky_contribution=1.0-float(o.get('bounce_share',.3))
			env.ambient_light_color=Color(str(o.bounce))
			env.ambient_light_energy=o.get('bounce_energy',1.0)
		env.reflected_light_source=Environment.REFLECTION_SOURCE_SKY
		if o.has('hdri_sun'):
			sun.rotation_degrees=Vector3(-float(o.hdri_sun[0]),float(o.hdri_sun[1]),0)
	# A camera's film response: AgX rolls highlights off and keeps hue in
	# bright light, where the filmic curve bleaches it.
	if o.get('agx',false):
		env.tonemap_mode=Environment.TONE_MAPPER_AGX
	sun.light_angular_distance=.3
	sun.light_volumetric_fog_energy=1.2
	sun.directional_shadow_mode=DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance=72
	sun.shadow_blur=1.05
	# Concentrate the first cascade on hands, railings and plank joints.
	sun.directional_shadow_split_1=.055
	sun.directional_shadow_split_2=.17
	sun.directional_shadow_split_3=.43
	sun.directional_shadow_blend_splits=true
	_shadow_atlas=8192
	reflection.size=Vector2i(1280,720)
	_view_msaa=Viewport.MSAA_4X

## On the photoreal tier, the ground from two scans: main where ground_color's
## alpha is 1, alt where it is 0, with their roughness and occlusion. Returns
## null off that tier so the map builds its web ground instead.
func scan_ground(cells:int,step:float,main_id:String,alt_id:String,uv:=.25,alt_uv:=.3,ao_strength:=.55):
	var a:=Fidelity.scan(main_id)
	var b:=Fidelity.scan(alt_id)
	if a.is_empty() or b.is_empty(): return null
	var land=ground(cells,step,a.albedo,a.normal,uv,ao_strength,[b.albedo,b.normal,alt_uv,1.0])
	var m:ShaderMaterial=land.material_override
	m.set_shader_parameter('main_arm',a.arm)
	m.set_shader_parameter('alt_arm',b.arm)
	m.set_shader_parameter('use_arm',true)
	return land

## Billboard crowns from nature/trees.webp with thin trunks, as at the reservoir.
## kinds limits which of the four painted trees are used.
func crowns(poses:Array,tint:=Vector3(.76,.86,.89),kinds:=[0,1,2,3],trunk_hex:='51362a'):
	if scanned and ResourceLoader.exists('res://maps/photoreal/BankTrunks.gd'):
		load('res://maps/photoreal/BankTrunks.gd').ridge(self,poses,tint,kinds)
		return
	var bark=CylinderMesh.new()
	bark.bottom_radius=.021
	bark.top_radius=.009
	bark.height=.5
	bark.radial_segments=7
	bark.rings=0
	# Photoreal tier: lit sheets from the Blender-baked impostor atlas; the
	# bake carries the real trunk, so no separate bark sticks.
	var tree_set:String=look.get('trees',{}).get('set','impostor') if look.get('trees') is Dictionary else 'impostor'
	var baked:bool=scanned and ResourceLoader.exists(Fidelity.DIR+'trees_%s_color.webp'%tree_set)
	var trunks=[]
	for tr in poses: trunks.append(tr.translated_local(Vector3.UP*.25))
	if not trunks.is_empty() and not baked: batch(bark,trunks,material(trunk_hex))
	var sheet=ShaderMaterial.new()
	if baked:
		sheet.shader=load('res://CrownLit.gdshader')
		sheet.set_shader_parameter('foliage',load(Fidelity.DIR+'trees_%s_color.webp'%tree_set))
		sheet.set_shader_parameter('foliage_normal',load(Fidelity.DIR+'trees_%s_normal.webp'%tree_set))
		if tint.x>tint.y*1.3:
			# Autumn crowns (red/orange tint): recolour the baked green leaves
			# rather than multiply them into olive.
			var hue:=Color(tint.x,tint.y,tint.z)
			hue=hue/maxf(maxf(hue.r,hue.g),hue.b)
			sheet.set_shader_parameter('recolor',Vector3(hue.r,hue.g,hue.b))
			sheet.set_shader_parameter('recolor_amount',float(look.get('trees',{}).get('autumn',.95)) if look.get('trees') is Dictionary else .95)
			sheet.set_shader_parameter('tint',Vector3.ONE)
		else:
			var c:=Color(tint.x,tint.y,tint.z).lerp(Color.WHITE,.65)
			sheet.set_shader_parameter('tint',Vector3(c.r,c.g,c.b))
	else:
		sheet.shader=preload('res://Crown.gdshader')
		sheet.set_shader_parameter('foliage',preload('res://nature/trees.webp'))
		sheet.set_shader_parameter('tint',tint)
	windy(sheet)
	for n in kinds.size():
		var kind=kinds[n]
		var st=SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for j in 3:
			var a=j*PI/3
			# The sheet's right (+u) and the side it faces, so the baked
			# normal map reads right; the web shader uses the facing to light
			# the sheet and to thin it out when it turns edge-on.
			var right:=Vector3(cos(a),0,sin(a))
			for uv in [Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.ZERO,Vector2.ONE,Vector2.DOWN]:
				st.set_uv(Vector2((kind+.01+.98*uv.x)/4,uv.y))
				st.set_normal(right.cross(Vector3.UP))
				if baked: st.set_tangent(Plane(right,1.0))
				st.add_vertex(Vector3(cos(a)*(uv.x-.5)*.57,1.-uv.y,sin(a)*(uv.x-.5)*.57))
		var group=[]
		for i in range(n,poses.size(),kinds.size()): group.append(poses[i])
		if not group.is_empty(): batch(st.commit(),group,sheet)
## Low-poly stones with the rocky scan, flattened like river and shore rocks.
## On the photoreal tier stone() uses this scan (set by the map) and boulders
## are jagged RockKit shapes instead of low spheres.
var stone_scan:=''
func boulders(poses:Array,tint:=Color('897e70')):
	if scanned and stone_scan!='':
		# Photoreal tier: "rock_variety" in the place's look draws more
		# distinct rock shapes and nudges every stone's turn, tilt and size
		# from its own position, so rows do not read as one repeated mesh.
		var n:int=clampi(int(look.get('rock_variety',3)),1,12)
		var kinds=[]
		for k in n: kinds.append([])
		for i in poses.size():
			var xf:Transform3D=poses[i]
			if n>3:
				var h:=fposmod(sin(xf.origin.x*12.9898+xf.origin.z*78.233)*43758.5453,1.0)
				var h2:=fposmod(sin(xf.origin.z*39.346+xf.origin.x*11.135)*24634.6345,1.0)
				var b:=xf.basis.rotated(Vector3.UP,(h-.5)*TAU).rotated(Vector3.RIGHT,(fposmod(h*7.13,1.0)-.5)*.32)
				xf=Transform3D(b.scaled(Vector3.ONE*(.84+.32*h2)),xf.origin)
			kinds[i%n].append(xf)
		var last
		for k in n:
			if kinds[k].is_empty(): continue
			var jag:float=.22 if n<=3 else .2+.03*(k%3)
			var bench:float=.18 if n<=3 else .15+.04*(k%4)
			last=batch(RockKitScan.rock(900+k,jag,bench,4,true),seated(kinds[k]),stone(tint))
		return last
	var rock=SphereMesh.new()
	rock.radial_segments=8
	rock.rings=4
	return batch(rock,poses,stone(tint))
## Reed or grass blades.
func blades(poses:Array,hex:='908147',width:=.026):
	var blade=CylinderMesh.new()
	blade.radial_segments=3
	blade.rings=0
	blade.top_radius=0
	blade.bottom_radius=width
	blade.height=1
	return batch(blade,poses,material(hex))
## A Poly Haven model from assets/models, scaled so its longest side is span.
func scenery(id,pos:Vector3,span:float,angle:=0.0,far:=95.0):
	var model_root=load('res://assets/models/'+id+'.glb').instantiate()
	var pivot=Node3D.new()
	add_child(pivot)
	pivot.add_child(model_root)
	var bounds=AABB()
	var first=true
	for mesh in model_root.find_children('*','MeshInstance3D',true,false):
		var b=within(mesh,self)*mesh.get_aabb()
		bounds=b if first else bounds.merge(b)
		first=false
		mesh.visibility_range_end=far
		mesh.visibility_range_end_margin=4
		if scanned and SWAYING.has(id) and not (place_id in STILL_PLANTS): _sway(mesh,id)
	if first:
		push_error('Empty scenery: '+id)
		return pivot
	model_root.position-=Vector3(bounds.get_center().x,bounds.position.y,bounds.get_center().z)
	pivot.scale=Vector3.ONE*span/maxf(.01,bounds.size[bounds.size.max_axis_index()])
	if scanned:
		# Photoreal tier: settle onto the lowest ground under the footprint so
		# nothing hangs over a slope, and bed stones and logs in a little.
		var reach:float=bounds.size.x*pivot.scale.x*.4
		for i in 8:
			var a:=TAU*i/8.0
			pos.y=minf(pos.y,height(pos.x+cos(a)*reach,pos.z+sin(a)*reach))
		if id.contains('rock') or id.contains('boulder') or id.contains('trunk') or id.contains('log'):
			pos.y-=bounds.size.y*pivot.scale.y*.12
	pivot.rotation.y=angle
	pivot.position=pos
	return pivot
## A scenery() plant's downloaded materials as NatureFoliage, once per model
## and surface, and windy() so set_wind() moves them. The mesh is left as it
## is (other copies of the model share it); each copy wears the same
## materials as overrides. Its base is y 0 in its own space, as the Poly
## Haven plants are made, and piece_height is its top there.
func _sway(mesh:MeshInstance3D,id:String)->void:
	if mesh.mesh==null or not ResourceLoader.exists(FOLIAGE): return
	var top:=maxf(mesh.get_aabb().end.y,.05)
	for s in mesh.mesh.get_surface_count():
		var key:='%s:%d'%[id,s]
		if not _sway_mats.has(key):
			_sway_mats[key]=null
			var m:=mesh.get_active_material(s) as BaseMaterial3D
			if m==null: continue
			var f:=ShaderMaterial.new()
			f.shader=load(FOLIAGE)
			if m.albedo_texture!=null: f.set_shader_parameter('colour',m.albedo_texture)
			f.set_shader_parameter('tint',m.albedo_color)
			if m.normal_enabled and m.normal_texture!=null:
				f.set_shader_parameter('relief',m.normal_texture)
				f.set_shader_parameter('relief_strength',m.normal_scale)
			else: f.set_shader_parameter('relief_strength',0.0)
			f.set_shader_parameter('roughness',m.roughness)
			var orm:=m as ORMMaterial3D
			if orm!=null and orm.orm_texture!=null:
				f.set_shader_parameter('roughness_map',orm.orm_texture)
				f.set_shader_parameter('roughness_channel',Vector4(0,1,0,0))
			elif m.roughness_texture!=null:
				f.set_shader_parameter('roughness_map',m.roughness_texture)
				f.set_shader_parameter('roughness_channel',_channel(m.roughness_texture_channel))
			var cut:=m.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED
			f.set_shader_parameter('cutoff',(m.alpha_scissor_threshold if m.transparency==BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR else .5) if cut else 0.0)
			f.set_shader_parameter('backlight',LEAF_GLOW)
			f.set_shader_parameter('piece_height',top)
			f.set_shader_parameter('stiffness',SWAYING[id])
			f.set_shader_parameter('flutter',.02)
			_sway_mats[key]=windy(f)
		if _sway_mats[key]!=null: mesh.set_surface_override_material(s,_sway_mats[key])
## A BaseMaterial3D texture channel as the weights NatureFoliage reads it by.
static func _channel(c:int)->Vector4:
	match c:
		BaseMaterial3D.TEXTURE_CHANNEL_RED: return Vector4(1,0,0,0)
		BaseMaterial3D.TEXTURE_CHANNEL_GREEN: return Vector4(0,1,0,0)
		BaseMaterial3D.TEXTURE_CHANNEL_BLUE: return Vector4(0,0,1,0)
		BaseMaterial3D.TEXTURE_CHANNEL_ALPHA: return Vector4(0,0,0,1)
	return Vector4(1,1,1,0)/3.0
## One of the procedural fishing props in assets/Props.gd.
func prop(id,pos:Vector3,angle:=0.0):
	for item in Props.catalog(self):
		if item.id==id:
			var o=item.make.call()
			add_child(o)
			o.position=pos
			o.rotation.y=angle
			return o
	push_error('Unknown prop: '+id)

## Solid of revolution from (radius, height) pairs, bottom to top.
func lathe(profile:Array,segments:=16,mat=null,cap:=true)->ArrayMesh:
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Which side is out: the outline closed along the axis runs one way round
	# when it is drawn from the foot up, the other way when from the top down.
	var round_way:=0.0
	for k in profile.size()-1: round_way+=profile[k].x*profile[k+1].y-profile[k+1].x*profile[k].y
	round_way+=profile[-1].x*profile[-1].y-profile[0].x*profile[0].y
	var up:=round_way>=0.0
	for k in profile.size()-1:
		var a:Vector2=profile[k]
		var b:Vector2=profile[k+1]
		for s in segments:
			var t0=TAU*s/segments
			var t1=TAU*(s+1)/segments
			var p00=Vector3(cos(t0)*a.x,a.y,sin(t0)*a.x)
			var p01=Vector3(cos(t1)*a.x,a.y,sin(t1)*a.x)
			var p10=Vector3(cos(t0)*b.x,b.y,sin(t0)*b.x)
			var p11=Vector3(cos(t1)*b.x,b.y,sin(t1)*b.x)
			for v in ([p00,p11,p10,p00,p01,p11] if up else [p00,p10,p11,p00,p11,p01]):
				st.set_uv(Vector2(float(s)/segments,v.y))
				st.add_vertex(v)
	if cap:
		var top:Vector2=profile[-1]
		for s in segments:
			var t0=TAU*s/segments
			var t1=TAU*(s+1)/segments
			var c0:=Vector3(cos(t0)*top.x,top.y,sin(t0)*top.x)
			var c1:=Vector3(cos(t1)*top.x,top.y,sin(t1)*top.x)
			for v in ([Vector3(0,top.y,0),c0,c1] if up else [Vector3(0,top.y,0),c1,c0]):
				st.add_vertex(v)
	st.generate_normals()
	var mesh=st.commit()
	if mat!=null: mesh.surface_set_material(0,mat)
	return mesh
## Boat hull, bow toward -z: length, beam and depth in metres, open at the top.
func hull(length:float,beam:float,depth:float,flare:=.18)->ArrayMesh:
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows=12
	var ring=[]
	for i in rows+1:
		var t=float(i)/rows
		var z=lerpf(length*.5,-length*.5,t)
		# Full beam aft, a fine entry forward and a raised sheer at the bow.
		var w=beam*.5*(1.0-pow(maxf(0.0,(t-.55)/.45),1.7))*(.86+.14*sin(t*PI))
		var sheer=depth*(1.0+.35*pow(t,3))
		var keel=-depth*.15*sin(t*PI)
		ring.append([Vector3(-w*(1+flare),sheer,z),Vector3(-w*.72,keel+depth*.18,z),Vector3(0,keel,z),Vector3(w*.72,keel+depth*.18,z),Vector3(w*(1+flare),sheer,z)])
	for i in rows:
		for k in 4:
			var a=ring[i][k]; var b=ring[i][k+1]; var c=ring[i+1][k]; var d=ring[i+1][k+1]
			for v in [a,c,d,a,d,b]: st.add_vertex(v)
			for v in [a,d,c,a,b,d]: st.add_vertex(v)
	# Transom.
	var aft=ring[0]
	for k in [1,2,3]:
		for v in [aft[0],aft[k],aft[k+1]]: st.add_vertex(v)
		for v in [aft[0],aft[k+1],aft[k]]: st.add_vertex(v)
	st.generate_normals()
	return st.commit()
# --- Natural motion --------------------------------------------------------
# Nothing here repeats in step: wind gusts are value noise that rolls across
# the map, every plant, bird, leaf and boat takes its own phase from a hash or
# its own noise track, and fish rises come at random (Poisson) intervals.
# Maps opt in by calling these; the reservoir calls none, so it is unchanged.

## Shared wind: direction on the ground and gust strength (0 = still). The
## same envelope runs in maps/Wind.gdshaderinc for grass, crowns and flags.
var wind_dir:=Vector2(.8,.6)
var gust:=0.0
## Sea swell height in metres, set by weather(); 0 on still water.
var swell:=0.0
var _windy:Array[ShaderMaterial]=[]
## Motion has its own random stream, so it never shifts the catch rolls.
var motion_rng:=RandomNumberGenerator.new()
var _track:=FastNoiseLite.new()
var _clock:=0.0
func windy(m:ShaderMaterial)->ShaderMaterial:
	m.set_shader_parameter('gust',gust)
	m.set_shader_parameter('wind_dir',wind_dir)
	_windy.append(m)
	return m
func set_wind(direction:Vector2,strength:float):
	wind_dir=direction.normalized()
	gust=strength
	for m in _windy:
		m.set_shader_parameter('gust',gust)
		m.set_shader_parameter('wind_dir',wind_dir)
## Same as wind_gust in Wind.gdshaderinc: 0..1, rolling downwind.
static func _w_hash(x:float)->float:
	var v=sin(x*127.1)*43758.5453
	return v-floorf(v)
static func _w_noise(x:float)->float:
	var i=floorf(x)
	var f=x-i
	f=f*f*(3.0-2.0*f)
	return lerpf(_w_hash(i),_w_hash(i+1.0),f)
func wind_gust(at:Vector3,t:=-1.0)->float:
	if t<0: t=_clock
	var s=t*.32-Vector2(at.x,at.z).dot(wind_dir)*.04
	return clampf(_w_noise(s)*.62+_w_noise(s*2.3+7.0)*.28+_w_noise(s*5.3+3.0)*.1,0.0,1.0)
## Materials that run on the place's clock (swell_time): the water when its
## swell moves, and the shore foam (shaded() adds any shader that has one).
## Built once with the place; anything that rebuilds or resets it must
## clear() this too, or dead materials keep getting the clock every frame.
var _swell_mats:Array[ShaderMaterial]=[]
## The clock the swell runs on: swell_at's default, and the water's
## swell_time, so things that ride the waves can match the drawn surface.
func swell_clock()->float:
	return _clock
## The swell's numbers, the same SWELL_* constants as maps/Swell.gdshaderinc
## (ci/godot_gate.py checks the two match): change both together.
const SWELL_DIR_A:=Vector2(.11,.19)
const SWELL_DIR_B:=Vector2(-.23,.07)
const SWELL_DIR_C:=Vector2(.05,-.29)
const SWELL_SPEED:=Vector3(.9,1.3,1.7)
const SWELL_WEIGHT:=Vector3(.5,.3,.2)
const SWELL_MIX:=Vector4(.65,.7,.013,.02)
const SWELL_BEND:=Vector2(2.0,.031)
const SWELL_HASH:=Vector2(.1031,33.33)
## Height of the sea swell at a point, as Water.gdshader and WaterReal draw it:
## the same three swells and the same noise (h, n), so whatever rides the
## waves sits on the surface as it is drawn.
func swell_at(x:float,z:float,t:=-1.0)->float:
	var k:=swell
	if k<=0.0: return 0.0
	if t<0: t=_clock
	var m:=SWELL_MIX.x+SWELL_MIX.y*_s_noise(x*SWELL_MIX.z+t*SWELL_MIX.w,z*SWELL_MIX.z)
	return k*(sin(x*SWELL_DIR_A.x+z*SWELL_DIR_A.y-t*SWELL_SPEED.x)*SWELL_WEIGHT.x
		+sin(x*SWELL_DIR_B.x+z*SWELL_DIR_B.y-t*SWELL_SPEED.y)*SWELL_WEIGHT.y
		+sin(x*SWELL_DIR_C.x+z*SWELL_DIR_C.y-t*SWELL_SPEED.z+SWELL_BEND.x*_s_noise(x*SWELL_BEND.y,z*SWELL_BEND.y))*SWELL_WEIGHT.z)*m
## h() in maps/Swell.gdshaderinc.
static func _s_hash(x:float,y:float)->float:
	var a:=_s_fract(x*SWELL_HASH.x)
	var b:=_s_fract(y*SWELL_HASH.x)
	var c:=a
	var o:=SWELL_HASH.y
	var d:=a*(b+o)+b*(c+o)+c*(a+o)
	a=_s_fract(a+d)
	b=_s_fract(b+d)
	c=_s_fract(c+d)
	return _s_fract((a+b)*c)
static func _s_fract(v:float)->float:
	return v-floorf(v)
## n() in maps/Swell.gdshaderinc: smooth value noise.
static func _s_noise(x:float,y:float)->float:
	var ix:=floorf(x)
	var iy:=floorf(y)
	var fx:=x-ix
	var fy:=y-iy
	fx=fx*fx*(3.0-2.0*fx)
	fy=fy*fy*(3.0-2.0*fy)
	return lerpf(lerpf(_s_hash(ix,iy),_s_hash(ix+1.0,iy),fx),
		lerpf(_s_hash(ix,iy+1.0),_s_hash(ix+1.0,iy+1.0),fx),fy)
## The swash's numbers, the same SWASH_* constants as maps/Swash.gdshaderinc
## (ci/godot_gate.py checks the two match): change both together.
const SWASH_WAVE:=Vector4(5.0,.09,1.3,.35)
const SWASH_SET:=Vector2(.45,.23)
## How far the water's edge rises and falls at this place, in metres (the
## "swash" in its kit; 0 still). _shore_ground() sets it.
var swash:=0.0
## The water's height above its rest level at a point of the shore, in
## metres, as WaterReal.gdshader and Ground.gdshader draw the swash: from
## `swash` below rest up to rest at the top of the longest lap. The same noise as the shader's
## (_s_noise is its n()), so it matches the drawn edge while the clock is
## young; after hours the float32 shader and this float64 copy may round a
## lap's noise differently.
func swash_at(x:float,z:float,t:=-1.0)->float:
	if swash<=0.0: return 0.0
	if t<0: t=_clock
	var phase:=t/SWASH_WAVE.x+SWASH_WAVE.z*_s_noise(x*SWASH_WAVE.y,z*SWASH_WAVE.y)
	var lap:=floorf(phase)
	var f:=phase-lap
	var reach:=1.0-SWASH_SET.x*_s_noise(x*SWASH_SET.y+lap*1.7,z*SWASH_SET.y+lap*.9)
	var shape:=smoothstep(0.0,SWASH_WAVE.w,f) if f<SWASH_WAVE.w else 1.0-smoothstep(SWASH_WAVE.w,1.0,f)
	return swash*(reach*shape-1.0)

## Photoreal tier helper: one clump of reed blades, each leaning and sized its
## own way, rooted at root_y (used by waterside planting in scanned branches).
func blade_clump(list:Array,x:float,y:float,z:float,rng:RandomNumberGenerator,root_y:float,h0:float,h1:float,sc:=1.0,spread:=.4,count:=6):
	for j in count:
		var a:=rng.randf()*TAU
		var r:=rng.randf_range(0.0,spread)
		var h:=rng.randf_range(h0,h1)*sc
		var b:=Basis(Vector3.UP,a)*Basis(Vector3.RIGHT,rng.randf_range(-.3,.3))
		list.append(Transform3D(b.scaled(Vector3(sc,h,sc)),Vector3(x+cos(a)*r,root_y+h*.5,z+sin(a)*r)))

## Wind-bent reeds and grass (Blade.gdshader) in place of stiff blades.
func reeds(poses:Array,hex:='908147',tip:='c4b673',width:=.026,stiffness:=1.0):
	var blade
	# Photoreal tier: a modelled tuft of arching, folded leaves (maps/photoreal).
	var wetland=load('res://maps/photoreal/Wetland.gd') if scanned else null
	if wetland!=null: blade=wetland.blade(width)
	else:
		blade=CylinderMesh.new()
		blade.radial_segments=3
		blade.rings=2
		blade.top_radius=0
		blade.bottom_radius=width
		blade.height=1
	var node=batch(blade,poses,windy(shaded('res://maps/Blade.gdshader',{'color':Color(hex),'tip_color':Color(tip),'stiffness':stiffness})))
	node.extra_cull_margin=1.0
	return node

## Moored boats, buoys and floats ride the swell and the chop: each has its
## own noise track for heave, roll and pitch, plus a lean away from the wind.
var _floating=[]
func float_on_water(node:Node3D,amount:=1.0):
	_floating.append({'node':node,'pos':node.position,'rot':node.rotation,'k':amount,'seed':motion_rng.randf()*1000.0,'len':2.0})
func _process(dt):
	_clock+=dt
	for m in _swell_mats: m.set_shader_parameter('swell_time',_clock)
	var t=_clock
	# Where a boat or buoy rides is where the drawn water is under it, so the
	# swell is read at its global place (the same as its own on other maps).
	for f in _floating:
		var n:Node3D=f.node
		if not is_instance_valid(n): continue
		var k:float=f.k
		var p:Vector3=f.pos
		var at:Vector3=n.global_position
		var g=wind_gust(Vector3(at.x,0,at.z),t)*gust
		var heave=_track.get_noise_2d(t*18.0,f.seed)*.05+sin(t*1.1+f.seed)*.02
		n.position.y=p.y+swell_at(at.x,at.z,t)+heave*k
		# Pitch and roll follow the swell's slope, then the chop and the wind.
		var ahead=n.global_basis.z*.9
		var side=n.global_basis.x*.6
		var slope_x=swell_at(at.x+ahead.x,at.z+ahead.z,t)-swell_at(at.x-ahead.x,at.z-ahead.z,t)
		var slope_z=swell_at(at.x+side.x,at.z+side.z,t)-swell_at(at.x-side.x,at.z-side.z,t)
		n.rotation.x=f.rot.x+atan(slope_x/1.8)+_track.get_noise_2d(t*14.0,f.seed+50.0)*.03*k
		n.rotation.z=f.rot.z-atan(slope_z/1.2)+_track.get_noise_2d(t*16.0,f.seed+90.0)*.05*k+g*.03*k
	_fly(t,dt)
	_cruise(dt,t)
	_rise(dt)
	_sound(dt)

## Live flocks keep their original count, material, and random-stream order.
## Habitat sites are authored/sampled from actual map geometry during make(),
## not from cameras. Each bird has its own local motion state and seed.
var _flocks=[]
var _bird_perches:Array[Dictionary]=[]
var _bird_last_t:=0.0
var _live_sea_birds:Node3D
func bird_perch(point:Vector3,kind:String,parent:Node3D=null)->void:
	if not point.is_finite(): return
	var support:=self if parent==null else parent
	for site:Dictionary in _bird_perches:
		if site.parent==support and point.distance_squared_to(site.point)<.49: return
	_bird_perches.append({'point':point,'kind':kind,'parent':support})
func flock(center:Vector3,radius:float,count:int,size:=1.0,color:=Color('ececea'),tips:=Color('202022'),beat_rate:=5.5,species:='gull'):
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Body: a slim diamond along -z.
	var body=[Vector3(0,0,-.32),Vector3(.045,0,0),Vector3(0,.04,0),Vector3(-.045,0,0),Vector3(0,-.035,0),Vector3(0,0,.26)]
	for tri in [[0,1,2],[0,2,3],[0,4,1],[0,3,4],[5,2,1],[5,3,2],[5,1,4],[5,4,3]]:
		for i in tri: st.add_vertex(body[i])
	# Wings: two tapering panels with a crooked elbow, swept back at the tip.
	for sx in [-1.0,1.0]:
		var w=[Vector3(.04*sx,0,-.08),Vector3(.38*sx,.02,-.06),Vector3(.78*sx,0,.1),Vector3(.38*sx,.02,.1),Vector3(.04*sx,0,.1)]
		for tri in [[0,1,4],[1,3,4],[1,2,3]]:
			for i in tri: st.add_vertex(w[i])
	# Tail.
	for v in [Vector3(-.07,0,.2),Vector3(.07,0,.2),Vector3(0,0,.4)]: st.add_vertex(v)
	st.generate_normals()
	var mm=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.use_custom_data=true
	mm.mesh=preload('res://maps/photoreal/Bird.gd').mesh() if scanned else st.commit()
	mm.instance_count=count
	unseen(mm)
	var node=MultiMeshInstance3D.new()
	node.multimesh=mm
	node.material_override=shaded('res://maps/Gull.gdshader',{'color':color,'tips':tips,'beat_rate':beat_rate,'modelled':1.0 if scanned else 0.0})
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.custom_aabb=AABB(Vector3(-BirdHabitat.REACH,-120,-BirdHabitat.REACH),Vector3(2*BirdHabitat.REACH,420,2*BirdHabitat.REACH))
	node.position=center
	add_child(node)
	var birds=[]
	for i in count:
		birds.append({'seed':motion_rng.randf()*1000.0,'phase':motion_rng.randf()*TAU,'pace':motion_rng.randf_range(.07,.13)*(1 if motion_rng.randf()<.75 else -1),'last':Vector3.ZERO,'flap':.5,'bank':0.0,'heading':0.0})
	_flocks.append({'node':node,'radius':radius,'size':size,'birds':birds,'species':species,'live':[],'buffer':PackedFloat32Array()})
	return node

func _prepare_flocks()->void:
	for fl:Dictionary in _flocks:
		if not fl.live.is_empty(): continue
		var node:MultiMeshInstance3D=fl.node
		var seeds:=[]
		for b:Dictionary in fl.birds: seeds.append(int(b.seed*100000.0))
		fl.live=BirdHabitat.prepare(self,node,Vector3.ZERO,fl.radius,fl.species,fl.size,seeds,scanned)
		fl.buffer.resize(fl.birds.size()*16)
		# A remesher may have assigned the smaller legacy bound.
		node.custom_aabb=AABB(Vector3(-BirdHabitat.REACH,-120,-BirdHabitat.REACH),Vector3(2*BirdHabitat.REACH,420,2*BirdHabitat.REACH))

## Only the actual Walker can scare a bird. Test/capture cameras cannot.
func bird_player()->Vector3:
	if not is_inside_tree(): return Vector3.INF
	var p = get_parent().get('p') if get_parent()!=null and 'p' in get_parent() else null
	return p.global_position if p is CharacterBody3D and p.is_inside_tree() else Vector3.INF

func _fly(t:float,delta:float=-1.0):
	if _flocks.is_empty(): return
	var dt:=clampf(t-_bird_last_t if delta<0.0 else delta,0.0,.1)
	_bird_last_t=t
	var player:=bird_player()
	var breeze:=Vector3(wind_dir.x,0.0,wind_dir.y)
	for fl:Dictionary in _flocks:
		var node:MultiMeshInstance3D=fl.node
		if not is_instance_valid(node): continue
		if fl.live.is_empty(): _prepare_flocks()
		var mm:MultiMesh=node.multimesh
		var visible_count:=mm.visible_instance_count
		if visible_count==0: continue
		var birds:Array=fl.birds
		var live:Array=fl.live
		var buffer:PackedFloat32Array=fl.buffer
		var size:float=fl.size
		var shown:int=birds.size() if visible_count<0 else mini(visible_count,birds.size())
		var in_tree:=node.is_inside_tree()
		var inv:=node.global_transform.affine_inverse() if in_tree else within(node,self).affine_inverse()
		var nearby:=inv*player if player.is_finite() else Vector3.INF
		var wind:=inv.basis*breeze
		var away:=0
		for i in shown:
			if BirdHabitat.on_journey(live[i].motion): away+=1
		var budget:=maxi(1,ceili(shown*.35))
		for i in shown:
			var b:Dictionary=birds[i]
			var g:BirdHabitat.Live=live[i]
			var state:=g.motion
			var was:=BirdHabitat.on_journey(state)
			state.allow_depart=away<budget
			var at:=BirdHabitat.redraw(self,node,buffer,i,g,Vector3.ZERO,size,dt,inv,nearby,wind,gust,in_tree)
			if not was and BirdHabitat.on_journey(state): away+=1
			b.last=at
			b.heading=state.heading
			b.bank=state.bank
			b.flap=state.flap
		mm.buffer=buffer
		fl.buffer=buffer

## Falling leaves or petals over a box (Leaf.gdshader), or fireflies and
## sunlit dust motes (Glow.gdshader). All their motion runs on the GPU.
func drift(kind:String,center:Vector3,extent:Vector3,count:int,params:={})->MultiMeshInstance3D:
	var quad=QuadMesh.new()
	quad.size=Vector2(2,2)
	var mm=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.mesh=quad
	mm.instance_count=count
	for i in count:
		mm.set_instance_transform(i,Transform3D(Basis(),Vector3(motion_rng.randf_range(-1,1)*extent.x,motion_rng.randf_range(-1,1)*extent.y,motion_rng.randf_range(-1,1)*extent.z)))
	var node=MultiMeshInstance3D.new()
	node.multimesh=mm
	var path='res://maps/Leaf.gdshader' if kind=='leaves' else 'res://maps/Glow.gdshader'
	var m=shaded(path,params)
	if kind=='leaves': windy(m)
	node.material_override=m
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.custom_aabb=AABB(-extent-Vector3(4,4,4),extent*2+Vector3(8,params.get('fall_height',4.0)+8,8))
	node.position=center
	add_child(node)
	return node

## A flag or banner on its pole (Flag.gdshader): x along the cloth.
func flag(pos:Vector3,angle:float,size:Vector2,a:Color,b:=Color.WHITE,stripes:=0.0,hang:=0.0)->MeshInstance3D:
	var cloth=PlaneMesh.new()
	cloth.size=size
	cloth.orientation=PlaneMesh.FACE_Z
	cloth.subdivide_width=14
	cloth.subdivide_depth=4
	cloth.center_offset=Vector3(size.x*.5,-size.y*.5,0)
	var o=draw_mesh(self,cloth,pos,windy(shaded('res://maps/Flag.gdshader',{'color_a':a,'color_b':b,'stripes':stripes,'hang':hang})))
	o.rotation.y=angle
	o.extra_cull_margin=.5
	return o

## Fish rising and jumping. rise_spots are water points (y = 0) where fish
## show; every few seconds, at random, one near the angler dimples the
## surface or leaps out, leaving spreading rings.
var rise_spots:PackedVector3Array=PackedVector3Array()
var rise_every:=8.0
## How long between rises at this hour, against that (Feeding.rise_share).
var rise_share:=1.0
var jump_share:=.35
var fish_tint:=Color('5d6458')
var _rings=[]
var _jumper:MeshInstance3D
var _jump={}
var _next_rise:=4.0
## Where and when the fish have shown lately ({'at': Vector3, 'msec': ticks}),
## kept for Spots.RISE_MSEC so several count. A cast close to any of them,
## soon after, bites differently (Spots).
var rises:Array=[]
## A power cast reaches 29.6 m. A rise past this from the eye cannot be cast
## to, so fish show only within reach.
const RISE_FAR:=29.0
func fish_rises(spots:PackedVector3Array,every:=8.0,jumps:=.35,tint:=Color('5d6458')):
	rise_spots=spots
	rise_every=every
	jump_share=jumps
	fish_tint=tint
	for i in 4:
		var card=PlaneMesh.new()
		card.size=Vector2(4,4)
		var o=draw_mesh(self,card,Vector3(0,-50,0),shaded('res://maps/Ripple.gdshader',{'age':10.0}))
		o.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		o.visible=false
		_rings.append(o)
	var body=SphereMesh.new()
	body.radial_segments=10
	body.rings=6
	body.radius=.5
	body.height=1.0
	var skin=StandardMaterial3D.new()
	skin.albedo_color=tint
	skin.metallic=.55
	skin.roughness=.35
	_jumper=draw_mesh(self,body,Vector3(0,-50,0),skin)
	_jumper.visible=false
	if scanned and ResourceLoader.exists(SPLASH):
		var visual=load(SPLASH).make_rise_fish()
		visual.weights=species_weights()
		_jumper.add_child(visual)
	_next_rise=motion_rng.randf_range(2.0,every)
## Water spots from a scan of the map: deep enough, open and castable.
func scan_rise_spots(half:float,step:=3.0,min_depth:=-.5)->PackedVector3Array:
	var out=PackedVector3Array()
	var x=-half
	while x<=half:
		var z=-half
		while z<=half:
			var p=Vector3(x,0,z)
			if height(x,z)<=min_depth and shore(x,z)<-1.5 and not cast_blocked(p): out.append(p)
			z+=step
		x+=step
	return out
## The water of the photoreal tier heaves under the ring itself: centre x, z,
## its age, and how strong it is (0 none).
var _risen:=Vector4(0,0,9,0)
func _ring_at(p:Vector3,scale:=1.0):
	if scanned and water!=null and water.material_override is ShaderMaterial and water.material_override.shader.resource_path.ends_with('WaterReal.gdshader'):
		_risen=Vector4(p.x,p.z,0.0,scale)
		if _live!=null: _live.strike(p,.10*scale)
		return
	for o in _rings:
		var m:ShaderMaterial=o.material_override
		if float(m.get_shader_parameter('age'))>3.2:
			o.position=Vector3(p.x,swell_at(p.x,p.z)+.02,p.z)
			o.visible=true
			m.set_shader_parameter('age',0.0)
			m.set_shader_parameter('scale',scale)
			return
func _rise(dt:float):
	if rise_spots.is_empty(): return
	if _risen.w>0.0:
		_risen.z+=dt
		if _risen.z>4.0: _risen.w=0.0
		water.material_override.set_shader_parameter('risen',_risen)
	for o in _rings:
		if o.visible:
			var m:ShaderMaterial=o.material_override
			var age=float(m.get_shader_parameter('age'))+dt
			m.set_shader_parameter('age',age)
			o.position.y=swell_at(o.position.x,o.position.z)+.02
			if age>3.2: o.visible=false
	if not _jump.is_empty():
		_jump.t+=dt
		var u:float=_jump.t
		var v0:float=_jump.v
		var y=v0*u-4.9*u*u
		var p:Vector3=_jump.from+_jump.dir*u*_jump.run
		_jumper.position=Vector3(p.x,y-.05,p.z)
		_jumper.basis=Basis.looking_at(_jump.dir*_jump.run+Vector3(0,v0-9.8*u,0),Vector3.UP)*Basis.from_scale(_jump.scale)
		if y<-.15 and u>.1:
			_ring_at(p,1.2)
			_splash_at(p,-14.0,LEAPS[motion_rng.randi()%LEAPS.size()])
			splash_burst(p,.6,.6)
			_jumper.visible=false
			_jump={}
	_next_rise-=dt
	if _next_rise>0: return
	# Poisson timing: exponential gaps around rise_every seconds.
	_next_rise=-log(maxf(.001,motion_rng.randf()))*rise_every*rise_share+.8
	var cam=get_viewport().get_camera_3d() if is_inside_tree() else null
	var eye:Vector3=cam.global_position if cam else Vector3.ZERO
	var fwd:Vector3=-cam.global_basis.z if cam else Vector3.FORWARD
	for attempt in 12:
		var p=rise_spots[motion_rng.randi()%rise_spots.size()]
		var to=p-eye
		to.y=0
		var d=to.length()
		if d<7.0 or d>RISE_FAR or to.normalized().dot(Vector3(fwd.x,0,fwd.z).normalized())<.2: continue
		if motion_rng.randf()<jump_share and _jump.is_empty():
			var dir=Vector3.FORWARD.rotated(Vector3.UP,motion_rng.randf()*TAU)
			var length=motion_rng.randf_range(.22,.5)
			_jump={'from':p,'dir':dir,'run':motion_rng.randf_range(.6,1.4),'v':motion_rng.randf_range(2.2,3.4),'t':0.0,'scale':Vector3(length*.32,length*.36,length)}
			_jumper.visible=true
			_ring_at(p,1.1)
			_splash_at(p,-22.0)
		else:
			_ring_at(p,motion_rng.randf_range(.55,.9))
		var stamp:=Time.get_ticks_msec()
		rises=rises.filter(func(r): return stamp-int(r.get('msec',stamp))<=Spots.RISE_MSEC)
		rises.append({'at':p,'msec':stamp})
		return

# --- Sound -----------------------------------------------------------------
# Lake owns the three ambience beds (a place can swap their streams through
# ambience()); a place adds positional sounds of its own here. They only play
# while the game's sound is on (Lake calls set_audible).
var audible:=false
var _emitters:Array[AudioStreamPlayer3D]=[]
var _timed=[]
var _splash:AudioStreamPlayer3D
## A looping sound fixed in the world, louder as the angler comes closer and
## duller with distance (the 3D player's air absorption filter).
func emitter(path:String,pos:Vector3,unit_size:=8.0,volume_db:=0.0,max_distance:=0.0,parent:Node=null)->AudioStreamPlayer3D:
	var s=AudioStreamPlayer3D.new()
	s.stream=load(path)
	if not s.stream.loop: s.stream.loop=true
	s.unit_size=unit_size
	s.volume_db=volume_db
	# Right beside it a sound is as loud as itself and no more: the engine would
	# add up to 3 dB over that, and one walked past burst out of the rest.
	s.max_db=minf(3.0,volume_db)
	s.max_distance=max_distance
	s.attenuation_filter_cutoff_hz=6000
	s.attenuation_filter_db=-18
	s.position=pos
	(parent if parent else self).add_child(s)
	_emitters.append(s)
	if audible: s.play(motion_rng.randf()*s.stream.get_length())
	return s
## A sound that plays once every so often (seconds between low and high),
## at pos or riding on a node such as a flock.
func now_and_then(path:String,where,low:float,high:float,unit_size:=20.0,volume_db:=0.0)->AudioStreamPlayer3D:
	var s=AudioStreamPlayer3D.new()
	s.stream=load(path)
	s.unit_size=unit_size
	s.volume_db=volume_db
	s.attenuation_filter_cutoff_hz=6000
	s.attenuation_filter_db=-14
	if where is Node3D: where.add_child(s)
	else:
		s.position=where
		add_child(s)
	_timed.append({'player':s,'low':low,'high':high,'next':motion_rng.randf_range(low*.3,high*.6)})
	return s
## One gull crying near by, at a point or from a flock: a real bird, never the
## same cry twice running, and silent through the night.
const GULL_CRY:='res://maps/audio/gull_cry_%d.ogg'
func gull_cries(where,low:float,high:float,unit_size:=20.0,volume_db:=0.0)->AudioStreamPlayer3D:
	var s:=now_and_then(GULL_CRY % 1,where,low,high,unit_size,volume_db)
	var cries:=AudioStreamRandomizer.new()
	cries.playback_mode=AudioStreamRandomizer.PLAYBACK_RANDOM_NO_REPEATS
	cries.random_volume_offset_db=3.0
	for i in range(1,6): cries.add_stream(-1,load(GULL_CRY % i))
	s.stream=cries
	_timed[-1].quiet='night'
	return s
func set_audible(on:bool):
	audible=on
	for s in _emitters:
		if on: s.play(motion_rng.randf()*s.stream.get_length())
		else: s.stop()
	for item in _timed:
		if not on: item.player.stop()
	if not on and _splash: _splash.stop()
## dB to add to the wind bed as gusts roll past the angler.
func gust_db(at:Vector3)->float:
	if gust<=0.0: return 0.0
	return (wind_gust(at)-.45)*gust*16.0
## The game's hour and weather, and the rod's tip while it is still (else
## INF). Lake passes them on every played frame; a place with animals listens.
var _cry_hour:='day'
func hear(period:String,weather_id:String,_rod_tip:=Vector3.INF)->void:
	_cry_hour=period
	if skies!=null: skies.want(period,weather_id)
## What can be heard here now, by name, for the lodge's page.
func heard(_period:String,_weather:String)->PackedStringArray: return PackedStringArray()
func _sound(dt:float):
	for item in _timed:
		item.next-=dt
		if item.next<=0:
			item.next=motion_rng.randf_range(item.low,item.high)
			if audible and item.get('quiet','')!=_cry_hour:
				item.player.pitch_scale=motion_rng.randf_range(.94,1.06)
				item.player.play()
## The photoreal tier's splash (maps/photoreal/Splash.gd): droplets, fine
## spray and a spreading foam patch where something breaks the surface.
## force 1 is a fish falling back; share thins it for small splashes.
## Returns false off that tier, where callers keep their own splash.
const SPLASH:='res://maps/photoreal/Splash.gd'
var _splash_fx # maps/photoreal/Splash.gd, built on first use.
## The part of the water that answers to what touches it (LiveWater.gd), or null.
const LIVE_WATER:='res://maps/photoreal/LiveWater.gd'
var _live
func _live_water(m:ShaderMaterial):
	var made=load(LIVE_WATER).new()
	if not made.setup(m):
		made.free()
		return null
	add_child(made)
	return made
## A ring on the water where something touched it and threw none up.
func touch_water(at:Vector3,force:float)->void:
	if _live!=null: _live.strike(at,force)
## What moves at the surface, told where it is each step: `under` is its height
## over the water as it lies there, `broad` how wide it is (LiveWater.passing).
func pass_water(key:StringName,at:Vector3,under:float,broad:float,dt:float)->void:
	if _live!=null: _live.passing(key,at,under,broad,dt)
## 물살에 서 있는 것 둘레로 하류 쪽 V자 물결을 그린다(LiveWater.draw_through).
func flow_wake(from:Vector2,to:Vector2,broad:=.12,share:=1.0)->void:
	if _live!=null: _live.draw_through(from,to,broad,share)
## How much the rings lift the water at a point, for what floats on it.
func ripple_at(at:Vector3)->float:
	return _live.height_at(at) if _live!=null else 0.0
## Something broke the surface at a point (LakeLife's fry bolt from it).
signal splashed(at:Vector3,force:float)
## Draws one splash at `at`, somewhere out of sight, so the first real one does
## not stop the game while its pipelines are made (scripts/Warmup.gd).
func warm_splash(at:Vector3)->void:
	if not scanned or not ResourceLoader.exists(SPLASH): return
	if _splash_fx==null:
		_splash_fx=load(SPLASH).new()
		add_child(_splash_fx)
	_splash_fx.warm(at)
func splash_burst(at:Vector3,force:=1.0,share:=1.0,foam:=true)->bool:
	splashed.emit(at,force)
	if not scanned or not ResourceLoader.exists(SPLASH): return false
	if foam and _live!=null and at.y<swell_at(at.x,at.z)+.3: _live.strike(at,force)
	if _splash_fx==null:
		_splash_fx=load(SPLASH).new()
		add_child(_splash_fx)
	_splash_fx.burst(at,force,share,foam)
	return true
## A big fish falling back, in three recordings.
const LEAPS:=[preload('res://assets/audio/fish_leap_1.ogg'),preload('res://assets/audio/fish_leap_2.ogg'),preload('res://assets/audio/fish_leap_3.ogg')]
const DROP:=preload('res://nature/cast.mp3')
func _splash_at(p:Vector3,loud:float,what:AudioStream=DROP):
	if not audible: return
	if _splash==null:
		_splash=AudioStreamPlayer3D.new()
		_splash.unit_size=6
		add_child(_splash)
	_splash.stream=what
	_splash.position=p
	_splash.volume_db=loud
	_splash.pitch_scale=motion_rng.randf_range(1.15,1.6) if what==DROP else motion_rng.randf_range(.92,1.1)
	_splash.play()

# --- Scenery helpers ---------------------------------------------------------

## Distant mountains as one strip between two bearings (radians, 0 = -z, then
## turning toward +x), their feet nearer than their peaks so slopes face you.
var haze_color:=Color('97abb4')
var haze_density:=.0056
func ridges(center:Vector3,radius:float,a0:float,a1:float,top:float,hex:String,jag:=.5,steps:=120,salt:=0.0)->MeshInstance3D:
	# Distant hills: the air between does the work of fog here, mixed in by
	# distance once, so that far ridges read as blue-grey silhouettes with
	# darker forested feet rather than as flat pale walls.
	var air=clampf(1.0-exp(-haze_density*radius*.55),0.0,.78)
	var base=Color(hex)
	if scanned and look.get('lit_ridges',true):
		return _ridges_lit(center,radius,a0,a1,top,jag,steps,salt,air,hex)
	if scanned:
		# Photoreal tier: distant forested hills sit back as muted, darker
		# grey-green under more air, instead of saturated green cut-outs.
		var hill_lum=base.r*.299+base.g*.587+base.b*.114
		base=Color(hill_lum,hill_lum,hill_lum).lerp(base,.55).darkened(.12)
		air=clampf(air*1.15+.10,0.0,.85)
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows=[]
	for i in steps+1:
		var a=lerpf(a0,a1,float(i)/steps)
		var dir=Vector3(sin(a),0,-cos(a))
		var h=top*(.62+.38*noise.get_noise_1d(a*70+salt))+top*jag*.25*noise.get_noise_1d(a*260+salt*3)
		h=maxf(h,top*.15)
		var near=radius-h*1.8
		var shade=1.0+.12*noise.get_noise_1d(a*400+salt*5)
		# Photoreal tier: wooded slopes with dark gullies and sunnier crowns
		# instead of one flat green wall; the web multiplies by one.
		var mott:=Vector3.ONE
		if scanned:
			var g1:=noise.get_noise_1d(a*1750.0+salt*9.0)
			var g2:=noise.get_noise_1d(a*3300.0+salt*4.0+7.0)
			var g3:=noise.get_noise_1d(a*820.0+salt*2.0+13.0)
			mott=Vector3((.76+.22*g1)*(.9+.16*g2)*(.94+.10*g3),
				(.82+.2*g1)*(.92+.11*g2)*(.97+.08*g3),
				(.74+.16*g1)*(.9+.14*g2)*(.9+.12*g3))
		rows.append([[center+dir*near+Vector3(0,-4,0),.62*shade,mott],
			[center+dir*(radius-h*.7)+Vector3(0,h*.62,0),.86*shade,mott],
			[center+dir*radius+Vector3(0,h,0),1.0*shade,mott]])
	for i in steps:
		for k in 2:
			var a=rows[i][k]; var b=rows[i][k+1]; var c=rows[i+1][k]; var d=rows[i+1][k+1]
			for v in [a,b,d,a,d,c]:
				var mv:Vector3=v[2]
				var c0=Color(base.r*v[1]*mv.x,base.g*v[1]*mv.y,base.b*v[1]*mv.z)
				st.set_color(c0.lerp(haze_color,air*(.8+.25*(v[1]-.62))))
				st.add_vertex(v[0])
	st.generate_normals()
	var m=StandardMaterial3D.new()
	m.vertex_color_use_as_albedo=true
	m.vertex_color_is_srgb=true
	m.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	unlit.append(m)
	m.disable_fog=true
	m.cull_mode=BaseMaterial3D.CULL_DISABLED
	var o=draw_mesh(self,st.commit(),Vector3.ZERO,m)
	o.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return o

## Photoreal tier: the same skyline as ridges(), built as real wooded hills
## (a heightfield in angle and depth with gullies cut by noise), lit by the
## sun and painted by Mountain.gdshader as forest under its own air, instead
## of a flat strip with vertical colour bands.
func _ridges_lit(center:Vector3,radius:float,a0:float,a1:float,top:float,jag:float,steps:int,salt:float,air:float,hex:String)->MeshInstance3D:
	var cols:=steps*3+1
	var rows_n:=16
	var depth:=top*2.4
	var unit_m:=7.0
	var pos:=PackedVector3Array()
	var hgt:=PackedFloat32Array()
	pos.resize(cols*rows_n)
	hgt.resize(cols*rows_n)
	for i in cols:
		var a:=lerpf(a0,a1,float(i)/(cols-1))
		var dir:=Vector3(sin(a),0,-cos(a))
		var crest:float=top*(.62+.38*noise.get_noise_1d(a*70+salt))+top*jag*.25*noise.get_noise_1d(a*260+salt*3)
		crest=maxf(crest,top*.15)
		for j in rows_n:
			var u:=float(j)/(rows_n-1)             # 0 front foot .. 1 behind the crest
			var r:=radius-depth*.7+depth*u
			var p:=center+dir*r
			# Rise to the crest at u ~ .75, fall away behind it.
			var prof:=sin(clampf(u/.75,0.0,1.0)*PI*.5) if u<.75 else 1.0-(u-.75)/.25*.6
			var detail:=noise.get_noise_2d(p.x*.045+salt,p.z*.045)*.18+noise.get_noise_2d(p.x*.13,p.z*.13+salt)*.07
			var h:=crest*clampf(prof+detail*prof,0.0,1.2)-4.0*(1.0-prof)*float(u<.75)
			pos[j*cols+i]=Vector3(p.x,h,p.z)
			hgt[j*cols+i]=h
	var nrm:=PackedVector3Array()
	var col:=PackedColorArray()
	nrm.resize(cols*rows_n)
	col.resize(cols*rows_n)
	for j in rows_n:
		for i in cols:
			var k:=j*cols+i
			var tx:=pos[j*cols+mini(i+1,cols-1)]-pos[j*cols+maxi(i-1,0)]
			var tz:=pos[mini(j+1,rows_n-1)*cols+i]-pos[maxi(j-1,0)*cols+i]
			var n:=tx.cross(tz).normalized()
			if n.y<0: n=-n
			nrm[k]=n
			var ring:=(hgt[j*cols+mini(i+3,cols-1)]+hgt[j*cols+maxi(i-3,0)])*.5
			var hollow:=clampf((ring-hgt[k])/(top*.08),0.0,1.0)
			# Forest height band (km) for the paint, not the real altitude.
			col[k]=Color(hollow,(.6+.5*clampf(hgt[k]/maxf(top,1.0),0.0,1.0))/4.0,0,1)
	var idx:=PackedInt32Array()
	for j in rows_n-1:
		for i in cols-1:
			var a:=j*cols+i
			var b:=a+1
			var c:=a+cols
			var d:=c+1
			if (pos[c]-pos[a]).cross(pos[b]-pos[a]).y>0:
				idx.append_array([a,b,c,b,d,c])
			else:
				idx.append_array([a,c,b,b,c,d])
	var arrays:=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=pos
	arrays[Mesh.ARRAY_NORMAL]=nrm
	arrays[Mesh.ARRAY_COLOR]=col
	arrays[Mesh.ARRAY_INDEX]=idx
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var m:=ShaderMaterial.new()
	m.shader=load('res://maps/Mountain.gdshader')
	m.set_shader_parameter('haze',haze_color)
	m.set_shader_parameter('unit_m',unit_m)
	m.set_shader_parameter('snow_line',99.0)
	m.set_shader_parameter('tree_line',99.0)
	m.set_shader_parameter('air_base',clampf(air*1.1,0.0,.8))
	m.set_shader_parameter('air_top',clampf(air*.85,0.0,.8))
	m.set_shader_parameter('autumn',float(look.get('ridge_autumn',0.0)))
	# Keep the place's own hill colour: the forest paint is tinted toward
	# it (a reference fir green maps to white).
	var hill:=Color(hex)
	var ref:=Color(.13,.19,.12)
	m.set_shader_parameter('forest_tint',Vector3(clampf(hill.r/ref.r*.5+.5,.5,1.8),clampf(hill.g/ref.g*.5+.5,.5,1.8),clampf(hill.b/ref.b*.5+.5,.5,1.8)))
	m.set_shader_parameter('ground_air',false)
	m.set_shader_parameter('hides',clampf(radius/400.0,.3,1.0))
	m.set_shader_parameter('canopy',1.0)
	var o:=MeshInstance3D.new()
	o.mesh=mesh
	o.material_override=m
	o.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(o)
	return o

## A boat (or anything) that cruises a closed loop of waypoints on the water,
## turning along a smooth curve, riding the swell and heeling in the turns.
var _sailing=[]
func sail(node:Node3D,waypoints:Array,speed:=3.0,start:=0.0):
	var pts=PackedVector3Array()
	var n=waypoints.size()
	for i in n:
		var p0:Vector3=waypoints[(i-1+n)%n]; var p1:Vector3=waypoints[i]; var p2:Vector3=waypoints[(i+1)%n]; var p3:Vector3=waypoints[(i+2)%n]
		for k in 24:
			var t=k/24.0
			pts.append(.5*((2*p1)+(-p0+p2)*t+(2*p0-5*p1+4*p2-p3)*t*t+(-p0+3*p1-3*p2+p3)*t*t*t))
	var acc=PackedFloat32Array([0.0])
	for i in range(1,pts.size()+1): acc.append(acc[-1]+pts[i-1].distance_to(pts[i%pts.size()]))
	_sailing.append({'node':node,'pts':pts,'acc':acc,'speed':speed,'d':start*acc[-1],'yaw':0.0,'heel':0.0,'seed':motion_rng.randf()*500})
func _cruise(dt:float,t:float):
	for b in _sailing:
		var total:float=b.acc[-1]
		b.d=fmod(b.d+b.speed*dt,total)
		var i=b.acc.bsearch(b.d)-1
		i=clampi(i,0,b.pts.size()-1)
		var a:Vector3=b.pts[i]
		var c:Vector3=b.pts[(i+1)%b.pts.size()]
		var u=(b.d-b.acc[i])/maxf(.001,b.acc[i+1]-b.acc[i])
		var p=a.lerp(c,u)
		var yaw=atan2(-(c-a).x,-(c-a).z)
		var turn=wrapf(yaw-b.yaw,-PI,PI)
		b.yaw=yaw
		b.heel=lerpf(b.heel,clampf(turn*30.0,-.12,.12),.05)
		var n:Node3D=b.node
		n.position=Vector3(p.x,swell_at(p.x,p.z,t)+_track.get_noise_2d(t*20,b.seed)*.04,p.z)
		n.rotation=Vector3(swell_at(p.x,p.z-1.5,t)-swell_at(p.x,p.z+1.5,t),yaw,b.heel)

## A boat assembled from a hull and parts, bow toward -z, waterline at y=0.
## kind: fishing (Korean coastal boat), jon (aluminium flat), row, canoe.
func boat(kind:String,trim:='2f5f9e')->Node3D:
	var root=Node3D.new()
	add_child(root)
	var shell:ArrayMesh
	var skin
	match kind:
		'fishing':
			shell=hull(9.0,2.9,1.25,.12)
			skin=paint('f1efe8',.55)
		'jon':
			shell=hull(4.4,1.55,.5,.02)
			skin=paint('9aa3a6',.38,.65)
		'row':
			shell=hull(3.7,1.35,.5,.2)
			skin=material(PLANKS[3])
		_:
			shell=hull(5.2,.72,.38,.05)
			skin=material(PLANKS[4])
	draw_mesh(root,shell,Vector3(0,-.45 if kind=='fishing' else -.18,0),skin)
	var deck=BoxMesh.new()
	match kind:
		'fishing':
			deck.size=Vector3(2.7,.1,8.2)
			draw_mesh(root,deck,Vector3(0,.55,.2),paint('8b8f8c',.8))
			var band=BoxMesh.new()
			band.size=Vector3(3.36,.22,7.0)
			draw_mesh(root,band,Vector3(0,.55,.5),paint(trim,.5))
			# Wheelhouse with dark windows, a mast, lamps and work lights.
			var house=BoxMesh.new()
			house.size=Vector3(1.9,1.6,2.2)
			draw_mesh(root,house,Vector3(0,1.4,1.6),paint('f4f2ec',.5))
			var glass=BoxMesh.new()
			glass.size=Vector3(1.94,.45,2.24)
			draw_mesh(root,glass,Vector3(0,1.75,1.6),paint('1d2a33',.15,.3))
			var roof=BoxMesh.new()
			roof.size=Vector3(2.1,.12,2.5)
			draw_mesh(root,roof,Vector3(0,2.26,1.6),paint(trim,.5))
			var mast=CylinderMesh.new()
			mast.top_radius=.04
			mast.bottom_radius=.06
			mast.height=4.6
			draw_mesh(root,mast,Vector3(0,3.5,.3),paint('d9d6cc',.6))
			var spar=BoxMesh.new()
			spar.size=Vector3(2.2,.06,.06)
			draw_mesh(root,spar,Vector3(0,4.4,.3),paint('d9d6cc',.6))
			for x in [-1.0,1.0]:
				var bulb=SphereMesh.new()
				bulb.radius=.13
				bulb.height=.26
				draw_mesh(root,bulb,Vector3(x,4.25,.3),glow('fff3d6',.6))
			# Fishing flags (pungeogi) streaming from the mast.
			flag(Vector3(0,5.7,.3),0.0,Vector2(1.1,.7),Color('d8262c'),Color('f2d23a'),4.0).reparent(root,false)
			flag(Vector3(0,4.9,.3),PI,Vector2(.9,.55),Color('1f5bb5'),Color('2f9e5a'),2.0).reparent(root,false)
			for z in [-1.8,-.4,3.2]:
				var tyre=TorusMesh.new()
				tyre.inner_radius=.18
				tyre.outer_radius=.32
				for x in [-1.62,1.62]:
					var o=draw_mesh(root,tyre,Vector3(x,.3,z),paint('1c1c1c',.9))
					o.rotation.z=PI/2
		'jon':
			deck.size=Vector3(1.4,.05,4.0)
			draw_mesh(root,deck,Vector3(0,.0,0),paint('7f8789',.5,.6))
			var motor=BoxMesh.new()
			motor.size=Vector3(.36,.5,.4)
			draw_mesh(root,motor,Vector3(0,.42,2.35),paint('1d1f22',.4))
			var leg=BoxMesh.new()
			leg.size=Vector3(.1,.7,.14)
			draw_mesh(root,leg,Vector3(0,-.1,2.42),paint('2b2d30',.4))
			for z in [-.6,.8]:
				var seat=BoxMesh.new()
				seat.size=Vector3(1.5,.05,.3)
				draw_mesh(root,seat,Vector3(0,.3,z),paint('8d9496',.4,.6))
		'row':
			for z in [-.5,.6]:
				var thwart=BoxMesh.new()
				thwart.size=Vector3(1.3,.05,.26)
				draw_mesh(root,thwart,Vector3(0,.22,z),material(PLANKS[5]))
			for x in [-1.0,1.0]:
				var oar=CylinderMesh.new()
				oar.top_radius=.025
				oar.bottom_radius=.025
				oar.height=2.4
				var o=draw_mesh(root,oar,Vector3(x*.55,.28,.1),material(PLANKS[1]))
				o.rotation=Vector3(PI/2,x*.25,x*.22)
		_:
			deck.size=Vector3(.5,.04,4.2)
			draw_mesh(root,deck,Vector3(0,-.12,0),material(PLANKS[6]))
			var paddle=CylinderMesh.new()
			paddle.top_radius=.02
			paddle.bottom_radius=.02
			paddle.height=1.6
			var o=draw_mesh(root,paddle,Vector3(.12,.1,.4),material(PLANKS[1]))
			o.rotation=Vector3(PI/2-.1,.1,0)
	return root

## A shader material from maps/, with parameters.
func shaded(path:String,params:={})->ShaderMaterial:
	var m=ShaderMaterial.new()
	m.shader=load(path)
	for k in params: m.set_shader_parameter(k,params[k])
	for u in (m.shader.get_shader_uniform_list() if m.shader else []):
		if u.name=='swell_time':
			m.set_shader_parameter('swell_time',_clock)
			_swell_mats.append(m)
	return m

# --- Nature kit by the water (photoreal tier) ------------------------------

## Sets the baked nature kit (maps/photoreal/NatureKit.gd) along this place's
## water, by the "kit" rows in its look (tools/scenery/README.md §1): reeds
## and cover as MultiMeshes in bands of shore distance, boulders half in the
## water, deadwood and solid trees on the bank, all swaying in the place's
## wind. Photoreal tier only; it draws from its own random stream, so nothing
## else in the place moves. A place shapes it with the kit_ hooks below.
func waterside_kit()->void:
	if not scanned or not look.get('kit') is Dictionary: return
	var spec:Dictionary=look.kit
	var kit=load('res://maps/photoreal/NatureKit.gd')
	if kit==null or not kit.has('reeds'): return
	var rng=RandomNumberGenerator.new()
	rng.seed=int(spec.get('seed',1))
	var water:float=float(spec.get('water',0.0))
	# The ground's wet rim and swash film (_shore_ground, which ground() and
	# weather() call too, whichever of them comes last).
	_shore_ground()
	# Cover: [piece, shore distance from, to, how many, scale from, to].
	for row in spec.get('cover',[]):
		var m:Array=kit.mesh(row[0])
		if m.is_empty(): continue
		var poses=[]
		var placed=0
		var tries=0
		while placed<row[3] and tries<row[3]*40:
			tries+=1
			var at:Vector2=kit_spot(rng,'cover',row[1],row[2])
			var d=shore(at.x,at.y)
			if d<row[1] or d>row[2] or not kit_clear(at.x,at.y,1.0) or kit_path(at.x,at.y): continue
			var s=rng.randf_range(row[4],row[5])
			var b=Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3.ONE*s)
			# One the place thins out (kit_keep) still counts, so the rolls and
			# every other piece stay where they were.
			placed+=1
			if not kit_keep(row[0],at,s): continue
			poses.append(Transform3D(b,Vector3(at.x,drawn_height(at.x,at.y)-.06,at.y))*m[1])
		var wetland=kit._wetland()
		if wetland!=null and wetland.has(row[0]):
			wetland.batch_cover(self,row[0],poses,float(spec.get('cover_range',140.0)))
			continue
		var node=batch(m[0],poses,null)
		node.set_meta(&'laid_poses',poses) # Asking the renderer for them waits.
		node.visibility_range_end=float(spec.get('cover_range',140.0))
		node.visibility_range_end_margin=10.0
		if row[0]=='grass': node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Boulders half in the water, wet to the splash line, each sunk by an
	# eighth of its height.
	var rocks:Dictionary=spec.get('rocks',{})
	var stones:Array=rocks.get('pieces',['boulder_moss','boulder_wet','slab_moss'])
	var band:Array=rocks.get('d',[-.7,.9])
	var size:Array=rocks.get('tall',[.9,1.9])
	for i in int(rocks.get('count',0)):
		for t in 30:
			var at:Vector3=kit_shore(rng,band[0],band[1])
			if not at.is_finite() or not kit_clear(at.x,at.z,2.0): continue
			var tall=rng.randf_range(size[0],size[1])
			if not kit_rock_ok(at,tall): continue
			var rock=kit.piece(stones[i%stones.size()],tall)
			if rock==null: break
			rock.rotation.y=rng.randf()*TAU
			rock.position=Vector3(at.x,drawn_height(at.x,at.z)-.12*tall,at.z)
			if not kit_settle(rock):
				rock.free()
				continue
			add_child(rock)
			kit.wet(rock,water,.3)
			for mesh in rock.find_children('*','MeshInstance3D',true,false): mesh.visibility_range_end=160.0
			break
	# Deadwood and trees: [piece, how many, shore distance from, to, size from,
	# to, tree]. Trees by height in metres, deadwood by a factor of its size.
	for row in spec.get('wood',[]):
		var placed=0
		var tries=0
		while placed<row[1] and tries<row[1]*60:
			tries+=1
			var at:Vector2=kit_spot(rng,'wood',row[2],row[3])
			var d=shore(at.x,at.y)
			if d<row[2] or d>row[3] or not kit_clear(at.x,at.y,4.0 if row[6] else 1.5) or kit_path(at.x,at.y): continue
			if row[6] and not kit_tree_ok(at): continue
			var tall=rng.randf_range(row[4],row[5])
			if not row[6]: tall*=kit.height_of(row[0])
			var node=kit.piece(row[0],tall)
			if node==null: break
			node.rotation.y=rng.randf()*TAU
			node.position=Vector3(at.x,drawn_height(at.x,at.y)-.25,at.y)
			if row[0]=='log': _lay_log(node,float(kit.kit().pieces.log.max[0]))
			elif row[0]=='stump': _seat_stump(node,float(kit.kit().pieces.stump.max[0]))
			if not kit_settle(node):
				node.free()
				continue
			add_child(node)
			for mesh in node.find_children('*','MeshInstance3D',true,false):
				mesh.visibility_range_end=260.0 if row[6] else 120.0
			if row[6]: solid(node.position+Vector3.UP*2,Vector3(.5,5,.5))
			placed+=1
	for mat in kit.foliage_materials(): windy(mat)

## A candidate spot (x, z) for the kit: band is 'cover' (the water's edge) or
## 'wood' (the bank), d_from..d_to the shore distances it wants. Anywhere on
## the ground by default; a place aims it at its own shore.
func kit_spot(rng:RandomNumberGenerator,_band:String,_d_from:float,_d_to:float)->Vector2:
	return Vector2(rng.randf_range(-110,110),rng.randf_range(-110,110))
## The waterside numbers the ground and the water share: the kit's, or at a
## place without a kit its look's "shore" (swash, wet_rim, wet_breakup,
## wet_gloss; tools/scenery/README.md section 1). Empty when it has neither.
func _shore_spec()->Dictionary:
	var kit=look.get('kit')
	if kit is Dictionary: return kit
	var spec=look.get('shore')
	return spec if spec is Dictionary else {}
## Photoreal tier: the ground's wet rim and swash film at the water's rest
## height. Called by ground(), weather() and waterside_kit(); the rest height
## is the water node's once weather() has made it (the kit's "water" until
## then, as in the kit sheets, which skip weather()), so the film and the
## water's edge meet wherever a place sets its water.
func _shore_ground()->void:
	if not scanned or _land==null or not _land.material_override is ShaderMaterial: return
	var spec:=_shore_spec()
	if spec.is_empty(): return
	var gm:ShaderMaterial=_land.material_override
	var rest:float=(water as Node3D).position.y if water is Node3D else float(spec.get('water',0.0))
	# The wet rim (Ground.gdshader): soaked up to where the water laps,
	# darker toward the water, its top wandering along the shore so the reeds
	# and boulders stand in wet ground rather than on dry litter.
	var rim:=float(spec.get('wet_rim',0.0))
	if rim>0.0:
		gm.set_shader_parameter('wet_level',rest+rim)
		gm.set_shader_parameter('wet_breakup',float(spec.get('wet_breakup',rim*.6)))
		# Damp, not polished: at the shallow angles of a bank seen from the
		# water a lower roughness mirrors the sky and the rim reads silver.
		if spec.has('wet_gloss'): gm.set_shader_parameter('wet_gloss',float(spec.wet_gloss))
		if spec.has('wet_shine'): gm.set_shader_parameter('wet_shine',float(spec.wet_shine))
		# A place whose wet band is a flat line rather than a wandering one
		# (the tidal flat: wet_breakup 0) can set its width too.
		if spec.has('wet_edge'): gm.set_shader_parameter('wet_edge',float(spec.wet_edge))
	# The swash (maps/Swash.gdshaderinc): the ground's wet film follows the
	# water's edge up the bank and back, on the place's clock (swell_time,
	# which shaded() may have handed it already); the water gets it in
	# weather().
	swash=float(spec.get('swash',0.0))
	if swash>0.0:
		gm.set_shader_parameter('swash',swash)
		gm.set_shader_parameter('swash_rest',rest)
		if not _swell_mats.has(gm): _swell_mats.append(gm)
## Photoreal tier: the water's mirror camera looks up from under the water,
## where the bed between it and the surface would hide what the water
## reflects, so the ground leaves out what lies below the water for it
## (Ground.gdshader mirror_level). At the kit places and where the look sets
## "mirror_clip"; called once both the ground and the water exist, whichever
## comes last. The clip is the plane the mirror turns over, y 0
## (reflect_lake puts the mirror camera at the eye's height below it), not
## the water node's own height. cypress_bayou has no "mirror_clip" though its
## ground and depths are like the others': it was left out on the owner's word
## that that place stays as it is.
func _clip_mirror()->void:
	if not scanned or not look.get('mirror_clip',look.get('kit') is Dictionary): return
	if _land==null or not water is Node3D or not _land.material_override is ShaderMaterial: return
	(_land.material_override as ShaderMaterial).set_shader_parameter('mirror_level',0.0)
## A point on the shore between two shore distances for a boulder, or
## Vector3.INF when none turned up.
func kit_shore(rng:RandomNumberGenerator,d_from:float,d_to:float)->Vector3:
	for k in 60:
		var at:=kit_spot(rng,'cover',d_from,d_to)
		var d=shore(at.x,at.y)
		if d>=d_from and d<=d_to: return Vector3(at.x,0,at.y)
	return Vector3.INF
## False where the kit must leave room (piers, buildings, casting lanes).
func kit_clear(_x:float,_z:float,_margin:float)->bool:
	return true
## True on a footpath the kit keeps off.
func kit_path(_x:float,_z:float)->bool:
	return false
## False for a cover piece the place leaves out once it has been placed and
## rolled (a stretch already as full as the place wants it), so the pieces
## after it keep their spots.
func kit_keep(_piece:String,_at:Vector2,_scale:float)->bool:
	return true
## False where a kit boulder would crowd one the place already set.
func kit_rock_ok(_at:Vector3,_tall:float)->bool:
	return true
## False where a kit tree's trunk would stand inside one the place already
## planted (its billboard woods).
func kit_tree_ok(_at:Vector2)->bool:
	return true

# What maps/photoreal/ScanDress.gd asks a place it dresses. All in plan, in
# metres; the answers here are those of a place with no path and no buildings.

## The place's dresser, and the fine ground it laid (GroundPatch.gd); null off
## the photoreal tier and where a place does without.
var dress=null
var _soil=null
## The shade under the fallen leaves; WeatherLook turns it with the sun.
var leaf_shade:ShaderMaterial

## Metres from the middle of the trodden path, either way, where shore() is d.
func trail(_x:float,_z:float,_d:float)->float:
	return INF
## Metres from the nearest building's walls, below zero inside them.
func yard(_x:float,_z:float)->float:
	return INF
## True before a door and `wide` metres to either side, which feet keep bare.
func doorway(_x:float,_z:float,_wide:float)->bool:
	return false
## How much deeper a tree stands than the ground at its middle: a trunk on a
## steep slope has its lower side in the soil too.
## Of a tree this tall, how many times that.
func sunk_by(_tall:float)->float: return 1.0
func sunk_foot(_x:float,_z:float)->float:
	return 0.0
## 0 to 1: a bar of open gravel, bare of soil and nearly of plants.
func open_gravel(_x:float,_z:float)->float:
	return 0.0
## True on boards and paving, where nothing grows and no leaf is laid.
func paved(_x:float,_z:float)->bool:
	return false
## The buildings' outer walls where they meet the ground: [from, to, outward].
func walls()->Array:
	return []
## Tells _soil of what stands in it (GroundPatch.foot) and adds posts that
## grass should gather round to dress.posts.
func feet()->void: pass
## True for the wood over the water, whose front rank stays low.
func across(_x:float,_z:float)->bool:
	return false
## True where bushes would shut off the water from whoever fishes.
func keeps_view(_x:float,_z:float,_d:float)->bool:
	return false
## True on the fishing side, where no bush leans out over the water.
func near_stance(_x:float,_z:float)->bool:
	return false
## Angles round the water where boulders lie in groups.
func landmarks()->Array:
	return []
## Boulders set by hand, [id, x, z, size, how deep].
func set_boulders()->Array:
	return []
## Which way the nearest water lies, for bushes leaning out over it.
func toward_water(x:float,z:float)->Vector3:
	return Vector3(dress.middle.x-x,0,dress.middle.y-z).normalized()
## Stones laid by hand, [x, z, size, colour, how deep], and where none may lie.
func set_stones()->Array:
	return []
func stone_ok(_x:float,_z:float,_size:float)->bool:
	return true
## The first point out from the water's middle at an angle where shore()
## reaches `target`.
func round_shore(a:float,target:float)->Vector3:
	var from:Vector2=dress.middle
	var way:=Vector2(sin(a),cos(a))
	var out:=1.0
	while out<_ground_half and shore(from.x+way.x*out,from.y+way.y*out)<target: out+=1.0
	var lo:=out-1.0
	for k in 12:
		var mid:=(lo+out)*.5
		if shore(from.x+way.x*mid,from.y+way.y*mid)<target: lo=mid
		else: out=mid
	return Vector3(from.x+way.x*out,0,from.y+way.y*out)

## A kit piece's feet, in the place's space: of the vertices in its lowest
## band (the bottom 12% of its height, 10 cm at least, on its nearest level of
## detail), the lowest in each quarter round the band's middle and the one
## nearest that middle, each counted once (two picks of the same vertex, or of
## vertices within a centimetre, are one foot); and where that leaves fewer
## than three, the band's two ends (the vertex farthest from its middle and
## the one farthest from that). An upright piece is read from its mesh's
## lowest 30%, kept once per mesh; a tilted one (a log laid along a slope)
## from all its vertices, since a tilt can lift what was its bottom out of
## that 30%. The kit sheet (tools/scenery/place_kit_preview.gd) checks the kit
## stands on these.
func kit_feet(node:Node3D)->PackedVector3Array:
	var points:=PackedVector3Array()
	var low:=INF
	var high:=-INF
	var tilted:=not is_zero_approx(node.rotation.x) or not is_zero_approx(node.rotation.z)
	for mesh:MeshInstance3D in node.find_children('*','MeshInstance3D',true,false):
		if mesh.mesh==null or mesh.visibility_range_begin>0.0: continue
		var inner:=Transform3D()
		var up:Node=mesh
		while up!=node:
			if up is Node3D: inner=(up as Node3D).transform*inner
			up=up.get_parent()
		if not _kit_verts.has(mesh.mesh):
			var all:=PackedVector3Array()
			for surface in mesh.mesh.get_surface_count():
				all.append_array(mesh.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX])
			var lo:=INF
			var hi:=-INF
			for v in all:
				var q:Vector3=inner*v
				lo=minf(lo,q.y)
				hi=maxf(hi,q.y)
			var keep:=PackedVector3Array()
			for v in all:
				if (inner*v).y<=lo+(hi-lo)*.3: keep.append(v)
			_kit_verts[mesh.mesh]=all
			_kit_bottoms[mesh.mesh]=keep
		var xf:=node.transform*inner
		var box:AABB=xf*mesh.get_aabb()
		low=minf(low,box.position.y)
		high=maxf(high,box.end.y)
		for v in (_kit_verts if tilted else _kit_bottoms)[mesh.mesh]: points.append(xf*v)
	var feet:=PackedVector3Array()
	if points.is_empty(): return feet
	var floor_y:=INF
	for v in points: floor_y=minf(floor_y,v.y)
	var band:=maxf(.1,(high-low)*.12)
	var mid:=Vector2.ZERO
	var ring:=PackedVector3Array()
	for v in points:
		if v.y<=floor_y+band:
			ring.append(v)
			mid+=Vector2(v.x,v.z)
	mid/=ring.size()
	var none:=Vector3(0,INF,0)
	var best:=[none,none,none,none,ring[0]]
	for v in ring:
		var quarter:=(1 if v.x>=mid.x else 0)+(2 if v.z>=mid.y else 0)
		if v.y<best[quarter].y: best[quarter]=v
		if Vector2(v.x-mid.x,v.z-mid.y).length()<Vector2(best[4].x-mid.x,best[4].z-mid.y).length(): best[4]=v
	for foot in best:
		if foot.y!=INF: feet=_add_foot(feet,foot)
	if feet.size()<3:
		var far:Vector3=ring[0]
		for v in ring:
			if Vector2(v.x-mid.x,v.z-mid.y).length()>Vector2(far.x-mid.x,far.z-mid.y).length(): far=v
		var other:Vector3=far
		for v in ring:
			if Vector2(v.x-far.x,v.z-far.z).length()>Vector2(other.x-far.x,other.z-far.z).length(): other=v
		feet=_add_foot(feet,far)
		feet=_add_foot(feet,other)
	return feet
## The feet with one more, unless one already stands within a centimetre of
## it.
func _add_foot(feet:PackedVector3Array,at:Vector3)->PackedVector3Array:
	for foot in feet:
		if foot.distance_to(at)<.01: return feet
	feet.append(at)
	return feet
## Each kit mesh's vertices, and its lowest 30% of them, for kit_feet().
var _kit_verts:={}
var _kit_bottoms:={}
## Lets a kit piece down until three of its feet (kit_feet) stand within 5 cm
## of the drawn ground or under it, so nothing of the kit floats where the
## ground falls away under it (a boulder on a steep bank, a log over a dip).
## False when that would sink it by more than 40% of its height: the spot is
## too uneven for it, and the kit tries another.
func kit_settle(node:Node3D)->bool:
	var feet:=kit_feet(node)
	if feet.is_empty(): return true
	var gaps:=PackedFloat32Array()
	var low:=INF
	var high:=-INF
	for foot in feet:
		gaps.append(foot.y-drawn_height(foot.x,foot.z))
		low=minf(low,foot.y)
	gaps.sort()
	var sink:float=gaps[mini(3,gaps.size())-1]-.05
	if sink<=0.0: return true
	for mesh:MeshInstance3D in node.find_children('*','MeshInstance3D',true,false):
		high=maxf(high,(node.transform*mesh.get_aabb()).end.y)
	if sink>(high-low)*.4: return false
	node.position.y-=sink
	return true

## A log lies along the bank: both ends on the ground, tilted between them,
## and let down where the ground dips under its middle (by up to most of its
## radius, so it never floats). half is its baked half length along x. The
## ends are measured again once it is tilted, so a steep bank does not leave
## the upper end standing off the ground.
func _lay_log(node:Node3D,half:float)->void:
	var x:=node.position.x
	var z:=node.position.z
	var reach:=half*node.scale.x
	var along:=Basis(Vector3.UP,node.rotation.y)*Vector3.RIGHT
	var a:=0.0
	var b:=0.0
	var span:=reach
	for pass_ in 2:
		a=drawn_height(x-along.x*span,z-along.z*span)
		b=drawn_height(x+along.x*span,z+along.z*span)
		node.rotation.z=atan2(b-a,2.0*span)
		span=reach*cos(node.rotation.z)
	var drop:=0.0
	for t in [-.5,0.0,.5]:
		drop=maxf(drop,lerpf(a,b,(t+1.0)*.5)-drawn_height(x+along.x*t*span,z+along.z*t*span))
	node.position.y=(a+b)*.5-minf(drop,.25*node.scale.y)-.05*node.scale.y

## A stump sits on the lowest ground under its rim. radius is its baked one.
func _seat_stump(node:Node3D,radius:float)->void:
	var x:=node.position.x
	var z:=node.position.z
	var r:=radius*node.scale.x
	var low:float=drawn_height(x,z)
	for k in 6: low=minf(low,drawn_height(x+cos(k*TAU/6.0)*r,z+sin(k*TAU/6.0)*r))
	node.position.y=low-.04*node.scale.y
