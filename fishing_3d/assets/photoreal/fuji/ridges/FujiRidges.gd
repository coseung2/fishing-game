extends RefCounted
## Distant Kawaguchiko relief for Fuji Lake only. Never writes playable heights,
## collision, weather, water or the real existing summit. Built off the scene tree.
const TREES := preload("res://maps/photoreal/ScanTrees.gd")
const SCAN := preload("res://maps/Fidelity.gd")
const SHADER := preload("res://assets/photoreal/fuji/ridges/FujiForestSlope.gdshader")
const DIR := "res://assets/photoreal/fuji/ridges/"
const N := 512
const SECTORS := 16
const EDGE := 121.0
const SEA_LEVEL := 831.0
const SCALE := .142
const OFF := [-2,0,3,6,10,15,21,28,36,45,54,64,75,86,98,111,124,138,153,170,188,207,227,
	249,273,299,327,357,389,423,459,497,537,579,624,672,723,777,835,897,964,1036,1113,1195,1283]
const SEED_VALUE := 48927

## Call after the original fuji() and instead of the three legacy ridge strips.
## If an input is unavailable, leave the world untouched so the caller can fall back.
static func build(world) -> bool:
	if not world.scanned or not TREES.ready(): return false
	if not ResourceLoader.exists(TREES.DIR + "broad_a.glb") or not ResourceLoader.exists(DIR + "kawaguchi_relief.png") or not ResourceLoader.exists(DIR + "stand_microrelief.webp"): return false
	var image := load(DIR + "kawaguchi_relief.png") as Image
	var field := load(DIR + "stand_microrelief.webp") as Texture2D
	var leaves := SCAN.scan("forest_leaves_02")
	if image == null or field == null or leaves.is_empty(): return false
	if image.get_width() != N or image.get_height() != OFF.size() or image.get_format() != Image.FORMAT_RGBA8:
		push_error("Fuji ridge DEM was not imported as a lossless RGBA Image; the mountain is untouched.")
		return false
	var data := shape(world, image)
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.set_shader_parameter("stand", field)
	mat.set_shader_parameter("litter", leaves.albedo)
	mat.set_shader_parameter("litter_arm", leaves.arm)
	mat.set_shader_parameter("haze_colour", world.haze_color)
	var group := Node3D.new()
	group.name = "KawaguchikoHillCountry"
	_land(group, data, mat)
	var forest := _groves(world, group, _stand_poses(world,data))
	group.set_meta("ridge_tree_counts", forest)
	group.set_meta("ridge_surface_triangles", N * (OFF.size()-1) * 2)
	world.add_child(group)
	world.view_far = maxf(world.view_far, 1650.0)
	return true

## A closed, angularly wrapped row (not strips facing the observer). The first
## two metres overlap under the existing bank. Beyond it, the map's shoreline
## continues where absent from the square ground, before blending to the survey.
static func shape(world, image: Image) -> Dictionary:
	var raw := image.get_data()
	var pts := PackedVector3Array()
	var normals := PackedVector3Array()
	var cols := PackedColorArray()
	var n := N * OFF.size()
	pts.resize(n)
	normals.resize(n)
	cols.resize(n)
	for i in N:
		var angle := TAU * float(i) / N
		var dx := sin(angle)
		var dz := -cos(angle)
		var rim := EDGE / maxf(absf(dx), absf(dz))
		var rim_h := float(world.height(rim*dx,rim*dz))
		for j in OFF.size():
			var k := j*N+i
			var out := float(OFF[j])
			var radius := rim + out
			var x := radius*dx
			var z := radius*dz
			var raw_m := float(256*int(raw[4*k])+int(raw[4*k+1])) * .1
			var habitat := raw[4*k+2] / 255.0
			var grade := raw[4*k+3] / 255.0
			# Basins lower than the game's lake are part of Yamanashi's
			# wider drainage, not another mesh crossing the game's water.
			var lowland := 1.1+2.2*habitat
			var h := maxf(lowland,(raw_m-SEA_LEVEL)*SCALE)
			var shore_dist := 100.0
			if out < 110.0:
				shore_dist = float(world.shore(x,z))
				var mapped := float(world.height(x,z))
				if out < 0.0:
					h = mapped + out*.42
				else:
					# Underwater until the authored opposite shore. Cap the
					# extrapolated edge to avoid making a fake wall/raised ring.
					var join := minf(mapped, maxf(rim_h,0.0) + out*.085 + 1.4)
					var on_land := smoothstep(1.0,22.0,shore_dist)
					h = lerpf(join,h,smoothstep(1.0,100.0,out)*on_land)
			# Local hill-country microrelief only. Preserve surveyed macro shape,
			# join and lakebed. Root interpolation consumes this same field.
			var ridge_detail := .84*sin(x*.112+sin(z*.081)*1.4)+.52*sin(z*.173-x*.058)+.21*cos(x*.28+z*.235)
			h += ridge_detail*smoothstep(18.0,62.0,out)*smoothstep(1.0,7.0,h)*smoothstep(2.0,13.0,shore_dist)*(1.0-smoothstep(420.0,850.0,out))
			pts[k] = Vector3(x,h,z)
			cols[k] = Color(habitat, grade, smoothstep(.8,16.0,shore_dist),1.0)
	for j in OFF.size():
		for i in N:
			var cj := j*N
			var tangent := pts[cj+(i+1)%N]-pts[cj+(i+N-1)%N]
			var outward := pts[mini(j+1,OFF.size()-1)*N+i]-pts[maxi(j-1,0)*N+i]
			normals[cj+i]=tangent.cross(outward).normalized()
	return {"points":pts, "normals":normals, "colours":cols}

static func _land(parent: Node3D, d: Dictionary, material: Material) -> void:
	var width := N/SECTORS + 1
	for section in SECTORS:
		var points := PackedVector3Array()
		var normals := PackedVector3Array()
		var colours := PackedColorArray()
		var ids := PackedInt32Array()
		for j in OFF.size():
			for local in width:
				var k := j*N+(section*(width-1)+local)%N
				points.append(d.points[k])
				normals.append(d.normals[k])
				colours.append(d.colours[k])
				if j == OFF.size()-1 or local == width-1: continue
				var a := j*width+local
				# Godot's front face is clockwise. Top normals point upward.
				ids.append_array([a,a+width,a+1,a+1,a+width,a+width+1])
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX]=points
		arrays[Mesh.ARRAY_NORMAL]=normals
		arrays[Mesh.ARRAY_COLOR]=colours
		arrays[Mesh.ARRAY_INDEX]=ids
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		var land := MeshInstance3D.new()
		land.name = "FujiCatchment%02d" % section
		land.mesh = mesh
		land.material_override = material
		land.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(land)

## Interpolate the actual rendered triangle, never an unrelated analytic
## height estimate. This also handles diagonals near a cardinal/corner ray.
static func _root_at(d: Dictionary, angle: float, out: float) -> Array:
	var a := fposmod(angle,TAU)*N/TAU
	var i := floori(a)%N
	var u := a - floorf(a)
	var j := clampi(OFF.bsearch(out)-1,0,OFF.size()-2)
	var v := clampf((out-float(OFF[j]))/float(OFF[j+1]-OFF[j]),0.0,1.0)
	var p:int=j*N+i
	var q:int=j*N+(i+1)%N
	var r:int=p+N
	var s:int=q+N
	var ind: Array
	var w: Vector3
	if u+v<=1.0:
		ind=[p,q,r]
		w=Vector3(1.0-u-v,u,v)
	else:
		ind=[s,r,q]
		w=Vector3(u+v-1.0,1.0-u,1.0-v)
	var pos:Vector3=d.points[ind[0]]*w.x+d.points[ind[1]]*w.y+d.points[ind[2]]*w.z
	var habitat:float=d.colours[ind[0]].r*w.x+d.colours[ind[1]].r*w.y+d.colours[ind[2]].r*w.z
	return [pos,habitat]

## far_rows/plant_far in ScanTrees cut the farthest ridge meshes from the
## mirror by design. Here these silhouettes are the subject of the water
## shot: batch the same scan meshes ourselves and let *both* cameras see
## the same selected trees. Static, non-colliding, beyond the 72m shadow map.
static func _base_stand_poses(world, data: Dictionary) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED_VALUE
	var poses := {}
	var offset := 2.5
	while offset < 370.0:
		var spacing := lerpf(6.9,14.2,smoothstep(15.0,260.0,offset))
		var around := roundi(TAU*(EDGE*1.13+offset)/spacing)
		var phase := rng.randf()
		for i in around:
			var angle := (i+phase+rng.randf_range(-.42,.42))*TAU/around
			var root := _root_at(data, angle, offset+(rng.randf_range(-.48,.48)+.37*sin(angle*11.7+offset*.13))*spacing)
			var at: Vector3=root[0]
			if at.y<.65 or (offset<85 and float(world.shore(at.x,at.z))<1.8): continue
			var front := smoothstep(-.62,.62,cos(angle))
			var copse := sin(at.x*.103+at.z*.043)*.43 + sin(at.z*.057-at.x*.035)*.57
			# Thicken the first visible right-hand hillside in irregular
			# groups, not a continuous line. Use 3 scales and preserve sparse
			# openings. No near/maple assets are changed.
			var right:=smoothstep(-.03,.32,sin(angle))*smoothstep(.12,.56,cos(angle))
			var patch:=sin(at.x*.217+sin(at.z*.077)*1.8)*.27
			var density := lerpf(.10,.48,front)*lerpf(.32,1.40,smoothstep(-.75,.60,copse+patch))
			density*=1.0+right*.43*(1.0-smoothstep(105.0,285.0,offset))
			density *= lerpf(1.0,.31,smoothstep(48,245,offset))
			if rng.randf()>density: continue
			var id:String = "broad_a" if rng.randf()<.22+.55*float(root[1]) else "pine_a"
			var level:=2 if Vector2(at.x,at.z).length()<167.0 else 3
			var sector:=floori(fposmod(angle,TAU)*SECTORS/TAU)
			var key:="%s:%d:%d" % [id,level,sector]
			if not poses.has(key): poses[key]=[]
			var tall:=rng.randf_range(4.4,11.7)*lerpf(1.0,.77,smoothstep(75,350,offset))
			var size:=Vector3(rng.randf_range(.87,1.22),1,rng.randf_range(.83,1.14))*tall
			var basis:=Basis(Vector3.UP,rng.randf()*TAU) * Basis.from_scale(size)
			poses[key].append(Transform3D(basis,at-Vector3(0,.16,0)))
		offset+=spacing*(.83+.34*rng.randf())
	return poses

## Additional three-depth opposite-bank woodland. Keep every existing root
## and scan untouched; new placement uses a different private stream.
static func shore_layers(world,data:Dictionary,base:Dictionary) -> Dictionary:
	var rng:=RandomNumberGenerator.new()
	rng.seed=48927083
	var extra:Dictionary={}
	var occupied:Dictionary={}
	var bin_size:=2.5
	for key:String in base:
		for p:Transform3D in base[key]:
			var cell:=Vector2i(floori(p.origin.x/bin_size),floori(p.origin.z/bin_size))
			if not occupied.has(cell):occupied[cell]=[]
			occupied[cell].append(Vector2(p.origin.x,p.origin.z))
	var stats:=[0,0,0]
	var layer_at:Dictionary={}
	for band in 6:
		var layer:=floori(band*.5)
		# Offset from actual shore in metres (not from the square map edge).
		var target:float=[2.9,6.1,9.5,13.5,18.1,23.2][band]
		for i0 in 193:
			if stats[layer]>=180:break
			var i:=floori((i0+1)*.5)*(1 if i0%2==0 else -1)
			# Angular jitter and variable canopy heights avoid a straight hedge.
			var angle:float=(float(i)+rng.randf_range(-.72,.72)+band*.47)*TAU/N
			var wanted:=target+rng.randf_range(-.85,.85)+.75*sin(angle*19.0+band*2.3)
			var selected:=Vector3.INF
			var selected_habitat:=0.5
			var nearest:=2.8
			for offset in range(0,106,2):
				var root:=_root_at(data,angle,float(offset))
				var p:Vector3=root[0]
				if p.y<.65 or p.z> -90.0:continue
				var shore:float=world.shore(p.x,p.z)
				if shore<1.8:continue
				var delta:=absf(shore-wanted)
				if delta<nearest:
					nearest=delta
					selected=p
					selected_habitat=float(root[1])
			if not selected.is_finite():continue
			var p:=Vector2(selected.x,selected.z)
			var cell:=Vector2i(floori(p.x/bin_size),floori(p.y/bin_size))
			var conflict:=false
			for z in range(-1,2):
				for x in range(-1,2):
					for q:Vector2 in occupied.get(cell+Vector2i(x,z),[]):
						if p.distance_to(q)<1.12:conflict=true;break
			if conflict:continue
			var gap:=.5+.34*sin(angle*13.7+layer*1.93)+.13*cos(angle*31.7-layer*.4)
			if rng.randf()>(.94+.06*gap):continue
			var height_m:float=rng.randf_range(4.1,5.9) if layer==0 else (rng.randf_range(8.3,11.0) if layer==1 else rng.randf_range(12.2,15.0))
			# Do not erase the real summit's lower flank/headroom.
			var from_spawn:=Vector2(selected.x+3.,selected.z-12.5).length()
			var max_y:=2.62+from_spawn*tan(deg_to_rad(7.6))
			if absf(angle)<.29:height_m=minf(height_m,max_y-selected.y)
			if height_m<3.8:continue
			var id:String="broad_a" if rng.randf()<.66+.22*selected_habitat else "pine_a"
			var lod:=2 if layer<2 or (layer==2 and rng.randf()<.25) else 3
			var sector:=floori(fposmod(angle,TAU)*SECTORS/TAU)
			var key:="%s:%d:%d"%[id,lod,sector]
			if not extra.has(key):extra[key]=[]
			var width:float=rng.randf_range(1.09,1.39) if layer<2 else rng.randf_range(.99,1.24)
			var basis:=Basis(Vector3.UP,rng.randf()*TAU)*Basis.from_scale(Vector3(width,1.,width*rng.randf_range(.86,1.07))*height_m)
			var planted:=selected-Vector3(0,.16,0)
			extra[key].append(Transform3D(basis,planted))
			layer_at[planted]=layer+1
			if not occupied.has(cell):occupied[cell]=[]
			occupied[cell].append(p)
			stats[layer]+=1
	# Low irregular clumps within the first depth stratum: real short
	# broadleaf scan geometry fills the bare foot beneath taller crowns.
	# The extra L2 cap leaves the complete ridge mesh <=650k triangles.
	var low_count:=0
	for i0 in 193:
		if low_count>=128:break
		var i:=floori((i0+1)*.5)*(1 if i0%2==0 else -1)
		var angle:float=(i+rng.randf_range(-.60,.60)+.31)*TAU/N
		var wanted:=4.0+2.3*(.5+.5*sin(angle*23.0))+rng.randf_range(-.6,.6)
		var selected:=Vector3.INF
		var nearest:=2.6
		for offset in range(0,106,2):
			var root:=_root_at(data,angle,float(offset))
			var p:Vector3=root[0]
			if p.y<.61 or p.z> -90.0:continue
			var shore:float=world.shore(p.x,p.z)
			if shore<1.8:continue
			var delta:=absf(shore-wanted)
			if delta<nearest:
				nearest=delta
				selected=p
		if not selected.is_finite():continue
		var p:=Vector2(selected.x,selected.z)
		var cell:=Vector2i(floori(p.x/bin_size),floori(p.y/bin_size))
		var conflict:=false
		for z in range(-1,2):
			for x in range(-1,2):
				for q:Vector2 in occupied.get(cell+Vector2i(x,z),[]):
					if p.distance_to(q)<.78:conflict=true;break
		if conflict:continue
		var lod:=2 if low_count<75 else 3
		var sector:=floori(fposmod(angle,TAU)*SECTORS/TAU)
		var key:="broad_a:%d:%d"%[lod,sector]
		if not extra.has(key):extra[key]=[]
		var h:=rng.randf_range(2.8,4.1)
		var basis:=Basis(Vector3.UP,rng.randf()*TAU)*Basis.from_scale(Vector3(rng.randf_range(1.21,1.44),1.,rng.randf_range(1.17,1.39))*h)
		var planted:=selected-Vector3(0,.16,0)
		extra[key].append(Transform3D(basis,planted))
		layer_at[planted]=1
		if not occupied.has(cell):occupied[cell]=[]
		occupied[cell].append(p)
		low_count+=1
		stats[0]+=1
	return {"poses":extra,"layers":stats,"low_count":low_count,"layer_at":layer_at}

static func _stand_poses(world,data:Dictionary)->Dictionary:
	var base:=_base_stand_poses(world,data)
	var additional:=shore_layers(world,data,base)
	for key:String in additional.poses:
		if not base.has(key):base[key]=[]
		base[key].append_array(additional.poses[key])
	return base

static func _groves(world, parent: Node3D, poses: Dictionary) -> Dictionary:
	var counts := {}
	var sets := {}
	for id:String in ["pine_a","broad_a"]:
		sets[id] = TREES.meshes(world,id,.69 if id=="broad_a" else 0.0)
	for key:String in poses:
		var bits:=key.split(":")
		var scan:Mesh=sets[bits[0]][int(bits[1])]
		var mm:=MultiMesh.new()
		mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.mesh=scan
		mm.instance_count=poses[key].size()
		var unit := 1.0/TREES.height(bits[0])
		var bounds := AABB()
		for i in poses[key].size():
			var t:Transform3D=poses[key][i]
			var placed:=Transform3D(t.basis*unit,t.origin)
			mm.set_instance_transform(i,placed)
			var tree_bounds:=placed*scan.get_aabb()
			bounds=tree_bounds if i==0 else bounds.merge(tree_bounds)
		mm.custom_aabb=bounds.grow(1.5)
		var type:="%s_l%s" % [bits[0],bits[1]]
		counts[type]=int(counts.get(type,0))+mm.instance_count
		var node:=MultiMeshInstance3D.new()
		node.name="KawaguchikoGrove_"+key.replace(":","_")
		node.multimesh=mm
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(node)
	return counts

## Same DEM, normal field, pose, metre-scale, and time-of-day parameters.
## Only this summit instance receives the Fuji-specific material variant.
static func finish_summit(summit:MeshInstance3D) -> void:
	var current:ShaderMaterial=summit.material_override
	if current==null:return
	var params:Dictionary={}
	for key:String in ['hides','haze','air_base','air_top','snow_line','tree_line','autumn','unit_m','ground_air','canopy','forest_tint']:
		params[key]=current.get_shader_parameter(key)
	var material:=ShaderMaterial.new()
	material.shader=preload("res://assets/photoreal/fuji/ridges/FujiSummit.gdshader")
	for key:String in params:
		if params[key]!=null:material.set_shader_parameter(key,params[key])
	summit.material_override=material
