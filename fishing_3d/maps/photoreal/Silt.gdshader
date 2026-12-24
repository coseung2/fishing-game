shader_type spatial;
// renderer: forward_plus
// Silt and tiny drifting life in the lake's upper metre (LakeLife.gd), wrapped
// round the water the eye looks at. Drawn before the water, so the surface
// bends, tints and softens it like everything else down there.
render_mode unshaded, cull_disabled, shadows_disabled;
// The hour's light on what draws itself unlit: 1 on a clear day (WeatherLook.gd).
global uniform vec3 day_light;
uniform vec3 middle = vec3(0.0);
uniform float span = 9.0;
varying float glow;

void vertex() {
	vec4 own = INSTANCE_CUSTOM;
	vec3 home = MODEL_MATRIX[3].xyz;
	float t = TIME;
	// Carried by the same slow heave the weeds lean with, and sinking a little.
	vec3 p = home + vec3(0.05 * t * (0.4 + own.x) + 0.12 * sin(t * 0.31 + own.y * 40.0), 0.0,
		0.03 * t * (0.4 + own.z) + 0.12 * sin(t * 0.23 + own.w * 40.0));
	p.xz = middle.xz + mod(p.xz - middle.xz + span * 0.5, span) - span * 0.5;
	p.y = -0.05 - 0.95 * fract(own.w * 7.7 + t * 0.006 * (own.x - 0.3)) + 0.02 * sin(t * 0.5 + own.y * 30.0);
	float far = distance(p.xz, middle.xz) / (span * 0.5);
	// It winks as it turns through the light the ripples bend down.
	glow = (0.35 + 0.65 * pow(0.5 + 0.5 * sin(t * (0.6 + own.y) + own.z * 50.0), 3.0)) * (1.0 - smoothstep(0.6, 1.0, far)) * exp(p.y * 1.3);
	float size = mix(0.0009, 0.0026, own.y * own.y);
	vec3 right = INV_VIEW_MATRIX[0].xyz, up = INV_VIEW_MATRIX[1].xyz;
	vec3 w = p + (right * VERTEX.x + up * VERTEX.y) * size * step(0.02, glow);
	VERTEX = (inverse(MODEL_MATRIX) * vec4(w, 1.0)).xyz;
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	if (dot(q, q) > 1.0) discard;
	ALBEDO = vec3(0.20, 0.22, 0.13) * glow * day_light;
}
