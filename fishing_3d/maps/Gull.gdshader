shader_type spatial;
render_mode cull_disabled;
// Bird wings flap around the body axis; INSTANCE_ID offsets the beat.
uniform vec3 color : source_color = vec3(0.92, 0.93, 0.92);
uniform vec3 tips : source_color = vec3(0.12, 0.12, 0.13);
uniform float beat_rate = 5.5;
// 1 for the modelled bird (photoreal/Bird.gd), whose own colours shade it.
uniform float modelled = 0.0;
varying float span;
void vertex() {
	span = abs(VERTEX.x);
	// INSTANCE_CUSTOM.r is how hard this bird is flapping (0 = gliding).
	float beat = sin(TIME * beat_rate + float(INSTANCE_ID) * 1.7);
	VERTEX.y += beat * span * span * 0.55 * INSTANCE_CUSTOM.r + span * span * 0.08 * (1.0 - INSTANCE_CUSTOM.r);
}
void fragment() {
	ALBEDO = modelled > 0.0 ? mix(color * COLOR.rgb, tips, COLOR.a) : mix(color, tips, smoothstep(0.65, 0.85, span));
	ROUGHNESS = 0.8;
}
