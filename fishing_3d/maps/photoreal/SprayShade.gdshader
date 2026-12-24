shader_type spatial;
// renderer: forward_plus
// The mesh that only casts a spray tree's shadow: solid leaf shapes, so the
// shadow maps are drawn without reading a texture or dropping a single pixel
// (the cards' cut-outs cost more there than in the picture itself).
render_mode cull_disabled, unshaded;
#include "res://maps/Wind.gdshaderinc"
uniform float model_height = 20.0;
uniform float lean = 0.075;
uniform float stiffness = 9.2;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	if (lean > 0.0) {
		float tall = model_height * length(MODEL_MATRIX[1].xyz);
		float u = clamp(VERTEX.y / model_height, 0.0, 1.0);
		vec2 sway = wind_sway(root, tall, TIME, stiffness) * min(tall * lean, 1.45) * u * u;
		VERTEX += inverse(mat3(MODEL_MATRIX)) * vec3(sway.x, -dot(sway, sway) * 0.12, sway.y);
	}
}

void fragment() {
	ALBEDO = vec3(0.0);
}
