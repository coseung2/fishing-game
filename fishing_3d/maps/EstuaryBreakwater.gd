extends 'res://maps/MapBase.gd'
## 솔바람항 방파제: a small harbour on Korea's east coast where a stream meets
## the sea. The angler fishes from a long concrete breakwater with tetrapods
## on its sea side and a red lighthouse at its head; the harbour basin holds
## moored fishing boats, and a sand beach with coastal pines runs off to the
## west. Swell, gulls, a boat working in and out, and surf on the beach.

const Skiff=preload('res://maps/photoreal/harbour/HarbourSkiff.gd')
const DECK:=2.0
const ROOT_Z:=34.0
const HEAD_Z:=-56.0
const EAST_X:=40.0
const HarbourBake:=preload('res://maps/photoreal/harbour/HarbourBake.gd')
const RockKit:=preload('res://maps/RockKit.gd')
const Harbour:=preload('res://maps/photoreal/Harbour.gd')
const HarbourVillage:=preload('res://maps/photoreal/harbour/HarbourVillage.gd')
const HarbourParapet:=preload('res://maps/photoreal/harbour/HarbourParapet.gd')
const Fishery:=preload('res://maps/photoreal/harbour/HarbourFisheryArchitecture.gd')
const FisheryModel:=preload('res://maps/photoreal/harbour/HarbourFisheryModel.gd')
const ChannelLetters:=preload('res://maps/photoreal/harbour/HarbourChannelLetters.gd')
const CoopEmblem:=preload('res://maps/photoreal/harbour/HarbourCoopEmblem.gd')
const Timber:=preload('res://maps/photoreal/Timber.gd')
const Mesher:=preload('res://assets/AquariumMeshes.gd')
const MarketStall:=preload('res://maps/photoreal/MarketStall.gd')
const StemProfile:=preload('res://maps/photoreal/StemProfile.gd')
const PROP_WEAR:=preload('res://maps/photoreal/harbour/HarbourPropWear.gdshader')
const DRUM_TIDE:="res://assets/photoreal/solbaram_harbour/drums/solbaram_drum_tideblue.tscn"
const DRUM_OAT:="res://assets/photoreal/solbaram_harbour/drums/solbaram_drum_oatopen.tscn"
const METER_SCENE:="res://assets/photoreal/solbaram_harbour/meter/SolbaramMeter.tscn"
const AFRAME_L0:="res://assets/photoreal/solbaram_harbour/aframe/solbaram_aframe_l0.glb"
const AFRAME_L1:="res://assets/photoreal/solbaram_harbour/aframe/solbaram_aframe_l1.glb"
const LAUNDRY_SCENE:="res://assets/photoreal/solbaram_laundry/SolbaramLaundry.tscn"
const LIFE_FAR:=65.0
## Tree kinds whose low boughs are cleared in the walking eye band.
const TREE_PRUNE_KINDS:Array[String]=["pine_a","pine_b"]
## The auction hall's board and scale under the open piloti floor: in the west
## bay between the front pillars (9.0 and 13.2), on the 1.30m quay apron and
## clear of the 41.6m street lamp, cart, washstand and rear piloti equipment.
var market_board:=Transform3D(Basis(Vector3.UP,PI),Vector3(11.0,2.72,ROOT_Z+6.8))

func _init():
	super()
	walk_radius=100.0

# Shared hillside kit instance: prepared before the auction hall so owners
# outside rows 1..4 (row 0 houses, hall office, cooperative) can append deep
# room windows to the same four batches before finish().
var _hillside_instance: HarbourVillage = null
var _row_window_proposals := 0
var _row_window_inserted := 0
var _life_houses:Array=[]
# Direct signs still awaiting the main thread count toward facade name ordinals.
var _pending_sign_labels:=0
var _laundry_lines:Array=[]
var _laundry_show:=true
var _laundry_primed:=false

func _hillside_kit() -> HarbourVillage:
	if _hillside_instance==null:
		_hillside_instance=HarbourVillage.new()
		_hillside_instance.keeper=self
		_hillside_instance.prepare()
	return _hillside_instance

## World AABB of a deep-room window's interior volume (add_window_insert_758
## scales its 1.40 x 1.20 m module to the aperture; room walls reach ~1.03 m in).
static func _window_room_box(wall_pose:Transform3D,aperture:Vector2)->AABB:
	var sx:=aperture.x*.537+.02
	var box:=AABB(wall_pose*Vector3(-sx,-.02,-1.04),Vector3.ZERO)
	for x:float in [-sx,sx]:
		for y:float in [-.02,aperture.y+.02]:
			for z:float in [-1.04,-.02]:
				box=box.expand(wall_pose*Vector3(x,y,z))
	return box

func _row_window_insert(wall_pose:Transform3D,aperture:Vector2,style:int,seed_value:int,side:int,floor_no:int,bay_no:int,hillside,rooms:Array)->bool:
	_row_window_proposals+=1
	var box:=_window_room_box(wall_pose,aperture)
	for other:AABB in rooms:
		if box.intersects(other): return false
	var h:=posmod(seed_value*31+side*17+floor_no*13+bay_no*7,10)
	var state:=1 if h<3 else (2 if h<5 else 0)
	if not hillside.add_window_insert_758(wall_pose,aperture,style%3,state,false): return false
	rooms.append(box)
	_row_window_inserted+=1
	return true

## Regular windows of the two front-row fishery buildings. A deep room that
## would interpenetrate an accepted neighbour room (corner bays of walls that
## meet) keeps its old window instead of showing a partition inside a room.
func _fishery_window_plan(openings:Array,kind:int)->Dictionary:
	var strip:Array=[]
	var inserts:Array=[]
	var rooms:Array=[]
	for op:Dictionary in openings:
		if op.mode!="window": continue
		var tf:Transform3D=op.turn
		var aperture:=Vector2(float(op.width),float(op.height))
		var wall_pose:=tf*Transform3D(Basis(),Vector3(float(op.x),float(op.mid)-aperture.y*.5,float(op.deep)))
		var box:=_window_room_box(wall_pose,aperture)
		var clear:=true
		for other:AABB in rooms:
			if box.intersects(other):
				clear=false
				break
		if not clear: continue
		var gstyle:=int(op.style)
		var style:=posmod(gstyle+int(op.side)*2+int(op.bay),3)
		var state:=0
		if gstyle%4==0: state=1 if posmod(gstyle+int(op.side)+int(op.floor),2)==0 else 2
		rooms.append(box)
		strip.append(op)
		inserts.append({'pose':wall_pose,'aperture':aperture,'style':style,'state':state,'far':false,'kind':kind,'side':int(op.side),'floor':int(op.floor),'bay':int(op.bay)})
	return {'strip':strip,'inserts':inserts}

func _add_window_inserts(hillside,inserts:Array)->void:
	if inserts.is_empty(): return
	var count:=0
	for ins:Dictionary in inserts:
		if hillside.add_window_insert_758(ins.pose,ins.aperture,int(ins.style),int(ins.state),bool(ins.far)):
			count+=1
		else:
			push_warning("EstuaryBreakwater: deep window insert failed for kind %d side %d floor %d bay %d" % [int(ins.kind),int(ins.side),int(ins.floor),int(ins.bay)])
	print("DEEP_WINDOWS kind ",int(inserts[0].kind)," inserted ",count," of ",inserts.size())

## The shoreline's z: a curving sand beach in the west, straight quay walls
## in front of the village.
func zs(x:float)->float:
	# Ease the curving west beach into the straight quay wall without a step
	# in the shoreline; a hard switch left a steep ground wedge by the wall.
	var beach:=37.0+2.4*sin(x*.06)
	return lerpf(beach,float(ROOT_Z),smoothstep(-10.0,-2.0,x))
func on_breakwater(x:float,z:float)->bool:
	return (absf(x)<2.7 and z>HEAD_Z-3 and z<ROOT_Z+1) or (absf(x-EAST_X)<2.3 and z>-30 and z<ROOT_Z+1)
## East of the quay the coast is natural sand again: ease the terrace into the
## sea over a shallow shelf instead of a vertical 1.2 m step at zs().
func _east_natural(x:float)->float:
	# East of the quay the shore is natural sand; the quay front behind the
	# concrete wall stays a vertical terrace.
	return smoothstep(EAST_X+1.0,EAST_X+7.0,x)
## The eastern sandbar's shore wanders out of the straight quay line: a low
## curved beach between the quay and the stream mouth, not a wedge cut by a rule.
func _east_shore(x:float)->float:
	var n:=_east_natural(x)
	if n<=0.0: return 0.0
	var u:=(x-(EAST_X+1.0))*.075
	return n*(1.25*sin(u+.35)+.65*sin(u*2.1+1.4)+.32*sin(u*3.7+2.2))
const TRAIL_PTS:=[Vector2(-36.0,42.5),Vector2(-29.0,45.5),Vector2(-23.0,51.0),Vector2(-18.0,57.5),Vector2(-13.0,62.0),Vector2(-8.0,62.5),Vector2(-4.9,61.25)]
## Trunk collider half-width (.31) plus Walker capsule radius (.32), with a few
## centimetres to spare: no tree grows or collides on the footpath.
const TRAIL_TRUNK_CLEAR:=.31+.32+.06
func _trail_distance(x:float,z:float)->float:
	var p:=Vector2(x,z);var best:=INF
	for i in TRAIL_PTS.size()-1:
		best=minf(best,p.distance_to(Geometry2D.get_closest_point_to_segment(p,TRAIL_PTS[i],TRAIL_PTS[i+1])))
	return best
## A bough crossing the footpath at eye height reads as a rubber pipe at arm's
## length. Test the scan's own bark geometry in the 1.2-2.2 m band and turn the
## tree until that band leaves the lane, or drop it when no turn clears.
func _bark_path_points(trees,id:String)->PackedVector3Array:
	var out:=PackedVector3Array()
	var meshes:Array=trees.meshes(self,id,.01)
	if meshes.is_empty(): return out
	var mesh:ArrayMesh=meshes[0]
	for s in mesh.get_surface_count():
		var m:=mesh.surface_get_material(s) as ShaderMaterial
		if m==null or m.shader==null or not m.shader.resource_path.ends_with('TreeBark.gdshader'): continue
		var arr:=mesh.surface_get_arrays(s)
		var vs:Variant=arr[Mesh.ARRAY_VERTEX]
		if vs is PackedVector3Array:
			for v:Vector3 in vs:
				if v.y>=0.0 and v.y<=7.5: out.append(v)
	return out
func _tree_clears_path(pts:PackedVector3Array,tree_h:float,hx:float,hz:float,xf:Transform3D)->bool:
	if pts.is_empty(): return true
	var unit:=1.0/maxf(tree_h,.01)
	var wt:=Transform3D(xf.basis*unit,xf.origin)
	var ground:=float(drawn_height(xf.origin.x,xf.origin.z))
	for v in pts:
		var wv:=wt*v
		var hy:=wv.y-ground
		if hy<1.15 or hy>2.25: continue
		if _trail_distance(wv.x,wv.z)<hx: return false
	return true
func _turn_trees_off_path(poses:Dictionary)->Dictionary:
	var trees=load("res://maps/photoreal/ScanTrees.gd")
	var bark:={}
	var heights:={}
	for id:String in ["broad_a","broad_b","pine_a","pine_b"]:
		var meshes:Array=trees.meshes(self,id,.01)
		heights[id]=trees.height(id)
		bark[id]=_bark_path_points(trees,id)
	# Store the decisions, not mesh Resources or rounded copies of world transforms.
	# Guard against asset/import and lot changes not covered by the script key.
	var inputs:=[]
	for id:String in poses:
		var grounds:=PackedFloat64Array()
		for xf:Transform3D in poses[id]:
			if _path_candidate(xf): grounds.append(drawn_height(xf.origin.x,xf.origin.z))
		inputs.append([id,poses[id],grounds])
	var stamp:=HashingContext.new()
	stamp.start(HashingContext.HASH_SHA256)
	stamp.update(var_to_bytes([inputs,bark,heights]))
	var key:=stamp.finish()
	var make:=func()->Dictionary: return {'key':key,'turns':_path_turns(poses,bark,heights)}
	var part:Variant=keep('harbour_path_turns',make)
	if not (part is Dictionary and part.get('key')==key and _turns_fit(part.get('turns'),poses)):
		part=make.call()
	var turned:=0;var dropped:=0
	for id:String in poses:
		var stay:Array=[]
		var choices:PackedByteArray=part.turns[id]
		for i in choices.size():
			var k:=int(choices[i])
			var xf:Transform3D=poses[id][i]
			if k==7: dropped+=1
			elif k==0: stay.append(xf)
			else:
				var step:int=[0,1,-1,2,-2,3,-3][k]
				stay.append(Transform3D(Basis(Vector3.UP,float(step)*PI*.25)*xf.basis,xf.origin))
				turned+=1
		poses[id]=stay
	return {"rotated":turned,"removed":dropped}

func _path_candidate(xf:Transform3D)->bool:
	var x:=xf.origin.x;var z:=xf.origin.z
	return x>=-58.0 and x<=50.0 and z>=40.0 and z<=100.0 and _trail_distance(x,z)<=7.0

static func _turns_fit(turns:Variant,poses:Dictionary)->bool:
	if not turns is Dictionary or turns.size()!=poses.size(): return false
	for id:String in poses:
		var row:Variant=turns.get(id)
		if not row is PackedByteArray or row.size()!=poses[id].size(): return false
		for k in row:
			if k>7: return false
	return true

func _path_turns(poses:Dictionary,bark:Dictionary,heights:Dictionary)->Dictionary:
	var order:=[1,-1,2,-2,3,-3]
	var turns:={}
	for id:String in poses:
		var codes:=PackedByteArray()
		for xf:Transform3D in poses[id]:
			var code:=0
			if bark.has(id) and _path_candidate(xf):
				var pts:PackedVector3Array=bark[id]
				var h:=float(heights[id])
				if not _tree_clears_path(pts,h,1.50,1.50,xf):
					code=7
					for i in order.size():
						var tf:=Transform3D(Basis(Vector3.UP,float(order[i])*PI*.25)*xf.basis,xf.origin)
						if _tree_clears_path(pts,h,1.50,1.50,tf):
							code=i+1
							break
			codes.append(code)
		turns[id]=codes
	return turns
## The intertidal bed is not the high-water trace used to plant the dunes.
## These compact lobes are actual low sand tongues and return channels.
## At a fixed x the wet/dry cross-section remains monotone: even the
## deepest channel has an open exit. Nobody is trapped in an inland pit.
## The two paved walls, river mouth, berm and village retain their profiles.
const STRAND_BEDS := [
	Vector3(-106.0, 8.0, 1.7), Vector3(-91.0, 5.0, -2.1),
	Vector3(-78.0, 10.0, 2.7), Vector3(-63.0, 4.8, -1.8),
	Vector3(-54.0, 6.0, 1.1), Vector3(-41.0, 4.8, -2.6),
	Vector3(-30.0, 7.0, 2.4), Vector3(-20.0, 4.0, -1.25),
	Vector3(74.0, 5.0, -1.6), Vector3(83.0, 7.0, 2.0),
	Vector3(99.0, 6.0, -2.3), Vector3(113.0, 8.0, 1.8)
]

func _bed_distance(x:float,z:float)->float:
	var d:=z-zs(x)-_east_shore(x)
	if absf(d)>=10.0 or (x> -15.0 and x<66.0): return d
	# A shoal runs diagonally offshore rather than being a parallel offset
	# of the whole beach. A compact smooth falloff closes it at both ends.
	var offset:=0.0
	for bed:Vector3 in STRAND_BEDS:
		var u:=absf((x-bed.x-.21*d)/bed.y)
		if u<1.0:
			var k:=1.0-u*u
			offset+=bed.z*k*k*k
	return d+offset*(1.0-smoothstep(1.0,10.0,absf(d)))

func shore(x,z):
	if on_breakwater(x,z): return 1.0
	var d:=_bed_distance(x,z)
	if d<0: return d
	# The stream's channel cuts the land east of the harbour.
	return minf(d,absf(x-54.0)-5.5-1.5*sin(z*.05))
func height(x,z):
	var nat0:=_east_natural(x)
	var d:=_bed_distance(x,z)
	var river=absf(x-54.0)-5.5-1.5*sin(z*.05)
	if d<0:
		var depth=.35+minf(-d,40)*.16+noise.get_noise_2d(x*.3,z*.3)*.3
		# Dredged to 3.4 m in the basin, falling away over the bar outside it.
		if x>3 and x<EAST_X-2: depth=lerpf(depth,minf(depth,3.4),smoothstep(-52.0,-24.0,z))
		# West of the quay the natural beach also keeps its shallow shelf.
		var nat:=maxf(_east_natural(x),1.0-smoothstep(-4.0,-1.0,x))
		if nat>.0:
			var off:float=-float(d)
			var shelf:float=.02+.12*off+.20*float(smoothstep(1.5,7.0,off))
			depth=lerpf(depth,minf(depth,shelf),nat)
		# Join the upper shore at zero instead of a fixed two-centimetre step.
		if nat>.0:
			depth*=lerpf(1.0,smoothstep(0.0,.40,-float(d)),nat)
		return -depth
	if river<0:
		return -(.02+minf(-river,4)*.18+minf(maxf(-river-4.0,0.0),20.0)*.12)
	var bank=minf(d,river)
	# The village terrace behind the quay, rising at its back into the hill.
	var east:float
	if x<EAST_X+6:
		# Behind the quay street the lanes climb, so each row looks over the last.
		east=1.2+maxf(0,z-54)*.43
	else:
		east=1.2+maxf(0,bank-3)*.18+maxf(0,z-72)*.24*smoothstep(2.0,34.0,river)
	# Beach, dunes, then the pine-covered hillside, eased into the terrace.
	var west=minf(bank,6)*.11+maxf(0,bank-6)*.25+maxf(0,bank-22)*.22
	west+=smoothstep(4,14,bank)*noise.get_noise_2d(x*.9,z*.9)*.7
	if scanned and x<-8.0:
		# The swash has thrown up a berm with cusps along it; above it the dry
		# sand lies trodden and blown.
		var crest:float=4.3+.75*sin(x*.33)
		var side:float=bank-crest
		west+=smoothstep(-8.0,-14.0,x)*(.17*exp(-side*side*(1.4 if side<0.0 else .35))+.09*smoothstep(1.0,4.0,bank)*noise.get_noise_2d(x*5.0,z*5.0))
	# The quay terrace is engineered, but its west neighbour meets the bed
	# continuously. Do not leave a curb at the waterline at x=-20..-6.
	var quay_mix:=smoothstep(-22.0,-4.0,x)
	var terrace:=smoothstep(-5.0,-2.0,x)
	var h=lerpf(west,east,quay_mix*lerpf(smoothstep(0.0,7.0,bank),1.0,terrace))
	var nat:=nat0
	if nat>.0:
		h=lerpf(h,east*smoothstep(0.0,6.5,bank),nat)
	# The stream comes down a valley that opens toward the harbour.
	h+=maxf(0,z-84)*(.17+.42*noise.get_noise_2d(x*.35,z*.35))*smoothstep(2.0,40.0,river)
	return minf(h,55)
func ground_color(x,z)->Color:
	# Alpha 0 is sand and gravel, alpha 1 the grassy, wooded ground.
	var east_nat:=_east_natural(x)
	var d:=_bed_distance(x,z)
	var east_bank:=minf(d,absf(x-54.0)-5.5-1.5*sin(z*.05))
	var n=noise.get_noise_2d(x*2.5,z*2.5)
	var grass=Color('e4e8cf').lerp(Color('b8c29c'),smoothstep(20,44,d+maxf(0,z-80)))*(.94+.1*n)
	if d<0:
		var c=Color('c9bc9c').lerp(Color('8f8a76'),clampf(-d/14,0,1))
		if scanned:
			var dark:=smoothstep(0.0,2.2,-d)
			c=c.lerp(Color('4d5450'),dark*(.78 if x>2.0 and x<EAST_X else .70))
			# Same mineral under and above the lap. The water and wet-film
			# shaders already supply absorption and roughness at contact.
			var natural:=maxf(1.0-smoothstep(-12.0,-4.0,x),east_nat)
			var grains:=Color('d9d2c2').lerp(Color('b9b2a3'),clampf(.5+1.1*noise.get_noise_2d(x*.55+40.,z*.9),0.,1.0))
			var rim_w:float=smoothstep(-115.,-103.,x)*(1.-smoothstep(-6.,-2.,x)) if x< -4.0 else east_nat
			var rim_grains:=grains.lerp(grains*Color(.52,.50,.47),rim_w)
			var bed_grains:=rim_grains.lerp(grains*.91,smoothstep(0.0,2.2,-float(d)))
			c=c.lerp(bed_grains,natural*(1.0-smoothstep(0.0,4.5,-float(d))))
		return Color(c.r,c.g,c.b,0)
	var sand:Color
	var to_grass:float
	var wet_region:=0.0
	if x<-4:
		sand=Color('ead9b4').lerp(Color('dccaa3'),.5+n*.5)
		if scanned:
			wet_region=smoothstep(-115.,-103.,x)*(1.-smoothstep(-6.,-2.,x))
			# Granite sand, paler and greyer than river sand, in broad drifts.
			sand=Color('d9d2c2').lerp(Color('b9b2a3'),clampf(.5+1.1*noise.get_noise_2d(x*.55+40.,z*.9),0.,1.))
		to_grass=smoothstep(9,15,d)
	else:
		sand=Color('b4b0a6')*(.95+.06*n)
		var nat:=east_nat
		if scanned and nat>.0:
			# The east sandbar is the same coastal sand, not a flat grey plate.
			var granite:=Color('d9d2c2').lerp(Color('b9b2a3'),clampf(.5+1.1*noise.get_noise_2d(x*.55+40.,z*.9),0.,1.))
			sand=sand.lerp(granite,nat)
			wet_region=nat
		to_grass=smoothstep(56,66,z)*.9+.1*smoothstep(72,80,z)
	if scanned and wet_region>.0:
		var wet_top:=2.50+1.3*noise.get_noise_2d(x*1.1,17.)+.5*noise.get_noise_2d(x*4.,31.)
		# East, measure from whichever water edge is nearer (sea or stream), so
		# the dark wet band follows the stream bank too, not only the quay line.
		var wet_d: float = east_bank if (east_nat>.0 and x>-4.0) else d
		var wet:=wet_region*(1.-smoothstep(wet_top*.55,wet_top,wet_d))
		sand=sand.lerp(sand*Color(.52,.50,.47),wet)
	var river=absf(x-54)-7.0
	if river<4: to_grass=minf(to_grass,smoothstep(0,4,river))
	if scanned:
		grass=grass.lerp(Color('5f6b45'),.75).darkened(.12*n) # Needles, moss and shade under the wood.
		if x>-10.0: grass=grass.lerp(Color('4a5233'),.8*smoothstep(70.0,84.0,z))
	var c=sand.lerp(grass,to_grass)
	if scanned and x>-40.0 and x<2.0 and z>40.0 and z<66.0:
		var tr:=_trail_distance(x,z)
		if tr<1.35:
			var tw:float=1.0-float(smoothstep(.55,1.30,tr))
			var dirt:Color=Color('9a8763')*(.90+.18*n)
			c=c.lerp(dirt,tw*.92)
			to_grass*=(1.0-tw*.88)
	return Color(c.r,c.g,c.b,to_grass)
func spawn()->Dictionary:
	return {'position':Vector3(1.3,DECK+.62,-16),'yaw':-1.42,'pitch':-.16}
func reset_point()->Dictionary:
	return spawn()
func cast_blocked(target:Vector3)->bool:
	# The breakwaters, the tetrapod apron and the boats along the quay.
	if on_breakwater(target.x,target.z): return true
	if target.x>-10 and target.x<0 and target.z>HEAD_Z-8 and target.z<ROOT_Z: return true
	if target.z>27 and target.x>4 and target.x<EAST_X-3: return true
	return false
func ambience()->Dictionary:
	return {'birds':-26.0,'wind':-17.0,'shore':-8.0,
		'birds_stream':'res://maps/audio/gulls.ogg','shore_stream':'res://maps/audio/lapping.ogg'}

func build():
	# Photoreal tier: the place's look.paint/surface already cover the quay,
	# shed and boats; binding the place lets the shared props use its paint
	# keys and the prop scans for the flat metal they add.
	Props.bind_place(self)
	_seed_construction(31337)
	set_wind(Vector2(-.6,.8),.75)
	terrain()
	if scanned and _land!=null and _land.material_override is ShaderMaterial:
		_land.material_override.set_shader_parameter('sheen',.14)
		# Keep the wooded slope and forest floor readable under the moon without
		# raising the place's exposure (Ground.gdshader's own night soil lift).
		_land.material_override.set_shader_parameter('night_soil',1.0)
		_land.material_override.set_shader_parameter('night_soil_w',1.0)
		_land.material_override.set_shader_parameter('night_soil_far',1.0)
	breakwater()
	tetrapods()
	lighthouse(Vector3(0,DECK,HEAD_Z),Color('c8352d'))
	east_breakwater()
	quay()
	village()
	beach()
	weather({
		'horizon':Vector3(.78,.86,.92),'zenith':Vector3(.27,.48,.75),
		'cloud_light':Vector3(.98,.98,.97),'cloud_dark':Vector3(.66,.72,.8),'cover':Vector2(.32,.7),
		'ambient':Color('c9dbe8'),'ambient_energy':.86,
		'fog':.0042,'fog_color':Color('a9c0d2'),'sun_scatter':.08,
		'sun_angle':Vector3(-42,153,0) if scanned else Vector3(-38,-118,0),'sun_color':Color('fff1dc'),'sun_energy':1.2,
		'deep':Vector3(.02,.13,.22),'shallow':Vector3(.055,.165,.165) if scanned else Vector3(.05,.27,.32),
		'reflect_far':Vector3(.72,.84,.95),'reflect_near':Vector3(.62,.78,.88),
		'shelter':Vector4(0.0,EAST_X,-34.0,ROOT_Z+4.0),'run_to':Vector2(.62,.78),
		'swell':.13,'murk':.85,'water_size':900.0,
		'tonemap':Environment.TONE_MAPPER_FILMIC,'exposure':1.1,'white':6.0,'bloom':.18,
		'mirror_far':2000.0,
	})
	if scanned and water!=null and water.material_override is ShaderMaterial:
		# Coastal water loses its blue as well as its red: pale sand and stone
		# under a metre of it go olive and dim, never turquoise.
		water.material_override.set_shader_parameter('absorb',Vector3(.62,.235,.25))
		# Depth on the real bed drives the water/foam edge. Keep a crisp
		# contact on vertical harbour walls but let it recede on flat sand.
		water.material_override.set_shader_parameter('shallow_fade',.22)
		water.material_override.set_shader_parameter('edge_steep',1.0)
		# The beach's own sand (Ground.gdshader, strand), along zs().
		for soil:MeshInstance3D in find_children('*','MeshInstance3D',true,false):
			var m:=soil.material_override as ShaderMaterial
			if m!=null and m.shader!=null and m.shader.resource_path.ends_with('/Ground.gdshader'):
				m.set_shader_parameter('strand',Vector4(37.0,2.4,.06,-4.0))
				m.set_shader_parameter('strand_grade',.11)
		# The swell breaks on the armour and laps the walls.
		var froth:=Image.create_from_data(SURF_W,SURF_D,false,Image.FORMAT_R8,keep('surf',_surf_map))
		water.material_override.set_shader_parameter('surf_map',ImageTexture.create_from_image(froth))
		water.material_override.set_shader_parameter('surf_at',Vector4(SURF_X,SURF_Z,SURF_W*SURF_STEP,SURF_D*SURF_STEP))
		water.material_override.set_shader_parameter('surf_far',SURF_FAR)
		_water_mat=water.material_override as ShaderMaterial
		if _water_mat!=null:
			_water_day={'deep':_water_mat.get_shader_parameter('deep'),'shallow':_water_mat.get_shader_parameter('shallow'),'wobble':_water_mat.get_shader_parameter('mirror_wobble'),'shelter':_water_mat.get_shader_parameter('shelter')}
			_water_mat.set_shader_parameter('night_spec',1.0)
			# Keep the drowned-rock surf as open lace, not a solid white sheet,
			# and hold its brightness down under the moon.
			_water_mat.set_shader_parameter('foam_lace',1.0)
	if scanned:
		# The coast range: long wooded spurs, bluer the further back.
		var island:=preload('res://maps/photoreal/Columns.gd')
		for hill:Array in [[-250,250,190,64,71],[-120,330,210,82,72],[60,340,230,96,73],[230,280,200,70,74],[340,190,150,46,75],[-360,180,170,48,76],[-40,620,420,190,77],[330,560,380,160,78],[-420,480,360,150,79]]:
			var ridge:MeshInstance3D=island.island(self,Vector3(hill[0],-8,hill[1]),hill[2],hill[3],hill[4],0.0)
			# Wooded, not mown, and paler and bluer with every spur further back.
			var off:=smoothstep(180.0,700.0,Vector2(hill[0],hill[1]).length())
			var cloth:=ridge.material_override as StandardMaterial3D
			if cloth==null: cloth=ridge.mesh.surface_get_material(0) as StandardMaterial3D
			if cloth!=null: cloth.albedo_color=Color(2.05,1.95,2.95).lerp(Color(3.3,3.5,6.9),off)
	else:
		ridges(Vector3(0,0,0),330,PI*.55,PI*1.45,70,'5d7064',.6,140,3.0)
		ridges(Vector3(0,0,0),250,PI*.62,PI*1.3,38,'4f6355',.5,120,9.0)
	life()
	_night_lights()
	waterside_kit()
	_lay_beach_grass()
	Props.release()

## The ground, on its own so the kit sheet (tools/scenery/place_kit_preview.gd)
## can lay it as the game does.
func terrain():
	noise.seed=9003
	noise.frequency=.05
	ground(230,1.3,preload('res://nature/rocky_terrain_02Diffuse.webp'),preload('res://nature/rocky_terrain_02nor_gl.webp'),.16,.5,
		[preload('res://assets/materials/bicolour_gravel_diff.webp'),preload('res://assets/materials/bicolour_gravel_nor.webp'),.45,1.6])

## Photoreal waterside kit (MapBase.waterside_kit, tools/scenery/README.md
## section 1): only low grass, in one or two clumps on each 10 m of two
## stretches: the west beach's dry sand bank above the surf (x -52 to -12,
## where the surf strip ends at z 40.55) and the stream's earth banks east
## of the village (z 38 to 58, both sides). None on the surf, the concrete or
## the tetrapods; no trees, rocks or deadwood.
const DUNE_FROM:=-52.0
const DUNE_TO:=-12.0
## The surf strip on the sand (beach()) reaches z 40.55; the dune's clumps
## start a metre above it.
const SURF_TOP:=41.6
## How deep (in shore distance) a dune clump is: from DUNE_LOW, or from a
## metre above the surf where that is higher, to DUNE_BAND more.
const DUNE_LOW:=4.8
const DUNE_BAND:=2.0
const BANK_FROM:=38.0
const BANK_TO:=58.0
## A bank clump's shore distance from the stream (its own reeds stand -0.3
## to 1.8 m from it; beach() leaves them out in the clumps).
const BANK_D:=Vector2(.4,1.8)
const STREAM_X:=54.0
const KIT_STEP:=10.0
func _dune_low(x:float)->float:
	return maxf(DUNE_LOW,SURF_TOP-zs(x))
func _stream_edge(z:float)->float:
	return 5.5+1.5*sin(z*.05)
func kit_spot(rng:RandomNumberGenerator,_band:String,_d_from:float,_d_to:float)->Vector2:
	var c:=Vector3(DUNE_TO,1.0,0.0)
	_kit_last=-1
	if not _clumps().is_empty():
		_kit_last=rng.randi()%_kit_clumps.size()
		c=_kit_clumps[_kit_last]
	var along:=c.x+rng.randf_range(-c.y,c.y)
	if c.z==0.0:
		var low:=_dune_low(along)
		return Vector2(along,zs(along)+rng.randf_range(low,low+DUNE_BAND))
	var d:=rng.randf_range(BANK_D.x,BANK_D.y)
	return Vector2(STREAM_X+c.z*(_stream_edge(along)+d),along)
## The clumps (middle along the stretch, half its length, stretch: 0 the
## dune, its middle an x; -1 and 1 the stream's west and east banks, its
## middle a z): one clump of 1.4 to 1.8 m or two of 0.9 to 1 m in every 10 m.
## Fixed by the kit's seed, so the sheet and the game lay the same ones.
var _kit_clumps:=PackedVector3Array()
func _clumps()->PackedVector3Array:
	if not _kit_clumps.is_empty() or not look.get('kit') is Dictionary: return _kit_clumps
	var r=RandomNumberGenerator.new()
	r.seed=int(look.kit.get('seed',1))+1
	for stretch:Vector3 in [Vector3(0.0,DUNE_FROM,DUNE_TO),Vector3(-1.0,BANK_FROM,BANK_TO),Vector3(1.0,BANK_FROM,BANK_TO)]:
		var top:=stretch.z
		while top>stretch.y+.5:
			var n:=1 if r.randf()<.5 else 2
			var share:=KIT_STEP/n
			for i in n:
				var half:=r.randf_range(.7,.9) if n==1 else r.randf_range(.45,.5)
				var mid:=top-share*(i+.5)
				var slack:=maxf(share*.5-half-.3,0.0)
				_kit_clumps.append(Vector3(mid+r.randf_range(-slack,slack),half,stretch.x))
			top-=KIT_STEP
	return _kit_clumps
## Which clumps the kit's grass actually went into: kit_spot notes the clump
## it picked, kit_keep (called only for a tuft that is placed) marks it.
var _kit_last:=-1
var _kit_filled:={}
func kit_keep(_piece:String,_at:Vector2,_scale:float)->bool:
	if _kit_last>=0: _kit_filled[_kit_last]=true
	return true
## True inside one of the clumps the kit filled (with a little room round
## it): the dune grass and the stream's reeds leave their own out there.
## Clumps that got no tuft keep the old grass.
func _in_clump(x:float,z:float)->bool:
	if not scanned: return false
	var clumps:=_clumps()
	for i in clumps.size():
		if not _kit_filled.has(i): continue
		var c:=clumps[i]
		if c.z==0.0:
			# Only the clump's own band and a little above it: the dune grass
			# below it, toward the surf, stays.
			var bank:=z-zs(x)
			if absf(x-c.x)<c.y+.5 and bank>=_dune_low(x) and bank<_dune_low(x)+DUNE_BAND+.5: return true
		elif signf(x-STREAM_X)==c.z and absf(z-c.x)<c.y+.5 and absf(x-STREAM_X)<_stream_edge(z)+BANK_D.y+.5:
			return true
	return false
## Only on the two stretches: the dune above the surf, the stream's banks.
func kit_clear(x:float,z:float,_margin:float)->bool:
	if on_breakwater(x,z): return false
	if x>=DUNE_FROM and x<=DUNE_TO: return z>=SURF_TOP
	return z>=BANK_FROM and z<=BANK_TO and absf(x-STREAM_X)<12.0

## Photoreal tier: the breakwater cast in lengths over the old slabs, which keep
## only their colliders; the sea wall with its step, the painted kerb and the
## tyres on the harbour side, and a pipe rail on base plates.
func _breakwater_scan()->void:
	var body:=Harbour.cast_concrete(Color('5d5b56'))
	var cap:=Harbour.cast_concrete(Color('6a6862'),.38)
	var deck:=Harbour.cast_concrete(Color('625f59'),.34)
	var far:=ROOT_Z+.6
	var wall:=_cast_skin(Vector3(0,-8.0,0),5.4,9.72,HEAD_Z-2.0,far,7.5,11,.05,body)
	wall.name="SolbaramCastSeawall"
	wall.layers|=8
	if scanned:preload("res://maps/photoreal/harbour/HarbourConcreteWear.gd").encrust(self,[[wall.mesh,[wall.transform]]])
	deck.set_shader_parameter('traces',1.0)
	for k in PITCHES.size(): deck.set_shader_parameter('pitch_%d'%k,Vector4(PITCHES[k].x,PITCHES[k].y,PITCHES[k].z,k*7.3))
	var deck_node:=_cast_skin(Vector3(.42,DECK-.30,0),4.62,.312,HEAD_Z-2.0,far,3.75,12,.018,deck,Transform3D.IDENTITY,DECK)
	deck_node.name='SolbaramWalkDeck'
	deck_node.layers|=8
	# The imported parapet consumes only the original structural blocks.
	var parapet_report:Dictionary={'blocks':[]}
	Harbour.cast(null,Vector3(-2.25,DECK-.30,0),.92,1.52,HEAD_Z-2.0,far,7.5,13,.06,true,parapet_report)
	var imported:=HarbourParapet.place(self,parapet_report.blocks,cap)
	var make_cap:=func()->SurfaceTool:
		var tool:=Mesher.surface()
		if imported:
			var wear:=preload('res://maps/photoreal/harbour/HarbourConcreteWear.gd')
			for i in range(1,parapet_report.blocks.size()):
				var before:Dictionary=parapet_report.blocks[i-1]
				var next:Dictionary=parapet_report.blocks[i]
				wear.joint_fill(tool,Vector3(-2.25,DECK-.30+1.52*.5,float(next.start)),HarbourParapet.BACKER_WIDTH,HarbourParapet.BACKER_HEIGHT,HarbourParapet.render_pose(before),HarbourParapet.render_pose(next))
		else:
			Harbour.cast(tool,Vector3(-2.25,DECK-.30,0),.92,1.52,HEAD_Z-2.0,far,7.5,13,.06)
		Harbour.cast(tool,Vector3(-1.62,DECK-.02,0),.42,.40,HEAD_Z-2.0,far,7.5,14,.04)
		return tool
	cap.set_shader_parameter('forms',1.0)
	var cap_node:=HarbourBake.put(self,'harbour_parapet_cap',[imported,parapet_report.blocks],make_cap,cap)
	cap_node.name='SolbaramParapetCap'
	cap_node.layers|=8
	var rail_material:=Harbour.rail_wear(self,DECK,ROOT_Z-2.0)
	HarbourBake.put(self,'harbour_main_rail',[DECK,ROOT_Z,HEAD_Z],_main_rail,rail_material).name='HarbourMainRail'
	preload('res://maps/photoreal/harbour/HarbourRailWeld.gd').add(self,rail_material,DECK,ROOT_Z-2.0,HEAD_Z+4.0)
	var hang:=[]
	var tz:=ROOT_Z-5.0
	while tz>HEAD_Z+6.0:
		hang.append(Transform3D(Basis(Vector3.UP,PI*.5),Vector3(2.72,DECK,tz)))
		tz-=4.6+1.4*sin(tz)
	Harbour.tyres(self,hang,paint('6f6a58',.95))


func _cast_skin(at:Vector3,across:float,tall:float,start:float,end:float,span:float,seed_value:int,bevel:float,mat:Material,pose:=Transform3D.IDENTITY,level_top:=INF)->MeshInstance3D:
	var make:=func()->SurfaceTool:
		var t:=Mesher.surface()
		Harbour.cast(t,at,across,tall,start,end,span,seed_value,bevel,true,{},level_top)
		return t
	return HarbourBake.put(self,'harbour_cast',[at,across,tall,start,end,span,seed_value,bevel,level_top],make,mat,pose)

func _main_rail()->SurfaceTool:
	var rail:=Mesher.surface()
	var z:=ROOT_Z-2.0
	var k:=0
	while z>HEAD_Z+4.0:
		var lean:=.02*sin(z*3.1)
		Timber.piece(rail,Transform3D(Basis(),Vector3(2.55,DECK+.022,z)),Vector3(.16,.018,.16),.004)
		Timber.pole(rail,PackedVector3Array([Vector3(2.55,DECK,z),Vector3(2.55+lean,DECK+1.02,z)]),.030,.030,k,10,.0)
		z-=2.5
		k+=1
	for y in [.55,1.02]:
		var path:=PackedVector3Array()
		var at:=ROOT_Z-2.0
		while at>HEAD_Z+4.0:
			path.append(Vector3(2.55+.02*sin(at*3.1)*(y/1.02),DECK+y,at))
			at-=1.25
		Timber.pole(rail,path,.024,.024,3,10,.0)
	return rail

func breakwater():
	var concrete=surface('concrete_wall_004',.35,Color('d5d2ca'))
	var deck=surface('concrete_floor_worn_001',.3,Color('cfcac0'))
	if scanned: deck=surface('concrete_floor_worn_001',.3,Color('f7f3ec'))
	var length=ROOT_Z-HEAD_Z+2
	var mid=(ROOT_Z+HEAD_Z)*.5-1
	# The body down to the seabed, the walkable deck and the sea-side parapet.
	if scanned:
		_breakwater_scan()
		solid(Vector3(.4,DECK-.1,mid),Vector3(4.6,.2,length))
		solid(Vector3(-2.25,DECK+.55,mid),Vector3(.9,1.3,length))
	else:
		slab(Transform3D(Basis(),Vector3(0,(DECK-6)*.5,mid)),Vector3(5.4,DECK+6,length),concrete,false)
		slab(Transform3D(Basis(),Vector3(.4,DECK-.1,mid)),Vector3(4.6,.2,length),deck)
		slab(Transform3D(Basis(),Vector3(-2.25,DECK+.55,mid)),Vector3(.9,1.3,length),concrete)
	# Fit the walkable top from the quay to the end of the deck. The
	# old 0.6 m seam let a capsule fall under the deck on its way up.
	var deck_top:=Vector3(.4,DECK,ROOT_Z)
	var quay_z:=ROOT_Z+8.6
	var quay_top:=Vector3(.4,drawn_height(.4,quay_z),quay_z)
	var run:=quay_top-deck_top
	var along:=run.normalized()
	var up:=along.cross(Vector3.RIGHT)
	var basis:=Basis(Vector3.RIGHT,up,along)
	slab(Transform3D(basis,(deck_top+quay_top)*.5-up*.1),Vector3(4.6,.2,run.length()+.16),deck)
	# Bollards, a safety rail on the harbour edge and painted access steps.
	var post=CylinderMesh.new()
	post.top_radius=.03
	post.bottom_radius=.03
	post.height=1.0
	var rails=[]
	var z=ROOT_Z-2
	while z>HEAD_Z+4:
		rails.append(Transform3D(Basis(),Vector3(2.55,DECK+.5,z)))
		z-=2.5
	if not scanned: batch(post,rails,paint('e3c329',.5,.2))
	var bar=BoxMesh.new()
	bar.size=Vector3(.05,.05,ROOT_Z-HEAD_Z-6)
	for y in [.55,1.0]:
		if not scanned: draw_mesh(self,bar,Vector3(2.55,DECK+y,(ROOT_Z+HEAD_Z)*.5+.5),paint('e3c329',.5,.2))
	solid(Vector3(2.65,DECK+.6,(ROOT_Z+HEAD_Z)*.5+.5),Vector3(.12,1.2,ROOT_Z-HEAD_Z-6))
	# Actual top of the rail; spaced along its construction, not a camera.
	var seat_z:=ROOT_Z-4.5
	while seat_z>HEAD_Z+5.0:
		bird_perch(Vector3(2.55+.02*sin(seat_z*3.1) if scanned else 2.55,DECK+(1.044 if scanned else 1.025),seat_z),'rail')
		seat_z-=5.0
	for zz in [-6.0,-30.0]:
		var bollard=lathe([Vector2(.22,0),Vector2(.2,.45),Vector2(.28,.52),Vector2(.28,.6),Vector2(0,.62)],14,paint('2d2f31',.5,.4))
		draw_mesh(self,bollard,Vector3(1.6,DECK,zz),null)
		solid(Vector3(1.6,DECK+.3,zz),Vector3(.5,.6,.5))
	# Anglers' things left along the deck.
	if scanned and Angler.ready(): _pitches()
	else:
		prop('ice_box',Vector3(1.7,DECK,-14.2),.3)
		prop('fold_chair',Vector3(1.4,DECK,-18.0),-1.2)
		if not scanned: prop('rod_pod',Vector3(2.1,DECK,-17.0),-1.57)
		prop('bucket',Vector3(.4,DECK,-15.3))
	scenery('rubber_boots',Vector3(-.6,DECK,-13.4),.36,.6)
	scenery('plastic_crate_01',Vector3(-1.1,DECK,-24),.6,.2)
	scenery('lifebuoy',Vector3(-1.75,DECK+1.1,-9.0),.75,PI/2)
	prop('sign_warning',Vector3(1.9,DECK,ROOT_Z-3),PI)

const Angler:=preload('res://maps/photoreal/harbour/HarbourAngler.gd')
## Where people have been throwing groundbait from: x, z, and how far it lies.
const PITCHES:=[Vector3(1.95,-18.6,1.1),Vector3(2.0,-43.6,1.2),Vector3(1.9,3.4,.9),Vector3(-1.0,-31.5,.8)]
## Two anglers' pitches along the rail: one sat at, one with its things set down.
func _pitches()->void:
	Angler.put(self,'stool',Vector3(1.42,DECK,-18.0),-1.35,1.0)
	Angler.put(self,'ice_box',Vector3(1.55,DECK,-19.15),1.32,2.0)
	Angler.put(self,'bait_box',Vector3(2.10,DECK,-18.55),.35,3.0)
	Angler.put(self,'rod_case',Vector3(-.95,DECK,-19.3),.07,4.0)
	Angler.put(self,'flask',Vector3(1.78,DECK,-17.72),.4,5.0)
	Angler.put(self,'bait_box',Vector3(2.05,DECK,-43.4),-.25,7.0,{'eva':'31343a','scoop':'c0b9a4'})
	Angler.put(self,'ice_box',Vector3(1.50,DECK,-44.3),1.75,8.0,{'lid':'8f9390','shell':'54666f'})
	Angler.put(self,'rod_case',Vector3(1.72,DECK,-41.9),.16,9.0,{'cloth':'23291f'})
	Angler.put(self,'towel_bunched',Vector3(2.55+.02*sin(-42.6*3.1),DECK+1.02,-42.6),PI,10.0,{'towel':'6d8288'})
	for box:Vector3 in [Vector3(1.55,.17,-19.15),Vector3(1.50,.17,-44.3)]: solid(Vector3(box.x,DECK+box.y,box.z),Vector3(.36,.34,.50))

## Four-legged concrete armour units stacked along the sea side.
func tetrapod_mesh()->ArrayMesh:
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var legs=[Vector3(0,1,0),Vector3(.943,-.333,0),Vector3(-.471,-.333,.816),Vector3(-.471,-.333,-.816)]
	for leg in legs:
		var basis=Basis(Quaternion(Vector3.UP,leg.normalized()))
		var seg=8
		for i in seg:
			var a0=TAU*i/seg
			var a1=TAU*(i+1)/seg
			var r0=.42
			var r1=.27
			var p00=basis*Vector3(cos(a0)*r0,0,sin(a0)*r0)
			var p01=basis*Vector3(cos(a1)*r0,0,sin(a1)*r0)
			var p10=basis*Vector3(cos(a0)*r1,1.15,sin(a0)*r1)
			var p11=basis*Vector3(cos(a1)*r1,1.15,sin(a1)*r1)
			for v in [p00,p10,p11,p00,p11,p01]: st.add_vertex(v)
			var tip=basis*Vector3(0,1.2,0)
			for v in [p10,tip,p11]: st.add_vertex(v)
	st.generate_normals()
	return st.commit()
func tetrapods():
	if scanned:
		# Crest, face, waterline and two courses under the swell.
		var rows:=[[.35,1.05],[2.7,.10],[5.0,-1.35],[7.1,-3.0]]
		var poses:=Harbour.armour(-ROOT_Z+7.0,-HEAD_Z+3.0,func(a:float)->Array: return [Vector3(-3.6,0,-a),Vector3(-1,0,0)],rows,1.62,41)
		poses.append_array(Harbour.armour(0.0,13.5,func(a:float)->Array:
			var t:=a/13.5*PI*1.12-PI*.62
			var out:=Vector3(sin(t),0,-cos(t))
			return [Vector3(0,0,HEAD_Z-1.6)+out*Vector3(3.4,0,2.6),out],rows,1.62,42))
		# None stands so tall that one worn end shows over the parapet like a bun.
		for i in poses.size():
			var tip:=-INF
			for way:Vector3 in preload('res://maps/photoreal/harbour/HarbourTetra.gd').DIRECTIONS: tip=maxf(tip,(poses[i]*way).y+.30*poses[i].basis.get_scale().x)
			if tip>DECK+.82: poses[i].origin.y-=tip-DECK-.82
		_note_armour(poses)
		var shapes:=[[],[],[]]
		for i in poses.size(): shapes[i%3].append(poses[i])
		for k in 3:
			preload('res://maps/photoreal/harbour/HarbourTetra.gd').batch_variants(self,shapes[k],Color(['77756d','686962','858179'][k]),60+k,'HarbourTetraWest_'+str(k))
		_mark_beacon_armour('HarbourTetraWest_',Vector2(0.0,HEAD_Z),13.0)
		_bird_armour('HarbourTetraWest_')
		return
	var poses=[]
	var z=ROOT_Z-1
	while z>HEAD_Z-6:
		for row in 3:
			var x=-3.2-row*1.7+_build_randf_range(-.4,.4)
			var y=1.3-row*1.1+_build_randf_range(-.3,.2)
			poses.append(Transform3D(Basis.from_euler(Vector3(_build_randf()*TAU,_build_randf()*TAU,_build_randf()*TAU)).scaled(Vector3.ONE*_build_randf_range(.95,1.15)),Vector3(x,y,z+_build_randf_range(-.5,.5))))
		z-=1.6
	# Around the head of the breakwater.
	for i in 26:
		var a=_build_randf_range(-PI*.9,PI*.4)
		var r=_build_randf_range(3.6,7)
		poses.append(Transform3D(Basis.from_euler(Vector3(_build_randf()*TAU,_build_randf()*TAU,_build_randf()*TAU)),Vector3(sin(a)*r,_build_randf_range(-.6,1.2),HEAD_Z-2-cos(a)*r*.7)))
	var armour:MultiMeshInstance3D=batch(tetrapod_mesh(),poses,surface('concrete_wall_004',.45,Color('c7c3b9')))
	later(func(): BirdHabitat.batch_tops(self,armour,'rock',8))

## Where the armour's legs cut the water: x, z and how thick.
var _awash:Array[Vector3]=[]
func _note_armour(units:Array)->void:
	for unit:Transform3D in units:
		for way:Vector3 in preload('res://maps/photoreal/harbour/HarbourTetra.gd').DIRECTIONS:
			for t:float in [0.0,.25,.5,.75,1.0]:
				var p:=unit*(way*t)
				if p.y>-.12 and p.y<.42: _awash.append(Vector3(p.x,p.z,lerpf(.62,.42,t)*(1.0-absf(p.y)*.9)))

const SURF_STEP:=.25
const SURF_X:=-16.0
const SURF_Z:=-74.0
const SURF_W:=272
const SURF_D:=440
const SURF_FAR:=6.0
## How far each quarter metre of the sea is from what breaks it, up to
## SURF_FAR (WaterReal.gdshader, surf_map). The basin behind the breakwaters is
## quiet: its walls count as further off than they are.
func _surf_map()->PackedByteArray:
	var far:=PackedFloat32Array()
	far.resize(SURF_W*SURF_D);far.fill(SURF_FAR)
	var span:=ceili(4.0/SURF_STEP)
	for r:Vector3 in _awash:
		var ci:=roundi((r.x-SURF_X)/SURF_STEP);var cj:=roundi((r.y-SURF_Z)/SURF_STEP)
		for j in range(maxi(0,cj-span),mini(SURF_D,cj+span+1)):
			for i in range(maxi(0,ci-span),mini(SURF_W,ci+span+1)):
				var d:=Vector2(SURF_X+(i+.5)*SURF_STEP-r.x,SURF_Z+(j+.5)*SURF_STEP-r.y).length()-r.z
				if d<far[j*SURF_W+i]: far[j*SURF_W+i]=maxf(d,0.0)
	var out:=PackedByteArray();out.resize(far.size())
	for j in SURF_D:
		for i in SURF_W:
			var x:=SURF_X+(i+.5)*SURF_STEP;var z:=SURF_Z+(j+.5)*SURF_STEP
			var d:float=far[j*SURF_W+i]
			for wall:Rect2 in [Rect2(-2.7,HEAD_Z-2.0,5.4,ROOT_Z-HEAD_Z+2.6),Rect2(EAST_X-2.2,-30.0,4.4,ROOT_Z+30.4)]:
				var off:=Vector2(maxf(maxf(wall.position.x-x,x-wall.end.x),0.0),maxf(maxf(wall.position.y-z,z-wall.end.y),0.0)).length()
				d=minf(d,off+.35)
			if x>2.4 and x<EAST_X-1.9: d+=2.1*smoothstep(-38.0,-26.0,z)
			out[j*SURF_W+i]=clampi(roundi(d/SURF_FAR*255.0),0,255)
	return out

func lighthouse(at:Vector3,body:Color):
	if scanned:
		solid(at+Vector3(0,.6,0),Vector3(3.6,1.2,3.6))
		solid(at+Vector3(0,5,0),Vector3(2.2,8,2.2))
		_beacons.append(Harbour.light(self,at,8.4,preload('res://maps/photoreal/harbour/HarbourLightPaint.gd').material(at,Color('8e1509') if body.r>body.g*2.0 else Color('b9b7b1')),preload('res://maps/photoreal/harbour/HarbourLightPaint.gd').material(at,Color('b9b7b1')),Harbour.sea_concrete(Color('6a6862'),.4),paint('6d7378',.5,.6),glow('ffb39a' if body.r>body.g*2.0 else 'b6ffd2',2.6)))
		return
	var paint_body=paint(body.to_html(false),.55)
	var white=paint('f2efe8',.5)
	var plinth=CylinderMesh.new()
	plinth.top_radius=1.9
	plinth.bottom_radius=2.1
	plinth.height=1.2
	draw_mesh(self,plinth,at+Vector3(0,.6,0),surface('concrete_wall_004',.4,Color('d8d4cb')))
	solid(at+Vector3(0,.6,0),Vector3(3.6,1.2,3.6))
	var tower=lathe([Vector2(1.3,0),Vector2(1.15,4),Vector2(.95,8.6),Vector2(.95,8.8)],20,paint_body)
	draw_mesh(self,tower,at+Vector3(0,1.2,0),null)
	solid(at+Vector3(0,5,0),Vector3(2.2,8,2.2))
	for y in [3.0,6.2]:
		var stripe=CylinderMesh.new()
		stripe.top_radius=1.03 if y>4 else 1.17
		stripe.bottom_radius=stripe.top_radius+.03
		stripe.height=.5
		draw_mesh(self,stripe,at+Vector3(0,1.2+y,0),white)
	var gallery=CylinderMesh.new()
	gallery.top_radius=1.45
	gallery.bottom_radius=1.45
	gallery.height=.14
	draw_mesh(self,gallery,at+Vector3(0,10.1,0),white)
	var rail=TorusMesh.new()
	rail.inner_radius=1.4
	rail.outer_radius=1.45
	draw_mesh(self,rail,at+Vector3(0,10.85,0),white)
	var lantern=CylinderMesh.new()
	lantern.top_radius=.7
	lantern.bottom_radius=.7
	lantern.height=1.3
	var glass=StandardMaterial3D.new()
	glass.albedo_color=Color(.75,.85,.9,.45)
	glass.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.roughness=.05
	glass.metallic=.4
	draw_mesh(self,lantern,at+Vector3(0,10.85,0),glass)
	var lamp=SphereMesh.new()
	lamp.radius=.32
	lamp.height=.64
	var beacon=draw_mesh(self,lamp,at+Vector3(0,10.85,0),glow('ffd9a0',2.2))
	_beacons.append(beacon)
	var dome=lathe([Vector2(.85,0),Vector2(.6,.35),Vector2(.2,.6),Vector2(.05,.75)],18,paint_body)
	draw_mesh(self,dome,at+Vector3(0,11.5,0),null)

var _beacons=[]
func _process(dt):
	super(dt)
	# WeatherLook rewrites its own water uniforms while a change is easing;
	# put the place's night water back once it settles.
	if skies!=null and skies.now!=skies.goal:
		_water_done=false
	elif not _water_done:
		_apply_water_night()
		_water_done=true
	# The harbour lights turn four seconds about, dark for little over one, the
	# lamp taking a breath to come up and to die. The red answers the green, so
	# the harbour mouth always shows one of them.
	for k in _beacons.size():
		var beat:=fmod(_clock+2.0*k,4.0)
		var lit:=smoothstep(0.0,.22,beat)*(1.0-smoothstep(2.55,2.85,beat))
		_beacons[k].visible=lit>.05
		if k>=_beacon_lamps.size(): continue
		var on:=_lamps>0.0 and lit>.02
		var lamp:=_beacon_lamps[k]
		lamp.visible=on
		lamp.light_energy=_lamps*lit*float(lamp.get_meta('full'))
		_halos[k].visible=on
		(_halos[k].material_override as ShaderMaterial).set_shader_parameter('power',_lamps*lit)
	if _fleet!=null and _lamps>0.0: _fleet.position.y=.35*sin(_clock*.7)
	_update_laundry()

# --- After dark ---------------------------------------------------------------
var _lamps:=0.0
var _lights:Array[OmniLight3D]=[]
var _beacon_lamps:Array[OmniLight3D]=[]
var _halos:Array[MeshInstance3D]=[]
var _bulbs:StandardMaterial3D
var _fleet:Node3D
var _lit_mats:Array[StandardMaterial3D]=[]
var _street_glass_mats:Array[ShaderMaterial]=[]
var _night_decor:Node3D
var _night_only:Array[Node3D]=[]
var _window_lit_mats:Array[Dictionary]=[]
var _wall_spots:Array[Dictionary]=[]
## Baked lamp pools (additive cards under real modelled lamps) and emissive-only
## wall sconces share one night-only parent, so nothing brightens the day scene.
func _night_glow_mat(colour:Color, energy:float)->StandardMaterial3D:
	var m:=StandardMaterial3D.new()
	m.albedo_color=Color(.10,.10,.09);m.roughness=.25
	m.emission_enabled=true;m.emission=colour;m.emission_energy_multiplier=energy
	return m
func _night_halo(parent:Node3D, at:Vector3, colour:Color, size:float, power:float)->MeshInstance3D:
	var q:=QuadMesh.new();q.size=Vector2(size,size)
	var hm:=ShaderMaterial.new()
	hm.shader=preload('res://maps/photoreal/harbour/HarbourLampHalo.gdshader')
	hm.set_shader_parameter('colour',colour);hm.set_shader_parameter('power',power)
	var h:MeshInstance3D=draw_mesh(parent,q,at,hm)
	h.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	h.layers=2
	h.name='NightHalo'
	return h
## A warm card on the ground below a lamp. flat_y keeps quay cards off the
## apron's own height field; otherwise the card follows the terrain. It ends at
## every plane of edges.
func _night_pool(centre:Vector3, radius:float, colour:Color, strength:float, flat_y:float=-1e9, edges:Array[Plane]=[])->void:
	if _night_decor==null: return
	var mesh:=ArrayMesh.new()
	var arr:=[]
	arr.resize(Mesh.ARRAY_MAX)
	var verts:=PackedVector3Array();var uvs:=PackedVector2Array();var norms:=PackedVector3Array();var idx:=PackedInt32Array()
	var n:=4
	for iz in n+1:
		for ix in n+1:
			var u:=float(ix)/n;var v:=float(iz)/n
			var px:=centre.x+(u-.5)*2.0*radius;var pz:=centre.z+(v-.5)*2.0*radius
			var py:=flat_y if flat_y>-1e8 else drawn_height(px,pz)+.045
			for edge in edges:
				var over:=maxf(0.0,edge.distance_to(Vector3(px,py,pz)))
				px-=edge.normal.x*over;pz-=edge.normal.z*over
			u=(px-centre.x)/(2.0*radius)+.5;v=(pz-centre.z)/(2.0*radius)+.5
			verts.append(Vector3(px,py,pz));uvs.append(Vector2(u,v));norms.append(Vector3.UP)
	for iz in n:
		for ix in n:
			var a:=iz*(n+1)+ix;var b:=a+1;var c:=a+n+1;var d:=c+1
			idx.append_array(PackedInt32Array([a,c,b,b,c,d]))
	arr[Mesh.ARRAY_VERTEX]=verts;arr[Mesh.ARRAY_TEX_UV]=uvs;arr[Mesh.ARRAY_NORMAL]=norms;arr[Mesh.ARRAY_INDEX]=idx
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
	var m:=ShaderMaterial.new()
	m.shader=preload('res://maps/photoreal/harbour/NightPool.gdshader')
	m.set_shader_parameter('pool_color',colour);m.set_shader_parameter('strength',strength)
	var mi:=MeshInstance3D.new();mi.name='NightPool';mi.mesh=mesh;mi.material_override=m
	mi.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;mi.layers=2
	_night_decor.add_child(mi)
## The soft cone a wall sconce paints down its own facade, cheaper than a light.
func _night_wash(spot:Dictionary, colour:Color, strength:float)->void:
	if _night_decor==null: return
	var at:Vector3=spot['at'];var out:Vector3=spot['out']
	var right:=Vector3.UP.cross(out).normalized()
	var centre:=at-Vector3.UP*.95+out*.04
	var hw:=1.20;var hh:=1.35
	var mesh:=ArrayMesh.new();var arr:=[];arr.resize(Mesh.ARRAY_MAX)
	var verts:=PackedVector3Array();var uvs:=PackedVector2Array();var norms:=PackedVector3Array();var idx:=PackedInt32Array()
	var n:=4
	for iz in n+1:
		for ix in n+1:
			var u:=float(ix)/n;var v:=float(iz)/n
			var p:=centre+right*((u-.5)*2.0*hw)+Vector3.UP*((v-.5)*2.0*hh+.15)
			verts.append(p);uvs.append(Vector2(u,v));norms.append(-out)
	for iz in n:
		for ix in n:
			var a:=iz*(n+1)+ix;var b:=a+1;var c:=a+n+1;var d:=c+1
			idx.append_array(PackedInt32Array([a,c,b,b,c,d]))
	arr[Mesh.ARRAY_VERTEX]=verts;arr[Mesh.ARRAY_TEX_UV]=uvs;arr[Mesh.ARRAY_NORMAL]=norms;arr[Mesh.ARRAY_INDEX]=idx
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
	var m:=ShaderMaterial.new()
	m.shader=preload('res://maps/photoreal/harbour/NightPool.gdshader')
	m.set_shader_parameter('pool_color',colour);m.set_shader_parameter('strength',strength)
	m.set_shader_parameter('wall_mode',1.0)
	var mi:=MeshInstance3D.new();mi.name='NightWallWash';mi.mesh=mesh;mi.material_override=m
	mi.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;mi.layers=2
	_night_decor.add_child(mi)
## A small riding lamp on one moored boat. The pole and the glowing bulb ride
## the hull; the emissive bulb is drawn by the water's mirror as a broken column.
func _boat_lamp(boat:Node3D, serial:int, colour:Color)->void:
	if boat==null: return
	var root:=Node3D.new();root.name='NightBoatLamp';boat.add_child(root)
	root.visible=false;_night_only.append(root)
	var pole:=Mesher.surface()
	var base:=Vector3(-.46,1.02,1.42)
	var top:=base+Vector3(-.04,.80,.04)
	Timber.pole(pole,PackedVector3Array([base,top]),.018,.012,serial+4,6,.0)
	Timber.put(root,pole,paint('737a7c',.5,.6)).name='NightBoatLampPole'
	var orb:=SphereMesh.new();orb.radius=.050;orb.height=.10;orb.radial_segments=12;orb.rings=6
	var bulb:MeshInstance3D=draw_mesh(root,orb,top,_night_glow_mat(colour,4.6))
	bulb.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_night_halo(root,top,colour,1.8,.70)
## A cage-less wall sconce under a hood. Real omni only for the nearest spots;
## every other sconce is an emissive bulb, halo and baked pool.
func _wall_security_light(spot:Dictionary, colour:Color, real:bool, fitting:SurfaceTool)->void:
	var at:Vector3=spot['at'];var out:Vector3=spot['out']
	var yaw:=atan2(out.x,out.z)
	var base:=Transform3D(Basis(Vector3.UP,yaw),at)
	Timber.piece(fitting,base*Transform3D(Basis(),Vector3(0,.12,.12)),Vector3(.24,.055,.30),.012)
	Timber.piece(fitting,base*Transform3D(Basis(),Vector3(0,.02,.02)),Vector3(.15,.24,.04),.008)
	Timber.piece(fitting,base*Transform3D(Basis(),Vector3(0,.06,.10)),Vector3(.07,.09,.18),.008)
	var lens:=base*Vector3(0,.065,.145)
	var orb:=SphereMesh.new();orb.radius=.072;orb.height=.144;orb.radial_segments=12;orb.rings=6
	var bulb:MeshInstance3D=draw_mesh(_night_decor,orb,lens,_night_glow_mat(colour,5.6))
	bulb.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_night_halo(_night_decor,lens+out*.03,colour,2.3,.82)
	_night_wash(spot,colour,.36)
	if real: _lights.append(_lamp(lens+out*.40+Vector3(0,-.15,0),colour,2.6,7.5,0.0,1.35,-1))
	var g:Vector3=spot['ground']
	if int(spot['row'])==0:
		_night_pool(Vector3(g.x,0,g.z),3.1,colour,.42)
	else:
		_night_pool(g,2.8,colour,.40,g.y,spot['yard'])
## A street lamp post. Its imported lantern glass is opaque and hides the small
## glowing bulb behind it, so the glass itself carries a warm, centre-bright
## emission after dark; the scan's grille lines stay dark and read as glazing
## bars. No extra light source is added.
func _street_lamp(at:Vector3,span:float,far:float=140.0)->Node3D:
	var pivot:Node3D=scenery('street_lamp_01',at,span,PI,far)
	# The imported post is normalized to its actual longest dimension, 3.869937 m.
	bird_perch(within(pivot,self)*Vector3(0,3.86993718,0),'lamp')
	for m in pivot.find_children('*','MeshInstance3D',true,false):
		var mi:=m as MeshInstance3D
		if mi.mesh==null: continue
		for s in mi.mesh.get_surface_count():
			var src:=mi.mesh.surface_get_material(s) as StandardMaterial3D
			if src==null or not src.resource_name.contains('glass'): continue
			var lit:=ShaderMaterial.new()
			lit.shader=preload('res://maps/photoreal/harbour/StreetLampGlass.gdshader')
			lit.set_shader_parameter('glass_tex',src.albedo_texture)
			lit.set_shader_parameter('lit',0.0)
			mi.set_surface_override_material(s,lit)
			_street_glass_mats.append(lit)
	return pivot
var _shadow_far:=0.0
var _light_period:=''
var _water_mat:ShaderMaterial
var _water_day:={}
var _water_done:=false

func hear(period:String,weather_id:String,rod_tip:=Vector3.INF)->void:
	super.hear(period,weather_id,rod_tip)
	_laundry_show=(period=='day' or period=='dusk') and weather_id!='rain'
	if period!=_light_period and sun!=null:
		_light_period=period
		if _shadow_far<=0.0: _shadow_far=sun.directional_shadow_max_distance
		sun.shadow_enabled=true
		sun.shadow_opacity=1.0
		sun.shadow_blur=1.10 if period=='night' else 1.05
		sun.shadow_normal_bias=2.6 if period=='night' else 2.0
		sun.directional_shadow_max_distance=26.0 if period=='night' else _shadow_far
		RenderingServer.directional_shadow_atlas_set_size(4096 if period=='night' else 8192,true)
	var lit:float={'night':1.0,'dusk':.55,'dawn':.35}.get(period,0.0)
	if not is_equal_approx(lit,_lamps):
		_show_lamps(lit)
		_water_done=false
	if not _water_done:
		_apply_water_night()
		_water_done=true

## The harbour basin and the sea keep their own night colours: the sky's
## reflection is lifted, the sheltered water stays a readable green, and the
## village and quay lights stretch across it instead of sinking into black.
func _apply_water_night()->void:
	if _water_mat==null: return
	if _lamps>.9:
		_water_mat.set_shader_parameter('deep',Vector3(.16,.18,.20))
		_water_mat.set_shader_parameter('shallow',Vector3(.175,.195,.21))
		_water_mat.set_shader_parameter('reflect_far',Vector3(2.7,2.75,2.8))
		_water_mat.set_shader_parameter('reflect_near',Vector3(.55,.60,.65))
		_water_mat.set_shader_parameter('mirror_wobble',.012)
		_water_mat.set_shader_parameter('daylight',.45)
		# At night the basin loses its painted green drifts and follows the open
		# sea colours, lifted by reflected quay and village light.
		_water_mat.set_shader_parameter('shelter',Vector4.ZERO)
	else:
		_water_mat.set_shader_parameter('deep',_water_day.get('deep',Vector3(.007,.052,.1)))
		_water_mat.set_shader_parameter('shallow',_water_day.get('shallow',Vector3(.005,.021,.029)))
		_water_mat.set_shader_parameter('mirror_wobble',_water_day.get('wobble',.028))
		_water_mat.set_shader_parameter('shelter',_water_day.get('shelter',Vector4(0.0,EAST_X,-34.0,ROOT_Z+4.0)))

func _show_lamps(lit:float)->void:
	_lamps=lit
	for m:StandardMaterial3D in _lit_mats:
		m.emission=Color('e5efe8').lerp(Color('ffc888'),lit)
		m.emission_energy_multiplier=lerpf(.55,1.1,lit)
	for m:ShaderMaterial in _street_glass_mats:
		m.set_shader_parameter('lit',lit)
	for lamp in _lights:
		lamp.visible=lit>0.0
		lamp.light_energy=lit*float(lamp.get_meta('full'))
	for d:Dictionary in _window_lit_mats:
		var m:StandardMaterial3D=d['mat'] as StandardMaterial3D
		if m==null: continue
		m.emission_enabled=lit>0.0
		m.emission_energy_multiplier=lit*float(d['full'])
	if _night_decor!=null: _night_decor.visible=lit>0.0
	for node in _night_only:
		if is_instance_valid(node): node.visible=lit>0.0
	if _bulbs!=null: _bulbs.emission_energy_multiplier=9.0*lit
	if _fleet!=null: _fleet.visible=lit>0.0

## A lamp that is dark till the evening, and the bulb it shines from.
func _lamp(at:Vector3,colour:Color,full:float,reach:float,bulb:=0.0,falloff:=1.25,mask:=-1)->OmniLight3D:
	var o:=OmniLight3D.new()
	o.position=at;o.light_color=colour;o.omni_range=reach;o.omni_attenuation=falloff
	o.light_size=.25
	if mask>=0: o.light_cull_mask=mask
	o.visible=false;o.set_meta('full',full)
	add_child(o)
	if bulb>0.0:
		if _bulbs==null:
			_bulbs=StandardMaterial3D.new()
			_bulbs.albedo_color=Color(.20,.19,.165);_bulbs.roughness=.30
			_bulbs.emission_enabled=true;_bulbs.emission=Color('ffc888');_bulbs.emission_energy_multiplier=0.0
		var orb:=SphereMesh.new()
		orb.radius=bulb;orb.height=bulb*2.0;orb.radial_segments=16;orb.rings=8
		draw_mesh(self,orb,at,_bulbs).cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return o

## The port's lights: the red and the green on the breakwater heads, sodium
## lamps along the quay, tubes under the auction hall, a lamp left on aboard,
## and out on the horizon the squid boats, lit like a street.
func _night_lights()->void:
	if not scanned: return
	_night_decor=Node3D.new();_night_decor.name='NightDecor';_night_decor.visible=false
	add_child(_night_decor)
	for x:float in [3.0,15.0,30.0]: _lights.append(_lamp(Vector3(x,1.2+4.62,ROOT_Z+7.6),Color('ffb765'),8.2,20.0,.11))
	# The hall tubes pool under themselves and fall away before the walls.
	for x:float in [11.0,17.4,23.8]: _lights.append(_lamp(Vector3(x,4.35,ROOT_Z+7.2),Color('ffb765'),4.5,6.5,0.0,1.5))
	for at:Vector3 in [Vector3(10.6,3.0,ROOT_Z-2.05),Vector3(21.4,2.6,ROOT_Z-5.35)]: _lights.append(_lamp(at,Color('ffd9a0'),1.6,8.0,.05))
	for at:Vector3 in [Vector3(2.0,4.4,46.6),Vector3(38.5,4.2,46.4)]: _lights.append(_lamp(at,Color('ffcf96'),5.4,13.0,.07))
	# Low lamps let into the parapet, to walk home by.
	var fitting:=Mesher.surface()
	for z:float in [24.0,8.0,-8.0,-24.0,-40.0]:
		var foot:=Vector3(-1.79,DECK+.86,z)
		Timber.piece(fitting,Transform3D(Basis(),foot+Vector3(.03,.055,0)),Vector3(.13,.025,.30),.008)
		Timber.piece(fitting,Transform3D(Basis(),foot+Vector3(-.005,0,0)),Vector3(.03,.15,.27),.008)
		_lights.append(_lamp(foot+Vector3(.045,-.005,0),Color('ffc98f'),2.0,10.0,.038,1.30,8))
	Timber.put(self,fitting,paint('6d7378',.5,.6)).name='ParapetLamps'
	for light:Array in [[Vector3(0,DECK+10.62,HEAD_Z),Color('ff3a26')],[Vector3(EAST_X-.3,DECK+10.62,-31),Color('38ff9a')]]:
		var o:=_lamp(light[0]+Vector3(0,.0,0),light[1],9.0,46.0,0.0,1.25,6)
		# The beacon still lights its tower, but at night its mirror-like
		# specular on the basin made a round coloured stain on the water. Keep a
		# third of it: a faint glint joining lamp and viewer, not a glowing disc.
		o.light_specular=0.33
		_beacon_lamps.append(o)
		var glare:=QuadMesh.new();glare.size=Vector2(7.5,7.5)
		var m:=ShaderMaterial.new()
		m.shader=preload('res://maps/photoreal/harbour/HarbourLampHalo.gdshader')
		m.set_shader_parameter('colour',light[1])
		var halo:MeshInstance3D=draw_mesh(self,glare,light[0],m)
		halo.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;halo.visible=false
		# The water's mirror camera sees layer 1 only. The eye keeps the halo,
		# but its 7.5 m glow must not be reflected as a round coloured blotch on
		# the basin; what the water shows is the real lantern and its glint.
		halo.layers=2
		_halos.append(halo)
	_fleet=Node3D.new();_fleet.name='SquidFleet';_fleet.visible=false
	add_child(_fleet)
	var string:=MultiMesh.new()
	string.transform_format=MultiMesh.TRANSFORM_3D
	var globe:=SphereMesh.new();globe.radius=.62;globe.height=1.24;globe.radial_segments=8;globe.rings=4
	string.mesh=globe
	var rng:=RandomNumberGenerator.new();rng.seed=5521
	var poses:Array[Transform3D]=[]
	for boat in 11:
		var ground:float=[-.86,-.80,-.71,-.30,-.24,.02,.33,.37,.44,.78,1.02][boat]
		var way:=ground+rng.randf_range(-.025,.025)
		var off:=lerpf(215.0,395.0,pow(rng.randf(),.55))
		var hull:=Vector3(sin(way)*off,0,-cos(way)*off)
		var turn:=Basis(Vector3.UP,-way+rng.randf_range(-.7,.7))
		var lamps:=rng.randi_range(4,10)
		var apart:=rng.randf_range(.85,1.55)
		var up:=rng.randf_range(3.6,5.2)
		for k in lamps:
			if rng.randf()<.10: continue # a bulb out
			var t:=k-(lamps-1)*.5
			poses.append(Transform3D(Basis().scaled(Vector3.ONE*rng.randf_range(.34,.72)),hull+turn*Vector3(t*apart,up-.03*t*t+rng.randf_range(-.08,.08),0)))
		poses.append(Transform3D(Basis().scaled(Vector3.ONE*.30),hull+turn*Vector3(-lamps*.5*apart,up+2.2,0)))
	string.instance_count=poses.size()
	for k in poses.size(): string.set_instance_transform(k,poses[k])
	var glare:=StandardMaterial3D.new()
	glare.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	glare.albedo_color=Color(1.0,.93,.80)*5.0
	glare.disable_fog=true
	var row:=MultiMeshInstance3D.new()
	row.multimesh=string;row.material_override=glare;row.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fleet.add_child(row)
	# Warm pools baked on the quay under the three street lamps and on the
	# village street under its two posts. The lamps already cast real omni light;
	# the cards only deepen the pool and keep it visible at distance.
	for x:float in [3.0,15.0,30.0]: _night_pool(Vector3(x,0,ROOT_Z+7.6),4.7,Color('ffb765'),.58,1.312)
	for lx:float in [2.0,38.5]:
		var lz:float=46.6 if lx<20.0 else 46.4
		_night_pool(Vector3(lx,0,lz),3.6,Color('ffcf96'),.46)
	# Alley and doorway sconces on house fronts. The existing street, hall and
	# parapet lamps keep their real omni lights; the new sconces are emissive
	# bulbs, halos, baked wall washes and pools only, so no shadow or light count
	# is added to the frame.
	var wall_fitting:=Mesher.surface()
	var spots:=_wall_spots.duplicate()
	spots.sort_custom(func(a:Dictionary,b:Dictionary)->bool:
		var ax:Vector3=a['at'];var bx:Vector3=b['at']
		return ax.x<bx.x)
	var picked:Array=[]
	for want in [0,1]:
		var count:=0
		for s:Dictionary in spots:
			if picked.size()>=6 or count>=3: break
			if int(s['row'])!=want: continue
			var sv:Vector3=s['at']
			var sx:float=sv.x
			var near:=false
			for p:Dictionary in picked:
				var pv:Vector3=p['at']
				if absf(sx-pv.x)<5.5: near=true;break
			if near: continue
			picked.append(s);count+=1
	for s:Dictionary in picked:
		var serial:=int(s['n'])
		var colour:Color=Color('ffd39a') if serial%3==0 else (Color('d3e4ff') if serial%3==1 else Color('ffb466'))
		_wall_security_light(s,colour,false,wall_fitting)
	if not picked.is_empty():
		Timber.put(_night_decor,wall_fitting,paint('4a5052',.5,.55)).name='NightWallLampHoods'
	# The water's own mirror carries every lamp to whoever looks: a card laid on
	# the basin for them turned into an orange bar from the side.
	_show_lamps(_lamps)

## Armour units close to a lighthouse head receive its beacon lamp; farther
## tetrapods keep only moon/sky light, so no orange wash reaches the deck or
## the mid-breakwater view.
func _bird_armour(prefix:String)->void:
	# Read actual mesh triangles on the main thread after construction.
	later(func():
		var seen:=0
		for n:MultiMeshInstance3D in find_children(prefix+'*','MultiMeshInstance3D',true,false):
			if not n.has_meta(&'laid'): continue
			BirdHabitat.batch_tops(self,n,'rock',2)
			seen+=1
			if seen>=8: break)

func _mark_beacon_armour(prefix:String,centre:Vector2,radius:float)->void:
	for n:MultiMeshInstance3D in find_children(prefix+'*','MultiMeshInstance3D',true,false):
		var bb:AABB=n.multimesh.get_aabb()
		var q:=Vector2(clampf(centre.x,bb.position.x,bb.end.x),clampf(centre.y,bb.position.z,bb.end.z))
		if q.distance_to(centre)<=radius:n.layers|=4

func east_breakwater():
	var concrete=surface('concrete_wall_004',.35,Color('d5d2ca'))
	var length=ROOT_Z+30.0
	if scanned:
		var make:=func()->SurfaceTool:
			var tool:=Mesher.surface()
			Harbour.cast(tool,Vector3(EAST_X,-8.0,0),4.4,9.96,-30.0,ROOT_Z+.4,7.5,21,.05)
			Harbour.cast(tool,Vector3(EAST_X+1.75,DECK-.05,0),.8,1.15,-28.5,ROOT_Z+.4,7.5,22,.05)
			return tool
		var east_wall_material:=Harbour.cast_concrete(Color('625f59'),.38)
		east_wall_material.set_shader_parameter('inner_wall_fill',1.0)
		var east_wall:=HarbourBake.put(self,'harbour_east_cast',[EAST_X,DECK,ROOT_Z],make,east_wall_material)
		east_wall.name='SolbaramCastEastWall'
		solid(Vector3(EAST_X,(DECK-6)*.5,(ROOT_Z-30)*.5),Vector3(4.4,DECK+6,length))
		lighthouse(Vector3(EAST_X-.3,DECK,-31),Color('f2efe8'))
		var units:=Harbour.armour(-ROOT_Z+2.0,34.0,func(a:float)->Array: return [Vector3(EAST_X+3.4,0,-a),Vector3(1,0,0)],[[.3,1.0],[2.2,.3],[4.1,-1.1],[5.8,-2.6]],1.5,43)
		units.append_array(Harbour.armour(0.0,10.0,func(a:float)->Array:
			var t:=a/10.0*PI*1.1-PI*.5
			var out:=Vector3(sin(t),0,-cos(t))
			return [Vector3(EAST_X,0,-32.0)+out*Vector3(3.0,0,2.4),out],[[.3,.9],[2.2,-.3],[4.0,-1.8]],1.5,44))
		_note_armour(units)
		preload('res://maps/photoreal/harbour/HarbourTetra.gd').batch_variants(self,units,Color('777670'),63,'HarbourTetraEast')
		_mark_beacon_armour('HarbourTetraEast',Vector2(EAST_X-.3,-31.0),13.0)
		_bird_armour('HarbourTetraEast')
		return
	slab(Transform3D(Basis(),Vector3(EAST_X,(DECK-6)*.5,(ROOT_Z-30)*.5)),Vector3(4.4,DECK+6,length),concrete)
	lighthouse(Vector3(EAST_X,DECK,-31),Color('f2efe8'))
	var poses=[]
	var z=ROOT_Z-2
	while z>-34:
		for row in 2:
			poses.append(Transform3D(Basis.from_euler(Vector3(_build_randf()*TAU,_build_randf()*TAU,_build_randf()*TAU)),Vector3(EAST_X+3.2+row*1.6,1.0-row*1.0,z+_build_randf_range(-.4,.4))))
		z-=1.7
	batch(tetrapod_mesh(),poses,surface('concrete_wall_004',.45,Color('c7c3b9')))

func quay():
	var concrete=surface('concrete_wall_004',.35,Color('cbc7bd'))
	var floor_mat=surface('concrete_floor_worn_001',.3,Color('c6c1b5'))
	if scanned: floor_mat=Harbour.sea_concrete(Color('6d6a63'),.36)
	# Quay wall and apron in front of the village.
	if scanned: _quay_scan()
	else: slab(Transform3D(Basis(),Vector3(EAST_X*.5,-1.6,ROOT_Z+.6)),Vector3(EAST_X+4,5.6,1.2),concrete,false)
	var apron:MeshInstance3D=slab(Transform3D(Basis(),Vector3(EAST_X*.5,1.24,ROOT_Z+4)),Vector3(EAST_X+4,.12,8),floor_mat,false)
	_apron_skirt(floor_mat)
	# Moored boats along the quay, each riding the swell on its own.
	var trims=['2f5f9e','b23a2e','2f8a6e','2f5f9e','c78a1b']
	for i in 5:
		# Most of a small harbour's fleet is open outboard boats; one is decked.
		var b=(Skiff.build(self,i) if i!=4 and Skiff.ready() else Harbour.boat(self,trims[i],70+i)) if scanned else boat('fishing',trims[i])
		b.position=Vector3(8+i*6.6,0,ROOT_Z-3.4)
		# Real lengths: three along the wall, two rafted outside them.
		if scanned: b.position=Vector3([9.2,20.6,31.8,10.4,22.0][i],0,ROOT_Z-(2.05 if i<3 else 5.35))
		b.rotation.y=PI*.5+(i%2)*PI
		float_on_water(b,1.0)
		if not scanned: bird_perch(Vector3(0,.60,-3.4),'bow',b)
		elif b.has_node('SkiffBody'):
			var hull:MeshInstance3D=b.get_node('SkiffBody')
			later(func(): bird_perch(BirdHabitat.top(hull.mesh,hull.transform,-2.0),'bow',b))
		if scanned and i!=2:
			var boat_cols:=[Color('ffd39a'),Color('cfe2ff'),Color('ffb466'),Color('ffe0a8')]
			_boat_lamp(b,i,boat_cols[i if i<2 else i-1])
	# A small boat that works out of the harbour and back.
	var worker=Harbour.boat(self,'2f5f9e',79) if scanned else boat('fishing','2f5f9e')
	sail(worker,[Vector3(24,0,8),Vector3(22,0,-22),Vector3(16,0,-48),Vector3(-8,0,-78),Vector3(-48,0,-82),Vector3(-62,0,-58),Vector3(-34,0,-66),Vector3(8,0,-64),Vector3(26,0,-40),Vector3(30,0,-12)],3.4,.2)
	emitter('res://maps/audio/engine.ogg',Vector3(0,1,1.5),5,-2.0,120,worker)
	# Things on the quay: crates, nets, bollards, a fish-market shed and lamps.
	for x in [6.0,13.0,20.0,27.0,34.0]:
		var bollard=lathe([Vector2(.34,-.02),Vector2(.34,.11),Vector2(.2,.15),Vector2(.18,.4),Vector2(.26,.47),Vector2(.26,.55),Vector2(0,.57)],14,paint('2d2f31',.5,.4))
		draw_mesh(self,bollard,Vector3(x,1.2,ROOT_Z+.9),null)
	for i in (0 if scanned else 9):
		scenery(['plastic_crate_01','wooden_crate_01','old_tyre','metal_jerrycan'][i%4],Vector3(5+i*3.7,1.2,ROOT_Z+2.4+_build_randf()*1.5),_build_randf_range(.5,.9),_build_randf()*TAU,90)
	add_child(MarketStall.new(self,market_board))
	if scanned:
		_hall()
		for x in [3.0,15.0,30.0]: _street_lamp(Vector3(x,1.2,ROOT_Z+7.6),5.2,140)
		# The two village-street bulbs in _night_lights need their own posts and hats.
		for lamp:Array in [[2.0,4.4,46.6],[38.5,4.2,46.4]]:
			var lx:float=lamp[0];var lz:float=lamp[2]
			var lb:=drawn_height(lx,lz)
			_street_lamp(Vector3(lx,lb,lz),(float(lamp[1])-lb)/.8885,140)
		for i in 4: Harbour.quay_things(self,Vector3([7.0,12.4,24.6,32.8][i],1.30,ROOT_Z+2.6+.5*(i%2)),610+i)
		Harbour.dock_cart(self,Vector3(19.8,1.30,38.05))
		preload('res://maps/photoreal/harbour/HarbourDockGear.gd').post_coil(self,Vector3(17.4,1.28,38.5))
		_harbour_life_props()
		_place_harbour_drums()
		apron.name='SolbaramQuayApron'
		apron.material_override=preload('res://maps/photoreal/harbour/HarbourQuayMarks.gd').material(Vector2(20.34,38.15),self)
		preload('res://maps/photoreal/harbour/HarbourQuayCivil.gd').add(apron)
		var lines:=Mesher.surface()
		for tie:Array in [[5.2,6.0],[13.0,13.0],[16.6,13.1],[24.4,27.0],[27.8,27.1],[35.6,34.0]]: Harbour.rope(lines,Vector3(tie[0],1.05,ROOT_Z-1.7),Vector3(tie[1],1.66,ROOT_Z+.9),.14,.016)
		Timber.put(self,lines,paint('8d8258',.95),Transform3D.IDENTITY,90.0)
		return
	var shed_roof=surface('corrugated_iron_02',.5,Color('4c79a8'))
	if scanned: shed_roof=surface('corrugated_iron_02',.5,Color('84b0e0'))
	var steel=paint('6d7378',.5,.6)
	for x in [10.0,18.0,26.0]:
		for z in [ROOT_Z+4.0,ROOT_Z+9.0]:
			box(Vector3(x,2.4,z),Vector3(.16,2.4,.16),'6d7378',true)
	slab(Transform3D(Basis(Vector3.RIGHT,.08),Vector3(18,3.7,ROOT_Z+6.5)),Vector3(17.5,.08,6.6),shed_roof,false)
	slab(Transform3D(Basis(),Vector3(18,1.6,ROOT_Z+6.5)),Vector3(5,.8,1.2),steel,true)
	for x in [3.0,15.0,30.0]:
		_street_lamp(Vector3(x,1.2,ROOT_Z+7.6),5.2,140)
	scenery('modular_electricity_poles',Vector3(36,1.2,ROOT_Z+10),8.5,0,160)

## A shallow brushed concrete skirt eases the apron's north and east edges into
## the sand instead of leaving a knife-cut 12 cm step.
func _apron_skirt(floor_mat:Material)->void:
	var sk:=Mesher.surface()
	var top:=1.292
	var north_x:=[-2.0,6.0,14.0,22.0,30.0,36.0,42.0]
	for i in north_x.size()-1:
		var x0:float=north_x[i];var x1:float=north_x[i+1]
		var a:=Vector3(x0,top,ROOT_Z+8.02);var b:=Vector3(x1,top,ROOT_Z+8.02)
		var c:=Vector3(x1,minf(top-.02,drawn_height(x1,ROOT_Z+8.48)-.015),ROOT_Z+8.48)
		var d:=Vector3(x0,minf(top-.02,drawn_height(x0,ROOT_Z+8.48)-.015),ROOT_Z+8.48)
		for p:Vector3 in [a,b,c,a,c,d]: sk.set_normal(Vector3.UP);sk.set_uv(Vector2(p.x,p.z)*.6);sk.add_vertex(p)
	var east_z:=[34.0,36.0,38.0,40.0,42.0]
	for i in east_z.size()-1:
		var z0:float=east_z[i];var z1:float=east_z[i+1]
		var a:=Vector3(EAST_X+2.02,top,z0);var b:=Vector3(EAST_X+2.02,top,z1)
		var c:=Vector3(EAST_X+2.48,minf(top-.02,drawn_height(EAST_X+2.48,z1)-.015),z1)
		var d:=Vector3(EAST_X+2.48,minf(top-.02,drawn_height(EAST_X+2.48,z0)-.015),z0)
		for p:Vector3 in [a,b,c,a,c,d]: sk.set_normal(Vector3.UP);sk.set_uv(Vector2(p.x,p.z)*.6);sk.add_vertex(p)
	var node:=Timber.put(self,sk,floor_mat,Transform3D.IDENTITY,120.0)
	node.name='QuayApronSkirt'
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

## The quay's edge: cast wall, painted kerb, tyres, and the drip-stained face.
func _update_laundry() -> void:
	if _laundry_lines.is_empty(): return
	var cam:=get_viewport().get_camera_3d()
	if not _laundry_primed:
		for rec:Dictionary in _laundry_lines: (rec['node'] as Node3D).visible=_laundry_show
		_laundry_primed=true
		return
	for rec:Dictionary in _laundry_lines:
		var node:=rec['node'] as Node3D
		if not is_instance_valid(node) or node.visible==_laundry_show: continue
		if cam==null:
			node.visible=_laundry_show
		else:
			var d:=cam.global_position.distance_to(node.global_position)
			if d>30.0: node.visible=_laundry_show

func _orm_of(b:BaseMaterial3D)->Texture2D:
	for p in b.get_property_list():
		if String(p['name'])=='orm_texture':
			var t=b.get(p['name'])
			if t is Texture2D:return t as Texture2D
	return null

func _prop_wear_mat(src:Material,base_y:float,fade:float,seed_val:float,sat:=1.0,dirt:=1.0,tint_mul:=Color.WHITE)->ShaderMaterial:
	var m:=ShaderMaterial.new();m.shader=PROP_WEAR
	m.set_shader_parameter('base_y',base_y);m.set_shader_parameter('fade_amount',fade)
	m.set_shader_parameter('seed',seed_val);m.set_shader_parameter('saturation',sat)
	m.set_shader_parameter('dirt_strength',dirt)
	if src is BaseMaterial3D:
		var b:=src as BaseMaterial3D
		var tint:=b.albedo_color
		tint=Color(tint.r*tint_mul.r,tint.g*tint_mul.g,tint.b*tint_mul.b,tint.a)
		m.set_shader_parameter('tint',tint)
		if b.albedo_texture!=null:
			m.set_shader_parameter('albedo_tex',b.albedo_texture);m.set_shader_parameter('use_tex',1.0)
		else:m.set_shader_parameter('use_tex',0.0)
		m.set_shader_parameter('rough_base',b.roughness);m.set_shader_parameter('metal_base',b.metallic)
		if b.normal_enabled and b.normal_texture!=null:
			m.set_shader_parameter('normal_tex',b.normal_texture);m.set_shader_parameter('has_normal',1.0)
		var orm:=_orm_of(b)
		if orm!=null:
			m.set_shader_parameter('orm_tex',orm);m.set_shader_parameter('use_orm',1.0)
	else:
		m.set_shader_parameter('use_tex',0.0);m.set_shader_parameter('tint',Color(.55,.54,.50)*tint_mul)
	return m

func _apply_wear(root:Node3D,base_y:float,seed_val:float,fade:=.6,sat:=1.0,dirt:=1.0,tint_mul:=Color.WHITE)->void:
	var made:Dictionary={}
	for node in root.find_children('*','MeshInstance3D',true,false):
		var mi:=node as MeshInstance3D
		if mi.mesh==null:continue
		for s in mi.mesh.get_surface_count():
			var src:=mi.mesh.surface_get_material(s)
			if src==null:src=mi.get_active_material(s)
			var key:=src.get_instance_id() if src!=null else 0
			if not made.has(key):
				made[key]=_prop_wear_mat(src,base_y,fade,seed_val,sat,dirt,tint_mul)
			mi.set_surface_override_material(s,made[key])
		# A model with its own levels keeps where each of them ends.
		if mi.visibility_range_end<=0.0 or mi.visibility_range_end>LIFE_FAR:
			mi.visibility_range_end=LIFE_FAR
			mi.visibility_range_end_margin=4.0

func _life_box(pos:Vector3,size:Vector3,yaw:float=0.0)->void:
	solid_at(Transform3D(Basis(Vector3.UP,yaw),pos+Vector3(0,size.y*.5,0)),size)

func _life_prop(id:String,pos:Vector3,span:float,yaw:float,seed_val:float,fade:float,tint_mul:Color,coll:Vector3)->void:
	var p:Node3D=scenery(id,pos,span,yaw,LIFE_FAR)
	p.name='Life_'+id
	p.position.y=pos.y
	_apply_wear(p,pos.y,seed_val,fade,1.0,1.0,tint_mul)
	if coll!=Vector3.ZERO:_life_box(pos,coll,yaw)

func _life_net(at:Vector3,yaw:float,seed_val:int)->void:
	var DockGear=preload('res://maps/photoreal/harbour/HarbourDockGear.gd')
	var noise:=DockGear.net_noise(seed_val)
	var size:=Vector3(1.50,.40,1.00)
	var rng:=RandomNumberGenerator.new();rng.seed=seed_val
	var net:=MeshInstance3D.new()
	net.name='SolbaramLifeNet'
	net.mesh=DockGear.net_body(size,noise,self)
	net.material_override=DockGear.net_material(Color('4c5e55'))
	net.position=at+Vector3(0,.03,0);net.rotation.y=yaw
	net.visibility_range_end=LIFE_FAR
	add_child(net)
	DockGear.add_twine(net,size,noise,Color('515d55'),20,20,self)
	var xf:=Transform3D(Basis(Vector3.UP,yaw),at+Vector3(0,.03,0))
	var float_seats:=DockGear.float_samples(size,noise)
	var floats:=Mesher.surface();var ties:=Mesher.surface()
	for k in 10:
		var way:=Vector2.from_angle(rng.randf()*TAU)*rng.randf_range(.2,.42)
		var contact:=DockGear.seat_from_samples(float_seats,Vector2(way.x,way.y*.6))
		var a:=xf*(contact-Vector3(0,0,.02))+Vector3(0,.04,0)
		var b:=xf*(contact+Vector3(0,0,.02))+Vector3(0,.04,0)
		Timber.pole(floats,PackedVector3Array([a,b]),.052,.048,k,8,.0)
		Timber.pole(ties,PackedVector3Array([a,at+contact+Vector3(0,.045,0),b]),.004,.004,k+17,5,.0)
	var fl:=Timber.put(self,floats,DockGear.finish(Color('a4977d'),.86),Transform3D.IDENTITY,LIFE_FAR)
	fl.name='SolbaramLifeFloats'
	fl.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var ti:=Timber.put(self,ties,DockGear.finish(Color('7c806e'),.92),Transform3D.IDENTITY,LIFE_FAR)
	ti.name='SolbaramLifeNetTies';ti.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_life_box(at,Vector3(1.25,.30,.85),yaw)

func _harbour_life_props() -> void:
	# Existing harbour models only, placed by use (loading bay, auction hall,
	# goods shed, quay edge beside the boats); faded paint, rain streaks and
	# ground splash come from HarbourPropWear, and every piece has a solid box.
	var cy:=func(x:float,z:float)->float: return drawn_height(x,z)
	# East loading bay: keep the truck turning area clear; cluster everything
	# beside the utility pole and the slope at the north edge.
	_life_prop('plastic_crate_01',Vector3(36.70,cy.call(36.70,43.30),43.30),.45,.35,1.1,.72,Color('c8c2ad'),Vector3(.44,.34,.40))
	_life_prop('plastic_crate_01',Vector3(37.25,cy.call(37.25,43.68),43.68),.44,-.55,2.4,.82,Color('c1c0b3'),Vector3(.44,.33,.40))
	_life_prop('plastic_crate_01',Vector3(36.42,cy.call(36.42,42.92),42.92),.42,.20,3.7,.66,Color('b8bfb2'),Vector3(.41,.32,.38))
	_life_prop('plastic_crate_01',Vector3(8.45,1.30,39.08),.46,.52,5.2,.78,Color('d0c6b4'),Vector3(.44,.34,.40))
	_life_prop('plastic_crate_01',Vector3(8.12,1.30,39.63),.44,-.24,6.1,.70,Color('bfc4b4'),Vector3(.44,.33,.40))
	_life_prop('old_tyre',Vector3(29.15,1.30,39.45),.62,.28,7.4,.70,Color('b9b5a8'),Vector3(.60,.24,.60))
	_life_prop('plastic_crate_01',Vector3(29.78,1.30,39.05),.45,-.42,8.2,.72,Color('c4bca7'),Vector3(.44,.33,.40))
	_life_prop('lifebuoy',Vector3(25.08,1.30,38.98),.58,.12,9.3,.82,Color('d3c6b0'),Vector3(.54,.17,.54))
	_life_prop('plastic_crate_01',Vector3(24.62,1.30,39.28),.42,-.5,10.1,.72,Color('bcc0b2'),Vector3(.41,.33,.38))
	_life_net(Vector3(37.9,1.30,35.7),.42,7613)

func _place_drum(path:String,pos:Vector3,yaw:float,seed_val:float) -> void:
	var n:Node3D=load(path).instantiate() as Node3D
	n.name='SolbaramDrum_%s_%d'%['tide' if path==DRUM_TIDE else 'oat',int(abs(pos.x*10))]
	n.position=pos;n.rotation.y=yaw
	add_child(n)
	_apply_wear(n,pos.y,seed_val,0.0,.71,0.0,Color.WHITE)
	for level in ['L0','L1','L2']:
		var holder:=n.get_node_or_null(level)
		if holder==null:continue
		for node in holder.find_children('*','MeshInstance3D',true,false):
			var mi:=node as MeshInstance3D
			if level=='L2':mi.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if mi.visibility_range_end<=0.0 or mi.visibility_range_end>LIFE_FAR:mi.visibility_range_end=LIFE_FAR
	var body:=StaticBody3D.new()
	var cs:=CollisionShape3D.new();var cyl:=CylinderShape3D.new();cyl.radius=.29;cyl.height=.86;cs.shape=cyl;body.add_child(cs)
	body.transform=Transform3D(Basis(Vector3.UP,yaw),pos+Vector3(0,.43,0))
	add_child(body)

func _place_harbour_drums() -> void:
	# Loading bay and the auction hall's steel columns: oil/diesel drums stay
	# tight to a structure, never in the apron middle; yaw differs per pair.
	# Loading bay: keep the truck/loader turning area empty; cluster beside the
	# utility pole and north edge instead of inside the white bay.
	_place_drum(DRUM_TIDE,Vector3(35.22,drawn_height(35.22,43.48),43.48),.38,11.2)
	_place_drum(DRUM_OAT,Vector3(35.92,drawn_height(35.92,43.74),43.74),2.25,12.6)
	# Auction hall columns: tight against the hall columns.
	_place_drum(DRUM_TIDE,Vector3(22.22,1.30,38.82),1.57,13.4)
	_place_drum(DRUM_OAT,Vector3(22.82,1.30,39.16),3.62,14.8)

func _place_meter(xf:Transform3D,base_y:float,conduit:SurfaceTool,serial:int) -> void:
	var n:Node3D=load(METER_SCENE).instantiate() as Node3D
	n.name='SolbaramMeter_%d'%serial
	n.transform=xf;add_child(n)
	for branch in ['Near','Far']:
		var holder:=n.get_node_or_null(branch)
		if holder==null:continue
		for node in holder.find_children('*','MeshInstance3D',true,false):
			var mi:=node as MeshInstance3D
			if branch=='Near':
				mi.visibility_range_begin=0.0;mi.visibility_range_end=12.0
			else:
				mi.visibility_range_begin=12.0;mi.visibility_range_end=LIFE_FAR
				mi.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	solid_at(xf*Transform3D(Basis(),Vector3(0,.28,.08)),Vector3(.42,.56,.16))
	# Vertical conduit below the box down into the yard; elbow enters the box.
	var gy:=drawn_height((xf*Vector3(-.15,0,.035)).x,(xf*Vector3(-.15,0,.035)).z)-base_y
	var lo:=minf(gy,.02);var hi:=1.46
	if hi-lo<.18:lo=hi-.18
	var mid:=(lo+hi)*.5;var h:=hi-lo
	Timber.piece(conduit,xf*Transform3D(Basis(),Vector3(-.15,mid,.035)),Vector3(.026,h,.028),.006)
	var elbow_l:=xf*Vector3(-.15,hi,.025);var elbow_h:=xf*Vector3(-.15,hi,.095)
	Timber.pole(conduit,PackedVector3Array([elbow_l,elbow_h]),.015,.015,0,6,0.0)

func _place_aframe(pos:Vector3,yaw:float,text:String) -> void:
	var l0:Node3D=load(AFRAME_L0).instantiate() as Node3D
	var l1:Node3D=load(AFRAME_L1).instantiate() as Node3D
	var shared:Array=[]
	for node in l0.find_children('*','MeshInstance3D',true,false):
		var mi:=node as MeshInstance3D
		if mi.mesh==null:continue
		for s in mi.mesh.get_surface_count():
			shared.append(mi.mesh.surface_get_material(s))
	for pair in [[l0,0.0,12.0,false],[l1,12.0,LIFE_FAR,true]]:
		var lod:=pair[0] as Node3D
		for node in lod.find_children('*','MeshInstance3D',true,false):
			var mi:=node as MeshInstance3D
			mi.visibility_range_begin=float(pair[1]);mi.visibility_range_end=float(pair[2])
			mi.visibility_range_end_margin=0.0
			if bool(pair[3]):mi.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if mi.mesh!=null:
				for s in mi.mesh.get_surface_count():
					if s<shared.size() and shared[s]!=null:
						mi.set_surface_override_material(s,shared[s])
	var root:=Node3D.new();root.name='SolbaramAframeSign_%d'%int(abs(pos.x*10))
	root.position=pos;root.rotation.y=yaw
	add_child(root);root.add_child(l0);root.add_child(l1)
	var faces:Array[Transform3D]=[]
	for side in ['face_front','face_back']:
		var anc:=l0.find_child(side,true,false) as Node3D
		if anc==null:continue
		# The place is not in the tree yet, so nothing has a global pose to ask for.
		var face:=anc.transform
		var over:=anc.get_parent()
		while over!=root:
			face=(over as Node3D).transform*face
			over=over.get_parent()
		faces.append(face)
	var anchor:=Props.label_anchor(root)
	later(func():
		var bold:=FontVariation.new();bold.base_font=preload('res://maps/PlaceFont.gd').font();bold.variation_embolden=.7
		for face in faces:
			var lab:=Label3D.new();lab.text=text
			lab.font=bold;lab.font_size=96;lab.pixel_size=.00175
			lab.modulate=Color('ded8c4');lab.outline_size=0;lab.shaded=true
			lab.double_sided=false;lab.billboard=BaseMaterial3D.BILLBOARD_DISABLED
			lab.alpha_cut=Label3D.ALPHA_CUT_DISABLED
			lab.width=420.0;lab.autowrap_mode=TextServer.AUTOWRAP_OFF
			lab.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
			lab.transform=face
			lab.visibility_range_end=LIFE_FAR;lab.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			Props.attach_label(root,lab,anchor)
	)
	_life_box(pos,Vector3(.56,.95,.46),yaw)

func _place_laundry(h:Dictionary,side:float,flip:bool,idx:int) -> bool:
	var xf:Transform3D=h['xf']
	var w:=float(h['w']);var d:=float(h['d'])
	var lx:=side*(w*.5-2.05);var lz:=d*.5+.86
	var pts:Array=[]
	for q in [Vector3(lx-1.6,0,lz),Vector3(lx+1.6,0,lz),Vector3(lx,0,lz)]:
		var wp:Vector3=xf*q
		pts.append([wp,drawn_height(wp.x,wp.z)])
	var gmin:=INF;var gmax:=-INF
	for pr in pts:gmin=minf(gmin,float(pr[1]));gmax=maxf(gmax,float(pr[1]))
	if gmax-gmin>.13 or gmax>12.0:return false
	var c:Vector3=pts[2][0]
	var yard_y:=float(h['y'])
	var root_y:=yard_y+.27
	var root:Node3D=load(LAUNDRY_SCENE).instantiate() as Node3D
	root.name='SolbaramLaundry_%d'%idx
	root.position=Vector3(c.x,root_y,c.z)
	root.rotation.y=xf.basis.get_euler().y+(PI if flip else 0.0)+(-.08 if idx%2 else .07)
	add_child(root)
	for level in 3:
		var branch:=root.get_node_or_null('LOD%d'%level)
		if branch==null:continue
		var beg:float=[0.0,10.0,28.0][level];var end:float=[10.0,28.0,LIFE_FAR][level]
		for node in branch.find_children('*','MeshInstance3D',true,false):
			var mi:=node as MeshInstance3D
			mi.visibility_range_begin=beg;mi.visibility_range_end=end
			mi.visibility_range_begin_margin=0.0;mi.visibility_range_end_margin=0.0
			if level==2:mi.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Two real posts under the line ends; the line's loops meet the posts.
	var post_surf:=Mesher.surface()
	for en in ['end_a','end_b']:
		var marker:=root.get_node_or_null(en) as Node3D
		if marker==null:continue
		var ep:=root.transform*marker.position
		var gh:=yard_y-.02
		var ph:=maxf(.45,ep.y-gh+.07)
		Timber.piece(post_surf,Transform3D(Basis(Vector3.UP,root.rotation.y),Vector3(ep.x,gh+ph*.5,ep.z)),Vector3(.065,ph,.065),.008)
		_life_box(Vector3(ep.x,gh,ep.z),Vector3(.07,ph,.07),root.rotation.y)
	var posts:=Timber.put(self,post_surf,paint('7c7463',.92),Transform3D.IDENTITY,LIFE_FAR)
	posts.name='SolbaramLaundryPosts'
	posts.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_laundry_lines.append({'node':root,'at':Vector3(c.x,root_y,c.z)})
	return true

func _place_village_life() -> void:
	var conduit:=Mesher.surface()
	var meters_done:=0
	var signs_done:=0
	var laundry_done:=0
	var sign_houses:Array=[]
	var sign_sides:={}
	for hv:Dictionary in _life_houses:
		if hv['row']!=0 or hv['coop']:continue
		if signs_done<2 and bool(hv.get('shop_front',false)) and int(hv['n'])!=2:
			var xf:Transform3D=hv['xf'];var w:=float(hv['w']);var d:=float(hv['d'])
			var sx:=float(hv['side'])
			var lp:Vector3=xf*Vector3(sx*(w*.5-.95),0,d*.5+1.0)
			var p:Vector3=Vector3(lp.x,drawn_height(lp.x,lp.z),lp.z)
			var text:='오늘\n미끼' if signs_done==0 else '싱싱\n횟감'
			_place_aframe(p,xf.basis.get_euler().y+(.12 if signs_done==0 else -.15),text)
			sign_houses.append(int(hv['n']));sign_sides[int(hv['n'])]=sx;signs_done+=1
		if meters_done<4:
			var xf:Transform3D=hv['xf'];var w:=float(hv['w']);var d:=float(hv['d'])
			var sx:=float(hv['side'])
			var mxf:Transform3D
			if bool(hv.get('shop_front',false)):
				# Full-width shop shutters leave no blank front wall: mount on
				# the side wall instead, above ground, away from the door.
				var rot:=Basis(Vector3.UP,PI*.5*sx)
				mxf=xf*Transform3D(rot,Vector3(sx*(w*.5+.004),1.46,.15))
			else:
				mxf=xf*Transform3D(Basis.IDENTITY,Vector3(-sx*(w*.5-.42),1.46,d*.5+.004))
			_place_meter(mxf,float(xf.origin.y),conduit,meters_done)
			meters_done+=1
	if signs_done<2:
		# A plain front-row house can still carry the sign at its shop-side edge.
		for hv:Dictionary in _life_houses:
			if signs_done>=2:break
			if hv['row']!=0 or hv['coop'] or sign_houses.has(int(hv['n'])):continue
			var xf:Transform3D=hv['xf'];var w:=float(hv['w']);var d:=float(hv['d'])
			var sx:=float(hv['side'])
			var lp:Vector3=xf*Vector3(sx*(w*.5-.95),0,d*.5+1.0)
			var p:Vector3=Vector3(lp.x,drawn_height(lp.x,lp.z),lp.z)
			_place_aframe(p,xf.basis.get_euler().y-.1,'오늘\n미끼')
			sign_houses.append(int(hv['n']));sign_sides[int(hv['n'])]=sx;signs_done+=1
	if meters_done<3:
		for hv:Dictionary in _life_houses:
			if meters_done>=3:break
			if hv['row']!=1 or hv['coop']:continue
			var xf:Transform3D=hv['xf'];var w:=float(hv['w']);var d:=float(hv['d'])
			var sx:=float(hv['side'])
			var spot:=Vector2(-sx*(w*.5-.42),d*.5)
			if hv['custom']:
				# Its own foot is at 1.46 m; it is .42 by .56 with its pipe below.
				spot=_hillside_kit().wall_spot(Vector2(w,d),1,int(hv['n']),hv['gable'],int(hv['storeys']),spot.x,1.72,Vector2(.46,.60))
				if is_nan(spot.x):continue
			var mxf:=xf*Transform3D(Basis.IDENTITY,Vector3(spot.x,1.46,spot.y+.004))
			_place_meter(mxf,float(xf.origin.y),conduit,meters_done);meters_done+=1
	if meters_done>0:
		var cp:=Timber.put(self,conduit,paint('5c5f58',.74,.35),Transform3D.IDENTITY,LIFE_FAR)
		cp.name='SolbaramMeterConduits';cp.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Laundry: only in uphill living streets (row 1 then row 2), at least 12 m
	# apart so two lines never share one view; 1-2 valid flat 3.2 m yards only.
	var candidates:Array=[]
	var row0_spans:Array=[]
	for hv:Dictionary in _life_houses:
		if int(hv['row'])==0:
			var o:Vector3=hv['xf'].origin;row0_spans.append(Vector2(o.x-float(hv['w'])*.5-.4,o.x+float(hv['w'])*.5+.4))
	for hv:Dictionary in _life_houses:
		if hv['coop'] or int(hv['row'])!=1:continue
		var o1:Vector3=hv['xf'].origin
		var open_south:=true
		for sp:Vector2 in row0_spans:
			if o1.x>sp.x-1.0 and o1.x<sp.y+1.0:open_south=false
		if open_south:candidates.append(hv)
	for hv:Dictionary in candidates:
		if laundry_done>=2:break
		if _place_laundry(hv,-1.0,false,laundry_done):
			laundry_done+=1
	print('SOLBARAM_LIFE meters=%d signs=%d laundry=%d existing=11'%[meters_done,signs_done,laundry_done])

func _quay_scan()->void:
	# Cast along x: built along z and turned.
	_cast_skin(Vector3(0,-6.0,0),1.3,7.2,-2.4,EAST_X+2.4,6.0,31,.05,Harbour.cast_concrete(Color('5c5a55')),Transform3D(Basis(Vector3.UP,PI*.5),Vector3(0,0,ROOT_Z+.62)))
	Harbour.kerbs(self,Vector3(3.4,1.27,ROOT_Z+.22),Vector3(1,0,0),EAST_X-6.0,32,paint('e3c329',.5,.2),paint('2d2f31',.5,.4))
	var hang:=[]
	for i in 15: hang.append(Transform3D(Basis(Vector3.UP,PI),Vector3(4.2+i*2.35+.3*sin(i*2.0),1.24,ROOT_Z-.03)))
	Harbour.tyres(self,hang,paint('6f6a58',.95))

## The auction hall: an open ground floor on round columns, the office storey
## over it, and the blue roof of the sorting floor beside it.
func _hall()->void:
	var tools:=_house_tools()
	var y:=1.28
	var z:=ROOT_Z+7.4
	var office_rng:=RandomNumberGenerator.new();office_rng.seed=5
	var office_storey:=office_rng.randf_range(2.75,3.05)
	var office_xf:=Transform3D(Basis(Vector3.UP,PI),Vector3(17.4,y+3.5,z))
	var hall_xf:=Transform3D(Basis(Vector3.UP,PI),Vector3(17.4,y,z))
	var hillside: HarbourVillage = _hillside_kit()
	var model_ready:=FisheryModel.can_place('AuctionHall',Vector2(18.4,7.2),1,office_storey)
	var office_openings:Array=FisheryModel.openings(office_xf,Vector2(18.4,7.2),1,office_storey,0) if model_ready else []
	var office_strip:Array=[]
	var office_inserts:Array=[]
	if model_ready and hillside.window758_ready():
		var plan:Dictionary=_fishery_window_plan(office_openings,0)
		office_strip=plan.strip
		office_inserts=plan.inserts
	var imported:=FisheryModel.place(self,'AuctionHall',hall_xf,Vector2(18.4,7.2),1,office_storey,office_strip)
	if imported:
		_add_window_inserts(hillside,office_inserts)
	for x in [9.0,13.2,17.4,21.6,25.8]:
		for dz in [-2.9,2.9]:
			if not imported:
				var post:=lathe([Vector2(.24,0),Vector2(.24,3.4),Vector2(.30,3.5)],16,null)
				draw_mesh(self,post,Vector3(x,y,z+dz),Harbour.sea_concrete(Color('76736c'),.5))
			solid(Vector3(x,y+1.7,z+dz),Vector3(.5,3.4,.5))
	var shell_tools:=Fishery.tools()
	if not imported: office_openings=Fishery.shell(shell_tools,office_xf,Vector2(18.4,7.2),1,office_storey,0)
	var office_sign:=Vector3(0,office_storey-.425,3.735)
	var office_sign_size:=Vector2(9.2,.82)
	if not imported: Fishery.sign_board(shell_tools,office_xf,office_sign,office_sign_size)
	_channel_sign('솔바람항 위판장',office_xf,office_sign,office_sign_size,Color('06122e'))
	_coop_mark(office_xf*Transform3D(Basis(),office_sign+Vector3(-2.88,0,.033)),.33)
	var piloti_at:=Transform3D(Basis(),Vector3(17.4,1.30,z))
	var piloti:Array=FisheryModel.piloti(piloti_at) if imported else Fishery.workfloor(shell_tools,piloti_at)
	if not imported: _fishery_put(shell_tools,'AuctionHall')
	set_meta('fishery_hall_openings',office_openings)
	set_meta('fishery_piloti',piloti)
	for k in 6: Timber.piece(tools.steel,Transform3D(Basis(),Vector3(28.4+k*1.0,y+1.7,z-2.6+5.2*(k%2))),Vector3(.09,3.4,.09),.01)
	# Thick eave: the sorting-floor roof keeps the same top plane and ridges but
	# now has a 14 cm corrugated edge and a steel fascia frame round its rim.
	var roof_pose:=Transform3D(Basis(Vector3.RIGHT,.07),Vector3(31.0,y+3.46,z))
	Timber.piece(tools.roof,roof_pose,Vector3(6.6,.14,7.4),.012)
	for side:float in [-1.0,1.0]:
		Timber.piece(tools.steel,roof_pose*Transform3D(Basis(),Vector3(0,-.04,side*3.73)),Vector3(6.72,.12,.06),.008)
		Timber.piece(tools.steel,roof_pose*Transform3D(Basis(),Vector3(side*3.33,-.04,0)),Vector3(.06,.12,7.52),.008)
	for k in 21: Timber.piece(tools.roof,Transform3D(Basis(Vector3.RIGHT,.07),Vector3(27.8+k*.32,y+3.55,z)),Vector3(.05,.04,7.4),.012)
	_house_put(tools,Harbour.wall(Color('86898a')),surface('corrugated_iron_02',.6,Color('7fa9d8')))

func _sign(text:String,at:Vector3,high:float,ink:Color,yaw:=PI)->void:
	var anchor:=Props.label_anchor(self)
	_pending_sign_labels+=1
	later(func():
		var l:=Label3D.new()
		l.text=text
		var bold:=FontVariation.new()
		bold.base_font=preload('res://maps/PlaceFont.gd').font()
		bold.variation_embolden=.8
		l.font=bold
		l.font_size=96
		l.pixel_size=high/96.0
		l.modulate=ink
		l.outline_size=0
		l.shaded=true
		l.double_sided=false
		l.rotation.y=yaw
		l.position=at
		Props.attach_label(self,l,anchor)
		_pending_sign_labels-=1
	)

## Solid channel lettering, depth-tested on the actual sign plate, never
## billboarded. Scale by actual glyph geometry, not font em/line-box height.
func _channel_sign(text:String,at:Transform3D,center:Vector3,size:Vector2,ink:Color)->void:
	var letters:=ChannelLetters.kept(self,text,1)
	if letters==null:return
	var front:=center+Vector3(0,0,.0345)
	var material:=StandardMaterial3D.new()
	material.albedo_color=ink
	material.roughness=.69
	var instance:=MeshInstance3D.new()
	instance.name='Fishery_ChannelLetters'
	instance.mesh=letters
	instance.material_override=material
	instance.transform=at*Transform3D(Basis().scaled(Vector3(1.08,1.08,1.0)),front)
	instance.set_meta('channel_text',text)
	instance.set_meta('channel_board',at*Transform3D(Basis(),center))
	instance.set_meta('channel_size',size)
	add_child(instance)

func _coop_mark(at:Transform3D,radius:float)->void:
	var mark:=MeshInstance3D.new()
	mark.name='Fishery_CoopMark'
	mark.mesh=CoopEmblem.build()
	var paint_:=StandardMaterial3D.new()
	paint_.vertex_color_use_as_albedo=true
	paint_.vertex_color_is_srgb=true
	paint_.albedo_color=Color(.74,.74,.74) # weathered enamel under a strong sun
	paint_.roughness=.52
	mark.material_override=paint_
	mark.transform=at*Transform3D(Basis().scaled(Vector3(radius,radius,.55)),Vector3.ZERO)
	add_child(mark)

func _house_tools()->Dictionary:
	var out:={}
	for id in ['wall','trim','glass','roof','steel','seal','shutter','pipe','frame','oxide','arch_band','arch_glass','arch_curtain','arch_lit','arch_stain','arch_tank']: out[id]=Mesher.surface()
	return out
func _house_put(tools:Dictionary,wall:Material,roof:Material,band887:Material=null,night_tone:int=0)->void:
	var by:={'wall':wall,'trim':paint('b5b2aa',.5),'glass':preload('res://maps/photoreal/harbour/HarbourFacade.gd').glazing(),'roof':roof,'steel':paint('6d7378',.5,.6),'seal':paint('252a2a',.88),'shutter':Timber.finish('green_metal_rust',.55,Color('8a9991'),.79),'pipe':paint('a9a89f',.76,.08),'frame':preload('res://maps/photoreal/harbour/HarbourFacade.gd').frame_material(),'oxide':Timber.finish('rusty_metal_02',.9,Color('75614c'),.85)}
	var glass:=ShaderMaterial.new()
	glass.shader=preload('res://maps/photoreal/harbour/HarbourBuildingGlass.gdshader')
	var stain:=ShaderMaterial.new()
	stain.shader=preload('res://maps/photoreal/harbour/HarbourBuildingStain.gdshader')
	var curtain:=StandardMaterial3D.new()
	curtain.vertex_color_use_as_albedo=true;curtain.roughness=.85
	var lit:=StandardMaterial3D.new()
	lit.vertex_color_use_as_albedo=true;lit.roughness=.85
	var lit_tones:=[Color('ffd39a'),Color('ffb466'),Color('d6e6ff'),Color('ffe3b0'),Color('ffc07a')]
	var lit_full:=[1.20,.85,1.35,.55,1.00]
	lit.emission_enabled=true;lit.emission=lit_tones[night_tone%lit_tones.size()];lit.emission_energy_multiplier=0.0
	_window_lit_mats.append({'mat':lit,'full':lit_full[night_tone%lit_full.size()]})
	var band:Material=band887 if band887!=null else Harbour.plaster(Color('9d998e'),1.2)
	var tank:=Timber.finish('green_metal_rust',.6,Color('6d8279'),.62)
	by.merge({'arch_band':band,'arch_glass':glass,'arch_curtain':curtain,'arch_lit':lit,'arch_stain':stain,'arch_tank':tank})
	for id:String in tools:
		var arrays:Array=tools[id].commit_to_arrays()
		if arrays.is_empty() or arrays[Mesh.ARRAY_VERTEX]==null or arrays[Mesh.ARRAY_VERTEX].is_empty():continue
		Timber.put(self,tools[id],by[id],Transform3D.IDENTITY,260.0).name='HarbourFacade_'+id+'_'+str(get_child_count()+_pending_sign_labels)

func _fishery_put(tools:Dictionary,kind:String)->void:
	var glass:=ShaderMaterial.new()
	glass.shader=preload('res://maps/photoreal/harbour/HarbourBuildingGlass.gdshader')
	var lamp:=StandardMaterial3D.new();lamp.vertex_color_use_as_albedo=true;lamp.roughness=.68
	lamp.emission_enabled=true;lamp.emission=Color('e5efe8');lamp.emission_energy_multiplier=.55
	_lit_mats.append(lamp)
	var inside:=StandardMaterial3D.new();inside.vertex_color_use_as_albedo=true;inside.roughness=.91
	inside.albedo_color=Color('c1bdb4')
	var soffit:=ShaderMaterial.new()
	soffit.shader=preload('res://maps/photoreal/harbour/HarbourSoffit.gdshader')
	soffit.set_shader_parameter('centre',Vector2(17.4,ROOT_Z+7.4))
	var water:=StandardMaterial3D.new();water.albedo_color=Color(.10,.25,.23,.64)
	water.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA;water.roughness=.12;water.metallic_specular=.75
	var by:Dictionary={
		'wall':Harbour.plaster(Color('bcb8ab'),.8),
		'tile':Timber.finish('concrete_wall_006',.72,Color('aeb8b2'),.76),
		'trim':Harbour.plaster(Color('4d7f9e'),.5),
		'glass':glass,'frame':paint('868c8a',.45,.25),'seal':paint('333b3d',.92),
		'roof':surface('corrugated_iron_02',.6,Color('7fa9d8')),
		'steel':Timber.finish('rusty_metal_02',.45,Color('778180'),.67),
		'pipe':paint('969f9c',.62,.25),'stainless':paint('b7c1be',.28,.54),
		'interior':soffit if kind=='AuctionHall' else inside,'lit':lamp,'tank':Timber.finish('green_metal_rust',.6,Color('527973'),.68),
		'water':water,'sign':paint('e5ebe6',.55),'shutter':paint('9bada8',.75),'oxide':Timber.finish('rusty_metal_02',.6,Color('79634d'),.85)}
	for id:String in tools:
		var ar:Array=tools[id].commit_to_arrays()
		if ar.is_empty() or ar[Mesh.ARRAY_VERTEX]==null or ar[Mesh.ARRAY_VERTEX].is_empty():continue
		Timber.put(self,tools[id],by[id],Transform3D.IDENTITY,260.0).name='Fishery_'+kind+'_'+id

func _village_board(tools:Dictionary,at:Transform3D,size:Vector2,serial:int,turn:float)->void:
	var names:=["어구 수리","얼음·미끼","선용품","수산물"]
	var text:String=names[(serial/2)%names.size()]
	var width:=minf(size.x*.48,2.65)
	var z:=size.y*.5+.045
	Timber.piece(tools.steel,at*Transform3D(Basis(),Vector3(0,2.48,z)),Vector3(width+.12,.33,.09),.008)
	Timber.piece(tools.trim,at*Transform3D(Basis(),Vector3(0,2.48,z+.05)),Vector3(width,.27,.018),.004)
	_sign(text,at*Vector3(0,2.48,z+.064),.18,Color('183044'),turn)

## A house on the slope stands on a yard held up by a wall: the wall, its
## coping, and a low parapet with a gap for the steps.
func _yard(tool:SurfaceTool,at:Vector3,w:float,d:float)->void:
	var front:=at.z-d*.5-1.9
	var low:=minf(height(at.x-w*.5,front),height(at.x+w*.5,front))-.5
	var high:=at.y+.04-low
	Timber.piece(tool,Transform3D(Basis(),Vector3(at.x,low+high*.5,front+1.05)),Vector3(w+.9,high,2.1),.03)
	Timber.piece(tool,Transform3D(Basis(),Vector3(at.x,at.y+.09,front+.09)),Vector3(w+1.0,.12,.30),.02)
	Timber.piece(tool,Transform3D(Basis(),Vector3(at.x-w*.16,at.y+.42,front+.10)),Vector3(w*.62,.60,.13),.02)
	solid(Vector3(at.x,low+high*.5,front+1.05),Vector3(w+.9,high,2.1))
	# The side walls run back into the hill beside the house.
	for side:float in [-1.0,1.0]:
		Timber.piece(tool,Transform3D(Basis(),Vector3(at.x+side*(w*.5+.36),at.y+.55,at.z)),Vector3(.18,2.6,d+1.2),.02)

## A lane of concrete steps between two houses, from one row to the next.
func _steps(tool:SurfaceTool,x:float,z:float,wide:float)->void:
	for k in 22:
		var at_z:=z+k*.43
		Timber.piece(tool,Transform3D(Basis(),Vector3(x,height(x,at_z)-.10,at_z)),Vector3(wide,.40,.46),.015)

## The village: three rows up the slope, most of them flat-roofed and two or
## three storeys, some old houses under coloured metal roofs.
func _village_scan()->void:
	var rng:=RandomNumberGenerator.new()
	rng.seed=9014
	# Painted once and long since faded: cream, sea green, ochre, blue, and one
	# never painted at all.
	var walls:=['ece4d0','b9cdc2','d9b98a','a9bccb','a39f95']
	var roofs:=['5f86b4','b8694c','4f8b7b','8d5a52']
	var masonry:=Mesher.surface()
	var lanes:=Mesher.surface()
	var sets:=[]
	for i in 5: sets.append(_house_tools())
	# Only the uphill houses use this kit. A missing import retains the baseline.
	var hillside: HarbourVillage = _hillside_kit()
	var village_ok: bool = hillside.prepare()
	hillside.extra_window_lights=true
	# Optional trio of ordinary row-zero shops only; cooperative and hall remain
	# on the original route. Never changes the village or lot RNG.
	var front887: RefCounted
	var front_path:="res://assets/photoreal/harbour_shop_facade_887/ShopFit887.gd"
	if village_ok and hillside.window758_ready() and ResourceLoader.exists(front_path):
		var script:=load(front_path) as Script
		if script!=null and script.can_instantiate():
			var candidate:RefCounted=script.new()
			if candidate.prepare(self): front887=candidate
	var front_sets:Dictionary={}
	var n:=0
	var cooperative_done:=false
	_lots.clear()
	_life_houses.clear()
	for row in 5:
		var x:=-7.0+row*3.0
		var last_end:=INF
		while x<EAST_X+4.0:
			var w:=rng.randf_range(6.0,10.5)
			var d:=rng.randf_range(6.0,7.6)
			var at:=Vector3(x+w*.5,0,49.0+row*9.4+rng.randf_range(-.8,.8))
			if at.x+w*.5>EAST_X+6.0: break
			at.y=height(at.x,at.z-d*.5)
			# Up the hill the houses thin out among gardens and trees.
			if row>2 and rng.randf()<.34+.14*(row-3):
				x+=w*.8
				continue
			_lots.append(Rect2(at.x-w*.5-1.4,at.z-d*.5-2.2,w+2.8,d+3.4))
			var gable:=rng.randf()<.42
			var storeys:=1 if gable else rng.randi_range(2,3)
			# Up the lanes stand the low old houses; the tall ones face the quay.
			if row>1: storeys=mini(storeys,2 if row==2 else 1+n%2)
			var turn:=PI+rng.randfn(0.0,.03)
			var house_at:=at
			if village_ok and row>0: house_at=hillside.pad_position(self,at,w,d)
			if row>0:
				if not village_ok or not hillside.add_yard(self,house_at,w,d,row,n):
					_yard(masonry,at,w,d)
			if row>0 and at.x-w*.5-last_end>1.0 and at.x-w*.5-last_end<9.0:
				var lane_x:float=(at.x-w*.5+last_end)*.5
				var lane_z:float=at.z-d*.5-2.4
				var lane_width:=minf(at.x-w*.5-last_end-.35,1.7)
				if not village_ok or not hillside.add_steps(self,lane_x,lane_z,lane_width,row,n):
					_steps(lanes,lane_x,lane_z,lane_width)
			last_end=at.x+w*.5
			var house_xf:=Transform3D(Basis(Vector3.UP,turn),house_at)
			var custom_house:=false
			var roof_y:float=house_at.y+storeys*3.0
			var is_coop:=false
			var shop_front:=false
			if row==0 and not gable and not cooperative_done:
				cooperative_done=true;is_coop=true
				var cooperative_tools:=Fishery.tools()
				var local_rng:=RandomNumberGenerator.new();local_rng.seed=200+n
				var storey:=local_rng.randf_range(2.75,3.05)
				var model_ready:=FisheryModel.can_place('Cooperative',Vector2(w,d),storeys,storey)
				var openings:Array=FisheryModel.openings(house_xf,Vector2(w,d),storeys,storey,1) if model_ready else []
				var coop_strip:Array=[]
				var coop_inserts:Array=[]
				if model_ready and village_ok and hillside.window758_ready():
					var plan:Dictionary=_fishery_window_plan(openings,1)
					coop_strip=plan.strip
					coop_inserts=plan.inserts
				var imported:=FisheryModel.place(self,'Cooperative',house_xf,Vector2(w,d),storeys,storey,coop_strip)
				if imported:
					_add_window_inserts(hillside,coop_inserts)
				else:
					openings=Fishery.shell(cooperative_tools,house_xf,Vector2(w,d),storeys,storey,1)
				# Keep the entire mounted sign in front of the upper-storey slab fascia
				# (outer face at d/2+.13). Existing bracket still enters the wall.
				var board:=Vector3(0,storey-.425,d*.5+.12)
				var board_size:=Vector2(minf(w*.75,6.4),.82)
				if not imported: Fishery.sign_board(cooperative_tools,house_xf,board,board_size)
				_channel_sign('솔바람 어민회',house_xf,board,board_size,Color('183044'))
				# The cooperative's mark: small before its name, large over the roof line.
				_coop_mark(house_xf*Transform3D(Basis(),board+Vector3(-2.52,0,.033)),.33)
				# In a sign box on a galvanised frame standing on the roof slab.
				var crest:=Vector3(0,storeys*storey+1.42,d*.5-.30)
				if not imported:
					Timber.piece(cooperative_tools.sign,house_xf*Transform3D(Basis(),crest+Vector3(0,0,-.10)),Vector3(1.72,1.72,.30),.03)
					for edge:float in [-.87,.87]:
						Timber.piece(cooperative_tools.trim,house_xf*Transform3D(Basis(),crest+Vector3(edge,0,-.09)),Vector3(.07,1.81,.36),.01)
						Timber.piece(cooperative_tools.trim,house_xf*Transform3D(Basis(),crest+Vector3(0,edge,-.09)),Vector3(1.81,.07,.36),.01)
				_coop_mark(house_xf*Transform3D(Basis(),crest+Vector3(0,0,.07)),.72)
				if not imported:
					for leg:float in [-.46,.46]:
						Timber.piece(cooperative_tools.steel,house_xf*Transform3D(Basis(),crest+Vector3(leg,-.62,-.05)),Vector3(.06,1.7,.06),.008)
						Timber.piece(cooperative_tools.steel,house_xf*Transform3D(Basis(Vector3.RIGHT,.62),crest+Vector3(leg,-.75,-.50)),Vector3(.05,1.45,.05),.008)
					for rail:float in [-.42,.30]: Timber.piece(cooperative_tools.steel,house_xf*Transform3D(Basis(),crest+Vector3(0,rail,-.05)),Vector3(1.10,.05,.05),.008)
					_fishery_put(cooperative_tools,'Cooperative')
				set_meta('fishery_cooperative_openings',openings)
			else:
				if village_ok and row>0:
					custom_house=hillside.add_house(house_xf,Vector2(w,d),row,n,gable,storeys)
				if not custom_house:
					var row_hook:=Callable()
					if village_ok and row==0 and hillside.window758_ready():
						row_hook=Callable(self,"_row_window_insert").bind(hillside,[])
					var use_front:bool=front887!=null and row==0 and front887.matches_lot(200+n,Vector2(w,d),storeys,gable)
					shop_front=use_front
					var put_tools:Dictionary=sets[n%5]
					if use_front:
						put_tools=_house_tools()
						front_sets[n]=put_tools
					Harbour.house(put_tools,house_xf,Vector2(w,d),storeys,gable,200+n,row_hook,front887 if use_front else null)
				if row==0 and n%2==0:
					_village_board(front_sets.get(n,sets[n%5]),house_xf,Vector2(w,d),n,turn)
			if row<=2:
				var sx_off:float=(w*.5-.85) if (n%4==1) else -(w*.5-.85)
				var face:float=d*.5+.10
				var lamp_y:=2.55
				if custom_house:
					# These stand back from the front of their lots, each its own way.
					lamp_y=2.32
					var plain:=hillside.wall_spot(Vector2(w,d),row,n,gable,storeys,sx_off,lamp_y,Vector2(.40,.30))
					sx_off=plain.x;face=plain.y
				if not is_nan(face):
					var lamp_at:Vector3=house_xf*Vector3(sx_off,lamp_y,face)
					var lamp_out:Vector3=house_xf.basis.z.normalized()
					var side:Vector3=house_xf.basis.x.normalized()*signf(sx_off)
					var ground:Vector3=house_xf*Vector3(sx_off,.02,face+1.05)
					# The yard ends 1.9 m before the house and little past its sides.
					var yard:Array[Plane]=[Plane(lamp_out,house_xf*Vector3(0,0,d*.5+1.85)),
						Plane(side,house_xf*Vector3(signf(sx_off)*w*.5,0,0))]
					_wall_spots.append({'at':lamp_at,'out':lamp_out,'ground':ground,'row':row,'n':n,'yard':yard})
			if custom_house:
				roof_y=house_at.y+hillside.house_height(row,n,gable,storeys)
				var body_h:=maxf(.5,roof_y-at.y)
				solid(Vector3(at.x,at.y+body_h*.5,at.z),Vector3(w,body_h,d))
			else:
				solid(at+Vector3(0,storeys*1.5,0),Vector3(w,storeys*3.0+1.0,d))
			if row<=2:
				_life_houses.append({'row':row,'n':n,'w':w,'d':d,'xf':house_xf,
					'y':house_at.y,'side':1.0 if (n%4==1) else -1.0,'coop':is_coop,'shop_front':shop_front,
					'custom':custom_house,'gable':gable,'storeys':storeys,'roof_y':roof_y})
			x+=w+rng.randf_range(1.2,3.4)
			n+=1
	if _row_window_proposals>0:
		print("DEEP_WINDOWS kind 2 inserted ",_row_window_inserted," of ",_row_window_proposals)
	if village_ok: print("HARBOUR_VILLAGE ",hillside.finish(self))
	var yard_arrays:Array=masonry.commit_to_arrays()
	if not yard_arrays.is_empty() and yard_arrays[Mesh.ARRAY_VERTEX]!=null and not yard_arrays[Mesh.ARRAY_VERTEX].is_empty():
		Timber.put(self,masonry,RockKitScan.stone_material(Color("8b877c"),-60.0,.0,.0,'concrete_wall_007',.8)).name='VillageYards'
	var lane_arrays:Array=lanes.commit_to_arrays()
	if not lane_arrays.is_empty() and lane_arrays[Mesh.ARRAY_VERTEX]!=null and not lane_arrays[Mesh.ARRAY_VERTEX].is_empty():
		Timber.put(self,lanes,Harbour.wall(Color('8f8c84'),.75)).name='VillageLanes'
	for i in 5: _house_put(sets[i],Harbour.plaster(Color(walls[i]).darkened(.20)),surface('corrugated_iron_02',.6,Color(roofs[i%4])),null,i)
	if front887!=null:
		for k:int in front_sets:
			var t:Dictionary=front_sets[k]
			# Old opaque base/sill stain cards are excluded from these three lots only.
			t.erase("arch_stain")
			_house_put(t,front887.plain_wall(200+k),surface('corrugated_iron_02',.6,Color(roofs[k%4])),front887.plain_band(),k)
		front887.finish(self)
	var posts:=Mesher.surface()
	var wires:=Mesher.surface()
	for i in 6:
		var at:=Vector3(-6+i*9,height(-6+i*9,45.6),45.6)
		var to:=Vector3(-6+(i+1)*9,height(-6+(i+1)*9,45.6),45.6) if i<5 else Vector3.INF
		Harbour.pole(self,posts,wires,at,PI*.5,8.6,to,i)
		solid(at+Vector3(0,2,0),Vector3(.35,4,.35))
	Timber.put(self,posts,Harbour.wall(Color('5d5b56'),.6))
	Timber.put(self,wires,paint('2d2f31',.5,.4))
	_place_village_life()

func village():
	if scanned:
		_village_scan()
		_gardens()
		return
	# Low concrete houses with coloured metal roofs, as on the east coast.
	var walls=['efece4','e8e2d2','dfe6e8','f1e9dc','e6e1d7']
	var roofs=['3f6f9f','c0612f','2f7d6a','8a2f2f','3f6f9f','5f8a3a']
	var k=0
	for row in 3:
		for col in 6:
			var x=-2+col*8.0+_build_randf_range(-1,1)+row*2.5
			var z=48+row*9.0+_build_randf_range(-1,1)
			if x>EAST_X+2: continue
			var w=_build_randf_range(5,7)
			var d=_build_randf_range(4.5,6)
			var h=_build_randf_range(2.6,3.4)*(2 if (k%5==2) else 1)
			var y=height(x,z)
			var body=slab(Transform3D(Basis(Vector3.UP,_build_randf_range(-.05,.05)),Vector3(x,y+h*.5,z)),Vector3(w,h,d),paint(walls[k%walls.size()],.85))
			var roof=surface('corrugated_iron_02',.6,Color(roofs[k%roofs.size()]))
			if scanned: roof=surface('corrugated_iron_02',.6,Color(roofs[k%roofs.size()]).lightened(.3))
			for side in [-1.0,1.0]:
				slab(Transform3D(Basis(Vector3.RIGHT,side*.38),Vector3(x,y+h+.55,z+side*d*.25)),Vector3(w+.5,.08,d*.56),roof,false)
			var window=BoxMesh.new()
			window.size=Vector3(1.0,.8,.05)
			for wx in [-w*.25,w*.25]:
				draw_mesh(self,window,Vector3(x+wx,y+h*.55,z-d*.5-.02),paint('2a3439',.2,.2))
			k+=1
	for i in 6:
		scenery('modular_electricity_poles',Vector3(-6+i*9,height(-6+i*9,44.5),44.5),8.5,0,150)

## Persimmons, fig and hedge that people have let grow between their walls.
func _gardens()->void:
	var rng:=RandomNumberGenerator.new();rng.seed=60117
	for lot:Rect2 in _lots:
		if lot.position.y<44.0: continue
		for corner:Vector2 in [Vector2(lot.position.x-.1,lot.position.y+.5),Vector2(lot.end.x+.1,lot.position.y+.9),Vector2(lot.position.x-.2,lot.end.y-.4),Vector2(lot.end.x+.2,lot.end.y-.6)]:
			if rng.randf()<.38: continue
			var clear:=true
			for other:Rect2 in _lots:
				if other!=lot and other.grow(-.9).has_point(corner): clear=false
			if not clear: continue
			var id:String=['shrub_01','shrub_02','shrub_03','shrub_04'][rng.randi()%4]
			scenery(id,Vector3(corner.x,height(corner.x,corner.y),corner.y),rng.randf_range(1.5,3.4),rng.randf()*TAU,130.0)

# The shore root is the real bed contour, not the planting trace zs().
func _strand_root(x:float)->float:
	var datum:=zs(x)+_east_shore(x)
	var lo:=datum-8.0;var hi:=datum+8.0
	for k in 16:
		var mid:float=(lo+hi)*.5
		if _bed_distance(x,mid)>0.0: hi=mid
		else: lo=mid
	return (lo+hi)*.5

func _strand_foam_arrays(x0:float,x1:float)->Array:
	var v:=PackedVector3Array();var uv:=PackedVector2Array();var idx:=PackedInt32Array()
	var cols:=ceili((x1-x0)/.5)+1;var rows:=29
	for i in cols:
		var u:=float(i)/float(cols-1)
		var x:=lerpf(x0,x1,u);var z0:=_strand_root(x)
		for j in rows:
			var t:=float(j)/float(rows-1);var z:=z0+lerpf(-4.0,3.0,t)
			v.append(Vector3(x,drawn_height(x,z),z));uv.append(Vector2(u,t))
			if i>0 and j>0:
				var d:=i*rows+j;var a:=d-rows-1;var b:=d-1;var c:=d-rows
				idx.append_array(PackedInt32Array([a,b,d,a,d,c]))
	var ar:=[];ar.resize(Mesh.ARRAY_MAX);ar[Mesh.ARRAY_VERTEX]=v;ar[Mesh.ARRAY_TEX_UV]=uv;ar[Mesh.ARRAY_INDEX]=idx
	return ar

## Validate the exact format before handing a decoded part to ArrayMesh. The
## sort runs on a packed copy (never the stored triangle order).
static func _strand_foam_valid(ar:Variant,cols:int)->bool:
	if not ar is Array or ar.size()!=Mesh.ARRAY_MAX or cols<2: return false
	if not ar[Mesh.ARRAY_VERTEX] is PackedVector3Array or not ar[Mesh.ARRAY_TEX_UV] is PackedVector2Array or not ar[Mesh.ARRAY_INDEX] is PackedInt32Array: return false
	for channel in Mesh.ARRAY_MAX:
		if channel not in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_TEX_UV,Mesh.ARRAY_INDEX] and ar[channel]!=null: return false
	var points:PackedVector3Array=ar[Mesh.ARRAY_VERTEX]
	var uv:PackedVector2Array=ar[Mesh.ARRAY_TEX_UV]
	var order:PackedInt32Array=ar[Mesh.ARRAY_INDEX]
	if points.size()!=cols*29 or uv.size()!=points.size() or order.size()!=(cols-1)*28*6: return false
	var sorted:=order.duplicate();sorted.sort()
	if sorted[0]<0 or sorted[sorted.size()-1]>=points.size(): return false
	for point:Vector3 in points:
		if not point.is_finite(): return false
	for coord:Vector2 in uv:
		if not coord.is_finite(): return false
	return true

## The swash follows the drawn relief, including any soil grid. Keep only
## its immutable geometry; the material and two mesh instances remain live.
func _strand_foam_mesh(x0:float,x1:float)->ArrayMesh:
	var stamp:=[x0,x1,_woods_stamp()]
	var make:=func()->Dictionary:
		return {'stamp':stamp,'arrays':_strand_foam_arrays(x0,x1)}
	var part:Variant=keep('harbour_strand_foam',make)
	var ar:Variant=part.get('arrays') if part is Dictionary and part.get('stamp')==stamp else null
	var cols:=ceili((x1-x0)/.5)+1
	if not _strand_foam_valid(ar,cols):
		ar=_strand_foam_arrays(x0,x1)
	var mesh:=ArrayMesh.new();mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,ar)
	return mesh

func _add_strand_foam(x0:float,x1:float,label:String)->void:
	var mat:=shaded('res://maps/Surf.gdshader',{'length_m':x1-x0,'on_swell':1.0,'night_dim':1.0,'foam_open':1.0,'shore_follow':1.0,'shore_swell':.13,'shore_swash':.045})
	var o:MeshInstance3D=draw_mesh(self,_strand_foam_mesh(x0,x1),Vector3.ZERO,mat)
	o.name=label;o.layers=2;o.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;o.extra_cull_margin=.30
	o.set_meta('curved_strand_surf',true)

func beach():
	# Restore the running white lip, shaped to the real shore and wave height.
	# Wet sand is already drawn by the ground; this is transparent foam only.
	if scanned:
		_add_strand_foam(-124.,-12.,'WestStrandFoam')
		_add_strand_foam(66.,142.,'EastStrandFoam')
	# Coastal pine belt (haesongsup) behind the dunes, grass on the dunes.
	var pines=[]
	for i in 1300:
		var x=_build_randf_range(-148,-8)
		var z=_build_randf_range(44,148)
		var bank=z-zs(x)
		if bank<11: continue
		var h=_build_randf_range(7,13)
		var yaw:=_build_randf()*TAU
		if not scanned:pines.append(Transform3D(Basis(Vector3.UP,yaw).scaled(Vector3.ONE*h),Vector3(x,height(x,z)-.3,z)))
	if not scanned: crowns(pines,Vector3(.62,.74,.66),[1,2])
	var hill=[]
	for i in 2400:
		var x=_build_randf_range(-20,148)
		var z=_build_randf_range(74,148)
		if absf(x-54)<10 and z<118: continue
		var yaw:=_build_randf()*TAU
		var h:=_build_randf_range(8,14)
		if not scanned:hill.append(Transform3D(Basis(Vector3.UP,yaw).scaled(Vector3.ONE*h),Vector3(x,height(x,z)-.3,z)))
	if scanned: _woods()
	else: crowns(hill,Vector3(.6,.74,.62))
	var grass=[]
	for i in 2600:
		var x=_build_randf_range(-115,-8)
		var bank=_build_randf_range(5,14)
		var z=zs(x)+bank
		var yaw:=_build_randf()*TAU
		var lean:=_build_randf()*.6
		var h:=_build_randf_range(.25,.6)
		if not scanned:grass.append(Transform3D(Basis(Vector3.UP,yaw)*Basis(Vector3.RIGHT,lean).scaled(Vector3.ONE*h),Vector3(x,height(x,z)+.1,z)))
	_beach_grass(grass,['8d9455','cfc98a',.02,1.3])
	var stone_occupied:Array=[]
	for i in 10:
		var x=_build_randf_range(-100,-14)
		var off:=_build_randf_range(1,6)
		var wide:=_build_randf_range(1.5,3.5)
		var turned:=_build_randf()*TAU
		if scanned:
			# The original ten anchor draws are unchanged; the local seed
			# scatters irregular wet boulders in cross-shore clusters.
			preload('res://maps/photoreal/harbour/HarbourBeachStrata.gd').cluster(self,x,off,wide,turned,i,stone_occupied)
		else: scenery(['coast_rocks_01','rock_07','rock_09'][i%3],Vector3(x,-.2,zs(x)-off),wide,turned,140)
	if scanned:
		preload('res://maps/photoreal/harbour/HarbourBeachStrata.gd').crest_groups(self,stone_occupied)
		preload('res://maps/photoreal/harbour/HarbourWrack.gd').lay(self)
	# Reeds along the stream mouth.
	var mouth=[]
	for i in 900:
		var z=_build_randf_range(36,110)
		var side=-1.0 if i%2 else 1.0
		var x=54+side*(5.5+1.5*sin(z*.05)+_build_randf_range(-.3,1.8))
		var yaw:=_build_randf()*TAU
		var lean:=_build_randf()*.4
		var h:=_build_randf_range(.6,1.4)
		if not scanned:mouth.append(Transform3D(Basis(Vector3.UP,yaw)*Basis(Vector3.RIGHT,lean).scaled(Vector3.ONE*h),Vector3(x,height(x,z)+.4,z)))
	_beach_grass(mouth,['7b8a4a','c2bd7c',.026,1.0])

## The coast pines behind the dunes and the mixed wood on the hill, thinner and
## coarser the further off they stand.
## The ground the village's houses stand on (x, z), kept clear of trees.
var _lots:Array[Rect2]=[]
func _built_on(x:float,z:float)->bool:
	for lot in _lots:
		if lot.has_point(Vector2(x,z)): return true
	return false

## The layouts depend on the current village lots, the drawn relief grid and
## the noise settings. The source key guards code; these are runtime inputs.
func _woods_stamp()->String:
	var soil:Array=[]
	if _soil!=null:soil=[_soil._row,_soil._step,_soil._half,_soil._heights]
	var settings:Array=[]
	for p:Dictionary in noise.get_property_list():
		if int(p.usage)&PROPERTY_USAGE_STORAGE:
			var value:Variant=noise.get(p.name)
			if not value is Object:settings.append([p.name,value])
	var h:=HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	h.update(var_to_bytes([_lots,_ground_step,_ground_half,soil,settings,scanned]))
	return h.finish().hex_encode()

func _woods_layout(rng:RandomNumberGenerator)->Dictionary:
	var poses:={'pine_a':[],'pine_b':[],'broad_a':[],'broad_b':[]}
	for i in 1500:
		var x:=rng.randf_range(-146.0,-8.0)
		var bank:=rng.randf_range(11.0,100.0)
		var z:=zs(x)+bank
		if z>146.0 or rng.randf()>lerpf(1.0,.25,smoothstep(14.0,60.0,bank)): continue
		if rng.randf()>lerpf(1.0,.35,smoothstep(60.0,140.0,absf(x))): continue
		# Keep every draw of the original stream, then drop only trees on the
		# footpath or the open sand/beach strip.
		var trail_clear:=_trail_distance(x,z)>=TRAIL_TRUNK_CLEAR
		var on_sand:bool=float(shore(x,z))<13.0 and z<74.0
		var tall:=rng.randf_range(7.5,12.5)
		var lean:=Basis(Vector3(rng.randf_range(.4,1.0),0,rng.randf_range(-.4,.4)).normalized(),rng.randf_range(.02,.16))
		var pine_id:='pine_a' if rng.randf()<.55 else 'pine_b'
		var pine_xf:=Transform3D(lean*Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3(tall*1.2,tall,tall*1.2)),Vector3(x,drawn_height(x,z)-.25,z))
		if trail_clear and not on_sand: poses[pine_id].append(pine_xf)
	# The hill's wood in stands: pine on the ridges and the poor sandy side, oak
	# and hornbeam in the hollows, old crowns over young ones, gaps between.
	for i in 2100:
		var x:=rng.randf_range(-24.0,147.0)
		var z:=rng.randf_range(58.0,147.0)
		if absf(x-STREAM_X)<9.0 and z<118.0: continue
		if x<EAST_X+8.0 and z<104.0 and rng.randf()>.42+.4*smoothstep(88.0,104.0,z): continue
		if x>=EAST_X+8.0 and z<70.0 and rng.randf()>smoothstep(52.0,70.0,z): continue
		var trail_clear:=_trail_distance(x,z)>=TRAIL_TRUNK_CLEAR
		var on_sand:bool=float(shore(x,z))<13.0 and z<74.0
		if _built_on(x,z): continue
		var stand:=noise.get_noise_2d(x*.9+300.0,z*.9)
		if noise.get_noise_2d(x*2.6,z*2.6+90.0)<-.34: continue
		var tall:=lerpf(4.5,13.5,pow(rng.randf(),1.35))*(1.0+.35*stand)
		if x<EAST_X+8.0 and z<96.0: tall=minf(tall,rng.randf_range(3.0,5.5))
		var pine:=rng.randf()<smoothstep(-.18,.20,stand+.12*(rng.randf()-.5))
		var wide:=tall*rng.randf_range(1.0,1.45)
		var id:=('pine_a' if rng.randf()<.6 else 'pine_b') if pine else ('broad_a' if rng.randf()<.5 else 'broad_b')
		var lean:=Basis(Vector3(rng.randf()-.5,0,rng.randf()-.5).normalized(),rng.randf_range(0.0,.10))
		var hill_xf:=Transform3D(lean*Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3(wide,tall,wide)),Vector3(x,drawn_height(x,z)-.3,z))
		if trail_clear and not on_sand: poses[id].append(hill_xf)
	# Low understory over the walkable slopes, taller scrub gathered in colonies,
	# and a 1.6 m footpath from the beach up to the village kept clear at eye height.
	var colonies:={}
	var low_n:=0;var tall_n:=0
	for i in 5600:
		var x:=rng.randf_range(-120.0,146.0)
		var z:=rng.randf_range(48.0,140.0)
		if x>-10.0 and x<EAST_X+8.0 and (z<70.0 or _built_on(x,z)): continue
		if absf(x-STREAM_X)<9.0 or z-zs(x)<16.0: continue
		if x>EAST_X+8.0 and z<54.0: continue
		var roll:=rng.randf_range(.7,3.2)
		var tr:=_trail_distance(x,z)
		if tr<0.95: continue
		var colony:=noise.get_noise_2d(x*.17+91.0,z*.17-43.0)
		var mixh:=noise.get_noise_2d(x*7.3+13.0,z*7.3-7.0)*.5+.5
		var tall:float
		if colony>.38:
			if tr<2.1: continue
			tall=lerpf(1.55,2.90,mixh)*(1.0+.25*noise.get_noise_2d(x*3.0,z*3.0))
			var ck:=Vector2i(floori(x/4.2),floori(z/4.2))
			colonies[ck]=int(colonies.get(ck,0))+1
			tall_n+=1
		else:
			tall=lerpf(.45,1.10,mixh)*(0.92+0.08*roll/3.2)
			low_n+=1
		poses['broad_a' if i%2 else 'broad_b'].append(Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3(tall*1.8,tall,tall*1.8)),Vector3(x,drawn_height(x,z)-.12*tall,z)))
	return {'poses':poses,'colonies':colonies,'low':low_n,'tall':tall_n,'rng':rng.state}

func _woods_pebbles(rng:RandomNumberGenerator)->Array:
	var pebbles:=[[],[]]
	for i in 9000:
		var x:=rng.randf_range(-70.0,-4.5)
		var d:=2.2+rng.randfn(0.0,.55)+.7*sin(x*.23) if i%3 else rng.randf_range(.4,9.0)
		var size:=.014+.085*pow(rng.randf(),3.4)
		# Shingle lies in drifts the swash has sorted, with bare sand between.
		if rng.randf()>smoothstep(-.08,.30,noise.get_noise_2d(x*5.5+60.0,d*13.0)): continue
		pebbles[i%2].append(Transform3D(Basis(Vector3(rng.randf()-.5,rng.randf(),rng.randf()-.5).normalized(),rng.randf()*TAU).scaled(Vector3(size*1.3,size*.7,size)),Vector3(x,drawn_height(x,zs(x)+d)+size*.1,zs(x)+d)))
	return pebbles

static func _woods_layout_valid(part:Variant,stamp:String)->bool:
	if not part is Dictionary or part.get('stamp')!=stamp or not part.get('poses') is Dictionary or not part.get('colonies') is Dictionary:
		return false
	if not part.get('low') is int or not part.get('tall') is int or not part.get('rng') is int: return false
	for id:String in ['pine_a','pine_b','broad_a','broad_b']:
		if not part.poses.get(id) is Array: return false
	return true

static func _woods_shingle_valid(part:Variant,stamp:String,seed:int)->bool:
	return part is Dictionary and part.get('stamp')==stamp and part.get('seed')==seed and part.get('rng') is int and part.get('rows') is Array and part.rows.size()==2 and part.rows[0] is Array and part.rows[1] is Array

func _woods()->void:
	var rng:=RandomNumberGenerator.new()
	rng.seed=9021
	var stamp:=_woods_stamp()
	var make:=func()->Dictionary:
		var made:=_woods_layout(rng)
		made.stamp=stamp
		return made
	var layout:Variant=keep('harbour_woods_layout',make)
	if not _woods_layout_valid(layout,stamp):
		rng.seed=9021
		layout=make.call()
	# The branch-clearance and hinterland passes replace dictionary entries.
	# Never let a revisit mutate the kept tree arrays.
	var poses:Dictionary=layout.poses.duplicate(true)
	var colonies:Dictionary=layout.colonies
	var low_n:int=layout.low
	var tall_n:int=layout.tall
	rng.state=layout.rng
	var blocked_colonies:=0
	for ck:Vector2i in colonies:
		if int(colonies[ck])<3: continue
		var cx:=(ck.x+.5)*4.2;var cz:=(ck.y+.5)*4.2
		if _trail_distance(cx,cz)<2.75: continue
		solid(Vector3(cx,drawn_height(cx,cz)+.55,cz),Vector3(3.8,1.1,3.8))
		blocked_colonies+=1
	set_meta('forest_path_report',{'low':low_n,'tall':tall_n,'tall_colonies':colonies.size(),'blocked_colonies':blocked_colonies,'trail_width':1.6})
	set_meta('forest_branch_clear',_turn_trees_off_path(poses))
	# Sea wind and salt: a duller, darker green than the lake's trees. (The odd
	# turning value keeps this place's leaves apart from the shared ones.)
	var trees=load('res://maps/photoreal/ScanTrees.gd')
	for leaf:Array in [['broad_a','aeb88a','7f9a6a',.86],['broad_b','b8b482','8c9a62',.86],['pine_a','b4c89a','8fae86',1.30],['pine_b','bccd9c','96b086',1.30]]:
		for mesh:ArrayMesh in trees.meshes(self,leaf[0],.01):
			for k in mesh.get_surface_count():
				var m:=mesh.surface_get_material(k) as ShaderMaterial
				if m!=null and m.get_shader_parameter('tint_a')==null and m.get_shader_parameter('flare')!=null:
					# Twig bark is much paler than leaf plates; keep the thin branches
					# from floating as chalk lines over the dark crown at night.
					m.set_shader_parameter('night_lift',0.045)
					m.set_shader_parameter('twig_night_w',1.0)
					# The scan's twig surface has collapsed (0..1) UVs, so when it
					# is revealed at arm's length it renders as flat colour. Keep
					# only that thin twig geometry dithered aside; trunk/bough bark
					# stays solid.
					var bark_tex=m.get_shader_parameter('colour')
					if bark_tex is Texture2D and (bark_tex as Texture2D).resource_path.contains('twig_'):
						m.set_shader_parameter('near_fade',1.35)
					# Pines carry thick bare boughs low on the trunk; they read as
					# flat pipes across the eye band. Clear those boughs while
					# keeping the trunk and root flare.
					if leaf[0] in TREE_PRUNE_KINDS:
						m.set_shader_parameter('prune_lo',.75)
						m.set_shader_parameter('prune_hi',3.30)
						m.set_shader_parameter('prune_stub',StemProfile.STUB)
						m.set_shader_parameter('stem_lut',StemProfile.lut(leaf[0]))
				m.set_shader_parameter('backlight_gain',1.30)
				if m==null or m.get_shader_parameter('tint_a')==null: continue
				m.set_shader_parameter('tint_a',Color(leaf[1]))
				m.set_shader_parameter('tint_b',Color(leaf[2]))
				m.set_shader_parameter('gain',leaf[3])
				m.set_shader_parameter('turning',0.0)
				m.set_shader_parameter('night_lift',0.78)
				# Distant crowns dim to dark silhouettes at night; near woods keep
				# their night_lift.
				preload('res://maps/photoreal/harbour/HarbourHinterland.gd').night_far(m)
				# Tall crowns start above the eye; leaf sprays within arm's reach of
				# the eye dither away. Pines align their needle prune with the stem
				# prune so no needles hang from cleared boughs.
				if leaf[0] in TREE_PRUNE_KINDS:
					m.set_shader_parameter('pruned',0.0)
					m.set_shader_parameter('prune_world',3.30)
				else:
					m.set_shader_parameter('pruned',2.35)
				m.set_shader_parameter('near_fade',1.35)
				m.set_shader_parameter('backlight_gain',1.30)
	# Trunks the walker can reach now have physical bodies; far forest is wild.
	var trunk_count:=0
	for id:String in poses:
		for t:Transform3D in poses[id]:
			var tall_t:=t.basis.y.length()
			if tall_t<3.0: continue
			var px:=t.origin.x;var pz:=t.origin.z
			if px<-55.0 or px>48.0 or pz<35.0 or pz>96.0: continue
			if _trail_distance(px,pz)<TRAIL_TRUNK_CLEAR: continue
			solid(Vector3(px,t.origin.y+tall_t*.42,pz),Vector3(.62,minf(tall_t*.8,4.2),.62))
			trunk_count+=1
	set_meta('forest_trunk_colliders',trunk_count)
	preload('res://maps/photoreal/harbour/HarbourHinterland.gd').install(self,poses)
	preload('res://maps/photoreal/harbour/HarbourHinterland.gd').forest_floor(self,poses)
	trees.plant(self,poses,{'broad_a':.01,'broad_b':.01,'pine_a':.01,'pine_b':.01})
	# The tide's line on the sand: shingle, weed-dark pebbles, a few sticks.
	# Upstream forest placement consumed this local RNG stream. On a miss or
	# a different soil/lot stamp, the shingle is generated exactly as before.
	var pebble_seed:=rng.state
	var shingle_make:=func()->Dictionary:
		var rows:=_woods_pebbles(rng)
		return {'stamp':stamp,'seed':pebble_seed,'rows':rows,'rng':rng.state}
	var shingle:Variant=keep('harbour_woods_shingle',shingle_make)
	if not _woods_shingle_valid(shingle,stamp,pebble_seed):
		rng.state=pebble_seed
		shingle=shingle_make.call()
	rng.state=shingle.rng
	var pebbles:Array=shingle.rows
	for k in 2: batch(RockKit.rock(730+k,.10,.04,2,true),pebbles[k],Harbour.wall(Color('3a3733') if k else Color('6f675a'),.2)).visibility_range_end=45.0

## Roll the original grass transforms in beach() so other construction
## (rocks, boats, wildlife) retains exactly the same random sequence.
## The Forward+ plant pass reuses the closed reeds and folded leaf clusters.
func _beach_grass(poses:Array,look_args:Array):
	if not scanned:
		reeds(poses,look_args[0],look_args[1],look_args[2],look_args[3])

func _lay_beach_grass():
	if not scanned: return
	var wetland=load('res://maps/photoreal/Wetland.gd')
	var local:=RandomNumberGenerator.new()
	local.seed=3133743
	var meadow:Array=[]
	var tussocks:Array=[]
	var reedbeds:Array=[]
	# Wind-streaked dry dune mouths on the seaward edge of the pine belt.
	# No cover is added to the surf strip or quay transition.
	for i in 32:
		var cx:=local.randf_range(-112.0,-15.0)
		var dune:=local.randf_range(6.3,12.4)
		for k in local.randi_range(5,10):
			var x:=cx+local.randf_range(-2.4,2.4)
			var d:=dune+local.randf_range(-.6,.6)
			var z:=zs(x)+d
			if x>=-12.0 or z<SURF_TOP+.4 or d<5.8 or _in_clump(x,z): continue
			if on_breakwater(x,z) or drawn_height(x,z)<.45: continue
			var b:=Basis(Vector3.UP,local.randf()*TAU)
			if k%3==0:
				tussocks.append(Transform3D(b.scaled(Vector3.ONE*local.randf_range(.47,.76)),Vector3(x,drawn_height(x,z)-.04,z)))
			else:
				meadow.append(Transform3D(b.scaled(Vector3.ONE*local.randf_range(.45,.78)),Vector3(x,drawn_height(x,z)-.04,z)))
	# Low bank clumps stay close, taller reeds only inland of the harbour
	# apron; leave the river itself as a continuous empty casting channel.
	for side in [-1.0,1.0]:
		for i in 18:
			var centre:=lerpf(43.0,107.0,(float(i)+local.randf()*.8)/18.0)
			for k in local.randi_range(3,7):
				var z:=centre+local.randf_range(-1.15,1.15)
				var d:=local.randf_range(.72,2.5)
				var x:float=STREAM_X+side*(_stream_edge(z)+d)
				if on_breakwater(x,z) or _in_clump(x,z) or shore(x,z)<.70: continue
				var y:=drawn_height(x,z)
				if y<.65: continue
				var f:=local.randf_range(.48,.80)
				var xf:=Transform3D(Basis(Vector3.UP,local.randf()*TAU).scaled(Vector3.ONE*f),Vector3(x,y-.035,z))
				if z>58.0 and d<1.75 and k%3==0:
					reedbeds.append(xf)
				else:
					tussocks.append(xf)
	wetland.batch_cover(self,'grass',meadow,112.0)
	wetland.batch_cover(self,'tussock',tussocks,112.0)
	wetland.batch_cover(self,'reeds_b',reedbeds,106.0)
	for mat in load('res://maps/photoreal/NatureKit.gd').foliage_materials(): windy(mat)

func life():
	flock(Vector3(10,13,-14),26,7,1.25,Color('f3f3f0'),Color('26272a'),5.0)
	flock(Vector3(-30,9,-40),18,4,1.25,Color('f3f3f0'),Color('26272a'),5.4)
	var gulls=flock(Vector3(18,6,ROOT_Z-6),9,3,1.15,Color('f3f3f0'),Color('26272a'),5.8)
	gull_cries(gulls,9.0,26.0,16.0,-5.0)
	emitter('res://maps/audio/surf_quay.ogg',Vector3(-46,.5,zs(-46)),26,2.0,220)
	emitter('res://maps/audio/surf_quay.ogg',Vector3(-88,.5,zs(-88)),26,0.0,220)
	emitter('res://maps/audio/lapping_near.ogg',Vector3(-4,.2,-20),5,-2.0,40)
	emitter('res://maps/audio/rigging.ogg',Vector3(22,2,ROOT_Z-3),7,-2.0,60)
	emitter('res://maps/audio/riffle_near.ogg',Vector3(54,.2,40),8,-8.0,60)
	# Mullet jumping is the harbour's trademark; they show in the basin and outside.
	var spots=PackedVector3Array()
	for p in scan_rise_spots(110,3.0,-1.0):
		if p.distance_to(Vector3(0,0,-16))<60: spots.append(p)
	fish_rises(spots,6.5,.55,Color('8d969a'))
	flag(Vector3(-1.9,DECK+3.6,ROOT_Z-1),PI*.5,Vector2(1.2,.8),Color('2f5f9e'),Color('f4f2ec'),0.0)
	var pole=CylinderMesh.new()
	pole.top_radius=.04
	pole.bottom_radius=.05
	pole.height=3.6
	draw_mesh(self,pole,Vector3(-1.9,DECK+1.8,ROOT_Z-1),paint('d9d6cc',.6))
