extends RefCounted
## The tread breaks into pockets of leaves, rather than a blur parallel to
## shore. Render-only: keep MapBase.ground_color()/footstep and collider data.
const WIDTH:=121.
const STEP:=1.1
const GRID:=221
const FIELD:=768
static func _hash(p:Vector2)->float:
	return fposmod(sin(p.dot(Vector2(127.1,311.7)))*43758.5453,1.)
static func noise(p:Vector2)->float:
	var c:=p.floor()
	var f:=p-c
	f=f*f*(Vector2(3.,3.)-2.*f)
	return lerpf(lerpf(_hash(c),_hash(c+Vector2.RIGHT),f.x),
		lerpf(_hash(c+Vector2.DOWN),_hash(c+Vector2.ONE),f.x),f.y)
static func amount(s:float,x:float,z:float) -> float:
	var p:=Vector2(x,z)
	# A broad irregular woodland floor blends with smaller leaf drifts;
	# no periodic waves, radial semicircle, or a crisp uniform band.
	var slow:float=(noise(p*.24+Vector2(7.6,2.4))-.5)*4.4
	var medium:float=(noise(p*.87+Vector2(1.1,8.2))-.5)*1.4
	var ragged:float=(noise(p*2.6)-.5)*.48
	return smoothstep(-1.25,1.21,s-9.58+slow+medium+ragged)
static func tint(old:Color,s:float,x:float,z:float) -> Color:
	if z< -3. or s<5.65 or s>13.7:return old
	var fade:=smoothstep(-54.,-47.,x)*(1.-smoothstep(39.,47.,x))
	if fade==0.:return old
	var w:=lerpf(old.a,amount(s,x,z),fade)
	var change:=w-old.a
	return Color(clampf(old.r-.16*change,0.,1.),clampf(old.g-.14*change,0.,1.),clampf(old.b-.20*change,0.,1.),w)
static func dress(w,land:MeshInstance3D,_holder:Node3D) -> void:
	var src:=land.mesh.surface_get_arrays(0)
	var cols:PackedColorArray=src[Mesh.ARRAY_COLOR]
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
	# FujiTerrain samples this exact field in its fragment stage on
	# the base land AND the two eye rings. No duplicate near-coplanar
	# overlay risking a semicircular hard mask or flicker at LOD edges.
	land.material_override.set_shader_parameter("fuji_tint_field",true)
