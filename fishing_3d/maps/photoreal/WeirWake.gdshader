shader_type spatial;
// The V-shaped wake of a mullet feeding at the pool's surface: two thin foam
// ribbons trailing from the fish, softly breaking with the current.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

instance uniform float phase = 0.0;

void fragment() {
	float along = UV.x;
	float across = UV.y;
	float edge = smoothstep(0.0, 0.28, across) * (1.0 - smoothstep(0.72, 1.0, across));
	float fade = smoothstep(0.0, 0.06, along) * (1.0 - smoothstep(0.68, 1.0, along));
	float flow = fract(along * 3.4 - TIME * 0.65 + phase);
	float foam = 0.25 + 0.75 * smoothstep(0.35, 0.82, flow);
	ALBEDO = vec3(0.66, 0.75, 0.77);
	ALPHA = clamp(edge * fade * foam * 0.34, 0.0, 1.0);
}
