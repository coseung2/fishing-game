extends RefCounted
## Small infill in the *existing* outer scenery, not a boundary/walk expansion.
## The old flooded cypresses are the water-wood parents. Do not duplicate their
## trunks (the fishing target and wading collision both use the original stand).
const Eco := preload("res://maps/photoreal/Ecotope.gd")
const SEED := 49136087
const MIN_R := 73.0
const MAX_R := 97.0
const CELL := 4.0
const RULES := {
	"water_wood": {"shore_m":[-12.,-1.,1.5], "height_m":[-2.1,-.15,.10], "tree_m":[2.3,6.,1.2], "parent_weight":.7, "cluster_weight":.55},
	"wet_lip": {"shore_m":[-.8,1.2,.9], "height_m":[-.16,.17,.13], "slope_deg":[0.,14.,5.], "cluster_weight":.75},
	"wood_floor": {"shore_m":[4.,26.,4.], "height_m":[.55,5.5,1.], "tree_m":[2.4,5.5,1.2], "slope_deg":[0.,23.,6.], "parent_weight":.85, "cluster_weight":.6},
	"hummock": {"shore_m":[12.,54.,5.], "height_m":[1.4,11.,1.3], "tree_m":[5.,10000.,1.], "slope_deg":[0.,19.,6.], "cluster_weight":.8}
}
const LIMIT := {"water_wood":10, "wet_lip":16, "wood_floor":12, "hummock":10}
const KIND := {"water_wood":"lily", "wet_lip":"sedge", "wood_floor":"fern", "hummock":"herb"}
const GAPS := {"water_wood":2.1, "wet_lip":2.0, "wood_floor":1.55, "hummock":1.6}

## Generated from this map's fixed 1849 construction seed against its real old
## trees and the standing cover already placed by each pass. (x, z, yaw, scale).
## The trial recompiles and verifies every row. Keeping these small text rows
## avoids ~12k candidates per habitat, any forest census, and GPU readbacks
## on a normal visit. The terrain supplies y at load; no new asset or bake.
const LAYOUT := {
	"water_wood": [
		Vector4(-7.590688705, -79.58872986, 0.4172328337, 0.7133409381),
		Vector4(1.546438694, -83.91371155, 2.668471816, 0.8689615726),
		Vector4(-29.53830719, -71.76522064, -2.729693722, 0.7613699436),
		Vector4(-20.44874191, -79.02417755, 2.269951355, 0.912063241),
		Vector4(-5.294131279, -89.81674194, -2.739082636, 0.707685113),
		Vector4(-8.238725662, -85.13980103, 1.100317381, 0.9579921365),
		Vector4(29.86023521, -70.47214508, 2.653270938, 0.7124006152),
		Vector4(28.23124313, -73.13990021, 1.335687415, 0.9183481932),
		Vector4(-4.313162327, -85.81533813, -0.5335372154, 0.9648655653),
		Vector4(-11.77154064, -85.82527924, 1.340005282, 0.8979027271),
	],
	"wet_lip": [
		Vector4(4.420960903, -83.59901428, -0.249827207, 0.6612630486),
		Vector4(-32.54950714, -73.81550598, 2.026656381, 0.7686811686),
		Vector4(12.50922871, -80.24795532, 2.285004427, 0.9475677013),
		Vector4(-35.06393051, -67.52293396, 2.197661626, 0.765781045),
		Vector4(-33.0969429, -71.34745789, -2.040022661, 0.8066378236),
		Vector4(9.916355133, -79.69598389, -2.507587733, 0.9341727495),
		Vector4(6.491195202, -82.20303345, 1.442982188, 0.7778868079),
		Vector4(-10.60618496, -93.02119446, -0.9727900401, 0.8634356856),
		Vector4(15.27850628, -79.01276398, 0.6610817698, 0.7887356877),
		Vector4(32.44978714, -69.41493225, -2.56065254, 0.9006193876),
		Vector4(-15.87700939, -93.47465515, 0.2312501895, 0.7030982971),
		Vector4(31.50701141, -72.39680481, 3.087699889, 0.7098090649),
		Vector4(26.67521095, -74.99629974, 0.06112785474, 0.7355775237),
		Vector4(-19.33009338, -93.27501678, 0.6882581456, 0.6884030104),
		Vector4(-31.78572655, -76.91201782, 1.849434972, 0.9016926885),
		Vector4(-36.18628693, -64.90002441, -2.983788565, 0.8824924827),
	],
	"wood_floor": [
		Vector4(-71.18201447, 32.60052872, -1.087842776, 0.7686035633),
		Vector4(-66.52290344, 37.97392273, 2.359121547, 0.7413650155),
		Vector4(45.80854797, -64.67182922, -2.266306224, 0.7196905017),
		Vector4(81.04616547, -41.0204277, -1.052936856, 0.7628183961),
		Vector4(52.38333511, -77.44717407, -1.278964346, 0.8499724269),
		Vector4(71.70995331, 14.07404995, 0.1902130103, 0.761367023),
		Vector4(-76.3282547, -34.88043976, -0.1365326148, 0.6650434732),
		Vector4(-73.15750885, -62.85818863, -0.6527202786, 0.79493469),
		Vector4(25.64393997, -87.76284027, 1.111694685, 0.8552178144),
		Vector4(73.00967407, 5.810432911, -0.3437927152, 0.6744564772),
		Vector4(74.96490479, 5.873625278, -0.6257722724, 0.7516108155),
		Vector4(-74.46226501, -16.95861626, 0.07109178669, 0.6632750034),
	],
	"hummock": [
		Vector4(-75.21669769, -9.857247353, 1.07262696, 0.8827762604),
		Vector4(23.03772736, 70.35545349, 1.130019056, 0.955673635),
	],
}


## Append to the existing 3D asset/LOD batch; existing transforms retain their
## order, materials, shadows and collision behaviour.
static func dress(world, by:Dictionary, dry_feet:Dictionary, aquatic:bool) -> void:
	var habitats := ["water_wood","wet_lip"] if aquatic else ["wood_floor","hummock"]
	var audit:Variant=world.get_meta(&"cypress_outer_audit",{}) if world.has_meta(&"cypress_outer_audit") else null
	var generated:=[]
	var before_hash:={}
	var initial_state:int=world._construction_rng.state if audit!=null and world._construction_rng!=null else 0
	if audit!=null:
		var scratch:=by.duplicate()
		for h:String in habitats:
			var kind:String=KIND[h]
			scratch[kind]=by[kind].duplicate()
			before_hash[kind]=hash(by[kind])
		_generate(world,scratch,dry_feet,aquatic,generated)
	for h:String in habitats:
		var poses:Array=by[KIND[h]]
		var old:=poses.size()
		for row:Vector4 in LAYOUT[h]:
			var y:=.008 if h=="water_wood" else float(world.drawn_height(row.x,row.y))-.024
			poses.append(Transform3D(Basis(Vector3.UP,row.z).scaled(Vector3.ONE*row.w),Vector3(row.x,y,row.y)))
		if audit!=null:
			var planned:=[]
			for rec:Array in generated:
				if rec[0]==h: planned.append(rec)
			audit[h]={"old":old, "laid":poses.slice(old), "planned":planned,
				"prefix":before_hash[KIND[h]]==hash(poses.slice(0,old)),
				"rng_clean":world._construction_rng!=null and world._construction_rng.state==initial_state}

static func _cell(p:Vector2) -> Vector2i:
	return Vector2i(floori(p.x / CELL), floori(p.y / CELL))

## All indices hold actual feet in x/y, plus radius (not position) in z.
static func _put(index:Dictionary, p:Vector2, radius:=0.) -> void:
	var c := _cell(p)
	if not index.has(c): index[c]=[]
	index[c].append(Vector3(p.x,p.y,radius))

static func _nearest(index:Dictionary, p:Vector2, search:float, from_edge:=false) -> float:
	var best := 10000.
	var c := _cell(p)
	var step := ceili(search / CELL)
	for ix in range(-step,step+1):
		for iz in range(-step,step+1):
			for stem:Vector3 in index.get(c+Vector2i(ix,iz),[]):
				best=minf(best,p.distance_to(Vector2(stem.x,stem.y))-(stem.z if from_edge else 0.))
	return best

## Reference selection against the exact legacy transforms after placement.
## dry_feet is the existing 4 m tree-foot index from CypressLooseRoots.plant().
## Expensive reference compiler, called by the desktop/CI audit only.
static func _generate(world, by:Dictionary, dry_feet:Dictionary, aquatic:bool, accepted:Array) -> void:
	var occupied := {}
	var baseline_n:=0
	for group:Variant in by.values():
		if not group is Array: continue
		for tr:Variant in group:
			if not tr is Transform3D: continue
			var p := Vector2(tr.origin.x,tr.origin.z)
			if p.length_squared() >= (MIN_R-3.)*(MIN_R-3.) and p.length_squared() <= (MAX_R+3.)*(MAX_R+3.):
				_put(occupied,p)
				if p.length()>=MIN_R and p.length()<=MAX_R: baseline_n+=1
	var flooded := {}
	var waters := PackedVector2Array()
	for trunk:Vector3 in world._trunks:
		var point:=Vector2(trunk.x,trunk.z)
		if point.length()<MIN_R-9. or point.length()>MAX_R+9.: continue
		_put(flooded,point,trunk.y)
		waters.append(point)
	var habitats := ["water_wood","wet_lip"] if aquatic else ["wood_floor","hummock"]
	for h:String in habitats:
		var dice:=RandomNumberGenerator.new()
		var salt:=SEED + int(LIMIT[h])*157 + int(KIND[h].length())*673
		dice.seed=salt
		var count:=0
		for attempt in 12000:
			if count>=int(LIMIT[h]): break
			var p:Vector2
			if h=="water_wood":
				if waters.is_empty(): break
				p=waters[dice.randi_range(0,waters.size()-1)]+Vector2.from_angle(dice.randf()*TAU)*dice.randf_range(1.8,7.5)
			elif h=="wet_lip":
				var angle:=dice.randf()*TAU
				p=Vector2(world.CENTER.x,world.CENTER.z)+Vector2.from_angle(angle)*(float(world.radius_at(angle))+dice.randf_range(-1.7,2.1))
			else:
				p=Vector2.from_angle(dice.randf()*TAU)*dice.randf_range(MIN_R,MAX_R)
			if p.length_squared()<MIN_R*MIN_R or p.length_squared()>MAX_R*MAX_R: continue
			var gap:=_nearest(occupied,p,3.)
			if gap<float(GAPS[h]): continue
			var shore:=float(world.shore(p.x,p.y))
			var y:=float(world.drawn_height(p.x,p.y))
			if not aquatic and (shore<2. or y<.20): continue
			var tree:=_nearest(flooded if aquatic else dry_feet,p,8.)
			if _nearest(flooded,p,3.,true)<.8 or _nearest(dry_feet,p,4.,true)<.35: continue
			var dx:=float(world.drawn_height(p.x+.35,p.y))-float(world.drawn_height(p.x-.35,p.y))
			var dz:=float(world.drawn_height(p.x,p.y+.35))-float(world.drawn_height(p.x,p.y-.35))
			var s:={"gap_m":gap,"baseline_n":baseline_n,"shore_m":shore,"height_m":y,"tree_m":tree,"slope_deg":rad_to_deg(atan(Vector2(dx,dz).length()/.7)),"cluster":Eco.cluster_at(p,salt,9.),"parent_density":1.-smoothstep(3.,7.5,tree)}
			if not Eco.accepts(RULES[h],s,dice): continue
			var k:=dice.randf_range(.66,.97)
			var basis:=Basis(Vector3.UP,dice.randf()*TAU).scaled(Vector3.ONE*k)
			var tr:=Transform3D(basis,Vector3(p.x,.008 if h=="water_wood" else y-.024,p.y))
			by[KIND[h]].append(tr)
			_put(occupied,p)
			count+=1
			accepted.append([h,tr,s])
