extends RefCounted
## Opt-in Fuji desktop preview controller. The only owned render state is one
## FogVolume and its material. Authored environment and sun are read-only.

const Fidelity = preload("res://maps/Fidelity.gd")
const FUJI_SCRIPT := "res://maps/FujiLake.gd"
const FUJI_ID := "fuji_lake"
const SKY_PATH := "res://assets/photoreal/sky_kloofendal_38d_partly_cloudy_puresky.hdr"
const DEM_PATH := "res://assets/photoreal/fuji_dem.bin"
const DEM_META := "res://assets/photoreal/fuji_dem.json"
const SKY_SHA256 := "a24bde75b46707fb51770626fad7dbd6986eb80754e4b05bc76739d4f3122cd7"
const DEM_SHA256 := "7ff14f785406000a9c9b5df46c3f0af53dd5e750ebf93fb99f259c3c65b599f1"
const VOLUME_NAME := &"FujiAtmospherePilotMist"
const MIST_CENTER := Vector3(0.0, 2.7, -43.0)
const MIST_SIZE := Vector3(96.0, 4.8, 78.0)

enum Profile { CLEAR, SHORE_HAZE, DENSE_MIST }

var _map: Node3D
var _world: WorldEnvironment
var _environment: Environment
var _sun: DirectionalLight3D
var _sun_transform := Transform3D.IDENTITY
var _sun_energy := 0.0
var _sky: Sky
var _mist: FogVolume
var _mist_material: FogMaterial
var _profile: int = Profile.CLEAR


static func supported_renderer() -> bool:
	return Fidelity.photoreal()


# This is a review script for an imported source checkout, not an exported
# bootstrap. Reject LFS pointers/fallbacks before the map reads the raw DEM.
static func source_assets_ready() -> bool:
	return (
		ResourceLoader.exists(SKY_PATH) and FileAccess.file_exists(DEM_META)
		and FileAccess.file_exists(DEM_PATH) and FileAccess.file_exists(SKY_PATH)
		and FileAccess.get_sha256(DEM_PATH) == DEM_SHA256
		and FileAccess.get_sha256(SKY_PATH) == SKY_SHA256
	)


static func _stock_air(environment: Environment, sun: DirectionalLight3D) -> bool:
	if environment == null or sun == null or environment.sky == null:
		return false
	var panorama := environment.sky.sky_material as PanoramaSkyMaterial
	return (
		environment.background_mode == Environment.BG_SKY
		and environment.tonemap_mode == Environment.TONE_MAPPER_AGX
		and environment.volumetric_fog_enabled
		and is_equal_approx(environment.volumetric_fog_density, 0.0006)
		and is_equal_approx(environment.volumetric_fog_length, 120.0)
		and is_zero_approx(environment.volumetric_fog_sky_affect)
		and environment.sky_rotation.is_equal_approx(Vector3(0.0, deg_to_rad(122.0), 0.0))
		and panorama != null and panorama.panorama != null
		and panorama.panorama.resource_path == SKY_PATH
		and sun.rotation_degrees.is_equal_approx(Vector3(-37.9, 22.0, 0.0))
	)


func bind(map: Node3D) -> bool:
	if is_instance_valid(_map) or not supported_renderer() or not is_instance_valid(map):
		return false
	var script := map.get_script() as Script
	if script == null or script.resource_path != FUJI_SCRIPT or not map.is_inside_tree() or not map.is_node_ready():
		return false
	if map.get("place_id") != FUJI_ID or map.get("scanned") != true or map.has_node(NodePath(String(VOLUME_NAME))):
		return false
	var world: WorldEnvironment
	for child in map.get_children():
		if child is WorldEnvironment:
			if world != null:
				return false
			world = child as WorldEnvironment
	var sun := map.get("sun") as DirectionalLight3D
	if world == null or not is_instance_valid(sun) or sun.get_parent() != map:
		return false
	var environment: Environment = world.environment
	var active_world := map.get_world_3d()
	if not _stock_air(environment, sun) or active_world == null or active_world.environment != environment:
		return false
	_map = map
	_world = world
	_environment = environment
	_sky = environment.sky
	_sun = sun
	_sun_transform = sun.transform
	_sun_energy = sun.light_energy
	return true


func _still_owned() -> bool:
	return (
		supported_renderer() and is_instance_valid(_map) and _map.is_inside_tree()
		and is_instance_valid(_world) and _world.get_parent() == _map
		and is_instance_valid(_sun) and _sun.get_parent() == _map
		and _world.environment == _environment and _map.get_world_3d().environment == _environment
		and _environment.sky == _sky and _sun.transform == _sun_transform and _sun.light_energy == _sun_energy
		and _stock_air(_environment, _sun)
	)


func current_profile() -> int:
	return _profile


func set_profile(profile: int) -> bool:
	if profile < Profile.CLEAR or profile > Profile.DENSE_MIST:
		return false
	if profile == Profile.CLEAR:
		var bound := is_instance_valid(_map)
		_remove_mist()
		return bound
	if not _still_owned():
		_remove_mist()
		return false
	if is_instance_valid(_mist) and _mist.get_parent() != _map:
		_remove_mist()
		return false
	var new_mist := not is_instance_valid(_mist)
	if new_mist:
		if _map.has_node(NodePath(String(VOLUME_NAME))):
			return false
		_mist_material = FogMaterial.new()
		_mist_material.emission = Color.BLACK
		_mist_material.edge_fade = 0.40
		_mist_material.height_falloff = 0.10
		_mist = FogVolume.new()
		_mist.name = VOLUME_NAME
		_mist.shape = RenderingServer.FOG_VOLUME_SHAPE_ELLIPSOID
		_mist.position = MIST_CENTER
		_mist.size = MIST_SIZE
		_mist.material = _mist_material
	# Let the aligned stock sun light the selected mist. No sky/sun edits,
	# global density, HDRI swap, additional light, or per-frame updates.
	var dense := profile == Profile.DENSE_MIST
	_mist_material.density = 0.018 if dense else 0.008
	_mist_material.albedo = Color("cad8df") if dense else Color("e0e7ea")
	if new_mist:
		_map.add_child(_mist)
	_profile = profile
	return true


func _remove_mist() -> void:
	if is_instance_valid(_mist):
		var parent := _mist.get_parent()
		if parent != null:
			parent.remove_child(_mist)
		_mist.queue_free()
	_mist = null
	_mist_material = null
	_profile = Profile.CLEAR


func release() -> void:
	_remove_mist()
	_map = null
	_world = null
	_environment = null
	_sky = null
	_sun = null
