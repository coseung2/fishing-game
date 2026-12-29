shader_type spatial;
global uniform vec3 day_light;
// renderer: forward_plus
// Photoreal tier water (Forward+ only). MapBase swaps this in for
// res://Water.gdshader when the place is scanned; the web exports exclude
// maps/photoreal/*, so the Compatibility look never changes.
//
// What it draws, per pixel:
//   - a wind-roughened surface whose normal comes from crossing wave trains,
//     fine noise, the sea swell and the bobber's ring, faded out before they
//     alias at a distance;
//   - Fresnel (Schlick, water F0 0.02) between what lies under the water and
//     the planar mirror image (the `surface` viewport), so straight down is
//     clear and the far water is a mirror;
//   - refraction of the scene behind the surface, bent by the normal and
//     clamped where the bent ray would land on something in front of it;
//   - depth absorption (Beer-Lambert per channel along the view ray through
//     the water) toward the place's own water colour, so shallows show the
//     bed and deep water takes the deep tint;
//   - lapping foam and a wet line where the water thins to nothing at the
//     shore, lit by the scene's own brightness;
//   - the swash: the edge creeping a few centimetres up the bank and back
//     (maps/Swash.gdshaderinc), with the foam thicker as it runs up;
//   - the sun's glint from the lit specular (ambient and sky radiance off, as
//     the mirror already holds the sky).
// The uniforms keep Water.gdshader's names, so the places' look dictionaries
// and Lake's ring keep working unchanged.

render_mode blend_mix, depth_draw_always, cull_back, specular_schlick_ggx, ambient_light_disabled;

const vec2 WIND = vec2(0.92848, 0.37139);
const float WATER_F0 = 0.02;

varying vec3 wp;

uniform sampler2D surface : filter_linear, repeat_disable;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform sampler2D bed_depth : hint_depth_texture, filter_nearest;
uniform bool bite_ring = false;
uniform vec3 ring = vec3(0.0, 0.0, 10.0);
uniform vec3 deep = vec3(0.055, 0.135, 0.135);
uniform vec3 shallow = vec3(0.047, 0.122, 0.131);
uniform vec3 reflect_far = vec3(0.83, 0.91, 0.92);
uniform vec3 reflect_near = vec3(0.86, 0.93, 0.94);
uniform vec2 flow = vec2(0.0);
// A stream (0 off): run_map holds which way the water goes at each point, in
// metres a second (maps/StreamCourse.gd), over run_width metres round the
// origin. Ripples ride with it, quick water stands up rough and breaks white.
uniform float running = 0.0;
// The last fish to rise: centre x, z, seconds since, strength (MapBase).
uniform vec4 risen = vec4(0.0);
uniform sampler2D run_map : filter_linear, repeat_disable;
uniform float run_width = 209.0;
// Where stones break the stream, over the same square: 1 white, 0 whole.
uniform sampler2D break_map : hint_default_black, filter_linear, repeat_disable;
// How far the stream's white water takes the hour's own colour (day_light): 0
// leaves it white at every hour.
uniform float white_hour = 0.0;
uniform float swell = 0.0;
// 0 tea-dark, 1 the default: how far light gets through near the surface.
uniform float murk = 1.0;
// 1 for clear lakes, low for blackwater and silty rivers.
uniform float clarity = 1.0;
// Metres of water over which the shore turns from wet line to water body.
uniform float shore_fade = 1.4;
// Metres of water thickness over which the mirror and the scene blend at the
// waterline. Larger keeps a shallow, silty edge diffuse instead of a crisp line.
uniform float shallow_fade = 0.06;
// Opt-in (0 default): narrow the water's edge fade on steep ground (stones,
// walls), keeping the broad shallow_fade for gradual mud shores. The bed's
// own slope comes from the depth buffer, so no second shader is needed.
uniform float edge_steep = 0.0;
uniform float shore_foam = 0.35;
// Breakwater surf: 1 keeps the net open as lace (clear holes over drowned rock)
// and dims foam light under the moon; 0 keeps the other places' dense froth.
uniform float foam_lace = 0.0;
// How far the surface climbs whatever stands in it (0 leaves it flat): a
// stone, a post or a hull is ringed by a thin line that turns to the sky.
uniform float meniscus = 0.0;
// Scales the wind chop (places set calmer values in their spec air).
uniform float wave_strength = 1.0;
// Light lost per metre of clear water, red first (pure water absorbs red
// fastest). Divided by clarity and darkened by murk below.
uniform vec3 absorb = vec3(0.42, 0.075, 0.06);
// How far the refraction bends the scene behind the water, in screen units.
uniform float refraction = 0.035;
// How far the ripples bend the mirror image, in screen units.
// A sea's own waves instead of the pond's: one tile of a wind sea's spectrum
// (SeaWaves.gd) laid at six sizes, `sea` how much of it runs here, and the
// slopes too fine to draw kept as roughness (as SeaWaterReal.gdshader does).
// Rock the sea breaks on: how far it is to the nearest that stands dry, 0 to
// surf_far metres, over surf_at (x, z, width, depth). Width 0: no such map.
uniform sampler2D surf_map : filter_linear, repeat_disable, hint_default_white;
uniform vec4 surf_at = vec4(0.0);
uniform float surf_far = 6.0;
uniform sampler2D waves : filter_linear_mipmap_anisotropic, repeat_enable, hint_default_black;
uniform float sea = 0.0;
uniform vec2 run_to = vec2(0.24, 0.97);
// Water behind a breakwater: x from, x to, z from, z to; the sea stays out.
uniform vec4 shelter = vec4(0.0);
uniform float mirror_wobble = 0.028;
uniform float roughness = 0.06;
// Sunlight focused by the ripples into a moving net of bright lines on the
// bed under shallow water (0 off). It shows on the bed seen through the
// surface, fades in over the first few centimetres and out over a few metres
// of depth and with murk, softens with distance and follows the sun, so the
// shallows read as shallow.
uniform float caustics = 0.0;
// Opt-in shaping of that net (the defaults leave it as it was). caustic_scale:
// cells per default cell, so 3 draws them a third as wide. caustic_fade: extra
// fading per metre of depth. caustic_ripple: the ripples above push the net
// about and soften its lines. bed_lift: an even brightening of the shallow bed
// with no pattern, for the light a strong net used to add on average.
uniform float caustic_scale = 1.0;
uniform float caustic_fade = 0.0;
uniform float caustic_ripple = 0.0;
uniform float bed_lift = 0.0;
// The sun's strength (its light energy; MapBase.weather() passes it), which
// the caustics follow: none without a sun.
uniform float sunlight = 1.0;
// How far the water's edge falls back below its rest level between laps, in
// metres (0 still). The surface stays where it is drawn; per pixel the water
// is taken that much thinner where the lap has it lower, so the bank shows
// through at the edge. On a bank sloping 1 in 5 the edge moves five times as
// far across the ground.
uniform float swash = 0.0;
// A low sun painted in the sky (none: the lamp's own specular serves): where
// it stands and its light, thrown back by every ripple that faces it.
uniform vec3 glint_to = vec3(0.0, 0.17, -0.98);
uniform vec3 glint = vec3(0.0);
// Opt-in (0 default, other maps unchanged): fade the glint on sheets only a
// few centimetres thick, and break it with fine ripples into glitter.
uniform float glint_thin = 0.0;
uniform float glint_sparkle = 0.0;
// Opt-in (0 default): break the sun's glint over fine ripple crests instead
// of one smooth sheet, and cap its peak (the tidal flat by day; night 0).
uniform float glint_break = 0.0;

// The colours above are authored for Compatibility's sRGB output.
vec3 lin(vec3 c) {
	return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
}

#include "res://maps/Swell.gdshaderinc"
#include "res://maps/Swash.gdshaderinc"
#include "res://maps/photoreal/LiveWater.gdshaderinc"

// The caustic net: the edges of a drifting Voronoi pattern (where the two
// nearest cell points are equally near), sharpened into thin bright lines.
// `aa` is one pixel in the net's units: the lines widen to it and dim by as
// much, so farther water keeps the same average light without shimmering.
vec2 caustic_hash(vec2 p) {
	p = vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)));
	return fract(sin(p) * 43758.5453);
}
float caustic_net(vec2 p, float t, float aa) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	float d1 = 8.0;
	float d2 = 8.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 g = vec2(float(x), float(y));
			vec2 o = 0.5 + 0.42 * sin(t + 6.2831 * caustic_hash(cell + g));
			float d = length(g + o - f);
			if (d < d1) {
				d2 = d1;
				d1 = d;
			} else if (d < d2) {
				d2 = d;
			}
		}
	}
	float w = 0.16 + aa;
	return (0.16 / w) * (1.0 - smoothstep(0.0, w, d2 - d1));
}

// Crossing wind-wave trains (the same bearings and lengths as
// Water.gdshader's), as a height gradient in metres per metre. Each train
// fades out before its crests get finer than a pixel (`px`: metres per
// pixel here), and swells and fades across the water so crests come in
// patches.
const float WAVE_ANGLE[5] = float[](-0.95, -0.42, 0.0, 0.47, 1.02);
const float WAVE_K[5] = float[](8.3, 11.9, 15.5, 19.7, 25.1);
const float WAVE_A[5] = float[](0.0062, 0.0055, 0.0046, 0.0029, 0.0017);
vec2 wind_gradient(vec2 x, float t, float px) {
	vec2 warp = vec2(n(x * 0.43 + vec2(t * 0.21, 3.1)), n(x * 0.43 + vec2(7.7, -t * 0.17))) - 0.5;
	x += warp * 1.1;
	float l = n(x * 0.15 + vec2(t * 0.76, -t)) - 0.5;
	vec2 grad = vec2(0.0);
	for (int i = 0; i < 5; i++) {
		float a = WAVE_ANGLE[i];
		vec2 d = vec2(WIND.x * cos(a) - WIND.y * sin(a), WIND.x * sin(a) + WIND.y * cos(a));
		float k = WAVE_K[i];
		float ph = k * dot(x, d) - TIME * 2.16 * sqrt(k / 15.5) + 1.45 * l + float(i) * 1.7;
		float res = 1.0 - smoothstep(0.3, 0.9, k * px);
		float spread = 0.55 + 0.9 * n(x * 0.21 + vec2(float(i) * 5.3, t * 0.13));
		grad += d * (cos(ph) * WAVE_A[i] * k * res * spread);
	}
	return grad;
}

// Fine capillary ripples: value noise slopes by central differences, two
// octaves drifting with the wind, faded with distance like the trains.
vec2 fine_gradient(vec2 x, float t, float px) {
	vec2 g = vec2(0.0);
	float s = 3.1;
	float amp = 0.006;
	for (int o = 0; o < 2; o++) {
		vec2 p = x * s + WIND * t * (1.2 + float(o));
		float e = 0.35;
		float dx = n(p + vec2(e, 0.0)) - n(p - vec2(e, 0.0));
		float dz = n(p + vec2(0.0, e)) - n(p - vec2(0.0, e));
		float res = 1.0 - smoothstep(0.08, 0.3, s * px);
		g += vec2(dx, dz) / (2.0 * e) * s * amp * res;
		s *= 2.3;
		amp *= 0.55;
	}
	return g;
}

// A sheltered lake (0 keeps the wind trains above): no marching crests but
// short, broken ripples, ruffled where a breath of wind touches down and
// glassy between. x, y: slope; z: how ruffled it is here.
uniform float lake = 0.0;
// 1: where a fish has risen the ring is faint, broken by the ripples and soon
// gone, as on running water. 0 keeps the clean ring of a still lake.
uniform float rise_broken = 0.0;
// How much of the picture a lake's thinnest water still gives back close by.
uniform float shallow_mirror = 0.42;
// The brightest a thing under water may look, of the scene's light; 0: no limit.
uniform float seen_most = 0.0;
// The small wind chop laid over a lake's broken ripples (0 none).
uniform float chop = 0.0;
// How soft things grow with every metre of water in front of them (0 off):
// silt scatters their light, so what lies deep has no hard edge.
uniform float silt = 0.0;
// Rain on the lake: 0 none, 1 steady.
uniform float rain = 0.0;
// How bright the hour is, for the light the water itself gives back.
uniform float daylight = 1.0;
uniform float night_spec = 1.0;
uniform float night_reflect = 1.0;
// By night, how much of the sky a calm black river gives back even straight
// down, where Fresnel leaves next to nothing (0 off).
uniform float night_mirror = 0.0;
vec3 lake_gradient(vec2 x, float px) {
	vec2 along = normalize(WIND);
	mat2 turn = mat2(vec2(along.x, -along.y), vec2(along.y, along.x));
	float gusts = n(x * 0.052 + vec2(TIME * 0.021, 5.0)) * 0.7 + n(x * vec2(0.13, 0.17) - TIME * 0.034) * 0.3;
	float ruffle = mix(0.2, 1.0, smoothstep(0.4, 0.62, gusts));
	vec2 g = vec2(0.0);
	float s = 1.3;
	float amp = 0.0135;
	for (int o = 0; o < 5; o++) {
		vec2 p = turn * x * vec2(s, s * 0.52) + vec2(-TIME * (0.42 + 0.21 * float(o)), float(o) * 17.3 + TIME * 0.05);
		p += (n(p * 0.37 + float(o)) - 0.5) * 1.6;
		float e = 0.3;
		vec2 d = vec2(n(p + vec2(e, 0.0)) - n(p - vec2(e, 0.0)), n(p + vec2(0.0, e)) - n(p - vec2(0.0, e))) / (2.0 * e);
		g += (d * vec2(s, s * 0.52)) * turn * amp * (1.0 - smoothstep(0.12, 0.7, s * px)) * (o < 2 ? 0.55 + 0.45 * ruffle : ruffle);
		s *= 2.07;
		amp *= 0.47;
	}
	return vec3(g, ruffle);
}

// Drops landing: in every cell one after another, each a ring that opens and
// dies. Returns the slope of the surface.
vec2 rain_gradient(vec2 x, float px) {
	vec2 g = vec2(0.0);
	for (int o = 0; o < 3; o++) {
		vec2 q = x * (3.1 + 1.3 * float(o)) + float(o) * 13.7;
		vec2 cell = floor(q);
		float late = n(cell * 7.3 + 1.7) * 9.0 + TIME * 1.35;
		float turn = floor(late);
		vec2 seat = caustic_hash(cell + turn * 3.1);
		vec2 to = fract(q) - 0.25 - 0.5 * seat;
		float d = length(to);
		float age = fract(late);
		float w = (d - age * 0.42) * 38.0;
		float on = step(caustic_hash(cell + turn * 5.7).x, rain);
		g += to / max(d, 0.001) * cos(w) * exp(-w * w * 0.10) * (1.0 - age) * (1.0 - age) * 0.34 * on;
	}
	return g * (1.0 - smoothstep(0.010, 0.05, px));
}

// The tile drawn larger than its own cells: joined by straight lines, their
// slopes showed as a plaid in the sun's path. Four taps make a smooth curve.
vec3 smooth_waves(vec2 q) {
	vec2 at = q * 256.0 - 0.5;
	vec2 f = fract(at);
	at -= f;
	vec2 w0 = (1.0 - f) * (1.0 - f) * (1.0 - f) / 6.0;
	vec2 w1 = (4.0 - 6.0 * f * f + 3.0 * f * f * f) / 6.0;
	vec2 w3 = f * f * f / 6.0;
	vec2 w2 = 1.0 - w0 - w1 - w3;
	vec2 near = w0 + w1;
	vec2 a = (at - 0.5 + w1 / near) / 256.0;
	vec2 b = (at + 1.5 + w3 / (1.0 - near)) / 256.0;
	return mix(mix(textureLod(waves, b, 0.0).rgb, textureLod(waves, vec2(a.x, b.y), 0.0).rgb, near.x),
		mix(textureLod(waves, vec2(b.x, a.y), 0.0).rgb, textureLod(waves, a, 0.0).rgb, near.x), near.y);
}

// One laying of the sea's tile (SeaWaterReal.gdshader): `size` metres across,
// turned from the wind, running at `pace` m/s and standing `tall`. Adds its
// slope to xy and what of the slope is too fine to see to z.
void lay(inout vec3 sum, float px, vec2 x, float size, float turn, float pace, float tall) {
	float c = cos(turn), s = sin(turn);
	vec2 along = vec2(run_to.x * c - run_to.y * s, run_to.x * s + run_to.y * c);
	vec2 side = vec2(-along.y, along.x);
	vec2 q = vec2(dot(x, along) - pace * TIME, dot(x, side)) / size + turn * 3.7;
	vec3 t = px * 256.0 < size * 0.9 ? smooth_waves(q) : texture(waves, q, -0.8).rgb;
	sum.xy += (along * t.r + side * t.g) * tall;
	sum.z += max(t.b - dot(t.rg, t.rg), 0.0) * tall * tall;
}

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (swell > 0.0) {
		float s = swell * swell_shape(wp.xz, swell_time);
		VERTEX.y += s;
		wp.y += s;
	}
}

void fragment() {
	vec3 deep_c = lin(deep) * daylight;
	float scum = 0.0;
	vec3 shallow_c = lin(shallow) * daylight;
	vec3 from_eye = wp - CAMERA_POSITION_WORLD;
	float eye_distance = length(from_eye);
	vec3 view_dir = from_eye / max(eye_distance, 0.0001);
	// Metres of water surface under one pixel, for fading detail out.
	float px = max(length(fwidth(wp.xz)), 0.0005);
	vec2 drift = wp.xz - flow * TIME;
	float t = TIME * 0.36;

	vec2 grad;
	float ruffled = 0.0;
	float unseen = 0.0;
	if (sea > 0.0) {
		float puff = n(wp.xz * 0.021 - run_to * TIME * 0.05) * 0.6 + n(wp.xz * 0.067 - run_to * TIME * 0.11 + 9.0) * 0.4;
		float ruffle = mix(0.62, 1.28, smoothstep(0.30, 0.72, puff));
		float inside = shelter.y > shelter.x ? smoothstep(-3.0, 5.0, wp.x - shelter.x) * smoothstep(-3.0, 5.0, shelter.y - wp.x) * smoothstep(-8.0, 14.0, wp.z - shelter.z) * smoothstep(-3.0, 5.0, shelter.w - wp.z) : 0.0;
		float open = mix(1.0, 0.16, inside);
		float paw = 1.0;
		// All of this is for the water behind the walls: nothing where inside is 0.
		if (inside > 0.0) {
			// Behind the walls the water stands: silt and weed bloom make it a dull
			// green, in drifts, and paler along the quays.
			float drifts = 0.72 + 0.56 * n(wp.xz * 0.045 + vec2(3.0, TIME * 0.01)) + 0.18 * (n(wp.xz * 0.19) - 0.5);
			deep_c = mix(deep_c, vec3(0.030, 0.052, 0.040) * drifts * daylight, inside * 0.88);
			shallow_c = mix(shallow_c, vec3(0.060, 0.092, 0.062) * drifts * daylight, inside * 0.80);
			// Air comes down over the walls in puffs: dark ruffled paws, and between
			// them water lying like oil.
			vec2 slid_by = wp.xz - run_to * TIME * 0.16;
			slid_by += 5.0 * (vec2(n(wp.xz * 0.06 + 11.0), n(wp.xz * 0.06 + 37.0)) - 0.5);
			float paw_at = n(slid_by * vec2(0.060, 0.105)) * 0.62 + n(slid_by * vec2(0.17, 0.29) + 5.0) * 0.28 + n(slid_by * 0.71) * 0.10;
			paw = mix(1.0, mix(0.22, 1.55, smoothstep(0.40, 0.60, paw_at)), inside);
			// Froth and dust gather along the slicks' edges in broken lines.
			float line = 1.0 - smoothstep(0.0, 0.020, abs(paw_at - 0.425 - 0.02 * n(wp.xz * 0.9)));
			scum = inside * line * smoothstep(0.50, 0.78, n(wp.xz * 1.9 + 3.0) * 0.45 + n(wp.xz * 7.3) * 0.35 + n(wp.xz * 23.0) * 0.20) * smoothstep(0.42, 0.62, n(wp.xz * 0.11 + 70.0));
		}
		vec3 sum = vec3(0.0);
		lay(sum, px, wp.xz, 71.0, 0.10, 3.4, 0.040 * open);
		lay(sum, px, wp.xz, 47.0, -0.52, 2.8, 0.030 * open);
		lay(sum, px, wp.xz, 18.3, 0.55, 1.75, 0.047 * open);
		lay(sum, px, wp.xz, 11.7, -0.72, 1.35, 0.047 * ruffle * open);
		lay(sum, px, wp.xz, 4.9, 0.85, 0.90, 0.088 * ruffle * paw * mix(1.0, 0.34, inside));
		lay(sum, px, wp.xz, 1.43, -1.05, 0.50, 0.118 * ruffle * ruffle * paw * mix(1.0, 0.50, inside));
		grad = sum.xy * sea;
		unseen = sum.z * sea * sea;
	} else if (lake > 0.0) {
		vec3 calm = lake_gradient(drift, px);
		grad = calm.xy * lake;
		if (chop > 0.0) grad += (fine_gradient(drift, t, px) + 0.35 * wind_gradient(drift * 1.7, t, px * 1.7)) * chop * mix(0.35, 1.0, calm.z);
		ruffled = calm.z;
	} else {
		grad = wind_gradient(drift, t, px) * wave_strength + fine_gradient(drift, t, px) * wave_strength;
	}
	vec2 run = vec2(0.0);
	float quick = 0.0;
	float torn_up = 0.0;
	if (running > 0.0) {
		run = textureLod(run_map, wp.xz / run_width + 0.5, 0.0).rg * running;
		quick = length(run);
		torn_up = texture(break_map, wp.xz / run_width + 0.5).r * running;
		// Two pictures of the ripples, each carried along for a while and
		// faded out before it is stretched, one always covering the other.
		float beat = TIME * 0.42 + n(wp.xz * 0.23) * 0.7;
		vec2 ga = vec2(0.0);
		for (int i = 0; i < 2; i++) {
			float ph = fract(beat + 0.5 * float(i));
			vec2 q = wp.xz - run * (ph - 0.5) * 2.4 + 13.7 * float(i);
			ga += (wind_gradient(q, t, px) * 0.6 + fine_gradient(q, t, px)) * (1.0 - abs(2.0 * ph - 1.0));
		}
		grad = ga * wave_strength * (0.30 + 2.6 * quick * quick + 4.0 * torn_up);
		// Standing humps over a shallow bed: they stay while the water goes by.
		vec2 dir = run / max(quick, 0.02);
		vec2 lie = vec2(dot(wp.xz, dir), dot(wp.xz, vec2(-dir.y, dir.x)));
		float hump = cos(lie.x * 5.2 + 4.0 * n(wp.xz * 0.9) + 0.5 * sin(TIME * 2.6 + lie.y * 3.0));
		grad += dir * hump * 0.16 * smoothstep(0.55, 1.2, quick) * n(wp.xz * 1.3 + 8.0) * (1.0 - smoothstep(0.05, 0.3, px));
	}
	if (swell > 0.0) {
		float e = 0.6;
		grad += swell * vec2(
			swell_shape(wp.xz + vec2(e, 0.0), swell_time) - swell_shape(wp.xz - vec2(e, 0.0), swell_time),
			swell_shape(wp.xz + vec2(0.0, e), swell_time) - swell_shape(wp.xz - vec2(0.0, e), swell_time)) / (2.0 * e);
	}
	// The bobber's ring (Lake sets `ring`: centre x, z and its age), with the
	// shorter, weaker disturbance when a fish takes the float.
	// Within reach of the fishing the water itself carries these (LiveWater.gd).
	float live = live_here(wp.xz);
	vec4 moved = vec4(0.0);
	vec2 away = normalize(from_eye.xz + vec2(1e-5));
	float deep_px = max(abs(dot(dFdx(wp.xz), away)), abs(dot(dFdy(wp.xz), away)));
	if (live > 0.0) {
		moved = live_water(wp.xz, away * deep_px) * live;
		grad += moved.rg;
	}
	vec2 to_ring = wp.xz - ring.xy;
	float ring_r = length(to_ring);
	float dist = ring_r - ring.z * (bite_ring ? 0.74 : 1.23);
	float ring_fade = 1.0 - smoothstep(0.0, bite_ring ? 1.25 : 3.0, ring.z);
	if (bite_ring) ring_fade *= 0.56;
	float ring_slope = (cos(dist * 21.0) * 21.0 - 3.0 * sign(dist) * sin(dist * 21.0)) * exp(-abs(dist) * 3.0) * 0.0035 * ring_fade;
	grad += to_ring / max(ring_r, 0.001) * ring_slope * (1.0 - live);

	// Where a fish has just risen: a wider, softer set of the same.
	if (risen.w > 0.0) {
		vec2 to_rise = wp.xz - risen.xy;
		float r = length(to_rise);
		// The other ripples push it out of true and break it here and there.
		// With rise_broken the flow also drags the ring out of round and shifts
		// it off centre, so one set of rings never reads as a perfect target.
		float soft = clamp(rise_broken, 0.0, 1.0);
		vec2 bend = vec2(n(wp.xz * 0.8 + vec2(3.0, 7.0)), n(wp.xz * 0.8 + vec2(11.0, 5.0))) - 0.5;
		to_rise += soft * bend * 0.24 * min(risen.z, 2.0);
		r = length(to_rise * vec2(1.0, 1.0 + 0.24 * soft));
		r += (n(wp.xz * 1.4 + 5.0) - 0.5) * 0.30 * min(risen.z, 2.0) * rise_broken;
		float off = r - risen.z * 0.62;
		float left = (1.0 - smoothstep(0.4, mix(4.0, 2.4, rise_broken), risen.z)) * risen.w * (1.0 - live) * mix(1.0, smoothstep(0.30, 0.75, n(wp.xz * 0.9 - TIME * 0.2)), rise_broken);
		float tight = mix(11.0, 7.0, rise_broken);
		float amp = mix(0.0085, 0.0024, rise_broken) * mix(1.0, 0.72, soft);
		grad += to_rise / max(r, 0.001) * (cos(off * tight) * tight - 2.0 * sign(off) * sin(off * tight)) * exp(-abs(off) * 2.0) * amp * left * smoothstep(0.0, 0.35, r) * (1.0 - smoothstep(0.05, 0.22, px));
	}

	if (rain > 0.0) grad += rain_gradient(wp.xz, px) + (rain * 0.10) * vec2(n(wp.xz * 9.0 + TIME * 7.0) - 0.5, n(wp.zx * 9.0 - TIME * 7.0) - 0.5);
	// The curl of the water where it meets something steep. A gravel shore,
	// lying nearly flat, has none.
	float cling = 0.0;
	float curl = 0.0;
	if (meniscus > 0.0 && px < 0.05) {
		vec4 stood = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, texture(bed_depth, SCREEN_UV).r, 1.0);
		vec3 at = (INV_VIEW_MATRIX * vec4(stood.xyz / stood.w, 1.0)).xyz;
		vec3 face = cross(dFdx(at), dFdy(at));
		float steep = smoothstep(0.06, 0.30, 1.0 - abs(face.y) / max(length(face), 1e-7));
		vec2 to = at.xz - wp.xz;
		float gap = length(to);
		float wide = max(0.026, px * 1.8);
		float near_it = steep * meniscus * (1.0 - smoothstep(0.02, 0.05, px));
		float climb = near_it * (1.0 - smoothstep(0.0, wide, gap));
		grad += to / max(gap, 1e-4) * climb * climb * 1.1;
		// Thick and thin along its length, and broken here and there.
		curl = climb * smoothstep(0.22, 0.62, n(wp.xz * 7.0 + vec2(TIME * 0.21, 0.0)) * 0.6 + n(wp.xz * 23.0 - TIME * 0.13) * 0.4);
		cling = near_it * (1.0 - smoothstep(wide * 0.6, wide * 0.6 + 0.09, gap)) * (1.0 - climb);
	}
	vec3 nw = normalize(vec3(-grad.x, 1.0, -grad.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
	// The ripples' tilt alone, in view space, for bending what is seen
	// through and in the water: the flat surface's own normal would only
	// shift the whole picture, and a world axis would turn with the camera.
	vec2 tilt = (VIEW_MATRIX * vec4(nw - vec3(0.0, 1.0, 0.0), 0.0)).xy;

	// How much of the light comes off the surface rather than out of the water.
	float cos_i = clamp(dot(nw, -view_dir), 0.0, 1.0);
	float fresnel = WATER_F0 + (1.0 - WATER_F0) * pow(1.0 - cos_i, 5.0);

	// Water thickness along the view ray, from the depth of what lies behind.
	float bed_z = texture(bed_depth, SCREEN_UV).r;
	vec4 bed = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, bed_z, 1.0);
	bed.xyz /= bed.w;
	float thick = max(length(bed.xyz) - length(VERTEX), 0.0);
	float edge_len = shallow_fade;
	if (edge_steep > 0.0) {
		// Slope of the bed behind this pixel from its depth samples: a stone
		// face is steep, a mud shore nearly flat. The fog of shallow_fade
		// stays on the flat and closes to a crisp line against stone.
		vec3 bw = (INV_VIEW_MATRIX * vec4(bed.xyz, 1.0)).xyz;
		vec3 bn = cross(dFdx(bw), dFdy(bw));
		float steep = length(bn) > 1e-9 ? 1.0 - abs(bn.y) / length(bn) : 0.0;
		edge_len = mix(shallow_fade, 0.018, smoothstep(0.55, 0.85, steep) * clamp(edge_steep, 0.0, 1.0));
	}

	// The swash: the water lies `drop` metres below the drawn plane here and
	// now, so the view ray would meet it that much farther on and go that
	// much less through water; where it would go through none, the bank
	// shows. Past 25 to 45 m it settles a little below rest, where a pixel is
	// too coarse to see the edge move.
	float drop = 0.0;
	float rising = 0.0;
	if (swash > 0.0) {
		float near_edge = 1.0 - smoothstep(25.0, 45.0, eye_distance);
		drop = -swash * mix(-0.4, swash_height(wp.xz, swell_time), near_edge);
		thick -= drop / max(-view_dir.y, 0.05);
		if (thick <= 0.0) {
			discard;
		}
		rising = swash_rising(wp.xz, swell_time) * near_edge;
	}

	// Refraction: bend by the surface tilt, less where the water is thin,
	// and keep the straight sample where the bent one lands in front of the
	// water (a rock or the hull above the surface).
	vec2 lens = vec2(0.0);
	if (lake > 0.0) {
		// The slow heave of still water: what lies in it swims a little.
		vec2 q = wp.xz * 2.1 + vec2(TIME * 0.31, -TIME * 0.23);
		lens = (vec2(n(q), n(q + 17.3)) - 0.5) * 0.045;
	}
	vec2 bend = (vec2(tilt.x, -tilt.y) + lens) * refraction * clamp(thick * 0.8, 0.0, 1.0) / (1.0 + eye_distance * 0.02);
	vec2 uv_r = clamp(SCREEN_UV + bend, vec2(0.001), vec2(0.999));
	float bed_rz = texture(bed_depth, uv_r).r;
	vec4 bed_r = INV_PROJECTION_MATRIX * vec4(uv_r * 2.0 - 1.0, bed_rz, 1.0);
	bed_r.xyz /= bed_r.w;
	float thick_r = length(bed_r.xyz) - length(VERTEX) - drop / max(-view_dir.y, 0.05);
	if (thick_r <= 0.0) {
		uv_r = SCREEN_UV;
		bed_r = bed;
		thick_r = thick;
	}
	vec3 behind = textureLod(screen_tex, uv_r, min(silt * thick_r, 3.0)).rgb;

	// How bright the scene is (the mirror's average), for the foam, so it
	// does not glow at night.
	vec3 sky_avg = (texture(surface, vec2(0.25, 0.3)).rgb + texture(surface, vec2(0.75, 0.3)).rgb
		+ texture(surface, vec2(0.25, 0.7)).rgb + texture(surface, vec2(0.75, 0.7)).rgb) * 0.25;
	float scene_light = clamp(dot(lin(sky_avg), vec3(0.2126, 0.7152, 0.0722)) * 1.6 + 0.05, 0.05, 1.2);

	// Caustics on the bed: where the bent ray meets it, in world space, two
	// nets at different scales drifting with the flow, brightest a hand's
	// depth down and fading over the first few metres or in murky water, and
	// gone where a pixel covers a cell or more (the far water). They scale
	// the lit bed, so they are weak where it lies in shade, and follow the
	// sun's strength rather than the mirror's brightness, which a shaded
	// bank filling the mirror drags down on a sunny day.
	if (caustics > 0.0) {
		vec3 bed_w = (INV_VIEW_MATRIX * vec4(bed_r.xyz, 1.0)).xyz;
		float below = wp.y - drop - bed_w.y;
		float reach = smoothstep(0.02, 0.12, below) * exp(-below * 0.5 * max(murk, 0.2) / max(clarity, 0.08));
		float fine = 1.0 - smoothstep(0.1, 0.3, px * caustic_scale);
		float sun = clamp(sunlight, 0.0, 1.5);
		behind *= 1.0 + bed_lift * reach * sun;
		if (reach * fine * sun > 0.003) {
			vec2 q = bed_w.xz - flow * TIME * 0.6 + run * sin(TIME * 0.9) * 0.4;
			q = (q + grad * caustic_ripple * clamp(below, 0.0, 1.0) * 2.0) * caustic_scale;
			float soft = caustic_ripple * (0.08 * max(below, 0.0) + 1.2 * length(grad));
			float at = px * caustic_scale;
			float net = caustic_net(q * 1.15, TIME * 0.9, at * 1.15 * 1.5 + soft) * (0.55 + 0.45 * caustic_net(q * 2.3 + vec2(4.1, 1.7), TIME * 1.3, at * 2.3 * 1.5 + soft));
			behind *= 1.0 + caustics * net * reach * exp(-max(below, 0.0) * caustic_fade) * fine * sun * 3.0;
		}
	}

	// A crest gathers the sun on the bed below it and a trough spreads it.
	if (live > 0.0) {
		float under_it = clamp(wp.y - (INV_VIEW_MATRIX * vec4(bed_r.xyz, 1.0)).y, 0.0, 1.6);
		behind *= mix(1.0, clamp(1.0 / max(1.0 + moved.b * 0.16 * under_it, 0.4), 0.65, 1.8), clamp(sunlight, 0.0, 1.0) * smoothstep(0.02, 0.15, under_it));
	}

	// The mist before a drowned foot is in this picture already, and brown
	// water would stain that white light tan: no brighter than a lit bed.
	if (seen_most > 0.0) {
		float seen = dot(behind, vec3(0.2126, 0.7152, 0.0722));
		behind *= min(1.0, seen_most * scene_light / max(seen, 0.0001));
	}

	// Beer-Lambert along the path through the water, toward the water's own
	// colour: shallow tint near the top, deep tint as the light runs out.
	vec3 sigma = absorb * mix(3.0, 1.0, clamp(murk, 0.0, 1.0)) / max(clarity, 0.08);
	// In the sea what lies deep is also lit through all the water over it.
	float lit_through = sea > 0.0 ? 1.15 * max(-view_dir.y, 0.0) * thick_r : 0.0;
	vec3 trans = exp(-sigma * (thick_r + lit_through));
	float body_t = 1.0 - exp(-thick_r * 0.35 / max(clarity, 0.08));
	vec3 water_c = mix(shallow_c, deep_c, body_t);
	vec3 under = behind * trans + water_c * (1.0 - trans);

	// The mirror image, bent by the ripples; the near water keeps its own
	// reflection tint, as Water.gdshader's colours were tuned.
	vec2 uv_m = vec2(SCREEN_UV.x, 1.0 - SCREEN_UV.y) + tilt * mirror_wobble / (1.0 + eye_distance * 0.015);
	if (live > 0.0) {
		// A ring's flanks are broad enough to be seen turning the picture: twice
		// their own tilt up and down, and much less from side to side.
		vec2 lean = (VIEW_MATRIX * vec4(-moved.r, 0.0, -moved.g, 0.0)).xy;
		float along = dot(moved.rg, normalize(from_eye.xz + vec2(1e-5)));
		// (It gives way softly, so a steep flank does not tear the picture.)
		uv_m += vec2(lean.x * 0.12 / (1.0 + abs(lean.x) * 2.0), along * 0.80 / (1.0 + abs(along) * 5.5));
	}
	vec3 refl = lin(texture(surface, clamp(uv_m, vec2(0.002), vec2(0.998))).rgb);
	if (lake > 0.0) {
		// Ripples too fine to draw still pull a reflection out downward.
		float pull = 0.0085 * mix(0.18, 1.0, ruffled * ruffled) * mix(0.35 * running, 1.0, smoothstep(5.0, 40.0, eye_distance)) * mix(1.0, 0.14, clamp(running, 0.0, 1.0));
		// Far off, ripples lie across the view in thin rows, each throwing the
		// picture its own way: outlines fray unevenly, and calm lanes stay clear.
		vec2 row = vec2(dot(wp.xz, normalize(vec2(-view_dir.z, view_dir.x) + 1e-5)) * 0.35, dot(wp.xz, normalize(view_dir.xz + 1e-5)) * 1.6);
		// (On a stream the turned rows would show as slanting strokes.)
		if (running > 0.0) row = wp.xz * 1.15;
		float fray = (n(row + vec2(TIME * 0.12, TIME * 0.35)) - 0.5) + 0.6 * (n(row * 2.3 - TIME * 0.28) - 0.5);
		uv_m += vec2(0.006, 0.013) * fray * mix(0.3, 1.0, ruffled) * smoothstep(8.0, 34.0, eye_distance);
		refl = lin(texture(surface, clamp(uv_m, vec2(0.002), vec2(0.998))).rgb);
		for (int i = 1; i <= 6; i++) {
			// Away from the far bank only: above it the mirror holds no picture.
			refl += lin(texture(surface, clamp(uv_m - vec2(0.0, pull * float(i)), vec2(0.002), vec2(0.998))).rgb);
		}
		refl /= 7.0;
		// Short wavelets, here and there: each throws its own sliver of the
		// picture from higher or lower, so outlines come apart in flecks.
		float where = smoothstep(0.38 - 0.22 * running, 0.62 - 0.12 * running, n(wp.xz * 0.16 + TIME * 0.02)) * smoothstep(3.0, 10.0, eye_distance);
		if (where > 0.0) {
			vec2 fleck = wp.xz * vec2(1.7, 1.7) + vec2(TIME * 0.21, -TIME * 0.16);
			float throw_far = 0.050;
			if (running > 0.0) {
				// Shorter on a stream: seen low across the water they lie as thin
				// level slivers, and the picture is not drawn down in streaks.
				fleck = wp.xz * 4.7 - run * TIME * 1.2 + vec2(TIME * 0.31, -TIME * 0.24);
				throw_far = 0.034 * (1.0 - smoothstep(0.06, 0.25, px));
			}
			float torn = n(fleck) + 0.6 * n(fleck * 2.9 + 7.0) - 0.8;
			vec3 thrown = lin(texture(surface, clamp(uv_m + vec2(0.010, throw_far) * torn / (1.0 + eye_distance * 0.012), vec2(0.002), vec2(0.998))).rgb);
			refl = mix(refl, thrown, where * 0.85);
		}
		// Where a breath of air lies on it the lake gives up the picture and
		// shows the open sky above, in torn patches that drift.
		float by_range = smoothstep(2.0, 9.0, eye_distance) * (1.0 - 0.55 * smoothstep(38.0, 70.0, eye_distance));
		if (by_range > 0.0) {
			vec2 lane = vec2(dot(wp.xz, WIND), dot(wp.xz, vec2(-WIND.y, WIND.x)));
			lane += 9.0 * (vec2(n(lane * 0.07 + 5.0), n(lane * 0.07 + 31.0)) - 0.5);
			float air = n(lane * 0.085 + vec2(TIME * 0.012, 3.0)) * 0.5 + n(lane * vec2(0.24, 0.31) - TIME * 0.019) * 0.5;
			air = smoothstep(0.44, 0.80, air + 0.34 * (n(lane * vec2(0.9, 1.5) + TIME * 0.17) - 0.5) + 0.22 * (n(lane * vec2(3.0, 5.0) - TIME * 0.4) - 0.5));
			air *= by_range;
			if (air > 0.0) {
				vec3 open_sky = vec3(0.0);
				for (int i = 0; i < 6; i++) {
					// Wide apart and always near the picture's sky edge: no trunk shows through.
					open_sky += lin(texture(surface, clamp(vec2(0.1 + 0.16 * float(i) + (uv_m.x - 0.5) * 0.12, 0.10 + 0.03 * float(i)), vec2(0.002), vec2(0.998))).rgb);
				}
				refl = mix(refl, open_sky / 6.0, air * 0.20);
			}
		}
		// The mirror's picture has been through the film curve once already,
		// which deepened its colours; water gives them back a little paler.
		refl = mix(vec3(dot(refl, vec3(0.2126, 0.7152, 0.0722))), refl, 0.80);
	}
	float near_water = 1.0 - smoothstep(6.0, 24.0, eye_distance);
	refl *= mix(reflect_far, reflect_near, near_water);
	float night_glint2 = 1.0 - smoothstep(0.25, 0.75, dot(day_light, vec3(0.333)));
	refl *= mix(1.0, night_reflect, night_glint2);
	// Close by and shallow, the eye goes to the stones and not to the picture.
	if (lake > 0.0) {
		refl *= mix(1.0, mix(shallow_mirror, 1.0, smoothstep(0.25, 1.9, thick_r)), 1.0 - smoothstep(7.0, 20.0, eye_distance));
	}
	// No mirror right at the waterline, where the plane meets the ground.
	float edge = edge_steep > 0.0 ? smoothstep(0.0, max(edge_len, 0.002), thick) : smoothstep(0.0, shallow_fade, thick);
	vec3 color;
	if (sea > 0.0) {
		// Six faces across the spread of slopes too fine to draw, each with its
		// own Fresnel and its own way out to the sky.
		float spread = sqrt(unseen * 0.5);
		vec2 back = -normalize(view_dir.xz + vec2(1e-5));
		vec3 thrown = vec3(0.0);
		float share = 0.0;
		float weight = 0.0;
		const float AT[6] = float[](-1.15, -0.45, 0.15, 0.75, 1.40, 2.10);
		const float HOW[6] = float[](0.52, 0.90, 0.99, 0.75, 0.375, 0.11);
		for (int i = 0; i < 6; i++) {
			vec2 g = grad - back * AT[i] * spread;
			vec3 face = normalize(vec3(-g.x, 1.0, -g.y));
			float seen = dot(face, -view_dir);
			float w = HOW[i] * max(seen, 0.004);
			float f = WATER_F0 + (1.0 - WATER_F0) * pow(1.0 - clamp(seen, 0.0, 1.0), 5.0);
			vec3 out_way = reflect(view_dir, face);
			out_way.y = abs(out_way.y);
			vec4 v = VIEW_MATRIX * vec4(out_way.x, -out_way.y, out_way.z, 0.0);
			vec4 clip = PROJECTION_MATRIX * vec4(v.xy, min(v.z, -0.12), 1.0);
			vec2 uv = clip.xy / clip.w * 0.5 + 0.5;
			thrown += lin(texture(surface, clamp(vec2(uv.x, 1.0 - uv.y), vec2(0.003), vec2(0.997))).rgb) * w * f;
			share += w * f;
			weight += w;
		}
		thrown *= mix(reflect_far, reflect_near, near_water) / weight;
		color = mix(under, under * (1.0 - share / weight) + thrown, edge);
	} else color = mix(under, refl, max(fresnel, night_mirror * night_glint2) * edge);

	// Foam laps where the water thins to nothing, breaking up with noise,
	// and a darker wet line just inside it, lit by the scene's light. With
	// the swash it rides the moving edge, wider and thicker as the water
	// runs up and thinning as it slides back.
	float lap = 0.0;
	float breakup = 0.0;
	float band = 0.0;
	float foam = 0.0;
	// Deeper than this neither band reaches (0.30 m, and 1.07 m where the sea
	// breaks on rock), and the noise under them would be multiplied by zero.
	if (thick < (shore_foam > 1.0 ? 1.08 : 0.31)) {
		lap = 0.55 + 0.45 * sin(TIME * 1.4 + dot(wp.xz, vec2(0.7, 0.45)) + 3.0 * n(drift * 0.6));
		breakup = smoothstep(0.35, 0.75, n(drift * 2.6 + vec2(TIME * 0.3, 0.0)) * 0.7 + n(drift * 7.1 - TIME * 0.2) * 0.3);
		band = 1.0 - smoothstep(0.01, 0.12 + 0.1 * lap + 0.08 * rising, thick);
		if (lake > 0.0) breakup *= smoothstep(0.52, 0.8, n(wp.xz * 1.3 + 40.0));
		// A sea that breaks on rock (shore_foam above 1): the white water reaches
		// out over the drowned ledges, in lace that opens and closes, not a rim.
		if (shore_foam > 1.0) {
			vec2 torn = wp.xz + 0.22 * vec2(n(wp.xz * 2.1 + TIME * 0.23), n(wp.xz * 2.3 - TIME * 0.19));
			float lace = n(torn * 5.5 + TIME * 0.12) * 0.42 + n(torn * 13.0 - TIME * 0.21) * 0.33 + n(torn * 31.0 + TIME * 0.35) * 0.25;
			float reach = 0.22 + 0.85 * smoothstep(0.35, 0.8, n(wp.xz * 0.45 + TIME * 0.11)) * (0.5 + 0.5 * lap);
			float shallow_here = 1.0 - smoothstep(0.02, reach, thick);
			band = shallow_here;
			breakup = smoothstep(0.60 - 0.16 * shallow_here, 0.80 - 0.14 * shallow_here, lace) * 0.42;
		}
		foam = band * breakup * lap * shore_foam * 2.0 * (swash > 0.0 ? 0.75 + 0.6 * rising : 1.0);
	}
	if (surf_at.z > 0.0) {
		vec2 on = (wp.xz - surf_at.xy) / surf_at.zw;
		float off = on.x > 0.0 && on.y > 0.0 && on.x < 1.0 && on.y < 1.0 ? texture(surf_map, on).r * surf_far : surf_far;
		// Each swell comes in at its own time along the shore, breaks white on
		// the rock, and drains off it in a net of froth that thins and drifts.
		float late = n(wp.xz * 0.11 + 4.0) * 7.0 + n(wp.xz * 0.31) * 2.0;
		float beat = fract(TIME * 0.135 + late * 0.159);
		float hit = smoothstep(0.0, 0.10, beat) * (1.0 - smoothstep(0.10, 0.85, beat));
		float weight = 0.5 + 0.5 * smoothstep(0.30, 0.65, n(wp.xz * 0.19 + 60.0));
		float reach = mix(0.7, 3.4, smoothstep(0.0, 0.40, beat) * (1.0 - 0.35 * beat)) * weight;
		float in_reach = 1.0 - smoothstep(0.0, max(reach, 0.05), off);
		// Never quite gone from the line where rock and water meet.
		float thick_foam = max(in_reach * mix(in_reach, 1.0, 0.4) * (0.45 + 0.55 * hit), mix(0.85, 0.78, foam_lace) * (1.0 - smoothstep(0.1, 0.9 * weight + 0.2, off)));
		// Out of every rock's reach there is no froth: the noise it is drawn
		// with would be multiplied by zero.
		if (thick_foam > 0.0) {
			vec2 slid = wp.xz + grad * 0.35 + 0.16 * vec2(n(wp.xz * 1.7 + TIME * 0.31), n(wp.xz * 1.9 - TIME * 0.27));
			// Bubbles drawn together into threads round clear holes, down to a hand
			// wide, and lying thinner and thinner outward.
			vec2 bent = slid + 0.30 * vec2(n(slid * 2.1), n(slid * 2.1 + 19.0));
			float net = (1.0 - abs(2.0 * n(bent * 1.9) - 1.0)) * 0.42 + (1.0 - abs(2.0 * n(bent * 4.7 + 7.0 - TIME * 0.07) - 1.0)) * 0.34 + (1.0 - abs(2.0 * n(bent * 11.0 + TIME * 0.12) - 1.0)) * 0.24;
			float froth_lo = mix(0.26, 0.34, foam_lace);
			float froth_hi = mix(0.56, 0.68, foam_lace);
			float froth = smoothstep(mix(0.93, froth_lo, thick_foam), mix(1.05, froth_hi, thick_foam), net) * smoothstep(0.0, 0.10, thick_foam);
			float fizz = 0.55 + 0.45 * smoothstep(0.25, 0.70, n(wp.xz * 37.0 + TIME * 0.6) * 0.6 + n(wp.xz * 83.0) * 0.4);
			// Too far to see its threads: their share of white.
			// But torn into rags still, or it lies round a far rock like a beach.
			float rags = smoothstep(0.40, 0.66, n(slid * 0.62 + TIME * 0.05) * 0.6 + n(slid * 1.55 - TIME * 0.08) * 0.4);
			froth = mix(froth, thick_foam * thick_foam * 0.95 * rags, smoothstep(0.02, 0.10, px));
			foam = max(foam, froth * mix(fizz, 0.8, smoothstep(0.006, 0.03, px)) * (0.55 + 0.45 * thick_foam));
			// And the water it has beaten air into stays pale round it.
			color = mix(color, vec3(0.30, 0.46, 0.46) * scene_light, mix(0.42, 0.28, foam_lace) * thick_foam * mix(1.0, 0.25 + 0.75 * rags, smoothstep(0.02, 0.10, px)));
		}
	}
	float night_glint = 1.0 - smoothstep(0.25, 0.75, dot(day_light, vec3(0.333)));
	float foam_light = scene_light * mix(1.0, mix(1.0, 0.58, night_glint), foam_lace);
	color = mix(color, vec3(0.82, 0.84, 0.82) * foam_light, clamp(foam, 0.0, 0.85));
	color = mix(color, vec3(0.50, 0.50, 0.44) * scene_light, scum * 0.55);
	if (running > 0.0) {
		// White water: torn streaks lying along the current where it is quick
		// and thin, and a few flecks carried on down.
		float ph0 = fract(TIME * 0.42 + n(wp.xz * 0.23) * 0.7);
		vec2 dir = run / max(quick, 0.02);
		float white = 0.0;
		for (int i = 0; i < 2; i++) {
			float ph = fract(ph0 + 0.5 * float(i));
			vec2 q = wp.xz - run * (ph - 0.5) * 2.4 + 13.7 * float(i);
			// Drawn out along the current by looking up and down it; turning the
			// pattern itself would fan it out wherever the water bends.
			float drawn_out = 0.0;
			for (int j = -1; j <= 1; j++) {
				vec2 at = q + dir * 0.13 * float(j);
				drawn_out += n(at * 4.3) * 0.17 + n(at * 10.7 + 5.0) * 0.163;
			}
			white += (drawn_out * 0.62 + (n(q * 19.0) * 0.5 + n(q * 41.0) * 0.5) * 0.38) * (1.0 - abs(2.0 * ph - 1.0));
		}
		float rough_here = smoothstep(0.62, 1.25, quick) * (0.55 + 0.45 * n(wp.xz * 0.55 + 3.0)) * smoothstep(0.02, 0.10, thick) * 0.5;
		rough_here = max(rough_here, torn_up);
		float broken = smoothstep(0.68 - 0.52 * rough_here, 0.86 - 0.40 * rough_here, white) * min(rough_here * 1.5, 1.0);
		// A net of bubbles, thin at its edges, with the bed showing between.
		vec2 spun = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * (wp.xz - run * (fract(ph0) - 0.5) * 2.4);
		float bubbles = smoothstep(0.30, 0.72, 0.55 * n(spun * 47.0) + 0.45 * n(spun.yx * 88.0 + 9.0));
		bubbles = mix(bubbles, 0.6, smoothstep(0.004, 0.02, px));
		// Lit by the open sky over the stream, not by the wood in the mirror.
		float lit = max(scene_light, 0.62 * clamp(sunlight, 0.0, 1.0));
		vec3 hour = mix(vec3(1.0), day_light / max(max(day_light.r, max(day_light.g, day_light.b)), 0.05), white_hour);
		color = mix(color, vec3(0.80, 0.84, 0.84) * hour * lit, clamp(broken * mix(0.36, 1.0, bubbles), 0.0, 0.85));
		foam = max(foam, broken);
	}
	if (glint.r > 0.0) {
		vec3 half_way = normalize(glint_to - view_dir);
		float a = 0.045 + 0.10 * smoothstep(4.0, 60.0, eye_distance);
		float facing = max(dot(nw, half_way), 0.0);
		float lobe = a * a / (3.1416 * pow(facing * facing * (a * a - 1.0) + 1.0, 2.0));
		float back = WATER_F0 + (1.0 - WATER_F0) * pow(1.0 - max(dot(-view_dir, half_way), 0.0), 5.0);
		float thin = mix(1.0, smoothstep(0.08, 0.28, thick), glint_thin);
		float spk = 1.0;
		if (glint_sparkle > 0.0) {
			float fine = n(wp.xz * 6.3 + vec2(TIME * 0.23, -TIME * 0.17)) * 0.55 + n(wp.xz * 17.0 - vec2(TIME * 0.41, TIME * 0.29)) * 0.45;
			spk = mix(1.0, smoothstep(0.28, 0.76, fine), glint_sparkle);
		}
		// Tidal flat by day: the glint breaks over the crests as well.
		if (glint_break > 0.0) {
			float fine2 = n(wp.xz * 6.3 + vec2(TIME * 0.23, -TIME * 0.17)) * 0.55 + n(wp.xz * 17.0 - vec2(TIME * 0.41, TIME * 0.29)) * 0.45;
			spk *= mix(1.0, smoothstep(0.30, 0.74, fine2), glint_break);
		}
		float peak = min(lobe * back / max(4.0 * cos_i, 0.12), mix(24.0, 4.5, clamp(glint_break, 0.0, 1.0)));
		color += glint * peak * edge * (1.0 - clamp(foam, 0.0, 1.0)) * thin * spk;
	}
	float wet = (1.0 - smoothstep(0.0, shore_fade * 0.25, thick)) * (1.0 - band);
	color *= 1.0 - 0.12 * wet;
	color *= 1.0 - 0.45 * cling;
	// The curl takes its light from the open sky overhead, whichever way it lies.
	color = mix(color, vec3(0.74, 0.80, 0.82) * scene_light, curl * 0.09);

	ALBEDO = vec3(0.0);
	EMISSION = color;
	METALLIC = 0.0;
	// Moving water breaks the sun up instead of holding it in one spot.
	float night_glint_spec = 1.0 - smoothstep(0.25, 0.75, dot(day_light, vec3(0.333)));
	SPECULAR = mix(0.5, 0.012, clamp(running, 0.0, 1.0)) * (1.0 - clamp(foam, 0.0, 1.0)) * edge * mix(1.0, night_spec, night_glint_spec);
	ROUGHNESS = (sea > 0.0 ? clamp(sqrt(sqrt(unseen + pow(roughness, 4.0))), 0.0, 1.0) : roughness) + 0.25 * clamp(foam, 0.0, 1.0);
	ALPHA = 1.0;
}
