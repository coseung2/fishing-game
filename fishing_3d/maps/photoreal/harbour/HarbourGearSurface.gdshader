shader_type spatial;
render_mode cull_back,diffuse_burley,specular_schlick_ggx;
uniform vec3 pigment:source_color=vec3(.23,.27,.31);
uniform float rough_base=.65;
uniform float fibre=0.;
uniform float metallic_base=0.;
varying vec3 wp;
varying vec3 wn;
void vertex(){wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;wn=normalize((MODEL_MATRIX*vec4(NORMAL,0.)).xyz);}
float h(vec3 p){p=fract(p*.3183099+.1);p*=17.;return fract(p.x*p.y*p.z*(p.x+p.y+p.z));}
float vn(vec3 p){vec3 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);return mix(mix(mix(h(i),h(i+vec3(1,0,0)),f.x),mix(h(i+vec3(0,1,0)),h(i+vec3(1,1,0)),f.x),f.y),mix(mix(h(i+vec3(0,0,1)),h(i+vec3(1,0,1)),f.x),mix(h(i+vec3(0,1,1)),h(i+vec3(1,1,1)),f.x),f.y),f.z);}
void fragment(){
	float grain=vn(wp*110.);float cloud=vn(wp*7.);
	float scratch=smoothstep(.69,.94,vn(wp*vec3(14.,76.,49.)))*smoothstep(.38,.68,cloud);
	float worn=smoothstep(.35,.76,cloud);
	vec3 c=pigment*(.86+.22*cloud)*(.94+.12*grain);
	c=mix(c,c*1.18+vec3(.008),scratch*.42*(1.-fibre));
	// Twisted strands follow the existing rope UVs, not a leaf photograph.
	float twist=.5+.5*sin(UV.y*210.+UV.x*210.);
	c*=mix(1.,.84+.25*twist,fibre);
	ALBEDO=c;ROUGHNESS=clamp(rough_base+.10*worn+.08*fibre-.08*scratch,.30,1.);
	METALLIC=metallic_base;SPECULAR=mix(.33,.16,fibre);
}
