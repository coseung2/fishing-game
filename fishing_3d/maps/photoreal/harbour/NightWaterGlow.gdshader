shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// A baked, broken light column on the harbour basin below a quay lamp or a
// moored boat's lantern. The real emissive lamp is still reflected by the
// water's mirror; this card only strengthens the long broken stretch after dark.
uniform vec4 glow_color : source_color = vec4(1.0, .78, .46, 1.0);
uniform float strength = 0.55;
uniform float phase = 0.0;
varying vec3 gw;
float gh(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}
void vertex() {
	gw = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	float u = UV.x * 2.0 - 1.0;
	float v = clamp(UV.y, 0.0, 1.0);
	// Narrow near the source, opening toward the viewer as ripples spread it.
	float w = mix(.14, .78, pow(v, .62));
	float strip = exp(-(u * u) / (w * w) * 3.2);
	float lane = gh(vec2(floor((u * .5 + .5) * 8.0 + phase * 2.3), floor(v * 5.0 + phase)));
	float ripples = .72 + .28 * sin(gw.z * 5.3 + phase + sin(gw.x * 3.7) * 1.2);
	float broken = .16 + .84 * smoothstep(.30, .68, lane);
	float fade = pow(1.0 - v, .95) * smoothstep(0.0, .05, v);
	float v2 = strip * broken * ripples * fade;
	ALBEDO = glow_color.rgb * strength * v2 * 1.65;
	ALPHA = clamp(v2 * 1.20, 0.0, 1.0);
}
