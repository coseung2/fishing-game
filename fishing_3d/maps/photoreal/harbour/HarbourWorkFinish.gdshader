shader_type spatial;
render_mode cull_back,diffuse_burley,specular_schlick_ggx;
// Existing CC0 Poly Haven diffuse + OpenGL normal + ARM, in projected metre
// coordinates. Scan relief stays in the receiving surface's tangent frame.
uniform sampler2D scan_color:source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D scan_normal:hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D scan_arm:hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 pigment:source_color=vec4(.45,.48,.45,1.);
uniform float tile=2.;
uniform float relief=.28;
uniform float rough=.66;
uniform float metal=0.;
uniform float figure=.27;
uniform float gloss=.40;
uniform int finish=0; // EPS, cord, vinyl and enamel use different microsurface responses.
varying vec3 pos;
varying vec3 norm;
varying mat3 local_to_view;
void vertex(){pos=VERTEX; norm=NORMAL;local_to_view=MODELVIEW_NORMAL_MATRIX;}
vec3 tri(sampler2D t, vec3 p, vec3 w, vec3 s){
	return texture(t,vec2(p.y,p.z*s.x)).rgb*w.x
		+texture(t,vec2(p.z,p.x*s.y)).rgb*w.y
		+texture(t,vec2(p.x,p.y*s.z)).rgb*w.z;
}
float hash(vec3 p){p=fract(p*vec3(.1031,.11369,.13787));p+=dot(p,p.yxz+19.19);return fract((p.x+p.y)*p.z);}
void fragment(){
	vec3 n=normalize(norm); vec3 w=pow(abs(n),vec3(5.));w/=max(.0001,w.x+w.y+w.z);
	vec3 s=vec3(n.x<0.?-1.:1.,n.y<0.?-1.:1.,n.z<0.?-1.:1.);
	vec3 p=pos*tile;
	vec3 color=tri(scan_color,p,w,s);vec3 arm=tri(scan_arm,p,w,s);
	float luma=dot(color,vec3(.21,.72,.07));
	vec3 nx=texture(scan_normal,vec2(p.y,p.z*s.x)).rgb*2.-1.;
	vec3 ny=texture(scan_normal,vec2(p.z,p.x*s.y)).rgb*2.-1.;
	vec3 nz=texture(scan_normal,vec2(p.x,p.y*s.z)).rgb*2.-1.;
	vec3 deriv=w.x*vec3(0.,nx.x,nx.y*s.x)+w.y*vec3(ny.y*s.y,0.,ny.x)+w.z*vec3(nz.x,nz.y*s.z,0.);
	vec3 local=normalize(n+(deriv-n*dot(n,deriv))*relief);
	NORMAL=normalize(local_to_view*local);
	float grain=clamp(luma*1.9+.35,.48,1.38);
	float anis=length(fwidth(pos))*.5;
	// EPS is little fused beads, not clean glossy white plastic.
	float micro=finish==1 ? (hash(floor(pos*365.))-.5)*(.080*(1.-smoothstep(.0007,.0032,anis))) : 0.;
	vec3 tint=pigment.rgb*mix(1.,grain,figure)*(1.+micro);
	float below=1.-smoothstep(.055,.38,pos.y);
	ALBEDO=tint*mix(1.,.92,below*figure);
	AO=mix(1.,arm.r,.38); ROUGHNESS=clamp(rough+(arm.g-.54)*.28+micro*.4,.13,.98);
	METALLIC=metal; SPECULAR=gloss;
}
