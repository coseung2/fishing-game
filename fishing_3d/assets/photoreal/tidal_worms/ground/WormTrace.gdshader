shader_type spatial;
render_mode cull_disabled;
// Tiny ragworm trace: low cast mound, wet dark burrow or knotted collar.
// No external texture; radial metre coordinate is in UV.x.
uniform vec3 center_color = vec3(0.036, 0.027, 0.018);
uniform vec3 rim_color = vec3(0.028, 0.021, 0.014);
uniform float roughness_center = 0.60;
uniform float roughness_rim = 0.58;
uniform float specular = 0.14;
uniform float grain = 0.22;
varying vec3 trace_pos;
varying float trace_t;

float trace_hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void vertex() {
	trace_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	trace_t = clamp(UV.x, 0.0, 1.0);
}

void fragment() {
	float n = trace_hash(floor(trace_pos.xz * 1900.0));
	float n2 = trace_hash(floor(trace_pos.xz * 4300.0) + 7.0);
	float t = smoothstep(0.04, 0.88, trace_t);
	vec3 c = mix(center_color, rim_color, t);
	c *= 1.0 + (n - 0.5) * grain + (n2 - 0.5) * grain * 0.6;
	ALBEDO = max(c, vec3(0.0));
	ROUGHNESS = clamp(mix(roughness_center, roughness_rim, t) + (n - 0.5) * 0.14, 0.18, 0.92);
	METALLIC = 0.0;
	SPECULAR = specular;
}
