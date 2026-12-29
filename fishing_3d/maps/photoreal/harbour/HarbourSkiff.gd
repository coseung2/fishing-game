extends RefCounted
const HarborTrace := preload('res://tools/HarborArrivalTrace.gd') # HARBOR_TRACE_ONLY
## The open inshore boats of an east-coast harbour, modelled in Blender
## (tools/blender/harbour_skiff.py) and dressed here, one finish to each named
## surface. Bow toward -z, the still waterline at y=0, 9 m long.
const MODEL:='res://assets/photoreal/boats/harbour_skiff.glb'
const WEAR:='res://assets/photoreal/boats/harbour_skiff_wear.webp'
## inside, capping, float, motor, hull stripe: no two at the quay alike.
const LIVERY:=[
	['1f64a0','6a3226','b06f12','74808a','1c4678'],
	['2a6fa6','8d8b80','a8640f','23282d','1f5a45'],
	['2b776f','5a3a28','b57c18','23282d','74261f'],
	['2c70a4','6f3c2b','b06f12','83898b','1c4678'],
]
const Mesher:=preload('res://assets/AquariumMeshes.gd')
const Timber:=preload('res://maps/photoreal/Timber.gd')
static var _mesh:Mesh
static func ready()->bool:return ResourceLoader.exists(MODEL) and ResourceLoader.exists(WEAR)
static func build(world,serial:int)->Node3D:
	HarborTrace.mark("skiff.%s.begin" % serial) # HARBOR_TRACE_ONLY
	var root:=Node3D.new()
	root.name='HarbourSkiff_%d'%serial
	world.add_child(root)
	if _mesh==null:
		var scene:Node=load(MODEL).instantiate()
		_mesh=(scene.find_children('*','MeshInstance3D',true,false)[0] as MeshInstance3D).mesh
		scene.free()
	HarborTrace.mark("skiff.%s.mesh_load.done" % serial) # HARBOR_TRACE_ONLY
	var boat:=MeshInstance3D.new()
	boat.name='SkiffBody'
	boat.mesh=_mesh
	root.add_child(boat)
	var coat:Array=LIVERY[posmod(serial,LIVERY.size())]
	var kinds:={
		'hull':{'paint':'9c9d94','gloss':.36,'hull':1.0,'stripe':coat[4],'chip':.6},
		'inside':{'paint':coat[0],'gloss':.46,'under':'8f9a98','dirt':1.15},
		'cap':{'paint':coat[1],'gloss':.50,'under':'8b7a62','dirt':.9,'chip':1.2},
		'console':{'paint':'9fa098','gloss':.34,'dirt':1.1,'chip':.7},
		'seal':{'paint':'17191a','gloss':.74,'chip':0.0,'dirt':.4},
		'steel':{'paint':'9ea3a5','gloss':.38,'metal':.85,'chip':0.0,'dirt':.5,'rust':.55},
		'motor':{'paint':coat[3],'gloss':.26,'under':'1b1d1f','dirt':.6,'chip':.5},
		'float':{'paint':coat[2],'gloss':.52,'under':'b9a27a','dirt':1.3,'chip':.6,'beads':1.0},
		'rope':{'paint':'a49c84','gloss':.88,'rope':1.0,'chip':0.0},
		'beacon':{'paint':'8f1d14','gloss':.24,'chip':0.0,'dirt':.5},
	}
	var worn:Texture2D=load(WEAR)
	var stains:Dictionary=preload('res://maps/Fidelity.gd').scan('concrete_wall_006')
	HarborTrace.mark("skiff.%s.textures.done" % serial) # HARBOR_TRACE_ONLY
	for k in _mesh.get_surface_count():
		var had:=_mesh.surface_get_material(k)
		var id:String=had.resource_name if had!=null else ''
		if id=='glass':
			# Smoked acrylic with the dark cabin behind it; salt has dulled it.
			var pane:=StandardMaterial3D.new()
			pane.albedo_color=Color(.040,.052,.056);pane.roughness=.07;pane.metallic_specular=.85
			boat.set_surface_override_material(k,pane)
			continue
		if not kinds.has(id): push_error('HarbourSkiff: no finish for "%s"'%id);continue
		var m:=ShaderMaterial.new()
		m.shader=preload('res://maps/photoreal/harbour/HarbourSkiff.gdshader')
		m.set_shader_parameter('wear_map',worn)
		m.set_shader_parameter('seed',float(serial))
		if not stains.is_empty(): m.set_shader_parameter('stains',stains.albedo)
		for key:String in kinds[id]:
			var v=kinds[id][key]
			m.set_shader_parameter(key,Color(v) if v is String else v)
		boat.set_surface_override_material(k,m)
	HarborTrace.mark("skiff.%s.material_overrides.done" % serial) # HARBOR_TRACE_ONLY
	for s:float in [-1.0,1.0]:
		var plate:=Label3D.new()
		plate.text='솔바람 %d호'%(serial+11)
		# Ship names must not depend on the host having Korean system fonts.
		plate.font=preload('res://Gowun.ttf')
		plate.font_size=64;plate.pixel_size=.00125;plate.modulate=Color('1c2b3a');plate.outline_size=0
		plate.shaded=true;plate.alpha_cut=Label3D.ALPHA_CUT_DISCARD;plate.double_sided=false
		plate.position=Vector3(s*.487,1.02,1.38);plate.rotation.y=s*PI*.5
		plate.visibility_range_end=60.0
		root.add_child(plate)
	HarborTrace.mark("skiff.%s.labels.done" % serial) # HARBOR_TRACE_ONLY
	# A plain pennant on a cane lashed to the console's corner.
	var foot:=Vector3(-.50,1.25,1.72)
	var cane:=Mesher.surface()
	Timber.pole(cane,PackedVector3Array([foot,foot+Vector3(-.02,1.3,.03),foot+Vector3(-.07,2.45,.09)]),.014,.008,serial+3,7,.25)
	Timber.put(root,cane,Timber.finish('rough_wood',1.2,Color('b09a62'),.7) if ResourceLoader.exists('res://assets/photoreal/rough_wood_diff.webp') else world.paint('8f7c4c',.8)).name='SkiffCane'
	var cloth:Color=[Color('b98f1f'),Color('27508f'),Color('b98f1f'),Color('8f3226')][posmod(serial,4)]
	var pennant:MeshInstance3D=world.flag(foot+Vector3(-.07,2.42,.09),0.0,Vector2(.50,.34),cloth,cloth,0.0)
	pennant.material_override.set_shader_parameter('worn',1.0)
	pennant.reparent(root,false)
	HarborTrace.mark("skiff.%s.end" % serial) # HARBOR_TRACE_ONLY
	return root
