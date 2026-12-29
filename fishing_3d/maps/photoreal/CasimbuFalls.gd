extends RefCounted
## A continuous sculpted pedral, limited to the scanned Casimbu view.
## Mesh only: no colliders, height/cast changes, or game RNG.
const FLOW := preload("res://maps/photoreal/CasimbuFalls.gdshader")
const CENTERS := [-9.5,-2.0,4.5,10.5]
const WIDTHS := [.85,2.65,1.45,2.20]
const OFFSETS := [-2.7,-2.25,-1.8,-1.4,-1.0,-.65,-.32,-.09,0.,.14,.30,.52,.78,1.05,1.4,1.8,2.3,2.8]
const CELL := .18

static func lip(x: float, z: float) -> float:
	return z-.18+.45*sin(x*.37+.8)+.13*sin(x*1.63+1.2)+.055*sin(x*4.9)

static func crest(x: float) -> float:
	var h:=.77+.065*sin(x*.58)+.046*sin(x*1.82+.3)+.023*sin(x*5.1)
	for i in CENTERS.size():
		var d:=absf(x-float(CENTERS[i]))
		h-=.085*(1.0-smoothstep(float(WIDTHS[i])*.43,float(WIDTHS[i])*.72+.25,d))
	return clampf(h,.53,.83)

static func toe(x: float) -> float:
	return .115+.024*sin(x*.71+2.0)+.015*sin(x*2.9)

static func section_y(x: float, off: float, bed: float) -> float:
	var high:=crest(x)
	var low:=toe(x)
	var texture:=.024*sin(x*5.7+off*7.2)*sin(off*5.1+.7)+.016*sin(x*11.3-off*3.4)
	var y:=0.0
	if off<-.65:
		y=lerpf(bed-.05,high-.055,smoothstep(-2.7,-.65,off))
	elif off<=0.0:
		y=lerpf(high-.055,high,smoothstep(-.65,0.0,off))
	elif off<1.05:
		# A broken water-cut face with two uneven shelves, never a uniform wall.
		var t:=off/1.05
		var broken:=lerpf(t,smoothstep(.02,.80,t),.58)
		y=lerpf(high,low,broken)+.027*sin(t*PI*4.0+x*.55)*sin(PI*t)
	else:
		y=lerpf(low,bed-.06,smoothstep(1.05,2.8,off))
	return y+texture*(1.0-smoothstep(2.2,2.7,absf(off)))

static func geometry(center: float, fall_z: float, half_width: float, height_at: Callable) -> Dictionary:
	var x0:=-half_width-3.0
	var nx:=ceili(2.0*(half_width+3.0)/CELL)+1
	var dx:=2.0*(half_width+3.0)/(nx-1)
	var nz:=OFFSETS.size()
	var top:=PackedVector3Array()
	for i in nx:
		var x:=x0+dx*i
		for j in nz:
			var off: float=OFFSETS[j]
			var z:=lip(x,fall_z)+off
			var bed:float=height_at.call(center+x,z)
			var y:=section_y(x,off,bed)
			# The complete exposed face sits above the existing sand, including
			# the shallow bank edge. Fade only at the buried rear/toe limits.
			if off>=-.09 and off<=1.4: y=maxf(y,bed+.07)
			# The ledge joins the banks rather than visibly hanging above them.
			y=lerpf(y,bed-.025,smoothstep(half_width+.1,half_width+3.0,absf(x)))
			top.append(Vector3(center+x,y,z))
	var verts:=top.duplicate()
	for p in top:
		var bed:float=height_at.call(p.x,p.z)
		verts.append(Vector3(p.x,minf(bed-.20,p.y-.45),p.z))
	var faces:=PackedInt32Array()
	var count:=top.size()
	for i in nx-1:
		for j in nz-1:
			var a:=i*nz+j
			var b:=(i+1)*nz+j
			var c:=a+1
			var d:=b+1
			faces.append_array([a,b,c,b,d,c,a+count,c+count,b+count,b+count,c+count,d+count])
	var boundary:=PackedInt32Array()
	for i in nx: boundary.append(i*nz)
	for j in range(1,nz): boundary.append((nx-1)*nz+j)
	for i in range(nx-2,-1,-1): boundary.append(i*nz+nz-1)
	for j in range(nz-2,0,-1): boundary.append(j)
	for k in boundary.size():
		var a:=boundary[k]
		var b:=boundary[(k+1)%boundary.size()]
		faces.append_array([b,a,a+count,b,a+count,b+count])
	return {"top":top,"verts":verts,"faces":faces,"x0":center+x0,"dx":dx,"nx":nx,"nz":nz,"center":center,"fall_z":fall_z}

# Exact barycentric heights of the actual triangulated rock mesh; no
# analytic approximation or visual sheet floating over a separate substrate.
static func surface_y(g: Dictionary,x: float,z: float) -> float:
	var nx:int=g.nx
	var nz:int=g.nz
	var top:PackedVector3Array=g.top
	var fx:=clampf((x-float(g.x0))/float(g.dx),0.0,nx-1.000001)
	var i:=floori(fx)
	var tx:=fx-i
	var start:=lerpf(top[i*nz].z,top[(i+1)*nz].z,tx)
	var off:=z-start+float(OFFSETS[0])
	if off<float(OFFSETS[0]) or off>float(OFFSETS[-1]): return -INF
	var j:=0
	while j<nz-2 and off>float(OFFSETS[j+1]): j+=1
	var tz:=clampf(inverse_lerp(float(OFFSETS[j]),float(OFFSETS[j+1]),off),0.0,1.0)
	var a:=top[i*nz+j].y
	var b:=top[(i+1)*nz+j].y
	var c:=top[i*nz+j+1].y
	var d:=top[(i+1)*nz+j+1].y
	if tx+tz<=1.0: return a*(1.0-tx-tz)+b*tx+c*tz
	return d*(tx+tz-1.0)+b*(1.0-tz)+c*(1.0-tx)

static func flows(g: Dictionary) -> Array[Dictionary]:
	var result:Array[Dictionary]=[]
	var center:float=g.center
	var fall_z:float=g.fall_z
	for id in CENTERS.size():
		var width:float=WIDTHS[id]
		var positions:=PackedVector3Array()
		var uv:=PackedVector2Array()
		var uv2:=PackedVector2Array()
		var faces:=PackedInt32Array()
		var rows:=38
		var cols:=12
		var widths:=PackedFloat32Array()
		for j in rows:
			var t:=float(j)/(rows-1)
			var w:=width*(.83+.19*sin(t*PI)+.045*sin(t*TAU*1.2+id))
			widths.append(w)
			# Preserve the four main chute axes from the original scene at the
			# crest, but let actual water follow the scalloped rock face.
			var axis:float=float(CENTERS[id])+.28*sin(t*TAU*.78+id)*sin(PI*t)
			for i in cols:
				var u:=float(i)/(cols-1)
				var lx:=axis+(u-.5)*w
				var x:=center+lx
				var z:=lerpf(fall_z-1.35,lip(lx,fall_z)+2.8,t)
				var rock:=surface_y(g,x,z)
				var y:=maxf(.027,rock+.052+.007*sin(u*PI*3.0+t*8.0+id))
				# Continuous overlap with the existing upper water at y=.78.
				y=maxf(y,lerpf(.802,.0,smoothstep(.03,.36,t)))
				positions.append(Vector3(x,y,z))
				uv.append(Vector2(u,t*4.8))
				uv2.append(Vector2(w,float(id)))
		for j in rows-1:
			for i in cols-1:
				var a:=j*cols+i
				var b:=a+1
				var c:=a+cols
				var d:=c+1
				faces.append_array([a,b,c,b,d,c])
		result.append({"verts":positions,"faces":faces,"uv":uv,"uv2":uv2,"widths":widths,"cols":cols,"rows":rows})
	return result

static func mesh(data: Dictionary) -> ArrayMesh:
	return _tool(data).commit()

## The ledge's arrays, then each chute's water.
static func _all_arrays(world: Node3D, fall_z:float, center:float, half_width:float) -> Array:
	var g:=geometry(center,fall_z,half_width,Callable(world,"height"))
	var out:=[_tool(g).commit_to_arrays()]
	for data in flows(g): out.append(_tool(data).commit_to_arrays())
	return out

static func _surface(arrays: Array) -> ArrayMesh:
	var out:=ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return out

static func _tool(data: Dictionary) -> SurfaceTool:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1 if not data.has("uv") else 0)
	var points:PackedVector3Array=data.verts
	var faces:PackedInt32Array=data.faces
	for id in faces:
		if data.has("uv"):
			st.set_uv(data.uv[id])
			st.set_uv2(data.uv2[id])
		st.add_vertex(points[id])
	st.generate_normals()
	return st

static func add(world: Node3D, fall_z:float, center:float, half_width:float, original: Material) -> void:
	# The falls trial stands this on a bare height field, with nothing to keep.
	var made:Array=world.keep('pedral',_all_arrays.bind(world,fall_z,center,half_width)) if world.has_method('keep') else _all_arrays(world,fall_z,center,half_width)
	var material:=original.duplicate() as Material
	if material is ShaderMaterial:
		# The existing dark_rock scan's albedo/normal/ARM is used verbatim.
		# Higher spray catchment, not a cached shared material mutation.
		material.set_shader_parameter("water_y",.55)
		material.set_shader_parameter("wet_height",.25)
		material.set_shader_parameter("scale",.48)
		material.set_shader_parameter("lap",.02)
	var body:=MeshInstance3D.new()
	body.name="CasimbuPedralContinuous"
	body.mesh=_surface(made[0])
	body.material_override=material
	world.add_child(body)
	var mat:=ShaderMaterial.new()
	mat.shader=FLOW
	mat.render_priority=1
	for i in range(1,made.size()):
		var stream:=MeshInstance3D.new()
		stream.name="CasimbuPedralWater"
		stream.mesh=_surface(made[i])
		stream.material_override=mat
		stream.layers=2
		stream.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		world.add_child(stream)
