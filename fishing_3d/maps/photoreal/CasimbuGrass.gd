extends RefCounted
## Preserve the original Casimbu bank pose stream; replace the three broad
## spears in each pose by a real curved scanned leaf patch. No RNG, collision,
## cast, vegetation kit or height changes. CC0 grass_medium_02, already baked
## to 11-clump, two-LOD meshes in tools/scenery/trees/understory.py.
const SCAN := "res://assets/photoreal/understory/"
const SHADER := preload("res://maps/photoreal/CasimbuGrass.gdshader")
const CELL := 10.0
const SPLIT := 16.0
const HALF_OVERLAP := 3.0
const MAX_FOOTPRINT := .56
const GROUND_GAP := .007
const MAX_ROOT_SPREAD := .10
const LIMITS := [90.0,70.0,55.0]
const TINTS := [Color("b5c29e"),Color("c7b88c"),Color("aeb791")]
const STIFFNESS := [1.60,1.45,1.40]
const NAMES := ["PedralMoistTufts","PedralDryBankGrass","PedralGalleryFringe"]
static var _forms: Array = []
static var _read: Array = []

## Mesh coordinates normalized by the near patch height. Mid uses same nominal
## height to reduce silhouette pop; xz clump layout and original UVs retained.
## With a `map` the arrays come from its baked file: reading them off the model
## waits for the renderer.
static func forms(map = null) -> Array:
	var kept: Array = map.keep('grass_forms', _form_arrays) if map != null else []
	if not _forms.is_empty(): return _forms
	for rows: Array in (kept if map != null else _form_arrays()):
		var info: Array = []
		for row: Dictionary in rows:
			var mesh := ArrayMesh.new()
			for a: Array in row.surfaces:
				mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
			info.append({"mesh":mesh,"root_samples":row.root_samples,"vertices":row.vertices,"triangles":row.triangles,"radius":row.radius})
		_forms.append(info)
	return _forms

## [[near, mid] of each variant], each as its surface arrays and measures.
static func _form_arrays() -> Array:
	if not _read.is_empty(): return _read
	var scene: Node = load(SCAN+"grass.glb").instantiate()
	for variant in 3:
		var info:Array = []
		for level in 2:
			var source := scene.find_child("%d_l%d"%[variant,level],true,false) as MeshInstance3D
			assert(source != null)
			var aabb := source.mesh.get_aabb()
			var near_node := scene.find_child("%d_l0"%variant,true,false) as MeshInstance3D
			var scale := maxf(.3,near_node.mesh.get_aabb().end.y)
			# Mid meshes have slightly shorter extremes. Match the height, not
			# the width: existing 11 roots remain in the same patch locations.
			var y_scale := 1.0/maxf(aabb.end.y,.3)
			var surfaces := []
			var root_samples := PackedVector3Array()
			var all_vertices := PackedVector3Array()
			var tris := 0
			var max_radius:=0.0
			for si in source.mesh.get_surface_count():
				var a:Array = source.mesh.surface_get_arrays(si)
				var verts:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
				var normals:PackedVector3Array=a[Mesh.ARRAY_NORMAL]
				var tangents:PackedFloat32Array=a[Mesh.ARRAY_TANGENT]
				for i in verts.size():
					var v:=verts[i]
					verts[i]=Vector3(v.x/scale,v.y*y_scale,v.z/scale)
					all_vertices.append(verts[i])
					max_radius=maxf(max_radius,_radial(verts[i]))
					if v.y < .032: root_samples.append(verts[i])
					if normals.size()>i:
						var normal:=normals[i]
						normals[i]=Vector3(normal.x*scale,normal.y/y_scale,normal.z*scale).normalized()
					if tangents.size()>=4*i+4:
						var t:=Vector3(tangents[4*i]/scale,tangents[4*i+1]*y_scale,tangents[4*i+2]/scale)
						if normals.size()>i: t-=normals[i]*t.dot(normals[i])
						t=t.normalized()
						tangents[4*i]=t.x
						tangents[4*i+1]=t.y
						tangents[4*i+2]=t.z
				a[Mesh.ARRAY_VERTEX]=verts
				a[Mesh.ARRAY_NORMAL]=normals
				if not tangents.is_empty(): a[Mesh.ARRAY_TANGENT]=tangents
				surfaces.append(a)
				tris+=(a[Mesh.ARRAY_INDEX].size() if a[Mesh.ARRAY_INDEX] is PackedInt32Array and not a[Mesh.ARRAY_INDEX].is_empty() else verts.size())/3
			info.append({"surfaces":surfaces,"root_samples":root_samples,"vertices":all_vertices,"triangles":tris,"radius":max_radius})
		_read.append(info)
	scene.free()
	return _read

static func _radial(v: Vector3) -> float:
	return Vector2(v.x,v.z).length()

## Normalized grass geometry is seated on the same ground as the old blade;
## shear the base plane to terrain gradient while keeping leaves upright.
static func seated(map, old_pose: Transform3D, variant: int, band: int) -> Dictionary:
	var old_root:Vector3=old_pose.origin-old_pose.basis.y*.5
	var tall:float=old_pose.basis.y.length()
	var heading:=old_pose.basis.x.normalized()
	var side:=Vector3(-heading.z,0,heading.x)
	var form:Array=forms()[variant]
	var radius:=0.0
	for lod:Dictionary in form: radius=maxf(radius,lod.radius)
	var initial_h:=minf(.76*tall,MAX_FOOTPRINT/maxf(radius,.001))
	var root:=Vector3(old_root.x,map.drawn_height(old_root.x,old_root.z),old_root.z)
	var step:=.20
	var dx:float=(map.drawn_height(root.x+step,root.z)-map.drawn_height(root.x-step,root.z))/(2.0*step)
	var dz:float=(map.drawn_height(root.x,root.z+step)-map.drawn_height(root.x,root.z-step))/(2.0*step)
	# Keep the nominal pose only where its actual root is still outside the
	# waterside kit exclusion. Old tilted centres can differ from the feet.
	if band!=2 and map._in_clump(root.x,root.z): return {"skip":"kit_root"}
	for attempt in 6:
		var width:=initial_h*pow(.78,attempt)
		var u:=heading*width
		var v:=side*width
		u.y=dx*u.x+dz*u.z
		v.y=dx*v.x+dz*v.z
		var basis:=Basis(u,Vector3.UP*tall,v)
		var tf:=Transform3D(basis,root)
		var footprint:=radius*width
		# A disk enclosing every leaf. Worst-case local shore/cx gradient
		# bound 2.5 over the actual z=-36..95 pose range; conservative kit
		# expansion avoids scanning thousands of vertices on map load.
		if Vector2(root.x-map.SHELF.x,root.z-map.SHELF.z).length()-footprint<5.8: continue
		if band!=2 and root.x+2.5*footprint>=map.cx(root.z) and map.shore(root.x,root.z)-2.5*footprint<=3.0:
			var overlaps:=false
			for clump:Vector2 in map._clumps():
				if absf(root.z-clump.x)<clump.y+.6+footprint:
					overlaps=true
					break
			if overlaps: continue
		var low:=INF
		var high:=-INF
		for lod:Dictionary in form:
			for point:Vector3 in lod.root_samples:
				var p:=tf*point
				var gap:float=p.y-map.drawn_height(p.x,p.z)
				low=minf(low,gap)
				high=maxf(high,gap)
		if is_finite(low) and is_finite(high) and high-low<=MAX_ROOT_SPREAD:
			tf.origin.y-=high+GROUND_GAP
			return {"pose":tf,"root":old_root,"variant":variant,"band":band,"radius":radius*width,
				"root_high":-GROUND_GAP,"root_low":low-high-GROUND_GAP,"height":tall}
	return {"skip":"clearance_or_contact"}

static func material(map, band:int) -> ShaderMaterial:
	var m:=ShaderMaterial.new()
	m.shader=SHADER
	m.set_shader_parameter("leaf_color",load(SCAN+"grass_medium_02_color.webp"))
	m.set_shader_parameter("leaf_normal",load(SCAN+"grass_medium_02_normal.webp"))
	m.set_shader_parameter("tint",TINTS[band])
	m.set_shader_parameter("stiffness",STIFFNESS[band])
	return map.windy(m)

## Every pose of every band seated on the ground, skipped ones too.
static func _seat_all(map, bands:Array) -> Array:
	var out:Array=[]
	for band in 3:
		var rows:Array=[]
		for i in bands[band].size():
			rows.append(seated(map,bands[band][i],i%3,band))
		out.append(rows)
	return out

## Returns the measured batch metadata; tests inspect the actual world nodes.
static func install(map, bands:Array) -> Dictionary:
	var results:Dictionary={"source_counts":[],"placed_counts":[],"skipped":{}}
	var construction_state:int=map._construction_rng.state if map._construction_rng!=null else 0
	var motion_state:int=map.motion_rng.state
	forms(map)
	# Seating asks the ground under every root; it draws on no stream.
	var seats:Array=map.keep('grass_seats',func()->Array: return _seat_all(map,bands))
	for band in 3:
		var old:Array=bands[band]
		results.source_counts.append(old.size())
		var groups:Dictionary={}
		var placed:=0
		for row:Dictionary in seats[band]:
			if row.has("skip"):
				results.skipped[row.skip]=int(results.skipped.get(row.skip,0))+1
				continue
			var p:Transform3D=row.pose
			# Preserve every source pose. Split only by potential shoreline reflection.
			# The 2.5 footprint multiplier is the existing conservative shore gradient.
			var reflect:=band==0 or (band==1 and float(map.shore(p.origin.x,p.origin.z))-2.5*float(row.radius)<=3.0)
			var key:=Vector3i(floori(p.origin.x/CELL),int(row.variant)+(3 if reflect else 0),floori(p.origin.z/CELL))
			if not groups.has(key): groups[key]=[]
			groups[key].append(row)
			placed+=1
		results.placed_counts.append(placed)
		var mat:=material(map,band)
		for key:Vector3i in groups:
			var group:Array=groups[key]
			var variant:=key.y%3
			var reflect:=key.y>=3
			for level in 2:
				var info:Dictionary=forms()[variant][level]
				var mm:=MultiMesh.new()
				mm.transform_format=MultiMesh.TRANSFORM_3D
				mm.mesh=info.mesh
				mm.instance_count=group.size()
				var at:=Vector3((key.x+.5)*CELL,0,(key.z+.5)*CELL)
				var bounds:=AABB()
				for i in group.size():
					var tf:Transform3D=group[i].pose
					tf.origin-=at
					mm.set_instance_transform(i,tf)
					var box:AABB=tf*mm.mesh.get_aabb()
					bounds=box if i==0 else bounds.merge(box)
				mm.custom_aabb=bounds.grow(.45)
				var node:=MultiMeshInstance3D.new()
				node.multimesh=mm
				node.material_override=mat
				node.position=at
				node.name="%s_%d_%d_v%d_L%d"%[NAMES[band],key.x,key.z,key.y,level]
				node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				# Main camera sees both layers; the existing mirror sees bit 1 only.
				node.layers=1 if level==1 and reflect else 4
				node.extra_cull_margin=.45
				var centre:=at+bounds.get_center()
				var pad:=.65
				for row:Dictionary in group:
					pad=maxf(pad,centre.distance_to(row.pose.origin)+.65)
				if level==1: node.visibility_range_begin=0.0 if reflect else maxf(0.0,SPLIT-HALF_OVERLAP-pad)
				node.visibility_range_end=(SPLIT+HALF_OVERLAP if level==0 else LIMITS[band])+pad
				node.set_instance_shader_parameter("cover_lod",Vector3(SPLIT,LIMITS[band],-1.0 if level==0 else 1.0))
				node.set_meta("casimbu_grass",{"band":band,"level":level,"triangles":info.triangles,"pad":pad,"centre":centre,"reflecting":reflect and level==1,"rows":group})
				map.add_child(node)
	results["rng_unchanged"]=((map._construction_rng==null or construction_state==map._construction_rng.state) and motion_state==map.motion_rng.state)
	return results
