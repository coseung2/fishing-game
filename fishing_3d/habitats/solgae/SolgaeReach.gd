extends "res://Reservoir.gd"
## Solgae Bend: a broad outside pool, not a narrow riffle or a recolored reservoir.
## Original terrain/props. Stock licensed project wood/ground/rock surfaces only.
const HABITAT_ID := &"solgae_bend"
const SPAWN := Vector3(0.0,0.67,33.5)
const FRONT := 17.12
const STANCE := Rect2(Vector2(-1.43,17.30),Vector2(2.86,0.88))
const CARDINAL_COS := 0.83646265 # cos(0.58) from the open bank, not camera pitch.
const LANDING_TOP := 0.58
const SOIL := preload("res://nature/forest_floorDiffuse.webp")
const SOIL_N := preload("res://nature/forest_floornor_gl.webp")
const STONE := preload("res://nature/rocky_terrain_02Diffuse.webp")
const STONE_N := preload("res://nature/rocky_terrain_02nor_gl.webp")
const SIGN_FONT := preload("res://Gowun.ttf")

static func shore_at(q: Vector2) -> float:
	var bend := 5.8 * sin((q.y - 25.0) * 0.05)
	return (Vector2((q.x-bend)/31.5,(q.y+14.0)/39.0).length()-1.0)*26.0

static func land_height(q: Vector2) -> float:
	var d := shore_at(q)
	if d < 0.0:
		# Continuous depth grade, with a broad 4.06 m outside pool.
		return -minf(4.06,-d*(0.43+0.44*smoothstep(0.0,4.0,-d)))
	var ridge := maxf(0.0,d-7.5)
	var undulate := 0.20*sin(q.x*0.22+q.y*0.12)+0.37*cos(q.y*0.16-q.x*0.13)
	var ground := minf(d*0.19,1.18)+ridge*(0.19+0.064*sin(q.x*0.079))
	ground += ridge*ridge*0.0017 + undulate*smoothstep(3.0,11.0,d)
	if q.y >= 27.0:
		# The short, dry approach meets the gangway at the exact same floor y.
		var path := (1.0-smoothstep(1.25,3.80,absf(q.x))) * smoothstep(27.0,29.0,q.y)
		var footing := LANDING_TOP - 0.075 * (1.0-smoothstep(29.0,31.0,q.y))
		ground=lerpf(ground,footing,path)
	return ground

func shore(x,z):
	return shore_at(Vector2(x,z))

func height(x,z):
	return land_height(Vector2(x,z))

static func stance_ok(at: Vector3, forward: Vector3, grounded: bool) -> bool:
	var aim := Vector2(forward.x,forward.z)
	return (grounded and at.is_finite() and aim.is_finite()
		and at.y >= 0.54 and at.y <= 0.67 and STANCE.has_point(Vector2(at.x,at.z))
		and aim.length_squared() > 0.95 and aim.normalized().dot(Vector2.UP) >= CARDINAL_COS)

static func target_ok(at: Vector3, aim: Vector3, power: float) -> bool:
	if not is_finite(power) or power < 0.0 or power > 1.0:
		return false
	var flat := Vector2(aim.x,aim.z)
	if not flat.is_finite() or flat.length_squared() < 0.95:
		return false
	var target := Vector2(at.x,at.z)+flat*(14.0+12.0*power)
	var depth := -land_height(target)
	# Exactly the depths of the authored slow-water pool, where the three
	# admitted original species' catalog ranges overlap, not the thin margin.
	return is_finite(depth) and depth >= 3.66 and depth <= 4.18

func _ready():
	_build_ground()
	_build_landing()
	_build_banks()
	atmosphere() # Exactly the inherited single lake mirror and existing play shader.

func _build_ground() -> void:
	const SIDE := 149
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in SIDE:
		for i in SIDE:
			var q := Vector2(i-74,j-74)
			var d := shore_at(q)
			var color := Color("66724c").lerp(Color("92836a"),1.0-smoothstep(0.55,2.35,absf(q.x)))
			color=color.lerp(Color("76695b"),1.0-smoothstep(-2.0,0.8,d))
			color=color.lerp(Color("4d5d55"),smoothstep(8.0,27.0,d))
			var mottling := 0.92+0.08*sin(q.x*0.23+q.y*0.31)*cos(q.y*0.37-q.x*0.145)
			st.set_color(color*mottling)
			st.add_vertex(Vector3(q.x,land_height(q),q.y))
			if i>0 and j>0:
				var n := j*SIDE+i
				for k in [n-SIDE-1,n-SIDE,n,n-SIDE-1,n,n-1]: st.add_index(k)
	st.generate_normals()
	var soil := StandardMaterial3D.new()
	soil.vertex_color_use_as_albedo=true
	soil.albedo_texture=SOIL
	soil.normal_enabled=true
	soil.normal_texture=SOIL_N
	soil.uv1_triplanar=true
	soil.uv1_world_triplanar=true
	soil.uv1_scale=Vector3.ONE*0.27
	soil.roughness=0.96
	var land = draw_mesh(self,st.commit(),Vector3.ZERO,soil)
	land.name="SolgaeCurvingBank"
	land.create_trimesh_collision()

func _landing_block(position: Vector3, size: Vector3, mat: Material, collides := false) -> MeshInstance3D:
	var geo := BoxMesh.new()
	geo.size=size
	if collides: solid(position,size)
	return draw_mesh(self,geo,position,mat)

func _build_landing() -> void:
	var wood := StandardMaterial3D.new()
	wood.albedo_color=Color("aa947a")
	wood.albedo_texture=preload("res://nature/weathered_planksDiffuse.webp")
	wood.normal_enabled=true
	wood.normal_texture=preload("res://nature/weathered_planksnor_gl.webp")
	wood.uv1_triplanar=true
	wood.uv1_world_triplanar=true
	wood.uv1_scale=Vector3(0.25,0.26,0.45)
	wood.roughness=0.88
	var trim := StandardMaterial3D.new()
	trim.albedo_color=Color("404541")
	trim.roughness=0.86
	var deck_end := 21.5
	# Deck faces share an edge, never a coplanar overlap. The rear joins the
	# exact integer terrain row at y=.58, with soil recessed under the planks.
	var path_length := 31.0-deck_end
	_landing_block(Vector3(0.0,LANDING_TOP-0.08,(31.0+deck_end)*0.5),Vector3(2.55,0.16,path_length),wood,true).name="DryGangway"
	_landing_block(Vector3(0.0,LANDING_TOP-0.09,(FRONT+deck_end)*0.5),Vector3(4.48,0.18,deck_end-FRONT),wood,true).name="OpenWaterCantilever"
	for side in [-1.0,1.0]:
		# Visible cantilever beams and braces; no tall edge in the open cast fan.
		_landing_block(Vector3(side*1.91,0.385,20.87),Vector3(0.20,0.14,7.15),trim)
		_landing_block(Vector3(side*1.01,0.24,25.35),Vector3(0.21,1.92,0.22),trim)
		_landing_block(Vector3(side*1.01,0.29,28.36),Vector3(0.21,1.75,0.22),trim)
		_landing_block(Vector3(side*2.30,0.85,20.6),Vector3(0.23,0.57,0.23),trim,true)
	# Only the trail sign needs a post. Anchor that post below the bank
	# without widening its footprint into the gangway or changing its top.
	var post_at := Vector2(-1.49,28.85)
	var post_base := land_height(post_at)-0.09
	var post_top := 2.48
	_landing_block(Vector3(post_at.x,(post_base+post_top)*0.5,post_at.y),
		Vector3(0.10,post_top-post_base,0.14),trim,true)
	# Flush inlay is only a visual stance cue; it changes no collision height.
	var mark := StandardMaterial3D.new()
	mark.albedo_color=Color("c7ad70")
	mark.roughness=0.90
	for z in [17.30,18.18]:
		_landing_block(Vector3(0.0,LANDING_TOP+0.001,z),Vector3(2.86,0.002,0.043),mark)
	var sign := _landing_block(Vector3(-1.5,1.75,28.78),Vector3(0.98,0.41,0.09),wood)
	var caption := Label3D.new()
	caption.font=SIGN_FONT
	caption.font_size=31
	caption.pixel_size=0.0037
	caption.modulate=Color("fff1cd")
	caption.outline_modulate=Color("243632")
	caption.outline_size=6
	caption.text="솔개 물굽이\n낚시 자리 ↓"
	caption.position=Vector3(0.0,0.0,0.051)
	sign.add_child(caption)

func _build_banks() -> void:
	# Only a local seed: adding scenery cannot consume casting/fish RNG.
	var local := RandomNumberGenerator.new()
	local.seed=147070311
	var trunks: Array[Transform3D]=[]
	var leaves_a: Array[Transform3D]=[]
	var leaves_b: Array[Transform3D]=[]
	var boulders: Array[Transform3D]=[]
	for _i in 490:
		var x := local.randf_range(-59.0,59.0)
		var z := local.randf_range(-75.0,54.0)
		var d := shore_at(Vector2(x,z))
		if d<2.2 or (absf(x)<6.0 and z>14.0) or local.randf()>0.41+0.31*sin(z*0.12+x*0.18):
			continue
		var y := land_height(Vector2(x,z))
		var scale_y := local.randf_range(2.55,7.50)
		var at := Vector3(x,y,z)
		var turn := local.randf()*TAU
		var spin := Basis(Vector3.UP,turn)
		trunks.append(Transform3D(spin.scaled(Vector3(0.16,scale_y,0.16)),at+Vector3.UP*(scale_y*0.42)))
		for lobe: int in range(3):
			var shift := Vector3(cos(turn+lobe*2.1),0.0,sin(turn+lobe*2.1))*scale_y*0.22
			var base := at+shift+Vector3.UP*(scale_y*(0.82+0.14*lobe))
			var sp := spin.scaled(Vector3(scale_y*0.44,scale_y*(0.47-0.06*lobe),scale_y*0.34))
			if lobe%2==0: leaves_a.append(Transform3D(sp,base))
			else: leaves_b.append(Transform3D(sp,base))
		if d<13.0:
			var width := 0.14+scale_y*0.035
			solid(at+Vector3.UP*1.0,Vector3(width,2.0,width))
	for _i in 115:
		var x := local.randf_range(-57.0,57.0)
		var z := local.randf_range(-73.0,45.0)
		var d := shore_at(Vector2(x,z))
		if d < 1.75 or d > 15.0 or (z>13.0 and absf(x)<6.0):
			continue
		var h := local.randf_range(0.31,1.20)
		var t := Basis(Vector3.UP,local.randf()*TAU).scaled(Vector3(h,0.47*h,0.82*h))
		boulders.append(Transform3D(t,Vector3(x,land_height(Vector2(x,z))+0.015,z)))
	var trunk := CylinderMesh.new()
	trunk.top_radius=0.42
	trunk.bottom_radius=1.0
	trunk.radial_segments=6
	trunk.rings=0
	var crown := SphereMesh.new()
	crown.radial_segments=8
	crown.rings=4
	var rock := SphereMesh.new()
	rock.radial_segments=6
	rock.rings=3
	var stone := StandardMaterial3D.new()
	stone.albedo_color=Color("777269")
	stone.albedo_texture=STONE
	stone.normal_enabled=true
	stone.normal_texture=STONE_N
	stone.uv1_triplanar=true
	stone.uv1_world_triplanar=true
	stone.roughness=0.95
	if not trunks.is_empty(): batch(trunk,trunks,material("625546"))
	if not leaves_a.is_empty(): batch(crown,leaves_a,material("526758"))
	if not leaves_b.is_empty(): batch(crown,leaves_b,material("738167"))
	if not boulders.is_empty(): batch(rock,boulders,stone)
