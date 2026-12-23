// renderer: forward_plus
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// Forward+ tier finish for flat-coloured scenery and props: a pigment with
// world-scale micro relief, dust on upward faces and grime, instead of clay.
uniform vec4 pigment : source_color = vec4(0.5, 0.5, 0.5, 1.0);
uniform float finish_roughness = 0.62;
uniform float finish_metal = 0.0;
// How dusty a place is; one washed by spray and rain has less.
uniform float dusting = 1.0;
uniform int finish_kind = 0; // 0 paint/plastic, 1 wood, 2 metal
varying vec3 wpos;
varying vec3 wnrm;
varying float seed;

float h13(vec3 p) { return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453); }
float vnoise(vec3 p) {
	vec3 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h13(i), h13(i + vec3(1,0,0)), f.x), mix(h13(i + vec3(0,1,0)), h13(i + vec3(1,1,0)), f.x), f.y),
		mix(mix(h13(i + vec3(0,0,1)), h13(i + vec3(1,0,1)), f.x), mix(h13(i + vec3(0,1,1)), h13(i + vec3(1,1,1)), f.x), f.y), f.z);
}
float fbm(vec3 p) { return vnoise(p) * 0.55 + vnoise(p * 2.03 + 7.1) * 0.3 + vnoise(p * 4.13 + 13.7) * 0.15; }

// Height field per kind, in metres. Also gives the bump gradient.
float relief(vec3 p, float kind) {
	if (kind > 1.5) {
		// Brushed metal: long streaks plus pits.
		float brush = fbm(vec3(p.x * 90.0, p.y * 7.0, p.z * 24.0));
		float pit = smoothstep(0.72, 0.9, vnoise(p * 160.0));
		return brush * 0.0011 - pit * 0.0016;
	}
	if (kind > 0.5) {
		// Timber figure: longitudinal fibres and open pores.
		float warp = fbm(p * vec3(4.0, 1.2, 4.0)) * 1.8;
		float fibre = vnoise(vec3(p.x * 7.0 + warp, p.y * 36.0, p.z * 7.0 + warp));
		float pore = smoothstep(0.76, 0.94, vnoise(vec3(p.x * 26.0, p.y * 60.0, p.z * 26.0)));
		return fibre * 0.0018 - pore * 0.0024;
	}
	// Painted or moulded plastic: orange peel and shallow dents.
	return fbm(p * 70.0) * 0.0007 - smoothstep(0.8, 0.97, vnoise(p * 22.0)) * 0.0005;
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	seed = h13(MODEL_MATRIX[3].xyz * 0.731);
}

void fragment() {
	float kind = float(finish_kind);
	vec3 p = wpos + vec3(seed * 17.0, seed * 9.0, seed * 23.0);
	float h0 = relief(p, kind);
	vec3 grad = vec3(relief(p + vec3(.006, 0.0, 0.0), kind) - h0,
		relief(p + vec3(0.0, .006, 0.0), kind) - h0,
		relief(p + vec3(0.0, 0.0, .006), kind) - h0) / 0.006;
	grad -= wnrm * dot(grad, wnrm);
	float strength = kind > 1.5 ? 0.75 : (kind > 0.5 ? 1.0 : 0.8);
	vec3 nw = normalize(wnrm - grad * strength);
	NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);

	vec3 base = pigment.rgb;
	float mottle = fbm(p * 5.5);
	float dust = dusting * smoothstep(0.15, 0.95, wnrm.y) * (0.35 + 0.65 * fbm(p * 2.3 + 3.0));
	float grime = smoothstep(0.44, 0.82, fbm(p * 1.6 + 21.0)) * (1.0 - smoothstep(0.3, 0.9, wnrm.y));
	float scuff = smoothstep(0.62, 0.9, vnoise(vec3(p.x*14.0 + p.y*3.0, p.y*46.0, p.z*14.0)));
	vec3 c = base * mix(0.76, 1.16, mottle);
	c = mix(c, c * 1.22 + 0.012, scuff * 0.35);
	if (kind < 0.5) {
		c = mix(c, c * vec3(0.42, 0.40, 0.37), grime * 0.7);
		c = mix(c, vec3(0.44, 0.43, 0.40), dust * 0.30);
	} else if (kind < 1.5) {
		float rings = vnoise(vec3(p.x * 3.0 + p.z * 3.0, p.y * 2.2, p.z * 3.0)) * 0.35;
		c *= 0.78 + 0.38 * rings;
		c = mix(c, c * 0.45, grime * 0.6);
	} else {
		c *= mix(0.86, 1.10, mottle);
		c = mix(c, c * vec3(0.55, 0.52, 0.48), grime * 0.5);
	}
	ALBEDO = c;
	ROUGHNESS = clamp(finish_roughness + (mottle - 0.5) * 0.28 + dust * 0.16 + grime * 0.12, 0.05, 1.0);
	METALLIC = clamp(finish_metal * (0.86 + 0.14 * mottle), 0.0, 1.0);
	SPECULAR = 0.5;
	AO = clamp(1.0 - 0.22 * (relief(p, kind) / 0.002), 0.55, 1.0);
}
