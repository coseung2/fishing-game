extends RefCounted
## Geometry-only inputs for the Local sight-casting rule. No bites, roster
## changes, fish nodes, or motion RNG are owned here. All locations map-local.
## A point's water_depth_m is total water column; y is the proposed fish depth.

const SHELF_EYE_OFFSET := 1.62
# Standing points are on the main slab, not the underwater terrain below it.
const OBSERVATION_STANCES := [
	Vector3(17.3, .6, 0.0),
	Vector3(16.6, .6, -.7),
	Vector3(16.5, .6, 1.0),
]
# loops in the pool downstream of the no-cast rapids (z<-19), upstream
# of the downstream snags and separated from the moored canoe (13.2,9).
# The adopted species already have catalog IDs and GLB assets; catchability is
# not guaranteed by geometry. Bottom preference is kept as catalog metadata.
const LOOPS := [
	{"species_id":"red_piranha", "model":"red_piranha", "count":6, "center":Vector2(11.2, -2.5), "radius":Vector2(1.05,1.35), "depth_fraction":.38, "period_s":20.0},
	{"species_id":"peacock_bass", "model":"peacock_bass", "count":3, "center":Vector2(9.0, 1.0), "radius":Vector2(1.2,1.4), "depth_fraction":.43, "period_s":27.0},
	{"species_id":"tambaqui", "model":"tambaqui", "count":2, "center":Vector2(7.3, 5.0), "radius":Vector2(1.15,1.3), "depth_fraction":.60, "period_s":36.0},
]
const POINTS_PER_LOOP:=40
const SURFACE_Y:=0.0
const MIN_BOTTOM_CLEARANCE:=.30

static func describe(map: Node3D)->Dictionary:
	var tracks:Array=[]
	var observers:Array=[]
	var catalog:Array=JSON.parse_string(FileAccess.get_file_as_string("res://catalog.json"))
	for stance:Vector3 in OBSERVATION_STANCES:
		observers.append({"feet":stance,"eye":stance+Vector3.UP*SHELF_EYE_OFFSET})
	for spec:Dictionary in LOOPS:
		var route:=PackedVector3Array()
		var depths:=PackedFloat32Array()
		var width_clearance:=PackedFloat32Array()
		for i in POINTS_PER_LOOP:
			var t:float=TAU*float(i)/POINTS_PER_LOOP
			var p:Vector2=spec.center+Vector2(cos(t),sin(t))*spec.radius
			var depth:float=SURFACE_Y-map.height(p.x,p.y)
			var draw_depth:float=clampf(depth*float(spec.depth_fraction),.22,maxf(.22,depth-MIN_BOTTOM_CLEARANCE))
			route.append(Vector3(p.x,SURFACE_Y-draw_depth,p.y))
			depths.append(depth)
			width_clearance.append(-map.shore(p.x,p.y))
		var source:Dictionary={}
		for row:Dictionary in catalog:
			if row.get("species_id")==spec.species_id:
				source=row
				break
		tracks.append({
			"species_id":spec.species_id, "model_path":"res://catch/models/%s.glb"%spec.model,
			"count":int(spec.count), "loop_points":route, "water_depth_m":depths,
			"shore_clearance_m":width_clearance, "period_s":float(spec.period_s),
			"catalog_depth_min_m":source.get("depth_min",0.0),
			"catalog_depth_max_m":source.get("depth_max",0.0),
			"catalog_nominal_cm":source.get("nominal_cm",0),
		})
	return {"kind":"sight_cast", "observation_stances":observers,
		"fish_tracks":tracks,"water_surface_y":SURFACE_Y,
		"geometry_only":true,"rule_owner":"Local; trajectories are suggestions, not live fish"}
