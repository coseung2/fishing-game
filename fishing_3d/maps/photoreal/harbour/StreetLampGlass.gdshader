shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
// Street-lamp lantern glass for the estuary only. The imported glass is one
// opaque surface whose texture has dark panes with pale glazing bars. After
// dark the panes emit light, brightest behind the middle of each pane (where
// the bulb sits) and fading toward its edges; the pale bars stay dark so the
// glazing lines show in front of the glow. No extra light is created.
uniform sampler2D glass_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform float lit = 0.0;
uniform vec3 warm : source_color = vec3(1.0, .70, .34);
uniform float glow = 2.15;
varying vec3 lamp_p;
varying vec3 lamp_n;
void vertex() {
	lamp_p = VERTEX;
	lamp_n = normalize(NORMAL);
}
void fragment() {
	vec3 n = normalize(lamp_n);
	vec3 tangent = normalize(cross(vec3(0., 1., 0.), n) + vec3(1e-4, 0., 0.));
	float h = dot(lamp_p, tangent);
	float v = lamp_p.y - 3.305;
	// Lantern panes are about 0.13 m wide and 0.19 m tall around the bulb.
	float r = length(vec2(h / .128, v / .188));
	float hot = pow(clamp(1. - r, 0., 1.), 1.35);
	vec3 tex = texture(glass_tex, UV).rgb;
	float lum = max(tex.r, max(tex.g, tex.b));
	// The scan's pane interiors are near black; the lighter frame/grille lines
	// suppress emission and silhouette against the warm glass.
	float pane = 1. - smoothstep(.04, .24, lum);
	float e = lit * glow * pane * (.10 + .90 * hot);
	ALBEDO = mix(tex * .72, vec3(.94, .86, .70), lit * .08);
	ROUGHNESS = mix(.74, .20, lit);
	METALLIC = mix(.82, 0., lit);
	SPECULAR = mix(.25, .50, lit);
	EMISSION = warm * e;
}
