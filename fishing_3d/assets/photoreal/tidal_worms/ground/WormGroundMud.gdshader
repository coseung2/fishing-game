shader_type spatial;
// Soft, wet ground patches for worm colonies and decoy holes. Vertex colour
// alpha is the patch weight; colour is linear albedo, not sRGB. The surface is
// deliberately matte (low specular) so blue sky fill does not turn dark wet mud
// into a flat blue decal; world-space noise breaks both colour and the edge.
render_mode blend_mix, depth_draw_never, cull_disabled, specular_schlick_ggx;
uniform vec3 mud_linear = vec3(0.024, 0.026, 0.027);
uniform float roughness_base = 0.40;
uniform float mottle = 0.82;
uniform float grain = 0.55;
uniform float alpha_base = 0.80;
uniform float wet_sheen = 0.14;
uniform float edge_break = 0.62;
varying vec3 world_pos;
varying float edge_a;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	edge_a = COLOR.a;
}

void fragment() {
	vec2 p = world_pos.xz;
	float n1 = vnoise(p * 4.5 + vec2(13.0, 7.0));
	float n2 = vnoise(p * 15.0 + vec2(3.0, 19.0));
	float n3 = vnoise(p * 47.0 + vec2(41.0, 5.0));
	float n4 = vnoise(p * 150.0 + vec2(7.0, 31.0));
	float low = mix(1.0, 0.62 + 0.62 * n1, mottle);
	float mid = ((n2 - 0.5) * 0.42 + (n3 - 0.5) * 0.24) * grain;
	float high = (n4 - 0.5) * 0.10 * grain;
	ALBEDO = max(mud_linear * clamp(low + mid + high, 0.35, 1.65), vec3(0.003));
	ROUGHNESS = clamp(roughness_base + (n2 - 0.5) * 0.18 * mottle + (n3 - 0.5) * 0.10, 0.22, 0.72);
	SPECULAR = wet_sheen * (0.45 + 0.55 * n2);
	METALLIC = 0.0;
	float ragged = clamp(edge_a * 1.35 + (n2 - 0.5) * edge_break + (n1 - 0.5) * edge_break * 0.55, 0.0, 1.0);
	float soft = smoothstep(0.04, 0.76, ragged);
	ALPHA = soft * alpha_base * clamp(0.58 + 0.60 * n1, 0.22, 1.0);
}
