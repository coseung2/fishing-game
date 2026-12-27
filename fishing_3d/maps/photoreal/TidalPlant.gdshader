shader_type spatial;
// renderer: forward_plus
// What grows on and behind the flat (TidalPlants.gd): solid stems, leaves and
// needles coloured per vertex, swaying in the place's wind from the root up.
// A leaf keeps its own normal on both sides, so a tuft is lit as one body.
render_mode cull_disabled;
#include "res://maps/Wind.gdshaderinc"
uniform vec4 tint : source_color = vec4(1.0);
uniform vec3 backlight : source_color = vec3(0.0);
uniform float roughness = 0.78;
uniform float piece_height = 1.0;
uniform float stiffness = 1.0;
uniform float flutter = 0.0;
global uniform float rain_wet;
varying float own;
varying vec3 world_at;
varying float world_top;

void vertex() {
	float along = clamp(VERTEX.y / max(piece_height, 0.01), 0.0, 1.0);
	vec3 root = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float tall = piece_height * length(MODEL_MATRIX[1].xyz);
	vec2 push = wind_sway(root, tall, TIME, stiffness) * along * along * tall * 0.22;
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float leaf = sin(TIME * (5.0 + 3.0 * wind_own(root.xz).z) + dot(wp, vec3(2.3, 1.7, 2.9))) * flutter * gust * (0.3 + wind_gust(root, TIME)) * along;
	VERTEX += inverse(mat3(MODEL_MATRIX)) * vec3(push.x + leaf * 0.5, leaf - dot(push, push) * 0.6, push.y + leaf * 0.5);
	world_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_top = root.y + tall;
	own = fract(sin(dot(root.xz, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	// A clump whose whole top stands less than 6 cm above the water plane
	// (y=0) is hidden; taller clumps show the part above the surface. Under
	// the water's mirror eye, drowned parts are not reflected either.
	if (world_top < 0.06) discard;
	if (CAMERA_POSITION_WORLD.y < 0.0 && world_at.y < 0.0) discard;
	// The renderer has turned it on a back face: turn it back.
	if (!FRONT_FACING) NORMAL = -NORMAL;
	ALBEDO = COLOR.rgb * tint.rgb * (0.78 + 0.44 * own) * mix(1.0, 0.7, rain_wet);
	ROUGHNESS = mix(roughness, 0.4, rain_wet);
	SPECULAR = 0.25;
	BACKLIGHT = backlight;
}
