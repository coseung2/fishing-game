extends 'res://maps/MapBase.gd'
## 물안개 계곡: a Gangwon-style mountain stream. A waterfall drops into a wide
## green pool (소) where the angler stands on a flat rock; below it the stream
## runs through gravel bars, under a plank footbridge and over riffles.
## A pavilion (정자) sits on a terrace above the pool. Morning mist hangs low.
const FALL_Z:=-35.0
const LEDGE:=7.0
var pebbles=[]
## The big bank rocks riverbed() sets, as (x, size, z); the kit's boulders
## keep clear of them.
var _bank_rocks:=[]
## Photoreal tier: where woods() planted its billboard trees, by 2 m cell, so
## the kit's real trees keep their trunks clear of them.
var _crown_cells:={}
## Half the width of the built ground (ground(200, 1.0)).
const GROUND_HALF:=100.0
## The angler's rock, the pavilion terrace and the footbridge's line.
const ANGLER_ROCK:=Vector2(14.4,-6.4)
const TERRACE:=Vector2(20,4)
const BRIDGE_Z:=24.0

func cx(z:float)->float:
	return 7*sin(z*.035)+3*sin(z*.09+1.3)
func hw(z:float)->float:
	return 5.5+1.8*sin(z*.05+.4)+7*exp(-pow((z+10)/13,2))
func lift(z:float)->float:
	var t=clampf((FALL_Z+2-z)/4,0,1)
	return LEDGE*t*t*(3-2*t)
func shore(x,z):
	# Uneven banks with small bays and gravel spits; kept clean at the
	# angler's rock, under the footbridge and at the foot of the falls.
	var keep:float=smoothstep(4.0,9.0,Vector2(x-14.4,z+6.4).length())*smoothstep(3.0,6.0,absf(z-24.0))*smoothstep(FALL_Z+4.0,FALL_Z+9.0,z)
	return absf(x-cx(z))-hw(z)+ragged(x,z)*1.2*keep
func height(x,z):
	var d=shore(x,z)
	var up=lift(z)
	if d<0:
		var depth=.45+1.9*exp(-pow((z+10)/12,2))+.25*(.5+.5*sin(z*.21))
		var t=clampf(-d/maxf(hw(z),1),0,1)
		return up-(.15+depth*(1-pow(1-t,2)))+noise.get_noise_2d(x*2,z*2)*.08
	var h=minf(d,5)*.16
	h+=maxf(0,d-5)*(.5+.25*noise.get_noise_2d(x*.4,z*.4))
	h+=maxf(0,d-16)*(1.25+.5*noise.get_noise_2d(x*.25,z*.25))
	h+=smoothstep(3,12,d)*noise.get_noise_2d(x*1.7,z*1.7)*1.3
	# Level terrace under the pavilion.
	var pad=1-smoothstep(4.5,8,Vector2(x-20,z-4).length())
	return lerpf(minf(h,42),1.6,pad)+up
func ground_color(x,z)->Color:
	var d=shore(x,z)
	var n=noise.get_noise_2d(x*3,z*3)
	if scanned:
		# Photoreal tier: pebble bars fill the bed and a broken 2-4 m belt
		# above it, with a darker sponge-wet band hugging the waterline; the
		# leaf litter above is tinted a little green to match the valley.
		var bar:float=smoothstep(2.2,4.8,d+n*1.6+noise.get_noise_2d(x*.55+7,z*.55-3)*1.0)
		var wet:float=lerpf(.56,1.0,smoothstep(-.7,1.15,d))*(.94+.08*n)
		return Color(wet*.72,wet*.94,wet*.62,bar)
	var c:Color
	if d<0: c=Color('5d6152')
	elif d<4: c=Color('a39d8c').lerp(Color('8a8676'),.5+n*.5)
	elif d<10: c=Color('7a8a58').lerp(Color('a39d8c'),1-smoothstep(4,6,d))
	else: c=Color('5d6c45').lerp(Color('77756a'),smoothstep(16,30,d)*(.5+n*.5))
	return c.lerp(Color.WHITE,.42)*(.9+.12*n)
func spawn()->Dictionary:
	return {'position':Vector3(14.2,.62,-6.2),'yaw':.82,'pitch':-.12}
func reset_point()->Dictionary:
	return spawn()
func cast_blocked(target:Vector3)->bool:
	# Under the footbridge and into the falls.
	return (absf(target.z-24)<1.8 and absf(target.x-cx(24))<hw(24)+2) or target.z<FALL_Z+3.5
func ambience()->Dictionary:
	# The lake-lapping bed becomes the river's own babble here.
	return {'birds':-21.0,'wind':-23.0,'shore':-9.0,'shore_stream':'res://maps/audio/riffle.ogg'}

func _ready():
	# Photoreal tier: the footbridge and pavilion already take their wood
	# scans from the place's look.paint; binding the place lets the shared
	# props use its paint keys and the prop scans for their flat metal too.
	Props.bind_place(self)
	_seed_construction(70421)
	# Morning air drains down the valley; gusts roll through every few seconds.
	set_wind(Vector2(.25,1.0),.5)
	terrain()
	falls()
	spawn_rock()
	footbridge()
	pavilion()
	riverbed()
	woods()
	var air={
		'horizon':Vector3(.80,.84,.83),'zenith':Vector3(.42,.56,.66),
		'cloud_light':Vector3(.9,.91,.89),'cloud_dark':Vector3(.6,.66,.7),'cover':Vector2(.2,.62),
		'ambient':Color('c8d6d6'),'ambient_energy':.8,
		'fog':.0105,'fog_color':Color('b3c2c0'),'sun_scatter':.12,
		'sun_angle':Vector3(-26,58,0),'sun_color':Color('ffe7c4'),'sun_energy':1.1,
		'deep':Vector3(.04,.12,.10),'shallow':Vector3(.07,.17,.13),
		'reflect_far':Vector3(.78,.88,.86),'reflect_near':Vector3(.82,.92,.88),
		'flow':Vector2(0,.25),'murk':1.4,'water_size':200.0,
		'tonemap':Environment.TONE_MAPPER_FILMIC,'exposure':1.08,'white':6.0,'bloom':.22,
	}
	if scanned:
		# Photoreal tier: the pale grey sky above is stated for sRGB, so it
		# blows out once Forward+ lights with it linearly; a cooler fill, a
		# cream sun and a soft pale fog keep the valley bright morning green.
		air['ambient']=Color('b9c8cc')
		air['ambient_energy']=.78
		air['fog_color']=Color('c3cfd1')
		air['sun_color']=Color('fff0d8')
		air['sun_energy']=1.05
	weather(air)
	mist()
	life()
	Props.release()

## The valley's ground. Photoreal tier: lichen-grey granite, a leafy forest
## floor and real river pebbles on the bars and the bed.
func terrain():
	noise.seed=5521
	noise.frequency=.05
	stone_scan='mossy_rock'
	if scan_ground(200,1.0,'forest_leaves_02','dry_river_pebbles',.3,.32)==null:
		ground(200,1.0,preload('res://nature/forest_floorDiffuse.webp'),preload('res://nature/forest_floornor_gl.webp'))

func falls():
	var x=cx(FALL_Z)
	var w=hw(FALL_Z)*2+1.5
	# Upper stream above the ledge.
	var upper=PlaneMesh.new()
	upper.size=Vector2(70,80)
	var stream=shaded('res://maps/Stream.gdshader',{'speed':.35,'foam':.15,'opacity':.92,'stretch':Vector2(10,14),'water_color':Color('2c4a46')})
	var u=draw_mesh(self,upper,Vector3(x,LEDGE-.15,FALL_Z-40.6),stream)
	u.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The falling sheet, two layers for depth, and the churn at its foot.
	for layer in 2:
		var sheet=QuadMesh.new()
		sheet.size=Vector2(w-layer*1.6,LEDGE+.4)
		var m=shaded('res://maps/Stream.gdshader',{'speed':1.6+layer*.5,'foam':.85,'opacity':.95-layer*.25,'stretch':Vector2(5,2.2)})
		var o=draw_mesh(self,sheet,Vector3(x,LEDGE*.5-.1,FALL_Z+.9+layer*.35),m)
		o.rotation.x=-.16
		o.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var churn=PlaneMesh.new()
	churn.size=Vector2(w+3,7)
	var c=draw_mesh(self,churn,Vector3(x,.03,FALL_Z+5),shaded('res://maps/Stream.gdshader',{'speed':.6,'foam':.9,'opacity':.75,'stretch':Vector2(4,3)}))
	c.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Spray rising from the plunge. Photoreal tier: a lit volume of spray
	# instead of flat veils.
	if scanned:
		# Kept off the water surface (a volume through it darkens and blotches
		# the transparent water below the falls).
		load('res://maps/photoreal/MistVolumes.gd').add(self, Vector3(x, 4.3, FALL_Z + 3.5), Vector3(w + 3.0, 6.0, 6.0),
			{'density': .55, 'scale': .35, 'drift': Vector3(.03, .45, .05), 'tint': Color('eef4f2'), 'pool': .55, 'edge': .55, 'glow': .8}, true)
	for i in (0 if scanned else 3):
		var veil=QuadMesh.new()
		veil.size=Vector2(w+4,6)
		var o=draw_mesh(self,veil,Vector3(x,2.4+i*.8,FALL_Z+3+i*1.4),shaded('res://maps/Mist.gdshader',{'density':.5,'scale':.22,'drift':Vector2(.02,-.3),'tint':Color('eef4f2')}))
		o.rotation.x=-.12
	# Rock walls either side of the falls.
	var rocks=[]
	for i in 70:
		var side=-1 if i%2==0 else 1
		var p=Vector3(x+side*(hw(FALL_Z)+_build_randf_range(.3,4)),0,FALL_Z+_build_randf_range(-3,3))
		p.y=_build_randf_range(-.5,LEDGE+.6)
		var r=_build_randf_range(.9,2.6)
		rocks.append(Transform3D(Basis(Vector3.UP,_build_randf()*TAU).rotated(Vector3.RIGHT,_build_randf()*.5).scaled(Vector3(1.2,.8,1.1)*r),p))
	boulders(rocks,Color('aca799'))
	for i in 8:
		var side=-1 if i%2==0 else 1
		scenery('rock_moss_set_0%d'%(1+i%2),Vector3(x+side*(hw(FALL_Z)+_build_randf_range(1,3.5)),_build_randf_range(-.3,LEDGE*.6),FALL_Z+_build_randf_range(-2,2.5)),_build_randf_range(3,5.5),_build_randf()*TAU,120)
	for i in 5:
		scenery('boulder_01',Vector3(x+(i-2)*3.4,_build_randf_range(-.3,.2),FALL_Z+6.5+_build_randf()*2),_build_randf_range(2.4,4),_build_randf()*TAU)

func spawn_rock():
	# A broad, flat granite shelf the angler fishes from.
	var granite=stone(Color('c2beb2'))
	slab(Transform3D(Basis(Vector3.UP,.3),Vector3(14.4,.28,-6.4)),Vector3(4.2,.64,3.6),granite)
	slab(Transform3D(Basis(Vector3.UP,-.2).rotated(Vector3.FORWARD,.06),Vector3(12.5,.2,-5.3)),Vector3(2.4,.4,2.6),granite)
	var around=[]
	for i in 14:
		var a=_build_randf()*TAU
		var p=Vector3(14.4+cos(a)*_build_randf_range(2.4,3.6),_build_randf_range(-.1,.2),-6.4+sin(a)*_build_randf_range(2.2,3.2))
		around.append(Transform3D(Basis(Vector3.UP,a).scaled(Vector3(1.3,.6,1)*_build_randf_range(.4,.95)),p))
	boulders(around,Color('948f84'))
	prop('fold_chair',Vector3(15.6,.6,-5.4),-.9)
	prop('tackle_box',Vector3(15.3,.6,-7.4),.4)
	prop('bucket',Vector3(13.9,.6,-4.9))
	scenery('fishermans_hat',Vector3(15.4,.6,-7.0),.31,1.2)

func footbridge():
	var z=24.0
	var x0=cx(z)-hw(z)-2.4
	var x1=cx(z)+hw(z)+2.4
	var deck_y=1.05
	var span=x1-x0
	var mid=(x0+x1)*.5
	var plank=material('80543b')
	for i in int(span/.26):
		box(Vector3(x0+.13+i*.26,deck_y,z),Vector3(.24,.08,1.6),PLANKS[i%4])
	solid(Vector3(mid,deck_y-.06,z),Vector3(span,.2,1.6))
	for side in [-1,1]:
		var ground_x: float=x0-2.6 if side<0 else x1+2.6
		var edge_x: float=x0 if side<0 else x1
		var bank_top:=Vector3(ground_x,drawn_height(ground_x,z),z)
		var bridge_top:=Vector3(edge_x,deck_y+.04,z)
		var run:=bridge_top-bank_top
		# Keep the plank top on the actual terrain at one end and the
		# deck collision at the other. Rotating around FORWARD (-Z) had
		# put both ramps uphill in the wrong direction.
		var east:=run.normalized()*float(-side)
		var up:=Vector3.BACK.cross(east)
		var b:=Basis(east,up,Vector3.BACK)
		slab(Transform3D(b,(bank_top+bridge_top)*.5-up*.05),Vector3(run.length()+.30,.10,1.6),plank)
	# Posts, rails and the stringers under the deck.
	for k in int(span/2.2)+1:
		var px=x0+k*span/int(span/2.2)
		for side in [-1,1]:
			box(Vector3(px,deck_y+.5,z+side*.78),Vector3(.1,1.0,.1),'51362a')
			box(Vector3(px,deck_y-1.0,z+side*.7),Vector3(.16,2.1,.16),'432e27')
	for side in [-1,1]:
		box(Vector3(mid,deck_y+.98,z+side*.78),Vector3(span,.07,.09),'6b4836')
		box(Vector3(mid,deck_y+.55,z+side*.78),Vector3(span,.05,.06),'6b4836')
		solid(Vector3(mid,deck_y+.55,z+side*.82),Vector3(span,1.1,.08))
		box(Vector3(mid,deck_y-.12,z+side*.6),Vector3(span,.18,.14),'432e27')

func pavilion():
	# 정자: granite plinth, eight red-brown posts and a tiled hip roof.
	var c=Vector3(20,1.6,4)
	var granite=stone(Color('b2ada2'))
	slab(Transform3D(Basis(),c+Vector3(0,.35,0)),Vector3(5,.7,5),granite)
	for i in 3: slab(Transform3D(Basis(),Vector3(c.x-2.6-i*.34,c.y+.58-i*.23,c.z)),Vector3(.36,.24,1.8),granite)
	# Round the stair collision over the nose of each tread so normal
	# walking climbs it; the granite treads and landing are unchanged.
	var foot_x: float=c.x-3.96
	var stair_foot:=Vector3(foot_x,drawn_height(foot_x,c.z)-.015,c.z)
	var stair_top:=Vector3(c.x-2.85,c.y+.70,c.z)
	var run:=stair_top-stair_foot
	var east:=run.normalized()
	var up:=Vector3.BACK.cross(east)
	solid_at(Transform3D(Basis(east,up,Vector3.BACK),(stair_foot+stair_top)*.5-up*.06),Vector3(run.length(),.12,1.76))
	var floor_y=c.y+.76
	for i in 16: box(Vector3(c.x-2+i*.25,floor_y,c.z),Vector3(.24,.07,4),PLANKS[i%4])
	var red=paint('8a3324',.6)
	for px in [-1.8,1.8]:
		for pz in [-1.8,1.8]:
			var post=CylinderMesh.new()
			post.top_radius=.12
			post.bottom_radius=.14
			post.height=2.5
			draw_mesh(self,post,Vector3(c.x+px,floor_y+1.25,c.z+pz),red)
			solid(Vector3(c.x+px,floor_y+1.25,c.z+pz),Vector3(.28,2.5,.28))
	# Painted lintels (단청) and railing.
	for side in [-1,1]:
		box(Vector3(c.x,floor_y+2.45,c.z+side*1.8),Vector3(3.9,.24,.2),'3e6b5c')
		box(Vector3(c.x+side*1.8,floor_y+2.45,c.z),Vector3(.2,.24,3.9),'3e6b5c')
		box(Vector3(c.x,floor_y+2.25,c.z+side*1.8),Vector3(3.7,.12,.16),'b2442c')
		box(Vector3(c.x+side*1.8,floor_y+.45,c.z),Vector3(.08,.08,3.6),'6b4836')
		box(Vector3(c.x,floor_y+.45,c.z+side*1.8),Vector3(3.6,.08,.08),'6b4836')
	var tiles=surface('clay_roof_tiles_02',.9,Color('5a5752'))
	if scanned: tiles=surface('clay_roof_tiles_02',.9,Color('8f887c'))
	# Hip roof as stacked, inset slabs with upswept eaves at each corner.
	for k in 6:
		var s=5.6-k*.85
		var y=floor_y+2.7+k*.26
		slab(Transform3D(Basis(),Vector3(c.x,y,c.z)),Vector3(s,.26,s),tiles,false)
	for cx_ in [-1,1]:
		for cz in [-1,1]:
			var corner=Basis(Vector3.UP,atan2(cx_,cz)).rotated(Vector3(cz,0,-cx_).normalized(),.35)
			slab(Transform3D(corner,Vector3(c.x+cx_*2.7,floor_y+2.85,c.z+cz*2.7)),Vector3(.5,.16,1.6),tiles,false)
	box(Vector3(c.x,floor_y+4.35,c.z),Vector3(1.6,.22,.4),'3d3b38')
	solid(Vector3(c.x,floor_y+3.4,c.z),Vector3(5.4,1.4,5.4))
	var lamp=OmniLight3D.new()
	lamp.position=Vector3(c.x,floor_y+2.1,c.z)
	lamp.light_color=Color('ffc684')
	lamp.light_energy=.35
	lamp.omni_range=5
	add_child(lamp)
	scenery('wooden_lantern_01',Vector3(c.x+1.2,floor_y,c.z+1.2),.46)

func riverbed():
	# Pebble bars and mid-stream rocks, then riffles and driftwood downstream.
	var stones=[]
	for i in 2600:
		var z=_build_randf_range(-32,95)
		var x=cx(z)+_build_randf_range(-1,1)*(hw(z)+5)
		var d=shore(x,z)
		if d>4.5 or d<-1.2: continue
		var y=height(x,z)
		stones.append(Transform3D(Basis(Vector3.UP,_build_randf()*TAU).scaled(Vector3(1.3,.55,1)*_build_randf_range(.06,.28)),Vector3(x,y-.02,z)))
	boulders(stones,Color('a19b8c'))
	var mid=[]
	for i in 60:
		var z=_build_randf_range(-28,90)
		if absf(z-24)<4 or (z>-18 and z<4): continue
		var x=cx(z)+_build_randf_range(-.8,.8)*hw(z)
		mid.append(Transform3D(Basis(Vector3.UP,_build_randf()*TAU).scaled(Vector3(1.4,.7,1.1)*_build_randf_range(.5,1.4)),Vector3(x,height(x,z)+.2,z)))
	boulders(mid,Color('857f74'))
	for z in [34.0,47.0,61.0,76.0]:
		if scanned:
			_riffle(z)
			continue
		var strip=QuadMesh.new()
		strip.size=Vector2(hw(z)*1.8,6)
		var o=draw_mesh(self,strip,Vector3(cx(z),.025,z),shaded('res://maps/Stream.gdshader',{'speed':.9,'foam':.55,'opacity':.55,'stretch':Vector2(4,2)}))
		o.rotation.x=-PI/2
		o.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for p in [Vector3(cx(40)+hw(40)+1.5,0,40),Vector3(cx(-24)-hw(-24)-1,0,-24),Vector3(cx(58)-hw(58)-.5,0,58)]:
		p.y=height(p.x,p.z)
		scenery('dead_tree_trunk',p,_build_randf_range(4,6),_build_randf()*TAU)
	for i in 26:
		var z=_build_randf_range(-30,80)
		var side=-1 if i%2 else 1
		var x=cx(z)+side*(hw(z)+_build_randf_range(.5,3))
		if Vector2(x-14.4,z+6.4).length()<4: continue
		var size=_build_randf_range(1.2,3.2)
		_bank_rocks.append(Vector3(x,size,z))
		scenery(['rock_moss_set_01','rock_moss_set_02','boulder_01','rock_07','rock_09'][i%5],Vector3(x,height(x,z)-.15,z),size,_build_randf()*TAU)

func _riffle(z:float):
	# Photoreal tier riffle: three narrow braided ribbons that follow the
	# channel's waterline instead of a rectangle laid across the banks; the
	# ends taper into the water body so no straight edge shows.
	for k in 3:
		_riffle_ribbon(z+(k-1)*1.5,-hw(z)*(.24-.22*k),.26+.07*k,2.3,z+k*2.7)

func _riffle_ribbon(z:float,off:float,wscale:float,half:float,salt:float):
	var rows=12
	var cols=6
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts=[]
	for j in rows+1:
		var fz=float(j)/rows
		var zz=z-half+fz*half*2.0
		var mid=cx(zz)+off+.35*sin(zz*1.1+salt)
		var limit=hw(zz)*1.1
		var l=mid
		while l>mid-limit and height(l-.16,zz)<-.06: l-=.16
		var r=mid
		while r<mid+limit and height(r+.16,zz)<-.06: r+=.16
		l+=.28*sin(zz*1.7+salt*1.3)
		r+=.28*sin(zz*1.9-salt*.7+.8)
		var taper=sin(clampf(fz,0.0,1.0)*PI)
		var c=(l+r)*.5
		var ww=maxf((r-l)*.5,0.15)*wscale*(.45+.55*pow(taper,.6))
		var row=[]
		for i in cols+1:
			var u=float(i)/cols
			var x=c+(u*2.0-1.0)*ww
			row.append([Vector3(x,.022,zz),Vector2(u,fz)])
		pts.append(row)
	for j in rows:
		for i in cols:
			var a=pts[j][i]
			var b=pts[j][i+1]
			var c=pts[j+1][i]
			var d=pts[j+1][i+1]
			for v in [a,b,d,a,d,c]:
				st.set_uv(v[1])
				st.add_vertex(v[0])
	st.generate_normals()
	var o=draw_mesh(self,st.commit(),Vector3.ZERO,shaded('res://maps/Stream.gdshader',{
		'speed':.95,'foam':.28,'opacity':.28,'stretch':Vector2(5.0,2.0),'body':.18,'fade_y':1.0}))
	o.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	o.extra_cull_margin=.5

## Photoreal tier waterside planting, banded by shore distance and depth as
## WeedsJS does: shallow-water sedge, waterline reeds, then bank grass and
## ferns on the slope. Each band clumps round noise colonies; the angler's
## rock, the bridge landing and the falls' foot stay clear.
func _undergrowth():
	var rng=RandomNumberGenerator.new()
	rng.seed=907311
	var wet=[]
	var edge_dark=[]
	var edge_gold=[]
	var bank=[]
	var bank_tall=[]
	var spots=[]
	for i in 2600:
		var z=rng.randf_range(-34,98)
		var side=-1.0 if i%2==0 else 1.0
		var off=rng.randf_range(-3.5,7.0)
		var x=cx(z)+side*(hw(z)+off)
		var rot=rng.randf()*TAU
		var sc=rng.randf_range(.75,1.25)
		var pick=rng.randf()
		var count=rng.randi_range(4,10)
		var tall=rng.randf_range(.8,1.55)
		var gh=rng.randf_range(.4,.85)
		var d=shore(x,z)
		if Vector2(x-14.4,z+6.4).length()<4.8: continue
		if absf(z-24)<3.4 and d<9.0: continue
		if z>FALL_Z+2.0 and z<FALL_Z+9.0 and absf(x-cx(FALL_Z))<hw(FALL_Z)+2.5: continue
		if d<-2.4 or d>14.0: continue
		var y=height(x,z)
		var colony=noise.get_noise_2d(x*.42+3.0,z*.42-11.0)+.35*noise.get_noise_2d(x*1.3-5.0,z*1.3+2.0)
		if d<-0.35:
			if colony<.14 or pick<.45: continue
			blade_clump(wet,x,y,z,rng,maxf(y,-.5),.36,.66,sc,.42,count)
		elif d<1.35:
			if colony<-.06: continue
			var target=edge_dark if pick<.55 else edge_gold
			blade_clump(target,x,y,z,rng,y-.04,tall*.8,tall,sc,.45,count+2)
		elif d<7.2:
			if colony<-.1 or pick<.45: continue
			var target2=bank if pick<.72 else bank_tall
			blade_clump(target2,x,y,z,rng,y-.03,gh*.8,gh,sc*.9,.5,count+3)
		elif spots.size()<80 and d<24.0 and colony>.1 and pick>.45:
			spots.append([x,y,z,rot,rng.randf_range(.55,1.35)])
	reeds(wet,'394b31','667650',.035)
	reeds(edge_dark,'425437','798357',.04,1.05)
	reeds(edge_gold,'58633a','8f8958',.04,1.1)
	reeds(bank,'4d6036','85895a',.034,1.2)
	reeds(bank_tall,'56643c','8d875c',.034,1.15)
	var plants=['fern_02','grass_medium_01','grass_medium_02','shrub_02','shrub_03','nettle_plant','weed_plant_02']
	for k in spots.size():
		var s=spots[k]
		scenery(plants[k%plants.size()],Vector3(s[0],s[1]-.08,s[2]),s[4],s[3],72.0)

func woods():
	var poses=[]
	var plants=['fern_02','grass_medium_01','grass_medium_02','shrub_02','shrub_03','nettle_plant','weed_plant_02']
	var local=RandomNumberGenerator.new()
	local.seed=811
	for i in 4200:
		var x=_build_randf_range(-99,99)
		var z=_build_randf_range(-99,99)
		var d=shore(x,z)
		if d<6.5 or Vector2(x-20,z-4).length()<7 or (absf(z-24)<3 and d<9): continue
		var y=height(x,z)
		var h=_build_randf_range(6,15)
		var tr=Transform3D(Basis(Vector3.UP,_build_randf()*TAU).scaled(Vector3.ONE*h),Vector3(x,y-.4,z))
		poses.append(tr)
		if scanned:
			var cell:=Vector2i(floori(x/2.0),floori(z/2.0))
			if not _crown_cells.has(cell): _crown_cells[cell]=[]
			_crown_cells[cell].append(Vector2(x,z))
		if Vector2(x-14,z+6).length()<34 and d<22: solid(Vector3(x,y+2,z),Vector3(.34,5,.34))
	crowns(poses,Vector3(.66,.80,.74))
	for i in 90:
		var z=local.randf_range(-30,70)
		var side=-1 if i%2 else 1
		var x=cx(z)+side*(hw(z)+local.randf_range(3.5,8))
		if Vector2(x-14.4,z+6.4).length()<3.5 or absf(z-24)<2.5: continue
		var pspan=local.randf_range(.6,1.5)
		var prot=local.randf()*TAU
		# Photoreal tier thins these near-bank plants: _undergrowth() adds
		# denser colonies and keeps the scene inside its instance budget.
		if scanned and i%3!=0: continue
		scenery(plants[i%plants.size()],Vector3(x,height(x,z)-.08,z),pspan,prot,55)
	var reeds=[]
	for i in 1600:
		var z=_build_randf_range(-25,95)
		var side=-1 if i%2 else 1
		var x=cx(z)+side*(hw(z)+_build_randf_range(-.4,1.6))
		if absf(z-24)<3 or Vector2(x-14.4,z+6.4).length()<3.5: continue
		var p=Vector3(x,height(x,z),z)
		var pose=Transform3D((Basis(Vector3.UP,_build_randf()*TAU)*Basis(Vector3.RIGHT,_build_randf()*.5)).scaled(Vector3.ONE*_build_randf_range(.4,1.1)),p+Vector3(0,.2,0))
		if scanned:
			# WeedsJS banding: reeds stand in bankside colonies, not one belt.
			var colony=noise.get_noise_2d(x*.28+13,z*.28-7)+.35*sin(z*.63+x*.41)
			if colony<-.05: continue
		reeds.append(pose)
	if scanned: reeds(reeds,'516239','888455',.035)
	else: reeds(reeds,'7f8a4a','bcb97c')
	if scanned:
		_undergrowth()
		# Real reed and sedge clumps along the stream below the falls, ferns
		# under the trees, mossy boulders at the water and deadwood, pines
		# and oaks on the banks (maps/photoreal/mist_valley.json).
		waterside_kit()

## The nature kit along the stream below the falls: a point a little way up
## or down the valley, on either bank, about the distance wanted from the
## water (the banks' ragged edge moves it a little either way).
func kit_spot(rng:RandomNumberGenerator,band:String,d_from:float,d_to:float)->Vector2:
	# From the line kit_clear keeps clear below the falls at the smallest
	# margin each band uses (1 m for cover, 1.5 m for deadwood). The wood
	# band's trees want 4 m, so a tree drawn in the first 2.5 m is refused
	# there and drawn again; starting at 4 m would take those 2.5 m from the
	# logs and stumps.
	var z:=rng.randf_range(FALL_Z+9.0+(1.5 if band=='wood' else 1.0),95.0)
	var side:=-1.0 if rng.randf()<.5 else 1.0
	return Vector2(cx(z)+side*(hw(z)+rng.randf_range(d_from,d_to)),z)
## Not on the angler's rock, the pavilion's terrace, by the footbridge or
## at the foot of the falls, and only on the ground that is built.
func kit_clear(x:float,z:float,margin:float)->bool:
	if absf(x)>GROUND_HALF-5.0-margin or absf(z)>GROUND_HALF-5.0-margin: return false
	if z<FALL_Z+9.0+margin: return false
	if absf(z-BRIDGE_Z)<3.4+margin and absf(x-cx(BRIDGE_Z))<hw(BRIDGE_Z)+6.0+margin: return false
	var at:=Vector2(x,z)
	return at.distance_to(ANGLER_ROCK)>4.8+margin and at.distance_to(TERRACE)>8.0+margin
func kit_rock_ok(at:Vector3,tall:float)->bool:
	for r in _bank_rocks:
		if Vector2(r.x-at.x,r.z-at.z).length()<r.y*.8+tall*.6+1.0: return false
	return true
func kit_tree_ok(at:Vector2)->bool:
	var cell:=Vector2i(floori(at.x/2.0),floori(at.y/2.0))
	for dx in range(-1,2):
		for dz in range(-1,2):
			for c in _crown_cells.get(cell+Vector2i(dx,dz),[]):
				if at.distance_to(c)<1.5: return false
	return true

func mist():
	if scanned:
		_photoreal_mist()
		return
	for i in 7:
		var z=-22+i*12
		var sheet=PlaneMesh.new()
		sheet.size=Vector2(46,24)
		draw_mesh(self,sheet,Vector3(cx(z),.5+i%3*.45,z),shaded('res://maps/Mist.gdshader',{'density':.38,'drift':Vector2(.03,.06)}))
	for i in 5:
		var z=-70+i*35
		var band=PlaneMesh.new()
		band.size=Vector2(150,40)
		draw_mesh(self,band,Vector3(cx(z),14+i%2*5,z),shaded('res://maps/Mist.gdshader',{'density':.42,'scale':.03,'drift':Vector2(.02,.01),'tint':Color('dfe5e3')}))
	# Morning light slanting through the east slope's trees.
	for i in 5:
		var shaft=QuadMesh.new()
		shaft.size=Vector2(6,22)
		var o=draw_mesh(self,shaft,Vector3(24+i*3,8,-30+i*9),shaded('res://maps/Shaft.gdshader',{'strength':.09}))
		o.rotation=Vector3(0,.9,.55)

## Photoreal tier: the same low river mist and slope banks as volumes that
## drift and take the morning sun, with no flat sheets or light cards. The
## light shafts now come from the sun through the scene's volumetric fog.
func _photoreal_mist():
	var volumes = load('res://maps/photoreal/MistVolumes.gd')
	for i in 7:
		var z=-22+i*12
		# A layer hovering about a metre over the water: mist down on the
		# surface whitens the transparent water next to the bank, a hard
		# line along the shore.
		volumes.add(self, Vector3(cx(z), 2.2, z), Vector3(maxf(hw(z)*2.0+6.0, 14.0), 2.6, 22),
			{'density': .14, 'scale': .07, 'drift': Vector3(.05, 0, .09), 'pool': .85, 'glow': .55, 'edge': .45})
	for i in 5:
		var z=-70+i*35
		volumes.add(self, Vector3(cx(z), 15+i%2*5, z), Vector3(150, 10, 40),
			{'density': .06, 'scale': .025, 'drift': Vector3(.03, 0, .015), 'tint': Color('dfe5e3'), 'pool': .3, 'edge': .45, 'glow': .6})

## Things that move on their own: leaves off the slopes, dust in the light,
## a pair of grey herons working the river and trout rising in the pools.
func life():
	for side in [-1.0,1.0]:
		drift('leaves',Vector3(cx(10)+side*(hw(10)+6),3.5,10),Vector3(9,1.5,26),60,{
			'color_a':Color('8c7a2a'),'color_b':Color('c49a3a'),'fall_height':9.0,'fall_speed':.45,'size':.055})
	drift('motes',Vector3(27,5,-14),Vector3(6,3.5,14),70,{'blink':0.0,'color':Color('fff2cf'),'size':.022,'wander':.7,'rise':.6,'strength':.55})
	flock(Vector3(cx(30),15,30),22,2,1.9,Color('b9bec2'),Color('3b3f45'),2.4)
	fish_rises(scan_rise_spots(80,2.5,-.45),9.0,.3,Color('6d7462'))
	# The falls roar from upstream; each riffle chatters as you pass it.
	emitter('res://maps/audio/waterfall.ogg',Vector3(cx(FALL_Z),2.5,FALL_Z+2),18,3.0,140)
	for z in [34.0,61.0]:
		emitter('res://maps/audio/riffle.ogg',Vector3(cx(z),.3,z),6,-4.0,45)
