shader_type spatial;
// The body of water in a tank, seen through its glass. What is behind it is
// bent a little, tinted by how far the light travels through water and lit
// from the lamp above, so fish at the back read as deeper in the tank.
render_mode unshaded, blend_mix, cull_back, depth_draw_never, shadows_disabled, fog_disabled;

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec3 box_min = vec3(-2.25, -1.86, -1.10);
uniform vec3 box_max = vec3(2.25, 1.16, 1.22);
uniform vec3 absorb = vec3(0.20, 0.070, 0.058);
uniform vec3 top_color : source_color = vec3(0.14, 0.33, 0.33);
uniform vec3 deep_color : source_color = vec3(0.020, 0.085, 0.13);
uniform float haze_rate = 0.19;
uniform float phase = 0.0;

varying vec3 model_pos;

void vertex() {
	model_pos = VERTEX;
}

float hash2(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash2(i), hash2(i + vec2(1.0, 0.0)), f.x),
		mix(hash2(i + vec2(0.0, 1.0)), hash2(i + vec2(1.0)), f.x), f.y);
}

// Fine specks drifting in the water on one upright plane.
float motes(vec2 p, float t) {
	p = p * 9.0 + vec2(t * 0.10, -t * 0.16);
	vec2 cell = floor(p);
	float h = hash2(cell);
	vec2 f = fract(p) - vec2(0.2 + 0.6 * h, 0.2 + 0.6 * hash2(cell + 19.3));
	return step(0.90, h) * (1.0 - smoothstep(0.015, 0.075, length(f)));
}

void fragment() {
	vec3 eye = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
	vec3 dir = normalize(model_pos - eye);
	vec3 inv = 1.0 / mix(dir, vec3(1e-4), lessThan(abs(dir), vec3(1e-4)));
	vec3 far_t = max((box_min - model_pos) * inv, (box_max - model_pos) * inv);
	float through = max(0.0, min(min(far_t.x, far_t.y), far_t.z));

	float front = length(VERTEX);
	float depth = textureLod(depth_texture, SCREEN_UV, 0.0).r;
	vec4 seen = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	float path = clamp(length(seen.xyz / seen.w) - front, 0.0, through);

	float t = TIME * 0.7 + phase;
	vec2 bend = vec2(sin(model_pos.y * 7.0 + t * 1.3 + model_pos.x * 2.1),
		cos(model_pos.x * 6.0 - t + model_pos.y * 3.0)) * 0.0010 * clamp(path, 0.0, 1.5);
	vec2 uv = SCREEN_UV + bend;
	float bent_depth = textureLod(depth_texture, uv, 0.0).r;
	vec4 bent = INV_PROJECTION_MATRIX * vec4(uv * 2.0 - 1.0, bent_depth, 1.0);
	if (length(bent.xyz / bent.w) < front) {
		uv = SCREEN_UV; // Never pull the frame in front of the glass into the water.
	}
	vec3 behind = textureLod(screen_texture, uv, clamp(path * 0.40, 0.0, 1.2)).rgb;

	vec3 mid = model_pos + dir * path * 0.5;
	float lift = smoothstep(box_min.y - 0.2, box_max.y, mid.y);
	vec3 body = mix(deep_color, top_color, lift * lift);
	float haze = 1.0 - exp(-haze_rate * path);
	vec3 color = behind * exp(-absorb * path) + body * haze;

	// Lamp light slanting down through the upper water.
	float slant = mid.x + (box_max.y - mid.y) * 0.24;
	float ray = noise(vec2(slant * 1.9 + t * 0.11, mid.z * 1.5))
		* noise(vec2(slant * 5.3 - t * 0.15, 4.0)) * (0.4 + 1.2 * noise(vec2(slant * 0.8 + t * 0.05, 9.0)));
	float under = smoothstep(box_min.y + 0.6, box_max.y, mid.y);
	float middle = 1.0 - smoothstep(1.2, 2.4, abs(mid.x));
	color += vec3(0.20, 0.42, 0.40) * smoothstep(0.24, 0.75, ray) * under * under * middle
		* clamp(path * 0.5, 0.0, 1.0) * 0.17;

	float specks = 0.0;
	for (int i = 0; i < 2; i++) {
		float plane = i == 0 ? 0.45 : -0.45;
		float reach = (plane - model_pos.z) / mix(dir.z, -1e-4, step(abs(dir.z), 1e-4));
		if (reach > 0.0 && reach < path) {
			vec2 at = (model_pos + dir * reach).xy;
			specks += motes(at + vec2(float(i) * 3.7), t) * smoothstep(box_min.y, box_max.y, at.y);
		}
	}
	color += vec3(0.30, 0.40, 0.36) * specks * 0.35;

	ALBEDO = color;
	ALPHA = 1.0;
}
