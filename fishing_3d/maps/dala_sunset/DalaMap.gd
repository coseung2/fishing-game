extends "res://maps/MapBase.gd"
const ID := "dala_sunset"
const Geo := preload("res://maps/dala_sunset/geo.gd")
const Sunset := preload("res://maps/dala_sunset/SunsetSky.gdshader")
const Tiles := preload("res://maps/dala_sunset/TiledGround.gd")
# One local body of sea; feet on dry ground have no water-body ID.
const SEA_ID := "dala_sunset/sea"
var geo := Geo.new()
var geo_index := Tiles.index_for(geo.meta)

func geo_coordinate(point: Vector3) -> Dictionary:
	var c := geo_index.from_local(point, "")
	if not geo_index.valid_coordinate(c):
		return {}
	if shore(point.x, point.z) < 0.0 and height(point.x, point.z) < 0.0:
		c.water_body_id = SEA_ID
	return c

# Readback only; never a warp, a walk permission, a cast unlock or a save migration.
func read_geo_coordinate(c: Dictionary) -> Dictionary:
	if not geo_index.valid_coordinate(c):
		return {}
	var local := geo_index.to_local(c, 0.0)
	if geo_coordinate(local).water_body_id != c.water_body_id:
		return {}
	local.y = height(local.x, local.z)
	return {"terrain_point": local, "utm": geo_index.to_utm(c), "tile": geo_index.tile_of(c)}

var static_sky: ShaderMaterial
var environment: Environment

func _enter_tree() -> void:
	place_id = ID
	walk_radius = 449.0 # Shared Walker's safe inscribed circle; full 900m drawn.
	view_far = 7000.0
	look = {"ground":{"main":"forest_ground_04","alt":"dry_river_pebbles","uv":.28,"alt_uv":.42,
		"saturation":.70,"gain":.88,"alt_gain":.91},"shore":{"water":0.0,"wet_rim":.22,"swash":.025},
		"mirror_clip":true,"mirror_width":1280}

func height(x,z):
	return geo.triangle(geo.h,x,z)
func shore(x,z):
	return geo.triangle(geo.s,x,z)
func cast_blocked(target:Vector3)->bool:
	return maxf(absf(target.x),absf(target.z)) > 450.0
func spawn() -> Dictionary:
	var loc: Dictionary = geo.meta.spot
	return {"position":Vector3(loc.x,height(loc.x,loc.z),loc.z),
		"yaw":-deg_to_rad(float(geo.meta.camera.azimuth_deg)),"pitch":float(geo.meta.camera.pitch_rad)}
func reset_point() -> Dictionary:
	# R is the game's "return to the water" action; the approved photo point
	# really is 14m inland. This ordinary walking endpoint is ~4m inland.
	var x:=float(geo.meta.spot.x)
	var z:=float(geo.meta.spot.z)+10.0
	return {"position":Vector3(x,height(x,z),z),"yaw":-deg_to_rad(205.0),"pitch":-.11}
func species_weights() -> Array:
	# No invented local species survey; use the game's existing marine play pool.
	return MapCatalog.find("estuary_breakwater").get("species",[])
func build_travel_sign()->void:
	pass # Isolated pilot; no fictional sign/stake at the photograph's position.
func ground_color(x,z)->Color:
	var d:float=shore(x,z)
	var a:=smoothstep(4.0,25.0,d)
	var c:=Color("817668").lerp(Color("69725a"),a)
	return Color(c.r,c.g,c.b,a)

func build()->void:
	if not geo.valid():
		push_error("Dal-a pilot input invalid")
		return
	_seed_construction(2970)
	set_wind(Vector2(-.85,.50),.22)
	ground(90,10.0,preload("res://nature/rocky_terrain_02Diffuse.webp"),preload("res://nature/rocky_terrain_02nor_gl.webp"),.32,.40)
	Tiles.partition(_land, geo_index)
	# 0.84 degrees is an approximate geometric solar elevation,
	# not a second light high in the sky. Scene is fixed to a single approved look.
	environment = weather({"sky_light":true,"sea":.55,"wave_strength":.65,"run_to":Vector2(.76,-.65),
		"ambient_energy":.72,"water_size":12000.0,"mirror_far":7000,
		"deep":Vector3(.045,.084,.10),"shallow":Vector3(.14,.145,.113),"reflect_near":Vector3(.30,.35,.36),"reflect_far":Vector3(.64,.54,.43),
		"sun_angle":Vector3(-.84,60.36,0),"sun_color":Color("ffc185"),"sun_energy":.88,
		"vfog":.00012,"fog":.00010,"fog_color":Color("c2896b"),"fog_sky":0.0,"sun_scatter":.04,
		"tonemap":Environment.TONE_MAPPER_FILMIC,"exposure":1.0,"white":5.0,"bloom":.10})
	# Replace ONLY this pilot's dynamic WeatherLook, otherwise Lake's clock rotates
	# the reference sun. Ground/water/rod still run the actual game simulation.
	if is_instance_valid(skies):
		skies.set_process(false)
		skies = null
	var az:=deg_to_rad(240.36)
	var el:=deg_to_rad(.84)
	var direction:=Vector3(sin(az)*cos(el),sin(el),-cos(az)*cos(el))
	sun.basis=Basis.looking_at(-direction,Vector3.UP)
	sun.light_color=Color("ffc58c")
	sun.light_energy=.95
	sun.directional_shadow_max_distance=72
	var profile:=Image.create_empty(720,1,false,Image.FORMAT_RGF)
	for i in 720:
		var row: Array=geo.horizon.angle_deg_range_m[i]
		profile.set_pixel(i,0,Color(deg_to_rad(float(row[0])),float(row[1])/15000.0,0.0))
	static_sky=ShaderMaterial.new()
	static_sky.shader=Sunset
	static_sky.set_shader_parameter("profile",ImageTexture.create_from_image(profile))
	static_sky.set_shader_parameter("to_sun",direction)
	environment.sky.sky_material=static_sky
	environment.sky.process_mode=Sky.PROCESS_MODE_QUALITY
	environment.fog_sky_affect=0.0
	environment.fog_density=.00010
	environment.ssr_enabled=true
	# Forward+ candidate. Player graphics preferences still control the cost;
	# the Windows capture script isolates its contribution before any approval.
	if scanned:
		environment.sdfgi_enabled=true
		environment.sdfgi_use_occlusion=true
	var probe:=ReflectionProbe.new()
	probe.name="ShoreReflection"
	probe.size=Vector3(72,28,70)
	probe.position=spawn().position+Vector3(-12,4,16)
	probe.cull_mask=1 # Water must not reflect itself.
	probe.update_mode=ReflectionProbe.UPDATE_ONCE
	add_child(probe)
