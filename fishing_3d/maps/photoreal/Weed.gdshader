shader_type spatial;
// renderer: forward_plus
// Weeds and moss modelled leaf by leaf (tools/scenery/weeds): the plant's own
// pigment is its vertex colour, alpha how much light a leaf lets through.
// They root in the ground's real relief (GroundPatch.gd).
render_mode cull_disabled;
global uniform float rain_wet;
#include "res://maps/Wind.gdshaderinc"
#include "res://maps/photoreal/GroundRelief.gdshaderinc"
// 1: every point lies on the ground under it (moss); 0: the plant stands.
uniform float creeping = 0.0;
uniform float stiffness = 1.6;
// 1: it grows on the lake's bed, held up by the water and led by it.
uniform float sunk = 0.0;
// 1: no GroundPatch lies under this place: a creeping plant lies where it is
// put. (Unfed, ground_base() would set it at the water's level.)
uniform float bare = 0.0;
// The plant's pigment times this, for a place that wants it darker or greener.
uniform vec3 shade = vec3(1.0);
varying float deep;
varying vec3 own;
varying flat float age;
varying vec3 wp;

float rand(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	float size = length(MODEL_MATRIX[1].xyz);
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	deep = 0.0;
	if (sunk > 0.0) {
		// No wind down here: the whole lake leans back and forth, slowly, and
		// every ribbon follows late and by its own measure, the tip last.
		at.y += ground_lift(root.xz, 4.0);
		float up = max(VERTEX.y, 0.0) * size;
		vec4 o = wind_own(root.xz);
		float t = TIME * mix(0.38, 0.62, o.y) - up * 1.9 + o.z * 6.2832 + dot(at.xz, vec2(3.1, 2.3));
		vec2 lead = normalize(wind_dir + vec2(o.x - 0.5, o.w - 0.5));
		vec2 slosh = lead * (0.35 + 0.75 * sin(t) + 0.3 * sin(t * 2.17 + o.x * 9.0)) + vec2(-lead.y, lead.x) * 0.4 * sin(t * 0.73 + o.w * 7.0);
		float give = up * up * mix(0.35, 0.7, o.w);
		at.xz += slosh * give;
		at.y -= dot(slosh, slosh) * give * up * 0.35;
		at.y = min(at.y, -0.02);
		deep = -at.y;
	} else if (creeping > 0.0) {
		if (bare < 0.5) at.y = ground_base(at.xz) + ground_lift(at.xz, 3.5) + VERTEX.y * size - 0.006;
	} else {
		at.y += ground_lift(root.xz, 4.0);
		float up = max(VERTEX.y, 0.0) * size;
		vec2 push = wind_sway(root, 0.4 * size, TIME, stiffness) * up * up * 0.5;
		float g = wind_gust(root, TIME);
		// Its leaves tremble one by one.
		float leaf = dot(at, vec3(31.0, 17.0, 23.0));
		float quick = 3.0 + 2.2 * wind_own(root.xz).y;
		at.xz += push + vec2(sin(TIME * quick + leaf), cos(TIME * quick * 0.83 + leaf * 1.3)) * up * 0.010 * gust * (0.3 + g);
	}
	wp = at;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(at, 1.0)).xyz;
	own = COLOR.rgb;
	age = rand(floor(root.xz * 11.0));
}

void fragment() {
	vec3 c = own;
	float grey = dot(c, vec3(0.3, 0.59, 0.11));
	// Late in the year: duller, and every few plants yellowing.
	c = mix(vec3(grey), c, 0.82);
	c = mix(c, grey * vec3(1.75, 1.25, 0.42), smoothstep(0.62, 1.0, age) * 0.6 * (1.0 - creeping));
	c = mix(c, grey * vec3(1.30, 1.16, 0.44), 0.62 * creeping);
	float fine = rand(floor(wp.xz * 900.0) + floor(wp.y * 700.0));
	ALBEDO = c * (0.62 + 0.22 * fine) * mix(0.9, 0.7, creeping);
	BACKLIGHT = c * COLOR.a * 0.55;
	ROUGHNESS = mix(0.62, 0.95, creeping);
	SPECULAR = mix(0.08, 0.25, rain_wet);
	if (sunk > 0.0) {
		// Ribbon leaves of the shallows, silted below and green at the light.
		float clear = exp(-deep * 1.15);
		vec3 leaf = mix(vec3(0.050, 0.055, 0.020), vec3(0.045, 0.078, 0.022), age) * (0.5 + 1.8 * grey) * (0.75 + 0.5 * fine);
		ALBEDO = leaf * clear;
		BACKLIGHT = leaf * 0.5 * clear;
		EMISSION = vec3(0.012, 0.030, 0.024) * (1.0 - clear) * 0.6;
		ROUGHNESS = 0.6;
		SPECULAR = 0.1;
	} else {
		ALBEDO *= mix(1.0, 0.72, rain_wet);
		ROUGHNESS = mix(ROUGHNESS, 0.28, rain_wet);
	}
	ALBEDO *= shade;
	BACKLIGHT *= shade;
	if (!FRONT_FACING) NORMAL = -NORMAL;
}
