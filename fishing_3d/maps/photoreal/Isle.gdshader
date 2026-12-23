shader_type spatial;
// renderer: forward_plus
// An island a kilometre and more away (OffshoreRock.island): bedded cliffs
// under pine wood, a dark belt at the tide, surf along its foot, and the damp
// that lies on the water in front of it, through which the foot is half lost.
// COLOR: how wooded, how light the rock.
render_mode specular_schlick_ggx, depth_draw_always;
varying vec3 wp;

float h1(vec3 p) { p = fract(p * 0.1031); p += dot(p, p.zyx + 31.32); return fract((p.x + p.y) * p.z); }
float n3(vec3 p) {
	vec3 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h1(i), h1(i + vec3(1, 0, 0)), f.x), mix(h1(i + vec3(0, 1, 0)), h1(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(h1(i + vec3(0, 0, 1)), h1(i + vec3(1, 0, 1)), f.x), mix(h1(i + vec3(0, 1, 1)), h1(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }

void fragment() {
	float px = max(length(fwidth(wp)), 0.05);
	float far = 1.0 - smoothstep(3.0, 14.0, px);
	// Beds that dip along the island, and blocks between the joints.
	float bed = n3(vec3(wp.x * 0.012, wp.y * 0.16 + wp.x * 0.028 + wp.z * 0.017, wp.z * 0.012));
	float block = n3(wp * vec3(0.060, 0.075, 0.060)) * 0.6 + n3(wp * vec3(0.17, 0.20, 0.17)) * 0.4;
	vec3 rock = vec3(0.150, 0.143, 0.128) * mix(0.55, 1.45, COLOR.g) * mix(0.75, 1.25, bed) * mix(1.0, 0.45 + 1.1 * block, far);
	float crown = n3(wp * vec3(0.13, 0.10, 0.13)) * 0.55 + n3(wp * vec3(0.031, 0.02, 0.031)) * 0.45;
	vec3 wood = vec3(0.036, 0.055, 0.028) * mix(0.55, 1.65, crown);
	vec3 col = mix(rock, wood, smoothstep(0.35, 0.65, COLOR.r + 0.5 * (block - 0.5)));
	float line = wp.y + 5.0 * (n3(vec3(wp.xz * 0.045, 2.0)) - 0.5);
	col *= mix(0.32, 1.0, smoothstep(1.5, 5.5, line));
	float surf = (1.0 - smoothstep(0.3, 2.6, wp.y)) * smoothstep(0.42, 0.72, n3(vec3(wp.xz * 0.037, TIME * 0.12)));
	col = mix(col, vec3(0.62, 0.65, 0.66), surf * 0.8);
	ALBEDO = col;
	ROUGHNESS = 1.0;
	SPECULAR = 0.05;
	ALPHA = mix(0.30, 1.0, smoothstep(-2.0, 26.0, wp.y + 12.0 * (n3(vec3(wp.xz * 0.010, 5.0)) - 0.5)));
}
