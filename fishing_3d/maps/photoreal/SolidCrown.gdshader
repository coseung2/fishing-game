shader_type spatial;
// renderer: forward_plus
// Solid crowns drawn without camera-facing sheets. Scanned leaf detail breaks
// up the vertex tint so distant trees read as foliage, not single surfaces.
#include "res://maps/Wind.gdshaderinc"
uniform float tree_height = 1.0;
uniform vec3 tone : source_color = vec3(1.0);
uniform sampler2D leaf_scan : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float leaf_scale = 2.4;
uniform float leaf_amount = 0.6;
varying vec3 wp;
varying vec3 wn;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	float h = clamp(VERTEX.y/tree_height, 0.0, 1.0);
	float flex = min(1.0, length(VERTEX.xz)/abs(tree_height)*7.0);
	float phase = dot(root.xz, vec2(.43,.87));
	float sway = sin(TIME*1.65+phase) + .35*sin(TIME*3.14+phase+VERTEX.y/tree_height);
	vec2 shift = wind_dir * (gust*.008*sway*h*flex*tree_height);
	VERTEX.xz += vec2(dot(shift,normalize(MODEL_MATRIX[0].xyz).xz),dot(shift,normalize(MODEL_MATRIX[2].xyz).xz));
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

vec3 triplanar(vec3 p, vec3 n, float s) {
	vec3 b = pow(abs(n), vec3(6.0));
	b /= max(b.x + b.y + b.z, 0.0001);
	return texture(leaf_scan, p.zy*s).rgb*b.x + texture(leaf_scan, p.xz*s).rgb*b.y + texture(leaf_scan, p.xy*s).rgb*b.z;
}

void fragment() {
	vec3 pigment = pow(COLOR.rgb, vec3(2.2)) * tone;
	vec3 leaf = triplanar(wp, wn, leaf_scale);
	float lum = dot(leaf, vec3(0.3, 0.55, 0.15));
	// The scan keeps its own light/dark leaf shapes; hue comes from vertex colour.
	float detail = clamp(lum * 2.6, 0.35, 1.65);
	vec3 scanned = mix(pigment, leaf * (dot(pigment, vec3(.3,.55,.15)) / max(lum, .02)), leaf_amount * .5);
	ALBEDO = mix(pigment, scanned, leaf_amount) * mix(1.0, detail, leaf_amount);
	ROUGHNESS = .86;
	BACKLIGHT = ALBEDO * vec3(.42,.58,.25);
}
