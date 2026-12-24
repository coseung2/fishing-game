shader_type spatial;
render_mode cull_back;
uniform sampler2D albedo_scan : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_scan : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D arm_scan : filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 wp;
varying vec3 wn;
vec3 weights(vec3 n) {
	vec3 w = pow(abs(n), vec3(3.0));
	return w / max(dot(w,vec3(1.0)),0.00001);
}
vec3 tri(sampler2D s, vec3 p, vec3 w) {
	return texture(s,p.zy).rgb*w.x + texture(s,p.xz).rgb*w.y + texture(s,p.xy).rgb*w.z;
}
vec3 tri_n(vec3 p, vec3 n, vec3 w) {
	vec3 x = texture(normal_scan,p.zy).rgb*2.0-1.0;
	vec3 y = texture(normal_scan,p.xz).rgb*2.0-1.0;
	vec3 z = texture(normal_scan,p.xy).rgb*2.0-1.0;
	x = vec3(x.xy*0.7+n.zy,abs(x.z)*n.x);
	y = vec3(y.xy*0.7+n.xz,abs(y.z)*n.y);
	z = vec3(z.xy*0.7+n.xy,abs(z.z)*n.z);
	return normalize(x.zyx*w.x+y.xzy*w.y+z.xyz*w.z);
}
void vertex() {
	wp=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	wn=normalize(MODEL_NORMAL_MATRIX*NORMAL);
}
void fragment() {
	vec3 n=normalize(wn);
	vec3 w=weights(n);
	vec3 p=wp*0.52;
	vec3 q=wp*1.19+vec3(11.7,7.4,-5.3);
	vec3 a=mix(tri(albedo_scan,p,w),tri(albedo_scan,q,w),0.24);
	vec3 arm=mix(tri(arm_scan,p,w),tri(arm_scan,q,w),0.24);
	vec3 dn=normalize(mix(tri_n(p,n,w),tri_n(q,n,w),0.24));
	// Slight colour variation without artificial repeated horizontal stripes.
	float variation=0.98+0.035*sin(wp.x*0.9+wp.z*0.32)*sin(wp.z*0.74+wp.y*4.8);
	float wet=1.0-smoothstep(0.02,0.25,wp.y+0.035*sin(wp.x*3.1+wp.z*2.1));
	ALBEDO=a*vec3(0.96,0.93,0.87)*variation*mix(1.0,0.68,wet);
	ROUGHNESS=mix(clamp(arm.g,0.64,0.95),max(0.38,arm.g*0.68),wet);
	METALLIC=0.0;
	SPECULAR=0.38;
	AO=arm.r;
	AO_LIGHT_AFFECT=0.3;
	NORMAL=normalize((VIEW_MATRIX*vec4(normalize(mix(dn,n,wet*0.2)),0.0)).xyz);
}
