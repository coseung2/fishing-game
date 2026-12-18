shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
// Breaking waves along a beach strip. UV.x runs along the shore, UV.y from
// the sea edge (0) up the sand (1).
uniform vec3 foam_color : source_color = vec3(0.95, 0.97, 0.96);
uniform vec3 wet_color : source_color = vec3(0.32, 0.35, 0.32);
uniform float length_m = 200.0;
float h(vec2 p){vec3 q=fract(p.xyx*.1031);q+=dot(q,q.yzx+33.33);return fract((q.x+q.y)*q.z);}
float n(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);return mix(mix(h(i),h(i+vec2(1,0)),f.x),mix(h(i+vec2(0,1)),h(i+1.),f.x),f.y);}
void fragment() {
	float x = UV.x * length_m;
	float wobble = n(vec2(x * 0.08, TIME * 0.2)) * 0.25;
	// Each wave runs up the sand, thins out and slides back.
	float cycle = fract(TIME * 0.11 + n(vec2(x * 0.02, 3.0)) * 0.3);
	float reach = 0.15 + 0.7 * sin(cycle * 3.14159);
	float front = smoothstep(reach + 0.06 + wobble * 0.2, reach + wobble * 0.2, UV.y);
	float lace = n(vec2(x * 1.3, UV.y * 18.0 - TIME * 0.6)) * n(vec2(x * 0.5 + 9.0, UV.y * 7.0));
	float foam = front * smoothstep(0.18, 0.5, lace + (1.0 - abs(UV.y - reach) * 6.0) * 0.4);
	float wet = smoothstep(reach + 0.25, reach, UV.y) * 0.35;
	ALBEDO = mix(wet_color, foam_color, clamp(foam * 1.4, 0.0, 1.0));
	ALPHA = clamp(foam + wet * (1.0 - foam), 0.0, 1.0) * smoothstep(0.0, 0.05, UV.y) * (1.-smoothstep(0.85,1.0, UV.y));
}
