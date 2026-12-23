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
// The beach's own noise, kept apart from the swell's h() and n() so the web
// strip draws exactly as before.
float sh(vec2 p){vec3 q=fract(p.xyx*.1031);q+=dot(q,q.yzx+33.33);return fract((q.x+q.y)*q.z);}
float sn(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);return mix(mix(sh(i),sh(i+vec2(1,0)),f.x),mix(sh(i+vec2(0,1)),sh(i+1.),f.x),f.y);}
// swell_time and swell_shape(), shared with the water.
#include "res://maps/Swell.gdshaderinc"
varying vec3 wp;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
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
	float wet = smoothstep(reach + wet_width, reach, UV.y) * 0.35;
	ALBEDO = mix(wet_color, foam_color, clamp(foam * 1.4, 0.0, 1.0)) * day_light;
	ALPHA = clamp(foam + wet * (1.0 - foam), 0.0, 1.0) * smoothstep(0.0, 0.05, UV.y) * (1.-smoothstep(0.85,1.0, UV.y));
}
