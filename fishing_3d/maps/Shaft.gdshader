shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_add, shadows_disabled;
// The hour's light on what draws itself unlit: 1 on a clear day (WeatherLook.gd).
global uniform vec3 day_light;
// Sun shafts through canopy or spray: additive cards that fade edge-on.
uniform vec3 tint : source_color = vec3(1.0, 0.93, 0.74);
uniform float strength = 0.12;
varying vec3 wp;
varying vec3 nrm;
float h(vec2 p){vec3 q=fract(p.xyx*.1031);q+=dot(q,q.yzx+33.33);return fract((q.x+q.y)*q.z);}
float n(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);return mix(mix(h(i),h(i+vec2(1,0)),f.x),mix(h(i+vec2(0,1)),h(i+1.),f.x),f.y);}
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz); }
void fragment() {
	vec3 view = normalize(CAMERA_POSITION_WORLD - wp);
	float facing = smoothstep(0.1, 0.6, abs(dot(view, nrm)));
	float beams = n(vec2(UV.x * 9.0 + TIME * 0.05, 0.5)) * n(vec2(UV.x * 23.0 - TIME * 0.03, 2.0));
	float fade = smoothstep(0.0, 0.3, UV.y) * (1.-smoothstep(0.55,1.0, UV.y)) * smoothstep(0.0, 0.2, UV.x) * (1.-smoothstep(0.8,1.0, UV.x));
	float near = smoothstep(3.0, 12.0, length(wp - CAMERA_POSITION_WORLD));
	ALBEDO = tint * day_light * strength * beams * fade * facing * near * 3.0;
}
