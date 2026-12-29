shader_type spatial;
// renderer: forward_plus
// The open sea far from any shore (OpenSea.gd puts it in the place of
// WaterReal.gdshader, whose uniforms it keeps, so Lake's ring, WeatherLook's
// hour and MapBase's rises work on it unchanged; its name ends the same way
// for them too).
//
// A lake mirrors a picture; a sea is a crowd of small tilted faces, each
// showing its own piece of sky. So here:
//   - the wind sea comes from one tile of a real wave spectrum (SeaWaves.gd)
//     laid at four sizes, from fifteen-metre waves to ripples, each running
//     at its own speed; the swell under it is the shared one;
//   - what is too fine to draw at a distance is not dropped: the tile keeps
//     the mean square of its slopes, and that much roughness is given to the
//     mirror and to the sun, whose road over the water widens with distance;
//   - every reflected ray is turned by the wave it leaves from, and Fresnel
//     is taken face by face, which is what makes a sea darker than its sky.
render_mode blend_mix, depth_draw_always, cull_back, specular_schlick_ggx, ambient_light_disabled;

const float WATER_F0 = 0.02;

varying vec3 wp;

uniform sampler2D surface : filter_linear, repeat_disable;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform sampler2D bed_depth : hint_depth_texture, filter_nearest;
// Slope x, slope z (in standard deviations) and their mean square.
uniform sampler2D waves : filter_linear_mipmap_anisotropic, repeat_enable, hint_default_black;
uniform bool bite_ring = false;
uniform vec3 ring = vec3(0.0, 0.0, 10.0);
uniform vec4 risen = vec4(0.0);
uniform vec3 deep = vec3(0.05, 0.12, 0.16);
uniform vec3 shallow = vec3(0.08, 0.20, 0.24);
uniform vec3 reflect_far = vec3(1.0);
uniform vec3 reflect_near = vec3(1.0);
uniform float swell = 0.0;
uniform float murk = 1.0;
uniform float clarity = 1.0;
uniform float shore_foam = 0.35;
uniform float wave_strength = 1.0;
uniform vec3 absorb = vec3(0.42, 0.075, 0.06);
uniform float refraction = 0.03;
uniform float roughness = 0.10;
uniform float sunlight = 1.0;
uniform float rain = 0.0;
uniform float daylight = 1.0;
// Which way the wind sea runs.
uniform vec2 run_to = vec2(0.24, 0.97);
// Rocks that break the swell: centre x, z, radius, how hard it breaks.
uniform vec4 rocks[6];
// How far that rock's foot reaches in 48 directions, from +x round by +z
// (OpenSea.gd measures it); 0: a plain round one.
uniform float skirt[48];
// The hull the angler stands on: half its beam, z of its bow and stern at the
// water. Its side throws the wavelets back in a line of froth.
uniform vec3 hull = vec3(0.0);
// The waterline plan: eight (z, half-breadth) points from stern to bow, so
// foam and the lapping wet band hug the real hull and not a wider box.
uniform vec4 hull_wl[10];

// Hulls, the rock, the buoy: middle x, z, half breadth, how far their dark
// reaches; and which way each lies (x, z) and half its length.
uniform vec4 close_by[8];
uniform vec4 close_lie[8];

// Fish feeding at the surface (SeaBoil.gd): x, z, how wide, how hard; and the
// way they are going.
uniform vec4 boil = vec4(0.0);
uniform vec2 boil_way = vec2(0.0, 1.0);

// The sea shifts past the boat (OpenSea.gd): the sea's own coordinates of a
// surface point are its world x, z plus this. Zero where the two are one.
uniform vec2 sea_offset = vec2(0.0);
// Which way the hull under the angler points in the world (x, z); its bow at
// -z at rest.
uniform vec2 hull_way = vec2(0.0, -1.0);
// Which way the sun stands in the world (x, y, z), for breaking its road into glints.
uniform vec3 sun_way = vec3(0.0, 0.6, 0.8);

// Metres from a point of the water to such a thing's side.
float off_thing(int i, vec2 at) {
	vec2 to = at - close_by[i].xy;
	vec2 way = close_lie[i].xy;
	float along = dot(to, way), side = dot(to, vec2(-way.y, way.x));
	// Pointed forward (against `way`), round behind.
	float fore = clamp((-along / close_lie[i].z - 0.1) / 0.9, 0.0, 1.0);
	float wide = close_by[i].z * (i == 1 || i == 2 ? 1.0 : 1.0 - fore * fore);
	return length(max(vec2(abs(along) - close_lie[i].z, abs(side) - wide), vec2(0.0)));
}

// The same for the boat at the world's origin, which turns on its helm: `p`
// is a world point, so it is measured in the boat's own frame (close_by[0]
// and close_lie[0] keep her breadth and length, her lying way against +z).
float off_own(vec2 p) {
	vec2 way = -hull_way;
	vec2 to = p - hull_way * (-close_by[0].y);
	float along = dot(to, way), side = dot(to, vec2(-way.y, way.x));
	float fore = clamp((-along / close_lie[0].z - 0.1) / 0.9, 0.0, 1.0);
	float wide = close_by[0].z * (1.0 - fore * fore);
	return length(max(vec2(abs(along) - close_lie[0].z, abs(side) - wide), vec2(0.0)));
}

// Half the hull's waterline breadth at boat-local z, from hull_wl.
float hull_half(float z) {
	if (z >= hull_wl[0].x) return hull_wl[0].y;
	for (int i = 0; i < 9; i++) {
		if (z <= hull_wl[i].x && z >= hull_wl[i + 1].x) {
			float f = (hull_wl[i].x - z) / max(hull_wl[i].x - hull_wl[i + 1].x, 1e-4);
			return mix(hull_wl[i].y, hull_wl[i + 1].y, f);
		}
	}
	return hull_wl[9].y;
}

// Metres from a water point to the real waterline outline of the angler's
// hull, which turns at the origin on its helm.
float off_hull(vec2 p) {
	float along = dot(p, hull_way);
	float side = dot(p, vec2(-hull_way.y, hull_way.x));
	float z = -along;
	float half = hull_half(z);
	float fore = max(along - 8.30, 0.0);
	float aft = max(-7.55 - along, 0.0);
	return length(vec2(max(abs(side) - half, 0.0), max(fore, aft)));
}

// A world point's distance to thing `i`: the boat is at the origin, the rest
// lie in the sea's own coordinates.
float off_any(int i, vec2 p, vec2 off) {
	return i == 0 ? off_own(p) : off_thing(i, p + off);
}

vec3 lin(vec3 c) {
	return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
}

#include "res://maps/Swell.gdshaderinc"
#include "res://maps/Mirror.gdshaderinc"
#include "res://maps/photoreal/LiveWater.gdshaderinc"

vec2 cell_chance(vec2 p) {
	p = vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)));
	return fract(sin(p) * 43758.5453);
}

// Drops landing, as in WaterReal.
vec2 rain_gradient(vec2 x, float px) {
	vec2 g = vec2(0.0);
	for (int o = 0; o < 3; o++) {
		vec2 q = x * (3.1 + 1.3 * float(o)) + float(o) * 13.7;
		vec2 cell = floor(q);
		float late = n(cell * 7.3 + 1.7) * 9.0 + TIME * 1.35;
		float turn = floor(late);
		vec2 to = fract(q) - 0.25 - 0.5 * cell_chance(cell + turn * 3.1);
		float d = length(to);
		float age = fract(late);
		float w = (d - age * 0.42) * 38.0;
		float on = step(cell_chance(cell + turn * 5.7).x, rain);
		g += to / max(d, 0.001) * cos(w) * exp(-w * w * 0.10) * (1.0 - age) * (1.0 - age) * 0.34 * on;
	}
	return g * (1.0 - smoothstep(0.010, 0.05, px));
}

// Water broken from below by many fish at once: at each of three sizes, cells
// where one breaks, then another. xy: slope; z: how white it is there.
vec3 seething(vec2 x, float hard, float px) {
	vec3 sum = vec3(0.0);
	for (int o = 0; o < 3; o++) {
		float size = 0.62 + 0.46 * float(o);
		vec2 q = (x + vec2(n(x * 0.9 + 3.0 * float(o)), n(x * 0.8 + 17.0)) * 0.8) / size + float(o) * 21.3;
		vec2 cell = floor(q);
		float late = n(cell * 5.3 + 2.9) * 9.0 + TIME * (1.55 - 0.35 * float(o));
		float turn = floor(late), age = fract(late);
		vec2 luck = cell_chance(cell + turn * 4.7);
		if (luck.x > hard * 0.80) continue;
		vec2 to = (fract(q) - 0.32 - 0.36 * cell_chance(cell + turn * 2.3)) * size;
		float d = length(to), left = 1.0 - age;
		// A hump heaved up that falls into rings.
		float w = (d - age * 0.34 * size) * 17.0 / size;
		sum.xy += to / max(d, 0.01) * cos(w) * exp(-w * w * 0.16) * left * (0.30 + 0.40 * luck.y) * (1.0 - smoothstep(0.05, 0.25, px));
		sum.z = max(sum.z, (1.0 - smoothstep(0.02, (0.10 + 0.30 * age) * size, d)) * left * left * (0.5 + 0.7 * luck.y));
	}
	return sum;
}

// One laying of the tile: `size` metres across, turned by `turn` from the
// wind, its waves running at `pace` m/s and standing `tall` (their slope's
// standard deviation). Adds its slope to xy and the slope too fine to see to z.
void lay(inout vec3 sum, vec2 x, float size, float turn, float pace, float tall) {
	float c = cos(turn), s = sin(turn);
	vec2 along = vec2(run_to.x * c - run_to.y * s, run_to.x * s + run_to.y * c);
	vec2 side = vec2(-along.y, along.x);
	vec2 q = vec2(dot(x, along) - pace * TIME, dot(x, side)) / size + turn * 3.7;
	vec3 t = texture(waves, q, -0.35).rgb;
	vec2 g = t.rg;
	sum.xy += (along * g.x + side * g.y) * tall;
	sum.z += max(t.b - dot(g, g), 0.0) * tall * tall;
}

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (swell > 0.0) {
		float s = swell * swell_shape(wp.xz + sea_offset, swell_time);
		VERTEX.y += s;
		wp.y += s;
	}
}

// White water in lace: 0 none to 1 whole, thinned by `amount`.
float lace(vec2 p, float amount) {
	vec2 q = p + 0.35 * vec2(n(p * 1.3 + TIME * 0.17), n(p * 1.5 - TIME * 0.15));
	float v = n(q * 1.9 + TIME * 0.10) * 0.36 + n(q * 4.7 - TIME * 0.17) * 0.30 + n(q * 12.0 + TIME * 0.24) * 0.20 + n(q * 27.0) * 0.14;
	return smoothstep(1.02 - amount, 1.30 - amount, v + 0.28);
}

// Broken threads of foam along a hull, band-limited so they do not turn into
// a checker of dashes when seen from the masthead.
float hull_threads(vec2 p, float edge, float eye) {
	vec2 q = p + 0.55 * vec2(n(p * 0.75 + 3.0), n(p * 0.75 - 5.0)) / (1.0 + eye * 0.04);
	float f = n(q * 1.70 + TIME * 0.06) * 0.44 + n(q * 3.70 - TIME * 0.05) * 0.34 + n(q * 7.10 + TIME * 0.03) * 0.22;
	f *= mix(0.30, 1.0, 1.0 - smoothstep(16.0, 46.0, eye));
	float gap = smoothstep(0.38, 0.78, n(q * 0.62 + vec2(0.0, 11.0)));
	return smoothstep(0.56, 0.76, f * (0.45 + 0.55 * edge) + 0.10 * edge) * gap * edge;
}

// Metres of water before whatever stands behind it here; far, where that
// thing stands before the water instead.
float water_before(vec2 uv, mat4 unproject, float surface_at) {
	vec4 b = unproject * vec4(uv * 2.0 - 1.0, texture(bed_depth, uv).r, 1.0);
	float d = length(b.xyz / b.w) - surface_at;
	return d < -0.03 ? 60.0 : max(d, 0.0);
}

void fragment() {
	vec3 from_eye = wp - CAMERA_POSITION_WORLD;
	float eye_distance = length(from_eye);
	vec3 view_dir = from_eye / max(eye_distance, 0.0001);
	float px = max(length(fwidth(wp.xz)), 0.0005);
	// The sea's own coordinates: what is fixed in the sea (its waves, swell,
	// rocks and boils) is read there. The bobber's ring and the fish rising
	// stay round the angler, in the world's.
	vec2 ocean = wp.xz + sea_offset;

	// Wind streaks: long bands down the wind are roughened, the slicks between
	// them left smooth; low waves of 10 to 30 m carry ripples and this texture.
	vec2 wind = normalize(run_to + vec2(1e-5));
	vec2 across = vec2(-wind.y, wind.x);
	vec2 wf = vec2(dot(ocean, wind), dot(ocean, across));
	float streak = n(wf * vec2(0.026, 0.15) - vec2(TIME * 0.035, TIME * 0.012)) * 0.62
		+ n(wf * vec2(0.064, 0.36) - vec2(TIME * 0.055, 0.0) + 7.3) * 0.38;
	float ruffle = mix(0.44, 1.42, smoothstep(0.30, 0.70, streak));
	vec3 sea = vec3(0.0);
	lay(sea, ocean, 43.0, 0.10, 3.0, 0.020);
	lay(sea, ocean, 28.0, -0.42, 2.2, 0.036);
	lay(sea, ocean, 18.3, 0.55, 1.75, 0.046 * mix(0.85, 1.12, ruffle));
	lay(sea, ocean, 11.7, -0.72, 1.35, 0.050 * ruffle);
	lay(sea, ocean, 5.0, 0.85, 0.90, 0.070 * ruffle);
	lay(sea, ocean, 2.1, -1.0, 0.55, 0.070 * ruffle);
	lay(sea, ocean, 0.82, 0.35, 0.34, 0.040 * ruffle * (1.0 - smoothstep(24.0, 110.0, eye_distance)));
	// Near the eye the tile's own ripples can stretch along the view; a little
	// isotropic chop breaks them up into fine, round wavelets.
	float near_rip = (1.0 - smoothstep(8.0, 60.0, eye_distance)) * ruffle * wave_strength;
	vec2 rp = ocean * 2.7 + vec2(TIME * 0.45, -TIME * 0.31);
	float r0 = n(rp);
	vec2 rg = vec2(n(rp + vec2(0.08, 0.0)) - r0, n(rp + vec2(0.0, 0.08)) - r0) / 0.08;
	vec2 rp2 = ocean * 6.1 + vec2(-TIME * 0.50, TIME * 0.37) + 11.0;
	float r1 = n(rp2);
	rg += vec2(n(rp2 + vec2(0.06, 0.0)) - r1, n(rp2 + vec2(0.0, 0.06)) - r1) / 0.06 * 0.55;
	vec2 grad = sea.xy * wave_strength + rg * 0.032 * near_rip;
	float unseen = sea.z * wave_strength * wave_strength + 0.012 * near_rip * near_rip;
	vec2 swp = ocean;
	float sw_patch = 1.0;
	if (swell > 0.0) {
		// Bend and break the long swell's readable slope so its crests never
		// settle into an even row of stripes across the sea.
		swp = ocean + 3.4 * (vec2(n(ocean * 0.045 + vec2(swell_time * 0.018, 0.0)), n(ocean * 0.052 + 7.3)) - 0.5);
		sw_patch = 0.48 + 0.68 * n(ocean * 0.085 + 19.0);
		float e = 0.6;
		// The long low swell is made readable on screen: its broad slopes tilt
		// the reflected sky and glints more than the small chop around them.
		grad += 1.55 * swell * sw_patch * vec2(
			swell_shape(swp + vec2(e, 0.0), swell_time) - swell_shape(swp - vec2(e, 0.0), swell_time),
			swell_shape(swp + vec2(0.0, e), swell_time) - swell_shape(swp - vec2(0.0, e), swell_time)) / (2.0 * e);
	}
	// What touches the water near the angler (LiveWater.gd): the bobber, the
	// trolling lure's path and the drops that fall back, carried by the same
	// grid WaterReal uses. It lives in world coordinates, as the water's
	// surface itself does; the sea's own offset below is only for the swells.
	float live = live_here(wp.xz);
	vec4 moved = vec4(0.0);
	vec2 live_away = normalize(from_eye.xz + vec2(1e-5));
	float live_px = max(abs(dot(dFdx(wp.xz), live_away)), abs(dot(dFdy(wp.xz), live_away)));
	if (live > 0.0) {
		moved = live_water(wp.xz, live_away * live_px) * live;
		grad += moved.rg;
	}
	// The bobber's ring and the last fish to rise, as in WaterReal.
	vec2 to_ring = wp.xz - ring.xy;
	float ring_r = length(to_ring);
	float dist = ring_r - ring.z * (bite_ring ? 0.74 : 1.23);
	float ring_fade = 1.0 - smoothstep(0.0, bite_ring ? 1.25 : 3.0, ring.z);
	if (bite_ring) ring_fade *= 0.56;
	grad += to_ring / max(ring_r, 0.001) * (cos(dist * 21.0) * 21.0 - 3.0 * sign(dist) * sin(dist * 21.0)) * exp(-abs(dist) * 3.0) * 0.0050 * ring_fade * (1.0 - live);
	if (risen.w > 0.0) {
		vec2 to_rise = wp.xz - risen.xy;
		float r = length(to_rise);
		float off = r - risen.z * 0.62;
		float left = (1.0 - smoothstep(0.4, 4.0, risen.z)) * risen.w * (1.0 - live);
		grad += to_rise / max(r, 0.001) * (cos(off * 11.0) * 11.0 - 2.0 * sign(off) * sin(off * 11.0)) * exp(-abs(off) * 2.0) * 0.011 * left * smoothstep(0.0, 0.35, r) * (1.0 - smoothstep(0.05, 0.22, px));
	}
	if (rain > 0.0) {
		grad += rain_gradient(ocean, px);
		unseen += 0.012 * rain;
	}
	float seethe = 0.0, thrown_up = 0.0, stale = 0.0;
	if (boil.w > 0.004) {
		vec2 to = ocean - boil.xy;
		float ragged = 0.55 * (n(ocean * 0.42 + TIME * 0.23) - 0.5) + 0.30 * (n(ocean * 1.3 - TIME * 0.31) - 0.5);
		float out_ = length(to) / boil.z + ragged;
		seethe = boil.w * (1.0 - smoothstep(0.45, 1.08, out_));
		if (seethe > 0.004) {
			vec3 s = seething(ocean, seethe, px);
			grad += s.xy;
			thrown_up = s.z;
			unseen += 0.030 * seethe;
		}
		// Where they have been the froth lies a while, drawn out behind them.
		vec2 lee = vec2(dot(to, -boil_way), dot(to, vec2(-boil_way.y, boil_way.x))) / boil.z;
		stale = boil.w * smoothstep(-0.7, 0.2, lee.x) * exp(-max(lee.x, 0.0) * 0.95) * exp(-lee.y * lee.y * 2.0);
	}
	vec3 nw = normalize(vec3(-grad.x, 1.0, -grad.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);

	// --- What lies under the water.
	float surface_at = length(VERTEX);
	float thick = water_before(SCREEN_UV, INV_PROJECTION_MATRIX, surface_at);
	// Along the edge of a thing nearer than the water the smoothed depth lies
	// anywhere between the two: a depth no neighbour shares is not there.
	vec2 one = 1.5 / VIEWPORT_SIZE;
	thick = max(thick, min(water_before(SCREEN_UV + one, INV_PROJECTION_MATRIX, surface_at), water_before(SCREEN_UV - one, INV_PROJECTION_MATRIX, surface_at)));
	vec2 tilt = (VIEW_MATRIX * vec4(nw - vec3(0.0, 1.0, 0.0), 0.0)).xy;
	vec2 bend = vec2(tilt.x, -tilt.y) * refraction * clamp(thick * 0.8, 0.0, 1.0) / (1.0 + eye_distance * 0.02);
	vec2 uv_r = clamp(SCREEN_UV + bend, vec2(0.001), vec2(0.999));
	vec3 deep_c = lin(deep) * daylight;
	vec3 shallow_c = lin(shallow) * daylight;
	vec3 sigma = absorb * mix(3.0, 1.0, clamp(murk, 0.0, 1.0)) / max(clarity, 0.08);
	// Light comes up through the thin backs of the waves leaning our way.
	float lit_back = clamp(0.5 + 1.6 * dot(grad, view_dir.xz) + 0.64 * swell_shape(swp, swell_time) * (0.55 + 0.45 * sw_patch), 0.0, 1.0);
	vec3 water_c = mix(deep_c, shallow_c, lit_back * lit_back * 0.8);
	// The wavelets too fine to draw each bend it their own way, and the more
	// the deeper it lies: a fish two metres down has no hard edge.
	vec3 under = water_c;
	const vec2 ROUND[9] = vec2[](vec2(0.0), vec2(1.0, 0.41), vec2(-0.41, 1.0), vec2(-1.0, -0.41), vec2(0.41, -1.0), vec2(0.21, 0.55), vec2(-0.55, 0.21), vec2(-0.21, -0.55), vec2(0.55, -0.21));
	vec2 grain = vec2(PROJECTION_MATRIX[0][0], PROJECTION_MATRIX[1][1]) * 0.5 / eye_distance;
	for (int i = 0; i < 9; i++) {
		vec2 at = clamp(uv_r + ROUND[i] * grain * min(thick, 3.0) * 0.0055, vec2(0.001), vec2(0.999));
		float down = water_before(at, INV_PROJECTION_MATRIX, surface_at);
		if (down > 20.0) continue;
		// Read sharp: a blurred picture would mix in the bright haze that is
		// painted behind the water. And nothing that deep is brightly lit.
		vec3 seen = min(textureLod(screen_tex, at, 0.0).rgb, mix(vec3(4.0), vec3(0.45, 0.26, 0.26) * daylight, smoothstep(0.15, 0.8, down)));
		under += (seen - water_c) * exp(-sigma * down) / 9.0;
	}
	// Close to the hull there is nothing to see through the refraction: the
	// lower hull and rope stay hidden rather than ghosting as pale cords.
	// The anchor line ahead of the stem is the one thing kept in the
	// refraction, so it runs on underwater instead of being cut at the surface.
	float reveal = smoothstep(3.0, 4.6, off_own(wp.xz));
	float rope_zone = 0.0;
	if (hull.x > 0.0) {
		float a_along = dot(wp.xz, hull_way);
		float a_side = dot(wp.xz, vec2(-hull_way.y, hull_way.x));
		rope_zone = smoothstep(8.45, 8.80, a_along) * (1.0 - smoothstep(12.6, 13.6, a_along)) * (1.0 - smoothstep(3.0, 4.0, abs(a_side)));
		reveal = max(reveal, rope_zone * 0.92);
	}
	under = mix(water_c, under, reveal);
	// Right where the anchor line runs under the surface, show that dark wet
	// rope through the thin water instead of losing it to the deep colour.
	if (rope_zone > 0.0) {
		float rope_down = water_before(SCREEN_UV, INV_PROJECTION_MATRIX, surface_at);
		float rope_under = (1.0 - smoothstep(0.20, 2.20, rope_down)) * step(0.02, rope_down);
		float rope_show = clamp(rope_zone * rope_under, 0.0, 1.0) * 0.94;
		vec3 rope_seen = textureLod(screen_tex, clamp(SCREEN_UV, vec2(0.002), vec2(0.998)), 0.0).rgb;
		under = mix(under, rope_seen * vec3(.62, .70, .76), rope_show);
		reveal = max(reveal, rope_show);
	}

	// --- What it throws back: ten faces across the spread of slopes too fine
	// to draw, each with its own Fresnel and its own way out.
	float spread = sqrt(unseen * 0.5);
	// How near the thing is that this water mirrors: a wave turns the picture
	// of a hull a yard off by a yard's worth, and that of the sky right round.
	// Without it a hull's reflection is strewn about in crumbs.
	float reach = 1e4;
	float dark = 0.0;
	vec2 ahead = normalize(view_dir.xz + vec2(1e-5));
	for (int i = 0; i < 8; i++) {
		if (close_by[i].z <= 0.0) continue;
		float d = off_any(i, wp.xz, sea_offset);
		float shade_far = close_by[i].w;
		dark = max(dark, exp(-d * 2.2 / shade_far));
		if (d > 60.0) continue;
		// Does the ray come to it, going on over the water?
		float hit = min(off_any(i, wp.xz + ahead * d, sea_offset), min(off_any(i, wp.xz + ahead * (d * 1.5 + 0.5), sea_offset), off_any(i, wp.xz + ahead * (d * 2.4 + 1.0), sea_offset)));
		reach = min(reach, mix(1e4, d + 0.4, 1.0 - smoothstep(0.0, 1.6 + 0.8 * d, hit)));
	}
	// Near rocks, hull or buoy the mirror is kept nearly straight, so their
	// reflection is not smeared down the wave into moss-like vertical streaks.
	float near_mirror = 1.0 - smoothstep(0.0, 70.0, reach);
	float turned = reach / (reach + eye_distance * mix(0.55, 0.05, near_mirror));
	float flip = sign(PROJECTION_MATRIX[1][1]);
	vec2 straight;
	if (mirror_given) {
		straight = mirror_way_uv(vec3(view_dir.x, -view_dir.y, view_dir.z), flip);
	} else {
		vec4 straight_v = VIEW_MATRIX * vec4(view_dir, 0.0);
		vec4 straight_c = PROJECTION_MATRIX * vec4(straight_v.xy, min(straight_v.z, -0.12), 1.0);
		straight = straight_c.xy / straight_c.w * 0.5 + 0.5;
		straight.y = 1.0 - straight.y;
	}
	vec2 back = -normalize(view_dir.xz + vec2(1e-5));
	vec3 thrown = vec3(0.0);
	float share = 0.0;
	float weight = 0.0;
	const float AT[10] = float[](-1.35, -0.97, -0.59, -0.21, 0.17, 0.55, 0.93, 1.31, 1.69, 2.07);
	const float HOW[10] = float[](0.40, 0.62, 0.84, 0.98, 0.99, 0.86, 0.65, 0.42, 0.24, 0.12);
	for (int i = 0; i < 10; i++) {
		vec2 g = grad - back * AT[i] * spread * 0.58;
		vec3 face = normalize(vec3(-g.x, 1.0, -g.y));
		float seen = dot(face, -view_dir);
		float w = HOW[i] * max(seen, 0.004);
		float f = WATER_F0 + (1.0 - WATER_F0) * pow(1.0 - clamp(seen, 0.0, 1.0), 5.0);
		vec3 out_way = reflect(view_dir, face);
		// A ray thrown down meets another wave, and from there the sky.
		out_way.y = abs(out_way.y);
		// The mirror was taken from under the water: find that ray in it.
		vec2 uv;
		if (mirror_given) {
			uv = mirror_way_uv(out_way, flip);
		} else {
			vec4 v = VIEW_MATRIX * vec4(out_way.x, -out_way.y, out_way.z, 0.0);
			vec4 clip = PROJECTION_MATRIX * vec4(v.xy, min(v.z, -0.12), 1.0);
			uv = clip.xy / clip.w * 0.5 + 0.5;
			uv.y = 1.0 - uv.y;
		}
		uv = mix(straight, uv, turned);
		vec3 mir = lin(mirror_read(surface, uv, 0.003, 0.997));
		// Keep the sky's own picture; the sun's road is made below on the wave
		// faces themselves, not taken from a blown-out mirror highlight.
		mir = min(mir, vec3(1.15));
		thrown += mir * w * f;
		share += w * f;
		weight += w;
	}
	thrown /= weight;
	share /= weight;
	float near_water = 1.0 - smoothstep(8.0, 60.0, eye_distance);
	// The sun's road is made here, facet by facet: a tight lobe on the waves
	// that actually turn the sun to the eye. Near it breaks into separate
	// sparkles, far it is only a narrow silver band; never a white plate.
	vec3 sun_dir = normalize(sun_way);
	float sun_ndoth = max(dot(nw, normalize(sun_dir - view_dir)), 0.0);
	float sun_rough = clamp(sqrt(unseen * 0.5) + 0.052, 0.045, 0.62);
	float sun_exp = clamp(2.0 / (sun_rough * sun_rough) - 2.0, 4.0, 210.0);
	float sun_spec = pow(sun_ndoth, sun_exp);
	float sun_fres = WATER_F0 + (1.0 - WATER_F0) * pow(1.0 - clamp(dot(nw, -view_dir), 0.0, 1.0), 5.0);
	float twinkle = n(ocean * vec2(5.3, 6.1) + vec2(TIME * 0.9, -TIME * 1.1)) * 0.55
		+ n(ocean * vec2(12.0, 14.0) - vec2(TIME * 1.6, TIME * 0.8)) * 0.45;
	float spark = mix(0.50, 1.0, smoothstep(0.26, 0.70, twinkle));
	float sun_day = smoothstep(0.25, 0.8, daylight);
	vec3 sun_col = mix(vec3(0.78, 0.86, 1.0), vec3(1.0, 0.94, 0.84), sun_day);
	vec3 glint_c = sun_col * sun_spec * sun_fres * mix(2.3, 5.2, sun_day) * spark * mix(1.1, 0.9, near_water);
	// Under a hull's side or a rock's the sea looks up at it and not at the sky.
	vec3 color = (under * (1.0 - share) * (1.0 - 0.45 * dark)
		+ (thrown + glint_c) * mix(reflect_far, reflect_near, near_water) * (1.0 - 0.35 * dark));

	// --- White water.
	vec3 sky_avg = (textureLod(surface, mirror_tex(vec2(0.25, 0.3)), 0.0).rgb + textureLod(surface, mirror_tex(vec2(0.75, 0.3)), 0.0).rgb
		+ textureLod(surface, mirror_tex(vec2(0.25, 0.7)), 0.0).rgb + textureLod(surface, mirror_tex(vec2(0.75, 0.7)), 0.0).rgb) * 0.25;
	float scene_light = clamp(dot(lin(sky_avg), vec3(0.2126, 0.7152, 0.0722)) * 1.7 + 0.03, 0.03, 1.2);
	float white = 0.0;
	float wet_band = 0.0;
	float heave = swell_shape(ocean, swell_time);
	for (int i = 0; i < 6; i++) {
		vec4 rock = rocks[i];
		if (rock.w <= 0.0) continue;
		vec2 to = ocean - rock.xy;
		float far = length(to);
		if (far > rock.z * 3.2 + 14.0) continue;
		float a = atan(to.y, to.x);
		float shape = 1.0 + 0.16 * sin(a * 3.0 + rock.x) + 0.09 * sin(a * 7.0 + rock.y);
		float off = far - rock.z * shape;
		if (i == 0 && skirt[0] > 0.0) {
			// The first rock's own outline at the water, all the way round it.
			float q = fract(a / TAU + 1.0) * 48.0;
			int k = int(q);
			off = far - mix(skirt[k % 48], skirt[(k + 1) % 48], fract(q));
		}
		// It breaks on the side the swell comes from and is dragged off in the lee.
		float side = dot(to / max(far, 0.01), run_to);
		float surge = smoothstep(-0.5, 0.8, heave + 0.5 * sin(a * 2.0 + TIME * 0.33));
		float reach = rock.w * mix(4.5, 2.2, side * 0.5 + 0.5) * (0.35 + 0.85 * surge);
		float amount = 1.0 - smoothstep(-0.4, reach, off);
		white = max(white, lace(to * 0.55, amount * (0.36 + 0.28 * surge)));
		// Old foam stretched down the current from a big reef only: a small
		// buoy leaves no lone white streak on the water.
		if (rock.z > 2.0) {
			vec2 lee = vec2(dot(to, run_to), dot(to, vec2(-run_to.y, run_to.x)));
			float tail = smoothstep(0.0, rock.z, lee.x) * exp(-lee.x / (rock.z * 2.4)) * exp(-pow(lee.y / (rock.z * 0.95), 2.0));
			white = max(white, 0.45 * lace(vec2(lee.x * 0.22, lee.y * 0.8) + 7.0, tail * 0.36));
		}
	}
	if (hull.x > 0.0) {
		// Her hull is at the world's origin and turns on her helm: measure the
		// point in the boat's frame, bow the way hull_way points.
		float along_f = dot(wp.xz, hull_way);
		// The real waterline plan: foam and the lapping wet band hug the hull
		// herself, not a wider box round her.
		float off = off_hull(wp.xz);
		if (off < 0.27) {
			// Hull-section coordinates: along her side and out from the paint.
			// Every noise below is continuous in these two, so the froth tears
			// into little runs along the hull, never into square plates.
			vec2 hc = vec2(along_f, off);
			float h_lap = 0.5 + 0.5 * sin(TIME * 0.95 - along_f * 0.62 + 2.0 * n(ocean * 0.38));
			// A dark wet breath of water clings to her side 5-12 cm and falls.
			float h_reach = 0.055 + 0.055 * h_lap * (0.55 + 0.45 * n(ocean * 0.65 + 3.0));
			wet_band = max(wet_band, 1.0 - smoothstep(0.0, h_reach, off));
			// Broken lace against the paint: its reach breathes between 3 and
			// 20 cm out, with runs opening and closing along her length and the
			// froth itself broken to fine 3-9 cm flecks with clear gaps between.
			float breath = smoothstep(0.28, 0.80, n(ocean * 0.72 + vec2(-TIME * 0.05, 5.3)));
			float reach = mix(0.03, 0.20, breath) * (0.55 + 0.45 * h_lap);
			reach = clamp(reach + 0.012 * (n(hc * vec2(1.6, 9.0) + vec2(TIME * 0.09, 1.7)) - 0.5), 0.03, 0.20);
			float edge = 1.0 - smoothstep(reach * 0.55, reach, off + 0.008 * (n(hc * vec2(4.2, 23.0) + vec2(TIME * 0.11, 2.0)) - 0.5));
			float run = n(hc * vec2(3.1, 1.1) + vec2(TIME * 0.08, 1.3)) * 0.62 + n(hc * vec2(7.7, 0.7) + vec2(-TIME * 0.06, 4.1)) * 0.38;
			float gap = smoothstep(0.37, 0.56, run);
			float lace_p = smoothstep(0.27, 0.58, n(hc * vec2(11.0, 31.0) + vec2(TIME * 0.14, 0.0)) * 0.55 + n(hc * vec2(27.0, 74.0) - vec2(TIME * 0.18, 1.0)) * 0.45);
			float froth = edge * gap * lace_p;
			white = max(white, 0.92 * froth);
		}
	}
	// Here and there a wave tips over, out where the boat gives it no lee.
	float crest = smoothstep(0.87, 0.95, n(ocean * vec2(0.13, 0.17) - run_to * TIME * 0.42)) * smoothstep(0.10, 0.24, dot(sea.xy, -run_to) + 0.05 * heave);
	white = max(white, crest * 0.16 * smoothstep(14.0, 34.0, eye_distance) * lace(ocean * 2.6, 0.46) * wave_strength);
	// Where the water meets a hull, a rock or a buoy: a dark lapping wet band
	// with gaps of lace that open and close as the swell passes.
	float lap = 0.5 + 0.5 * sin(TIME * 1.35 + 1.7 * n(ocean * 0.55) + 0.8 * heave);
	wet_band = max(wet_band, (1.0 - smoothstep(0.0, 0.45, thick)) * (0.55 + 0.45 * lap));
	if (thick < 2.4 && (hull.x <= 0.0 || off_hull(wp.xz) > 0.80)) {
		// Only close objects get this contact lace: far islands must not wear
		// white foam shards at their feet.
		float near_shore = 1.0 - smoothstep(120.0, 320.0, eye_distance);
		float gap = n(ocean * 1.15 + vec2(TIME * 0.27, -TIME * 0.19));
		float broken = smoothstep(0.38 + 0.22 * lap, 0.70 + 0.18 * lap, gap);
		white = max(white, shore_foam * 0.62 * near_shore * broken * lace(ocean * 2.3 + 5.0, (0.35 + 0.4 * lap) * (1.0 - smoothstep(0.15, 1.9, thick))));
	}
	if (boil.w > 0.004) {
		// Torn to bits where they break it, in thin lace between and behind.
		float torn = n(ocean * 9.0 + TIME * 1.1) * 0.55 + n(ocean * 23.0 - TIME * 1.7) * 0.45;
		white = max(white, 0.95 * smoothstep(0.22, 0.62, thrown_up * (0.45 + 1.1 * torn)));
		white = max(white, 0.72 * lace(ocean * 1.7 + boil_way * TIME * 0.12, 0.58 * seethe));
		white = max(white, 0.50 * lace(ocean * 0.9, 0.50 * stale));
	}
	// The wet band at every waterline: darker and glassier water, still no line.
	color *= mix(vec3(1.0), vec3(0.35, 0.45, 0.52), clamp(wet_band, 0.0, 1.0) * 0.90);
	white = clamp(white, 0.0, 0.92);
	color = mix(color, vec3(0.80, 0.83, 0.84) * scene_light, white);
	// No reflected patch may leave as a flat white plate: keep a soft ceiling.
	float top_lum = dot(color, vec3(0.2126, 0.7152, 0.0722));
	color *= min(1.0, 0.50 / max(top_lum, 1e-4));

	ALBEDO = vec3(0.0);
	EMISSION = color;
	METALLIC = 0.0;
	// A weak, tight GGX lobe carries the narrow sun path; the broad silver
	// road and separate sparkles are already in the emission above. The
	// lamp light at night would otherwise throw hard warm patches across
	// the water under the boat; that lobe is for daylight only.
	SPECULAR = 0.045 * (1.0 - white) * smoothstep(0.0, 0.06, thick) * smoothstep(0.04, 0.45, daylight);
	ROUGHNESS = clamp(sqrt(sqrt(unseen + pow(roughness, 4.0))), 0.03, 1.0) * 0.72;
	ALPHA = 1.0;
}
