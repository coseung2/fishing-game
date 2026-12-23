shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
// The hour's light on what draws itself unlit: 1 on a clear day (WeatherLook.gd).
global uniform vec3 day_light;
// Low drifting mist sheets over water and along the valley floor.
uniform vec3 tint : source_color = vec3(0.86, 0.90, 0.90);
uniform float density = 0.34;
uniform vec2 drift = vec2(0.05, 0.015);
uniform float scale = 0.06;
varying vec3 wp;
float h(vec2 p){vec3 q=fract(p.xyx*.1031);q+=dot(q,q.yzx+33.33);return fract((q.x+q.y)*q.z);}
float n(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);return mix(mix(h(i),h(i+vec2(1,0)),f.x),mix(h(i+vec2(0,1)),h(i+1.),f.x),f.y);}
float fbm(vec2 p){float v=0.,a=.5;for(int i=0;i<5;i++){v+=a*n(p);p=p*2.07+11.3;a*=.5;}return v;}
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 p = wp.xz * scale + drift * TIME;
	float cloud = smoothstep(0.42, 0.85, fbm(p) * 0.75 + fbm(p * 2.3 - drift * TIME * 1.7) * 0.4);
	float edge = smoothstep(0.0, 0.25, UV.x) * (1.-smoothstep(0.75,1.0, UV.x)) * smoothstep(0.0, 0.25, UV.y) * (1.-smoothstep(0.75,1.0, UV.y));
	// Thin out when the camera is inside the sheet or looks along it.
	vec3 view = normalize(wp - CAMERA_POSITION_WORLD);
	float grazing = smoothstep(0.02, 0.22, abs(view.y));
	float near = smoothstep(2.0, 9.0, length(wp - CAMERA_POSITION_WORLD));
	ALBEDO = tint * day_light;
	ALPHA = density * cloud * edge * mix(0.45, 1.0, grazing) * near;
}
