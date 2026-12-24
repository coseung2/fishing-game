shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
// The hour's light on what draws itself unlit: 1 on a clear day (WeatherLook.gd).
global uniform vec3 day_light;
// Rings from a rising or jumping fish. age runs from 0 in seconds; the card
// is a 2 m square, and three rings spread and fade out by about 3 s.
uniform float age = 10.0;
uniform float scale = 1.0;
uniform vec3 color : source_color = vec3(0.85, 0.9, 0.9);
void fragment() {
	float d = length(UV * 2.0 - 1.0) / scale;
	float a = 0.0;
	for (int i = 0; i < 3; i++) {
		float r = (age - float(i) * 0.28) * 0.34;
		if (r > 0.0) a += exp(-pow((d - r) * 26.0, 2.0)) * (1.0 - smoothstep(0.0, 1.0, r));
	}
	float splash = exp(-d * d * 60.0) * max(0.0, 1.0 - age * 2.5);
	ALBEDO = color * day_light;
	ALPHA = clamp(a * 0.42 + splash * 0.8, 0.0, 1.0) * (1.0 - smoothstep(2.0, 3.2, age));
}
