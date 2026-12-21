extends 'res://maps/MapBase.gd'
## 푸른여 선상: a charter fishing boat lying to its anchor over a reef far off
## Korea's south coast. The angler fishes from the open stern deck into deep
## blue water; the swell lifts the sea round the boat, gulls hang over the
## wake, another boat works the same reef, and islands stand low on the
## horizon. There is no shore: the whole place is the deck and the sea.

## The deck the angler stands on, above the waterline.
const DECK:=1.05
## Half the deck's width and its fore and aft ends.
const HALF_BEAM:=2.25
const BOW_Z:=-7.0
const STERN_Z:=7.3
## The reef top far below, and the sea bed around it.
const REEF_DEPTH:=26.0
const BED_DEPTH:=40.0
## The rock islet with its light, out on the reef's edge.
const ISLET:=Vector3(-62,0,-95)

const RockKit=preload('res://maps/RockKit.gd')

func _init():
	super()
	walk_radius=9.0

## There is no land anywhere: everything is sea, far from any waterline.
func shore(x,z):
	return -40.0
func height(x,z):
	# The reef rises under the boat out of a deeper bed, rough on top.
	var r:=Vector2(x,z).length()
	var top:=-REEF_DEPTH+noise.get_noise_2d(x*.08,z*.08)*3.0
	return lerpf(top,-BED_DEPTH,smoothstep(40.0,160.0,r))
func ground_color(x,z)->Color:
	var n:=noise.get_noise_2d(x*.5,z*.5)
	var c:=Color('5c6a62').lerp(Color('7a7c66'),.5+.5*n)
	return Color(c.r,c.g,c.b,1)

func spawn()->Dictionary:
	# At the stern rail, facing aft over the open water.
	return {'position':Vector3(.6,DECK+.04,6.3),'yaw':PI,'pitch':-.18}
func reset_point()->Dictionary:
	return spawn()
func cast_blocked(target:Vector3)->bool:
	# The hull itself, with a little room for its flare, and the islet.
	if Vector2(target.x-ISLET.x,target.z-ISLET.z).length()<16.0: return true
	return absf(target.x)<HALF_BEAM+.8 and target.z>BOW_Z-1.5 and target.z<STERN_Z+.6
func ambience()->Dictionary:
	return {'birds':-24.0,'wind':-16.0,'shore':-13.0,
		'birds_stream':'res://maps/audio/gulls.ogg','shore_stream':'res://maps/audio/lapping.ogg'}

func _ready():
	# Photoreal tier: the boat, its deck gear and the other boats already take
	# their scans from the place's look.surface/paint; binding the place keeps
	# the shared props on the same routing.
	Props.bind_place(self)
	_seed_construction(70211)
	noise.seed=7021
	noise.frequency=.05
	set_wind(Vector2(.5,-.85),.7)
	ground(220,7.0,preload('res://nature/rocky_terrain_02Diffuse.webp'),preload('res://nature/rocky_terrain_02nor_gl.webp'),.12,.4)
	charter_boat()
	deck_gear()
	other_boat()
	wake()
	islet()
	reef_buoy()
	weather({'sky_light':true,
		'horizon':Vector3(.7,.82,.94),'zenith':Vector3(.18,.38,.78),
		'cloud_light':Vector3(1,1,.98),'cloud_dark':Vector3(.66,.72,.8),'cover':Vector2(.3,.68),
		'ambient':Color('c6d8e8'),'ambient_energy':.9,
		'fog':.0012,'fog_color':Color('a9c4dc'),'sun_scatter':.1,
		'sun_angle':Vector3(-42,-150,0),'sun_color':Color('fff3e0'),'sun_energy':1.25,
		'deep':Vector3(.01,.08,.2),'shallow':Vector3(.015,.1,.22),
		'reflect_far':Vector3(.7,.82,.95),'reflect_near':Vector3(.52,.68,.84),
		'swell':.22,'murk':.6,'water_size':1600.0,
		'tonemap':Environment.TONE_MAPPER_FILMIC,'exposure':1.08,'white':6.0,'bloom':.16,
		'mirror_far':3000.0,
	})
	# Islands low on the horizon, as off the south coast.
	ridges(Vector3.ZERO,520,-PI*.95,-PI*.55,34,'5a6c66',.55,120,2.0)
	ridges(Vector3.ZERO,640,-PI*.4,-PI*.05,22,'66787a',.5,120,6.0)
	ridges(Vector3.ZERO,580,PI*.3,PI*.6,28,'5e7068',.6,120,11.0)
	life()
	Props.release()

## The charter boat: the shared Korean fishing boat at a larger scale, with a
## walkable deck, bulwarks all round and a cabin the angler cannot walk into.
func charter_boat():
	# The boat is modelled in Blender (tools/blender/charter_boat.py): a lofted
	# hull with a hard chine, bevelled wheelhouse, swept rails and strake.
	# Its materials are replaced here with weathered ones.
	var boat_root:Node3D=load('res://assets/models/charter_boat.glb').instantiate()
	add_child(boat_root)
	_weather(boat_root)
	# The angler walks on the deck and is kept aboard by the bulwarks.
	# Deck and bulwark collision follow the hull's taper toward the bow, in
	# short lengths, so the angler can neither walk off the narrow foredeck
	# nor stand outside the hull.
	var n:=16
	for i in n:
		var t0:=float(i)/n
		var t1:=float(i+1)/n
		var za:=lerpf(HULL_STERN,HULL_BOW,t0)
		var zb:=lerpf(HULL_STERN,HULL_BOW,t1)
		var half:=minf(_beam(t0),_beam(t1))-.12
		if half<.3: break
		solid(Vector3(0,DECK-.15,(za+zb)*.5),Vector3(half*2.0,.3,absf(zb-za)+.02))
		for side in [-1.0,1.0]:
			var wall:=Basis(Vector3.UP,atan2(side*(_beam(t1)-_beam(t0)),zb-za))
			solid_at(Transform3D(wall,Vector3(side*(half+.06),DECK+.7,(za+zb)*.5)),Vector3(.12,1.4,absf(zb-za)+.05))
		if i==n-1 or minf(_beam(float(i+2)/n),_beam(t1))-.12<.3:
			solid(Vector3(0,DECK+.7,zb),Vector3(half*2.0+.2,1.4,.12))
	solid(Vector3(0,DECK+.7,STERN_Z+.06),Vector3(HALF_BEAM*2.0+.2,1.4,.12))
	# The cabin blocks the middle of the deck; narrower than the beam by more
	# than a person each side, so the angler can walk past it to the bow.
	solid(Vector3(0,DECK+1.4,2.7),Vector3(2.9,2.8,3.8))
	var c:=Vector3(0,DECK,2.7)
	for x in [-.35,.35]:
		var lamp:=SphereMesh.new()
		lamp.radius=.08
		lamp.height=.16
		draw_mesh(self,lamp,c+Vector3(x,4.2,.9),glow('fff3d6',.5))
	flag(c+Vector3(0,4.6,.9),0.0,Vector2(.8,.5),Color('d8262c'),Color('f2d23a'),4.0)
	for side in [-1.0,1.0]:
		var name_plate:=Label3D.new()
		name_plate.font=preload('res://Gowun.ttf')
		name_plate.text='푸른여호'
		name_plate.font_size=64
		name_plate.pixel_size=.006
		name_plate.modulate=Color('1f4f93')
		name_plate.outline_size=0
		name_plate.double_sided=false
		name_plate.position=c+Vector3(side*1.48,1.05,0)
		name_plate.rotation.y=PI*.5*side
		add_child(name_plate)
	# A rod holder rail along the stern, as on charter boats.
	var holder=CylinderMesh.new()
	holder.top_radius=.035
	holder.bottom_radius=.035
	holder.height=.42
	var holders=[]
	for i in 6:
		holders.append(Transform3D(Basis(Vector3.RIGHT,.5),Vector3(-1.8+i*.72,DECK+.95,STERN_Z-.05)))
	batch(holder,holders,paint('c9ccd0',.3,.7))

## The hull's span along z and its half-breadth at a station t (0 stern ..
## 1 bow), as in tools/blender/charter_boat.py.
const HULL_STERN:=STERN_Z+.25
const HULL_BOW:=BOW_Z-1.3
static func _beam(t:float)->float:
	var s:=smoothstep(.55,1.0,t)
	return (HALF_BEAM+.15)*(1.0-pow(s,1.6))*(1.0-.04*(1.0-t))

## Weathered materials by the Blender material names: chalky gelcoat with rust
## drips and scratches, slimy antifouling, worn non-slip deck, brushed steel.
func _weather(root:Node):
	var tex:=func(n:String)->Texture2D: return load('res://assets/materials/'+n+'.webp')
	var tri:=func(m:StandardMaterial3D,scale:float):
		m.uv1_triplanar=true
		m.uv1_world_triplanar=true
		m.uv1_scale=Vector3.ONE*scale
	var made:={}
	# Photoreal tier: 2K scans named in the place's "surface" look replace the
	# flat 1K boat maps (painted gelcoat, non-slip deck, stainless steel).
	var surf:Dictionary = look.get('surface',{}) if scanned else {}
	var gel:=func(tint:Color)->StandardMaterial3D:
		var m:=StandardMaterial3D.new()
		m.albedo_color=tint
		m.albedo_texture=tex.call('boat_gelcoat_diff')
		m.roughness_texture=tex.call('boat_gelcoat_rough')
		m.roughness=1.0
		m.normal_enabled=true
		m.normal_texture=tex.call('boat_gelcoat_nor')
		m.normal_scale=.5
		tri.call(m,.35)
		if scanned and surf.has('boat_gelcoat'):
			var s:=Fidelity.scan(surf['boat_gelcoat'])
			if not s.is_empty():
				m.normal_texture=s.normal
				m.normal_scale=1.0
				m.roughness=.8
				m.roughness_texture=s.arm
				m.roughness_texture_channel=BaseMaterial3D.TEXTURE_CHANNEL_GREEN
				m.ao_enabled=true
				m.ao_texture=s.arm
				m.ao_texture_channel=BaseMaterial3D.TEXTURE_CHANNEL_RED
				m.uv1_scale=Vector3.ONE*.5
		return m
	made['gelcoat']=gel.call(Color.WHITE)
	made['trim']=gel.call(Color('e2e1dc'))
	made['boot']=gel.call(Color('2a5aa8'))
	made['roof']=gel.call(Color('35619e') if scanned else Color('3c6fb6'))
	var anti:=StandardMaterial3D.new()
	anti.albedo_texture=tex.call('boat_antifoul_diff')
	anti.roughness=.85
	tri.call(anti,.5)
	made['antifoul']=anti
	var deck:=StandardMaterial3D.new()
	deck.albedo_color=Color('b9bcb8')
	deck.albedo_texture=tex.call('concrete_floor_worn_001_diff')
	deck.normal_enabled=true
	deck.normal_texture=tex.call('concrete_floor_worn_001_nor')
	deck.roughness_texture=tex.call('concrete_floor_worn_001_rough')
	tri.call(deck,.8)
	if scanned and surf.has('boat_deck'):
		var scanned_deck:=Fidelity.scan_material(surf['boat_deck'],.8,Color('bfcbda'))
		if scanned_deck!=null: deck=scanned_deck
	made['deck']=deck
	var steel:=StandardMaterial3D.new()
	steel.albedo_color=Color('c8cbcd')
	steel.metallic=.9
	steel.roughness=.35
	steel.roughness_texture=tex.call('boat_gelcoat_rough')
	tri.call(steel,1.5)
	if scanned and surf.has('boat_steel'):
		var s:=Fidelity.scan(surf['boat_steel'])
		if not s.is_empty():
			# Brushed stainless with the paint scan's scuffs, roughness and AO,
			# keeping a cool steel albedo instead of the scan's own paint.
			var st:=StandardMaterial3D.new()
			st.albedo_color=Color('98a0a6')
			st.metallic=.8
			st.roughness=.5
			st.normal_enabled=true
			st.normal_texture=s.normal
			st.ao_enabled=true
			st.ao_texture=s.arm
			st.ao_texture_channel=BaseMaterial3D.TEXTURE_CHANNEL_RED
			st.roughness_texture=s.arm
			st.roughness_texture_channel=BaseMaterial3D.TEXTURE_CHANNEL_GREEN
			tri.call(st,1.2)
			steel=st
	made['steel']=steel
	if scanned:
		# Dark reflective wheelhouse glass with a cool marine sheen.
		var glass:=StandardMaterial3D.new()
		glass.albedo_color=Color('13212b')
		glass.metallic=.55
		glass.roughness=.06
		glass.rim_enabled=true
		glass.rim=.25
		made['glass']=glass
	for node in root.find_children('*','MeshInstance3D',true,false):
		var mi:=node as MeshInstance3D
		for i in mi.mesh.get_surface_count():
			var src:=mi.mesh.surface_get_material(i)
			if src and made.has(src.resource_name):
				mi.set_surface_override_material(i,made[src.resource_name])

## Coolers, a bait tray and a life ring on the stern deck.
func deck_gear():
	scenery('plastic_crate_01',Vector3(-1.5,DECK,5.2),.55,.4,40)
	scenery('lifebuoy',Vector3(HALF_BEAM-.1,DECK+.55,4.2),.7,PI*.5,40)
	scenery('metal_toolbox',Vector3(1.6,DECK,4.6),.5,.2,40)
	var cooler=BoxMesh.new()
	cooler.size=Vector3(.7,.45,.45)
	draw_mesh(self,cooler,Vector3(-1.5,DECK+.23,6.4),paint('d94b3a',.5))
	solid(Vector3(-1.5,DECK+.23,6.4),Vector3(.7,.45,.45))
	var lid=BoxMesh.new()
	lid.size=Vector3(.72,.06,.47)
	draw_mesh(self,lid,Vector3(-1.5,DECK+.48,6.4),paint('f2f0ea',.5))

## A second boat working the same reef a little way off, riding the swell.
func other_boat():
	var b:=boat('fishing','b83a33')
	b.position=Vector3(-46,0,-62)
	b.rotation.y=.9
	float_on_water(b,1.0)
	var c:=boat('fishing','2f8a5e')
	c.position=Vector3(70,0,-140)
	c.rotation.y=-1.3
	float_on_water(c,1.0)
	var d:=boat('fishing','e0a82e')
	d.position=Vector3(140,0,60)
	d.rotation.y=2.4
	float_on_water(d,1.0)
	for boat_at in [b,c,d]: boat_at.add_child(RockKit.spray(Vector3(0,.3,-4.2),.9))

## Gulls over the stern, a few terns further out, sparkle drifting on the
## breeze, and fish breaking the surface round the boat.
func life():
	flock(Vector3(0,14,16),14,5,1.0,Color('efeeea'),Color('2b2b2e'),5.0)
	flock(Vector3(30,10,-30),30,3,.8,Color('e4e6e8'),Color('333336'),6.0)
	drift('motes',Vector3(0,2.0,12),Vector3(14,1.5,14),30,{'blink':0.0,'color':Color('ffffff'),'size':.016,'wander':.9,'rise':.2,'strength':.35})
	fish_rises(scan_rise_spots(45,3.0,-5.0),6.0,.45,Color('51606a'))

## Rods standing in the stern holders, a fish box and a coil of rope.
func rods():
	var rod:=CylinderMesh.new()
	rod.top_radius=.006
	rod.bottom_radius=.016
	rod.height=2.6
	var poses=[]
	for i in [0,2,5]:
		var x:float=-1.8+i*.72
		# Butt in the holder, leaning out over the stern like the holder.
		var lean:=Basis(Vector3.RIGHT,.5)
		var butt:=Vector3(x,DECK+.8,STERN_Z-.15)
		poses.append(Transform3D(lean,butt+lean*Vector3(0,1.3,0)))
	batch(rod,poses,paint('1d2226',.4))

## White water round the hull where the swell slaps it, and spray off the
## bow in the bigger seas.
func wake():
	var ring:=RockKit.foam_ring(1.0,.45,48,3.0)
	var o=draw_mesh(self,ring,Vector3(0,.06,0),shaded('res://maps/Foam.gdshader',{'length_m':30.0,'strength':.45}))
	o.scale=Vector3(HALF_BEAM+.4,1,(STERN_Z-BOW_Z)*.5+.4)
	o.position.z=(STERN_Z+BOW_Z)*.5
	o.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(RockKit.spray(Vector3(0,.4,BOW_Z-.8),1.2))
	rods()

## A rock islet on the reef's edge: black rock stacks, foam round its foot
## and a small white light on top.
func islet():
	var shapes:=[RockKit.rock(701,.32,.2),RockKit.rock(702,.38,.15),RockKit.rock(703,.28,.3)]
	var poses=[[],[],[]]
	var local:=RandomNumberGenerator.new()
	local.seed=7021
	for k in 18:
		var a:=local.randf()*TAU
		var r:=local.randf_range(0.0,11.0)
		var s:=local.randf_range(4.0,10.0)*(1.0-r/16.0)
		poses[k%3].append(Transform3D(Basis(Vector3.UP,local.randf()*TAU).scaled(Vector3(s,s*(.7+local.randf()*.6),s)),ISLET+Vector3(cos(a)*r,local.randf_range(-1.5,s*.15),sin(a)*r)))
	var m:=RockKit.stone_material(Color('2c2b2a'),.5,.3,.6)
	for k in 3: batch(shapes[k],poses[k],m)
	var foam=draw_mesh(self,RockKit.foam_ring(12.0,3.5,48,1.0),ISLET+Vector3(0,.06,0),shaded('res://maps/Foam.gdshader',{'length_m':60.0}))
	foam.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(RockKit.spray(ISLET+Vector3(9,.6,6),3.0))
	var white=paint('f1efe9',.5)
	var tower:=lathe([Vector2(1.2,0),Vector2(1.0,1.0),Vector2(.85,6.0),Vector2(1.05,6.2),Vector2(1.05,6.5),Vector2(.6,6.6),Vector2(.6,7.5),Vector2(0,8.0)],16,white)
	draw_mesh(self,tower,ISLET+Vector3(0,5.5,0),white)
	var lamp:=CylinderMesh.new()
	lamp.top_radius=.5
	lamp.bottom_radius=.5
	lamp.height=.8
	draw_mesh(self,lamp,ISLET+Vector3(0,12.6,0),glow('ffe2a8',.8))
	flock(ISLET+Vector3(0,14,0),18,5,1.0,Color('efeeea'),Color('2b2b2e'),5.0)

## A yellow and black reef marker riding the swell.
func reef_buoy():
	var root:=Node3D.new()
	add_child(root)
	root.position=Vector3(28,0,-38)
	var body:=lathe([Vector2(.9,-.5),Vector2(1.0,0),Vector2(.7,.6),Vector2(.25,1.2),Vector2(.25,3.2),Vector2(0,3.3)],12,null)
	draw_mesh(root,body,Vector3.ZERO,paint('e6c021',.5))
	var band:=CylinderMesh.new()
	band.top_radius=.27
	band.bottom_radius=.27
	band.height=.8
	draw_mesh(root,band,Vector3(0,2.2,0),paint('1c1c1e',.5))
	for k in 2:
		var cone:=CylinderMesh.new()
		cone.top_radius=0.0
		cone.bottom_radius=.35
		cone.height=.5
		var o=draw_mesh(root,cone,Vector3(0,3.6+k*.55,0),paint('1c1c1e',.5))
		o.rotation.x=0.0 if k==0 else PI
	float_on_water(root,1.0)
	var foam=draw_mesh(self,RockKit.foam_ring(1.1,.8,24,2.0),Vector3(28,.06,-38),shaded('res://maps/Foam.gdshader',{'length_m':6.0,'strength':.7}))
	foam.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
