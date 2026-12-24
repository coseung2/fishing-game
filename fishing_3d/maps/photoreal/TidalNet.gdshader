shader_type spatial;
// renderer: forward_plus
// Old netting hung between stakes: knotted cord in slack diamonds, rags of
// green laver and dried weed caught in it. Close by every cord is drawn; far
// off it thins to the shade the cords add up to.
render_mode cull_disabled, blend_mix, depth_draw_opaque;
uniform vec3 cord : source_color = vec3(0.20, 0.21, 0.19);
uniform vec3 weed : source_color = vec3(0.115, 0.125, 0.065);
uniform float mesh_size = 0.030;
varying flat float odd;

float hash(vec2 p) { vec3 q = fract(p.xyx * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + 1.0), f.x), f.y);
}

void vertex() { odd = hash(floor(MODEL_MATRIX[3].xz * 13.0)) * 40.0; }

void fragment() {
	vec2 p = UV / mesh_size;
	p += 0.35 * vec2(noise(UV * 5.0 + odd), noise(UV * 5.0 + odd + 9.0));
	vec2 q = vec2(p.x + p.y * 0.62, p.x - p.y * 0.62);
	vec2 px = max(fwidth(q), vec2(0.0001));
	vec2 near = min(fract(q), 1.0 - fract(q));
	vec2 line = 1.0 - smoothstep(vec2(0.024), vec2(0.024) + px, near);
	float knot = 1.0 - smoothstep(0.07, 0.10 + px.x, length(near));
	float drawn = max(max(line.x, line.y), knot);
	float far = smoothstep(0.25, 0.9, max(px.x, px.y));
	float cover = mix(drawn, 0.20, far);
	float torn = smoothstep(0.30, 0.42, noise(UV * vec2(2.1, 2.7) + odd) + 0.35 * COLOR.r);
	float rag = smoothstep(0.60, 0.72, noise(UV * vec2(7.0, 3.0) + odd * 2.0) * 0.6 + noise(UV * vec2(31.0, 9.0)) * 0.4 + 0.10 * (1.0 - COLOR.r));
	cover = max(cover * torn, rag * 0.93 * torn);
	cover = max(cover, COLOR.g);
	ALBEDO = mix(cord, weed, max(rag, 0.0) * (1.0 - COLOR.g)) * (0.7 + 0.5 * noise(UV * 40.0));
	ROUGHNESS = 0.8;
	SPECULAR = 0.2;
	BACKLIGHT = vec3(0.10, 0.09, 0.05);
	ALPHA = cover;
}
