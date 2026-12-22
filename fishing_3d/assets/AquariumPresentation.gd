extends RefCounted
## What the aquarium's camera sees: its own render layer, the sloping bed the
## tanks and decorations share, and a dim room environment of its own so the
## lake's sky, fog and sun never reach the tanks.
const AQUARIUM_LAYER := 19
const MASK := 1 << (AQUARIUM_LAYER - 1)


static func _sand_y(x: float, z: float) -> float:
	return -1.35 - 0.117 * (z + 1.91) + 0.052 * sin(x * 1.11 + z * 1.78) + 0.031 * cos(x * 2.37 - z)


static func environment() -> Environment:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.010, 0.009, 0.012)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.46, 0.40, 0.44)
	env.ambient_light_energy = 0.85
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.05
	env.tonemap_white = 6.0
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_bloom = 0.03
	env.glow_hdr_threshold = 1.15
	env.ssao_enabled = true
	env.ssao_radius = 0.42
	env.ssao_intensity = 2.0
	return env


## The place's sun and moon must not light the room: they skip its layer.
static func shut_out_daylight(world: Node) -> void:
	for light: DirectionalLight3D in world.find_children("*", "DirectionalLight3D", true, false):
		light.light_cull_mask &= ~MASK
