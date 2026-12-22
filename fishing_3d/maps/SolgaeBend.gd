extends 'res://maps/MapBase.gd'
## 솔개 물굽이: a broad, slow outside pool on a river bend. The bank curves
## round the pool and a timber gangway runs out over the water to a small
## fishing platform. Terrain shape, landing and sign come from the separate
## PC excursion in PR #77, rebuilt here on the shared map base so it opens
## from the place picker on every platform.
const FRONT:=17.12
const LANDING_TOP:=.58
const DECK_END:=21.5

## The pool: an ellipse round (0, POOL_Z) with these half widths, its middle
## swung sideways by bend(z); shore_at() counts SHORE_SCALE per ellipse
## radius out from its edge.
const POOL_Z:=-14.0
const POOL_RX:=31.5
const POOL_RZ:=39.0
const SHORE_SCALE:=26.0
## Half the width of the built ground (ground(160, 1.0)).
const GROUND_HALF:=80.0

static func bend(z:float)->float:
	return 5.8*sin((z-25.0)*.05)

static func shore_at(q:Vector2)->float:
	return (Vector2((q.x-bend(q.y))/POOL_RX,(q.y-POOL_Z)/POOL_RZ).length()-1.0)*SHORE_SCALE

## The point at angle a round the pool (0 straight downstream along +z) and
## shore distance d out from its edge, so that shore_at() gives back d.
static func pool_point(a:float,d:float)->Vector2:
	var k:=1.0+d/SHORE_SCALE
	var z:=POOL_Z+POOL_RZ*k*cos(a)
	return Vector2(bend(z)+POOL_RX*k*sin(a),z)

static func land_height(q:Vector2)->float:
	var d:=shore_at(q)
	if d<0.0:
		# A continuous grade into a broad 4 m pool.
		return -minf(4.06,-d*(.43+.44*smoothstep(0.0,4.0,-d)))
	var ridge:=maxf(0.0,d-7.5)
	var undulate:=.20*sin(q.x*.22+q.y*.12)+.37*cos(q.y*.16-q.x*.13)
	var h:=minf(d*.19,1.18)+ridge*(.19+.064*sin(q.x*.079))
	h+=ridge*ridge*.0017+undulate*smoothstep(3.0,11.0,d)
	if q.y>=27.0:
		# The dry approach meets the gangway at the same floor height.
		var path:=(1.0-smoothstep(1.25,3.80,absf(q.x)))*smoothstep(27.0,29.0,q.y)
		var footing:=LANDING_TOP-.075*(1.0-smoothstep(29.0,31.0,q.y))
		h=lerpf(h,footing,path)
	return h

func shore(x,z):
	return shore_at(Vector2(x,z))
func height(x,z):
	return land_height(Vector2(x,z))
func ground_color(x,z)->Color:
	if dress!=null: return dress.colour(x,z)
	var q:=Vector2(x,z)
	var d:=shore_at(q)
	var c:=Color('66724c').lerp(Color('92836a'),1.0-smoothstep(.55,2.35,absf(x)) if z>20.0 else 0.0)
	c=c.lerp(Color('76695b'),1.0-smoothstep(-2.0,.8,d))
	c=c.lerp(Color('4d5d55'),smoothstep(8.0,27.0,d))
	var mottle:=.92+.08*sin(x*.23+z*.31)*cos(z*.37-x*.145)
	var out:=c.lerp(Color.WHITE,.12)*mottle
	# Alpha picks the second texture: gravel along the waterline.
	out.a=smoothstep(-.6,1.6,absf(d)-.2)
	if scanned:
		# Photoreal tier: a broken 1.5-3 m pebble bar along the bank, a
		# wet-dark band at the waterline and an olive-green leaf-litter tint
		# up the slope; the web keeps its narrow band and olive ground.
		var edge:=absf(d)+1.05*sin(x*.31+z*.27)*cos(z*.41-x*.23)+.55*noise.get_noise_2d(x*.6+5.0,z*.6-2.0)
		out.a=smoothstep(-.14,.32,edge-1.85)
		var n:=noise.get_noise_2d(x*3,z*3)
		# Wet dark shore, then pale bare pebbles, then the olive leaf litter.
		var wetc:=Color('4a463f')
		var pebbles:=Color('c6bfae').lerp(Color('a8a294'),.5+.5*n)
		var land:=Color('8b9d68').lerp(Color('758a58'),.5+.5*n)
		var tint:=wetc.lerp(pebbles,smoothstep(-.35,.15,d))
		tint=tint.lerp(land,smoothstep(1.6,3.8,d))
		out=Color(tint.r,tint.g,tint.b,out.a)*mottle
	return out
func spawn()->Dictionary:
	return {'position':Vector3(0,.62,18.4),'yaw':0.0,'pitch':-.12}
func reset_point()->Dictionary:
	return spawn()
func cast_blocked(target:Vector3)->bool:
	# Under the platform and gangway.
	return absf(target.x)<2.5 and target.z>FRONT-.4
func ambience()->Dictionary:
	return {'birds':-19.0,'wind':-21.0,'shore':-12.0,'shore_stream':'res://maps/audio/lapping.ogg'}

func build():
	# Photoreal tier: the gangway and sign already take their wood and trim
	# scans from the place's look.paint; binding the place lets the shared
	# props use its paint keys and the prop scans for their flat metal too.
	Props.bind_place(self)
	_seed_construction(147070311)
	set_wind(Vector2(-.6,.8),.35)
	if scanned and look.has('dress'): dress=preload('res://maps/photoreal/ScanDress.gd').new(self)
	terrain()
	landing()
	banks()
	weather({
		'horizon':Vector3(.86,.85,.80),'zenith':Vector3(.36,.50,.68),
		'cloud_light':Vector3(1,.97,.92),'cloud_dark':Vector3(.66,.68,.72),'cover':Vector2(.34,.72),
		'ambient':Color('d8d4c4'),'ambient_energy':.82,
		'fog':.003,'fog_color':Color('bcc3bb'),'sun_scatter':.1,
		'sun_angle':Vector3(-26,-38,0),'sun_color':Color('ffe2b8'),'sun_energy':1.12,
		'deep':Vector3(.06,.12,.09),'shallow':Vector3(.11,.17,.12),
		'reflect_far':Vector3(.84,.86,.80),'reflect_near':Vector3(.74,.80,.72),
		'murk':1.1,'water_size':220.0,
		'tonemap':Environment.TONE_MAPPER_FILMIC,'exposure':1.05,'white':6.0,'bloom':.18,
	})
	# Low wooded hills beyond the bend.
	ridges(Vector3(0,0,-14),150,-PI*.95,-PI*.05,26,'4a5a42',.55,120,3.0)
	ridges(Vector3(0,0,-14),190,-PI*.8,-PI*.2,40,'5d6b5a',.5,120,9.0)
	life()
	Props.release()

## The bend's ground: leaf litter on the banks, rocky pebbles at the water.
func terrain():
	noise.seed=4707
	noise.frequency=.05
	if dress!=null and dress.lay(160,'forest_leaves_03','forest_ground_04',.43,.32,Vector2(.075,.085),[[Rect2(-2.4,17.0,4.8,14.0),.3]]): return
	ground(160,1.0,preload('res://nature/forest_floorDiffuse.webp'),preload('res://nature/forest_floornor_gl.webp'),.27,.55,
		[preload('res://nature/rocky_terrain_02Diffuse.webp'),preload('res://nature/rocky_terrain_02nor_gl.webp'),.35,1.4])

func _plank(pos:Vector3,size:Vector3,mat,collide:=false)->MeshInstance3D:
	var geo:=BoxMesh.new()
	geo.size=size
	if collide: solid(pos,size)
	return draw_mesh(self,geo,pos,mat)

## The gangway and the cantilevered platform over the pool, with beams,
## braces, a stance inlay and the trail sign at the bank.
func landing():
	var wood:Material
	var trim:Material
	if scanned:
		# Photoreal tier: weathered 2K plank, painted trim and worn stance
		# marks come from the place's paint keys (maps/photoreal/solgae_bend.json).
		wood=paint('aa947a',.88)
		trim=paint('404541',.86)
	else:
		var w:=StandardMaterial3D.new()
		w.albedo_color=Color('aa947a')
		w.albedo_texture=preload('res://nature/weathered_planksDiffuse.webp')
		w.normal_enabled=true
		w.normal_texture=preload('res://nature/weathered_planksnor_gl.webp')
		w.uv1_triplanar=true
		w.uv1_world_triplanar=true
		w.uv1_scale=Vector3(.25,.26,.45)
		w.roughness=.88
		wood=w
		var t:=StandardMaterial3D.new()
		t.albedo_color=Color('404541')
		t.roughness=.86
		trim=t
	_plank(Vector3(0,LANDING_TOP-.08,(31.0+DECK_END)*.5),Vector3(2.55,.16,31.0-DECK_END),wood,true)
	_plank(Vector3(0,LANDING_TOP-.09,(FRONT+DECK_END)*.5),Vector3(4.48,.18,DECK_END-FRONT),wood,true)
	for side in [-1.0,1.0]:
		_plank(Vector3(side*1.91,.385,20.87),Vector3(.20,.14,7.15),trim)
		_plank(Vector3(side*1.01,.24,25.35),Vector3(.21,1.92,.22),trim)
		_plank(Vector3(side*1.01,.29,28.36),Vector3(.21,1.75,.22),trim)
		_plank(Vector3(side*2.30,.85,20.6),Vector3(.23,.57,.23),trim,true)
		# Piles down into the pool under the platform's front corners.
		_plank(Vector3(side*2.05,-1.2,FRONT+.3),Vector3(.24,3.4,.24),trim)
	var mark:Material
	if scanned:
		mark=paint('c7ad70',.9)
	else:
		var mk:=StandardMaterial3D.new()
		mk.albedo_color=Color('c7ad70')
		mk.roughness=.9
		mark=mk
	for z in [17.30,18.18]:
		_plank(Vector3(0,LANDING_TOP+.001,z),Vector3(2.86,.002,.043),mark)
	var post_at:=Vector2(-1.5,28.66)
	var base:=land_height(post_at)-.09
	_plank(Vector3(post_at.x,(base+2.48)*.5,post_at.y),Vector3(.10,2.48-base,.12),trim,true)
	var board:=_plank(Vector3(-1.5,1.75,28.78),Vector3(.98,.41,.09),wood)
	var caption:=Label3D.new()
	caption.font=preload('res://Gowun.ttf')
	caption.font_size=31
	caption.pixel_size=.0037
	caption.double_sided=false
	caption.modulate=Color('fff1cd')
	caption.outline_modulate=Color('243632')
	caption.outline_size=6
	caption.text='솔개 강굽이\n낚시 자리 ↓'
	# Faces the trail; 8 cm off the board so the glyphs never z-fight.
	caption.position=Vector3(0,0,.08)
	board.add_child(caption)
	float_dock_props()

## A bucket and a keepnet stand on the platform, as an angler left them.
func float_dock_props():
	prop('bucket',Vector3(-1.6,LANDING_TOP,19.6),.4)
	prop('keep_net',Vector3(1.75,LANDING_TOP,19.9),-.6)

## Dressed in scans (maps/photoreal/ScanDress.gd) when the place's look has a
## "dress" row: where the wood stands, and what the bend keeps clear.
func _tree_spots()->Array:
	var local:=RandomNumberGenerator.new()
	local.seed=147070311
	var groups:=[[],[],[],[]]
	for i in 2600:
		var x:=local.randf_range(-78.0,78.0)
		var z:=local.randf_range(-79.0,78.0)
		var h:=local.randf_range(5.0,13.5)
		var turn:=local.randf()*TAU
		var pick:=local.randf()
		var d:=shore_at(Vector2(x,z))
		if d<2.6 or kit_path(x,z) or not kit_clear(x,z,1.0): continue
		var kind:=0 if pick<.24 else (2 if pick<.46 else (1 if pick<.76 else 3))
		if d<11.0 and kind%2==1: kind=2 if pick<.5 else 0
		var at:=Vector3(x,land_height(Vector2(x,z))-.35,z)
		groups[kind].append(Transform3D(Basis(Vector3.UP,turn).scaled(Vector3.ONE*h),at))
		if d<18.0: solid(at+Vector3.UP*2.0,Vector3(.34,5,.34))
	return groups
func trail(x:float,z:float,_d:float)->float:
	return x if z>26.0 else INF
func kit_path(x:float,z:float)->bool:
	return z>26.0 and absf(x)<1.6
func paved(x:float,z:float)->bool:
	return absf(x)<2.4 and z>FRONT-.3 and z<31.2
func across(_x:float,z:float)->bool:
	return z<-20.0
func keeps_view(x:float,z:float,d:float)->bool:
	return z>8.0 and absf(x)<18.0 and d<5.0
func near_stance(x:float,z:float)->bool:
	return z>4.0 and absf(x)<24.0
func landmarks()->Array:
	return [.62,1.05,1.5,2.05,2.6,3.05,-.7,-1.15,-1.7,-2.2,-2.75]
func stone_ok(x:float,z:float,size:float)->bool:
	return absf(x)>1.4+size*.6 or z>31.1+size*.6 or z<FRONT
func feet()->void:
	for at in [Vector2(-1.5,28.66),Vector2(-1.01,28.36),Vector2(1.01,28.36)]:
		dress.posts.append(at)
		_soil.foot(at,Vector2.ZERO,0.0,.08,.34,.8,.9)

## Mixed broadleaf woods on the banks, stones along the waterline, reeds in
## the margins. All placement draws from a local stream.
func banks():
	if dress!=null:
		dress.wood(_tree_spots())
		waterside_kit()
		dress.cover()
		dress.turn(.62)
		return
	var local:=RandomNumberGenerator.new()
	local.seed=147070311
	var trees:=[]
	for i in 900:
		var x:=local.randf_range(-78.0,78.0)
		var z:=local.randf_range(-80.0,70.0)
		var d:=shore_at(Vector2(x,z))
		if d<3.0 or (absf(x)<6.0 and z>14.0) or local.randf()>.45+.3*sin(z*.12+x*.18): continue
		var y:=land_height(Vector2(x,z))
		var h:=local.randf_range(7.0,15.0)
		trees.append(Transform3D(Basis(Vector3.UP,local.randf()*TAU).scaled(Vector3.ONE*h),Vector3(x,y-.35,z)))
		if d<14.0: solid(Vector3(x,y+2.0,z),Vector3(.32,4,.32))
	crowns(trees,Vector3(.72,.84,.74),[0,1,2,3],'5c4c3c')
	var stones:=[]
	for i in 260:
		var x:=local.randf_range(-60.0,60.0)
		var z:=local.randf_range(-62.0,40.0)
		var d:=shore_at(Vector2(x,z))
		if d<-1.2 or d>9.0 or (z>13.0 and absf(x)<4.5): continue
		var h:=local.randf_range(.25,1.1)*(1.3 if d<1.5 else 1.0)
		var b:=Basis(Vector3.UP,local.randf()*TAU).scaled(Vector3(h,.47*h,.82*h))
		stones.append(Transform3D(b,Vector3(x,land_height(Vector2(x,z))+.02,z)))
	boulders(stones,Color('8a8478'))
	for i in MOSS_SETS:
		var m:=_moss_set(i)
		var at:=Vector3(m.x,0,m.y)
		scenery('rock_moss_set_0%d'%(1+i%2),Vector3(at.x,land_height(Vector2(at.x,at.z))-.1,at.z),local.randf_range(2.2,3.6),local.randf()*TAU,110)
	var margin:=[]
	for i in 1800:
		var x:=local.randf_range(-62.0,62.0)
		var z:=local.randf_range(-64.0,40.0)
		var d:=shore_at(Vector2(x,z))
		if d<-1.4 or d>1.2 or (z>12.0 and absf(x)<5.0): continue
		var p:=Vector3(x,land_height(Vector2(x,z)),z)
		var pose:=Transform3D((Basis(Vector3.UP,local.randf()*TAU)*Basis(Vector3.RIGHT,local.randf()*.45)).scaled(Vector3.ONE*local.randf_range(.5,1.3)),p+Vector3(0,.2,0))
		if scanned:
			# WeedsJS banding: reeds stand in bankside colonies, not one belt.
			var colony:=noise.get_noise_2d(x*.31+21,z*.31-9)+.35*sin(z*.57+x*.33)
			if colony<-.02: continue
		margin.append(pose)
	if scanned: reeds(margin,'56663a','97925c',.03)
	else: reeds(margin,'7d8748','c2b878')
	var plants:=['fern_02','grass_medium_01','grass_medium_02','shrub_02','weed_plant_02']
	for i in 60:
		var x:=local.randf_range(-40.0,40.0)
		var z:=local.randf_range(-50.0,40.0)
		var d:=shore_at(Vector2(x,z))
		if d<1.5 or d>10.0 or (z>13.0 and absf(x)<4.5): continue
		var pspan:=local.randf_range(.6,1.4)
		var prot:=local.randf()*TAU
		# Photoreal tier thins these near-bank plants: _banks_extra() adds
		# denser colonies and keeps the scene inside its instance budget.
		if scanned and i%2!=0: continue
		scenery(plants[i%plants.size()],Vector3(x,land_height(Vector2(x,z))-.06,z),pspan,prot,55)
	if scanned:
		_banks_extra()
		# Real reed clumps, sedge and ferns among the colonies, mossy boulders
		# at the waterline, deadwood and solid pines and oaks on the bank
		# (maps/photoreal/solgae_bend.json).
		waterside_kit()

## Photoreal tier waterside planting, banded by shore distance and depth as
## WeedsJS does: shallow-water sedge, waterline reeds, then bank grass and
## ferns up the slope. Each band clumps round noise colonies; the gangway,
## the trail sign and the angler's pool stay clear.
func _banks_extra():
	var rng:=RandomNumberGenerator.new()
	rng.seed=147070313
	var wet=[]
	var edge_dark=[]
	var edge_gold=[]
	var bank=[]
	var bank_tall=[]
	var spots=[]
	for i in 2600:
		var x:=rng.randf_range(-54.0,54.0)
		var z:=rng.randf_range(-56.0,42.0)
		var rot:=rng.randf()*TAU
		var sc:=rng.randf_range(.75,1.25)
		var n:=int(rng.randf_range(4,9))
		var pick:=rng.randf()
		var tall:=rng.randf_range(.8,1.55)
		var gh:=rng.randf_range(.4,.85)
		var d:=shore_at(Vector2(x,z))
		if d<-2.6 or d>16.0: continue
		if not kit_clear(x,z,0.0): continue
		var y:=land_height(Vector2(x,z))
		var colony:=noise.get_noise_2d(x*.4-8,z*.4+4)+.35*noise.get_noise_2d(x*1.2+2,z*1.2-6)
		if d<-.4:
			if colony<.16 or pick<.35: continue
			for j in n:
				_blade(wet,x,y,z,rng,maxf(y,-.55),.45,.75,sc,.5)
		elif d<1.4:
			if colony<-.05: continue
			var target=edge_dark if pick<.55 else edge_gold
			for j in n+2:
				_blade(target,x,y,z,rng,y-.05,tall*.8,tall,sc,.42)
		elif d<8.5:
			if colony<-.12 or pick<.38: continue
			var target2=bank if pick<.72 else bank_tall
			for j in n+4:
				_blade(target2,x,y,z,rng,y-.03,gh*.8,gh,sc*.9,.55)
		elif spots.size()<55 and d<22.0 and colony>.12 and pick>.5:
			spots.append([x,y,z,rot,rng.randf_range(.55,1.35)])
	reeds(wet,'3b4f32','6e7d54',.032)
	reeds(edge_dark,'4a5935','7f8856',.036,1.05)
	reeds(edge_gold,'5e6839','9a905a',.036,1.1)
	reeds(bank,'55663a','8d8f5b',.03,1.2)
	reeds(bank_tall,'5d683c','8f885a',.03,1.15)
	var plants:=['fern_02','grass_medium_01','grass_medium_02','shrub_02','weed_plant_02']
	for k in spots.size():
		var s=spots[k]
		scenery(plants[k%plants.size()],Vector3(s[0],s[1]-.08,s[2]),s[4],s[3],72.0)

## Where the moss rock sets stand round the pool (banks()). Photoreal tier:
## on the bank 1.2 m from the water, where they can be seen; the web keeps
## their old places. The kit's boulders keep clear of them.
const MOSS_SETS:=6
func _moss_set(i:int)->Vector2:
	var a:=-1.1+i*.45
	if scanned: return pool_point(a,1.2)
	return Vector2(sin(a)*30.0,-14.0+cos(a)*36.0)

## The nature kit round the pool: at an angle round the bend, out from its
## edge by the distance wanted, following the bend as shore_at() does.
func kit_spot(rng:RandomNumberGenerator,_band:String,d_from:float,d_to:float)->Vector2:
	var a:=rng.randf()*TAU
	return pool_point(a,rng.randf_range(d_from,d_to))
## Not on the gangway and platform, the dry approach and its sign, or off
## the ground that is built, a margin in from its edge. With no margin it is
## also what _banks_extra() keeps clear (the angler's spot is on the
## platform).
func kit_clear(x:float,z:float,margin:float)->bool:
	if absf(x)>GROUND_HALF-5.0-margin or absf(z)>GROUND_HALF-5.0-margin: return false
	if z>12.0-margin and absf(x)<5.5+margin: return false
	return Vector2(x+1.5,z-28.7).length()>2.8+margin
func kit_rock_ok(at:Vector3,tall:float)->bool:
	for i in MOSS_SETS:
		if _moss_set(i).distance_to(Vector2(at.x,at.z))<3.5+tall*.6: return false
	return true

## One blade in a clump: root planted on the ground, leaning its own way.
func _blade(list:Array,x:float,y:float,z:float,rng:RandomNumberGenerator,root_y:float,h0:float,h1:float,sc:float,spread:=.34)->void:
	var a:=rng.randf()*TAU
	var r:=rng.randf_range(0.0,spread)
	var h:=rng.randf_range(h0,h1)*sc
	var b:=Basis(Vector3.UP,a)*Basis(Vector3.RIGHT,rng.randf_range(-.3,.3))
	list.append(Transform3D(b.scaled(Vector3(sc,h,sc)),Vector3(x+cos(a)*r,root_y+h*.5,z+sin(a)*r)))

## Things that move on their own: leaves off the bank trees, a pair of kites
## circling the bend (the place's name), dragonflies over the margins and
## carp and crucian rolling in the pool.
func life():
	drift('leaves',Vector3(0,4,-8),Vector3(34,2,30),70,{
		'color_a':Color('8f8a34'),'color_b':Color('b6913c'),'fall_height':10.0,'fall_speed':.4,'size':.055})
	drift('motes',Vector3(0,1.2,4),Vector3(18,1,12),40,{'blink':0.0,'color':Color('fff4d6'),'size':.018,'wander':.9,'rise':.3,'strength':.45})
	flock(Vector3(0,26,-14),24,2,2.2,Color('8b6b4a'),Color('2e2620'),1.6)
	fish_rises(scan_rise_spots(60,2.5,-1.0),8.0,.25,Color('6a6450'))
