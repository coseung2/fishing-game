shader_type spatial;
// renderer: forward_plus
// Scattered duckweed and salvinia: centimetre leaves in loose clumps, never a
// woven lattice or a perforated sheet. The carrier stays the authored mesh.
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
varying flat float organ;
varying vec2 on_water;
varying vec2 root_xz;

float hash(vec2 p) { vec3 q = fract(p.xyx * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	organ = COLOR.a;
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// Clumps ride the ripples a few millimetres up and down instead of lying
	// as a decal glued to the water plane.
	at.y += .0055 * sin(TIME * 1.15 + at.x * 3.3 + at.z * 4.7) + .0025 * sin(TIME * .72 - at.x * 5.1 + at.z * 2.9);
	VERTEX = (inverse(MODEL_MATRIX) * vec4(at, 1.0)).xyz;
	on_water = at.xz;
	root_xz = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xz;
}

void fragment() {
	vec3 c = COLOR.rgb;
	if (organ > .74 && organ < .90) {
		// ~1 cm cells across the 7.5 cm carrier tile: jittered oval fronds,
		// random palette (duckweed green to grey-green salvinia), no grid lines.
		vec2 g = UV * 4.4;
		vec2 cell = floor(g);
		vec2 f = fract(g) - .5;
		float h = hash(cell + root_xz * 7.3);
		float h2 = hash(cell + 17.0 + root_xz * 3.7);
		f -= (vec2(hash(cell + 3.1), hash(cell + 9.7)) - .5) * .36;
		vec2 rf = f * vec2(1.0, .72);
		float ang = (h2 - .5) * 2.4;
		float ca = cos(ang), sa = sin(ang);
		rf = vec2(ca * rf.x - sa * rf.y, sa * rf.x + ca * rf.y);
		float rad = length(rf);
		float fp = max(fwidth(UV).x, fwidth(UV).y) * 4.4;
		float dense = smoothstep(.55, 1.9, fp);
		float exists = step(.15, h2);
		float leaf = 1.0 - smoothstep(.27, .43, rad);
		float mott = noise(on_water * 2.3 + root_xz * 1.7) * .55 + noise(on_water * 7.1) * .45;
		// Fringes break into isolated fronds instead of a cut-out decal edge.
		float patcht = smoothstep(.36, .58, mott);
		float loose = step(.34, h2) * step(.22, hash(cell + 9.3));
		float fringe = mix(loose, 1.0, patcht);
		float cover = mix(exists * leaf * fringe, .82 + .12 * mott, dense);
		if (cover < mix(.40, .56, dense)) discard;
		vec3 dark = vec3(.022, .052, .012);
		vec3 mid = vec3(.062, .112, .032);
		vec3 light = vec3(.110, .158, .050);
		vec3 sal = vec3(.086, .114, .090);
		vec3 lc = mix(dark, mid, smoothstep(.12, .70, h));
		lc = mix(lc, light, smoothstep(.66, .98, hash(cell + 5.5)) * .55);
		lc = mix(lc, sal, step(.76, h2) * .62);
		lc *= mix(.86, 1.08, noise(on_water * 5.7 + cell * .7));
		lc *= mix(.70, 1.0, leaf);
		lc = mix(lc, vec3(.100, .086, .030), smoothstep(.86, .98, noise(on_water * 3.1 + 2.0)) * .32);
		c = lc;
		// Each frond is a small domed leaf, not paint on a flat sheet: tilt the
		// normal to its rim, keep hollows darker, and let sky glow through thin edges.
		vec2 slope=-rf*vec2(1.0,1.25)*(1.0-smoothstep(.22,.44,rad))*(1.0-dense);
		slope+=(vec2(noise(on_water*11.0+cell),noise(on_water*11.0+cell+7.0))-.5)*.35*dense;
		vec3 wn=normalize(vec3(slope.x,1.0,slope.y));
		NORMAL=normalize((VIEW_MATRIX*vec4(wn,0.0)).xyz);
		AO=mix(.52,1.0,leaf*exists*.65+.35);
		AO_LIGHT_AFFECT=.30;
		BACKLIGHT=lc*vec3(.30,.38,.18)*(1.0-smoothstep(.0,.30,rad))*.55;
		ROUGHNESS = mix(.58,.74,1.0-leaf);
		SPECULAR = .24;
	} else {
		// Actual closed oval edge fronds; keep them dark and matte.
		c = COLOR.rgb * vec3(.74, .84, .68);
		ROUGHNESS = .74;
		SPECULAR = .12;
		BACKLIGHT = c * .05;
	}
	ALBEDO = c;
}
