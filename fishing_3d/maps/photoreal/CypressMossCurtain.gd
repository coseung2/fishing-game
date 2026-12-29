extends RefCounted
## Moss-only surface replacement. Anchor metadata comes from the unchanged
## grown branch skeleton, including its horizontal contraction. No world RNG.
static func _v(a:Array)->Vector3:
	return Vector3(float(a[0]),float(a[1]),float(a[2]))

static func append(mesh:ArrayMesh,groups:Array,cells:Dictionary,level:int,material:Material)->void:
	attach(mesh, surface(groups,cells,level),material)

static func attach(mesh:ArrayMesh,arrays:Array,material:Material)->void:
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	mesh.surface_set_material(mesh.get_surface_count()-1,material)

## Keyed by host species and LOD. The arrays contain no material or tree pose.
static func surface(groups:Array,cells:Dictionary,level:int)->Array:
	var verts:=PackedVector3Array()
	var normals:=PackedVector3Array()
	var tangents:=PackedFloat32Array()
	var uv:=PackedVector2Array()
	var colors:=PackedColorArray()
	var idx:=PackedInt32Array()
	var rows:int=[5,3,2,2][level]
	var cards:int=[14,10,4,3][level]
	# Far trees carry only every other clump so their total card count falls.
	var active:Array=groups
	if level>=2:
		active=[]
		for gi in groups.size():
			if gi%2==0: active.append(groups[gi])
	for g:Dictionary in active:
		var top:=_v(g.top)
		var axis:=_v(g.axis)
		var r:float=g.radius
		var rng:=RandomNumberGenerator.new()
		rng.seed=int(g.seed)
		for i in 14:
			# Same per-card recipe across LODs; near clumps stack a front and a
			# recessed back layer, far LODs use single-layer cards.
			var layer:int=0 if i<7 else 1
			var a:float=g.angle+TAU*float(i%7)/7.0+rng.randf_range(-.12,.12)
			var side:=Vector3(cos(a),0,sin(a))
			var face:=side.cross(Vector3.UP).normalized()
			var long:=clampf(float(g.length)*rng.randf_range(.62,1.62),.45,2.90)
			var wide:float=clampf(g.width*rng.randf_range(.40,1.80),.12,.62)
			var curl:=rng.randf_range(-.36,.36)
			var depth:float=(rng.randf_range(.02,.07) if layer==0 else -rng.randf_range(.03,.09))
			var offset:=axis*r*rng.randf_range(-.16,.16)+side*r*rng.randf_range(-.06,.06)+face*depth
			var cell:Array=cells['m%d'%rng.randi_range(0,7)]
			var flip:=rng.randf()<.5
			if i>=cards:continue
			# Fewer far cards; a small widening keeps their silhouette.
			if cards<5: wide*=1.45
			var start:=verts.size()
			for j in rows+1:
				var t:=float(j)/float(rows)
				var spread:=smoothstep(0.0,.22,t)
				# Fullest near the bough, then drawn out to a few threads.
				var taper:=lerpf(1.0,.20,pow(smoothstep(.15,1.0,t),.8))
				var width:=lerpf(r*.09,wide*.50,spread)*taper
				for k in 3:
					var s:=float(k-1)
					var bow:=width*(.24*(1.0-absf(s))+curl*sin(t*PI))*spread
					verts.append(top+offset+side*s*width+face*bow-Vector3.UP*long*t)
					var normal:Vector3=(face+side*s*.35+Vector3.UP*.12).normalized()
					normals.append(normal)
					var tangent:Vector3=(side-normal*side.dot(normal)).normalized()
					tangents.append_array(PackedFloat32Array([tangent.x,tangent.y,tangent.z,1.0 if flip else -1.0]))
					uv.append(Vector2(float(cell[0])+float(cell[2])*(.5+.5*s*(-1. if flip else 1.)),float(cell[1])+float(cell[3])*t))
					# Top and interior are occluded, frayed outer ends remain airy.
					var openness:=lerpf(.42,.91,spread)*lerpf(.89,1.,absf(s))
					colors.append(Color(openness,t,float(g.own),1.))
			for j in rows:
				for k in 2:
					var v:=start+j*3+k
					idx.append_array(PackedInt32Array([v,v+1,v+4,v,v+4,v+3]))
	var arrays:=[];arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=verts;arrays[Mesh.ARRAY_NORMAL]=normals
	arrays[Mesh.ARRAY_TANGENT]=tangents;arrays[Mesh.ARRAY_TEX_UV]=uv
	arrays[Mesh.ARRAY_COLOR]=colors;arrays[Mesh.ARRAY_INDEX]=idx
	return arrays
