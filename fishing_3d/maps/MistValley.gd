extends 'res://maps/MapBase.gd'
## 물안개 계곡: a Gangwon-style mountain stream. A waterfall drops into a wide
## green pool (소) where the angler stands on a flat rock; below it the stream
## runs through gravel bars, under a plank footbridge and over riffles.
## A pavilion (정자) sits on a terrace above the pool. Morning mist hangs low.
const FALL_Z:=-35.0
const LEDGE:=7.0
## Broken-water riffles drawn across the stream and heard from the bank.
const RIFFLES:=[34.0,47.0,61.0,76.0]
## Where a gyeonji spot may stand on a riffle: the lower end going downstream
## from its centre (m). Gyeonji.site_rule reads this through riffle_centres().
const RIFFLE_TAIL:=Vector2(.5,4.0)
## How white a riffle's crests break in the water's shader, 0 to 1.
const RIFFLE_WHITE:=.70
func riffle_centres()->Array:
	return RIFFLES
func riffle_tail()->Vector2:
	return RIFFLE_TAIL
## 견지 자리에 서려고 물에 들어갈 수 있는 깊이(m). 깊은 소(약 1.5~2.5 m)는
## 못 들어간다. 자리는 깊이 0.25~0.55 m에 있다(scripts/fishing/Gyeonji.gd).
const WADE:=.85
var pebbles=[]
## The big bank rocks riverbed() sets, as (x, size, z); the kit's boulders
## keep clear of them.
var _bank_rocks:=[]
## Solid rocks that stand in or by the water, as Vector3(x, z, radius). A
## 견지 자리(Gyeonji.site_rule) must be in open water with a clear way in from
## the bank, not inside or behind one of these.
var _site_blocks:=[]
var _site_blocks_ready:=false
## Photoreal tier: where woods() planted its solid trees, by 2 m cell, so
## the kit's real trees keep their trunks clear of them.
var _crown_cells:={}
## Half the width of the built ground (ground(200, 1.0)).
const GROUND_HALF:=100.0
## The angler's rock, the pavilion terrace and the footbridge's line.
const ANGLER_ROCK:=Vector2(14.4,-6.4)
const TERRACE:=Vector2(20,4)
const BRIDGE_Z:=24.0
## 길을 가르는 화강암 바위 등성이 둘(아래 소 z≈13, 둘째와 셋째 여울 사이 z≈42)과
## 멀리 보이는 외솔 바위. [x, z, 긴 쪽 반, 짧은 쪽 반, 돌림(도), 높이, 종류].
## 높이는 둑 바위면 땅에서, 물 바위면 수면에서 잰 꼭대기. 얹힌 바위(ON_TOP)는
## 아래 바위 위에 놓이며 그 꼭대기가 땅에서 그 높이다.
const ON_BANK:=0
const IN_WATER:=1
const ON_TOP:=2
const LEDGES:=[
	# 등성이 A: 산비탈에서 물가까지.
	[20.4,12.3,3.0,1.15,2.0,3.0,ON_BANK],[15.6,12.8,2.9,1.45,-6.0,2.1,ON_BANK],[12.3,12.8,1.2,.95,-18.0,1.7,ON_BANK],
	# 물속 끝: 크기가 다른 바위를 어긋나게 두어 사이로 물이 흐른다. 낮아 던지기는 넘어간다.
	[10.2,12.2,.95,.85,25.0,1.1,IN_WATER],[8.6,13.5,.75,.65,-30.0,1.0,IN_WATER],[7.0,12.5,.7,.6,10.0,.85,IN_WATER],[5.7,13.6,.45,.4,50.0,.55,IN_WATER],
	[19.3,12.2,1.3,.9,24.0,3.8,ON_TOP],[16.5,13.0,.85,.7,-35.0,2.8,ON_TOP],
	# A의 동쪽 토막. 위 토막과 2.5 m 어긋나 그 사이가 바위틈길이다.
	[23.8,17.0,2.1,1.25,-7.0,2.8,ON_BANK],[23.1,17.1,.95,.8,30.0,3.6,ON_TOP],
	# 등성이 B 동쪽. 산비탈의 두 토막은 어긋나 사이로 동쪽 둑길이 지난다.
	[27.2,38.7,2.8,1.2,3.0,2.2,ON_BANK],[21.4,43.5,3.5,1.45,-7.0,2.6,ON_BANK],[15.3,42.3,3.1,1.2,6.0,3.1,ON_BANK],[11.4,42.0,1.8,1.25,-12.0,2.0,ON_BANK],
	[9.0,41.4,1.0,.9,35.0,1.2,IN_WATER],[7.6,43.0,.8,.7,-20.0,.95,IN_WATER],[6.1,41.7,.65,.6,15.0,.85,IN_WATER],[4.5,42.7,.45,.4,-45.0,.55,IN_WATER],
	[16.0,42.4,1.3,.95,-18.0,4.0,ON_TOP],[26.6,38.7,1.0,.9,40.0,3.4,ON_TOP],
	# 등성이 B 서쪽.
	[-4.4,42.1,2.5,1.2,-5.0,2.6,ON_BANK],[-8.5,42.7,2.3,1.5,9.0,2.5,ON_BANK],[-5.3,42.2,1.05,.8,22.0,3.4,ON_TOP],
	# 외솔 바위.
	[-2.0,74.0,2.6,2.3,0.0,3.0,ON_BANK],[-2.2,73.8,1.6,1.4,25.0,4.2,ON_TOP],
]
## 바위의 둥근 정도(초타원 지수).
const ROUNDED:=3.2
## 지나다니는 틈: 바위틈, 산비탈길, 아래 등성이의 동쪽 산비탈 틈과 그 출구, 물가 틈, 서쪽 산비탈 틈. 나무와 돌을 두지 않는다.
const GAPS:=[Rect2(21.0,10.0,4.5,9.0),Rect2(26.0,13.5,3.5,7.0),Rect2(22.5,39.0,4.5,3.5),Rect2(20.5,45.0,7.0,4.0),Rect2(-3.0,39.5,4.0,5.5),Rect2(-19.0,40.0,8.0,5.0)]
## 바위틈길로 이어지게 다진 길이 동쪽으로 꺾이는 양: [z, m].
const BEND:=[[7.0,0.0],[10.5,6.8],[12.5,7.2],[14.7,5.5],[17.5,4.4],[22.5,0.0]]
## 외솔은 이 거리까지 가까운 모델로 그린다(m).
const LANDMARK_NEAR:=130.0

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
	if dress!=null: return dress.colour(x,z)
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
	# Under the footbridge, into the falls, and on the ledges' stones.
	return (absf(target.z-24)<1.8 and absf(target.x-cx(24))<hw(24)+2) or target.z<FALL_Z+3.5 or under_ledge(target.x,target.z,.05)
func ambience()->Dictionary:
	# The lake-lapping bed becomes the river's own babble here.
	return {'birds':-21.0,'wind':-23.0,'shore':-9.0,'shore_stream':'res://maps/audio/riffle.ogg'}

func build():
	# Photoreal tier: the footbridge and pavilion already take their wood
	# scans from the place's look.paint; binding the place lets the shared
	# props use its paint keys and the prop scans for their flat metal too.
	Props.bind_place(self)
	_seed_construction(70421)
	# The angler steps into the riffle's shallows (견지낚시), never the deep pool.
	wade=WADE
	# Morning air drains down the valley; gusts roll through every few seconds.
	set_wind(Vector2(.25,1.0),.5)
	terrain()
	falls()
	spawn_rock()
	footbridge()
	pavilion()
	riverbed()
	ledges()
	if dress!=null: preload('res://maps/photoreal/mist/MistGraniteLandform.gd').prepare(self)
	woods()
	if dress!=null: preload('res://maps/photoreal/mist/MistPlantSeat.gd').finish(self)
	if dress!=null: preload('res://maps/photoreal/mist/MistGraniteLandform.gd').build(self)
	if dress!=null: preload('res://maps/photoreal/mist/MistLedgeRoots.gd').build(self)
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
		air['sun_color']=Color('ffe3bb')
		air['sun_energy']=1.05
	weather(air)
	if dress!=null:
		_shadow_atlas=4096
		_view_msaa=Viewport.MSAA_2X
		skies.env.ssr_enabled=false
		# Still water throws the low sun back as a lamp; the mist takes most of it.
		sun.light_specular=.15
		var m:ShaderMaterial=water.material_override
		m.set_shader_parameter('lake',1.0)
		m.set_shader_parameter('refraction',.018)
		# Clear mountain water over brown stone: green only where it is deep.
		m.set_shader_parameter('absorb',Vector3(.25,.175,.31))
		_run_water(m)
	mist()
	life()
	_collect_site_blocks()
	Props.release()

## The valley's ground. Photoreal tier: lichen-grey granite, a leafy forest
## floor and real river pebbles on the bars and the bed.
func terrain():
	noise.seed=5521
	noise.frequency=.05
	stone_scan='mossy_rock'
	if scanned and dress==null: dress=preload('res://maps/photoreal/MistWaterPlates.gd').Dress.new(self)
	if dress!=null and dress.lay(200,'forest_leaves_03','dry_river_pebbles',.36,.62,Vector2(.07,.055)): return
	if scan_ground(200,1.0,'forest_leaves_02','dry_river_pebbles',.3,.32)==null:
		ground(200,1.0,preload('res://nature/forest_floorDiffuse.webp'),preload('res://nature/forest_floornor_gl.webp'))

## The rock the stream comes over and the water on it: a bedded face across the
## valley's head, and one stream that fills its notch, leaves the lip and lands in
## froth and spray (MistFallsFlow).
func _cascade()->void:
	var x:=cx(FALL_Z);var w:=5.4
	var Massif:=preload("res://maps/photoreal/mist/MistFallsMassif.gd")
	var skin:Material=preload("res://maps/photoreal/BankFace.gd")._finish("rock")
	var cliff:Dictionary=Massif.build(self,x,FALL_Z,skin)
	var face:MeshInstance3D=cliff.face
	var legs:MeshInstance3D=cliff.mesh
	# Upper reach only: its last 5 m now narrow into the measured granite cleft.
	var upper:=PlaneMesh.new()
	upper.size=Vector2(w,55)
	var stream=shaded('res://maps/Stream.gdshader',{'speed':.35,'foam':.15,'opacity':.96,'stretch':Vector2(10,14),'water_color':Color('1f322c')})
	draw_mesh(self,upper,Vector3(x,LEDGE-.17,FALL_Z-34.8),stream).cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The impact rides over _breaks()' existing broad white water; don't stack
	# the former six alpha foam plates or the self-lit plunge fog on it.
	var Flow:=preload("res://maps/photoreal/mist/MistFallsFlow.gd")
	var wet:Dictionary=Flow.add(self,cliff.grid,x,FALL_Z,LEDGE,face,legs)
	# Only the part actually struck picks up the shelf kick. UV/UV2 and R2 shaders are untouched.
	preload("res://maps/photoreal/mist/MistFallsHalfShelf.gd").apply(wet.main,wet.main_route,face.mesh,legs.mesh,FALL_Z,wet,cliff.grid,self)
	preload("res://maps/photoreal/mist/MistFallsCollision.gd").attach(self,face.mesh,legs.mesh,cliff.face_grid.x,cliff.face_grid.y,Massif.FRONT_N,Massif.RIM_N)
	preload("res://maps/photoreal/mist/MistFallsCover.gd").add(self,x,FALL_Z,face,wet)

func falls():
	if dress!=null:
		_cascade()
		return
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
			{'density': .22, 'scale': .35, 'drift': Vector3(.03, .45, .05), 'tint': Color('eef4f2'), 'pool': .55, 'edge': .55, 'glow': .8}, true)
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
	if dress!=null:
		var Timber:=load('res://maps/photoreal/Timber.gd')
		var worn:Material=Fidelity.wet_scan_material('mossy_rock',.42,Color('c9c0cc'),0.0,.22)
		if worn==null: worn=stone(Color('c2beb2'))
		draw_mesh(self,Timber.outcrop(Vector3(5.4,1.5,4.7),5,.80),Vector3(14.3,-.90,-6.4),worn)
		draw_mesh(self,Timber.outcrop(Vector3(3.0,1.2,3.2),11,.74),Vector3(12.3,-.82,-5.0),worn)
		solid_at(Transform3D(Basis(Vector3.UP,.3),Vector3(14.4,.28,-6.4)),Vector3(4.2,.64,3.6))
		solid_at(Transform3D(Basis(Vector3.UP,-.2),Vector3(12.5,.18,-5.3)),Vector3(2.4,.4,2.6))
		prop('tackle_box',Vector3(15.3,.6,-7.4),.4)
		scenery('fishermans_hat',Vector3(15.4,.6,-7.0),.31,1.2)
		return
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
	if dress!=null: _log_bridge(x0,x1,deck_y)
	for i in (0 if dress!=null else int(span/.26)):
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
		var ramp:=Transform3D(b,(bank_top+bridge_top)*.5-up*.05)
		if dress!=null: solid_at(ramp,Vector3(run.length()+.30,.10,1.6))
		else: slab(ramp,Vector3(run.length()+.30,.10,1.6),plank)
	for side in ([-1,1] if dress!=null else []):
		solid(Vector3(mid,deck_y+.55,z+side*.82),Vector3(span,1.1,.08))
	if dress!=null: return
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

## The footbridge the village keeps up: three logs across on trestles of peeled
## poles, split planks nailed over them, and a pole rail on each side.
func _log_bridge(x0:float,x1:float,deck_y:float)->void:
	var Timber:=load('res://maps/photoreal/Timber.gd')
	var made:Array=keep('log_bridge',_bridge_shapes.bind(x0,x1,deck_y))
	Timber.stand(self,made[0],Timber.finish('rough_wood',.6,Color('9a8d7c'),.95))
	Timber.stand(self,made[1],Timber.finish('weathered_planks',.5,Color('b5aca0'),.95))

## The poles and the boards, cut and joined: the same every time.
func _bridge_shapes(x0:float,x1:float,deck_y:float)->Array:
	var Timber:=load('res://maps/photoreal/Timber.gd')
	var rng:=RandomNumberGenerator.new()
	rng.seed=2404
	var z:=BRIDGE_Z
	var poles:SurfaceTool=Timber.Mesher.surface()
	var boards:SurfaceTool=Timber.Mesher.surface()
	for off:float in [-.58,0.0,.58]:
		Timber.pole(poles,PackedVector3Array([Vector3(x0-.4,deck_y-.17,z+off),Vector3((x0+x1)*.5,deck_y-.19,z+off),Vector3(x1+.4,deck_y-.17,z+off)]),.13,.105,int(off*10.0)+31)
	var spans:=int((x1-x0)/2.4)+1
	for k in spans+1:
		var px:=lerpf(x0+.1,x1-.1,k/float(spans))
		Timber.pole(poles,PackedVector3Array([Vector3(px,deck_y-.32,z-.95),Vector3(px,deck_y-.31,z+.95)]),.085,.075,k+50)
		for side:float in [-1.0,1.0]:
			# Splayed legs into the bed, and the rail's stile above.
			var bed:=float(height(px,z+side*1.05))-.4
			Timber.pole(poles,PackedVector3Array([Vector3(px+rng.randfn(0.0,.03),bed,z+side*1.06),Vector3(px,deck_y-.26,z+side*.70)]),.10,.08,k*3+70+int(side))
			Timber.pole(poles,PackedVector3Array([Vector3(px+.09,deck_y-.34,z+side*.80),Vector3(px+.09+rng.randfn(0.0,.015),deck_y+1.02+rng.randf_range(-.02,.05),z+side*.84)]),.052,.042,k*5+90+int(side))
	for side:float in [-1.0,1.0]:
		var line:=PackedVector3Array()
		var low:=PackedVector3Array()
		for k in spans+1:
			var px:=lerpf(x0-.1,x1+.2,k/float(spans))
			line.append(Vector3(px,deck_y+.96+rng.randf_range(-.02,.02),z+side*.80))
			low.append(Vector3(px,deck_y+.52+rng.randf_range(-.025,.025),z+side*.80))
		Timber.pole(poles,line,.045,.040,int(side)+7)
		Timber.pole(poles,low,.036,.032,int(side)+17)
	var ends:=[[x0,x1,deck_y,deck_y]]
	for side in [-1,1]:
		var gx:float=x0-2.6 if side<0 else x1+2.6
		var gy:float=drawn_height(gx,z)
		ends.append([gx,x0,gy,deck_y] if side<0 else [x1,gx,deck_y,gy])
	for row:Array in ends:
		var tilt:=atan2(row[3]-row[2],row[1]-row[0])
		var long:=Vector2(row[1]-row[0],row[3]-row[2]).length()
		var at:=0.0
		while at<long-.05:
			var wide:=rng.randf_range(.15,.25)
			var px:=Vector3(row[0],row[2],z)+Vector3(cos(tilt),sin(tilt),0)*(at+wide*.5)
			var b:=Basis(Vector3.BACK,tilt+rng.randfn(0.0,.012))*Basis(Vector3.UP,rng.randfn(0.0,.014))
			Timber.piece(boards,Transform3D(b,px+Vector3(0,.012+rng.randf_range(-.006,.006),rng.randfn(0.0,.025))),Vector3(wide-.014,.055,1.62+rng.randf_range(-.06,.08)),.010)
			at+=wide
		if row!=ends[0]:
			for off:float in [-.5,.5]:
				Timber.pole(poles,PackedVector3Array([Vector3(row[0],row[2]-.12,z+off),Vector3(row[1],row[3]-.12,z+off)]),.09,.085,int(off*4.0)+int(row[0])+200)
	return [Timber.done(poles),Timber.done(boards)]

func pavilion():
	# 정자: granite plinth, eight red-brown posts and a tiled hip roof.
	var c=Vector3(20,1.6,4)
	var granite=stone(Color('b2ada2'))
	if dress!=null:
		preload('res://maps/photoreal/MistPavilionStone.gd').build(self,c,Fidelity.scan_material('seaside_rock',.55,Color.WHITE))
		solid_at(Transform3D(Basis(),c+Vector3(0,.35,0)),Vector3(5,.7,5))
		for i in 3: solid(Vector3(c.x-2.6-i*.34,c.y+.58-i*.23,c.z),Vector3(.36,.24,1.8))
	for i in (0 if dress!=null else 1): slab(Transform3D(Basis(),c+Vector3(0,.35,0)),Vector3(5,.7,5),granite)
	for i in (0 if dress!=null else 3): slab(Transform3D(Basis(),Vector3(c.x-2.6-i*.34,c.y+.58-i*.23,c.z)),Vector3(.36,.24,1.8),granite)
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
	if dress!=null:
		load('res://maps/photoreal/Timber.gd').pavilion(self,c,floor_y,1.8,3.05)
		for px in [-1.8,1.8]:
			for pz in [-1.8,1.8]: solid(Vector3(c.x+px,floor_y+1.25,c.z+pz),Vector3(.28,2.5,.28))
		solid(Vector3(c.x,floor_y+3.4,c.z),Vector3(5.4,1.4,5.4))
	else: _plain_pavilion(c,floor_y)
	var lamp=OmniLight3D.new()
	lamp.position=Vector3(c.x,floor_y+2.1,c.z)
	lamp.light_color=Color('ffc684')
	lamp.light_energy=.35
	lamp.omni_range=5
	add_child(lamp)
	scenery('wooden_lantern_01',Vector3(c.x+1.2,floor_y,c.z+1.2),.46)

## The same without the scans, for the headless trials.
func _plain_pavilion(c:Vector3,floor_y:float)->void:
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

func riverbed():
	# Pebble bars and mid-stream rocks, then riffles and driftwood downstream.
	if dress!=null: return # The water's own shader breaks white (_breaks).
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
	for z:float in RIFFLES:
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
	var o=draw_mesh(self,st.commit(),Vector3.ZERO,shaded('res://maps/photoreal/RiffleFoam.gdshader',{'cover':.40,'speed':1.0,'opacity':.75}))
	o.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	o.extra_cull_margin=.5

## Moist ravine: short sedge at the lip, taller colonies mostly on the
## west bank below the cascade, ferns behind. Keep sightline from the angler's
## rock up the valley and the dry bridge/terrace approach explicitly open.
func _undergrowth():
	var wetland=load('res://maps/photoreal/Wetland.gd')
	if wetland==null: return
	var rng:=RandomNumberGenerator.new()
	rng.seed=907311
	var low:=[]
	var tall:=[]
	var ferns:=[]
	var occupied:=[]
	for colony in 12:
		var centre_z:float=[-20.0,-15.0,-8.0,0.0,5.0,12.0,16.0,33.0,39.0,44.0,53.0,65.0][colony]
		var side:=-1.0 if colony%3!=2 else 1.0
		for i in 13:
			var z:=centre_z+rng.randf_range(-2.6,2.6)
			var d:=rng.randf_range(.35,1.65) if i<8 else rng.randf_range(2.8,5.8)
			var x:=cx(z)+side*(hw(z)+d)
			var yaw:=rng.randf()*TAU
			var sc:=rng.randf_range(.56,.96)
			var at:=Vector2(x,z)
			var edge:=float(shore(x,z))
			if edge<.18 or edge>6.4 or not kit_clear(x,z,1.2): continue
			# On the player's side keep the reach to the rock and the broad
			# bankside walk clear, including the fern's full spread.
			if side>0.0 and z>-13.0 and z<9.0: continue
			var root:=drawn_height(x,z)
			var lip:=minf(minf(drawn_height(x-.24,z),drawn_height(x+.24,z)),minf(drawn_height(x,z-.24),drawn_height(x,z+.24)))
			if root<.04 or root-lip>.20: continue
			var clear:=true
			for other:Vector2 in occupied:
				if other.distance_squared_to(at)<.78*.78:
					clear=false
					break
			if not clear: continue
			occupied.append(at)
			var origin:=Vector3(x,root-.045,z)
			var pose:=Transform3D(Basis(Vector3.UP,yaw).scaled(Vector3.ONE*sc),origin)
			if i>=8:
				if ferns.size()<20: ferns.append([origin,yaw,sc])
			elif side<0.0 and i%4==0:
				tall.append(pose.scaled_local(Vector3(.82,.94,.82)))
			else:
				low.append(pose.scaled_local(Vector3(.91,.74,.91)))
	wetland.batch_cover(self,'tussock',low,70.0)
	wetland.batch_cover(self,'reeds',tall,82.0)
	for f in ferns:
		scenery('fern_02',f[0],f[2],f[1],64.0)

## The wood on the valley's sides: pines and firs on the ridges, oaks, maples
## and ash by the water, each with its solid trunk where one can walk to it.
func _tree_spots()->Array:
	var local:=RandomNumberGenerator.new()
	local.seed=70421
	var groups:=[[],[],[],[]]
	for i in 3900:
		var x:=local.randf_range(-97.0,97.0)
		var z:=local.randf_range(-97.0,97.0)
		var h:=local.randf_range(6.0,14.0)
		var turn:=local.randf()*TAU
		var pick:=local.randf()
		var d:float=shore(x,z)
		if d<3.4 or not kit_clear(x,z,1.2) and d<16.0: continue
		if z<FALL_Z+9.0 and d<5.0: continue
		if d<9.0 and trail(x,z,d)<2.2: continue
		if Vector2(x-8.5,z+22.5).length()<3.4: continue # Room to stand before the falls.
		if on_boulder(x,z): continue # A stem on a stone stood in the air.
		if under_ledge(x,z,1.4) or in_gap(x,z): continue
		# Open under the falls' spray and round the glades, close above.
		if noise.get_noise_2d(x*.9+80.0,z*.9)<lerpf(.05,-.62,smoothstep(7.0,16.0,d)): continue
		var up:=smoothstep(14.0,34.0,d)
		var kind:=1 if pick<lerpf(.52,.34,up) else (3 if pick<lerpf(.74,.46,up) else (0 if pick<.80 else 2))
		# On a slope the downhill side of the foot has farther to reach.
		var at:=Vector3(x,height(x,z)-.35,z)
		groups[kind].append(Transform3D(Basis(Vector3.UP,turn).scaled(Vector3.ONE*h),at))
		if d<24.0 and absf(z)<80.0: solid(at+Vector3.UP*2.0,Vector3(.34,5,.34))
	return groups

func woods():
	if dress!=null:
		dress.wood(_tree_spots())
		_landmark_pine()
		waterside_kit()
		var Plates:=preload('res://maps/photoreal/MistWaterPlates.gd')
		var plate_before:Dictionary=Plates.snapshot(self)
		dress.cover()
		_slopes()
		var granite:Material=Fidelity.wet_scan_material('seaside_rock',.52,Color.WHITE,0.,.22)
		if granite is ShaderMaterial: granite.set_shader_parameter('canopy',.8)
		Plates.replace(self,plate_before,granite,dress.plate_sources)
		dress.turn(0.0)
		return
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
	if not scanned: reeds(reeds,'7f8a4a','bcb97c')
	if scanned:
		_undergrowth()
		# Real reed and sedge clumps along the stream below the falls, ferns
		# under the trees, mossy boulders at the water and deadwood, pines
		# and oaks on the banks (maps/photoreal/mist_valley.json).
		waterside_kit()

## Early summer has closed over the slopes: ferns, brambles and saplings in
## beds of three to seven, thick under the wood and thin on the steepest ground.
func _slopes()->void:
	var Seat:=preload('res://maps/photoreal/mist/MistPlantSeat.gd')
	var Cover:=preload('res://maps/photoreal/ScanCover.gd')
	var beds:Dictionary=Seat.slope_layouts(self,_slope_beds)
	Cover.spread(self,'fern',beds.fern,13.0,72.0)
	Cover.spread(self,'shrub',beds.shrub,14.0,110.0,true)
	Cover.spread(self,'grass',beds.grass,11.0,48.0)
	Cover.spread(self,'herb',beds.herb,11.0,44.0)

func _slope_beds()->Dictionary:
	var local:=RandomNumberGenerator.new()
	local.seed=71993
	var beds:={'fern':[],'shrub':[],'grass':[],'herb':[]}
	for i in 7500:
		var x:=local.randf_range(-92.0,92.0)
		var z:=local.randf_range(-92.0,92.0)
		var d:float=shore(x,z)
		if d<3.2 or d>62.0 or trail(x,z,d)<1.9 or not kit_clear(x,z,1.0) or on_boulder(x,z): continue
		if Vector2(x-14.3,z+6.4).length()<4.0: continue
		var pick:=local.randf()
		var own:=noise.get_noise_2d(x*1.6+210.0,z*1.6)
		var id:='fern' if own+pick*.7<.30 else ('shrub' if pick>.46 else ('herb' if pick>.24 else 'grass'))
		if d>30.0 and id!='shrub': id='shrub' if pick<.6 else 'fern'
		if i>=4000 and (d>30.0 or id=='shrub'): id='fern' if d>14.0 else 'grass'
		if i>=4000 and d>44.0: continue
		for k in local.randi_range(3,7 if id!='shrub' else 4):
			var at:=Vector2(x,z)+Vector2(local.randfn(0.0,.75),local.randfn(0.0,.75))
			if shore(at.x,at.y)<2.6 or trail(at.x,at.y,d)<1.4 or on_boulder(at.x,at.y): continue
			var size:=local.randf_range(.5,1.6)*float({'fern':1.15,'shrub':.95,'grass':.8,'herb':.9}[id])
			beds[id].append(Transform3D(Basis(Vector3.UP,local.randf()*TAU).scaled(Vector3(size*local.randf_range(.9,1.2),size,size*local.randf_range(.9,1.2))),Vector3(at.x,float(drawn_height(at.x,at.y))-.05,at.y)))
	# Low green over what would be bare earth beside the way and round the terrace.
	for i in 14000:
		var x:=local.randf_range(-40.0,46.0)
		var z:=local.randf_range(-46.0,62.0)
		if i>=5200:
			# Closest where one stands and looks.
			var off:=Vector2.from_angle(local.randf()*TAU)*15.0*sqrt(local.randf())
			x=ANGLER_ROCK.x+off.x
			z=ANGLER_ROCK.y-4.0+off.y
		var d:float=shore(x,z)
		if d<1.7 or d>24.0 or trail(x,z,d)<.32+.25*noise.get_noise_2d(x*4.0,z*4.0) or open_gravel(x,z)>.45 or yard(x,z)<.35 or on_boulder(x,z): continue
		if Vector2(x-14.3,z+6.4).length()<2.4 or absf(z-BRIDGE_Z)<1.1 and d<4.0: continue
		# In drifts, with earth and stones left between, and what grows by the
		# water not what grows under the trees.
		var drift:=noise.get_noise_2d(x*2.7+31.0,z*2.7-12.0)
		if drift<-.10+.30*local.randf(): continue
		var pick:=local.randf()
		var id:='grass' if pick<.52 else ('herb' if pick<.74 else ('fern' if drift>.16 or d>7.0 else 'grass'))
		if d>5.0 and pick>.93: id='shrub'
		var size:=local.randf_range(.45,1.1)
		beds[id].append(Transform3D(Basis(Vector3.UP,local.randf()*TAU).scaled(Vector3.ONE*size),Vector3(x,float(drawn_height(x,z))-.04,z)))
	for id:String in beds: beds[id]=clear_of_ledges(beds[id],.45 if id=='shrub' else 0.0)
	return beds

# --- Ledges ---------------------------------------------------------------------

## Whether a point lies under one of the ledges' stones, `pad` metres wider.
func under_ledge(x:float,z:float,pad:=0.0)->bool:
	for r:Array in LEDGES:
		var off:=Vector2(x-r[0],z-r[1])
		var reach:float=r[2]+r[3]+pad
		if off.length_squared()>reach*reach: continue
		var q:=off.rotated(deg_to_rad(r[4]))
		if pow(absf(q.x)/(r[2]+pad),ROUNDED)+pow(absf(q.y)/(r[3]+pad),ROUNDED)<1.0: return true
	return false
## Whether a point is in one of the ways through.
func in_gap(x:float,z:float)->bool:
	for g:Rect2 in GAPS:
		if g.has_point(Vector2(x,z)): return true
	return false
## Set once ledges() has laid them: a trial that stops at the ground has none.
var _ledged:=false
## The poses that neither stand in a ledge nor, if they would stop the walker
## (hard), in a way through. Filtering after the draws keeps every random
## stream as it was.
func clear_of_ledges(poses:Array,hard:float)->Array:
	if not _ledged: return poses
	return poses.filter(func(t:Transform3D)->bool:
		return not under_ledge(t.origin.x,t.origin.z,.2) and not (hard>0.0 and in_gap(t.origin.x,t.origin.z)))

## [centre's height, half height above it, half height below it, slope along].
func _ledge_frame(r:Array)->Array:
	var at:=Vector2(r[0],r[1])
	var turn:=deg_to_rad(r[4])
	var low:=INF
	for u:float in [-.8,0.0,.8]:
		for v:float in [-.8,0.0,.8]:
			var p:=at+Vector2(u*r[2],v*r[3]).rotated(-turn)
			low=minf(low,drawn_height(p.x,p.y))
	if r[6]==IN_WATER:
		var centre:float=r[5]*.25
		return [centre,r[5]-centre,centre-(low-.4),0.0]
	# Its top follows the slope along it, and clears the higher side across it.
	var e:float=r[2]*.7
	var a:=at+Vector2(e,0).rotated(-turn)
	var b:=at-Vector2(e,0).rotated(-turn)
	var slope:=clampf((drawn_height(a.x,a.y)-drawn_height(b.x,b.y))/(2.0*e),-.8,.8)
	var ground:=drawn_height(at.x,at.y)
	for u:float in [-.6,0.0,.6]:
		for v:float in [-1.0,0.0,1.0]:
			var p:=at+Vector2(u*r[2],v*(r[3]+.3)).rotated(-turn)
			ground=maxf(ground,drawn_height(p.x,p.y)-slope*u*r[2])
	if r[6]==ON_TOP:
		var half:=minf(1.0,r[3])
		return [ground+r[5]-half,half,half,slope*.5]
	var mid:float=ground+r[5]*.25
	return [mid,r[5]*.75,mid-(low-.5),slope]

## One stone: a block the weather has rounded, split by the sheets granite
## peels off in. [mesh arrays, pose, collision points].
func _ledge_shape(k:int)->Array:
	var r:Array=LEDGES[k]
	var frame:=_ledge_frame(r)
	var rng:=RandomNumberGenerator.new()
	rng.seed=81000+k*131
	var lumps:=FastNoiseLite.new()
	lumps.seed=4100+k
	lumps.frequency=.9
	lumps.fractal_octaves=3
	var hx:float=r[2]
	var hz:float=r[3]
	var round_:=clampi(int((hx+hz)*13.0),24,60)
	var rings:=clampi(int((frame[1]+frame[2])*13.0),20,56)
	var sheet:=rng.randf_range(.65,.9)
	var phase:=rng.randf()*sheet
	var dip:=rng.randf_range(-.14,.14)
	var cut:float=.03 if r[6]==IN_WATER else rng.randf_range(.07,.11)
	var verts:=PackedVector3Array()
	var uvs:=PackedVector2Array()
	var hull:=PackedVector3Array()
	for j in rings+1:
		var t:=sin(PI*(j/float(rings)-.5))
		var side:=pow(maxf(1.0-pow(absf(t),ROUNDED),0.0),1.0/ROUNDED)
		var high:float=frame[1] if t>=0.0 else frame[2]
		for i in round_:
			var a:=TAU*i/round_
			var f:=pow(pow(absf(cos(a)),ROUNDED)+pow(absf(sin(a)),ROUNDED),-1.0/ROUNDED)
			var way:=Vector3(cos(a)*side,t,sin(a)*side)
			var swell:=1.0+.14*lumps.get_noise_3dv(way*1.4)+.05*lumps.get_noise_3dv(way*4.3)
			var flat:=Vector2(hx*side*f*cos(a),hz*side*f*sin(a))*swell
			var y:float=t*high*(1.0+.5*(swell-1.0) if t>0.0 else 1.0)+frame[3]*flat.x
			var from:=absf(fposmod(frame[0]+y-(dip+frame[3]*.6)*flat.x+phase,sheet)-sheet*.5)
			var groove:=cut*exp(-pow(from/.09,2.0))*(1.0-smoothstep(.75,.95,absf(t)))
			flat-=flat.limit_length(groove)
			var p:=Vector3(flat.x,y,flat.y)
			verts.append(p)
			uvs.append(Vector2(i/float(round_),j/float(rings)))
			if i%2==0 and (j%2==0 or j==rings): hull.append(p)
	var index:=PackedInt32Array()
	for j in rings:
		for i in round_:
			var a:=j*round_+i
			var b:=j*round_+(i+1)%round_
			var c:=a+round_
			var d:=b+round_
			if j>0: index.append_array([a,b,c])
			if j<rings-1: index.append_array([b,d,c])
	# Godot's front faces: (c - a) x (b - a) points outward.
	var probe:int=(index.size()/6)*3
	var p0:=verts[index[probe]]
	if (verts[index[probe+2]]-p0).cross(verts[index[probe+1]]-p0).dot(Vector3(p0.x,0,p0.z))<0.0:
		for n in range(0,index.size(),3):
			var swap:=index[n+1]
			index[n+1]=index[n+2]
			index[n+2]=swap
	var normals:=PackedVector3Array()
	normals.resize(verts.size())
	for n in range(0,index.size(),3):
		var a:=verts[index[n]]
		var face:=(verts[index[n+2]]-a).cross(verts[index[n+1]]-a)
		for c in 3: normals[index[n+c]]+=face
	for n in normals.size(): normals[n]=normals[n].normalized()
	var arrays:=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=verts
	arrays[Mesh.ARRAY_NORMAL]=normals
	arrays[Mesh.ARRAY_TEX_UV]=uvs
	arrays[Mesh.ARRAY_INDEX]=index
	return [arrays,Transform3D(Basis(Vector3.UP,deg_to_rad(r[4])),Vector3(r[0],frame[0],r[1])),hull]

func _ledge_shapes()->Array:
	return range(LEDGES.size()).map(_ledge_shape)

## The granite ledges that bend the walk: the same pale stone as the rocks by
## the waterfall, their feet in fallen stones, soil and grass.
func ledges()->void:
	var skin:Material
	if dress!=null: skin=preload('res://maps/photoreal/mist/MistGraniteLandform.gd')._material(self)
	if skin==null: skin=stone(Color('c2beb2'))
	else: (skin as ShaderMaterial).set_shader_parameter('joint_ink',.3)
	var made:Array=keep('ledge_rocks',_ledge_shapes)
	for row:Array in made:
		var mesh:=ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,row[0])
		var node:=draw_mesh(self,mesh,Vector3.ZERO,skin) as MeshInstance3D
		node.transform=row[1]
		node.visibility_range_end=190.0
		var body:=StaticBody3D.new()
		var shape:=CollisionShape3D.new()
		var convex:=ConvexPolygonShape3D.new()
		convex.points=row[2]
		shape.shape=convex
		body.add_child(shape)
		body.transform=row[1]
		add_child(body)
	_ledge_rubble(skin)
	_ledged=true
	if dress==null: return
	if _soil!=null:
		for r:Array in LEDGES:
			if r[6]==ON_BANK: _soil.foot(Vector2(r[0],r[1]),Vector2(r[2]*.75,r[3]*.7),deg_to_rad(r[4]),.3,.8,.9,.9)
	_ledge_green()

## Fallen stones half sunk round the ledges' feet, too low to step up from.
func _ledge_rubble(skin:Material)->void:
	var Worn:=preload('res://maps/photoreal/WornStone.gd')
	var rng:=RandomNumberGenerator.new()
	rng.seed=61044
	var poses:=[[],[],[]]
	for r:Array in LEDGES:
		if r[6]!=ON_BANK: continue
		var turn:=deg_to_rad(r[4])
		for n in int(r[2]*5.0):
			var a:=rng.randf()*TAU
			var out:=rng.randf_range(0.0,.9)
			var size:=lerpf(.14,.55,pow(rng.randf(),2.0))
			var spun:=Basis(Vector3.UP,rng.randf()*TAU)*Basis(Vector3.RIGHT,rng.randf_range(-.3,.3))
			var p:=Vector2(r[0],r[1])+Vector2(cos(a)*(r[2]+out),sin(a)*(r[3]+out)).rotated(-turn)
			if under_ledge(p.x,p.y,-.15) or in_gap(p.x,p.y) or trail(p.x,p.y,0.0)<1.1: continue
			var g:=drawn_height(p.x,p.y)
			if g<-.15: continue
			poses[n%3].append(Transform3D(spun.scaled_local(Vector3(size,size*.6,size)),Vector3(p.x,g-size*.2,p.y)))
			if size>=.35: solid(Vector3(p.x,g,p.y),Vector3(size*1.3,size*.7,size*1.3))
	for k in 3:
		if not poses[k].is_empty(): batch(Worn.of(k*2,true),poses[k],skin)

## Grass in drifts against the feet and in the soil of the flat crowns.
func _ledge_green()->void:
	var Cover:=preload('res://maps/photoreal/ScanCover.gd')
	var rng:=RandomNumberGenerator.new()
	rng.seed=61045
	var grass:=[]
	var meadow:=[]
	for r:Array in LEDGES:
		if r[6]==IN_WATER: continue
		var turn:=deg_to_rad(r[4])
		if r[6]==ON_BANK:
			for n in int((r[2]+r[3])*11.0):
				var a:=rng.randf()*TAU
				var out:=rng.randf_range(-.05,.6)
				var pick:=rng.randf()
				var size:=rng.randf_range(.55,1.1)
				var spun:=rng.randf()*TAU
				var p:=Vector2(r[0],r[1])+Vector2(cos(a)*(r[2]+out),sin(a)*(r[3]+out)).rotated(-turn)
				if under_ledge(p.x,p.y,-.12) or trail(p.x,p.y,0.0)<.9: continue
				var g:=drawn_height(p.x,p.y)
				if g<.02: continue
				(grass if pick<.55 else meadow).append(Transform3D(Basis(Vector3.UP,spun).scaled(Vector3.ONE*size),Vector3(p.x,g-.04,p.y)))
		var frame:=_ledge_frame(r)
		for n in 5:
			var u:float=rng.randf_range(-.45,.45)*r[2]
			var v:float=rng.randf_range(-.4,.4)*r[3]
			var p:=Vector2(r[0],r[1])+Vector2(u,v).rotated(-turn)
			var over:=pow(absf(u)/r[2],ROUNDED)+pow(absf(v)/r[3],ROUNDED)
			var top:float=frame[0]+frame[3]*u+frame[1]*pow(maxf(1.0-over,0.0),1.0/ROUNDED)
			meadow.append(Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3.ONE*rng.randf_range(.3,.55)),Vector3(p.x,top-.1,p.y)))
	Cover.spread(self,'grass',grass,14.0,70.0)
	Cover.spread(self,'meadow',meadow,16.0,90.0)

## The stones in the stream, as set_boulders() gives them, for the white water.
func _ledge_breaks()->Array:
	var out:=[]
	for r:Array in LEDGES:
		if r[6]==IN_WATER: out.append(['ledge',r[0],r[1],(r[2]+r[3])*.5/.62,0.0])
	return out

## The lone pine on its rock downstream, what the way through the cleft heads
## for. Ordinary trees change to a light model past 27 m and their trunks are
## lost, so this one is planted apart and keeps the near model far out.
func _landmark_pine()->void:
	var before:=get_child_count()
	var rock:Array=LEDGES[LEDGES.size()-1]
	var frame:=_ledge_frame(rock)
	var at:=Vector3(rock[0],frame[0]+frame[1]-.4,rock[1])
	var pose:=Transform3D(Basis(Vector3.RIGHT,.08)*Basis(Vector3.UP,2.1).scaled(Vector3(11.0,10.0,11.0)),at)
	load('res://maps/photoreal/ScanTrees.gd').plant(self,{'pine_a':[pose]})
	var spare:Array[Node]=[]
	for i in range(before,get_child_count()):
		var node:=get_child(i) as GeometryInstance3D
		if node==null or node.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY: continue
		# A second batch of the same name slips past the water mirror's name check.
		if node.layers==1: node.visible=false
		elif node.visibility_range_begin<=0.0: node.visibility_range_end=LANDMARK_NEAR
		elif node.visibility_range_end>0.0: spare.append(node)
		else: node.visibility_range_begin=LANDMARK_NEAR
	for node in spare:
		remove_child(node)
		node.free()

# --- What the dresser asks ------------------------------------------------------

## A trodden way along the east bank, from the falls' foot past the rock, the
## pavilion and the bridge and on down the valley.
func trail(x:float,z:float,_d:float)->float:
	if z<-24.0 or x<cx(z): return INF
	var line:=cx(z)+hw(z)+4.6+.9*sin(z*.21)+3.2*exp(-pow((z-3.0)/7.0,2.0))*-.25
	for i in BEND.size()-1:
		var a:Array=BEND[i]
		var b:Array=BEND[i+1]
		if z>=a[0] and z<b[0]: line+=lerpf(a[1],b[1],(z-a[0])/(b[0]-a[0]))
	return absf(x-line)
func kit_path(x:float,z:float)->bool:
	return trail(x,z,0.0)<1.2
## A thick old stem reaches farther out over the slope than a sapling.
func sunk_by(tall:float)->float: return clampf(tall/8.0,.5,2.1)
func sunk_foot(x:float,z:float)->float:
	var steep:=Vector2(height(x+1.0,z)-height(x-1.0,z),height(x,z+1.0)-height(x,z-1.0)).length()*.5
	return minf(.10+maxf(steep-.05,0.0)*1.15,1.1)
## Gravel bars inside the bends.
func open_gravel(x:float,z:float)->float:
	var side:=signf(x-cx(z))
	var bend:=(cx(z+6.0)+cx(z-6.0)-2.0*cx(z))*side
	return smoothstep(.10,.55,bend)*(1.0-smoothstep(1.6,4.2,float(shore(x,z))+noise.get_noise_2d(x*3.1+60.0,z*3.1)*2.0))
func yard(x:float,z:float)->float:
	return maxf(absf(x-TERRACE.x),absf(z-TERRACE.y))-2.6
func doorway(x:float,z:float,wide:float)->bool:
	return x<TERRACE.x-2.4 and x>TERRACE.x-6.0 and absf(z-TERRACE.y)<wide
func paved(x:float,z:float)->bool:
	if Vector2(x,z).distance_to(ANGLER_ROCK)<2.3 or on_boulder(x,z): return true
	return absf(z-BRIDGE_Z)<1.0 and absf(x-cx(BRIDGE_Z))<hw(BRIDGE_Z)+4.8
func walls()->Array:
	var c:=TERRACE
	return [[c+Vector2(-2.5,-2.5),c+Vector2(2.5,-2.5),Vector2(0,-1)],[c+Vector2(2.5,-2.5),c+Vector2(2.5,2.5),Vector2(1,0)],[c+Vector2(2.5,2.5),c+Vector2(-2.5,2.5),Vector2(0,1)],[c+Vector2(-2.5,2.5),c+Vector2(-2.5,-2.5),Vector2(-1,0)]]
func feet()->void:
	_soil.foot(TERRACE,Vector2(2.5,2.5),0.0,.1,.7,.8,.95)
func across(x:float,z:float)->bool:
	return x<cx(z)
func keeps_view(x:float,z:float,d:float)->bool:
	return d<7.0 and (Vector2(x,z).distance_to(ANGLER_ROCK)<9.0 or open_gravel(x,z)>.3)
func near_stance(x:float,z:float)->bool:
	return Vector2(x,z).distance_to(ANGLER_ROCK)<10.0 or open_gravel(x,z)>.2 or trail(x,z,0.0)<2.0
func toward_water(x:float,z:float)->Vector3:
	return Vector3(signf(cx(z)-x),0,.15).normalized()
## An angle round the water stands for a share of the way down one bank and
## back up the other.
func round_shore(a:float,target:float)->Vector3:
	var u:=fposmod(a/TAU,1.0)*2.0
	var side:=1.0 if u<1.0 else -1.0
	var z:=lerpf(FALL_Z+7.0,92.0,u if u<1.0 else 2.0-u)
	var x:=cx(z)+side*(hw(z)+target-2.0)
	for i in 40:
		if float(shore(x,z))>=target: break
		x+=side*.15
	return Vector3(x,0,z)
func landmarks()->Array:
	return [.15,.45,.8,1.2,1.6,2.1,2.7,3.3,3.8,4.3,4.8,5.3,5.8,6.1]
## Whether one of the set boulders covers a point: nothing grows through it.
var _covered:={}
func on_boulder(x:float,z:float)->bool:
	if dress==null: return false
	if _covered.is_empty():
		for s:Array in set_boulders():
			var r:float=s[3]*.72
			for i in range(floori((s[1]-r)*2.0),ceili((s[1]+r)*2.0)+1):
				for j in range(floori((s[2]-r)*2.0),ceili((s[2]+r)*2.0)+1):
					if Vector2(i*.5-s[1],j*.5-s[2]).length()<r+.2: _covered[Vector2i(i,j)]=true
	return _covered.has(Vector2i(roundi(x*2.0),roundi(z*2.0)))

## Great stones in the stream: at the foot of the falls, down the pool's lip
## and in the runs.
func set_boulders()->Array:
	var rng:=RandomNumberGenerator.new()
	rng.seed=5113
	var out:=[]
	for i in 11:
		var x:=cx(FALL_Z+5.0)+(i-5)*1.7+rng.randfn(0.0,.5)
		out.append(['moss_a' if i%3!=1 else 'grey_a',x,FALL_Z+5.0+rng.randf_range(-1.0,2.6),rng.randf_range(.7,1.5),.3])
	# Rock coming through the soil of the slopes, singly and in shelves.
	for i in 44:
		var z:=rng.randf_range(-24.0,78.0)
		var side:=1.0 if i%5<3 else -1.0
		var x:=cx(z)+side*(hw(z)+rng.randf_range(6.5,19.0))
		if not kit_clear(x,z,2.6) or trail(x,z,0.0)<2.4 or Vector2(x-8.5,z+22.5).length()<4.5: continue
		out.append([['moss_a','grey_a','grey_b'][i%3],x,z,rng.randf_range(.7,1.7),.76+.18*sunk_foot(x,z)])
		if i%2==0: out.append([['moss_b','grey_b'][i%4/2],x+rng.randf_range(-1.8,1.8),z+rng.randf_range(-1.8,1.8),rng.randf_range(.35,.8),.62+.16*sunk_foot(x,z)])
	for i in 46:
		var z:=rng.randf_range(6.0,92.0)
		if absf(z-BRIDGE_Z)<3.0: continue
		var x:=cx(z)+rng.randf_range(-.85,.85)*hw(z)
		out.append([['grey_b','grey_a','grey_b','grey_a'][i%4],x,z,rng.randf_range(.35,1.05),.4])
	return out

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
	if z<FALL_Z+9.0+margin and (dress==null or float(shore(x,z))<6.0+margin): return false
	if absf(z-BRIDGE_Z)<3.4+margin and absf(x-cx(BRIDGE_Z))<hw(BRIDGE_Z)+6.0+margin: return false
	if margin<=.3 and on_boulder(x,z): return false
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

## Solid stones in and by the stream (kit boulders and the like), from the
## collision boxes the place actually walks on and casts by. Trees and big
## decks/roofs are left out: the terrain's own rules keep sites off those.
func _collect_site_blocks()->void:
	_site_blocks.clear()
	for child in get_children():
		if not child is StaticBody3D: continue
		var shape := child.get_child(0) as CollisionShape3D
		if shape == null or not shape.shape is BoxShape3D: continue
		var size: Vector3 = (shape.shape as BoxShape3D).size
		if size.y >= 4.0 or maxf(size.x, size.z) > 4.0: continue
		var at: Vector3 = child.position
		_site_blocks.append(Vector3(at.x, at.z, maxf(size.x, size.z) * 0.5 + 0.30))
	preload("res://maps/photoreal/mist/MistFallsCollision.gd").append_sites(self,_site_blocks)
	_site_blocks_ready = true

## True where a solid stone stands: 견지 자리는 이런 곳을 피한다.
func site_blocked(x: float, z: float) -> bool:
	if not _site_blocks_ready: _collect_site_blocks()
	for b: Vector3 in _site_blocks:
		if Vector2(x - b.x, z - b.y).length() <= b.z: return true
	return false

## Which way the stream runs at a point and how fast (m/s), the same field the
## water shader is given by _run_water(): quick where it is narrow and shallow,
## nearly still in the pool, slack along the banks. 견지 자리 찾기(Gyeonji) reads
## this.
func _flow_at(x:float,z:float)->Vector2:
	var way:=Vector2((cx(z+1.0)-cx(z-1.0))*.5,1.0).normalized()
	var deep:=.45+1.9*exp(-pow((z+10.0)/12.0,2.0))+.25*(.5+.5*sin(z*.21))
	var speed:=clampf(3.4/(hw(z)*deep),.05,.72)
	var across:=clampf(absf(x-cx(z))/hw(z),0.0,1.4)
	return way*speed*maxf(.10,1.35*(1.0-across*across*.85))

func current_at(x:float,z:float)->Vector2:
	return _flow_at(x,z)

## Which way the stream runs and how fast, for the water's shader: quick where it
## is narrow and shallow, nearly still in the pool, slack along the banks.
func _run_water(m:ShaderMaterial)->void:
	const HALF:=104
	const ROW:=HALF*2+1
	var kept:Array=keep('water_maps',_water_maps.bind(HALF))
	var map:=Image.create_from_data(ROW,ROW,false,Image.FORMAT_RGF,kept[0])
	m.set_shader_parameter('run_map',ImageTexture.create_from_image(map))
	m.set_shader_parameter('run_width',float(ROW))
	m.set_shader_parameter('running',1.0)
	m.set_shader_parameter('white_hour',1.0)
	m.set_shader_parameter('break_map',ImageTexture.create_from_image(Image.create_from_data(ROW*4,ROW*4,false,Image.FORMAT_L8,kept[1])))

## [the stream's run, its white water] as image bytes. The run the shader
## carries ripples with is bent round the stones standing in the water, as
## flow round a post: quick along their flanks, still against the face and in
## the lee where the parted water meets again. Only the shader's picture is
## bent: current_at, the floats and the white water's own map keep the channel
## flow.
func _water_maps(HALF:int)->Array:
	var ROW:=HALF*2+1
	var flow:=Image.create_empty(ROW,ROW,false,Image.FORMAT_RGF)
	for j in ROW:
		var z:=float(j-HALF)
		for i in ROW:
			var v:=_flow_at(float(i-HALF),z)
			flow.set_pixel(i,j,Color(v.x,v.y,0))
	# Boiling under the fall.
	for j in range(int(FALL_Z)+HALF+2,int(FALL_Z)+HALF+10):
		for i in range(roundi(cx(FALL_Z))+HALF-4,roundi(cx(FALL_Z))+HALF+5): flow.set_pixel(i,j,Color(0,.9,0))
	var round_stones:=[]
	for s:Array in set_boulders()+_ledge_breaks():
		if _flow_at(s[1],s[2]).length()>=.15: round_stones.append([float(s[1]),float(s[2]),float(s[3])*(.62 if s[0]=='ledge' else .88)])
	var map:=Image.create_empty(ROW,ROW,false,Image.FORMAT_RGF)
	for j in ROW:
		var z:=float(j-HALF)
		for i in ROW:
			var c:=flow.get_pixel(i,j)
			var v:=_past_stones(float(i-HALF),z,Vector2(c.r,c.g),round_stones)
			map.set_pixel(i,j,Color(v.x,v.y,0))
	return [map.get_data(),_breaks(flow,HALF).get_data()]

## Flow round a circle in an otherwise straight stream: still at the stone's
## face and behind it, twice as quick along its sides.
func _past_stones(x:float,z:float,v:Vector2,stones:Array)->Vector2:
	for s:Array in stones:
		var p:=Vector2(x-s[0],z-s[1])
		var d2:=p.length_squared()
		var a:float=s[2]
		if d2>(a*4.0)*(a*4.0): continue
		var d:=sqrt(d2)
		var q:=p/(d if d>.0001 else 1.0)
		var foot:=a*a/(maxf(d,a)*maxf(d,a))
		v-=foot*(2.0*v.dot(q)*q-v)
		var speed:=v.length()
		if speed>1.4: v*=1.4/speed
	return v

## White water: a cushion before each stone that breaks the stream, a line off
## its shoulders and a torn tail; the broken crests of the RIFFLES; and the boil
## where the fall lands.
func _breaks(run:Image,half:int)->Image:
	const FINE:=4
	var row:=(half*2+1)*FINE
	var map:=Image.create_empty(row,row,false,Image.FORMAT_L8)
	for s:Array in set_boulders()+_ledge_breaks():
		# A kit boulder's waterline is about as wide as its scale; a ledge's
		# stone is already given by its half axes over .62.
		var r:float=s[3]*(.68 if s[0]=='ledge' else .88)
		var c:=run.get_pixel(clampi(roundi(s[1])+half,0,half*2),clampi(roundi(s[2])+half,0,half*2))
		var v:=Vector2(c.r,c.g)
		var speed:=smoothstep(.14,.85,v.length())
		if speed<.05: continue
		var way:=v.normalized()
		var reach:=int(r*6.5*FINE)
		var middle:=Vector2i(roundi((s[1]+half+.5)*FINE),roundi((s[2]+half+.5)*FINE))
		for j in range(-reach,reach+1):
			for i in range(-reach,reach+1):
				var q:=middle+Vector2i(i,j)
				if q.x<0 or q.y<0 or q.x>=row or q.y>=row: continue
				var off:=Vector2(i,j)/(FINE*r)
				var a:=off.dot(way)
				var b:=absf(off.dot(way.orthogonal()))
				# The bow wave piled on the stone's upstream face, wrapped round
				# its shoulders.
				var white:=.95*exp(-pow(a+.85,2.0)/.18-b*b/1.3)
				if a>-.8:
					# The two white lines that part at the shoulders and bend back
					# to meet again behind the stone.
					var close:=clampf(a/2.2,0.0,1.0)
					var edge:=1.02-pow(close,1.6)*.98
					white=maxf(white,.92*exp(-pow(b-edge,2.0)/.13)*smoothstep(-.8,-.2,a)*exp(-maxf(a,0.0)/3.5))
					# The torn tail past where they meet.
					white=maxf(white,.92*smoothstep(.9,1.9,a)*exp(-b*b/(.45+.16*maxf(a-1.5,0.0)))*exp(-maxf(a-1.8,0.0)/2.0))
				white*=speed
				if white>map.get_pixelv(q).r: map.set_pixelv(q,Color(clampf(white,0.0,1.0),0,0))
	# A riffle stands up rough over its shallow bed: clumps of broken crests
	# across the quick middle, strung out and thinning downstream.
	var torn:=FastNoiseLite.new()
	torn.seed=4127
	torn.frequency=1.0
	for z:float in RIFFLES:
		for j in range(roundi((z-3.5+half+.5)*FINE),roundi((z+5.0+half+.5)*FINE)):
			var zz:=float(j)/FINE-half-.5
			var wide:=hw(zz)*.8
			for i in range(roundi((cx(zz)-wide+half+.5)*FINE),roundi((cx(zz)+wide+half+.5)*FINE)):
				if i<0 or j<0 or i>=row or j>=row: continue
				var xx:=float(i)/FINE-half-.5
				var along:=zz-z
				var clump:=torn.get_noise_2d(xx*.75,zz*.38)*.65+torn.get_noise_2d(xx*2.1+40.0,zz*1.0)*.35
				var white:=RIFFLE_WHITE*smoothstep(-.12,.34,clump)
				white*=smoothstep(-3.5,-1.2,along)*(1.0-smoothstep(.5,5.0,along))
				white*=1.0-smoothstep(.55,1.0,absf(xx-cx(zz))/wide)
				if white>map.get_pixel(i,j).r: map.set_pixel(i,j,Color(white,0,0))
	# The water comes down some 3.4 m out from FALL_Z: whitest there.
	var foot:=Vector2(cx(FALL_Z),FALL_Z+3.6)
	for j in range(-6*FINE,9*FINE):
		for i in range(-7*FINE,7*FINE):
			var at:=Vector2(i,j)/float(FINE)
			var q:=Vector2i(roundi((foot.x+half+.5)*FINE)+i,roundi((foot.y+half+.5)*FINE)+j)
			var white:=exp(-pow(at.x/3.4,4.0)-pow((at.y-.3)/(1.9 if at.y<.3 else 3.6),2.0))*(.95+.5*noise.get_noise_2d(at.x*9.0,at.y*9.0))
			if q.x>=0 and q.y>=0 and q.x<row and q.y<row and white>map.get_pixelv(q).r: map.set_pixelv(q,Color(clampf(white,0,1),0,0))
	return map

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
		volumes.add(self, Vector3(cx(z), 1.25, z), Vector3(maxf(hw(z)*2.0+3.0, 12.0), 2.6, 30),
			{'density': .022, 'scale': .30, 'drift': Vector3(.05, .02, .09), 'glow': .40, 'edge': .8, 'ragged': 1.0})
	for i in 5:
		var z=-70+i*35
		volumes.add(self, Vector3(cx(z), 15+i%2*5, z), Vector3(150, 10, 40),
			{'density': .020, 'ragged': .8, 'scale': .05, 'drift': Vector3(.03, 0, .015), 'tint': Color('dfe5e3'), 'pool': .3, 'edge': .45, 'glow': .6})

## Things that move on their own: leaves off the slopes, dust in the light,
## a pair of grey herons working the river and trout rising in the pools.
## An angle round the water (round_shore) nearest a point.
func bearing(x:float,z:float)->float:
	var u:=clampf((z-FALL_Z-7.0)/(92.0-FALL_Z-7.0),0.0,1.0)
	return PI*(u if x>=cx(z) else 2.0-u)

var living
func hear(period:String,weather_id:String,rod_tip:=Vector3.INF)->void:
	super.hear(period,weather_id,rod_tip)
	if living!=null:
		living.hear(period,weather_id)
		living.rod_tip=rod_tip

func heard(period:String,weather_id:String)->PackedStringArray:
	return living.heard(period,weather_id) if living!=null else PackedStringArray()

## Minnows, skaters, darters, frogs and the wood's birds (maps/StreamLife.gd).
func _wildlife()->void:
	living=preload('res://maps/StreamLife.gd').new()
	for z:float in [-15.0,-9.5,-2.0,4.0,12.0,18.5,29.0,40.0]:
		living.slack.append(Vector2(cx(z)+hw(z)-1.3,z))
	for z:float in [-12.0,2.0,22.0]: living.slack.append(Vector2(cx(z)-hw(z)+1.5,z))
	living.hunt=Vector3(cx(-6.0)+3.0,0,-6.0)
	for a:float in [.55,.62,.70,.80,.95,1.05]: living.perches.append(round_shore(a,.3)+Vector3.UP*.55)
	for k in 5: living.perches.append(Vector3(cx(BRIDGE_Z)+hw(BRIDGE_Z)-k*2.1,2.03,BRIDGE_Z-.80))
	living.setup(self)

func life():
	_wildlife()
	for side in [-1.0,1.0]:
		drift('leaves',Vector3(cx(10)+side*(hw(10)+6),3.5,10),Vector3(9,1.5,26),14,{
			'color_a':Color('6f8a3a'),'color_b':Color('93a04a'),'fall_height':9.0,'fall_speed':.45,'size':.034})
	drift('motes',Vector3(27,5,-14),Vector3(6,3.5,14),70,{'blink':0.0,'color':Color('fff2cf'),'size':.022,'wander':.7,'rise':.6,'strength':.55})
	if dress==null: flock(Vector3(cx(30),15,30),22,2,1.9,Color('b9bec2'),Color('3b3f45'),2.4,'egret')
	fish_rises(keep('rise_spots',scan_rise_spots.bind(80,2.5,-.45)),9.0,.3,Color('6d7462'))
	# The falls roar from upstream; each riffle chatters as you pass it.
	emitter('res://maps/audio/waterfall.ogg',Vector3(cx(FALL_Z),2.5,FALL_Z+2),7,2.0,140)
	for z:float in RIFFLES:
		emitter('res://maps/audio/riffle_near.ogg',Vector3(cx(z),.3,z),7,-9.0,45)
