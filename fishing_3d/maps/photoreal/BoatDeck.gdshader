shader_type spatial;
// renderer: forward_plus
// The fishing boat's working deck: painted plastic with sand rolled into the
// paint so that boots hold, in moulded panels with smooth margins between
// them. The paint has gone through to the pale resin where people stand, it is
// brown with old bait where it is not scrubbed, and it is never quite dry.
global uniform float rain_wet;
global uniform vec3 day_light;

uniform vec3 paint : source_color = vec3(0.36, 0.435, 0.44);
uniform vec3 resin : source_color = vec3(0.52, 0.52, 0.47);
// Where feet wear it: x, z, reach across, reach along.
uniform vec4 worn[4];
// What stands on it: middle x, z, half across, half along.
uniform vec4 stood[6];
uniform sampler2D scan : source_color, filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform sampler2D scan_relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;

varying vec3 p;

float h1(vec2 q) { vec3 a = fract(q.xyx * 0.1031); a += dot(a, a.yzx + 33.33); return fract((a.x + a.y) * a.z); }
float n2(vec2 q) {
	vec2 i = floor(q), f = fract(q);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h1(i), h1(i + vec2(1, 0)), f.x), mix(h1(i + vec2(0, 1)), h1(i + 1.0), f.x), f.y);
}
float fbm(vec2 q) { return n2(q) * 0.53 + n2(q * 2.13 + 7.1) * 0.27 + n2(q * 4.37 + 3.3) * 0.13 + n2(q * 9.1) * 0.07; }

void vertex() { p = VERTEX; }

void fragment() {
	vec2 q = p.xz;
	float px = max(length(fwidth(q)), 0.0004);
	// COLOR.r: metres in from the bulwark, up to one.
	float in_from_edge = COLOR.r;
	// Fewer, larger panels with a faint margin: the deck reads as one working
	// surface, not a tile grid.
	vec2 panel = vec2(1.62, 2.08);
	vec2 cell = (q + vec2(0.46, 0.2)) / panel;
	vec2 to = (0.5 - abs(fract(cell) - 0.5)) * panel;
	float seam_d = min(to.x, to.y);
	float edge_d = min(seam_d, in_from_edge - 0.05);
	float margin = smoothstep(0.010, 0.016, edge_d);
	float own = h1(floor(cell));
	// The moulded joints are a narrow flush groove that fades out before the
	// bulwark foot, never a pale raised strip ending like a loose line.
	float panel_seam = (1.0 - smoothstep(0.0, 0.007, seam_d)) * smoothstep(0.09, 0.20, in_from_edge);

	// Sand in the paint.
	float near = 1.0 - smoothstep(0.0012, 0.006, px);
	float grit = n2(q * 520.0) * 0.6 + n2(q * 910.0) * 0.4;
	float e = 0.0011;
	vec2 bump = vec2(n2((q + vec2(e, 0.0)) * 520.0) - n2((q - vec2(e, 0.0)) * 520.0), n2((q + vec2(0.0, e)) * 520.0) - n2((q - vec2(0.0, e)) * 520.0));

	float broad = fbm(q * 1.7 + 11.0);
	float patches = fbm(q * 5.3 + 2.0);
	vec3 base = paint * (0.93 + 0.10 * own) * (0.84 + 0.30 * broad);
	base *= mix(1.0, 0.84 + 0.32 * grit, margin * near);
	base = mix(base * 1.015, base, margin);
	base = mix(base, base * vec3(0.64, 0.64, 0.60), panel_seam * 0.60);
	float rough = mix(0.56, 0.84, margin);
	// Boots go along the side decks, out of the door and across the stern.
	float side_trail = (1.0 - smoothstep(0.18, 0.58, abs(abs(q.x) - 1.72))) * smoothstep(-3.6, -1.8, q.y) * (1.0 - smoothstep(3.8, 4.6, q.y));
	float door_trail = (1.0 - smoothstep(0.22, 0.80, abs(q.x - 0.45))) * smoothstep(4.7, 5.05, q.y) * (1.0 - smoothstep(6.4, 7.05, q.y));
	float stern_trail = (1.0 - smoothstep(0.22, 0.85, abs(q.y - 6.35))) * smoothstep(0.15, 0.80, abs(q.x)) * (1.0 - smoothstep(1.4, 2.1, abs(q.x)));
	float trail = clamp(max(side_trail, max(door_trail, stern_trail)), 0.0, 1.0);

	// Gone through where people stand.
	float feet = 0.0;
	for (int i = 0; i < 4; i++) {
		if (worn[i].z <= 0.0) continue;
		vec2 d = (q - worn[i].xy) / worn[i].zw;
		feet = max(feet, exp(-dot(d, d)));
	}
	float bare = feet * 0.44 + trail * 0.34 * (0.72 + 0.55 * fbm(q * 7.0 + 13.0)) + 0.27 * fbm(q * 9.0 + 31.0) + 0.19 * fbm(q * 34.0) + 0.12 * fbm(q * 110.0);
	float through = smoothstep(0.60, 0.74, bare);
	base = mix(base, base * 0.80, smoothstep(0.50, 0.60, bare) * (1.0 - through) * margin * 0.7);
	base = mix(base, resin * (0.72 + 0.45 * patches) * (0.85 + 0.3 * grit), through * margin * 0.62);
	base = mix(base, base * 1.12 + 0.012, feet * 0.35 * (1.0 - through));
	// Scratches of boxes dragged about, and the scan's own grain.
	vec3 grain = texture(scan, q * 0.8).rgb;
	base *= mix(0.72, 1.24, clamp(dot(grain, vec3(0.3333)) * 2.2, 0.0, 1.0));
	float drag = smoothstep(0.80, 0.90, n2(vec2(q.x * 3.0 + q.y * 46.0, q.y * 2.0 - q.x * 0.9))) * smoothstep(0.45, 0.7, n2(q * 1.4 + 5.0));
	base = mix(base, resin * 0.85, drag * 0.18);

	// Dirt: a narrow damp seam along the bulwark foot (at most 45 % darker),
	// in the panel margins, and old bait.
	float gutter = exp(-in_from_edge * 17.0);
	float dirt = clamp(gutter * (0.40 + 0.80 * patches) + (1.0 - margin) * 0.10 * broad + 0.45 * smoothstep(0.52, 0.72, fbm(q * 2.6 + 50.0)) * (1.0 - 0.55 * trail), 0.0, 1.0) * (1.0 - 0.30 * trail);
	base = mix(base, base * vec3(0.58, 0.54, 0.46), dirt * 0.75);
	float bait = smoothstep(0.69, 0.75, fbm(q * 4.1 + 77.0)) * smoothstep(0.4, 0.6, broad);
	base = mix(base, base * vec3(0.52, 0.30, 0.22), bait * 0.55);

	// Water: it runs aft and to the sides, and lies in the low places.
	float low = 0.10 * gutter + fbm(q * vec2(1.5, 0.9) + 90.0) - 0.10 * feet;
	float damp = smoothstep(0.50, 0.66, low + 0.05 * grit);
	float pool = smoothstep(0.66, 0.76, low);
	damp = max(damp, rain_wet);
	pool = max(pool, rain_wet * smoothstep(0.40, 0.58, low));
	base *= mix(1.0, 0.60, damp);
	rough = mix(rough, 0.58, damp);
	rough = mix(rough, 0.34, pool);

	vec3 relief = texture(scan_relief, q * 0.8).rgb * 2.0 - 1.0;
	vec2 lean = bump * 1.5 * margin * near * (1.0 - 0.6 * through) + relief.xy * 0.22;
	// The narrow groove of each panel joint.
	vec2 way = to.x < to.y ? vec2(sign(fract(cell.x) - 0.5), 0.0) : vec2(0.0, sign(fract(cell.y) - 0.5));
	lean += way * panel_seam * 0.10 * (1.0 - smoothstep(0.004, 0.012, px));
	lean *= 1.0 - 0.96 * pool;
	NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(normalize(vec3(-lean.x, 1.0, -lean.y)), 0.0)).xyz);
	ALBEDO = base * clamp(day_light * 2.5, vec3(0.22), vec3(1.0));
	ROUGHNESS = rough;
	// Close under the bulwark what it would mirror is the wall and not the sky.
	SPECULAR = mix(0.30, 0.38, damp) * (1.0 - 0.75 * exp(-in_from_edge * 3.2));
	// Dark under and close round what stands on it, with the wet dirt that
	// gathers against anything not moved for a week.
	float shut = 0.0;
	for (int i = 0; i < 6; i++) {
		if (stood[i].z <= 0.0) continue;
		vec2 d = max(abs(q - stood[i].xy) - stood[i].zw, vec2(0.0));
		shut = max(shut, exp(-length(d) * 15.0));
	}
	ALBEDO *= mix(vec3(1.0), vec3(0.30, 0.28, 0.25), shut * (0.75 + 0.25 * patches));
	AO = (1.0 - 0.25 * exp(-in_from_edge * 22.0)) * (1.0 - 0.8 * shut);
	AO_LIGHT_AFFECT = mix(0.2, 0.8, shut);
}
