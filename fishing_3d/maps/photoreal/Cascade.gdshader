shader_type spatial;
render_mode cull_disabled, depth_draw_never, diffuse_lambert_wrap, specular_schlick_ggx;
// renderer: forward_plus
// Water falling over a lip. UV.x: metres across, UV.y: metres along the fall
// from the lip. It leaves in clear tongues that show the rock, breaks into
// strands and is torn white by the foot.
uniform sampler2D depth_texture : hint_depth_texture, filter_nearest, repeat_disable;
uniform float speed = 3.4;
uniform float drop = 7.0;
uniform float wide = 13.0;
uniform float salt = 0.0;
uniform float cover = 1.0;
float h(vec2 p){vec3 q=fract(p.xyx*.1031);q+=dot(q,q.yzx+33.33);return fract((q.x+q.y)*q.z);}
float n(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);return mix(mix(h(i),h(i+vec2(1,0)),f.x),mix(h(i+vec2(0,1)),h(i+1.),f.x),f.y);}
float fbm(vec2 p){float v=0.,a=.5;for(int i=0;i<4;i++){v+=a*n(p);p=p*2.03+17.1;a*=.5;}return v;}
float veil(vec2 p, float fall, float t) {
	// Falling water speeds up: its marks draw out as it goes.
	float run = sqrt(max(fall, 0.0) + 0.25) * 2.2 - t;
	float sway = (n(vec2(p.x * 0.5 + salt, run * 0.4)) - 0.5) * 0.9 * fall / drop;
	sway += (n(vec2(p.x * 1.9 + salt * 2.0, run * 0.9)) - 0.5) * 0.35 * fall / drop;
	float x = p.x + sway;
	float strands = fbm(vec2(x * 2.6 + salt, run * 0.32));
	float threads = fbm(vec2(x * 11.0 + salt * 3.0, run * 0.85));
	float beads = fbm(vec2(x * 24.0, run * 2.6 + 9.0));
	// It comes in gouts: thrown lumps that tear the strands across, small at the
	// lip and wide and ragged by the foot.
	float down = clamp(fall / drop, 0.0, 1.0);
	float gouts = fbm(vec2(x * 1.5 + salt * 5.0 + 0.8 * n(vec2(x * 3.0, run)), run * 1.25)) * 0.62 + fbm(vec2(x * 4.3, run * 2.1 + 31.0)) * 0.42;
	return mix(strands * 0.52 + threads * 0.33 + beads * 0.22, gouts * 0.72 + threads * 0.12 + beads * 0.24, smoothstep(0.02, 0.55, down) * 0.72);
}
void fragment() {
	float fall = UV.y;
	float share = clamp(fall / drop, 0.0, 1.0);
	float t = TIME * speed;
	float v = veil(UV, fall, t);
	// Where the lip lets it through: a few broad tongues, dry rock between.
	float tongue = smoothstep(0.30, 0.56, fbm(vec2(UV.x * 1.05 + salt * 1.7, 3.0 + share * 0.9)) + 0.10 * share);
	// Its edges are thrown strands, not a hem.
	float hem = min(UV.x, wide - UV.x) + (n(vec2(UV.x * 5.0 + salt, sqrt(fall + 0.25) * 3.0 - t * 0.5)) - 0.55) * (0.5 + 0.9 * share) + (n(vec2(UV.x * 17.0, sqrt(fall + 0.25) * 7.0 - t)) - 0.5) * 0.35;
	float side = smoothstep(0.0, 0.7, hem);
	float white = smoothstep(mix(0.54, 0.34, share), mix(0.84, 0.66, share), v);
	// At the lip it is clear and thin: only its marks show, not a pane.
	float body = mix(0.10, 0.20, smoothstep(0.0, 0.25, share));
	float a = max(white, body * smoothstep(0.30, 0.55, v)) * tongue * side * cover;
	a *= smoothstep(0.0, 0.45, fall);
	// Where it slides over rock it thins out into wet stone, not along a cut.
	vec4 back = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, texture(depth_texture, SCREEN_UV).r, 1.0);
	a *= mix(smoothstep(0.0, 0.22, VERTEX.z - back.z / back.w), 1.0, smoothstep(0.35, 0.8, share));
	float e = 0.03;
	float slope = (veil(UV + vec2(e, 0.0), fall, t) - v) / e;
	NORMAL = normalize(NORMAL - TANGENT * slope * 0.10);
	ALBEDO = mix(vec3(0.20, 0.27, 0.25), vec3(0.74, 0.79, 0.79), white * (0.72 + 0.28 * n(UV * vec2(9.0, 2.0) - vec2(0.0, t))));
	BACKLIGHT = vec3(0.35, 0.40, 0.40) * white;
	ROUGHNESS = mix(0.12, 0.7, white);
	SPECULAR = 0.4;
	ALPHA = clamp(a, 0.0, 0.97);
}
