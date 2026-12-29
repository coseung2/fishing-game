shader_type spatial;
// Mist-only pale-bedrock derivative of WetStone.gdshader (exact 11fafb85).
// renderer: forward_plus
// Photoreal tier: a scanned stone (Poly Haven albedo, normal and ARM maps,
// world-space triplanar, as Fidelity.scan_material lays them) that is wet
// near the water. Fidelity.wet_scan_material builds it; MapBase.stone()
// uses it for shore and river stones when scanned. The web never loads it.
//
// Wetness follows the height above the water line, as real shore rock does:
//   - below the line and just above it, soaked: the porous surface darkens
//     (water fills the pores and stops the light scattering back out), its
//     roughness drops toward a water film, and the scan's fine relief
//     flattens under that film;
//   - the top of the wet band rises and falls a little with the lapping
//     water and is ragged, not a ruled line, from capillary wicking;
//   - on steep faces, drips run down from the band's top in streaks;
//   - water pools in upward-facing hollows a little higher up (glossy,
//     flat normal);
//   - a thin green-brown film of algae grows in the soaked part.

render_mode cull_back;

uniform sampler2D albedo_scan : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_scan : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D arm_scan : filter_linear_mipmap_anisotropic, repeat_enable;
// Repeats per metre, and a colour multiplied over the scan.
uniform float scale = 0.32;
uniform vec4 tint : source_color = vec4(1.0);
// World height of the still water surface.
uniform float water_y = 0.0;
// How far above the water the stone stays wet, in metres.
uniform float wet_height = 0.32;
// How dark soaked stone gets: 0 none, 1 the darkest porous rock.
uniform float porosity = 0.7;
// How much algae film grows in the soaked part.
uniform float algae = 0.35;
// The scan's relief. Fidelity.wet_scan_material sets it to SCAN_RELIEF,
// the same as the dry scan_material's normal_scale.
uniform float normal_depth = 1.2;
// How strongly the lapping water moves the wet line.
uniform float lap = 0.05;

// How much of the horizon the stone mirrors is wood and bank and not sky
// (0 open water). Without it a wet rock at the foot of a forest is rimmed
// white all round, like glass.
uniform float canopy = 0.0;
// How dark the drawn joints are: 1 on the broad cliff, less on a single stone,
// where the same lines cross it like straps.
uniform float joint_ink = 1.0;

varying vec3 wp;
varying vec3 wn;

float h3(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float vn(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h3(i), h3(i + vec3(1, 0, 0)), f.x), mix(h3(i + vec3(0, 1, 0)), h3(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(h3(i + vec3(0, 0, 1)), h3(i + vec3(1, 0, 1)), f.x), mix(h3(i + vec3(0, 1, 1)), h3(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

float fbm(vec3 p) {
	float s = 0.0;
	float a = 0.5;
	for (int k = 0; k < 4; k++) {
		s += a * vn(p);
		p *= 2.03;
		a *= 0.5;
	}
	return s;
}

vec3 tri_weights(vec3 n) {
	vec3 w = pow(abs(n), vec3(4.0));
	return w / (w.x + w.y + w.z);
}

vec3 tri(sampler2D s, vec3 p, vec3 w) {
	return texture(s, p.zy).rgb * w.x + texture(s, p.xz).rgb * w.y + texture(s, p.xy).rgb * w.z;
}

// Whiteout-blended triplanar normal in world space.
vec3 tri_normal(vec3 p, vec3 n, vec3 w) {
	vec3 tx = texture(normal_scan, p.zy).rgb * 2.0 - 1.0;
	vec3 ty = texture(normal_scan, p.xz).rgb * 2.0 - 1.0;
	vec3 tz = texture(normal_scan, p.xy).rgb * 2.0 - 1.0;
	tx = vec3(tx.xy * normal_depth + n.zy, abs(tx.z) * n.x);
	ty = vec3(ty.xy * normal_depth + n.xz, abs(ty.z) * n.y);
	tz = vec3(tz.xy * normal_depth + n.xy, abs(tz.z) * n.z);
	return normalize(tx.zyx * w.x + ty.xzy * w.y + tz.xyz * w.z);
}

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	// The mirror looks up from under the water (it lacks the eye's own layer,
	// ScanTrees.EYE_LAYER): what stands below the surface is not in it.
	if (canopy > 0.0 && (CAMERA_VISIBLE_LAYERS & 4u) == 0u && wp.y < water_y - 0.03) discard;
	vec3 n = normalize(wn);
	vec3 w = tri_weights(n);
	vec3 p = wp * scale;
	vec3 albedo = tri(albedo_scan, p, w) * tint.rgb;
	// Remap the actual dark CC0 seaside_rock scan to a plausible
	// pale granite reflectance (measured source median linear luma .051).
	// This is dry albedo, never emission or a fake fill light. Preserve
	// scan variation and the original normal/ARM and wet-film response.
	float granite_luma=max(dot(albedo,vec3(.2126,.7152,.0722)),.006);
	float granite_dry=clamp(.25*pow(granite_luma/.051,.70),.055,.63);
	// Weathered: about half as bright as a fresh face, greyer with lichen in
	// broad drifts, darker down the joints and where rain runs off the slope.
	float aged = fbm(wp * vec3(0.38, 0.9, 0.38) + vec3(17.0));
	float runs = fbm(vec3(wp.x * 1.7, wp.y * 0.22, wp.z * 1.7) + vec3(5.0));
	granite_dry *= mix(0.24, 0.50, smoothstep(0.30, 0.68, aged)) * mix(0.62, 1.0, smoothstep(0.32, 0.55, runs));
	// Joints: two sets of steep cracks and the sheets the face peels off in,
	// each line wandering, some of them closed.
	vec3 jp = wp + 0.35 * (vec3(fbm(wp * 0.9), fbm(wp * 0.9 + vec3(9.0)), fbm(wp * 0.9 + vec3(23.0))) - 0.5);
	float open_here = smoothstep(0.35, 0.6, fbm(wp * 0.7 + vec3(61.0)));
	float ja = abs(fract((jp.x * 0.83 + jp.z * 0.55) * 0.52) - 0.5) / 0.52;
	float jb = abs(fract((jp.x * -0.42 + jp.z * 0.91) * 0.31 + 0.37) - 0.5) / 0.31;
	float js = abs(fract((jp.y + 0.13 * jp.x) * 1.15) - 0.5) / 1.15;
	float crack = min(min(ja, jb), js + 0.03);
	float footprint = max(length(fwidth(wp)), 0.0001);
	float wide = max(footprint * 1.1, 0.032);
	// Real geometric ledges carry the large silhouette. This shallow bevel
	// is only the intervening microfracture relief in the scanned material.
	float fracture = smoothstep(wide, wide * 2.6 + 0.02, crack);
	granite_dry *= mix(1.0, mix(0.16, 1.0, fracture), (0.45 + 0.55 * open_here) * joint_ink);
	granite_dry *= mix(1.0, mix(0.72, 1.0, smoothstep(0.0, 0.32, crack)), joint_ink);
	// Black tide of lichen over the waterline, and speckled grain close by.
	granite_dry *= mix(0.42, 1.0, smoothstep(0.10, 0.62, wp.y - water_y + 0.5 * (fbm(wp * 1.3 + vec3(77.0)) - 0.5)));
	granite_dry *= (0.82 + 0.36 * vn(wp * 46.0)) * mix(0.78, 1.18, vn(wp * vec3(5.0, 2.2, 5.0)));
	albedo = mix((albedo / granite_luma) * granite_dry, vec3(granite_dry) * mix(vec3(0.98, 1.0, 0.98), vec3(1.16, 0.97, 0.88), smoothstep(0.40, 0.66, fbm(wp * 0.8 + vec3(91.0)))), 0.55);
	albedo = mix(albedo, albedo * vec3(0.80, 0.88, 0.66), 0.7 * smoothstep(0.50, 0.70, fbm(wp * 1.6 + vec3(41.0))));
	// Interlocking pale quartz, rose feldspar and dark mica. The original
	// scan remains the reflectance/relief source. Only mineral ratios vary;
	// use world-space anisotropic grain and fade before subpixel aliasing.
	float grain_visibility = 1.0 - smoothstep(0.018, 0.075, footprint);
	// Grains of the mineral are gone once a pixel is wider than them.
	if (grain_visibility > 0.0) {
		float mineral = vn(wp * vec3(18.0, 24.0, 19.0) + vec3(117.0));
		float small_grain = vn(wp * vec3(39.0, 34.0, 42.0) + vec3(27.0));
		float quartz = smoothstep(0.61, 0.80, mineral) * smoothstep(0.27, 0.64, small_grain);
		float feldspar = smoothstep(0.42, 0.60, mineral) * (1.0 - smoothstep(0.60, 0.72, mineral)) * smoothstep(0.45, 0.72, vn(wp * 13.0 + vec3(13.0)));
		float mica = 1.0 - smoothstep(0.22, 0.37, mineral);
		vec3 mineral_tint = vec3(1.0) + quartz * vec3(0.62, 0.70, 0.73) + feldspar * vec3(0.40, 0.06, 0.015) - mica * vec3(0.46, 0.43, 0.39);
		albedo *= mix(vec3(1.0), mineral_tint, grain_visibility);
	}
	vec3 arm = tri(arm_scan, p, w);
	if (canopy > 0.0) {
		// Old river rock: paler where it dries in the sun, stained in drifts, and
		// cracked along a few lines that run on through it.
		float drift = fbm(wp * 0.55 + vec3(11.0));
		albedo *= mix(0.72, 1.42, smoothstep(0.28, 0.68, drift));
		albedo = mix(albedo, albedo * vec3(1.18, 1.0, 0.78), smoothstep(0.45, 0.75, fbm(wp * 1.1 + vec3(31.0))));
		albedo *= mix(1.0, 1.35, smoothstep(0.35, 0.9, n.y) * smoothstep(0.05, 0.5, wp.y - water_y));
		float line = abs(vn(wp * vec3(0.9, 1.6, 0.9) + 0.35 * fbm(wp * 3.0)) - 0.5);
		albedo *= mix(0.42, 1.0, smoothstep(0.0, 0.028, line));
	}
	vec3 relief = tri_normal(p, n, w);
	// Convert the bounded joint-height derivative to a world normal.
	// Distant crack lines retain color but have no unstable fine slope.
	float fracture_height = fracture * 0.025 * open_here * (1.0 - smoothstep(0.035, 0.15, footprint));
	vec3 sigma_x = dFdx(wp);
	vec3 sigma_y = dFdy(wp);
	vec3 rx = cross(sigma_y, n);
	vec3 ry = cross(n, sigma_x);
	float jac = dot(sigma_x, rx);
	float hx = dFdx(fracture_height);
	float hy = dFdy(fracture_height);
	if (abs(jac) > 0.00000001) {
		vec3 slope = (rx * hx + ry * hy) / jac;
		slope *= min(1.0, 0.42 / max(length(slope), 0.0001));
		relief = normalize(relief - slope);
	}

	// The wet band's top: ragged from wicking, rising and falling with the
	// lapping water.
	float ragged = (fbm(wp * vec3(2.2, 0.6, 2.2)) - 0.5) * 0.22;
	float wash = lap * sin(TIME * 1.3 + dot(wp.xz, vec2(0.8, 0.5))) * (0.6 + 0.4 * vn(wp * 0.7 + vec3(TIME * 0.2)));
	float above = wp.y - water_y;
	float top = wet_height + ragged + wash;
	float soaked = 1.0 - smoothstep(top - 0.12, top + 0.04, above);
	// Porous cliff feet stay damp where the runoff follows joints. The
	// irregular capillary band is a restrained extension, never a ruler.
	float joint_wick = (1.0 - fracture) * open_here * (1.0 - smoothstep(top + 0.04, top + 0.48, above));
	soaked = max(soaked, 0.48 * joint_wick);
	// Drips run down steep faces from the band's top, in narrow streaks.
	float steep = 1.0 - smoothstep(0.35, 0.7, abs(n.y));
	float streak = smoothstep(0.6, 0.82, vn(vec3(wp.x * 7.0, wp.y * 0.6, wp.z * 7.0)));
	float drips = steep * streak * (1.0 - smoothstep(top, top + 0.55, above)) * step(top - 0.12, above);
	// Water pooled in upward hollows a little above the band (the scan's
	// occlusion marks the hollows).
	float up = smoothstep(0.75, 0.95, n.y);
	float hollow = 1.0 - smoothstep(0.45, 0.75, arm.r);
	float pool = up * hollow * (1.0 - smoothstep(top, top + 0.6, above));
	float wet = clamp(max(soaked, max(drips * 0.75, pool)), 0.0, 1.0);

	// Soaked stone: darker by porosity (pores filled with water), a touch
	// more saturated, with a film of algae low down.
	float lum = dot(albedo, vec3(0.299, 0.587, 0.114));
	vec3 saturated = mix(vec3(lum), albedo, 1.15);
	vec3 dark = saturated * mix(1.0, 0.38, porosity);
	// Weed film only where the stone is soaked: no noise for it above.
	float film = 0.0;
	if (soaked > 0.0) film = algae * (1.0 - 0.7 * (1.0 - smoothstep(-0.06, 0.0, above))) * soaked * (1.0 - smoothstep(-0.25, 0.0, above - top + 0.1)) * smoothstep(0.35, 0.7, fbm(wp * 1.6 + vec3(5.0)));
	dark = mix(dark, vec3(0.06, 0.075, 0.035), film * 0.7);
	// Under the water it is the water that darkens a stone.
	float drowned = (1.0 - smoothstep(-0.06, 0.0, above));
	ALBEDO = mix(albedo, dark, wet * mix(1.0, 0.45, drowned)) * mix(1.0, 1.0 + 0.35 * canopy, drowned);

	// A water film smooths the surface and hides the fine relief.
	float rough = arm.g;
	ROUGHNESS = mix(rough, mix(mix(0.22, 0.40, canopy), mix(0.05, 0.18, canopy), max(pool, soaked * 0.6)), wet);
	METALLIC = 0.0;
	SPECULAR = mix(0.5, 0.55, wet);
	// Under the water there is no film of it to shine: the surface above does that.
	ROUGHNESS = mix(ROUGHNESS, 0.85, drowned);
	SPECULAR = mix(SPECULAR, 0.05, drowned);
	AO = arm.r;
	AO_LIGHT_AFFECT = 0.3;
	vec3 nw = normalize(mix(relief, n, wet * mix(0.45, 0.9, pool) * (1.0 - 0.6 * canopy)));
	if (canopy > 0.0) {
		vec3 to_eye = normalize(CAMERA_POSITION_WORLD - wp);
		float sky = smoothstep(0.15, 0.85, reflect(-to_eye, nw).y);
		SPECULAR *= mix(1.0, mix(0.12, 0.9, sky), canopy);
	}
	NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
}
