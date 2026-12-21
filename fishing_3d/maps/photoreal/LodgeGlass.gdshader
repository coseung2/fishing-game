// renderer: forward_plus
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back;
// Forward+ lodge pane: see the dim room and lamp behind, with sky sheen.
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform vec3 glass_tint : source_color = vec3(0.46, 0.56, 0.58);
uniform vec3 reflection_tint : source_color = vec3(0.66, 0.76, 0.84);
uniform float distortion = 0.014;

float h21(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vn(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	// View-space normal tilt refracts the room behind the pane slightly.
	vec2 uv = clamp(SCREEN_UV + NORMAL.xy * distortion, vec2(0.001), vec2(0.999));
	vec3 behind = textureLod(screen_tex, uv, 0.7).rgb;
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float fresnel = 0.05 + 0.95 * pow(1.0 - facing, 4.0);
	// Old glass is not perfectly flat: faint vertical waviness in the sheen.
	float ripple = (vn(vec2(UV.x * 9.0, UV.y * 3.0)) - 0.5) * 0.10;
	float sheen = smoothstep(0.18, 0.95, 1.0 - UV.y + ripple);
	vec3 sky = mix(reflection_tint * 0.55, reflection_tint, sheen);
	vec3 colour = mix(behind * glass_tint * 2.1, sky, clamp(fresnel + 0.10 * sheen, 0.0, 0.82));
	// Grime caught where the putty meets the frame.
	vec2 edge = smoothstep(0.0, 0.09, UV) * smoothstep(0.0, 0.09, 1.0 - UV);
	float grime = (1.0 - edge.x * edge.y) * (0.55 + 0.45 * vn(UV * 34.0));
	colour = mix(colour, vec3(0.30, 0.27, 0.23), grime * 0.42);
	ALBEDO = colour;
	ALPHA = 1.0;
}
