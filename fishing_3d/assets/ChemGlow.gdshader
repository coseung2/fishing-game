shader_type spatial;
// renderer: forward_plus
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// The bloom about a point of light in the dark (Chemlight.gd), always facing
// the eye. Far off it never shrinks under a couple of pixels, as a real light
// does not.
uniform float level = 0.0;
uniform vec3 glow : source_color = vec3(0.55, 1.0, 0.20);
varying float away;
void vertex() {
	vec4 middle = VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0);
	away = length(middle.xyz);
	float wide = max(0.042, away * 0.0118);
	// A hand towards the eye, so that its own float or tip does not cut it.
	middle.xyz *= 1.0 - 0.02 / max(away, 0.1);
	middle.xy += VERTEX.xy * wide;
	POSITION = PROJECTION_MATRIX * middle;
}
void fragment() {
	float d = length(UV * 2.0 - 1.0);
	float core = exp(-d * d * 26.0) * smoothstep(0.8, 5.0, away);
	float soft = pow(max(1.0 - d, 0.0), 3.0) * 0.16;
	ALBEDO = (mix(glow, vec3(1.0), 0.25) * core * 2.6 + glow * soft * 1.5) * level;
}
