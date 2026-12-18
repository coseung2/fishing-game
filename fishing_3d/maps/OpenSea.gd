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
	weather({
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

## The charter boat: the shared Korean fishing boat at a larger scale, with a
## walkable deck, bulwarks all round and a cabin the angler cannot walk into.
func charter_boat():
	var b:=boat('fishing','2f5f9e')
	b.scale=Vector3.ONE*1.7
	# Collision for the deck the angler walks on.
	solid(Vector3(0,DECK-.15,(BOW_Z+STERN_Z)*.5),Vector3(HALF_BEAM*2.0,.3,STERN_Z-BOW_Z))
	# Bulwarks: both sides, the bow and the stern transom.
	var rail=paint('e8e4da',.6)
	for side in [-1.0,1.0]:
		var x:float=side*(HALF_BEAM+.08)
		slab(Transform3D(Basis(),Vector3(x,DECK+.45,(BOW_Z+STERN_Z)*.5)),Vector3(.12,.9,STERN_Z-BOW_Z),rail)
	slab(Transform3D(Basis(),Vector3(0,DECK+.45,STERN_Z+.06)),Vector3(HALF_BEAM*2.0+.2,.9,.12),rail)
	slab(Transform3D(Basis(),Vector3(0,DECK+.45,BOW_Z-.06)),Vector3(HALF_BEAM*2.0+.2,.9,.12),rail)
	# The cabin (from the boat model) blocks the middle of the deck.
	# Narrower than the beam by more than a person each side, so the angler
	# can walk past it to the bow.
	solid(Vector3(0,DECK+1.4,2.7),Vector3(2.9,2.8,3.8))
	# A rod holder rail along the stern, as on charter boats.
	var holder=CylinderMesh.new()
	holder.top_radius=.035
	holder.bottom_radius=.035
	holder.height=.42
	var holders=[]
	for i in 6:
		holders.append(Transform3D(Basis(Vector3.RIGHT,.5),Vector3(-1.8+i*.72,DECK+.95,STERN_Z-.05)))
	batch(holder,holders,paint('c9ccd0',.3,.7))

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
