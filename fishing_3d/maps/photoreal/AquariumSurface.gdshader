shader_type spatial;
// The water's surface inside a tank: silver and mirror-like where the eye
// skims it from just below, clear where it is seen steeply, with small waves
// and the lamp glittering on them.
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform float phase = 0.0;

varying vec3 model_pos;

void vertex() {
	model_pos = VERTEX;
	float t = TIME + phase;
	VERTEX.y += (sin(VERTEX.x * 4.1 + t * 1.7) * sin(VERTEX.z * 5.3 - t * 1.2)) * 0.008;
}

void fragment() {
	vec3 world = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 to_eye = normalize(CAMERA_POSITION_WORLD - world);
	float t = TIME + phase;
	vec2 p = model_pos.xz;
	vec2 slope = vec2(cos(p.x * 9.0 + t * 1.6 + p.y * 3.0) * 0.5 + cos(p.x * 23.0 - t * 2.2 + p.y * 7.0) * 0.25,
		sin(p.y * 11.0 + t * 1.3 + p.x * 5.0) * 0.5 + sin((p.x + p.y) * 19.0 + t * 1.9) * 0.25) * 0.10;
	vec3 n = normalize(vec3(-slope.x, 1.0, -slope.y));
	float facing = clamp(abs(dot(n, to_eye)), 0.0, 1.0);
	float mirror = pow(1.0 - facing, 5.0);
	float band = sin(p.x * 4.3 + slope.y * 22.0 + t * 1.1 + sin(p.y * 6.0 - t) * 1.6)
		* sin(p.y * 9.0 + slope.x * 18.0 - t * 0.9 + sin(p.x * 3.1 + t * 0.6));
	float glint = smoothstep(0.55, 1.0, band);
	float lamp = 1.0 - smoothstep(0.2, 2.3, length(p * vec2(0.8, 1.4)));
	vec3 color = mix(vec3(0.05, 0.19, 0.21), vec3(0.34, 0.60, 0.60), mirror * (0.6 + 2.0 * abs(slope.x)));
	color += vec3(0.55, 0.66, 0.58) * glint * (0.25 + 0.75 * lamp) * 0.40;
	color += vec3(0.20, 0.30, 0.26) * lamp * 0.35;
	ALBEDO = color;
	ALPHA = clamp(mix(0.10, 0.62, mirror) + glint * 0.12, 0.0, 1.0);
}
