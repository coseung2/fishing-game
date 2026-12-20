shader_type spatial;
// renderer: forward_plus
// Only the Jeju cliff kit: keep its baked mineral colour and the kit's
// existing detail/normal maps. No extra texture, material mutation or Web path.
uniform sampler2D detail : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float repeat = 0.5;
instance uniform float water_level = -1000.0;
instance uniform float wet_reach = 0.25;
varying vec3 pos;
varying vec3 norm;
varying float world_y;

void vertex() {
	pos = VERTEX;
	norm = NORMAL;
	world_y = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
}

vec3 relief_at(vec2 uv) {
	vec2 xy = texture(relief, uv).rg * 2.0 - 1.0;
	return vec3(xy, sqrt(max(0.0, 1.0 - dot(xy, xy))));
}

void fragment() {
	vec3 n = normalize(norm);
	vec3 w = pow(abs(n), vec3(4.0));
	w /= max(w.x + w.y + w.z, 0.0001);
	vec3 p = pos * repeat;
	vec4 d = texture(detail, p.zy)*w.x + texture(detail, p.xz)*w.y + texture(detail, p.xy)*w.z;
	vec3 tx = relief_at(p.zy);
	vec3 ty = relief_at(p.xz);
	vec3 tz = relief_at(p.xy);
	vec3 nx = vec3(tx.xy + n.zy, abs(tx.z)*n.x).zyx;
	vec3 ny = vec3(ty.xy + n.xz, abs(ty.z)*n.y).xzy;
	vec3 nz = vec3(tz.xy + n.xy, abs(tz.z)*n.z);
	vec3 bumped = normalize(nx*w.x + ny*w.y + nz*w.z);

	// Keep the baked colour, compress only its brightest silvery ridges.
	vec3 stone = COLOR.rgb * mix(vec3(1.0), 2.0*d.rgb, 0.76);
	float value = max(max(stone.r, stone.g), stone.b);
	stone *= 1.0 - 0.27*smoothstep(0.085, 0.26, value);
	// Contact follows the real water height. Pore/face variation breaks the
	// top of the damp fringe; rock below the water is always wet, and dry
	// rock never picks up a high, horizontal gloss band.
	float texture_luma = dot(d.rgb, vec3(0.2126,0.7152,0.0722));
	float pores = smoothstep(0.35, 0.65, texture_luma);
	float reach = max(0.001, wet_reach * mix(0.32, 1.0, pores));
	float wet = 1.0 - smoothstep(0.0, reach, world_y-water_level);
	ALBEDO = stone * mix(1.0,0.63,wet);
	ROUGHNESS = mix(mix(0.82,0.97,d.a), mix(0.32,0.53,d.a), wet);
	SPECULAR = mix(0.18,0.43,wet);
	// Micro-relief remains legible even when wet.
	bumped = normalize(mix(bumped,n,0.21*wet));
	NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(bumped,0.0)).xyz);
}
