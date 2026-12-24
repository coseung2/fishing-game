extends RefCounted
## The tread breaks into pockets of leaves, rather than a blur parallel to
## shore. Render-only: keep MapBase.ground_color()/footstep and collider data.
const WIDTH:=121.
const STEP:=1.1
const GRID:=221
const FIELD:=768
static func amount(s:float,x:float,z:float) -> float:
	var slow:=1.56*sin(x*.29+1.17*sin(z*.37))+.83*cos(z*.73+x*.41)
	var worn:=.28*sin(x*1.77-z*1.26)+.14*cos(x*3.6+z*2.45)
	return smoothstep(-1.07,1.02,s-9.58+slow+worn)
static func tint(old:Color,s:float,x:float,z:float) -> Color:
	if z< -3. or s<5.65 or s>13.7:return old
	var fade:=smoothstep(-54.,-47.,x)*(1.-smoothstep(39.,47.,x))
	if fade==0.:return old
	var w:=lerpf(old.a,amount(s,x,z),fade)
	var change:=w-old.a
	return Color(clampf(old.r-.24*change,0.,1.),clampf(old.g-.22*change,0.,1.),clampf(old.b-.31*change,0.,1.),w)
static func dress(w,land:MeshInstance3D,holder:Node3D) -> void:
	var src:=land.mesh.surface_get_arrays(0)
	var cols:PackedColorArray=src[Mesh.ARRAY_COLOR]
	var pts:PackedVector3Array=src[Mesh.ARRAY_VERTEX]
	var normals:PackedVector3Array=src[Mesh.ARRAY_NORMAL]
	if cols.size()!=GRID*GRID:return
	var bytes:=PackedByteArray()
	bytes.resize(cols.size()*4)
	for i in cols.size():bytes.encode_u32(i*4,cols[i].to_abgr32())
	var field:=Image.create_from_data(GRID,GRID,false,Image.FORMAT_RGBA8,bytes)
	field.resize(FIELD,FIELD,Image.INTERPOLATE_BILINEAR)
	# Same normalized domain as ground_shape (texel centres are grid vertices).
	for j in range(374,510):
		var z:=((float(j)+.5)*GRID/FIELD-.5)*STEP-WIDTH
		for i in range(209,537):
			var x:=((float(i)+.5)*GRID/FIELD-.5)*STEP-WIDTH
			var s:=float(w.shore(x,z))
			if s>5.64 and s<13.72:
				field.set_pixel(i,j,tint(field.get_pixel(i,j),s,x,z))
	var tex:ImageTexture=land.material_override.get_shader_parameter("ground_tint")
	if tex!=null:tex.set_image(field)
	# The fine scan rings read the above mask. Beyond their 21 m fade, a very
	# small band of the same original triangles carries the same broken edge.
	# No second whole terrain, and nothing enters the physics space.
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in range(108,145):
		for i in range(60,156):
			var a:=j*GRID+i
			var pt:=pts[a]
			var s:=float(w.shore(pt.x+.55,pt.z+.55))
			if s<4.0 or s>15.3 or pt.z< -3.5:continue
			for idx:int in [a,a+1,a+GRID+1,a,a+GRID+1,a+GRID]:
				var p:=pts[idx]
				var color:=tint(cols[idx],w.shore(p.x,p.z),p.x,p.z)
				st.set_color(color)
				st.set_normal(normals[idx])
				st.set_uv(Vector2(p.x,p.z))
				st.add_vertex(p+Vector3.UP*.0021)
	st.index()
	var n:=MeshInstance3D.new()
	n.name="FujiForestTread"
	n.mesh=st.commit()
	n.material_override=land.material_override
	n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(n)
