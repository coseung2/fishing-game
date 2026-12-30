shader_type spatial;
// renderer: forward_plus
// The floats of Floats.gd. UV2.x: the antenna's radius, held to a least width
// on screen so it does not vanish far off (0 elsewhere). UV2.y: the part,
// 0 carbon leg, 1 wooden body, 2 painted antenna, 3 rubber eye.
uniform float water_height = 0.0;
// Least width of the antenna on screen, in pixels. Length and body stay true.
uniform float least_pixels = 1.5;
varying float height_above_water;
varying flat float part;

void vertex() {
	if (UV2.x > 0.0) {
		float size = length(MODEL_MATRIX[0].xyz);
		// Metres one pixel covers at this height of the antenna.
		float depth = PROJECTION_MATRIX[3][3] == 0.0 ? -(MODELVIEW_MATRIX * vec4(0.0, VERTEX.y, 0.0, 1.0)).z : 1.0;
		float pixel = 2.0 * depth / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);
		VERTEX.xz *= max(1.0, 0.5 * least_pixels * pixel / (UV2.x * size));
	}
	part = floor(UV2.y + 0.5);
	height_above_water = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y - water_height;
}

float speck(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = fract(sin(dot(i, vec2(127.1, 311.7))) * 43758.5453);
	float b = fract(sin(dot(i + vec2(1.0, 0.0), vec2(127.1, 311.7))) * 43758.5453);
	float c = fract(sin(dot(i + vec2(0.0, 1.0), vec2(127.1, 311.7))) * 43758.5453);
	float d = fract(sin(dot(i + vec2(1.0, 1.0), vec2(127.1, 311.7))) * 43758.5453);
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void fragment() {
	// The planar reflection shares this world-space cut with the main view.
	if (height_above_water < 0.0) discard;
	vec3 paint = OUTPUT_IS_SRGB ? COLOR.rgb : pow(COLOR.rgb, vec3(2.2));
	float dry = smoothstep(0.0, 0.016, height_above_water);
	vec3 body = paint;
	float rough = 0.42;
	float coat = 1.0;
	if (part < 0.5) {
		// The weave of the carbon leg.
		float weave = step(0.5, fract(UV.x * 6.0 + UV.y * 700.0)) - step(0.5, fract(UV.x * 6.0 - UV.y * 700.0));
		body *= 1.0 + 0.28 * weave;
		rough = 0.34;
	} else if (part < 1.5) {
		// Grain running the length of the wood under the lacquer.
		float grain = speck(vec2(UV.x * 38.0, UV.y * 90.0)) * 0.7 + speck(vec2(UV.x * 90.0, UV.y * 320.0)) * 0.3;
		body *= 0.80 + 0.40 * grain;
	} else if (part > 2.5) {
		rough = 0.82;
		coat = 0.0;
	}
	ALBEDO = body * mix(0.72, 1.0, dry);
	ROUGHNESS = mix(0.14, rough, dry);
	// Lacquered: the light runs down it in one clean line.
	CLEARCOAT = coat;
	CLEARCOAT_ROUGHNESS = 0.05;
	// The bright marks hold a little of their colour at dusk, as the old float's did.
	EMISSION = paint * smoothstep(0.72, 0.98, COLOR.r) * 0.20;
}
