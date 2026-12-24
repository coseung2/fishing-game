extends RefCounted
## Genuine finite visual replacement of the coarse terrain under the
## southern retaining wall. Existing mesh and collision are never touched.
const Bank=preload("res://assets/photoreal/fuji/ground/FujiBank.gd")
const MIN_D:=-1.4
const MAX_D:=2.2
const STEP:=.10
const ALONG:=92
const X_MIN:=Bank.LO-.8
const X_MAX:=Bank.HI+.8
const REACH:=9.2
const ACROSS:=36
const SEGMENTS:=8
const SHADER=preload("res://assets/photoreal/fuji/ground/FujiTerrain.gdshader")

## Same grade polynomial as FujiTerrain.gdshader. shader adds the standard
## near-patch relief separately (which only affects the visual ground).
static func grade(natural:float, x:float, d:float)->float:
	return Bank.grade(natural,x,d)

static func edge_texture(rim:PackedFloat32Array)->ImageTexture:
	# RF: metres, not an 8bit normalized shore mask. Sampling is linear at
	# exact texel centres, matching Bank.edge()'s interpolation.
	return ImageTexture.create_from_image(Image.create_from_data(rim.size(),1,false,Image.FORMAT_RF,rim.to_byte_array()))

static func material_for(original:ShaderMaterial)->ShaderMaterial:
	var out:=ShaderMaterial.new()
	out.shader=SHADER
	# Copy all ordinary source uniforms explicitly. Do not touch shared
	# shader globals or depend on backend reflection (headless returns
	# no shader metadata on some drivers).
	for key:String in ['main_albedo','main_normal','alt_albedo','alt_normal',
		'main_scale','alt_scale','alt_gain','use_arm','tint_saturation','tint_gain',
		'main_arm','alt_arm','wet_level','wet_gloss','wet_edge','wet_breakup',
		'mirror_level','swash','swash_rest','steep','sheen','swell_time']:
		var val=original.get_shader_parameter(key)
		if val!=null:out.set_shader_parameter(key,val)
	return out

## 92 x 36 cells per 9.2m segment. CPU heights are actual mesh interpolation
## for culling and source audit; the vertex shader repeats exact grading
## with the current camera's matching relief. No baked collision or layers.
static func segment_arrays(world,rim:PackedFloat32Array,cell:int)->Array:
	var v:=PackedVector3Array()
	var norm:=PackedVector3Array()
	var graded:=PackedVector3Array()
	var uv:=PackedVector2Array()
	var col:=PackedColorArray()
	var index:=PackedInt32Array()
	for i in ALONG+1:
		var x:=X_MIN+REACH*cell+i*STEP
		var edge:=Bank.edge(rim,x)
		for j in ACROSS+1:
			var d:=MIN_D+j*STEP
			var z:=edge+d
			var h:=float(world.drawn_height(x,z))
			v.append(Vector3(x,h,z))
			graded.append(Vector3(x,grade(h,x,d),z))
			norm.append(Vector3.UP)
			uv.append(Vector2(x,z))
			col.append(world.ground_color(x,z))
	# Compute actual graded surface tangents once on CPU rather than
	# sampling the runtime height textures five times per GPU vertex.
	# Camera-dependent scan relief is small-scale, resolved by PBR normals.
	for i in ALONG+1:
		for j in ACROSS+1:
			var id:=i*(ACROSS+1)+j
			var a:=graded[clampi(i-1,0,ALONG)*(ACROSS+1)+j]
			var b:=graded[clampi(i+1,0,ALONG)*(ACROSS+1)+j]
			var c:=graded[i*(ACROSS+1)+clampi(j-1,0,ACROSS)]
			var d:=graded[i*(ACROSS+1)+clampi(j+1,0,ACROSS)]
			norm[id]=(d-c).cross(b-a).normalized()
	for i in ALONG:
		for j in ACROSS:
			var a:=i*(ACROSS+1)+j
			var b:=a+ACROSS+1
			# Clockwise front faces toward the original ground camera.
			index.append_array([a,b,a+1,b,b+1,a+1])
	var arrays:=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=v
	arrays[Mesh.ARRAY_NORMAL]=norm
	arrays[Mesh.ARRAY_TEX_UV]=uv
	arrays[Mesh.ARRAY_COLOR]=col
	arrays[Mesh.ARRAY_INDEX]=index
	return arrays

static func add(world, land:MeshInstance3D, holder:Node3D, rim:PackedFloat32Array)->Node3D:
	var mat:ShaderMaterial=land.material_override
	mat.set_shader_parameter("fuji_bank_edge",edge_texture(rim))
	var root:=Node3D.new()
	root.name="FujiBankGradedApron"
	holder.add_child(root)
	for i in SEGMENTS:
		var mesh:=ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,segment_arrays(world,rim,i))
		var inst:=MeshInstance3D.new()
		inst.name="ApronReach%d"%i
		inst.mesh=mesh
		inst.material_override=mat
		inst.layers=land.layers
		var bounds:=mesh.get_aabb()
		inst.custom_aabb=AABB(Vector3(bounds.position.x,-3.,bounds.position.z),Vector3(bounds.size.x,6.,bounds.size.z))
		inst.set_instance_shader_parameter("fuji_apron",1.)
		root.add_child(inst)
	mat.set_shader_parameter("fuji_trim",true)
	return root

static func contains(rim:PackedFloat32Array,p:Vector2,pad:=0.) -> bool:
	if p.x<X_MIN-pad or p.x>X_MAX+pad:return false
	var d:=p.y-Bank.edge(rim,p.x)
	return d>=MIN_D-pad and d<=MAX_D+pad
