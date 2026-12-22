shader_type spatial;
// One pane of tank glass: clear head-on, mirroring the room at a glancing
// angle, bright green along its cut edges and rim, with the water's edge
// drawn where the surface meets it.
render_mode unshaded, blend_mix, cull_back, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec2 pane_min = vec2(-2.3, -1.86);
uniform vec2 pane_max = vec2(2.3, 1.40);
// The axis the pane's faces point along: 2 for the front, 0 for the sides.
uniform int axis = 2;
uniform float water_y = 1.16;

varying vec3 model_pos;
varying vec3 model_normal;
varying vec3 world_normal;

void vertex() {
	model_pos = VERTEX;
	model_normal = NORMAL;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 world = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 to_eye = normalize(CAMERA_POSITION_WORLD - world);
	vec3 n = normalize(world_normal);
	float facing = clamp(dot(n, to_eye), 0.0, 1.0);
	float fresnel = 0.02 + 0.98 * pow(1.0 - facing, 5.0);
	vec3 bounce = reflect(-to_eye, n);
	float lamp = pow(max(dot(bounce, normalize(vec3(-0.42, 0.10, 0.90))), 0.0), 120.0);

	vec2 p = axis == 2 ? model_pos.xy : model_pos.zy;
	vec2 to_edge = min(p - pane_min, pane_max - p);
	float border = min(to_edge.x, to_edge.y);

	// Two soft slanted reflections lying across the pane.
	float s = p.x * 0.62 + p.y * 0.48;
	float streak = exp(-pow((s + 0.62) * 3.4, 2.0)) * 0.55 + exp(-pow((s + 0.18) * 11.0, 2.0));
	streak *= smoothstep(-1.2, 0.9, p.y);

	vec3 color = vec3(0.42, 0.58, 0.62);
	float alpha = fresnel * 0.34 + streak * 0.055 + lamp * 0.07;
	color += vec3(0.55, 0.42, 0.24) * lamp;

	if (abs(model_normal[axis]) < 0.55) {
		// The thickness of the glass, lit from within.
		float glow = 0.55 + 0.45 * smoothstep(-1.6, 1.4, model_pos.y);
		color = vec3(0.26, 0.66, 0.55) * glow;
		alpha = 0.64;
	} else {
		float rim = 1.0 - smoothstep(0.004, 0.030, border);
		color = mix(color, vec3(0.34, 0.70, 0.60), rim);
		alpha = max(alpha, rim * 0.42);
		float line = 1.0 - smoothstep(0.003, 0.012, abs(model_pos.y - water_y));
		float ripple = 0.75 + 0.25 * sin(p.x * 17.0 + TIME * 1.7) * sin(p.x * 5.3 - TIME);
		color = mix(color, vec3(0.80, 0.95, 0.93), line);
		alpha = max(alpha, line * 0.80 * ripple);
	}
	ALBEDO = color;
	ALPHA = clamp(alpha, 0.0, 1.0);
}
