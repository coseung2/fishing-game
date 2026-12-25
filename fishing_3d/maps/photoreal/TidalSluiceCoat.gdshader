shader_type spatial;
// renderer: forward_plus
// Whatever people have left standing in the tide: concrete, timber, painted
// hulls and steel. A scan laid on the thing itself, then what the sea does to
// it: silt dried up to where the flood reaches, weed and barnacles in the band
// it covers twice a day, rust and dirt run down from every edge.
render_mode cull_back;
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
// Cast-in gate anchors leave vertically washed rust on the concrete only.
uniform bool gate_concrete = false;
uniform float metal = 0.0;
// World height the silt reaches, how much of it, and the weed's band.
uniform float silt_top = 0.9;
uniform float silt = 0.0;
uniform float weed_top = 0.0;
uniform float rust = 0.0;
// Old boards: split along the grain, grey, green where they stay damp.
uniform float worn = 0.0;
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
	float shift = odd * 7.0;
	if (grained > 0.5) {
		vec2 uv = UV * scale + shift;
		c = texture(scan, uv).rgb;
		nm = texture(scan_normal, uv).rgb;
		arm = texture(scan_arm, uv).rgb;
	} else {
		vec3 ownw = own;
		if (panels > 0.0 || painted > 0.35) {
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
	if (worn > 0.0) {
		float split = smoothstep(0.80, 0.90, noise(vec2(UV.x * 1.7 + odd * 40.0, UV.y * 95.0 + odd * 9.0)));
		float grey_gone = noise(wp.xz * 1.3 + odd * 5.0) * 0.6 + noise(vec2(UV.x * 1.5, UV.y * 40.0) + odd * 21.0) * 0.4;
		col = mix(col, vec3(dot(col, vec3(0.3, 0.59, 0.11))) * vec3(0.98, 1.0, 1.02), 0.75 * worn);
		col *= mix(1.0, (0.50 + 0.85 * grey_gone) * (1.0 - 0.75 * split) * (0.66 + 0.62 * fract(odd * 13.7)), worn);
		col = mix(col, vec3(0.080, 0.084, 0.058), worn * 0.28 * smoothstep(0.58, 0.80, noise(wp.xz * 2.1 + 30.0)));
	}
	if (band.y > band.x) col = mix(col, band_colour * (0.75 + 0.5 * grey), smoothstep(band.x - 0.004, band.x + 0.004, own.y) * (1.0 - smoothstep(band.y - 0.004, band.y + 0.004, own.y)));
	col *= 0.86 + 0.28 * odd;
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
	col *= 1.0 - 0.35 * run;
	float bite = noise(own.xy * 5.0 + own.z * 4.0 + shift) * 0.45 + noise(own.zy * 21.0 + own.x * 17.0) * 0.33 + noise(own.xy * 71.0 + own.z * 53.0) * 0.22;
	if (metal > 0.5) {
		// Patina blotches and vertical runs that no rib or bay repeats.
		float streak = noise(vec2(own.x * 3.1 + 7.0, own.y * 0.45 + 3.0)) * 0.6 + noise(vec2(own.x * 8.7 + 1.0, own.y * 0.8)) * 0.4;
		bite = mix(bite, 0.35 + 0.55 * streak + 0.25 * (noise(own.xy * 0.7 + 21.0) - 0.5), 0.55);
	}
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
		col = mix(col, mix(weed, vec3(0.34, 0.33, 0.30), shell * 0.8), wet * 0.92);
		r = mix(r, 0.42, wet * (1.0 - shell));
		shine_here = mix(shine_here, 0.4, wet);
	}
	if (silt > 0.0) {
		float cover = (1.0 - smoothstep(silt_top - 0.18, silt_top + 0.12, wp.y + ragged)) * silt;
		cover *= 0.55 + 0.45 * smoothstep(0.25, 0.6, blot);
		cover = max(cover, silt * 0.35 * smoothstep(0.6, 0.95, normalize(wn).y) * blot);
		col = mix(col, silt_colour * (0.6 + 0.55 * blot), cover);
		r = mix(r, 0.72, cover);
		nm = mix(nm, vec3(0.5, 0.5, 1.0), cover * 0.6);
	}
	if (gate_concrete) {
        // Sluice face is not the whole dam: runoff starts at the embedded
        // guides/bolts at +/-2.5 m, under the visible metal slots. It tapers
        // downward rather than forming a repeating strip across the apron.
        float guide = exp(-pow((abs(wp.x)-2.50)/0.13,2.0));
        float edge = (1.0-smoothstep(25.40,25.82,wp.z))*smoothstep(24.55,24.94,wp.z);
        float drop = (1.0-smoothstep(1.24,3.45,wp.y))*smoothstep(0.85,1.15,wp.y);
        float anchor_run = guide*edge*drop*face*(0.38+0.62*run);
        col=mix(col,vec3(0.095,0.040,0.020)*(0.6+0.7*blot),anchor_run*0.72);
        float splash=(1.0-smoothstep(0.52,0.90,wp.y+ragged))*face;
        col=mix(col,vec3(0.075,0.083,0.04)*(0.5+0.9*blot),splash*0.34);
    }
    ALBEDO = col * mix(1.0, 0.66, rain_wet);
    METALLIC=metal*(1.0-rusted)*(1.0-painted);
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
