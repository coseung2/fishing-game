extends 'res://maps/MapBase.gd'
## 산빛 저수지: the original map. Its terrain, pier, lodge and forest are unchanged.
## Weather is local to this Reservoir, with fixed Compatibility shaders.
## Fog affects the visible background, not the sky's radiance cubemap.
enum WeatherField {
	FOG, FOG_COLOR, FOG_SKY_AFFECT, AMBIENT, AMBIENT_ENERGY, SUN, SUN_ENERGY
}

const _WEATHER_LABELS := ["맑음", "노을", "아침 안개"]
const _WEATHER_SECONDS := 3.0
const _WEATHER_TIME_EPS := 1e-9
# Ambient and sun scaled with the clear base (ambient .73 -> .5, sun
# 1.04 -> 1.2), so dusk and mist keep their tuned balance against it
# instead of washing back to the old milky fill.
const _WEATHER_LOOKS := [
	[.0073, Color("b39b84"), .58, Color("d6c8bb"), .47, Color("ffbd7c"), 1.08],
	[.019, Color("b8c9ce"), .91, Color("d7e3e6"), .49, Color("f0f3f1"), .72]
]
var _weather_mode := 0
var _weather_epoch := 0
var _weather_play_epoch := -1
var _weather_elapsed := 0.0
var _weather_transition := false
var _weather_aquarium := false
var _weather_retired := false
var _weather_return_mode := 0
var _weather_clear: Array = []
var _weather_from: Array = []
var _weather_to: Array = []
var _weather_sample: Array = []
var _weather_world: WorldEnvironment
var _weather_env: Environment
var _weather_sky: Sky
var _weather_sky_material: ShaderMaterial
var _weather_water: ShaderMaterial
var _weather_water_shader: Shader

func shore(x,z):
	return Vector2(x,z).length()-37+noise.get_noise_2d(x,z)*minf(9,absf(x)*.83)
func height(x,z):
	var d = shore(x,z)
	var h = minf(d*.24,1.25)+maxf(0,d-8)*(.13+.15*noise.get_noise_2d(x*.43,z*.43))+maxf(0,d-29)*(.21+.18*sin(x*.06)+noise.get_noise_2d(x*.32,z*.32)*.33)
	h += smoothstep(4,21,d)*noise.get_noise_2d(x*2,z*2)*1.8
	return lerpf(h,.57,1-smoothstep(0,4,maxf(absf(x-4)-8,absf(z-42)-4)))
func terrain():
	noise.seed = 1287
	noise.frequency = .061
	if scanned and _terrain_scan(): return
	var st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in range(241):
		for i in range(241):
			var x = i-120
			var z = j-120
			var d = shore(x,z)
			var c = Color('607148').lerp(Color('a48b68'),1-smoothstep(.9,2.2,absf(d-5+sin(x*.3))))
			if d<2: c=Color('9d8465')
			if d>23: c=Color('414e4f')
			var ao = .68+.23*noise.get_noise_2d(x*6,z*6)+_build_randf()*.14
			if absf(x-8)<4.6 and absf(z-42)<4: ao*=.5
			st.set_color(c.lerp(Color.WHITE,.55)*ao)
			st.add_vertex(Vector3(x,height(x,z),z))
			if i>0 and j>0:
				var t = j*241+i
				for v in [t-242,t-241,t,t-242,t,t-1]: st.add_index(v)
	st.generate_normals()
	var mat = StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.albedo_texture=preload('res://nature/forest_floorDiffuse.webp')
	mat.normal_enabled=true
	mat.normal_texture=preload('res://nature/forest_floornor_gl.webp')
	mat.uv1_triplanar=true
	mat.uv1_world_triplanar=true
	mat.uv1_scale=Vector3.ONE*.25
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var land = draw_mesh(self,st.commit(),Vector3.ZERO,mat)
	land.create_trimesh_collision()
	for child in land.get_children():
		if child is StaticBody3D: child.set_meta(&"footstep_surface",&"soil")

## Photoreal tier: scanned forest floor and pebble bank, chosen per vertex by
## ground_color's alpha (1 forest floor, 0 pebbles), with the baked height AO.
func _terrain_scan()->bool:
	var land=scan_ground(240,1.0,'forest_leaves_02','dry_river_pebbles',.3,.34,.55)
	if land==null: return false
	for child in land.get_children():
		if child is StaticBody3D: child.set_meta(&"footstep_surface",&"soil")
	return true

## Photoreal ground tint and main/alt mask: leaf litter under the forest, a
## pebble bank that darkens wet toward the water, and the trodden ring path.
## The web terrain authors its own vertex colours in terrain().
func ground_color(x,z)->Color:
	var d=shore(x,z)
	var n=noise.get_noise_2d(x*2.3+17.0,z*2.3-9.0)
	var wob=noise.get_noise_2d(x*1.1-5.0,z*1.1+23.0)
	var mottle=.86+.16*n
	# Forest floor: leaf litter with mossier patches, darkening up the slope
	# into the shaded wooded rim.
	var forest=Color(.88,.90,.88)*mottle
	var moss=smoothstep(.15,.85,noise.get_noise_2d(x*.7+50.0,z*.7+8.0))
	forest=forest.lerp(Color(.55,.68,.52),moss*.44)
	var up=smoothstep(20.0,34.0,d+wob*3.0)
	forest=forest.lerp(Color(.21,.27,.24),up*.95)
	# Trodden ring path round the basin (d ~ 5 m).
	var path=1.0-smoothstep(.7,1.9,absf(d-5.0+sin(x*.3)*.8+wob*.7))
	var trail=Color(.80,.80,.78)*mottle
	# Pebble bank: dry at the top, damp dark, a saturated wet film at the
	# waterline and a darker bed below it.
	var bank=1.0-smoothstep(1.1,2.7,d+wob*1.0)
	var dry=Color(.74,.80,.86)*mottle
	var damp=1.0-smoothstep(.6,2.2,d)
	var wet=1.0-smoothstep(-.15,.85,d)
	var k=lerpf(1.0,.72,damp)*lerpf(1.0,.67,wet)
	if d<0.0: k*=lerpf(.44,.72,smoothstep(-5.0,0.0,d))
	var pebble=dry*k
	var tint=forest.lerp(pebble,clampf(bank,0.0,1.0))
	tint=tint.lerp(trail,path*(1.0-clampf(bank,0.0,1.0)))
	return Color(tint.r,tint.g,tint.b,clampf(1.0-maxf(bank,path),0.0,1.0))

func pier():
	solid(Vector3(0,.33,31),Vector3(3,.49,16),&"wood")
	for j in range(64):
		var z = 38.87-j*.25
		box(Vector3(0,.49,z),Vector3(3,.17,.238),_build_pick(['855841','704d3b','80543b','936447']))
	var mossy=[]
	for side in [-1,1]:
		box(Vector3(side*1.27,.29,31),Vector3(.16,.25,16),'432e27')
		for j in range(6):
			var p = Vector3(side*1.38,.52,23.3+3*j)
			var pole=CylinderMesh.new()
			pole.height=1.76
			pole.top_radius=.081
			pole.bottom_radius=.102
			pole.radial_segments=12
			pole.rings=1
			draw_mesh(self,pole,p,material('51362a'))
			solid(p,Vector3(.18,1.76,.18))
			for dy in [.6,.79]:
				var band=CylinderMesh.new()
				band.height=.048
				band.top_radius=.091
				band.bottom_radius=.091
				band.radial_segments=12
				draw_mesh(self,band,p+Vector3.UP*dy,material('373632'))
			if scanned: mossy.append(Transform3D(Basis(),p+Vector3(0,-.42,0)))
			if j<5:
				solid(p+Vector3(0,.63,1.5),Vector3(.075,.11,3))
				var rope=ImmediateMesh.new()
				rope.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
				for k in 14:
					for n in 5:
						for pt in [Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.ZERO,Vector2.ONE,Vector2.DOWN]:
							var t=(k+pt.x)/14.
							var angle=(n+pt.y)*TAU/5.
							rope.surface_set_normal(Vector3(cos(angle),sin(angle),0))
							rope.surface_add_vertex(Vector3(.018*cos(angle),.69-.27*sin(t*PI)+.018*sin(angle),3*t))
				rope.surface_end()
				draw_mesh(self,rope,p,material('6b5034'))
	if scanned and not mossy.is_empty():
		# Wet algae and moss round the piles at the waterline.
		var ring=CylinderMesh.new()
		ring.top_radius=.104
		ring.bottom_radius=.118
		ring.height=.34
		ring.radial_segments=12
		ring.rings=1
		batch(ring,mossy,Fidelity.scan_material('mossy_rock',2.2,Color('46543c')))
func lodge():
	box(Vector3(8,.56,42),Vector3(7,.18,6),'634838',true,&"wood")
	for side in [-1,1]:
		box(Vector3(8,2,42+side*2.94),Vector3(7,2.9,.15),'855139',true)
		box(Vector3(4.6,2,42+side*1.99),Vector3(.2,2.9,1.98),'72422a',true)
		box(Vector3(8+side*1.97,4.13,42),Vector3(4.46,.19,7.4),'2a383c').rotation.z = -side*.42
		for j in range(3):
			var p = Vector3(5.9+j*2.09,2.16,42+side*3.04)
			box(p,Vector3(1.42,1.31,.04),'ffcf80')
			for k in [-1,0,1]:
				box(p+Vector3(.72*k,0,side*.04),Vector3(.075,1.4,.08),'352b28')
				box(p+Vector3(0,k*.65,side*.04),Vector3(1.51,.075,.08),'352b28')
	box(Vector3(11.4,2,42),Vector3(.2,2.9,6),'6b4836',true)
	box(Vector3(8,3.53,42),Vector3(7,.23,6),'49352d',true)
	for j in range(9): box(Vector3(8,3.69+j*.16,42),Vector3(6.8-j*.75,.17,6),'72422a')
	box(Vector3(9.6,1.03,42),Vector3(1.5,.85,3.2),'614535',true)
	box(Vector3(9.6,1.98,42),Vector3(1.36,1.04,3.1),'326773')
	box(Vector3(9.6,2.54,42),Vector3(1.5,.08,3.25),'ffcf80')
	var bulb = OmniLight3D.new()
	bulb.position = Vector3(7,2.9,42)
	bulb.light_color = Color('ffbd75')
	bulb.omni_range = 3.0 if scanned else 6
	if scanned: bulb.light_energy = .28
	add_child(bulb)
func forest():
	if scanned:
		_forest_scan()
		return
	var near=[]
	var far=[]
	var reeds=[]
	for i in range(3650):
		var x=_build_randf_range(-107,107)
		var z=_build_randf_range(-107,107)
		var d=shore(x,z)
		if d<1.4 or absf(d-5)<2 or (absf(x-4)<10 and absf(z-41)<6): continue
		var h=_build_randf_range(4.0,13.2)
		var p=Vector3(x,height(x,z)-.44,z)
		var tr=Transform3D(Basis(Vector3.UP,_build_randf()*TAU).scaled(Vector3.ONE*h),p)
		if d<36:
			near.append(tr)
			solid(p+Vector3.UP*2,Vector3(.34,5,.34))
		else: far.append(tr)
	var bark=CylinderMesh.new()
	bark.bottom_radius=.021
	bark.top_radius=.009
	bark.height=.5
	bark.radial_segments=7
	bark.rings=0
	var trunks=[]
	for tr in near: trunks.append(tr.translated_local(Vector3.UP*.25))
	batch(bark,trunks,material('51362a'))
	var sheet=ShaderMaterial.new()
	sheet.shader=preload('res://Crown.gdshader')
	sheet.set_shader_parameter('foliage',preload('res://nature/trees.webp'))
	for kind in 4:
		var st=SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for j in 3:
			var a=j*PI/3
			for uv in [Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.ZERO,Vector2.ONE,Vector2.DOWN]:
				st.set_uv(Vector2((kind+.01+.98*uv.x)/4,uv.y))
				st.set_normal(Vector3(cos(a),0,sin(a)).cross(Vector3.UP))
				st.add_vertex(Vector3(cos(a)*(uv.x-.5)*.57,1.-uv.y,sin(a)*(uv.x-.5)*.57))
		var group=[]
		var all=near+far
		for i in range(kind,all.size(),4): group.append(all[i])
		batch(st.commit(),group,sheet)
	var stone=StandardMaterial3D.new()
	stone.albedo_texture=preload('res://nature/rocky_terrain_02Diffuse.webp')
	stone.normal_enabled=true
	stone.normal_texture=preload('res://nature/rocky_terrain_02nor_gl.webp')
	stone.uv1_world_triplanar=true
	stone.uv1_triplanar=true
	stone.albedo_color=Color('897e70')
	var rocks=[]
	for i in 1800:
		var a=_build_randf()*TAU
		var point=Vector3(sin(a),0,cos(a))*_build_randf_range(29,47)
		if absf(shore(point.x,point.z))>1.7 or (absf(point.x)<3 and point.z>0): continue
		point.y=height(point.x,point.z)-.09
		var r=.08+pow(_build_randf(),3)*.69
		rocks.append(Transform3D(Basis(Vector3.UP,a*13).scaled(Vector3(1.3,.7,1)*r),point))
	var rock=SphereMesh.new()
	rock.radial_segments=8
	rock.rings=4
	batch(rock,rocks,stone)
	for i in 5400:
		var a=_build_randf()*TAU
		var p=Vector3(sin(a),0,cos(a))*_build_randf_range(31,49)
		var d=shore(p.x,p.z)
		if absf(p.x)<2.2 or d<-.48 or d>2.2 or (p.x<14 and p.z>38 and p.x>0): continue
		p.y=height(p.x,p.z)
		for j in 4:
			var b=Basis(Vector3.UP,_build_randf()*TAU)*Basis(Vector3.RIGHT,_build_randf()*.54)
			reeds.append(Transform3D(b.scaled(Vector3.ONE*_build_randf_range(.46,1.45)),p+Vector3(_build_randf()*.4,.25,0)))
	var blade=CylinderMesh.new()
	blade.radial_segments=3
	blade.rings=0
	blade.top_radius=0
	blade.bottom_radius=.026
	blade.height=1
	batch(blade,reeds,material('908147'))
## Photoreal tier: baked impostor crowns on the same forested rim, mossy
## stones along the waterline and layered reeds that follow the bank from
## the shallows up to the forest edge, leaving the pier and its casting lane
## clear.
func _forest_scan():
	_scan_trees()
	_scan_rocks()
	_scan_reeds()
	_scan_kit()

## Photoreal tier: the nature kit (maps/photoreal/NatureKit.gd) on the bank.
## Real reed and cattail clumps stand in the shallows along the waterline,
## tussocks and ferns cover the bank behind them, a few big mossy boulders sit
## half in the water, logs and stumps lie at the forest edge, and solid pines
## and oaks stand in front of the billboard forest, all swaying in the
## evening breeze. The pier, its casting lane, the lodge and the ring path
## stay clear. It has its own random stream, so nothing else here moves.
## Where _scan_rocks sets its mossy landmark boulders, as angles round the
## shore; the kit's boulders keep clear of them.
const LANDMARK_ROCKS:=[.62,1.15,1.72,2.25,2.85,-.7,-1.25,-1.9,-2.5,-3.05,.95,-2.15]

func _scan_kit():
	var kit=load('res://maps/photoreal/NatureKit.gd')
	if kit==null or not kit.has('reeds'): return
	var rng=RandomNumberGenerator.new()
	rng.seed=20261219
	var clear=func(x:float,z:float,margin:float)->bool:
		return not ((absf(x)<3.8+margin and z>20.0-margin) or (absf(x-4)<10.5+margin and absf(z-42)<5.2+margin))
	var path=func(x:float,z:float)->bool:
		return absf(shore(x,z)-5.0+sin(x*.3)*.8)<1.6
	# Cover as MultiMeshes: [piece, shore distance from, to, how many, scale from, to].
	for row in [['reeds',-.9,.5,170,.55,.95],['reeds_b',-.7,.7,150,.55,.9],
			['tussock',.8,3.6,190,.7,1.15],['fern',6.5,13.0,130,.8,1.3],['grass',1.2,3.4,160,.9,1.4]]:
		var m:Array=kit.mesh(row[0])
		if m.is_empty(): continue
		var poses=[]
		var tries=0
		while poses.size()<row[3] and tries<row[3]*40:
			tries+=1
			var a=rng.randf()*TAU
			var r=rng.randf_range(28.0,58.0)
			var x=sin(a)*r
			var z=cos(a)*r
			var d=shore(x,z)
			if d<row[1] or d>row[2] or not clear.call(x,z,1.0) or path.call(x,z): continue
			var s=rng.randf_range(row[4],row[5])
			var b=Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3.ONE*s)
			poses.append(Transform3D(b,Vector3(x,height(x,z)-.06,z))*m[1])
		var node=batch(m[0],poses,null)
		node.visibility_range_end=140.0
		node.visibility_range_end_margin=10.0
		if row[0]=='grass': node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Boulders half in the water, wet to the splash line.
	var stones=['boulder_moss','boulder_wet','slab_moss']
	var landmarks=[]
	for a in LANDMARK_ROCKS: landmarks.append(_shore_point(a,.05))
	for i in 14:
		for t in 30:
			var at=_shore_point(rng.randf()*TAU,rng.randf_range(-.7,.9))
			if not clear.call(at.x,at.z,2.0): continue
			var tall=rng.randf_range(.9,1.9)
			var near=false
			for mark in landmarks: near=near or Vector2(mark.x-at.x,mark.z-at.z).length()<2.5+tall*.6
			if near: continue
			var rock=kit.piece(stones[i%3],tall)
			if rock==null: break
			rock.rotation.y=rng.randf()*TAU
			# Sunk by an eighth of its height, whatever its shape.
			rock.position=Vector3(at.x,height(at.x,at.z)-.12*tall,at.z)
			add_child(rock)
			kit.wet(rock,0.0,.3)
			for mesh in rock.find_children('*','MeshInstance3D',true,false): mesh.visibility_range_end=160.0
			break
	# Deadwood at the forest edge, and real trees in front of the billboards:
	# [piece, how many, shore distance from, to, size from, to, tree].
	for row in [['log',10,6.5,16.0,.8,1.1,false],['stump',8,6.5,16.0,1.0,1.6,false],
			['pine',16,7.0,20.0,9.0,14.0,true],['oak',7,13.0,26.0,10.0,14.0,true]]:
		var placed=0
		var tries=0
		while placed<row[1] and tries<row[1]*60:
			tries+=1
			var a=rng.randf()*TAU
			var r=rng.randf_range(36.0,66.0)
			var x=sin(a)*r
			var z=cos(a)*r
			var d=shore(x,z)
			if d<row[2] or d>row[3] or not clear.call(x,z,4.0 if row[6] else 1.5) or path.call(x,z): continue
			# Trees by height in metres, deadwood by a factor of its own size.
			var tall=rng.randf_range(row[4],row[5])
			if not row[6]: tall*=kit.height_of(row[0])
			var node=kit.piece(row[0],tall)
			if node==null: break
			node.rotation.y=rng.randf()*TAU
			node.position=Vector3(x,height(x,z)-.25,z)
			if row[0]=='log': _lay_log(node,x,z,float(kit.kit().pieces.log.max[0]))
			elif row[0]=='stump': _seat_stump(node,x,z,float(kit.kit().pieces.stump.max[0]))
			add_child(node)
			for mesh in node.find_children('*','MeshInstance3D',true,false):
				mesh.visibility_range_end=260.0 if row[6] else 120.0
			if row[6]: solid(node.position+Vector3.UP*2,Vector3(.5,5,.5))
			placed+=1
	for mat in kit.foliage_materials(): windy(mat)

## A log lies along the bank: both ends on the ground, tilted between them,
## and let down where the ground dips under its middle (by up to most of its
## radius, so it never floats). half is its baked half length along x.
func _lay_log(node:Node3D,x:float,z:float,half:float)->void:
	var reach=half*node.scale.x
	var along=Basis(Vector3.UP,node.rotation.y)*Vector3.RIGHT
	var ground=func(t:float)->float: return height(x+along.x*t*reach,z+along.z*t*reach)
	var a=ground.call(-1.0)
	var b=ground.call(1.0)
	var drop=0.0
	for t in [-.5,0.0,.5]: drop=maxf(drop,lerpf(a,b,(t+1.0)*.5)-ground.call(t))
	node.rotation.z=atan2(b-a,2.0*reach)
	node.position.y=(a+b)*.5-minf(drop,.25*node.scale.y)-.05*node.scale.y

## A stump sits on the lowest ground under its rim. radius is its baked one.
func _seat_stump(node:Node3D,x:float,z:float,radius:float)->void:
	var r=radius*node.scale.x
	var low=height(x,z)
	for k in 6: low=minf(low,height(x+cos(k*TAU/6.0)*r,z+sin(k*TAU/6.0)*r))
	node.position.y=low-.04*node.scale.y

func _scan_trees():
	var groups=[[],[],[],[]]
	for i in 5200:
		var x=_build_randf_range(-120,120)
		var z=_build_randf_range(-120,120)
		var d=shore(x,z)
		if d<2.1 or absf(d-5)<2.1 or (absf(x-4)<10 and absf(z-41)<6) or (absf(x)<3.6 and z>20): continue
		var h=_build_randf_range(5.0,13.5)
		var rot=_build_randf()*TAU
		var p=Vector3(x,height(x,z)-.35,z)
		var pick=_build_randf()
		if d>25.0: pick-=.10
		var kind=0
		if pick<.30: kind=0
		elif pick<.56: kind=2
		elif pick<.80: kind=1
		else: kind=3
		# Mixed broadleaves stand inland; the bank keeps pines and firs.
		if d<13.0 and (kind==1 or kind==3): kind=2 if pick<.5 else 0
		groups[kind].append(Transform3D(Basis(Vector3.UP,rot).scaled(Vector3.ONE*h),p))
		if d<36: solid(p+Vector3.UP*2,Vector3(.34,5,.34))
	var tints=[Vector3(.72,.84,.80),Vector3(.80,.86,.74),Vector3(.66,.80,.78),Vector3(.80,.86,.72)]
	for k in 4:
		if not groups[k].is_empty(): crowns(groups[k],tints[k],[k],'51362a')
	# A denser belt along the basin rim and straight along its edge so the
	# terrain's boundary ridge reads as wooded mountain rather than bare ground.
	var rim=[[],[],[],[]]
	for i in 1500:
		var x=_build_randf_range(-120,120)
		var z=_build_randf_range(-120,120)
		if maxf(absf(x),absf(z))<106.0: continue
		var h=_build_randf_range(6.0,14.0)
		var pick=_build_randf()
		var kind=0 if pick<.34 else (2 if pick<.64 else (1 if pick<.84 else 3))
		rim[kind].append(Transform3D(Basis(Vector3.UP,_build_randf()*TAU).scaled(Vector3.ONE*h),Vector3(x,height(x,z)-.35,z)))
	for side in 4:
		for k in 180:
			if _build_randf()<.06: continue
			var t=-120.0+k*1.34+_build_randf_range(-.6,.6)
			var x=t
			var z=-119.6
			if side==1: z=119.6
			elif side==2: x=-119.6; z=t
			elif side==3: x=119.6; z=t
			var pick2=_build_randf()
			var kind2=0 if pick2<.40 else (2 if pick2<.76 else (1 if pick2<.92 else 3))
			var h2=_build_randf_range(7.0,14.0)
			rim[kind2].append(Transform3D(Basis(Vector3.UP,_build_randf()*TAU).scaled(Vector3.ONE*h2),Vector3(x,height(x,z)-.35,z)))
	for k in 4:
		if not rim[k].is_empty(): crowns(rim[k],tints[k],[k],'51362a')

func _scan_rocks():
	var shapes=[]
	for k in 3: shapes.append(RockKitScan.rock(900+k,.24,.16,3,true))
	var groups=[[],[],[]]
	for i in 560:
		var a=_build_randf()*TAU
		var r=_build_randf_range(33.0,45.5)
		var x=sin(a)*r
		var z=cos(a)*r
		var d=shore(x,z)
		if d<-1.2 or d>3.4: continue
		if (absf(x)<3.6 and z>20) or (absf(x-4)<10 and absf(z-41)<6): continue
		var s=.06+pow(_build_randf(),2.2)*.8
		var p=Vector3(x,height(x,z)+s*.26,z)
		groups[i%3].append(Transform3D(Basis(Vector3.UP,_build_randf()*TAU).scaled(Vector3(s*1.35,s*.62,s)),p))
	var m=stone(Color('8a8378'))
	for k in 3:
		if not groups[k].is_empty(): batch(shapes[k],seated(groups[k],.16),m)
	# A few mossy boulders sitting on the bank as landmarks.
	var models=['rock_moss_set_01','rock_moss_set_02','boulder_01']
	for a in LANDMARK_ROCKS:
		var at=_shore_point(a,_build_randf_range(-.25,.35))
		if (at.z>20 and absf(at.x)<5) or (absf(at.x-4)<11 and absf(at.z-42)<6): continue
		scenery(models[(int(absf(a)*10.0))%3],Vector3(at.x,height(at.x,at.z),at.z),_build_randf_range(1.1,2.4),_build_randf()*TAU,85)

func _shore_point(a:float,target:float)->Vector3:
	var lo=24.0
	var hi=52.0
	for k in 26:
		var mid=(lo+hi)*.5
		if shore(sin(a)*mid,cos(a)*mid)<target: lo=mid
		else: hi=mid
	var r=(lo+hi)*.5
	return Vector3(sin(a)*r,0,cos(a)*r)

func _blade(p:Vector3,rot:float,lean:float,s:float)->Transform3D:
	return Transform3D((Basis(Vector3.UP,rot)*Basis(Vector3.RIGHT,lean)).scaled(Vector3.ONE*s),p+Vector3(0,.5*s,0))

func _tuft(list:Array,x:float,z:float,s:float,count:int,spread:=.28)->void:
	var rot=_build_randf()*TAU
	var lean=_build_randf()*.4
	for j in count:
		var px=x+_build_randf_range(-spread,spread)
		var pz=z+_build_randf_range(-spread,spread)
		var p=Vector3(px,height(px,pz)-.12,pz)
		list.append(_blade(p,rot+_build_randf_range(-.9,.9),lean+_build_randf()*.35,s*_build_randf_range(.72,1.15)))

func _scan_reeds():
	var lush=[]
	var gold=[]
	var sedge=[]
	var grass=[]
	for i in 8200:
		var a=_build_randf()*TAU
		var r=_build_randf_range(31.5,44.5)
		var x=sin(a)*r
		var z=cos(a)*r
		var d=shore(x,z)
		if d<-1.8 or d>6.2: continue
		if (absf(x)<3.8 and z>20) or (absf(x-4)<10.5 and absf(z-42)<5.2): continue
		if d<-0.35:
			if _build_randf()>.22: continue
			_tuft(lush,x,z,_build_randf_range(.65,1.25),2+int(_build_randf()*2.0))
		elif d<1.15:
			if _build_randf()<.45: _tuft(gold,x,z,_build_randf_range(.6,1.3),3)
			else: _tuft(lush,x,z,_build_randf_range(.7,1.55),3+int(_build_randf()*2.0))
		elif d<2.4:
			if _build_randf()<.5: _tuft(sedge,x,z,_build_randf_range(.35,.75),3)
			else: _tuft(grass,x,z,_build_randf_range(.22,.5),3)
		else:
			if absf(d-5.0+sin(x*.3)*.8)<1.25: continue
			if _build_randf()<.4: continue
			_tuft(grass,x,z,_build_randf_range(.18,.42),2+int(_build_randf()*2.0),.35)
	for item in [[lush,'3e4a26','6c6d44',.012,1.25,150.0,true],[gold,'665f36','978a5c',.011,1.05,150.0,true],
			[sedge,'48522c','79804c',.011,1.4,95.0,false],[grass,'3c4a2a','667040',.010,1.6,70.0,false]]:
		if item[0].is_empty(): continue
		var node=reeds(item[0],item[1],item[2],item[3],item[4])
		node.visibility_range_end=item[5]
		if not item[6]: node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

## Photoreal tier: an autumn evening over the reservoir, low warm sun from the
## west, long shade, clear air and still green water.
func _atmosphere_scan():
	weather({
		'horizon':Vector3(.92,.55,.28),'zenith':Vector3(.08,.15,.36),
		'cloud_light':Vector3(.92,.74,.54),'cloud_dark':Vector3(.26,.26,.40),'cover':Vector2(.38,.82),
		'ambient':Color('9fb4cc'),'ambient_energy':.74,
		'fog':.0036,'fog_color':Color('b1b7bd'),'sun_scatter':.20,'fog_sky':.05,
		'sun_angle':Vector3(-12,-62,0),'sun_color':Color('ffe4cc'),'sun_energy':1.10,
		'deep':Vector3(.028,.08,.085),'shallow':Vector3(.055,.105,.09),
		'reflect_far':Vector3(.66,.70,.72),'reflect_near':Vector3(.38,.43,.45),
		'murk':.9,'clarity':.8,'water_size':240.0,'shore_fade':1.1,'shore_foam':.22,
		'tonemap':Environment.TONE_MAPPER_FILMIC,'exposure':.98,'white':6.0,'bloom':.16,
	})
	# Wooded ridges beyond the basin's own rim, fading into the evening air.
	ridges(Vector3.ZERO,250.0,-PI*.92,PI*.92,84.0,'3a4744',.75,160,3.0)
	ridges(Vector3.ZERO,430.0,-PI*.9,PI*.9,158.0,'48586a',.6,160,9.0)

func _ready():
	_seed_construction(45678)
	if scanned:
		# A light evening breeze moves the crowns and the reeds on the desktop tier.
		set_wind(Vector2(.72,.68),.4)
	terrain()
	pier()
	lodge()
	forest()
	atmosphere()
	preload("res://assets/SetDressing.gd").new().place(self)

func atmosphere():
	if scanned:
		_atmosphere_scan()
		return
	var env=Environment.new()
	var world=WorldEnvironment.new()
	world.environment=env
	env.background_mode=Environment.BG_SKY
	env.sky=Sky.new()
	var sky=ShaderMaterial.new()
	sky.shader=preload('res://Clouds.gdshader')
	env.sky.sky_material=sky
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color('c3d2dc')
	env.ambient_light_energy=.5
	env.fog_enabled=true
	env.fog_density=.0042
	env.fog_light_color=Color('97abb4')
	env.fog_sun_scatter=0
	# Fog thickens the distance but leaves the sky its own blue: at 1 it
	# painted the whole sky the fog's grey, the milky veil over everything.
	env.fog_sky_affect=.3
	# A film curve rolls the highlights off like a camera instead of
	# clipping them flat, so the light reads as light, not as paint.
	env.tonemap_mode=Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure=1.18
	env.tonemap_white=6.0
	add_child(world)
	sun.rotation_degrees=Vector3(-32,72,0)
	sun.light_color=Color('ffe3ba')
	sun.light_energy=1.2
	sun.light_angular_distance=.25
	sun.shadow_enabled=true
	sun.directional_shadow_max_distance=48
	add_child(sun)
	var g=PlaneMesh.new()
	g.size=Vector2(110,110)
	var m=ShaderMaterial.new()
	m.shader=load('res://Water.gdshader')
	water=draw_mesh(self,g,Vector3.ZERO,m)

	water.layers=2
	water.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(reflection)
	reflection.size=Vector2i(640,360)
	reflection.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	reflection.add_child(mirror)
	mirror.cull_mask=1
	mirror.current=true
	m.set_shader_parameter('surface',reflection.get_texture())

	_weather_world=world
	_weather_env=env
	_weather_sky=env.sky
	_weather_sky_material=sky
	_weather_water=m
	_weather_water_shader=m.shader

func _sanbit_weather_owns_visuals() -> bool:
	return not _weather_retired and is_instance_valid(_weather_world) and _weather_world.get_parent()==self \
		and _weather_world.environment==_weather_env and _weather_env!=null \
		and _weather_env.sky==_weather_sky and _weather_sky!=null \
		and _weather_sky.sky_material==_weather_sky_material and _weather_sky_material!=null \
		and _weather_env.fog_enabled and _weather_env.fog_sun_scatter==0.0 \
		and is_instance_valid(sun) and sun.get_parent()==self and is_instance_valid(water) \
		and water.material_override==_weather_water and _weather_water!=null \
		and _weather_water.shader==_weather_water_shader and _weather_water_shader!=null

func _weather_capture_origin() -> bool:
	if not _sanbit_weather_owns_visuals() or RenderingServer.get_current_rendering_method()!="gl_compatibility":
		return false
	# Read the actual component values, including setter rounding, on accepted
	# retargets only. Never read/write or force default sky/water overrides.
	_weather_sample=[_weather_env.fog_density, _weather_env.fog_light_color, _weather_env.fog_sky_affect,
		_weather_env.ambient_light_color, _weather_env.ambient_light_energy, sun.light_color, sun.light_energy]
	if _weather_clear.is_empty():
		_weather_clear=_weather_sample.duplicate()
	return true

func _weather_write(slot: int, value: Variant) -> void:
	match slot:
		WeatherField.FOG: _weather_env.fog_density=value
		WeatherField.FOG_COLOR: _weather_env.fog_light_color=value
		WeatherField.FOG_SKY_AFFECT: _weather_env.fog_sky_affect=value
		WeatherField.AMBIENT: _weather_env.ambient_light_color=value
		WeatherField.AMBIENT_ENERGY: _weather_env.ambient_light_energy=value
		WeatherField.SUN: sun.light_color=value
		WeatherField.SUN_ENERGY: sun.light_energy=value

func _weather_disarm_play_epoch() -> void:
	_weather_epoch+=1
	_weather_play_epoch=-1

func _weather_forget_curve() -> void:
	_weather_transition=false
	_weather_elapsed=0.0
	_weather_from=[]
	_weather_to=[]

func _weather_restore_clear() -> void:
	_weather_forget_curve()
	if not _weather_clear.is_empty() and _sanbit_weather_owns_visuals():
		for i in _weather_clear.size():
			if _weather_sample[i]!=_weather_clear[i]:
				_weather_write(i,_weather_clear[i])
	_weather_clear=[]
	_weather_sample=[]

func _weather_start_curve(selected: int) -> bool:
	if not _weather_capture_origin():
		return false
	# Retarget from the exact last applied sample, not an old preset or wall clock.
	_weather_from=_weather_sample.duplicate()
	_weather_to=_weather_clear if selected==0 else _WEATHER_LOOKS[selected-1]
	_weather_elapsed=0.0
	_weather_transition=true
	_weather_mode=selected
	_weather_disarm_play_epoch()
	return true

## Ordinary K always blends. The explicitly requested Shift+K is an exact reset.
func cycle_sanbit_weather(reset: bool) -> String:
	if _weather_aquarium or not _sanbit_weather_owns_visuals() \
			or RenderingServer.get_current_rendering_method()!="gl_compatibility":
		return ""
	if reset:
		_weather_disarm_play_epoch()
		_weather_return_mode=0
		_weather_mode=0
		_weather_restore_clear()
		return _WEATHER_LABELS[0]
	var selected := (_weather_mode+1)%_WEATHER_LABELS.size()
	if not _weather_start_curve(selected):
		return ""
	_weather_return_mode=0
	return _WEATHER_LABELS[selected]

## A pause keeps the last visible sample and elapsed play time, not a live ticket.
func pause_sanbit_weather() -> void:
	if _weather_play_epoch>=0:
		_weather_disarm_play_epoch()

## Lake asks only when its own play camera/pointer/world have been revalidated.
func sanbit_weather_play_epoch() -> int:
	if _weather_retired or _weather_aquarium:
		return -1
	if _weather_return_mode>0:
		var remembered := _weather_return_mode
		_weather_return_mode=0
		if not _weather_start_curve(remembered):
			_weather_mode=0
	_weather_play_epoch=_weather_epoch
	return _weather_play_epoch

func advance_sanbit_weather(dt: float, epoch: int) -> void:
	if not _weather_transition or _weather_retired or _weather_aquarium or epoch<0 \
			or epoch!=_weather_play_epoch or epoch!=_weather_epoch or not is_finite(dt) or dt<=0.0:
		return
	if not _sanbit_weather_owns_visuals():
		retire_sanbit_weather()
		return
	_weather_elapsed=minf(_WEATHER_SECONDS,_weather_elapsed+dt)
	var done := _weather_elapsed>=_WEATHER_SECONDS-_WEATHER_TIME_EPS
	if done and _weather_mode==0:
		_weather_restore_clear()
		return
	var t := _weather_elapsed/_WEATHER_SECONDS
	var alpha := t*t*(3.0-2.0*t)
	for i in _weather_sample.size():
		var target: Variant = _weather_to[i]
		var value: Variant = target
		if not done:
			match i:
				WeatherField.FOG_COLOR,WeatherField.AMBIENT,WeatherField.SUN:
					var from_color: Color = _weather_from[i]
					var to_color: Color = target
					value=from_color.lerp(to_color,alpha)
				_:
					value=lerpf(float(_weather_from[i]),float(target),alpha)
		if value!=_weather_sample[i]:
			_weather_write(i,value)
			_weather_sample[i]=value
	if done:
		_weather_elapsed=_WEATHER_SECONDS
		_weather_transition=false
		_weather_from=[]
		_weather_to=[]

## Clear before switching the shared World3D to the aquarium camera. On return
## the valid play camera starts a new 3 s curve from actual Clear, not old time.
func set_sanbit_weather_aquarium(active: bool) -> void:
	if _weather_retired or active==_weather_aquarium:
		return
	_weather_disarm_play_epoch()
	_weather_aquarium=active
	if active:
		_weather_return_mode=_weather_mode
		_weather_restore_clear()

## The old map synchronously frees its resources immediately after this call.
## No callback or sampled write can reach the next world's instances.
func retire_sanbit_weather() -> void:
	_weather_disarm_play_epoch()
	_weather_retired=true
	_weather_mode=0
	_weather_return_mode=0
	_weather_forget_curve()
	_weather_clear=[]
	_weather_sample=[]

func cast_blocked(target:Vector3)->bool:
	return absf(target.x)<1.6 and target.z>22.7
func has_shop()->bool:
	return true
func indoor(at:Vector3)->bool:
	return abs(at.x-8)<3.5 and abs(at.z-42)<3
