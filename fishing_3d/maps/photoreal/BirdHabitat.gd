extends RefCounted
## Fixed-scale live flocks. Support points are made from the actual scene,
## before a player/camera exists. All state and targets are flock-local.
const Motion = preload("res://maps/photoreal/BirdMotion.gd")
const REACH := 2400.0
const UP := Vector3.UP
const GOLDEN := 2.399963229728653
## Typed hot-path data: no per-frame string-keyed motion/pose lookup.
class Live extends RefCounted:
	var perches:=PackedVector3Array()
	var water:=PackedVector3Array()
	var water_base:=PackedVector3Array()
	var moving:Array[Dictionary]=[]
	var motion:Motion
	var narrow:=false
	var perch_yaws:=PackedFloat32Array()
	var blocked_water:=false
	var foot:=0.0
	var size:=1.0
	var habitat:=0
	var drawn:=Vector3.ZERO


## A surface triangle on the actual mesh, not the centre of its AABB.
## Only used during construction on a bounded selection of hard props.
static func top(mesh: Mesh, xf: Transform3D, under_z := INF) -> Vector3:
	if mesh == null: return Vector3.INF
	var faces := mesh.get_faces()
	var best := Vector3.INF
	var high := -INF
	for i in range(0, faces.size(), 3):
		var a := xf * faces[i]
		var b := xf * faces[i+1]
		var c := xf * faces[i+2]
		var n := (c-a).cross(b-a)
		if n.length_squared() < 0.00000001 or n.normalized().y < .60: continue
		var p := (a+b+c)/3.0
		if p.z > under_z: continue
		if p.y > high:
			high = p.y
			best = p
	return best

## Candidates on an actual batch. Metadata retains authored transforms even
## under the headless Dummy renderer. Sample at most eight poses per batch.
static func batch_tops(world, node: MultiMeshInstance3D, kind: String, limit := 8, parent:Node3D=null) -> void:
	var laid = node.get_meta(&"laid", [])
	if laid.is_empty(): return
	var stride := maxi(1, ceili(float(laid.size()) / limit))
	var anchor_space:Node3D=world if parent==null else parent
	var local: Transform3D = world.within(node, anchor_space)
	for i in range(0, laid.size(), stride):
		var p := top(node.multimesh.mesh, local * laid[i])
		if p.is_finite() and p.y > .18: world.bird_perch(p, kind,anchor_space)

static func foot_height(species: String, size: float, modelled: bool, sea := false) -> float:
	if sea: return .104 * size
	if species == "egret": return (.394 if modelled else .035) * size
	if species == "gull" or species == "crow" or species == "cormorant":
		return (.173 if modelled else .035) * size
	# These species use existing flight-only meshes; do not place on a support
	# unless its body can sit without an invented foot height.
	return .08 * size

static func water_height(size: float, sea := false) -> float:
	return (.015 if sea else .02) * size

static func allows_support(species: String, kind: String) -> bool:
	match species:
		"gull", "crow", "cormorant": return kind in ["rail", "lamp", "rock", "bow", "ground"]
		"egret": return kind in ["ground", "rock"]
		"kite", "vulture", "macaw", "swallow": return kind == "branch"
	return false

static func _safe_land(world, p: Vector3) -> bool:
	var shore: float = world.shore(p.x,p.z)
	if shore < .35 or shore > 3.5: return false
	if p.y < .03 or p.y > 6.0 or world.indoor(p): return false
	for d: Vector2 in [Vector2(.3,0),Vector2(-.3,0),Vector2(0,.3),Vector2(0,-.3)]:
		if absf(float(world.drawn_height(p.x+d.x,p.z+d.y))-p.y) > .10: return false
	return true

static func _safe_water(world, p: Vector3, boats:Array[Transform3D]) -> bool:
	if world.shore(p.x,p.z) > -2.5 or world.height(p.x,p.z) > -.6 or world.cast_blocked(p): return false
	for inv:Transform3D in boats:
		var q:=inv*p
		if absf(q.x)<2.4 and absf(q.z)<9.0: return false
	for d: Vector2 in [Vector2(1.0,0),Vector2(-1.0,0),Vector2(0,1.0),Vector2(0,-1.0)]:
		if world.shore(p.x+d.x,p.z+d.y) > -1.5 or world.cast_blocked(p+Vector3(d.x,0,d.y)): return false
	return true

## A deterministic set from world geometry, with no scene-camera access. An
## authored narrow support is assigned to just one bird, not one per flock.
## Terrain is sampled over the habitat rather than placed at fishing cameras.
static func on_journey(b: Motion)->bool:
	return b.state==Motion.State.DEPART or b.state==Motion.State.AWAY or b.state==Motion.State.RETURN

static func prepare(world, node: Node3D, centre: Vector3, radius: float,
		species: String, size: float, seeds: Array, modelled: bool, sea := false, sizes:=PackedFloat32Array()) -> Array:
	var xf: Transform3D = world.within(node,world)
	var inv := xf.affine_inverse()
	var middle := xf*centre
	var count := seeds.size()
	var groups:Array[Live]=[]
	for i in count:
		var actual:=sizes[i] if i<sizes.size() else size
		var foot:=foot_height(species,actual,modelled,sea)
		if species=="egret":
			foot=.394*actual if world.place_id=="cypress_bayou" else (.173 if modelled else .035)*actual
		var g:=Live.new()
		g.foot=foot
		g.size=actual
		groups.append(g)
	if count == 0: return groups
	var slot := 0
	var boats:Array[Transform3D]=[]
	for site:Dictionary in world._bird_perches:
		if site.kind=="bow":
			var boat:Transform3D=world.within(site.parent,world)
			boats.append(boat.affine_inverse())
	var air:=0.0
	var air_sites:=PackedVector3Array()
	# Keep high species above the actual local terrain; low river fliers use
	# water-channel points so they do not swoop across the bank in an orbit.
	for k in 24:
		var a:=float(k)*GOLDEN
		var r:=radius*sqrt((k+.5)/24.0)
		var p:=middle+Vector3(cos(a)*r,0,sin(a)*r)
		if species=="swallow" and world.place_id=="casimbu_riffle":
			p.z=middle.z-radius+2.0*radius*(k+.5)/24.0
			p.x=float(world.cx(p.z))+sin(a)*float(world.hw(p.z))*.27
			p.y=float(world.lift(p.z))+1.6+.75*absf(sin(a))
			air_sites.append(inv*p-centre)
		elif species in ["tern","cormorant"] and _safe_water(world,Vector3(p.x,0,p.z),boats):
			p.y=2.8+1.8*absf(sin(a))
			air_sites.append(inv*p-centre)
		elif species in ["kite","vulture","macaw","crow","egret","gull","cormorant"]:
			var margin:=12.0 if species=="macaw" else (6.0 if species in ["kite","vulture"] else 2.0)
			air=maxf(air,float(world.drawn_height(p.x,p.z))+margin-middle.y)
	for site: Dictionary in world._bird_perches:
		if not allows_support(species,site.kind): continue
		var p: Vector3 = world.within(site.parent,world)*site.point
		if Vector2(p.x-middle.x,p.z-middle.z).length() > radius*2.0+18.0: continue
		# Only the nearest compatible flock owns a registered point.
		if not sea:
			var ours := Vector2(p.x-middle.x,p.z-middle.z).length_squared()
			var beaten := false
			for other: Dictionary in world._flocks:
				if other.node == node or not allows_support(other.species,site.kind): continue
				var q: Vector3 = world.within(other.node,world).origin
				if Vector2(p.x-q.x,p.z-q.z).length_squared()+.001 < ours:
					beaten = true
					break
			if beaten: continue
		var g: Live = groups[slot % count]
		var foot:float=g.foot
		var at := inv*(p+UP*foot)-centre
		if g.perches.size() >= 4: continue
		if site.parent != world:
			g.moving.append({"index":g.perches.size(),"parent":site.parent,"point":site.point,"foot":foot})
		g.perches.append(at)
		# The two feet lie along a narrow rail, rather than straddling empty air.
		var yaw:=NAN
		if site.kind=="rail": yaw=PI*.5 if slot%2==0 else -PI*.5
		elif site.kind=="bow":
			var ahead:Vector3=inv.basis*world.within(site.parent,world).basis*Vector3.FORWARD
			yaw=atan2(-ahead.x,-ahead.z)
		g.perch_yaws.append(yaw)
		if site.kind in ["lamp","rail","bow"]: g.narrow=true
		slot += 1
	# Gull rest at water, waders/terns/crows on dry open edges. TidalFlat
	# ground shifts with tide: its separate TidalLife owns ground waders.
	var ground_ok:bool = species in ["egret","crow"] and world.place_id != "tidal_flat"
	var water_ok := species in ["gull","cormorant"]
	if ground_ok or water_ok:
		var wet_slot := 0
		var land_slot := slot
		for k in 72:
			var a := k * GOLDEN
			var r := lerpf(maxf(4.0,radius*.25),radius*1.6+8.0,sqrt((k+.5)/72.0))
			var p := middle+Vector3(cos(a)*r,0,sin(a)*r)
			p.y = 0
			if water_ok and _safe_water(world,p,boats):
				var g: Live = groups[wet_slot % count]
				if g.water.size()<3:
					g.water.append(inv*(p+UP*water_height(g.size,sea))-centre)
					wet_slot+=1
			if ground_ok:
				p.y = world.drawn_height(p.x,p.z)
				if _safe_land(world,p):
					var g: Live = groups[land_slot % count]
					if g.perches.size()<4:
						g.perches.append(inv*(p+UP*float(g.foot))-centre)
						g.perch_yaws.append(NAN)
						land_slot+=1
	# Stagger the first pose as well as later decisions. Each supported flock
	# starts with a minority of birds settled on different real points.
	for i in count:
		var seed: int = seeds[i]
		var g: Live = groups[i]
		var a := fposmod(float(seed)*.0131,TAU)
		var start := Vector3(cos(a)*radius*.65,air+sin(a*2.1)*1.2,sin(a)*radius*.65)
		if not air_sites.is_empty(): start=air_sites[posmod(seed,air_sites.size())]
		if i%3 == 0 and not g.perches.is_empty(): start = g.perches[0]
		elif i%4 == 1 and not g.water.is_empty(): start = g.water[0]
		g.water_base=g.water.duplicate()
		g.motion = Motion.new(seed,species,radius,start,air)
		g.motion.air_sites=air_sites
		if not g.perches.is_empty() and start.is_equal_approx(g.perches[0]) and not is_nan(g.perch_yaws[0]): g.motion.heading=g.perch_yaws[0]
		if g.narrow: g.motion._walk_radius=.012
	return groups

static func _supports(world, node:Node3D, group:Live, centre:Vector3, inv:Transform3D, in_tree:bool)->void:
	# Moving bow supports are live transforms of the same physical object.
	for support: Dictionary in group.moving:
		if is_instance_valid(support.parent) and in_tree and support.parent.is_inside_tree():
			group.perches[support.index] = inv*(support.parent.to_global(support.point)+UP*support.foot)-centre
			if not is_nan(group.perch_yaws[support.index]):
				var ahead:Vector3=inv.basis*support.parent.global_basis*Vector3.FORWARD
				group.perch_yaws[support.index]=atan2(-ahead.x,-ahead.z)
	var b: Motion = group.motion
	# Water is a moving support too. Feed the actual swell to the selected
	# target before landing and through rest; takeoff starts at that same Y.
	if in_tree:
		if group.blocked_water:
			group.blocked_water=false
			for slot in group.water.size():
				if group.water[slot].is_finite(): continue
				var at:=node.to_global(centre+group.water_base[slot])
				if not world.cast_blocked(world.to_local(at)):
					group.water[slot]=group.water_base[slot]
				else: group.blocked_water=true
		if b._water_landing and b._anchor_index>=0 and b._anchor_index<group.water.size():
			var base:Vector3=group.water_base[b._anchor_index]
			var p:=node.to_global(centre+base)
			if world.place_id=="open_sea" and world.cast_blocked(world.to_local(p)):
				group.water[b._anchor_index]=Vector3.INF
				group.blocked_water=true
			else:
				group.water[b._anchor_index]=base+UP*world.swell_at(p.x,p.z)

static func redraw(world, node: Node3D, buffer: PackedFloat32Array, index: int, group: Live,
		centre: Vector3, size: float, dt: float, inv: Transform3D, player: Vector3,
		wind: Vector3, strength: float, in_tree:bool) -> Vector3:
	var b:Motion=group.motion
	if not group.moving.is_empty() or (in_tree and (group.blocked_water or (b._water_landing and b._anchor_index>=0))):
		_supports(world,node,group,centre,inv,in_tree)
	b.step(dt,wind,strength,player-centre if player.is_finite() else Vector3.INF,group.perches,group.water)
	if (b.grounded or (b.state==Motion.State.LAND and b._landing_phase>=1)) and not b._water_landing and b._anchor_index>=0 and b._anchor_index<group.perch_yaws.size():
		var yaw:float=group.perch_yaws[b._anchor_index]
		if not is_nan(yaw): b.heading=lerp_angle(b.heading,yaw,minf(1.0,dt*5.0))
	var at:=centre+b.pos
	group.drawn=at
	var basis := (Basis(UP,b.heading)*Basis(Vector3.FORWARD,b.bank)*Basis(Vector3.RIGHT,b.pitch)).scaled(Vector3.ONE*size)
	# Row-major transform and four existing custom channels. One buffer per
	# flock, no per-bird RenderingServer command.
	var k:=index*16
	buffer[k]=basis.x.x;buffer[k+1]=basis.y.x;buffer[k+2]=basis.z.x;buffer[k+3]=at.x
	buffer[k+4]=basis.x.y;buffer[k+5]=basis.y.y;buffer[k+6]=basis.z.y;buffer[k+7]=at.y
	buffer[k+8]=basis.x.z;buffer[k+9]=basis.y.z;buffer[k+10]=basis.z.z;buffer[k+11]=at.z
	buffer[k+12]=b.flap
	buffer[k+13]=clampf(.5+(b.head+b.preen*.6)*.25,0.0,1.0)
	buffer[k+14]=b.fold
	buffer[k+15]=1.0 if b.state==Motion.State.WALK else 0.0
	return at
