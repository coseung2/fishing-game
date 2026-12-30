extends 'res://maps/MapBase.gd'
## 검은여 갯바위: a headland of black basalt on Jeju's south coast. The angler
## stands on a lava shelf at the tip of the point and casts into clear, deep
## blue water that drops away steeply from the rocks. Jagged black rocks
## crowd the waterline and the swell breaks white round them; offshore, wave-cut
## rocks (yeo) stand in rings of foam. Divers' floats bob off the point,
## cormorants fly low over the yeo, gulls ride the wind and two boats work the
## reef. Inland the lava rises in stepped shelves to fields closed by black
## dry-stone walls, a small white light marks the next point, and Hallasan's
## long slope and its parasitic cones fill the sky behind.

const RockKit=preload('res://maps/RockKit.gd')
const JejuSmallShapes=preload('res://maps/photoreal/jeju/JejuSmallShapes.gd')
const JejuSeaStacks=preload('res://maps/photoreal/JejuSeaStacks.gd')
const JejuOffshoreIslands=preload('res://maps/photoreal/JejuOffshoreIslands.gd')
const Timber=preload('res://maps/photoreal/Timber.gd')
const Mesher=preload('res://assets/AquariumMeshes.gd')

## The shelf at the point's tip, and how far the point reaches out to sea.
const LEDGE_TOP:=1.55
const POINT_Z:=-8.0
## 동쪽 해안길을 꺾는 주상절리 등성이 둘과 그 사이 돌 골목의 벽.
## x: 가운데, from/to: z 범위(from -INF 는 물가부터, to INF 는 첫 밭담까지),
## half: 반폭. 가운데선은 _ridge_x()처럼 함께 굽어 골목 폭이 유지된다.
## blocks: [이 z 까지, 높이] 4~7 m 덩어리. 낮은 덩어리와 높은 덩어리가 갈려
## 멀리서 윗선이 들쭉날쭉하다. swell: [쪽, z, 더하는 반폭, 길이] 바깥쪽만
## 불룩해진다(골목 안쪽 면은 그대로). steps: [쪽, z, 반길이] 두 단으로 무너져
## 내린 자리. 높은 덩어리 한가운데에만 두어야 위로 올라타지 못한다.
const RIDGES:=[
	{'x':22.8,'from':-INF,'to':23.0,'half':1.2,
		'blocks':[[6.0,2.0],[11.0,3.2],[15.5,2.2],[20.5,3.45],[INF,1.7]],
		'swell':[[-1,8.5,1.2,3.0],[-1,13.0,-.3,2.5],[-1,18.0,1.4,3.5]],
		'steps':[[-1,8.5,1.0],[-1,18.0,1.1]]},
	{'x':28.8,'from':13.0,'to':INF,'half':1.1,
		'blocks':[[18.0,3.3],[22.0,2.2],[27.0,3.1],[INF,1.9]],
		'swell':[[1,15.5,1.3,3.0],[1,20.5,-.2,2.0],[1,24.5,1.5,3.0]],
		'steps':[[1,15.5,1.0],[1,24.8,.7]]},
	{'x':52.0,'from':4.0,'to':INF,'half':1.2,
		'blocks':[[9.0,1.8],[15.0,3.4],[20.0,2.2],[26.0,3.0],[INF,2.0]],
		'swell':[[-1,12.0,1.4,3.5],[1,12.0,.6,3.0],[1,23.0,1.4,3.5],[-1,17.5,-.3,2.0]],
		'steps':[[-1,12.0,1.2],[1,23.3,.9]]},
]
## 두 단의 높이(풀밭에서, 기둥 단차 전).
const STEP_HIGH:=[.75,.4]
## 곰솔 한 그루의 가까운 모델이 버티는 거리(m). 도착 자리에서 75 m.
const LANDMARK_NEAR:=130.0
## 곰솔이 선 기둥 둔덕(동쪽 길의 목표): x, z, 반지름.
const MOUND:=Vector3(74.0,8.0,2.2)
## 등성이에서 부러져 누운 기둥: 등성이 번호, 어느 쪽(-1 서, 1 동), z, 방향, 길이, 반지름.
const FALLEN:=[[0,-1,6.5,.5,1.4,.27],[0,-1,15.0,2.1,.9,.24],[0,-1,19.5,1.2,1.2,.30],
	[2,-1,10.0,.9,1.3,.28],[2,1,8.0,2.4,1.0,.24],[2,1,19.0,.3,1.5,.30],[2,-1,23.5,1.7,.8,.22]]
## 골목과 통로: 여기에는 막는 돌과 나무를 두지 않는다.
const PASSAGES:=[Rect2(20,23,8,8),Rect2(23,11,6,20),Rect2(26,10,6,3),Rect2(29,27,5,7),Rect2(49,-5,6,9)]
## Rocks that break the surface offshore: x, z, radius.
const YEO:=[Vector3(-16,0,-34),Vector3(13,0,-40),Vector3(-31,0,-15),Vector3(27,0,-21)]
## Where the next point's light stands.
const LIGHT:=Vector3(-58,0,-4)
## Photoreal tier: how far loose rocks settle into the ground (part of height).
const SEAT:=.06
## Photoreal tier: 2K scans for the two boats' repeated flat wood, metal and
## painted hull colours (merged into look.paint in _ready; the look has no
## paint keys and the web tier keeps its flat materials).
const PAINTS={
	'f1efe8':{'scan':'green_metal_rust','scale':.8,'detail_only':true,'rough':.5,'metal':0.0},
	'8b8f8c':{'scan':'concrete_floor_02','scale':.9,'tint':1.0},
	'f4f2ec':{'scan':'green_metal_rust','scale':.7,'detail_only':true,'rough':.5,'metal':0.0},
	'd9d6cc':{'scan':'green_metal_rust','scale':.8,'detail_only':true,'rough':.5,'metal':.25},
	'2f5f9e':{'scan':'rusty_metal_02','scale':1.3,'tint':.85,'metal':0.0},
	'b83a33':{'scan':'rusty_metal_02','scale':1.3,'tint':.85,'metal':0.0},
}

## The island's lava wears a shader of its own: Basalt.gdshader is the harbour's
## walls and lighthouses as well, and what suits black rock blackens them.
func _lava_mat(tint:Color,wet_line:float,barnacle:float,lichen:float,scan:='',scale:=.5)->ShaderMaterial:
	var m:=RockKit.stone_material(tint,wet_line,barnacle,lichen,scan,scale)
	m.shader=load('res://maps/photoreal/JejuBasalt.gdshader')
	return m

func _init():
	super()
	walk_radius=80.0
	# The islands and Hallasan stand far past the usual view.
	view_far=5600.0

## The waterline's z: an irregular basalt coast with a headland at x=0 and a
## smaller one carrying the light to the west.
static func zs(x:float)->float:
	return 4.0*sin(x*.07)+2.5*sin(x*.19+1.0)-2.5*sin(1.0)+POINT_Z*exp(-pow(x/9.0,2.0))+absf(x)*.04-9.0*exp(-pow((x-LIGHT.x)/7.0,2.0))

static func coast(x:float,z:float)->float:
	# A ragged edge everywhere but the point itself, whose shelf stays put.
	return z-zs(x)+ragged(x*1.3,z*1.3)*1.4*smoothstep(7.0,14.0,absf(x))

## The actual waterline's z at x, ragged edge included (coast(x, z) == 0).
## The ragged term can bend coast() back on itself, so walk outward from
## zs(x) in 5 cm steps to the nearest sign change, then bisect it down to
## under a millimetre.
static func zline(x:float)->float:
	var z0:=zs(x)
	var c0:=coast(x,z0)
	if c0==0.0: return z0
	var step:=.05
	var lo:=z0
	var hi:=z0
	var found:=false
	for i in 120:
		for sgn in [1.0,-1.0]:
			var z:float=z0+sgn*step*(i+1)
			if signf(coast(x,z))!=signf(c0):
				lo=z-sgn*step
				hi=z
				found=true
				break
		if found: break
	if not found: return z0
	for i in 24:
		var mid:=(lo+hi)*.5
		if signf(coast(x,mid))==signf(coast(x,lo)): lo=mid
		else: hi=mid
	return (lo+hi)*.5

## Signed distance to the nearest offshore rock's rim, positive on the rock.
static func yeo(x:float,z:float)->float:
	var best:=-INF
	for r in YEO:
		best=maxf(best,3.2-Vector2(x-r.x,z-r.z).length())
	return best

func shore(x,z):
	return maxf(coast(x,z),yeo(x,z))

## How much of the shelf at the tip of the point covers (x, z): 1 on the
## shelf, 0 off it, with a broken, irregular edge.
func shelf(x:float,z:float)->float:
	var ragged:=noise.get_noise_2d(x*1.1,z*1.1)*1.3
	var across:=1.0-smoothstep(4.0+ragged,6.5+ragged,absf(x))
	var along:=1.0-smoothstep(1.5+ragged,4.0+ragged,z-POINT_Z-3.5)
	return across*along

## How far below the paving the cracks' floor sits (a cell's lowest top
## corner and its bevel stay at least 10 cm above it).
const GAP_DROP:=.19

func _edge_cut_at(x:float,z:float)->float:
	# Inland turf fraction where the columns stop and the soil band begins.
	return clampf(.20+.08*noise.get_noise_2d(x*7.2+55.0,z*7.2-17.0),.12,.28)

func _gap_floor(x:float,z:float)->float:
	# Black-grey sand, a little uneven, under the columns; the shader adds
	# the gravel and the pools. Inside the exposed soil band the floor climbs
	# to the column rim and the lawn (within 1-2 cm) so the grass edge is a
	# continuous ramp, never a recessed trench.
	var rough:=.010*noise.get_noise_2d(x*6.0,z*6.0)+.005*noise.get_noise_2d(x*17.0,z*17.0)
	var cut:=_edge_cut_at(x,z)
	# Raise the floor both inside the cut band and anywhere close inland from
	# the shore, so an isolated missing head or noisy turf lobe near the grass
	# can never expose a recessed trench beside the lawn.
	var ramp:=maxf(smoothstep(cut-.30,cut-.02,_turf(x,z)),smoothstep(6.0,9.2,coast(x,z)))
	# Past the last heads it dips under the lawn, which grows out over it along
	# a wandering line rather than ending at the edge of a mesh.
	var under:=.13*smoothstep(.56,.86,_turf(x,z)+.16*noise.get_noise_2d(x*5.3+9.0,z*5.3)+.07*noise.get_noise_2d(x*19.0,z*19.0))
	return lerpf(drawn_height(x,z)-GAP_DROP+rough,drawn_height(x,z)-.012+rough*.4,ramp)-under

## Lower only what is drawn of the terrain under the rock strip: the ground's
## collision mesh was already made from the unlowered shape, so the walker's
## height does not change, while no rising ground ever clips a column head.
## Near the turf the lowering fades out, so the grass swallows the heads.
func _sink_rock_ground()->void:
	if _land==null or _land.mesh==null: return
	var arr:Array=_land.mesh.surface_get_arrays(0)
	var pts:PackedVector3Array=arr[Mesh.ARRAY_VERTEX]
	for i in pts.size():
		var p:=pts[i]
		if absf(p.x)>98.0 or p.z<-35.0 or p.z>45.0: continue
		if coast(p.x,p.z)<-.2:
			# Deepen the shallow shot right off the point (edge view): the light
			# seabed and rock feet there read as green translucent faces.
			var pd:=Vector2(p.x-3.5,p.z+8.6).length()
			var drop:=1.8*(1.0-smoothstep(.7,2.5,pd))
			if drop>0.01: pts[i].y-=drop
			continue
		var buried:=_turf(p.x,p.z)
		var m:=1.0-smoothstep(.44,.66,buried)
		if m<=0.0: continue
		pts[i]=Vector3(p.x,p.y-.32*m,p.z)
	arr[Mesh.ARRAY_VERTEX]=pts
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
	_land.mesh=mesh

## One continuous dark-grey floor under the whole rock strip, from the
## waterline up to where the turf takes over.
func _gap_keep(x:float,z:float)->float:
	if coast(x,z)<-.05 or _turf(x,z)>.985: return 0.0
	return 1.0

func height(x,z):
	var d:=coast(x,z)
	var rough:=noise.get_noise_2d(x*.6,z*.6)*.35+noise.get_noise_2d(x*2.1,z*2.1)*.08
	var y:=yeo(x,z)
	if d<0.0:
		# The rocks drop away steeply into deep, clear water.
		var bed:=-(1.2+minf(-d,22.0)*.62)+rough*1.5
		if y>-4.0:
			bed=maxf(bed,lerpf(bed,-.45,smoothstep(-4.0,0.6,y)))
		return bed
	# Lava benches rising inland in steps, ragged near the sea.
	var h:=.55+minf(d,4.0)*.25+maxf(0.0,d-4.0)*.09+maxf(0.0,d-30.0)*.12
	var step:=floorf(h/.7)*.7
	h=lerpf(h,step+.7*smoothstep(.55,1.0,fposmod(h/.7,1.0)),.55*smoothstep(2.0,8.0,d))
	h+=rough*smoothstep(0.0,6.0,d)*1.6
	return lerpf(h,LEDGE_TOP+rough*.04,shelf(x,z))

func ground_color(x,z)->Color:
	var d:=coast(x,z)
	var n:=noise.get_noise_2d(x*2.4,z*2.4)
	if d<0.0:
		# Under water: cool dark rock close in, pale sand pockets further out.
		# The tint stays cool green-grey so shallow water never turns warm/yellow.
		var bed:=Color('1b2723').lerp(Color('6f7a68'),smoothstep(7.0,22.0,-d)*(.5+.5*n))
		return Color(bed.r,bed.g,bed.b,0)
	var rock:=Color('1c1d20').lerp(Color('34363a'),smoothstep(.0,6.0,d))*(.92+.1*n)
	var grass:=Color('3f5a2a').lerp(Color('5b6c31'),.5+.5*n)
	var to_grass:=smoothstep(18.0,28.0,d+n*3.0) if not scanned else _turf(x,z)
	if scanned:
		# The scans carry their own colour: tint only lightly, darker low down.
		var shade:=lerpf(lerpf(.13,.17,smoothstep(.0,6.0,d)),.44,to_grass)*(.94+.08*n)
		var t:=Color(shade,shade,shade*1.05).lerp(Color(.60,.86,.40),to_grass)
		# A worn strip of dry straw and bare soil where the turf gives way to rock.
		# Rock -> fine gravel -> soil -> sparse dry grass -> lawn over 2-5 m.
		t=t.lerp(t*Color(.82,.80,.76),smoothstep(.02,.15,to_grass)*(1.-smoothstep(.20,.36,to_grass))*.90)
		t=t.lerp(t*Color(1.02,.86,.70),smoothstep(.20,.36,to_grass)*(1.-smoothstep(.46,.66,to_grass))*.95)
		t=t.lerp(t*Color(1.04,.95,.80),smoothstep(.46,.64,to_grass)*(1.-smoothstep(.72,.90,to_grass))*.65)
		return Color(t.r,t.g,t.b,to_grass)
	var c:=rock.lerp(grass,to_grass)
	return Color(c.r,c.g,c.b,to_grass)

func spawn()->Dictionary:
	return {'position':Vector3(0,LEDGE_TOP+.04,POINT_Z+4.6),'yaw':0.0,'pitch':-.16}
func reset_point()->Dictionary:
	return spawn()
func cast_blocked(target:Vector3)->bool:
	# The offshore rocks and the wash round them, and the rocks at the foot
	# of the coast that stand out of the water.
	if yeo(target.x,target.z)>-1.4: return true
	if _dry.has(Vector2i(roundi(target.x*2.0),roundi(target.z*2.0))): return true
	for r in _sea_rocks:
		if Vector2(target.x-r.x,target.z-r.z).length()<r.y: return true
	return false
func ambience()->Dictionary:
	return {'birds':-25.0,'wind':-15.0,'shore':-7.0,
		'birds_stream':'res://maps/audio/gulls.ogg','shore_stream':'res://maps/audio/surf.ogg'}

const Columns:=preload('res://maps/photoreal/Columns.gd')
const JejuColumns:=preload('res://maps/photoreal/JejuColumns.gd')
## Where a sea stack stands: x, z, radius, height.
const STACKS:=[[-47.0,-74.0,6.0,19.0],[63.0,-104.0,4.6,12.0]]
## Half-metre cells of sea a column stands dry in, where nothing can be cast.
var _dry:={}
## The sea the surf map covers, in half metres.
const SURF_X:=-140
const SURF_Z:=-224
const SURF_W:=284
const SURF_D:=252

## The height a column of the shore is broken off at: level with the shelf
## under the angler, down to the sea in steps before it, and along the rest of
## the coast on the benches the terrain has, some standing out in the swell.
## Clusters of columns break off in 24-48 cm steps: groups about two metres
## across, so the sides show and the paving is never one flat sheet.
func _group_top(x:float,z:float)->float:
	var g:=noise.get_noise_2d(x*8.3+73.0,z*8.3-11.0)
	return clampf(roundf(g*2.8),-2.0,2.0)*.24

func _column_top(x:float,z:float)->float:
	var d:=coast(x,z)
	var on:=shelf(x,z)
	# Columns run in under the turf; only the last strip by the grass edge is
	# left to soil and sand. The cutoff wanders with a finer noise so the edge
	# is a broken, lobed boundary rather than a drawn contour.
	var buried:=_turf(x,z)
	var edge_cut:=_edge_cut_at(x,z)
	# Where the columns stop, the missing heads expose the raised fine gravel
	# and soil band in a 2-5 m strip before the lawn takes over.
	if buried>edge_cut:
		return -INF
	if d>=0.0:
		# On land every cell is a head just over the drawn ground (whose
		# collision is the walker's floor), so no cell sinks under the terrain
		# mesh and the rock reads as one mass.
		return drawn_height(x,z)+.022+.005*sin(x*5.3+z*3.7)
	var edge:=LEDGE_TOP if on>.45 else maxf(1.06,1.38+noise.get_noise_1d(x*1.3+7.0)*.55)
	var h:=edge+.10+_group_top(x,z)+.10*sin(x*29.3+z*17.1)+.06*sin(x*61.0-z*43.0)
	# Rule: around the fishing/casting shelf edge no head stands more than
	# .45 m over the low apron beside it, so nothing blocks the sea view.
	if Vector2(x,z).distance_to(Vector2(16.0,-1.5)) < 4.8:
		h=minf(h,.55)
	if d>=-1.15: return maxf(h,1.02)
	# Wave-cut apron: tops step down in groups but stop above the swell
	# rather than lying as flat submerged slabs in the clear water.
	h-=.38*(floorf((-d-1.15)/.55)+1.0)
	# Keep only heads clearly above the water; the low submerged ones were the
	# green-brown teeth showing through the shallows from above.
	if d<-3.2 or h<.45: return -INF
	return h

# --- 동쪽 길의 주상절리 등성이 -------------------------------------------------
func _ridge_x(r:Dictionary,z:float)->float:
	# 첫 밭담에 닿는 뿌리에서는 굽이를 없애 밭 입구를 좁히지 않는다.
	var root:=smoothstep(0.0,4.0,_wall_z(0,r.x)-z)
	return r.x+(.5*sin(z*.42)+.2*sin(z*1.1))*root

## r 의 side(-1 서, 1 동)쪽 반폭.
func _half_on(r:Dictionary,side:float,z:float)->float:
	var wide:float=r.half
	for w:Array in r.swell:
		if w[0]==side: wide+=w[2]*(1.0-smoothstep(.45,1.0,absf(z-w[1])/w[3]))
	return clampf(wide,.9,2.6)

## side 쪽 (x, z)에 무너진 단이 있는가.
func _stepped(r:Dictionary,side:float,z:float,margin:float)->bool:
	for t:Array in r.steps:
		if t[0]==side and absf(z-t[1])<=t[2]+margin: return true
	return false

## (x, z)가 등성이(무너진 돌 포함)나 둔덕 발치에서 margin 안인가.
func _on_ridge(x:float,z:float,margin:float)->bool:
	if Vector2(x-MOUND.x,z-MOUND.y).length()<MOUND.z+margin: return true
	for r:Dictionary in RIDGES:
		if r.from==-INF:
			if coast(x,z)<-.4-margin: continue
		elif z<r.from-margin: continue
		var to:float=r.to if r.to!=INF else _wall_z(0,r.x)
		if z>to+margin: continue
		var off:=x-_ridge_x(r,z)
		var side:=1.0 if off>=0.0 else -1.0
		var reach:=_half_on(r,side,z)+(2.4 if _stepped(r,side,z,.8) else 0.0)
		if absf(off)<=reach+margin: return true
	return false

func _keep_out(x:float,z:float,margin:float)->bool:
	if _on_ridge(x,z,margin): return true
	for area:Rect2 in PASSAGES:
		if area.grow(margin).has_point(Vector2(x,z)): return true
	return false

static func _ridge_chance(cell:Vector2i,salt:int)->float:
	return fposmod(sin(float(cell.x*127+cell.y*311+salt*74))*43758.5453,1.0)

## 등성이 r 의 (x, z) 기둥이 부러진 높이. 밖이면 -INF. 큰 덩어리마다 높이가
## 다르고 안에서는 1.1 m 칸마다 조금씩 흩는다. 높은 덩어리에는 깊게 빠진
## 자리가 있고, steps 자리는 바깥으로 두 단 내려간다.
func _ridge_top(x:float,z:float,r:Dictionary)->float:
	if r.from==-INF:
		if coast(x,z)<-.4: return -INF
	elif z<r.from: return -INF
	var to:float=r.to if r.to!=INF else _wall_z(0,r.x)
	if z>to: return -INF
	var off:=x-_ridge_x(r,z)
	var side:=1.0 if off>=0.0 else -1.0
	var beyond:=absf(off)-(_half_on(r,side,z)-.25+.15*sin(z*2.7+x*1.3))
	if beyond>0.0:
		if beyond>1.35 or not _stepped(r,side,z,.25*sin(x*4.1+z*1.7)): return -INF
		# JejuColumns 가 머리마다 0~.25 m 단차를 더하므로 .1 낮춰 넘긴다.
		return drawn_height(x,z)+STEP_HIGH[0 if beyond<=.65 else 1]-.1
	# 덩어리 경계는 자로 긋지 않은 듯 어긋나게 한다.
	var high:=0.0
	var zz:=z+.45*sin(x*2.3+z*.4)
	for b:Array in r.blocks:
		high=b[1]
		if zz<b[0]: break
	var cell:=Vector2i(floori(x/1.1),floori(z/1.1))
	# 깊게 빠진 자리는 단에서 멀리만(가까우면 딛고 올라탄다).
	var notch:=high>=2.9 and not _stepped(r,-1.0,z,1.8) and not _stepped(r,1.0,z,1.8)
	high+=(_ridge_chance(cell,1)-.5)*.4
	if notch and _ridge_chance(cell,2)<.09: high=2.0+.2*_ridge_chance(cell,3)
	return drawn_height(x,z)+high-.1

## 등성이 발치: 해안 기둥 바닥이 없는 풀밭 쪽에 낮은 돌머리를 깔아 잇는다.
func _skirt_top(x:float,z:float,r:Dictionary)->float:
	if r.from!=-INF and z<r.from-.6: return -INF
	var to:float=r.to if r.to!=INF else _wall_z(0,r.x)
	var at:=x-_ridge_x(r,z)
	var side:=1.0 if at>=0.0 else -1.0
	var half:=_half_on(r,side,z)
	var off:=absf(at)
	if z>to+.6 or off<half-.25 or off>half+.45+.3*sin(z*3.3+x): return -INF
	if _column_top(x,z)!=-INF or _ridge_top(x,z,r)!=-INF: return -INF
	return drawn_height(x,z)+.03

func _mound_top(x:float,z:float)->float:
	var far:=Vector2(x-MOUND.x,z-MOUND.y).length()
	if far>MOUND.z+.2*sin(x*3.1+z*2.3): return -INF
	var cell:=Vector2i(floori(x/.9),floori(z/.9))
	return drawn_height(x,z)+lerpf(2.1,1.3,smoothstep(.6,MOUND.z,far))+.3*(_ridge_chance(cell,4)-.5)

func _ridge_foot(x:float,z:float)->float:
	return _column_foot(x,z)-.2

## 보이는 기둥 그대로가 충돌체다(투명 벽 없음). 면은 만든 배열에서 바로 읽어
## 렌더러에 되묻지 않는다. 만든 배열을 돌려준다.
func _ridge_body(part:String,area:Rect2,top:Callable,seed_value:int,rock:Material)->Array:
	var audit:Array=[]
	var arrays:Array=keep(part,func()->Array: return JejuColumns.shape(area,.56,top,_ridge_foot,seed_value,Callable(),audit))
	var seen:MeshInstance3D=Columns.put(self,arrays,rock)
	seen.name='JejuRidge_'+part
	var points:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
	var faces:=PackedVector3Array()
	for i:int in arrays[Mesh.ARRAY_INDEX]: faces.append(points[i])
	var shape:=ConcavePolygonShape3D.new()
	var face_shape:=CollisionShape3D.new()
	face_shape.shape=shape
	var body:=StaticBody3D.new()
	body.add_child(face_shape)
	seen.add_child(body)
	shape.set_faces(faces)
	return arrays

## 만든 기둥의 윗면 높이를 25 cm 칸마다 적는다(풀을 얹을 자리).
func _note_tops(tops:Dictionary,arrays:Array)->void:
	for p:Vector3 in arrays[Mesh.ARRAY_VERTEX]:
		var cell:=Vector2i(floori(p.x*4.0),floori(p.z*4.0))
		tops[cell]=maxf(tops.get(cell,-INF),p.y)

## 단 앞에 무너져 쌓인 기둥 토막. 큰 것은 단에, 작은 것은 풀밭까지 흩어진다.
func _rockfall(rock:Material)->void:
	var rng:=RandomNumberGenerator.new()
	rng.seed=8121
	var poses:=[[],[],[],[]]
	for r:Dictionary in RIDGES:
		for t:Array in r.steps:
			var side:float=t[0]
			for i in 18:
				var z:float=t[1]+rng.randf_range(-t[2]-.8,t[2]+.8)
				var beyond:=rng.randf_range(.25,2.4)
				var radius:=lerpf(.31,.14,beyond/2.4)*rng.randf_range(.85,1.2)
				var length:=rng.randf_range(.5,1.2)
				var x:=_ridge_x(r,z)+side*(_half_on(r,side,z)-.25+beyond)
				var step:=0.0
				if _stepped(r,side,z,0.0):
					if beyond<=.65: step=STEP_HIGH[0]
					elif beyond<=1.35: step=STEP_HIGH[1]
				var at:=Vector3(x,drawn_height(x,z)+step+radius*.55,z)
				var yaw:=rng.randf()*TAU
				var lie:=Basis(Vector3.UP,yaw)*Basis(Vector3.RIGHT,PI*.5+rng.randf_range(-.3,.3))
				var wide:=radius/.25
				var shaped:=lie*Basis.from_scale(Vector3(wide,length,wide))
				poses[i%4].append(Transform3D(shaped,at-lie.y*length*.5))
				# 단 위에 얹힌 토막은 그림만 둔다: 디딤돌이 되면 위로 올라탄다.
				if radius>=.22 and step==0.0: solid_at(Transform3D(Basis(Vector3.UP,yaw),at),Vector3(radius*1.6,radius*1.5,length*.9))
	for k in 4:
		var block:=ArrayMesh.new()
		block.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,keep('rockfall_%d'%k,func()->Array: return JejuColumns.block_mesh(760+k,1.0,.25,5+k%3)))
		batch(block,poses[k],rock)

## 굵은 덩어리 위와 빠진 틈의 억새, 그리고 뭍 쪽 끝을 묻는 풀. 충돌은 없다.
func _ridge_green(tops:Dictionary)->void:
	var rng:=RandomNumberGenerator.new()
	rng.seed=8122
	var silver:=[]
	var low:=[]
	for r:Dictionary in RIDGES:
		var from:float=r.from if r.from!=-INF else 4.0
		var to:float=r.to if r.to!=INF else _wall_z(0,r.x)
		# 윗면: 두세 군데씩 뭉쳐서.
		var z:=from+1.0
		while z<to-.5:
			z+=rng.randf_range(.5,1.3)
			var side:=-1.0 if rng.randf()<.5 else 1.0
			var x:=_ridge_x(r,z)+side*rng.randf_range(0.0,maxf(0.0,_half_on(r,side,z)-.5))
			if _half_on(r,side,z)<1.4 and rng.randf()<.5: continue
			for k in rng.randi_range(2,5):
				var px:=x+rng.randf_range(-.3,.3)
				var pz:=z+rng.randf_range(-.3,.3)
				var y:float=tops.get(Vector2i(floori(px*4.0),floori(pz*4.0)),-INF)
				if y<drawn_height(px,pz)+.3: continue
				# Only where the heads around stand as high: at a broken edge it would hang.
				var firm:=true
				for d:Vector2i in [Vector2i(1,0),Vector2i(-1,0),Vector2i(0,1),Vector2i(0,-1)]:
					if absf(tops.get(Vector2i(floori(px*4.0),floori(pz*4.0))+d,-INF)-y)>.3: firm=false
				if not firm: continue
				if rng.randf()<.65: silver.append(_tuft(rng,Vector3(px,y-.05,pz),.45,.95))
				else: low.append(_low_grass_pose_at(rng,Vector3(px,y-.05,pz)))
		# 뭍 쪽 끝: 흙과 풀에 묻힌 듯 발치를 덮는다.
		for i in 170:
			var pz:=rng.randf_range(to-3.2,to+1.8)
			var side:=-1.0 if rng.randf()<.5 else 1.0
			var px:=_ridge_x(r,minf(pz,to))+side*(_half_on(r,side,minf(pz,to))+rng.randf_range(-.3,1.1))
			if pz>to: px=_ridge_x(r,to)+rng.randf_range(-1.8,1.8)
			# 밭담 너머와 밭담 돌 속에는 심지 않는다.
			if pz>_wall_z(0,px)-.4: continue
			var at:=Vector3(px,drawn_height(px,pz),pz)
			if rng.randf()<.5: silver.append(_tuft(rng,at,.6,1.15))
			else: low.append(_low_grass_pose_at(rng,at))
		# 무너진 단 앞의 풀.
		for t:Array in r.steps:
			for i in 40:
				var side:float=t[0]
				var pz:float=t[1]+rng.randf_range(-t[2]-1.2,t[2]+1.2)
				var px:=_ridge_x(r,pz)+side*(_half_on(r,side,pz)+rng.randf_range(1.1,2.6))
				low.append(_low_grass_pose_at(rng,Vector3(px,drawn_height(px,pz),pz)))
	# The same tufts as on the turf around: thin reed blades stand white against the rock.
	var tufts=load('res://maps/photoreal/ScanCover.gd') if scanned else null
	if tufts!=null and tufts.ready(): tufts.spread(self,'meadow',silver,24.0,80.0)
	else: reeds(silver,'9c9a7a','e6e0c8',.02,.7)
	var wetland=load('res://maps/photoreal/Wetland.gd') if scanned else null
	if wetland!=null: wetland.batch_cover(self,'grass',low,114.0)
	else: reeds(low,'5d6f34','9aa15a')

## 마른 풀 한 포기. 발치가 원점이다.
func _tuft(rng:RandomNumberGenerator,foot:Vector3,small:float,big:float)->Transform3D:
	var size:=rng.randf_range(small,big)
	return Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3.ONE*size),foot)

func _low_grass_pose_at(rng:RandomNumberGenerator,foot:Vector3)->Transform3D:
	var wide:=rng.randf_range(.9,1.5)
	var b:=Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3(wide,rng.randf_range(.5,.9),wide))
	return Transform3D(b,foot-Vector3.UP*.02)

func _ridges()->void:
	var rock:=_lava_mat(Color('363739'),.55,1.0,.04,'dark_rock',.55)
	rock.set_shader_parameter('mirror_level',0.0)
	rock.set_shader_parameter('barnacles',1.0)
	rock.set_shader_parameter('drums',1.0)
	rock.set_shader_parameter('rust',.95)
	rock.set_shader_parameter('column_tone',1.0)
	var tops:={}
	for i in RIDGES.size():
		var r:Dictionary=RIDGES[i]
		var from:float=r.from if r.from!=-INF else -4.0
		var to:float=r.to if r.to!=INF else _wall_z(0,r.x)
		var area:=Rect2(r.x-4.6,from-.7,9.2,to-from+1.4)
		_note_tops(tops,_ridge_body('ridge_%d'%i,area,_ridge_top.bind(r),91+i,rock))
		var skirt:=keep('skirt_%d'%i,func()->Array: return JejuColumns.shape(area.grow(.6),.56,_skirt_top.bind(r),_ridge_foot,97+i)) as Array
		# 빈 배열은 메시가 될 수 없다(해안 기둥이 다 덮은 곳).
		if not (skirt[Mesh.ARRAY_VERTEX] as PackedVector3Array).is_empty(): Columns.put(self,skirt,rock)
	_rockfall(rock)
	_ridge_green(tops)
	var seat:=Rect2(MOUND.x-MOUND.z-.6,MOUND.y-MOUND.z-.6,2.0*(MOUND.z+.6),2.0*(MOUND.z+.6))
	_ridge_body('mound',seat,_mound_top,95,rock)
	# 부러져 누운 기둥. 누운 모양대로 충돌 상자를 둔다.
	for i in FALLEN.size():
		var f:Array=FALLEN[i]
		var r:Dictionary=RIDGES[f[0]]
		var length:float=f[4]
		var radius:float=f[5]
		var x:float=_ridge_x(r,f[2])+f[1]*(_half_on(r,f[1],f[2])+.95)
		var at:=Vector3(x,drawn_height(x,f[2])+radius*.7,f[2])
		var lie:=Basis(Vector3.UP,f[3])*Basis(Vector3.RIGHT,PI*.5)
		var block:=ArrayMesh.new()
		block.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,keep('fallen_%d'%i,func()->Array: return JejuColumns.block_mesh(700+i,length,radius,5+i%3)))
		var piece=draw_mesh(self,block,at-lie.y*length*.5,rock)
		piece.basis=lie
		solid_at(Transform3D(Basis(Vector3.UP,f[3]),at),Vector3(radius*1.7,radius*1.7,length))
	# 물 위에 선 기둥에는 찌가 내려앉지 않는다.
	for x in range(38,58):
		for z in range(-12,12):
			if coast(x*.5,z*.5)<0.0 and _on_ridge(x*.5,z*.5,0.0): _dry[Vector2i(x,z)]=true

var living
var _boats:Array=[]
var _boat_dim:StandardMaterial3D
var _boat_dim_night:=-1
func _dim_boats(night:bool)->void:
	if _boats.is_empty(): return
	if _boat_dim_night==int(night): return
	_boat_dim_night=int(night)
	if _boat_dim==null:
		_boat_dim=StandardMaterial3D.new()
		_boat_dim.albedo_color=Color(0.0,0.0,0.0,.70)
		_boat_dim.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		_boat_dim.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
		_boat_dim.cull_mode=BaseMaterial3D.CULL_DISABLED
	for b in _boats:
		if not is_instance_valid(b): continue
		for n in (b as Node).find_children('*','GeometryInstance3D',true,false):
			(n as GeometryInstance3D).material_overlay=_boat_dim if night else null
func hear(period:String,weather_id:String,rod_tip:=Vector3.INF)->void:
	super.hear(period,weather_id,rod_tip)
	if living!=null: living.hear(period,weather_id)
	_dim_boats(period=="night")
	_light_glass(period!='day')
func heard(period:String,weather_id:String)->PackedStringArray:
	return living.heard(period,weather_id) if living!=null else PackedStringArray()


## Every column reaches at least .32 m below the floor under it, so no head
## floats on a ledge or above the water; the audit keeps what was generated.
func _column_foot(x:float,z:float)->float:
	return minf(float(height(x,z)),drawn_height(x,z))-.32

func column_footings()->Array:
	if not _column_bottoms.is_empty(): return _column_bottoms
	var audit:Array=[]
	var tight:=func(x:float,z:float)->bool: return coast(x,z)<.35
	for k in range(-1,6):
		var area:=Rect2(-62.5+k*25.0,-24.0,25.0,58.0)
		JejuColumns.shape(area,.56,_column_top,Callable(self,'_column_foot'),64+k,tight,audit)
	_column_bottoms=audit
	return audit

# Dry basalt gives back near a tenth of the light; darker, and its shade was a hole.
func _columns()->void:
	var rock:=_lava_mat(Color('363739'),.55,1.0,.04,'dark_rock',.55)
	rock.set_shader_parameter('mirror_level',0.0)
	rock.set_shader_parameter('barnacles',1.0)
	rock.set_shader_parameter('drums',1.0)
	rock.set_shader_parameter('rust',.95)
	rock.set_shader_parameter('column_tone',1.0)
	var farrock:=_lava_mat(Color('363739'),.45,1.0,.04,'dark_rock',.55)
	farrock.set_shader_parameter('mirror_level',0.0)
	farrock.set_shader_parameter('barnacles',1.0)
	farrock.set_shader_parameter('drums',1.0)
	farrock.set_shader_parameter('rust',.95)
	farrock.set_shader_parameter('night_calm',1.0)
	var foot:=Callable(self,'_column_foot')
	var tight:=func(x:float,z:float)->bool: return coast(x,z)<.35
	var audit:Array=[]
	for k in range(-1,6):
		var area:=Rect2(-62.5+k*25.0,-24.0,25.0,58.0)
		Columns.put(self,keep('columns_%d'%k,func()->Array: return JejuColumns.shape(area,.56,_column_top,foot,64+k,tight,audit)),rock)
	_column_bottoms=audit
	for x in range(-124,125):
		for z in range(-48,30):
			if coast(x*.5,z*.5)<0.0 and _column_top(x*.5,z*.5)>.02: _dry[Vector2i(x,z)]=true
	# The reefs offshore: bundles of the same columns, worn to a crown.
	for i in YEO.size():
		var r:Vector3=YEO[i]
		var reef:MeshInstance3D=Columns.put(self,keep('yeo_bundle_v2_%d'%i,func()->Array: return JejuSeaStacks.yeo(r,i)),farrock)
		reef.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		later(func(): bird_perch(BirdHabitat.top(reef.mesh,reef.transform),'rock'))
	# Stacks the sea has left standing, pines on their heads. They do not cast
	# a hard slab across the night sea.
	var pines:={'pine_a':[],'pine_b':[]}
	var rng:=RandomNumberGenerator.new()
	rng.seed=6411
	for i in STACKS.size():
		var s:Array=STACKS[i]
		var stack:MeshInstance3D=Columns.put(self,keep('stack_bundle_v2_%d'%i,func()->Array: return JejuSeaStacks.stack(s,i)),farrock)
		stack.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for k in 13-i*4:
			var at:=Vector2(rng.randfn(0.0,s[2]*.28),rng.randfn(0.0,s[2]*.28))
			pines['pine_a' if k%2 else 'pine_b'].append(Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3.ONE*rng.randf_range(1.9,3.3)),Vector3(s[0]+at.x,s[3]*.90,s[1]+at.y)))
	load('res://maps/photoreal/ScanTrees.gd').plant(self,pines)
	# The stack pines stay out of the water mirror: their proxy patches read as
	# floating green shards on the sea in steep/top-down views.
	for child in get_children():
		if not String(child.name).begins_with('ScanTreeMirror_'): continue
		var at3:Vector3=(child as Node3D).position
		for s:Array in STACKS:
			if Vector2(at3.x-s[0],at3.z-s[1]).length()<14.0:
				(child as Node3D).visible=false
				break

## Rocks standing in the sea along the coast: x, radius, z.
var _sea_rocks:=PackedVector3Array()
var _shapes:=[]
var _column_bottoms:Array=[]
## Photoreal tier: baked basalt boulder and wall-stone meshes with PBR maps.
var _basalt:={}

func _basalt_ready()->bool:
	return scanned and not _basalt.is_empty()

## Where the lava gives way to turf: metres from the sea, wandering.
func _turf(x:float,z:float)->float:
	return smoothstep(7.5,11.5,coast(x,z)+noise.get_noise_2d(x*1.4,z*1.4)*7.0)*(1.0-shelf(x,z))

# --- What the dresser asks (ScanDress) -------------------------------------------
func kit_clear(x:float,z:float,margin:float)->bool:
	if maxf(absf(x),absf(z))>94.0-margin or _turf(x,z)<.55: return false
	for wall in 5:
		if absf(z-_wall_z(wall,x))<.45+margin*.4: return false
	return true
func paved(x:float,z:float)->bool: return _turf(x,z)<.55
func _field_sight(x:float,z:float)->bool:
	# Field camera eye (-14, 31), yaw 20: clear a corridor so no trunk or crown
	# stands in front of the lens.
	var dx:=x+14.0
	var dz:=z-31.0
	var t:=dx*-.342+dz*-.940
	if t<1.0 or t>16.0: return false
	return absf(dx*.940-dz*.342)<3.4

func keeps_view(_x:float,_z:float,_d:float)->bool: return true
func near_stance(_x:float,_z:float)->bool: return true
func toward_water(_x:float,_z:float)->Vector3: return Vector3(0,0,-1)
static func _wall_z(wall:int,x:float)->float:
	return 28.0+wall*9.0+4.0*sin(x*.05+wall)+2.0*sin(x*.13+wall*2.0)

## Drums the storms have thrown up: short lengths of column lying as they
## fell, in ones and threes behind the shelf and along the benches.
func _drums()->void:
	var rock:=_lava_mat(Color('363739'),.55,1.0,.08,'dark_rock',.55)
	rock.set_shader_parameter('mirror_level',0.0)
	rock.set_shader_parameter('rust',.95)
	rock.set_shader_parameter('drums',1.0)
	var local:=RandomNumberGenerator.new()
	local.seed=64197
	var poses:=[[],[],[],[]]
	for i in 260:
		var x:=local.randf_range(-60.0,60.0)
		var z:=local.randf_range(-6.0,34.0)
		var d:=coast(x,z)
		if d<1.5 or _turf(x,z)>.28 or shelf(x,z)>.02 or (absf(x)<6.5 and z<17.0): continue
		if noise.get_noise_2d(x*2.4+7.0,z*2.4)<.02: continue
		var s:=local.randf_range(.45,1.15)
		var y:=maxf(drawn_height(x,z),_column_top(x,z))
		var lie:=Basis(Vector3.UP,local.randf()*TAU)*Basis(Vector3.RIGHT,PI*.5*float(local.randf()<.6)+local.randf_range(-.35,.35))
		var form:=local.randi()%4
		if _keep_out(x,z,s*.6): continue
		poses[form].append(Transform3D(lie.scaled(Vector3.ONE*s),Vector3(x,y+.10*s,z)))
		if s>.8: solid(Vector3(x,y+.2,z),Vector3(s*.6,s*.5,s*.6))
	# No loose round pebbles sprinkled evenly over the rock; the cracks hold
	# their own dark sand and gravel in the floor shader.
	if not scanned:
		var grit:=[[],[],[]]
		for i in 3600:
			var near:=i<1500
			var x:=local.randf_range(-7.0,7.0) if near else local.randf_range(-42.0,42.0)
			var z:=local.randf_range(-11.0,4.0) if near else local.randf_range(-12.0,26.0)
			if coast(x,z)<.3 or _turf(x,z)>.6: continue
			var s:=.04+.08*pow(local.randf(),2.4)
			grit[i%3].append(Transform3D(Basis(Vector3(local.randf()-.5,local.randf(),local.randf()-.5).normalized(),local.randf()*TAU).scaled(Vector3(s*1.2,s*.8,s)),Vector3(x,drawn_height(x,z)+s*.12,z)))
		for k in 3: batch(RockKit.rock(720+k,.26,.12,2),grit[k],rock).visibility_range_end=45.0
	_clinker(local,rock)
	for k in 4:
		var mesh:=ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,Columns.shape(Rect2(-.3,-.26,.55,.45),.56,func(_x:float,_z:float)->float: return .32,func(_x:float,_z:float)->float: return -.38,700+k*5))
		batch(mesh,poses[k],rock)

## First inland point where the turf takes over, for the ragged strip of
## gravel, dry grass and low shrubs along the rock's grass edge.
func _edge_z(x:float)->float:
	var z:=-2.0
	while z<32.0:
		if _turf(x,z)>.82 and coast(x,z)>3.0: return z
		z+=.3
	return INF

## Clustered gravel and cobbles along the rock/turf boundary so the grass does
## not end against the column heads in a clean cut.
func _edge_gravel()->void:
	var local:=RandomNumberGenerator.new()
	local.seed=64221
	var poses:Array=[[],[]]
	var pebble:=RockKit.rock(722,.24,.10,2,true)
	var mat:=_lava_mat(Color('111214'),.4,1.0,.0,'dark_rock',.45)
	mat.set_shader_parameter('detail_mix',.05)
	var x:=-66.0
	while x<66.0:
		x+=local.randf_range(.65,1.35)
		var z:=_edge_z(x)
		if z==INF: continue
		for i in local.randi_range(8,15):
			var a:=local.randf()*TAU
			var r:=local.randf_range(0.0,1.45)
			var px:=x+cos(a)*r*1.3
			var pz:=z+local.randf_range(-1.6,1.4)
			if _turf(px,pz)>.97: continue
			var s:=local.randf_range(.12,.34)*(1.0-.35*absf(r))
			var b:=Basis(Vector3.UP,local.randf()*TAU)*Basis(Vector3.RIGHT,local.randf_range(-.4,.4)).scaled(Vector3(s*1.25,s*.70,s))
			poses[i&1].append(Transform3D(b,Vector3(px,drawn_height(px,pz)+s*.10,pz)))
	# Shingle gathered in the larger joints and step feet across the shelf.
	for c:Vector2 in [Vector2(1.2,-4.2),Vector2(-3.2,-5.0),Vector2(5.4,-2.2),Vector2(-6.4,-3.2),Vector2(2.6,0.2),Vector2(8.0,1.4),Vector2(13.0,3.0),Vector2(-10.0,0.4)]:
		for i in local.randi_range(8,16):
			var px:=c.x+local.randf_range(-.6,.6)
			var pz:=c.y+local.randf_range(-.6,.6)
			if _turf(px,pz)>.72 or _column_top(px,pz)==-INF: continue
			var kk:=clampi(floori((px+62.5)/25.0),-1,5)
			var st:=float(JejuColumns._step_at(Vector2(px,pz),64+kk))
			var s:=local.randf_range(.030,.085)
			var b:=Basis(Vector3.UP,local.randf()*TAU)*Basis(Vector3.RIGHT,local.randf_range(-.5,.5)).scaled(Vector3(s*1.3,s*.65,s))
			poses[i&1].append(Transform3D(b,Vector3(px,drawn_height(px,pz)+.022+st-s*.25,pz)))
	for k in 2:
		if not poses[k].is_empty(): batch(pebble,poses[k],mat).visibility_range_end=48.0



## Small basalt shingle gathered inside the big fractures, so they read as
## broken joints with grit rather than black slots.
func _fracture_gravel_layout(local:RandomNumberGenerator)->Array:
	var poses:Array=[]
	for fi in JejuColumns.FRACTURES.size():
		var a:Vector2=JejuColumns.FRACTURES[fi][0]
		var b:Vector2=JejuColumns.FRACTURES[fi][1]
		var d:=b-a
		var ln:=d.length()
		if ln<.1: continue
		var perp:=Vector2(-d.y,d.x)/ln
		var half:float=float(JejuColumns.FRACTURE_GAPS[fi])*.46
		var n:=ceili(ln/.12)
		for i in n:
			var t:float=(float(i)+local.randf()*.9)/float(n)
			var p:=a+d*t
			for k in local.randi_range(2,5):
				var off:=local.randf_range(-half,half)
				var px:=p.x+perp.x*off
				var pz:=p.y+perp.y*off
				if _turf(px,pz)>.55 or _column_top(px,pz)==-INF: continue
				var sz:=local.randf_range(.018,.058)
				var bb:=Basis(Vector3.UP,local.randf()*TAU)*Basis(Vector3.RIGHT,local.randf_range(-.4,.4)).scaled(Vector3(sz*1.3,sz*.6,sz))
				poses.append(Transform3D(bb,Vector3(px,_gap_floor(px,pz)+sz*.18,pz)))
	return poses


func _fracture_gravel()->void:
	var local:=RandomNumberGenerator.new()
	local.seed=64279
	var pebble:=RockKit.rock(726,.09,.035,2,true)
	var mat:=_lava_mat(Color('191a1c'),.4,1.0,.0,'dark_rock',.45)
	mat.set_shader_parameter('detail_mix',.12)
	var poses:Array=keep('jeju_fracture_gravel_layout',_fracture_gravel_layout.bind(local))
	if not poses.is_empty(): batch(pebble,poses,mat).visibility_range_end=56.0

## Loose scanned basalt piled stably below steps and cliff feet, overlapping
## from large footers through medium blocks to small chinking stones.
func _talus_piles()->void:
	if not _basalt_ready(): return
	var rng:=RandomNumberGenerator.new()
	rng.seed=64280
	var piles:=[Vector2(-4.4,-5.0),Vector2(4.6,-4.8),Vector2(-7.0,-4.5),Vector2(7.5,-4.0),Vector2(-11.0,-4.0),Vector2(11.0,-3.8),Vector2(5.8,-6.0),Vector2(-7.8,-6.5),Vector2(8.8,-5.8),Vector2(15.0,-4.8)]
	var specs:=[[0.0,0.0,1.25,.0],[.72,.30,.74,.20],[-.66,.24,.64,.15],[.34,-.64,.48,.12],[-.44,-.54,.38,.08],[.98,-.36,.32,.04]]
	var poses:=[[],[],[],[],[],[]]
	for c:Vector2 in piles:
		if _turf(c.x,c.y)>.55 or _column_top(c.x,c.y)==-INF: continue
		for j in specs.size():
			var s:float=float(specs[j][2])*rng.randf_range(.86,1.16)
			var ox:float=float(specs[j][0])*rng.randf_range(.85,1.15)
			var oz:float=float(specs[j][1])*rng.randf_range(.85,1.15)
			var px:=c.x+ox
			var pz:=c.y+oz
			if absf(px)<3.3 and pz<17.0: continue
			if _turf(px,pz)>.62 or _column_top(px,pz)==-INF: continue
			var tile_k:=clampi(floori((px+62.5)/25.0),-1,5)
			var topy:=_column_top(px,pz)+float(JejuColumns._step_at(Vector2(px,pz),64+tile_k))
			var y:=topy+.02+float(specs[j][3])
			var k:=rng.randi()%6
			var lean:=Basis(Vector3.UP,rng.randf()*TAU)*Basis(Vector3.RIGHT,rng.randf_range(-.15,.15))
			poses[k].append(Transform3D(lean.scaled(Vector3(s*1.16,s*.92,s)),Vector3(px,y,pz)))
	for k in 6:
		if not poses[k].is_empty(): batch(_basalt.meshes[k],seated(poses[k],.16),_basalt.mats['boulder_%d'%k]).visibility_range_end=98.0

## Small rounded basalt gravel scattered only in the soil strip where the rock
## meets the turf; smooth and low so it reads as shingle, not black clumps.
func _boundary_gravel_layout(local:RandomNumberGenerator)->Array:
	var small:=[[],[],[],[]]
	var big:=[[],[]]
	var x:=-68.0
	while x<68.0:
		x+=local.randf_range(.32,.72)
		var z:=_edge_z(x)
		if z==INF: continue
		var keep_b:=smoothstep(-.24,.34,noise.get_noise_2d(x*.32+7.0,z*.32-3.0))
		if local.randf()>keep_b*.95: continue
		for i in local.randi_range(12,28):
			var px:=x+local.randf_range(-.60,.60)
			var pz:=z+local.randf_range(-2.0,2.0)
			var tt:=_turf(px,pz)
			if tt<.04 or tt>.97: continue
			var r:=local.randf()
			var gy:=_gap_floor(px,pz) if tt<.90 else drawn_height(px,pz)
			if r>.82 and _basalt_ready() and _basalt.stones.size()>=2:
				var s2:=lerpf(.07,.19,pow((r-.82)/.18,.8))*(1.0-.22*absf(pz-z+.2))
				var b2:=Basis(Vector3.UP,local.randf()*TAU)*Basis(Vector3.RIGHT,local.randf_range(-.35,.35)).scaled(Vector3(s2*1.25,s2*.9,s2))
				big[local.randi()%2].append(Transform3D(b2,Vector3(px,gy-s2*.12,pz)))
			else:
				var s:=lerpf(.018,.085,pow(r/0.82,1.6))*(1.0-.25*absf(pz-z+.2))
				var b:=Basis(Vector3.UP,local.randf()*TAU)*Basis(Vector3.RIGHT,local.randf_range(-.4,.4))*Basis(Vector3.FORWARD,local.randf_range(-.25,.25)).scaled(Vector3(s*1.3,s*.72,s))
				small[local.randi()%4].append(Transform3D(b,Vector3(px,gy-s*.12,pz)))
	return [small,big]


func _boundary_gravel()->void:
	# Real little meshes, 1-14 cm, half sunk in the soil band and spilling a
	# little into the column joints either side: light angular basalt pebbles
	# (1-6 cm) and scanned stone pieces (5-14 cm). No shader droplet pattern.
	var local:=RandomNumberGenerator.new()
	local.seed=64261
	var pebbles:=[]
	for v in 4: pebbles.append(RockKit.rock(724+v*13,.08,.03,2,true))
	var pmat:=_lava_mat(Color('4c4a45'),.4,1.0,.0,'dark_rock',.45)
	pmat.set_shader_parameter('detail_mix',.12)
	var rows:Array=keep('jeju_boundary_gravel_layout',_boundary_gravel_layout.bind(local))
	var small:Array=rows[0]
	var big:Array=rows[1]
	for v in 4:
		if not small[v].is_empty(): batch(pebbles[v],small[v],pmat).visibility_range_end=44.0
	if _basalt_ready() and _basalt.stones.size()>=2:
		for v in 2:
			if not big[v].is_empty(): batch(_basalt.stones[v],big[v],_basalt.mats['stone_%d'%v]).visibility_range_end=48.0

## A few mixed-size piles of fallen basalt on the rock, resting in the
## dished heads where the paving is wide enough to hold them.
func _rubble()->void:
	if not _basalt_ready(): return
	var rng:=RandomNumberGenerator.new()
	rng.seed=64220
	var poses:=[[],[],[],[],[],[]]
	var piles:=[Vector2(3.4,-2.0),Vector2(-3.4,-5.2),Vector2(4.8,-3.2),Vector2(-2.2,-4.6),Vector2(16.2,4.6),Vector2(9.0,1.2),Vector2(18.5,6.8)]
	var sizes:=[.42,.32,.24,.18,.13,.10]
	for centre:Vector2 in piles:
		for i in sizes.size():
			var a:=rng.randf()*TAU
			var r:=rng.randf_range(.05,.58)*(0.5+i*.12)
			var x:=centre.x+cos(a)*r
			var z:=centre.y+sin(a)*r
			if _turf(x,z)>.76 or coast(x,z)<.5: continue
			var high:=_column_top(x,z)
			if high==-INF: continue
			var s:float=sizes[i]*rng.randf_range(.82,1.18)
			var lie:=Basis(Vector3.UP,rng.randf()*TAU)*Basis(Vector3.RIGHT,rng.randf_range(-.35,.35))*Basis(Vector3.FORWARD,rng.randf_range(-.4,.4))
			poses[rng.randi()%6].append(Transform3D(lie.scaled(Vector3(s*1.25,s*.82,s*1.05)),Vector3(x,high-.025-s*.12,z)))
	for k in 6:
		if not poses[k].is_empty():
			batch(_basalt.meshes[k],poses[k],_basalt.mats['boulder_%d'%k]).visibility_range_end=90.0

## Not all of the flow cooled into columns: its rough crust lies over them in
## lumps and low banks, sunk half into the joints, and breaks up the paving.
func _clinker(local:RandomNumberGenerator,rock:Material)->void:
	if not _basalt_ready(): return
	var poses:=[[],[],[],[],[],[]]
	for i in 3400:
		var x:=local.randf_range(-60.0,60.0)
		var z:=local.randf_range(-11.0,32.0)
		var d:=coast(x,z)
		if d<.2 or _turf(x,z)>.8: continue
		var bank:=noise.get_noise_2d(x*3.4+140.0,z*3.4)
		if bank<.07: continue
		# Where the angler stands and walks in, only what a boot steps over.
		var way:=minf(Vector2(x,z-POINT_Z).length()-3.4,INF)
		var path:=absf(x)<2.4 and z<16.0
		if way<0.0 or path: continue
		var s:=local.randf_range(.35,.8)+1.5*maxf(0.0,bank-.2)*local.randf()
		if shelf(x,z)>.05: s=minf(s,.62)
		var y:=maxf(drawn_height(x,z),_column_top(x,z))
		var form:=local.randi()%6
		var pose:=Transform3D(Basis(Vector3.UP,local.randf()*TAU)*Basis(Vector3.RIGHT,local.randf_range(-.5,.5)).scaled(Vector3(s*1.35,s*.75,s*1.1)),Vector3(x,y-s*.10,z))
		if _keep_out(x,z,s*.7): continue
		poses[form].append(pose)
		if s>.75: solid(Vector3(x,y+s*.1,z),Vector3(s,s*.5,s*.9))
	for k in 6: batch(_basalt.meshes[k],seated(poses[k],SEAT),rock)

## The turf and the pines behind it: black pines in a broken windbreak along
## the rise, bent a little inland, with camellia and spindle under them.
func _green()->void:
	dress=preload('res://maps/photoreal/ScanDress.gd').new(self)
	var local:=RandomNumberGenerator.new()
	local.seed=64195
	var poses:={'pine_a':[],'pine_b':[],'broad_a':[],'broad_b':[]}
	for i in 900:
		var x:=local.randf_range(-92.0,92.0)
		var z:=local.randf_range(14.0,92.0)
		var pick:=local.randf()
		# The tree that would block the field view is moved sideways, not cut.
		if _field_sight(x,z):
			var t:=(x+14.0)*-.342+(z-31.0)*-.940
			var u:=(x+14.0)*.940-(z-31.0)*.342
			var side:=1.0 if u>=0.0 else -1.0
			x=-14.0+(-.342)*t+side*.940*8.6
			z=31.0+(-.940)*t+side*(-.342)*8.6
		var stand:=noise.get_noise_2d(x*.8+40.0,z*1.5)
		if stand<lerpf(.20,-.05,smoothstep(40.0,70.0,z)) or not kit_clear(x,z,2.5): continue
		var kind:='pine_a' if pick<.40 else ('pine_b' if pick<.72 else ('broad_a' if pick<.9 else 'broad_b'))
		var tall:=local.randf_range(4.6,11.0) if kind.begins_with('pine') else local.randf_range(1.8,4.0)
		# Wind-pruned pines: stronger lean in mixed directions and uneven
		# spread, so no two crowns read as mirrored copies.
		var lean:=Basis(Vector3.RIGHT,local.randf_range(.08,.28))*Basis(Vector3.FORWARD,local.randf_range(-.18,.18))
		var wide:=local.randf_range(1.05,1.48)
		var deep:=local.randf_range(.80,1.12)
		var pose:=Transform3D(lean*Basis(Vector3.UP,local.randf()*TAU).scaled(Vector3(tall*wide,tall,tall*deep)),Vector3(x,drawn_height(x,z)-.15,z))
		if _keep_out(x,z,1.5): continue
		poses[kind].append(pose)
		if kind.begins_with('pine') and Vector2(x,z).length()<walk_radius+2.0: solid(Vector3(x,drawn_height(x,z)+1.6,z),Vector3(.34,5,.34))
	for id:String in poses: load('res://maps/photoreal/TreeFeet.gd').seat(self,id,poses[id])
	load('res://maps/photoreal/ScanTrees.gd').plant(self,poses)
	_landmark_pine()
	dress.cover()

## 둔덕 위 곰솔(동쪽 길의 목표). 보통 나무는 27 m 밖에서 가벼운 모델로 바뀌어
## 줄기가 사라지므로, 이 한 그루만 따로 심어 가까운 모델을 멀리까지 둔다.
## (발치 맞춤 seat 은 거치지 않는다. 둔덕 위에 선다.)
func _landmark_pine()->void:
	var before:=get_child_count()
	var at:=Vector3(MOUND.x,drawn_height(MOUND.x,MOUND.y)+1.85,MOUND.y)
	var pose:=Transform3D(Basis(Vector3.RIGHT,.1)*Basis(Vector3.UP,2.3).scaled(Vector3(8.6,7.0,8.0)),at)
	load('res://maps/photoreal/ScanTrees.gd').plant(self,{'pine_a':[pose]})
	var spare:Array[Node]=[]
	for i in range(before,get_child_count()):
		var node:=get_child(i) as GeometryInstance3D
		if node==null or node.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY: continue
		# 이름이 겹치면 '물거울용' 이름 검사에 안 걸리므로 여기서 숨긴다.
		if node.layers==1: node.visible=false
		elif node.visibility_range_begin<=0.0: node.visibility_range_end=LANDMARK_NEAR
		elif node.visibility_range_end>0.0: spare.append(node)
		else: node.visibility_range_begin=LANDMARK_NEAR
	for node in spare:
		remove_child(node)
		node.free()

## Driftwood: scanned dry branches washed up and lodged along the grass edge
## and the top of the rock shelf, kept to the main view (not the water mirror).
func _driftwood_scanned()->void:
	var cover=preload('res://maps/photoreal/ScanCover.gd')
	if not cover.ready(): return
	var forms:Array=cover.forms(self,'branch')
	if forms.is_empty(): return
	var mesh:Mesh=forms[0][0]
	var rng:=RandomNumberGenerator.new()
	rng.seed=64232
	var poses:Array=[]
	for x:float in [-24.0,-17.5,-12.0,-7.5,-2.5,2.5,7.0,12.0,17.5,23.0]:
		var z:=_edge_z(x)
		if z==INF: continue
		var px:=x+rng.randf_range(-1.0,1.0)
		var pz:=z+rng.randf_range(-.35,.85)
		if _turf(px,pz)>.97: continue
		var sc:=rng.randf_range(1.9,2.9)
		var b:=Basis(Vector3.UP,rng.randf()*TAU)*Basis(Vector3.RIGHT,rng.randf_range(-.10,.10))*Basis(Vector3.FORWARD,rng.randf_range(-.12,.12))
		poses.append(Transform3D(b.scaled(Vector3(sc,sc*.82,sc)),Vector3(px,drawn_height(px,pz)+.035,pz)))
	if poses.is_empty(): return
	var base_mat:Material=mesh.surface_get_material(0)
	var wood:Material=null
	if base_mat is StandardMaterial3D:
		var dm:StandardMaterial3D=base_mat.duplicate()
		dm.albedo_color=Color(.30,.25,.19)
		wood=dm
	var node:MultiMeshInstance3D=batch(mesh,poses,wood)
	node.layers=2
	node.visibility_range_end=64.0

func _hide_foliage_mirrors(node:Node)->void:
	for child in node.get_children():
		if child is GeometryInstance3D:
			var geo:=child as GeometryInstance3D
			if String(geo.name).begins_with('ScanTreeMirror_'):
				geo.visible=false
			else:
				var mat:Material=geo.material_override
				if mat==null:
					var mesh:Mesh=null
					if geo is MeshInstance3D: mesh=(geo as MeshInstance3D).mesh
					elif geo is MultiMeshInstance3D:
						var mm:MultiMesh=(geo as MultiMeshInstance3D).multimesh
						if mm!=null: mesh=mm.mesh
					if mesh!=null and mesh.get_surface_count()>0: mat=mesh.surface_get_material(0)
				if mat is ShaderMaterial:
					var path:String=(mat as ShaderMaterial).shader.resource_path
					if path.ends_with('NatureFoliage.gdshader') or path.ends_with('Blade.gdshader') or path.ends_with('TreeScan.gdshader') or path.ends_with('GroundLeaf.gdshader') or path.ends_with('Weed.gdshader') or path.ends_with('LeafShade.gdshader') or String(geo.name).begins_with('ScanTreeShade_'):
						geo.layers=2
		_hide_foliage_mirrors(child)

func build():
	Props.bind_place(self,PAINTS)
	_seed_construction(64091)
	noise.seed=6409
	noise.frequency=.05
	set_wind(Vector2(-.4,-.9),.8)
	for s in 6:
		if scanned: _shapes.append(RockKit.rock(640+s,(.30+.04*s)*.9,.15+.06*(s%3),4,true))
		else: _shapes.append(RockKit.rock(640+s,.30+.04*s,.15+.06*(s%3)))
	if scanned:
		_basalt=RockKit.basalt_rocks()
		for id in _basalt.get('mats',{}): _basalt.mats[id].albedo_color=Color('444244')
	# Alpha 1 is the grassy fields inland; alpha 0 the basalt and the sea bed.
	# Photoreal tier: scanned grass inland and the same basalt scan as the
	# rocks and the shelf, so the shelf melts into the shore around it.
	if scan_ground(200,1.0,'sparse_grass','dark_rock',.2,.3,.7)==null:
		ground(200,1.0,preload('res://nature/forest_floorDiffuse.webp'),preload('res://nature/forest_floornor_gl.webp'),.25,.7,
			[preload('res://assets/materials/asphalt_02_diff.webp'),preload('res://assets/materials/asphalt_02_nor.webp'),.18,.55])
	if scanned:
		if _land!=null and _land.material_override is ShaderMaterial:
			_land.material_override.set_shader_parameter('sheen',.26)
			_land.material_override.set_shader_parameter('alt_sheen',.06)
		_sink_rock_ground()
		_columns()
		_gap_floor_scanned()
		_boundary_gravel()
		_fracture_gravel()
	else:
		shelf_rocks()
		yeo_rocks()
	_ridges()
	coast_rocks()
	surf()
	stone_walls()
	if scanned:
		_green()
		fields()
	else: fields()
	if scanned:
		# Tree mirrors and foliage must not throw detached green pieces over the
		# sea (steep views and the water mirror show them as floating shards).
		# Mirrors are hidden; foliage itself moves to the main-camera-only layer.
		_hide_foliage_mirrors(self)
	light()
	diver_floats()
	boats()
	gear()
	var air:Dictionary={'sky_light':true,
		'horizon':Vector3(.74,.85,.94),'zenith':Vector3(.2,.42,.8),
		'cloud_light':Vector3(1,1,.97),'cloud_dark':Vector3(.64,.7,.78),'cover':Vector2(.36,.74),
		'ambient':Color('c5d6e2'),'ambient_energy':.82,
		'fog':.0014,'fog_color':Color('a8c2d6'),'sun_scatter':.1,
		'sun_angle':Vector3(-38,-118,0) if scanned else Vector3(-38,-160,0),'sun_color':Color('fff2dc'),'sun_energy':1.3,
		'deep':Vector3(.015,.075,.24),'shallow':Vector3(.30,.52,.38),
		'reflect_far':Vector3(.18,.40,.42),'reflect_near':Vector3(.20,.44,.33),
		'swell':.2,'murk':.26,'clarity':1.0,'water_size':1200.0,
		'tonemap':Environment.TONE_MAPPER_FILMIC,'exposure':1.08,'white':6.0,'bloom':.16,
		'mirror_far':2600.0,'vfog':0.0,'shore_fade':1.0,'shore_foam':0.0,
	}
	if scanned:
		# Photoreal tier: clear coastal daylight; the sky, ambient and fog take
		# cooler sky colours instead of the flat web fill.
		air['ambient']=Color('b8d2e8')
		air['fog_color']=Color('b4cbdc')
		air['sun_color']=Color('fff6e8')
	weather(air)
	if scanned:
		var sea:ShaderMaterial=water.material_override
		sea.set_shader_parameter('surf_map',ImageTexture.create_from_image(Image.create_from_data(SURF_W,SURF_D,false,Image.FORMAT_R8,keep('surf',_surf_map))))
		sea.set_shader_parameter('surf_at',Vector4(SURF_X*.5-.25,SURF_Z*.5-.25,SURF_W*.5,SURF_D*.5))
		# Keep the foam lace to the rock contact (0.2-1 m), not arcs far out.
		sea.set_shader_parameter('surf_far',4.5)
	# Islands out to sea; behind, Hallasan's long slope and its cones (oreum).
	var far1:='3f5a52'; var far2:='52675f'; var hala:='5a6b5b'
	var cone1:='4f6440'; var cone2:='4b5f3e'; var cone3:='56683f'
	var hala_r:=900.0; var hala_top:=300.0; var hala_jag:=.25
	if scanned:
		# Photoreal tier: hazy blue-green volcanic silhouettes, not lime walls;
		# Hallasan sits lower and farther so it reads as distant slope.
		far1='354a4d'; far2='3e5054'; hala='4d5f62'
		cone1='40524b'; cone2='3c4d46'; cone3='485a4c'
		hala_r=980.0; hala_top=150.0; hala_jag=.38
	if scanned:
		# Beomseom, Munseom and Seopseom off Seogwipo: sheer, green on top.
		JejuOffshoreIslands.add(self,Vector3(-430,0,-560),82.0,74.0,11,keep)
		JejuOffshoreIslands.add(self,Vector3(300,0,-820),74.0,66.0,23,keep)
		JejuOffshoreIslands.add(self,Vector3(560,0,-470),66.0,58.0,37,keep)
	else:
		ridges(Vector3.ZERO,420,-PI*.75,-PI*.62,46,far1,.7,90,3.0)
		ridges(Vector3.ZERO,560,-PI*.36,-PI*.28,30,far2,.6,70,8.0)
	if scanned:
		# Hallasan's long slope far behind, and the small cones (oreum) before it.
		Columns.island(self,Vector3(500,-20,3600),2500.0,520.0,51,0.0)
		Columns.island(self,Vector3(-330,-6,520),190.0,74.0,53,0.0)
		Columns.island(self,Vector3(-90,-6,760),240.0,92.0,57,0.0)
		Columns.island(self,Vector3(330,-6,600),210.0,66.0,59,0.0)
		life()
		Props.release()
		return
	ridges(Vector3(0,0,120),hala_r,PI*.2,PI*.8,hala_top,hala,hala_jag,180,12.0)
	ridges(Vector3(0,0,90),330,PI*.3,PI*.42,48,cone1,.35,40,21.0)
	ridges(Vector3(0,0,90),380,PI*.58,PI*.66,62,cone2,.35,40,27.0)
	ridges(Vector3(0,0,60),260,PI*.12,PI*.9,24,cone3,.6,140,33.0)
	life()
	Props.release()

## The shelf's broken rim: jagged black rocks round its edges and front, so
## the flat floor the angler stands on ends in fractured lava, not a cut.
func shelf_rocks():
	var local:=RandomNumberGenerator.new()
	local.seed=64093
	var poses=[[],[],[],[],[],[]]
	var a:=-PI*.95
	while a<PI*.95:
		# Round the shelf: an ellipse reaching out over the water at the front.
		var x:=sin(a)*6.4
		var z:=POINT_Z+3.6-cos(a)*3.4
		a+=.21+local.randf()*.12
		# Leave the front clear in the casting line.
		if absf(x)<2.2 and z<POINT_Z+1.5: continue
		var s:=local.randf_range(1.0,2.2)
		var y:float=minf(height(x,z),LEDGE_TOP)-s*.32
		poses[local.randi()%6].append(Transform3D(Basis(Vector3.UP,local.randf()*TAU).scaled(Vector3(s*1.2,s*.8,s)),Vector3(x,y,z)))
		if z>POINT_Z+1.0: solid(Vector3(x,y+s*.3,z),Vector3(s*.9,s*.6,s*.8))
	# The shelf's front edge: low rocks whose tops sit just under the floor, so
	# the edge reads as broken lava without blocking the cast.
	for i in 9:
		var x:=-3.6+i*.9+local.randf_range(-.2,.2)
		var z:=zs(x)
		var s:=local.randf_range(.9,1.5)
		poses[local.randi()%6].append(Transform3D(Basis(Vector3.UP,local.randf()*TAU).scaled(Vector3(s*1.3,s*.9,s)),Vector3(x,LEDGE_TOP-.25-s*.35,z-.6-local.randf()*.5)))
	# The front lip below the angler: low wet rocks in the swell.
	for i in 8:
		var x:=local.randf_range(-3.0,3.0)
		var z:=zs(x)-local.randf_range(.8,2.0)
		var s:=local.randf_range(.8,1.6)
		poses[local.randi()%6].append(Transform3D(Basis(Vector3.UP,local.randf()*TAU).scaled(Vector3(s*1.4,s*.6,s)),Vector3(x,-.5+local.randf()*.3,z)))
	var m:=_lava_mat(Color('19191b'),.35,1.0,.5,'dark_rock')
	if _basalt_ready():
		# Photoreal tier: baked porous basalt boulders instead of procedural blobs.
		var rocks:Array=_basalt.meshes
		var mats:Dictionary=_basalt.mats
		for k in 6: batch(rocks[k],seated(poses[k],SEAT),mats['boulder_%d'%k])
	else:
		for k in 6: batch(_shapes[k],seated(poses[k],SEAT),m)
	# The shelf's own surface: pitted lava with the salt band and lichen.
	if scanned:
		# One floor runs under the whole rock strip, well below every head's
		# lowest corner, so the cracks show dark grey-brown sand and gravel
		# instead of soil or a hole.
		var gap_mesh:=RockKit.skin(func(x,z): return _gap_floor(x,z),_gap_keep,Vector2(-82,POINT_Z-15),Vector2(88,36),.5,0.0)
		draw_mesh(self,gap_mesh,Vector3.ZERO,_gap_mat())
	else:
		var lift:=.012
		var floor_mesh:=RockKit.skin(func(x,z): return height(x,z),func(x,z): return shelf(x,z) if height(x,z)>LEDGE_TOP-.25 else 0.0,Vector2(-8,POINT_Z-1),Vector2(8,POINT_Z+10),.25,lift)
		draw_mesh(self,floor_mesh,Vector3.ZERO,_lava_mat(Color('1e1e21'),.35,1.0,.55,'dark_rock'))

func _gap_mat()->ShaderMaterial:
	var mud:=Fidelity.scan('brown_mud_02')
	var shingle:=Fidelity.scan('dry_river_pebbles')
	if mud.is_empty() or shingle.is_empty(): return shaded('res://maps/photoreal/JejuGapFloor.gdshader')
	return shaded('res://maps/photoreal/JejuGapFloor.gdshader',{'soil_albedo':mud.albedo,'soil_normal':mud.normal,'stone_albedo':shingle.albedo,'stone_normal':shingle.normal,'stone_arm':shingle.arm})

## The raised fine-gravel and soil floor of the rock strip. In the scanned
## tier the shelf surface is the column paving itself, so the gap floor has to
## be drawn separately; without it the lowered terrain showed as a brown trench
## where the columns stop at the lawn.
func _gap_floor_scanned()->void:
	var gap_mesh:=ArrayMesh.new()
	gap_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,keep('gap_floor',func()->Array:
		return RockKit.skin(func(x,z): return _gap_floor(x,z),_gap_keep,Vector2(-82,POINT_Z-15),Vector2(88,36),.5,0.0).surface_get_arrays(0)))
	draw_mesh(self,gap_mesh,Vector3.ZERO,_gap_mat())

## Jagged black rocks crowding the waterline both ways from the point, some
## standing out in the water, a second, smaller row up the shore.
func coast_rocks():
	var local:=RandomNumberGenerator.new()
	local.seed=64091
	var poses=[[],[],[],[],[],[]]
	var x:=-80.0
	while x<80.0:
		x+=local.randf_range(1.1,2.4)
		if absf(x)<7.0: continue
		var z:=zline(x)+local.randf_range(-1.8,1.4)
		var s:=local.randf_range(1.2,3.6)
		# The columns stand here instead; and none half sunk, where the mirror sees it.
		if scanned and (absf(x)<62.0 or coast(x,z)<4.0): continue
		var y:float=minf(height(x,z),.8)-s*.25+local.randf_range(-.3,.2)
		poses[local.randi()%6].append(Transform3D(Basis(Vector3.UP,local.randf()*TAU).scaled(Vector3(s*1.3,s*(.6+local.randf()*.5),s)),Vector3(x,y,z)))
		if coast(x,z)<-.3: _sea_rocks.append(Vector3(x,s*.85,z))
		elif s>1.6: solid(Vector3(x,y+s*.35,z),Vector3(s,s*.7,s*.9))
	if scanned: return # The columns' own fallen drums lie there (_drums).
	# Up the shore: broken lava, thinning out toward the fields.
	for i in 420:
		var px:=local.randf_range(-80.0,80.0)
		var pz:=local.randf_range(-10.0,34.0)
		var d:=coast(px,pz)
		if d<1.0 or d>22.0 or shelf(px,pz)>.05: continue
		if absf(px)<4.0 and pz<POINT_Z+12.0: continue
		if local.randf()>1.0-smoothstep(4.0,22.0,d)*.8: continue
		var s:=local.randf_range(.4,1.5)*(1.0-smoothstep(10.0,22.0,d)*.5)
		var py:float=height(px,pz)
		poses[local.randi()%6].append(Transform3D(Basis(Vector3.UP,local.randf()*TAU).scaled(Vector3(s*1.2,s*.85,s)),Vector3(px,py-s*.15,pz)))
		if s>1.0: solid(Vector3(px,py+s*.2,pz),Vector3(s,s*.5,s*.9))
	var m:=_lava_mat(Color('19191b'),.35,1.0,.45,'dark_rock')
	if _basalt_ready():
		var rocks:Array=_basalt.meshes
		var mats:Dictionary=_basalt.mats
		for k in 6: batch(rocks[k],seated(poses[k],SEAT),mats['boulder_%d'%k])
	else:
		for k in 6: batch(_shapes[k],seated(poses[k],SEAT),m)

## Each yeo: a stack of big black rocks standing out of the swell.
func yeo_rocks():
	var local:=RandomNumberGenerator.new()
	local.seed=64094
	var poses=[[],[],[],[],[],[]]
	for r in YEO:
		for k in 6:
			var a:=k*TAU/6.0+local.randf()*.7
			var rr:=local.randf_range(.3,2.0)
			var s:=local.randf_range(1.8,3.6)*(1.25 if k==0 else 1.0)
			var y:=local.randf_range(-.5,.2)+(.5 if k==0 else 0.0)
			if scanned: y+=.55
			poses[local.randi()%6].append(Transform3D(Basis(Vector3.UP,local.randf()*TAU).scaled(Vector3(s,s*(.8+local.randf()*.5),s*.9)),Vector3(r.x+cos(a)*rr,y,r.z+sin(a)*rr)))
	var m:=_lava_mat(Color('151517'),.45,1.0,.0,'dark_rock')
	if _basalt_ready():
		var rocks:Array=_basalt.meshes
		var mats:Dictionary=_basalt.mats
		for k in 6:
			var n:MultiMeshInstance3D=batch(rocks[k],seated(poses[k],.0),mats['boulder_%d'%k])
			later(func(): BirdHabitat.batch_tops(self,n,'rock',2))
	else:
		for k in 6:
			var n:MultiMeshInstance3D=batch(_shapes[k],seated(poses[k],.0),m)
			later(func(): BirdHabitat.batch_tops(self,n,'rock',2))

## How far every half metre of sea is from rock that stands out of it, for the
## water to break on (WaterReal.gdshader, surf_map).
func _surf_map()->PackedByteArray:
	const FAR:=10
	var out:=PackedByteArray()
	out.resize(SURF_W*SURF_D)
	out.fill(255)
	var rocks:=_dry.duplicate()
	for yi in YEO.size():
		if yi == 3: continue
		var r: Vector3 = YEO[yi]
		for x in range(-8,9):
			for z in range(-8,9):
				if Vector2(x,z).length()*.5<3.7: rocks[Vector2i(roundi(r.x*2.0)+x,roundi(r.z*2.0)+z)]=true
	for s:Array in STACKS:
		var wide:=ceili(s[2]*2.5)
		for x in range(-wide,wide+1):
			for z in range(-wide,wide+1):
				if Vector2(x,z).length()*.5<s[2]*1.2: rocks[Vector2i(roundi(s[0]*2.0)+x,roundi(s[1]*2.0)+z)]=true
	# The drums above the waterline on the land's side too.
	for x in range(-124,125):
		for z in range(-30,57):
			var d:=coast(x*.5,z*.5)
			if d>=0.0 and d<4.0 and _column_top(x*.5,z*.5)>.02: rocks[Vector2i(x,z)]=true
	for at:Vector2i in rocks:
		var edge:=false
		for step:Vector2i in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]: edge=edge or not rocks.has(at+step)
		var i:=at.x-SURF_X
		var j:=at.y-SURF_Z
		if i>=0 and j>=0 and i<SURF_W and j<SURF_D: out[j*SURF_W+i]=0
		if not edge: continue
		for dz in range(-FAR,FAR+1):
			for dx in range(-FAR,FAR+1):
				var a:=i+dx
				var b:=j+dz
				if a<0 or b<0 or a>=SURF_W or b>=SURF_D: continue
				var far:=mini(255,int(sqrt(dx*dx+dz*dz)/FAR*255.0*4.5))
				if far<out[b*SURF_W+a]: out[b*SURF_W+a]=far
	return out

## White water: foam rings round each yeo and round the rocks standing in the
## sea, and a band of surf along the whole waterline, all pulsing with the
## swell, plus spray thrown up where the biggest seas hit.
func surf():
	# On the photoreal tier the water itself breaks on every rock (_surf_map
	# and shore_foam): no separate foam sheets over the water.
	if scanned: return
	var foam:=shaded('res://maps/Foam.gdshader',{'length_m':30.0,'strength':1.0})
	for r in YEO:
		var o=draw_mesh(self,RockKit.foam_ring(2.6,1.6,40,r.x),Vector3(r.x,.06,r.z),foam)
		o.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var small:=shaded('res://maps/Foam.gdshader',{'length_m':8.0,'strength':.8})
	for r in _sea_rocks:
		var o=draw_mesh(self,RockKit.foam_ring(r.y*.7,.9,20,r.x*1.7),Vector3(r.x,.05,r.z),small)
		o.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The surf band follows the waterline, seaward, along the whole coast.
	var pts:=PackedVector3Array()
	var outs:=PackedVector3Array()
	var x:=-90.0
	while x<=90.0:
		var z:=zline(x)
		var slope:=zline(x+.5)-zline(x-.5)
		pts.append(Vector3(x,.05,z+.2))
		outs.append(Vector3(slope,0,-1.0).normalized())
		x+=1.0
	var band=draw_mesh(self,RockKit.foam_band(pts,outs,2.4),Vector3.ZERO,shaded('res://maps/Foam.gdshader',{'length_m':40.0,'strength':.85}))
	band.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for r in YEO: add_child(RockKit.spray(Vector3(r.x,.6,r.z),2.4,Callable(self,'later')))
	add_child(RockKit.spray(Vector3(-4.5,.4,POINT_Z+1.0),1.6,Callable(self,'later')))
	add_child(RockKit.spray(Vector3(5.0,.4,POINT_Z+1.5),1.4,Callable(self,'later')))

## Jeju's dry-stone walls (batdam): loose black stones piled with gaps of
## light between them, winding round the fields and climbing the slope.
func stone_walls():
	var local:=RandomNumberGenerator.new()
	local.seed=64092
	var poses=[[],[],[],[],[],[]]
	for wall in 5:
		var z0:=28.0+wall*9.0
		var x:=-75.0
		while x<75.0:
			var z:=z0+4.0*sin(x*.05+wall)+2.0*sin(x*.13+wall*2.0)
			# Gates where a field opens to the track.
			if fposmod(x+wall*17.0,30.0)>2.6:
				for layer in 3:
					var s:=local.randf_range(.34,.52)*(1.0-layer*.12)
					var y:float=height(x,z)+s*.3+layer*.33
					var axis:=Vector3(local.randf()-.5,local.randf()-.5,local.randf()-.5).normalized()
					poses[local.randi()%6].append(Transform3D(Basis(axis,local.randf()*TAU).scaled(Vector3.ONE*s),
						Vector3(x+local.randf_range(-.1,.1),y,z+local.randf_range(-.08,.08))))
			x+=.42
		# The wall blocks the way, gates and all but the gaps.
		var wx:=-75.0
		while wx<75.0:
			if fposmod(wx+wall*17.0,30.0)>3.0:
				var wz:=z0+4.0*sin(wx*.05+wall)+2.0*sin(wx*.13+wall*2.0)
				solid(Vector3(wx,height(wx,wz)+.5,wz),Vector3(1.0,1.0,.5))
			wx+=1.0
	if scanned:
		var lava:=_lava_mat(Color('38383a'),-50.0,1.0,.5,'dark_rock',.9)
		lava.set_shader_parameter('drums',.7)
		lava.set_shader_parameter('rust',.35)
		for wall in 5:
			for part in 6:
				var from:=-75.0+part*25.0
				var o:MeshInstance3D=Columns.put(self,keep('wall_v2_%d_%d'%[wall,part],func()->Array: return preload('res://maps/photoreal/DryWall.gd').shape_jeju(from,from+25.0,func(px:float)->float: return _wall_z(wall,px),drawn_height,func(px:float)->bool: return fposmod(px+wall*17.0,30.0)<=2.6,300+wall)),lava)
				o.name='JejuBatdam_%d_%d'%[wall,part]
				o.visibility_range_end=150.0
		return
	var m:=_lava_mat(Color('25262a'),-5.0,1.0,.55,'dark_rock')
	for k in 6: batch(_shapes[k],poses[k],m)

## Grass and low shrubs in the fields, silver grass along the walls, and a
## few windbent trees further up.
func fields():
	if scanned:
		_fields_scanned()
		return
	var local:=RandomNumberGenerator.new()
	local.seed=64095
	var grass=[]
	var silver=[]
	for i in 6000:
		var x:=local.randf_range(-80.0,80.0)
		var z:=local.randf_range(10.0,80.0)
		if coast(x,z)<16.0: continue
		var p:=Vector3(x,height(x,z),z)
		if local.randf()<.18:
			silver.append(Transform3D((Basis(Vector3.UP,local.randf()*TAU)*Basis(Vector3.RIGHT,local.randf()*.3)).scaled(Vector3.ONE*local.randf_range(.9,1.6)),p+Vector3(0,.4,0)))
		else:
			grass.append(Transform3D((Basis(Vector3.UP,local.randf()*TAU)*Basis(Vector3.RIGHT,local.randf()*.4)).scaled(Vector3.ONE*local.randf_range(.4,.8)),p+Vector3(0,.2,0)))
	reeds(grass,'5d6f34','9aa15a')
	reeds(silver,'9c9a7a','e6e0c8',.02,.7)
	var plants:=['shrub_01','shrub_02','shrub_03','shrub_04']
	for i in 70:
		var x:=local.randf_range(-70.0,70.0)
		var z:=local.randf_range(14.0,70.0)
		if coast(x,z)<12.0: continue
		scenery(plants[i%plants.size()],Vector3(x,height(x,z)-.05,z),local.randf_range(.8,1.8),local.randf()*TAU,90)
	var trees=[]
	for i in 40:
		var x:=local.randf_range(-80.0,80.0)
		var z:=local.randf_range(40.0,90.0)
		var h:=local.randf_range(5.0,9.0)
		trees.append(Transform3D(Basis(Vector3.UP,local.randf()*TAU).scaled(Vector3.ONE*h),Vector3(x,height(x,z)-.3,z)))
	crowns(trees,Vector3(.6,.72,.62),[0,1],'3f3328')

## Ground cover follows the lee of the batdam, not the basalt shelf or
## the wall footprint. Give each gate a clear approach on both sides.

## A low coastal grass clump: Wetland's meadow tuft flattened into a wide,
## low dome so blades lean outward instead of standing as reeds.
func _low_grass_pose(x:float,z:float,rng:RandomNumberGenerator,wide:=1.0)->Transform3D:
	# Keep the horizontal stretch moderate: over-wide scales turn the
	# meadow blades into broad ribbon leaves up close on the coast.
	var sx:=rng.randf_range(1.05,2.45)*wide
	var sy:=rng.randf_range(.28,.52)
	var b:=Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3(sx,sy,sx))
	var gy:=_gap_floor(x,z) if _turf(x,z)<.90 else drawn_height(x,z)
	return Transform3D(b,Vector3(x,gy-.01,z))

func _fields_grass_layout(local:RandomNumberGenerator)->Array:
	var field_grass:Array=[]
	for wall in 5:
		for i in 30:
			var centre:=lerpf(-72.0,72.0,(float(i)+local.randf()*.8)/30.0)
			var lee:=local.randf_range(1.7,4.0)
			for k in local.randi_range(3,6):
				var x:=centre+local.randf_range(-1.6,1.6)
				var z:=28.0+wall*9.0+4.0*sin(x*.05+wall)+2.0*sin(x*.13+wall*2.0)+lee+local.randf_range(-.38,.38)
				if not _field_root(x,z,1.45): continue
				var roll:=local.randf()
				var wide:=1.65 if roll<.25 else (1.0 if roll<.78 else .62)
				field_grass.append(_low_grass_pose(x,z,local,wide))
	# Tufts along the foot of every wall, both sides, breaking up the line
	# where the buried basal course meets the turf.
	var tuft:=RandomNumberGenerator.new()
	tuft.seed=64196
	for wall in 5:
		var fx:=-73.0
		while fx<73.0:
			fx+=tuft.randf_range(.45,.85)
			if fposmod(fx+wall*17.0,30.0)<=3.4: continue
			var wz:float=_wall_z(wall,fx)
			for side:float in [-1.0,1.0]:
				if tuft.randf()>.60: continue
				var tx:float=fx+tuft.randf_range(-.09,.09)
				var tz:float=wz+side*tuft.randf_range(.42,1.02)+tuft.randf_range(-.10,.10)
				if not _field_root(tx,tz,.28): continue
				field_grass.append(_low_grass_pose(tx,tz,tuft,tuft.randf_range(.55,.95)))
	# An irregular strip along the rock/turf boundary: dry silver grass, green
	# tufts and a few low shrubs, densest where the columns give way.
	var edge:=RandomNumberGenerator.new()
	edge.seed=64222
	var low_shrubs:Array=[]
	var ex:=-68.0
	while ex<68.0:
		ex+=edge.randf_range(.42,.95)
		var ez:=_edge_z(ex)
		if ez==INF: continue
		for k in edge.randi_range(14,23):
			var tx:=ex+edge.randf_range(-2.1,2.1)
			var tz:=ez+edge.randf_range(-2.0,3.0)
			var tt:=_turf(tx,tz)
			if tt<.06 or tt>.985: continue
			var wall_clear:=true
			for wall in 5:
				if absf(tz-_wall_z(wall,tx))<.75: wall_clear=false
			if not wall_clear: continue
			# Large blotches make clusters and bare patches, never a ribbon.
			var dens:=smoothstep(-.16,.34,noise.get_noise_2d(tx*.11+31.0,tz*.11-9.0))
			if edge.randf()>dens*.92: continue
			var y:=_gap_floor(tx,tz) if tt<.90 else drawn_height(tx,tz)
			if edge.randf()<.86:
				field_grass.append(_low_grass_pose(tx,tz,edge,edge.randf_range(.42,.88)))
	# Low coastal clumps and creeping leafy mats in large irregular blotches:
	# density runs from bare soil to full cover, never rows or ribbons.
	var lowrng:=RandomNumberGenerator.new()
	lowrng.seed=64270
	for i in 11000:
		var x:=lowrng.randf_range(-78.0,78.0)
		var z:=lowrng.randf_range(8.0,82.0)
		if shelf(x,z)>.05 or _turf(x,z)<.12 or drawn_height(x,z)<.55: continue
		if absf(x)<2.6 and z<17.0: continue
		var near_wall:=false
		for wall in 5:
			if absf(z-_wall_z(wall,x))<.58: near_wall=true
		if near_wall: continue
		var blot:=smoothstep(-.18,.32,noise.get_noise_2d(x*.07+13.0,z*.07-7.0))
		var dens:=blot*(.52+.48*smoothstep(-.25,.25,noise.get_noise_2d(x*.23-5.0,z*.23+9.0)))
		if lowrng.randf()>dens*.88: continue
		for k in lowrng.randi_range(1,3):
			var tx:=x+lowrng.randf_range(-.7,.7)
			var tz:=z+lowrng.randf_range(-1.8,1.8)
			if shelf(tx,tz)>.05 or _turf(tx,tz)<.09 or drawn_height(tx,tz)<.45: continue
			field_grass.append(_low_grass_pose(tx,tz,lowrng,lowrng.randf_range(.55,1.3)))
		if field_grass.size()>3600: break
	return [field_grass,local.state]


func _fields_scanned():
	var wetland=load('res://maps/photoreal/Wetland.gd')
	var local:=RandomNumberGenerator.new()
	local.seed=64195
	var layout:Array=keep('jeju_field_grass_layout',_fields_grass_layout.bind(local))
	# Field shrubs and trees continue this same RNG stream. Their placements and
	# the boulder-foot tufts must not depend on a cache hit.
	local.state=layout[1]
	var field_grass:Array=layout[0].duplicate()
	var shrubs:=['shrub_01','shrub_02','shrub_03','shrub_04']
	for i in 54:
		var x:=local.randf_range(-68.0,68.0)
		var z:=local.randf_range(29.0,71.0)
		if not _field_root(x,z,2.4): continue
		var p:=Vector3(x,drawn_height(x,z)-.04,z)
		scenery(shrubs[i%shrubs.size()],p,local.randf_range(.68,1.28),local.randf()*TAU,84)
	# A few weathered basalt boulders break the bare lawn.
	if _basalt_ready():
		var brng:=RandomNumberGenerator.new()
		brng.seed=64264
		var bposes:=[[],[],[],[],[],[]]
		var placed:=0
		var rock_spots:=[Vector2(-18.6,26.2),Vector2(-12.4,26.6),Vector2(-7.2,26.9),Vector2(-21.0,25.5),Vector2(-15.2,25.8),Vector2(-8.6,24.7)]
		for i in 300:
			if placed>=12: break
			var bx:float
			var bz:float
			if i<rock_spots.size():
				var rp:Vector2=rock_spots[i]
				bx=rp.x; bz=rp.y
			else:
				bx=brng.randf_range(-64.0,64.0)
				bz=brng.randf_range(20.0,68.0)
			if not _field_root(bx,bz,1.0): continue
			var bs:=brng.randf_range(.62,1.12)
			if i<5: bs=brng.randf_range(.86,1.08)
			elif bz<32.0 and bs>.88: bs=.88
			var k:=brng.randi()%6
			var bb:=Basis(Vector3.UP,brng.randf()*TAU).scaled(Vector3(bs*1.25,bs*.82,bs))
			bposes[k].append(Transform3D(bb,Vector3(bx,drawn_height(bx,bz)-bs*.30,bz)))
			for g in 3:
				var ga:=brng.randf()*TAU
				field_grass.append(_low_grass_pose(bx+cos(ga)*bs*.72,bz+sin(ga)*bs*.72,brng,brng.randf_range(.55,.95)))
			placed+=1
		for k in 6:
			if not bposes[k].is_empty(): batch(_basalt.meshes[k],bposes[k],_basalt.mats['boulder_%d'%k]).visibility_range_end=112.0
	if not field_grass.is_empty():
		wetland.batch_cover(self,'grass',field_grass,114.0)
	var trees:Array=[]
	for i in 38:
		var x:=local.randf_range(-75.0,75.0)
		var z:=local.randf_range(53.0,91.0)
		if not _field_root(x,z,3.9): continue
		var h:=local.randf_range(4.6,7.7)
		# Slight lean inland; a broken windbreak rather than even orchard rows.
		var b:=Basis(Vector3.RIGHT,local.randf_range(.05,.15))*Basis(Vector3.UP,local.randf()*TAU)
		trees.append(Transform3D(b.scaled(Vector3(h*.84,h,h)),Vector3(x,drawn_height(x,z)-.16,z)))
	crowns(trees,Vector3(.6,.72,.62),[0,1],'3f3328')
	for mat in load('res://maps/photoreal/NatureKit.gd').foliage_materials(): windy(mat)

func _field_root(x:float,z:float,wall_clearance:float)->bool:
	if coast(x,z)<25.0 or shelf(x,z)>.02 or drawn_height(x,z)<2.0: return false
	if absf(x)<6.0: return false
	for wall in 5:
		var wz:=28.0+wall*9.0+4.0*sin(x*.05+wall)+2.0*sin(x*.13+wall*2.0)
		var d:=absf(z-wz)
		var along:=fposmod(x+wall*17.0,30.0)
		if d<wall_clearance or (d<6.6 and (along<4.8 or along>28.2)): return false
	var slope:=Vector2(drawn_height(x+.75,z)-drawn_height(x-.75,z),
		drawn_height(x,z+.75)-drawn_height(x,z-.75)).length()/1.5
	return slope<.43

## The next point west carries a small white concrete harbour light on a
## footing set among basalt stubs: poured in lifts, streaked by rain and rust,
## with a door, two small windows, a ladder, a barred gallery and a glazed
## lantern under a red cap. No collision: nobody walks out to it.
const LAMP_FOOT:=.83
## Bearings on the tower (0 toward the fishing point), for what stands on it
## and for the stains that run from it.
const LAMP_DOOR:=.3
const LAMP_WINDOWS:=[Vector2(-.35,3.8),Vector2(.55,6.0)]
const LAMP_LADDER:=-1.0
var _lamp_glass:StandardMaterial3D
var _lamp_lit:=-1
var _lamp_noise:FastNoiseLite

func light():
	var at:=Vector3(LIGHT.x,0,zline(LIGHT.x)+2.5)
	at.y=maxf(height(at.x,at.z),_column_top(at.x,at.z) if scanned else -INF)-.4
	_lamp_noise=FastNoiseLite.new()
	_lamp_noise.seed=5821
	_lamp_noise.frequency=1.0
	var walls:=Mesher.surface()
	var footing:=Mesher.surface()
	var steel:=Mesher.surface()
	var iron:=Mesher.surface()
	var door:=Mesher.surface()
	var panes:=Mesher.surface()
	var cap:=Mesher.surface()
	_footing(footing,at)
	# The shaft, a shallow groove at the top of each pour.
	var shaft:=[Vector2(1.34,.8)]
	for y:float in [2.1,3.35,4.6,5.85,7.1]:
		shaft.append_array([Vector2(_lamp_radius(y-.035),y-.035),Vector2(_lamp_radius(y)-.016,y-.012),Vector2(_lamp_radius(y)-.016,y+.012),Vector2(_lamp_radius(y+.035),y+.035)])
	shaft.insert(1,Vector2(1.30,1.0))
	shaft.append_array([Vector2(.86,7.4),Vector2(.90,7.55),Vector2(1.22,7.72),Vector2(1.27,7.74),Vector2(1.27,7.92),Vector2(1.22,7.96),Vector2(0,7.96)])
	_weathered(walls,at,shaft,96)
	# The service room under the lantern, a sill round its head.
	_weathered(walls,at,[Vector2(.66,7.94),Vector2(.66,8.30),Vector2(.71,8.33),Vector2(.71,8.39),Vector2(.62,8.41),Vector2(0,8.41)],48)
	for k in 4:
		var a:=LAMP_DOOR+PI*.25+k*PI*.5
		Timber.piece(iron,Transform3D(_lamp_face(a),at+_lamp_out(a)*.655+Vector3(0,8.13,0)),Vector3(.11,.11,.035),.008)
	# Corbels under the gallery.
	for k in 12:
		var a:=LAMP_DOOR+(k+.5)*TAU/12.0
		Timber.piece(walls,Transform3D(_lamp_face(a)*Basis(Vector3.RIGHT,-.62),at+_lamp_out(a)*.99+Vector3(0,7.55,0)),Vector3(.11,.13,.42),.014)
	# The door: a concrete frame and hood, a steel leaf with its hinges.
	var face:=_lamp_face(LAMP_DOOR)
	var out:=_lamp_out(LAMP_DOOR)
	Timber.piece(walls,Transform3D(face,at+out*1.22+Vector3(0,LAMP_FOOT+.86,0)),Vector3(.92,1.76,.2),.02)
	Timber.piece(walls,Transform3D(face,at+out*1.27+Vector3(0,LAMP_FOOT+1.82,0)),Vector3(1.04,.1,.32),.02)
	Timber.piece(door,Transform3D(face,at+out*1.31+Vector3(0,LAMP_FOOT+.79,0)),Vector3(.66,1.56,.06),.008)
	for y:float in [.35,1.25]: Timber.piece(iron,Transform3D(face,at+out*1.345+face.x*-.27+Vector3(0,LAMP_FOOT+y,0)),Vector3(.14,.05,.02),.006)
	Timber.piece(iron,Transform3D(face,at+out*1.36+face.x*.22+Vector3(0,LAMP_FOOT+.8,0)),Vector3(.035,.16,.04),.008)
	for w:Vector2 in LAMP_WINDOWS:
		var turn:=_lamp_face(w.x)
		var mid:=at+_lamp_out(w.x)*(_lamp_radius(w.y)-.02)+Vector3(0,w.y,0)
		Timber.piece(walls,Transform3D(turn,mid),Vector3(.46,.62,.14),.02)
		Timber.piece(panes,Transform3D(turn,mid+turn.z*.06),Vector3(.3,.46,.04),.004)
		Timber.piece(iron,Transform3D(turn,mid+turn.z*.085),Vector3(.022,.46,.02),.004)
		Timber.piece(iron,Transform3D(turn,mid+turn.z*.085),Vector3(.3,.022,.02),.004)
		Timber.piece(walls,Transform3D(turn,mid+turn.z*.07+Vector3(0,-.34,0)),Vector3(.56,.07,.2),.014)
	# The ladder stands clear of the gallery's edge all the way up.
	var up:=_lamp_out(LAMP_LADDER)
	var across:=_lamp_face(LAMP_LADDER).x
	var low:=at+up*1.56+Vector3(0,LAMP_FOOT,0)
	var high:=at+up*1.38+Vector3(0,8.75,0)
	for side:float in [-.2,.2]:
		Mesher.rod(iron,PackedVector3Array([low+across*side,high+across*side,at+up*1.22+across*side+Vector3(0,9.0,0)]),.022,6)
	var rungs:=int((high.y-low.y)/.3)
	for i in range(1,rungs):
		var p:=low.lerp(high,i/float(rungs))
		Mesher.rod(iron,PackedVector3Array([p-across*.2,p+across*.2]),.014,5)
		var y:=p.y-at.y
		if i%5==2 and y<7.3:
			var wall:=at+up*(_lamp_radius(y)-.02)+Vector3(0,y,0)
			for side:float in [-.2,.2]: Mesher.rod(iron,PackedVector3Array([wall+across*side,p+across*side]),.016,5)
	# The gallery's rail: posts, a close row of bars and two rings.
	for k in 48:
		var a:=LAMP_DOOR+(k+.5)*TAU/48.0
		var foot:=at+_lamp_out(a)*1.19+Vector3(0,7.95,0)
		Mesher.rod(steel,PackedVector3Array([foot,foot+Vector3(0,.85,0)]),.022 if k%4==0 else .009,5)
	for y:float in [8.1,8.82]: _lamp_ring(steel,at+Vector3(0,y,0),1.19,.02 if y>8.5 else .012)
	# The lantern: glass held by ten bars and three rings.
	_lamp_glass=StandardMaterial3D.new()
	_light_glass(false)
	var glazing:=Mesher.surface()
	Mesher.lathe(glazing,at,PackedVector2Array([Vector2(.52,8.40),Vector2(.52,9.22),Vector2(0,9.22)]),20)
	for k in 10:
		var bar:=at+_lamp_out(LAMP_DOOR+k*TAU/10.0)*.533
		Mesher.rod(steel,PackedVector3Array([bar+Vector3(0,8.40,0),bar+Vector3(0,9.22,0)]),.016,6)
	for y:float in [8.43,8.81,9.19]: _lamp_ring(steel,at+Vector3(0,y,0),.535,.018)
	# The cap: a thick lip over the glass, a dome, a ventilator and its rod.
	Mesher.lathe(cap,at,PackedVector2Array([Vector2(.55,9.20),Vector2(.77,9.19),Vector2(.80,9.22),Vector2(.80,9.30),Vector2(.74,9.33),Vector2(.62,9.46),Vector2(.44,9.59),
		Vector2(.24,9.68),Vector2(.11,9.71),Vector2(.11,9.80),Vector2(.17,9.83),Vector2(.17,9.91),Vector2(.09,9.96),Vector2(.018,9.98),Vector2(.014,10.08),Vector2(0,10.08)]),32)
	Timber.put(self,walls,_lamp_concrete(at,0.0))
	Timber.put(self,footing,_lamp_concrete(at,1.0))
	Timber.put(self,steel,paint('d9d6cc',.5,.4))
	Timber.put(self,iron,paint('7d6a5c',.65,.4))
	var leaf:=_lamp_concrete(at,0.0)
	leaf.set_shader_parameter('door',1.0)
	leaf.set_shader_parameter('door_mid',at+out*1.31+Vector3(0,LAMP_FOOT+.79,0))
	leaf.set_shader_parameter('door_right',face.x)
	Timber.put(self,door,leaf)
	Timber.put(self,panes,paint('1b242b',.12,.3))
	Timber.put(self,glazing,_lamp_glass)
	Timber.put(self,cap,paint('a8352c',.45))
	if scanned: _lamp_stubs(at)

func _lamp_out(a:float)->Vector3:
	return Vector3(cos(a),0,sin(a))

## A basis whose z looks out from the tower at bearing a.
func _lamp_face(a:float)->Basis:
	return Basis(Vector3.UP,PI*.5-a)

## The shaft's radius at y over the light's foot.
func _lamp_radius(y:float)->float:
	if y<1.0: return lerpf(1.34,1.30,clampf((y-.8)/.2,0.0,1.0))
	if y<4.0: return lerpf(1.30,1.02,(y-1.0)/3.0)
	return lerpf(1.02,.86,clampf((y-4.0)/3.4,0.0,1.0))

func _lamp_ring(tool:SurfaceTool,at:Vector3,radius:float,thick:float)->void:
	var path:=PackedVector3Array()
	for i in 41: path.append(at+_lamp_out(i*TAU/40.0)*radius)
	Mesher.rod(tool,path,thick,5)

## A turned concrete part. `profile` is (radius, height) from the bottom up.
func _weathered(tool:SurfaceTool,at:Vector3,profile:Array,sides:int)->void:
	for i in profile.size()-1:
		var a:Vector2=profile[i]
		var b:Vector2=profile[i+1]
		var slope:=Vector2(b.y-a.y,a.x-b.x).normalized()
		for s in sides:
			var quad:=[]
			for c:Array in [[s,a],[s+1,a],[s+1,b],[s,b]]:
				var ring:=_lamp_out((int(c[0])%sides)*TAU/sides)
				var r:Vector2=c[1]
				quad.append([at+ring*r.x+Vector3(0,r.y,0),ring*slope.x+Vector3.UP*slope.y])
			for k:int in [0,1,2,0,2,3]: Mesher._vert(tool,quad[k][0],quad[k][1],Vector2.ZERO)

## The light's concrete (JejuLightConcrete.gdshader), with the places the rain
## and the rust run from; `footing` 1 is the bare wet footing.
func _lamp_concrete(at:Vector3,footing:float)->ShaderMaterial:
	var m:=ShaderMaterial.new()
	m.shader=preload('res://maps/photoreal/jeju/JejuLightConcrete.gdshader')
	m.set_shader_parameter('foot',at)
	m.set_shader_parameter('footing',footing)
	m.set_shader_parameter('weather_side',-1.0)
	var scan:=Fidelity.scan('concrete_wall_007')
	if not scan.is_empty():
		m.set_shader_parameter('grain_scan',scan.albedo)
		m.set_shader_parameter('grain_normal',scan.normal)
	# Bearing, height, half width, reach.
	var rains:=PackedVector4Array()
	for w:Vector2 in LAMP_WINDOWS: rains.append(Vector4(w.x,w.y-.37,.34,2.3))
	for side:float in [-.38,.4]: rains.append(Vector4(LAMP_DOOR+side,LAMP_FOOT+1.77,.16,1.5))
	m.set_shader_parameter('rains',rains)
	var rusts:=PackedVector4Array()
	for w:Vector2 in LAMP_WINDOWS:
		for side:float in [-.22,.24]: rusts.append(Vector4(w.x+side/_lamp_radius(w.y),w.y-.37,.06,1.1+absf(side)*2.5+w.y*.08))
	# Under two of the ladder's stays and two of the gallery's corbels.
	rusts.append(Vector4(LAMP_LADDER-.2,4.46,.06,1.7))
	rusts.append(Vector4(LAMP_LADDER+.2,5.98,.06,2.2))
	rusts.append(Vector4(LAMP_DOOR+1.5*TAU/12.0,7.45,.08,2.6))
	rusts.append(Vector4(LAMP_DOOR-1.5*TAU/12.0,7.45,.055,1.8))
	m.set_shader_parameter('rusts',rusts)
	return m

## The footing: a thick pad poured over the basalt, its rim broken in flat
## angular faces, its sides straight down into the rock wherever the rock
## lies. UV.x carries the height over that rock, for the wet.
func _footing(tool:SurfaceTool,at:Vector3)->void:
	const SIDES:=26
	var rows:=[]
	for s in SIDES:
		var way:=_lamp_out((s+(Mesher.salt(s*2.7)-.5)*.6)*TAU/SIDES)
		var reach:=1.93+.34*(Mesher.salt(s*3.1)-.5)+.12*_lamp_noise.get_noise_2d(way.x*2.3,way.z*2.3)
		# Some corners are knocked off: the top runs in, the edge sits low.
		var knocked:=Mesher.salt(s*7.7)<.4
		var drop:=lerpf(.1,.23,Mesher.salt(s*4.3)) if knocked else .025+.02*Mesher.salt(s*1.9)
		var back:=.11+.13*Mesher.salt(s*6.1) if knocked else .04
		var p:=at+way*(reach+.1)
		var rock:=maxf(drawn_height(p.x,p.z),_column_top(p.x,p.z) if scanned else -INF)-at.y
		var low:=minf(rock,0.0)-.45
		var edge:=LAMP_FOOT-drop
		var half:=clampf(rock+.18,low+.1,edge-.05)
		var row:=[]
		for q:Vector2 in [Vector2(1.42,LAMP_FOOT),Vector2(reach-back,LAMP_FOOT-.004),Vector2(reach,edge),
				Vector2(reach+.1*(Mesher.salt(s*5.3)-.5),half),Vector2(reach-.07+.09*(Mesher.salt(s*9.9)-.5),low)]:
			row.append([at+way*q.x+Vector3(0,q.y,0),Vector2(q.y-rock,0)])
		rows.append(row)
	var middle:=[at+Vector3(0,LAMP_FOOT,0),Vector2(1,0)]
	for s in SIDES:
		var next:int=(s+1)%SIDES
		var mid:=_lamp_out((s+.5)*TAU/SIDES)
		_flat(tool,middle,rows[s][0],rows[next][0],Vector3.UP)
		for j in 4:
			var out:=mid+Vector3.UP*(2.0 if j<2 else 0.0)
			_flat(tool,rows[s][j],rows[next][j],rows[next][j+1],out)
			_flat(tool,rows[s][j],rows[next][j+1],rows[s][j+1],out)

## One flat triangle of [place, uv], faced toward `out`.
func _flat(tool:SurfaceTool,a:Array,b:Array,c:Array,out:Vector3)->void:
	var n:Vector3=(c[0]-a[0]).cross(b[0]-a[0])
	if n.length_squared()<.0000000001: return
	n=n.normalized()
	var order:=[a,b,c]
	if n.dot(out)<0.0:
		n=-n
		order=[a,c,b]
	for v:Array in order: Mesher._vert(tool,v[0],n,v[1])

## By day the lantern is dark glass; from dusk till dawn it glows as before.
func _light_glass(lit:bool)->void:
	if _lamp_glass==null or _lamp_lit==int(lit): return
	_lamp_lit=int(lit)
	_lamp_glass.albedo_color=Color('e9d9b4') if lit else Color('51636e')
	_lamp_glass.roughness=.3 if lit else .08
	_lamp_glass.metallic=0.0 if lit else .35
	_lamp_glass.emission_enabled=true
	_lamp_glass.emission=Color('e9d9b4')
	_lamp_glass.emission_energy_multiplier=.25 if lit else 0.0

## Broken basalt column stubs crowding the footing, each standing from the
## rock under it, so the concrete meets the shore among them.
func _lamp_stubs(at:Vector3)->void:
	var rock:=_lava_mat(Color('363739'),.55,1.0,.04,'dark_rock',.55)
	rock.set_shader_parameter('mirror_level',0.0)
	rock.set_shader_parameter('barnacles',1.0)
	rock.set_shader_parameter('drums',1.0)
	rock.set_shader_parameter('rust',.95)
	rock.set_shader_parameter('column_tone',1.0)
	var local:=RandomNumberGenerator.new()
	local.seed=30817
	# All of them in one mesh: one draw.
	var points:=PackedVector3Array()
	var normals:=PackedVector3Array()
	var colours:=PackedColorArray()
	var indices:=PackedInt32Array()
	for i in 26:
		var a:=i*TAU/26.0+local.randf_range(-.08,.08)
		var p:=at+_lamp_out(a)*local.randf_range(1.98,2.55)
		var ground_at:=maxf(drawn_height(p.x,p.z),_column_top(p.x,p.z))
		var top:=minf(ground_at+local.randf_range(.04,.5),at.y+LAMP_FOOT-.14)
		var foot:=ground_at-.6
		var radius:=local.randf_range(.24,.42)
		var sides:=local.randi_range(5,7)
		if top-ground_at<.02: continue
		var stub:=JejuColumns.block_mesh(900+i,top-foot,radius,sides)
		var first:=points.size()
		var place:=Vector3(p.x,foot,p.z)
		for v:Vector3 in stub[Mesh.ARRAY_VERTEX]: points.append(v+place)
		normals.append_array(stub[Mesh.ARRAY_NORMAL])
		colours.append_array(stub[Mesh.ARRAY_COLOR])
		for j:int in stub[Mesh.ARRAY_INDEX]: indices.append(first+j)
	if points.is_empty(): return
	var all:=[]
	all.resize(Mesh.ARRAY_MAX)
	all[Mesh.ARRAY_VERTEX]=points
	all[Mesh.ARRAY_NORMAL]=normals
	all[Mesh.ARRAY_COLOR]=colours
	all[Mesh.ARRAY_INDEX]=indices
	Columns.put(self,all,rock)

## Haenyeo's orange floats (tewak) riding the swell off the point.
func diver_floats():
	var skin=paint('8f4019',.85)
	var ball:=lathe([Vector2(0,-.13),Vector2(.09,-.115),Vector2(.15,-.06),Vector2(.17,.0),Vector2(.155,.06),Vector2(.10,.115),Vector2(.03,.135),Vector2(0,.13)],20,skin,false)
	for at in [Vector3(-9,0,-22),Vector3(-12.5,0,-25.5),Vector3(18,0,-15)]:
		var root:=Node3D.new()
		add_child(root)
		root.position=at
		draw_mesh(root,ball,Vector3(0,-.02,0),skin)
		float_on_water(root,1.0)

## Two boats working the reef further out, riding the swell.
func boats():
	var a:=boat('fishing','2f5f9e')
	a.position=Vector3(118,0,-165)
	a.rotation.y=1.1
	float_on_water(a,1.0)
	var b:=boat('fishing','b83a33')
	b.position=Vector3(-26,0,-215)
	b.rotation.y=-.6
	float_on_water(b,1.0)
	_boats=[a,b]

## A bait bucket and boots on the shelf, seated on whatever step their column
## cluster stands at so raised ground never swallows them.
func gear():
	var bx:=-1.5
	var bz:=POINT_Z+7.4
	var by:=drawn_height(bx,bz)+.022+float(JejuColumns._step_at(Vector2(bx,bz),66))-.025
	if scanned:
		var bucket:Node3D=JejuSmallShapes.place_bucket(self,Vector3(bx,by,bz),.4)
		bucket.position.y=by
	else: scenery('wooden_bucket_01',Vector3(bx,by,bz),.36,.4)

## Gulls on the wind, cormorants low over the yeo, spray drifting off the
## rocks, and fish breaking over the drop-off.
func life():
	living=preload('res://maps/SeaLife.gd').new()
	# Schools hang further off the drop and out of the steep near-water views,
	# where their silhouettes read as detached green pieces on the sea.
	living.clouds=[[-16.0,-28.5,2.6,1.3,54],[13.0,-34.5,2.6,1.3,54],[-28.0,-32.0,2.4,1.1,48]]
	living.setup(self)
	var gulls=flock(Vector3(0,18,-20) if not scanned else Vector3(-14,26,-62),26,6,1.0,Color('efeeea'),Color('2b2b2e'),5.0)
	gull_cries(gulls,14.0,40.0,18.0,-5.0)
	if not scanned: flock(Vector3(-10,4,-30),14,3,1.2,Color('202224'),Color('101112'),6.5,'cormorant')
	if not scanned: drift('motes',Vector3(0,1.2,-12),Vector3(20,1.5,10),40,{'blink':0.0,'color':Color('f4fbff'),'size':.02,'wander':1.0,'rise':.4,'strength':.4})
	fish_rises(scan_rise_spots(50,3.0,-3.0),6.0,.4,Color('4a5d66'))
