shader_type spatial;
// renderer: forward_plus
// Twigs, cones, shed sprays and bark lying on the bayou's floor: solid models
// (CypressDebris.gd) carried up with the soil the ground scan raises near the eye.
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
global uniform float rain_wet;
#include "res://maps/photoreal/GroundRelief.gdshaderinc"
uniform sampler2D base_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief_map : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float gain = 1.2;
// Gone past this many metres, sinking into the leaves over the last few.
// Not `far`: ground_lift has a local of that name, and Godot gives it the
// uniform's value there, which raised every piece twentyfold.
uniform float gone = 20.0;
varying flat float own;
varying float damp;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	float d = distance(root, MAIN_CAM_INV_VIEW_MATRIX[3].xyz);
	if (d > gone) {
		VERTEX = vec3(0.0);
	} else {
		vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		// Each piece whole, by the soil under its middle: vertex by vertex it folds.
		at.y += ground_lift(root.xz, 4.0) + 0.004 - 0.05 * smoothstep(gone - 4.0, gone, d);
		VERTEX = (inverse(MODEL_MATRIX) * vec4(at, 1.0)).xyz;
	}
	own = fract(sin(dot(root.xz, vec2(12.9898, 78.233))) * 43758.5453);
	// Dark with the lake's damp near its edge.
	damp = 1.0 - smoothstep(0.05, 0.45, root.y);
}

void fragment() {
	vec3 orm = texture(orm_map, UV).rgb;
	ALBEDO = texture(base_map, UV).rgb * gain * mix(0.72, 1.12, own) * mix(1.0, 0.55, max(damp, rain_wet * 0.6));
	NORMAL_MAP = texture(relief_map, UV).rgb;
	AO = orm.r;
	AO_LIGHT_AFFECT = 0.3;
	ROUGHNESS = mix(orm.g, 0.45, max(damp * 0.6, rain_wet));
	SPECULAR = 0.25;
}
