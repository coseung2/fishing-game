// The ground's real relief (Forward+): how far the scans' own measured height
// lifts the soil over the coarse terrain mesh. GroundPatch.gd's fine mesh is
// raised by it, and stones and fallen leaves sit on the same surface, because
// they all read it here. Off while `lift` is zero.
uniform sampler2D ground_shape : filter_linear, repeat_disable; // height, share of the lift, normal x, z
uniform sampler2D ground_tint : filter_linear, repeat_disable; // ground_color with its baked shade
uniform float ground_half = 0.0;
uniform float ground_step = 1.0;
uniform sampler2D main_height : filter_linear_mipmap, repeat_enable;
uniform sampler2D alt_height : filter_linear_mipmap, repeat_enable;
uniform float main_scale = 0.25;
uniform float alt_scale = 0.3;
// What stands in the ground (GroundPatch.foot): r how far soil is heaped
// against it (1 is HEAP metres), g how much sky it takes from the ground.
uniform sampler2D ground_feet : filter_linear, repeat_disable, hint_default_black;
uniform float feet_width = 128.0;
const float HEAP = 0.16;
// Where the player's eye is. CAMERA_POSITION_WORLD is the light in a shadow
// pass, and shadows have to fall from the lifted ground too.
uniform vec3 ground_eye = vec3(0.0);
// Metres from the lowest to the highest point of the main and the alt scan.
uniform vec2 lift = vec2(0.0);
const float LIFT_NEAR = 13.0;
const float LIFT_FAR = 21.0;

vec2 ground_uv(vec2 p) {
	return ((p + ground_half) / ground_step + 0.5) / vec2(textureSize(ground_shape, 0));
}

// The terrain mesh's own surface: the same two triangles a cell.
float ground_base(vec2 p) {
	vec2 f = (p + ground_half) / ground_step;
	ivec2 c = ivec2(floor(f));
	vec2 t = f - floor(f);
	float a = texelFetch(ground_shape, c, 0).r;
	float d = texelFetch(ground_shape, c + ivec2(1, 1), 0).r;
	if (t.x >= t.y) {
		float b = texelFetch(ground_shape, c + ivec2(1, 0), 0).r;
		return a + t.x * (b - a) + t.y * (d - b);
	}
	float b = texelFetch(ground_shape, c + ivec2(0, 1), 0).r;
	return a + t.y * (b - a) + t.x * (d - b);
}

// Main (1) or alt (0) here: moss and litter lie in the alt scan's hollows and
// leave its high stones bare.
float ground_mix(float mask, float stone) {
	return smoothstep(0.36, 0.6, mask + (0.52 - stone) * 0.62 * (1.0 - abs(mask * 2.0 - 1.0) * 0.55));
}

float ground_lift(vec2 p, float lod) {
	float far = 1.0 - smoothstep(LIFT_NEAR, LIFT_FAR, distance(p, ground_eye.xz));
	if (far <= 0.0 || lift.x + lift.y <= 0.0) return 0.0;
	vec2 at = ground_uv(p);
	float stone = textureLod(alt_height, p * alt_scale, lod).r;
	float w = ground_mix(textureLod(ground_tint, at, 0.0).a, stone);
	float heap = textureLod(ground_feet, p / feet_width + 0.5, 0.0).r;
	return heap * HEAP * far * (0.7 + 0.6 * stone) + mix(stone * lift.y, textureLod(main_height, p * main_scale, lod).r * lift.x, w) * textureLod(ground_shape, at, 0.0).g * far;
}
