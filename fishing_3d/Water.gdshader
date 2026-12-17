shader_type spatial;
render_mode unshaded;

uniform vec2 weather_wind = vec2(0.92848, 0.37139);
uniform float weather_wave = 1.0;
uniform vec3 weather_tint = vec3(1.0);
varying vec3 wp;
uniform sampler2D surface : filter_linear, repeat_disable;
uniform vec3 ring = vec3(0.0, 0.0, 10.0);

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float h(vec2 p) {
	vec3 q = fract(p.xyx * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float n(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1.0, 0.0)), f.x),
		mix(h(i + vec2(0.0, 1.0)), h(i + 1.0), f.x), f.y);
}

void fragment() {
	vec3 from_eye = wp - CAMERA_POSITION_WORLD;
	float eye_distance = length(from_eye);
	float look_y = from_eye.y / max(eye_distance, 0.0001);
	float downward = clamp(-look_y, 0.0, 1.0);
	float near_water = 1.0 - smoothstep(6.0, 24.0, eye_distance);
	vec2 p = wp.xz * vec2(1.7, 5.8);
	float t = TIME * 0.36;
	float f = n(p + t) - 0.5;
	float g = n(p * 2.37 - t * 1.5) - 0.5;
	float l = n(p * 0.36 + vec2(t * 0.76, -t)) - 0.5;

	// World-anchored long crests instead of close-up greyscale grain.
	// Soften the curl before its screen-space period becomes too small.
	float along = dot(wp.xz, weather_wind);
	float across = dot(wp.xz, vec2(-weather_wind.y, weather_wind.x));
	float phase = 15.5 * along - TIME * 2.16 + 0.55 * sin(across * 1.3 + t * 0.5) + 1.45 * l;
	float resolved = 1.0 - smoothstep(0.55, 1.65, fwidth(phase));
	float wind_wave = sin(phase) * resolved * weather_wave;
	float wind_slope = cos(phase) * resolved * (0.84 + 0.38 * l) * weather_wave;

	// Keep the gameplay ring's spread, lifetime, and signal strength.
	float dist = length(wp.xz - ring.xy) - ring.z * 1.23;
	float ripple = sin(dist * 21.0) * exp(-abs(dist) * 3.0) * (1.0 - smoothstep(0.0, 3.0, ring.z));
	// Weather only scales natural wave slopes, never the player's ring.
	vec2 legacy_offset = vec2(g * 0.009 * weather_wave,
		0.043 * ((f + 0.55 * g + 0.7 * l) * weather_wave + 0.59 * ripple));
	vec2 wind_offset = vec2(wind_slope * 0.004, 0.014 * wind_slope + 0.043 * 0.59 * ripple);
	vec2 uv = vec2(SCREEN_UV.x, 1.0 - SCREEN_UV.y)
		+ mix(legacy_offset, wind_offset, near_water) * smoothstep(0.0, 0.16, downward);
	vec3 refl = texture(surface, clamp(uv, vec2(0.002), vec2(0.998))).rgb;

	float fresnel = pow(1.0 - abs(look_y), 3.0);
	vec3 far_color = mix(vec3(0.055, 0.135, 0.135), refl * vec3(0.83, 0.91, 0.92),
		0.38 + 0.53 * fresnel) + 0.028 * (f + l + g);
	vec3 near_color = mix(vec3(0.047, 0.122, 0.131), refl * vec3(0.86, 0.93, 0.94),
		0.30 + 0.59 * fresnel);
	float crest = smoothstep(0.70, 0.96, wind_wave);
	near_color += vec3(0.004, 0.008, 0.008) * wind_wave
		+ vec3(0.006, 0.010, 0.011) * crest * (0.93 + 0.28 * l);

	// See more of the existing bed only while looking down into nearby water.
	// This is the existing transparent surface, not a depth/refraction pass.
	float close_transmission = near_water * smoothstep(0.24, 0.68, downward);
	ALPHA = 0.78 + 0.21 * fresnel - 0.145 * close_transmission;
	ALBEDO = mix(far_color, near_color, near_water) * weather_tint + 0.073 * ripple;
}
