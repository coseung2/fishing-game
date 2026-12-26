shader_type spatial;
// renderer: forward_plus
// Whatever people have left standing in the tide: concrete, timber, painted
// hulls and steel. A scan laid on the thing itself, then what the sea does to
// it: silt dried up to where the flood reaches, weed and barnacles in the band
// it covers twice a day, rust and dirt run down from every edge.
render_mode cull_disabled;
global uniform float rain_wet;
uniform sampler2D scan : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D scan_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D scan_arm : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float scale = 0.5;
uniform vec3 tint : source_color = vec3(1.0);
// How far the scan's own colour gives way to the tint alone (paint).
uniform float painted = 0.0;
uniform float relief = 1.0;
uniform float rough = 0.85;
uniform float shine = 0.2;
// The mesh's UVs run along the grain, in metres; else three planes are used.
uniform float grained = 0.0;
// World height the silt reaches, how much of it, and the weed's band.
uniform float silt_top = 0.9;
uniform float silt = 0.0;
uniform float weed_top = 0.0;
// In the tide's band: how much barnacle crust shows, and how far the wet
// colour hides the scan. The old values keep every earlier coat as it was.
uniform float shell_scale = 1.0;
uniform float wet_cover = 0.92;
// Scanned rocks keep their atlas UVs as they are, and the wall shows a crust
// of oyster and barnacle shells in its tide band.
uniform float atlas = 0.0;
uniform float shell_crust = 0.0;
uniform float grey_mix = 0.0;
uniform float rust = 0.0;
// Old boards: split along the grain, grey, green where they stay damp.
uniform float worn = 0.0;
// The scan's grain runs up its picture, the mesh's along U (1): turn it.
uniform float turned = 0.0;
// Paint come away from rusted plate, its scan the rust: how much is gone.
uniform float flaked = 0.0;
// Up to this height on the thing itself: a boat's old bottom paint.
uniform float boot = 0.0;
uniform vec3 boot_colour : source_color = vec3(0.30, 0.13, 0.10);
// Cast in lifts and panels: joints this far apart (0 none).
uniform float panels = 0.0;
// A painted band between two heights of the thing's own (a boat's sheer).
uniform vec2 band = vec2(0.0);
uniform vec3 band_colour : source_color = vec3(0.1, 0.25, 0.4);
uniform vec3 silt_colour : source_color = vec3(0.400, 0.370, 0.330);
varying vec3 own;
varying vec3 own_n;
varying vec3 wp;
varying vec3 wn;
varying flat float odd;

float hash(vec2 p) { vec3 q = fract(p.xyx * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + 1.0), f.x), f.y);
}

void vertex() {
	own = VERTEX * vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	own_n = NORMAL;
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	odd = hash(floor(MODEL_MATRIX[3].xz * 17.0) + float(INSTANCE_ID) * 3.1);
}

void fragment() {
	// Not in the water's mirror, whose eye is under the water with it.
	if (CAMERA_POSITION_WORLD.y < 0.0 && wp.y < 0.0) discard;
	vec3 c, nm, arm;
	float shift = mix(odd * 7.0, 0.0, atlas);
	if (grained > 0.5) {
		vec2 uv = (turned > 0.5 ? UV.yx : UV) * scale + shift;
		c = texture(scan, uv).rgb;
		nm = texture(scan_normal, uv).rgb;
		arm = texture(scan_arm, uv).rgb;
	} else {
		vec3 ownw = own;
		if (panels > 0.0) {
			// Warp the lay so the scan's grain never falls into a visible repeat.
			ownw.xy += (vec2(noise(own.xy * 0.33 + 3.0), noise(own.xy * 0.33 + 17.0)) - 0.5) * 0.9;
			ownw.zy += (vec2(noise(own.zy * 0.35 + 9.0), noise(own.zy * 0.35 + 23.0)) - 0.5) * 0.9;
		}
		vec3 w = pow(abs(normalize(own_n)), vec3(6.0));
		w /= w.x + w.y + w.z;
		vec2 a = ownw.zy * scale + shift, b = ownw.xz * scale + shift, e = ownw.xy * scale + shift;
		c = texture(scan, a).rgb * w.x + texture(scan, b).rgb * w.y + texture(scan, e).rgb * w.z;
		nm = texture(scan_normal, a).rgb * w.x + texture(scan_normal, b).rgb * w.y + texture(scan_normal, e).rgb * w.z;
		arm = texture(scan_arm, a).rgb * w.x + texture(scan_arm, b).rgb * w.y + texture(scan_arm, e).rgb * w.z;
	}
	float grey = dot(c, vec3(0.3, 0.59, 0.11));
	vec3 col = mix(c * tint, tint * (0.72 + 0.6 * grey), painted);
	if (grey_mix > 0.0) {
		float gl = dot(col, vec3(0.299, 0.587, 0.114));
		col = mix(col, vec3(gl) * vec3(1.04, 0.99, 0.93), grey_mix);
	}
	if (worn > 0.0) {
		col = mix(col, vec3(dot(col, vec3(0.3, 0.59, 0.11))) * vec3(1.42, 1.50, 1.60), 0.94 * worn);
		col *= mix(1.0, (0.62 + 0.62 * noise(wp.xz * 1.1 + odd * 5.0)) * (0.72 + 0.5 * fract(odd * 13.7)), worn);
	}
	if (flaked > 0.0) {
		// Sheets of paint still hold between the bare places; what lies bare
		// follows no rib and no panel, only where the wet has sat.
		vec2 q = own.xy + 0.3 * vec2(noise(own.xy * 1.3 + 5.0), noise(own.xy * 1.3 + 27.0));
		float hold = noise(q * 0.75 + 11.0) * 0.44 + noise(q * 2.6 + 3.0) * 0.26 + noise(q * 8.0) * 0.18 + noise(q * 29.0) * 0.12;
		hold += 0.10 * smoothstep(1.2, 3.2, own.y) - 0.10 * (1.0 - smoothstep(1.1, 1.7, own.y));
		float paint = smoothstep(flaked - 0.012, flaked + 0.022, hold);
		float chalk = noise(q * 1.9 + 60.0) * 0.6 + noise(q * 13.0) * 0.4;
		vec3 rusty = vec3(dot(c, vec3(0.3, 0.59, 0.11))) * vec3(1.0, 0.62, 0.44) * 0.72 * (0.55 + 0.7 * noise(q * 3.3 + 40.0));
		// A brown bleed over the paint round every bare place.
		vec3 coat = tint * (0.42 + 0.60 * chalk) * (0.75 + 0.5 * noise(own.xy * vec2(6.0, 0.7) + 8.0)) * mix(vec3(0.62, 0.45, 0.34), vec3(1.0), smoothstep(flaked, flaked + 0.10, hold));
		col = mix(rusty, coat, paint);
	}
		if (band.y > band.x) col = mix(col, band_colour * (0.75 + 0.5 * grey), smoothstep(band.x - 0.004, band.x + 0.004, own.y) * (1.0 - smoothstep(band.y - 0.004, band.y + 0.004, own.y)));
	if (boot > 0.0) {
		float edge = own.y + 0.02 * (noise(own.xz * vec2(9.0, 3.0)) - 0.5);
		float below = 1.0 - smoothstep(boot - 0.006, boot + 0.006, edge);
		float slime = noise(own.zy * vec2(3.0, 11.0) + own.x) * 0.6 + noise(own.zy * vec2(17.0, 40.0)) * 0.4;
		vec3 bottom = mix(boot_colour * (0.5 + 0.8 * grey), vec3(0.055, 0.060, 0.030), smoothstep(0.42, 0.66, slime));
		// Barnacles in crusts, and a green line of slime where she floats.
		bottom = mix(bottom, vec3(0.38, 0.36, 0.32), 0.7 * smoothstep(0.70, 0.80, noise(own.zy * 46.0 + own.x * 30.0)) * smoothstep(0.4, 0.6, slime));
		col = mix(col, bottom, below);
		col = mix(col, vec3(0.085, 0.090, 0.045), 0.55 * smoothstep(boot + 0.09, boot, edge) * (1.0 - below) * smoothstep(0.3, 0.6, slime));
	}
	col *= 0.86 + 0.28 * odd;
	if (atlas > 0.5) {
		col *= vec3(1.0 + 0.14 * (odd - 0.5), 1.0 + 0.06 * (fract(odd * 7.31) - 0.5), 1.0 - 0.12 * (odd - 0.5));
	}
	float face = 1.0 - abs(normalize(wn).y);
	vec2 across = abs(normalize(wn).x) > 0.6 ? wp.zy : wp.xy;
	float blot = noise(wp.xz * 0.9 + wp.y * 0.7) * 0.6 + noise(wp.xz * 3.7 + wp.y * 2.0) * 0.4;
	float r = rough * mix(1.0, arm.g * 1.15, 0.6 * (1.0 - painted));
	if (panels > 0.0) {
		// Joints between pours, dirt washed out of them, and patchy old laitance.
		vec2 cell = (face > 0.5 ? across : wp.xz) / vec2(panels, face > 0.5 ? 0.92 : panels);
		vec2 j = min(fract(cell), 1.0 - fract(cell)) * vec2(panels, face > 0.5 ? 0.92 : panels);
		float px = max(length(fwidth(wp)), 0.0005);
		float joint = 1.0 - smoothstep(0.003, 0.0055 + px, min(j.x, j.y) + 0.004 * noise(wp.xz * 9.0 + wp.y * 5.0));
		col *= 1.0 - 0.55 * joint * smoothstep(0.08, 0.0, px);
		col *= 0.88 + 0.22 * hash(floor(cell)) ;
		col *= mix(1.0, 0.62 + 0.5 * blot, 0.75);
		// Damp below the tide mark and a ragged wrack line where it stops.
		float rag = (noise(vec2(across.x * 1.6 + odd * 7.0, 4.0)) - 0.5) * 0.18 + (noise(across * 6.0) - 0.5) * 0.07;
		float ty = wp.y + rag - 1.30;
		float damp = (1.0 - smoothstep(-0.06, 0.04, ty)) * face;
		float crust = smoothstep(-0.08, -0.02, ty) * (1.0 - smoothstep(0.0, 0.06, ty)) * smoothstep(0.30, 0.66, noise(vec2(across.x * 2.9 + 5.0, across.y * 0.7 + 2.0)));
		col *= 1.0 - 0.28 * damp;
		col = mix(col, vec3(0.52, 0.50, 0.46) * (0.72 + 0.5 * blot), crust * 0.50);
		float wrack = smoothstep(0.55, 0.74, noise(vec2(across.x * 9.0 + 3.0, 2.0)) * 0.6 + noise(across * 31.0) * 0.4) * (1.0 - smoothstep(0.02, 0.085, abs(ty)));
		col = mix(col, vec3(0.12, 0.11, 0.09), wrack * 0.72 * face);
		r = mix(r, 0.55, damp * 0.5 + wrack * 0.4);
		// Chipped arrises: rough aggregate where a mould edge has broken away.
		float axis = max(max(abs(own_n.x), abs(own_n.y)), abs(own_n.z));
		float bevel = 1.0 - smoothstep(0.55, 0.84, axis);
		float chip_n = noise(own.xy * 7.0 + own.z * 5.0) * 0.55 + noise(own.zy * 19.0 + own.x * 13.0) * 0.45;
		float chip = smoothstep(0.34, 0.58, chip_n + 0.22 * noise(own.xy * 2.1 + 9.0));
		vec3 core = vec3(0.36, 0.34, 0.31) * (0.55 + 0.9 * noise(own.xy * 41.0 + own.z * 29.0));
		col = mix(col, core, chip * bevel);
		col *= 1.0 - 0.35 * bevel * (1.0 - chip);
		r = mix(r, 0.95, bevel * (0.4 + 0.5 * chip));
		// Stains running down in their own places along the wall, never repeated.
		float streak = smoothstep(0.52, 0.86, noise(vec2(across.x * 1.7 + odd * 13.0, 2.0)) + 0.25 * noise(vec2(across.x * 4.3, 5.0)));
		float flow = noise(vec2(across.x * 5.5 + 7.0, across.y * 0.38 + 11.0));
		float stain = streak * smoothstep(0.32, 0.72, flow) * (0.6 + 0.4 * noise(vec2(across.x * 0.7, across.y * 0.2 + 4.0))) * face;
		col = mix(col, col * vec3(0.97, 0.80, 0.62), stain * 0.9);
		col *= 1.0 - 0.30 * stain;
	}
	// Dirt and rust that rain has carried down.
	float run = noise(vec2(across.x * 9.0, across.y * 0.5)) * noise(vec2(across.x * 23.0, across.y * 1.1 + 5.0));
	run = smoothstep(0.30, 0.62, run) * face;
	// Not everywhere: some lengths of wall have shed it and some keep it.
	run *= smoothstep(0.42, 0.72, noise(vec2(across.x * 0.8 + 3.0, across.y * 0.35))) * (1.0 - step(0.001, flaked));
	col *= 1.0 - 0.35 * run;
	float bite = noise(own.xy * 5.0 + own.z * 4.0 + shift) * 0.45 + noise(own.zy * 21.0 + own.x * 17.0) * 0.33 + noise(own.xy * 71.0 + own.z * 53.0) * 0.22;
	// Eaten in some places and hardly touched in others, worst low down.
	float eaten = noise(wp.xz * 0.63 + vec2(wp.y * 0.41, 4.0)) * 0.6 + noise(vec2(across.x * 1.7 + 9.0, across.y * 0.9)) * 0.4;
	float rusted = rust * smoothstep(0.62 - 0.32 * rust, 0.80 - 0.25 * rust, bite + 0.25 * run + (eaten - 0.52) * 0.85);
	col = mix(col, mix(vec3(0.030, 0.020, 0.017), vec3(0.082, 0.045, 0.029), noise(own.xy * 13.0 + own.zz * 9.0)) * (0.45 + 1.7 * grey), rusted);
	r = mix(r, 0.95, rusted);
	float shine_here = mix(shine, 0.1, rusted);
	// The tide's band.
	float ragged = (noise(vec2(across.x * 2.3 + odd * 9.0, 3.0)) - 0.5) * 0.30 + (noise(across * 11.0) - 0.5) * 0.12;
	if (weed_top > 0.0) {
		float wet = 1.0 - smoothstep(weed_top - 0.10, weed_top + 0.10, wp.y + ragged);
		float shell = smoothstep(0.60, 0.72, noise(across * 34.0)) * smoothstep(weed_top - 0.55, weed_top - 0.12, wp.y) * wet;
		vec3 weed = mix(vec3(0.030, 0.036, 0.018), vec3(0.070, 0.078, 0.030), blot);
		if (atlas > 0.5) {
			// Scanned stone: the wet band darkens the rock itself to 0.55-0.65x,
			// grading slightly toward its luma so baked light bands fade.
			float gl = dot(col, vec3(0.299, 0.587, 0.114));
			weed = mix(col, vec3(gl) * vec3(0.99, 0.97, 0.94), 0.35) * 0.58;
			weed *= mix(0.86, 1.0, shell * shell_scale);
		}
		col = mix(col, mix(weed, vec3(0.30, 0.29, 0.26), shell * 0.8 * shell_scale), wet * wet_cover);
		r = mix(r, atlas > 0.5 ? 0.94 : 0.42, wet * (1.0 - shell * shell_scale));
		shine_here = mix(shine_here, atlas > 0.5 ? 0.10 : 0.40, wet);
		if (shell_crust > 0.0) {
			float band_lo = weed_top - 0.42;
			float band_hi = weed_top - 0.04;
			float in_band = smoothstep(band_lo, band_lo + 0.06, wp.y + ragged) * (1.0 - smoothstep(band_hi - 0.02, band_hi + 0.08, wp.y + ragged));
			float oys = smoothstep(0.68, 0.84, noise(across * vec2(21.0, 35.0) + 3.0) * 0.5 + noise(across * 79.0 + odd * 4.0) * 0.5);
			float barn = smoothstep(0.72, 0.84, noise(across * 137.0 + odd * 17.0));
			float spots = clamp(oys * 0.75 + barn * 0.65, 0.0, 1.0) * in_band * shell_crust;
			vec3 shell_col = mix(vec3(0.22, 0.22, 0.20), vec3(0.43, 0.41, 0.36), oys * 0.6 + barn * 0.4);
			col = mix(col, shell_col, spots);
			r = mix(r, 0.72, spots);
		}
		if (atlas < 0.5) shine_here = mix(shine_here, 0.4, wet);
	}
	if (silt > 0.0) {
		float cover = (1.0 - smoothstep(silt_top - 0.18, silt_top + 0.12, wp.y + ragged)) * silt;
		cover *= 0.55 + 0.45 * smoothstep(0.25, 0.6, blot);
		cover = max(cover, silt * 0.35 * smoothstep(0.6, 0.95, normalize(wn).y) * blot);
		col = mix(col, silt_colour * (0.6 + 0.55 * blot), cover);
		r = mix(r, 0.72, cover);
		nm = mix(nm, vec3(0.5, 0.5, 1.0), cover * 0.6);
	}
	ALBEDO = col * mix(1.0, 0.66, rain_wet);
	ROUGHNESS = mix(clamp(r, 0.05, 1.0), 0.28, rain_wet);
	SPECULAR = mix(shine_here, 0.45, rain_wet);
	AO = mix(1.0, arm.r, 0.8);
	NORMAL_MAP = nm;
	NORMAL_MAP_DEPTH = relief;
	if (grained < 0.5) {
		// No tangents to rely on: tilt the face by the scan in view space.
		vec3 t = (nm * 2.0 - 1.0) * relief * 0.7;
		vec3 up = abs(wn.y) > 0.9 ? vec3(1.0, 0.0, 0.0) : vec3(0.0, 1.0, 0.0);
		vec3 u = normalize(cross(up, wn));
		vec3 v = cross(wn, u);
		vec3 bent = normalize(wn + u * t.x + v * t.y);
		// Out toward the eye, whichever way the mesh is wound.
		vec3 flat_n = cross(dFdx(VERTEX), dFdy(VERTEX));
		flat_n *= sign(dot(flat_n, VIEW));
		vec3 seen = (VIEW_MATRIX * vec4(wn, 0.0)).xyz;
		NORMAL = normalize((VIEW_MATRIX * vec4(bent, 0.0)).xyz) * (dot(flat_n, seen) < 0.0 ? -1.0 : 1.0);
		NORMAL_MAP_DEPTH = 0.0;
	}
}
