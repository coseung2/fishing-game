shader_type spatial;
// renderer: forward_plus
// Weathered dead trunk or snag standing in the shallows: grey-brown scan,
// dark wet waterline band and a soft moss collar above it.
render_mode diffuse_burley, specular_schlick_ggx;
uniform sampler2D albedo_scan : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_scan : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 tint : source_color = vec3(.62, .57, .50);
uniform float gain = .88;
varying vec3 wp;
float salt(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }

void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }

void fragment() {
	vec2 uv = UV * 1.35;
	vec3 c = texture(albedo_scan, uv).rgb * tint * gain;
	// Break up the pale bleach with grain and grey weathering.
	float grain = sin(wp.x * 9.0 + wp.y * 3.0) * sin(wp.z * 7.0 - wp.y * 4.0) * .5 + .5;
	c *= mix(.72, 1.04, grain);
	float wet = (1.0 - smoothstep(.10, .34, wp.y)) * smoothstep(-.06, .01, wp.y);
	c *= mix(vec3(1.0), vec3(.52, .54, .48), wet * .85);
	float moss = smoothstep(.14, .24, wp.y) * (1.0 - smoothstep(.26, .48, wp.y));
	moss *= .35 + .65 * salt(wp.xz * 2.7);
	c = mix(c, c * vec3(.56, .66, .42), moss * .50);
	ALBEDO = c;
	NORMAL_MAP = texture(normal_scan, uv).rgb;
	NORMAL_MAP_DEPTH = .8;
	ROUGHNESS = mix(.90, .32, wet * .85);
	SPECULAR = mix(.15, .42, wet * .8);
}
