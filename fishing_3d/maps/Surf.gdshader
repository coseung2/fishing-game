shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
// The hour's light on what draws itself unlit: 1 on a clear day (WeatherLook.gd).
global uniform vec3 day_light;
// Breaking waves along a beach strip. UV.x runs along the shore, UV.y from
// the sea edge (0) up the sand (1).
uniform vec3 foam_color : source_color = vec3(0.95, 0.97, 0.96);
uniform vec3 wet_color : source_color = vec3(0.32, 0.35, 0.32);
uniform float length_m = 200.0;
// 0: each wave keeps its own beat on TIME, as on the web. 1 (the photoreal
// tier, EstuaryBreakwater): the run-up follows the sea swell under it on the
// place's clock (swell_time, set by MapBase as for the water and the rock
// foam), so the surf breaks with the waves the boats and the float ride, and
// the white band and the wet sand behind it widen as a crest comes in and
// narrow as it draws back.
uniform float on_swell = 0.0;
// 1 on the photoreal breakwater: keep the foam net open and hold the unlit
// surf back under the moon instead of glowing white.
uniform float night_dim = 0.0;
// 1 on the photoreal breakwater: thinner, more open foam net. 0 keeps the
// previous lace formula exactly for every other surf strip.
uniform float foam_open = 0.0;
// Opt-in only for the estuary's bed-shaped foam mesh; old strips are unchanged.
uniform float shore_follow = 0.0;
uniform float shore_swell = 0.13;
uniform float shore_swash = 0.045;
// The beach's own noise, kept apart from the swell's h() and n() so the web
// strip draws exactly as before.
float sh(vec2 p){vec3 q=fract(p.xyx*.1031);q+=dot(q,q.yzx+33.33);return fract((q.x+q.y)*q.z);}
float sn(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);return mix(mix(sh(i),sh(i+vec2(1,0)),f.x),mix(sh(i+vec2(0,1)),sh(i+1.),f.x),f.y);}
// swell_time and swell_shape(), shared with the water.
#include "res://maps/Swell.gdshaderinc"
#include "res://maps/Swash.gdshaderinc"
varying vec3 wp;
varying float strand_bed_y;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	strand_bed_y = wp.y;
	if (shore_follow > 0.0) {
		float sea = shore_swell * swell_shape(wp.xz, swell_time);
		VERTEX.y += max(0.0, sea - wp.y) + 0.055;
	}
}
void fragment() {
	float x = UV.x * length_m;
	float wobble = sn(vec2(x * 0.08, TIME * 0.2)) * 0.25;
	// Each wave runs up the sand, thins out and slides back.
	float cycle = fract(TIME * 0.11 + sn(vec2(x * 0.02, 3.0)) * 0.3);
	float reach = 0.15 + 0.7 * sin(cycle * 3.14159);
	// How far behind the front the sand stays wet, and how white the front is.
	float wet_width = 0.25;
	float white = 1.0;
	if (on_swell > 0.0) {
		// The swell at this stretch of beach: a crest runs the water up the
		// sand, a trough draws it back down. The swell's crests cross the
		// strip at a slant, so the run-up travels along the beach.
		float up = smoothstep(-0.7, 0.9, swell_shape(wp.xz, swell_time));
		reach = mix(reach, 0.12 + 0.66 * up + (sn(vec2(x * 0.05, 7.0)) - 0.5) * 0.08, on_swell);
		wet_width = mix(wet_width, 0.12 + 0.22 * up, on_swell);
		white = mix(white, 0.55 + 0.6 * up, on_swell);
	}
	float front = smoothstep(reach + 0.06 + wobble * 0.2, reach + wobble * 0.2, UV.y);
	float lace = sn(vec2(x * 1.3, UV.y * 18.0 - TIME * 0.6)) * sn(vec2(x * 0.5 + 9.0, UV.y * 7.0));
	float foam = front * smoothstep(0.18, 0.5, lace + (1.0 - abs(UV.y - reach) * 6.0) * 0.4) * white;
	float strand_gap = 0.0;
	if (on_swell > 0.0) {
		// Seen close: a ragged thin lip at the front, and behind it a net of
		// bubbles that opens into holes and thins away toward the sea.
		vec2 m = vec2(x, UV.y * 7.0);
		if (shore_follow > 0.0) {
			float near_edge = 1.0 - smoothstep(25.0, 45.0, length(wp - CAMERA_POSITION_WORLD));
			float shore_level = shore_swell * swell_shape(wp.xz, swell_time) + shore_swash * mix(-0.4, swash_height(wp.xz, swell_time), near_edge);
			strand_gap = shore_level - strand_bed_y;
			m.y = reach * 7.0 - strand_gap / 0.11;
		}
		float lip = reach * 7.0 + (sn(vec2(x * 0.33, 11.0)) - 0.5) * 0.9 + (sn(vec2(x * 1.6, 23.0)) - 0.5) * 0.28 + (sn(vec2(x * 6.0, 31.0)) - 0.5) * 0.07;
		float back = lip - m.y;
		vec2 slid = m + vec2(0.0, -reach * 3.2);
		slid += (vec2(sn(m * 1.1 + 3.0), sn(m * 1.1 + 47.0)) - 0.5) * 0.7;
		float net = max(1.0 - abs(2.0 * sn(slid * 1.9) - 1.0) * 1.0, (1.0 - abs(2.0 * sn(slid * 4.6 + 13.0) - 1.0)) * 0.94);
		net += (sn(slid * 17.0) - 0.5) * 0.16;
		float patchy = smoothstep(0.25, 0.75, sn(vec2(x * 0.16, 5.0) + vec2(0.0, m.y * 0.12)));
		float open = mix(0.52, 1.02, clamp(back / mix(1.1, 3.4, patchy), 0.0, 1.0));
		float lacy = smoothstep(open, open + mix(0.16, 0.19, foam_open), net) * step(0.0, back) * white;
		float edge = smoothstep(0.0, 0.03, back) * (1.0 - smoothstep(0.05, 0.05 + 0.20 * sn(vec2(x * 2.3, 71.0)), back)) * smoothstep(0.2, 0.5, sn(vec2(x * 3.1, 83.0)) + 0.3 * patchy);
		float lace_gain = mix(0.86, 0.64, foam_open);
		float edge_gain = mix(0.80, 0.72, foam_open);
		float lace_mix = mix(0.72, 0.66, foam_open);
		foam = mix(foam, clamp(lacy * lace_gain + edge * edge_gain, 0.0, 1.0) * lace_mix, on_swell);
	}
	float wet = smoothstep(reach + wet_width, reach, UV.y) * 0.35;
	if (shore_follow > 0.0) {
		foam *= smoothstep(-0.036, 0.006, strand_gap);
		wet = 0.0;
	}
	float surf_night = 1.0 - smoothstep(0.25, 0.75, dot(day_light, vec3(0.333)));
	vec3 surf_light = day_light * mix(1.0, 0.55, surf_night * night_dim);
	ALBEDO = mix(wet_color, foam_color, clamp(foam * 1.4, 0.0, 1.0)) * surf_light;
	ALPHA = clamp(foam + wet * (1.0 - foam), 0.0, 1.0) * smoothstep(0.0, 0.05, UV.y) * (1.-smoothstep(0.85,1.0, UV.y));
	if (shore_follow > 0.0) ALPHA *= smoothstep(0.0, 8.0, x) * (1.0 - smoothstep(length_m - 8.0, length_m, x));
}
