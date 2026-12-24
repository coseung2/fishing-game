shader_type spatial;
render_mode cull_back;
uniform sampler2D rock_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_arm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D soil_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D soil_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D soil_arm : filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 wp;
varying vec3 wn;
void vertex() {
	wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	wn=normalize(MODEL_NORMAL_MATRIX*NORMAL);
}
vec3 triplanar(sampler2D tex,vec3 q,vec3 n) {
	vec3 w=pow(abs(n),vec3(4.));
	w/=max(w.x+w.y+w.z,.0001);
	return texture(tex,q.zy).rgb*w.x+texture(tex,q.xz).rgb*w.y+texture(tex,q.xy).rgb*w.z;
}
vec3 tri_normal(sampler2D tex,vec3 q,vec3 n) {
	vec3 w=pow(abs(n),vec3(4.));w/=max(w.x+w.y+w.z,.0001);
	vec3 tx=texture(tex,q.zy).rgb*2.-1.;
	vec3 ty=texture(tex,q.xz).rgb*2.-1.;
	vec3 tz=texture(tex,q.xy).rgb*2.-1.;
	tx=vec3(tx.xy+n.zy,abs(tx.z)*n.x);
	ty=vec3(ty.xy+n.xz,abs(ty.z)*n.y);
	tz=vec3(tz.xy+n.xy,abs(tz.z)*n.z);
	return normalize(tx.zyx*w.x+ty.xzy*w.y+tz.xyz*w.z);
}
void fragment() {
	if(CAMERA_POSITION_WORLD.y<0.0&&wp.y<0.0)discard;
	vec3 n=normalize(wn);
	// Evergreen scrub holds every ledge that is not sheer, down to the spray.
	float hold=texture(soil_albedo,wp.xz*.011+wp.y*.007).g+texture(soil_albedo,wp.zy*.031).g*.6;
	float green=max(COLOR.r,smoothstep(.20,.62,n.y+hold*.9-.12)*smoothstep(5.,13.,wp.y)*.92);
	vec3 fine=wp*.31;
	vec3 broad=wp*.067;
	vec3 rock=mix(triplanar(rock_albedo,fine,n),triplanar(rock_albedo,broad,n),.42);
	vec3 soil=triplanar(soil_albedo,wp*.20,n);
	float rust=clamp((COLOR.g-.28)*.85,0.,.32)*smoothstep(2.,20.,wp.y);
	vec3 basalt=rock*mix(vec3(.54,.57,.62),vec3(.76,.56,.38),rust);
	// Soil/litter scan is a proxy for the evergreen slope surface, not leaf cards.
	vec3 grass=soil*vec3(.51,.70,.42);
	ALBEDO=mix(basalt*vec3(.50,.50,.52),grass*vec3(.55,.62,.50),green);
	vec3 arm=mix(triplanar(rock_arm,fine,n),triplanar(soil_arm,wp*.20,n),green);
	AO=mix(.75,1.,arm.r);
	ROUGHNESS=clamp(arm.g,.69,1.);
	SPECULAR=.22;
	METALLIC=0.;
	vec3 detail=mix(tri_normal(rock_normal,fine,n),tri_normal(soil_normal,wp*.20,n),green);
	NORMAL=normalize(mix(NORMAL,(VIEW_MATRIX*vec4(normalize(detail),0.)).xyz,.52));
}
