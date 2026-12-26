shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
// r60: existing harbour models get ground-side grime, splash mud, rain-faded
// patches and salt bloom in world space. Nothing is recoloured to one flat tone.
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float base_y = 1.30;
uniform float rough_base = 0.72;
uniform float metal_base = 0.0;
uniform float fade_amount = 0.6;
uniform float dirt_strength = 1.0;
uniform float saturation = 1.0;
uniform float seed = 0.0;
uniform float use_tex = 1.0;
uniform float use_orm = 0.0;
uniform float has_normal = 0.0;
varying vec3 wp;
varying vec3 wn;
float h3(vec3 p) { p = fract(p * .1031); p += dot(p, p.yzx + 33.33); return fract((p.x + p.y) * p.z); }
float vn3(vec3 p) {
	vec3 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h3(i), h3(i + vec3(1,0,0)), f.x), mix(h3(i + vec3(0,1,0)), h3(i + vec3(1,1,0)), f.x), f.y),
		mix(mix(h3(i + vec3(0,0,1)), h3(i + vec3(1,0,1)), f.x), mix(h3(i + vec3(0,1,1)), h3(i + vec3(1,1,1)), f.x), f.y), f.z);
}
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz + vec3(seed * 1.37, 0.0, seed * .73);
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	vec3 base = tint.rgb * mix(vec3(1.0), texture(albedo_tex, UV).rgb, use_tex);
	base = mix(vec3(dot(base, vec3(.30, .59, .11))), base, saturation);
	// Rain/sun fade: broad pale blotches and greyed paint, never uniform.
	float clouds = vn3(wp * vec3(1.8, 2.7, 1.8));
	float patches = vn3(wp * vec3(5.5, 3.4, 5.5) + 4.1);
	float fade = clamp((clouds * .65 + patches * .35 - .34) * 1.9, 0.0, 1.0) * fade_amount;
	float lum = dot(base, vec3(.30, .59, .11));
	vec3 faded = mix(base, vec3(lum) * vec3(.86, .84, .77) + vec3(.035, .033, .028), .46);
	base = mix(base, faded, fade);
	// Lower 26 cm: mud splash, damp dirt and green-black mildew in the crevices.
	float lower = 1.0 - smoothstep(0.0, 0.26, wp.y - base_y);
	float splash = lower * (0.40 + 0.60 * vn3(wp * vec3(8.0, 5.0, 8.0)));
	float dirt = clamp(lower * (.40 + .60 * vn3(wp * vec3(3.2, 2.1, 3.2) + 9.0)), 0.0, 1.0);
	vec3 grime = vec3(.085, .077, .061) * (.55 + .55 * vn3(wp * 22.0));
	float spots = smoothstep(.58, .82, vn3(wp * vec3(13.0, 9.0, 13.0) + 2.0));
	float dirt_amt = dirt_strength;
	base = mix(base, grime, clamp((dirt * .42 + splash * .12) * dirt_amt, 0.0, 0.55));
	base = mix(base, base * vec3(.56, .60, .50), spots * lower * .34 * dirt_amt);
	// Salt/rain streaks running down from the top.
	float streak = vn3(vec3(wp.x * 16.0, wp.y * 2.2, wp.z * 16.0) + 6.0);
	float salt = smoothstep(.64, .86, streak) * smoothstep(.18, .45, wp.y - base_y) * fade_amount;
	base = mix(base, vec3(.66, .64, .58), salt * .25);
	ALBEDO = max(base, vec3(.008));
	vec3 orm = texture(orm_tex, UV).rgb;
	AO = mix(1.0, orm.r, use_orm);
	ROUGHNESS = mix(clamp(rough_base + (dirt * .26 + salt * .12) * dirt_amt, .32, .99), orm.g, use_orm);
	METALLIC = mix(metal_base * (1.0 - clamp((dirt * .75 + salt * .4) * dirt_amt, 0.0, .8)), orm.b, use_orm);
	SPECULAR = .28;
	if (has_normal > .5) {
		NORMAL_MAP = texture(normal_tex, UV).rgb;
		NORMAL_MAP_DEPTH = .8;
	}
}
