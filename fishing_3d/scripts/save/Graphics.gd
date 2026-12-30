extends RefCounted
## The player's graphics choices: kept in settings.cfg [graphics], beside the
## sound and key choices, and put on the running viewport and the place.
##
## A place brings its own look (maps/MapBase.gd): MSAA, shadow atlas, SSAO,
## volumetric fog and brightness. We remember what the place wanted and only
## take away what the player turns off; an effect a place never turned on is
## never turned on for it. On the headless runs only the values are kept.

const SECTION := 'graphics'
const PRESETS := ['low', 'medium', 'high', 'ultra']
const WINDOWS := ['windowed', 'fullscreen', 'exclusive']
const VSYNCS := ['disabled', 'enabled', 'adaptive', 'mailbox']
const UPSCALES := ['off', 'fsr', 'fsr2']
## What the engine speaks to the graphics card through. It is settled before
## anything of the game runs, so it stands in a file of its own that the engine
## reads at its start (project.godot, project_settings_override).
const DRIVERS := ['vulkan', 'd3d12']
const DRIVER_FILE := 'renderer.cfg'
const DRIVER_KEY := 'rendering_device/driver.windows'
const AA := ['off', 'fxaa', 'smaa', 'msaa2x', 'msaa4x', 'msaa8x', 'msaa4x_smaa', 'taa']
const SHADOWS := ['low', 'medium', 'high', 'ultra']
const REFLECTIONS := ['low', 'medium', 'high']
const TEXTURES := [2, 4, 8, 16]
const FPS_CAPS := [0, 30, 60, 90, 120, 144, 165, 240]
const SIZES := [Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(1920, 1080), Vector2i(2560, 1440), Vector2i(3840, 2160)]
## FSR 2.2's own steps: performance, balanced, quality and native AA.
const FSR2_SCALES := [50, 59, 67, 100]
const DEFAULT_PRESET := 'high'
const DEFAULTS := {
	'driver': 'vulkan', 'preset': 'high', 'window': 'fullscreen', 'size': Vector2i(1280, 720), 'monitor': 0,
	'vsync': 'enabled', 'fps': 0, 'scale': 100, 'upscale': 'off', 'sharp': 0.2,
	'aa': 'msaa4x', 'shadows': 'high', 'ao': true, 'gi': true, 'fog': true,
	'reflections': 'high', 'textures': 4, 'mips': 0.0, 'brightness': 1.0,
}
## The items a preset sets; every one of them is also the mark of "custom".
const PRESET_VALUES := {
	'low': {'scale': 67, 'upscale': 'fsr', 'sharp': 0.2, 'aa': 'off', 'shadows': 'low',
		'ao': false, 'gi': false, 'fog': false, 'reflections': 'low', 'textures': 2, 'mips': 0.5},
	'medium': {'scale': 100, 'upscale': 'off', 'sharp': 0.2, 'aa': 'fxaa', 'shadows': 'medium',
		'ao': true, 'gi': true, 'fog': true, 'reflections': 'medium', 'textures': 4, 'mips': 0.25},
	'high': {'scale': 100, 'upscale': 'off', 'sharp': 0.2, 'aa': 'msaa4x', 'shadows': 'high',
		'ao': true, 'gi': true, 'fog': true, 'reflections': 'high', 'textures': 4, 'mips': 0.0},
	'ultra': {'scale': 100, 'upscale': 'off', 'sharp': 0.2, 'aa': 'msaa4x', 'shadows': 'ultra',
		'ao': true, 'gi': true, 'fog': true, 'reflections': 'high', 'textures': 16, 'mips': -0.5},
}
const SHADOW_ATLAS := {'low': 2048, 'medium': 4096, 'high': 0, 'ultra': 8192}
const SHADOW_QUALITY := {
	'low': RenderingServer.SHADOW_QUALITY_SOFT_LOW, 'medium': RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM,
	'high': RenderingServer.SHADOW_QUALITY_SOFT_HIGH, 'ultra': RenderingServer.SHADOW_QUALITY_SOFT_ULTRA,
}
const MIRROR_SCALE := {'low': 0.5, 'medium': 0.75, 'high': 1.0}

## The one the running game uses; MapBase asks it as each place enters.
static var active = null
## The directional filter belongs to RenderingServer, not to a particular map.
## Setting it again, even to the same value, clears Forward+ pipeline caches.
static var _last_shadow_filter := int(ProjectSettings.get_setting(
	"rendering/lights_and_shadows/directional_shadow/soft_shadow_filter_quality", -1))

var path := ''
var driver: String = DEFAULTS.driver
var preset: String = DEFAULTS.preset
var window_mode: String = DEFAULTS.window
var window_size: Vector2i = DEFAULTS.size
var monitor: int = DEFAULTS.monitor
var vsync: String = DEFAULTS.vsync
var fps: int = DEFAULTS.fps
var scale: int = DEFAULTS.scale
var upscale: String = DEFAULTS.upscale
var sharp: float = DEFAULTS.sharp
var aa: String = DEFAULTS.aa
var shadows: String = DEFAULTS.shadows
var ao: bool = DEFAULTS.ao
var gi: bool = DEFAULTS.gi
var fog: bool = DEFAULTS.fog
var reflections: String = DEFAULTS.reflections
var textures: int = DEFAULTS.textures
var mips: float = DEFAULTS.mips
var brightness: float = DEFAULTS.brightness

var map: Node = null
var want := {}
var last_plan := {}
var _shown := {}


static func path_for(save_path: String) -> String:
	return save_path.get_base_dir().path_join('settings.cfg')


func _init(file_path := '') -> void:
	path = file_path
	_reset()
	if path != '':
		_read()
	active = self


static func _default_monitor() -> int:
	if DisplayServer.get_name() == 'headless': return 0
	return maxi(0, DisplayServer.get_primary_screen())


func _reset() -> void:
	driver = DEFAULTS.driver
	preset = DEFAULTS.preset
	window_mode = DEFAULTS.window
	window_size = DEFAULTS.size
	monitor = _default_monitor()
	vsync = DEFAULTS.vsync
	fps = DEFAULTS.fps
	scale = DEFAULTS.scale
	upscale = DEFAULTS.upscale
	sharp = DEFAULTS.sharp
	aa = DEFAULTS.aa
	shadows = DEFAULTS.shadows
	ao = DEFAULTS.ao
	gi = DEFAULTS.gi
	fog = DEFAULTS.fog
	reflections = DEFAULTS.reflections
	textures = DEFAULTS.textures
	mips = DEFAULTS.mips
	brightness = DEFAULTS.brightness
	_shown = {}


func _read() -> void:
	var file := ConfigFile.new()
	if file.load(path) != OK: return
	driver = _pick_str(file, 'driver', DRIVERS, DEFAULTS.driver)
	preset = _pick_str(file, 'preset', PRESETS + ['custom'], DEFAULTS.preset)
	window_mode = _pick_str(file, 'window', WINDOWS, DEFAULTS.window)
	var size_v: Variant = file.get_value(SECTION, 'size', DEFAULTS.size)
	if size_v is Vector2i and SIZES.has(size_v): window_size = size_v
	elif size_v is String:
		var parts: PackedStringArray = (size_v as String).to_lower().split('x')
		if parts.size() == 2 and parts[0].is_valid_int() and parts[1].is_valid_int():
			var from_text := Vector2i(int(parts[0]), int(parts[1]))
			if SIZES.has(from_text): window_size = from_text
	monitor = _pick_int(file, 'monitor', range(16), _default_monitor())
	vsync = _pick_str(file, 'vsync', VSYNCS, DEFAULTS.vsync)
	fps = _pick_int(file, 'fps', FPS_CAPS, DEFAULTS.fps)
	scale = _pick_range_int(file, 'scale', 50, 200, DEFAULTS.scale)
	upscale = _pick_str(file, 'upscale', UPSCALES, DEFAULTS.upscale)
	sharp = _pick_range_float(file, 'sharp', 0.0, 2.0, DEFAULTS.sharp)
	aa = _pick_str(file, 'aa', AA, DEFAULTS.aa)
	shadows = _pick_str(file, 'shadows', SHADOWS, DEFAULTS.shadows)
	ao = _pick_bool(file, 'ao', DEFAULTS.ao)
	gi = _pick_bool(file, 'gi', DEFAULTS.gi)
	fog = _pick_bool(file, 'fog', DEFAULTS.fog)
	reflections = _pick_str(file, 'reflections', REFLECTIONS, DEFAULTS.reflections)
	textures = _pick_int(file, 'textures', TEXTURES, DEFAULTS.textures)
	mips = _pick_range_float(file, 'mips', -1.0, 0.5, DEFAULTS.mips)
	brightness = _pick_range_float(file, 'brightness', 0.8, 1.2, DEFAULTS.brightness)
	if upscale == 'fsr2': scale = _snap_fsr2(scale)
	elif upscale == 'fsr' and scale > 100: scale = 100


func _pick_str(file: ConfigFile, key: String, allowed: Array, fallback: String) -> String:
	var v: Variant = file.get_value(SECTION, key, fallback)
	return v if v is String and allowed.has(v) else fallback


func _pick_int(file: ConfigFile, key: String, allowed: Array, fallback: int) -> int:
	var v: Variant = file.get_value(SECTION, key, fallback)
	return v if v is int and allowed.has(v) else fallback


func _pick_bool(file: ConfigFile, key: String, fallback: bool) -> bool:
	var v: Variant = file.get_value(SECTION, key, fallback)
	return v if v is bool else fallback


func _pick_range_int(file: ConfigFile, key: String, low: int, high: int, fallback: int) -> int:
	var v: Variant = file.get_value(SECTION, key, fallback)
	return v if v is int and v >= low and v <= high else fallback


func _pick_range_float(file: ConfigFile, key: String, low: float, high: float, fallback: float) -> float:
	var v: Variant = file.get_value(SECTION, key, fallback)
	if (v is float or v is int) and not v is bool:
		var f := float(v)
		if is_finite(f) and f >= low - .0001 and f <= high + .0001: return clampf(f, low, high)
	return fallback


## Writes [graphics] into the shared settings file and keeps every other section.
func store() -> bool:
	if path == '': return false
	var file := ConfigFile.new()
	file.load(path)
	file.set_value(SECTION, 'driver', driver)
	file.set_value(SECTION, 'preset', preset)
	file.set_value(SECTION, 'window', window_mode)
	file.set_value(SECTION, 'size', window_size)
	file.set_value(SECTION, 'monitor', monitor)
	file.set_value(SECTION, 'vsync', vsync)
	file.set_value(SECTION, 'fps', fps)
	file.set_value(SECTION, 'scale', scale)
	file.set_value(SECTION, 'upscale', upscale)
	file.set_value(SECTION, 'sharp', snappedf(sharp, .001))
	file.set_value(SECTION, 'aa', aa)
	file.set_value(SECTION, 'shadows', shadows)
	file.set_value(SECTION, 'ao', ao)
	file.set_value(SECTION, 'gi', gi)
	file.set_value(SECTION, 'fog', fog)
	file.set_value(SECTION, 'reflections', reflections)
	file.set_value(SECTION, 'textures', textures)
	file.set_value(SECTION, 'mips', snappedf(mips, .001))
	file.set_value(SECTION, 'brightness', snappedf(brightness, .001))
	return file.save(path) == OK and _store_driver()


## Where the card did not take the chosen one the engine started on the other:
## then that is the choice, so that the page says what is so.
func settle_driver(running := RenderingServer.get_current_rendering_driver_name(), args := OS.get_cmdline_args()) -> bool:
	if running == driver or running not in DRIVERS or '--rendering-driver' in args: return false
	driver = running
	return store()


## The whole file is ours: it is written anew when it does not say the choice,
## a spoilt one too, and never for a choice never made.
func _store_driver() -> bool:
	var at := path.get_base_dir().path_join(DRIVER_FILE)
	var says := '[rendering]\n\n%s="%s"\n' % [DRIVER_KEY, driver]
	if not FileAccess.file_exists(at):
		if driver == DEFAULTS.driver: return true
	elif FileAccess.get_file_as_string(at) == says: return true
	var file := FileAccess.open(at, FileAccess.WRITE)
	if file == null: return false
	return file.store_string(says)


## Every choice, by its name here.
const ITEMS := ['driver', 'preset', 'window_mode', 'window_size', 'monitor', 'vsync', 'fps', 'scale', 'upscale', 'sharp',
	'aa', 'shadows', 'ao', 'gi', 'fog', 'reflections', 'textures', 'mips', 'brightness']


## The same choices on paper: it is neither written down nor the one in use.
func draft() -> RefCounted:
	var used = active
	var paper = get_script().new()
	active = used
	paper.want = want
	paper.take(self)
	return paper


func take(other) -> void:
	for id: String in ITEMS: set(id, other.get(id))


func same_as(other) -> bool:
	return ITEMS.all(func(id: String) -> bool: return get(id) == other.get(id))


## Sets one item; changing a preset's own item makes the preset "custom".
static func is_preset_item(id: String) -> bool:
	return PRESET_VALUES.high.has(id)


## keep: write it down at once. A screen mode is only tried until the player
## says it can be seen; a game closed before that starts as it was.
func set_option(id: String, value: Variant, keep := true) -> bool:
	match id:
		'preset':
			if value == 'custom':
				preset = 'custom'
				store()
				return true
			if not PRESET_VALUES.has(value): return false
			apply_preset(value)
			store()
			return true
		'driver':
			if not (value is String and DRIVERS.has(value)): return false
			driver = value
		'window':
			if not (value is String and WINDOWS.has(value)): return false
			window_mode = value
		'size':
			if not (value is Vector2i and SIZES.has(value)): return false
			window_size = value
		'monitor':
			if not (value is int and value >= 0 and value < 16): return false
			monitor = value
		'vsync':
			if not (value is String and VSYNCS.has(value)): return false
			vsync = value
		'fps':
			if not (value is int and FPS_CAPS.has(value)): return false
			fps = value
		'scale':
			if not (value is int and value >= 50 and value <= 200): return false
			scale = _snap_fsr2(value) if upscale == 'fsr2' else (mini(value, 100) if upscale == 'fsr' else value)
		'upscale':
			if not (value is String and UPSCALES.has(value)): return false
			upscale = value
			if upscale == 'fsr2': scale = _snap_fsr2(scale)
			elif upscale == 'fsr' and scale > 100: scale = 100
		'sharp':
			if not (value is float or value is int) or value is bool: return false
			if float(value) < 0.0 or float(value) > 2.0: return false
			sharp = float(value)
		'aa':
			if not (value is String and AA.has(value)): return false
			aa = value
		'shadows':
			if not (value is String and SHADOWS.has(value)): return false
			shadows = value
		'ao':
			if not value is bool: return false
			ao = value
		'gi':
			if not value is bool: return false
			gi = value
		'fog':
			if not value is bool: return false
			fog = value
		'reflections':
			if not (value is String and REFLECTIONS.has(value)): return false
			reflections = value
		'textures':
			if not (value is int and TEXTURES.has(value)): return false
			textures = value
		'mips':
			if not (value is float or value is int) or value is bool: return false
			if float(value) < -1.0 or float(value) > 0.5: return false
			mips = float(value)
		'brightness':
			if not (value is float or value is int) or value is bool: return false
			if float(value) < 0.8 or float(value) > 1.2: return false
			brightness = float(value)
		_: return false
	if is_preset_item(id): preset = 'custom'
	if keep: store()
	return true


func apply_preset(name: String) -> void:
	if not PRESET_VALUES.has(name): return
	preset = name
	_write_preset_values(PRESET_VALUES[name])


func _write_preset_values(values: Dictionary) -> void:
	if values.has('scale'): scale = int(values.scale)
	if values.has('upscale'): upscale = str(values.upscale)
	if values.has('sharp'): sharp = float(values.sharp)
	if values.has('aa'): aa = str(values.aa)
	if values.has('shadows'): shadows = str(values.shadows)
	if values.has('ao'): ao = bool(values.ao)
	if values.has('gi'): gi = bool(values.gi)
	if values.has('fog'): fog = bool(values.fog)
	if values.has('reflections'): reflections = str(values.reflections)
	if values.has('textures'): textures = int(values.textures)
	if values.has('mips'): mips = float(values.mips)


static func _snap_fsr2(value: int) -> int:
	var best: int = FSR2_SCALES[0]
	var dist := absi(value - best)
	for option: int in FSR2_SCALES:
		var d := absi(value - option)
		if d < dist:
			dist = d
			best = option
	return best


func reset_defaults(keep := true) -> void:
	_reset()
	if keep: store()


# --- Applying to the screen ------------------------------------------------------

## Both stages of map activation must choose the same player setting.
func preferred_shadow_filter() -> RenderingServer.ShadowQuality:
	return SHADOW_QUALITY.get(shadows, RenderingServer.SHADOW_QUALITY_SOFT_HIGH) as RenderingServer.ShadowQuality


static func apply_shadow_filter(value: RenderingServer.ShadowQuality) -> bool:
	if _last_shadow_filter == value:
		return false
	RenderingServer.directional_soft_shadow_filter_set_quality(value)
	_last_shadow_filter = value
	return true


## Remembers what this place asked for, then applies the choice to it.
func bind_map(world: Node, msaa_wanted: Variant = null, shadow_atlas: Variant = null) -> void:
	if world == null: return
	map = world
	if msaa_wanted == null:
		var msaa_value: Variant = world.get('_view_msaa')
		msaa_wanted = int(msaa_value) if msaa_value != null else -1
	if shadow_atlas == null:
		var atlas_value: Variant = world.get('_shadow_atlas')
		shadow_atlas = int(atlas_value) if atlas_value != null else 0
	var msaa := int(msaa_wanted)
	var atlas := int(shadow_atlas)
	var env := _find_env(world)
	var mirror: Variant = world.get('reflection')
	var skies: Variant = world.get('skies')
	var wanted_msaa := msaa >= 0
	var wanted_smaa := msaa >= 0
	want = {
		'msaa': msaa if wanted_msaa else 0, 'smaa': wanted_smaa, 'atlas': atlas,
		'env': env,
		'ssao': env != null and env.ssao_enabled,
		'ssil': env != null and env.ssil_enabled,
		'sdfgi': env != null and env.sdfgi_enabled,
		'vfog': env != null and env.volumetric_fog_enabled,
		'adjust': env != null and env.adjustment_enabled,
		'contrast': env.adjustment_contrast if env != null else 1.0,
		# By night the sky has taken some of it (WeatherLook); this is the place's own.
		'saturation': skies.colour_by_day() if skies != null else env.adjustment_saturation if env != null else 1.0,
		'base_brightness': env.adjustment_brightness if env != null else 1.0,
		'reflection': mirror if mirror is SubViewport else null,
	}


static func _find_env(world: Node) -> Environment:
	if world.has_method('env_node'):
		var node: Variant = world.env_node()
		if node is WorldEnvironment and node.environment != null: return node.environment
	for child in world.get_children():
		if child is WorldEnvironment and child.environment != null: return child.environment
	return null


## The values the current choice puts on the screen and the place. Built here
## (not only in apply) so that headless runs can check them.
func effective() -> Dictionary:
	var map_msaa := bool(want.get('smaa', false))
	var msaa := 0
	var screen_aa := 0
	var taa := false
	if map_msaa:
		if upscale == 'fsr2':
			# FSR 2.2 cannot share a frame with TAA or MSAA.
			match aa:
				'fxaa': screen_aa = Viewport.SCREEN_SPACE_AA_FXAA
				'smaa', 'msaa4x_smaa': screen_aa = Viewport.SCREEN_SPACE_AA_SMAA
		else:
			match aa:
				'fxaa': screen_aa = Viewport.SCREEN_SPACE_AA_FXAA
				'smaa': screen_aa = Viewport.SCREEN_SPACE_AA_SMAA
				'msaa2x': msaa = Viewport.MSAA_2X
				'msaa4x': msaa = Viewport.MSAA_4X
				'msaa8x': msaa = Viewport.MSAA_8X
				'msaa4x_smaa':
					msaa = Viewport.MSAA_4X
					screen_aa = Viewport.SCREEN_SPACE_AA_SMAA
				'taa': taa = true
	var mode := Viewport.SCALING_3D_MODE_BILINEAR
	var ratio := clampf(float(scale) / 100.0, 0.5, 2.0)
	if upscale == 'fsr':
		mode = Viewport.SCALING_3D_MODE_FSR
		ratio = clampf(minf(float(scale), 100.0) / 100.0, 0.5, 1.0)
	elif upscale == 'fsr2':
		mode = Viewport.SCALING_3D_MODE_FSR2
		ratio = clampf(float(scale), 50.0, 100.0) / 100.0
	var anisotropic := Viewport.ANISOTROPY_2X
	match textures:
		2: anisotropic = Viewport.ANISOTROPY_2X
		4: anisotropic = Viewport.ANISOTROPY_4X
		8: anisotropic = Viewport.ANISOTROPY_8X
		16: anisotropic = Viewport.ANISOTROPY_16X
	var atlas_want := int(want.get('atlas', 0))
	var atlas := atlas_want
	var quality: int = SHADOW_QUALITY['high']
	if atlas_want > 0:
		var chosen: int = SHADOW_ATLAS.get(shadows, atlas_want)
		atlas = chosen if chosen > 0 else atlas_want
		quality = preferred_shadow_filter()
	var ssao := bool(want.get('ssao', false)) and ao
	var ssil := bool(want.get('ssil', false)) and ao
	var sdfgi := bool(want.get('sdfgi', false)) and gi
	var vfog := bool(want.get('vfog', false)) and fog
	var adjustments := bool(want.get('adjust', false)) or not is_equal_approx(brightness, 1.0)
	return {
		'msaa': msaa, 'screen_aa': screen_aa, 'taa': taa,
		'scaling_mode': mode, 'scaling_scale': ratio, 'fsr_sharpness': sharp,
		'anisotropic': anisotropic, 'mipmap_bias': mips, 'fps': fps,
		# What a sharpened picture gives the far trees' leaves back (TreeScan).
		'leaf_mip_back': maxf(0.0, -mips),
		'shadow_atlas': atlas, 'shadow_quality': quality,
		'ssao': ssao, 'ssil': ssil, 'sdfgi': sdfgi, 'volumetric_fog': vfog,
		'adjustment': adjustments, 'brightness': brightness,
		'contrast': float(want.get('contrast', 1.0)), 'saturation': float(want.get('saturation', 1.0)),
		'reflection_scale': MIRROR_SCALE.get(reflections, 1.0),
		'window': window_mode, 'window_size': window_size, 'monitor': monitor, 'vsync': vsync,
	}


func apply(viewport: Viewport, world: Node = null) -> Dictionary:
	if world != null and (not is_instance_valid(map) or world != map):
		bind_map(world)
	var plan := effective()
	last_plan = plan
	var headless := DisplayServer.get_name() == 'headless'
	if not headless and viewport != null:
		_write_view(viewport, plan)
	_write_world(plan, headless)
	return plan


func _write_view(viewport: Viewport, plan: Dictionary) -> void:
	viewport.msaa_3d = plan.msaa as Viewport.MSAA
	viewport.screen_space_aa = plan.screen_aa as Viewport.ScreenSpaceAA
	viewport.use_taa = plan.taa
	viewport.scaling_3d_mode = plan.scaling_mode as Viewport.Scaling3DMode
	viewport.scaling_3d_scale = plan.scaling_scale
	viewport.fsr_sharpness = plan.fsr_sharpness
	viewport.anisotropic_filtering_level = plan.anisotropic as Viewport.AnisotropicFiltering
	viewport.texture_mipmap_bias = plan.mipmap_bias
	RenderingServer.global_shader_parameter_set('leaf_mip_back', plan.leaf_mip_back)


## The place's own Environment is always kept in step (a plain resource, safe on
## headless runs too); renderer and mirror calls are skipped on headless.
func _write_world(plan: Dictionary, headless: bool) -> void:
	var env: Environment = want.get('env')
	if env != null and is_instance_valid(env):
		env.ssao_enabled = plan.ssao
		env.ssil_enabled = plan.ssil
		env.sdfgi_enabled = plan.sdfgi
		env.volumetric_fog_enabled = plan.volumetric_fog
		env.adjustment_enabled = plan.adjustment
		if plan.adjustment:
			env.adjustment_brightness = plan.brightness
			env.adjustment_contrast = plan.contrast
			env.adjustment_saturation = plan.saturation
		else:
			env.adjustment_brightness = float(want.get('base_brightness', 1.0))
			env.adjustment_contrast = plan.contrast
			env.adjustment_saturation = plan.saturation
		var skies: Variant = map.get('skies') if is_instance_valid(map) else null
		if skies != null: skies.recolour(float(plan.saturation))
	if headless: return
	var mirror: Variant = want.get('reflection')
	if mirror != null and is_instance_valid(mirror):
		mirror.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
		mirror.scaling_3d_scale = plan.reflection_scale
	apply_shadow_filter(plan.shadow_quality)
	if int(plan.shadow_atlas) > 0:
		RenderingServer.directional_shadow_atlas_set_size(int(plan.shadow_atlas), true)


## Window mode, size, monitor, vsync and frame cap. Skipped headless, and for
## any run whose window is fixed by the command line (--resolution, --windowed,
## --script and the other launch flags). Frame cap always follows the choice.
func apply_display(force := false) -> void:
	Engine.max_fps = fps
	if _fixed_window(): return
	var count := DisplayServer.get_screen_count()
	var screen_index := clampi(monitor, 0, maxi(0, count - 1))
	var mode := _window_mode_value()
	var moved := int(_shown.get('monitor', -1)) != screen_index
	if force or moved or str(_shown.get('window', '')) != window_mode \
			or _shown.get('size', Vector2i.ZERO) != window_size:
		if count > 0 and DisplayServer.window_get_current_screen() != screen_index:
			DisplayServer.window_set_current_screen(screen_index)
		if DisplayServer.window_get_mode() != mode:
			DisplayServer.window_set_mode(mode)
		if mode == DisplayServer.WINDOW_MODE_WINDOWED:
			DisplayServer.window_set_size(window_size)
			var area := DisplayServer.screen_get_usable_rect(screen_index)
			var at := area.position + Vector2i(
				maxi(0, (area.size.x - window_size.x) / 2),
				maxi(0, (area.size.y - window_size.y) / 2))
			DisplayServer.window_set_position(at)
		_shown['window'] = window_mode
		_shown['size'] = window_size
		_shown['monitor'] = screen_index
	if str(_shown.get('vsync', '')) != vsync or force:
		DisplayServer.window_set_vsync_mode(_vsync_mode())
		_shown['vsync'] = vsync


func _window_mode_value() -> int:
	match window_mode:
		'exclusive': return DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
		'fullscreen': return DisplayServer.WINDOW_MODE_FULLSCREEN
	return DisplayServer.WINDOW_MODE_WINDOWED


## True when the command line or a headless run owns the window.
static func _fixed_window() -> bool:
	if DisplayServer.get_name() == 'headless': return true
	for arg in OS.get_cmdline_args():
		if arg in ['--resolution', '--windowed', '--fullscreen', '--exclusive-fullscreen',
				'--maximized', '--minimized', '--script', '-s', '--headless']:
			return true
		if arg.begins_with('--resolution=') or arg.begins_with('--position='):
			return true
	return false


func _vsync_mode() -> int:
	match vsync:
		'disabled': return DisplayServer.VSYNC_DISABLED
		'adaptive': return DisplayServer.VSYNC_ADAPTIVE
		'mailbox': return DisplayServer.VSYNC_MAILBOX
	return DisplayServer.VSYNC_ENABLED


## The window sizes that fit the chosen monitor, in order.
func size_options() -> Array:
	var area := Vector2i(99999, 99999)
	if DisplayServer.get_name() != 'headless' and DisplayServer.get_screen_count() > 0:
		var index := clampi(monitor, 0, DisplayServer.get_screen_count() - 1)
		area = DisplayServer.screen_get_size(index)
	var out := []
	for s: Vector2i in SIZES:
		if s.x <= area.x and s.y <= area.y: out.append(s)
	if out.is_empty(): out.append(window_size)
	return out


func screen_count() -> int:
	if DisplayServer.get_name() == 'headless': return 1
	return maxi(1, DisplayServer.get_screen_count())
