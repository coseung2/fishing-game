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
	# The hull: lofted from cross-sections, so it has a fine entry, a hard
	# chine, a sheer that sweeps up to the bow and a flat transom.
	draw_mesh(self,charter_hull(),Vector3.ZERO,_frp())
	# Deck: non-slip grey with a darker margin, and its collision.
	var nonslip=StandardMaterial3D.new()
	nonslip.albedo_color=Color('c9ccc8')
	nonslip.albedo_texture=preload('res://assets/materials/concrete_floor_worn_001_diff.webp')
	nonslip.uv1_triplanar=true
	nonslip.uv1_world_triplanar=true
	nonslip.uv1_scale=Vector3(1.6,1.6,1.6)
	nonslip.roughness=.95
	solid(Vector3(0,DECK-.15,(BOW_Z+STERN_Z)*.5),Vector3(HALF_BEAM*2.0,.3,STERN_Z-BOW_Z))
	draw_mesh(self,deck_mesh(),Vector3.ZERO,nonslip)
	bulwarks()
	wheelhouse()
	fittings()
	# The cabin blocks the middle of the deck. Narrower than the beam by more
	# than a person each side, so the angler can walk past it to the bow.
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

## The visible deck, following the hull's outline inside the bulwarks.
func deck_mesh()->ArrayMesh:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n:=40
	for i in n:
		var t0:=float(i)/n*.97
		var t1:=float(i+1)/n*.97
		var z0:=lerpf(STERN_Z+.25,BOW_Z-1.3,t0)
		var z1:=lerpf(STERN_Z+.25,BOW_Z-1.3,t1)
		var b0:=_beam(t0)-.1
		var b1:=_beam(t1)-.1
		var y0:=DECK+.002+maxf(0.0,_sheer(t0)-DECK-.95)*.5
		var y1:=DECK+.002+maxf(0.0,_sheer(t1)-DECK-.95)*.5
		for p in [Vector3(-b0,y0,z0),Vector3(-b1,y1,z1),Vector3(b1,y1,z1),Vector3(-b0,y0,z0),Vector3(b1,y1,z1),Vector3(b0,y0,z0)]:
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(p.x,p.z))
			st.add_vertex(p)
	return st.commit()

## Glossy white fibreglass, with the colours of the hull carried in the
## vertex colours (red bottom, blue boot stripe, white topsides).
func _frp()->StandardMaterial3D:
	var m:=StandardMaterial3D.new()
	m.vertex_color_use_as_albedo=true
	m.roughness=.32
	m.metallic_specular=.6
	m.cull_mode=BaseMaterial3D.CULL_DISABLED
	return m

## Half-breadth of the hull at the sheer for a station t (0 stern .. 1 bow).
static func _beam(t:float)->float:
	var bow:=smoothstep(.55,1.0,t)
	return lerpf(HALF_BEAM+.15,.05,pow(bow,1.6))*(1.0-.04*(1.0-t))
## Height of the sheer above the water: rising toward the bow.
static func _sheer(t:float)->float:
	return DECK+.95+.75*pow(smoothstep(.55,1.0,t),1.8)
## Depth of the keel below the water.
static func _keel(t:float)->float:
	# Shallow: what is under the water only shows in the mirror as a stain.
	return lerpf(.3,.18,smoothstep(.75,1.0,t))

func charter_hull()->ArrayMesh:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var stations:=40
	var z0:=STERN_Z+.25
	var z1:=BOW_Z-1.3
	# Each section: keel, chine, a knuckle under the rubbing strake, sheer.
	var sections:=[]
	for i in stations+1:
		var t:=float(i)/stations
		var z:=lerpf(z0,z1,t)
		var b:=_beam(t)
		var k:=_keel(t)
		var sh:=_sheer(t)
		var fine:=smoothstep(.6,1.0,t)
		var chine:=Vector3(b*lerpf(.82,.3,fine),lerpf(-.25,-k*.4,fine),z)
		var knuckle:=Vector3(b*.98,sh-.45,z)
		# Extra points where the boot stripe starts and ends, so its edges are crisp.
		var at:=func(y:float)->Vector3: return chine.lerp(knuckle,clampf((y-chine.y)/(knuckle.y-chine.y),0.0,1.0))
		sections.append([Vector3(0,-k,z),chine,at.call(-.06),at.call(.3),knuckle,Vector3(b,sh,z)])
	var colour:=func(y:float)->Color:
		if y<-.06: return Color('3a2422')
		if y<.3: return Color('1f4f93')
		return Color('f3f1ec')
	for side in [-1.0,1.0]:
		for i in stations:
			var a:Array=sections[i]
			var c:Array=sections[i+1]
			for j in a.size()-1:
				var q:=[a[j],c[j],c[j+1],a[j+1]]
				for v in q.size(): q[v]=Vector3(q[v].x*side,q[v].y,q[v].z)
				var tri:=[0,1,2,0,2,3] if side>0.0 else [0,2,1,0,3,2]
				var nrm:Vector3=(q[1]-q[0]).cross(q[3]-q[0]).normalized()*(1.0 if side>0.0 else -1.0)
				if nrm.x*side<0.0: nrm=-nrm
				# One colour per face, from its middle: flat bands, no blending.
				var band:Color=colour.call((q[0].y+q[1].y+q[2].y+q[3].y)*.25)
				for k in tri:
					var p:Vector3=q[k]
					st.set_color(band)
					st.set_normal(nrm)
					st.add_vertex(p)
	# Flat transom across the stern.
	var s0:Array=sections[0]
	for j in s0.size()-1:
		var l0:Vector3=s0[j]
		var l1:Vector3=s0[j+1]
		var r0:=Vector3(-l0.x,l0.y,l0.z)
		var r1:=Vector3(-l1.x,l1.y,l1.z)
		var band:Color=colour.call((l0.y+l1.y)*.5)
		for p in [l0,l1,r1,l0,r1,r0]:
			st.set_color(band)
			st.set_normal(Vector3(0,0,1))
			st.add_vertex(p)
	return st.commit()

## Bulwark caps, a black rubbing strake, stainless rails on stanchions, and
## the collision that keeps the angler aboard.
func bulwarks():
	var steel=paint('d6dade',.22,.85)
	var cap=paint('ecebe6',.4)
	var strake=paint('222326',.6)
	var post:=CylinderMesh.new()
	post.top_radius=.022
	post.bottom_radius=.022
	post.height=.55
	var posts=[]
	var stations:=24
	for side in [-1.0,1.0]:
		for i in stations:
			var t0:=float(i)/stations*.92
			var t1:=float(i+1)/stations*.92
			var z0:=lerpf(STERN_Z+.25,BOW_Z-1.3,t0)
			var z1:=lerpf(STERN_Z+.25,BOW_Z-1.3,t1)
			var p0:=Vector3(side*_beam(t0),_sheer(t0),z0)
			var p1:=Vector3(side*_beam(t1),_sheer(t1),z1)
			var mid:=(p0+p1)*.5
			var along:=(p1-p0)
			var basis:=Basis.looking_at(along.normalized(),Vector3.UP)
			slab(Transform3D(basis,mid+Vector3(-side*.06,.03,0)),Vector3(.16,.07,along.length()+.02),cap,false)
			slab(Transform3D(basis,mid+Vector3(side*.02,-.5,0)),Vector3(.05,.09,along.length()+.02),strake,false)
			# Stainless rail above the cap.
			var rail:=CylinderMesh.new()
			rail.top_radius=.02
			rail.bottom_radius=.02
			rail.height=along.length()+.02
			var r=draw_mesh(self,rail,mid+Vector3(-side*.05,.58,0),steel)
			r.basis=basis*Basis(Vector3.RIGHT,PI*.5)
			if i%2==0: posts.append(Transform3D(Basis(),p0+Vector3(-side*.05,.31,0)))
	batch(post,posts,steel)
	# The angler is kept aboard by the bulwarks.
	for side in [-1.0,1.0]:
		var x:float=side*(HALF_BEAM+.08)
		solid(Vector3(x,DECK+.45,(BOW_Z+STERN_Z)*.5),Vector3(.12,1.4,STERN_Z-BOW_Z))
	solid(Vector3(0,DECK+.45,STERN_Z+.06),Vector3(HALF_BEAM*2.0+.2,1.4,.12))
	solid(Vector3(0,DECK+.8,BOW_Z-.06),Vector3(HALF_BEAM*2.0+.2,2.0,.12))
	# Transom cap and its rail.
	slab(Transform3D(Basis(),Vector3(0,_sheer(0.0)+.03,STERN_Z+.2)),Vector3(HALF_BEAM*2.0+.3,.07,.16),cap,false)

## The wheelhouse: white walls, a raked windscreen in framed panes, side
## windows, an overhanging roof with a rail, radar, antennas and lights.
func wheelhouse():
	var white=paint('f2f1ec',.35)
	var glass=paint('16202a',.08,.4)
	var frame=paint('d9d9d4',.4)
	var c:=Vector3(0,DECK,2.7)
	slab(Transform3D(Basis(),c+Vector3(0,1.1,0)),Vector3(2.9,2.2,3.8),white,false)
	# Windscreen: raked forward face with three panes.
	var rake:=Basis(Vector3.RIGHT,-.28)
	slab(Transform3D(rake,c+Vector3(0,1.75,-1.95)),Vector3(2.9,.95,.1),white,false)
	for k in 3:
		slab(Transform3D(rake,c+Vector3(-.95+k*.95,1.78,-2.01)),Vector3(.82,.72,.04),glass,false)
	# Side windows, two each side, and the aft door.
	for side in [-1.0,1.0]:
		for k in 2:
			slab(Transform3D(Basis(),c+Vector3(side*1.46,1.65,-.9+k*1.3)),Vector3(.04,.62,.95),glass,false)
			slab(Transform3D(Basis(),c+Vector3(side*1.47,1.65,-.9+k*1.3)),Vector3(.03,.7,1.03),frame,false)
	slab(Transform3D(Basis(),c+Vector3(.5,1.0,1.92)),Vector3(.8,1.8,.05),paint('cfd2d0',.4),false)
	slab(Transform3D(Basis(),c+Vector3(.5,1.35,1.95)),Vector3(.55,.5,.03),glass,false)
	# Roof with an overhang and a rail.
	slab(Transform3D(Basis(),c+Vector3(0,2.27,-.1)),Vector3(3.2,.12,4.3),paint('2f5f9e',.4),false)
	var steel=paint('d6dade',.22,.85)
	for side in [-1.0,1.0]:
		slab(Transform3D(Basis(),c+Vector3(side*1.45,2.6,-.1)),Vector3(.04,.04,3.9),steel,false)
	# Radar dome, antennas, mast with lights.
	var dome:=CylinderMesh.new()
	dome.top_radius=.32
	dome.bottom_radius=.36
	dome.height=.3
	draw_mesh(self,dome,c+Vector3(-.5,2.5,.3),paint('f4f4f2',.3))
	for k in 2:
		var whip:=CylinderMesh.new()
		whip.top_radius=.008
		whip.bottom_radius=.02
		whip.height=2.4+k*.6
		draw_mesh(self,whip,c+Vector3(.9+k*.25,2.33+whip.height*.5,1.4),paint('f0f0ee',.3))
	var mast:=CylinderMesh.new()
	mast.top_radius=.04
	mast.bottom_radius=.06
	mast.height=2.2
	draw_mesh(self,mast,c+Vector3(0,3.4,.9),steel)
	for x in [-.35,.35]:
		var lamp:=SphereMesh.new()
		lamp.radius=.08
		lamp.height=.16
		draw_mesh(self,lamp,c+Vector3(x,4.2,.9),glow('fff3d6',.5))
	flag(c+Vector3(0,4.6,.9),0.0,Vector2(.8,.5),Color('d8262c'),Color('f2d23a'),4.0)
	# The boat's name on the cabin's sides.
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

## Fenders hung over the side, a bow pulpit and anchor, cleats and a hatch.
func fittings():
	var rubber=paint('1b1b1c',.85)
	var tyre:=TorusMesh.new()
	tyre.inner_radius=.2
	tyre.outer_radius=.36
	for side in [-1.0,1.0]:
		for z in [-3.5,-.5,2.5,5.5]:
			var t:=inverse_lerp(STERN_Z+.25,BOW_Z-1.3,z)
			var o=draw_mesh(self,tyre,Vector3(side*(_beam(t)+.12),_sheer(t)-.75,z),rubber)
			o.rotation.z=PI/2
	var steel=paint('d6dade',.22,.85)
	# Bow pulpit: a hoop of rail round the bow.
	var hoop:=TorusMesh.new()
	hoop.inner_radius=.92
	hoop.outer_radius=.96
	var bow=draw_mesh(self,hoop,Vector3(0,_sheer(.95)+.55,BOW_Z-.6),steel)
	bow.scale=Vector3(1.0,1.0,1.3)
	# Anchor on its roller, and a hatch on the foredeck.
	var anchor:=BoxMesh.new()
	anchor.size=Vector3(.3,.12,.8)
	draw_mesh(self,anchor,Vector3(0,_sheer(.98)+.05,BOW_Z-1.1),paint('3a3b3d',.5,.7))
	slab(Transform3D(Basis(),Vector3(0,DECK+.04,-4.6)),Vector3(1.0,.08,1.0),paint('e6e4de',.4),false)
	var cleat:=BoxMesh.new()
	cleat.size=Vector3(.08,.08,.3)
	var cleats=[]
	for side in [-1.0,1.0]:
		for z in [-5.5,0.5,6.5]: cleats.append(Transform3D(Basis(),Vector3(side*(HALF_BEAM-.15),DECK+.04,z)))
	batch(cleat,cleats,steel)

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
