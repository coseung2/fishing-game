shader_type spatial;
// A thread of bubbles from the back corner: bright rims, clear middles.
// Instance custom data: phase, speed, wobble, radius.
render_mode unshaded, blend_mix, cull_back, depth_draw_never, shadows_disabled, fog_disabled;

uniform float rise = 2.6;

void vertex() {
	float speed = 0.16 + INSTANCE_CUSTOM.y * 0.10;
	float p = fract(INSTANCE_CUSTOM.x + TIME * speed);
	float size = INSTANCE_CUSTOM.w * (0.7 + 0.5 * p) * smoothstep(0.0, 0.05, p);
	VERTEX = VERTEX * size + vec3(sin(p * 23.0 + INSTANCE_CUSTOM.z * 6.28) * 0.035 * p,
		p * rise, cos(p * 17.0 + INSTANCE_CUSTOM.z * 9.0) * 0.02 * p);
}

void fragment() {
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float rim = pow(1.0 - facing, 2.0);
	float spark = pow(max(dot(NORMAL, normalize(vec3(-0.35, 0.65, 0.68))), 0.0), 30.0);
	ALBEDO = vec3(0.60, 0.82, 0.84) + vec3(1.0) * spark;
	ALPHA = clamp(rim * 0.85 + spark + 0.04, 0.0, 1.0);
}
