shader_type spatial;
// renderer: forward_plus
// Power lines across the dike: thin as they are in life, but never thinner
// than a pixel on screen, so at a distance they stay one unbroken line.
// In the alpha pass so the screen-space reflection never catches these thin
// lines: in the opaque buffer they read as bright threads lying on the mud.
render_mode cull_disabled, blend_mix, depth_draw_never;
uniform vec3 colour : source_color = vec3(0.115, 0.115, 0.120);
uniform float radius = 0.009;
// World metres of radius per metre of distance: about 1.3 px at 1080p, 70° fov.
uniform float per_metre = 0.00086;

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float d = distance(wp, CAMERA_POSITION_WORLD);
	float want = max(radius, d * per_metre);
	VERTEX += NORMAL * (want - radius);
}

void fragment() {
	ALBEDO = colour;
	ROUGHNESS = 0.7;
	SPECULAR = 0.1;
	ALPHA = 0.90;
}
