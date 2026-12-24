shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
// The hour's light on what draws itself unlit: 1 on a clear day (WeatherLook.gd).
global uniform vec3 day_light;
// White water running along UV.y: waterfalls, riffles and the upper stream.
uniform vec3 water_color : source_color = vec3(0.20, 0.32, 0.31);
uniform vec3 foam_color : source_color = vec3(0.93, 0.96, 0.95);
uniform float speed = 1.2;
uniform float foam = 0.6;
uniform float opacity = 0.9;
uniform vec2 stretch = vec2(6.0, 1.2);
// Clear rapids: how much of the water body shows between the foam (1 keeps
// the old look) and whether the ends along UV.y fade out too (0 keeps them hard).
uniform float body = 1.0;
uniform float fade_y = 0.0;
float h(vec2 p){vec3 q=fract(p.xyx*.1031);q+=dot(q,q.yzx+33.33);return fract((q.x+q.y)*q.z);}
float n(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);return mix(mix(h(i),h(i+vec2(1,0)),f.x),mix(h(i+vec2(0,1)),h(i+1.),f.x),f.y);}
float fbm(vec2 p){float v=0.,a=.5;for(int i=0;i<4;i++){v+=a*n(p);p=p*2.03+17.1;a*=.5;}return v;}
void fragment() {
	vec2 uv = UV * stretch;
	float t = TIME * speed;
	float streak = fbm(vec2(uv.x * 3.0, uv.y - t * 2.2));
	float churn = fbm(vec2(uv.x * 7.0 + 3.0, uv.y * 2.0 - t * 3.1));
	float white = smoothstep(0.62 - foam * 0.35, 0.86, streak * 0.65 + churn * 0.55);
	float edge = smoothstep(0.0, 0.08, UV.x) * (1.-smoothstep(0.92,1.0, UV.x));
	float ends = smoothstep(0.0, 0.3, UV.y) * (1.0 - smoothstep(0.7, 1.0, UV.y));
	float soft = smoothstep(0.0, 0.3, UV.x) * (1.0 - smoothstep(0.7, 1.0, UV.x));
	edge = mix(edge, soft * ends, fade_y);
	ALBEDO = mix(water_color, foam_color, white) * day_light;
	ALPHA = opacity * edge * mix(0.55 * body, 1.0, white);
}
