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
// Slope x, slope z (in standard deviations, eight wide) and their mean square.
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
// The hull the angler stands on: half its beam, z of its bow and stern at the
// water. Its side throws the wavelets back in a line of froth.
uniform vec3 hull = vec3(0.0);

vec3 lin(vec3 c) {
	return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
}

#include "res://maps/Swell.gdshaderinc"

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

// One laying of the tile: `size` metres across, turned by `turn` from the
// wind, its waves running at `pace` m/s and standing `tall` (their slope's
// standard deviation). Adds its slope to xy and the slope too fine to see to z.
void lay(inout vec3 sum, vec2 x, float size, float turn, float pace, float tall) {
	float c = cos(turn), s = sin(turn);
	vec2 along = vec2(run_to.x * c - run_to.y * s, run_to.x * s + run_to.y * c);
	vec2 side = vec2(-along.y, along.x);
	vec2 q = vec2(dot(x, along) - pace * TIME, dot(x, side)) / size + turn * 3.7;
	vec3 t = texture(waves, q, -0.8).rgb;
	vec2 g = (t.rg - 0.50196) * 8.0;
	sum.xy += (along * g.x + side * g.y) * tall;
	sum.z += max(t.b * 16.0 - dot(g, g), 0.0) * tall * tall;
}

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (swell > 0.0) {
		float s = swell * swell_shape(wp.xz, swell_time);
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

void fragment() {
	vec3 from_eye = wp - CAMERA_POSITION_WORLD;
	float eye_distance = length(from_eye);
	vec3 view_dir = from_eye / max(eye_distance, 0.0001);
	float px = max(length(fwidth(wp.xz)), 0.0005);

	// Breaths of wind darken the sea in patches and leave slicks between.
	float puff = n(wp.xz * 0.021 - run_to * TIME * 0.05) * 0.6 + n(wp.xz * 0.067 - run_to * TIME * 0.11 + 9.0) * 0.4;
	float ruffle = mix(0.62, 1.28, smoothstep(0.30, 0.72, puff));
	vec3 sea = vec3(0.0);
	lay(sea, wp.xz, 71.0, 0.10, 3.4, 0.040);
	lay(sea, wp.xz, 47.0, -0.52, 2.8, 0.030);
	lay(sea, wp.xz, 18.3, 0.36, 1.75, 0.047);
	lay(sea, wp.xz, 11.7, -0.58, 1.35, 0.047 * ruffle);
	lay(sea, wp.xz, 4.9, 0.47, 0.90, 0.072 * ruffle);
	lay(sea, wp.xz, 1.43, -0.86, 0.50, 0.082 * ruffle * ruffle);
	vec2 grad = sea.xy * wave_strength;
	float unseen = sea.z * wave_strength * wave_strength;
	if (swell > 0.0) {
		float e = 0.6;
		grad += swell * vec2(
			swell_shape(wp.xz + vec2(e, 0.0), swell_time) - swell_shape(wp.xz - vec2(e, 0.0), swell_time),
			swell_shape(wp.xz + vec2(0.0, e), swell_time) - swell_shape(wp.xz - vec2(0.0, e), swell_time)) / (2.0 * e);
	}
	// The bobber's ring and the last fish to rise, as in WaterReal.
	vec2 to_ring = wp.xz - ring.xy;
	float ring_r = length(to_ring);
	float dist = ring_r - ring.z * (bite_ring ? 0.74 : 1.23);
	float ring_fade = 1.0 - smoothstep(0.0, bite_ring ? 1.25 : 3.0, ring.z);
	if (bite_ring) ring_fade *= 0.56;
	grad += to_ring / max(ring_r, 0.001) * (cos(dist * 21.0) * 21.0 - 3.0 * sign(dist) * sin(dist * 21.0)) * exp(-abs(dist) * 3.0) * 0.0050 * ring_fade;
	if (risen.w > 0.0) {
		vec2 to_rise = wp.xz - risen.xy;
		float r = length(to_rise);
		float off = r - risen.z * 0.62;
		float left = (1.0 - smoothstep(0.4, 4.0, risen.z)) * risen.w;
		grad += to_rise / max(r, 0.001) * (cos(off * 11.0) * 11.0 - 2.0 * sign(off) * sin(off * 11.0)) * exp(-abs(off) * 2.0) * 0.011 * left * smoothstep(0.0, 0.35, r) * (1.0 - smoothstep(0.05, 0.22, px));
	}
	if (rain > 0.0) {
		grad += rain_gradient(wp.xz, px);
		unseen += 0.012 * rain;
	}
	vec3 nw = normalize(vec3(-grad.x, 1.0, -grad.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);

	// --- What lies under the water.
	float bed_z = texture(bed_depth, SCREEN_UV).r;
	vec4 bed = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, bed_z, 1.0);
	bed.xyz /= bed.w;
	float thick = max(length(bed.xyz) - length(VERTEX), 0.0);
	vec2 tilt = (VIEW_MATRIX * vec4(nw - vec3(0.0, 1.0, 0.0), 0.0)).xy;
	vec2 bend = vec2(tilt.x, -tilt.y) * refraction * clamp(thick * 0.8, 0.0, 1.0) / (1.0 + eye_distance * 0.02);
	vec2 uv_r = clamp(SCREEN_UV + bend, vec2(0.001), vec2(0.999));
	vec4 bed_r = INV_PROJECTION_MATRIX * vec4(uv_r * 2.0 - 1.0, texture(bed_depth, uv_r).r, 1.0);
	bed_r.xyz /= bed_r.w;
	float thick_r = length(bed_r.xyz) - length(VERTEX);
	if (thick_r <= 0.0) {
		uv_r = SCREEN_UV;
		thick_r = thick;
	}
	vec3 behind = textureLod(screen_tex, uv_r, min(thick_r * 0.35, 3.0)).rgb;
	vec3 deep_c = lin(deep) * daylight;
	vec3 shallow_c = lin(shallow) * daylight;
	vec3 sigma = absorb * mix(3.0, 1.0, clamp(murk, 0.0, 1.0)) / max(clarity, 0.08);
	vec3 trans = exp(-sigma * thick_r);
	// Light comes up through the thin backs of the waves leaning our way.
	float lit_back = clamp(0.5 + 1.6 * dot(grad, view_dir.xz) + 0.35 * swell_shape(wp.xz, swell_time), 0.0, 1.0);
	vec3 water_c = mix(deep_c, shallow_c, lit_back * lit_back * 0.8);
	vec3 under = behind * trans + water_c * (1.0 - trans);

	// --- What it throws back: six faces across the spread of slopes too fine
	// to draw, each with its own Fresnel and its own way out.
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
		// A ray thrown down meets another wave, and from there the sky.
		out_way.y = abs(out_way.y);
		// The mirror was taken from under the water: find that ray in it.
		vec4 v = VIEW_MATRIX * vec4(out_way.x, -out_way.y, out_way.z, 0.0);
		vec4 clip = PROJECTION_MATRIX * vec4(v.xy, min(v.z, -0.12), 1.0);
		vec2 uv = clip.xy / clip.w * 0.5 + 0.5;
		uv = vec2(uv.x, 1.0 - uv.y);
		thrown += lin(texture(surface, clamp(uv, vec2(0.003), vec2(0.997))).rgb) * w * f;
		share += w * f;
		weight += w;
	}
	thrown /= weight;
	share /= weight;
	float near_water = 1.0 - smoothstep(8.0, 60.0, eye_distance);
	vec3 color = under * (1.0 - share) + thrown * mix(reflect_far, reflect_near, near_water);

	// --- White water.
	vec3 sky_avg = (texture(surface, vec2(0.25, 0.3)).rgb + texture(surface, vec2(0.75, 0.3)).rgb
		+ texture(surface, vec2(0.25, 0.7)).rgb + texture(surface, vec2(0.75, 0.7)).rgb) * 0.25;
	float scene_light = clamp(dot(lin(sky_avg), vec3(0.2126, 0.7152, 0.0722)) * 1.7 + 0.03, 0.03, 1.2);
	float white = 0.0;
	float heave = swell_shape(wp.xz, swell_time);
	for (int i = 0; i < 6; i++) {
		vec4 rock = rocks[i];
		if (rock.w <= 0.0) continue;
		vec2 to = wp.xz - rock.xy;
		float far = length(to);
		if (far > rock.z * 3.2 + 14.0) continue;
		float a = atan(to.y, to.x);
		float shape = 1.0 + 0.16 * sin(a * 3.0 + rock.x) + 0.09 * sin(a * 7.0 + rock.y);
		float off = far - rock.z * shape;
		// It breaks on the side the swell comes from and is dragged off in the lee.
		float side = dot(to / max(far, 0.01), run_to);
		float surge = smoothstep(-0.5, 0.8, heave + 0.5 * sin(a * 2.0 + TIME * 0.33));
		float reach = rock.w * mix(4.5, 2.2, side * 0.5 + 0.5) * (0.35 + 0.85 * surge);
		float amount = 1.0 - smoothstep(-0.4, reach, off);
		white = max(white, lace(to * 0.55, amount * (0.72 + 0.35 * surge)));
		// Old foam stretched down the current.
		vec2 lee = vec2(dot(to, run_to), dot(to, vec2(-run_to.y, run_to.x)));
		float tail = smoothstep(0.0, rock.z, lee.x) * exp(-lee.x / (rock.z * 2.4)) * exp(-pow(lee.y / (rock.z * 0.95), 2.0));
		white = max(white, 0.6 * lace(vec2(lee.x * 0.22, lee.y * 0.8) + 7.0, tail * 0.74));
	}
	if (hull.x > 0.0) {
		float along = clamp((wp.z - hull.y) / (hull.z - hull.y), 0.0, 1.0);
		float beam = hull.x * (1.0 - pow(1.0 - smoothstep(0.0, 0.5, along), 2.2));
		float off = max(abs(wp.x) - beam, max(hull.y - wp.z, wp.z - hull.z));
		if (off < 5.0) {
			float slap = 0.5 + 0.5 * sin(TIME * 1.7 + wp.z * 0.9 + 3.0 * n(wp.xz * 0.5));
			float froth = 1.0 - smoothstep(0.0, 0.10 + 0.30 * slap * n(vec2(wp.z * 0.8, TIME * 0.5)), off);
			white = max(white, 0.65 * lace(wp.xz * 2.2, froth * 0.66));
		}
		// Bubbles trailing off the stern on the current, in ragged threads.
		vec2 aft = vec2(wp.z - hull.z, wp.x);
		if (aft.x > 0.0 && aft.x < 60.0) {
			float wide = 0.7 * hull.x + aft.x * 0.05;
			float band = exp(-pow(aft.y / wide, 2.0)) * exp(-aft.x / 12.0) * smoothstep(0.0, 0.8, aft.x);
			white = max(white, 0.30 * lace(vec2((aft.x - TIME * 0.35) * 1.1, aft.y * 2.6), band * 0.36));
		}
	}
	// Here and there a wave tips over.
	float crest = smoothstep(0.80, 0.90, n(wp.xz * vec2(0.13, 0.17) - run_to * TIME * 0.42)) * smoothstep(0.10, 0.24, dot(sea.xy, -run_to) + 0.05 * heave);
	white = max(white, crest * 0.55 * lace(wp.xz * 1.6, 0.62) * wave_strength);
	// A thin line where the water meets anything.
	float band = (1.0 - smoothstep(0.01, 0.16, thick)) * smoothstep(0.35, 0.7, n(wp.xz * 5.0 + TIME * 0.4));
	white = clamp(max(white, band * shore_foam), 0.0, 0.92);
	color = mix(color, vec3(0.80, 0.83, 0.84) * scene_light, white);

	ALBEDO = vec3(0.0);
	EMISSION = color;
	METALLIC = 0.0;
	SPECULAR = 0.5 * (1.0 - white) * smoothstep(0.0, 0.06, thick);
	// GGX's alpha is the slope spread times the root of two, and Godot squares
	// its roughness to get it.
	ROUGHNESS = clamp(sqrt(sqrt(unseen + pow(roughness, 4.0))), 0.0, 1.0);
	ALPHA = 1.0;
}
