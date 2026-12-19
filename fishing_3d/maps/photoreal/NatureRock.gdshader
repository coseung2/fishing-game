shader_type spatial;
// renderer: forward_plus
// Photoreal tier: the nature kit's rocks (assets/photoreal/nature, baked by
// tools/scenery/nature with Outcrop). Each rock's colour, with its moss and
// lichen already blended in, is in its vertex colours; this lays Outcrop's
// generated granite texture over it in the rock's own space, so the grain
// keeps its size when the rock is scaled and moves with it:
//   - detail (rock_detail.webp): a linear albedo multiplier with a mean of
//     0.5, so it is read as data and doubled, and roughness in alpha;
//   - normal (rock_normal.webp): tangent-space relief, blended across the
//     three projections with whiteout so the seams between them do not show.
//     It is imported as a two-channel normal map, so z is rebuilt here.
// NatureKit.gd builds the material. The web never loads it.

uniform sampler2D detail : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap, repeat_enable;
// Repeats of the texture per metre (Outcrop's granite repeats every 2 m).
uniform float repeat = 0.5;
uniform float relief_strength : hint_range(0.0, 2.0) = 1.0;
// How far the texture's tone moves the vertex colour (0 flat colour, 1 full).
uniform float grain : hint_range(0.0, 1.0) = 0.85;
// Wet stone is darker and glossier: each rock takes the water's height in
// world space and how high the splash line reaches above it (NatureKit.wet).
instance uniform float water_level = -1000.0;
instance uniform float wet_reach = 0.25;

// A tangent-space normal from a two-channel (RGTC) normal map.
vec3 unpack_relief(vec2 uv) {
	vec2 xy = texture(relief, uv).xy * 2.0 - 1.0;
	return vec3(xy, sqrt(max(0.0, 1.0 - dot(xy, xy))));
}

varying vec3 local_pos;
varying vec3 local_normal;

void vertex() {
	local_pos = VERTEX;
	local_normal = NORMAL;
}

vec3 blend_weights(vec3 n) {
	vec3 w = pow(abs(n), vec3(4.0));
	return w / max(w.x + w.y + w.z, 1e-4);
}

void fragment() {
	vec3 n = normalize(local_normal);
	vec3 w = blend_weights(n);
	vec3 p = local_pos * repeat;
	vec4 dx = texture(detail, p.zy);
	vec4 dy = texture(detail, p.xz);
	vec4 dz = texture(detail, p.xy);
	vec4 d = dx * w.x + dy * w.y + dz * w.z;
	ALBEDO = COLOR.rgb * mix(vec3(1.0), d.rgb * 2.0, grain);
	float rough = mix(0.94, d.a, grain);

	vec3 tx = unpack_relief(p.zy);
	vec3 ty = unpack_relief(p.xz);
	vec3 tz = unpack_relief(p.xy);
	tx.xy *= relief_strength;
	ty.xy *= relief_strength;
	tz.xy *= relief_strength;
	vec3 nx = vec3(tx.xy + n.zy, abs(tx.z) * n.x).zyx;
	vec3 ny = vec3(ty.xy + n.xz, abs(ty.z) * n.y).xzy;
	vec3 nz = vec3(tz.xy + n.xy, abs(tz.z) * n.z);
	vec3 bumped = normalize(nx * w.x + ny * w.y + nz * w.z);

	float world_y = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).y;
	float wet = 1.0 - smoothstep(water_level, water_level + max(wet_reach, 1e-3), world_y);
	ALBEDO *= mix(1.0, 0.55, wet);
	rough = mix(rough, 0.18, wet);
	bumped = normalize(mix(bumped, n, wet * 0.6));
	ROUGHNESS = rough;
	// MODELVIEW_MATRIX is a vertex-stage built-in; build it here.
	NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(bumped, 0.0)).xyz);
}
