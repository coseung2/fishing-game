shader_type spatial;
// renderer: forward_plus
// The shade a fallen leaf throws on the ground under it, drawn as a second
// pass over GroundLeaf's own leaves: each is laid flat on the soil, pushed
// away from the sun by how high that point of it stands, and softened as it
// lifts. The sun's shadow map has no texels to spare for something that
// stands a finger's breadth off the ground.
render_mode blend_mix, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
#include "res://maps/photoreal/GroundRelief.gdshaderinc"
uniform sampler2D colour : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 to_sun = vec3(0.4, 0.6, 0.4);
uniform float sunlit = 1.0; // 0 under a closed sky: only the contact is left
varying float high;
varying float near;

void vertex() {
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float up = max(VERTEX.y * length(MODEL_MATRIX[1].xyz), 0.0);
	high = up;
	at.xz -= to_sun.xz / max(to_sun.y, 0.3) * up * mix(0.25, 1.0, sunlit);
	at.y = ground_base(at.xz) + 0.004 + ground_lift(at.xz, 3.0);
	vec4 eye = VIEW_MATRIX * vec4(at, 1.0);
	near = 1.0 - smoothstep(6.0, 9.0, length(eye.xyz));
	// A little toward the eye: the drawn soil is finer than the map read here.
	eye.xyz *= 1.0 - 0.016 / max(length(eye.xyz), 0.2);
	POSITION = near > 0.0 ? PROJECTION_MATRIX * eye : vec4(0.0, 0.0, -2.0, 1.0);
}

void fragment() {
	float soft = clamp(high / 0.05, 0.0, 1.0);
	float cover = textureLod(colour, UV, mix(2.0, 4.6, soft)).a;
	ALBEDO = vec3(0.018, 0.013, 0.010);
	ALPHA = smoothstep(0.08, 0.85, cover) * mix(0.92, 0.50, soft) * mix(0.62, 1.0, sunlit) * near;
}
