extends 'res://maps/MapBase.gd'
## 사이프러스 호수: a cypress lake in the American South at golden hour, in
## the manner of Caddo Lake on the Texas-Louisiana line. Bald cypress stand in
## the shallows hung with Spanish moss, their knees poking out of tea-green
## water among lily pads and cattails. The angler fishes from the end of a
## long plank pier with a tin-roofed boathouse; a bait shop sits on stilts
## ashore. Egrets drift over, fireflies start up in the reeds, frogs and
## crickets fill the air.

const CENTER:=Vector3(0,0,-24)
const DECK:=.9

func radius_at(a:float)->float:
	return 58.0+9.0*sin(a*3.0+.6)+5.0*sin(a*7.0+2.1)
func shore(x,z):
	if absf(x)<1.3 and z>-1 and z<36: return 1.0
	if absf(x)<4.6 and z>-3.5 and z<6.5: return 1.0
	var v=Vector2(x-CENTER.x,z-CENTER.z)
	return v.length()-radius_at(v.angle())
func height(x,z):
	var v=Vector2(x-CENTER.x,z-CENTER.z)
	var s=v.length()-radius_at(v.angle())
	if s<0: return -(.28+minf(-s,22)*.1)+noise.get_noise_2d(x*.4,z*.4)*.18
	var h=minf(s,6)*.07+maxf(0,s-6)*.12+maxf(0,s-30)*.25
	return h+smoothstep(2,10,s)*noise.get_noise_2d(x*.7,z*.7)*.5
func ground_color(x,z)->Color:
	var v=Vector2(x-CENTER.x,z-CENTER.z)
	var s=v.length()-radius_at(v.angle())
	var n=noise.get_noise_2d(x*2,z*2)
	# Alpha 0: the muddy, leafy margin and lake bed.
	if s<0:
		var bed=Color('8a7d5e').lerp(Color('5e5741'),clampf(-s/8,0,1))
		var out=Color(bed.r,bed.g,bed.b,0)
		if scanned:
			# Photoreal tier: wet dark tea-soaked mud at the waterline grading
			# into the paler bed; the web keeps its flat mud.
			var wet=clampf(1.0-smoothstep(0.0,1.3,-s),0.0,1.0)
			return Color(bed.r*.6,bed.g*.56,bed.b*.48,0).lerp(out,wet*.35)
		return out
	if s<4:
		var mud=Color('9a8c66').lerp(Color('8c8a5a'),.5+n*.5)
		var out=Color(mud.r,mud.g,mud.b,smoothstep(1.5,4,s))
		if scanned:
			# Damp, darker band at the bank's foot.
			var damp=1.0-smoothstep(0.0,1.4,s)
			out=Color(out.r*(1.0-.4*damp),out.g*(1.0-.37*damp),out.b*(1.0-.36*damp),out.a)
		return out
	var land=Color('677a3c').lerp(Color('86843f'),.5+n*.5)*(.95+.08*n)
	if scanned: land=Color(land.r*.9,land.g*1.02,land.b*.84)
	return land
func spawn()->Dictionary:
	return {'position':Vector3(.4,DECK+.62,-1.6),'yaw':.18,'pitch':-.1}
func reset_point()->Dictionary:
	return spawn()
func cast_blocked(target:Vector3)->bool:
	if absf(target.x)<1.6 and target.z>-1.5 and target.z<36: return true
	if absf(target.x)<5 and target.z>-4 and target.z<7: return true
	for t in _trunks:
		if Vector2(target.x-t.x,target.z-t.z).length()<t.y+.6: return true
	return false
## Named water, read from the trees as they stand and the bed under them: the
## ring round a flooded trunk, and the shallow ledge along the bank. Cypress
## stand out in open water here, so a drowned foot is as good as a fallen log.
const TREE_RING:=2.5
const TREE_DEEP:=.7
const LEDGE:=Vector2(.45,1.35)
func spot_at(x:float,z:float)->String:
	var deep:=-float(height(x,z))
	if deep>=TREE_DEEP:
		for t in _trunks:
			if Vector2(x-t.x,z-t.z).length()<=t.y+TREE_RING: return 'sunken'
	return 'edge' if deep>=LEDGE.x and deep<=LEDGE.y else ''
func ambience()->Dictionary:
	return {'birds':-17.0,'wind':-27.0,'shore':-11.0,
		'birds_stream':'res://maps/audio/bayou.ogg','shore_stream':'res://maps/audio/lapping.ogg'}

var _trunks:PackedVector3Array=PackedVector3Array()

func build():
	# Photoreal tier: the pier, boathouse and bait shop already take their
	# wood and metal scans from the place's look.paint/surface; binding the
	# place lets the shared props use its paint keys and Prop scans too.
	Props.bind_place(self)
	_seed_construction(1849)
	noise.seed=4417
	noise.frequency=.05
	set_wind(Vector2(.9,-.3),.28)
	ground(200,1.0,preload('res://nature/forest_floorDiffuse.webp'),preload('res://nature/forest_floornor_gl.webp'),.25,.6,
		[preload('res://assets/materials/brown_mud_leaves_01_diff.webp'),preload('res://assets/materials/brown_mud_leaves_01_nor.webp'),.3,1.25])
	pier()
	boathouse()
	bait_shop()
	cypresses()
	shoreline()
	var air={
		'horizon':Vector3(1.0,.82,.62),'zenith':Vector3(.34,.5,.72),
		'cloud_light':Vector3(1.0,.84,.66),'cloud_dark':Vector3(.62,.52,.56),'cover':Vector2(.3,.66),
		'ambient':Color('cfc6ad'),'ambient_energy':.72,
		'fog':.0062,'fog_sky':.55,'fog_color':Color('c4b48e'),'sun_scatter':.28,
		'sun_angle':Vector3(-26,-96,0),'sun_color':Color('ffc489'),'sun_energy':1.2,
		'deep':Vector3(.04,.06,.04),'shallow':Vector3(.11,.13,.08),
		'reflect_far':Vector3(1.0,.8,.62),'reflect_near':Vector3(.86,.72,.56),
		'murk':.45,'clarity':.6,'water_size':360.0,
		'tonemap':Environment.TONE_MAPPER_FILMIC,'exposure':1.05,'white':5.0,'bloom':.32,'bloom_threshold':.9,
	}
	if scanned:
		# Photoreal tier: the sky fills the shade cool and the haze turns paler,
		# so shaded leaves and reeds keep their greens under the warm low sun
		# instead of the whole bayou going one sepia tone.
		air['ambient']=Color('b8c3cc')
		air['ambient_energy']=.76
		air['fog_color']=Color('cdc7b8')
		air['sun_color']=Color('ffd49a')
		air['sun_energy']=1.22
		air['fog_sky']=.34
	weather(air)
	ridges(CENTER,250,-PI,PI,14,'4f5a36',.4,160,5.0)
	life()
	Props.release()

func pier():
	var plank=material(PLANKS[2])
	var post=CylinderMesh.new()
	post.top_radius=.11
	post.bottom_radius=.13
	post.height=3.2
	var posts=[]
	var z=34.0
	while z>-1:
		for x in [-1.1,1.1]:
			posts.append(Transform3D(Basis(Vector3.FORWARD,_build_randf_range(-.03,.03)),Vector3(x,DECK-1.3,z)))
		z-=2.4
	batch(post,posts,material(PLANKS[5]))
	slab(Transform3D(Basis(),Vector3(0,DECK-.06,17.5)),Vector3(2.4,.12,37),plank)
	# Plank seams: thin dark strips so the deck reads as boards.
	var seam=BoxMesh.new()
	seam.size=Vector3(2.38,.13,.02)
	var seams=[]
	var s=36.0
	while s>-1:
		seams.append(Transform3D(Basis(),Vector3(0,DECK-.06,s)))
		s-=.28
	batch(seam,seams,paint('2e2219',.9))
	for x in [-1.15,1.15]:
		var rail=BoxMesh.new()
		rail.size=Vector3(.08,.08,30)
		draw_mesh(self,rail,Vector3(x,DECK+.85,21),material(PLANKS[4]))
	var rail_posts=[]
	z=36.0
	while z>6:
		for x in [-1.15,1.15]: rail_posts.append(Transform3D(Basis(),Vector3(x,DECK+.42,z)))
		z-=3
	var rp=BoxMesh.new()
	rp.size=Vector3(.1,.9,.1)
	batch(rp,rail_posts,material(PLANKS[4]))
	solid(Vector3(-1.2,DECK+.5,21),Vector3(.12,1,30))
	solid(Vector3(1.2,DECK+.5,21),Vector3(.12,1,30))
	prop('tackle_box',Vector3(-.9,DECK,-.4),.4)
	prop('basin',Vector3(1.2,DECK,.3))
	scenery('folding_wooden_stool',Vector3(-.4,DECK,-.9),.55,.8)
	scenery('metal_jerrycan',Vector3(3.6,DECK,-1.5),.45,.2)

func boathouse():
	var plank=material(PLANKS[7])
	slab(Transform3D(Basis(),Vector3(0,DECK-.06,1.5)),Vector3(9,.12,9),plank)
	var tin=surface('corrugated_iron_02',.5,Color('b9a58f'))
	var beam=material(PLANKS[5])
	for x in [-4.3,4.3]:
		for z in [1.2,3.6,6.0]:
			box(Vector3(x,DECK+1.5,z),Vector3(.2,3,.2),PLANKS[5],true)
	for side in [-1.0,1.0]:
		slab(Transform3D(Basis(Vector3.FORWARD,side*.34),Vector3(side*2.35,DECK+3.45,3.6)),Vector3(5.2,.07,5.8),tin,false)
	var ridge_beam=BoxMesh.new()
	ridge_beam.size=Vector3(.18,.18,5.8)
	draw_mesh(self,ridge_beam,Vector3(0,DECK+4.25,3.6),beam)
	# A string of warm bulbs under the eaves; they glow into the bloom.
	var bulb=SphereMesh.new()
	bulb.radius=.07
	bulb.height=.14
	var bulbs=[]
	for i in 12:
		var t=i/11.0
		bulbs.append(Transform3D(Basis(),Vector3(lerpf(-4.1,4.1,t),DECK+2.75-sin(t*PI)*.25,.85)))
	batch(bulb,bulbs,glow('ffcf8a',3.0))
	# The jon boat tied alongside.
	var jon=boat('jon')
	jon.position=Vector3(6.2,0,1.2)
	jon.rotation.y=.08
	float_on_water(jon,.7)
	var rope=CylinderMesh.new()
	rope.top_radius=.015
	rope.bottom_radius=.015
	rope.height=1.6
	var r=draw_mesh(self,rope,Vector3(5.1,DECK-.1,-.6),paint('b8a27a',.9))
	r.rotation.z=1.2
	scenery('life_jacket',Vector3(-3.6,DECK,4.8),.6,.4)
	scenery('wooden_crate_01',Vector3(-3.4,DECK,4.9),.7,.1)
	scenery('lifebuoy',Vector3(4.18,DECK+1.6,2.4),.75,PI*.5)

func bait_shop():
	var base=Vector3(11,0,43)
	var y=height(base.x,base.z)
	var floor_y=y+1.0
	for x in [-3.6,3.6]:
		for z in [-2.8,2.8]:
			box(base+Vector3(x,y+.5,z),Vector3(.22,1.2,.22),PLANKS[5],true)
	var siding=surface('distressed_painted_planks',.6,Color('dfe2d6'))
	slab(Transform3D(Basis(),base+Vector3(0,floor_y+1.5,.8)),Vector3(7.4,3,4.6),siding)
	slab(Transform3D(Basis(),base+Vector3(0,floor_y,-.4)),Vector3(7.6,.14,7),material(PLANKS[2]))
	var tin=surface('corrugated_iron_02',.55,Color('9c8574'))
	for side in [-1.0,1.0]:
		slab(Transform3D(Basis(Vector3.RIGHT,side*.42),base+Vector3(0,floor_y+3.55,.8+side*1.45)),Vector3(8.2,.07,3.4),tin,false)
	# Porch roof and its posts, the screen door and two lit windows.
	slab(Transform3D(Basis(Vector3.RIGHT,-.18),base+Vector3(0,floor_y+2.7,-2.6)),Vector3(7.6,.06,2.4),tin,false)
	for x in [-3.5,3.5]:
		box(base+Vector3(x,floor_y+1.3,-3.6),Vector3(.14,2.6,.14),PLANKS[4],false)
	var door=BoxMesh.new()
	door.size=Vector3(1.0,2.1,.06)
	draw_mesh(self,door,base+Vector3(0,floor_y+1.05,-1.52),paint('3a4a3f',.6))
	var window=BoxMesh.new()
	window.size=Vector3(1.2,.9,.05)
	for x in [-2.3,2.3]:
		draw_mesh(self,window,base+Vector3(x,floor_y+1.55,-1.52),glow('ffcd88',.9))
	var sign=Label3D.new()
	sign.text='BAIT & TACKLE'
	sign.font_size=96
	sign.pixel_size=.006
	sign.modulate=Color('f1e6c8')
	sign.outline_size=0
	sign.position=base+Vector3(0,floor_y+2.55,-1.55)
	sign.rotation.y=PI
	add_child(sign)
	var board=BoxMesh.new()
	board.size=Vector3(4.2,.6,.05)
	draw_mesh(self,board,base+Vector3(0,floor_y+2.55,-1.5),paint('6b2e24',.7))
	# Steps up to the porch.
	for i in 4:
		slab(Transform3D(Basis(),base+Vector3(0,y+.12+i*.25,-4.1-i*.0-(3-i)*.32)),Vector3(1.6,.1,.34),material(PLANKS[3]))
	prop('ice_box',base+Vector3(-2.6,floor_y,-3.0),.3)
	scenery('plastic_monobloc_chair_01',base+Vector3(2.4,floor_y,-3.0),.8,2.6)
	scenery('metal_trash_can',base+Vector3(4.6,y,-3.4),.9)
	scenery('street_lamp_01',Vector3(2.6,height(2.6,37.5),37.5),4.6,PI,120)

func cypresses():
	var bark:Material
	if scanned:
		# Photoreal tier: fibrous bark from a 2K scan (paint key b3a796).
		bark=paint('b3a796',.95)
	else:
		var bk:=StandardMaterial3D.new()
		bk.albedo_texture=preload('res://assets/models/dead_tree_trunk_dead_tree_trunk_diff.jpg')
		bk.normal_enabled=true
		bk.normal_texture=preload('res://assets/models/dead_tree_trunk_dead_tree_trunk_nor_gl.jpg')
		bk.albedo_color=Color('b3a796')
		bk.uv1_triplanar=true
		bk.uv1_world_triplanar=true
		bk.uv1_scale=Vector3(.5,.25,.5)
		bk.roughness=.95
		bark=bk
	var shapes=[]
	for k in 3:
		var flare=_build_randf_range(1.0,1.4)
		shapes.append(lathe([Vector2(flare,-.8),Vector2(flare*.75,.1),Vector2(.55,.9),Vector2(.38,2.2),Vector2(.3,6),Vector2(.22,11),Vector2(.08,14)],12,bark,false))
	var crowns_at=[]
	# Photoreal tier: whole baked trees (with their own trunks) go here, one
	# per cypress, instead of lathe trunks with stacked crown sheets.
	var full=[]
	var moss_at=[]
	var knees=[]
	var count=0
	for i in 2600:
		if count>=110: break
		var p:Vector3
		if i%3==0:
			# A grove standing out in open water ahead of the pier.
			p=Vector3(_build_randf_range(-30,30),0,_build_randf_range(-60,-12))
		else:
			var a=_build_randf()*TAU
			var r=radius_at(a)+_build_randf_range(-22,6)
			p=CENTER+Vector3(cos(a)*r,0,sin(a)*r)
		if Vector2(p.x,p.z-15).length()<14 or Vector2(p.x-11,p.z-43).length()<9: continue
		# Keep a lane open ahead of the pier for casting.
		if absf(p.x)<6 and p.z<0 and p.z>-36: continue
		# Photoreal tier: wider clear water round the angler and pier so no
		# near tree fills the frame; the far cypress wall frames the pool.
		if scanned and absf(p.x)<11.0 and p.z<2.0 and p.z>-26.0: continue
		var ok=true
		for t in _trunks:
			if Vector2(p.x-t.x,p.z-t.z).length()<4.5: ok=false
		if not ok: continue
		var s=_build_randf_range(.75,1.25)
		var y=minf(height(p.x,p.z),.3)
		var trunk_scale=_build_randf_range(.9,1.2)
		var rot=_build_randf()*TAU
		if scanned:
			full.append(Transform3D(Basis(Vector3.UP,rot).scaled(Vector3(1.08,1,1.08)*13.0*s),Vector3(p.x,y-.4,p.z)))
		else:
			var o=draw_mesh(self,shapes[count%3],Vector3(p.x,y,p.z),null)
			o.scale=Vector3(s,s*trunk_scale,s)
			o.rotation.y=rot
		_trunks.append(Vector3(p.x,.85*s,p.z))
		var top=y+12*s
		# Flat, feathery crowns in tiers, as old cypress grow.
		for tier in 3:
			var h=_build_randf_range(4,6)*s
			crowns_at.append(Transform3D(Basis(Vector3.UP,_build_randf()*TAU).scaled(Vector3(1.4,1,1.4)*h),Vector3(p.x+_build_randf_range(-1,1),top-tier*2.6*s-h*.2,p.z+_build_randf_range(-1,1))))
		for m in _build_randi_range(8,13):
			var ang=_build_randf()*TAU
			var rr=_build_randf_range(.6,3.4)*s
			var strand_size:=Vector3(_build_randf_range(1.1,2.0),_build_randf_range(2.4,4.6),1)
			var strand_top:float=top-_build_randf_range(2,6)*s
			if scanned:
				rr*=.48 # Hang from the inner boughs, not in a detached outer ring.
				strand_top=minf(strand_top,y+9.4*s)
			moss_at.append(Transform3D(Basis(Vector3.UP,ang).scaled(strand_size),Vector3(p.x+cos(ang)*rr,strand_top,p.z+sin(ang)*rr)))
		for k in _build_randi_range(3,7):
			var ang=_build_randf()*TAU
			var rr=_build_randf_range(1.4,3.4)*s
			var knee_at:=Vector3(p.x+cos(ang)*rr,-.25,p.z+sin(ang)*rr)
			var knee_turn:float=_build_randf()*TAU
			var knee_scale:float=_build_randf_range(.5,1.4)
			if scanned:
				# Light catches these only where the actual lake bed is shallow.
				knee_at.y=drawn_height(knee_at.x,knee_at.z)-.1
				if knee_at.y<-.87 or knee_at.y>.22: continue
				if absf(knee_at.x)<6 and knee_at.z>-36 and knee_at.z<7: continue
			knees.append(Transform3D(Basis(Vector3.UP,knee_turn).scaled(Vector3(1,knee_scale,1)),knee_at))
		count+=1
	# The baked pine and fir fill their whole atlas cell, like old cypress.
	if scanned: crowns(full,Vector3(.66,.78,.56),[0,2],'4c3c2e')
	else: crowns(crowns_at,Vector3(.74,.78,.5),[0,2,3],'4c3c2e')
	_bayou_moss(moss_at)
	if scanned:
		# Actual taper and uneven collar over the rooted base, no flat knees.
		var knee_form:Mesh=lathe([Vector2(.24,-.13),Vector2(.27,-.015),Vector2(.19,.15),Vector2(.12,.37),Vector2(.095,.56),Vector2(.04,.72),Vector2(.008,.74)],10,bark,false)
		batch(knee_form,knees,bark).name='RootedCypressKnees'
	else:
		var knee=CylinderMesh.new()
		knee.top_radius=.03
		knee.bottom_radius=.17
		knee.height=.7
		knee.radial_segments=6
		knee.rings=0
		batch(knee,knees,bark)

func shoreline():
	# Live oaks and pines inland, with moss in the oaks.
	var oaks=[]
	var moss_at=[]
	for i in 1500:
		var x=_build_randf_range(-99,99)
		var z=_build_randf_range(-99,99)
		if shore(x,z)<6 or Vector2(x-11,z-43).length()<9 or (absf(x)<5 and z>30 and z<50): continue
		var h=_build_randf_range(7,13)
		var y=height(x,z)
		# Photoreal tier: the baked broadleaf cells are short in their atlas
		# cell, so they are stood taller to read as full live oaks.
		oaks.append(Transform3D(Basis(Vector3.UP,_build_randf()*TAU).scaled(Vector3(1.3,1,1.3)*h*(1.65 if scanned else 1.0)),Vector3(x,y-.3,z)))
		if _build_randf()<.35:
			for m in 3:
				moss_at.append(Transform3D(Basis(Vector3.UP,_build_randf()*TAU).scaled(Vector3(1,_build_randf_range(1.5,2.8),1)),Vector3(x+_build_randf_range(-2,2),y+h*.45,z+_build_randf_range(-2,2))))
	# Photoreal tier: round-crowned oaks only among the baked trees.
	if scanned: crowns(oaks,Vector3(.68,.78,.56),[1,3])
	else: crowns(oaks,Vector3(.66,.72,.5),[0,1,3])
	_bayou_moss(moss_at)
	# Cattails and sedge along the waterline, lily pads in the shallows.
	var reeds_at=[]
	var heads=[]
	for i in 3200:
		var a=_build_randf()*TAU
		var r=radius_at(a)+_build_randf_range(-5,1.5)
		var p=CENTER+Vector3(cos(a)*r,0,sin(a)*r)
		if Vector2(p.x,p.z-15).length()<4 or absf(p.x)<2.5 and p.z>0: continue
		var tall=_build_randf_range(.9,1.9)
		var y=maxf(height(p.x,p.z),-.6)
		var pose=Transform3D(Basis(Vector3.UP,_build_randf()*TAU)*Basis(Vector3.RIGHT,_build_randf()*.25).scaled(Vector3(1,tall,1)),Vector3(p.x,y+tall*.5,p.z))
		if scanned:
			# WeedsJS banding: cattails stand in marsh colonies, not one ring.
			var colony=noise.get_noise_2d(p.x*.33+11,p.z*.33-6)+.35*sin(p.x*.4+p.z*.57)
			if colony<.02: continue
		reeds_at.append(pose)
		if i%3==0: heads.append(Transform3D(Basis(),Vector3(p.x,y+tall*.92,p.z)))
	if scanned: reeds(reeds_at,'56683a','93955a',.028,1.3)
	else: reeds(reeds_at,'6f7b3c','a8a45e',.025,1.2)
	if scanned: _bayou_plants()
	var head=CylinderMesh.new()
	head.top_radius=.035
	head.bottom_radius=.035
	head.height=.24
	head.radial_segments=6
	batch(head,heads,paint('5a3a22',.9))
	for i in 34:
		var a=_build_randf()*TAU
		var r=radius_at(a)-_build_randf_range(3,14)
		var p=CENTER+Vector3(cos(a)*r,0,sin(a)*r)
		if absf(p.x)<6 and p.z>-14: continue
		prop('lily_pads',Vector3(p.x,0,p.z),_build_randf()*TAU)
	for i in 6:
		var a=_build_randf()*TAU
		var r=radius_at(a)-_build_randf_range(1,6)
		var p=CENTER+Vector3(cos(a)*r,0,sin(a)*r)
		scenery(['dead_tree_trunk','dead_tree_trunk_02'][i%2],Vector3(p.x,-.35,p.z),_build_randf_range(4,7),_build_randf()*TAU,120)

## Thin, branching bromeliad curtains made of closed, tapered cords. Sparse
## at the lower ends, visible from the side and batched per 32 m reach.
func _bayou_moss(poses:Array)->void:
	if not scanned:
		var strand:=QuadMesh.new()
		strand.size=Vector2.ONE
		strand.center_offset=Vector3(0,-.5,0)
		batch(strand,poses,windy(shaded('res://maps/Moss.gdshader',{'color':Color('a3a890'),'clump':0.0})))
		return
	if poses.is_empty(): return
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for strand in 5:
		var a:=float(strand)*2.39996
		var spread:=Vector3(cos(a),0,sin(a))
		var length_m:=.50+.11*float(strand)
		var p0:=spread*(.018+.009*float(strand))
		for step in range(1,6):
			var t:=float(step)/5.0
			var p1:=spread*(.035+t*.095)+Vector3(.044*sin(7.0*t+a)*t,-length_m*t,.037*cos(t*8.0+a)*t)
			var wide:=.015*(1.0-t*.81)
			_moss_cord(st,p0,p1,wide,Color('536050').lerp(Color('a3aa87'),t*.62+float(strand%3)*.08))
			if step>1 and step<5 and (step+strand)%2==0:
				_moss_cord(st,p1,p1+spread*(.047+.038*t)+Vector3.DOWN*.11,wide*.62,Color('78826a'))
			p0=p1
	st.index()
	var mesh:=st.commit()
	var mat:ShaderMaterial=windy(shaded('res://maps/photoreal/SolidCrown.gdshader',{
		'tree_height':-1.0,'leaf_scan':load('res://assets/photoreal/nature/oak_leaf_color.webp'),'leaf_scale':3.2,'leaf_amount':.48,
	}))
	var tiles:={}
	for pose:Transform3D in poses:
		var at:=pose.origin
		var tile:=Vector2i(floori(at.x/32.0),floori(at.z/32.0))
		if not tiles.has(tile): tiles[tile]=[]
		tiles[tile].append(pose)
	for tile:Vector2i in tiles:
		var node:=batch(mesh,tiles[tile],mat) as MultiMeshInstance3D
		node.name='BayouMoss_%d_%d'%[tile.x,tile.y]
		node.visibility_range_end=105.0
		node.visibility_range_end_margin=8.0
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _moss_cord(st:SurfaceTool,a:Vector3,b:Vector3,r:float,tint:Color)->void:
	var axis:=(b-a).normalized()
	var side:=axis.cross(Vector3.RIGHT).normalized()
	var front:=axis.cross(side)
	for i in 3:
		var t:=float(i)*TAU/3.0
		var u:=cos(t)*side+sin(t)*front
		var v:=cos(t+TAU/3.0)*side+sin(t+TAU/3.0)*front
		for corner:int in [0,2,1,1,2,3]:
			var n:=u if corner%2==0 else v
			st.set_color(tint)
			st.set_normal(n)
			st.add_vertex((a+n*r) if corner<2 else (b+n*r*.73))
	st.set_color(tint)
	for end_cap in 2:
		st.set_normal(axis if end_cap==1 else -axis)
		for j in ([0,2,1] if end_cap==1 else [0,1,2]):
			var t:=float(j)*TAU/3.0
			var n:=cos(t)*side+sin(t)*front
			st.add_vertex((a+n*r) if end_cap==0 else (b+n*r*.73))

## Photoreal tier lakeside planting, banded by shore distance and depth as
## WeedsJS does: sawgrass standing in shallow water, a cattail and sedge belt
## at the waterline, then grass and ferns on the bank, each in noise colonies.
## The pier lane, boathouse, bait shop and angler stay clear.
func _bayou_plants():
	var rng=RandomNumberGenerator.new()
	rng.seed=184902
	var marsh=[]
	var edge_dark=[]
	var edge_gold=[]
	var bank=[]
	var bank_tall=[]
	var spots=[]
	for i in 2900:
		var a=rng.randf()*TAU
		var off=rng.randf_range(-5.5,7.5)
		var rr=radius_at(a)+off
		var p=CENTER+Vector3(cos(a)*rr,0,sin(a)*rr)
		var rot=rng.randf()*TAU
		var sc=rng.randf_range(.8,1.3)
		var pick=rng.randf()
		var count=rng.randi_range(4,10)
		var tall=rng.randf_range(.85,1.8)
		var gh=rng.randf_range(.4,.9)
		if Vector2(p.x,p.z-15).length()<6: continue
		if absf(p.x)<5.0 and p.z>-5 and p.z<40: continue
		if Vector2(p.x-11,p.z-43).length()<9: continue
		var d=off
		if d<-5.5 or d>12.0: continue
		var y=height(p.x,p.z)
		var colony=noise.get_noise_2d(p.x*.34+17,p.z*.34-12)+.35*noise.get_noise_2d(p.x*1.1-3,p.z*1.1+8)
		if d<-0.4:
			if colony<.14 or pick<.45: continue
			blade_clump(marsh,p.x,y,p.z,rng,maxf(y,-.7),.5,.85,sc,.44,count)
		elif d<1.4:
			if colony<-.06: continue
			var target=edge_dark if pick<.55 else edge_gold
			blade_clump(target,p.x,y,p.z,rng,y-.04,tall*.8,tall,sc,.48,count+2)
		elif d<8.0:
			if colony<-.1 or pick<.45: continue
			var target2=bank if pick<.7 else bank_tall
			blade_clump(target2,p.x,y,p.z,rng,y-.03,gh*.8,gh,sc*.9,.52,count+3)
		elif spots.size()<40 and d<12.0 and colony>.25 and pick>.55:
			spots.append([p.x,y,p.z,rot,rng.randf_range(.7,1.5)])
	reeds(marsh,'56683a','98995c',.036,1.35)
	reeds(edge_dark,'4f6336','93955a',.034,1.25)
	reeds(edge_gold,'6d7740','b6ad6d',.034,1.2)
	reeds(bank,'63743a','a9aa62',.03,1.3)
	reeds(bank_tall,'737c42','bcb36e',.03,1.2)
	var plants=['fern_02','grass_medium_01','grass_medium_02','shrub_02','shrub_03','nettle_plant','weed_plant_02']
	for k in spots.size():
		var s=spots[k]
		scenery(plants[k%plants.size()],Vector3(s[0],s[1]-.08,s[2]),s[4],s[3],72.0)

func life():
	flock(CENTER+Vector3(0,14,-10),34,3,1.7,Color('f7f6f0'),Color('e8e6dc'),2.6)
	drift('fireflies',Vector3(-12,1.2,8),Vector3(14,.8,10),60,{'color':Color('d7ff7a'),'size':.045,'wander':1.4,'rise':.5,'blink':1.0,'strength':1.6})
	drift('fireflies',Vector3(16,1.2,22),Vector3(10,.8,10),40,{'color':Color('d7ff7a'),'size':.045,'wander':1.4,'rise':.5,'blink':1.0,'strength':1.6})
	drift('motes',Vector3(0,3,-6),Vector3(10,2.5,10),50,{'blink':0.0,'color':Color('ffd79a'),'size':.02,'wander':.8,'rise':.6,'strength':.45})
	fish_rises(scan_rise_spots(90,2.5,-.6),10.0,.28,Color('5b6a3b'))
	emitter('res://maps/audio/lapping.ogg',Vector3(0,.2,2),4,-6.0,30)
